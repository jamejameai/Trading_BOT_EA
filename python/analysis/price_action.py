"""Simple price-action evidence on confirmed candles."""

from __future__ import annotations

from dataclasses import dataclass

from .market_data import Candle


@dataclass(frozen=True)
class PriceActionState:
    bullish_engulfing: bool
    bearish_engulfing: bool
    bullish_rejection: bool
    bearish_rejection: bool
    missing: tuple[str, ...]


def analyze_price_action(candles: list[Candle]) -> PriceActionState:
    if len(candles) < 2:
        return PriceActionState(False, False, False, False, ("recent candles",))

    previous = candles[-2]
    current = candles[-1]
    bullish_engulfing = (
        previous.close < previous.open
        and current.close > current.open
        and current.open <= previous.close
        and current.close >= previous.open
    )
    bearish_engulfing = (
        previous.close > previous.open
        and current.close < current.open
        and current.open >= previous.close
        and current.close <= previous.open
    )

    bullish_rejection = (
        current.close > current.open
        and (current.open - current.low) >= (current.high - current.close) * 2.0
    )
    bearish_rejection = (
        current.close < current.open
        and (current.high - current.open) >= (current.close - current.low) * 2.0
    )

    missing: list[str] = []
    if not (bullish_engulfing or bullish_rejection or bearish_engulfing or bearish_rejection):
        missing.append("candlestick confirmation")

    return PriceActionState(
        bullish_engulfing,
        bearish_engulfing,
        bullish_rejection,
        bearish_rejection,
        tuple(missing),
    )
