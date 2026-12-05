"""Loopback-only bridge stub."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Mapping

from .signal_protocol import authenticate_loopback_token


@dataclass(frozen=True)
class BridgeConfig:
    host: str = "127.0.0.1"
    port: int = 8765
    secret: str = ""
    live_trading: bool = False


class ExecutionDisabledError(RuntimeError):
    pass


def validate_bridge_request(
    config: BridgeConfig,
    message: Mapping[str, object],
    token: str,
) -> Mapping[str, object]:
    if config.host != "127.0.0.1":
        raise ExecutionDisabledError("bridge host must be loopback-only")
    if not authenticate_loopback_token(token, config.secret):
        raise ExecutionDisabledError("bridge authentication failed")
    if config.live_trading:
        raise ExecutionDisabledError(
            "live order submission is not enabled in Phase 5"
        )
    if not message:
        raise ValueError("bridge message cannot be empty")
    return message
