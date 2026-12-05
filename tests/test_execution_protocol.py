import unittest
from datetime import datetime, timedelta, timezone

from python.bridge.mt5_bridge import (
    BridgeConfig,
    ExecutionDisabledError,
    validate_bridge_request,
)
from python.bridge.signal_protocol import (
    authenticate_loopback_token,
    create_proposal,
    validate_proposal,
)


class ExecutionProtocolTest(unittest.TestCase):
    def setUp(self) -> None:
        now = datetime(2026, 1, 1, tzinfo=timezone.utc)
        self.now = now
        self.proposal = create_proposal(
            signal_id="signal-001",
            created_at=now,
            expires_at=now + timedelta(minutes=5),
            symbol="XAUUSDc",
            direction="buy",
            strategy="structure_confirmation",
            entry=2000.0,
            stop_loss=1990.0,
            take_profit=2020.0,
            risk_percent=0.5,
            signal_score=85,
            support=("break of structure", "bullish alignment"),
            invalidation=("close below swing low",),
        )

    def test_proposal_round_trip_validation(self) -> None:
        validated = validate_proposal(
            self.proposal.as_dict(),
            now=self.now,
        )
        self.assertEqual(validated.signal_id, "signal-001")
        self.assertEqual(validated.symbol, "XAUUSDc")

    def test_expired_proposal_is_rejected(self) -> None:
        message = self.proposal.as_dict()
        with self.assertRaises(ValueError):
            validate_proposal(
                message,
                now=self.now + timedelta(minutes=6),
            )

    def test_below_minimum_score_is_rejected(self) -> None:
        message = dict(self.proposal.as_dict())
        message["signal_score"] = 84
        with self.assertRaises(ValueError):
            validate_proposal(message, now=self.now)

    def test_wrong_buy_side_is_rejected(self) -> None:
        message = dict(self.proposal.as_dict())
        message["stop_loss"] = 2010.0
        with self.assertRaises(ValueError):
            validate_proposal(message, now=self.now)

    def test_loopback_bridge_requires_authentication(self) -> None:
        config = BridgeConfig(secret="secret", live_trading=False)
        with self.assertRaises(ExecutionDisabledError):
            validate_bridge_request(config, {"signal_id": "x"}, "wrong")

    def test_bridge_refuses_any_live_submission_during_phase_five(self) -> None:
        config = BridgeConfig(secret="secret", live_trading=True)
        with self.assertRaises(ExecutionDisabledError):
            validate_bridge_request(config, {"signal_id": "x"}, "secret")

    def test_loopback_bridge_accepts_valid_disabled_request(self) -> None:
        config = BridgeConfig(secret="secret", live_trading=False)
        result = validate_bridge_request(
            config,
            {"signal_id": "x"},
            "secret",
        )
        self.assertEqual(result["signal_id"], "x")

    def test_authentication_uses_constant_time_compare(self) -> None:
        self.assertTrue(authenticate_loopback_token("secret", "secret"))
        self.assertFalse(authenticate_loopback_token("secret", "wrong"))
        self.assertFalse(authenticate_loopback_token("", "secret"))


if __name__ == "__main__":
    unittest.main()
