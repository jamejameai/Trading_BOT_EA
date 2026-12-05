"""Prepare and verify an Exness MT5 demo connection on Windows.

Credentials are read from environment variables and are never logged or stored.
"""

from __future__ import annotations

import os
import platform
from dataclasses import dataclass
from datetime import datetime, timezone

from .analysis.market_data import resolve_broker_symbol


@dataclass(frozen=True)
class DemoConnectionConfig:
    server: str
    login: int

    @classmethod
    def from_environment(cls) -> "DemoConnectionConfig":
        server = os.environ.get("MT5_SERVER", "").strip()
        login_text = os.environ.get("MT5_LOGIN", "").strip()
        if not login_text:
            login = 0
        else:
            try:
                login = int(login_text)
            except ValueError as exc:
                raise ValueError("MT5_LOGIN must contain only digits") from exc
        return cls(
            server=server,
            login=login,
        )


def validate_demo_config(config: DemoConnectionConfig) -> tuple[bool, tuple[str, ...]]:
    missing: list[str] = []
    if not config.server:
        missing.append("MT5_SERVER")
    if config.login <= 0:
        missing.append("MT5_LOGIN")
    return not missing, tuple(missing)


def is_demo_account(account_trade_mode: int, demo_trade_mode: int) -> bool:
    return account_trade_mode == demo_trade_mode


def discover_demo_symbols(mt5, configured: dict[str, str]) -> dict[str, str]:
    available = mt5.symbols_get()
    if available is None:
        raise RuntimeError(f"Unable to list broker symbols: {mt5.last_error()}")
    names = [item.name for item in available]
    resolved: dict[str, str] = {}
    for canonical, configured_name in configured.items():
        resolved[canonical] = resolve_broker_symbol(
            canonical,
            names,
            configured_symbol=configured_name,
        )
    return resolved


def validate_demo_symbol_quote(
    symbol_info,
    tick,
    *,
    now_epoch: float,
    allowed_trade_modes: tuple[int, ...],
    maximum_quote_age_seconds: int = 300,
) -> tuple[bool, str]:
    if not bool(getattr(symbol_info, "visible", False)):
        return False, "broker symbol is not visible"
    if int(getattr(symbol_info, "trade_mode", -1)) not in allowed_trade_modes:
        return False, "broker symbol does not permit new trades"

    bid = float(getattr(tick, "bid", 0.0))
    ask = float(getattr(tick, "ask", 0.0))
    if bid <= 0.0 or ask <= 0.0 or ask < bid:
        return False, "broker quote is invalid"

    quote_time = getattr(tick, "time_msc", 0)
    if quote_time:
        quote_epoch = float(quote_time) / 1000.0
    else:
        quote_epoch = float(getattr(tick, "time", 0))
    age_seconds = now_epoch - quote_epoch
    if quote_epoch <= 0 or age_seconds < -5 or age_seconds > maximum_quote_age_seconds:
        return False, "broker quote is stale or has an invalid timestamp"
    return True, "ready"


def run_demo_connection_check() -> int:
    if platform.system().lower() != "windows":
        print("NOT_READY: demo broker connection requires Windows MT5 Desktop")
        print("No credentials were read or stored.")
        return 1

    config = DemoConnectionConfig.from_environment()
    valid, missing = validate_demo_config(config)
    if not valid:
        print("NOT_READY: missing " + ", ".join(missing))
        print("Do not place credentials in source files.")
        return 2

    try:
        import MetaTrader5 as mt5
    except ImportError:
        print("NOT_READY: MetaTrader5 Python package is not installed")
        return 3

    initialized = mt5.initialize()
    if not initialized:
        print("NOT_READY: MT5 demo initialization failed")
        print("Broker error: " + str(mt5.last_error()))
        mt5.shutdown()
        return 4

    try:
        account = mt5.account_info()
        if account is None:
            print("NOT_READY: MT5 account information unavailable")
            return 5

        demo_mode = getattr(mt5, "ACCOUNT_TRADE_MODE_DEMO", None)
        if demo_mode is None or not is_demo_account(account.trade_mode, demo_mode):
            print("NOT_READY: connected MT5 account is not a verified demo account")
            return 6
        if account.server != config.server or int(account.login) != config.login:
            print("NOT_READY: logged-in MT5 account does not match expected server/login")
            return 10

        if not account.trade_allowed:
            print("NOT_READY: demo account trade execution is disabled")
            return 7

        print("MT5_CONNECTED=true")
        print("SERVER=" + str(account.server))
        print("LOGIN=***" + str(account.login)[-4:])
        print("ACCOUNT_CURRENCY=" + str(account.currency))
        print("ACCOUNT_TRADE_MODE=DEMO")
        print("MT5_BUILD=" + str(mt5.version()))

        try:
            symbols = discover_demo_symbols(
                mt5,
                {
                    "XAUUSD": os.environ.get("XAUUSD_SYMBOL", ""),
                    "EURUSD": os.environ.get("EURUSD_SYMBOL", ""),
                    "GBPUSD": os.environ.get("GBPUSD_SYMBOL", ""),
                },
            )
        except (LookupError, RuntimeError) as exc:
            print("NOT_READY: symbol discovery failed: " + str(exc))
            return 8

        failed = False
        allowed_trade_modes = tuple(
            value
            for value in (
                getattr(mt5, "SYMBOL_TRADE_MODE_FULL", None),
                getattr(mt5, "SYMBOL_TRADE_MODE_LONGONLY", None),
                getattr(mt5, "SYMBOL_TRADE_MODE_SHORTONLY", None),
            )
            if value is not None
        )
        now_epoch = datetime.now(timezone.utc).timestamp()
        for canonical, symbol in symbols.items():
            if not mt5.symbol_select(symbol, True):
                print("SYMBOL=" + canonical + " SELECT_FAILED")
                failed = True
                continue
            info = mt5.symbol_info(symbol)
            if info is None:
                print("SYMBOL=" + canonical + " NOT_FOUND")
                failed = True
                continue
            tick = mt5.symbol_info_tick(symbol)
            if tick is None:
                print("SYMBOL=" + canonical + " TICK_UNAVAILABLE")
                failed = True
                continue
            quote_ready, quote_reason = validate_demo_symbol_quote(
                info,
                tick,
                now_epoch=now_epoch,
                allowed_trade_modes=allowed_trade_modes,
            )
            if not quote_ready:
                print(
                    "SYMBOL=" + canonical
                    + " NOT_READY=" + quote_reason
                )
                failed = True
                continue
            print(
                "SYMBOL=" + canonical
                + " BROKER_NAME=" + symbol
                + " DIGITS=" + str(info.digits)
                + " POINT=" + str(info.point)
                + " TICK_SIZE=" + str(info.trade_tick_size)
                + " TICK_VALUE=" + str(info.trade_tick_value)
                + " CONTRACT_SIZE=" + str(info.trade_contract_size)
                + " VOLUME_MIN=" + str(info.volume_min)
                + " VOLUME_MAX=" + str(info.volume_max)
                + " VOLUME_STEP=" + str(info.volume_step)
                + " STOP_LEVEL=" + str(info.trade_stops_level)
                + " FREEZE_LEVEL=" + str(info.trade_freeze_level)
                + " BID=" + str(tick.bid)
                + " ASK=" + str(tick.ask)
            )
        return 9 if failed else 0
    finally:
        mt5.shutdown()


if __name__ == "__main__":
    raise SystemExit(run_demo_connection_check())
