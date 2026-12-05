# macOS MT5 Research Bridge

This bridge sends closed-candle data from an MT5 demo chart to the Python
strategy-research code on the same Mac. It binds only to `127.0.0.1`, requires a
per-run token, and returns analysis plus an optional expiring proposal. The Python
server never submits orders; the EA can submit only on a verified demo account
when its separate demo-execution input is explicitly enabled.

## 1. Run the preflight

From the project root:

```bash
bash deploy/macos/test-preflight.sh
```

The preflight compiles Python sources, runs the test suite, checks the non-trading
health command, and confirms that the MT5 Desktop app bundle exists.

## 2. Start the bridge

Open a terminal in the project root and create an ephemeral token:

```bash
export JJ_BRIDGE_TOKEN="$(openssl rand -hex 32)"
printf '%s\n' "$JJ_BRIDGE_TOKEN"
```

Keep the printed token local; do not paste it into source files, chat, or logs. In
the same terminal, start the bridge:

```bash
./.venv/bin/python -m python.bridge.mac_research_bridge
```

The service listens on `http://127.0.0.1:8765/v1/analyze`. It refuses to start
without a valid 64-character lowercase hexadecimal token and cannot bind to a
non-loopback address.

## 3. Install and compile the EA

In MT5 Desktop, choose **File → Open Data Folder**. Copy:

- `mt5/Experts/JJ_Trading_EA.mq5` to `MQL5/Experts/`
- Every `.mqh` file in `mt5/Include/` to `MQL5/Include/`

Open the EA in MetaEditor and compile it. Confirm the compiler reports zero
errors.

## 4. Enable demo research

In MT5, add this URL under **Tools → Options → Expert Advisors → Allow WebRequest
for listed URL**:

```text
http://127.0.0.1:8765
```

Attach the EA only to a chart logged into an MT5 demo account. Keep
`EnableLiveTrading=false` and set:

- `EnableDemoResearchBridge=true`
- `ResearchBridgeToken` to the token printed in the terminal
- `ResearchBridgeIntervalSeconds` to 60 (or another value from 15 to 3600)
- `StrategyMode` to `m1_scalp` or `multi_timeframe`

The EA checks `ACCOUNT_TRADE_MODE_DEMO` before each request. It sends the chart
symbol and 200 closed candles for D1, H4, H1, M15, M5, and M1. The Python server
validates the token, freshness, candle data, strategy mode, and the EA's demo-mode
assertion. A successful analysis appears in MT5's Experts log.

## 5. Optional demo order execution

Order execution is off by default. First verify MetaEditor compilation, bridge
responses, and that the terminal is on the intended demo account. For an isolated
demo test only, set `EnableDemoOrderExecution=true` while leaving
`EnableLiveTrading=false`. The EA independently rejects non-demo accounts and
requires the research bridge to be enabled. MT5's global Algo Trading permission
must be on for orders; use a dedicated demo terminal or disable other EAs first,
because that terminal-wide switch can permit them too.

Only one position per symbol is allowed. Orders carry the calculated protective
SL and 2R-or-better TP; the broker closes them at SL or TP. The initial strategy
mode uses the existing multi-timeframe structure selector; `m1_scalp` runs that
selector on M1 candles with M5 and higher-timeframe alignment. It is experimental,
not backtested for profitability. The default risk settings are 0.5% per trade,
1% maximum combined open risk, and a 2% daily-loss lock. Invalid, stale, duplicate,
over-risk, or broker-incompatible proposals are rejected.

If MT5 reports insufficient history, load more history for the chart symbol and
timeframes, then wait for the next timer request. If WebRequest fails, check that
the bridge is running and that the loopback URL is allowlisted.

## Safety and verification limits

- The Python bridge contains no order-submission endpoint; `execution_enabled`
  remains false. Demo order submission, when opted in, happens in MQL5 only.
- `EnableDemoOrderExecution` defaults to false. `EnableLiveTrading` must remain
  false, and the EA refuses to initialize with it enabled.
- The server cannot independently verify the terminal's account mode; it trusts
  the EA's demo-mode assertion. The EA separately checks the actual account mode
  before any demo order request.
- The Python `MetaTrader5` package adapter remains Windows-only. This bridge is a
  separate MT5-to-Python path and must be verified with the actual Mac terminal.
- A successful Python test or EA compile does not prove that MT5 WebRequest works
  under Wine. Confirm an actual response in the MT5 Experts log.
- This bridge is not a Strategy Tester/backtest path and does not establish
  profitability or prove demo execution safety on a broker.

Stop the server with Ctrl+C and clear the token from the shell when finished:

```bash
unset JJ_BRIDGE_TOKEN
```

## 6. Native fast scalper (demo / Strategy Tester only)

`mt5/Include/ScalpEngine.mqh` adds a tick-driven M1 scalper that runs inside the EA
with no Python round trip. It is off by default, refuses non-demo accounts (the
Strategy Tester is allowed), and cannot run together with bridge execution or the
one-time test order.

How it trades:

- Bias from closed bars: M5 EMA50 trend + slope, M1 EMA8/EMA21, RSI(7) between
  50–72 (buy) or 28–50 (sell). Stands aside on ATR spikes.
- Entry only when price freshly crosses the high/low of the last
  `ScalpBreakoutBars` M1 bars; never chases more than `ScalpMaxChaseAtr` × ATR.
- Every order is sent with a broker-side SL (ATR × `ScalpStopAtrMultiplier`) and a
  TP of at least 1R, after `OrderCheck`, margin and combined-risk checks.
- Exits: stop moves to entry + 0.1R at +0.5R, trails from +0.7R, and any position
  older than `ScalpMaxHoldSeconds` (default 180 s) is closed.
- A position found without a stop gets one immediately or is closed.

Pacing and protection (hard limits in brackets):

- `ScalpMaxTradesPer5Min` = 10 rolling cap [max 10] — a ceiling, not a target.
- `ScalpMinSecondsBetweenEntries` = 20 [min 5], `ScalpMaxOpenPositions` = 2 [max 3].
- `ScalpRiskPercent` = 0.10 % per trade [max 0.25 %].
- Spread cap, session hours (server time), 3-loss cooldown, daily loss lock
  (`JJ_DailyLossLimitPercent`), and a daily profit target that stops new entries
  for the rest of the day once reached.
- Only requote / price-changed / price-off are retried; a timeout is never resent,
  so a slow broker reply cannot create a duplicate position.

To run it: attach the EA to an M1 chart (XAUUSD) on a demo account, set
`EnableNativeScalper=true`, keep `EnableDemoOrderExecution=false` and
`EnableOneTimeDemoBuyTestOrder=false`, and turn Algo Trading on. The chart panel
shows state, trades in the last 5 minutes, today's W/L and net result.

Before trusting it, run the MT5 Strategy Tester with "Every tick based on real
ticks" over several months and then forward-test on demo for at least 2 weeks.
Scalping results depend heavily on spread, commission and execution delay; a VPS
near the broker server is strongly recommended.

### v0.30 — panel buttons, market flow, candle stops

- **Panel buttons:** START / STOP (no new entries when stopped; open trades stay
  protected and managed) and CLOSE ALL (needs a second click within 4 s). The
  START/STOP choice is saved and survives a terminal restart. First run starts
  STOPPED unless `ScalpAutoStart=true`. The Strategy Tester always runs.
- **Market flow** (`MarketFlow.mqh`): one score −100…+100 from M15/M5/M1 EMAs,
  M1 swing structure and RSI, gated by ADX (chop), ATR spikes and dead markets.
  Buys need ≥ `ScalpMinFlowScore` (55), sells ≤ −55.
- **Exits:** SL to entry+0.1R at +0.5R; from +0.6R the SL follows the low (buy)
  or high (sell) of the last closed M1 candle. With strong flow (|score| ≥ 75)
  in the trade's direction the TP is pushed out 0.5R at a time (max 3) and the
  trade may run up to `ScalpMaxRideSeconds` (900 s). Weak flow → tight trail.
  Flow turning hard against the trade closes it. Unsecured trades still close at
  `ScalpMaxHoldSeconds` (180 s).
- **Slippage:** after each fill, SL/TP are moved to the real fill price so the
  planned risk and reward stay exact.
- Stop-loss changes go to the broker only in steps of at least 0.05R.

### After a laptop restart

1. Open MetaTrader 5. It reconnects and reloads the chart and EA by itself
   (Experts tab shows `JJ scalper ready`).
2. Check Algo Trading is green and the panel shows RUNNING (press START if not).
3. While the Mac sleeps or is off, the EA does not run; open trades keep their
   broker-side SL/TP. For daily trading use a VPS.

### v0.40 — JJ SCALPER PRO: ICT/SMC library, news filter, statistics panel

- Rule book: [documentation/STRATEGY_LIBRARY.md](../../documentation/STRATEGY_LIBRARY.md)
  (market flow, S1 structure, S2 liquidity sweep, S3 FVG, S4 order block,
  S5 premium/discount, S6 NY-time killzones, confluence, setups, exits).
- New modules: `SmcAnalysis.mqh`, `NewsFilter.mqh` (MT5 calendar; not available
  in the Strategy Tester), `ScalpStats.mqh` (per-position results from deal
  history, per-setup auto-pause).
- Panel: live analysis grid, next entry + confluence, performance table
  (today / 7 / 30 days: trades, win rate, profit factor, net), setups table,
  open positions, live activity feed, START/STOP, CLOSE ALL, minimise (−/+).
- Default `ScalpMaxEntriesPerBar` is now 1 (stacking 2 entries in one minute
  caused 3 stop-outs in one spike on 1 Dec).
- Undo to v0.30: `~/.jj-ea-work/2026-12-01-v040/undo.sh`.

### v0.50 — fast entry, key levels + FVG drawing, learning from mistakes (2 Dec 2026)

- New file `mt5/Include/KeyLevels.mqh` (copy it with the other Include files).
- Faster entries: an armed trigger that price already passed is taken at once
  (never more than 0.25 ATR late), plus the new tick-by-tick **ZT Level/FVG tap**
  setup; entry spacing default 10 s; quiet-market stops widen for the spread
  (within the 1.3× clamp) instead of refusing.
- The chart shows FVG boxes, key-level lines (PDH/PDL, DH/DL, M15 swings, round
  numbers) and the armed trigger. Turn off with `ScalpDrawLevels=false`.
- Learning from mistakes: losing setup+side+session needs more confluence (very
  bad = blocked), no same-side re-entry near a recent losing price for 30 min,
  +10/+20 confluence after 2/3+ losses in a row until a win. Panel row "Learning".
- Skipped triggers are shown in Bot Activity as `Skipped <side> <setup>: <reason>`.
- Reload: Remove the EA, drag `JJ_Trading_EA` onto XAUUSD M1 again,
  `EnableNativeScalper=true`, press START.
- Undo: `~/.jj-ea-work/2026-12-02-fast-levels-learn/undo.sh`.

### v0.60 — smaller losses, profit lock ladder, pro chart (2 Dec 2026)

- Cut a trade that never worked at -0.5R (`ScalpEarlyCutR`), profit lock climbs
  +0.2R per +0.2R (`ScalpLockStepR`), no chasing past 2 ATR from M1 EMA21
  (`ScalpMaxStretchAtr`), no entry right after a 0.8 ATR candle against
  (`ScalpMaxAgainstBodyAtr`).
- Chart: FVG boxes with CE line + size, order blocks, BOS/CHoCH, sweep arrows,
  M15 premium/EQ/discount, key levels, triggers, risk/reward box per open trade,
  labels that never overlap.
- Undo: `~/.jj-ea-work/2026-12-02-v060/undo.sh` (back to v0.50).

### v0.70 — pace 2-3 trades per 5 minutes (2 Dec 2026)

- Cap 3 trades / 5 min, trend 45, ADX 15, confluence 50, 2 entries per candle;
  new tick-level PB EMA pullback setup; 15-minute pace report in Bot Activity.
- Risk limits unchanged. Undo: `~/.jj-ea-work/2026-12-02-v070/undo.sh` (back to v0.60).

### v0.80 — micro scalp defaults (2 Dec 2026)

- About 1 trade per minute (cap 5 / 5 min), 2-candle breakout, stop 0.6 ATR, bank +0.35R after 5 s,
  stop to +0.05R at +0.25R, out after 60 s if not in profit, max life 120 s. Risk limits unchanged.
- Undo: `~/.jj-ea-work/2026-12-02-v080-micro/undo.sh` (back to v0.70).

### v0.81 — 0.10 lot on normal accounts (2 Dec 2026)

- AUTO lot mode: 0.10 lot on normal (USD) accounts (`ScalpStandardLots`), 1.0 lot on cent
  accounts (`ScalpFixedLots`). A trade whose stop would lose more than 1% of the balance is
  still refused. Undo: `~/.jj-ea-work/2026-12-02-v081-lot01/undo.sh` (back to v0.80).

### v0.82 — lessons from the 2 Dec losses

- Stop never tighter than the ATR stop, no entry after a 0.5 ATR move in 10 s, bad-price
  memory 1.0 ATR, a setup losing 2 in a row rests 15 min. Undo:
  `~/.jj-ea-work/2026-12-02-v082-lessons/undo.sh` (back to v0.81).

### v0.90 — manual BUY / SELL buttons (2 Dec 2026)

- SELL / BUY buttons at the top of the panel; the bot manages the trade (see STRATEGY_LIBRARY).
- All buttons moved to the top and sections fit the chart height (they were cut off on a laptop chart).
- Panel shows OFFLINE when the broker connection drops (it used to show a blank STOPPED panel).
- Compile with `~/.jj-ea-work/compile.sh`. Undo: `~/.jj-ea-work/2026-12-02-v090-manual/undo.sh` (back to v0.82).

### v1.00 — instant profit, signal advisor, movable panel (2 Dec 2026)

- Every trade closes at its first small profit (broker-side target, `InstantProfitPoints` = 15); switches for manual and auto.
- Advisor box BUY / SELL / WAIT with goal and stop, sound, and a paper score (new file `ScalpAdvisor.mqh`).
- Drag the panel by its header; the position is remembered. Manual trades stay manual after a partial close.
- Undo: `~/.jj-ea-work/2026-12-02-v100-advisor/undo.sh` (back to v0.90).

### v1.10 — no early cut, wider stop, advisor from an 11-month test (2 Dec 2026)

- Early cut and flow-flip exit off, 15 minutes to come back, stop 1.5 ATR, lot shrinks to stay under 1% risk.
- Advisor NOW only when price is 3 ATR from EMA21 (trade back). Test results in STRATEGY_LIBRARY: no rule was a proven winner.
- Undo: `~/.jj-ea-work/2026-12-02-v110-patience/undo.sh` (back to v1.00).

### v1.20 — my lot, my exit, one-click CLOSE ALL (2 Dec 2026)

- Lot box and EXIT mode (ME / BOT TRAILS / FAST PROFIT) for button trades; CLOSE ALL is one click, retries and reports honestly.
- Undo: `~/.jj-ea-work/2026-12-02-v120-mylot/undo.sh` (back to v1.10).

### v1.30 — profit target in price and fast profit lock (2 Dec 2026)

- Profit row 0.20 / 0.50 / 1.00 / own; from +0.40 the stop moves into profit and follows 0.25 behind, in every exit mode.
- Undo: `~/.jj-ea-work/2026-12-02-v130-target/undo.sh` (back to v1.20).

### v1.40 — profit target in USD or PRICE (2 Dec 2026)

- Unit button next to the profit box, default USD (whole trade, like the MT5 Profit column).
- Undo: `~/.jj-ea-work/2026-12-02-v140-usd/undo.sh` (back to v1.30).

### v1.50 — ANY profit (2 Dec 2026)

- ANY button (default): closes at the first real profit, 2 ticks after spread. Undo: `~/.jj-ea-work/2026-12-02-v150-any/undo.sh` (back to v1.40).

### v1.60 — spam orders (2 Dec 2026)

- Repeated BUY / SELL clicks open more orders; x1 / x2 / x4 / x8 orders share one 1% risk. Undo: `~/.jj-ea-work/2026-12-02-v160-spam/undo.sh` (back to v1.50).

### v1.61 — daily loss limit off for testing, demo only (2 Dec 2026)

- `TestNoDailyLossLimit` (default true). Undo: `~/.jj-ea-work/2026-12-02-v161-nolimit/undo.sh` (back to v1.60).

### v2.00 — five-timeframe advisor and TREND 2R mode (2 Dec 2026)

- New file `MultiTimeframe.mqh`. BUY / SELL NOW only when M5, M15, H1, H4 and D1 agree. EXIT mode TREND 2R opens the tested trade (H1 ATR stop, 2R, 8 h).
- Test results and limits: STRATEGY_LIBRARY v2.00. Undo: `~/.jj-ea-work/2026-12-02-v200-trend/undo.sh` (back to v1.61).

### v2.10 — SCALP and LONG signal boxes, SCALP 15 MIN mode (2 Dec 2026)

- Tests and limits: STRATEGY_LIBRARY v2.10. Undo: `~/.jj-ea-work/2026-12-02-v210-two-signals/undo.sh` (back to v2.00).

### v2.21 — SMART EXIT, and no risk limit for the buttons on demo (2 Dec 2026)

- SMART EXIT is the default EXIT mode, also for the bot (`SmartExitAuto`). `TestNoRiskLimit` = buttons without the 1% limits, demo only.
- Undo: `~/.jj-ea-work/2026-12-02-v220-smart/undo.sh` (back to v2.10).

### v2.30 — fast lock on every price (2 Dec 2026)

- SMART EXIT: +1.00 in price locks +0.10, each further +1.00 lifts the lock. Undo: `~/.jj-ea-work/2026-12-02-v230-fastlock/undo.sh` (back to v2.21).

### v2.31 — SMART stop follows 1.00 behind the price all the time (2 Dec 2026)

- `SmartFollowPrice` (1.00) replaces the v2.30 steps. Undo: `~/.jj-ea-work/2026-12-02-v231-follow/undo.sh` (back to v2.30).

### v2.40 — NO TRADE NOW, and the total loss if all stops hit (2 Dec 2026)

- Undo: `~/.jj-ea-work/2026-12-02-v240-clear/undo.sh` (back to v2.31).

### v2.50 — Telegram helper, phone trades, faster locks (2 Dec 2026)

- EA event files + `telegram/jj_telegram.py` (launchd `com.jj.ea-telegram`). Copy the script to `~/.jj-ea-work/telegram/` after changes and restart with `control.sh stop` / `start`.
- `AdoptPhoneTrades`, script `JJ_Export_Ticks`. Undo: `~/.jj-ea-work/2026-12-02-v250-telegram/undo.sh` (back to v2.40).

### v2.60 — SMART stop keeps 60% of the live profit from +0.40 (2 Dec 2026)

- `SmartKeepFromPrice`, `SmartKeepPercent`. Undo: `~/.jj-ea-work/2026-12-02-v260-keep/undo.sh` (back to v2.50).

### v2.70 — GET READY, WATCHING updates, STRONG label (2 Dec 2026)

- Undo: `~/.jj-ea-work/2026-12-02-v270-ready/undo.sh` (back to v2.60 and the previous helper).

### v2.80 — SAFE button, cent default lot 0.10 (2 Dec 2026)

- New SAFE button between START AUTO and CLOSE ALL. ON at first start, remembered per account and symbol.
- `ScalpFixedLots` is now 0.10 (a saved panel lot or a saved input preset keeps its old value).
- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v2.90 — clean panel with open trades and history (2 Dec 2026)

- Panel preview without MT5: `python3 ~/.jj-ea-work/panel-preview/preview.py` compiles the real ScalpPanel.mqh and writes panel.svg.
- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.00 — wide two-column panel (2 Dec 2026)

- `python3 ~/.jj-ea-work/panel-preview/preview.py` renders five chart sizes and reports overlapping or cut texts.
- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.10 — SCALP box with market speed and waiting time (2 Dec 2026)

- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.20 — hold stop 10%, learning guard, next entry time (2 Dec 2026)

- Reload without open trades if possible: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.
- The Experts log says "can hold: stop keeps 10%" or "cannot hold: tight stop" whenever the stop mode changes.

### v3.30 — live SCALP analysis (2 Dec 2026)

- Reload without open trades if possible: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.40 — fixed 10% stop (2 Dec 2026)

- `SmartHoldAlways` (true = always 10%). Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.50 — learned triggers for SAFE, 1% size limit in SAFE (2 Dec 2026)

- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.60 — phone stops together, SAFE locks at once (2 Dec 2026)

- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.
- Check phone stop times: `cd ~/.jj-ea-work/2026-12-02-gold-lab && venv/bin/python phonewait.py`.

### v3.70 — market state, no SCALP signal against a fast market (2 Dec 2026)

- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.80 — market flow view with line chart (2 Dec 2026)

- New file `mt5/Include/ScalpFlow.mqh`; uses the standard MT5 library `Canvas/Canvas.mqh`.
- `python3 ~/.jj-ea-work/panel-preview/preview.py` renders 9 cases, f to i are the flow view.
- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.

### v3.90 — BUY signals with tested stops, FOLLOW button (3 Dec 2026)

- EA and Telegram helper belong together (the signal carries the lot).
- Reload: remove the EA, drag it onto XAUUSD M1 again, set `EnableNativeScalper=true`.
