//+------------------------------------------------------------------+
//| JJ signal advisor: tells the owner BUY / SELL / WAIT on every tick |
//|                                                                    |
//| BUY / SELL NOW only when M5, M15, H1, H4 and D1 all point the same |
//| way. Test Jun 2025 - Dec 2026, one trade at a time, stop 1 x H1    |
//| ATR, target 2R, 0.20 extra cost: +0.15R per trade in the first     |
//| year, +0.11R (+-0.20) on the unseen months, about 41% wins, worst  |
//| losing phase 26R. Promising, NOT proven. The earlier advisor rules |
//| (chasing, and the 3 ATR fade) did not survive the longer test.     |
//|                                                                    |
//| SCALP signal (v2.10), new with every closed M1 candle: 3 M1 ATR or |
//| more away from EMA21 -> trade back, server hours 9-18 only, stop   |
//| 5 M1 ATR, out after 15 minutes. Best of 78 fast checks, but about  |
//| BREAK-EVEN (-0.005R / +0.020R, 0.10 extra cost). Between signals it|
//| explains where price is and which price would trigger it.          |
//|                                                                    |
//| No always-on arrow: a 32-feature model retrained monthly was right |
//| 50.5% of the time on 13 unseen months (5, 15 and 30 minutes), a    |
//| coin flip that loses the spread. Without a signal: NO TRADE NOW.   |
//|                                                                    |
//| Paper score: each NOW signal is followed without money, once with  |
//| the small instant profit and once with a full 1R target, same stop |
//| and real spread (no slippage). It shows which exit pays.           |
//| The advisor never sends an order.                                  |
//+------------------------------------------------------------------+
#ifndef JJ_SCALP_ADVISOR_MQH
#define JJ_SCALP_ADVISOR_MQH

#include "MultiTimeframe.mqh"
#include "KeyLevels.mqh"

#define JJ_TREND_RR         2.0    // target of a trend trade, as tested
#define JJ_TREND_MAX_SECONDS 28800 // 8 hours, as tested
#define JJ_ADV_PAPER_GAP    15     // seconds between paper signals
#define JJ_ADV_PAPER_MAX    JJ_TREND_MAX_SECONDS   // an unresolved paper trade ends here
#define JJ_FADE_STRETCH_ATR  3.0
#define JJ_FADE_EMA_K       (2.0 / 22.0)   // weight of the newest candle in EMA21
#define JJ_FADE_STRONG_ATR   3.5    // tested a little better: +0.011R / +0.052R, not proven
#define JJ_TREND_STOP_ATR    2.0    // LONG stop in H1 ATR (robust.py: stopped half as often as 1.0, no worse result)
#define JJ_FADE_STOP_ATR     8.0
#define JJ_FADE_SECONDS      900
#define JJ_FADE_HOUR_FROM    9      // broker server time
#define JJ_FADE_HOUR_TO      18
#define JJ_FAST_MARKET_ATR  1.5    // H1 ATR away from the last hour's high or low (hightest.py)
#define JJ_MARKET_NONE      -9
#define JJ_MARKET_FALLING   -2     // far below the hour's high
#define JJ_MARKET_DOWN      -1     // M5, M15 and H1 down, calm
#define JJ_MARKET_RANGE      0
#define JJ_MARKET_UP         1
#define JJ_MARKET_RISING     2     // far above the hour's low
#define JJ_MARKET_WILD       3     // far from both
#define JJ_SIGNAL_BARS       15     // M1 bars of the tested plan
#define JJ_SIGNAL_ROWS       3
#define JJ_ADV_PREFIX       "JJA_"

struct JJAdvice
  {
   int    action;       // +2 BUY NOW, 0 wait, -2 SELL NOW
   int    score;
   double entry;
   double bank;         // where the instant profit closes
   double goal;         // 1R, as tested
   double stop;
   string headline;
   string plan;
   string reason;
   double stretch;      // SCALP: distance of the last close from the average in ATR
  };

struct JJPaper
  {
   bool     active;
   int      side;
   double   entry;
   double   bank;
   double   target;     // 1R
   double   stop;
   datetime start;
   bool     bank_done;
   bool     target_done;
  };

JJAdvice g_advice;        // LONG signal (5 timeframes)
JJAdvice g_fast;          // SCALP signal
JJPaper  g_paper;
datetime g_paper_last = 0;
double   g_paper_count[6];   // bank wins, losses, net price | 1R wins, losses, net price
int      g_paper_day = 0;

void JJ_AdviceReset()
  {
   g_fast.action = 0;
   g_fast.score = 0;
   g_fast.entry = 0.0;
   g_fast.bank = 0.0;
   g_fast.goal = 0.0;
   g_fast.stop = 0.0;
   g_fast.stretch = 0.0;
   g_fast.headline = "SCALP  LOADING";
   g_fast.plan = "";
   g_fast.reason = "waiting for prices";
   g_advice.action = 0;
   g_advice.score = 0;
   g_advice.entry = 0.0;
   g_advice.bank = 0.0;
   g_advice.goal = 0.0;
   g_advice.stop = 0.0;
   g_advice.headline = "LOADING";
   g_advice.plan = "";
   g_advice.reason = "waiting for prices";
   g_paper.active = false;
   g_paper_last = 0;
   g_paper_day = 0;
  }

// block = reason why nothing may be opened now ("" = fine)
void JJ_AdviceCompute(const MqlTick &tick, const JJMtf &mtf, const double bank_distance,
                      const string block, const int digits, JJAdvice &a)
  {
   a.action = 0;
   a.score = 0;
   a.entry = 0.0;
   a.plan = "";
   if(!mtf.ready)
     {
      a.headline = "LONG  LOADING";
      a.plan = "reading M5 to D1 history";
      return;
     }
   a.score = mtf.sum * 20;
   a.reason = mtf.text;
   if(MathAbs(mtf.sum) < JJ_MTF_COUNT)
     {
      a.headline = mtf.sum >= 3 ? "LONG  WAIT, mostly up" : (mtf.sum <= -3 ? "LONG  WAIT, mostly down" : "LONG  WAIT");
      a.plan = mtf.text + "   needs all 5";
      return;
     }
   int side = mtf.sum > 0 ? 1 : -1;
   a.entry = side > 0 ? tick.ask : tick.bid;
   a.bank = a.entry + side * bank_distance;
   a.stop = a.entry - side * mtf.atr_h1 * JJ_TREND_STOP_ATR;
   a.goal = a.entry + side * mtf.atr_h1 * JJ_TREND_STOP_ATR * JJ_TREND_RR;
   a.plan = "Stop " + DoubleToString(a.stop, digits) + "   Target " + DoubleToString(a.goal, digits) +
            "  (2R, up to 8 h)";
   if(block != "")
     {
      a.headline = side > 0 ? "LONG  WAIT, up 5/5" : "LONG  WAIT, down 5/5";
      a.plan = "Wait: " + block;
      return;
     }
   a.action = side * 2;
   a.headline = side > 0 ? "LONG  BUY NOW" : "LONG  SELL NOW";
   a.reason = "All 5 agree. Tested: ~50% win, small edge, not proven";
  }

// Distance of the price from the average if this candle closed right now, in ATR. ema and atr are
// from the last closed candle; the EMA moves with the price, so this equals the closed value at the
// close. Display only: entering on the live touch lost in both test periods (livetest.py).
double JJ_LiveStretch(const double price, const double ema, const double atr)
  {
   if(price <= 0.0 || ema <= 0.0 || atr <= 0.0)
      return(0.0);
   return((1.0 - JJ_FADE_EMA_K) * (price - ema) / atr);
  }

// candle close that gives the signal: side +1 = the BUY level below, -1 = the SELL level above
double JJ_FadeTrigger(const double ema, const double atr, const int side)
  {
   return(ema - side * JJ_FADE_STRETCH_ATR * atr / (1.0 - JJ_FADE_EMA_K));
  }

// The EXACT close of the running candle that gives the signal: this candle's own range is part of the
// ATR14 at its close. sum13 = true ranges of the 13 closed candles before it. exact.py: the same answer as
// the signal on 429,809 candles; JJ_FadeTrigger (ATR without this candle) was wrong on 1,711 of them.
double JJ_CloseTrigger(const double ema, const double sum13, const double high, const double low,
                       const double prev_close, const int side)
  {
   double u = JJ_FADE_STRETCH_ATR / (14.0 * (1.0 - JJ_FADE_EMA_K));
   double top = side > 0 ? MathMax(high, prev_close) : MathMax(-low, -prev_close);     // SELL = mirrored BUY
   double floor_price = side > 0 ? MathMin(low, prev_close) : MathMin(-high, -prev_close);
   double price = (side * ema - u * (sum13 + top)) / (1.0 - u);                        // the close makes a new low
   if(price > floor_price)
      price = side * ema - u * (sum13 + top - floor_price);                            // it does not
   return(side * price);
  }

#define JJ_WATCH_NONE      0
#define JJ_WATCH_READY     1      // GET READY was sent
#define JJ_WATCH_TOUCH     2      // the price is past the signal price, the candle is still open
#define JJ_WATCH_SECONDS 600      // a GET READY is answered after this at the latest
#define JJ_WATCH_BLOCKED  50      // closed past but blocked (spike, spread): wait until this second of the next candle

// 1 = YES, -1 = NO, 0 = the candle still decides
int JJ_WatchResult(const int state, const bool signal, const bool new_bar, const bool closed_past,
                   const int age, const int second)
  {
   if(signal)
      return(1);
   if(state == JJ_WATCH_TOUCH)
      return(new_bar && (!closed_past || second >= JJ_WATCH_BLOCKED) ? -1 : 0);
   return(age >= JJ_WATCH_SECONDS ? -1 : 0);
  }

// Where the market is now, from the last hour's high and low. trend = M5 + M15 + H1 (-3 .. +3).
int JJ_MarketState(const double high, const double low, const double price, const double atr_h1, const int trend)
  {
   if(high <= 0.0 || low <= 0.0 || price <= 0.0 || atr_h1 <= 0.0)
      return(JJ_MARKET_NONE);
   bool falling = high - price > JJ_FAST_MARKET_ATR * atr_h1;
   bool rising = price - low > JJ_FAST_MARKET_ATR * atr_h1;
   if(falling && rising)
      return(JJ_MARKET_WILD);
   if(falling)
      return(JJ_MARKET_FALLING);
   if(rising)
      return(JJ_MARKET_RISING);
   return(trend == 3 ? JJ_MARKET_UP : (trend == -3 ? JJ_MARKET_DOWN : JJ_MARKET_RANGE));
  }

// a SCALP trade of this side would stand in the way of a fast move. 18 months of signals: the same
// average as the others, but losses about a fifth bigger. It is a risk rule, not a prediction.
bool JJ_AgainstMarket(const int side, const int state)
  {
   return(state == JJ_MARKET_WILD || (side > 0 && state == JJ_MARKET_FALLING) ||
          (side < 0 && state == JJ_MARKET_RISING));
  }

// BALANCED PLAN for SMART trades (sltp.py, sltp2.py, sltptick.py, 18 months + real ticks).
// The old 1.5 ATR stop was hit in 54% of entries and in 57% of those the price then went a full stop
// size our way within an hour. 5 ATR: 34% and 13%. It removes false stops and cost, it is no edge.
#define JJ_BAL_STOP_ATR     5.0    // stop in M1 ATR, the target is as far away
#define JJ_BAL_LOCK_R       0.7    // at this share of the way the stop moves into profit
#define JJ_BAL_KEEP         0.5    // and keeps this share of the profit

// profit in price the stop should hold, 0 = not yet
double JJ_BalancedKeep(const double gain, const double lock_at)
  {
   return(lock_at > 0.0 && gain >= lock_at - 1e-9 ? JJ_BAL_KEEP * gain : 0.0);
  }

// HOLD or FAST, and a stop that follows the market (holdfast.py .. holdfast6.py, 18 months + real ticks).
// The SIZE of the next hour can be forecast (R2 0.36 against 0.26 with ATR14 alone), the direction cannot.
// A scaled stop earns the same as 5 ATR but is hit equally often in a calm and a hot market (33/35/32%,
// 5 ATR: 39/33/27%). HOLD: only BUY in a deep dip stayed positive in both halves; no SELL did.
// FAST lock: wins 71% instead of 54% on real ticks, with smaller wins. It is NOT more profit on average.
#define JJ_TRAVEL_SHARE     0.58   // stop = this share of the high - low expected in the next hour
#define JJ_STOP_ATR_MIN     3.0
#define JJ_STOP_ATR_MAX     7.5
#define JJ_FAST_LOCK_ATR    1.5    // FAST: from this profit the stop keeps half
#define JJ_HOLD_DIP_ATR     3.0    // HOLD: BUY at least this far under the average
#define JJ_FAST_MINUTES      15    // holdtime.py: 3 of 4 trades that reach the FAST price do it within 16 minutes
#define JJ_HOLD_MINUTES      60    // the deep dip BUY stayed positive in both halves up to this time
#define JJ_LATE_ATR         2.0    // entry this far past the average on our side = late

// expected high - low of the next 60 minutes, 0 = not known (no data for server hours 20-23)
double JJ_Travel60(const double atr14, const double atr60, const double atr1440, const int hour)
  {
   double by_hour[24] = {1.271, 1.215, 1.348, 1.376, 1.287, 1.102, 1.092, 1.238, 1.262, 1.246, 1.254, 1.171,
                         1.166, 1.209, 1.365, 1.508, 1.585, 1.465, 1.307, 1.239, 0.0, 0.0, 0.0, 0.0};
   if(atr14 <= 0.0 || atr60 <= 0.0 || atr1440 <= 0.0 || hour < 0 || hour > 19)
      return(0.0);
   return(MathExp(0.8748 + 0.2463 * MathLog(atr14) + 0.2436 * MathLog(atr60) + 0.4291 * MathLog(atr1440) +
                  by_hour[hour]));
  }

// first stop in M1 ATR for this market
double JJ_ScaledStopAtr(const double atr14, const double travel)
  {
   if(atr14 <= 0.0 || travel <= 0.0)
      return(JJ_BAL_STOP_ATR);
   return(MathMax(JJ_STOP_ATR_MIN, MathMin(JJ_STOP_ATR_MAX, JJ_TRAVEL_SHARE * travel / atr14)));
  }

// stretch = (price - average) in ATR, level = market situation (-1 BAD)
bool JJ_CanHold(const int side, const double stretch, const int level)
  {
   return(side > 0 && stretch <= -JJ_HOLD_DIP_ATR && level >= 0);
  }

string JJ_HoldWhy(const int side, const double stretch, const int level)
  {
   if(JJ_CanHold(side, stretch, level))
      return("deep dip, the only entry where holding stayed positive in tests, not proven");
   if(level < 0)
      return("the market is BAD now");
   if(side * stretch > JJ_LATE_ATR)
      return("late entry, the price already ran " + DoubleToString(side * stretch, 1) + " ATR");
   return(side < 0 ? "no SELL was worth holding in the tests" : "the dip is not deep enough to hold");
  }

// 3 Dec 20:17: BUY sent after the price had fallen 6 USD in 5 minutes. autoproxy.py: with the near stop of a big phone
// lot such a pullback BUY lost 0.12 | 0.25 R, others 0.09 | 0.08 R. With the wide stop it makes no difference.
#define JJ_AGAINST_BARS 5
#define JJ_AGAINST_ATR  0.5
#define JJ_SPIKE_ATR    2.0

bool JJ_PriceAgainst(const int side, const double price, const double before, const double atr)
  {
   if(atr <= 0.0 || before <= 0.0)
      return(true);                                  // not known: no signal
   return(side * (price - before) < -JJ_AGAINST_ATR * atr);
  }

// 4 Dec 08:30: BUY sent after price already jumped +2.5 ATR in 5 minutes -> lost. Do not chase a 5-min vertical spike.
bool JJ_PriceSpiked(const int side, const double price, const double before, const double atr)
  {
   if(atr <= 0.0 || before <= 0.0)
      return(false);
   return(side * (price - before) > JJ_SPIKE_ATR * atr);
  }

// one candle of a signal that was only sent: its stop or its take profit was reached
bool JJ_SignalOver(const int side, const double stop, const double take, const double high, const double low)
  {
   return(side > 0 ? (low <= stop || high >= take) : (high >= stop || low <= take));
  }

// profit in price from which the stop keeps half; a FAST trade never locks later than a HOLD trade
double JJ_LockAt(const double risk, const double atr, const bool hold)
  {
   double normal = JJ_BAL_LOCK_R * risk;
   return(hold || atr <= 0.0 ? normal : MathMin(normal, JJ_FAST_LOCK_ATR * atr));
  }

// same money at risk as the old tight stop: the stop is wider, so the lot is smaller
double JJ_BalancedLot(const double lots, const double old_atr, const double stop_atr, const double step,
                      const double minimum)
  {
   if(step <= 0.0)
      return(lots);
   return(MathMax(MathMin(lots, minimum), MathFloor(lots * MathMin(1.0, old_atr / stop_atr) / step + 1e-6) * step));
  }

// phone orders keep their lot: the stop gets more room only while that stays inside the money left
double JJ_BalancedPhoneStop(const double atr, const double old_atr, const double stop_atr, const double money,
                            const double per_price)
  {
   double room = per_price > 0.0 ? money / per_price : 0.0;
   return(MathMax(atr * old_atr, MathMin(atr * stop_atr, room)));
  }

// Is it worth sitting at the laptop? Measured on 18 months of M1 gold (goodmarket.py, goodnotify.py):
// a tested SCALP BUY signal came within 60 minutes in 30% | 27% of GOOD, 21% | 20% of CAREFUL and
// 11% | 7% of BAD minutes inside the hours. It tells WHEN signals come; it does not make a click win.
#define JJ_SIT_LOADING     9      // BAD
#define JJ_SIT_HOURS       1
#define JJ_SIT_SPREAD      2
#define JJ_SIT_FAST        3
#define JJ_SIT_SPEED       4
#define JJ_SIT_OK          0      // GOOD
#define JJ_SIT_LATE       10      // CAREFUL from here
#define JJ_SIT_QUICK      11
#define JJ_SIT_DEEP       12
#define JJ_SIT_NEWS       13
#define JJ_SIT_HOUR_LAST  15      // last GOOD hour, 16 = CAREFUL
#define JJ_SIT_HOUR_END   17      // BAD from here
#define JJ_SIT_QUICK_PCT 100      // M1 ATR60 / ATR1440 in %
#define JJ_SIT_SPEED_PCT 140
#define JJ_SIT_DEEP_PCT  100      // below the hour's high, in % of the H1 ATR
#define JJ_SIT_STEADY_BARS 10     // minutes before Telegram hears about a change
#define JJ_SIT_NEWS_BEFORE 30     // minutes, caution only, not tested
#define JJ_SIT_NEWS_AFTER  15

// fall / rise = distance from the last hour's high / low in H1 ATR
int JJ_SituationWhy(const int weekday, const int hour, const double speed, const double fall,
                    const double rise, const bool spread_ok, const bool news)
  {
   if(weekday < 1 || weekday > 5 || hour < JJ_FADE_HOUR_FROM || hour >= JJ_SIT_HOUR_END)
      return(JJ_SIT_HOURS);
   if(speed <= 0.0)
      return(JJ_SIT_LOADING);
   if(!spread_ok)
      return(JJ_SIT_SPREAD);
   if(fall > JJ_FAST_MARKET_ATR || rise > JJ_FAST_MARKET_ATR)
      return(JJ_SIT_FAST);
   if(speed * 100.0 >= JJ_SIT_SPEED_PCT)
      return(JJ_SIT_SPEED);
   if(news)
      return(JJ_SIT_NEWS);
   if(hour > JJ_SIT_HOUR_LAST)
      return(JJ_SIT_LATE);
   if(speed * 100.0 >= JJ_SIT_QUICK_PCT)
      return(JJ_SIT_QUICK);
   return(fall * 100.0 > JJ_SIT_DEEP_PCT ? JJ_SIT_DEEP : JJ_SIT_OK);
  }

// 1 = GOOD, 0 = CAREFUL, -1 = BAD
int JJ_SituationLevel(const int why)
  {
   return(why == JJ_SIT_OK ? 1 : (why >= JJ_SIT_LATE ? 0 : -1));
  }

string JJ_SituationName(const int level)
  {
   return(level > 0 ? "GOOD" : (level == 0 ? "CAREFUL" : "BAD"));
  }

string JJ_SituationText(const int why)
  {
   if(why == JJ_SIT_OK)     return("calm, tested hours");
   if(why == JJ_SIT_HOURS)  return("outside tested hours");
   if(why == JJ_SIT_SPREAD) return("spread too wide");
   if(why == JJ_SIT_FAST)   return("fast move");
   if(why == JJ_SIT_SPEED)  return("candles too wild");
   if(why == JJ_SIT_LATE)   return("last hour");
   if(why == JJ_SIT_QUICK)  return("a bit fast");
   if(why == JJ_SIT_DEEP)   return("fell a lot");
   return(why == JJ_SIT_NEWS ? "big news near" : "loading");
  }

// measured share of minutes after which a tested BUY signal came within an hour
int JJ_SituationChance(const int why)
  {
   if(why == JJ_SIT_HOURS || why == JJ_SIT_LOADING)
      return(0);
   int level = JJ_SituationLevel(why);
   return(level > 0 ? 28 : (level == 0 ? 20 : 8));
  }

string JJ_MarketText(const int state)
  {
   if(state == JJ_MARKET_FALLING) return("FALLING");
   if(state == JJ_MARKET_RISING)  return("RISING");
   if(state == JJ_MARKET_WILD)    return("WILD");
   if(state == JJ_MARKET_DOWN)    return("DOWN");
   if(state == JJ_MARKET_UP)      return("UP");
   return(state == JJ_MARKET_RANGE ? "RANGE" : "-");
  }

// Measured on M1 gold, server 09-18, June to December 2026 (ready.py): how often the SCALP signal
// came within 15 minutes, and the median wait, for 0.5 ATR steps of the distance. June 2025 to
// May 2026 gave the same pattern. It says how often a signal comes, not whether it wins.
int JJ_FastBucket(const double stretch)
  {
   double distance = stretch < 0.0 ? -stretch : stretch;
   int bucket = (int)(distance * 2.0);
   return(bucket > 5 ? 5 : bucket);
  }

int JJ_FastChance15(const double stretch)
  {
   int chance[6] = {11, 13, 15, 20, 30, 43};
   return(chance[JJ_FastBucket(stretch)]);
  }

int JJ_FastWaitMinutes(const double stretch)
  {
   int minutes[6] = {64, 63, 62, 60, 44, 26};
   return(minutes[JJ_FastBucket(stretch)]);
  }

// the same for BUY signals alone, with the fast-market rule (buywait.py, June to December 2026, about
// 2.7 signals a day); 0 = above the average, then 0.5 ATR steps below it
int JJ_BuyBucket(const double stretch)
  {
   if(stretch >= 0.0)
      return(0);
   int bucket = 1 + (int)(-stretch * 2.0);
   return(bucket > 6 ? 6 : bucket);
  }

int JJ_BuyChance15(const double stretch)
  {
   int chance[7] = {2, 5, 7, 10, 14, 22, 35};
   return(chance[JJ_BuyBucket(stretch)]);
  }

int JJ_BuyWaitMinutes(const double stretch)
  {
   int minutes[7] = {217, 190, 188, 178, 179, 143, 103};
   return(minutes[JJ_BuyBucket(stretch)]);
  }

// seconds until the tested signal hours open, 0 = open now (weekday 0 = Sunday, holidays not known)
int JJ_SecondsToSession(const int weekday, const int second_of_day)
  {
   int from = JJ_FADE_HOUR_FROM * 3600;
   bool workday = weekday >= 1 && weekday <= 5;
   if(workday && second_of_day >= from && second_of_day < JJ_FADE_HOUR_TO * 3600)
      return(0);
   if(workday && second_of_day < from)
      return(from - second_of_day);
   int days = 1;
   while((weekday + days) % 7 == 0 || (weekday + days) % 7 == 6)
      days++;
   return(days * 86400 + from - second_of_day);
  }

// -1 slow, 0 normal, +1 fast, -2 not known yet
int JJ_SpeedClass(const double ratio)
  {
   if(ratio <= 0.0)
      return(-2);
   return(ratio < 0.7 ? -1 : (ratio > 1.4 ? 1 : 0));
  }

// fast signal: last closed M1 candle, explained in plain words
void JJ_FastCompute(const MqlTick &tick, const double last_close, const double last_body_atr,
                    const double ema, const double atr, const double stop_atr, const JJMtf &mtf, const string block,
                    const int digits, JJAdvice &a)
  {
   a.action = 0;
   a.score = 0;
   a.plan = "";
   if(atr <= 0.0 || ema <= 0.0 || last_close <= 0.0)
     {
      a.headline = "SCALP  LOADING";
      a.reason = "reading M1 history";
      return;
     }
   double stretch = (last_close - ema) / atr;
   a.stretch = stretch;
   int side = stretch > 0.0 ? -1 : 1;             // trade back toward the average
   a.entry = side > 0 ? tick.ask : tick.bid;
   a.stop = a.entry - side * atr * stop_atr;
   a.goal = a.entry + side * atr * stop_atr;
   a.score = (int)MathRound(MathMin(100.0, MathAbs(stretch) / JJ_FADE_STRETCH_ATR * 100.0));
   string where = DoubleToString(MathAbs(stretch), 1) + " ATR " + (stretch > 0.0 ? "above" : "below") +
                  " average";
   string candle = last_body_atr > 0.2 ? "candle up" : (last_body_atr < -0.2 ? "candle down" : "candle flat");
   MqlDateTime clock;
   TimeToStruct(tick.time, clock);
   bool hours = clock.hour >= JJ_FADE_HOUR_FROM && clock.hour < JJ_FADE_HOUR_TO;
   bool setup = MathAbs(stretch) >= JJ_FADE_STRETCH_ATR;
   if(setup && hours && block == "")
     {
      a.action = side * 2;
      a.headline = side > 0 ? "SCALP  BUY NOW" : "SCALP  SELL NOW";
      if(MathAbs(stretch) >= JJ_FADE_STRONG_ATR)
         a.headline += " +";                      // strong
      a.plan = "Stop " + DoubleToString(a.stop, digits) + "   out after 15 min";
      a.reason = where + ", often returns. " +
                 (string)(side > 0 ? "Won ~60% in tests" : "Tested: break-even");
      return;
     }
   a.headline = "WAIT";
   if(hours && !setup && a.score >= 50)
      a.headline = side > 0 ? "WAIT   next: BUY" : "WAIT   next: SELL";
   a.plan = "Buy near " + DoubleToString(JJ_FadeTrigger(ema, atr, 1), digits) +
            "   Sell near " + DoubleToString(JJ_FadeTrigger(ema, atr, -1), digits);
   if(!hours)
      a.reason = "Only tested 09-18 server time, now " + IntegerToString(clock.hour) + "h. " + where;
   else if(setup)
      a.reason = "Wait: " + block;
   else
      a.reason = where + ", needs " + DoubleToString(JJ_FADE_STRETCH_ATR, 1) + ", " + candle +
                 (mtf.ready ? ", M5" + (mtf.trend[0] > 0 ? "+" : (mtf.trend[0] < 0 ? "-" : "0")) +
                  " M15" + (mtf.trend[1] > 0 ? "+" : (mtf.trend[1] < 0 ? "-" : "0")) : "");
  }

//--- today's SCALP signals with their result -----------------------------------
// Rebuilt from M1 history, so a restart cannot lose or change it. Tested plan: entry at the next
// open, stop 5 ATR, target 1R, out after 15 minutes, spread paid. No orders.
struct JJSignalRow
  {
   datetime time;
   int      side;
   double   entry;
   int      state;       // 0 running, 1 won, 2 lost, 3 not given (against a fast market)
   double   profit;      // price, after spread
  };

struct JJSignalLog
  {
   JJSignalRow row[JJ_SIGNAL_ROWS];   // newest first
   int         total;
   int         won;
   int         lost;
   int         skipped;               // not given
   double      profit;                // finished signals
  };
JJSignalLog g_signal_log;

// done = the 15 minutes are over; a bar that touches both counts as the stop
int JJ_SignalOutcome(const int side, const double entry, const double risk, const double spread,
                     const double &high[], const double &low[], const double &close[],
                     const int first, const int last, const bool done, double &profit)
  {
   for(int i = first; i <= last; i++)
     {
      double worst = side > 0 ? low[i] - entry : entry - high[i];
      double best = side > 0 ? high[i] - entry : entry - low[i];
      if(worst <= -risk)
        {
         profit = -risk - spread;
         return(2);
        }
      if(best >= risk)
        {
         profit = risk - spread;
         return(1);
        }
     }
   profit = side * (close[last] - entry) - spread;
   if(!done)
      return(0);
   return(profit > 0.0 ? 1 : 2);
  }

bool JJ_SignalLogBuild(const string symbol, const int ema_handle, const int atr_handle,
                       const datetime day_start, const int market_bars, const bool sells)
  {
   int bars = (int)MathMin(1440, Bars(symbol, PERIOD_M1, day_start, TimeCurrent() + 60) + 1);
   if(bars < 3)
      return(false);
   MqlRates rates[];
   double ema[], atr[], high[], low[], close[];
   if(CopyRates(symbol, PERIOD_M1, 0, bars, rates) != bars || CopyBuffer(ema_handle, 0, 0, bars, ema) != bars ||
      CopyBuffer(atr_handle, 0, 0, bars, atr) != bars)
      return(false);
   ArrayResize(high, bars);
   ArrayResize(low, bars);
   ArrayResize(close, bars);
   for(int i = 0; i < bars; i++)
     {
      high[i] = rates[i].high;
      low[i] = rates[i].low;
      close[i] = rates[i].close;
     }
   JJSignalLog log;
   log.total = 0;
   log.won = 0;
   log.lost = 0;
   log.skipped = 0;
   log.profit = 0.0;
   double point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   for(int i = 1; i <= bars - 2; i++)                 // closed bars; bar i + 1 is the entry bar
     {
      if(rates[i + 1].time < day_start || atr[i] <= 0.0 || atr[i - 1] <= 0.0)
         continue;
      MqlDateTime clock;
      TimeToStruct(rates[i + 1].time, clock);
      double stretch = (close[i] - ema[i]) / atr[i];
      bool before = MathAbs((close[i - 1] - ema[i - 1]) / atr[i - 1]) >= JJ_FADE_STRETCH_ATR &&
                    clock.hour * 60 + clock.min > JJ_FADE_HOUR_FROM * 60;
      if(MathAbs(stretch) < JJ_FADE_STRETCH_ATR || before || clock.hour < JJ_FADE_HOUR_FROM ||
         clock.hour >= JJ_FADE_HOUR_TO)
         continue;
      for(int r = JJ_SIGNAL_ROWS - 1; r > 0; r--)
         log.row[r] = log.row[r - 1];
      int last = (int)MathMin(i + JJ_SIGNAL_BARS, bars - 1);
      log.row[0].time = rates[i + 1].time;
      log.row[0].side = stretch > 0.0 ? -1 : 1;
      log.row[0].entry = rates[i + 1].open;
      log.row[0].state = JJ_SignalOutcome(log.row[0].side, log.row[0].entry, atr[i] * JJ_FADE_STOP_ATR,
                                          MathMax(0.10, rates[i + 1].spread * point), high, low, close,
                                          i + 1, last, i + JJ_SIGNAL_BARS <= bars - 2, log.row[0].profit);
      // the same market check as the live signal, with the H1 ATR known at that moment
      double h1[1];
      int h1_bar = iBarShift(symbol, PERIOD_H1, rates[i + 1].time) + 1;
      if(market_bars > 0 && i + 1 >= market_bars && CopyBuffer(g_mtf_atr, 0, h1_bar, 1, h1) == 1)
        {
         double top = 0.0;
         double floor_price = 0.0;
         for(int b = i + 1 - market_bars; b <= i; b++)
           {
            top = MathMax(top, high[b]);
            floor_price = floor_price <= 0.0 ? low[b] : MathMin(floor_price, low[b]);
           }
         if(JJ_AgainstMarket(log.row[0].side, JJ_MarketState(top, floor_price, close[i], h1[0], 0)))
            log.row[0].state = 3;
        }
      if((log.row[0].side < 0 && !sells))
         log.row[0].state = 3;
      log.total++;
      if(log.row[0].state == 3)
         log.skipped++;
      if(log.row[0].state == 1)
         log.won++;
      if(log.row[0].state == 2)
         log.lost++;
      if(log.row[0].state == 1 || log.row[0].state == 2)
         log.profit += log.row[0].profit;
     }
   g_signal_log = log;
   return(true);
  }

//--- paper score (no orders) ---------------------------------------------------
string JJ_PaperKey(const string symbol, const int index)
  {
   return("JJA_PAPER3_" + symbol + "_" + IntegerToString(index));
  }

void JJ_PaperSave(const string symbol)
  {
   if(MQLInfoInteger(MQL_TESTER) != 0 || g_paper_day == 0)
      return;   // nothing loaded yet: do not overwrite today's saved score
   GlobalVariableSet(JJ_PaperKey(symbol, 6), g_paper_day);
   for(int i = 0; i < 6; i++)
      GlobalVariableSet(JJ_PaperKey(symbol, i), g_paper_count[i]);
  }

// the target changed: old results belong to another exit
void JJ_PaperRestart(const string symbol)
  {
   for(int i = 0; i < 6; i++)
      g_paper_count[i] = 0.0;
   g_paper.active = false;
   JJ_PaperSave(symbol);
  }

void JJ_PaperCheckDay(const string symbol, const datetime now)
  {
   int day = (int)(now / 86400);
   if(day == g_paper_day)
      return;
   bool restore = g_paper_day == 0 && MQLInfoInteger(MQL_TESTER) == 0 &&
                  GlobalVariableCheck(JJ_PaperKey(symbol, 6)) &&
                  (int)GlobalVariableGet(JJ_PaperKey(symbol, 6)) == day;
   for(int i = 0; i < 6; i++)
      g_paper_count[i] = restore ? GlobalVariableGet(JJ_PaperKey(symbol, i)) : 0.0;
   g_paper_day = day;
  }

void JJ_PaperBook(const int first, const double result)
  {
   if(result >= 0.0)
      g_paper_count[first]++;
   else
      g_paper_count[first + 1]++;
   g_paper_count[first + 2] += result;
  }

void JJ_PaperUpdate(const string symbol, const MqlTick &tick)
  {
   datetime now = tick.time;
   JJ_PaperCheckDay(symbol, now);
   if(g_paper.active)
     {
      double exit_price = g_paper.side > 0 ? tick.bid : tick.ask;   // real spread is paid
      double moved = g_paper.side * (exit_price - g_paper.entry);
      bool stopped = g_paper.side * (exit_price - g_paper.stop) <= 0.0;
      bool timeout = now - g_paper.start >= JJ_ADV_PAPER_MAX;
      if(!g_paper.bank_done &&
         (stopped || timeout || g_paper.side * (exit_price - g_paper.bank) >= 0.0))
        {
         // a take profit fills at its price, a stop at the market
         bool hit = !stopped && g_paper.side * (exit_price - g_paper.bank) >= 0.0;
         JJ_PaperBook(0, hit ? MathAbs(g_paper.bank - g_paper.entry) : moved);
         g_paper.bank_done = true;
        }
      if(!g_paper.target_done &&
         (stopped || timeout || g_paper.side * (exit_price - g_paper.target) >= 0.0))
        {
         bool hit = !stopped && g_paper.side * (exit_price - g_paper.target) >= 0.0;
         JJ_PaperBook(3, hit ? MathAbs(g_paper.target - g_paper.entry) : moved);
         g_paper.target_done = true;
        }
      if(g_paper.bank_done && g_paper.target_done)
        {
         g_paper.active = false;
         g_paper_last = now;
         JJ_PaperSave(symbol);
        }
      return;
     }
   if(MathAbs(g_advice.action) != 2 || now - g_paper_last < JJ_ADV_PAPER_GAP)
      return;
   g_paper.active = true;
   g_paper.side = g_advice.action > 0 ? 1 : -1;
   g_paper.entry = g_advice.entry;
   g_paper.bank = g_advice.bank;
   g_paper.target = g_advice.goal;
   g_paper.stop = g_advice.stop;
   g_paper.start = now;
   g_paper.bank_done = false;
   g_paper.target_done = false;
  }

// money_per_price = account money for a 1.00 price move at the owner's lot size
string JJ_PaperText(const double money_per_price)
  {
   if(g_paper_count[0] + g_paper_count[1] < 1.0)
      return("Paper test today: no finished signal yet");
   return("Paper 0.01 lot: small " + DoubleToString(g_paper_count[0], 0) + "W/" +
          DoubleToString(g_paper_count[1], 0) + "L " +
          DoubleToString(g_paper_count[2] * money_per_price, 2) + " | 2R " +
          DoubleToString(g_paper_count[3], 0) + "W/" + DoubleToString(g_paper_count[4], 0) + "L " +
          DoubleToString(g_paper_count[5] * money_per_price, 2));
  }

//--- goal lines on the chart ------------------------------------------------------
bool g_adv_drawn = true;              // leftovers of an earlier start are removed once

void JJ_AdviceDraw(const JJAdvice &a, const bool visible, const int digits)
  {
   if(g_adv_drawn)
      ObjectsDeleteAll(0, JJ_ADV_PREFIX);   // waits for the chart, so only when something is there
   g_adv_drawn = false;
   if(!visible || MathAbs(a.action) != 2)
      return;
   int bar = PeriodSeconds(PERIOD_CURRENT);
   datetime now_bar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(bar <= 0 || now_bar == 0)
      return;
   datetime from = now_bar - 3 * bar;
   datetime to = now_bar + 8 * bar;
   bool buy = a.action > 0;
   g_adv_drawn = true;
   JJ_KlLine(JJ_ADV_PREFIX + "goal", from, to, a.goal, JJ_KL_CLR_BUY, STYLE_SOLID, 2);
   JJ_KlText(JJ_ADV_PREFIX + "goal_t", from, a.goal,
             (buy ? "BUY goal " : "SELL goal ") + DoubleToString(a.goal, digits),
             JJ_KL_CLR_BUY, buy ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
   JJ_KlLine(JJ_ADV_PREFIX + "stop", from, to, a.stop, JJ_KL_CLR_SELL, STYLE_SOLID, 2);
   JJ_KlText(JJ_ADV_PREFIX + "stop_t", from, a.stop, "stop " + DoubleToString(a.stop, digits),
             JJ_KL_CLR_SELL, buy ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
  }

#endif
