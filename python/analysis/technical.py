"""Simple closed-candle technical evidence."""

from __future__ import annotations

from dataclasses import dataclass

from .market_data import Candle


@dataclass(frozen=True)
class TechnicalState:
    ema20: float | None
    ema50: float | None
    ema200: float | None
    atr14: float | None
    bullish_alignment: bool
    bearish_alignment: bool
    missing: tuple[str, ...]


def ema(values: list[float], period: int) -> float | None:
    if period < 1 or len(values) < period:
        return None
    multiplier = 2.0 / (period + 1.0)
    value = sum(values[:period]) / period
    for close in values[period:]:
        value = (close - value) * multiplier + value
    return value


def atr(candles: list[Candle], period: int = 14) -> float | None:
    if period < 1 or len(candles) < period + 1:
        return None
    true_ranges: list[float] = []
    for index in range(1, len(candles)):
        current = candles[index]
        previous = candles[index - 1]
        true_ranges.append(
            max(
                current.high - current.low,
                abs(current.high - previous.close),
                abs(current.low - previous.close),
            )
        )
    return sum(true_ranges[-period:]) / period


def analyze_technical(candles: list[Candle]) -> TechnicalState:
    closes = [candle.close for candle in candles]
    ema20 = ema(closes, 20)
    ema50 = ema(closes, 50)
    ema200 = ema(closes, 200)
    atr14 = atr(candles, 14)

    bullish = (
        ema20 is not None
        and ema50 is not None
        and ema200 is not None
        and ema20 > ema50 > ema200
    )
    bearish = (
        ema20 is not None
        and ema50 is not None
        and ema200 is not None
        and ema20 < ema50 < ema200
    )

    missing: list[str] = []
    if ema20 is None:
        missing.append("EMA 20")
    if ema50 is None:
        missing.append("EMA 50")
    if ema200 is None:
        missing.append("EMA 200")
    if atr14 is None:
        missing.append("ATR 14")

    return TechnicalState(
        ema20,
        ema50,
        ema200,
        atr14,
        bullish,
        bearish,
        tuple(missing),
    )
