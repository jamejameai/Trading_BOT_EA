# JJ Trading EA: Testing Before Any Live Trade

## Safety status

- Demo order submission is implemented as an opt-in MQL5 path and is disabled by
  default; it rejects non-demo accounts.
- Live trading stays disabled in the Python configuration and MQL5 EA.
- A `READY_FOR_REVIEW` readiness result means ready for human review, never permission
  to trade.
- Tests and backtests do not establish that future results will be profitable.

## Repeatable local test run

From the project root:

```bash
python3 -m compileall -q python backtesting tests
python3 -m unittest discover -s tests -v
python3 -m python.main --health-check
```

The Windows equivalent is:

```powershell
py -3.11 -m compileall -q python backtesting tests
py -3.11 -m unittest discover -s tests -v
py -3.11 -m python.main --health-check
```

On macOS, run the preflight with:

```bash
bash deploy/macos/test-preflight.sh
```

It uses `.venv/bin/python` when available (otherwise `python3`), requires Python
3.11+, runs the same compile, unit-test, and health checks, and confirms that the
MT5 Desktop app bundle exists. The Python `MetaTrader5` package adapter remains
Windows-only. For the Mac MT5-to-Python analysis bridge and optional demo path, follow
[the macOS bridge guide](../deploy/macos/README.md).

## MT5 Desktop on macOS

1. Open MT5 Desktop and log in to a demo account only.
2. Press **F4** to verify that MetaEditor opens in this installation.
3. If MetaEditor is available, compile the EA and its included MQL5 modules with
   `EnableLiveTrading=false`. Check the compiler output for errors.
4. For Python strategy analysis, follow the
   [macOS bridge guide](../deploy/macos/README.md), allow only
   `http://127.0.0.1:8765` in MT5 WebRequest settings, and verify a successful
   response in the Experts log.
5. To place demo orders, explicitly enable `EnableDemoOrderExecution` only after
   confirming the account is demo. Keep `EnableLiveTrading=false`, and use a
   dedicated demo terminal or disable other EAs before enabling MT5's global
   Algo Trading permission.
6. Do not treat compilation, analysis, or a demo order as evidence of
   profitability. The M1 scalp mode is experimental and needs broker-backed
   backtesting and demo-forward validation.

### One-time demo BUY smoke test

This separate switch submits one actual demo BUY to check MT5 order execution; it
does not wait for or validate a strategy signal. First compile the updated EA and
includes in MetaEditor, log in to a demo account, and use the exact gold symbol
shown by that broker. Set:

- `EnableLiveTrading=false`
- `EnableDemoResearchBridge=false`
- `EnableDemoOrderExecution=false`
- `EnableOneTimeDemoBuyTestOrder=true`
- `ResearchBridgeIntervalSeconds=15` (the first attempt runs on the timer)

Enable MT5 Algo Trading and the EA's **Allow Algo Trading** permission. The EA
refuses non-demo accounts, existing positions/orders on the symbol, stale quotes,
and orders that exceed the configured risk limits. The order uses broker-minimum
volume, a broker-attached stop loss, and a 2R take profit; it will refuse to trade
if the broker minimum volume cannot fit within the risk cap.

The attempt is persisted before MT5 submits the request, so an uncertain result
will not be retried automatically. Check the MT5 **Trade** tab and **Experts**
log for the result. After the test, set `EnableOneTimeDemoBuyTestOrder=false`.
Do not delete the persisted guard or treat this execution check as evidence of
strategy quality or profitability.

If F4 does not open MetaEditor, record the MT5 build and follow the broker's
MT5-for-Mac support path. Do not substitute an iPhone terminal; it cannot host an
EA.

## Mac smoke-test status

On 2026-11-30, the user reported that the updated EA compiled successfully and the
Mac MT5 terminal returned a `JJ research analysis` response from the loopback
bridge. The MT5 build number and sanitized Journal output were not retained, so
repeat and retain those before using this as formal test evidence.

## Validation stages and evidence

| Stage | Required checks | Evidence to retain |
|---|---|---|
| Local unit | Market data, strategy definitions, risk limits, protocol, readiness gates; use the macOS preflight on Mac | Test output and commit hash |
| Static safety | Review all order-related code and verify live controls default false | Reviewer checklist and source revision |
| MT5 compile | Compile the EA and every included MQL5 module in MetaEditor | MetaEditor build output and MT5 build |
| Demo connection | Log in via MT5 Desktop; confirm Demo mode; verify XAUUSDc and discover FX symbols | Sanitized account/spec export; Python does not handle password |
| Integration | Closed-candle retrieval, stale data rejection, duplicate signal behavior, demo-account refusal, attached SL/TP, timeouts | Timestamped logs and test case results |
| Strategy backtest | Real broker data, spread, commission, swap, delay, stop restrictions | Data source, date range, config, raw metrics |
| Out-of-sample | Chronological walk-forward, no random split, no retuning on holdout | Frozen parameters and independent-period metrics |
| Robustness | Parameter sensitivity, Monte Carlo reshuffle, stress scenarios | Seed, settings, distributions, drawdown |
| Demo forward | Continuous demo operation over predeclared duration and sample size | Daily statement, EA/Python logs, incidents |
| Recovery | Restart Python/MT5, disconnect bridge, stale quote, missing SL reconciliation | Fault injection record and recovery results |
| Manual review | Risk controls, operations, data gaps, unresolved defects | Signed review checklist |

## Mandatory test cases

1. Malformed, expired, duplicate, and wrong-symbol proposals are rejected.
2. No order is accepted without protective SL and valid TP/RR.
3. Broker minimum lot, lot step, stop level, and invalid tick values fail safely.
4. Per-trade risk, daily loss, and combined open risk reject new entries above their limits.
5. Python process loss and stale market data prevent new entries.
6. Existing EA-managed positions remain protected independently of Python availability.
7. Restart reconciliation never treats timeout as proof an order failed.
8. Real-account mode and mismatched account identity are rejected by both the demo
   setup utility and MT5 market-data adapter.
9. News source failure is surfaced; the system does not claim news protection.
10. Restart and rollback procedures are exercised on demo only.

## Exit criteria before any real trade

All required readiness evidence must be verified on the actual broker demo account.
The MQL5 code must compile on the intended production MT5 environment (Windows VPS
if that remains the deployment target). The strategy must be tested on broker-backed
historical data and demo-forward data. Every unresolved issue must be disclosed.
Only after that review may a separate live authorization discussion occur. This
document and the automated test suite never enable live trading.

## Current gaps

- No verified Exness demo connection was performed in this workspace.
- No historical broker dataset or trading-cost series is available.
- The Mac compile and bridge round trip are user-reported; MT5 build details and sanitized logs were not retained.
- The Python MT5 package adapter is Windows-only; the Mac research bridge is a separate, read-only path.
- There is no live-trading path. The Python bridge returns proposals only; MQL5 demo
  execution still requires compilation and broker-demo integration testing.
- MetaEditor compilation and source-level assertions are distinct; a passing Python
  source assertion does not substitute for an actual MetaEditor build on the intended
  execution environment.
- Both strategy modes require 200 closed candles for D1/H4/H1/M15/M5/M1. The M1
  mode and its trading costs have not been validated on broker history.
- Consecutive-loss limits and an operator emergency-stop control are not currently
  implemented in the MQL5 demo execution path; they remain required safeguards
  before any live-trading review.
- News provider and forward-test duration/sample requirements remain unconfigured.
