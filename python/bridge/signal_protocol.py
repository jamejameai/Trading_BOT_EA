"""Versioned trade-proposal protocol.

This module creates recommendations only. MQL5 must independently validate and
authorize execution; Python values never bypass broker checks.
"""

from __future__ import annotations

import hmac
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from typing import Any, Mapping


PROTOCOL_VERSION = "1"


@dataclass(frozen=True)
class TradeProposal:
    schema_version: str
    signal_id: str
    timestamp: str
    expires_at: str
    symbol: str
    direction: str
    strategy: str
    entry: float
    stop_loss: float
    take_profit: float
    risk_percent: float
    signal_score: int
    support: tuple[str, ...]
    invalidation: tuple[str, ...]

    def as_dict(self) -> dict[str, Any]:
        return asdict(self)


def create_proposal(
    *,
    signal_id: str,
    created_at: datetime,
    expires_at: datetime,
    symbol: str,
    direction: str,
    strategy: str,
    entry: float,
    stop_loss: float,
    take_profit: float,
    risk_percent: float,
    signal_score: int,
    support: tuple[str, ...],
    invalidation: tuple[str, ...],
) -> TradeProposal:
    if direction not in ("buy", "sell"):
        raise ValueError("direction must be buy or sell")
    if not symbol:
        raise ValueError("symbol is required")
    if expires_at <= created_at:
        raise ValueError("proposal expiration must be later than creation")
    if risk_percent <= 0 or risk_percent > 1.0:
        raise ValueError("risk percent must be from greater than zero to 1")
    if not 0 <= signal_score <= 100:
        raise ValueError("signal score must be from 0 to 100")

    return TradeProposal(
        schema_version=PROTOCOL_VERSION,
        signal_id=signal_id,
        timestamp=created_at.astimezone(timezone.utc).isoformat(),
        expires_at=expires_at.astimezone(timezone.utc).isoformat(),
        symbol=symbol,
        direction=direction,
        strategy=strategy,
        entry=float(entry),
        stop_loss=float(stop_loss),
        take_profit=float(take_profit),
        risk_percent=float(risk_percent),
        signal_score=int(signal_score),
        support=tuple(support),
        invalidation=tuple(invalidation),
    )


def validate_proposal(
    message: Mapping[str, Any],
    *,
    now: datetime,
) -> TradeProposal:
    required = {
        "schema_version",
        "signal_id",
        "timestamp",
        "expires_at",
        "symbol",
        "direction",
        "strategy",
        "entry",
        "stop_loss",
        "take_profit",
        "risk_percent",
        "signal_score",
        "support",
        "invalidation",
    }
    missing = required.difference(message)
    if missing:
        raise ValueError(f"missing proposal fields: {', '.join(sorted(missing))}")
    if message["schema_version"] != PROTOCOL_VERSION:
        raise ValueError("unsupported proposal protocol version")
    if not message["signal_id"]:
        raise ValueError("signal_id is required")
    if message["direction"] not in ("buy", "sell"):
        raise ValueError("invalid proposal direction")

    try:
        created = datetime.fromisoformat(str(message["timestamp"]))
        expires = datetime.fromisoformat(str(message["expires_at"]))
    except (TypeError, ValueError) as exc:
        raise ValueError("proposal timestamps are invalid") from exc

    if created.tzinfo is None or expires.tzinfo is None:
        raise ValueError("proposal timestamps must include a timezone")
    if expires <= now.astimezone(timezone.utc):
        raise ValueError("proposal is expired")

    risk_percent = float(message["risk_percent"])
    score = int(message["signal_score"])
    if risk_percent <= 0 or risk_percent > 1.0:
        raise ValueError("invalid proposal risk percent")
    if not 85 <= score <= 100:
        raise ValueError("proposal score is below the minimum trade score")

    entry = float(message["entry"])
    stop_loss = float(message["stop_loss"])
    take_profit = float(message["take_profit"])
    if not all(value > 0 for value in (entry, stop_loss, take_profit)):
        raise ValueError("entry, stop loss, and take profit must be positive")
    if message["direction"] == "buy":
        if stop_loss >= entry or take_profit <= entry:
            raise ValueError("buy entry, SL, and TP sides are invalid")
    elif stop_loss <= entry or take_profit >= entry:
        raise ValueError("sell entry, SL, and TP sides are invalid")

    support = tuple(str(item) for item in message["support"])
    invalidation = tuple(str(item) for item in message["invalidation"])
    return TradeProposal(
        schema_version=str(message["schema_version"]),
        signal_id=str(message["signal_id"]),
        timestamp=created.isoformat(),
        expires_at=expires.isoformat(),
        symbol=str(message["symbol"]),
        direction=str(message["direction"]),
        strategy=str(message["strategy"]),
        entry=entry,
        stop_loss=stop_loss,
        take_profit=take_profit,
        risk_percent=risk_percent,
        signal_score=score,
        support=support,
        invalidation=invalidation,
    )


def authenticate_loopback_token(token: str, expected_secret: str) -> bool:
    if not token or not expected_secret:
        return False
    return hmac.compare_digest(token, expected_secret)
