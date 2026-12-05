"""Walk-forward and parameter-sensitivity validation utilities."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Callable, Iterable, Sequence, TypeVar


T = TypeVar("T")


@dataclass(frozen=True)
class ValidationWindow:
    start_index: int
    end_index: int
    training: bool


def chronological_windows(
    length: int,
    *,
    training_size: int,
    testing_size: int,
    step_size: int,
) -> list[tuple[list[int], list[int]]]:
    if length < 1:
        raise ValueError("data length must be positive")
    if min(training_size, testing_size, step_size) < 1:
        raise ValueError("training, testing, and step sizes must be positive")
    if training_size + testing_size > length:
        raise ValueError("training and testing sizes exceed data length")

    windows: list[tuple[list[int], list[int]]] = []
    start = 0
    while start + training_size + testing_size <= length:
        train = list(range(start, start + training_size))
        test = list(range(
            start + training_size,
            start + training_size + testing_size,
        ))
        windows.append((train, test))
        start += step_size
    if not windows:
        raise ValueError("no chronological walk-forward windows could be created")
    return windows


def parameter_sensitivity(
    values: Iterable[T],
    evaluator: Callable[[T], float],
) -> dict[str, float]:
    """Return minimum, median-like midpoint, maximum for an explicit value set."""
    outcomes = [(value, evaluator(value)) for value in values]
    if not outcomes:
        raise ValueError("at least one parameter value is required")
    outcomes.sort(key=lambda item: item[1])
    return {
        "minimum": outcomes[0][1],
        "median": outcomes[len(outcomes) // 2][1],
        "maximum": outcomes[-1][1],
    }
