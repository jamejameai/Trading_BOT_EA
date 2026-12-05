"""Objective market-structure analysis on confirmed closed candles."""

from __future__ import annotations

from dataclasses import dataclass
from enum import Enum

from .market_data import Candle


class StructureDirection(str, Enum):
    BULLISH = "bullish"
    BEARISH = "bearish"
    RANGING = "ranging"


@dataclass(frozen=True)
class StructureState:
    direction: StructureDirection
    swing_high: float | None
    swing_low: float | None
    bos: bool
    choch: bool
    missing: tuple[str, ...]


def find_swing_points(
    candles: list[Candle],
    strength: int = 2,
) -> tuple[list[tuple[int, float]], list[tuple[int, float]]]:
    if strength < 1:
        raise ValueError("Swing strength must be at least 1")
    highs: list[tuple[int, float]] = []
    lows: list[tuple[int, float]] = []
    for index in range(strength, len(candles) - strength):
        left_high = candles[index - strength:index]
        right_high = candles[index + 1:index + strength + 1]
        if candles[index].high > max(c.high for c in left_high + right_high):
            highs.append((index, candles[index].high))
        left_low = candles[index - strength:index]
        right_low = candles[index + 1:index + strength + 1]
        if candles[index].low < min(c.low for c in left_low + right_low):
            lows.append((index, candles[index].low))
    return highs, lows


def analyze_market_structure(
    candles: list[Candle],
    strength: int = 2,
) -> StructureState:
    if len(candles) < (strength * 2 + 3):
        return StructureState(
            StructureDirection.RANGING,
            None,
            None,
            False,
            False,
            ("insufficient closed candles",),
        )

    highs, lows = find_swing_points(candles, strength)
    swing_high = highs[-1][1] if highs else None
    swing_low = lows[-1][1] if lows else None
    current = candles[-1]

    bullish_bos = swing_high is not None and current.close > swing_high
    bearish_bos = swing_low is not None and current.close < swing_low
    bos = bullish_bos or bearish_bos

    if len(candles) >= 4:
        prior = candles[-4]
        choch = (
            prior.close <= current.close
            and swing_low is not None
            and prior.close < swing_low
            and current.close > swing_low
        ) or (
            prior.close >= current.close
            and swing_high is not None
            and prior.close > swing_high
            and current.close < swing_high
        )
    else:
        choch = False

    if bullish_bos:
        direction = StructureDirection.BULLISH
    elif bearish_bos:
        direction = StructureDirection.BEARISH
    else:
        direction = StructureDirection.RANGING

    missing: list[str] = []
    if swing_high is None:
        missing.append("swing high")
    if swing_low is None:
        missing.append("swing low")
    if not bos:
        missing.append("break of structure")

    return StructureState(direction, swing_high, swing_low, bos, choch, tuple(missing))
