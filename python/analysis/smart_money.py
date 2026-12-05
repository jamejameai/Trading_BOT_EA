"""Testable Smart Money Concepts on closed-candle data."""

from __future__ import annotations

from dataclasses import dataclass

from .market_data import Candle


@dataclass(frozen=True)
class SmartMoneyState:
    bullish_fvg: bool
    bearish_fvg: bool
    liquidity_sweep_buy: bool
    liquidity_sweep_sell: bool
    premium: bool
    discount: bool
    missing: tuple[str, ...]


def detect_fair_value_gap(candles: list[Candle]) -> tuple[bool, bool]:
    if len(candles) < 3:
        return False, False
    left = candles[-3]
    right = candles[-1]
    bullish = left.high < right.low
    bearish = left.low > right.high
    return bullish, bearish


def detect_liquidity_sweep(
    candles: list[Candle],
    strength: int = 2,
) -> tuple[bool, bool]:
    """Return (buy-side-high sweep, sell-side-low sweep), not trade direction."""
    if len(candles) < strength + 3:
        return False, False
    prior = candles[-(strength + 2):-1]
    current = candles[-1]
    prior_high = max(c.high for c in prior)
    prior_low = min(c.low for c in prior)
    buy_sweep = current.high > prior_high and current.close <= prior_high
    sell_sweep = current.low < prior_low and current.close >= prior_low
    return buy_sweep, sell_sweep


def analyze_smart_money(
    candles: list[Candle],
    strength: int = 2,
) -> SmartMoneyState:
    bullish_fvg, bearish_fvg = detect_fair_value_gap(candles)
    buy_sweep, sell_sweep = detect_liquidity_sweep(candles, strength)

    if len(candles) < 2:
        premium = False
        discount = False
    else:
        recent_high = max(c.high for c in candles[-20:])
        recent_low = min(c.low for c in candles[-20:])
        midpoint = (recent_high + recent_low) / 2.0
        current = candles[-1].close
        premium = current > midpoint
        discount = current <= midpoint

    missing: list[str] = []
    if not (bullish_fvg or bearish_fvg):
        missing.append("fair value gap")
    if not (buy_sweep or sell_sweep):
        missing.append("liquidity sweep")

    return SmartMoneyState(
        bullish_fvg,
        bearish_fvg,
        buy_sweep,
        sell_sweep,
        premium,
        discount,
        tuple(missing),
    )
