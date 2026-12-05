"""Loopback-only, demo-asserted market-data analysis bridge for MT5 on macOS."""

from __future__ import annotations

import json
import math
import os
from collections.abc import Mapping
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

from ..analysis.market_data import Candle, validate_closed_candles
from ..analysis.market_structure import analyze_market_structure
from ..config import TradingSafetyConfig
from ..intelligence.strategy_selector import select_strategy
from ..intelligence.strategy_selector import select_scalp_strategy
from ..risk.risk_engine import validate_take_profit
from .mt5_bridge import BridgeConfig, ExecutionDisabledError, validate_bridge_request
from .signal_protocol import create_proposal, validate_proposal


PROTOCOL_VERSION = "2"
MAX_REQUEST_BYTES = 1_000_000
MAX_CANDLES_PER_TIMEFRAME = 500
MIN_CANDLES_PER_TIMEFRAME = 200
MAX_SNAPSHOT_AGE_SECONDS = 90
MAX_FUTURE_SKEW_SECONDS = 5
REQUIRED_TIMEFRAMES = ("D1", "H4", "H1", "M15", "M5", "M1")
STRATEGY_MODES = ("multi_timeframe", "m1_scalp")


class NonDemoAccountError(ValueError):
    """Raised when the EA does not assert that its terminal account is demo."""


def _number(value: object, field: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{field} must be a number")
    result = float(value)
    if not math.isfinite(result):
        raise ValueError(f"{field} must be finite")
    return result


def _epoch(value: object, field: str) -> datetime:
    timestamp = _number(value, field)
    try:
        return datetime.fromtimestamp(timestamp, tz=timezone.utc)
    except (OverflowError, OSError, ValueError) as exc:
        raise ValueError(f"{field} is outside the supported time range") from exc


def _integer(value: object, field: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        raise ValueError(f"{field} must be an integer")
    if value < 0:
        raise ValueError(f"{field} cannot be negative")
    return value


def _parse_candle(value: object, *, timeframe: str, sent_at: datetime) -> Candle:
    if not isinstance(value, Mapping):
        raise ValueError(f"{timeframe} candle must be an object")

    candle_time = _epoch(value.get("time"), f"{timeframe} candle time")
    if candle_time >= sent_at:
        raise ValueError(f"{timeframe} candle timestamp is not closed")

    candle = Candle(
        time=candle_time,
        open=_number(value.get("open"), f"{timeframe} open"),
        high=_number(value.get("high"), f"{timeframe} high"),
        low=_number(value.get("low"), f"{timeframe} low"),
        close=_number(value.get("close"), f"{timeframe} close"),
        tick_volume=_integer(value.get("tick_volume"), f"{timeframe} tick_volume"),
        spread=_integer(value.get("spread"), f"{timeframe} spread"),
        real_volume=_integer(value.get("real_volume"), f"{timeframe} real_volume"),
    )
    candle.validate()
    return candle


def validate_research_payload(
    payload: object,
    *,
    now: datetime | None = None,
) -> dict[str, Any]:
    if not isinstance(payload, Mapping):
        raise ValueError("request body must be a JSON object")
    if payload.get("schema_version") != PROTOCOL_VERSION:
        raise ValueError("unsupported research protocol version")
    if payload.get("demo_mode") is not True:
        raise NonDemoAccountError("only a demo terminal may submit research data")

    sent_at = _epoch(payload.get("sent_at"), "sent_at")
    current_time = now or datetime.now(timezone.utc)
    if current_time.tzinfo is None:
        raise ValueError("validation time must include a timezone")
    age = (current_time.astimezone(timezone.utc) - sent_at).total_seconds()
    if age < -MAX_FUTURE_SKEW_SECONDS or age > MAX_SNAPSHOT_AGE_SECONDS:
        raise ValueError("research snapshot is stale or has a future timestamp")

    symbol = payload.get("symbol")
    if not isinstance(symbol, str) or not symbol or len(symbol) > 64:
        raise ValueError("symbol must be a non-empty string of at most 64 characters")
    if any(ord(character) < 32 for character in symbol):
        raise ValueError("symbol contains control characters")

    current_price = _number(payload.get("current_price"), "current_price")
    if current_price <= 0:
        raise ValueError("current_price must be positive")

    strategy_mode = payload.get("strategy_mode", "multi_timeframe")
    if strategy_mode not in STRATEGY_MODES:
        raise ValueError("strategy_mode is unsupported")

    raw_timeframes = payload.get("timeframes")
    if not isinstance(raw_timeframes, Mapping):
        raise ValueError("timeframes must be an object")

    parsed_timeframes: dict[str, list[Candle]] = {}
    for timeframe in REQUIRED_TIMEFRAMES:
        raw_candles = raw_timeframes.get(timeframe)
        if not isinstance(raw_candles, list):
            raise ValueError(f"{timeframe} candles must be a list")
        if not MIN_CANDLES_PER_TIMEFRAME <= len(raw_candles) <= MAX_CANDLES_PER_TIMEFRAME:
            raise ValueError(
                f"{timeframe} requires {MIN_CANDLES_PER_TIMEFRAME} to "
                f"{MAX_CANDLES_PER_TIMEFRAME} candles"
            )
        candles = [
            _parse_candle(item, timeframe=timeframe, sent_at=sent_at)
            for item in raw_candles
        ]
        parsed_timeframes[timeframe] = validate_closed_candles(candles)

    return {
        "sent_at": sent_at,
        "symbol": symbol,
        "current_price": current_price,
        "strategy_mode": strategy_mode,
        "timeframes": parsed_timeframes,
    }


def _build_trade_proposal(
    snapshot: Mapping[str, Any],
    analysis,
) -> tuple[dict[str, Any] | None, str | None]:
    if not analysis.accepted or analysis.direction not in ("buy", "sell"):
        return None, None

    mode = snapshot["strategy_mode"]
    primary_timeframe = "M1" if mode == "m1_scalp" else "M15"
    candles = snapshot["timeframes"][primary_timeframe]
    structure = analyze_market_structure(candles)
    entry = float(snapshot["current_price"])
    stop_loss = (
        structure.swing_low
        if analysis.direction == "buy"
        else structure.swing_high
    )
    if stop_loss is None:
        return None, "no confirmed swing level for a protective stop"

    risk_distance = abs(entry - stop_loss)
    if risk_distance <= 0:
        return None, "swing stop is not on the protective side of entry"
    take_profit = (
        entry + 2.0 * risk_distance
        if analysis.direction == "buy"
        else entry - 2.0 * risk_distance
    )
    safety = TradingSafetyConfig()
    valid_target, risk_reward, reason = validate_take_profit(
        analysis.direction,
        entry,
        stop_loss,
        take_profit,
        minimum_risk_reward=safety.minimum_risk_reward,
    )
    if not valid_target:
        return None, reason

    created_at = snapshot["sent_at"]
    signal_epoch = int(candles[-1].time.timestamp())
    expires_at = created_at + timedelta(seconds=30)
    proposal = create_proposal(
        signal_id=f"{snapshot['symbol']}:{mode}:{signal_epoch}",
        created_at=created_at,
        expires_at=expires_at,
        symbol=snapshot["symbol"],
        direction=analysis.direction,
        strategy=analysis.strategy,
        entry=entry,
        stop_loss=float(stop_loss),
        take_profit=take_profit,
        risk_percent=safety.default_risk_percent,
        signal_score=analysis.score,
        support=tuple(analysis.reasons),
        invalidation=tuple(analysis.invalidation),
    ).as_dict()
    proposal = validate_proposal(proposal, now=created_at).as_dict()
    proposal["timestamp_epoch"] = int(created_at.timestamp())
    proposal["expires_at_epoch"] = int(expires_at.timestamp())
    proposal["signal_epoch"] = signal_epoch
    proposal["risk_reward"] = risk_reward
    return proposal, None


def analyze_research_payload(snapshot: Mapping[str, Any]) -> dict[str, Any]:
    if snapshot["strategy_mode"] == "m1_scalp":
        analysis = select_scalp_strategy(
            snapshot["timeframes"]["M1"],
            timeframe_candles=snapshot["timeframes"],
        )
    else:
        analysis = select_strategy(
            snapshot["timeframes"]["M15"],
            timeframe_candles=snapshot["timeframes"],
        )
    trade_proposal, proposal_rejection_reason = _build_trade_proposal(
        snapshot,
        analysis,
    )
    return {
        "schema_version": PROTOCOL_VERSION,
        "status": "analysis_complete",
        "symbol": snapshot["symbol"],
        "strategy_mode": snapshot["strategy_mode"],
        "candidate_direction": analysis.direction,
        "strategy": analysis.strategy,
        "score": analysis.score,
        "accepted_for_research": analysis.accepted,
        "execution_enabled": False,
        "trade_proposal": trade_proposal,
        "proposal_rejection_reason": proposal_rejection_reason,
        "reasons": list(analysis.reasons),
        "missing": list(analysis.missing),
        "invalidation": list(analysis.invalidation),
    }


class ResearchBridgeServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, config: BridgeConfig) -> None:
        self.bridge_config = config
        super().__init__((config.host, config.port), _make_handler())


def _make_handler() -> type[BaseHTTPRequestHandler]:
    class ResearchRequestHandler(BaseHTTPRequestHandler):
        server: ResearchBridgeServer
        protocol_version = "HTTP/1.1"

        def do_POST(self) -> None:
            if self.path != "/v1/analyze":
                self._send_json(404, {"error": "not found"})
                return

            token_header = self.headers.get("Authorization", "")
            token_prefix = "Bearer "
            token = (
                token_header[len(token_prefix) :]
                if token_header.startswith(token_prefix)
                else ""
            )
            try:
                validate_bridge_request(
                    self.server.bridge_config,
                    {"path": self.path},
                    token,
                )
            except ExecutionDisabledError:
                self._send_json(401, {"error": "authentication failed"})
                return

            if self.headers.get_content_type() != "application/json":
                self._send_json(415, {"error": "application/json is required"})
                return

            content_length = self.headers.get("Content-Length")
            if content_length is None:
                self._send_json(411, {"error": "Content-Length is required"})
                return
            try:
                body_size = int(content_length)
            except ValueError:
                self._send_json(400, {"error": "Content-Length is invalid"})
                return
            if body_size <= 0:
                self._send_json(400, {"error": "request body is empty"})
                return
            if body_size > MAX_REQUEST_BYTES:
                self.close_connection = True
                self._send_json(413, {"error": "request body is too large"})
                return

            self.connection.settimeout(5)
            body = self.rfile.read(body_size)
            if len(body) != body_size:
                self._send_json(400, {"error": "request body is incomplete"})
                return
            try:
                payload = json.loads(body.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                self._send_json(400, {"error": "request body is not valid JSON"})
                return

            try:
                snapshot = validate_research_payload(payload)
            except NonDemoAccountError:
                self._send_json(403, {"error": "demo terminal required"})
                return
            except ValueError:
                self._send_json(400, {"error": "research payload is invalid"})
                return

            self._send_json(200, analyze_research_payload(snapshot))

        def _send_json(self, status: int, payload: Mapping[str, object]) -> None:
            body = json.dumps(payload, separators=(",", ":")).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

    return ResearchRequestHandler


def create_research_server(config: BridgeConfig) -> ResearchBridgeServer:
    if config.host != "127.0.0.1":
        raise ExecutionDisabledError("research bridge must bind to 127.0.0.1")
    if config.live_trading:
        raise ExecutionDisabledError("research bridge never enables live trading")
    if len(config.secret) != 64 or any(
        character not in "0123456789abcdef" for character in config.secret
    ):
        raise ExecutionDisabledError(
            "research bridge token must be 64 lowercase hexadecimal characters"
        )
    if not 0 <= config.port <= 65535:
        raise ValueError("research bridge port must be between 0 and 65535")
    return ResearchBridgeServer(config)


def main() -> int:
    token = os.environ.get("JJ_BRIDGE_TOKEN", "")
    port_text = os.environ.get("JJ_BRIDGE_PORT", "8765")
    try:
        port = int(port_text)
    except ValueError as exc:
        raise SystemExit("JJ_BRIDGE_PORT must be an integer") from exc

    server = create_research_server(
        BridgeConfig(
            host="127.0.0.1",
            port=port,
            secret=token,
            live_trading=False,
        )
    )
    print(f"JJ research bridge listening on http://127.0.0.1:{port}/v1/analyze")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("JJ research bridge stopped")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
