import sys
import unittest
from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from unittest.mock import patch

from python.analysis.market_data import (
    Candle,
    SymbolSpec,
    resolve_broker_symbol,
    validate_closed_candles,
)
from python.analysis.market_data import Timeframe
from python.analysis.mt5_market_data import MT5ConnectionError, MT5MarketDataProvider


def candle(
    minute: int,
    open_: float = 100.0,
    high: float = 101.0,
    low: float = 99.0,
    close: float = 100.5,
) -> Candle:
    return Candle(
        time=datetime(2026, 1, 1) + timedelta(minutes=minute),
        open=open_,
        high=high,
        low=low,
        close=close,
        tick_volume=100,
        spread=10,
    )


class MarketDataTest(unittest.TestCase):
    def test_closed_candles_must_be_chronological(self) -> None:
        candles = validate_closed_candles([candle(1), candle(2)])
        self.assertEqual(len(candles), 2)

        with self.assertRaises(ValueError):
            validate_closed_candles([candle(2), candle(1)])

    def test_invalid_ohlc_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            candle(1, high=99.0).validate()

    def test_empty_candle_set_is_rejected_by_default(self) -> None:
        with self.assertRaises(ValueError):
            validate_closed_candles([])

    def test_empty_candle_set_can_be_explicitly_allowed(self) -> None:
        self.assertEqual(validate_closed_candles([], allow_empty=True), [])

    def test_gold_symbol_preserves_c_suffix(self) -> None:
        resolved = resolve_broker_symbol("XAUUSD", ["EURUSD", "XAUUSDc"])
        self.assertEqual(resolved, "XAUUSDc")

    def test_known_gold_suffix_is_preferred_over_unsuffixed_symbol(self) -> None:
        resolved = resolve_broker_symbol("XAUUSD", ["XAUUSD", "XAUUSDc"])
        self.assertEqual(resolved, "XAUUSDc")

    def test_forex_suffix_is_discovered_when_no_exact_symbol_exists(self) -> None:
        resolved = resolve_broker_symbol("EURUSD", ["EURUSDm"])
        self.assertEqual(resolved, "EURUSDm")

    def test_ambiguous_suffixes_are_rejected(self) -> None:
        with self.assertRaises(LookupError):
            resolve_broker_symbol("EURUSD", ["EURUSDm", "EURUSDc"])

    def test_exact_forex_symbol_is_preferred(self) -> None:
        resolved = resolve_broker_symbol("EURUSD", ["EURUSDm", "EURUSD"])
        self.assertEqual(resolved, "EURUSD")

    def test_configured_symbol_is_authoritative(self) -> None:
        resolved = resolve_broker_symbol(
            "EURUSD",
            ["EURUSD", "EURUSDm"],
            configured_symbol="EURUSDm",
        )
        self.assertEqual(resolved, "EURUSDm")

    def test_missing_configured_symbol_is_rejected(self) -> None:
        with self.assertRaises(LookupError):
            resolve_broker_symbol(
                "GBPUSD",
                ["GBPUSD"],
                configured_symbol="GBPUSDm",
            )

    def test_symbol_spec_rejects_invalid_lots(self) -> None:
        spec = SymbolSpec(
            name="EURUSD",
            digits=5,
            point=0.00001,
            tick_size=0.00001,
            tick_value=1.0,
            contract_size=100000.0,
            minimum_lot=0.01,
            maximum_lot=500.0,
            lot_step=0.01,
            stop_level=20,
            freeze_level=0,
            trade_execution=0,
        )
        spec.validate()
        with self.assertRaises(ValueError):
            SymbolSpec(
                name="EURUSD",
                digits=5,
                point=0.00001,
                tick_size=0.00001,
                tick_value=1.0,
                contract_size=100000.0,
                minimum_lot=1.0,
                maximum_lot=0.5,
                lot_step=0.01,
                stop_level=20,
                freeze_level=0,
                trade_execution=0,
            ).validate()

    def test_mt5_candles_are_returned_with_utc_timestamps(self) -> None:
        class FakeMT5:
            @staticmethod
            def copy_rates_from_pos(symbol, timeframe, start, count):
                return [
                    {
                        "time": 1767225600,
                        "open": 100.0,
                        "high": 101.0,
                        "low": 99.0,
                        "close": 100.5,
                        "tick_volume": 10,
                        "spread": 2,
                        "real_volume": 0,
                    },
                    {
                        "time": 1767225660,
                        "open": 100.5,
                        "high": 102.0,
                        "low": 100.0,
                        "close": 101.5,
                        "tick_volume": 12,
                        "spread": 2,
                        "real_volume": 0,
                    },
                ]

        provider = MT5MarketDataProvider(
            expected_server="demo",
            expected_login=123456,
        )
        provider._mt5 = FakeMT5()
        candles = provider.get_closed_candles("EURUSD", Timeframe.M1, 2)
        self.assertEqual(candles[0].time.tzinfo, timezone.utc)

    def test_mt5_provider_attaches_without_credentials_and_verifies_demo(self) -> None:
        class FakeMT5:
            ACCOUNT_TRADE_MODE_DEMO = 0

            def __init__(self) -> None:
                self.initialize_arguments = None
                self.shutdown_called = False

            def initialize(self, *args, **kwargs):
                self.initialize_arguments = (args, kwargs)
                return True

            @staticmethod
            def account_info():
                return SimpleNamespace(
                    trade_mode=0,
                    server="demo",
                    login=123456,
                )

            def shutdown(self):
                self.shutdown_called = True

        fake_mt5 = FakeMT5()
        provider = MT5MarketDataProvider(
            expected_server="demo",
            expected_login=123456,
        )
        with (
            patch("python.analysis.mt5_market_data.platform.system", return_value="Windows"),
            patch.dict(sys.modules, {"MetaTrader5": fake_mt5}),
        ):
            self.assertTrue(provider.initialize())
        self.assertEqual(fake_mt5.initialize_arguments, ((), {}))
        provider.shutdown()

    def test_mt5_provider_shuts_down_and_refuses_live_account(self) -> None:
        class FakeMT5:
            ACCOUNT_TRADE_MODE_DEMO = 0

            def __init__(self) -> None:
                self.shutdown_called = False

            @staticmethod
            def initialize():
                return True

            @staticmethod
            def account_info():
                return SimpleNamespace(
                    trade_mode=2,
                    server="live",
                    login=123456,
                )

            def shutdown(self):
                self.shutdown_called = True

        fake_mt5 = FakeMT5()
        provider = MT5MarketDataProvider(
            expected_server="demo",
            expected_login=123456,
        )
        with (
            patch("python.analysis.mt5_market_data.platform.system", return_value="Windows"),
            patch.dict(sys.modules, {"MetaTrader5": fake_mt5}),
        ):
            with self.assertRaises(MT5ConnectionError):
                provider.initialize()
        self.assertTrue(fake_mt5.shutdown_called)

    def test_mt5_provider_rejects_mismatched_demo_identity(self) -> None:
        class FakeMT5:
            ACCOUNT_TRADE_MODE_DEMO = 0

            def __init__(self) -> None:
                self.shutdown_called = False

            @staticmethod
            def initialize():
                return True

            @staticmethod
            def account_info():
                return SimpleNamespace(
                    trade_mode=0,
                    server="different-demo",
                    login=999999,
                )

            def shutdown(self):
                self.shutdown_called = True

        fake_mt5 = FakeMT5()
        provider = MT5MarketDataProvider(
            expected_server="demo",
            expected_login=123456,
        )
        with (
            patch("python.analysis.mt5_market_data.platform.system", return_value="Windows"),
            patch.dict(sys.modules, {"MetaTrader5": fake_mt5}),
        ):
            with self.assertRaises(MT5ConnectionError):
                provider.initialize()
        self.assertTrue(fake_mt5.shutdown_called)


if __name__ == "__main__":
    unittest.main()
