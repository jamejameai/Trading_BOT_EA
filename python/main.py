"""JJ Trading EA entry point."""

from __future__ import annotations

import argparse
import sys
from collections.abc import Sequence

try:
    from .config import TradingSafetyConfig
except ImportError:
    from config import TradingSafetyConfig


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="JJ Trading EA")
    parser.add_argument(
        "--health-check",
        action="store_true",
        help="Return a non-trading deployment health check",
    )
    args = parser.parse_args(list(argv) if argv is not None else [])

    safety = TradingSafetyConfig()
    if safety.live_trading:
        raise RuntimeError("Live trading is prohibited during Phase 1.")
    if args.health_check:
        print("JJ Trading EA health check: live trading disabled")
        return 0
    print("JJ Trading EA: live trading disabled")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

