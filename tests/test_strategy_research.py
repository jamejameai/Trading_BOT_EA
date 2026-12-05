import unittest
from datetime import datetime, timedelta
from types import SimpleNamespace
from unittest.mock import patch

from python.analysis.market_data import Candle
from python.analysis.market_regime import MarketRegime
from python.analysis.market_structure import analyze_market_structure
from python.analysis.market_structure import StructureDirection
from python.analysis.market_regime import classify_regime
from python.analysis.smart_money import detect_fair_value_gap, detect_liquidity_sweep
from python.analysis.technical import atr, ema
from python.intelligence.signal_scorer import score_signal
from python.intelligence.strategy_selector import (
    confirm_multi_timeframe_alignment,
    has_directional_confirmation,
    select_scalp_strategy,
    select_strategy,
)


def candle(index: int, close: float) -> Candle:
    timestamp = datetime(2026, 1, 1) + timedelta(minutes=index)
    return Candle(
        time=timestamp,
        open=close - 0.2,
        high=close + 0.5,
        low=close - 0.5,
        close=close,
        tick_volume=100,
        spread=10,
    )


def upward_series(count: int = 250) -> list[Candle]:
    return [candle(index, 100.0 + index * 0.1) for index in range(count)]


class StrategyResearchTest(unittest.TestCase):
    def test_score_rejects_below_85(self) -> None:
        result = score_signal(
            market_structure=20,
            smart_money=20,
            technical_confirmation=20,
            timeframe_alignment=15,
            market_conditions=5,
        )
        self.assertFalse(result.accepted)
        self.assertEqual(result.total, 80)

    def test_score_accepts_85(self) -> None:
        result = score_signal(
            market_structure=25,
            smart_money=25,
            technical_confirmation=20,
            timeframe_alignment=10,
            market_conditions=5,
        )
        self.assertTrue(result.accepted)
        self.assertEqual(result.total, 85)

    def test_score_category_limits_are_enforced(self) -> None:
        with self.assertRaises(ValueError):
            score_signal(
                market_structure=26,
                smart_money=20,
                technical_confirmation=20,
                timeframe_alignment=10,
                market_conditions=5,
            )

    def test_insufficient_data_never_forces_trade(self) -> None:
        proposal = select_strategy(upward_series(10))
        self.assertFalse(proposal.accepted)
        self.assertIsNone(proposal.direction)
        self.assertEqual(proposal.strategy, "no_trade")

    def test_strategy_requires_explicit_complete_multi_timeframe_data(self) -> None:
        aligned, missing = confirm_multi_timeframe_alignment("buy", None)
        self.assertFalse(aligned)
        self.assertIn("D1/H4/H1/M15 closed-candle alignment", missing)

    def test_multi_timeframe_confirmation_requires_200_closed_candles(self) -> None:
        context = {
            "D1": upward_series(250),
            "H4": upward_series(250),
            "H1": upward_series(250),
            "M15": upward_series(199),
        }
        aligned, missing = confirm_multi_timeframe_alignment("buy", context)
        self.assertFalse(aligned)
        self.assertIn("at least 200 closed M15 candles", missing)

    def test_multi_timeframe_confirmation_requires_all_contexts(self) -> None:
        context = {
            timeframe: upward_series(250)
            for timeframe in ("D1", "H4", "H1", "M15")
        }
        aligned, evidence = confirm_multi_timeframe_alignment("buy", context)
        self.assertTrue(aligned)
        self.assertEqual(len(evidence), 4)

    def test_scalp_strategy_requires_m5_and_higher_timeframe_alignment(self) -> None:
        context = {
            timeframe: upward_series(250)
            for timeframe in ("D1", "H4", "H1", "M15")
        }
        with (
            patch(
                "python.intelligence.strategy_selector.analyze_market_structure",
                return_value=SimpleNamespace(
                    direction=StructureDirection.BULLISH,
                    swing_high=110.0,
                    swing_low=99.0,
                    bos=True,
                ),
            ),
            patch(
                "python.intelligence.strategy_selector.analyze_smart_money",
                return_value=SimpleNamespace(
                    bullish_fvg=True,
                    bearish_fvg=False,
                    discount=True,
                    premium=False,
                    liquidity_sweep_buy=False,
                    liquidity_sweep_sell=False,
                ),
            ),
            patch(
                "python.intelligence.strategy_selector.analyze_technical",
                return_value=SimpleNamespace(
                    bullish_alignment=True,
                    bearish_alignment=False,
                ),
            ),
            patch(
                "python.intelligence.strategy_selector.analyze_price_action",
                return_value=SimpleNamespace(
                    bullish_engulfing=True,
                    bullish_rejection=False,
                    bearish_engulfing=False,
                    bearish_rejection=False,
                ),
            ),
            patch(
                "python.intelligence.strategy_selector.classify_regime",
                return_value=SimpleNamespace(
                    regime=MarketRegime.STRONG_BULLISH
                ),
            ),
        ):
            proposal = select_scalp_strategy(
                upward_series(250),
                timeframe_candles=context,
            )

        self.assertEqual(proposal.strategy, "m1_scalp")
        self.assertFalse(proposal.accepted)
        self.assertIn("at least 200 closed M5 candles", proposal.missing)

    def test_scalp_strategy_accepts_only_with_m5_context_present(self) -> None:
        context = {
            timeframe: upward_series(250)
            for timeframe in ("D1", "H4", "H1", "M15", "M5")
        }

        aligned, evidence = confirm_multi_timeframe_alignment(
            "buy",
            context,
            required_timeframes=("D1", "H4", "H1", "M15", "M5"),
        )

        self.assertTrue(aligned)
        self.assertEqual(len(evidence), 5)

    def test_missing_candle_confirmation_blocks_high_scoring_proposal(self) -> None:
        structure = SimpleNamespace(
            direction=StructureDirection.BULLISH,
            bos=True,
        )
        smart_money = SimpleNamespace(
            bullish_fvg=True,
            bearish_fvg=False,
            discount=True,
            premium=False,
            liquidity_sweep_buy=False,
            liquidity_sweep_sell=False,
        )
        technical = SimpleNamespace(
            bullish_alignment=True,
            bearish_alignment=False,
        )
        price_action = SimpleNamespace(
            bullish_engulfing=False,
            bullish_rejection=False,
            bearish_engulfing=False,
            bearish_rejection=False,
        )
        regime = SimpleNamespace(regime=MarketRegime.STRONG_BULLISH)

        with (
            patch(
                "python.intelligence.strategy_selector.analyze_market_structure",
                return_value=structure,
            ),
            patch(
                "python.intelligence.strategy_selector.analyze_smart_money",
                return_value=smart_money,
            ),
            patch(
                "python.intelligence.strategy_selector.analyze_technical",
                return_value=technical,
            ),
            patch(
                "python.intelligence.strategy_selector.analyze_price_action",
                return_value=price_action,
            ),
            patch(
                "python.intelligence.strategy_selector.classify_regime",
                return_value=regime,
            ),
            patch(
                "python.intelligence.strategy_selector.confirm_multi_timeframe_alignment",
                return_value=(True, ("D1", "H4", "H1", "M15")),
            ),
        ):
            proposal = select_strategy(upward_series(250))

        self.assertEqual(proposal.score, 100)
        self.assertFalse(proposal.accepted)
        self.assertIn(
            "buy candle or liquidity confirmation",
            proposal.missing,
        )

    def test_sweeping_sell_side_liquidity_confirms_buy_not_buy_side(self) -> None:
        no_price_action = SimpleNamespace(
            bullish_engulfing=False,
            bullish_rejection=False,
            bearish_engulfing=False,
            bearish_rejection=False,
        )
        buy_side_sweep = SimpleNamespace(
            liquidity_sweep_buy=True,
            liquidity_sweep_sell=False,
        )
        sell_side_sweep = SimpleNamespace(
            liquidity_sweep_buy=False,
            liquidity_sweep_sell=True,
        )
        self.assertFalse(
            has_directional_confirmation("buy", no_price_action, buy_side_sweep)
        )
        self.assertTrue(
            has_directional_confirmation("buy", no_price_action, sell_side_sweep)
        )

    def test_sweeping_buy_side_liquidity_confirms_sell_not_sell_side(self) -> None:
        no_price_action = SimpleNamespace(
            bullish_engulfing=False,
            bullish_rejection=False,
            bearish_engulfing=False,
            bearish_rejection=False,
        )
        buy_side_sweep = SimpleNamespace(
            liquidity_sweep_buy=True,
            liquidity_sweep_sell=False,
        )
        sell_side_sweep = SimpleNamespace(
            liquidity_sweep_buy=False,
            liquidity_sweep_sell=True,
        )
        self.assertTrue(
            has_directional_confirmation("sell", no_price_action, buy_side_sweep)
        )
        self.assertFalse(
            has_directional_confirmation("sell", no_price_action, sell_side_sweep)
        )

    def test_bullish_fair_value_gap_definition(self) -> None:
        candles = [
            Candle(
                datetime(2026, 1, 1), 100, 100.5, 99.5, 100.2, 100, 10
            ),
            Candle(
                datetime(2026, 1, 1, 0, 1),
                100.2,
                101.0,
                100.0,
                100.8,
                100,
                10,
            ),
            Candle(
                datetime(2026, 1, 1, 0, 2),
                101.0,
                102.0,
                101.2,
                101.8,
                100,
                10,
            ),
        ]
        bullish, bearish = detect_fair_value_gap(candles)
        self.assertTrue(bullish)
        self.assertFalse(bearish)

    def test_liquidity_sweep_requires_close_back_inside(self) -> None:
        candles = upward_series(5)
        candles[-1] = Candle(
            candles[-1].time,
            candles[-1].open,
            105.0,
            candles[-1].low,
            100.8,
            100,
            10,
        )
        buy_sweep, sell_sweep = detect_liquidity_sweep(candles, strength=2)
        self.assertTrue(buy_sweep)
        self.assertFalse(sell_sweep)

        candles[-1] = Candle(
            candles[-1].time,
            candles[-1].open,
            candles[-1].high,
            candles[-1].low,
            106.0,
            100,
            10,
        )
        buy_sweep, sell_sweep = detect_liquidity_sweep(candles, strength=2)
        self.assertFalse(buy_sweep)
        self.assertFalse(sell_sweep)

    def test_ema_and_atr_require_sufficient_history(self) -> None:
        closes = [100.0 + index for index in range(10)]
        self.assertIsNone(ema(closes, 20))
        self.assertIsNone(atr(upward_series(10), 14))

    def test_bullish_structure_can_be_detected(self) -> None:
        candles: list[Candle] = []
        for index in range(30):
            if index == 5:
                close = 104.0
            elif index < 5:
                close = 100.0 + index * 0.5
            elif index < 10:
                close = 104.0 - (index - 5) * 0.5
            else:
                close = 102.0 + (index - 10) * 0.5
            candles.append(candle(index, close))
        state = analyze_market_structure(candles, strength=2)
        self.assertIsNotNone(state.swing_high)
        self.assertFalse(state.choch)

    def test_regime_is_uncertain_for_insufficient_history(self) -> None:
        state = classify_regime(upward_series(10))
        self.assertEqual(state.regime.value, "uncertain")


if __name__ == "__main__":
    unittest.main()
