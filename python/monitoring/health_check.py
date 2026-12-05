"""Fail-safe deployment health and heartbeat data."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum


class HealthStatus(str, Enum):
    OK = "ok"
    DEGRADED = "degraded"
    FAIL = "fail"


@dataclass(frozen=True)
class HealthReport:
    status: HealthStatus
    live_trading: bool
    mt5_connected: bool
    python_connected: bool
    market_data_fresh: bool
    news_data_available: bool
    risk_lock: bool
    checked_at: str
    reasons: tuple[str, ...]


def build_health_report(
    *,
    mt5_connected: bool,
    python_connected: bool,
    market_data_fresh: bool,
    news_data_available: bool,
    live_trading: bool = False,
    risk_lock: bool = False,
) -> HealthReport:
    reasons: list[str] = []
    if live_trading:
        reasons.append("live trading must remain disabled outside an authorized live phase")
    if not mt5_connected:
        reasons.append("MT5 connection unavailable")
    if not python_connected:
        reasons.append("Python service unavailable")
    if not market_data_fresh:
        reasons.append("market data is stale")
    if not news_data_available:
        reasons.append("news data unavailable")
    if risk_lock:
        reasons.append("risk lock active")

    status = HealthStatus.OK
    if live_trading or risk_lock or not mt5_connected or not python_connected:
        status = HealthStatus.FAIL
    elif not market_data_fresh or not news_data_available:
        status = HealthStatus.DEGRADED

    return HealthReport(
        status=status,
        live_trading=live_trading,
        mt5_connected=mt5_connected,
        python_connected=python_connected,
        market_data_fresh=market_data_fresh,
        news_data_available=news_data_available,
        risk_lock=risk_lock,
        checked_at=datetime.now(timezone.utc).isoformat(),
        reasons=tuple(reasons),
    )
