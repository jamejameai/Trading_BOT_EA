"""Configuration defaults."""

from dataclasses import dataclass


@dataclass(frozen=True)
class TradingSafetyConfig:
    live_trading: bool = False
    default_risk_percent: float = 0.5
    maximum_risk_percent: float = 1.0
    maximum_combined_open_risk_percent: float = 1.0
    daily_loss_limit_percent: float = 2.0
    minimum_risk_reward: float = 2.0


@dataclass(frozen=True)
class MarketDataConfig:
    gold_symbol: str = "XAUUSDc"
    eurusd_symbol: str = ""
    gbpusd_symbol: str = ""
    mt5_server: str = ""
    mt5_login: int = 0

