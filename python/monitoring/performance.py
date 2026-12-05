"""Deterministic trade-performance calculations.

No strategy is labeled profitable until backed by broker historical data and
out-of-sample validation.
"""

from __future__ import annotations

from dataclasses import dataclass
from math import sqrt
from statistics import mean


@dataclass(frozen=True)
class PerformanceMetrics:
    trade_count: int
    net_r: float
    win_rate: float
    profit_factor: float
    expectancy_r: float
    max_drawdown_r: float
    consecutive_losses: int


def calculate_performance(r_multiples: list[float]) -> PerformanceMetrics:
    if not r_multiples:
        return PerformanceMetrics(0, 0.0, 0.0, 0.0, 0.0, 0.0, 0)

    wins = [value for value in r_multiples if value > 0]
    losses = [value for value in r_multiples if value < 0]
    gross_profit = sum(wins)
    gross_loss = abs(sum(losses))
    profit_factor = (
        gross_profit / gross_loss
        if gross_loss > 0
        else (float("inf") if gross_profit > 0 else 0.0)
    )

    equity = 0.0
    peak = 0.0
    max_drawdown = 0.0
    consecutive_losses = 0
    max_consecutive_losses = 0
    for result in r_multiples:
        equity += result
        if equity > peak:
            peak = equity
        drawdown = peak - equity
        if drawdown > max_drawdown:
            max_drawdown = drawdown
        if result < 0:
            consecutive_losses += 1
            max_consecutive_losses = max(
                max_consecutive_losses,
                consecutive_losses,
            )
        else:
            consecutive_losses = 0

    return PerformanceMetrics(
        trade_count=len(r_multiples),
        net_r=sum(r_multiples),
        win_rate=len(wins) / len(r_multiples),
        profit_factor=profit_factor,
        expectancy_r=mean(r_multiples),
        max_drawdown_r=max_drawdown,
        consecutive_losses=max_consecutive_losses,
    )


def monte_carlo_trade_shuffle(
    r_multiples: list[float],
    *,
    seed: int,
    simulations: int = 1000,
) -> tuple[float, float]:
    """Return mean and worst maximum drawdown across seeded reshuffles."""
    if not r_multiples:
        raise ValueError("trade results are required")
    if simulations < 1:
        raise ValueError("simulation count must be positive")

    import random

    random_generator = random.Random(seed)
    worst_drawdowns: list[float] = []
    for _ in range(simulations):
        shuffled = list(r_multiples)
        random_generator.shuffle(shuffled)
        worst_drawdowns.append(
            calculate_performance(shuffled).max_drawdown_r
        )
    worst = max(worst_drawdowns)
    mean_worst = sum(worst_drawdowns) / len(worst_drawdowns)
    return mean_worst, worst
