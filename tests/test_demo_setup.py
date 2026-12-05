import unittest
from types import SimpleNamespace

from python.demo_setup import (
    DemoConnectionConfig,
    discover_demo_symbols,
    is_demo_account,
    validate_demo_config,
    validate_demo_symbol_quote,
)


class DemoSetupTest(unittest.TestCase):
    def test_complete_demo_config_is_valid(self) -> None:
        config = DemoConnectionConfig(
            server="Exness-MT5Trial",
            login=123456,
        )
        valid, missing = validate_demo_config(config)
        self.assertTrue(valid)
        self.assertEqual(missing, ())

    def test_missing_expected_account_identity_is_reported(self) -> None:
        config = DemoConnectionConfig(
            server="",
            login=0,
        )
        valid, missing = validate_demo_config(config)
        self.assertFalse(valid)
        self.assertEqual(
            missing,
            ("MT5_SERVER", "MT5_LOGIN"),
        )

    def test_live_account_mode_is_rejected(self) -> None:
        self.assertTrue(is_demo_account(0, 0))
        self.assertFalse(is_demo_account(2, 0))

    def test_symbol_discovery_resolves_suffixes_and_configured_gold(self) -> None:
        class FakeSymbol:
            def __init__(self, name: str) -> None:
                self.name = name

        class FakeMT5:
            @staticmethod
            def symbols_get():
                return [
                    FakeSymbol("XAUUSDc"),
                    FakeSymbol("EURUSDm"),
                    FakeSymbol("GBPUSD.a"),
                ]

        resolved = discover_demo_symbols(
            FakeMT5(),
            {
                "XAUUSD": "",
                "EURUSD": "",
                "GBPUSD": "",
            },
        )
        self.assertEqual(resolved["XAUUSD"], "XAUUSDc")
        self.assertEqual(resolved["EURUSD"], "EURUSDm")
        self.assertEqual(resolved["GBPUSD"], "GBPUSD.a")

    def test_gold_discovery_uses_unsuffixed_symbol_when_c_suffix_is_absent(self) -> None:
        class FakeSymbol:
            def __init__(self, name: str) -> None:
                self.name = name

        class FakeMT5:
            @staticmethod
            def symbols_get():
                return [FakeSymbol("XAUUSD")]

        resolved = discover_demo_symbols(FakeMT5(), {"XAUUSD": ""})
        self.assertEqual(resolved["XAUUSD"], "XAUUSD")

    def test_quote_requires_tradable_visible_symbol_and_valid_fresh_prices(self) -> None:
        info = SimpleNamespace(visible=True, trade_mode=4)
        tick = SimpleNamespace(bid=1.1, ask=1.1001, time=1000, time_msc=0)
        valid, reason = validate_demo_symbol_quote(
            info,
            tick,
            now_epoch=1100,
            allowed_trade_modes=(1, 2, 4),
        )
        self.assertTrue(valid, reason)

    def test_stale_quote_is_rejected(self) -> None:
        info = SimpleNamespace(visible=True, trade_mode=4)
        tick = SimpleNamespace(bid=1.1, ask=1.1001, time=1000, time_msc=0)
        valid, reason = validate_demo_symbol_quote(
            info,
            tick,
            now_epoch=1400,
            allowed_trade_modes=(1, 2, 4),
        )
        self.assertFalse(valid)
        self.assertIn("stale", reason)

    def test_nontradable_symbol_is_rejected(self) -> None:
        info = SimpleNamespace(visible=True, trade_mode=3)
        tick = SimpleNamespace(bid=1.1, ask=1.1001, time=1100, time_msc=0)
        valid, reason = validate_demo_symbol_quote(
            info,
            tick,
            now_epoch=1100,
            allowed_trade_modes=(1, 2, 4),
        )
        self.assertFalse(valid)
        self.assertIn("permit new trades", reason)


if __name__ == "__main__":
    unittest.main()
