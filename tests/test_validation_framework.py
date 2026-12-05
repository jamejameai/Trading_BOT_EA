import unittest

from backtesting.data_quality import require_verified_data
from backtesting.validation import chronological_windows, parameter_sensitivity
from python.monitoring.performance import (
    calculate_performance,
    monte_carlo_trade_shuffle,
)


class ValidationFrameworkTest(unittest.TestCase):
    def test_performance_metrics_are_calculated_without_profit_claim(self) -> None:
        metrics = calculate_performance([1.0, -1.0, 0.5, -0.5, 2.0])
        self.assertEqual(metrics.trade_count, 5)
        self.assertEqual(metrics.net_r, 2.0)
        self.assertAlmostEqual(metrics.expectancy_r, 0.4)

    def test_consecutive_losses_are_counted(self) -> None:
        metrics = calculate_performance([1.0, -0.5, -1.0, -1.5, 2.0])
        self.assertEqual(metrics.consecutive_losses, 3)

    def test_monte_carlo_shuffle_is_seed_reproducible(self) -> None:
        trades = [1.0, -1.0, 0.5, -0.5, 2.0, -2.0]
        first = monte_carlo_trade_shuffle(trades, seed=42, simulations=100)
        second = monte_carlo_trade_shuffle(trades, seed=42, simulations=100)
        self.assertEqual(first, second)

    def test_chronological_windows_never_overlap_training_with_test(self) -> None:
        windows = chronological_windows(
            length=30,
            training_size=10,
            testing_size=5,
            step_size=5,
        )
        self.assertGreater(len(windows), 0)
        for training, testing in windows:
            self.assertTrue(set(training).isdisjoint(testing))
            self.assertLess(max(training), min(testing))

    def test_parameter_sensitivity_reports_range(self) -> None:
        sensitivity = parameter_sensitivity(
            [0.25, 0.5, 1.0],
            lambda value: value,
        )
        self.assertEqual(sensitivity["minimum"], 0.25)
        self.assertEqual(sensitivity["median"], 0.5)
        self.assertEqual(sensitivity["maximum"], 1.0)

    def test_broker_data_quality_gate_rejects_missing_costs(self) -> None:
        report = require_verified_data(
            source_name="Exness MT5",
            tick_or_bar_count=1000,
            includes_spread=False,
            includes_commission=True,
            includes_swap=True,
            execution_delay_modeled=True,
        )
        self.assertFalse(report.accepted)
        self.assertIn("spread", report.reason)

    def test_broker_data_quality_gate_accepts_complete_minimum_data(self) -> None:
        report = require_verified_data(
            source_name="Exness MT5",
            tick_or_bar_count=1000,
            includes_spread=True,
            includes_commission=True,
            includes_swap=True,
            execution_delay_modeled=True,
        )
        self.assertTrue(report.accepted)


if __name__ == "__main__":
    unittest.main()
