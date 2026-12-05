"""Correlation-aware portfolio exposure analysis."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class CorrelationBucket:
    name: str
    symbols: tuple[str, ...]


def classify_symbol(symbol: str) -> str:
    upper = symbol.upper()
    if upper.startswith("EUR"):
        return "usd_long"
    if upper.startswith("GBP"):
        return "usd_long"
    if upper.startswith("XAU"):
        return "gold"
    return "other"
