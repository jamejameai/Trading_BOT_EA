# JJ Trading EA Backtesting and Validation

No strategy may be presented as profitable without broker-backed, out-of-sample evidence.

## Required inputs

- Exness historical ticks or bars for XAUUSDc, EURUSD, and GBPUSD
- Spread history
- Commission and swap settings
- Execution delay model
- Broker stop/freeze levels
- Symbol contract and tick specifications

## Required validation

1. Unit and integration tests
2. Walk-forward chronological testing
3. Out-of-sample testing
4. Parameter sensitivity
5. Monte Carlo trade reshuffling
6. Stress testing
7. Regime and instrument analysis

Random train/test splitting is prohibited. Historical results must be preserved with
source metadata and timestamps; no synthetic fill may be represented as broker data.
