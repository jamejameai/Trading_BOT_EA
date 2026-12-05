import unittest

from python.analysis.market_data import SymbolSpec
from python.risk.portfolio_analysis import classify_symbol
from python.risk.risk_engine import (
    ExposureInput,
    calculate_lot_size,
    consecutive_loss_lock,
    normalize_lot,
    validate_daily_loss,
    validate_portfolio_risk,
    validate_take_profit,
)


def forex_spec() -> SymbolSpec:
    return SymbolSpec(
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


class RiskEngineTest(unittest.TestCase):
    def test_lot_size_uses_broker_tick_value(self) -> None:
        decision = calculate_lot_size(
            equity=1000.0,
            risk_percent=0.5,
            entry=1.10000,
            stop_loss=1.09990,
            direction="buy",
            spec=forex_spec(),
        )
        self.assertTrue(decision.accepted)
        self.assertEqual(decision.lots, 0.5)
        self.assertAlmostEqual(decision.estimated_monetary_risk, 5.0)

    def test_lot_size_is_clamped_to_lot_step_and_maximum(self) -> None:
        spec = forex_spec()
        self.assertEqual(normalize_lot(0.505, spec), 0.5)
        self.assertEqual(normalize_lot(0.009, spec), 0.0)
        self.assertEqual(normalize_lot(700.0, spec), 500.0)

    def test_buy_stop_must_be_below_entry(self) -> None:
        decision = calculate_lot_size(
            equity=1000.0,
            risk_percent=0.5,
            entry=1.10000,
            stop_loss=1.10010,
            direction="buy",
            spec=forex_spec(),
        )
        self.assertFalse(decision.accepted)
        self.assertIn("below entry", decision.reason)

    def test_sell_stop_must_be_above_entry(self) -> None:
        decision = calculate_lot_size(
            equity=1000.0,
            risk_percent=0.5,
            entry=1.10000,
            stop_loss=1.09990,
            direction="sell",
            spec=forex_spec(),
        )
        self.assertFalse(decision.accepted)
        self.assertIn("above entry", decision.reason)

    def test_take_profit_must_reach_one_to_two_risk_reward(self) -> None:
        accepted, rr, reason = validate_take_profit(
            "buy",
            entry=1.10000,
            stop_loss=1.09900,
            take_profit=1.10200,
        )
        self.assertTrue(accepted)
        self.assertAlmostEqual(rr, 2.0)

        accepted, rr, reason = validate_take_profit(
            "buy",
            entry=1.10000,
            stop_loss=1.09900,
            take_profit=1.10150,
        )
        self.assertFalse(accepted)
        self.assertLess(rr, 2.0)
        self.assertIn("below minimum", reason)

    def test_portfolio_combined_risk_is_capped_at_one_percent(self) -> None:
        open_positions = (
            ExposureInput("EURUSD", "buy", 5.0, "usd_long"),
            ExposureInput("GBPUSD", "sell", 5.0, "usd_long"),
        )
        accepted, percent, reason = validate_portfolio_risk(
            proposed_risk=3.0,
            open_positions=open_positions,
            equity=1000.0,
            maximum_combined_risk_percent=1.0,
        )
        self.assertFalse(accepted)
        self.assertAlmostEqual(percent, 1.3)
        self.assertIn("exceeds", reason)

    def test_portfolio_limit_rejects_combined_excess(self) -> None:
        open_positions = (
            ExposureInput("EURUSD", "buy", 5.0, "usd_long"),
            ExposureInput("GBPUSD", "sell", 5.0, "usd_long"),
        )
        accepted, percent, reason = validate_portfolio_risk(
            proposed_risk=1.0,
            open_positions=open_positions,
            equity=1000.0,
            maximum_combined_risk_percent=1.0,
        )
        self.assertFalse(accepted)
        self.assertGreater(percent, 1.0)

    def test_daily_loss_gate_reaches_two_percent(self) -> None:
        accepted, percent, reason = validate_daily_loss(
            realized_pnl=-10.0,
            floating_pnl=-10.0,
            equity=1000.0,
        )
        self.assertFalse(accepted)
        self.assertEqual(percent, 2.0)
        self.assertIn("limit", reason)

    def test_consecutive_loss_gate_locks_after_two_losses(self) -> None:
        accepted, reason = consecutive_loss_lock(1)
        self.assertTrue(accepted)

        accepted, reason = consecutive_loss_lock(2)
        self.assertFalse(accepted)
        self.assertIn("protection", reason)

    def test_symbol_correlation_classification(self) -> None:
        self.assertEqual(classify_symbol("XAUUSDc"), "gold")
        self.assertEqual(classify_symbol("EURUSD"), "usd_long")
        self.assertEqual(classify_symbol("GBPUSD.a"), "usd_long")


if __name__ == "__main__":
    unittest.main()
