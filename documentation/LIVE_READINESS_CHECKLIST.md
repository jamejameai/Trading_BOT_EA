# Live Readiness Checklist

The system is not live-ready by default. A `READY_FOR_REVIEW` result means only that
the evidence fields are complete for human review; it does not prove profitability
or authorize real-money trading.

## Required evidence

- All unit and integration tests pass.
- Exness symbols for XAUUSD, EURUSD, and GBPUSD are verified on the target account.
- Broker tick size, tick value, contract size, lot bounds, stop level, freeze level,
  trade mode, spread, commission, swap, and account currency are recorded.
- MQL5 compiles successfully in MetaEditor on the Windows VPS.
- Broker-backed historical data passes spread, commission, swap, and delay gates.
- Walk-forward out-of-sample testing is completed.
- Parameter sensitivity and Monte Carlo reshuffling are reviewed.
- Risk controls pass independent tests.
- Restart and position-reconciliation tests pass.
- News data source is reliably connected or trading logic explicitly fails safe.
- Demo forward testing has a statistically meaningful sample.

## Explicit authorization

No credential, script, input value, or environment flag may enable live trading until
the user separately confirms live authorization after reviewing this checklist.

If any required evidence is missing, return `NOT_READY`. The readiness evaluator
always reports `live_trading_allowed=false`, including when all evidence is present.
