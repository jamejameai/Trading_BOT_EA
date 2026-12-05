# JJ Trading EA

JJ Trading EA is a modular, risk-first algorithmic trading system for MetaTrader 5.
Development is performed on Apple Silicon macOS. Production execution requires a
compatible Windows VPS with MT5 Desktop and a supported Python runtime.

## Safety status

- Live trading is disabled.
- Python returns analysis and expiring proposals; it never submits orders.
- Optional MQL5 demo execution is disabled by default and rejects non-demo accounts.
- MQL5 independently validates broker data, proposal freshness, SL/TP, and risk.
- Python must never determine position size or bypass MQL5 risk checks.

## Project layout

```text
mt5/                  MQL5 Expert Advisor and include modules
python/               Python market-data and intelligence engine
tests/                Python unit and integration tests
research/             Datasets and experiment reports
backtesting/          Broker backtest configurations and results
documentation/        Architecture and operating procedures
logs/                 Runtime logs; contents are gitignored
```

## Development setup

```bash
cd /Users/macbook/EA-Bot
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
python -m unittest discover -s tests -v
```

The MetaTrader 5 Python package adapter remains Windows-only. On macOS, the
loopback bridge analyzes demo-chart candles and returns proposals; only the EA can
submit an order, and only through its opt-in demo path. See
[macOS MT5 Research Bridge](./deploy/macos/README.md).

## Testing before live trading

See [Testing Before Live](./documentation/TESTING_BEFORE_LIVE.md)
for the test matrix and exit criteria. Run Python checks with:

```bash
python3 -m compileall -q python backtesting tests
python3 -m unittest discover -s tests -v
python3 -m python.main --health-check
```

These checks do not compile MQL5, prove an MT5 bridge round trip, or establish
profitability.

## Configuration

Copy `.env.example` to `.env` only for local or VPS configuration. Never commit
credentials or account details.

## Phase status

Phase 8 establishes a default-deny live-readiness gate. Live order submission remains
disabled. Demo execution and the M1 scalp mode require MetaEditor and broker-demo
verification; no profitability has been demonstrated.

