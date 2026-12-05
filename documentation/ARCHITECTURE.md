# Initial Architecture

## Modules

### MT5

- `Experts/JJ_Trading_EA.mq5`: EA lifecycle, event handling, and module orchestration.
- `Include/MarketData.mqh`: broker symbol and market-data discovery.
- `Include/SignalValidator.mqh`: independent proposal validation.
- `Include/RiskManager.mqh`: dynamic lot sizing and absolute risk gates.
- `Include/ResearchBridge.mqh`: opt-in, demo-only loopback research data transfer.
- `Include/TradeExecutor.mqh`: demo-only broker-aware order submission, disabled
  by default; live order submission is prohibited.
- `Include/PositionManager.mqh`: position and protective-stop management.
- `Include/NewsFilter.mqh`: news and session restrictions.
- `Include/PortfolioManager.mqh`: combined exposure and correlation-aware limits.
- `Include/Logger.mqh`: structured local logging.

### Python

- `main.py`: process entry point.
- `config.py`: typed configuration and environment loading.
- `analysis/`: market structure and technical feature extraction.
- `intelligence/`: explainable scoring and strategy selection.
- `risk/`: advisory portfolio and exposure analysis only.
- `bridge/`: authenticated local communication protocol.
- `bridge/mac_research_bridge.py`: loopback-only candle analysis and expiring
  proposal endpoint for MT5 on macOS; it cannot submit orders.
- `monitoring/`: health checks and optional notifications.

## Communication boundary

Use a loopback-only local transport. On macOS, the bridge receives closed candles
from the MT5 EA and may return an expiring proposal, but Python never submits an
order. Demo execution is opt-in in MQL5, checks the actual terminal account mode,
and independently validates schema, freshness, symbol, direction, prices, risk,
and duplicate state before order submission. Live trading remains disabled. The
Windows VPS remains the planned production environment; any later live-trading
work requires separate authorization and readiness review.

## Broker-symbol policy

`XAUUSDc` is the known Gold symbol and must be preserved. EURUSD and GBPUSD symbols
must be discovered or configured explicitly; they must not be assumed to have a suffix.

## Risk boundary

Python may calculate proposed lot sizes for analysis, but MQL5 must independently
repeat every broker-specification lookup and risk calculation. A proposed trade is
rejected unless the entry/SL sides, broker volume bounds, estimated monetary risk,
combined exposure, daily loss state, consecutive-loss state, and 1:2 minimum reward
all pass. Standard Cent account denominations must be handled only from broker
tick-value and account-currency data, never by hardcoded assumptions.

