"""Live-readiness gate.

A live deployment is forbidden until every required evidence field is true and
the user supplies a separate explicit authorization decision.
"""

from __future__ import annotations

from dataclasses import dataclass
from enum import Enum


class LiveReadinessStatus(str, Enum):
    READY_FOR_REVIEW = "ready_for_review"
    NOT_READY = "not_ready"


@dataclass(frozen=True)
class LiveReadinessEvidence:
    unit_tests_passing: bool = False
    broker_symbols_verified: bool = False
    broker_specifications_verified: bool = False
    mt5_desktop_compile_verified: bool = False
    demo_forward_test_completed: bool = False
    walk_forward_verified: bool = False
    parameter_sensitivity_verified: bool = False
    monte_carlo_verified: bool = False
    risk_controls_verified: bool = False
    recovery_test_verified: bool = False
    news_source_available: bool = False


@dataclass(frozen=True)
class LiveReadinessDecision:
    status: LiveReadinessStatus
    live_trading_allowed: bool
    missing: tuple[str, ...]


def evaluate_live_readiness(
    evidence: LiveReadinessEvidence,
) -> LiveReadinessDecision:
    required = (
        ("unit_tests_passing", "unit tests passing"),
        ("broker_symbols_verified", "broker symbols verified"),
        ("broker_specifications_verified", "broker specifications verified"),
        ("mt5_desktop_compile_verified", "MT5 Desktop compilation verified"),
        ("demo_forward_test_completed", "demo forward test completed"),
        ("walk_forward_verified", "walk-forward validation completed"),
        ("parameter_sensitivity_verified", "parameter sensitivity completed"),
        ("monte_carlo_verified", "Monte Carlo validation completed"),
        ("risk_controls_verified", "risk controls verified"),
        ("recovery_test_verified", "restart/recovery test completed"),
        ("news_source_available", "news data source available"),
    )
    missing = tuple(
        label
        for field_name, label in required
        if not getattr(evidence, field_name)
    )
    ready = not missing
    return LiveReadinessDecision(
        status=(
            LiveReadinessStatus.READY_FOR_REVIEW
            if ready
            else LiveReadinessStatus.NOT_READY
        ),
        live_trading_allowed=False,
        missing=missing,
    )
