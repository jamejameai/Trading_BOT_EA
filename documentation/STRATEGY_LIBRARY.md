# JJ Scalper Strategy Library

The rule book behind the JJ SCALPER PRO engine (EA v0.40). Every concept below is
written as an exact, testable rule, and each rule names the MQL5 code that
implements it. If a rule here and the code ever disagree, the code is wrong.

Market: **XAUUSD (gold), M1 execution**, with M5 / M15 / D1 context.
Accounts: **demo and Strategy Tester only** (the EA refuses real accounts).

---

## 0. Read this first: what this library can and cannot do

- ICT (Inner Circle Trader) and SMC (Smart Money Concepts) are **conventions, not a
  published standard**. Sources define the same term differently (for example,
  whether a break of structure means continuation or reversal). This library picks
  **one** definition per concept so the bot is consistent and measurable.
- None of the public sources reviewed publish independent backtests proving an
  edge. The bot therefore **measures every setup itself** (section 9) and pauses
  any setup that loses money.
- Regulators report that **74–89 % of retail CFD accounts lose money** (ESMA).
  No library, indicator or AI can guarantee profit on every trade or a 90 %+ win
  rate, and this bot cannot guarantee it either. What it can do is trade only with
  confluence, cut losers fast, bank winners early, stand aside during news and
  chaos, and report its real numbers so you can judge.

### Breakeven win rate

`breakeven win rate = 1 / (1 + reward ÷ risk)`, before spread and commission.

| Reward : risk | Win rate needed to break even |
|---|---|
| 0.25 : 1 | 80 % |
| 0.5 : 1 | 67 % |
| 1 : 1 | 50 % |
| 2 : 1 | 33 % |

A "90 % win rate" system is easy to build by taking tiny profits against big
stops, and it usually loses money overall. The numbers that matter are the
**profit factor** (gross win ÷ gross loss, above 1.0 means profitable) and the
**expectancy** (average result per trade). Both are on the panel.

The bot raises its win rate the honest way: the stop moves to entry + 0.1R at
+0.5R, and half the position is banked at +0.5R when the lot size allows it.
Many trades that would have been small losers become small winners, and the
losses stay capped at 1R.

---

## 1. Market flow (F) — `MarketFlow.mqh`

One score from −100 (strong sell flow) to +100 (strong buy flow), built from
closed bars only.

| Component | Points |
|---|---|
| M15 close above / below EMA50 | ±15 |
| M5 EMA21 above EMA50 **and** close above EMA21 (mirror for sell) | ±20 |
| M5 EMA50 slope (bar 1 vs bar 2) | ±10 |
| M1 EMA8 above / below EMA21 | ±15 |
| M1 close above / below EMA21 | ±5 |
| M1 swing structure: higher highs/lows minus lower highs/lows over 6 bars | ±15 |
| M1 RSI(7) above 55 / below 45 | ±10 |

The total (out of 90) is scaled to ±100.

**Regime gate.** No new trades when any of these holds:

- `SPIKE`: ATR(14) is more than 2.5× its 50-bar average (news or panic).
- `TOO QUIET`: ATR is below 0.4× its average.
- `CHOPPY`: the average of M1 and M5 ADX(14) is below 18.

Labels: `STRONG UP` ≥ 75, `UP` ≥ 55, `RANGE`, `DOWN` ≤ −55, `STRONG DOWN` ≤ −75.

---

## 2. Smart-money rules (S1–S6) — `SmcAnalysis.mqh`

All rules use closed bars only, so nothing repaints. The definitions match the
Python research code (`python/analysis/`).

### S1 Market structure (M5)

- **Swing high**: a bar whose high is strictly above the 2 bars on each side.
  Swing lows are the mirror (strength 2, the same as the Python research code).
- Take the two most recent swing highs (H1 older, H2 newer) and swing lows (L1, L2).
  - HH + HL → bullish; LH + LL → bearish; anything else → range.
- **Break**: one of the last 3 closed M5 bars closes beyond H2 (up) or L2 (down).
  - A break in the same direction as the swing trend → **BOS** (continuation).
  - A break against the swing trend → **CHoCH** (change of character).
- **Hard rule:** the bot never buys while M5 structure is bearish and never
  sells while it is bullish.

### S2 Liquidity sweep (M1)

Stops rest beyond obvious highs and lows. A sweep is price taking those stops
and failing to hold beyond them.

- Levels: the most recent confirmed M1 swing low/high (confirmed **before** the
  sweep candle) and the **previous day's high/low** (PDH/PDL).
- **Bullish sweep (sell-side liquidity taken):** within the last 3 closed M1
  candles, one candle's low trades below the level and the **close is back
  above** it. The bearish sweep is the mirror.
- **Trigger:** a break of that candle's high (bullish) or low (bearish).
- **Structural stop:** beyond the sweep wick, plus a buffer of 0.1 ATR.

### S3 Fair value gap (M1)

- Three candles A, B, C (C newest). **Bullish FVG**: low(C) > high(A), with a
  gap of at least 0.1 ATR. The bearish FVG is the mirror.
- **Unfilled**: no later candle has traded through the far edge.
- The most recent unfilled gap of each side is kept.

### S4 Order block (M1)

- **Displacement candle**: body ≥ 1.0 ATR and a close beyond the high (bullish)
  or low (bearish) of the 5 candles before it.
- **Bullish order block**: the last bearish candle within the 4 candles before a
  bullish displacement. The bearish order block is the mirror.
- **Invalid** once any candle closes beyond its far side.

### S5 Premium / discount (M15 dealing range)

- Range = the high and low of the last 32 closed M15 bars (8 hours).
- Position 0 %…100 %: **DISCOUNT** below 45 % (preferred for buys), **PREMIUM**
  above 55 % (preferred for sells), **EQUILIBRIUM** in between.

### S6 Sessions and ICT killzones (New York time)

ICT defines killzones in New York local time. The bot converts from UTC with US
daylight saving (2nd Sunday of March to 1st Sunday of November).

| Window (NY time) | Label | Killzone |
|---|---|---|
| 02:00–05:00 | London killzone | yes |
| 03:00–04:00, 10:00–11:00, 14:00–15:00 | Silver Bullet | yes |
| 07:00–10:00 | New York killzone | yes |
| 11:00–12:00 | London close | no 
| 20:00–02:00 | Asia | no |

Sources disagree by up to an hour on the boundaries, so treat the windows as a
convention. `ScalpKillzonesOnly=true` restricts trading to killzones. By default
killzones only add confluence points.

---

### S7 Key levels and FVG zones — `KeyLevels.mqh` (v0.50)

Rebuilt on every closed M1 bar and **drawn on the chart** (objects start with
`JJK_` and are removed with the EA):

| Drawn as | What | Tag |
|---|---|---|
| Amber dashed line | Prior-day high / low | PDH / PDL |
| Amber dashed line | Today's high / low (closed M1 bars) | DH / DL |
| Blue dashed line | Last 2 confirmed M15 swing highs / lows (strength 2) | SH / SL |
| Grey dashed line | Round numbers every `ScalpRoundLevelStep` ($5 on gold) | RN |
| Green / red box | Unfilled bullish / bearish FVG on M1 (30 bars) and M5 (24 bars) | FVG M1 / FVG M5 |
| Green / red dotted line | The armed entry trigger (`BUY >` / `SELL <`) | — |

- Levels closer than 0.3 ATR merge into one line (for example `PDL+RN`):
  several reasons at one price make a stronger level.
- A gap that price has partly traded into keeps only its **unfilled part**; a
  gap traded through completely disappears.
- "At a key level" (worth 10 confluence points) means price is within 0.5 ATR
  above support / below resistance, or inside / just outside an FVG of that side.

### Chart drawing (v0.60)

| On the chart | Meaning |
|---|---|
| Green / red box with border, dotted middle line | Bullish / bearish FVG; the dotted line is the 50% **CE** (consequent encroachment). The label shows timeframe and size; darker = partly filled |
| Blue / orange box | Bullish / bearish **order block** (S4) |
| Solid green / red line "BOS UP / CHoCH DOWN" | The M5 swing that was just broken (S1); dotted grey = swing not broken yet |
| Arrow "SSL swept / BSL swept" | Liquidity sweep candle (S2) |
| Dotted range lines, "EQ 50%", PREMIUM / DISCOUNT | M15 dealing range (S5) |
| Dashed lines (solid + thick when several reasons meet) | Key levels (S7) |
| Dotted "BUY TRIGGER / SELL TRIGGER" | The price the bot is waiting for |
| Red / green box on an open trade | Risk (entry→SL) and reward (entry→TP); turns green "PROFIT LOCK" once the stop is past entry. Live P/L in money and R |

Labels at the right edge are stacked so they never overlap, and are re-stacked
when you zoom or scroll.

## 3. Confluence score (0–100 per side)

| Evidence | Buy points | Sell points |
|---|---|---|
| Flow agrees (F ≥ +55 buy / ≤ −55 sell, RSI not stretched) | 25 | 25 |
| M5 structure agrees (S1) | 20 | 20 |
| Liquidity sweep in that direction (S2) | 15 | 15 |
| Unfilled FVG on that side (S3) | 10 | 10 |
| Valid order block on that side (S4) | 5 | 5 |
| At a key level / FVG zone on that side (S7) | 10 | 10 |
| Discount for buys / premium for sells (S5) | 10 | 10 |
| Inside a killzone (S6) | 5 | 5 |

A trade needs **confluence ≥ `ScalpMinConfluence` (60)**, flow agreement and
structure not against it. Example: flow 25 + structure 20 + sweep 15 = 60 →
allowed. Flow 25 + discount 10 + killzone 5 = 40 → refused. What the bot has
learned from its losses can raise this number (section 9).

---

## 4. Setups

On each closed M1 bar the bot picks at most one setup per side, in this order:

| Code | Setup | Arms when | Entry trigger | Stop |
|---|---|---|---|---|
| **SW** | Liquidity sweep | S2 sweep in the flow direction | Break of the sweep candle | Beyond the wick (structural) |
| **FV** | FVG retest | The last candle dipped into an unfilled FVG and closed back out | Break of that candle | Beyond the FVG (structural) |
| **BO** | Breakout | Neither of the above | Break of the 3-candle box | 0.7 × ATR |
| **ZT** | Level / FVG tap (v0.50; disabled by default) | Flow + structure agree and a key level or FVG zone sits below (buy) / above (sell) price | **Tick by tick:** price pulls back into the zone from outside, then bounces 0.20 ATR (at least 2 spreads) | Beyond the tap extreme / zone edge (structural) |

- Structural stops are clamped to 0.6–1.3 × the ATR stop.
- Lot size: % risk on USD accounts, fixed lots on cent accounts (with a risk cap).
- **Fast entry (v0.50):** a trigger is taken on a fresh cross, or on the first
  check after it is armed when price is already through it. Either way the bot
  never chases more than 0.25 ATR past the level.
- **ZT does not wait for a candle to close.** A zone is dropped if price breaks
  0.25 ATR through it, and a zone already traded is not traded again.
  The tap expires after `ScalpTapMaxSeconds` (180 s).
- ZT confluence counts the tap itself as the key-level evidence.
- `ScalpEnableZoneTapSetup` defaults to `false` pending more broker-demo
  validation. Re-enable it only for controlled demo testing; this setting does
  not establish that the setup is profitable.
- **Quiet markets:** if the spread is too big for the stop, the stop (and the
  target with it) is widened just enough, never beyond the 1.3× clamp. The lot
  size shrinks so the money at risk stays the same.
- When a trigger fires but no order goes out, Bot Activity shows
  `Skipped <side> <setup>: <reason>`.

---

## 5. Exits (in priority order, every tick)

1. **Re-anchor** the SL/TP to the real fill price when the fill slipped.
2. **Missing stop** → attach one, or close the position.
3. **High-impact news in ≤ 1 min** → close (spreads and slippage explode).
4. **Flow flips** (score ≤ −55 for a buy, ≥ +55 for a sell) → close.
5. **Time stop**: not secured after 180 s → close. Hard ride limit 900 s.
6. **Partial take**: at +0.5R, close 50 % (only when both parts are ≥ the
   broker's minimum lot).
7. **Break-even lock**: at +0.5R, the stop moves to entry + 0.1R.
8. **Candle trail**: from +0.6R, the stop sits under the last closed M1 low
   (buy) or above its high plus spread (sell).
9. **Strong flow with the trade** (|F| ≥ 75) and secured → **ride**: the TP
   moves out 0.5R when price gets within 0.25R of it (max 3 times).
   Otherwise a tight trail runs 0.35R behind price from +0.7R.

**Quick-scalp defaults (owner choice, 1 Dec):** stop 0.7 × ATR (structural
stops clamped to 0.6–1.3 × that), break-even lock +0.15R at +0.4R, no riding
(`ScalpRideStrongFlow=false`), **quick profit**: after 60 s any trade at
≥ +0.3R is closed, unsecured trades close at 120 s, all trades by 240 s.
When the % budget is below one minimum lot (fast market), the minimum lot is
used only if it risks ≤ 0.25 % of the balance.

The stop only ever moves in the trade's favour, in steps of at least 0.05R, at
most once per second.

---

### v0.60 expectancy rules (from the 2 Dec demo day)

On 2 Dec the bot won 3 of 5 trades but lost money: wins +0.21, +2.68, +0.45;
losses −2.32 and −2.84. **Win rate alone does not pay; average win vs average
loss does.** Both losses went straight against the entry and never showed a
profit. v0.60 adds:

- **No follow-through cut.** A trade whose best profit stayed below +0.25R and
  is now −0.5R is closed. A loser like that costs about half a stop, not a full
  one. Cost: a few trades that would have recovered are cut too.
- **Profit lock ladder.** +0.15R is locked at +0.4R, +0.35R at +0.6R, +0.55R at
  +0.8R (`ScalpLockStepR`), so a trade that ran far gives back less.
- **No chasing.** No entry when price is more than 2 ATR past the M1 EMA21 in
  the trade direction.
- **No entry right after a strong candle against.** A closed M1 candle with a
  body of 0.8 ATR or more against the trade means the other side is in
  control; wait one bar.

These rules are reasoned from the losses above, not proven by a backtest yet.
Run the Strategy Tester (section 10) to measure them.

### v0.70 pace: 2–3 trades per 5 minutes

- **Cap 3 trades per 5 minutes** (`ScalpMaxTradesPer5Min`; hard maximum 10).
  This is a ceiling, not a promise: the bot still trades only when a setup is
  valid.
- **Looser entry thresholds:** trend score 45 (was 55), ADX 15 (was 18),
  confluence 50 (was 60), up to 2 entries per M1 candle. After 2 losses in a
  row the bot asks for +5 confluence (was +10).
- **PB EMA pullback (new setup, tick by tick).** When the trend is stacked (M1
  EMA8 above EMA21 for buys, below for sells), flow and M5 structure agree,
  and price is beyond EMA8, a band from EMA8 to 0.15 ATR past EMA21 is armed.
  Price pulls back into it and bounces 0.20 ATR → enter. Stop beyond the
  pullback low / high. The band is drawn as "EMA pullback BUY/SELL zone".
- **Unchanged:** risk per trade, daily loss lock, max open positions, the stop
  and take profit on every order.
- **Pace report every 15 minutes** in Bot Activity, for example
  `15m: 3 trades | ready 9/15 bars | waited: trend too weak (4)`. Check whether
  the bot was waiting for a good reason before loosening it further.

### v0.80 micro scalp: many small trades, nothing held

| Setting | v0.70 | v0.80 |
|---|---|---|
| Trades per 5 minutes (cap) | 3 | **5** (about 1 per minute) |
| Breakout box | 3 candles | **2 candles** |
| Stop | 0.7 ATR | **0.6 ATR** |
| Bank the profit | +0.3R after 60 s | **+0.35R after 5 s** |
| Stop to profit | +0.15R at +0.4R | **+0.05R at +0.25R** |
| Out if not in profit | 120 s | **60 s** |
| Longest any trade lives | 240 s | **120 s** |

**The honest math.** A typical win is about +0.35R. A typical loss is about
−0.5R (early cut) up to −1R (full stop), plus spread on every trade. So this
style needs to win roughly **6 or 7 trades out of 10** to make money. More
trades also means more spread paid. Watch **Profit factor** (above 1.0 = making
money) on the panel, not the number of trades. If it stays under 1.0 after
about 50 trades, these settings are losing and need to change.

### v0.82 lessons from the losses of 2 Dec 09:30–09:45 (0.10 lot)

| # | Setup | Result | What happened |
|---|---|---|---|
| 1 | FV sell | +5.10 | quick profit |
| 2 | SW sell | +7.70 | quick profit, 39 pts slippage |
| 3 | SW sell | +5.00 | profit lock, 41 pts slippage |
| 4 | SW sell | −9.50 | cut early at −0.5R; same price as #3, 24 s later; 38 pts slippage |
| 5 | ZT sell | −10.00 | stop only $1.00 away, hit after 4 s |
| 6 | ZT sell | −8.20 | stop only $1.18 away, hit after 1 s |

Net −9.90. The early cut worked: #4 lost about half a stop instead of a full
one. Fixes:

1. **Stop never tighter than the ATR stop.** The old clamp allowed 0.6× the
   ATR stop (0.36 ATR ≈ $1), which noise hits within seconds. The clamp is now
   1.0–1.3× the ATR stop.
2. **Spike guard.** No new entry if price moved more than 0.5 ATR in the last
   10 seconds (`ScalpSpikeRangeAtr`). Fills inside spikes slipped 0.4 and were
   stopped within seconds.
3. **Bad-price memory widened** from 0.5 to 1.0 ATR. #5 and #6 were 1.8–1.9
   away from the losing price of #4 and slipped past the old radius.
4. **Setup rest.** A setup that loses 2 trades in a row rests for 15 minutes
   (`ScalpSetupRestLosses`, `ScalpSetupRestMinutes`), then comes back by
   itself. The panel shows `RESTING` in the setups table.

Also noted, not fixable in code: the terminal reaches MetaQuotes-Demo through
Hong Kong at **216 ms ping**. A VPS near the broker server cuts slippage.

## 6. Risk and pacing (hard limits in code)

| Rule | Default | Hard limit |
|---|---|---|
| Risk per trade | 0.10 % | 0.25 % |
| Trades per rolling 5 min | 10 (a ceiling, not a target) | 10 |
| Open positions | 2 | 3 |
| Seconds between entries | 20 | ≥ 5 |
| Take profit | 1.0R | ≥ 1.0R |
| Daily loss lock (whole account) | 2 % | 2 % |
| Daily profit lock | +2 % (stays locked until tomorrow) | — |
| Loss streak cooldown | off (0 min); set minutes to pause after 3 losses | — |
| Trading hours | 24 h (spread filter blocks the rollover) | — |
| Spread | ≤ 40 points and ≤ 25 % of the stop | — |

---

## 7. News (MetaTrader 5 economic calendar) — `NewsFilter.mqh`

- The bot reads **high-impact** scheduled events for `ScalpNewsCurrencies`
  (default `USD`, which drives gold): CPI, NFP, FOMC, GDP and similar.
- No new trades from 2 minutes before to 3 minutes after an event (always-on
  default; widen with `ScalpNewsBlockBeforeMin` / `ScalpNewsBlockAfterMin`).
  Open scalps are closed 1 minute before it.
- The panel always shows the next event and its countdown.
- **Limits:** only scheduled releases are known in advance. Unscheduled
  headlines (wars, surprise statements) cannot be predicted; the ATR spike gate
  is the defence. The calendar does **not** exist in the Strategy Tester, so
  backtests run without the news filter.

---

## 8. What the panel shows

- **Live analysis:** flow score and bar, ADX/RSI/ATR, M5 structure, session,
  last sweep, FVG/OB, zone, next news, and the **next entry** the bot is
  waiting for with its confluence.
- **Performance:** trades, win rate, profit factor and net for today / 7 days /
  30 days, plus average win, average loss, expectancy and worst losing run.
- **Setups:** trades, win %, net and status (LEARNING / ACTIVE / PAUSED / OFF)
  for SW, FV and BO.
- **Open positions:** type, lots, entry, SL, TP and live P/L.
- **Bot activity (live):** every decision with a timestamp — watching a setup,
  order filled, slippage fixed, stop secured, riding, partial profit, take
  profit or stop hit, news pause, setup auto-paused.

---

## 9. Self-learning (measured, not guessed)

- Results are counted **per position** from the broker's deal history (all
  partial closes summed), grouped by setup through the order comment
  `JJS r=<pts> s=<SW|FV|BO|ZT|PB> v=<lots>`.
- After **20 trades**, a setup whose **profit factor is below 1.0** over 30 days
  is **auto-paused**. It is re-enabled automatically if its 30-day numbers
  recover as old trades roll out of the window.
- **Learning from mistakes (v0.50)**, also read from broker history so it
  survives restarts:
  1. **Context memory.** Results are grouped by setup × side × session (ASIA,
     LONDON, NY, OTHER: 32 buckets). After 5 trades, a losing bucket needs
     +15 confluence. After 10 trades with profit factor < 0.5 it is
     **blocked**. Logged as `Learned: FV SELL ASIA (1W/4L) losing - needs conf +15`.
  2. **Bad price memory.** For 30 minutes after a losing trade, the bot will
     not enter the same side within 0.5 ATR of that losing entry price.
  3. **Streak discipline.** After 2 losses in a row it asks for +10 confluence
     (+20 after 3 or more) until the next win. It never pauses trading.
  The panel's **Learning** row shows the active rules.
- This is statistics, not a neural network. With a few hundred trades it is the
  honest kind of "learning" a small sample supports. A blocked context only
  recovers as its old trades leave the 30-day window.

---

## 10. How to validate before trusting it

1. **Strategy Tester**: XAUUSD, M1, *Every tick based on real ticks*, at least
   3 months, `EnableNativeScalper=true`. Read the profit factor, maximum
   drawdown and trade count, not only the win rate.
2. **Forward test on demo** for at least 2 weeks and compare with the backtest.
3. **Only then** tune one input at a time and re-test. Changing several inputs
   at once to fit the past (curve fitting) produces backtests that fail live.
4. Real money needs a separate, explicit decision, a VPS near the broker, and a
   review of `documentation/LIVE_READINESS_CHECKLIST.md`. The EA refuses real
   accounts until that work is done.

---

## Sources

- ICT killzones and Silver Bullet windows: [LuxAlgo — Silver Bullet](https://www.luxalgo.com/library/concept/silver-bullet/),
  [LuxAlgo — Killzones](https://www.luxalgo.com/library/concept/killzones/),
  [FXOpen — ICT Silver Bullet](https://fxopen.com/blog/en/what-is-the-ict-silver-bullet-strategy-and-how-does-it-work/amp/),
  [innercircletrader.net — killzone / silver bullet overlap](https://innercircletrader.net/tutorials/killzone-silver-bullet-overlap/),
  [fxnx — ICT killzones for XAUUSD](https://fxnx.com/en/blog/ict-killzones-master-xauusd-timing-maximum-profit)
- SMC structure, CHoCH and order blocks: [TradingView — SMC concepts](https://www.tradingview.com/education/smcconcepts),
  [MQL5 blog — Complete SMC guide](https://www.mql5.com/en/blogs/post/772364),
  [TradingView — order blocks ideas](https://www.tradingview.com/ideas/order-blocks)
- MT5 economic calendar: [MQL5 book — calendar filters](https://www.mql5.com/en/book/advanced/calendar/calendar_filter_custom),
  [MQL5 article — news filtering](https://www.mql5.com/en/articles/22580),
  [MQL5 article — backtesting news with static data](https://www.mql5.com/en/articles/22231)
- Retail loss rates: [ESMA — CFD restrictions](https://www.esma.europa.eu/node/84933)
