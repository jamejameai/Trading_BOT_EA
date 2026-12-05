"""Market-regime classification."""

from __future__ import annotations

from dataclasses import dataclass
from enum import Enum

from .market_data import Candle
from .technical import analyze_technical


class MarketRegime(str, Enum):
    STRONG_BULLISH = "strong_bullish"
    STRONG_BEARISH = "strong_bearish"
    RANGING = "ranging"
    HIGH_VOLATILITY = "high_volatility"
    LOW_VOLATILITY = "low_volatility"
    UNCERTAIN = "uncertain"


@dataclass(frozen=True)
class RegimeState:
    regime: MarketRegime
    atr: float | None
    reason: tuple[str, ...]


def classify_regime(candles: list[Candle]) -> RegimeState:
    technical = analyze_technical(candles)
    if technical.ema20 is None or technical.ema50 is None or technical.atr14 is None:
        return RegimeState(
            MarketRegime.UNCERTAIN,
            technical.atr14,
            ("insufficient data for regime classification",),
        )

    atr = technical.atr14
    recent_close_range = max(c.close for c in candles[-14:]) - min(
        c.close for c in candles[-14:]
    )
    if technical.bullish_alignment:
        regime = MarketRegime.STRONG_BULLISH
        reason = ("EMA 20/50/200 bullish alignment",)
    elif technical.bearish_alignment:
        regime = MarketRegime.STRONG_BEARISH
        reason = ("EMA 20/50/200 bearish alignment",)
    elif recent_close_range <= atr:
        regime = MarketRegime.LOW_VOLATILITY
        reason = ("close range within one ATR",)
    elif recent_close_range >= atr * 3.0:
        regime = MarketRegime.HIGH_VOLATILITY
        reason = ("close range exceeds three ATR",)
    else:
        regime = MarketRegime.RANGING
        reason = ("no strong trend alignment",)

    return RegimeState(regime, atr, reason)
