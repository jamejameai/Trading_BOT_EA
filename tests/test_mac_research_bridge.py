import json
import threading
import unittest
from datetime import datetime, timedelta, timezone
from http.client import HTTPConnection
from types import SimpleNamespace
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from python.bridge.mac_research_bridge import (
    MAX_REQUEST_BYTES,
    analyze_research_payload,
    create_research_server,
    validate_research_payload,
)
from python.bridge.mt5_bridge import BridgeConfig, ExecutionDisabledError


TOKEN = "a" * 64
TIMEFRAME_SECONDS = {
    "D1": 86400,
    "H4": 14400,
    "H1": 3600,
    "M15": 900,
    "M5": 300,
    "M1": 60,
}


def build_payload(
    *,
    now: datetime | None = None,
    demo_mode: bool = True,
) -> dict[str, object]:
    sent_at = now or datetime.now(timezone.utc)
    timeframes: dict[str, list[dict[str, int | float]]] = {}
    for timeframe, seconds in TIMEFRAME_SECONDS.items():
        candles = []
        for index in range(200):
            close = 100.0 + index * 0.05
            candles.append(
                {
                    "time": int(
                        (
                            sent_at
                            - timedelta(seconds=seconds * (200 - index))
                        ).timestamp()
                    ),
                    "open": close - 0.01,
                    "high": close + 0.02,
                    "low": close - 0.03,
                    "close": close,
                    "tick_volume": 100,
                    "spread": 2,
                    "real_volume": 0,
                }
            )
        timeframes[timeframe] = candles

    return {
        "schema_version": "2",
        "sent_at": int(sent_at.timestamp()),
        "demo_mode": demo_mode,
        "symbol": "XAUUSDc",
        "current_price": 110.0,
        "strategy_mode": "m1_scalp",
        "timeframes": timeframes,
    }


class MacResearchBridgeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.server = create_research_server(
            BridgeConfig(port=0, secret=TOKEN, live_trading=False)
        )
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()
        cls.url = (
            f"http://127.0.0.1:{cls.server.server_address[1]}/v1/analyze"
        )

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join(timeout=2)

    def send_payload(
        self,
        payload: dict[str, object],
        *,
        token: str = TOKEN,
    ) -> dict[str, object]:
        return self.send_body(json.dumps(payload).encode("utf-8"), token=token)

    def send_body(
        self,
        body: bytes,
        *,
        token: str = TOKEN,
        content_type: str = "application/json",
    ) -> dict[str, object]:
        request = Request(
            self.url,
            data=body,
            headers={
                "Authorization": f"Bearer {token}",
                "Content-Type": content_type,
            },
            method="POST",
        )
        with urlopen(request, timeout=3) as response:
            return json.loads(response.read().decode("utf-8"))

    def assert_http_error(
        self,
        expected_status: int,
        body: bytes,
        *,
        token: str = TOKEN,
        content_type: str = "application/json",
    ) -> None:
        try:
            self.send_body(body, token=token, content_type=content_type)
        except HTTPError as error:
            with error:
                self.assertEqual(error.code, expected_status)
        else:
            self.fail(f"Expected HTTP {expected_status}")

    def test_analysis_endpoint_returns_non_executable_research_result(self) -> None:
        result = self.send_payload(build_payload())

        self.assertEqual(result["schema_version"], "2")
        self.assertEqual(result["status"], "analysis_complete")
        self.assertEqual(result["symbol"], "XAUUSDc")
        self.assertEqual(result["strategy_mode"], "m1_scalp")
        self.assertFalse(result["execution_enabled"])
        self.assertIsNone(result["trade_proposal"])
        self.assertNotIn("entry", result)
        self.assertNotIn("stop_loss", result)
        self.assertNotIn("take_profit", result)

    def test_endpoint_rejects_unknown_strategy_mode(self) -> None:
        payload = build_payload()
        payload["strategy_mode"] = "unbounded_mode"
        self.assert_http_error(400, json.dumps(payload).encode("utf-8"))

    def test_endpoint_rejects_old_candle_protocol(self) -> None:
        payload = build_payload()
        payload["schema_version"] = "1"
        self.assert_http_error(400, json.dumps(payload).encode("utf-8"))

    def test_multi_timeframe_mode_remains_selectable(self) -> None:
        payload = build_payload()
        payload["strategy_mode"] = "multi_timeframe"
        result = self.send_payload(payload)

        self.assertEqual(result["strategy_mode"], "multi_timeframe")
        self.assertEqual(result["strategy"], "structure_confirmation")

    def test_accepted_scalp_analysis_returns_protected_buy_proposal(self) -> None:
        analysis = SimpleNamespace(
            direction="buy",
            strategy="m1_scalp",
            score=90,
            accepted=True,
            reasons=("confirmed M1 structure",),
            missing=(),
            invalidation=("close below swing low",),
        )
        structure = SimpleNamespace(swing_low=109.0, swing_high=111.0)
        with (
            patch(
                "python.bridge.mac_research_bridge.select_scalp_strategy",
                return_value=analysis,
            ),
            patch(
                "python.bridge.mac_research_bridge.analyze_market_structure",
                return_value=structure,
            ),
        ):
            result = analyze_research_payload(
                validate_research_payload(build_payload())
            )

        trade_proposal = result["trade_proposal"]
        self.assertIsNotNone(trade_proposal)
        self.assertEqual(trade_proposal["direction"], "buy")
        self.assertEqual(trade_proposal["entry"], 110.0)
        self.assertEqual(trade_proposal["stop_loss"], 109.0)
        self.assertEqual(trade_proposal["take_profit"], 112.0)
        self.assertEqual(trade_proposal["risk_percent"], 0.5)
        self.assertEqual(trade_proposal["schema_version"], "1")
        self.assertGreater(
            trade_proposal["expires_at_epoch"],
            trade_proposal["timestamp_epoch"],
        )
        self.assertFalse(result["execution_enabled"])

    def test_accepted_scalp_analysis_returns_protected_sell_proposal(self) -> None:
        analysis = SimpleNamespace(
            direction="sell",
            strategy="m1_scalp",
            score=90,
            accepted=True,
            reasons=("confirmed M1 structure",),
            missing=(),
            invalidation=("close above swing high",),
        )
        structure = SimpleNamespace(swing_low=109.0, swing_high=111.0)
        with (
            patch(
                "python.bridge.mac_research_bridge.select_scalp_strategy",
                return_value=analysis,
            ),
            patch(
                "python.bridge.mac_research_bridge.analyze_market_structure",
                return_value=structure,
            ),
        ):
            result = analyze_research_payload(
                validate_research_payload(build_payload())
            )

        trade_proposal = result["trade_proposal"]
        self.assertIsNotNone(trade_proposal)
        self.assertEqual(trade_proposal["direction"], "sell")
        self.assertEqual(trade_proposal["entry"], 110.0)
        self.assertEqual(trade_proposal["stop_loss"], 111.0)
        self.assertEqual(trade_proposal["take_profit"], 108.0)

    def test_accepted_signal_without_valid_swing_stop_has_no_order_proposal(self) -> None:
        analysis = SimpleNamespace(
            direction="buy",
            strategy="m1_scalp",
            score=90,
            accepted=True,
            reasons=("confirmed M1 structure",),
            missing=(),
            invalidation=("close below swing low",),
        )
        structure = SimpleNamespace(swing_low=111.0, swing_high=112.0)
        with (
            patch(
                "python.bridge.mac_research_bridge.select_scalp_strategy",
                return_value=analysis,
            ),
            patch(
                "python.bridge.mac_research_bridge.analyze_market_structure",
                return_value=structure,
            ),
        ):
            result = analyze_research_payload(
                validate_research_payload(build_payload())
            )

        self.assertIsNone(result["trade_proposal"])

    def test_endpoint_rejects_invalid_token(self) -> None:
        self.assert_http_error(
            401,
            json.dumps(build_payload()).encode("utf-8"),
            token="wrong",
        )

    def test_endpoint_rejects_non_demo_account_flag(self) -> None:
        self.assert_http_error(
            403,
            json.dumps(build_payload(demo_mode=False)).encode("utf-8"),
        )

    def test_endpoint_rejects_stale_snapshot(self) -> None:
        stale = datetime.now(timezone.utc) - timedelta(minutes=5)
        self.assert_http_error(
            400,
            json.dumps(build_payload(now=stale)).encode("utf-8"),
        )

    def test_endpoint_rejects_missing_timeframe(self) -> None:
        payload = build_payload()
        timeframes = payload["timeframes"]
        self.assertIsInstance(timeframes, dict)
        timeframes.pop("D1")
        self.assert_http_error(400, json.dumps(payload).encode("utf-8"))

    def test_endpoint_rejects_invalid_json_and_non_json_content_type(self) -> None:
        self.assert_http_error(400, b"{")
        self.assert_http_error(
            415,
            b"{}",
            content_type="text/plain",
        )

    def test_endpoint_rejects_oversized_request_body(self) -> None:
        connection = HTTPConnection(
            "127.0.0.1",
            self.server.server_address[1],
            timeout=3,
        )
        try:
            connection.request(
                "POST",
                "/v1/analyze",
                headers={
                    "Authorization": f"Bearer {TOKEN}",
                    "Content-Type": "application/json",
                    "Content-Length": str(MAX_REQUEST_BYTES + 1),
                },
            )
            response = connection.getresponse()
            self.assertEqual(response.status, 413)
            response.read()
        finally:
            connection.close()

    def test_server_refuses_non_loopback_or_live_configuration(self) -> None:
        with self.assertRaises(ExecutionDisabledError):
            create_research_server(
                BridgeConfig(host="0.0.0.0", secret=TOKEN)
            )
        with self.assertRaises(ExecutionDisabledError):
            create_research_server(
                BridgeConfig(secret=TOKEN, live_trading=True)
            )
        with self.assertRaises(ExecutionDisabledError):
            create_research_server(BridgeConfig(secret=""))

    def test_payload_validation_requires_closed_candle_history(self) -> None:
        payload = build_payload()
        timeframes = payload["timeframes"]
        self.assertIsInstance(timeframes, dict)
        candles = timeframes["M1"]
        self.assertIsInstance(candles, list)
        timeframes["M1"] = candles[:199]

        with self.assertRaises(ValueError):
            validate_research_payload(payload)

    def test_payload_validation_rejects_non_finite_prices(self) -> None:
        payload = build_payload()
        timeframes = payload["timeframes"]
        self.assertIsInstance(timeframes, dict)
        candles = timeframes["H1"]
        self.assertIsInstance(candles, list)
        candles[0]["close"] = float("nan")

        with self.assertRaises(ValueError):
            validate_research_payload(payload)


if __name__ == "__main__":
    unittest.main()
