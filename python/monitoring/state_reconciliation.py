"""Reconcile local state with broker positions without guessing order outcomes."""

from __future__ import annotations

from dataclasses import dataclass


@dataclass(frozen=True)
class BrokerPosition:
    ticket: int
    magic: int
    symbol: str
    stop_loss: float
    take_profit: float


@dataclass(frozen=True)
class ReconciliationReport:
    accepted: bool
    managed_tickets: tuple[int, ...]
    untracked_tickets: tuple[int, ...]
    reasons: tuple[str, ...]


def reconcile_positions(
    broker_positions: tuple[BrokerPosition, ...],
    *,
    expected_magic: int,
) -> ReconciliationReport:
    managed: list[int] = []
    untracked: list[int] = []
    reasons: list[str] = []
    for position in broker_positions:
        if position.magic != expected_magic:
            untracked.append(position.ticket)
            reasons.append(
                f"position {position.ticket} has an unknown magic number"
            )
            continue
        managed.append(position.ticket)
        if position.stop_loss <= 0.0:
            reasons.append(
                f"managed position {position.ticket} has no protective stop"
            )
    return ReconciliationReport(
        accepted=not untracked and not reasons,
        managed_tickets=tuple(managed),
        untracked_tickets=tuple(untracked),
        reasons=tuple(reasons),
    )
