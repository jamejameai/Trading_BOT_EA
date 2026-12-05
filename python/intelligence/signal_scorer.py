"""Transparent 100-point strategy signal scoring."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable


@dataclass(frozen=True)
class SignalScore:
    total: int
    market_structure: int
    smart_money: int
    technical_confirmation: int
    timeframe_alignment: int
    market_conditions: int
    satisfied: tuple[str, ...]
    missing: tuple[str, ...]
    accepted: bool


def score_signal(
    *,
    market_structure: int,
    smart_money: int,
    technical_confirmation: int,
    timeframe_alignment: int,
    market_conditions: int,
    satisfied: Iterable[str] = (),
    missing: Iterable[str] = (),
) -> SignalScore:
    category_limits = (
        ("market_structure", market_structure, 25),
        ("smart_money", smart_money, 25),
        ("technical_confirmation", technical_confirmation, 20),
        ("timeframe_alignment", timeframe_alignment, 20),
        ("market_conditions", market_conditions, 10),
    )
    for name, value, limit in category_limits:
        if value < 0 or value > limit:
            raise ValueError(f"{name} score must be from 0 to {limit}")

    total = (
        market_structure
        + smart_money
        + technical_confirmation
        + timeframe_alignment
        + market_conditions
    )
    return SignalScore(
        total=total,
        market_structure=market_structure,
        smart_money=smart_money,
        technical_confirmation=technical_confirmation,
        timeframe_alignment=timeframe_alignment,
        market_conditions=market_conditions,
        satisfied=tuple(satisfied),
        missing=tuple(missing),
        accepted=total >= 85,
    )
