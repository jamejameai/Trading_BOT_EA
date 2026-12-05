# JJ Trading EA Development Plan

## Current phase

**Phase 8 — Live Readiness**

Phase 1 completed baseline work:

- Inspected the macOS and Git environment.
- Confirmed Apple Silicon and Python availability.
- Confirmed a MetaTrader 5 application is present on macOS.
- Identified that native MT5 EA execution is a Windows/MetaTrader Desktop responsibility.
- Created the initial project structure and safety documentation.

Phase 2 work:

- Added broker-neutral candle and symbol specification models.
- Added closed-candle chronological and OHLC validation.
- Added broker-symbol resolution for exact names and suffix discovery.
- Added a lazy Windows-only MetaTrader5 Python adapter.
- Added MQL5 broker-specification discovery helpers.

Phase 3 work:

- Added objective market-structure and swing-point analysis.
- Added fair-value-gap and liquidity-sweep definitions.
- Added EMA, ATR, price-action, and market-regime calculations.
- Added transparent 100-point signal scoring with an 85-point acceptance threshold.
- Added strategy selection that only proposes a trade after multiple evidence groups align.

Phase 4 work:

- Added broker-aware lot-sizing calculations.
- Added SL/TP side and minimum risk/reward validation.
- Added combined open-risk and daily-loss gates.
- Added consecutive-loss protection.
- Added a correlation-bucket abstraction for portfolio exposure.
- Added a matching MQL5 fail-safe risk include.

Phase 5 work:

- Added a versioned Python trade-proposal protocol.
- Added proposal expiry, score, risk, and SL/TP validation.
- Added loopback-only authenticated bridge guards.
- Added MQL5 independent proposal, risk, duplicate, and demo-account guards.
- Added opt-in MQL5 demo market-order placement with broker-attached SL/TP;
  it remains disabled by default and rejects non-demo accounts.
- Kept live order submission disabled.

Phase 6 work:

- Added deterministic performance metrics.
- Added seeded Monte Carlo trade reshuffling.
- Added chronological walk-forward window generation.
- Added parameter-sensitivity range reporting.
- Added mandatory historical-data quality gates.
- Explicitly prohibit random time-series splitting and synthetic profitability claims.

Phase 7 work:

- Added Windows VPS deployment documentation and PowerShell controls.
- Added protected credential configuration placeholders.
- Added deployment health-check and position-reconciliation modules.
- Added explicit no-live-trading startup behavior.
- Added rollback guidance that never modifies broker orders automatically.

Phase 8 work:

- Added a default-deny live-readiness evaluator.
- Added a broker, testing, recovery, and news evidence checklist.
- Required separate explicit user authorization.
- Keep live trading disabled regardless of readiness framework status.

## Next evidence step

- Selected source: Exness MT5 demo account.
- Added a Windows-only demo connection and symbol-specification checker.
- Python attaches to an already logged-in terminal and handles no password.
- Account trade mode is inspected but the EA remains live-trading disabled.
- Demo quotes must be fresh, visible, and broker-enabled.
- Multi-timeframe strategy confirmation requires D1/H4/H1/M15 agreement; the
  experimental M1 mode additionally requires M5 alignment.
- Liquidity sweeps are directionally validated before confirmation.
- Readiness status is `READY_FOR_REVIEW`; it cannot authorize trading.

## Mandatory execution order

1. Environment and Architecture
2. Market Data
3. Strategy Research
4. Risk Engine
5. Automated Execution
6. Testing
7. Deployment
8. Live Readiness

Do not implement or advance to strategy logic until broker market-data
availability and historical-data quality have been verified.

## Architecture boundary

```text
Python Intelligence Engine
        |
        v
MQL5 Signal Validation
        |
        v
Independent MQL5 Risk Manager
        |
        v
MT5 Execution and Position Management
```

Python recommendations are advisory only. MQL5 independently validates every
proposal and must fail safely when the bridge is unavailable or stale.

