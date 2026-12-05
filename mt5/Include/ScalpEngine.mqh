//+------------------------------------------------------------------+
//| JJ SCALPER PRO engine — demo / Strategy Tester only                |
//|                                                                    |
//| Rule book: documentation/STRATEGY_LIBRARY.md                       |
//| Analysis per closed M1 bar:                                        |
//|   MarketFlow.mqh  trend / momentum / regime score (-100..+100)     |
//|   KeyLevels.mqh   S7 key levels (PDH/PDL, day H/L, M15 swings,     |
//|                   round numbers) + M1/M5 FVG zones, drawn on chart |
//|   SmcAnalysis.mqh ICT/SMC: structure, sweeps, FVG, OB, key level,  |
//|                   zone, killzones -> confluence 0..100 per side    |
//| Setups (bar setups re-planned per closed bar, tap setup per tick): |
//|   SW liquidity sweep -> break of the sweep candle                  |
//|   FV pullback into an unfilled FVG -> break of the reaction candle |
//|   BO micro-breakout of the last N candles                          |
//|   ZT price taps a key level / FVG zone and bounces -> enter at     |
//|      once (tick by tick, no waiting for the candle to close)       |
//|   PB trend pullback into the M1 EMA8/EMA21 band and bounce (tick)  |
//| Pace (v0.70): report every 15 min of what the bot waited for.      |
//| Heads-up (v2.70): GET READY at 80% of the SCALP signal (about half |
//| become a signal within 10 minutes), never an order by itself.      |
//| Keep most of it (v2.60): from +0.40 in price the SMART stop holds   |
//| 60% of the live profit (0.10 lot: 8 USD seen -> 4.80 USD locked),   |
//| or 1.00 behind the price once that is more.                        |
//| Phone (v2.50): trades opened in the MT5 phone app on this symbol    |
//| get stop, target and the chosen EXIT mode, like a panel click.     |
//| v2.50: SMART stop changes are sent to all trades without waiting   |
//| for each answer; every deal is logged once; events for Telegram.   |
//| Clear signals (v2.40): NO TRADE NOW without a signal, grey buttons,|
//| and the total loss if every open stop is hit.                      |
//| Fast lock (v2.31): on EVERY price, +1.00 puts the stop at +0.10    |
//| (earlier in a quiet market), then it follows 1.00 behind the price:|
//| +2.00 -> +1.00, +5.00 -> +4.00, +5.60 -> +4.60. Never backwards.   |
//| Test switch (v2.21): on a demo account the buttons may ignore the  |
//| 1% risk limits (TestNoRiskLimit). The bot's own trades never do.   |
//| SMART EXIT (v2.20): no fixed target. Live profit of 0.5 ATR puts   |
//| the stop into profit at once; at each M1 close the stop follows the|
//| best close, 1 ATR behind while M5+M15+H1 agree with the trade (wait|
//| for more), else 0.5 ATR behind (cut soon). Never backwards. 60 min.|
//| Two signals (v2.10): SCALP (M1 fade, 15 min) and LONG (5 timeframes)|
//| each with its own tested EXIT mode; see ScalpAdvisor.mqh.          |
//| TREND mode (v2.00): the buttons open the tested 5-timeframe trade: |
//| only with M5-M15-H1-H4-D1 all agreeing, stop 1 x H1 ATR, target 2R,|
//| no lock, no trailing, out after 8 h. CLOSE ALL always works.       |
//| Spam orders (v1.60): each BUY / SELL click opens one more order;   |
//| x1 / x2 / x4 / x8 orders share the same 1% risk (not 1% each).     |
//| ANY profit (v1.50): the target is the smallest real profit (2 price|
//| ticks after spread) at the broker; already past it at the fill ->  |
//| closed at the market at once, whatever the size.                   |
//| Target unit (v1.40): USD = money of the whole trade as in the MT5  |
//| Profit column (0.10 lot: 0.50 USD = 0.05 price), or PRICE.         |
//| Fast lock (v1.30), every exit mode: from +0.40 in price the stop   |
//| goes to profit and follows 0.25 behind, only ever tighter.         |
//| My lot + my exit (v1.20): the panel sets the lot of the buttons and|
//| who closes manual trades: ME (only CLOSE ALL, stop and 1R target), |
//| BOT (lock + trail) or AUTO PROFIT (the target; losers are left to  |
//| the stop and to CLOSE ALL).                                        |
//| Patience (v1.10, from an 11-month M1 test): no early cut, no flow  |
//| flip exit, stop 1.5 ATR, 15 min to come back. The stop stays, and  |
//| the lot shrinks so one stop never costs more than 1% of equity.    |
//| Profit target (v1.30, was instant profit): chosen on the panel in  |
//| price (0.20 / 0.50 / 1.00 / own) and set as a broker-side TP right |
//| after the fill; the EA closes it itself if that could not be set.  |
//| Advisor (v1.00): ScalpAdvisor.mqh says BUY / SELL / WAIT, no orders|
//| Manual (v0.90): BUY / SELL buttons open one protected trade at     |
//| once, also while auto trading is stopped; the bot manages it: cut  |
//| early, lock profit, trail the closed candle. Auto entries wait.    |
//| Lessons of 2 Dec (v0.82): stop never tighter than the ATR stop, no |
//| entry inside a price spike, wider bad-price memory, a setup that   |
//| loses twice in a row rests 15 min.                                 |
//| Micro scalp (v0.80): about 1 trade per minute (cap 5 / 5 min),     |
//| bank +0.35R after 5 s, stop at +0.05R from +0.25R, out after 60 s  |
//| if not in profit, nothing held over 2 min.                         |
//| Fast entry: an armed trigger that price already passed is taken on |
//| the first tick if it is within the chase limit.                    |
//| v0.60 entry quality: no entry far beyond M1 EMA21 (chasing) or     |
//| right after a strong candle against. Exits: a trade that never     |
//| worked is cut at -0.5R (not -1R); profit lock climbs with price.   |
//| Learning from mistakes (from broker history, survives restarts):   |
//|   losing setup+side+session needs more confluence (very bad =      |
//|   blocked), no repeat entry where a trade just lost, more          |
//|   confluence after 2 losses in a row until a win.                  |
//| Exits, in priority: re-anchor to fill, attach missing stop,        |
//| flat before high-impact news, flow flip, time stops, partial take, |
//| break-even lock, candle trail, ride strong flow / tight trail.     |
//| Statistics per setup; a losing setup pauses itself (adaptive).     |
//+------------------------------------------------------------------+
#ifndef JJ_SCALP_ENGINE_MQH
#define JJ_SCALP_ENGINE_MQH

#include <Trade/Trade.mqh>
#include "TradeExecutor.mqh"
#include "MarketFlow.mqh"
#include "SmcAnalysis.mqh"
#include "KeyLevels.mqh"
#include "ScalpAdvisor.mqh"
#include "ScalpTelegram.mqh"
#include "NewsFilter.mqh"
#include "ScalpStats.mqh"
#include "ScalpPanel.mqh"

enum ENUM_JJ_LOT_MODE
  {
   JJ_LOT_AUTO = 0,          // Auto: ScalpFixedLots on cent, ScalpStandardLots on normal accounts
   JJ_LOT_RISK_PERCENT = 1,  // Always size by % risk
   JJ_LOT_FIXED = 2          // Always use ScalpFixedLots
  };

enum ENUM_JJ_MANUAL_EXIT
  {
   JJ_EXIT_ME = 0,     // I close with CLOSE ALL (stop, fast lock and 1R target still work)
   JJ_EXIT_BOT = 1,    // Bot locks profit and trails the stop
   JJ_EXIT_SMART = 5,  // No fixed target: the stop locks profit, then waits or tightens with the trend
   JJ_EXIT_SCALP = 4,  // Tested scalp: only on the SCALP signal, 5 ATR stop, out after 15 min
   JJ_EXIT_TREND = 3,  // Tested trend trade: all 5 timeframes agree, H1 stop, 2R target
   JJ_EXIT_FAST = 2    // Auto profit: close at the profit target, never close a loser
  };

input group "Native fast scalper (demo / tester only)"
input bool   EnableNativeScalper           = false;
input bool   ScalpAutoStart                = false;
input long   ScalpMagicNumber              = 26012027;

input group "Scalper pace and risk"
input bool   AutoSignalOnly                = true;   // auto sends its ready entry to Telegram and opens NO order (Strategy Tester still trades)
input int    AutoSignalGapSeconds          = 120;    // seconds before the same side is sent again
input int    ScalpMaxTradesPer5Min         = 5;      // micro scalp: about 1 per minute (hard max 10)
input int    ScalpMinSecondsBetweenEntries = 10;
input int    ScalpMaxOpenPositions         = 2;
input int    ScalpMaxEntriesPerBar         = 2;
input double ScalpRiskPercent              = 0.10;
input ENUM_JJ_LOT_MODE ScalpLotMode        = JJ_LOT_AUTO;  // AUTO: fixed lots on cent accounts
input double ScalpFixedLots                = 0.10;   // cent accounts (USC): 0.10 cent lot = the 0.10 lot tested on the 3000 USD demo
input double ScalpStandardLots             = 0.10;   // normal (USD) accounts in AUTO mode, 0 = size by % risk
input double ScalpFixedLotMaxRiskPercent   = 1.0;    // refuse a fixed-lot trade above this

input group "Scalper market flow"
input int    ScalpMinFlowScore             = 45;
input int    ScalpStrongFlowScore          = 75;
input double ScalpMinAdx                   = 15.0;
input int    ScalpBreakoutBars             = 2;
input double ScalpMaxChaseAtr              = 0.25;
input double ScalpMaxAtrSpikeRatio         = 2.5;

input group "Scalper smart money (ICT / SMC)"
input bool   ScalpUseSmc                   = true;
input int    ScalpMinConfluence            = 50;
input bool   ScalpEnableSweepSetup         = true;
input bool   ScalpEnableFvgSetup           = true;
input bool   ScalpEnableBreakoutSetup      = false;  // 18-month & live tests: 2-bar micro breakouts lose on average
input bool   ScalpKillzonesOnly            = false;
input bool   ScalpInstantArmedEntry        = true;   // take an armed trigger price already passed (within chase limit)
input double ScalpMaxStretchAtr            = 2.0;    // no entry this far past M1 EMA21 (chasing), 0 = off
input double ScalpMaxAgainstBodyAtr        = 0.8;    // no entry right after a candle this big against, 0 = off

input group "Scalper key levels + FVG zones"
input bool   ScalpEnableZoneTapSetup       = false;  // paused by default pending more demo validation
input bool   ScalpEnableEmaPullbackSetup   = true;   // tick-by-tick pullback to M1 EMA8/21 in a trend
input double ScalpPullbackDepthAtr         = 0.15;   // band reaches this far beyond EMA21
input bool   ScalpDrawLevels               = true;   // draw FVG boxes, key levels, triggers
input double ScalpRoundLevelStep           = 5.0;    // round-number spacing in price, 0 = off
input double ScalpTapBounceAtr             = 0.20;   // bounce off the zone needed to enter
input int    ScalpTapMaxSeconds            = 180;    // a tap older than this is dropped

input group "Scalper learning from mistakes"
input bool   ScalpLearnFromMistakes        = true;
input int    ScalpLearnMinTrades           = 5;      // trades per setup+side+session before judging
input int    ScalpLearnPenalty             = 15;     // extra confluence for a losing context
input int    ScalpLearnStreakStep          = 5;      // extra confluence per loss after 2 in a row
input int    ScalpLearnLevelMinutes        = 30;     // no same-side re-entry where a trade just lost
input double ScalpLearnLevelAtr            = 1.0;    // radius of the bad-price memory
input int    ScalpSetupRestLosses          = 2;      // a setup losing this many in a row rests, 0 = off
input int    ScalpSetupRestMinutes         = 15;
input double ScalpSpikeRangeAtr            = 0.5;    // no entry if price moved this much in 10 s, 0 = off

input group "Scalper exits"
input double ScalpStopAtrMultiplier        = 1.5;    // room for normal noise; the lot shrinks to keep the 1% ceiling
input double ScalpTakeProfitRiskReward     = 1.0;
input double ScalpPartialAtR               = 0.5;
input double ScalpPartialPercent           = 50.0;
input double ScalpBreakEvenAtR             = 0.25;
input double ScalpBreakEvenLockR           = 0.05;
input double ScalpLockStepR                = 0.2;    // then lock +0.2R more for every +0.2R gained
input double ScalpEarlyCutR                = 0.0;    // 0 = off: no early cut (11-month test: it did not help)
input double ScalpEarlyCutMfeR             = 0.25;   // "never worked" = best profit stayed below this
input double ScalpCandleTrailStartR        = 0.6;
input double ScalpTrailStartR              = 0.7;
input double ScalpTrailDistanceR           = 0.35;
input bool   ScalpRideStrongFlow           = false;  // true = hold winners longer
input double ScalpTpExtendR                = 0.5;
input int    ScalpMaxTpExtensions          = 3;
input bool   ScalpCloseOnFlowFlip          = false;  // true = close when the flow turns against the trade
input int    ScalpQuickProfitSeconds       = 5;      // micro scalp: bank fast, 0 = off
input double ScalpQuickProfitR             = 0.35;   // bank profit >= this after the seconds above
input int    ScalpMaxHoldSeconds           = 900;    // time to come back before a losing trade is closed
input int    ScalpMaxRideSeconds           = 900;

input group "Instant profit: close every trade at the first small profit"
input ENUM_JJ_MANUAL_EXIT ManualExitMode    = JJ_EXIT_SMART;  // start value; the panel button changes it
input bool   BalancedPlan                  = true;   // SMART EXIT: stop 5 ATR, target the same distance, smaller lot, lock from 70% of the way (false = old 1.5 ATR stop, far target)
input bool   FollowMarketPlan               = true;   // stop and target follow the travel forecast of the next hour, HOLD / FAST label, FAST trades lock profit sooner (false = always 5 ATR)
input bool   SignalNotAgainst              = true;   // no auto signal while the last 5 minutes run against it (more than 0.5 ATR)
input bool   SmartExitAuto                 = true;   // SMART EXIT also for the bot's own trades (replaces the target below)
input double SmartLockAtPrice              = 1.00;   // profit in price that moves the stop into profit (sooner when 0.5 ATR is less)
input double SmartLockPrice                = 0.10;   // profit in price locked then
input double SmartKeepFromPrice            = 0.40;   // from this profit in price the stop keeps a share of it
input double SmartKeepPercent              = 60.0;   // share of the best live profit the stop holds, 0 = off
input double SmartFollowPrice              = 1.00;   // the stop then follows this far behind the live price, 0 = off
input bool   SmartHoldAlways               = true;   // the stop ALWAYS keeps the share below, never tighter; false = only while trend and candle can hold
input double SmartHoldPercent              = 10.0;   // share of the profit the stop keeps while trend and candle can hold, 0 = always tight
input double SmartHoldFollowPrice          = 0.0;    // while holding: also stay this far behind the price (3.00 = 30 USD at 0.10 lot), 0 = off
input bool   InstantProfitAuto             = true;   // the bot's own trades
input double SecureAtPrice                 = 0.40;   // profit in price that moves the stop into profit, 0 = off
input double SecureTrailPrice              = 0.25;   // the stop then follows this far behind the price
input double ProfitTargetPrice             = 0.50;   // start value, after spread, in the unit below (the panel changes both)
input bool   ProfitTargetAny               = true;   // start value: close at ANY profit, ignore the number below
input bool   ProfitTargetInMoney           = true;   // true = account money per trade, false = gold price

input group "Signal advisor (advice only, never sends orders)"
input bool   AdoptPhoneTrades              = true;   // protect and manage trades opened in the MT5 phone app
input bool   TelegramEvents                = true;   // write events for the Telegram helper (no internet in the EA)
input bool   AdvisorSound                  = true;   // sound on a new BUY NOW / SELL NOW

input group "Manual BUY / SELL buttons (bot manages the trade)"
input bool   SafeScalpStart                = true;   // start value of the SAFE button: one unlocked order at a time, pause
input bool   ScalpSellSignals              = false;  // SCALP SELL signals: no edge in 16 months of tests, BUY had a small one
input bool   ScalpSkipFastMarket           = true;   // no SCALP signal against a fast market (1.5 H1 ATR from the last hour's high or low)
input bool   LearnPauseAfterLoss           = true;   // buttons: 15 min no same side after a losing idea, also with SAFE off (2-3 Dec: 20 such ideas lost 645 USD)
input bool   LearnFromMyMistakes           = true;   // repeated losses, a losing burst or one loss above 2% switch SAFE on again
input int    ManualOrderSlots              = 4;      // start value: orders that share the 1% risk (1, 2, 4 or 8)
input double ManualStopAtrMultiplier       = 1.5;    // first stop distance in M1 ATR
input int    ManualEarlyCutSeconds         = 20;     // no early cut before this age (noise)
input double ManualLockAtR                 = 0.35;   // at this profit the stop moves past entry
input double ManualLockR                   = 0.15;   // profit locked then (climbs by ScalpLockStepR)
input double ManualCandleTrailAtR          = 0.5;    // from here the stop follows the last closed candle
input int    ManualMaxHoldSeconds          = 900;    // time to come back before a losing trade is closed

input group "Scalper news (MT5 economic calendar)"
input bool   ScalpNewsFilter               = false;  // false: show news, never pause
input string ScalpNewsCurrencies           = "USD";
input bool   ScalpNewsIncludeModerate      = false;
input int    ScalpNewsBlockBeforeMin       = 2;
input int    ScalpNewsBlockAfterMin        = 3;
input int    ScalpNewsFlatBeforeMin        = 1;

input group "Scalper self-learning (per-setup statistics)"
input bool   ScalpAdaptiveSetups           = true;
input int    ScalpAdaptiveMinTrades        = 20;
input double ScalpAdaptiveMinProfitFactor  = 1.0;

input group "Scalper filters and protection"
input int    ScalpMaxSpreadPoints          = 40;
input double ScalpMaxSpreadToStopRatio     = 0.25;
input int    ScalpMaxConsecutiveLosses     = 3;
input int    ScalpLossCooldownMinutes      = 0;      // 0 = no pause after losses
input bool   TestNoRiskLimit               = true;   // TESTING: buttons ignore the 1% risk limits, demo accounts only
input bool   TestNoDailyLossLimit          = true;   // TESTING: ignore the 2% daily loss limit, demo accounts only
input bool   TestNoDailyProfitLock         = true;   // TESTING: keep trading after the daily profit target, demo accounts only
input double ScalpDailyProfitTargetPercent = 2.0;
input int    ScalpSessionStartHour         = 0;
input int    ScalpSessionEndHour           = 24;
input int    ScalpSlippagePoints           = 20;

input group "Scalper panel"
input bool   ScalpShowPanel                = true;
input bool   ScalpPanelCompact             = false;
input int    ScalpPanelX                   = 12;
input int    ScalpPanelY                   = 20;
input int    ScalpPanelScale               = 0;      // % size, 0 = match screen DPI

#define JJ_SCALP_HARD_MAX_TRADES_5MIN       10
#define JJ_SCALP_HARD_MAX_OPEN              3
#define JJ_SCALP_HARD_MAX_ENTRIES_PER_BAR   3
#define JJ_SCALP_HARD_MAX_RISK_PERCENT      0.25
#define JJ_SCALP_HARD_MAX_FIXED_RISK        1.0    // same ceiling as combined open risk
#define JJ_SCALP_HARD_MIN_RISK_REWARD       1.0
#define JJ_SCALP_HARD_MIN_ENTRY_GAP_SECONDS 5
#define JJ_SCALP_HARD_MAX_HOLD_SECONDS      900
#define JJ_SCALP_HARD_MAX_RIDE_SECONDS      1800
#define JJ_SCALP_HARD_MAX_TP_EXTENSIONS     10
#define JJ_SCALP_WINDOW_SECONDS             300
#define JJ_SCALP_MAX_TICK_AGE_SECONDS       10
#define JJ_SCALP_SEND_ATTEMPTS              3
#define JJ_SCALP_FAILED_SEND_PAUSE_SECONDS  10
#define JJ_SCALP_MODIFY_THROTTLE_MS         1000
#define JJ_SCALP_MIN_SL_STEP_R              0.05
#define JJ_SCALP_TP_EXTEND_TRIGGER_R        0.25
#define JJ_SCALP_STATS_THROTTLE_MS          1000
#define JJ_SCALP_HISTORY_THROTTLE_MS        15000
#define JJ_SCALP_PANEL_THROTTLE_MS          500
#define JJ_SCALP_CLOSE_ATTEMPTS             3
#define JJ_SCALP_ANY_PROFIT_TICKS           2      // smallest profit that is worth a close
#define JJ_SCALP_SECURE_THROTTLE_MS         300    // fast lock: at most 3 stop moves per second
#define JJ_SMART_STOP_ATR                   1.5    // the first stop is this many ATR, so ATR = risk / 1.5
#define JJ_SMART_LOCK_ATR                   0.5    // live profit that moves the stop into profit
#define JJ_SMART_TIGHT_ATR                  0.5    // trend not with the trade: start and distance
#define JJ_SMART_WIDE_ATR                   1.0    // M5+M15+H1 with the trade: start and distance
#define JJ_SMART_RR                         5.0    // far broker-side target, the stop decides
#define JJ_TG_STATUS_SECONDS                5
#define JJ_SAFE_RISK_PERCENT        1.0     // SAFE: a click and every open stop together may cost this much
#define JJ_HOLD_MAX_AGAINST_ATR     0.5     // a last candle this big against the trade: cannot hold
#define JJ_HOLD_DATA_SECONDS        120     // older candle data counts as missing
#define JJ_HOLD_GRACE_MS            30000   // a data gap this long keeps the last answer
#define JJ_LIVE_THROTTLE_MS         200     // live SCALP line: at most 5 times a second
#define JJ_PHONE_RETRY_MS           1500    // send the stop of one phone trade again after this
#define JJ_FAST_MARKET_BARS         60      // M1 candles for the hour's high and low
#define JJ_FLOW_DRAW_MS             1000    // the flow chart is drawn at most once a second
#define JJ_PLAN_MAX_RISK_PERCENT    2.0     // SCALP and LONG plans have wide stops: never more than this per click
#define JJ_SAFE_PAUSE_SECONDS       900     // same side rests after a losing group
#define JJ_SAFE_SETTLE_MS           1000    // a new order needs a moment to show in the position list
#define JJ_READY_SCORE                      80     // % of the way to the SCALP signal
#define JJ_READY_REARM                      60
#define JJ_READY_GAP_SECONDS                600
#define JJ_SMART_SECONDS                    3600   // as tested
#define JJ_SCALP_SECURE_STEP_PRICE          0.05   // smaller improvements are not sent
#define JJ_SCALP_TRACKED_MAX                64
#define JJ_SCALP_COMMENT_PREFIX             "JJS r="
#define JJ_SCALP_TAP_BREAK_ATR              0.25   // zone counts as broken this far through
#define JJ_SCALP_SKIP_LOG_SECONDS           60
#define JJ_SCALP_EARLY_CUT_MIN_SECONDS      5
#define JJ_SCALP_TRADE_DRAW_MS              500
#define JJ_SCALP_MANY_DRAW_MS               2000   // more than 3 open trades: the boxes may wait, the stops may not
#define JJ_SCALP_REDRAW_MS                  300
#define JJ_SCALP_SIGNAL_GAP_SECONDS          60
#define JJ_SCALP_MANUAL_NOTE_MS             6000
#define JJ_SCALP_MANUAL_GAP_MS              150    // repeated clicks are wanted; this only drops echoes
#define JJ_TEST_MAX_OPEN                    50     // buttons with TestNoRiskLimit (position memory holds 64)
#define JJ_TEST_MAX_TRADES_5MIN             200
#define JJ_MANUAL_HARD_MAX_OPEN             8      // buttons only; the 1% combined risk is unchanged
#define JJ_MANUAL_HARD_MAX_TRADES_5MIN      40     // buttons only; the bot itself stays at 10
#define JJ_SCALP_PACE_REPORT_SECONDS        900
#define JJ_SCALP_SPIKE_WINDOW_MS            10000
#define JJ_SCALP_TICK_RING                  512
#define JJ_SCALP_WAIT_KINDS                 6
#define JJ_LEARN_BLOCKED                    1000
#define JJ_LEARN_OK                         0
#define JJ_LEARN_PENALTY                    1
#define JJ_LEARN_BLOCK                      2

//--- broker and execution
JJSymbolSpecification g_scalp_spec;
CTrade   g_scalp_trade;
ENUM_ORDER_TYPE_FILLING g_scalp_filling = ORDER_FILLING_FOK;
int      g_scalp_max_open = 1;
bool     g_scalp_ready = false;
bool     g_scalp_running = false;
bool     g_scalp_panel_on = false;
bool     g_scalp_compact = false;
double   g_manual_lot = 0.0;             // lot of the BUY / SELL buttons
ulong    g_seen_deal[JJ_SCALP_TRACKED_MAX];      // closing deals already logged
int      g_seen_deal_next = 0;
ulong    g_seen_phone[JJ_SCALP_TRACKED_MAX];     // phone trades already taken over
int      g_seen_phone_next = 0;
ulong    g_phone_sent_id[JJ_SCALP_TRACKED_MAX];  // stop sent, answer not seen yet
uint     g_phone_sent_ms[JJ_SCALP_TRACKED_MAX];
int      g_phone_sent_next = 0;
ulong    g_seen_lock[JJ_SCALP_TRACKED_MAX];      // positions whose first profit lock was reported
int      g_seen_lock_next = 0;
#define  JJ_LABEL_SECONDS 60                       // a trade is judged when it is new, never later
#define  JJ_LABEL_FOLLOWS 180                      // seconds after a SCALP BUY signal
#define  JJ_LABEL_GAP     10                       // one Telegram label per side and burst
ulong    g_label_id[JJ_SCALP_TRACKED_MAX];        // HOLD / FAST of a trade, decided once at its start
bool     g_label_hold[JJ_SCALP_TRACKED_MAX];
int      g_label_next = 0;
datetime g_label_told[2] = {0, 0};
uint     g_tg_status_ms = 0;
bool     g_ready_armed = true;                   // GET READY may be announced
datetime g_ready_time = 0;
int      g_watch = JJ_WATCH_NONE;                // every GET READY and every touch ends with YES or NO
int      g_watch_side = 1;
datetime g_watch_time = 0;
datetime g_watch_bar = 0;
datetime g_watch_quiet = 0;                      // no new touch message before this
string   g_watch_note = "";
datetime g_watch_note_time = 0;
double   g_sum13 = 0.0;                          // true ranges of the 13 closed candles
double   g_sum13_prev = 0.0;
datetime g_sum13_bar = 0;
bool     g_safe_scalp = true;            // SAFE button
datetime g_learn_done = 0;               // losing group that already switched SAFE on
datetime g_signal_log_bar = 0;
uint     g_safe_open_ms = 0;             // last accepted button order
int      g_manual_slots = 4;             // orders that share the 1% risk
int      g_manual_exit = JJ_EXIT_SMART;
double   g_profit_target = 0.50;         // profit target in the unit chosen on the panel
bool     g_target_any = true;            // close at any profit, the number is ignored
bool     g_target_money = true;          // true = account money per trade, false = price

//--- analysis, rebuilt once per closed M1 bar
JJMarketFlow g_scalp_flow;
JJSmcState   g_scalp_smc;
datetime g_scalp_bar_time = 0;
bool     g_scalp_buy_bias = false;
bool     g_scalp_sell_bias = false;
double   g_scalp_buy_level = 0.0;
double   g_scalp_sell_level = 0.0;
int      g_scalp_buy_setup = -1;
int      g_scalp_sell_setup = -1;
double   g_scalp_buy_stop_ref = 0.0;      // structural stop level, 0 = ATR stop
double   g_scalp_sell_stop_ref = 0.0;
int      g_scalp_buy_conf = 0;
int      g_scalp_sell_conf = 0;
double   g_scalp_atr = 0.0;
double   g_scalp_last_low = 0.0;          // last closed M1 candle
double   g_scalp_last_high = 0.0;
string   g_scalp_signal_note = "waiting";
string   g_scalp_armed_key = "";
int      g_scalp_entries_this_bar = 0;
double   g_scalp_prev_bid = 0.0;
bool     g_scalp_setup_paused[JJ_SETUP_COUNT];
bool     g_scalp_buy_fresh = false;      // armed this bar, not yet checked
bool     g_scalp_sell_fresh = false;

//--- key level / FVG tap setup (tick by tick)
struct JJTapState
  {
   bool     active;
   JJZone   zone;
   double   extreme;     // lowest bid (buy) / highest bid (sell) inside the zone
   datetime start;
   string   key;
  };
JJTapState g_scalp_tap_buy;
JJTapState g_scalp_tap_sell;
bool     g_scalp_zt_buy_ok = false;
bool     g_scalp_zt_sell_ok = false;
int      g_scalp_zt_buy_conf = 0;
int      g_scalp_zt_sell_conf = 0;
bool     g_scalp_setup_resting[JJ_SETUP_COUNT];
long     g_scalp_tick_msc[JJ_SCALP_TICK_RING];   // recent ticks for the spike guard
double   g_scalp_tick_bid[JJ_SCALP_TICK_RING];
int      g_scalp_tick_head = 0;
int      g_scalp_tick_count = 0;
bool     g_scalp_pb_buy_ok = false;
bool     g_scalp_pb_sell_ok = false;

//--- pace report: what the bot did / waited for, every 15 minutes
string   JJ_SCALP_WAIT_NAME[JJ_SCALP_WAIT_KINDS] =
  {"market quiet/choppy", "trend too weak", "RSI stretched", "structure against",
   "strong candle against", "confluence too low"};
datetime g_scalp_pace_start = 0;
int      g_scalp_pace_bars = 0;
int      g_scalp_pace_ready = 0;
int      g_scalp_pace_trades = 0;
int      g_scalp_pace_wait[JJ_SCALP_WAIT_KINDS];
string   g_scalp_used_zone[JJ_KL_MAX_TAPS];
int      g_scalp_used_next = 0;
string   g_scalp_skip_reason = "";
double   g_scalp_last_close = 0.0;      // last closed M1 candle, same moment as ema_m1
uint     g_hold_ms[2] = {0, 0};          // last real answer, BUY / SELL
int      g_hold_last[2] = {1, 1};
int      g_hold_mode[2] = {-1, -1};     // last stop mode told to the owner, BUY / SELL
double   g_scalp_last_body_atr = 0.0;   // last closed M1 candle body / ATR (+ bull, - bear)
uint     g_scalp_trade_draw_ms = 0;
uint     g_scalp_redraw_ms = 0;
uint     g_scalp_manual_ms = 0;
string   g_scalp_manual_note = "";     // why the last click was refused
uint     g_scalp_manual_note_ms = 0;
datetime g_scalp_signal_time[2];         // last announced signal: 0 = LONG, 1 = SCALP
int      g_scalp_signal_side[2];
ulong    g_scalp_setup_pos[JJ_SCALP_TRACKED_MAX];    // position -> setup, survives partial closes
int      g_scalp_setup_val[JJ_SCALP_TRACKED_MAX];
int      g_scalp_setup_next = 0;
datetime g_scalp_skip_time = 0;

//--- learning from mistakes
int      g_scalp_learn_rule[JJ_CONTEXT_COUNT];
bool     g_scalp_learn_loaded = false;
int      g_scalp_learn_active = 0;
int      g_scalp_streak_extra = 0;

//--- entry pacing
datetime g_scalp_entry_times[];
datetime g_scalp_last_attempt = 0;
datetime g_auto_signal_time[2] = {0, 0};   // last auto signal, BUY / SELL
datetime g_paper_until[2] = {0, 0};        // that signal is still running until here (its hold time)
double   g_paper_entry[2] = {0.0, 0.0};
double   g_paper_stop[2] = {0.0, 0.0};
double   g_paper_take[2] = {0.0, 0.0};
int      g_paper_setup[2] = {-1, -1};
int      g_auto_fail_count = 0;
double   g_auto_fail_price[JJ_FAIL_MAX];
int      g_auto_fail_side[JJ_FAIL_MAX];
datetime g_auto_fail_time[JJ_FAIL_MAX];
int      g_auto_setup_streak[JJ_SETUP_COUNT];
datetime g_auto_setup_last_loss[JJ_SETUP_COUNT];
datetime g_scalp_fade_time[2] = {0, 0};    // active SCALP signal window, BUY / SELL
datetime g_scalp_fade_until[2] = {0, 0};
double   g_scalp_fade_stop[2] = {0.0, 0.0};
double   g_scalp_fade_take[2] = {0.0, 0.0};
datetime g_scalp_pause_until = 0;

//--- per-position memory (keyed by POSITION_IDENTIFIER)
ulong    g_scalp_ids[];
double   g_scalp_risk[];
long     g_scalp_modify_msc[];
double   g_scalp_requested[];   // >0 while SL/TP still need re-anchoring to the fill
double   g_scalp_init_volume[];
double   g_scalp_best_r[];      // best profit in R reached so far (follow-through check)

//--- cached account/day statistics
long     g_scalp_stats_msc = 0;
long     g_scalp_history_msc = 0;
bool     g_scalp_stats_dirty = true;
int      g_scalp_history_window_entries = 0;
int      g_scalp_loss_streak = 0;
datetime g_scalp_last_loss_time = 0;
double   g_scalp_account_day_pnl_percent = 0.0;
double   g_scalp_account_day_pnl = 0.0;     // closed + open, account money
bool     g_scalp_daily_loss_lock = false;
bool     g_scalp_daily_profit_lock = false;
datetime g_scalp_profit_lock_day = 0;     // once hit, stays locked all day
string   g_scalp_block_reason = "";
string   g_scalp_state_text = "starting";
bool     g_scalp_news_was_blocking = false;
uint     g_scalp_panel_ms = 0;
uint     g_scalp_live_ms = 0;
uint     g_flow_draw_ms = 0;
double   g_market_high = 0.0;            // last 60 closed M1 candles
double   g_market_low = 0.0;
datetime g_market_bar = 0;
int      g_sit_why = JJ_SIT_LOADING;      // market situation of the last closed candle
datetime g_sit_bar = 0;
double   g_plan_atr = JJ_BAL_STOP_ATR;    // first stop in M1 ATR, from the travel forecast
double   g_travel = 0.0;                  // expected high - low of the next hour, 0 = not known
int      g_sit_run = 0;                   // candles in a row that disagree with the last message
bool     g_sit_good = false;              // the last message said GOOD
datetime g_pause_told[2] = {0, 0};
datetime g_bars_written = 0;              // last M1 candle in jj_m1.csv

//+------------------------------------------------------------------+
//| Guards                                                             |
//+------------------------------------------------------------------+
bool JJ_ScalpIsTester()
  {
   return(MQLInfoInteger(MQL_TESTER) != 0);
  }

bool JJ_ScalpAccountAllowed()
  {
   if(MQLInfoInteger(MQL_TESTER) != 0)
      return(true);
   return((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) ==
          ACCOUNT_TRADE_MODE_DEMO);
  }

// SAFE can only be switched off where no real money is at risk
bool JJ_SafeScalp()
  {
   return(g_safe_scalp ||
          !(JJ_ScalpIsTester() ||
            (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) ==
            ACCOUNT_TRADE_MODE_DEMO));
  }

// the daily loss limit may only be switched off where no real money is at risk
bool JJ_ScalpLossLimitOff()
  {
   return(TestNoDailyLossLimit &&
          (JJ_ScalpIsTester() ||
           (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) ==
           ACCOUNT_TRADE_MODE_DEMO));
  }

// the same for "daily profit target secured"
bool JJ_ScalpProfitLockOff()
  {
   return(TestNoDailyProfitLock &&
          (JJ_ScalpIsTester() ||
           (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) ==
           ACCOUNT_TRADE_MODE_DEMO));
  }

// the 1% limits of the BUY / SELL buttons, same rule: never off on a real account
bool JJ_ScalpRiskLimitOff()
  {
   return(TestNoRiskLimit &&
          (JJ_ScalpIsTester() ||
           (ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) ==
           ACCOUNT_TRADE_MODE_DEMO));
  }

// how many orders split the 1% (0 = no limit, test switch)
int JJ_ManualShare()
  {
   return(JJ_ScalpRiskLimitOff() ? 0 : g_manual_slots);
  }

bool JJ_ScalpInputsAreSafe(string &reason)
  {
   reason = "";
   if(ScalpMagicNumber <= 0 || ScalpMagicNumber > 2147483647)
      reason = "ScalpMagicNumber is invalid";
   else if(AutoSignalGapSeconds < 0)
      reason = "AutoSignalGapSeconds cannot be negative";
   else if(ScalpMaxTradesPer5Min < 1 ||
           ScalpMaxTradesPer5Min > JJ_SCALP_HARD_MAX_TRADES_5MIN)
      reason = "ScalpMaxTradesPer5Min must be 1..10";
   else if(ScalpMinSecondsBetweenEntries < JJ_SCALP_HARD_MIN_ENTRY_GAP_SECONDS)
      reason = "ScalpMinSecondsBetweenEntries must be at least 5";
   else if(ScalpMaxOpenPositions < 1 ||
           ScalpMaxOpenPositions > JJ_SCALP_HARD_MAX_OPEN)
      reason = "ScalpMaxOpenPositions must be 1..3";
   else if(ScalpMaxEntriesPerBar < 1 ||
           ScalpMaxEntriesPerBar > JJ_SCALP_HARD_MAX_ENTRIES_PER_BAR)
      reason = "ScalpMaxEntriesPerBar must be 1..3";
   else if(ScalpRiskPercent <= 0.0 ||
           ScalpRiskPercent > JJ_SCALP_HARD_MAX_RISK_PERCENT ||
           ScalpRiskPercent > JJ_MaximumRiskPercent)
      reason = "ScalpRiskPercent must be above 0 and at most 0.25";
   else if(ScalpFixedLots <= 0.0 || ScalpFixedLots > 100.0)
      reason = "ScalpFixedLots must be above 0 and at most 100";
   else if(ScalpStandardLots < 0.0 || ScalpStandardLots > 100.0)
      reason = "ScalpStandardLots must be 0 (use % risk) up to 100";
   else if(ScalpFixedLotMaxRiskPercent <= 0.0 ||
           ScalpFixedLotMaxRiskPercent > JJ_SCALP_HARD_MAX_FIXED_RISK)
      reason = "ScalpFixedLotMaxRiskPercent must be above 0 and at most 1.0";
   else if(ScalpMinFlowScore < 30 || ScalpMinFlowScore > 90)
      reason = "ScalpMinFlowScore must be 30..90";
   else if(ScalpStrongFlowScore <= ScalpMinFlowScore || ScalpStrongFlowScore > 100)
      reason = "ScalpStrongFlowScore must be above ScalpMinFlowScore and at most 100";
   else if(ScalpMinAdx < 5.0 || ScalpMinAdx > 50.0)
      reason = "ScalpMinAdx must be 5..50";
   else if(ScalpMinConfluence < 25 || ScalpMinConfluence > 100)
      reason = "ScalpMinConfluence must be 25..100";
   else if(!ScalpEnableSweepSetup && !ScalpEnableFvgSetup && !ScalpEnableBreakoutSetup &&
           !ScalpEnableZoneTapSetup && !ScalpEnableEmaPullbackSetup)
      reason = "enable at least one setup";
   else if(ScalpPullbackDepthAtr < 0.0 || ScalpPullbackDepthAtr > 1.0)
      reason = "ScalpPullbackDepthAtr must be 0..1.0";
   else if(ScalpMaxStretchAtr < 0.0 || (ScalpMaxStretchAtr > 0.0 && ScalpMaxStretchAtr < 0.5) ||
           ScalpMaxStretchAtr > 5.0)
      reason = "ScalpMaxStretchAtr must be 0 (off) or 0.5..5.0";
   else if(ScalpMaxAgainstBodyAtr < 0.0 ||
           (ScalpMaxAgainstBodyAtr > 0.0 && ScalpMaxAgainstBodyAtr < 0.3) ||
           ScalpMaxAgainstBodyAtr > 3.0)
      reason = "ScalpMaxAgainstBodyAtr must be 0 (off) or 0.3..3.0";
   else if(ScalpLockStepR < 0.05 || ScalpLockStepR > 1.0)
      reason = "ScalpLockStepR must be 0.05..1.0";
   else if(ScalpEarlyCutR < 0.0 || ScalpEarlyCutR >= 1.0 ||
           ScalpEarlyCutMfeR < 0.0 || ScalpEarlyCutMfeR > ScalpBreakEvenAtR)
      reason = "early-cut inputs are invalid (cut below 1R, MFE up to the break-even R)";
   else if(SecureAtPrice < 0.0 || (SecureAtPrice > 0.0 &&
           (SecureTrailPrice <= 0.0 || SecureTrailPrice >= SecureAtPrice)))
      reason = "SecureTrailPrice must be above 0 and below SecureAtPrice";
   else if(SmartKeepPercent < 0.0 || SmartKeepPercent > 90.0 || SmartKeepFromPrice < 0.10 ||
           SmartKeepFromPrice > 50.0)
      reason = "SmartKeepPercent must be 0..90 and SmartKeepFromPrice 0.10..50";
   else if(SmartFollowPrice < 0.0 || (SmartFollowPrice > 0.0 && SmartFollowPrice < 0.20) ||
           SmartFollowPrice > 50.0)
      reason = "SmartFollowPrice must be 0 (off) or 0.20..50";
   else if(SmartLockPrice <= 0.0 || SmartLockAtPrice < SmartLockPrice * 2.5 || SmartLockAtPrice > 50.0)
      reason = "SmartLockAtPrice must be at least 2.5 x SmartLockPrice and at most 50";
   else if(ProfitTargetPrice <= 0.0)
      reason = "ProfitTargetPrice must be above 0";
   else if(ManualOrderSlots != 1 && ManualOrderSlots != 2 && ManualOrderSlots != 4 &&
           ManualOrderSlots != 8)
      reason = "ManualOrderSlots must be 1, 2, 4 or 8";
   else if(ManualStopAtrMultiplier < 0.5 || ManualStopAtrMultiplier > 5.0 ||
           ManualEarlyCutSeconds < JJ_SCALP_EARLY_CUT_MIN_SECONDS || ManualEarlyCutSeconds > 300 ||
           ManualLockAtR <= 0.0 || ManualLockAtR >= ScalpTakeProfitRiskReward ||
           ManualLockR < 0.0 || ManualLockR >= ManualLockAtR ||
           ManualCandleTrailAtR < ManualLockAtR || ManualCandleTrailAtR > 3.0 ||
           ManualMaxHoldSeconds < 30 || ManualMaxHoldSeconds > JJ_SCALP_HARD_MAX_HOLD_SECONDS)
      reason = "manual trade inputs are invalid";
   else if(ScalpRoundLevelStep < 0.0)
      reason = "ScalpRoundLevelStep cannot be negative";
   else if(ScalpTapBounceAtr < 0.05 || ScalpTapBounceAtr > 1.0)
      reason = "ScalpTapBounceAtr must be 0.05..1.0";
   else if(ScalpTapMaxSeconds < 10 || ScalpTapMaxSeconds > 900)
      reason = "ScalpTapMaxSeconds must be 10..900";
   else if(ScalpLearnMinTrades < 3 || ScalpLearnMinTrades > 100 ||
           ScalpLearnPenalty < 0 || ScalpLearnPenalty > 40 ||
           ScalpLearnStreakStep < 0 || ScalpLearnStreakStep > 20 ||
           ScalpLearnLevelMinutes < 0 || ScalpLearnLevelMinutes > 240 ||
           ScalpLearnLevelAtr < 0.0 || ScalpLearnLevelAtr > 3.0)
      reason = "learning inputs are invalid";
   else if(ScalpSetupRestLosses < 0 || ScalpSetupRestLosses > 10 ||
           ScalpSetupRestMinutes < 1 || ScalpSetupRestMinutes > 240)
      reason = "setup rest inputs are invalid";
   else if(ScalpSpikeRangeAtr < 0.0 || (ScalpSpikeRangeAtr > 0.0 && ScalpSpikeRangeAtr < 0.2) ||
           ScalpSpikeRangeAtr > 3.0)
      reason = "ScalpSpikeRangeAtr must be 0 (off) or 0.2..3.0";
   else if(ScalpStopAtrMultiplier < 0.3 || ScalpStopAtrMultiplier > 5.0)
      reason = "ScalpStopAtrMultiplier must be 0.3..5.0";
   else if(ScalpTakeProfitRiskReward < JJ_SCALP_HARD_MIN_RISK_REWARD ||
           ScalpTakeProfitRiskReward > 5.0)
      reason = "ScalpTakeProfitRiskReward must be 1.0..5.0";
   else if(ScalpPartialPercent < 0.0 || ScalpPartialPercent > 90.0)
      reason = "ScalpPartialPercent must be 0..90";
   else if(ScalpPartialAtR <= 0.0 || ScalpPartialAtR >= ScalpTakeProfitRiskReward)
      reason = "ScalpPartialAtR must be above 0 and below the take-profit R";
   else if(ScalpBreakEvenAtR <= 0.0 || ScalpBreakEvenAtR >= ScalpTakeProfitRiskReward)
      reason = "ScalpBreakEvenAtR must be above 0 and below the take-profit R";
   else if(ScalpBreakEvenLockR < 0.0 || ScalpBreakEvenLockR >= ScalpBreakEvenAtR)
      reason = "ScalpBreakEvenLockR must be 0..below ScalpBreakEvenAtR";
   else if(ScalpCandleTrailStartR < ScalpBreakEvenAtR || ScalpCandleTrailStartR > 3.0)
      reason = "ScalpCandleTrailStartR must be from ScalpBreakEvenAtR to 3.0";
   else if(ScalpTrailStartR < ScalpBreakEvenAtR ||
           ScalpTrailDistanceR <= 0.0 ||
           ScalpTrailDistanceR >= ScalpTrailStartR)
      reason = "trailing inputs are inconsistent";
   else if(ScalpTpExtendR < 0.1 || ScalpTpExtendR > 3.0)
      reason = "ScalpTpExtendR must be 0.1..3.0";
   else if(ScalpMaxTpExtensions < 0 ||
           ScalpMaxTpExtensions > JJ_SCALP_HARD_MAX_TP_EXTENSIONS)
      reason = "ScalpMaxTpExtensions must be 0..10";
   else if(ScalpQuickProfitSeconds < 0 || ScalpQuickProfitSeconds > 900 ||
           ScalpQuickProfitR <= 0.0 || ScalpQuickProfitR >= ScalpTakeProfitRiskReward)
      reason = "quick-profit inputs are invalid";
   else if(ScalpMaxHoldSeconds < 30 ||
           ScalpMaxHoldSeconds > JJ_SCALP_HARD_MAX_HOLD_SECONDS)
      reason = "ScalpMaxHoldSeconds must be 30..900";
   else if(ScalpMaxRideSeconds < ScalpMaxHoldSeconds ||
           ScalpMaxRideSeconds > JJ_SCALP_HARD_MAX_RIDE_SECONDS)
      reason = "ScalpMaxRideSeconds must be from ScalpMaxHoldSeconds to 1800";
   else if(ScalpNewsBlockBeforeMin < 0 || ScalpNewsBlockBeforeMin > 240 ||
           ScalpNewsBlockAfterMin < 0 || ScalpNewsBlockAfterMin > 240 ||
           ScalpNewsFlatBeforeMin < 0 || ScalpNewsFlatBeforeMin > ScalpNewsBlockBeforeMin)
      reason = "news minutes are invalid (flat-before must not exceed block-before)";
   else if(ScalpAdaptiveMinTrades < 5 || ScalpAdaptiveMinProfitFactor < 0.5 ||
           ScalpAdaptiveMinProfitFactor > 3.0)
      reason = "adaptive inputs are invalid";
   else if(ScalpBreakoutBars < 2 || ScalpBreakoutBars > 20)
      reason = "ScalpBreakoutBars must be 2..20";
   else if(ScalpMaxChaseAtr <= 0.0 || ScalpMaxChaseAtr > 1.0)
      reason = "ScalpMaxChaseAtr must be above 0 and at most 1.0";
   else if(ScalpMaxSpreadPoints < 0)
      reason = "ScalpMaxSpreadPoints cannot be negative";
   else if(ScalpMaxSpreadToStopRatio <= 0.0 || ScalpMaxSpreadToStopRatio > 0.5)
      reason = "ScalpMaxSpreadToStopRatio must be above 0 and at most 0.5";
   else if(ScalpMaxAtrSpikeRatio < 1.2)
      reason = "ScalpMaxAtrSpikeRatio must be at least 1.2";
   else if(ScalpMaxConsecutiveLosses < 1 || ScalpLossCooldownMinutes < 0 ||
           ScalpLossCooldownMinutes > 240)
      reason = "loss-streak inputs are invalid (cooldown 0..240 minutes, 0 = off)";
   else if(ScalpDailyProfitTargetPercent < 0.0)
      reason = "ScalpDailyProfitTargetPercent cannot be negative";
   else if(ScalpSessionStartHour < 0 || ScalpSessionStartHour > 23 ||
           ScalpSessionEndHour < 1 || ScalpSessionEndHour > 24 ||
           ScalpSessionStartHour == ScalpSessionEndHour)
      reason = "session hours are invalid";
   else if(ScalpSlippagePoints < 0 || ScalpSlippagePoints > 200)
      reason = "ScalpSlippagePoints must be 0..200";
   else if(ScalpPanelX < 0 || ScalpPanelX > 3000 || ScalpPanelY < 0 || ScalpPanelY > 3000)
      reason = "panel position is invalid";
   else if(ScalpPanelScale != 0 && (ScalpPanelScale < 50 || ScalpPanelScale > 400))
      reason = "ScalpPanelScale must be 0 (auto) or 50..400";
   else if(JJ_DailyLossLimitPercent <= 0.0 ||
           JJ_DailyLossLimitPercent > JJ_HARD_MAX_DAILY_LOSS_PERCENT)
      reason = "daily loss limit is outside hard limits";
   return(reason == "");
  }

//+------------------------------------------------------------------+
//| Small helpers                                                      |
//+------------------------------------------------------------------+
double JJ_ScalpAlign(const double price)
  {
   return(JJ_AlignPriceToTick(price, g_scalp_spec.tick_size, g_scalp_spec.digits));
  }

string JJ_ScalpPrice(const double price)
  {
   return(DoubleToString(price, g_scalp_spec.digits));
  }

string JJ_ScalpMoney(const double value)
  {
   return((value >= 0.0 ? "+" : "") + DoubleToString(value, 2));
  }

double JJ_ScalpBrokerMinDistance()
  {
   long points = (long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long freeze = (long)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return((double)MathMax(points, freeze) * g_scalp_spec.point);
  }

// opened by hand in the MT5 phone app on this symbol
bool JJ_IsPhonePosition()
  {
   return(AdoptPhoneTrades && PositionGetString(POSITION_SYMBOL) == _Symbol &&
          PositionGetInteger(POSITION_MAGIC) == 0 &&
          (ENUM_POSITION_REASON)PositionGetInteger(POSITION_REASON) == POSITION_REASON_MOBILE);
  }

bool JJ_ScalpIsOwnPosition()
  {
   return((PositionGetString(POSITION_SYMBOL) == _Symbol &&
           PositionGetInteger(POSITION_MAGIC) == ScalpMagicNumber) || JJ_IsPhonePosition());
  }

int JJ_ScalpOpenCount()
  {
   int count = 0;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0)
         continue;
      if(JJ_ScalpIsOwnPosition())
         count++;
     }
   return(count);
  }

// Setup of the selected position. The broker may replace the position comment
// after a partial close, so the answer is remembered and, after a restart,
// read from the opening deal.
void JJ_ScalpRememberSetup(const ulong id, const int setup)
  {
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(g_scalp_setup_pos[i] == id)
         return;
   g_scalp_setup_pos[g_scalp_setup_next] = id;
   g_scalp_setup_val[g_scalp_setup_next] = setup;
   g_scalp_setup_next = (g_scalp_setup_next + 1) % JJ_SCALP_TRACKED_MAX;
  }

int JJ_ScalpSetupOfPosition()
  {
   if(JJ_IsPhonePosition())
      return(JJ_SETUP_MANUAL);
   ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(id != 0 && g_scalp_setup_pos[i] == id)
         return(g_scalp_setup_val[i]);
   int setup = JJ_SetupIndexFromComment(PositionGetString(POSITION_COMMENT));
   if(setup < 0)
     {
      if(!HistorySelectByPosition(id) || HistoryDealsTotal() == 0)
         return(-1);   // history not loaded yet: ask again on the next tick
      for(int d = 0; d < HistoryDealsTotal() && setup < 0; d++)
        {
         ulong deal = HistoryDealGetTicket(d);
         if(deal != 0 && (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_IN)
            setup = JJ_SetupIndexFromComment(HistoryDealGetString(deal, DEAL_COMMENT));
        }
     }
   JJ_ScalpRememberSetup(id, setup);
   return(setup);
  }

// the selected position was opened with the BUY / SELL buttons
bool JJ_ScalpIsManualPosition()
  {
   return(JJ_ScalpSetupOfPosition() >= JJ_SETUP_MANUAL);
  }

// TREND and SCALP trades follow their tested plan: stop, target and time limit only
bool JJ_PlanSetup(const int setup)
  {
   return(setup == JJ_SETUP_TREND || setup == JJ_SETUP_SCALP);
  }

double JJ_PlanStop(const int setup)
  {
   return(setup == JJ_SETUP_TREND ? g_mtf.atr_h1 * JJ_TREND_STOP_ATR :
          g_scalp_atr * JJ_FADE_STOP_ATR * g_plan_atr / JJ_BAL_STOP_ATR);
  }

double JJ_PlanRR(const int setup)
  {
   return(setup == JJ_SETUP_TREND ? JJ_TREND_RR : 1.0);
  }

int JJ_PlanSeconds(const int setup)
  {
   return(setup == JJ_SETUP_TREND ? JJ_TREND_MAX_SECONDS : JJ_FADE_SECONDS);
  }

int JJ_PlanSetupOfMode()
  {
   return(g_manual_exit == JJ_EXIT_TREND ? JJ_SETUP_TREND :
          (g_manual_exit == JJ_EXIT_SCALP ? JJ_SETUP_SCALP : JJ_SETUP_MANUAL));
  }

// price distance that earns the panel target with this volume (rounded up to a
// whole tick, so the money is never less than asked)
double JJ_ScalpTargetDistance(const double volume)
  {
   if(g_target_any)
      return(JJ_SCALP_ANY_PROFIT_TICKS * g_scalp_spec.tick_size);
   if(!g_target_money)
      return(g_profit_target);
   double per_price = volume * g_scalp_spec.tick_value / g_scalp_spec.tick_size;
   if(per_price <= 0.0)
      return(0.0);
   double ticks = MathCeil(g_profit_target / per_price / g_scalp_spec.tick_size - 1e-6);
   return(MathMax(2.0, ticks) * g_scalp_spec.tick_size);
  }

// the target distance for this kind of trade, 0 = no automatic target
double JJ_ScalpInstantDistance(const bool manual, const double volume)
  {
   return((manual ? g_manual_exit == JJ_EXIT_FAST : InstantProfitAuto && !SmartExitAuto)
          ? JJ_ScalpTargetDistance(volume) : 0.0);
  }

// SMART EXIT manages this kind of trade (TREND / SCALP plans never use it)
bool JJ_SmartOn(const bool manual)
  {
   return(manual ? g_manual_exit == JJ_EXIT_SMART : SmartExitAuto);
  }

bool JJ_BalancedOn(const bool manual)
  {
   return(BalancedPlan && JJ_SmartOn(manual));
  }

// first stop in M1 ATR
double JJ_StopAtr(const bool manual)
  {
   return(JJ_BalancedOn(manual) ? g_plan_atr : (manual ? ManualStopAtrMultiplier : ScalpStopAtrMultiplier));
  }

// first stop distance of the BUY / SELL buttons in the current exit mode
double JJ_ButtonStop()
  {
   int setup = JJ_PlanSetupOfMode();
   return(JJ_PlanSetup(setup) ? JJ_PlanStop(setup) : g_scalp_atr * JJ_StopAtr(true));
  }

// lot of the buttons: the balanced plan has a wider stop, so the same money buys fewer lots
double JJ_ButtonLot()
  {
   if(!JJ_BalancedOn(true))
      return(g_manual_lot);
   return(NormalizeDouble(JJ_BalancedLot(g_manual_lot, ManualStopAtrMultiplier, g_plan_atr, g_scalp_spec.lot_step,
                                         g_scalp_spec.minimum_lot), 8));
  }

double JJ_TargetRR(const bool manual)
  {
   return(JJ_BalancedOn(manual) ? 1.0 : JJ_SmartOn(manual) ? JJ_SMART_RR : ScalpTakeProfitRiskReward);
  }

// the bigger picture is with the trade: wait for more
bool JJ_SmartWait(const int side)
  {
   return(g_mtf.ready && g_mtf.trend[0] + g_mtf.trend[1] + g_mtf.trend[2] == 3 * side);
  }

bool JJ_ScalpManualOpen()
  {
   for(int index = PositionsTotal() - 1; index >= 0; index--)
      if(PositionGetTicket(index) != 0 && JJ_ScalpIsOwnPosition() && JJ_ScalpIsManualPosition())
         return(true);
   return(false);
  }

// selects the position and returns its ticket, or 0
ulong JJ_ScalpSelectPosition(const ulong identifier)
  {
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER) == identifier)
         return(ticket);
     }
   return(0);
  }

int JJ_ScalpFindTracked(const ulong id)
  {
   for(int index = 0; index < ArraySize(g_scalp_ids); index++)
      if(g_scalp_ids[index] == id)
         return(index);
   return(-1);
  }

void JJ_ScalpTrack(const ulong id, const double risk_distance)
  {
   int index = JJ_ScalpFindTracked(id);
   if(index < 0)
     {
      int size = ArraySize(g_scalp_ids);
      if(size >= JJ_SCALP_TRACKED_MAX)
        {
         // drop the oldest entry; positions live minutes, not hours
         for(int shift = 1; shift < size; shift++)
           {
            g_scalp_ids[shift - 1] = g_scalp_ids[shift];
            g_scalp_risk[shift - 1] = g_scalp_risk[shift];
            g_scalp_modify_msc[shift - 1] = g_scalp_modify_msc[shift];
            g_scalp_requested[shift - 1] = g_scalp_requested[shift];
            g_scalp_init_volume[shift - 1] = g_scalp_init_volume[shift];
            g_scalp_best_r[shift - 1] = g_scalp_best_r[shift];
           }
         size--;
        }
      ArrayResize(g_scalp_ids, size + 1);
      ArrayResize(g_scalp_risk, size + 1);
      ArrayResize(g_scalp_modify_msc, size + 1);
      ArrayResize(g_scalp_requested, size + 1);
      ArrayResize(g_scalp_init_volume, size + 1);
      ArrayResize(g_scalp_best_r, size + 1);
      index = size;
      g_scalp_best_r[index] = 0.0;
      g_scalp_modify_msc[index] = 0;
      g_scalp_requested[index] = 0.0;
      g_scalp_init_volume[index] = 0.0;
     }
   g_scalp_ids[index] = id;
   g_scalp_risk[index] = risk_distance;
  }

double JJ_ScalpRiskDistanceFor(const ulong id,
                               const ENUM_POSITION_TYPE type,
                               const double open_price,
                               const double stop_loss)
  {
   int index = JJ_ScalpFindTracked(id);
   if(index >= 0 && g_scalp_risk[index] > 0.0)
      return(g_scalp_risk[index]);

   // after a restart: recover the initial risk from the order comment
   string comment = PositionGetString(POSITION_COMMENT);
   int at = StringFind(comment, JJ_SCALP_COMMENT_PREFIX);
   if(at >= 0)
     {
      long points = StringToInteger(
         StringSubstr(comment, at + StringLen(JJ_SCALP_COMMENT_PREFIX))
      );
      if(points > 0)
        {
         double distance = (double)points * g_scalp_spec.point;
         JJ_ScalpTrack(id, distance);
         return(distance);
        }
     }

   // stop still on the losing side: that distance is the risk
   if(stop_loss > 0.0)
     {
      if(type == POSITION_TYPE_BUY && stop_loss < open_price)
         return(open_price - stop_loss);
      if(type == POSITION_TYPE_SELL && stop_loss > open_price)
         return(stop_loss - open_price);
     }

   if(g_scalp_atr > 0.0)
      return(g_scalp_atr * ScalpStopAtrMultiplier);
   return(0.0);
  }

// best profit (in R) a position has reached; unknown positions start now
double JJ_ScalpBestR(const ulong id, const double profit_r)
  {
   int index = JJ_ScalpFindTracked(id);
   if(index < 0)
      return(profit_r);
   if(profit_r > g_scalp_best_r[index])
      g_scalp_best_r[index] = profit_r;
   return(g_scalp_best_r[index]);
  }

// initial volume: memory first, then the "v=" part of the order comment
double JJ_ScalpInitialVolume(const ulong id)
  {
   int index = JJ_ScalpFindTracked(id);
   if(index >= 0 && g_scalp_init_volume[index] > 0.0)
      return(g_scalp_init_volume[index]);
   string comment = PositionGetString(POSITION_COMMENT);
   int at = StringFind(comment, "v=");
   if(at < 0)
      return(0.0);
   double volume = StringToDouble(StringSubstr(comment, at + 2));
   if(volume > 0.0 && index >= 0)
      g_scalp_init_volume[index] = volume;
   return(volume);
  }

void JJ_ScalpPruneEntryTimes(const datetime now)
  {
   int kept = 0;
   for(int index = 0; index < ArraySize(g_scalp_entry_times); index++)
     {
      if(now - g_scalp_entry_times[index] < JJ_SCALP_WINDOW_SECONDS)
        {
         g_scalp_entry_times[kept] = g_scalp_entry_times[index];
         kept++;
        }
     }
   ArrayResize(g_scalp_entry_times, kept);
  }

int JJ_ScalpEntriesInWindow(const datetime now)
  {
   JJ_ScalpPruneEntryTimes(now);
   // the larger of memory and broker history: survives restarts and
   // cannot be undercounted while history is catching up after a fill
   return(MathMax(ArraySize(g_scalp_entry_times), g_scalp_history_window_entries));
  }

ENUM_ORDER_TYPE_FILLING JJ_ScalpFillingMode()
  {
   long modes = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   ENUM_SYMBOL_TRADE_EXECUTION execution =
      (ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE);
   if((modes & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return(ORDER_FILLING_FOK);
   if((modes & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return(ORDER_FILLING_IOC);
   if(execution == SYMBOL_TRADE_EXECUTION_MARKET)
      return(ORDER_FILLING_IOC);
   return(ORDER_FILLING_RETURN);
  }

bool JJ_ScalpSetupAllowed(const int setup)
  {
   if(setup < 0 || setup >= JJ_SETUP_COUNT || g_scalp_setup_paused[setup] ||
      g_scalp_setup_resting[setup])
      return(false);
   if(setup >= JJ_SETUP_MANUAL)
      return(false);   // never opened by the bot itself
   if(setup == JJ_SETUP_SWEEP)
      return(ScalpEnableSweepSetup);
   if(setup == JJ_SETUP_FVG)
      return(ScalpEnableFvgSetup);
   if(setup == JJ_SETUP_ZONE_TAP)
      return(ScalpEnableZoneTapSetup);
   if(setup == JJ_SETUP_PULLBACK)
      return(ScalpEnableEmaPullbackSetup);
   return(ScalpEnableBreakoutSetup);
  }

//+------------------------------------------------------------------+
//| START / STOP state (survives terminal restarts)                    |
//+------------------------------------------------------------------+
string JJ_ScalpRunKey()
  {
   string base = "JJS_RUN_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) +
                 "_" + IntegerToString(ScalpMagicNumber);
   string with_symbol = base + "_" + _Symbol;
   return(StringLen(with_symbol) <= 63 ? with_symbol : base);
  }

bool JJ_ScalpLoadRunState()
  {
   if(JJ_ScalpIsTester())
      return(true);   // backtests always trade
   string key = JJ_ScalpRunKey();
   if(GlobalVariableCheck(key))
      return(GlobalVariableGet(key) > 0.5);
   return(ScalpAutoStart);
  }

void JJ_ScalpSetRunning(const bool run)
  {
   g_scalp_running = run;
   if(!JJ_ScalpIsTester())
      GlobalVariableSet(JJ_ScalpRunKey(), run ? 1.0 : 0.0);
   JJ_LogEvent(run ? (JJ_ScalpSignalOnly() ? "STARTED - signals to Telegram, no auto orders" : "STARTED - scanning for setups")
                   : "STOPPED - no new entries, open trades stay protected",
               run ? JJ_CLR_GREEN : JJ_CLR_AMBER);
  }

//+------------------------------------------------------------------+
//| Lifecycle                                                          |
//+------------------------------------------------------------------+
bool JJ_ScalpInit(string &reason)
  {
   g_scalp_ready = false;
   if(!JJ_ScalpInputsAreSafe(reason))
      return(false);
   if(!JJ_ScalpAccountAllowed())
     {
      reason = "account is not demo (scalper runs only on demo or in the Strategy Tester)";
      return(false);
     }
   if(!JJ_GetSymbolSpecification(_Symbol, g_scalp_spec) ||
      g_scalp_spec.tick_size <= 0.0 || g_scalp_spec.tick_value <= 0.0)
     {
      reason = "broker symbol specification is invalid";
      return(false);
     }
   if(!JJ_FlowInit(_Symbol))
     {
      reason = "unable to create market-flow indicators";
      return(false);
     }
   if(!JJ_MtfInit(_Symbol))
     {
      reason = "unable to create the M5 to D1 trend indicators";
      return(false);
     }
   JJ_FlowReset(g_scalp_flow);
   JJ_SmcReset(g_scalp_smc);
   for(int i = 0; i < JJ_SETUP_COUNT; i++)
     {
      g_scalp_setup_paused[i] = false;
      g_scalp_setup_resting[i] = false;
     }
   g_scalp_tick_head = 0;
   g_scalp_tick_count = 0;
   for(int i = 0; i < JJ_CONTEXT_COUNT; i++)
      g_scalp_learn_rule[i] = JJ_LEARN_OK;
   for(int i = 0; i < JJ_KL_MAX_TAPS; i++)
      g_scalp_used_zone[i] = "";
   g_scalp_used_next = 0;
   g_auto_fail_count = 0;
   for(int i = 0; i < JJ_FAIL_MAX; i++)
     {
      g_auto_fail_price[i] = 0.0;
      g_auto_fail_side[i] = 0;
      g_auto_fail_time[i] = 0;
     }
   for(int i = 0; i < JJ_SETUP_COUNT; i++)
     {
      g_auto_setup_streak[i] = 0;
      g_auto_setup_last_loss[i] = 0;
     }
   for(int i = 0; i < 2; i++)
     {
      g_auto_signal_time[i] = 0;
      g_paper_until[i] = 0;
      g_paper_entry[i] = 0.0;
      g_paper_stop[i] = 0.0;
      g_paper_take[i] = 0.0;
      g_paper_setup[i] = -1;
      g_scalp_fade_time[i] = 0;
      g_scalp_fade_until[i] = 0;
      g_scalp_fade_stop[i] = 0.0;
      g_scalp_fade_take[i] = 0.0;
     }
   g_scalp_learn_loaded = false;
   g_scalp_learn_active = 0;
   g_scalp_streak_extra = 0;
   g_scalp_tap_buy.active = false;
   g_scalp_tap_sell.active = false;
   g_scalp_zt_buy_ok = false;
   g_scalp_zt_sell_ok = false;
   g_scalp_pb_buy_ok = false;
   g_scalp_pb_sell_ok = false;
   g_scalp_pace_start = 0;
   g_scalp_buy_fresh = false;
   g_scalp_sell_fresh = false;
   g_scalp_skip_reason = "";

   g_scalp_max_open = ScalpMaxOpenPositions;
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) !=
      ACCOUNT_MARGIN_MODE_RETAIL_HEDGING && g_scalp_max_open > 1)
     {
      Print("JJ scalper: netting account detected; limiting to 1 open position");
      g_scalp_max_open = 1;
     }

   g_scalp_filling = JJ_ScalpFillingMode();
   g_scalp_trade.SetExpertMagicNumber((ulong)ScalpMagicNumber);
   g_scalp_trade.SetDeviationInPoints((ulong)ScalpSlippagePoints);
   g_scalp_trade.SetTypeFilling(g_scalp_filling);
   g_scalp_trade.SetAsyncMode(false);
   g_scalp_trade.LogLevel(LOG_LEVEL_ERRORS);

   ArrayResize(g_scalp_entry_times, 0);
   ArrayResize(g_scalp_ids, 0);
   ArrayResize(g_scalp_risk, 0);
   ArrayResize(g_scalp_modify_msc, 0);
   ArrayResize(g_scalp_requested, 0);
   ArrayResize(g_scalp_init_volume, 0);
   ArrayResize(g_scalp_best_r, 0);
   g_scalp_last_body_atr = 0.0;
   g_scalp_bar_time = 0;
   g_scalp_last_close = 0.0;
   for(int i = 0; i < 2; i++)
     {
      g_hold_ms[i] = 0;
      g_hold_last[i] = 1;
      g_hold_mode[i] = -1;
     }
   g_scalp_prev_bid = 0.0;
   g_scalp_stats_dirty = true;
   g_scalp_stats_msc = 0;
   g_scalp_history_msc = 0;
   g_stats_phone = AdoptPhoneTrades;
   JJ_ScalpLoadManualSettings();
   g_scalp_armed_key = "";
   g_scalp_running = JJ_ScalpLoadRunState();
   g_scalp_compact = ScalpPanelCompact;
   g_scalp_ready = true;

   g_scalp_panel_on = ScalpShowPanel &&
                      (!JJ_ScalpIsTester() || MQLInfoInteger(MQL_VISUAL_MODE) != 0);
   JJ_AdviceReset();
   for(int i = 0; i < 2; i++)
     {
      g_scalp_signal_side[i] = 0;
      g_scalp_signal_time[i] = 0;
     }
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      g_scalp_setup_pos[i] = 0;
   g_scalp_setup_next = 0;
   if(g_scalp_panel_on)
     {
      int panel_x = 0, panel_y = 0;
      JJ_ScalpLoadPanelPosition(panel_x, panel_y);
      JJ_PanelCreate(panel_x, panel_y, g_scalp_compact, ScalpPanelScale);
      ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, true);   // needed to drag the panel
     }

   JJ_LogEvent("Ready on " + _Symbol + " - " +
               (g_scalp_running ? "RUNNING" : "STOPPED, press START"),
               g_scalp_running ? JJ_CLR_GREEN : JJ_CLR_MUTED);
   g_scalp_state_text = g_scalp_running ? "waiting for the first price" : "auto is off - buttons work";
   JJ_ScalpPanelRefresh(true);   // show the true state before the first price arrives
   Print(
      "JJ scalper ready: ", _Symbol,
      " max ", ScalpMaxTradesPer5Min, " trades/5min, max open ", g_scalp_max_open,
      ", lots ", JJ_ScalpLotModeText(), ", flow >= ",
      ScalpMinFlowScore, ", confluence >= ", ScalpMinConfluence,
      ", news filter ", (ScalpNewsFilter ? "on" : "off"),
      ", state ", (g_scalp_running ? "RUNNING" : "STOPPED (press START)")
   );
   return(true);
  }

void JJ_ScalpDeinit()
  {
   JJ_MtfRelease();
   JJ_FlowRelease();
   g_scalp_ready = false;
   if(g_scalp_panel_on)
     {
      g_panel_dragging = false;
      JJ_PanelScroll(true);
      ChartSetInteger(0, CHART_EVENT_MOUSE_MOVE, false);
      JJ_PanelDestroy();
      ObjectsDeleteAll(0, JJ_ADV_PREFIX);
      JJ_PaperSave(_Symbol);
     }
   g_scalp_panel_on = false;
   JJ_KlClear();
   JJ_KlClearTrades();
   ChartRedraw();
   Comment("");
  }

//--- where the time goes: steps that take too long are written to jj_slow.jsonl (no effect on trading)
#define JJ_SLOW_FILE   "jj_slow.jsonl"
#define JJ_SLOW_MS     400
#define JJ_QUIET_MS    5000
#define JJ_SLOW_LINES  400        // per start of the EA, the file must not grow for ever
ulong  g_step_begin = 0, g_step_last = 0, g_step_most = 0;
string g_step_name = "";
int    g_slow_lines = 0;
uint   g_quiet_tick_ms = 0, g_quiet_timer_ms = 0, g_quiet_timer_gap = 0;

void JJ_SlowWrite(const string fields)
  {
   if(!TelegramEvents || g_slow_lines >= JJ_SLOW_LINES)
      return;
   g_slow_lines++;
   JJ_TgWrite(JJ_SLOW_FILE, "{\"utc\":" + IntegerToString((long)TimeGMT()) + fields + "}", true);
  }

void JJ_StepBegin()
  {
   g_step_begin = g_step_last = GetMicrosecondCount();
   g_step_most = 0;
   g_step_name = "";
  }

void JJ_StepDone(const string name)
  {
   ulong now = GetMicrosecondCount();
   if(now - g_step_last > g_step_most)
     {
      g_step_most = now - g_step_last;
      g_step_name = name;
     }
   g_step_last = now;
  }

void JJ_StepEnd(const string handler)
  {
   ulong total = (GetMicrosecondCount() - g_step_begin) / 1000;
   if(total >= JJ_SLOW_MS)
      JJ_SlowWrite(JJ_TgText("in", handler) + JJ_TgNumber("ms", (double)total, 0) + JJ_TgText("step", g_step_name) +
                   JJ_TgNumber("step_ms", (double)(g_step_most / 1000), 0) + JJ_TgNumber("open", PositionsTotal(), 0));
  }

// no price for a while: timer_gap about 1000 = no prices came, much more = the EA itself was held up
void JJ_QuietTick()
  {
   uint now_ms = GetTickCount();
   if(g_quiet_tick_ms > 0 && now_ms - g_quiet_tick_ms >= JJ_QUIET_MS)
      JJ_SlowWrite(JJ_TgText("in", "quiet") + JJ_TgNumber("ms", (double)(now_ms - g_quiet_tick_ms), 0) +
                   JJ_TgNumber("timer_gap", (double)g_quiet_timer_gap, 0) + JJ_TgNumber("open", PositionsTotal(), 0));
   g_quiet_tick_ms = now_ms;
   g_quiet_timer_gap = 0;
  }

void JJ_QuietTimer()
  {
   uint now_ms = GetTickCount();
   if(g_quiet_timer_ms > 0)
      g_quiet_timer_gap = MathMax(g_quiet_timer_gap, now_ms - g_quiet_timer_ms);
   g_quiet_timer_ms = now_ms;
  }

void JJ_ScalpOnTradeTransaction(const MqlTradeTransaction &transaction)
  {
   if(transaction.type != TRADE_TRANSACTION_DEAL_ADD &&
      transaction.type != TRADE_TRANSACTION_HISTORY_ADD)
      return;
   g_scalp_stats_dirty = true;
   JJ_PhoneSweep();
   if(transaction.type != TRADE_TRANSACTION_DEAL_ADD || transaction.deal == 0 ||
      !HistoryDealSelect(transaction.deal))
      return;
   ulong deal = transaction.deal;
   if(HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol)
      return;
   ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY);
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
      return;
   ulong position = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
   if(HistoryDealGetInteger(deal, DEAL_MAGIC) != ScalpMagicNumber &&
      JJ_ScalpFindTracked(position) < 0)
      return;
   // the terminal can report one deal several times when many trades close together
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(g_seen_deal[i] == deal)
         return;
   g_seen_deal[g_seen_deal_next] = deal;
   g_seen_deal_next = (g_seen_deal_next + 1) % JJ_SCALP_TRACKED_MAX;
   double net = HistoryDealGetDouble(deal, DEAL_PROFIT) +
                HistoryDealGetDouble(deal, DEAL_COMMISSION) +
                HistoryDealGetDouble(deal, DEAL_SWAP);
   ENUM_DEAL_REASON why = (ENUM_DEAL_REASON)HistoryDealGetInteger(deal, DEAL_REASON);
   string what = "Closed";
   if(why == DEAL_REASON_TP)
      what = "Take profit hit";
   else if(why == DEAL_REASON_SL)
      what = net >= 0.0 ? "Profit stop hit" : "Stop loss hit";
   JJ_LogEvent(what + "  #" + IntegerToString((long)position) + "   " +
               JJ_ScalpMoney(net) + " " + AccountInfoString(ACCOUNT_CURRENCY),
               net >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED);
   if(TelegramEvents)
      JJ_TgEvent("closed", JJ_TgText("id", IntegerToString((long)deal)) + JJ_TgText("pos", IntegerToString((long)position)) + JJ_TgText("what", what) +
                 JJ_TgText("side", (ENUM_DEAL_TYPE)HistoryDealGetInteger(deal, DEAL_TYPE) == DEAL_TYPE_SELL ?
                           "BUY" : "SELL") +      // a sell deal closes a BUY trade
                 JJ_TgNumber("lots", HistoryDealGetDouble(deal, DEAL_VOLUME), 2) +
                 JJ_TgNumber("price", HistoryDealGetDouble(deal, DEAL_PRICE), _Digits) +
                 JJ_TgNumber("net", net, 2) + JJ_TgText("currency", AccountInfoString(ACCOUNT_CURRENCY)));
  }

//+------------------------------------------------------------------+
//| Learning from mistakes                                             |
//+------------------------------------------------------------------+
datetime JJ_ScalpUtcNow()
  {
   return(JJ_ScalpIsTester() ? TimeCurrent() : TimeGMT());
  }

// broker server clock minus UTC, rounded to 30 minutes (0 in the tester)
int JJ_ScalpServerMinusUtc()
  {
   if(JJ_ScalpIsTester())
      return(0);
   double diff = (double)(TimeTradeServer() - TimeGMT());
   return((int)(MathRound(diff / 1800.0) * 1800.0));
  }

// confluence a setup needs now, after what the bot has learned
int JJ_ScalpRequiredConfluence(const int setup, const int side)
  {
   int need = ScalpMinConfluence;
   if(!ScalpLearnFromMistakes)
      return(need);
   need += g_scalp_streak_extra;
   int context = JJ_ContextIndex(setup, side, JJ_SmcSessionIndex(JJ_ScalpUtcNow()));
   if(context >= 0)
     {
      if(g_scalp_learn_rule[context] == JJ_LEARN_BLOCK)
         return(JJ_LEARN_BLOCKED);
      if(g_scalp_learn_rule[context] == JJ_LEARN_PENALTY)
         need += ScalpLearnPenalty;
     }
   return(need);
  }

// a same-side trade (or auto signal) lost near this price a short while ago -> do not repeat it
bool JJ_ScalpLearnedBadPrice(const bool is_buy, const double price, string &why)
  {
   why = "";
   if(!ScalpLearnFromMistakes || ScalpLearnLevelMinutes <= 0 || g_scalp_atr <= 0.0)
      return(false);
   datetime now = TimeCurrent();
   int side = is_buy ? 1 : -1;
   for(int f = 0; f < g_stats.fail_count; f++)
     {
      if(g_stats.fail_side[f] != side)
         continue;
      long age = (long)(now - g_stats.fail_time[f]);
      if(age < 0 || age >= ScalpLearnLevelMinutes * 60)
         continue;
      if(MathAbs(price - g_stats.fail_price[f]) <= g_scalp_atr * ScalpLearnLevelAtr)
        {
         why = "learned: " + (is_buy ? "BUY" : "SELL") + " lost near " +
               JJ_ScalpPrice(g_stats.fail_price[f]) + " " +
               IntegerToString(age / 60) + " min ago";
         return(true);
        }
     }
   for(int f = 0; f < g_auto_fail_count; f++)
     {
      if(g_auto_fail_side[f] != side)
         continue;
      long age = (long)(now - g_auto_fail_time[f]);
      if(age < 0 || age >= ScalpLearnLevelMinutes * 60)
         continue;
      if(MathAbs(price - g_auto_fail_price[f]) <= g_scalp_atr * ScalpLearnLevelAtr)
        {
         why = "learned: " + (is_buy ? "BUY" : "SELL") + " signal lost near " +
               JJ_ScalpPrice(g_auto_fail_price[f]) + " " +
               IntegerToString(age / 60) + " min ago";
         return(true);
        }
     }
   return(false);
  }

void JJ_ScalpLearnUpdate()
  {
   int active = 0;
   for(int i = 0; i < JJ_CONTEXT_COUNT; i++)
     {
      JJStatBucket b = g_stats.context[i];
      int rule = JJ_LEARN_OK;
      if(ScalpLearnFromMistakes && b.trades >= ScalpLearnMinTrades)
        {
         if(b.trades >= 2 * ScalpLearnMinTrades && JJ_StatsProfitFactor(b) < 0.5)
            rule = JJ_LEARN_BLOCK;
         else if(b.net < 0.0)
            rule = JJ_LEARN_PENALTY;
        }
      if(rule != JJ_LEARN_OK)
         active++;
      if(rule != g_scalp_learn_rule[i] && g_scalp_learn_loaded)
        {
         string score = " (" + IntegerToString(b.wins) + "W/" + IntegerToString(b.losses) + "L)";
         if(rule == JJ_LEARN_BLOCK)
            JJ_LogEvent("Learned: " + JJ_ContextName(i) + score + " keeps losing - blocked",
                        JJ_CLR_RED);
         else if(rule == JJ_LEARN_PENALTY)
            JJ_LogEvent("Learned: " + JJ_ContextName(i) + score + " losing - needs conf +" +
                        IntegerToString(ScalpLearnPenalty), JJ_CLR_AMBER);
         else
            JJ_LogEvent("Learned: " + JJ_ContextName(i) + score + " profitable again",
                        JJ_CLR_GREEN);
        }
      g_scalp_learn_rule[i] = rule;
     }
   if(!g_scalp_learn_loaded)
      JJ_LogEvent("Learning loaded: " + IntegerToString(active) +
                  " rule(s) from 30-day history", JJ_CLR_BLUE);
   g_scalp_learn_loaded = true;
   g_scalp_learn_active = active;

   // a setup that just lost several in a row rests for a while (resumes by itself)
   for(int i = 0; i < JJ_SETUP_COUNT; i++)
     {
      int streak = MathMax(g_stats.setup_streak[i], g_auto_setup_streak[i]);
      bool rest_live = g_stats.setup_streak[i] >= ScalpSetupRestLosses &&
                       TimeCurrent() - g_stats.setup_last_loss[i] < ScalpSetupRestMinutes * 60;
      bool rest_auto = g_auto_setup_streak[i] >= ScalpSetupRestLosses &&
                       TimeCurrent() - g_auto_setup_last_loss[i] < ScalpSetupRestMinutes * 60;
      bool rest = i < JJ_SETUP_MANUAL && ScalpLearnFromMistakes && ScalpSetupRestLosses > 0 &&
                  (rest_live || rest_auto);
      if(rest != g_scalp_setup_resting[i])
         JJ_LogEvent(rest ? "Learned: " + JJ_SETUP_CODE[i] + " lost " +
                     IntegerToString(streak) + " in a row - resting " +
                     IntegerToString(ScalpSetupRestMinutes) + " min"
                     : JJ_SETUP_CODE[i] + " rest over - trading again",
                     rest ? JJ_CLR_AMBER : JJ_CLR_GREEN);
      g_scalp_setup_resting[i] = rest;
     }

   int extra = 0;
   if(ScalpLearnFromMistakes && g_stats.loss_streak >= 2)
      extra = MathMin(2, g_stats.loss_streak - 1) * ScalpLearnStreakStep;
   if(extra != g_scalp_streak_extra)
      JJ_LogEvent(extra > 0 ? IntegerToString(g_stats.loss_streak) +
                  " losses in a row - stricter: conf +" + IntegerToString(extra)
                  : "Win - back to normal confluence", extra > 0 ? JJ_CLR_AMBER : JJ_CLR_GREEN);
   g_scalp_streak_extra = extra;
  }

string JJ_ScalpLearnText()
  {
   if(!ScalpLearnFromMistakes)
      return("off");
   int levels = 0;
   for(int f = 0; f < g_stats.fail_count; f++)
      if(TimeCurrent() - g_stats.fail_time[f] < ScalpLearnLevelMinutes * 60)
         levels++;
   if(g_scalp_learn_active == 0 && g_scalp_streak_extra == 0 && levels == 0)
      return("no mistakes to avoid (" + IntegerToString(g_stats.month.trades) + " trades)");
   return("conf +" + IntegerToString(g_scalp_streak_extra) + " | " +
          IntegerToString(g_scalp_learn_active) + " rule(s) | " +
          IntegerToString(levels) + " bad price(s)");
  }

//+------------------------------------------------------------------+
//| Statistics: daily locks every second, deal history every 15 s     |
//| or right after a trade                                             |
//+------------------------------------------------------------------+
void JJ_ScalpRefreshStats(const MqlTick &tick)
  {
   bool history_due = g_scalp_stats_dirty ||
                      tick.time_msc - g_scalp_history_msc >= JJ_SCALP_HISTORY_THROTTLE_MS;
   if(!g_scalp_stats_dirty &&
      tick.time_msc - g_scalp_stats_msc < JJ_SCALP_STATS_THROTTLE_MS)
      return;
   g_scalp_stats_dirty = false;
   g_scalp_stats_msc = tick.time_msc;

   datetime now = TimeCurrent();
   MqlDateTime day;
   TimeToStruct(now, day);
   day.hour = 0;
   day.min = 0;
   day.sec = 0;
   datetime day_start = StructToTime(day);

   // account-wide daily loss (shared with the bridge executor rules)
   double realized = 0.0;
   double floating = 0.0;
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   bool limit_reached = true;        // not known counts as reached
   if(!JJ_GetDailyPnl(realized, floating))
      g_scalp_daily_loss_lock = true;   // cannot reconcile -> fail safe
   else
     {
      limit_reached = JJ_DailyLossLockReached(realized, floating, equity);
      g_scalp_daily_loss_lock = limit_reached;
      g_scalp_account_day_pnl = realized + floating;
      double day_start_balance = AccountInfoDouble(ACCOUNT_BALANCE) - realized;
      g_scalp_account_day_pnl_percent =
         day_start_balance > 0.0 ?
         (realized + floating) / day_start_balance * 100.0 : 0.0;
      if(!JJ_ScalpProfitLockOff() && ScalpDailyProfitTargetPercent > 0.0 &&
         g_scalp_account_day_pnl_percent >= ScalpDailyProfitTargetPercent &&
         g_scalp_profit_lock_day != day_start)
        {
         g_scalp_profit_lock_day = day_start;
         JJ_LogEvent("Daily target reached " +
                     DoubleToString(g_scalp_account_day_pnl_percent, 2) +
                     "% - done for today", JJ_CLR_GREEN);
        }
     }
   if(JJ_ScalpLossLimitOff())
      g_scalp_daily_loss_lock = false;   // testing on demo, owner's choice; shown on the panel
   g_scalp_daily_profit_lock = !JJ_ScalpProfitLockOff() && g_scalp_profit_lock_day == day_start;

   if(!history_due)
      return;
   g_scalp_history_msc = tick.time_msc;
   JJ_StatsRefresh(ScalpMagicNumber, _Symbol, now, day_start,
                   JJ_ScalpServerMinusUtc(), ScalpLearnLevelMinutes * 60);
   JJ_PaperRunning(0);
   JJ_PaperRunning(1);
   JJ_ScalpLearnUpdate();
   JJ_LearnGuard();
   JJ_LossPauseNotice();
   // the guard may just have switched SAFE on: no entry may slip through on this same price
   if(!JJ_ScalpLossLimitOff())
      g_scalp_daily_loss_lock = limit_reached;
   g_scalp_history_window_entries = g_stats.window_entries;
   g_scalp_loss_streak = g_stats.loss_streak;
   g_scalp_last_loss_time = g_stats.last_loss_time;

   // self-learning: a setup that keeps losing pauses itself
   for(int i = 0; i < JJ_SETUP_COUNT; i++)
     {
      bool pause = i < JJ_SETUP_MANUAL && ScalpAdaptiveSetups &&
                   g_stats.setup[i].trades >= ScalpAdaptiveMinTrades &&
                   JJ_StatsProfitFactor(g_stats.setup[i]) < ScalpAdaptiveMinProfitFactor;
      if(pause != g_scalp_setup_paused[i])
         JJ_LogEvent(JJ_SETUP_NAME[i] + (pause ? " auto-paused: profit factor " +
                     DoubleToString(JJ_StatsProfitFactor(g_stats.setup[i]), 2) :
                     " re-enabled"), pause ? JJ_CLR_AMBER : JJ_CLR_GREEN);
      g_scalp_setup_paused[i] = pause;
     }
  }

//+------------------------------------------------------------------+
//| Analysis + setup selection: once per closed M1 bar                 |
//+------------------------------------------------------------------+
void JJ_ScalpRefreshSignal()
  {
   datetime bar_time = iTime(_Symbol, PERIOD_M1, 0);
   if(bar_time == 0 || bar_time == g_scalp_bar_time)
      return;

   JJMarketFlow flow;
   if(!JJ_FlowCompute(_Symbol, ScalpMinAdx, ScalpMaxAtrSpikeRatio,
                      ScalpMinFlowScore, ScalpStrongFlowScore, flow))
     {
      g_scalp_flow = flow;   // not ready; retried on the next tick
      g_scalp_buy_bias = false;
      g_scalp_sell_bias = false;
      g_scalp_zt_buy_ok = false;
      g_scalp_zt_sell_ok = false;
      g_scalp_pb_buy_ok = false;
      g_scalp_pb_sell_ok = false;
      g_scalp_atr = 0.0;
      g_scalp_signal_note = "loading price history";
      return;
     }
   int high_index = iHighest(_Symbol, PERIOD_M1, MODE_HIGH, ScalpBreakoutBars, 1);
   int low_index = iLowest(_Symbol, PERIOD_M1, MODE_LOW, ScalpBreakoutBars, 1);
   double last_low = iLow(_Symbol, PERIOD_M1, 1);
   double last_high = iHigh(_Symbol, PERIOD_M1, 1);
   double last_close = iClose(_Symbol, PERIOD_M1, 1);
   if(high_index < 0 || low_index < 0 || last_low <= 0.0 || last_high <= 0.0 || last_close <= 0.0)
     {
      g_scalp_zt_buy_ok = false;
      g_scalp_zt_sell_ok = false;
      g_scalp_pb_buy_ok = false;
      g_scalp_pb_sell_ok = false;
      g_scalp_signal_note = "loading price history";
      return;
     }

   g_scalp_bar_time = bar_time;
   g_scalp_entries_this_bar = 0;
   g_scalp_flow = flow;
   g_scalp_atr = flow.atr;
   g_scalp_last_low = last_low;
   g_scalp_last_high = last_high;
   double last_open = iOpen(_Symbol, PERIOD_M1, 1);
   g_scalp_last_close = last_close;
   g_scalp_last_body_atr = last_open > 0.0 ? (last_close - last_open) / flow.atr : 0.0;
   // a big candle against the trade means the other side is in control right now
   bool against_buy = ScalpMaxAgainstBodyAtr > 0.0 &&
                      g_scalp_last_body_atr <= -ScalpMaxAgainstBodyAtr;
   bool against_sell = ScalpMaxAgainstBodyAtr > 0.0 &&
                       g_scalp_last_body_atr >= ScalpMaxAgainstBodyAtr;

   // trade only with the flow, never into an RSI extreme
   bool flow_buy = flow.tradeable && flow.score >= ScalpMinFlowScore && flow.rsi < 75.0;
   bool flow_sell = flow.tradeable && flow.score <= -ScalpMinFlowScore && flow.rsi > 25.0;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   datetime utc = JJ_ScalpUtcNow();
   bool levels_ok = JJ_KlCompute(_Symbol, flow.atr, bid, ScalpRoundLevelStep);
   bool level_buy = levels_ok && JJ_KlNearSupport(bid, flow.atr);
   bool level_sell = levels_ok && JJ_KlNearResistance(bid, flow.atr);
   bool smc_ok = JJ_SmcCompute(_Symbol, flow.atr, bid, utc, flow_buy, flow_sell,
                               level_buy, level_sell, g_scalp_smc);
   double tick = g_scalp_spec.tick_size;
   double buffer = MathMax(2.0 * tick, flow.atr * 0.10);

   g_scalp_buy_setup = -1;
   g_scalp_sell_setup = -1;
   g_scalp_buy_stop_ref = 0.0;
   g_scalp_sell_stop_ref = 0.0;
   g_scalp_buy_conf = smc_ok ? g_scalp_smc.buy_points : 0;
   g_scalp_sell_conf = smc_ok ? g_scalp_smc.sell_points : 0;
   double box_high = iHigh(_Symbol, PERIOD_M1, high_index);
   double box_low = iLow(_Symbol, PERIOD_M1, low_index);

   // BUY side: never against bearish M5 structure
   if(flow_buy && !against_buy && (!ScalpUseSmc || (smc_ok && g_scalp_smc.structure >= 0)))
     {
      if(smc_ok && g_scalp_smc.sweep > 0 && JJ_ScalpSetupAllowed(JJ_SETUP_SWEEP))
        {
         g_scalp_buy_setup = JJ_SETUP_SWEEP;
         g_scalp_buy_level = JJ_ScalpAlign(g_scalp_smc.sweep_trigger + tick);
         g_scalp_buy_stop_ref = JJ_ScalpAlign(g_scalp_smc.sweep_extreme - buffer);
        }
      else if(smc_ok && g_scalp_smc.bull_fvg && last_low <= g_scalp_smc.bull_fvg_top &&
              last_close > g_scalp_smc.bull_fvg_bottom && JJ_ScalpSetupAllowed(JJ_SETUP_FVG))
        {
         g_scalp_buy_setup = JJ_SETUP_FVG;
         g_scalp_buy_level = JJ_ScalpAlign(last_high + tick);
         g_scalp_buy_stop_ref = JJ_ScalpAlign(g_scalp_smc.bull_fvg_bottom - buffer);
        }
      else if(JJ_ScalpSetupAllowed(JJ_SETUP_BREAKOUT))
        {
         g_scalp_buy_setup = JJ_SETUP_BREAKOUT;
         g_scalp_buy_level = JJ_ScalpAlign(box_high + tick);
        }
     }
   // SELL side: never against bullish M5 structure
   if(flow_sell && !against_sell && (!ScalpUseSmc || (smc_ok && g_scalp_smc.structure <= 0)))
     {
      if(smc_ok && g_scalp_smc.sweep < 0 && JJ_ScalpSetupAllowed(JJ_SETUP_SWEEP))
        {
         g_scalp_sell_setup = JJ_SETUP_SWEEP;
         g_scalp_sell_level = JJ_ScalpAlign(g_scalp_smc.sweep_trigger - tick);
         g_scalp_sell_stop_ref = JJ_ScalpAlign(g_scalp_smc.sweep_extreme + buffer);
        }
      else if(smc_ok && g_scalp_smc.bear_fvg && last_high >= g_scalp_smc.bear_fvg_bottom &&
              last_close < g_scalp_smc.bear_fvg_top && JJ_ScalpSetupAllowed(JJ_SETUP_FVG))
        {
         g_scalp_sell_setup = JJ_SETUP_FVG;
         g_scalp_sell_level = JJ_ScalpAlign(last_low - tick);
         g_scalp_sell_stop_ref = JJ_ScalpAlign(g_scalp_smc.bear_fvg_top + buffer);
        }
      else if(JJ_ScalpSetupAllowed(JJ_SETUP_BREAKOUT))
        {
         g_scalp_sell_setup = JJ_SETUP_BREAKOUT;
         g_scalp_sell_level = JJ_ScalpAlign(box_low - tick);
        }
     }

   // confluence, raised by what the bot learned from its own losses
   int need_buy = g_scalp_buy_setup >= 0 ?
                  JJ_ScalpRequiredConfluence(g_scalp_buy_setup, 1) : JJ_LEARN_BLOCKED;
   int need_sell = g_scalp_sell_setup >= 0 ?
                   JJ_ScalpRequiredConfluence(g_scalp_sell_setup, -1) : JJ_LEARN_BLOCKED;
   bool confluence_buy = ScalpUseSmc ? g_scalp_buy_conf >= need_buy
                                     : need_buy < JJ_LEARN_BLOCKED;
   bool confluence_sell = ScalpUseSmc ? g_scalp_sell_conf >= need_sell
                                      : need_sell < JJ_LEARN_BLOCKED;
   g_scalp_buy_bias = g_scalp_buy_setup >= 0 && confluence_buy;
   g_scalp_sell_bias = g_scalp_sell_setup >= 0 && confluence_sell;
   g_scalp_buy_fresh = g_scalp_buy_bias;
   g_scalp_sell_fresh = g_scalp_sell_bias;

   // key level / FVG tap: require the real SMC confluence (no artificial level bonus)
   g_scalp_zt_buy_conf = g_scalp_buy_conf;
   g_scalp_zt_sell_conf = g_scalp_sell_conf;
   int need_zt_buy = JJ_ScalpRequiredConfluence(JJ_SETUP_ZONE_TAP, 1);
   int need_zt_sell = JJ_ScalpRequiredConfluence(JJ_SETUP_ZONE_TAP, -1);
   g_scalp_zt_buy_ok = levels_ok && flow_buy && !against_buy &&
                       JJ_ScalpSetupAllowed(JJ_SETUP_ZONE_TAP) &&
                       (ScalpUseSmc ? smc_ok && g_scalp_smc.structure >= 0 &&
                                      g_scalp_zt_buy_conf >= need_zt_buy
                                    : need_zt_buy < JJ_LEARN_BLOCKED);
   g_scalp_zt_sell_ok = levels_ok && flow_sell && !against_sell &&
                        JJ_ScalpSetupAllowed(JJ_SETUP_ZONE_TAP) &&
                        (ScalpUseSmc ? smc_ok && g_scalp_smc.structure <= 0 &&
                                       g_scalp_zt_sell_conf >= need_zt_sell
                                     : need_zt_sell < JJ_LEARN_BLOCKED);
   // EMA pullback: trend stacked (EMA8 beyond EMA21), price above / below the band
   int need_pb_buy = JJ_ScalpRequiredConfluence(JJ_SETUP_PULLBACK, 1);
   int need_pb_sell = JJ_ScalpRequiredConfluence(JJ_SETUP_PULLBACK, -1);
   double ema_fast = flow.ema_m1_fast;
   double ema_slow = flow.ema_m1;
   double depth = flow.atr * ScalpPullbackDepthAtr;
   g_scalp_pb_buy_ok = levels_ok && flow_buy && !against_buy && ema_slow > 0.0 &&
                       ema_fast > ema_slow && bid > ema_fast &&
                       JJ_ScalpSetupAllowed(JJ_SETUP_PULLBACK) &&
                       (ScalpUseSmc ? smc_ok && g_scalp_smc.structure >= 0 &&
                                      g_scalp_buy_conf >= need_pb_buy
                                    : need_pb_buy < JJ_LEARN_BLOCKED);
   g_scalp_pb_sell_ok = levels_ok && flow_sell && !against_sell && ema_slow > 0.0 &&
                        ema_fast < ema_slow && bid < ema_fast &&
                        JJ_ScalpSetupAllowed(JJ_SETUP_PULLBACK) &&
                        (ScalpUseSmc ? smc_ok && g_scalp_smc.structure <= 0 &&
                                       g_scalp_sell_conf >= need_pb_sell
                                     : need_pb_sell < JJ_LEARN_BLOCKED);
   if(g_scalp_pb_buy_ok)
      JJ_KlAddTap(ema_fast, ema_slow - depth, 1, "EMA", bar_time, false, ema_slow);
   if(g_scalp_pb_sell_ok)
      JJ_KlAddTap(ema_slow + depth, ema_fast, -1, "EMA", bar_time, false, ema_slow);

   // a tap in progress survives the new bar only if its kind is still allowed
   if(g_scalp_tap_buy.active &&
      !(g_scalp_tap_buy.zone.tag == "EMA" ? g_scalp_pb_buy_ok : g_scalp_zt_buy_ok))
      g_scalp_tap_buy.active = false;
   if(g_scalp_tap_sell.active &&
      !(g_scalp_tap_sell.zone.tag == "EMA" ? g_scalp_pb_sell_ok : g_scalp_zt_sell_ok))
      g_scalp_tap_sell.active = false;

   int tap_buy_at = (g_scalp_zt_buy_ok || g_scalp_pb_buy_ok) ? JJ_KlNearestTap(bid, 1) : -1;
   int tap_sell_at = (g_scalp_zt_sell_ok || g_scalp_pb_sell_ok) ? JJ_KlNearestTap(bid, -1) : -1;
   if(g_scalp_buy_bias)
      g_scalp_signal_note = JJ_SETUP_NAME[g_scalp_buy_setup] + " BUY > " +
                            JJ_ScalpPrice(g_scalp_buy_level);
   else if(g_scalp_sell_bias)
      g_scalp_signal_note = JJ_SETUP_NAME[g_scalp_sell_setup] + " SELL < " +
                            JJ_ScalpPrice(g_scalp_sell_level);
   else if(tap_buy_at >= 0)
      g_scalp_signal_note = "Tap BUY at " + g_kl_tap[tap_buy_at].tag + " " +
                            JJ_ScalpPrice(g_kl_tap[tap_buy_at].top);
   else if(tap_sell_at >= 0)
      g_scalp_signal_note = "Tap SELL at " + g_kl_tap[tap_sell_at].tag + " " +
                            JJ_ScalpPrice(g_kl_tap[tap_sell_at].bottom);
   else if(!flow.tradeable)
      g_scalp_signal_note = "market " + flow.label + " - standing aside";
   else if((flow_buy && against_buy) || (flow_sell && against_sell))
      g_scalp_signal_note = "strong candle against - waiting 1 bar";
   else if(g_scalp_buy_setup >= 0 || g_scalp_sell_setup >= 0)
      g_scalp_signal_note = MathMin(need_buy, need_sell) >= JJ_LEARN_BLOCKED ?
                            "learned: this setup loses now - skipped" :
                            "confluence too low (" +
                            IntegerToString(MathMax(g_scalp_buy_conf, g_scalp_sell_conf)) +
                            "/" + IntegerToString(MathMin(need_buy, need_sell)) + ")";
   else if(ScalpUseSmc && !smc_ok)
      g_scalp_signal_note = "loading SMC history";
   else if(flow_buy || flow_sell)
      g_scalp_signal_note = "structure disagrees - waiting";
   else if(flow.score >= ScalpMinFlowScore || flow.score <= -ScalpMinFlowScore)
      g_scalp_signal_note = "RSI " + DoubleToString(flow.rsi, 0) + " stretched - waiting";
   else
      g_scalp_signal_note = "flow " + IntegerToString(flow.score) + " - needs " +
                            IntegerToString(ScalpMinFlowScore) + "+ or -" +
                            IntegerToString(ScalpMinFlowScore);

   // live feed: say what the bot is watching (only when it changes)
   string key = "";
   if(g_scalp_buy_bias)
      key = "B" + IntegerToString(g_scalp_buy_setup) + JJ_ScalpPrice(g_scalp_buy_level);
   else if(g_scalp_sell_bias)
      key = "S" + IntegerToString(g_scalp_sell_setup) + JJ_ScalpPrice(g_scalp_sell_level);
   if(key != "" && key != g_scalp_armed_key)
      JJ_LogEvent("Watching " + g_scalp_signal_note + "  conf " +
                  IntegerToString(g_scalp_buy_bias ? g_scalp_buy_conf : g_scalp_sell_conf),
                  JJ_CLR_BLUE);
   g_scalp_armed_key = key;

   // pace report: was this bar ready to trade, and if not, why
   bool ready = g_scalp_buy_bias || g_scalp_sell_bias || g_scalp_zt_buy_ok ||
                g_scalp_zt_sell_ok || g_scalp_pb_buy_ok || g_scalp_pb_sell_ok;
   int wait = -1;
   if(!ready)
     {
      if(!flow.tradeable)
         wait = 0;
      else if(!flow_buy && !flow_sell)
         wait = (flow.score >= ScalpMinFlowScore || flow.score <= -ScalpMinFlowScore) ? 2 : 1;
      else if((flow_buy && against_buy) || (flow_sell && against_sell))
         wait = 4;
      else if(ScalpUseSmc && (flow_buy ? g_scalp_smc.structure < 0 : g_scalp_smc.structure > 0))
         wait = 3;
      else
         wait = 5;
     }
   JJ_ScalpPaceCount(bar_time, ready, wait);
   JJ_ScalpDrawLevels();
  }

void JJ_ScalpPaceReset(const datetime start)
  {
   g_scalp_pace_start = start;
   g_scalp_pace_bars = 0;
   g_scalp_pace_ready = 0;
   g_scalp_pace_trades = 0;
   for(int i = 0; i < JJ_SCALP_WAIT_KINDS; i++)
      g_scalp_pace_wait[i] = 0;
  }

void JJ_ScalpPaceCount(const datetime bar_time, const bool ready, const int wait)
  {
   if(g_scalp_pace_start == 0)
      JJ_ScalpPaceReset(bar_time);
   if(bar_time - g_scalp_pace_start >= JJ_SCALP_PACE_REPORT_SECONDS && g_scalp_pace_bars > 0)
     {
      int top = -1;
      for(int i = 0; i < JJ_SCALP_WAIT_KINDS; i++)
         if(g_scalp_pace_wait[i] > 0 && (top < 0 || g_scalp_pace_wait[i] > g_scalp_pace_wait[top]))
            top = i;
      JJ_LogEvent("15m: " + IntegerToString(g_scalp_pace_trades) + (JJ_ScalpSignalOnly() ? " signals" : " trades") + " | ready " +
                  IntegerToString(g_scalp_pace_ready) + "/" + IntegerToString(g_scalp_pace_bars) +
                  " bars" + (top >= 0 ? " | waited: " + JJ_SCALP_WAIT_NAME[top] + " (" +
                  IntegerToString(g_scalp_pace_wait[top]) + ")" : ""), JJ_CLR_BLUE);
      JJ_ScalpPaceReset(bar_time);
     }
   g_scalp_pace_bars++;
   if(ready)
      g_scalp_pace_ready++;
   else if(wait >= 0 && wait < JJ_SCALP_WAIT_KINDS)
      g_scalp_pace_wait[wait]++;
  }

void JJ_ScalpDrawLevels()
  {
   if(!ScalpDrawLevels || (JJ_ScalpIsTester() && MQLInfoInteger(MQL_VISUAL_MODE) == 0))
      return;
   JJ_KlDraw(_Symbol, g_scalp_smc, g_scalp_buy_bias, g_scalp_buy_level,
             g_scalp_sell_bias, g_scalp_sell_level);
  }

// open trades as risk / reward boxes, refreshed twice a second
void JJ_ScalpDrawTrades(const bool force)
  {
   if(!ScalpDrawLevels || (JJ_ScalpIsTester() && MQLInfoInteger(MQL_VISUAL_MODE) == 0))
      return;
   uint now_ms = GetTickCount();
   if(!force && now_ms - g_scalp_trade_draw_ms < (uint)(PositionsTotal() > 3 ? JJ_SCALP_MANY_DRAW_MS : JJ_SCALP_TRADE_DRAW_MS))
      return;
   g_scalp_trade_draw_ms = now_ms;
   JJ_KlClearTrades();
   string currency = AccountInfoString(ACCOUNT_CURRENCY);
   int drawn = 0;
   for(int index = PositionsTotal() - 1; index >= 0 && drawn < JJ_SCALP_HARD_MAX_OPEN; index--)
     {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool is_buy = type == POSITION_TYPE_BUY;
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double stop = PositionGetDouble(POSITION_SL);
      double target = PositionGetDouble(POSITION_TP);
      double pnl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double risk = JJ_ScalpRiskDistanceFor(id, type, entry, stop);
      double price = is_buy ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                            : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double pnl_r = risk > 0.0 ? (is_buy ? price - entry : entry - price) / risk : 0.0;
      int setup = JJ_ScalpSetupOfPosition();
      string title = (is_buy ? "BUY " : "SELL ") +
                     DoubleToString(PositionGetDouble(POSITION_VOLUME), 2) +
                     (setup >= 0 ? " " + JJ_SETUP_CODE[setup] : "");
      JJ_KlDrawTrade(drawn, is_buy, (datetime)PositionGetInteger(POSITION_TIME), entry, stop,
                     target, title, pnl, pnl_r, currency, _Digits);
      drawn++;
     }
   JJ_AdviceDraw(g_advice, drawn == 0, _Digits);   // goal lines only while no trade is open
  }

//+------------------------------------------------------------------+
//| Entry gate                                                         |
//+------------------------------------------------------------------+
bool JJ_ScalpInSession(const datetime now)
  {
   MqlDateTime clock;
   TimeToStruct(now, clock);
   if(ScalpSessionStartHour < ScalpSessionEndHour)
      return(clock.hour >= ScalpSessionStartHour && clock.hour < ScalpSessionEndHour);
   return(clock.hour >= ScalpSessionStartHour || clock.hour < ScalpSessionEndHour);
  }

// spike guard: remember recent bids, measure the price range of the last 10 s
void JJ_ScalpRecordTick(const MqlTick &tick)
  {
   g_scalp_tick_msc[g_scalp_tick_head] = tick.time_msc;
   g_scalp_tick_bid[g_scalp_tick_head] = tick.bid;
   g_scalp_tick_head = (g_scalp_tick_head + 1) % JJ_SCALP_TICK_RING;
   g_scalp_tick_count = MathMin(g_scalp_tick_count + 1, JJ_SCALP_TICK_RING);
  }

double JJ_ScalpRecentRange(const long now_msc)
  {
   double high = 0.0, low = 0.0;
   for(int n = 0; n < g_scalp_tick_count; n++)
     {
      int i = (g_scalp_tick_head - 1 - n + JJ_SCALP_TICK_RING) % JJ_SCALP_TICK_RING;
      if(now_msc - g_scalp_tick_msc[i] > JJ_SCALP_SPIKE_WINDOW_MS)
         break;
      double bid = g_scalp_tick_bid[i];
      if(n == 0 || bid > high)
         high = bid;
      if(n == 0 || bid < low)
         low = bid;
     }
   return(high - low);
  }

bool JJ_ScalpCoolingDown(const datetime now)
  {
   return(ScalpLossCooldownMinutes > 0 &&
          g_scalp_loss_streak >= ScalpMaxConsecutiveLosses &&
          now - g_scalp_last_loss_time < ScalpLossCooldownMinutes * 60);
  }

bool JJ_ScalpEntryAllowed(const MqlTick &tick, string &reason)
  {
   reason = "";
   datetime now = TimeCurrent();
   ENUM_SYMBOL_TRADE_MODE symbol_mode =
      (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   string news_why = "";

   if(!g_scalp_running)
      reason = JJ_ScalpSignalOnly() ? "SIGNALS ARE OFF - press GET SIGNALS" : "auto is off - BUY / SELL still work";
   else if(!JJ_ScalpAccountAllowed())
      reason = "account is not demo";
   else if(TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      reason = "terminal disconnected";
   else if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0 ||
           MQLInfoInteger(MQL_TRADE_ALLOWED) == 0 ||
           AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0 ||
           AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0)
      reason = "Algo Trading is off";
   else if(symbol_mode == SYMBOL_TRADE_MODE_DISABLED ||
           symbol_mode == SYMBOL_TRADE_MODE_CLOSEONLY)
      reason = "market closed for new trades";
   else if(tick.bid <= 0.0 || tick.ask < tick.bid ||
           now - tick.time > JJ_SCALP_MAX_TICK_AGE_SECONDS)
      reason = "no fresh price";
   else if(g_scalp_daily_loss_lock)
      reason = "daily loss limit reached";
   else if(g_scalp_daily_profit_lock)
      reason = "daily profit target secured";
   else if(now < g_scalp_pause_until)
      reason = "short pause after failed order";
   else if(JJ_ScalpCoolingDown(now))
      reason = "cooldown after loss streak";
   else if(ScalpNewsFilter &&
           JJ_NewsBlocked(ScalpNewsBlockBeforeMin, ScalpNewsBlockAfterMin, news_why))
      reason = "news: " + news_why;
   else
     {
      long spread_points = (long)MathRound((tick.ask - tick.bid) / g_scalp_spec.point);
      if(!JJ_ScalpInSession(now))
         reason = "outside session hours";
      else if(ScalpKillzonesOnly && !g_scalp_smc.killzone)
         reason = "outside ICT killzones";
      else if(ScalpMaxSpreadPoints > 0 && spread_points > ScalpMaxSpreadPoints)
         reason = "spread too wide (" + IntegerToString(spread_points) + " pts)";
      else if(!g_scalp_flow.ready || g_scalp_atr <= 0.0)
         reason = "analysing market";
      else if(!g_scalp_flow.tradeable)
         reason = "market " + g_scalp_flow.label + " - waiting";
      else if(ScalpSpikeRangeAtr > 0.0 &&
              JJ_ScalpRecentRange(tick.time_msc) > g_scalp_atr * ScalpSpikeRangeAtr)
         reason = "price spike - waiting to settle";
      else if(JJ_ScalpManualOpen())
         reason = "your manual trade is open - auto waits";
      else if(JJ_ScalpOpenCount() >= g_scalp_max_open)
         reason = "max open positions";
      else if(now - g_scalp_last_attempt < ScalpMinSecondsBetweenEntries)
         reason = "spacing between entries";
      else if(JJ_ScalpEntriesInWindow(now) >= ScalpMaxTradesPer5Min)
         reason = "5-minute trade cap reached";
      else if(g_scalp_entries_this_bar >= ScalpMaxEntriesPerBar)
         reason = "bar entry cap reached";
     }

   bool news_blocking = StringFind(reason, "news: ") == 0;
   if(news_blocking && !g_scalp_news_was_blocking)
      JJ_LogEvent("News pause - " + news_why, JJ_CLR_AMBER);
   g_scalp_news_was_blocking = news_blocking;
   return(reason == "");
  }

//+------------------------------------------------------------------+
//| Lot sizing: % risk, or fixed lots (cent accounts) with a risk cap  |
//+------------------------------------------------------------------+
bool JJ_ScalpIsCentAccount()
  {
   string currency = AccountInfoString(ACCOUNT_CURRENCY);
   StringToUpper(currency);
   return(currency == "USC" || currency == "EUC" || currency == "GBC" ||
          StringFind(currency, "CENT") >= 0);
  }

bool JJ_ScalpUsesFixedLots()
  {
   if(ScalpLotMode == JJ_LOT_FIXED)
      return(true);
   if(ScalpLotMode == JJ_LOT_RISK_PERCENT)
      return(false);
   return(JJ_ScalpIsCentAccount() || ScalpStandardLots > 0.0);
  }

// lot size when trading fixed lots: cent accounts use ScalpFixedLots,
// normal accounts in AUTO mode use ScalpStandardLots
double JJ_ScalpFixedLotSize()
  {
   if(ScalpLotMode == JJ_LOT_FIXED || JJ_ScalpIsCentAccount())
      return(ScalpFixedLots);
   return(ScalpStandardLots);
  }

string JJ_ScalpLotModeText()
  {
   if(JJ_ScalpUsesFixedLots())
      return(DoubleToString(JJ_ScalpFixedLotSize(), 2) + " lot");
   return(DoubleToString(ScalpRiskPercent, 2) + "% risk");
  }

// The % budget can be smaller than one broker minimum lot when the market
// is fast (wide ATR stop). Trade the minimum lot only if it still risks no
// more than the hard per-trade ceiling.
JJRiskDecision JJ_ScalpMinLotDecision(const double equity,
                                      const double entry,
                                      const double stop_loss)
  {
   JJRiskDecision decision;
   decision.accepted = false;
   decision.lots = 0.0;
   decision.monetary_risk = 0.0;
   decision.risk_reward = 0.0;
   decision.reason = "";
   double lots = g_scalp_spec.minimum_lot;
   double distance = MathAbs(entry - stop_loss);
   double money = lots * distance / g_scalp_spec.tick_size * g_scalp_spec.tick_value;
   double percent = equity > 0.0 ? money / equity * 100.0 : 100.0;
   if(lots <= 0.0 || money <= 0.0 || percent > JJ_SCALP_HARD_MAX_RISK_PERCENT)
     {
      decision.reason = "min lot would risk " + DoubleToString(percent, 2) +
                        "% (cap " + DoubleToString(JJ_SCALP_HARD_MAX_RISK_PERCENT, 2) +
                        "%) - market too wild";
      return(decision);
     }
   decision.accepted = true;
   decision.lots = lots;
   decision.monetary_risk = money;
   decision.reason = "approved (minimum lot)";
   return(decision);
  }

// share = how many orders split the risk ceiling (1 for the bot's own trades,
// 0 = no ceiling: buttons on a demo account with TestNoRiskLimit)
JJRiskDecision JJ_ScalpFixedLotDecision(const double wanted_lots,
                                        const int share,
                                        const double equity,
                                        const double entry,
                                        const double stop_loss)
  {
   JJRiskDecision decision;
   decision.accepted = false;
   decision.lots = 0.0;
   decision.monetary_risk = 0.0;
   decision.risk_reward = 0.0;
   decision.reason = "";
   // the tiny addition stops 0.29 / 0.01 = 28.999 from losing a lot step
   double lots = JJ_NormalizeLot(wanted_lots + g_scalp_spec.lot_step * 1e-6, g_scalp_spec);
   if(lots <= 0.0)
     {
      decision.reason = "fixed lot is below the broker minimum";
      return(decision);
     }
   double distance = MathAbs(entry - stop_loss);
   double loss_per_lot = distance / g_scalp_spec.tick_size * g_scalp_spec.tick_value;
   double money = lots * loss_per_lot;
   double percent = equity > 0.0 ? money / equity * 100.0 : 100.0;
   double cap = MathMin(ScalpFixedLotMaxRiskPercent, JJ_SCALP_HARD_MAX_FIXED_RISK);
   // wide stop: trade a smaller lot instead of refusing (a little under the cap)
   if(share > 0 && equity > 0.0 && loss_per_lot > 0.0 && percent > cap * 0.97 / share &&
      g_scalp_spec.lot_step > 0.0)
     {
      double fit = MathFloor(equity * cap * 0.97 / share / 100.0 / loss_per_lot /
                             g_scalp_spec.lot_step + 1e-9) * g_scalp_spec.lot_step;
      fit = MathMax(fit, g_scalp_spec.minimum_lot);   // still checked against the full cap below
      fit = NormalizeDouble(MathMin(fit, lots), 8);
      if(fit >= g_scalp_spec.minimum_lot)
        {
         lots = fit;
         money = lots * loss_per_lot;
         percent = money / equity * 100.0;
        }
     }
   if(equity <= 0.0 || loss_per_lot <= 0.0 || (share > 0 && percent > cap))
     {
      decision.reason = "lot " + DoubleToString(lots, 2) + " would risk " +
                        DoubleToString(percent, 1) + "% (cap " +
                        DoubleToString(cap, 1) + "%) - balance too small";
      return(decision);
     }
   decision.accepted = true;
   decision.lots = lots;
   decision.monetary_risk = money;
   decision.reason = "approved";
   return(decision);
  }

//+------------------------------------------------------------------+
//| Order placement                                                    |
//+------------------------------------------------------------------+
bool JJ_ScalpRetryable(const uint retcode)
  {
   // only codes where the broker definitely did NOT fill the order;
   // timeouts/connection errors are never retried (duplicate risk)
   return(retcode == TRADE_RETCODE_REQUOTE ||
          retcode == TRADE_RETCODE_PRICE_CHANGED ||
          retcode == TRADE_RETCODE_PRICE_OFF);
  }

// Market execution can fill away from the requested price. Keep the exact
// planned risk and reward by moving SL/TP to the real fill price.
// Returns false only while the new position is not visible yet (retried on
// the next tick from JJ_ScalpManagePositions).
bool JJ_ScalpReanchorToFill(const ulong identifier,
                            const bool is_buy,
                            const double requested_price,
                            const double risk_distance)
  {
   ulong ticket = JJ_ScalpSelectPosition(identifier);
   if(ticket == 0)
      return(false);
   int tracked = JJ_ScalpFindTracked(identifier);
   if(tracked >= 0)
      g_scalp_requested[tracked] = 0.0;   // handled exactly once
   double fill = PositionGetDouble(POSITION_PRICE_OPEN);
   int plan_setup = JJ_ScalpSetupOfPosition();
   bool trend = JJ_PlanSetup(plan_setup);
   double rr = trend ? JJ_PlanRR(plan_setup) : JJ_TargetRR(JJ_ScalpIsManualPosition());
   double instant = trend ? 0.0 : JJ_ScalpInstantDistance(JJ_ScalpIsManualPosition(),
                                                          PositionGetDouble(POSITION_VOLUME));
   if(fill <= 0.0 ||
      (instant <= 0.0 && MathAbs(fill - requested_price) < g_scalp_spec.tick_size))
      return(true);

   double stop_loss = JJ_ScalpAlign(is_buy ? fill - risk_distance : fill + risk_distance);
   double take_profit = JJ_ScalpAlign(
      is_buy ? fill + risk_distance * rr
             : fill - risk_distance * rr
   );
   if(instant > 0.0)
      take_profit = JJ_ScalpAlign(is_buy ? fill + instant : fill - instant);
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return(true);
   double price = is_buy ? tick.bid : tick.ask;
   double min_distance = JJ_ScalpBrokerMinDistance();
   bool valid = is_buy ? (price - stop_loss >= min_distance && take_profit - price >= min_distance)
                       : (stop_loss - price >= min_distance && price - take_profit >= min_distance);
   long slip_points = (long)MathRound((fill - requested_price) / g_scalp_spec.point);
   if(instant > 0.0 && (is_buy ? price - fill : fill - price) >= instant - 1e-9)
     {
      JJ_ScalpClose(ticket, "profit at once");
      return(true);
     }
   if(!valid)
     {
      Print("JJ scalp slippage ", slip_points, " pts on #", ticket,
            ": price already moved, original SL/TP kept");
      return(true);
     }
   if(g_scalp_trade.PositionModify(ticket, stop_loss, take_profit))
      JJ_LogEvent((instant > 0.0 ? "Profit target " + JJ_ScalpPrice(take_profit) + "  (slippage "
                                 : "SL/TP moved to real fill  (slippage ") +
                  IntegerToString(slip_points) + " pts)", JJ_CLR_MUTED);
   else
      Print("JJ scalp re-anchor failed #", ticket, " retcode=",
            g_scalp_trade.ResultRetcode());
   return(true);
  }

bool JJ_ScalpRefuse(const string why)
  {
   g_scalp_block_reason = why;
   return(JJ_RefuseOrderSubmission("scalper: " + why));
  }

// auto mode without orders; the tester has no Telegram, so it keeps trading
bool JJ_ScalpSignalOnly()
  {
   return(AutoSignalOnly && !JJ_ScalpIsTester());
  }

// record whether an ended auto signal won or lost, so AutoSignalOnly learns too
void JJ_PaperRecordOutcome(const int index, const bool won, const datetime end_time)
  {
   int setup = g_paper_setup[index];
   if(won)
     {
      if(setup >= 0 && setup < JJ_SETUP_COUNT)
         g_auto_setup_streak[setup] = 0;
      return;
     }
   if(setup >= 0 && setup < JJ_SETUP_COUNT)
     {
      g_auto_setup_streak[setup]++;
      g_auto_setup_last_loss[setup] = end_time;
     }
   if(g_paper_entry[index] <= 0.0)
      return;
   for(int i = MathMin(g_auto_fail_count, JJ_FAIL_MAX - 1); i > 0; i--)
     {
      g_auto_fail_price[i] = g_auto_fail_price[i - 1];
      g_auto_fail_side[i] = g_auto_fail_side[i - 1];
      g_auto_fail_time[i] = g_auto_fail_time[i - 1];
     }
   g_auto_fail_price[0] = g_paper_entry[index];
   g_auto_fail_side[0] = index == 0 ? 1 : -1;
   g_auto_fail_time[0] = end_time;
   if(g_auto_fail_count < JJ_FAIL_MAX)
      g_auto_fail_count++;
  }

// the last auto signal of this side (0 BUY, 1 SELL) has not reached its stop, take profit or time
bool JJ_PaperRunning(const int index)
  {
   if(g_paper_until[index] <= 0)
      return(false);
   int side = index == 0 ? 1 : -1;
   for(int i = iBarShift(_Symbol, PERIOD_M1, g_auto_signal_time[index]) - 1; i >= 0; i--)
     {
      datetime bar_time = iTime(_Symbol, PERIOD_M1, i);
      if(bar_time >= g_paper_until[index])
         break;
      double high = iHigh(_Symbol, PERIOD_M1, i);
      double low = iLow(_Symbol, PERIOD_M1, i);
      if(JJ_SignalOver(side, g_paper_stop[index], g_paper_take[index], high, low))
        {
         bool hit_stop = side > 0 ? low <= g_paper_stop[index] : high >= g_paper_stop[index];
         g_paper_until[index] = 0;
         JJ_PaperRecordOutcome(index, !hit_stop, bar_time + 60);
         return(false);
        }
     }
   if(TimeCurrent() >= g_paper_until[index])
     {
      int bar = iBarShift(_Symbol, PERIOD_M1, g_paper_until[index]);
      double close = bar >= 0 ? iClose(_Symbol, PERIOD_M1, bar) : g_paper_entry[index];
      datetime end_time = g_paper_until[index];
      g_paper_until[index] = 0;
      JJ_PaperRecordOutcome(index, side * (close - g_paper_entry[index]) > 0.0, end_time);
      return(false);
     }
   return(true);
  }

string JJ_PaperClock(const int index)
  {
   return(TimeToString(g_auto_signal_time[index] + JJ_LocalShift(), TIME_MINUTES));
  }

// true while a tested SCALP signal on this side (0 BUY, 1 SELL) is still active
bool JJ_ScalpFadeRunning(const int index)
  {
   if(g_scalp_fade_until[index] <= 0)
      return(false);
   if(TimeCurrent() >= g_scalp_fade_until[index])
     {
      g_scalp_fade_until[index] = 0;
      return(false);
     }
   int side = index == 0 ? 1 : -1;
   for(int i = iBarShift(_Symbol, PERIOD_M1, g_scalp_fade_time[index]) - 1; i >= 0; i--)
     {
      datetime bar_time = iTime(_Symbol, PERIOD_M1, i);
      if(bar_time >= g_scalp_fade_until[index])
         break;
      if(JJ_SignalOver(side, g_scalp_fade_stop[index], g_scalp_fade_take[index],
                       iHigh(_Symbol, PERIOD_M1, i), iLow(_Symbol, PERIOD_M1, i)))
        {
         g_scalp_fade_until[index] = 0;
         return(false);
        }
     }
   return(true);
  }

// the order the bot would have sent now, as a message; limit = last price that is not chasing
bool JJ_ScalpAutoSignal(const bool is_buy, const int setup, const int conf, const double entry,
                        const double stop_loss, const double limit, const JJRiskDecision &risk)
  {
   int side = is_buy ? 0 : 1;
   datetime now = TimeCurrent();
   if(now - g_auto_signal_time[side] < AutoSignalGapSeconds)
     {
      g_scalp_block_reason = "same signal was just sent";
      return(false);
     }
   // repeat.py: a repeat is not a worse signal, but stacking one idea makes bad days three times worse
   if(JJ_PaperRunning(side))
     {
      g_scalp_block_reason = (string)(is_buy ? "BUY" : "SELL") + " signal of " + JJ_PaperClock(side) + " still running";
      return(false);
     }
   // never send an AUTO signal against an active SCALP signal (e.g. 4 Dec 14:12 SELL against 14:03 SCALP BUY)
   if(JJ_ScalpFadeRunning(1 - side))
     {
      g_scalp_block_reason = (string)(is_buy ? "SELL" : "BUY") + " SCALP signal still running";
      return(false);
     }
   double close5 = iClose(_Symbol, PERIOD_M1, JJ_AGAINST_BARS);
   if(SignalNotAgainst && JJ_PriceAgainst(is_buy ? 1 : -1, entry, close5, g_scalp_atr))
     {
      g_scalp_block_reason = (string)(is_buy ? "price fell" : "price rose") + " in the last 5 minutes";
      return(false);
     }
   if(SignalNotAgainst && JJ_PriceSpiked(is_buy ? 1 : -1, entry, close5, g_scalp_atr))
     {
      g_scalp_block_reason = "price spiked too far in the last 5 minutes";
      return(false);
     }
   string against = JJ_PaperRunning(1 - side) ? JJ_PaperClock(1 - side) : "";
   double stretch = JJ_LiveStretch(entry, g_scalp_flow.ema_m1, g_scalp_atr);
   bool hold = !FollowMarketPlan || JJ_CanHold(is_buy ? 1 : -1, stretch, JJ_SituationLevel(g_sit_why));
   double risk_price = MathAbs(entry - stop_loss);
   g_paper_entry[side] = entry;
   g_paper_setup[side] = setup;
   g_paper_until[side] = now + 60 * (hold ? JJ_HOLD_MINUTES : JJ_FAST_MINUTES);
   g_paper_stop[side] = stop_loss;
   g_paper_take[side] = entry + (is_buy ? 1 : -1) * (hold ? risk_price : JJ_LockAt(risk_price, g_scalp_atr, false));
   g_auto_signal_time[side] = now;
   // a signal counts like a trade, so the pace limits stay the same
   int size = ArraySize(g_scalp_entry_times);
   ArrayResize(g_scalp_entry_times, size + 1);
   g_scalp_entry_times[size] = now;
   g_scalp_entries_this_bar++;
   g_scalp_pace_trades++;

   string name = is_buy ? "BUY" : "SELL";
   bool written = TelegramEvents &&
                  JJ_TgEvent("signal", JJ_TgText("kind", "AUTO") + JJ_TgText("side", name) +
                             JJ_TgText("setup", JJ_SETUP_NAME[setup]) + JJ_TgNumber("conf", conf, 0) +
                             JJ_TgNumber("price", entry, _Digits) + JJ_TgNumber("stop", stop_loss, _Digits) +
                             JJ_TgNumber("target", 2.0 * entry - stop_loss, _Digits) +
                             JJ_TgNumber("limit", limit, _Digits) + JJ_TgNumber("lot", risk.lots, 2) +
                             JJ_TgNumber("risk", risk.monetary_risk, 2) + JJ_TgText("exit", JJ_ScalpExitText()) +
                             JJ_HoldFields(is_buy ? 1 : -1, entry, risk_price, stretch) + JJ_JournalFields() +
                             (against == "" ? "" : JJ_TgText("against", against)) +
                             JJ_TgText("currency", AccountInfoString(ACCOUNT_CURRENCY)));
   JJ_LogEvent("SIGNAL " + name + " " + JJ_ScalpPrice(entry) + "  SL " + JJ_ScalpPrice(stop_loss) + "  " +
               JJ_SETUP_CODE[setup] + (written ? "  no order" : "  no order, NOT sent to Telegram"),
               !written ? JJ_CLR_AMBER : (is_buy ? JJ_CLR_GREEN : JJ_CLR_RED));
   if(AdvisorSound)
      PlaySound("alert.wav");
   return(true);
  }

bool JJ_ScalpOpen(const ENUM_ORDER_TYPE order_type, const MqlTick &signal_tick,
                  const int setup, const double level, const double stop_ref,
                  const int conf)
  {
   if(!JJ_ScalpAccountAllowed())
      return(JJ_RefuseOrderSubmission("scalper: account is not demo"));

   bool is_buy = order_type == ORDER_TYPE_BUY;
   if(setup < 0 || setup >= JJ_SETUP_COUNT)
      return(false);
   string learned = "";
   bool trend = JJ_PlanSetup(setup);
   bool manual = setup == JJ_SETUP_MANUAL || trend;   // the owner decided: skip the bot's entry filters only
   if(!manual &&
      JJ_ScalpLearnedBadPrice(is_buy, is_buy ? signal_tick.ask : signal_tick.bid, learned))
     {
      g_scalp_block_reason = learned;
      return(false);
     }
   // never chase: price already stretched far past the M1 EMA21 in the trade direction
   if(!manual && ScalpMaxStretchAtr > 0.0 && g_scalp_flow.ema_m1 > 0.0 && g_scalp_atr > 0.0)
     {
      double stretch = ((is_buy ? signal_tick.ask : signal_tick.bid) - g_scalp_flow.ema_m1) /
                       g_scalp_atr;
      if((is_buy && stretch > ScalpMaxStretchAtr) || (!is_buy && stretch < -ScalpMaxStretchAtr))
        {
         g_scalp_block_reason = "move stretched " + DoubleToString(MathAbs(stretch), 1) +
                                " ATR from EMA21 - not chasing";
         return(false);
        }
     }
   ENUM_SYMBOL_TRADE_MODE symbol_mode =
      (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if((is_buy && symbol_mode == SYMBOL_TRADE_MODE_SHORTONLY) ||
      (!is_buy && symbol_mode == SYMBOL_TRADE_MODE_LONGONLY))
      return(false);

   double spread = signal_tick.ask - signal_tick.bid;
   double min_distance = JJ_ScalpBrokerMinDistance();
   // stop: structural (beyond the sweep wick / FVG) when wider than the ATR stop,
   // never tighter (2 Dec: $1 stops were hit by noise within 1-4 seconds)
   double atr_stop = trend ? JJ_PlanStop(setup) :
                     g_scalp_atr * JJ_StopAtr(manual);
   if(atr_stop <= 0.0)
      return(JJ_ScalpRefuse("no ATR for the stop yet"));
   double stop_distance = atr_stop;
   if(stop_ref > 0.0)
     {
      double signal_entry = is_buy ? signal_tick.ask : signal_tick.bid;
      double structural = is_buy ? signal_entry - stop_ref : stop_ref - signal_entry;
      if(structural > 0.0)
         stop_distance = MathMax(atr_stop, MathMin(atr_stop * 1.3, structural));
     }
   stop_distance = MathMax(stop_distance, min_distance + spread + 2.0 * g_scalp_spec.tick_size);
   // quiet market: widen the stop (and target) just enough for the spread rule,
   // never past the structural clamp; lot size shrinks with it
   double spread_floor = spread / ScalpMaxSpreadToStopRatio;
   if(stop_distance < spread_floor && spread_floor <= atr_stop * 1.3)
      stop_distance = spread_floor;
   if(spread > stop_distance * ScalpMaxSpreadToStopRatio + 1e-9)
     {
      g_scalp_block_reason = "spread too large for the stop";
      return(false);
     }

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   bool opened = false;
   g_scalp_last_attempt = TimeCurrent();

   for(int attempt = 1; attempt <= JJ_SCALP_SEND_ATTEMPTS; attempt++)
     {
      MqlTick tick;
      if(!SymbolInfoTick(_Symbol, tick) || tick.bid <= 0.0 || tick.ask < tick.bid)
         return(JJ_RefuseOrderSubmission("scalper: quote unavailable"));

      double entry = is_buy ? tick.ask : tick.bid;
      double chase = is_buy ? entry - level : level - entry;
      if(chase > g_scalp_atr * ScalpMaxChaseAtr + (tick.ask - tick.bid))   // also guards clicks
        {
         g_scalp_block_reason = "price ran away - not chasing";
         return(false);
        }

      // whole ticks only: the stop distance rounds up and the target rounds
      // away from entry, so tick rounding can never make reward < risk
      double tick_size = g_scalp_spec.tick_size;
      double risk_ticks = MathCeil(stop_distance / tick_size - 1e-9);
      double reward_ticks = MathCeil(risk_ticks * (trend ? JJ_PlanRR(setup) : JJ_TargetRR(manual)) - 1e-9);
      double stop_loss = JJ_ScalpAlign(is_buy ? entry - risk_ticks * tick_size
                                              : entry + risk_ticks * tick_size);
      double take_profit = JJ_ScalpAlign(is_buy ? entry + reward_ticks * tick_size
                                                : entry - reward_ticks * tick_size);

      // protection must be on the correct side and outside broker limits
      if(!JJ_IsProtectedDirection(order_type, entry, stop_loss))
         return(JJ_ScalpRefuse("stop on wrong side"));
      double reference = is_buy ? tick.bid : tick.ask;
      if(MathAbs(reference - stop_loss) < min_distance ||
         MathAbs(take_profit - reference) < min_distance)
         return(JJ_ScalpRefuse("SL/TP inside broker stop level"));
      double reward = MathAbs(take_profit - entry);
      double risk_distance = MathAbs(entry - stop_loss);
      if(risk_distance <= 0.0 ||
         reward / risk_distance + 1e-6 < JJ_SCALP_HARD_MIN_RISK_REWARD)
         return(JJ_ScalpRefuse("reward smaller than risk"));

      JJRiskDecision risk;
      if(manual || JJ_ScalpUsesFixedLots())
         risk = JJ_ScalpFixedLotDecision(manual ? JJ_ButtonLot() : JJ_ScalpFixedLotSize(),
                                         manual ? JJ_ManualShare() : 1,
                                         equity, entry, stop_loss);
      else
        {
         risk = JJ_CalculateLotSize(
            equity, ScalpRiskPercent, entry, stop_loss, order_type, g_scalp_spec
         );
         if(!risk.accepted)
            risk = JJ_ScalpMinLotDecision(equity, entry, stop_loss);
        }
      if(!risk.accepted)
        {
         // visible on the panel; short pause before trying again
         g_scalp_pause_until = TimeCurrent() + JJ_SCALP_FAILED_SEND_PAUSE_SECONDS;
         JJ_LogEvent("Trade refused: " + risk.reason, JJ_CLR_RED);
         return(JJ_ScalpRefuse(risk.reason));
        }

      string reason = "";
      if(!(manual && JJ_ScalpRiskLimitOff()) &&
         !JJ_CombinedRiskWithinLimit(risk.monetary_risk, equity, reason))
        {
         g_scalp_block_reason = reason;
         return(false);
        }

      double margin = 0.0;
      if(!OrderCalcMargin(order_type, _Symbol, risk.lots, entry, margin) ||
         margin <= 0.0 ||
         margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.5)
        {
         g_scalp_pause_until = TimeCurrent() + JJ_SCALP_FAILED_SEND_PAUSE_SECONDS;
         double step = g_scalp_spec.lot_step;
         double most = margin > 0.0 && step > 0.0 ?
                       MathFloor(risk.lots * AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.5 / margin / step) * step : 0.0;
         return(JJ_ScalpRefuse("not enough free margin (max " + DoubleToString(most, 2) + " lot now)"));
        }

      MqlTradeRequest request;
      MqlTradeCheckResult check;
      MqlTradeResult result;
      ZeroMemory(request);
      ZeroMemory(check);
      ZeroMemory(result);
      request.action = TRADE_ACTION_DEAL;
      request.symbol = _Symbol;
      request.volume = risk.lots;
      request.type = order_type;
      request.price = entry;
      request.sl = stop_loss;
      request.tp = take_profit;
      request.deviation = (ulong)ScalpSlippagePoints;
      request.magic = (ulong)ScalpMagicNumber;
      request.type_filling = g_scalp_filling;
      request.type_time = ORDER_TIME_GTC;
      request.comment = JJ_SCALP_COMMENT_PREFIX +
                        IntegerToString((long)MathRound(risk_distance / g_scalp_spec.point)) +
                        " s=" + JJ_SETUP_CODE[setup] +
                        " v=" + DoubleToString(risk.lots, 2);

      if(!OrderCheck(request, check))
        {
         g_scalp_pause_until = TimeCurrent() + JJ_SCALP_FAILED_SEND_PAUSE_SECONDS;
         return(JJ_RefuseOrderSubmission(
            "scalper: broker pre-check failed retcode=" +
            IntegerToString((int)check.retcode) + " " + check.comment
         ));
        }

      // last step before the order: everything above was checked for real
      if(!manual && JJ_ScalpSignalOnly())
         return(JJ_ScalpAutoSignal(is_buy, setup, conf, entry, stop_loss,
                                   JJ_ScalpAlign(is_buy ? level + g_scalp_atr * ScalpMaxChaseAtr + (tick.ask - tick.bid)
                                                        : level - g_scalp_atr * ScalpMaxChaseAtr - (tick.ask - tick.bid)),
                                   risk));

      ResetLastError();
      bool sent = OrderSend(request, result);
      if(sent && (result.retcode == TRADE_RETCODE_DONE ||
                  result.retcode == TRADE_RETCODE_DONE_PARTIAL))
        {
         int size = ArraySize(g_scalp_entry_times);
         ArrayResize(g_scalp_entry_times, size + 1);
         g_scalp_entry_times[size] = TimeCurrent();
         g_scalp_entries_this_bar++;
         g_scalp_pace_trades++;
         g_scalp_stats_dirty = true;
         // the position identifier is the ticket of the opening order
         JJ_ScalpTrack(result.order, risk_distance);
         JJ_ScalpRememberSetup(result.order, setup);
         int tracked = JJ_ScalpFindTracked(result.order);
         if(tracked >= 0)
           {
            g_scalp_requested[tracked] = entry;
            g_scalp_init_volume[tracked] = result.volume > 0.0 ? result.volume : risk.lots;
           }
         JJ_LogEvent((is_buy ? "BUY " : "SELL ") + DoubleToString(result.volume, 2) +
                     " @ " + JJ_ScalpPrice(result.price) + "  " + JJ_SETUP_CODE[setup] +
                     "  conf " + IntegerToString(conf) +
                     "  risk " + DoubleToString(risk.monetary_risk, 2) +
                     (manual && risk.lots < JJ_ButtonLot() - 1e-9 ?
                      "  (1% limit, wanted " + DoubleToString(JJ_ButtonLot(), 2) + ")" : ""),
                     is_buy ? JJ_CLR_GREEN : JJ_CLR_RED);
         JJ_ScalpReanchorToFill(result.order, is_buy, entry, risk_distance);
         if(TelegramEvents)
            JJ_TgEvent("open", JJ_TgText("id", IntegerToString((long)result.order)) +
                       JJ_TgText("side", is_buy ? "BUY" : "SELL") + JJ_TgText("setup", JJ_SETUP_NAME[setup]) +
                       JJ_TgText("by", manual ? "you" : "bot") + JJ_TgNumber("lots", result.volume, 2) +
                       JJ_TgNumber("price", result.price, _Digits) + JJ_TgNumber("stop", stop_loss, _Digits) +
                       JJ_TgNumber("risk", risk.monetary_risk, 2) + JJ_JournalFields() +
                       JJ_TgText("currency", AccountInfoString(ACCOUNT_CURRENCY)));
         opened = true;
         break;
        }

      Print(
         "JJ scalp send attempt ", attempt, " failed: retcode=", result.retcode,
         " ", result.comment, " err=", GetLastError()
      );
      if(!JJ_ScalpRetryable(result.retcode))
        {
         JJ_LogEvent("Order rejected: " + result.comment, JJ_CLR_RED);
         g_scalp_pause_until = TimeCurrent() + JJ_SCALP_FAILED_SEND_PAUSE_SECONDS;
         g_scalp_stats_dirty = true;   // re-read history in case it filled
         break;
        }
     }
   return(opened);
  }

//--- zones already traded (or broken) are not tapped again
bool JJ_ScalpZoneUsed(const string key)
  {
   for(int i = 0; i < JJ_KL_MAX_TAPS; i++)
      if(g_scalp_used_zone[i] == key)
         return(true);
   return(false);
  }

void JJ_ScalpMarkZoneUsed(const string key)
  {
   if(key == "" || JJ_ScalpZoneUsed(key))
      return;
   g_scalp_used_zone[g_scalp_used_next] = key;
   g_scalp_used_next = (g_scalp_used_next + 1) % JJ_KL_MAX_TAPS;
  }

// tick-by-tick: price pulls back into a zone, then bounces -> true (enter now)
bool JJ_ScalpTapStep(const int side, const MqlTick &tick, JJTapState &tap, double &stop_ref,
                     const bool allow_levels, const bool allow_ema)
  {
   stop_ref = 0.0;
   double atr = g_scalp_atr;
   double price = tick.bid;
   double prev = g_scalp_prev_bid;
   if(atr <= 0.0 || prev <= 0.0)
      return(false);
   double broken = atr * JJ_SCALP_TAP_BREAK_ATR;
   datetime now = TimeCurrent();

   if(!tap.active)
     {
      for(int i = 0; i < g_kl_tap_count; i++)
        {
         JJZone z = g_kl_tap[i];
         if(z.side != side || (z.tag == "EMA" ? !allow_ema : !allow_levels))
            continue;
         // must arrive from outside: a pullback into the zone, not price already sitting in it
         bool arrived = side > 0 ? (prev > z.top && price <= z.top && price >= z.bottom - broken)
                                 : (prev < z.bottom && price >= z.bottom && price <= z.top + broken);
         if(!arrived)
            continue;
         string key = JJ_KlZoneKey(z, _Digits);
         if(JJ_ScalpZoneUsed(key))
            continue;
         tap.active = true;
         tap.zone = z;
         tap.extreme = price;
         tap.start = now;
         tap.key = key;
         JJ_LogEvent((side > 0 ? "Tap BUY zone " : "Tap SELL zone ") + z.tag + " " +
                     JJ_ScalpPrice(side > 0 ? z.top : z.bottom) + " - waiting for bounce",
                     JJ_CLR_BLUE);
         break;
        }
      return(false);
     }

   tap.extreme = side > 0 ? MathMin(tap.extreme, price) : MathMax(tap.extreme, price);
   if((side > 0 && price < tap.zone.bottom - broken) ||
      (side < 0 && price > tap.zone.top + broken))
     {
      JJ_ScalpMarkZoneUsed(tap.key);
      JJ_LogEvent(tap.zone.tag + " broken - no trade", JJ_CLR_MUTED);
      tap.active = false;
      return(false);
     }
   if(now - tap.start > ScalpTapMaxSeconds)
     {
      tap.active = false;
      return(false);
     }
   double bounce = MathMax(atr * ScalpTapBounceAtr, 2.0 * (tick.ask - tick.bid));
   bool bounced = side > 0 ? price >= tap.extreme + bounce : price <= tap.extreme - bounce;
   if(!bounced)
      return(false);
   double buffer = MathMax(2.0 * g_scalp_spec.tick_size, atr * 0.10);
   stop_ref = side > 0 ? JJ_ScalpAlign(MathMin(tap.extreme, tap.zone.bottom) - buffer)
                       : JJ_ScalpAlign(MathMax(tap.extreme, tap.zone.top) + buffer);
   tap.active = false;
   return(true);
  }

// a trigger fired but no order went out: say why on the panel (not every tick)
void JJ_ScalpNoteSkip(const string what)
  {
   string why = g_scalp_block_reason;
   if(why == "")
      return;
   datetime now = TimeCurrent();
   if(why == g_scalp_skip_reason && now - g_scalp_skip_time < JJ_SCALP_SKIP_LOG_SECONDS)
      return;
   g_scalp_skip_reason = why;
   g_scalp_skip_time = now;
   JJ_LogEvent("Skipped " + what + ": " + why, JJ_CLR_AMBER);
  }

void JJ_ScalpTryEntry(const MqlTick &tick, const bool allowed)
  {
   if(g_scalp_prev_bid <= 0.0)
      return;

   // zone taps are followed on every tick so a fast pullback is never missed
   double tap_buy_stop = 0.0;
   double tap_sell_stop = 0.0;
   bool tap_buy = (g_scalp_zt_buy_ok || g_scalp_pb_buy_ok) &&
                  JJ_ScalpTapStep(1, tick, g_scalp_tap_buy, tap_buy_stop,
                                  g_scalp_zt_buy_ok, g_scalp_pb_buy_ok);
   bool tap_sell = (g_scalp_zt_sell_ok || g_scalp_pb_sell_ok) &&
                   JJ_ScalpTapStep(-1, tick, g_scalp_tap_sell, tap_sell_stop,
                                   g_scalp_zt_sell_ok, g_scalp_pb_sell_ok);
   if(!allowed)
      return;

   // bar setups: a fresh cross of the trigger, or (first check after arming)
   // a trigger price already passed - JJ_ScalpOpen still refuses to chase
   bool buy_cross = g_scalp_buy_bias && tick.bid > g_scalp_buy_level &&
                    (g_scalp_prev_bid <= g_scalp_buy_level ||
                     (ScalpInstantArmedEntry && g_scalp_buy_fresh));
   bool sell_cross = g_scalp_sell_bias && tick.bid < g_scalp_sell_level &&
                     (g_scalp_prev_bid >= g_scalp_sell_level ||
                      (ScalpInstantArmedEntry && g_scalp_sell_fresh));
   g_scalp_buy_fresh = false;
   g_scalp_sell_fresh = false;

   if(buy_cross)
     {
      if(!JJ_ScalpOpen(ORDER_TYPE_BUY, tick, g_scalp_buy_setup, g_scalp_buy_level,
                       g_scalp_buy_stop_ref, g_scalp_buy_conf))
         JJ_ScalpNoteSkip("BUY " + JJ_SETUP_CODE[g_scalp_buy_setup]);
     }
   else if(sell_cross)
     {
      if(!JJ_ScalpOpen(ORDER_TYPE_SELL, tick, g_scalp_sell_setup, g_scalp_sell_level,
                       g_scalp_sell_stop_ref, g_scalp_sell_conf))
         JJ_ScalpNoteSkip("SELL " + JJ_SETUP_CODE[g_scalp_sell_setup]);
     }
   else if(tap_buy)
     {
      bool pb = g_scalp_tap_buy.zone.tag == "EMA";
      int setup = pb ? JJ_SETUP_PULLBACK : JJ_SETUP_ZONE_TAP;
      if(JJ_ScalpOpen(ORDER_TYPE_BUY, tick, setup, tick.ask, tap_buy_stop,
                      pb ? g_scalp_buy_conf : g_scalp_zt_buy_conf))
         JJ_ScalpMarkZoneUsed(g_scalp_tap_buy.key);
      else
         JJ_ScalpNoteSkip("BUY " + JJ_SETUP_CODE[setup]);
     }
   else if(tap_sell)
     {
      bool pb = g_scalp_tap_sell.zone.tag == "EMA";
      int setup = pb ? JJ_SETUP_PULLBACK : JJ_SETUP_ZONE_TAP;
      if(JJ_ScalpOpen(ORDER_TYPE_SELL, tick, setup, tick.bid, tap_sell_stop,
                      pb ? g_scalp_sell_conf : g_scalp_zt_sell_conf))
         JJ_ScalpMarkZoneUsed(g_scalp_tap_sell.key);
      else
         JJ_ScalpNoteSkip("SELL " + JJ_SETUP_CODE[setup]);
     }
  }

//+------------------------------------------------------------------+
//| Position management                                                |
//+------------------------------------------------------------------+
bool JJ_ScalpCanModify(const ENUM_POSITION_TYPE type,
                       const MqlTick &tick,
                       const double current_sl,
                       const double current_tp)
  {
   double freeze =
      (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * g_scalp_spec.point;
   if(freeze <= 0.0)
      return(true);
   double price = type == POSITION_TYPE_BUY ? tick.bid : tick.ask;
   if(current_sl > 0.0 && MathAbs(price - current_sl) <= freeze)
      return(false);
   if(current_tp > 0.0 && MathAbs(current_tp - price) <= freeze)
      return(false);
   return(true);
  }

bool JJ_ScalpClose(const ulong ticket, const string why)
  {
   g_scalp_stats_dirty = true;
   if(g_scalp_trade.PositionClose(ticket, (ulong)ScalpSlippagePoints) &&
      (g_scalp_trade.ResultRetcode() == TRADE_RETCODE_DONE ||
       g_scalp_trade.ResultRetcode() == TRADE_RETCODE_PLACED))
     {
      JJ_LogEvent("Closing #" + IntegerToString((long)ticket) + ": " + why, JJ_CLR_AMBER);
      return(true);
     }
   if(!PositionSelectByTicket(ticket))
      return(true);   // already gone: the stop or target was faster
   Print(
      "JJ scalp close failed #", ticket, " (", why, ") retcode=",
      g_scalp_trade.ResultRetcode(), " ", g_scalp_trade.ResultRetcodeDescription()
   );
   return(false);
  }

// tries each trade up to 3 times and reports what is really still open
void JJ_ScalpCloseAll(const string why)
  {
   ulong tickets[];
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      int size = ArraySize(tickets);
      ArrayResize(tickets, size + 1);
      tickets[size] = ticket;
     }
   int closed = 0;
   string error = "";
   for(int i = 0; i < ArraySize(tickets); i++)
     {
      bool done = false;
      for(int attempt = 1; attempt <= JJ_SCALP_CLOSE_ATTEMPTS && !done; attempt++)
        {
         done = JJ_ScalpClose(tickets[i], why);
         if(!done)
            error = g_scalp_trade.ResultRetcodeDescription();
        }
      if(done)
         closed++;
     }
   int left = ArraySize(tickets) - closed;
   if(ArraySize(tickets) == 0)
      g_scalp_manual_note = "nothing to close";
   else if(left == 0)
      g_scalp_manual_note = IntegerToString(closed) + " trade(s) closed";
   else
      g_scalp_manual_note = IntegerToString(left) + " STILL OPEN - press again: " + error;
   g_scalp_manual_note_ms = GetTickCount();
   JJ_LogEvent(why + ": " + g_scalp_manual_note, left > 0 ? JJ_CLR_RED : JJ_CLR_AMBER);
  }

bool JJ_ScalpThrottled(const ulong id, const double risk_distance, const MqlTick &tick)
  {
   int tracked = JJ_ScalpFindTracked(id);
   if(tracked < 0)
     {
      JJ_ScalpTrack(id, risk_distance);
      tracked = JJ_ScalpFindTracked(id);
     }
   if(tracked < 0)
      return(false);
   if(tick.time_msc - g_scalp_modify_msc[tracked] < JJ_SCALP_MODIFY_THROTTLE_MS)
      return(true);
   g_scalp_modify_msc[tracked] = tick.time_msc;
   return(false);
  }

// fast profit lock in price; returns true when a request was sent for this trade
bool JJ_ScalpSecure(const ulong ticket, const ulong id, const ENUM_POSITION_TYPE type,
                    const double open_price, const double stop_loss, const double take_profit,
                    const double risk_distance, const double min_distance)
  {
   MqlTick tick;                                  // fresh: earlier trades may have taken seconds
   if(SecureAtPrice <= 0.0 || stop_loss <= 0.0 || !SymbolInfoTick(_Symbol, tick) || tick.bid <= 0.0 ||
      tick.ask < tick.bid)
      return(false);
   bool is_buy = type == POSITION_TYPE_BUY;
   double price = is_buy ? tick.bid : tick.ask;       // the side the stop is filled on
   double gain = is_buy ? price - open_price : open_price - price;
   if(gain < SecureAtPrice - 1e-9)
      return(false);
   double desired = JJ_ScalpAlign(is_buy ? price - SecureTrailPrice : price + SecureTrailPrice);
   double step = MathMax(JJ_SCALP_SECURE_STEP_PRICE, g_scalp_spec.tick_size);
   bool better = is_buy ? desired >= stop_loss + step - 1e-9 : desired <= stop_loss - step + 1e-9;
   if(!better || MathAbs(price - desired) < min_distance ||
      !JJ_ScalpCanModify(type, tick, stop_loss, take_profit))
      return(false);
   int tracked = JJ_ScalpFindTracked(id);
   if(tracked < 0)
     {
      JJ_ScalpTrack(id, risk_distance);
      tracked = JJ_ScalpFindTracked(id);
     }
   if(tracked >= 0)
     {
      if(tick.time_msc - g_scalp_modify_msc[tracked] < JJ_SCALP_SECURE_THROTTLE_MS)
         return(false);
      g_scalp_modify_msc[tracked] = tick.time_msc;
     }
   g_scalp_trade.SetAsyncMode(true);
   bool sent = g_scalp_trade.PositionModify(ticket, desired, take_profit);
   g_scalp_trade.SetAsyncMode(false);
   if(!sent)
      Print("JJ scalp fast lock failed #", ticket, " retcode=", g_scalp_trade.ResultRetcode(),
            " ", g_scalp_trade.ResultRetcodeDescription());
   return(true);
  }

// profit in price at the best M1 close since the trade opened (works after a restart)
// Can the move hold? M5, M15 and H1 with the trade, the last closed M1 candle on the right side of
// its EMA21 and not a big candle against. 1 = yes, 0 = no, -1 = the data is missing right now.
// Tick test (holdtest.py): bigger wins, fewer wins, the same average.
int JJ_HoldVerdict(const int side)
  {
   if(!g_mtf.ready || !g_scalp_flow.ready || g_scalp_flow.ema_m1 <= 0.0 || g_scalp_last_close <= 0.0 ||
      TimeCurrent() - g_scalp_bar_time > JJ_HOLD_DATA_SECONDS)
      return(-1);
   return(JJ_SmartWait(side) && side * (g_scalp_last_close - g_scalp_flow.ema_m1) > 0.0 &&
          side * g_scalp_last_body_atr > -JJ_HOLD_MAX_AGAINST_ATR ? 1 : 0);
  }

// A tightened stop cannot be undone, so a short data gap (new candle, EA just attached) keeps the
// last answer for JJ_HOLD_GRACE_MS. After that, missing data means: tight stop.
bool JJ_SmartHold(const int side)
  {
   if(SmartHoldPercent <= 0.0)
      return(false);
   if(SmartHoldAlways)
      return(true);
   int i = side > 0 ? 0 : 1;
   int verdict = JJ_HoldVerdict(side);
   uint now_ms = GetTickCount();
   if(verdict >= 0)
     {
      g_hold_last[i] = verdict;
      g_hold_ms[i] = now_ms;
      return(verdict == 1);
     }
   if(g_hold_ms[i] == 0)
     {
      g_hold_last[i] = 1;
      g_hold_ms[i] = now_ms;
     }
   return(g_hold_last[i] == 1 && now_ms - g_hold_ms[i] < JJ_HOLD_GRACE_MS);
  }

double JJ_SmartBestClose(const bool is_buy, const double open_price, const datetime opened,
                         const double spread)
  {
   double best = -DBL_MAX;
   for(int bar = 1; bar <= 62; bar++)
     {
      datetime start = iTime(_Symbol, PERIOD_M1, bar);
      if(start == 0 || start + 60 <= opened)
         break;                                   // closed before the trade existed
      double close = iClose(_Symbol, PERIOD_M1, bar);
      best = MathMax(best, is_buy ? close - open_price : open_price - close - spread);
     }
   return(best);
  }

// takes over a phone trade: missing stop and target are added, the owner's own ones are kept.
// true = nothing else may be done with it on this price. It never closes the trade.
bool JJ_PhoneTried(const ulong id)
  {
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(id != 0 && g_phone_sent_id[i] == id)
         return(true);
   return(false);
  }

// true = this trade's stop was sent a moment ago (other trades are not held up)
bool JJ_PhoneSentRecently(const ulong id)
  {
   uint now_ms = GetTickCount();
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(g_phone_sent_id[i] == id && id != 0)
        {
         if(now_ms - g_phone_sent_ms[i] < JJ_PHONE_RETRY_MS)
            return(true);
         g_phone_sent_ms[i] = now_ms;
         return(false);
        }
   g_phone_sent_id[g_phone_sent_next] = id;
   g_phone_sent_ms[g_phone_sent_next] = now_ms;
   g_phone_sent_next = (g_phone_sent_next + 1) % JJ_SCALP_TRACKED_MAX;
   return(false);
  }

// first stop of a phone trade: the balanced 5 ATR only while this and every open stop stay inside 1%
double JJ_PhoneStop(const ulong ticket, const double volume)
  {
   if(!JJ_BalancedOn(true))
      return(g_scalp_atr * ManualStopAtrMultiplier);
   double open_risk = JJ_ScalpOpenStopLoss();
   int waiting = 0;                                // a burst shares the money
   for(int index = PositionsTotal() - 1; index >= 0; index--)
      if(PositionGetTicket(index) != 0 && JJ_ScalpIsOwnPosition() && PositionGetDouble(POSITION_SL) <= 0.0)
         waiting++;
   if(!PositionSelectByTicket(ticket))             // the loops above moved the selection
      return(g_scalp_atr * ManualStopAtrMultiplier);
   double money = (AccountInfoDouble(ACCOUNT_EQUITY) * JJ_SAFE_RISK_PERCENT / 100.0 - open_risk) / MathMax(1, waiting);
   return(JJ_BalancedPhoneStop(g_scalp_atr, ManualStopAtrMultiplier, g_plan_atr, money,
                               volume * g_scalp_spec.tick_value / g_scalp_spec.tick_size));
  }

bool JJ_PhoneAdopt(const ulong ticket, const ulong id, const bool is_buy, const double open_price,
                   const double stop_loss, const double take_profit, const double volume,
                   const double min_distance)
  {
   bool known = false;
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX && !known; i++)
      known = g_seen_phone[i] == id;
   if(known && stop_loss > 0.0)
      return(false);
   if(g_scalp_atr <= 0.0)
      return(true);                                // no ATR yet: wait, do not guess
   MqlTick fresh;                                  // the price may have moved while other trades were handled
   if(!SymbolInfoTick(_Symbol, fresh) || fresh.bid <= 0.0 || fresh.ask < fresh.bid)
      return(true);
   int side = is_buy ? 1 : -1;
   double price = is_buy ? fresh.bid : fresh.ask;
   double risk = JJ_PhoneStop(ticket, volume);
   double sl = stop_loss;
   double tp = take_profit;
   if(stop_loss > 0.0 && side * (open_price - stop_loss) > 0.0)
      risk = side * (open_price - stop_loss);      // the owner's own stop defines the risk
   if(stop_loss <= 0.0)
     {
      sl = JJ_ScalpAlign(open_price - side * risk);
      double room = MathMax(min_distance, fresh.ask - fresh.bid) + 2.0 * g_scalp_spec.tick_size;
      if(side * (price - sl) < room)               // price already ran past it: full distance from here
         sl = JJ_ScalpAlign(price - side * risk);
     }
   if(take_profit <= 0.0 && !known)
     {
      double distance = g_manual_exit == JJ_EXIT_FAST ? JJ_ScalpTargetDistance(volume) :
                        risk * JJ_TargetRR(true);
      double wanted = JJ_ScalpAlign(open_price + side * distance);
      if(side * (wanted - price) >= MathMax(min_distance, g_scalp_spec.tick_size))
         tp = wanted;
     }
   // second try: the stop alone, a refused target must never keep a trade without protection
   if(JJ_PhoneTried(id))
      tp = take_profit;
   if(sl != stop_loss || tp != take_profit)
     {
      if(JJ_PhoneSentRecently(id))
         return(true);
      // sent without waiting, so a burst from the phone is protected in one go; it counts as
      // protected only when the broker shows the stop, otherwise it is sent again
      g_scalp_trade.SetAsyncMode(true);
      bool sent = g_scalp_trade.PositionModify(ticket, sl, tp);
      g_scalp_trade.SetAsyncMode(false);
      if(!sent)
         Print("JJ phone trade #", ticket, " not protected yet, trying again: ",
               g_scalp_trade.ResultRetcodeDescription());
      return(true);
     }
   if(!known)
     {
      JJ_ScalpTrack(id, risk);
      g_seen_phone[g_seen_phone_next] = id;
      g_seen_phone_next = (g_seen_phone_next + 1) % JJ_SCALP_TRACKED_MAX;
      JJ_LogEvent("PHONE " + (string)(is_buy ? "BUY " : "SELL ") + DoubleToString(volume, 2) + " @ " +
                  JJ_ScalpPrice(open_price) + "  stop " + JJ_ScalpPrice(sl), JJ_CLR_BLUE);
      if(TelegramEvents)
         JJ_TgEvent("open", JJ_TgText("id", IntegerToString((long)id)) +
                    JJ_TgText("side", is_buy ? "BUY" : "SELL") + JJ_TgText("setup", "Phone") +
                    JJ_TgText("by", "phone") + JJ_TgNumber("lots", volume, 2) +
                    JJ_TgNumber("price", open_price, _Digits) + JJ_TgNumber("stop", sl, _Digits) +
                    JJ_TgNumber("risk", MathMax(0.0, side * (open_price - sl)) * volume *
                                g_scalp_spec.tick_value / g_scalp_spec.tick_size, 2) + JJ_JournalFields() +
                    JJ_TgText("currency", AccountInfoString(ACCOUNT_CURRENCY)));
     }
   return(true);                                   // the next price sees the new stop and target
  }

// report a profit lock only when the broker really holds the new stop
void JJ_SmartNoteLock(const ulong id, const int side, const double open_price, const double stop_loss,
                      const double volume)
  {
   if(stop_loss <= 0.0 || side * (stop_loss - open_price) <= 0.0)
      return;
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(g_seen_lock[i] == id)
         return;
   g_seen_lock[g_seen_lock_next] = id;
   g_seen_lock_next = (g_seen_lock_next + 1) % JJ_SCALP_TRACKED_MAX;
   JJ_LogEvent("#" + IntegerToString((long)id) + " profit locked at " + JJ_ScalpPrice(stop_loss),
               JJ_CLR_GREEN);
   if(TelegramEvents)
      JJ_TgEvent("locked", JJ_TgText("id", IntegerToString((long)id)) +
                 JJ_TgText("side", side > 0 ? "BUY" : "SELL") + JJ_TgNumber("stop", stop_loss, _Digits) +
                 JJ_TgNumber("money", side * (stop_loss - open_price) * volume * g_scalp_spec.tick_value /
                             g_scalp_spec.tick_size, 2) +
                 JJ_TgText("currency", AccountInfoString(ACCOUNT_CURRENCY)));
  }

// HOLD / FAST for a message: the label, why, and the price where the stop starts to keep profit
string JJ_HoldFields(const int side, const double entry, const double risk, const double stretch)
  {
   if(!FollowMarketPlan)
      return("");
   int level = JJ_SituationLevel(g_sit_why);
   bool hold = JJ_CanHold(side, stretch, level);
   return(JJ_TgNumber("hold", hold ? 1 : 0, 0) +
          JJ_TgNumber("mins", hold ? JJ_HOLD_MINUTES : JJ_FAST_MINUTES, 0) + JJ_TgText("holdwhy", JJ_HoldWhy(side, stretch, level)) +
          JJ_TgNumber("secure", entry + side * JJ_LockAt(risk, g_scalp_atr, hold), _Digits) +
          JJ_TgNumber("tight", g_scalp_atr * ManualStopAtrMultiplier, 2) +      // what a big phone lot gets
          JJ_TgNumber("plan_stop", g_scalp_atr * JJ_StopAtr(true), 2) +
          JJ_TgNumber("travel", g_travel, 2));
  }

// is this trade one to hold? Decided once when it is new; older trades keep the exit they had
bool JJ_TradeHold(const ulong id, const int side, const double open_price, const double risk, const datetime opened)
  {
   if(!FollowMarketPlan)
      return(true);
   for(int i = 0; i < JJ_SCALP_TRACKED_MAX; i++)
      if(g_label_id[i] == id)
         return(g_label_hold[i]);
   string key = "JJH_" + IntegerToString((long)id);
   bool saved = !JJ_ScalpIsTester() && GlobalVariableCheck(key);
   bool hold = true;
   if(saved)
      hold = GlobalVariableGet(key) > 0.5;
   else if(TimeCurrent() - opened <= JJ_LABEL_SECONDS)
     {
      double stretch = JJ_LiveStretch(open_price, g_scalp_flow.ema_m1, g_scalp_atr);
      // the order follows a SCALP BUY signal: same answer as the signal, a few cents later
      if(side > 0 && g_scalp_signal_side[1] > 0 && TimeCurrent() - g_scalp_signal_time[1] <= JJ_LABEL_FOLLOWS)
         stretch = MathMin(stretch, -JJ_HOLD_DIP_ATR);
      hold = JJ_CanHold(side, stretch, JJ_SituationLevel(g_sit_why));
      if(!JJ_ScalpIsTester())
         GlobalVariableSet(key, hold ? 1.0 : 0.0);
      int at = side > 0 ? 0 : 1;
      if(TimeCurrent() - g_label_told[at] >= JJ_LABEL_GAP)
        {
         g_label_told[at] = TimeCurrent();
         JJ_LogEvent((string)(side > 0 ? "BUY" : "SELL") + (hold ? " CAN HOLD A LITTLE" : " FAST: take profit soon"),
                     hold ? JJ_CLR_BLUE : JJ_CLR_AMBER);
         if(TelegramEvents)
            JJ_TgEvent("label", JJ_TgText("side", side > 0 ? "BUY" : "SELL") +
                       JJ_TgNumber("price", open_price, _Digits) +
                       JJ_TgNumber("stop", open_price - side * risk, _Digits) + JJ_HoldFields(side, open_price, risk, stretch));
        }
     }
   g_label_id[g_label_next] = id;
   g_label_hold[g_label_next] = hold;
   g_label_next = (g_label_next + 1) % JJ_SCALP_TRACKED_MAX;
   return(hold);
  }

// cut or wait: one stop rule, checked on every price, stricter only when a candle closes
void JJ_SmartExit(const ulong ticket, const ulong id, const ENUM_POSITION_TYPE type,
                  const double open_price, const double stop_loss, const double take_profit,
                  const double risk_distance, const datetime opened,
                  const double min_distance)
  {
   MqlTick tick;                                   // fresh: earlier trades may have taken seconds
   if(risk_distance <= 0.0 || !SymbolInfoTick(_Symbol, tick) || tick.bid <= 0.0 || tick.ask < tick.bid)
      return;
   bool is_buy = type == POSITION_TYPE_BUY;
   int side = is_buy ? 1 : -1;
   double atr = risk_distance / JJ_SMART_STOP_ATR;
   double price = is_buy ? tick.bid : tick.ask;
   double gain = side * (price - open_price);
   double best = JJ_SmartBestClose(is_buy, open_price, opened, tick.ask - tick.bid);
   // timeframes still loading (just after a start): stay wide, a tight stop cannot be undone
   double room = (!g_mtf.ready || JJ_SmartWait(side) ? JJ_SMART_WIDE_ATR : JJ_SMART_TIGHT_ATR) * atr;

   bool manual = JJ_ScalpIsManualPosition();
   bool balanced = JJ_BalancedOn(manual);
   bool hold = balanced || JJ_SmartHold(side);     // balanced: never cut at market, only stop and target
   if(!balanced && gain > 0.0 && g_hold_mode[is_buy ? 0 : 1] != (hold ? 1 : 0))
     {
      g_hold_mode[is_buy ? 0 : 1] = hold ? 1 : 0;
      JJ_LogEvent((string)(is_buy ? "BUY" : "SELL") +
                  (hold ? (string)(SmartHoldAlways ? " fixed: stop keeps " : " can hold: stop keeps ") + DoubleToString(SmartHoldPercent, 0) + "% of the profit"
                        : " cannot hold: tight stop"), hold ? JJ_CLR_BLUE : JJ_CLR_AMBER);
     }

   double keep = 0.0;                              // profit the stop should hold, 0 = not yet
   double lock_at = MathMax(MathMin(SmartLockAtPrice, JJ_SMART_LOCK_ATR * atr), SmartLockPrice * 2.5);
   if(gain >= lock_at - 1e-9)
      keep = SmartLockPrice;
   if(hold)
     {
      if(keep > 0.0)
         keep = MathMax(keep, gain * SmartHoldPercent / 100.0);
      if(keep > 0.0 && SmartHoldFollowPrice > 0.0)
         keep = MathMax(keep, gain - SmartHoldFollowPrice);
     }
   else
     {
      if(SmartKeepPercent > 0.0 && gain >= SmartKeepFromPrice - 1e-9)
         keep = MathMax(keep, gain * SmartKeepPercent / 100.0);
      if(keep > 0.0 && SmartFollowPrice > 0.0)
         keep = MathMax(keep, gain - SmartFollowPrice);
      if(best >= room)
         keep = MathMax(keep, MathMax(best - room, SmartLockPrice));
     }

   double desired = stop_loss;
   if(balanced)                                    // replaces the early lock above
      keep = JJ_BalancedKeep(gain, JJ_LockAt(risk_distance, g_scalp_atr,
                                             JJ_TradeHold(id, side, open_price, risk_distance, opened)));
   if(keep > 0.0)
     {
      double lock = JJ_ScalpAlign(open_price + side * keep);
      if(!hold && side * (price - lock) <= 0.0 && side * (lock - stop_loss) > 0.0 && best >= room)
        {
         JJ_ScalpClose(ticket, "smart exit: gave back too much, cut");
         return;
        }
      if(side * (lock - stop_loss) >= JJ_SCALP_SECURE_STEP_PRICE - 1e-9 &&
         side * (price - lock) >= MathMax(min_distance, g_scalp_spec.tick_size))
         desired = lock;                           // only ever tighter
     }
   // a target from another exit mode would cut the winner: move it far away
   double target = take_profit;
   double rr = JJ_TargetRR(manual);
   if(!JJ_IsPhonePosition() &&                     // a target set on the phone stays
      MathAbs(take_profit - open_price) < risk_distance * (rr - 0.5))
      target = JJ_ScalpAlign(open_price + side * risk_distance * rr);
   if(desired == stop_loss && target == take_profit)
      return;
   if(!JJ_ScalpCanModify(type, tick, stop_loss, take_profit))
      return;
   int tracked = JJ_ScalpFindTracked(id);
   if(tracked < 0)
     {
      JJ_ScalpTrack(id, risk_distance);
      tracked = JJ_ScalpFindTracked(id);
     }
   if(tracked >= 0)
     {
      if(tick.time_msc - g_scalp_modify_msc[tracked] < JJ_SCALP_SECURE_THROTTLE_MS)
         return;
      g_scalp_modify_msc[tracked] = tick.time_msc;
     }
   // sent without waiting for the answer, so ten trades are protected in one go; the next
   // price sees the new stop, or sends it again after the throttle
   g_scalp_trade.SetAsyncMode(true);
   bool sent = g_scalp_trade.PositionModify(ticket, desired, target);
   g_scalp_trade.SetAsyncMode(false);
   if(!sent)
      Print("JJ smart exit failed #", ticket, " retcode=", g_scalp_trade.ResultRetcode(), " ",
            g_scalp_trade.ResultRetcodeDescription());
  }

// phone trades without a stop, right when the deal arrives and once a second: no price needed
void JJ_PhoneSweep()
  {
   if(!g_scalp_ready || !AdoptPhoneTrades || !JJ_ScalpAccountAllowed())
      return;
   double min_distance = JJ_ScalpBrokerMinDistance();
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || !JJ_IsPhonePosition() || PositionGetDouble(POSITION_SL) > 0.0)
         continue;
      JJ_PhoneAdopt(ticket, (ulong)PositionGetInteger(POSITION_IDENTIFIER),
                    (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY,
                    PositionGetDouble(POSITION_PRICE_OPEN), 0.0, PositionGetDouble(POSITION_TP),
                    PositionGetDouble(POSITION_VOLUME), min_distance);
     }
  }

void JJ_ScalpManagePositions(const MqlTick &tick)
  {
   if(tick.bid <= 0.0 || tick.ask < tick.bid)
      return;
   double min_distance = JJ_ScalpBrokerMinDistance();
   double spread = tick.ask - tick.bid;
   datetime now = TimeCurrent();
   bool news_flat = ScalpNewsFilter && JJ_NewsFlatNow(ScalpNewsFlatBeforeMin);

   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      ulong ticket = PositionGetTicket(index);
      if(ticket == 0 || !JJ_ScalpIsOwnPosition())
         continue;

      ENUM_POSITION_TYPE type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool is_buy = type == POSITION_TYPE_BUY;
      ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
      double stop_loss = PositionGetDouble(POSITION_SL);
      double take_profit = PositionGetDouble(POSITION_TP);
      double volume = PositionGetDouble(POSITION_VOLUME);
      datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
      double price = is_buy ? tick.bid : tick.ask;
      bool phone = JJ_IsPhonePosition();
      if(phone && JJ_PhoneAdopt(ticket, id, is_buy, open_price, stop_loss, take_profit, volume,
                                min_distance))
         continue;
      double risk_distance = JJ_ScalpRiskDistanceFor(id, type, open_price, stop_loss);
      bool manual = JJ_ScalpIsManualPosition();

      // instant profit: the broker-side target does it; close here when it is missing
      int plan_setup = JJ_ScalpSetupOfPosition();
      bool trend = JJ_PlanSetup(plan_setup);
      double instant = trend ? 0.0 : JJ_ScalpInstantDistance(manual, volume);
      double gain = is_buy ? price - open_price : open_price - price;
      bool broker_does_it = take_profit > 0.0 && MathAbs(take_profit - open_price) <=
                            instant + g_scalp_spec.tick_size * 1.5;
      if(instant > 0.0 && gain >= instant - 1e-9 && !broker_does_it)
        {
         JJ_ScalpClose(ticket, "instant profit");
         continue;
        }

      // 0) SL/TP not yet moved to the real fill price (slippage): do it now
      int pending = JJ_ScalpFindTracked(id);
      if(pending >= 0 && g_scalp_requested[pending] > 0.0 && stop_loss > 0.0)
        {
         JJ_ScalpReanchorToFill(id, is_buy, g_scalp_requested[pending], risk_distance);
         continue;   // values above are stale now; next tick sees the new SL/TP
        }

      // 1) never leave a position without a stop
      if(stop_loss <= 0.0)
        {
         if(risk_distance <= 0.0)
           {
            JJ_ScalpClose(ticket, "no stop and no risk reference");
            continue;
           }
         double emergency_sl = JJ_ScalpAlign(is_buy ? open_price - risk_distance
                                                    : open_price + risk_distance);
         bool valid = is_buy ? (price - emergency_sl >= min_distance)
                             : (emergency_sl - price >= min_distance);
         if(!valid || !g_scalp_trade.PositionModify(ticket, emergency_sl, take_profit))
            JJ_ScalpClose(ticket, "stop could not be attached");
         else
            JJ_LogEvent("Missing stop attached to #" + IntegerToString((long)ticket), JJ_CLR_AMBER);
         continue;
        }

      // 2) high-impact news about to print: be flat (spreads and slippage explode)
      if(news_flat)
        {
         JJ_ScalpClose(ticket, "high-impact news imminent");
         continue;
        }

      // 2t) TREND / SCALP plan: exactly as tested - stop, target, time limit, nothing else
      if(trend)
        {
         if(now - opened >= JJ_PlanSeconds(plan_setup))
            JJ_ScalpClose(ticket, plan_setup == JJ_SETUP_TREND ? "trend trade: 8 hours are over"
                                                               : "scalp trade: 15 minutes are over");
         continue;
        }

      // 2s) SMART EXIT: no fixed target, the stop decides between cut and wait
      if(JJ_SmartOn(manual))
        {
         JJ_SmartNoteLock(id, is_buy ? 1 : -1, open_price, stop_loss, volume);
         if(now - opened >= JJ_SMART_SECONDS)
            JJ_ScalpClose(ticket, "smart exit: 60 minutes are over");
         else
            JJ_SmartExit(ticket, id, type, open_price, stop_loss, take_profit, risk_distance,
                         opened, min_distance);
         continue;
        }

      // 2a) fast profit lock, in every other exit mode
      JJ_SmartNoteLock(id, is_buy ? 1 : -1, open_price, stop_loss, volume);   // only what the broker really has
      bool target_first = instant > 0.0 && instant <= SecureAtPrice && broker_does_it;
      if(!target_first &&
         JJ_ScalpSecure(ticket, id, type, open_price, stop_loss, take_profit, risk_distance,
                        min_distance))
         continue;   // the values above are stale now

      // 2b) keep the broker-side target right: the panel value in use, or the normal
      //     1R target again after AUTO PROFIT was switched off
      double near_target = JJ_ScalpTargetDistance(volume) + g_scalp_spec.tick_size * 1.5;
      double wanted = 0.0;
      if(phone)
         wanted = 0.0;                              // a target set on the phone stays
      else if(instant > 0.0)
         wanted = instant;
      else if(manual && risk_distance > near_target && take_profit > 0.0 &&
              MathAbs(take_profit - open_price) <= near_target)
         wanted = risk_distance * ScalpTakeProfitRiskReward;
      if(wanted > 0.0 && MathAbs(MathAbs(take_profit - open_price) - wanted) >
         g_scalp_spec.tick_size * 1.5)
        {
         double target = JJ_ScalpAlign(is_buy ? open_price + wanted : open_price - wanted);
         bool target_ok = is_buy ? target - price >= min_distance : price - target >= min_distance;
         if(target_ok && JJ_ScalpCanModify(type, tick, stop_loss, take_profit) &&
            !JJ_ScalpThrottled(id, risk_distance, tick) &&
            g_scalp_trade.PositionModify(ticket, stop_loss, target))
            JJ_LogEvent("#" + IntegerToString((long)ticket) + " profit target " +
                        JJ_ScalpPrice(target), JJ_CLR_MUTED);
         continue;
        }

      // 2c) ME and AUTO PROFIT: no time limit and no early exit of any kind;
      //     a losing trade is closed only by its stop or by CLOSE ALL
      if(manual && g_manual_exit != JJ_EXIT_BOT)
         continue;

      bool secured = is_buy ? stop_loss >= open_price : stop_loss <= open_price;
      bool flow_with = ScalpRideStrongFlow && g_scalp_flow.ready && g_scalp_flow.tradeable &&
                       (is_buy ? g_scalp_flow.score >= ScalpStrongFlowScore
                               : g_scalp_flow.score <= -ScalpStrongFlowScore);
      // the owner may trade against the bot's view: no flow-flip exit for manual trades
      bool flow_against = !manual && ScalpCloseOnFlowFlip && g_scalp_flow.ready &&
                          (is_buy ? g_scalp_flow.score <= -ScalpMinFlowScore
                                  : g_scalp_flow.score >= ScalpMinFlowScore);
      long age = (long)(now - opened);

      // 3) the market turned against the trade: take what is left
      if(flow_against)
        {
         JJ_ScalpClose(ticket, "market flow turned against");
         continue;
        }

      // 4) time stops: a scalp must work fast; riding has a hard limit
      int hold_limit = manual ? ManualMaxHoldSeconds : ScalpMaxHoldSeconds;
      int ride_limit = manual ? JJ_SCALP_HARD_MAX_HOLD_SECONDS : ScalpMaxRideSeconds;
      if(!secured && age >= hold_limit)
        {
         JJ_ScalpClose(ticket, "time stop");
         continue;
        }
      if(age >= ride_limit)
        {
         JJ_ScalpClose(ticket, "max ride time");
         continue;
        }

      if(risk_distance <= 0.0)
         continue;
      double profit_r = (is_buy ? price - open_price : open_price - price) / risk_distance;
      double best_r = JJ_ScalpBestR(id, profit_r);

      // 4a) no follow-through: never moved in favour and now deep against -> cut it
      //     at about half a loss instead of waiting for the full stop
      int cut_age = manual ? ManualEarlyCutSeconds : JJ_SCALP_EARLY_CUT_MIN_SECONDS;
      if(ScalpEarlyCutR > 0.0 && age >= cut_age &&
         best_r < ScalpEarlyCutMfeR && profit_r <= -ScalpEarlyCutR)
        {
         JJ_ScalpClose(ticket, "no follow-through " + DoubleToString(profit_r, 2) + "R - cut early");
         continue;
        }

      // 4b) quick scalp: bank a small profit instead of waiting for the full target
      //     (manual trades keep running behind the trailing stop instead)
      if(!manual && ScalpQuickProfitSeconds > 0 && age >= ScalpQuickProfitSeconds &&
         profit_r >= ScalpQuickProfitR)
        {
         JJ_ScalpClose(ticket, "quick profit +" + DoubleToString(profit_r, 2) + "R");
         continue;
        }

      // 5) partial take profit: bank part of the trade early
      if(ScalpPartialPercent > 0.0 && profit_r >= ScalpPartialAtR)
        {
         double initial = JJ_ScalpInitialVolume(id);
         bool not_done = initial > 0.0 && volume > initial - g_scalp_spec.lot_step * 0.5;
         double part = MathFloor(volume * ScalpPartialPercent / 100.0 /
                                 g_scalp_spec.lot_step) * g_scalp_spec.lot_step;
         part = NormalizeDouble(part, 8);
         if(not_done && part >= g_scalp_spec.minimum_lot &&
            volume - part >= g_scalp_spec.minimum_lot - 1e-9)
           {
            if(!JJ_ScalpThrottled(id, risk_distance, tick))
              {
               if(g_scalp_trade.PositionClosePartial(ticket, part, (ulong)ScalpSlippagePoints))
                  JJ_LogEvent("Partial profit #" + IntegerToString((long)ticket) + ": closed " +
                              DoubleToString(part, 2) + " lots at +" +
                              DoubleToString(profit_r, 2) + "R", JJ_CLR_GREEN);
               g_scalp_stats_dirty = true;
              }
            continue;
           }
        }

      // 6) stop loss: lock profit, then follow the last closed candle
      double desired = stop_loss;
      double lock_at = manual ? ManualLockAtR : ScalpBreakEvenAtR;
      double lock_first = manual ? ManualLockR : ScalpBreakEvenLockR;
      if(profit_r >= lock_at)
        {
         // profit lock ladder: +0.15R at 0.4R, +0.35R at 0.6R, +0.55R at 0.8R ...
         double steps = MathFloor((profit_r - lock_at) / ScalpLockStepR + 1e-9);
         double lock_r = lock_first + steps * ScalpLockStepR;
         double lock = JJ_ScalpAlign(
            is_buy ? open_price + risk_distance * lock_r
                   : open_price - risk_distance * lock_r
         );
         desired = is_buy ? MathMax(desired, lock) : MathMin(desired, lock);
        }
      if(profit_r >= (manual ? ManualCandleTrailAtR : ScalpCandleTrailStartR) &&
         g_scalp_last_low > 0.0)
        {
         // chart bars are bid prices; a sell stop is hit by the ask
         double buffer = MathMax(2.0 * g_scalp_spec.tick_size, g_scalp_atr * 0.10);
         double candle = JJ_ScalpAlign(
            is_buy ? g_scalp_last_low - buffer
                   : g_scalp_last_high + spread + buffer
         );
         desired = is_buy ? MathMax(desired, candle) : MathMin(desired, candle);
        }
      if(!flow_with && profit_r >= ScalpTrailStartR)
        {
         // flow is not strong: secure the profit with a tight trail
         double trail = JJ_ScalpAlign(
            is_buy ? price - risk_distance * ScalpTrailDistanceR
                   : price + risk_distance * ScalpTrailDistanceR
         );
         desired = is_buy ? MathMax(desired, trail) : MathMin(desired, trail);
        }

      // 7) take profit: strong flow with a secured trade -> let it run
      double new_tp = take_profit;
      if(flow_with && secured && take_profit > 0.0 && ScalpMaxTpExtensions > 0)
        {
         double tp_r = (is_buy ? take_profit - open_price : open_price - take_profit) /
                       risk_distance;
         int extensions = (int)MathRound((tp_r - ScalpTakeProfitRiskReward) / ScalpTpExtendR);
         double remaining_r = (is_buy ? take_profit - price : price - take_profit) /
                              risk_distance;
         if(extensions < ScalpMaxTpExtensions &&
            remaining_r <= JJ_SCALP_TP_EXTEND_TRIGGER_R)
            new_tp = JJ_ScalpAlign(
               is_buy ? take_profit + risk_distance * ScalpTpExtendR
                      : take_profit - risk_distance * ScalpTpExtendR
            );
        }

      // only meaningful steps, and only valid prices, go to the broker
      double min_step = MathMax(g_scalp_spec.tick_size, risk_distance * JJ_SCALP_MIN_SL_STEP_R);
      bool sl_moves = is_buy ? desired >= stop_loss + min_step
                             : desired <= stop_loss - min_step;
      if(sl_moves)
         sl_moves = is_buy ? (price - desired >= min_distance && desired < price)
                           : (desired - price >= min_distance && desired > price);
      bool tp_moves = MathAbs(new_tp - take_profit) >= g_scalp_spec.tick_size;
      if(tp_moves)
         tp_moves = is_buy ? new_tp - price >= min_distance
                           : price - new_tp >= min_distance;
      if(!sl_moves && !tp_moves)
         continue;
      if(!JJ_ScalpCanModify(type, tick, stop_loss, take_profit))
         continue;
      if(JJ_ScalpThrottled(id, risk_distance, tick))
         continue;

      double send_sl = sl_moves ? desired : stop_loss;
      double send_tp = tp_moves ? new_tp : take_profit;
      if(g_scalp_trade.PositionModify(ticket, send_sl, send_tp))
        {
         bool now_secured = is_buy ? send_sl >= open_price : send_sl <= open_price;
         if(!secured && now_secured)
            JJ_LogEvent("#" + IntegerToString((long)ticket) +
                        " secured - stop moved past entry", JJ_CLR_GREEN);
         if(tp_moves)
            JJ_LogEvent("#" + IntegerToString((long)ticket) + " strong flow - riding, TP " +
                        JJ_ScalpPrice(send_tp), JJ_CLR_BLUE);
        }
      else if(g_scalp_trade.ResultRetcode() != TRADE_RETCODE_POSITION_CLOSED)
         Print(
            "JJ scalp modify failed #", ticket, " retcode=",
            g_scalp_trade.ResultRetcode(), " ", g_scalp_trade.ResultRetcodeDescription()
         );
     }
  }

//+------------------------------------------------------------------+
//| Panel                                                              |
//+------------------------------------------------------------------+
color JJ_ScalpSideColor(const int side)
  {
   return(side > 0 ? JJ_CLR_GREEN : (side < 0 ? JJ_CLR_RED : JJ_CLR_MUTED));
  }

color JJ_ScalpFlowColor()
  {
   if(!g_scalp_flow.ready)
      return(JJ_CLR_MUTED);
   if(g_scalp_flow.state == JJ_FLOW_SPIKE)
      return(JJ_CLR_AMBER);
   if(!g_scalp_flow.tradeable)
      return(JJ_CLR_MUTED);
   if(g_scalp_flow.score >= ScalpMinFlowScore)
      return(JJ_CLR_GREEN);
   if(g_scalp_flow.score <= -ScalpMinFlowScore)
      return(JJ_CLR_RED);
   return(JJ_CLR_MUTED);
  }

void JJ_ScalpPerfColumn(JJPanelData &data, const int column, const JJStatBucket &b)
  {
   double win = JJ_StatsWinRate(b);
   double pf = JJ_StatsProfitFactor(b);
   data.perf[column] = IntegerToString(b.trades) + "  " + IntegerToString(b.wins) + "W/" +
                       IntegerToString(b.losses) + "L";
   data.perf_clr[column] = JJ_CLR_TEXT;
   data.perf[3 + column] = b.trades > 0 ? DoubleToString(win, 1) + " %" : "-";
   data.perf_clr[3 + column] = b.trades == 0 ? JJ_CLR_MUTED :
                               (pf >= 1.0 ? JJ_CLR_GREEN : JJ_CLR_AMBER);   // a high win rate that loses money is not green
   data.perf[6 + column] = b.trades > 0 ? (pf >= 99.0 ? "no losses" : DoubleToString(pf, 2)) : "-";
   data.perf_clr[6 + column] = b.trades == 0 ? JJ_CLR_MUTED :
                               (pf >= 1.2 ? JJ_CLR_GREEN : (pf >= 1.0 ? JJ_CLR_AMBER : JJ_CLR_RED));
   data.perf[9 + column] = JJ_ScalpMoney(b.net);
   data.perf_clr[9 + column] = b.net > 0.0 ? JJ_CLR_GREEN : (b.net < 0.0 ? JJ_CLR_RED : JJ_CLR_TEXT);
  }

// win rate card: green only at or above the rate that the last 30 days needed to break even
void JJ_ScalpPanelWinRate(JJPanelData &data)
  {
   double needed = JJ_StatsNeededWin(g_stats.month);
   JJStatBucket today = g_stats.today;
   double win = JJ_StatsWinRate(today);
   data.win_need = needed;
   data.win_part = today.trades > 0 ? win : -1.0;
   data.win_today = today.trades > 0 ? DoubleToString(win, win < 99.95 ? 1 : 0) + "%" : "-";
   data.win_clr = today.trades == 0 ? JJ_CLR_MUTED :
                  (needed < 0.0 ? JJ_CLR_TEXT : (win >= needed ? JJ_CLR_GREEN : JJ_CLR_AMBER));
   data.win_count = today.trades > 0 ? IntegerToString(today.wins) + " won   " + IntegerToString(today.losses) + " lost" :
                    "no closed trades yet";
   for(int i = 0; i < 2; i++)
     {
      JJStatBucket b = g_stats.week;
      if(i == 1)
         b = g_stats.month;
      double rate = JJ_StatsWinRate(b);
      data.win_cell[i] = b.trades > 0 ? DoubleToString(rate, rate < 99.95 ? 1 : 0) + "%" : "-";
      data.win_cell_clr[i] = b.trades == 0 ? JJ_CLR_MUTED :
                             (needed < 0.0 ? JJ_CLR_TEXT : (rate >= needed ? JJ_CLR_GREEN : JJ_CLR_AMBER));
     }
   data.win_cell[2] = needed < 0.0 ? "-" : DoubleToString(needed, 1) + "%";
   data.win_cell_clr[2] = JJ_CLR_TEXT;
  }

// account money lost if every open stop of this EA is hit (locked profits do not count)
double JJ_ScalpOpenStopLoss()
  {
   double loss = 0.0;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      if(PositionGetTicket(index) == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      double stop = PositionGetDouble(POSITION_SL);
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      bool is_buy = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double distance = is_buy ? entry - stop : stop - entry;
      if(stop > 0.0 && distance > 0.0)
         loss += distance * PositionGetDouble(POSITION_VOLUME) * g_scalp_spec.tick_value /
                 g_scalp_spec.tick_size;
     }
   return(loss);
  }

// while a trade is open the advisor talks about that trade (advice only)
void JJ_ScalpTradeAdvice(JJPanelData &data)
  {
   int count = 0;
   double total = 0.0;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
      if(PositionGetTicket(index) != 0 && JJ_ScalpIsOwnPosition())
        {
         count++;
         total += PositionGetDouble(POSITION_PROFIT);
        }
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      if(PositionGetTicket(index) == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      bool is_buy = type == POSITION_TYPE_BUY;
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double stop = PositionGetDouble(POSITION_SL);
      double risk = JJ_ScalpRiskDistanceFor((ulong)PositionGetInteger(POSITION_IDENTIFIER), type,
                                            entry, stop);
      double price = SymbolInfoDouble(_Symbol, is_buy ? SYMBOL_BID : SYMBOL_ASK);
      double r = risk > 0.0 ? (is_buy ? price - entry : entry - price) / risk : 0.0;
      int side = is_buy ? 1 : -1;
      int plan_setup = JJ_ScalpSetupOfPosition();
      bool trend = JJ_PlanSetup(plan_setup);
      bool weak = !trend && r <= -0.5 && g_scalp_flow.ready && g_scalp_smc.ready &&
                  side * g_scalp_flow.score <= -ScalpMinFlowScore && g_scalp_smc.structure == -side;
      data.adv_action = weak ? 0 : side;
      data.adv_head = (weak ? "WEAK: YOUR " : "HOLD ") + (string)(is_buy ? "BUY" : "SELL");
      data.adv_strength = (r >= 0.0 ? "+" : "") + DoubleToString(r, 2) + "R  " +
                          JJ_ScalpMoney(PositionGetDouble(POSITION_PROFIT));
      if(count > 1)
        {
         data.adv_head += " x" + IntegerToString(count);
         data.adv_strength = "all " + JJ_ScalpMoney(total);
        }
      double target = PositionGetDouble(POSITION_TP);
      data.adv_plan = (string)(count > 1 ? "Last one closes at " : "Closes at ") +
                      JJ_ScalpMoney(MathAbs(target - entry) * PositionGetDouble(POSITION_VOLUME) *
                                    g_scalp_spec.tick_value / g_scalp_spec.tick_size) +
                      " (" + JJ_ScalpPrice(target) + ")   Stop " + JJ_ScalpPrice(stop);
      data.adv_reason = weak ? "Flow and M5 structure are both against it - your choice"
                             : (r < 0.0 ? "Losing now, the stop limits it" :
                                (side * (stop - entry) > 0.0 ?
                                 "Profit locked +" + DoubleToString(side * (stop - entry), 2) : "In profit"));
      if(trend)
         data.adv_reason = plan_setup == JJ_SETUP_TREND ? "Trend trade: stop, 2R target or 8 hours"
                                                        : "Scalp trade: stop, target or 15 minutes";
      else if(JJ_SmartOn(JJ_ScalpIsManualPosition()))
        {
         bool wait = JJ_SmartHold(side);
         bool locked = side * (stop - entry) > 0.0;
         data.adv_head = (string)(locked ? (wait ? "WAIT FOR MORE  " : "CUT SOON  ") : "HOLD ") +
                         (string)(is_buy ? "BUY" : "SELL") +
                         (count > 1 ? " x" + IntegerToString(count) : "");
         data.adv_plan = "No target, stop " + JJ_ScalpPrice(stop) +
                         (locked ? "  locked +" + DoubleToString(side * (stop - entry), 2) : "  not locked yet");
         data.adv_reason = wait ? (string)(SmartHoldAlways ? "Fixed: stop keeps " : "Can hold: trend and candle agree, stop keeps ") + DoubleToString(SmartHoldPercent, 0) + "%"
                                : "Cannot hold: tight stop, keeps " + DoubleToString(SmartKeepPercent, 0) + "% of the profit";
         if(JJ_BalancedOn(JJ_ScalpIsManualPosition()))
           {
            data.adv_head = (string)(locked ? "LOCKED " : "HOLD ") + (string)(is_buy ? "BUY" : "SELL") +
                            (count > 1 ? " x" + IntegerToString(count) : "");
            data.adv_plan = "Target " + JJ_ScalpPrice(target) + "  stop " + JJ_ScalpPrice(stop) +
                            (locked ? "  locked +" + DoubleToString(side * (stop - entry), 2) : "  not locked yet");
            data.adv_reason = locked ? "Stop keeps half of the profit" : "Balanced: the stop locks half at 70% of the way";
           }
        }
      else if(!weak && JJ_ScalpIsManualPosition() && g_manual_exit == JJ_EXIT_ME)
         data.adv_reason += " - you close with CLOSE ALL";
      return;
     }
  }

// money of the selected position if it closed at this price (swap not included)
double JJ_ScalpMoneyAt(const double price, const double entry, const int side, const double lots)
  {
   return(side * (price - entry) * lots * g_scalp_spec.tick_value / g_scalp_spec.tick_size);
  }

string JJ_ScalpDuration(const int seconds)
  {
   int minutes = (seconds + 59) / 60;
   if(minutes >= 1440)
      return(IntegerToString(minutes / 1440) + "d " + IntegerToString(minutes % 1440 / 60) + "h");
   return(minutes >= 60 ? IntegerToString(minutes / 60) + "h " + IntegerToString(minutes % 60) + "m"
                        : IntegerToString(minutes) + " min");
  }

// the same clock as the computer
int JJ_LocalShift()
  {
   return(JJ_ScalpIsTester() ? 0 :
          (int)(MathRound((double)(TimeLocal() - TimeTradeServer()) / 1800.0) * 1800.0));
  }

void JJ_MarketRefresh()
  {
   datetime bar = iTime(_Symbol, PERIOD_M1, 0);
   if(bar == 0 || bar == g_market_bar)
      return;
   int top = iHighest(_Symbol, PERIOD_M1, MODE_HIGH, JJ_FAST_MARKET_BARS, 1);
   int floor_bar = iLowest(_Symbol, PERIOD_M1, MODE_LOW, JJ_FAST_MARKET_BARS, 1);
   if(top < 0 || floor_bar < 0)
      return;                                  // keeps the last known hour
   g_market_high = iHigh(_Symbol, PERIOD_M1, top);
   g_market_low = iLow(_Symbol, PERIOD_M1, floor_bar);
   g_market_bar = bar;
  }

// closed M1 candles for the Telegram helper: it checks which stops were hit before the move came
void JJ_BarsExport()
  {
   datetime last = iTime(_Symbol, PERIOD_M1, 1);
   if(!TelegramEvents || JJ_ScalpIsTester() || last == 0 || last == g_bars_written)
      return;
   bool fresh = g_bars_written == 0;               // start: write the last days again, no gaps, no doubles
   int count = fresh ? JJ_TG_BARS_START : (int)MathMin(JJ_TG_BARS_START, (last - g_bars_written) / 60);
   MqlRates rates[];
   int got = CopyRates(_Symbol, PERIOD_M1, 1, count, rates);
   if(got <= 0)
      return;                                      // asked again on the next price
   long shift = (long)MathRound((double)(TimeTradeServer() - TimeGMT()) / 1800.0) * 1800;
   string text = "";
   for(int i = 0; i < got; i++)
      if(rates[i].time > g_bars_written)
         text += (text == "" ? "" : "\n") + IntegerToString((long)rates[i].time - shift) + "," +
                 DoubleToString(rates[i].open, _Digits) + "," + DoubleToString(rates[i].high, _Digits) + "," +
                 DoubleToString(rates[i].low, _Digits) + "," + DoubleToString(rates[i].close, _Digits);
   if(text != "" && JJ_TgWrite(JJ_TG_BARS, text, !fresh))
      g_bars_written = last;
  }

// once per closed M1 candle: GOOD, CAREFUL or BAD. Information only, no rule trades on it.
void JJ_SituationRefresh(const MqlTick &tick)
  {
   datetime bar = iTime(_Symbol, PERIOD_M1, 0);
   if(bar == 0 || bar == g_sit_bar)
      return;
   double atr_hour = 0.0;
   double atr_day = 0.0;
   double closed = iClose(_Symbol, PERIOD_M1, 1);
   if(!g_mtf.ready || g_mtf.atr_h1 <= 0.0 || g_market_high <= 0.0 || g_market_low <= 0.0 || closed <= 0.0 ||
      !JJ_FlowValue(g_flow_atr_hour, 1, atr_hour) || !JJ_FlowValue(g_flow_atr_day, 1, atr_day) || atr_day <= 0.0)
     {
      g_sit_why = JJ_SIT_LOADING;
      g_plan_atr = JJ_BAL_STOP_ATR;
      g_travel = 0.0;
      return;                                  // asked again on the next price
     }
   g_sit_bar = bar;
   MqlDateTime clock;
   TimeToStruct(tick.time, clock);
   g_travel = JJ_Travel60(g_scalp_atr, atr_hour, atr_day, clock.hour);
   g_plan_atr = FollowMarketPlan ? JJ_ScaledStopAtr(g_scalp_atr, g_travel) : JJ_BAL_STOP_ATR;
   string news = "";
   long spread_points = (long)MathRound((tick.ask - tick.bid) / g_scalp_spec.point);
   g_sit_why = JJ_SituationWhy(clock.day_of_week, clock.hour, atr_hour / atr_day,
                               (g_market_high - closed) / g_mtf.atr_h1, (closed - g_market_low) / g_mtf.atr_h1,
                               ScalpMaxSpreadPoints <= 0 || spread_points <= ScalpMaxSpreadPoints,
                               JJ_NewsBlocked(JJ_SIT_NEWS_BEFORE, JJ_SIT_NEWS_AFTER, news));
   int level = JJ_SituationLevel(g_sit_why);
   g_sit_run = (level > 0) != g_sit_good ? g_sit_run + 1 : 0;
   if(g_sit_run < JJ_SIT_STEADY_BARS)
      return;
   g_sit_run = 0;
   g_sit_good = level > 0;
   if(!JJ_ScalpIsTester())
      GlobalVariableSet(JJ_ScalpManualKey("SITGOOD"), g_sit_good ? 1.0 : 0.0);
   JJ_LogEvent("MARKET " + JJ_SituationName(level) + ": " + JJ_SituationText(g_sit_why),
               level > 0 ? JJ_CLR_GREEN : JJ_CLR_AMBER);
   if(TelegramEvents)
      JJ_TgEvent("market", JJ_SituationFields() + JJ_TgNumber("price", tick.bid, _Digits) +
                 JJ_TgText("trend", g_mtf.text) + JJ_TgText("news", JJ_NewsNextText()) +
                 JJ_TgText("plan", g_fast.plan));
  }

string JJ_SituationFields()
  {
   double stop = g_scalp_atr * g_plan_atr;
   double per_lot = stop * g_scalp_spec.tick_value / g_scalp_spec.tick_size;
   double lots = per_lot > 0.0 && g_scalp_spec.lot_step > 0.0 ?
                 MathFloor(AccountInfoDouble(ACCOUNT_EQUITY) * JJ_SAFE_RISK_PERCENT / 100.0 / per_lot /
                           g_scalp_spec.lot_step + 1e-6) * g_scalp_spec.lot_step : 0.0;
   return(JJ_TgNumber("level", JJ_SituationLevel(g_sit_why), 0) + JJ_TgText("why", JJ_SituationText(g_sit_why)) +
          (BalancedPlan ? JJ_TgNumber("bal_lot", lots < g_scalp_spec.minimum_lot - 1e-9 ? 0.0 : lots, 2) +
                          JJ_TgNumber("bal_stop", stop, 2) : "") +
          JJ_TgNumber("chance", JJ_SituationChance(g_sit_why), 0) +
          JJ_TgText("state", JJ_MarketText(JJ_MarketNow(SymbolInfoDouble(_Symbol, SYMBOL_BID)))));
  }

// written with every opened trade, so the helper can learn which situations cost money
string JJ_JournalFields()
  {
   return(JJ_TgNumber("level", JJ_SituationLevel(g_sit_why), 0) + JJ_TgText("why", JJ_SituationText(g_sit_why)) +
          JJ_TgNumber("stretch", JJ_LiveStretch(SymbolInfoDouble(_Symbol, SYMBOL_BID), g_scalp_flow.ema_m1, g_scalp_atr), 1) +
          JJ_TgNumber("tf", g_mtf.ready ? g_mtf.trend[0] + g_mtf.trend[1] + g_mtf.trend[2] : 0, 0) +
          JJ_TgNumber("equity", AccountInfoDouble(ACCOUNT_EQUITY), 2));
  }

// true ranges of the last 13 closed candles and the last close; false = not known
bool JJ_Sum13()
  {
   datetime bar = iTime(_Symbol, PERIOD_M1, 0);
   if(bar == 0)
      return(false);
   if(bar == g_sum13_bar)
      return(true);
   MqlRates rates[];
   if(CopyRates(_Symbol, PERIOD_M1, 1, 14, rates) != 14)
      return(false);
   double sum = 0.0;
   for(int i = 1; i < 14; i++)
      sum += MathMax(rates[i].high, rates[i - 1].close) - MathMin(rates[i].low, rates[i - 1].close);
   g_sum13 = sum;
   g_sum13_prev = rates[13].close;
   g_sum13_bar = bar;
   return(true);
  }

// ATR14 as it would be if the running candle closed now
double JJ_LiveAtr()
  {
   double high = iHigh(_Symbol, PERIOD_M1, 0);
   double low = iLow(_Symbol, PERIOD_M1, 0);
   if(!JJ_Sum13() || high <= 0.0 || low <= 0.0)
      return(g_scalp_atr);
   return((g_sum13 + MathMax(high, g_sum13_prev) - MathMin(low, g_sum13_prev)) / 14.0);
  }

// the close of the running candle that gives the signal on this side
double JJ_SignalPrice(const int side)
  {
   double high = iHigh(_Symbol, PERIOD_M1, 0);
   double low = iLow(_Symbol, PERIOD_M1, 0);
   if(g_scalp_flow.ema_m1 <= 0.0 || !JJ_Sum13() || high <= 0.0 || low <= 0.0)
      return(JJ_FadeTrigger(g_scalp_flow.ema_m1, g_scalp_atr, side));
   return(JJ_CloseTrigger(g_scalp_flow.ema_m1, g_sum13, high, low, g_sum13_prev, side));
  }

// price = last closed candle for the signal (as tested), live price for the display
int JJ_MarketNow(const double price)
  {
   if(!g_mtf.ready)
      return(JJ_MARKET_NONE);
   return(JJ_MarketState(g_market_high, g_market_low, price, g_mtf.atr_h1,
                         g_mtf.trend[0] + g_mtf.trend[1] + g_mtf.trend[2]));
  }

// "" = this side may be signalled
string JJ_MarketBlocks(const int side, const double price)
  {
   if(side < 0 && !ScalpSellSignals)
      return("SELL signals are off, no edge in the tests");
   if(!ScalpSkipFastMarket)
      return("");
   int state = JJ_MarketNow(price);
   if(state == JJ_MARKET_NONE)
      return("market data still loading");
   if(!JJ_AgainstMarket(side, state))
      return("");
   return("market is " + JJ_MarketText(state) + ", no " + (string)(side > 0 ? "BUY" : "SELL") +
          " signal against it");
  }

// a confirmed signal keeps its side, otherwise the price decides which side is nearer
double JJ_NowStretch()
  {
   double live = g_fast.action != 0 ? 0.0 :
                 JJ_LiveStretch(SymbolInfoDouble(_Symbol, SYMBOL_BID), g_scalp_flow.ema_m1, JJ_LiveAtr());
   return(live != 0.0 ? live : g_fast.stretch);
  }

// the part of the SCALP box that moves with every price; never a signal, never an order
void JJ_LiveTexts(JJPanelLive &v)
  {
   v.pct = 0;
   v.setup = "LIVE -";
   v.market = "";
   v.market_clr = JJ_CLR_MUTED;
   v.bar_clr = JJ_CLR_BLUE;
   v.head = "";
   v.strength = "";
   v.why = "";
   if(TerminalInfoInteger(TERMINAL_CONNECTED) == 0 || g_scalp_atr <= 0.0)
      return;
   double live = JJ_LiveStretch(SymbolInfoDouble(_Symbol, SYMBOL_BID), g_scalp_flow.ema_m1, JJ_LiveAtr());
   double distance = MathAbs(live);
   v.pct = (int)MathFloor(MathMin(100.0, distance / JJ_FADE_STRETCH_ATR * 100.0));
   bool unused = live > 0.0 && !ScalpSellSignals;      // far on the side that is never signalled
   v.setup = unused ? "SELL " + IntegerToString(v.pct) + "% off" :
                      "LIVE " + (string)(live > 0.0 ? "SELL " : "BUY ") + IntegerToString(v.pct) + "%";
   v.bar_clr = unused ? JJ_CLR_GREY : (v.pct >= 80 ? JJ_CLR_AMBER : JJ_CLR_BLUE);
   if(g_fast.action != 0)
      v.bar_clr = g_fast.action > 0 ? JJ_CLR_GREEN : JJ_CLR_RED;

   datetime server = TimeTradeServer();
   double ratio = JJ_FlowSpeed();
   int speed = JJ_SpeedClass(ratio);
   if(speed > -2)
     {
      v.market = (string)(speed < 0 ? "MARKET SLOW" : (speed > 0 ? "MARKET FAST" : "MARKET NORMAL")) +
                 " x" + DoubleToString(ratio, 1) + "   ";
      v.market_clr = speed < 0 ? JJ_CLR_BLUE : (speed > 0 ? JJ_CLR_AMBER : JJ_CLR_GREEN);
     }
   int second = 60 - (int)(server % 60);
   string left = IntegerToString(second / 60) + ":" + (second % 60 < 10 ? "0" : "") + IntegerToString(second % 60);
   v.market += "next check " + left;

   // an open trade, a signal, a block or closed hours keep their own text
   MqlDateTime clock;
   TimeToStruct(server, clock);
   if(g_fast.action != 0 || g_advice.action != 0 || (g_fast.score >= 100 && !unused) || JJ_ScalpOpenCount() > 0 ||
      JJ_SecondsToSession(clock.day_of_week, clock.hour * 3600 + clock.min * 60 + clock.sec) > 0)
      return;
   string side = live > 0.0 ? "SELL" : "BUY";
   string blocked = JJ_MarketBlocks(live > 0.0 ? -1 : 1, SymbolInfoDouble(_Symbol, SYMBOL_BID));
   if(blocked != "")
     {
      v.head = "WAIT   no " + side + " now";
      v.strength = live > 0.0 && !ScalpSellSignals ? "wait for a BUY" : "too risky now";
      v.why = "Reason: " + blocked;
      return;
     }
   v.head = v.pct >= 100 ? "WAIT   confirming " + side : (v.pct >= 50 ? "WAIT   next: " + side : "WAIT");
   if(v.pct >= 100)
      v.strength = "decides in " + left;
   v.why = "Now " + DoubleToString(distance, 2) + " ATR " + (live > 0.0 ? "above" : "below") +
           " average, needs " + DoubleToString(JJ_FADE_STRETCH_ATR, 1) + ", last candle " +
           DoubleToString(MathAbs(g_fast.stretch), 1);
  }

void JJ_ScalpLive()
  {
   uint now_ms = GetTickCount();
   if(!g_scalp_panel_on || now_ms - g_scalp_live_ms < JJ_LIVE_THROTTLE_MS)
      return;
   g_scalp_live_ms = now_ms;
   JJPanelLive live;
   JJ_LiveTexts(live);
   JJ_PanelLive(live);
   ChartRedraw();
  }

// when the next SCALP entry can happen, on the owner's clock, or what stops it
string JJ_NextEntryText()
  {
   datetime server = TimeTradeServer();
   int shift = JJ_LocalShift();
   if(g_scalp_daily_loss_lock)
      return("Next entry: " + TimeToString(server - server % 86400 + 86400 + shift, TIME_MINUTES) +
             ", the daily loss limit is reached");
   datetime candle = server - server % 60 + 60;
   if(g_fast.action != 0)
      return("Enter now, before " + TimeToString(candle + shift, TIME_MINUTES | TIME_SECONDS) +
             ".  Out by " + TimeToString(server + JJ_FADE_SECONDS + shift, TIME_MINUTES));
   string watch = JJ_WatchText();
   if(watch != "")
      return(watch);
   MqlDateTime clock;
   TimeToStruct(server, clock);
   int second_of_day = clock.hour * 3600 + clock.min * 60 + clock.sec;
   int opens = JJ_SecondsToSession(clock.day_of_week, second_of_day);
   if(opens > 0)
      return("Next entry: " + TimeToString(server + opens + shift, opens > 43200 ? TIME_DATE | TIME_MINUTES : TIME_MINUTES) +
             " at the earliest, signal hours closed");
   if(g_scalp_atr <= 0.0)
      return("Next entry: still loading");
   int pause = JJ_SafeScalp() ? JJ_SafePauseMinutes(JJ_NowStretch() < 0.0) : 0;
   if(pause > 0)
      return("Next " + (string)(JJ_NowStretch() < 0.0 ? "BUY" : "SELL") + ": " +
             TimeToString(server + pause * 60 + shift, TIME_MINUTES) + " at the earliest, pause after a loss");
   int near = JJ_NowStretch() > 0.0 ? -1 : 1;
   if(JJ_MarketBlocks(near, SymbolInfoDouble(_Symbol, SYMBOL_BID)) != "")
      return(near < 0 && !ScalpSellSignals ? "Next entry: a BUY, usually after " + IntegerToString(JJ_SignalWait() / 60) + "-" +
             IntegerToString(JJ_SignalWait() / 60 + 1) + " hours" :
             "Next " + (string)(near > 0 ? "BUY" : "SELL") + ": not before the market calms down");
   string text = "Next entry: " + TimeToString(candle + shift, TIME_MINUTES | TIME_SECONDS) + " at the earliest";
   int wait = JJ_SignalWait() * 60;
   if(second_of_day + wait < JJ_FADE_HOUR_TO * 3600)
      text += ", usually about " + TimeToString(server + wait + shift, TIME_MINUTES);
   return(text);
  }

// lot that loses this share of the account at the plan's stop, rounded down; 0 = not known or too small
double JJ_PlanLot(const int setup, const double percent)
  {
   double per_lot = JJ_PlanStop(setup) * g_scalp_spec.tick_value / g_scalp_spec.tick_size;
   double step = g_scalp_spec.lot_step;
   if(per_lot <= 0.0 || step <= 0.0)
      return(0.0);
   double lots = MathFloor(AccountInfoDouble(ACCOUNT_EQUITY) * percent / 100.0 / per_lot / step + 1e-6) * step;
   return(lots < g_scalp_spec.minimum_lot - 1e-9 ? 0.0 : lots);
  }

int JJ_SignalChance()
  {
   return(ScalpSellSignals ? JJ_FastChance15(g_fast.stretch) : JJ_BuyChance15(g_fast.stretch));
  }

int JJ_SignalWait()
  {
   return(ScalpSellSignals ? JJ_FastWaitMinutes(g_fast.stretch) : JJ_BuyWaitMinutes(g_fast.stretch));
  }

// FOLLOW: the signal exactly as tested (stop, target, time) with a 1% lot, through the normal button
// path. The owner's own lot and exit mode are back right after the order.
void JJ_ScalpFollow()
  {
   int setup = g_fast.action != 0 ? JJ_SETUP_SCALP : (g_advice.action != 0 ? JJ_SETUP_TREND : -1);
   double lots = setup >= 0 ? JJ_PlanLot(setup, 1.0) : 0.0;
   if(setup < 0 || lots <= 0.0)
     {
      g_scalp_manual_note = setup < 0 ? "FOLLOW: no signal now" : "FOLLOW: even the smallest lot risks more than 1% now";
      g_scalp_manual_note_ms = GetTickCount();
      return;
     }
   bool buy = setup == JJ_SETUP_SCALP ? g_fast.action > 0 : g_advice.action > 0;
   double own_lot = g_manual_lot;
   int own_exit = g_manual_exit;
   g_manual_lot = lots;
   g_manual_exit = setup == JJ_SETUP_SCALP ? JJ_EXIT_SCALP : JJ_EXIT_TREND;
   JJ_ScalpManualTrade(buy);
   g_manual_lot = own_lot;
   g_manual_exit = own_exit;
  }

// one line to write down: side, price, stop, target and the lot that keeps the tested stop at 1%
string JJ_SignalNote()
  {
   if(g_scalp_atr <= 0.0 || g_scalp_flow.ema_m1 <= 0.0)
      return("");
   int side = JJ_NowStretch() > 0.0 ? -1 : 1;
   if(g_fast.action == 0 && JJ_MarketBlocks(side, SymbolInfoDouble(_Symbol, SYMBOL_BID)) != "")
      return(side < 0 && !ScalpSellSignals ? "No SELL plan, only BUY signals are used" :
             "No " + (string)(side > 0 ? "BUY" : "SELL") + " plan while the market is " +
             JJ_MarketText(JJ_MarketNow(SymbolInfoDouble(_Symbol, SYMBOL_BID))));
   double risk = JJ_PlanStop(JJ_SETUP_SCALP);
   double entry = g_fast.action != 0 ? g_fast.entry :
                  JJ_SignalPrice(side);
   double lots = JJ_PlanLot(JJ_SETUP_SCALP, 1.0);
   return((string)(side > 0 ? "BUY " : "SELL ") + JJ_ScalpPrice(entry) + "  SL " + JJ_ScalpPrice(entry - side * risk) +
          "  TP " + JJ_ScalpPrice(entry + side * risk) +
          (lots > 0.0 ? "  lot " + DoubleToString(lots, 2) : "  lot too small for 1%"));
  }

// six checks for the next SCALP entry: green = ready
void JJ_ScalpPanelSteps(JJPanelData &data, const bool offline)
  {
   for(int i = 0; i < JJ_PANEL_STEPS; i++)
      data.step[i] = false;
   MqlTick tick;
   if(offline || !SymbolInfoTick(_Symbol, tick) || g_scalp_atr <= 0.0)
     {
      data.steps_text = "waiting for prices";
      data.sit_head = "MARKET -";
      data.sit_clr = JJ_CLR_MUTED;
      return;
     }
   MqlDateTime clock;
   datetime server = TimeTradeServer();
   TimeToStruct(server, clock);
   data.step[0] = JJ_SecondsToSession(clock.day_of_week, clock.hour * 3600 + clock.min * 60 + clock.sec) == 0;
   long spread_points = (long)MathRound((tick.ask - tick.bid) / g_scalp_spec.point);
   data.step[1] = ScalpMaxSpreadPoints <= 0 || spread_points <= ScalpMaxSpreadPoints;
   data.step[2] = ScalpSpikeRangeAtr <= 0.0 ||
                  JJ_ScalpRecentRange(tick.time_msc) <= g_scalp_atr * ScalpSpikeRangeAtr;
   string why = "";
   data.step[3] = !JJ_NewsBlocked(ScalpNewsBlockBeforeMin, ScalpNewsBlockAfterMin, why);
   data.step[4] = g_fast.score >= 100 && (ScalpSellSignals || g_fast.stretch < 0.0);
   // SCALP exit mode refuses every click without a signal: that is step 5, not a block
   data.step[5] = JJ_ScalpManualAllowed(JJ_NowStretch() < 0.0, tick, why) || StringFind(why, "SCALP mode") == 0;
   int level = JJ_SituationLevel(g_sit_why);
   data.sit_head = g_sit_why == JJ_SIT_LOADING ? "MARKET -" : "MARKET " + JJ_SituationName(level);
   data.sit_clr = g_sit_why == JJ_SIT_LOADING ? JJ_CLR_MUTED :
                  (level > 0 ? JJ_CLR_GREEN : (level == 0 ? JJ_CLR_AMBER : JJ_CLR_RED));
   int chance = JJ_SituationChance(g_sit_why);
   data.steps_text = JJ_SituationText(g_sit_why) +
                     (chance > 0 ? "   signal in 1 h: " + IntegerToString(chance) + "%" : "");
   int opens = JJ_SecondsToSession(clock.day_of_week, clock.hour * 3600 + clock.min * 60 + clock.sec);
   if(g_sit_why == JJ_SIT_HOURS && opens > 0)
      data.steps_text += ", from " + TimeToString(server + opens + JJ_LocalShift(), TIME_MINUTES);
  }

// today's SCALP signals and what the tested plan made of them, at 0.10 lot
void JJ_ScalpPanelJournal(JJPanelData &data)
  {
   double value = 0.10 * g_scalp_spec.tick_value / g_scalp_spec.tick_size;
   string state[4] = {"running", "won", "lost", "not given"};
   int shift = JJ_LocalShift();
   for(int i = 0; i < JJ_PANEL_SIG; i++)
     {
      data.sig[i] = "";
      data.sig_clr[i] = JJ_CLR_TEXT;
     }
   for(int r = 0; r < MathMin(g_signal_log.total, JJ_PANEL_SIG_ROWS); r++)
     {
      JJSignalRow s = g_signal_log.row[r];
      int at = r * JJ_PANEL_SIG_CELLS;
      data.sig[at] = TimeToString(s.time + shift, TIME_MINUTES);
      data.sig_clr[at] = JJ_CLR_DIM;
      data.sig[at + 1] = s.side > 0 ? "BUY" : "SELL";
      data.sig_clr[at + 1] = JJ_ScalpSideColor(s.side);
      data.sig[at + 2] = JJ_ScalpPrice(s.entry);
      data.sig[at + 3] = state[s.state];
      data.sig_clr[at + 3] = JJ_CLR_MUTED;
      data.sig[at + 4] = JJ_ScalpMoney(s.profit * value);
      data.sig_clr[at + 4] = s.state == 3 ? JJ_CLR_DIM : (s.profit >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED);
     }
   data.sig_total = g_signal_log.total == 0 ? "No signal yet today" :
                    IntegerToString(g_signal_log.total) + " today: " + IntegerToString(g_signal_log.won) + " won, " +
                    IntegerToString(g_signal_log.lost) + " lost" +
                    (g_signal_log.skipped > 0 ? ", " + IntegerToString(g_signal_log.skipped) + " not given" : "");
   data.sig_net = g_signal_log.won + g_signal_log.lost > 0 ? JJ_ScalpMoney(g_signal_log.profit * value) : "";
   data.sig_net_clr = g_signal_log.profit >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED;
  }

// SCALP box: how far the setup is, how fast the market is, how long the wait usually is.
// Display only: the signal itself is decided in JJ_FastCompute.
void JJ_ScalpPanelSignal(JJPanelData &data, const bool offline)
  {
   JJ_LiveTexts(data.live);
   data.adv_wait = "";
   data.adv_next = "";
   data.adv_note = "";
   JJ_ScalpPanelSteps(data, offline);
   JJ_ScalpPanelJournal(data);
   for(int i = 0; i < JJ_MTF_COUNT; i++)
      data.long_tf[i] = !offline && g_mtf.ready ? g_mtf.trend[i] : 0;
   if(offline)
      return;

   datetime server = TimeTradeServer();
   if(data.has_trades)
     {
      data.adv_wait = "SCALP signal: " + g_fast.headline;
      data.adv_next = "Next entry: first lock or close the open trade";
      return;
     }
   data.adv_next = JJ_NextEntryText();
   data.adv_note = JJ_SignalNote();
   MqlDateTime clock;
   TimeToStruct(server, clock);
   int second_of_day = clock.hour * 3600 + clock.min * 60 + clock.sec;
   int opens = JJ_SecondsToSession(clock.day_of_week, second_of_day);
   if(g_fast.action != 0)
     {
      data.adv_strength = "act now or skip it";
      data.adv_wait = g_manual_exit == JJ_EXIT_SCALP ?
                      "Target " + JJ_ScalpPrice(g_fast.goal) + ", closes by itself after 15 min" :
                      "Press FOLLOW: right stop, 1% lot, closes after 15 min";
      return;
     }
   if(opens > 0)
     {
      int shift = JJ_LocalShift();
      data.adv_strength = "opens in " + JJ_ScalpDuration(opens);
      data.adv_wait = "Signals start " + TimeToString(server + opens + shift, TIME_MINUTES) + " on your clock";
      return;
     }
   if(g_fast.score <= 0 && g_scalp_atr <= 0.0)
      return;                                  // still loading
   if(g_fast.score >= 100)
     {
      data.adv_strength = "blocked now";       // the reason line says by what
      return;
     }
   int wait = JJ_SignalWait();
   int left = (JJ_FADE_HOUR_TO * 3600 - second_of_day) / 60;
   data.adv_strength = left > wait ? "usual wait " + IntegerToString(wait) + " min"
                                   : "hours end in " + IntegerToString(left) + " min";
   if(left >= 15)
      data.adv_wait = "Signal within 15 min: came in " + IntegerToString(JJ_SignalChance()) +
                      "% of past cases";
  }

// the picture: two hours of M1 closes, the average, the last hour and the levels that matter
bool JJ_FlowBuild(JJFlowView &v, const double bid)
  {
   v.ready = false;
   v.count = 0;
   double price[];
   double average[];
   if(bid <= 0.0 || CopyClose(_Symbol, PERIOD_M1, 1, JJ_FLOWV_POINTS - 1, price) != JJ_FLOWV_POINTS - 1 ||
      CopyBuffer(g_flow_m1_slow, 0, 0, JJ_FLOWV_POINTS, average) != JJ_FLOWV_POINTS)
      return(false);
   for(int i = 0; i < JJ_FLOWV_POINTS; i++)
     {
      v.close[i] = i < JJ_FLOWV_POINTS - 1 ? price[i] : bid;
      v.ema[i] = average[i];
     }
   v.count = JJ_FLOWV_POINTS;
   v.high = MathMax(g_market_high, bid);
   v.low = g_market_low > 0.0 ? MathMin(g_market_low, bid) : bid;
   v.digits = _Digits;
   v.ready = g_market_high > 0.0 && g_market_low > 0.0;
   return(v.ready);
  }

// describes the market in words and numbers; never asked by any entry or exit rule
void JJ_ScalpPanelFlow(JJPanelData &data, const bool offline)
  {
   data.flow_draw = false;
   data.flow_head = offline ? "OFFLINE" : "LOADING";
   data.flow_head_clr = JJ_CLR_MUTED;
   data.flow_gauge = 0;
   data.flow_note[0] = "";
   data.flow_note[1] = "";
   for(int i = 0; i < JJ_PANEL_FLOW_ROWS; i++)
     {
      data.flow_row[i] = "-";
      data.flow_row_clr[i] = JJ_CLR_MUTED;
     }
   if(g_panel_flow_h <= 0)
      return;                                       // tables are shown
   uint now_ms = GetTickCount();
   data.flow_draw = now_ms - g_flow_draw_ms >= JJ_FLOW_DRAW_MS;
   if(data.flow_draw)
      g_flow_draw_ms = now_ms;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   JJFlowView v;
   v.entry = 0.0;
   v.buy_at = 0.0;
   v.sell_at = 0.0;
   v.range = 0.0;
   if(!JJ_FlowBuild(v, bid) || !g_mtf.ready || g_mtf.atr_h1 <= 0.0 || g_scalp_atr <= 0.0)
     {
      v.ready = false;
      data.flow = v;
      return;
     }
   double atr_hour = 0.0;
   double atr_day = 0.0;
   if(!JJ_FlowValue(g_flow_atr_hour, 1, atr_hour) || !JJ_FlowValue(g_flow_atr_day, 1, atr_day))
      atr_hour = 0.0;                               // no estimate rather than a wrong one
   MqlDateTime clock;
   TimeToStruct(TimeTradeServer(), clock);
   v.range = JJ_ExpectedRange(g_scalp_atr, atr_hour, atr_day, clock.hour);
   if(JJ_MarketBlocks(1, bid) == "")
      v.buy_at = JJ_SignalPrice(1);
   if(JJ_MarketBlocks(-1, bid) == "")
      v.sell_at = JJ_SignalPrice(-1);
   for(int index = PositionsTotal() - 1; index >= 0 && v.entry <= 0.0; index--)
      if(PositionGetTicket(index) != 0 && JJ_ScalpIsOwnPosition())
         v.entry = PositionGetDouble(POSITION_PRICE_OPEN);
   data.flow = v;

   int trend = g_mtf.trend[0] + g_mtf.trend[1] + g_mtf.trend[2];
   int state = JJ_MarketNow(bid);
   double move15 = bid - v.close[v.count - 16];
   double place = v.high > v.low ? (bid - v.low) / (v.high - v.low) : 0.5;
   double shape = JJ_FlowEfficiency(v.close, v.count, 30);
   double speed = JJ_FlowSpeed();
   data.flow_gauge = JJ_FlowScore(trend, move15 / g_mtf.atr_h1, 2.0 * place - 1.0);
   data.flow_head = JJ_MarketText(state);
   data.flow_head_clr = state == JJ_MARKET_WILD ? JJ_CLR_AMBER :
                        (state == JJ_MARKET_RANGE ? JJ_CLR_BLUE : (state < 0 ? JJ_CLR_RED : JJ_CLR_GREEN));
   string arrow[3] = {"down", "flat", "up"};
   data.flow_row[0] = arrow[g_mtf.trend[0] + 1] + "  " + arrow[g_mtf.trend[1] + 1] + "  " + arrow[g_mtf.trend[2] + 1];
   data.flow_row_clr[0] = trend >= 2 ? JJ_CLR_GREEN : (trend <= -2 ? JJ_CLR_RED : JJ_CLR_TEXT);
   data.flow_row[1] = (move15 >= 0.0 ? "+" : "") + DoubleToString(move15, 2);
   data.flow_row_clr[1] = move15 >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED;
   data.flow_row[2] = DoubleToString(place * 100.0, 0) + "%" +
                      (string)(place >= 0.8 ? "  near high" : (place <= 0.2 ? "  near low" : ""));
   data.flow_row_clr[2] = JJ_CLR_TEXT;
   int pace = JJ_SpeedClass(speed);
   data.flow_row[3] = pace == -2 ? "-" : "x" + DoubleToString(speed, 1) +
                      (string)(pace < 0 ? "  slow" : (pace > 0 ? "  fast" : "  normal"));
   data.flow_row_clr[3] = pace > 0 ? JJ_CLR_AMBER : JJ_CLR_TEXT;
   data.flow_row[4] = (string)(shape >= 0.35 ? "TREND  " : (shape < 0.10 ? "CHOP  " : "MIXED  ")) +
                      DoubleToString(shape * 100.0, 0) + "%";
   data.flow_row_clr[4] = JJ_CLR_TEXT;
   double value = 0.10 * g_scalp_spec.tick_value / g_scalp_spec.tick_size;
   if(v.range > 0.0)
     {
      data.flow_row[5] = DoubleToString(v.range, 2) + " = " + DoubleToString(v.range * value, 0) + " at 0.10";
      data.flow_row_clr[5] = JJ_CLR_BLUE;
      data.flow_row[6] = DoubleToString((ask - bid) / v.range * 100.0, 0) + "% of that travel";
      data.flow_row_clr[6] = (ask - bid) / v.range > 0.10 ? JJ_CLR_AMBER : JJ_CLR_TEXT;
     }
   data.flow_row[7] = IntegerToString(JJ_FlowPastUp(state)) + "%";
   data.flow_row_clr[7] = JJ_CLR_TEXT;
   if(state == JJ_MARKET_FALLING || state == JJ_MARKET_RISING)
      data.flow_note[0] = (string)(state == JJ_MARKET_FALLING ? "No BUY signal" : "No SELL signal") + ", losses run bigger";
   else if(state == JJ_MARKET_WILD)
      data.flow_note[0] = "Wild: best to stay out";
   else if(state == JJ_MARKET_RANGE)
      data.flow_note[0] = "No clear trend: wait for NOW";
   else
      data.flow_note[0] = "Calm trend: wait for NOW";
   data.flow_note[1] = "Flow shows now, not the next move";
  }

void JJ_ScalpPanelAccount(JJPanelData &data)
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   int points = (int)MathRound((ask - bid) / g_scalp_spec.point);
   data.tile[0] = DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2);
   data.tile[1] = DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2);
   data.tile[2] = JJ_ScalpMoney(g_scalp_account_day_pnl);
   data.tile[3] = DoubleToString(AccountInfoDouble(ACCOUNT_MARGIN_FREE), 2);
   data.tile[4] = IntegerToString(points) + " pts";
   int market = JJ_MarketNow(bid);
   data.tile[5] = JJ_MarketText(market);
   for(int i = 0; i < JJ_PANEL_TILES; i++)
      data.tile_clr[i] = JJ_CLR_TEXT;
   data.tile_clr[5] = market == JJ_MARKET_WILD ? JJ_CLR_AMBER :
                      (market == JJ_MARKET_NONE || market == JJ_MARKET_RANGE ? JJ_CLR_TEXT :
                       (market < 0 ? JJ_CLR_RED : JJ_CLR_GREEN));
   data.tile_clr[2] = g_scalp_account_day_pnl < 0.0 ? JJ_CLR_RED : JJ_CLR_GREEN;
   if(ScalpMaxSpreadPoints > 0 && points > ScalpMaxSpreadPoints)
      data.tile_clr[4] = JJ_CLR_RED;
  }

// what the next click may do and can cost, asked from the same gate as the buttons
void JJ_ScalpPanelRisk(JJPanelData &data)
  {
   for(int i = 0; i < JJ_PANEL_RISK; i++)
     {
      data.risk[i] = "-";
      data.risk_clr[i] = JJ_CLR_MUTED;
     }
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick) || tick.bid <= 0.0 || tick.ask < tick.bid)
      return;
   string why = "";
   bool can_buy = JJ_ScalpManualAllowed(true, tick, why);
   data.risk[0] = can_buy ? "ready" : why;
   data.risk_clr[0] = can_buy ? JJ_CLR_GREEN : JJ_CLR_AMBER;
   bool can_sell = JJ_ScalpManualAllowed(false, tick, why);
   data.risk[1] = can_sell ? "ready" : why;
   data.risk_clr[1] = can_sell ? JJ_CLR_GREEN : JJ_CLR_AMBER;
   int market = JJ_MarketNow(tick.bid);
   if(can_buy && JJ_AgainstMarket(1, market))
     {
      data.risk[0] = "ready, but market is " + JJ_MarketText(market);
      data.risk_clr[0] = JJ_CLR_AMBER;
     }
   if(can_sell && JJ_AgainstMarket(-1, market))
     {
      data.risk[1] = "ready, but market is " + JJ_MarketText(market);
      data.risk_clr[1] = JJ_CLR_AMBER;
     }

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double value = g_scalp_spec.tick_value / g_scalp_spec.tick_size;   // money per 1.00 price and 1 lot
   double lots = JJ_ScalpPlannedLot();
   double distance = JJ_ButtonStop();
   double loss = lots * distance * value;
   if(loss > 0.0 && equity > 0.0)
     {
      data.risk[2] = DoubleToString(lots, 2) + " lot, " + (string)(JJ_BalancedOn(true) ? "-/+ " : "about -") +
                     DoubleToString(loss, 2) + "  (" +
                     DoubleToString(loss / equity * 100.0, 1) + "%)";
      data.risk_clr[2] = loss / equity > 0.01 ? JJ_CLR_AMBER : JJ_CLR_TEXT;
     }
   data.risk[3] = "-" + DoubleToString(lots * (tick.ask - tick.bid) * value, 2) + " per click";
   data.risk_clr[3] = JJ_CLR_TEXT;

   double margin = 0.0;
   if(lots > 0.0 && g_scalp_spec.lot_step > 0.0 &&
      OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, lots, tick.ask, margin) && margin > 0.0)
     {
      double most = MathFloor(lots * AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.5 / margin /
                              g_scalp_spec.lot_step) * g_scalp_spec.lot_step;
      data.risk[4] = DoubleToString(MathMax(0.0, most), 2) + " lot by margin";
      double safe_most = JJ_SafeMaxLot();
      if(JJ_SafeScalp() && safe_most < most)
        {
         most = safe_most;
         data.risk[4] = DoubleToString(most, 2) + " lot by SAFE 1%";
        }
      data.risk_clr[4] = most < lots ? JJ_CLR_RED : JJ_CLR_TEXT;
     }
   double open_loss = JJ_ScalpOpenStopLoss();
   data.risk[5] = open_loss > 0.0 && equity > 0.0 ? "-" + DoubleToString(open_loss, 2) + "  (" +
                  DoubleToString(open_loss / equity * 100.0, 1) + "%)" : "0.00";
   data.risk_clr[5] = open_loss > 0.0 ? JJ_CLR_AMBER : JJ_CLR_TEXT;
   double limit = MathMin(JJ_DailyLossLimitPercent, JJ_HARD_MAX_DAILY_LOSS_PERCENT);
   double left = equity * limit / 100.0 + g_scalp_account_day_pnl;
   data.risk[6] = (left > 0.0 ? DoubleToString(left, 2) + " left" : "reached") +
                  (JJ_ScalpLossLimitOff() ? ", but switched OFF" : "");
   data.risk[7] = JJ_LessonText(data.risk_clr[7]);
   data.risk_clr[6] = left <= 0.0 ? JJ_CLR_RED : (JJ_ScalpLossLimitOff() ? JJ_CLR_AMBER : JJ_CLR_TEXT);
  }

// open trades, one line each: prices and the money at the stop and the target
void JJ_ScalpPanelTrades(JJPanelData &data)
  {
   for(int i = 0; i < JJ_PANEL_POS; i++)
     {
      data.pos[i] = "";
      data.pos_clr[i] = JJ_CLR_TEXT;
     }
   int row = 0;
   int count = 0;
   double lots_all = 0.0;
   double pnl_all = 0.0;
   double stop_all = 0.0;
   bool no_stop = false;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      if(PositionGetTicket(index) == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      int side = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
      double lots = PositionGetDouble(POSITION_VOLUME);
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double stop = PositionGetDouble(POSITION_SL);
      double target = PositionGetDouble(POSITION_TP);
      double pnl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double at_stop = stop > 0.0 ? JJ_ScalpMoneyAt(stop, entry, side, lots) : 0.0;
      count++;
      lots_all += lots;
      pnl_all += pnl;
      stop_all += at_stop;
      no_stop = no_stop || stop <= 0.0;
      if(row >= JJ_PANEL_POS_ROWS)
         continue;
      int at = row * JJ_PANEL_POS_CELLS;
      int minutes = (int)((TimeCurrent() - (datetime)PositionGetInteger(POSITION_TIME)) / 60);
      int setup = JJ_ScalpSetupOfPosition();
      double risk = JJ_ScalpRiskDistanceFor((ulong)PositionGetInteger(POSITION_IDENTIFIER),
                                            side > 0 ? POSITION_TYPE_BUY : POSITION_TYPE_SELL, entry, stop);
      double price = PositionGetDouble(POSITION_PRICE_CURRENT);
      data.pos[at] = (side > 0 ? "BUY  " : "SELL  ") + DoubleToString(lots, 2);
      data.pos_clr[at] = JJ_ScalpSideColor(side);
      data.pos[at + 1] = (setup >= JJ_SETUP_MANUAL ? "you  " : "bot  ") + IntegerToString(minutes) + " min";
      data.pos_clr[at + 1] = JJ_CLR_MUTED;
      data.pos[at + 2] = JJ_ScalpPrice(entry);
      data.pos[at + 3] = JJ_ScalpPrice(price);
      data.pos[at + 4] = stop > 0.0 ? JJ_ScalpPrice(stop) : "NO SL";
      data.pos_clr[at + 4] = stop > 0.0 ? JJ_CLR_TEXT : JJ_CLR_RED;
      data.pos[at + 5] = stop > 0.0 ? JJ_ScalpMoney(at_stop) : "";
      data.pos_clr[at + 5] = at_stop >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED;
      data.pos[at + 6] = target > 0.0 ? JJ_ScalpPrice(target) : "-";
      data.pos[at + 7] = target > 0.0 ? JJ_ScalpMoney(JJ_ScalpMoneyAt(target, entry, side, lots)) : "";
      data.pos_clr[at + 7] = JJ_CLR_MUTED;
      double r = risk > 0.0 ? side * (price - entry) / risk : 0.0;
      data.pos[at + 8] = risk > 0.0 ? (r >= 0.0 ? "+" : "") + DoubleToString(r, 2) + "R" : "";
      data.pos_clr[at + 8] = JJ_CLR_MUTED;
      data.pos[at + 9] = JJ_ScalpMoney(pnl);
      data.pos_clr[at + 9] = pnl >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED;
      row++;
     }
   if(stop_all > -0.005 && stop_all < 0.0)
      stop_all = 0.0;
   if(count == 0)
     {
      data.pos[0] = "No open trades";
      data.pos_clr[0] = JJ_CLR_DIM;
     }
   data.total_text = count == 0 ? "" :
                     "All " + IntegerToString(count) + "   " + DoubleToString(lots_all, 2) + " lot   " +
                     (no_stop ? "a trade has NO stop" : "if every stop is hit " + JJ_ScalpMoney(stop_all)) +
                     (count > JJ_PANEL_POS_ROWS ? "   (newest " + IntegerToString(JJ_PANEL_POS_ROWS) + " shown)" : "");
   data.total_clr = count == 0 ? JJ_CLR_DIM : (no_stop || stop_all < 0.0 ? JJ_CLR_AMBER : JJ_CLR_GREEN);
   data.total_pnl = count == 0 ? "" : JJ_ScalpMoney(pnl_all);
   data.total_pnl_clr = pnl_all >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED;
  }

// last closed trades, on the clock of this computer
void JJ_ScalpPanelHistory(JJPanelData &data)
  {
   string how[5] = {"CLOSE", "SL", "LOCK", "TP", "MIXED"};
   int shift = JJ_ScalpIsTester() ? 0 :
               (int)(MathRound((double)(TimeLocal() - TimeTradeServer()) / 1800.0) * 1800.0);
   for(int i = 0; i < JJ_PANEL_HIST; i++)
     {
      data.hist[i] = "";
      data.hist_clr[i] = JJ_CLR_TEXT;
     }
   for(int r = 0; r < MathMin(g_stats.history.count, JJ_HIST_ROWS); r++)
     {
      JJHistoryRow h = g_stats.history.row[r];
      int at = r * JJ_PANEL_HIST_CELLS;
      data.hist[at] = TimeToString(h.closed + shift, TIME_MINUTES);
      data.hist_clr[at] = JJ_CLR_DIM;
      data.hist[at + 1] = h.side > 0 ? "BUY" : "SELL";
      data.hist_clr[at + 1] = JJ_ScalpSideColor(h.side);
      data.hist[at + 2] = DoubleToString(h.lots, 2) + (h.orders > 1 ? " x" + IntegerToString(h.orders) : "");
      data.hist_clr[at + 2] = h.orders > 1 ? JJ_CLR_AMBER : JJ_CLR_TEXT;
      data.hist[at + 3] = JJ_ScalpPrice(h.entry);
      data.hist[at + 4] = JJ_ScalpPrice(h.exit);
      data.hist[at + 5] = how[h.how];
      data.hist_clr[at + 5] = JJ_CLR_MUTED;
      data.hist[at + 6] = JJ_ScalpMoney(h.net);
      data.hist_clr[at + 6] = h.net >= 0.0 ? JJ_CLR_GREEN : JJ_CLR_RED;
     }
   if(g_stats.history.count == 0)
     {
      data.hist[0] = "No closed trades yet";
      data.hist_clr[0] = JJ_CLR_DIM;
     }
  }

void JJ_ScalpPanelRefresh(const bool force)
  {
   if(!g_scalp_panel_on)
      return;
   uint now_ms = GetTickCount();
   if(!force && now_ms - g_scalp_panel_ms < JJ_SCALP_PANEL_THROTTLE_MS)
      return;
   g_scalp_panel_ms = now_ms;

   datetime now = TimeCurrent();

   JJPanelData data;
   data.running = g_scalp_running;
   data.signal_only = JJ_ScalpSignalOnly();
   data.status = JJ_PANEL_STATUS_STOPPED;
   if(g_scalp_running)
     {
      bool paused = g_scalp_daily_loss_lock || g_scalp_daily_profit_lock ||
                    JJ_ScalpCoolingDown(now) || !JJ_ScalpInSession(now) ||
                    g_scalp_news_was_blocking;
      data.status = paused ? JJ_PANEL_STATUS_PAUSED : JJ_PANEL_STATUS_RUNNING;
     }
   if(TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      data.status = JJ_PANEL_STATUS_OFFLINE;
   double open_pnl = 0.0;
   data.has_trades = false;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
      if(PositionGetTicket(index) != 0 && JJ_ScalpIsOwnPosition())
        {
         data.has_trades = true;
         open_pnl += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
        }
   data.close_text = "CLOSE ALL" + (data.has_trades ? "  " + JJ_ScalpMoney(open_pnl) : "");
   data.exit_text = JJ_ScalpExitText();
   data.safe_text = JJ_SafeText();
   int follow = g_fast.action != 0 ? g_fast.action : g_advice.action;
   data.follow_text = follow == 0 ? "NO SIGNAL" : (string)(g_fast.action != 0 ? "FOLLOW " : "LONG ") +
                      (string)(follow > 0 ? "BUY" : "SELL");
   data.follow_clr = follow == 0 ? JJ_CLR_TRACK : (follow > 0 ? JJ_CLR_BTN_BUY : JJ_CLR_BTN_SELL);
   data.safe_on = JJ_SafeScalp();
   data.slot_text = JJ_ScalpRiskLimitOff() ? "OFF" : "x" + IntegerToString(g_manual_slots);
   double lot_now = JJ_ScalpManualLotNow();
   bool lot_cut = g_scalp_atr > 0.0 && lot_now < JJ_ButtonLot() - 1e-9;
   data.lot_note = lot_cut ? (lot_now > 0.0 ? "each " + DoubleToString(lot_now, 2) : "too risky")
                           : "my lot";
   data.lot_note_clr = lot_cut ? JJ_CLR_AMBER : JJ_CLR_MUTED;
   if(JJ_ScalpRiskLimitOff() && g_scalp_atr > 0.0)
     {
      // no limit protects the account now: say what one click can lose
      double risk_distance = JJ_ButtonStop();
      data.lot_note = "risk -" + DoubleToString(JJ_ButtonLot() * risk_distance * g_scalp_spec.tick_value /
                                                g_scalp_spec.tick_size, 0);
      data.lot_note_clr = JJ_CLR_AMBER;
     }
   data.gain = g_target_any ? 0.0 : g_profit_target;
   data.gain_on = g_manual_exit == JJ_EXIT_FAST;
   double plan_lot = lot_now > 0.0 ? lot_now : JJ_ButtonLot();
   double plan_move = JJ_ScalpTargetDistance(plan_lot);
   data.gain_unit = g_target_money ? AccountInfoString(ACCOUNT_CURRENCY) : "PRICE";
   data.gain_note = !data.gain_on ? "off" :
                    (g_target_money && !g_target_any ? "move " + DoubleToString(plan_move, 2) :
                     JJ_ScalpMoney(plan_lot * plan_move * g_scalp_spec.tick_value /
                                   g_scalp_spec.tick_size));
   bool offline = data.status == JJ_PANEL_STATUS_OFFLINE;
   data.long_action = offline ? 0 : g_advice.action;
   data.long_head = offline ? "LONG  WAIT" : g_advice.headline;
   data.long_strength = offline ? "" : IntegerToString(MathAbs(g_advice.score) / 20) + " of 5";
   data.long_plan = offline ? "" : g_advice.plan;
   data.hint = offline ? 0 : (g_manual_exit == JJ_EXIT_TREND ? g_advice.action :
                                   (g_fast.action != 0 ? g_fast.action : g_advice.action));
   data.adv_action = offline ? 0 : g_fast.action;
   data.adv_head = offline ? "OFFLINE" : g_fast.headline;
   if(!offline && g_fast.action == 0 && g_advice.action != 0)
     {
      data.adv_action = g_advice.action;
      data.adv_head = g_advice.action > 0 ? "LONG ONLY: BUY" : "LONG ONLY: SELL";
     }
   data.adv_strength = "";
   data.adv_plan = offline ? "" : g_fast.plan;
   data.adv_reason = offline ? "Wait: no connection to the broker" : g_fast.reason;
   if(!offline)
      JJ_ScalpTradeAdvice(data);
   if(!offline && data.has_trades && JJ_ScalpOpenCount() > 1)
     {
      double loss = JJ_ScalpOpenStopLoss();
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      data.adv_plan = "ALL STOPS HIT = -" + DoubleToString(loss, 0) + " " +
                      AccountInfoString(ACCOUNT_CURRENCY) + "  (" +
                      DoubleToString(equity > 0.0 ? loss / equity * 100.0 : 0.0, 1) + "% of account)";
     }
   JJ_ScalpPanelSignal(data, offline);
   data.sell_text = "SELL  " + JJ_ScalpPrice(SymbolInfoDouble(_Symbol, SYMBOL_BID));
   data.buy_text = "BUY  " + JJ_ScalpPrice(SymbolInfoDouble(_Symbol, SYMBOL_ASK));
   data.subtitle = JJ_ScalpRiskLimitOff() && JJ_ScalpLossLimitOff() && !JJ_SafeScalp() ? _Symbol + "  DEMO - NO LIMITS" :
                   JJ_ScalpLossLimitOff() ? _Symbol + "  DEMO - NO LOSS LIMIT" :
                   JJ_ScalpRiskLimitOff() ? _Symbol + "  DEMO - NO 1% LIMIT" :
                   _Symbol + "  " + JJ_ScalpLotModeText() + "  " +
                   (JJ_ScalpIsTester() ? "TESTER" : "DEMO");
   data.status_note = g_scalp_state_text;
   if(g_scalp_manual_note != "" && now_ms - g_scalp_manual_note_ms < JJ_SCALP_MANUAL_NOTE_MS)
      data.status_note = g_scalp_manual_note;
   data.heartbeat = "live " + TimeToString(now, TIME_SECONDS);

   // live analysis
   data.flow_label = g_scalp_flow.label;
   data.flow_score = g_scalp_flow.score;
   data.flow_color = JJ_ScalpFlowColor();
   bool smc = g_scalp_smc.ready;
   data.grid[0] = smc ? g_scalp_smc.structure_text : "-";
   data.grid_clr[0] = JJ_ScalpSideColor(g_scalp_smc.structure);
   string news_why = "";
   bool news_block = ScalpNewsFilter &&
                     JJ_NewsBlocked(ScalpNewsBlockBeforeMin, ScalpNewsBlockAfterMin, news_why);
   // key levels: nearest support below / resistance above
   double bid_now = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int sup = g_kl_ready ? JJ_KlNearestLevel(bid_now, true) : -1;
   int res = g_kl_ready ? JJ_KlNearestLevel(bid_now, false) : -1;
   string levels = "";
   if(sup >= 0)
      levels += "S " + JJ_ScalpPrice(g_kl_level[sup].price) + " " + g_kl_level[sup].tag;
   if(res >= 0)
      levels += (levels == "" ? "" : " | ") + "R " + JJ_ScalpPrice(g_kl_level[res].price) +
                " " + g_kl_level[res].tag;
   data.grid[1] = g_kl_ready ? (levels == "" ? "none near" : levels) : "-";
   data.grid_clr[1] = g_scalp_smc.level_buy ? JJ_CLR_GREEN :
                      (g_scalp_smc.level_sell ? JJ_CLR_RED : JJ_CLR_MUTED);
   data.grid[2] = JJ_ScalpLearnText();
   data.grid_clr[2] = (g_scalp_learn_active > 0 || g_scalp_streak_extra > 0) ? JJ_CLR_AMBER
                                                                              : JJ_CLR_GREEN;
   data.grid[3] = news_block ? news_why : JJ_NewsNextText();
   data.grid_clr[3] = news_block ? JJ_CLR_AMBER : JJ_CLR_MUTED;

   if(g_scalp_buy_bias)
     {
      data.next_entry = g_scalp_signal_note + "   conf " + IntegerToString(g_scalp_buy_conf);
      data.next_entry_clr = JJ_CLR_GREEN;
     }
   else if(g_scalp_sell_bias)
     {
      data.next_entry = g_scalp_signal_note + "   conf " + IntegerToString(g_scalp_sell_conf);
      data.next_entry_clr = JJ_CLR_RED;
     }
   else
     {
      data.next_entry = g_scalp_signal_note;
      data.next_entry_clr = JJ_CLR_MUTED;
     }

   // performance table
   JJ_ScalpPerfColumn(data, 0, g_stats.today);
   JJ_ScalpPerfColumn(data, 1, g_stats.week);
   JJ_ScalpPerfColumn(data, 2, g_stats.month);
   JJ_ScalpPanelWinRate(data);
   JJStatBucket m = g_stats.month;
   data.perf_extra = "30 days:  avg win " + JJ_ScalpMoney(m.wins > 0 ? m.gross_win / m.wins : 0.0) +
                     "   loss " + JJ_ScalpMoney(m.losses > 0 ? -m.gross_loss / m.losses : 0.0) +
                     "   per trade " + JJ_ScalpMoney(m.trades > 0 ? m.net / m.trades : 0.0);
   data.day_text = (g_scalp_account_day_pnl_percent >= 0.0 ? "+" : "") +
                   DoubleToString(g_scalp_account_day_pnl_percent, 2) + "%";
   data.day_clr = g_scalp_account_day_pnl_percent < 0.0 ? JJ_CLR_RED : JJ_CLR_GREEN;
   data.one_text = "1 at a time  " + JJ_ScalpMoney(g_stats.manual.day[0]) + "  (" +
                   IntegerToString(g_stats.manual.day_orders[0]) + ")";
   data.one_clr = g_stats.manual.day[0] < 0.0 ? JJ_CLR_RED : JJ_CLR_GREEN;
   data.many_text = "several at once  " + JJ_ScalpMoney(g_stats.manual.day[1]) + "  (" +
                    IntegerToString(g_stats.manual.day_orders[1]) + ")";
   data.many_clr = g_stats.manual.day[1] < 0.0 ? JJ_CLR_RED : JJ_CLR_GREEN;
   if(g_stats.manual.day_orders[0] == 0)
      data.one_clr = JJ_CLR_DIM;
   if(g_stats.manual.day_orders[1] == 0)
      data.many_clr = JJ_CLR_DIM;

   JJ_ScalpPanelAccount(data);
   JJ_ScalpPanelRisk(data);
   JJ_ScalpPanelFlow(data, offline);
   JJ_ScalpPanelTrades(data);
   JJ_ScalpPanelHistory(data);

   // activity feed
   for(int i = 0; i < JJ_PANEL_ACT; i++)
     {
      data.act[i] = i < g_log_count ? g_log_text[i] : "";
      data.act_clr[i] = i < g_log_count ? g_log_color[i] : JJ_CLR_MUTED;
     }
   JJ_PanelUpdate(data);
  }

//+------------------------------------------------------------------+
//| Manual BUY / SELL buttons, my lot and my exit mode                 |
//| Skips the bot's opinion (flow, confluence, learning, pace), never  |
//| the safety rules: demo only, stop + target on the order, 1% risk   |
//| ceiling, combined risk, daily loss lock, spread, margin.           |
//+------------------------------------------------------------------+
string JJ_ScalpManualKey(const string part)
  {
   return("JJS_" + part + "_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + _Symbol);
  }

// rounds to a lot the broker accepts and shows it in the box
void JJ_ScalpSetManualLot(const double wanted, const bool save)
  {
   double step = g_scalp_spec.lot_step;
   double lots = MathRound(wanted / step) * step;
   lots = MathMax(g_scalp_spec.minimum_lot, MathMin(MathMin(g_scalp_spec.maximum_lot, 100.0), lots));
   g_manual_lot = NormalizeDouble(lots, 8);
   JJ_PanelSetLot(DoubleToString(g_manual_lot, 2));
   if(save && !JJ_ScalpIsTester())
      GlobalVariableSet(JJ_ScalpManualKey("LOT"), g_manual_lot);
  }

// profit target in the chosen unit; changes open trades on the next tick
void JJ_ScalpSetProfitTarget(const double wanted, const bool in_money, const bool save)
  {
   double tick = g_scalp_spec.tick_size;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double lowest = in_money ? 0.01 : 5.0 * tick;
   double highest = in_money ? 10000.0 : (bid > 0.0 ? MathMax(lowest, bid * 0.01) : 100.0);
   double step = in_money ? 0.01 : tick;
   double value = MathMax(lowest, MathMin(highest, MathRound(wanted / step) * step));
   value = NormalizeDouble(value, in_money ? 2 : _Digits);
   bool changed = g_target_any || in_money != g_target_money || MathAbs(value - g_profit_target) > step * 0.5;
   g_profit_target = value;
   g_target_money = in_money;
   g_target_any = false;               // choosing a number switches ANY off
   JJ_PanelSetGain(DoubleToString(value, 2));
   if(!save || JJ_ScalpIsTester())
      return;
   GlobalVariableSet(JJ_ScalpManualKey("TARGET2"), value);
   GlobalVariableSet(JJ_ScalpManualKey("UNIT"), in_money ? 1.0 : 0.0);
   GlobalVariableSet(JJ_ScalpManualKey("ANY"), 0.0);
   if(changed)
     {
      JJ_PaperRestart(_Symbol);
      JJ_LogEvent("Profit target " + JJ_ScalpTargetText(), JJ_CLR_BLUE);
     }
  }

void JJ_ScalpSetAnyProfit(const bool save)
  {
   bool changed = !g_target_any;
   g_target_any = true;
   JJ_PanelSetGain("ANY");
   if(!save || JJ_ScalpIsTester())
      return;
   GlobalVariableSet(JJ_ScalpManualKey("ANY"), 1.0);
   if(changed)
     {
      JJ_PaperRestart(_Symbol);
      JJ_LogEvent("Profit target " + JJ_ScalpTargetText(), JJ_CLR_BLUE);
     }
  }

string JJ_ScalpTargetText()
  {
   if(g_target_any)
      return("ANY profit");
   return(DoubleToString(g_profit_target, 2) + " " +
          (g_target_money ? AccountInfoString(ACCOUNT_CURRENCY) : "in price"));
  }

void JJ_ScalpLoadManualSettings()
  {
   double target = ProfitTargetPrice;
   bool in_money = ProfitTargetInMoney;
   if(!JJ_ScalpIsTester() && GlobalVariableCheck(JJ_ScalpManualKey("TARGET2")) &&
      GlobalVariableCheck(JJ_ScalpManualKey("UNIT")))
     {
      target = GlobalVariableGet(JJ_ScalpManualKey("TARGET2"));
      in_money = GlobalVariableGet(JJ_ScalpManualKey("UNIT")) > 0.5;
     }
   JJ_ScalpSetProfitTarget(target, in_money, false);
   bool any = ProfitTargetAny;
   if(!JJ_ScalpIsTester() && GlobalVariableCheck(JJ_ScalpManualKey("ANY")))
      any = GlobalVariableGet(JJ_ScalpManualKey("ANY")) > 0.5;
   if(any)
      JJ_ScalpSetAnyProfit(false);
   double lots = JJ_ScalpUsesFixedLots() ? JJ_ScalpFixedLotSize() : g_scalp_spec.minimum_lot;
   g_manual_exit = (int)ManualExitMode;
   g_manual_slots = ManualOrderSlots;
   g_safe_scalp = SafeScalpStart;
   if(!JJ_ScalpIsTester())
     {
      if(GlobalVariableCheck(JJ_ScalpManualKey("VIEW")))
         g_panel_view = GlobalVariableGet(JJ_ScalpManualKey("VIEW")) > 0.5 ? JJ_PANEL_VIEW_FLOW : JJ_PANEL_VIEW_TABLES;
      if(GlobalVariableCheck(JJ_ScalpManualKey("SITGOOD")))
         g_sit_good = GlobalVariableGet(JJ_ScalpManualKey("SITGOOD")) > 0.5;
      if(GlobalVariableCheck(JJ_ScalpManualKey("LEARN")))
         g_learn_done = (datetime)GlobalVariableGet(JJ_ScalpManualKey("LEARN"));
      if(GlobalVariableCheck(JJ_ScalpManualKey("SAFE")))
         g_safe_scalp = GlobalVariableGet(JJ_ScalpManualKey("SAFE")) > 0.5;
      if(GlobalVariableCheck(JJ_ScalpManualKey("SLOTS")))
         g_manual_slots = (int)GlobalVariableGet(JJ_ScalpManualKey("SLOTS"));
      if(GlobalVariableCheck(JJ_ScalpManualKey("LOT")))
         lots = GlobalVariableGet(JJ_ScalpManualKey("LOT"));
      if(GlobalVariableCheck(JJ_ScalpManualKey("EXIT3")))
         g_manual_exit = (int)GlobalVariableGet(JJ_ScalpManualKey("EXIT3"));
     }
   if(g_manual_exit < JJ_EXIT_ME || g_manual_exit > JJ_EXIT_SMART)
      g_manual_exit = JJ_EXIT_SMART;
   if(g_manual_slots != 1 && g_manual_slots != 2 && g_manual_slots != 8)
      g_manual_slots = 4;
   JJ_ScalpSetManualLot(lots, false);
  }

void JJ_ScalpNextSlots()
  {
   g_manual_slots = g_manual_slots >= 8 ? 1 : g_manual_slots * 2;
   if(!JJ_ScalpIsTester())
      GlobalVariableSet(JJ_ScalpManualKey("SLOTS"), g_manual_slots);
   JJ_LogEvent(IntegerToString(g_manual_slots) + " order(s) share the 1% risk", JJ_CLR_BLUE);
  }

string JJ_ScalpExitText()
  {
   if(g_manual_exit == JJ_EXIT_BOT)
      return("BOT TRAILS");
   if(g_manual_exit == JJ_EXIT_FAST)
      return("AUTO PROFIT");
   if(g_manual_exit == JJ_EXIT_TREND)
      return("TREND 2R");
   if(g_manual_exit == JJ_EXIT_SCALP)
      return("SCALP 15 MIN");
   if(g_manual_exit == JJ_EXIT_SMART)
      return(BalancedPlan ? "SMART 1:1" : "SMART EXIT");
   return("ME: CLOSE ALL");
  }

void JJ_ScalpSetExitMode(const int mode)
  {
   if(mode == g_manual_exit)
      return;
   g_manual_exit = mode;
   if(!JJ_ScalpIsTester())
      GlobalVariableSet(JJ_ScalpManualKey("EXIT3"), g_manual_exit);
   JJ_LogEvent("Your trades: " + JJ_ScalpExitText(), JJ_CLR_BLUE);
  }

// the lot a click would really get now (1% limit at the current stop distance)
double JJ_ScalpManualLotNow()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double distance = JJ_ButtonStop();
   if(bid <= 0.0 || distance <= 0.0)
      return(0.0);
   JJRiskDecision fit = JJ_ScalpFixedLotDecision(JJ_ButtonLot(), JJ_ManualShare(),
                                                 AccountInfoDouble(ACCOUNT_EQUITY),
                                                 bid, bid - distance);
   return(fit.accepted ? fit.lots : 0.0);
  }

double JJ_ScalpPlannedLot()
  {
   double lots = JJ_ScalpManualLotNow();
   return(lots > 0.0 ? lots : JJ_ButtonLot());
  }

// The owner's own mistakes: losing again on the same side, a losing burst, one big loss. SAFE comes
// back on once per losing group; the owner may switch it off again. Open trades are not touched.
void JJ_LearnGuard()
  {
   if(!LearnFromMyMistakes)
      return;
   for(int s = 0; s < 2; s++)
     {
      datetime lost = g_stats.manual.loss[s];
      int why = JJ_LearnReason(g_stats.manual.lose_row[s], g_stats.manual.count[s], g_stats.manual.net[s],
                               AccountInfoDouble(ACCOUNT_EQUITY));
      if(why == 0 || !(lost > g_learn_done) ||
         TimeCurrent() - lost > JJ_SAFE_PAUSE_SECONDS)
         continue;
      g_learn_done = lost;
      if(!JJ_ScalpIsTester())
         GlobalVariableSet(JJ_ScalpManualKey("LEARN"), (double)lost);
      if(g_safe_scalp)
         continue;
      g_safe_scalp = true;
      g_scalp_stats_dirty = true;      // the daily limit follows on the next price
      if(!JJ_ScalpIsTester())
         GlobalVariableSet(JJ_ScalpManualKey("SAFE"), 1.0);
      string side = s == 0 ? "BUY" : "SELL";
      string money = DoubleToString(-g_stats.manual.net[s], 2);
      if(why == 1)
         g_scalp_manual_note = side + " lost " + IntegerToString(g_stats.manual.lose_row[s]) + " times in a row";
      else if(why == 2)
         g_scalp_manual_note = IntegerToString(g_stats.manual.count[s]) + " " + side + " at once lost " + money;
      else
         g_scalp_manual_note = side + " lost " + money + ", more than " +
                               IntegerToString(JJ_LEARN_LOSS_PERCENT) + "% of the account";
      g_scalp_manual_note += ": SAFE is ON again";
      g_scalp_manual_note_ms = GetTickCount();
      JJ_LogEvent("LEARNED: " + g_scalp_manual_note, JJ_CLR_AMBER);
     }
  }

// the owner's most repeated mistake today, for the panel
string JJ_LessonText(color &clr)
  {
   clr = JJ_CLR_AMBER;
   int worst = g_stats.manual.lose_row[0] > g_stats.manual.lose_row[1] ? 0 : 1;
   if(g_stats.manual.lose_row[worst] >= JJ_LEARN_LOSING_GROUPS &&
      g_stats.manual.loss[worst] / 86400 == TimeCurrent() / 86400)
      return((string)(worst == 0 ? "BUY" : "SELL") + " lost " + IntegerToString(g_stats.manual.lose_row[worst]) +
             " times in a row, stop it");
   if(g_stats.manual.day_orders[1] > 0 && g_stats.manual.day[1] < 0.0 &&
      g_stats.manual.day[1] < g_stats.manual.day[0])
      return("several at once cost " + JJ_ScalpMoney(g_stats.manual.day[1]));
   clr = JJ_CLR_GREEN;
   return("no repeated mistake today");
  }

// minutes the side still rests after a losing group, 0 = free
int JJ_SafePauseMinutes(const bool is_buy)
  {
   datetime lost = g_stats.manual.loss[is_buy ? 0 : 1];
   long left = lost > 0 ? (long)(lost + JJ_SAFE_PAUSE_SECONDS - TimeCurrent()) : 0;
   return(left > 0 ? (int)((left + 59) / 60) : 0);
  }

// open orders whose stop is not in profit yet
int JJ_SafeUnlockedCount()
  {
   int unlocked = 0;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      if(PositionGetTicket(index) == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      int side = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double stop = PositionGetDouble(POSITION_SL);
      if(stop <= 0.0 || side * (stop - open) <= 0.0)
         unlocked++;
     }
   return(unlocked);
  }

// largest lot whose stop, with every stop already open, costs at most 1% of the account
double JJ_SafeMaxLot()
  {
   double distance = JJ_ButtonStop();
   double per_lot = distance * g_scalp_spec.tick_value / g_scalp_spec.tick_size;
   double step = g_scalp_spec.lot_step;
   if(per_lot <= 0.0 || step <= 0.0)
      return(0.0);
   double room = AccountInfoDouble(ACCOUNT_EQUITY) * JJ_SAFE_RISK_PERCENT / 100.0 - JJ_ScalpOpenStopLoss();
   return(room > 0.0 ? MathFloor(room / per_lot / step + 1e-6) * step : 0.0);
  }

// "" = no losing idea on this side in the last 15 minutes (with SAFE off; SAFE has the same pause)
string JJ_LossPauseReason(const bool is_buy)
  {
   int minutes = LearnPauseAfterLoss ? JJ_SafePauseMinutes(is_buy) : 0;
   return(minutes > 0 ? "learned: " + (string)(is_buy ? "BUY" : "SELL") + " just lost, wait " +
                        IntegerToString(minutes) + " min" : "");
  }

// phone orders cannot be stopped here, so Telegram says it
void JJ_LossPauseNotice()
  {
   for(int s = 0; s < 2; s++)
     {
      datetime lost = g_stats.manual.loss[s];
      if(!(lost > g_pause_told[s]))
         continue;
      bool fresh = TimeCurrent() - lost < 120 && lost - g_pause_told[s] > 300;
      g_pause_told[s] = lost;
      if(fresh && LearnPauseAfterLoss && TelegramEvents)
         JJ_TgEvent("pause", JJ_TgText("side", s == 0 ? "BUY" : "SELL") +
                    JJ_TgNumber("minutes", JJ_SAFE_PAUSE_SECONDS / 60, 0));
     }
  }

// "" = SAFE has nothing against this order
string JJ_SafeReason(const bool is_buy)
  {
   int minutes = JJ_SafePauseMinutes(is_buy);
   if(minutes > 0)
      return("SAFE pause " + IntegerToString(minutes) + " min after a loss");
   uint now_ms = GetTickCount();
   if(JJ_SafeUnlockedCount() > 0 || (g_safe_open_ms != 0 && now_ms - g_safe_open_ms < JJ_SAFE_SETTLE_MS))
      return("SAFE: open trade not locked yet");
   double most = JJ_SafeMaxLot() + 1e-9;
   if(JJ_ScalpPlannedLot() > most)
      return(most < g_scalp_spec.minimum_lot ? "SAFE: no lot fits 1% risk now"
                                             : "SAFE: lot too big, max " + DoubleToString(most, 2));
   return("");
  }

string JJ_SafeText()
  {
   if(!JJ_SafeScalp())
      return("SAFE OFF");
   if(g_scalp_daily_loss_lock)
      return("DAY STOP");
   int buy = JJ_SafePauseMinutes(true);
   int sell = JJ_SafePauseMinutes(false);
   if(buy > 0 && sell > 0)
      return("PAUSE " + IntegerToString(MathMin(buy, sell)) + "m");
   if(buy > 0)
      return("NO BUY " + IntegerToString(buy) + "m");
   if(sell > 0)
      return("NO SELL " + IntegerToString(sell) + "m");
   return(JJ_SafeUnlockedCount() > 0 ? "SAFE: WAIT" : "SAFE ON");
  }

void JJ_ScalpToggleSafe()
  {
   g_safe_scalp = !g_safe_scalp;
   if(!JJ_ScalpIsTester())
      GlobalVariableSet(JJ_ScalpManualKey("SAFE"), g_safe_scalp ? 1.0 : 0.0);
   g_scalp_stats_dirty = true;   // the daily limit follows at once
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick))
      JJ_ScalpRefreshStats(tick);
   JJ_LogEvent(g_safe_scalp ? "SAFE ON: one unlocked order, 15 min pause"
                            : "SAFE OFF: no scalping rules (demo test)",
               g_safe_scalp ? JJ_CLR_GREEN : JJ_CLR_AMBER);
  }

bool JJ_ScalpManualAllowed(const bool is_buy, const MqlTick &tick, string &reason)
  {
   string safe = JJ_SafeScalp() ? JJ_SafeReason(is_buy) : JJ_LossPauseReason(is_buy);
   reason = "";
   ENUM_SYMBOL_TRADE_MODE symbol_mode =
      (ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   bool hedging = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) ==
                  ACCOUNT_MARGIN_MODE_RETAIL_HEDGING;
   bool opposite = false;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
      if(PositionGetTicket(index) != 0 && JJ_ScalpIsOwnPosition() &&
         ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) != is_buy)
         opposite = true;
   long spread_points = (long)MathRound((tick.ask - tick.bid) / g_scalp_spec.point);

   if(!JJ_ScalpAccountAllowed())
      reason = "account is not demo";
   else if(TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      reason = "no connection to the broker";
   else if(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) == 0 ||
           MQLInfoInteger(MQL_TRADE_ALLOWED) == 0 ||
           AccountInfoInteger(ACCOUNT_TRADE_EXPERT) == 0 ||
           AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) == 0)
      reason = "Algo Trading is off";
   else if(symbol_mode == SYMBOL_TRADE_MODE_DISABLED ||
           symbol_mode == SYMBOL_TRADE_MODE_CLOSEONLY ||
           (is_buy && symbol_mode == SYMBOL_TRADE_MODE_SHORTONLY) ||
           (!is_buy && symbol_mode == SYMBOL_TRADE_MODE_LONGONLY))
      reason = "broker does not allow this trade now";
   else if(tick.bid <= 0.0 || tick.ask < tick.bid ||
           TimeTradeServer() - tick.time > JJ_SCALP_MAX_TICK_AGE_SECONDS)
      reason = "no fresh price";
   else if(g_scalp_atr <= 0.0)
      reason = "still loading price history";
   else if(g_scalp_daily_loss_lock)
      reason = "daily loss limit reached";
   else if(ScalpMaxSpreadPoints > 0 && spread_points > ScalpMaxSpreadPoints)
      reason = "spread too wide (" + IntegerToString(spread_points) + " pts)";
   else if(g_manual_exit == JJ_EXIT_TREND && !g_mtf.ready)
      reason = "M5 to D1 history still loading";
   else if(g_manual_exit == JJ_EXIT_TREND && g_mtf.sum != (is_buy ? 1 : -1) * JJ_MTF_COUNT)
      reason = "TREND needs all 5: " + g_mtf.text;
   else if(g_manual_exit == JJ_EXIT_SCALP && g_fast.action != (is_buy ? 2 : -2))
      reason = "SCALP mode waits for its " + (string)(is_buy ? "BUY" : "SELL") + " NOW";
   else if(opposite)
      reason = "close the open " + (string)(is_buy ? "SELL" : "BUY") + " first";
   else if(safe != "")
      reason = safe;
   else if(JJ_PlanSetup(JJ_PlanSetupOfMode()) &&
           JJ_ScalpPlannedLot() > JJ_PlanLot(JJ_PlanSetupOfMode(), JJ_PLAN_MAX_RISK_PERCENT) + 1e-9)
      reason = "lot too big for this plan, max " +
               DoubleToString(JJ_PlanLot(JJ_PlanSetupOfMode(), JJ_PLAN_MAX_RISK_PERCENT), 2);
   else if(JJ_ScalpOpenCount() >= (hedging ? (JJ_ScalpRiskLimitOff() ? JJ_TEST_MAX_OPEN
                                                                       : JJ_MANUAL_HARD_MAX_OPEN) : 1))
      reason = "max open positions";
   else if(JJ_ScalpEntriesInWindow(TimeCurrent()) >=
           (JJ_ScalpRiskLimitOff() ? JJ_TEST_MAX_TRADES_5MIN : JJ_MANUAL_HARD_MAX_TRADES_5MIN))
      reason = "too many trades in 5 minutes";
   return(reason == "");
  }

void JJ_ScalpManualTrade(const bool is_buy)
  {
   uint now_ms = GetTickCount();
   if(g_scalp_manual_ms != 0 && now_ms - g_scalp_manual_ms < JJ_SCALP_MANUAL_GAP_MS)
      return;   // double click
   g_scalp_manual_ms = now_ms;

   string side = is_buy ? "BUY" : "SELL";
   string reason = "";
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      reason = "no fresh price";
   else
     {
      g_scalp_stats_dirty = true;   // daily loss lock must be current, not from the last tick
      JJ_ScalpRefreshStats(tick);
      JJ_ScalpRefreshSignal();      // current ATR and last closed candle
      JJ_MtfRefresh(_Symbol);
     }
   if(reason == "" && JJ_ScalpManualAllowed(is_buy, tick, reason))
     {
      // first stop: a plain ATR distance (ManualStopAtrMultiplier), no structural reference
      g_scalp_block_reason = "";
      if(JJ_ScalpOpen(is_buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, tick,
                      JJ_PlanSetupOfMode(),
                      is_buy ? tick.ask : tick.bid, 0.0, 0))
        {
         g_safe_open_ms = GetTickCount();
         g_scalp_manual_note = "your " + side + " is open - bot manages it";
         g_scalp_manual_note_ms = now_ms;
         return;
        }
      reason = g_scalp_block_reason != "" ? g_scalp_block_reason : "order not accepted, see Experts tab";
     }
   if(StringFind(reason, "combined EA open risk") == 0)
      reason = "1% risk is used up, wait or use a higher x";
   g_scalp_manual_note = side + " refused: " + reason;
   g_scalp_manual_note_ms = now_ms;
   JJ_LogEvent("Manual " + side + " refused: " + reason, JJ_CLR_RED);
  }

// BUY / SELL / WAIT advice on every tick, with sound and a paper score
void JJ_ScalpAdvise(const MqlTick &tick)
  {
   if(!g_scalp_panel_on || tick.bid <= 0.0 || tick.ask < tick.bid)
      return;
   long spread_points = (long)MathRound((tick.ask - tick.bid) / g_scalp_spec.point);
   string block = "";
   if(TimeTradeServer() - tick.time > JJ_SCALP_MAX_TICK_AGE_SECONDS)
      block = "no fresh price";
   else if(ScalpMaxSpreadPoints > 0 && spread_points > ScalpMaxSpreadPoints)
      block = "spread too wide (" + IntegerToString(spread_points) + " pts)";
   else if(ScalpSpikeRangeAtr > 0.0 && g_scalp_atr > 0.0 &&
           JJ_ScalpRecentRange(tick.time_msc) > g_scalp_atr * ScalpSpikeRangeAtr)
      block = "price spike, let it settle";
   JJ_AdviceCompute(tick, g_mtf, JJ_ScalpTargetDistance(JJ_ScalpPlannedLot()), block, _Digits,
                    g_advice);
   JJ_PaperUpdate(_Symbol, tick);

   double closed = iClose(_Symbol, PERIOD_M1, 1);
   JJ_MarketRefresh();
   JJ_SituationRefresh(tick);
   JJ_BarsExport();
   string against = JJ_MarketBlocks(closed > g_scalp_flow.ema_m1 ? -1 : 1, closed);
   JJ_FastCompute(tick, iClose(_Symbol, PERIOD_M1, 1), g_scalp_last_body_atr, g_scalp_flow.ema_m1,
                  g_scalp_atr, JJ_FADE_STOP_ATR * g_plan_atr / JJ_BAL_STOP_ATR, g_mtf,
                  block != "" ? block : against, _Digits, g_fast);
   if(!ScalpSellSignals && g_fast.action == 0 && g_fast.plan != "")
      g_fast.plan = "BUY if the candle closes under " + JJ_ScalpPrice(JJ_SignalPrice(1)) +
                    "  (SELL off)";
   if(against != "" && g_fast.action == 0)
      g_fast.headline = "WAIT";                // no hint towards a side that stands against the move
   if(g_scalp_bar_time != g_signal_log_bar &&
      JJ_SignalLogBuild(_Symbol, g_flow_m1_slow, g_flow_atr_m1, TimeCurrent() - TimeCurrent() % 86400,
                        ScalpSkipFastMarket ? JJ_FAST_MARKET_BARS : 0, ScalpSellSignals))
      g_signal_log_bar = g_scalp_bar_time;
   JJ_ScalpAnnounce(0, g_advice, tick.time, "alert2.wav");
   JJ_ScalpAnnounce(1, g_fast, tick.time, "alert.wav");
   JJ_WatchRefresh(tick);
   JJ_ScalpGetReady(tick);
  }

void JJ_WatchStart(const int state, const int side, const datetime now)
  {
   g_watch = state;
   g_watch_side = side;
   g_watch_time = now;
   g_watch_bar = g_scalp_bar_time;
  }

// the end of every watch: the signal (YES) or a reason (NO). It only talks, the signal rule is untouched.
void JJ_WatchRefresh(const MqlTick &tick)
  {
   MqlDateTime clock;
   TimeToStruct(tick.time, clock);
   if(g_watch != JJ_WATCH_NONE)
     {
      string name = g_watch_side > 0 ? "BUY" : "SELL";
      double away = -g_watch_side * g_fast.stretch;
      bool new_bar = g_scalp_bar_time > g_watch_bar;
      int result = JJ_WatchResult(g_watch, g_fast.action * g_watch_side > 0, new_bar,
                                  away >= JJ_FADE_STRETCH_ATR, (int)(tick.time - g_watch_time), clock.sec);
      if(result != 0)
        {
         string why = away >= JJ_FADE_STRETCH_ATR ? g_fast.reason :
                      (g_watch == JJ_WATCH_TOUCH ? "closed " + DoubleToString(MathMax(0.0, away), 2) +
                                                   " ATR away, needs " + DoubleToString(JJ_FADE_STRETCH_ATR, 1)
                                                 : "price did not get there in " + IntegerToString(JJ_WATCH_SECONDS / 60) + " min");
         g_watch_note = TimeToString(tick.time + JJ_LocalShift(), TIME_MINUTES) + (result > 0 ? " YES: " : " NO ") + name +
                        (result > 0 ? "" : ": " + why);
         g_watch_note_time = tick.time;
         g_watch_quiet = tick.time + 300;
         g_watch = JJ_WATCH_NONE;
         JJ_LogEvent(result > 0 ? "YES " + name + " confirmed" : "NO " + name + ": " + why,
                     result > 0 ? JJ_CLR_GREEN : JJ_CLR_MUTED);
         if(result < 0 && TelegramEvents)
            JJ_TgEvent("cancel", JJ_TgText("side", name) + JJ_TgText("why", why));
         return;
        }
     }
   if(g_watch == JJ_WATCH_TOUCH || g_fast.action != 0 || g_scalp_atr <= 0.0 ||
      clock.hour < JJ_FADE_HOUR_FROM || clock.hour >= JJ_FADE_HOUR_TO ||
      (g_watch == JJ_WATCH_NONE && tick.time < g_watch_quiet) ||
      tick.time - g_scalp_signal_time[1] < JJ_READY_GAP_SECONDS)
      return;
   int side = g_scalp_flow.ema_m1 > tick.bid ? 1 : -1;
   double trigger = JJ_SignalPrice(side);
   if(g_scalp_flow.ema_m1 <= 0.0 || side * (tick.bid - trigger) > 0.0 || JJ_MarketBlocks(side, tick.bid) != "")
      return;
   JJ_WatchStart(JJ_WATCH_TOUCH, side, tick.time);
   string touched = side > 0 ? "BUY" : "SELL";
   JJ_LogEvent("TOUCHED " + touched + " price " + JJ_ScalpPrice(trigger) + ", answer at the candle close", JJ_CLR_AMBER);
   if(TelegramEvents)
      JJ_TgEvent("touch", JJ_TgText("side", touched) + JJ_TgNumber("trigger", trigger, _Digits) +
                 JJ_TgNumber("price", side > 0 ? tick.ask : tick.bid, _Digits) + JJ_TgNumber("left", 60 - clock.sec, 0));
  }

// panel line while a watch runs and 5 minutes after its answer, "" = nothing to say
string JJ_WatchText()
  {
   datetime server = TimeTradeServer();
   int shift = JJ_LocalShift();
   if(g_watch == JJ_WATCH_TOUCH)
      return("YES or NO at " + TimeToString(g_watch_bar + 60 + shift, TIME_MINUTES) + ": needs a close " +
             (string)(g_watch_side > 0 ? "under " : "over ") + JJ_ScalpPrice(JJ_SignalPrice(g_watch_side)));
   if(g_watch == JJ_WATCH_READY)
      return("GET READY: answer until " + TimeToString(g_watch_time + JJ_WATCH_SECONDS + shift, TIME_MINUTES));
   return(g_watch_note_time > 0 && server - g_watch_note_time < 300 ? g_watch_note : "");
  }

// the SCALP signal is close: say which price would trigger it
void JJ_ScalpGetReady(const MqlTick &tick)
  {
   if(g_fast.score < JJ_READY_REARM)
      g_ready_armed = true;
   MqlDateTime clock;
   TimeToStruct(tick.time, clock);
   if(g_watch != JJ_WATCH_NONE || tick.time < g_watch_quiet ||      // never GET READY on top of a running watch or a fresh NO
      !g_ready_armed || g_fast.action != 0 || g_fast.score < JJ_READY_SCORE || g_fast.score >= 100 ||
      clock.hour < JJ_FADE_HOUR_FROM || clock.hour >= JJ_FADE_HOUR_TO ||
      tick.time - g_ready_time < JJ_READY_GAP_SECONDS ||
      tick.time - g_scalp_signal_time[1] < JJ_READY_GAP_SECONDS ||
      JJ_MarketBlocks(g_fast.stop < g_fast.entry ? 1 : -1, tick.bid) != "")
      return;
   g_ready_armed = false;
   g_ready_time = tick.time;
   bool buy = g_fast.stop < g_fast.entry;
   double trigger = JJ_SignalPrice(buy ? 1 : -1);
   JJ_WatchStart(JJ_WATCH_READY, buy ? 1 : -1, tick.time);
   JJ_LogEvent("GET READY " + (string)(buy ? "BUY" : "SELL") + " near " + JJ_ScalpPrice(trigger) +
               "  (no entry yet, wait for NOW)", JJ_CLR_AMBER);
   if(TelegramEvents)
      JJ_TgEvent("ready", JJ_TgText("side", buy ? "BUY" : "SELL") + JJ_TgNumber("trigger", trigger, _Digits) +
                 JJ_TgNumber("price", buy ? tick.ask : tick.bid, _Digits) + JJ_TgNumber("score", g_fast.score, 0));
  }

// one log line and one sound per new signal
void JJ_ScalpAnnounce(const int kind, const JJAdvice &a, const datetime now, const string sound)
  {
   if(MathAbs(a.action) != 2)
      return;
   int side = a.action > 0 ? 1 : -1;
   bool same = side == g_scalp_signal_side[kind] &&
               now - g_scalp_signal_time[kind] < JJ_SCALP_SIGNAL_GAP_SECONDS;
   g_scalp_signal_side[kind] = side;
   g_scalp_signal_time[kind] = now;
   if(same)
      return;   // same signal still running: stay quiet
   if(kind == 1)
     {
      int idx = side > 0 ? 0 : 1;
      bool hold = !FollowMarketPlan || JJ_CanHold(side, a.stretch, JJ_SituationLevel(g_sit_why));
      double risk_price = MathAbs(a.entry - a.stop);
      g_scalp_fade_time[idx] = now;
      g_scalp_fade_until[idx] = now + 60 * (hold ? JJ_HOLD_MINUTES : JJ_FAST_MINUTES);
      g_scalp_fade_stop[idx] = a.stop;
      g_scalp_fade_take[idx] = hold ? a.goal : (a.entry + side * JJ_LockAt(risk_price, g_scalp_atr, false));
     }
   JJ_LogEvent("SIGNAL " + a.headline + "  " + JJ_ScalpPrice(a.entry), side > 0 ? JJ_CLR_GREEN : JJ_CLR_RED);
   if(AdvisorSound && !JJ_ScalpIsTester())
      PlaySound(sound);
   if(TelegramEvents)
      JJ_TgEvent("signal", JJ_TgText("kind", kind == 0 ? "LONG" : "SCALP") +
                 JJ_TgText("side", side > 0 ? "BUY" : "SELL") + JJ_TgNumber("price", a.entry, _Digits) +
                 JJ_TgNumber("stop", a.stop, _Digits) + JJ_TgNumber("target", a.goal, _Digits) +
                 JJ_TgNumber("lot", JJ_PlanLot(kind == 0 ? JJ_SETUP_TREND : JJ_SETUP_SCALP, 1.0), 2) +
                 (kind == 0 ? "" : JJ_HoldFields(side, a.entry, g_scalp_atr * g_plan_atr, a.stretch)) +
                 JJ_TgText("why", a.reason));
  }

//--- panel position, remembered per symbol until ScalpPanelX / Y are changed
string JJ_ScalpPanelKey(const string part)
  {
   return("JJS_PANEL_" + _Symbol + "_" + part);
  }

void JJ_ScalpSavePanelPosition()
  {
   GlobalVariableSet(JJ_ScalpPanelKey("X"), g_panel_x);
   GlobalVariableSet(JJ_ScalpPanelKey("Y"), g_panel_y);
   GlobalVariableSet(JJ_ScalpPanelKey("IN"), ScalpPanelX * 10000.0 + ScalpPanelY);
  }

void JJ_ScalpLoadPanelPosition(int &x, int &y)
  {
   x = ScalpPanelX;
   y = ScalpPanelY;
   if(JJ_ScalpIsTester() || !GlobalVariableCheck(JJ_ScalpPanelKey("IN")) ||
      GlobalVariableGet(JJ_ScalpPanelKey("IN")) != ScalpPanelX * 10000.0 + ScalpPanelY)
      return;
   x = (int)GlobalVariableGet(JJ_ScalpPanelKey("X"));
   y = (int)GlobalVariableGet(JJ_ScalpPanelKey("Y"));
  }

// snapshot for /status and the safety alerts of the Telegram helper
void JJ_ScalpTelegramStatus()
  {
   uint now_ms = GetTickCount();
   if(!TelegramEvents || JJ_ScalpIsTester() || now_ms - g_tg_status_ms < JJ_TG_STATUS_SECONDS * 1000)
      return;
   g_tg_status_ms = now_ms;
   int buys = 0, sells = 0;
   double lots = 0.0, floating = 0.0;
   for(int index = PositionsTotal() - 1; index >= 0; index--)
     {
      if(PositionGetTicket(index) == 0 || !JJ_ScalpIsOwnPosition())
         continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
         buys++;
      else
         sells++;
      lots += PositionGetDouble(POSITION_VOLUME);
      floating += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   JJStatBucket day = g_stats.today;
   MqlDateTime clock;
   TimeToStruct(TimeTradeServer(), clock);
   bool hours = clock.hour >= JJ_FADE_HOUR_FROM && clock.hour < JJ_FADE_HOUR_TO &&
                clock.day_of_week >= 1 && clock.day_of_week <= 5;
   JJ_TgStatus(JJ_TgNumber("signal_hours", hours ? 1.0 : 0.0, 0) + JJ_SituationFields() +
               JJ_TgText("version", "4.90") +
               JJ_TgText("account", IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))) +
               JJ_TgText("mode", JJ_ScalpAccountAllowed() ? "DEMO" : "REAL") +
               JJ_TgText("currency", AccountInfoString(ACCOUNT_CURRENCY)) +
               JJ_TgNumber("connected", (double)TerminalInfoInteger(TERMINAL_CONNECTED), 0) +
               JJ_TgNumber("auto", g_scalp_running ? 1.0 : 0.0, 0) +
               JJ_TgNumber("signal_only", JJ_ScalpSignalOnly() ? 1.0 : 0.0, 0) +
               JJ_TgNumber("limits_off", JJ_ScalpRiskLimitOff() || JJ_ScalpLossLimitOff() ? 1.0 : 0.0, 0) +
               JJ_TgText("exit", JJ_ScalpExitText()) +
               JJ_TgNumber("bid", SymbolInfoDouble(_Symbol, SYMBOL_BID), _Digits) +
               JJ_TgNumber("ask", SymbolInfoDouble(_Symbol, SYMBOL_ASK), _Digits) +
               JJ_TgNumber("balance", AccountInfoDouble(ACCOUNT_BALANCE), 2) +
               JJ_TgNumber("equity", AccountInfoDouble(ACCOUNT_EQUITY), 2) +
               JJ_TgNumber("buys", buys, 0) + JJ_TgNumber("sells", sells, 0) +
               JJ_TgNumber("lots", lots, 2) + JJ_TgNumber("floating", floating, 2) +
               JJ_TgNumber("stop_loss", JJ_ScalpOpenStopLoss(), 2) +
               JJ_TgNumber("day_trades", day.trades, 0) + JJ_TgNumber("day_wins", day.wins, 0) +
               JJ_TgNumber("day_net", day.net, 2) + JJ_TgNumber("day_pf", JJ_StatsProfitFactor(day), 2) +
               JJ_TgNumber("day_win_sum", day.gross_win, 2) + JJ_TgNumber("day_loss_sum", day.gross_loss, 2) +
               JJ_TgText("scalp", g_fast.headline) + JJ_TgText("scalp_plan", g_fast.plan) +
               JJ_TgText("scalp_why", g_fast.reason) + JJ_TgText("long", g_advice.headline) +
               JJ_TgText("trend", g_mtf.text) + JJ_TgText("news", JJ_NewsNextText()));
  }

// once a second: keeps the panel honest when no prices arrive
void JJ_ScalpOnTimer()
  {
   if(!g_scalp_ready)
      return;
   JJ_QuietTimer();
   JJ_StepBegin();
   if(TerminalInfoInteger(TERMINAL_CONNECTED) == 0)
      g_scalp_state_text = "no connection to the broker - waiting";
   else
      JJ_PhoneSweep();
   JJ_StepDone("sweep");
   JJ_ScalpPanelRefresh(false);
   JJ_StepDone("panel");
   JJ_ScalpTelegramStatus();
   JJ_StepDone("status");
   JJ_StepEnd("timer");
  }

void JJ_ScalpOnChartEvent(const int id, const long lparam, const double dparam,
                          const string sparam)
  {
   if(!g_scalp_ready)
      return;
   if(id == CHARTEVENT_MOUSE_MOVE)
     {
      if(g_scalp_panel_on &&
         JJ_PanelMouse((int)lparam, (int)dparam, (StringToInteger(sparam) & 1) != 0))
        {
         JJ_ScalpSavePanelPosition();
         JJ_ScalpPanelRefresh(true);
        }
      return;
     }
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      // zoom / scroll / resize: re-stack the level labels for the new scale
      uint now_ms = GetTickCount();
      if(now_ms - g_scalp_redraw_ms >= JJ_SCALP_REDRAW_MS)
        {
         g_scalp_redraw_ms = now_ms;
         JJ_ScalpDrawLevels();
         JJ_ScalpDrawTrades(true);
        }
      return;
     }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sparam == JJ_PANEL_EDIT_LOT)
     {
      string typed = ObjectGetString(0, JJ_PANEL_EDIT_LOT, OBJPROP_TEXT);
      StringReplace(typed, ",", ".");
      double lots = StringToDouble(typed);
      JJ_ScalpSetManualLot(lots > 0.0 ? lots : g_manual_lot, true);   // nonsense keeps the old lot
      JJ_ScalpPanelRefresh(true);
      return;
     }
   if(id == CHARTEVENT_OBJECT_ENDEDIT && sparam == JJ_PANEL_EDIT_GAIN)
     {
      string gain = ObjectGetString(0, JJ_PANEL_EDIT_GAIN, OBJPROP_TEXT);
      StringReplace(gain, ",", ".");
      double value = StringToDouble(gain);
      if(value > 0.0)
        {
         JJ_ScalpSetProfitTarget(value, g_target_money, true);
         JJ_ScalpSetExitMode(JJ_EXIT_FAST);
        }
      else
         JJ_PanelSetGain(g_target_any ? "ANY" : DoubleToString(g_profit_target, 2));
      JJ_ScalpPanelRefresh(true);
      return;
     }
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;
   int action = JJ_PanelButtonClicked(sparam);
   if(action == JJ_PANEL_ACTION_NONE)
      return;
   if(action == JJ_PANEL_ACTION_BUY || action == JJ_PANEL_ACTION_SELL)
      JJ_ScalpManualTrade(action == JJ_PANEL_ACTION_BUY);
   else if(action == JJ_PANEL_ACTION_RUN)
     {
      JJ_ScalpSetRunning(!g_scalp_running);
      g_scalp_state_text = g_scalp_running ? "started" : "stopped";
     }
   else if(action == JJ_PANEL_ACTION_CLOSE)
      JJ_ScalpCloseAll("CLOSE ALL button");   // one click: closing must be fast
   else if(action == JJ_PANEL_ACTION_LESS || action == JJ_PANEL_ACTION_MORE)
      JJ_ScalpSetManualLot(g_manual_lot + (action == JJ_PANEL_ACTION_MORE ? 1 : -1) *
                           g_scalp_spec.lot_step, true);
   else if(action >= JJ_PANEL_ACTION_GAIN && action < JJ_PANEL_ACTION_GAIN + JJ_PANEL_GAINS)
     {
      double preset = JJ_PANEL_GAIN_VALUE[action - JJ_PANEL_ACTION_GAIN];
      if(preset > 0.0)
         JJ_ScalpSetProfitTarget(preset, g_target_money, true);
      else
         JJ_ScalpSetAnyProfit(true);
      JJ_ScalpSetExitMode(JJ_EXIT_FAST);   // choosing a target means: use it
     }
   else if(action == JJ_PANEL_ACTION_FOLLOW)
      JJ_ScalpFollow();
   else if(action == JJ_PANEL_ACTION_VIEW)
     {
      JJ_PanelSetView(g_panel_view == JJ_PANEL_VIEW_FLOW ? JJ_PANEL_VIEW_TABLES : JJ_PANEL_VIEW_FLOW);
      g_flow_draw_ms = 0;
      if(!JJ_ScalpIsTester())
         GlobalVariableSet(JJ_ScalpManualKey("VIEW"), g_panel_view);
     }
   else if(action == JJ_PANEL_ACTION_SAFE)
      JJ_ScalpToggleSafe();
   else if(action == JJ_PANEL_ACTION_SLOT)
      JJ_ScalpNextSlots();
   else if(action == JJ_PANEL_ACTION_UNIT)
      JJ_ScalpSetProfitTarget(g_profit_target, !g_target_money, true);   // same number, other unit
   else if(action == JJ_PANEL_ACTION_EXIT)
      JJ_ScalpSetExitMode((g_manual_exit + 1) % 6);
   else if(action == JJ_PANEL_ACTION_MIN)
     {
      g_scalp_compact = !g_scalp_compact;
      JJ_PanelSetCompact(g_scalp_compact);
     }
   JJ_ScalpPanelRefresh(true);
  }

//+------------------------------------------------------------------+
//| Main tick entry point                                              |
//+------------------------------------------------------------------+
void JJ_ScalpOnTick(const bool live_trading_enabled)
  {
   if(!g_scalp_ready || live_trading_enabled)
      return;
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick))
      return;

   JJ_QuietTick();
   JJ_StepBegin();
   if(tick.bid > 0.0)
      JJ_ScalpRecordTick(tick);
   JJ_ScalpManagePositions(tick);   // first on every price, also when stopped or blocked
   JJ_StepDone("manage");
   JJ_NewsRefresh(ScalpNewsCurrencies, ScalpNewsIncludeModerate);   // display always
   JJ_StepDone("news");
   JJ_ScalpRefreshStats(tick);
   JJ_StepDone("stats");
   JJ_ScalpRefreshSignal();
   JJ_StepDone("signal");
   JJ_MtfRefresh(_Symbol);
   JJ_StepDone("frames");

   string reason = "";
   g_scalp_block_reason = "";
   bool allowed = JJ_ScalpEntryAllowed(tick, reason);
   JJ_ScalpTryEntry(tick, allowed);
   if(allowed)
      reason = g_scalp_block_reason != "" ? g_scalp_block_reason :
               (JJ_ScalpSignalOnly() ? "scanning, signal to Telegram, no auto order" : "scanning for entry");
   g_scalp_state_text = reason;
   g_scalp_prev_bid = tick.bid;
   JJ_StepDone("entry");
   JJ_ScalpAdvise(tick);
   JJ_StepDone("advise");
   JJ_ScalpDrawTrades(false);
   JJ_StepDone("draw");
   JJ_ScalpPanelRefresh(false);
   JJ_StepDone("panel");
   JJ_ScalpLive();
   JJ_StepDone("live");
   JJ_StepEnd("tick");
  }

#endif
