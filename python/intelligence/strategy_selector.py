"""Strategy selection for research only; it never creates executable orders."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Mapping

from ..analysis.market_data import Candle, validate_closed_candles
from ..analysis.market_regime import MarketRegime, classify_regime
from ..analysis.market_structure import StructureDirection, analyze_market_structure
from ..analysis.price_action import analyze_price_action
from ..analysis.smart_money import analyze_smart_money
from ..analysis.technical import analyze_technical
from .signal_scorer import score_signal


DEFAULT_REQUIRED_TIMEFRAMES = ("D1", "H4", "H1", "M15")
SCALP_REQUIRED_TIMEFRAMES = ("D1", "H4", "H1", "M15", "M5")


@dataclass(frozen=True)
class StrategyProposal:
    direction: str | None
    strategy: str
    score: int
    accepted: bool
    reasons: tuple[str, ...]
    missing: tuple[str, ...]
    invalidation: tuple[str, ...]


def has_directional_confirmation(
    direction: str | None,
    price_action,
    smart_money,
) -> bool:
    if direction == "buy":
        return (
            price_action.bullish_engulfing
            or price_action.bullish_rejection
            or smart_money.liquidity_sweep_sell
        )
    if direction == "sell":
        return (
            price_action.bearish_engulfing
            or price_action.bearish_rejection
            or smart_money.liquidity_sweep_buy
        )
    return False


def confirm_multi_timeframe_alignment(
    direction: str | None,
    timeframe_candles: Mapping[str, list[Candle]] | None,
    *,
    required_timeframes: tuple[str, ...] = DEFAULT_REQUIRED_TIMEFRAMES,
) -> tuple[bool, tuple[str, ...]]:
    if direction not in ("buy", "sell") or timeframe_candles is None:
        return False, (
            f"{'/'.join(required_timeframes)} closed-candle alignment",
        )

    for timeframe in required_timeframes:
        candles = timeframe_candles.get(timeframe)
        if candles is None or len(candles) < 200:
            return False, (f"at least 200 closed {timeframe} candles",)
        validate_closed_candles(candles)
        technical = analyze_technical(candles)
        aligned = (
            technical.bullish_alignment
            if direction == "buy"
            else technical.bearish_alignment
        )
        if not aligned:
            return False, (f"{timeframe} {direction} EMA alignment",)

    return True, tuple(f"{timeframe} alignment" for timeframe in required_timeframes)


def select_strategy(
    candles: list[Candle],
    *,
    timeframe_candles: Mapping[str, list[Candle]] | None = None,
    required_timeframes: tuple[str, ...] = DEFAULT_REQUIRED_TIMEFRAMES,
    strategy_name: str = "structure_confirmation",
) -> StrategyProposal:
    if len(candles) < 20:
        return StrategyProposal(
            None,
            "no_trade",
            0,
            False,
            ("insufficient confirmed candles",),
            ("at least 20 closed candles",),
            ("none",),
        )

    structure = analyze_market_structure(candles)
    smart_money = analyze_smart_money(candles)
    technical = analyze_technical(candles)
    price_action = analyze_price_action(candles)
    regime = classify_regime(candles)

    direction: str | None = None
    if structure.direction == StructureDirection.BULLISH and technical.bullish_alignment:
        direction = "buy"
    elif structure.direction == StructureDirection.BEARISH and technical.bearish_alignment:
        direction = "sell"

    satisfied: list[str] = []
    missing: list[str] = []

    market_structure_score = 25 if structure.bos else 0
    if structure.bos:
        satisfied.append("break of structure")
    else:
        missing.append("break of structure")

    smart_money_score = 0
    if direction == "buy" and smart_money.bullish_fvg:
        smart_money_score += 15
        satisfied.append("bullish fair value gap")
    elif direction == "sell" and smart_money.bearish_fvg:
        smart_money_score += 15
        satisfied.append("bearish fair value gap")
    else:
        missing.append("directional fair value gap")

    if direction == "buy" and smart_money.discount:
        smart_money_score += 10
        satisfied.append("discount zone")
    elif direction == "sell" and smart_money.premium:
        smart_money_score += 10
        satisfied.append("premium zone")
    else:
        missing.append("premium/discount zone")

    technical_score = 0
    if direction == "buy" and technical.bullish_alignment:
        technical_score += 20
        satisfied.append("bullish EMA 20/50/200 alignment")
    elif direction == "sell" and technical.bearish_alignment:
        technical_score += 20
        satisfied.append("bearish EMA 20/50/200 alignment")
    else:
        missing.append("directional EMA alignment")

    timeframe_alignment_score = 0
    if direction is not None:
        timeframe_aligned, timeframe_evidence = confirm_multi_timeframe_alignment(
            direction,
            timeframe_candles,
            required_timeframes=required_timeframes,
        )
        if timeframe_aligned:
            timeframe_alignment_score = 20
            satisfied.extend(timeframe_evidence)
        else:
            missing.extend(timeframe_evidence)
    else:
        missing.append("directional market structure")

    market_conditions_score = 0
    if direction == "buy" and regime.regime in (
        MarketRegime.STRONG_BULLISH,
        MarketRegime.LOW_VOLATILITY,
    ):
        market_conditions_score = 10
        satisfied.append("suitable bullish market conditions")
    elif direction == "sell" and regime.regime in (
        MarketRegime.STRONG_BEARISH,
        MarketRegime.LOW_VOLATILITY,
    ):
        market_conditions_score = 10
        satisfied.append("suitable bearish market conditions")
    else:
        missing.append("suitable stable market conditions")

    directional_confirmation = has_directional_confirmation(
        direction,
        price_action,
        smart_money,
    )
    if direction == "buy" and directional_confirmation:
        satisfied.append("buy candle or liquidity confirmation")
    elif direction == "buy":
        missing.append("buy candle or liquidity confirmation")
    if direction == "sell" and directional_confirmation:
        satisfied.append("sell candle or liquidity confirmation")
    elif direction == "sell":
        missing.append("sell candle or liquidity confirmation")

    score = score_signal(
        market_structure=market_structure_score,
        smart_money=smart_money_score,
        technical_confirmation=technical_score,
        timeframe_alignment=timeframe_alignment_score,
        market_conditions=market_conditions_score,
        satisfied=satisfied,
        missing=missing,
    )

    invalidation = (
        ("closure back through the latest swing high",)
        if direction == "buy"
        else ("closure back through the latest swing low",)
        if direction == "sell"
        else ("no directional structure",)
    )

    return StrategyProposal(
        direction=direction,
        strategy=strategy_name,
        score=score.total,
        accepted=score.accepted and directional_confirmation,
        reasons=score.satisfied,
        missing=score.missing,
        invalidation=invalidation,
    )


def select_scalp_strategy(
    candles: list[Candle],
    *,
    timeframe_candles: Mapping[str, list[Candle]] | None = None,
) -> StrategyProposal:
    return select_strategy(
        candles,
        timeframe_candles=timeframe_candles,
        required_timeframes=SCALP_REQUIRED_TIMEFRAMES,
        strategy_name="m1_scalp",
    )
