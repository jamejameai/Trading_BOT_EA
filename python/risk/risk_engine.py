"""Independent pre-trade risk calculations.

These functions are advisory in Python and must be repeated by MQL5 before execution.
"""

from __future__ import annotations

from dataclasses import dataclass
from math import floor

from ..analysis.market_data import SymbolSpec


@dataclass(frozen=True)
class RiskDecision:
    accepted: bool
    lots: float
    estimated_monetary_risk: float
    risk_percent: float
    risk_reward: float
    reason: str


def normalize_lot(lots: float, spec: SymbolSpec) -> float:
    spec.validate()
    if lots < spec.minimum_lot:
        return 0.0
    normalized = floor(lots / spec.lot_step) * spec.lot_step
    normalized = min(normalized, spec.maximum_lot)
    return round(normalized, 12)


def calculate_lot_size(
    equity: float,
    risk_percent: float,
    entry: float,
    stop_loss: float,
    direction: str,
    spec: SymbolSpec,
) -> RiskDecision:
    spec.validate()
    direction = direction.lower()
    if equity <= 0:
        return RiskDecision(False, 0.0, 0.0, 0.0, 0.0, "equity must be positive")
    if risk_percent <= 0 or risk_percent > 1.0:
        return RiskDecision(False, 0.0, 0.0, risk_percent, 0.0,
                            "risk percent must be greater than zero and no more than 1")

    if direction == "buy" and stop_loss >= entry:
        return RiskDecision(False, 0.0, 0.0, risk_percent, 0.0,
                            "buy stop loss must be below entry")
    if direction == "sell" and stop_loss <= entry:
        return RiskDecision(False, 0.0, 0.0, risk_percent, 0.0,
                            "sell stop loss must be above entry")
    if direction not in ("buy", "sell"):
        return RiskDecision(False, 0.0, 0.0, risk_percent, 0.0,
                            "direction must be buy or sell")

    stop_distance = abs(entry - stop_loss)
    if stop_distance <= 0:
        return RiskDecision(False, 0.0, 0.0, risk_percent, 0.0,
                            "stop distance must be positive")

    risk_money = equity * (risk_percent / 100.0)
    loss_per_lot = (stop_distance / spec.tick_size) * spec.tick_value
    if loss_per_lot <= 0:
        return RiskDecision(False, 0.0, 0.0, risk_percent, 0.0,
                            "invalid broker loss-per-lot calculation")

    raw_lots = risk_money / loss_per_lot
    lots = normalize_lot(raw_lots, spec)
    if lots <= 0:
        return RiskDecision(False, 0.0, risk_money, risk_percent, 0.0,
                            "lot size is below broker minimum")

    monetary_risk = lots * loss_per_lot
    if monetary_risk > risk_money:
        return RiskDecision(False, 0.0, monetary_risk, risk_percent, 0.0,
                            "lot size exceeds configured risk")

    return RiskDecision(True, lots, monetary_risk, risk_percent, 0.0, "approved")


def validate_take_profit(
    direction: str,
    entry: float,
    stop_loss: float,
    take_profit: float,
    minimum_risk_reward: float = 2.0,
) -> tuple[bool, float, str]:
    direction = direction.lower()
    if direction == "buy":
        if take_profit <= entry:
            return False, 0.0, "buy take profit must be above entry"
        if stop_loss >= entry:
            return False, 0.0, "buy stop loss must be below entry"
        stop_risk = entry - stop_loss
        reward = take_profit - entry
    elif direction == "sell":
        if take_profit >= entry:
            return False, 0.0, "sell take profit must be below entry"
        if stop_loss <= entry:
            return False, 0.0, "sell stop loss must be above entry"
        stop_risk = stop_loss - entry
        reward = entry - take_profit
    else:
        return False, 0.0, "direction must be buy or sell"

    if stop_risk <= 0 or reward <= 0:
        return False, 0.0, "SL and TP distances must be positive"
    risk_reward = reward / stop_risk
    if risk_reward + 1e-9 < minimum_risk_reward:
        return False, risk_reward, "risk-to-reward is below minimum"
    return True, risk_reward, "approved"


@dataclass(frozen=True)
class ExposureInput:
    symbol: str
    direction: str
    monetary_risk: float
    correlation_bucket: str


def validate_portfolio_risk(
    proposed_risk: float,
    open_positions: tuple[ExposureInput, ...],
    equity: float,
    maximum_combined_risk_percent: float = 1.0,
) -> tuple[bool, float, str]:
    if equity <= 0:
        return False, 0.0, "equity must be positive"
    if proposed_risk < 0:
        return False, 0.0, "proposed risk cannot be negative"

    bucket_risk: dict[str, float] = {}
    combined_risk = proposed_risk
    for position in open_positions:
        if position.monetary_risk < 0:
            return False, 0.0, "open position risk cannot be negative"
        combined_risk += position.monetary_risk
        bucket_risk[position.correlation_bucket] = (
            bucket_risk.get(position.correlation_bucket, 0.0)
            + position.monetary_risk
        )

    combined_percent = (combined_risk / equity) * 100.0
    if combined_percent > maximum_combined_risk_percent:
        return False, combined_percent, "combined open risk exceeds portfolio limit"

    for bucket, bucket_value in bucket_risk.items():
        if bucket_value / equity * 100.0 > maximum_combined_risk_percent:
            return False, combined_percent, (
                f"correlation bucket {bucket} exceeds portfolio risk limit"
            )
    return True, combined_percent, "approved"


def validate_daily_loss(
    realized_pnl: float,
    floating_pnl: float,
    equity: float,
    daily_loss_limit_percent: float = 2.0,
) -> tuple[bool, float, str]:
    if equity <= 0:
        return False, 0.0, "equity must be positive"
    daily_pnl = realized_pnl + floating_pnl
    loss_percent = max(0.0, (-daily_pnl / equity) * 100.0)
    if loss_percent >= daily_loss_limit_percent:
        return False, loss_percent, "daily loss limit reached"
    return True, loss_percent, "approved"


def consecutive_loss_lock(
    consecutive_losses: int,
    maximum_consecutive_losses: int = 2,
) -> tuple[bool, str]:
    if consecutive_losses < 0:
        return False, "consecutive loss count cannot be negative"
    if consecutive_losses >= maximum_consecutive_losses:
        return False, "consecutive loss protection is active"
    return True, "approved"
