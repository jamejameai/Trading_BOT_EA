"""Broker data-quality and backtest-safety gates."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class DataQualityReport:
    accepted: bool
    source: str
    reason: str


def require_verified_data(
    *,
    source_name: str,
    tick_or_bar_count: int,
    includes_spread: bool,
    includes_commission: bool,
    includes_swap: bool,
    execution_delay_modeled: bool,
) -> DataQualityReport:
    if not source_name:
        return DataQualityReport(False, "unknown", "data source is missing")
    if tick_or_bar_count <= 0:
        return DataQualityReport(False, source_name, "no historical observations")
    if not includes_spread:
        return DataQualityReport(False, source_name, "spread is not modeled")
    if not includes_commission:
        return DataQualityReport(False, source_name, "commission is not modeled")
    if not includes_swap:
        return DataQualityReport(False, source_name, "swap is not modeled")
    if not execution_delay_modeled:
        return DataQualityReport(False, source_name, "execution delay is not modeled")
    return DataQualityReport(
        True,
        source_name,
        "minimum historical-data quality gates passed",
    )
