import unittest

from python.monitoring.health_check import HealthStatus, build_health_report
from python.monitoring.state_reconciliation import (
    BrokerPosition,
    reconcile_positions,
)


class DeploymentTest(unittest.TestCase):
    def test_health_report_fails_when_live_trading_is_requested(self) -> None:
        report = build_health_report(
            mt5_connected=True,
            python_connected=True,
            market_data_fresh=True,
            news_data_available=True,
            live_trading=True,
        )
        self.assertEqual(report.status, HealthStatus.FAIL)
        self.assertIn("live trading", report.reasons[0])

    def test_health_report_marks_missing_news_as_degraded(self) -> None:
        report = build_health_report(
            mt5_connected=True,
            python_connected=True,
            market_data_fresh=True,
            news_data_available=False,
        )
        self.assertEqual(report.status, HealthStatus.DEGRADED)

    def test_reconciliation_tracks_only_managed_magic(self) -> None:
        positions = (
            BrokerPosition(
                ticket=100,
                magic=12345,
                symbol="XAUUSDc",
                stop_loss=1990.0,
                take_profit=2020.0,
            ),
            BrokerPosition(
                ticket=101,
                magic=99999,
                symbol="EURUSD",
                stop_loss=1.0800,
                take_profit=1.1000,
            ),
        )
        report = reconcile_positions(positions, expected_magic=12345)
        self.assertFalse(report.accepted)
        self.assertEqual(report.managed_tickets, (100,))
        self.assertEqual(report.untracked_tickets, (101,))

    def test_reconciliation_rejects_managed_position_without_stop(self) -> None:
        positions = (
            BrokerPosition(
                ticket=100,
                magic=12345,
                symbol="EURUSD",
                stop_loss=0.0,
                take_profit=1.1000,
            ),
        )
        report = reconcile_positions(positions, expected_magic=12345)
        self.assertFalse(report.accepted)
        self.assertIn("protective stop", report.reasons[0])


if __name__ == "__main__":
    unittest.main()
