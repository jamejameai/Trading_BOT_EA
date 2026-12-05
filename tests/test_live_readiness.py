import unittest

from python.monitoring.live_readiness import (
    LiveReadinessEvidence,
    LiveReadinessStatus,
    evaluate_live_readiness,
)


class LiveReadinessTest(unittest.TestCase):
    def test_readiness_defaults_to_not_ready(self) -> None:
        decision = evaluate_live_readiness(LiveReadinessEvidence())
        self.assertEqual(decision.status, LiveReadinessStatus.NOT_READY)
        self.assertFalse(decision.live_trading_allowed)
        self.assertGreater(len(decision.missing), 0)

    def test_complete_evidence_is_ready_for_review_not_live_trading(self) -> None:
        evidence = LiveReadinessEvidence(
            unit_tests_passing=True,
            broker_symbols_verified=True,
            broker_specifications_verified=True,
            mt5_desktop_compile_verified=True,
            demo_forward_test_completed=True,
            walk_forward_verified=True,
            parameter_sensitivity_verified=True,
            monte_carlo_verified=True,
            risk_controls_verified=True,
            recovery_test_verified=True,
            news_source_available=True,
        )
        decision = evaluate_live_readiness(evidence)
        self.assertEqual(decision.status, LiveReadinessStatus.READY_FOR_REVIEW)
        self.assertFalse(decision.live_trading_allowed)

    def test_missing_risk_evidence_is_reported(self) -> None:
        evidence = LiveReadinessEvidence(
            unit_tests_passing=True,
        )
        decision = evaluate_live_readiness(evidence)
        self.assertIn("risk controls verified", decision.missing)


if __name__ == "__main__":
    unittest.main()
