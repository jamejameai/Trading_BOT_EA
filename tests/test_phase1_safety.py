import unittest

from python.config import TradingSafetyConfig
from python.main import main
from python.analysis.mt5_market_data import (
    MT5ConnectionError,
    MT5MarketDataProvider,
)


class Phase1SafetyTest(unittest.TestCase):
    def test_live_trading_is_disabled_by_default(self) -> None:
        config = TradingSafetyConfig()
        self.assertFalse(config.live_trading)

    def test_initial_risk_limits_are_capital_preserving(self) -> None:
        config = TradingSafetyConfig()
        self.assertLessEqual(config.maximum_risk_percent, 1.0)
        self.assertLessEqual(config.maximum_combined_open_risk_percent, 1.0)
        self.assertLessEqual(config.daily_loss_limit_percent, 2.0)
        self.assertGreaterEqual(config.minimum_risk_reward, 2.0)

    def test_phase1_main_exits_successfully(self) -> None:
        self.assertEqual(main(), 0)

    def test_mt5_connection_is_refused_outside_windows(self) -> None:
        provider = MT5MarketDataProvider(
            expected_server="demo",
            expected_login=123456,
        )
        with self.assertRaises(MT5ConnectionError):
            provider.initialize()


if __name__ == "__main__":
    unittest.main()
