"""Broker-neutral market-data models and validation."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from enum import IntEnum
from typing import Iterable, Protocol, Sequence


class Timeframe(IntEnum):
    M1 = 1
    M5 = 5
    M15 = 15
    M30 = 30
    H1 = 16385
    H4 = 16388
    D1 = 16408


@dataclass(frozen=True)
class Candle:
    time: datetime
    open: float
    high: float
    low: float
    close: float
    tick_volume: int
    spread: int
    real_volume: int = 0

    def validate(self) -> None:
        if self.high < max(self.open, self.close, self.low):
            raise ValueError("Candle high is below a candle price")
        if self.low > min(self.open, self.close, self.high):
            raise ValueError("Candle low is above a candle price")
        if self.tick_volume < 0:
            raise ValueError("Tick volume cannot be negative")


@dataclass(frozen=True)
class SymbolSpec:
    name: str
    digits: int
    point: float
    tick_size: float
    tick_value: float
    contract_size: float
    minimum_lot: float
    maximum_lot: float
    lot_step: float
    stop_level: int
    freeze_level: int
    trade_execution: int

    def validate(self) -> None:
        positive_fields = {
            "point": self.point,
            "tick_size": self.tick_size,
            "contract_size": self.contract_size,
            "minimum_lot": self.minimum_lot,
            "maximum_lot": self.maximum_lot,
            "lot_step": self.lot_step,
        }
        invalid = [name for name, value in positive_fields.items() if value <= 0]
        if invalid:
            raise ValueError(f"Invalid symbol specification: {', '.join(invalid)}")
        if self.minimum_lot > self.maximum_lot:
            raise ValueError("Minimum lot exceeds maximum lot")


class MarketDataProvider(Protocol):
    def initialize(self) -> bool: ...

    def get_symbol_spec(self, symbol: str) -> SymbolSpec: ...

    def get_closed_candles(
        self,
        symbol: str,
        timeframe: Timeframe,
        count: int,
    ) -> Sequence[Candle]: ...


def validate_closed_candles(
    candles: Iterable[Candle],
    *,
    allow_empty: bool = False,
) -> list[Candle]:
    result = list(candles)
    if not result and not allow_empty:
        raise ValueError("Market data returned no candles")
    previous_time: datetime | None = None
    for candle in result:
        candle.validate()
        if previous_time is not None and candle.time <= previous_time:
            raise ValueError("Candles must be unique and chronologically ordered")
        previous_time = candle.time
    return result


def resolve_broker_symbol(
    canonical_symbol: str,
    available_symbols: Iterable[str],
    configured_symbol: str = "",
) -> str:
    available = list(dict.fromkeys(available_symbols))
    if configured_symbol:
        if configured_symbol not in available:
            raise LookupError(
                f"Configured symbol '{configured_symbol}' is not available on the broker"
            )
        return configured_symbol

    normalized_canonical = "".join(
        character for character in canonical_symbol.upper() if character.isalnum()
    )
    if normalized_canonical == "XAUUSD":
        known_gold = next(
            (symbol for symbol in available if symbol.upper() == "XAUUSDC"),
            None,
        )
        if known_gold:
            return known_gold

    exact = canonical_symbol.upper()
    for symbol in available:
        if symbol.upper() == exact:
            return symbol

    matches = [
        symbol
        for symbol in available
        if symbol.upper().startswith(canonical_symbol.upper())
    ]
    if len(matches) == 1:
        return matches[0]
    if len(matches) > 1:
        raise LookupError(
            f"Broker symbol '{canonical_symbol}' is ambiguous: "
            f"{', '.join(sorted(matches))}"
        )

    raise LookupError(
        f"Broker symbol '{canonical_symbol}' could not be discovered from "
        f"{len(available)} available symbols"
    )
