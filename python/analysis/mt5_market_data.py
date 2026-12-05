"""Lazy MetaTrader 5 adapter for Windows/VPS deployments."""

from __future__ import annotations

import platform
from datetime import datetime, timezone
from typing import Sequence

from .market_data import (
    Candle,
    SymbolSpec,
    Timeframe,
    validate_closed_candles,
)


class MT5ConnectionError(RuntimeError):
    pass


class MT5MarketDataProvider:
    """Connects to an already logged-in, identity-verified demo terminal."""

    def __init__(
        self,
        *,
        expected_server: str,
        expected_login: int,
    ) -> None:
        self.expected_server = expected_server
        self.expected_login = expected_login
        self._mt5 = None

    def initialize(self) -> bool:
        if platform.system().lower() != "windows":
            raise MT5ConnectionError(
                "The MetaTrader5 Python package requires Windows; "
                "use a Windows VPS for broker data access"
            )
        if not self.expected_server or self.expected_login <= 0:
            raise MT5ConnectionError(
                "Expected demo server and login must be configured"
            )
        try:
            import MetaTrader5 as mt5
        except ImportError as exc:
            raise MT5ConnectionError(
                "MetaTrader5 Python package is not installed"
            ) from exc

        self._mt5 = mt5
        if not mt5.initialize():
            error = mt5.last_error()
            self._mt5 = None
            raise MT5ConnectionError(f"MT5 initialize failed: {error}")
        account = mt5.account_info()
        demo_mode = getattr(mt5, "ACCOUNT_TRADE_MODE_DEMO", None)
        if account is None:
            mt5.shutdown()
            self._mt5 = None
            raise MT5ConnectionError("MT5 account information is unavailable")
        if demo_mode is None or account.trade_mode != demo_mode:
            mt5.shutdown()
            self._mt5 = None
            raise MT5ConnectionError("MT5 account is not a verified demo account")
        if (
            account.server != self.expected_server
            or int(account.login) != self.expected_login
        ):
            mt5.shutdown()
            self._mt5 = None
            raise MT5ConnectionError(
                "Logged-in MT5 account does not match expected demo identity"
            )
        return True

    def get_symbol_spec(self, symbol: str) -> SymbolSpec:
        mt5 = self._require_mt5()
        info = mt5.symbol_info(symbol)
        if info is None:
            raise LookupError(f"Broker returned no specification for '{symbol}'")
        if not mt5.symbol_select(symbol, True):
            raise MT5ConnectionError(f"Unable to select broker symbol '{symbol}'")

        return SymbolSpec(
            name=info.name,
            digits=int(info.digits),
            point=float(info.point),
            tick_size=float(info.trade_tick_size),
            tick_value=float(info.trade_tick_value),
            contract_size=float(info.trade_contract_size),
            minimum_lot=float(info.volume_min),
            maximum_lot=float(info.volume_max),
            lot_step=float(info.volume_step),
            stop_level=int(info.trade_stops_level),
            freeze_level=int(info.trade_freeze_level),
            trade_execution=int(info.trade_mode),
        )

    def get_closed_candles(
        self,
        symbol: str,
        timeframe: Timeframe,
        count: int,
    ) -> Sequence[Candle]:
        mt5 = self._require_mt5()
        if count < 2:
            raise ValueError("At least two candles are required")

        mt5_timeframe = int(timeframe)
        rows = mt5.copy_rates_from_pos(symbol, mt5_timeframe, 1, count)
        if rows is None:
            error = mt5.last_error()
            raise MT5ConnectionError(
                f"Failed to retrieve candles for '{symbol}': {error}"
            )

        candles: list[Candle] = []
        for row in rows:
            candles.append(
                Candle(
                    time=datetime.fromtimestamp(
                        int(row["time"]),
                        tz=timezone.utc,
                    ),
                    open=float(row["open"]),
                    high=float(row["high"]),
                    low=float(row["low"]),
                    close=float(row["close"]),
                    tick_volume=int(row["tick_volume"]),
                    spread=int(row["spread"]),
                    real_volume=int(row["real_volume"]),
                )
            )
        return validate_closed_candles(candles)

    def shutdown(self) -> None:
        if self._mt5 is not None:
            self._mt5.shutdown()

    def _require_mt5(self):
        if self._mt5 is None:
            raise MT5ConnectionError("MT5 provider is not initialized")
        return self._mt5
