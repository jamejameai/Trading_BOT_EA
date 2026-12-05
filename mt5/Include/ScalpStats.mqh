//+------------------------------------------------------------------+
//| JJ scalper statistics + activity log                               |
//|                                                                    |
//| Results are counted per POSITION (all partial closes summed), from |
//| broker deal history, so they survive restarts and match the        |
//| account statement. A position belongs to the scalper when its      |
//| opening deal carries the scalper magic number; closing deals are   |
//| matched by position id (SL/TP deals may carry no magic).           |
//|                                                                    |
//| Learning memory (also from history, so it survives restarts):      |
//|   context buckets = setup x side x session (ASIA/LONDON/NY/OTHER)  |
//|   recent failures = entry price + side of losing trades, so the    |
//|                     bot does not repeat the same losing entry      |
//+------------------------------------------------------------------+
#ifndef JJ_SCALP_STATS_MQH
#define JJ_SCALP_STATS_MQH

#include <Generic/HashMap.mqh>
#include "SmcAnalysis.mqh"

#define JJ_SETUP_COUNT    8
#define JJ_SETUP_SWEEP    0
#define JJ_SETUP_FVG      1
#define JJ_SETUP_BREAKOUT 2
#define JJ_SETUP_ZONE_TAP 3
#define JJ_SETUP_PULLBACK 4
#define JJ_SETUP_SCALP    7      // buttons in SCALP mode (5 ATR stop, 15 minutes)
#define JJ_SETUP_TREND    6      // buttons in TREND mode (H1 stop, 2R target)
#define JJ_SETUP_MANUAL   5      // BUY / SELL buttons: counted in results, never in bot learning
#define JJ_STATS_DAYS     30
#define JJ_LOG_SIZE       6
#define JJ_CONTEXT_COUNT  (JJ_SETUP_COUNT * 2 * JJ_SMC_SESSION_COUNT)
#define JJ_FAIL_MAX       12
#define JJ_HIST_ROWS      10
#define JJ_HIST_CLOSED    0      // by hand, CLOSE ALL or a bot rule
#define JJ_HIST_STOP      1      // stop loss
#define JJ_HIST_LOCK      2      // stop that already held a profit
#define JJ_HIST_TARGET    3
#define JJ_HIST_MIXED     4

string JJ_SETUP_CODE[JJ_SETUP_COUNT] = {"SW", "FV", "BO", "ZT", "PB", "MN", "TR", "SC"};
string JJ_SETUP_NAME[JJ_SETUP_COUNT] = {"Liquidity sweep", "FVG retest", "Breakout",
                                        "Level/FVG tap", "EMA pullback", "Manual", "Trend 2R", "Scalp 15 min"};

// setup x side x session -> one learning bucket
int JJ_ContextIndex(const int setup, const int side, const int session)
  {
   if(setup < 0 || setup >= JJ_SETUP_COUNT || session < 0 || session >= JJ_SMC_SESSION_COUNT)
      return(-1);
   return((setup * 2 + (side > 0 ? 0 : 1)) * JJ_SMC_SESSION_COUNT + session);
  }

string JJ_ContextName(const int index)
  {
   int session = index % JJ_SMC_SESSION_COUNT;
   int side_setup = index / JJ_SMC_SESSION_COUNT;
   int setup = side_setup / 2;
   bool buy = side_setup % 2 == 0;
   return(JJ_SETUP_CODE[setup] + (buy ? " BUY " : " SELL ") + JJ_SMC_SESSION_CODE[session]);
  }

struct JJStatBucket
  {
   int    trades;
   int    wins;
   int    losses;
   double net;
   double gross_win;
   double gross_loss;
  };

// the owner's button and phone trades, grouped when they overlap in time; index 0 = BUY, 1 = SELL
struct JJManualGroups
  {
   double   net[2];
   datetime last[2];       // last close of the group
   datetime before[2];     // last losing group before this one
   datetime loss[2];       // close time of the newest losing group, 0 = none
   int      count[2];      // orders in the group
   int      lose_before[2];
   int      lose_row[2];   // losing groups in a row on this side
   double   today_net[2];  // the part of the group that closed today
   int      today_count[2];
   double   day[2];        // today: 0 = one order at a time, 1 = several at once
   int      day_orders[2];
  };

// one line of the panel's trade history: orders that overlapped are one line
struct JJHistoryRow
  {
   int      side;
   int      orders;
   double   lots;
   double   entry;         // average price
   double   exit;          // average price
   double   net;
   datetime opened;
   datetime closed;
   int      how;
  };

struct JJHistory
  {
   JJHistoryRow row[JJ_HIST_ROWS];   // newest first
   int          count;
  };

// call in closing order
void JJ_HistoryAdd(JJHistory &h, const int side, const double lots, const double entry,
                   const double exit, const double net, const datetime opened,
                   const datetime closed, const int how)
  {
   if(h.count > 0 && h.row[0].side == side && opened <= h.row[0].closed)
     {
      double all = h.row[0].lots + lots;
      if(all > 0.0)
        {
         h.row[0].entry = (h.row[0].entry * h.row[0].lots + entry * lots) / all;
         h.row[0].exit = (h.row[0].exit * h.row[0].lots + exit * lots) / all;
        }
      h.row[0].lots = all;
      h.row[0].net += net;
      h.row[0].orders++;
      h.row[0].closed = closed;
      if(h.row[0].how != how)
         h.row[0].how = JJ_HIST_MIXED;
      return;
     }
   for(int i = JJ_HIST_ROWS - 1; i > 0; i--)
      h.row[i] = h.row[i - 1];
   h.row[0].side = side;
   h.row[0].orders = 1;
   h.row[0].lots = lots;
   h.row[0].entry = entry;
   h.row[0].exit = exit;
   h.row[0].net = net;
   h.row[0].opened = opened;
   h.row[0].closed = closed;
   h.row[0].how = how;
   h.count = MathMin(h.count + 1, JJ_HIST_ROWS);
  }

// call in closing order
void JJ_ManualGroupAdd(JJManualGroups &g, const int side, const datetime opened,
                       const datetime closed, const double net, const bool today)
  {
   int s = side > 0 ? 0 : 1;
   if(opened > g.last[s])
     {
      g.count[s] = 0;
      g.today_net[s] = 0.0;
      g.today_count[s] = 0;
      g.net[s] = 0.0;
      g.before[s] = g.loss[s];
      g.lose_before[s] = g.lose_row[s];
     }
   g.net[s] += net;
   g.last[s] = closed;
   g.loss[s] = g.net[s] < 0.0 ? closed : g.before[s];
   g.lose_row[s] = g.net[s] < 0.0 ? g.lose_before[s] + 1 : 0;
   // a second order turns "one at a time" into "several at once"
   int kind = g.count[s] > 1 ? 1 : 0;
   g.day[kind] -= g.today_net[s];
   g.day_orders[kind] -= g.today_count[s];
   g.count[s]++;
   if(today)
     {
      g.today_net[s] += net;
      g.today_count[s]++;
     }
   kind = g.count[s] > 1 ? 1 : 0;
   g.day[kind] += g.today_net[s];
   g.day_orders[kind] += g.today_count[s];
  }

#define JJ_LEARN_LOSING_GROUPS 2     // losing ideas in a row on one side
#define JJ_LEARN_BURST 4             // orders at once
#define JJ_LEARN_LOSS_PERCENT 2      // of the account in one idea

// mistake of the newest idea on a side: 0 none, 1 repeated losses, 2 losing burst, 3 one big loss
// (2 Dec 2026: most of the manual loss came after the first of these, see mistakes.py)
int JJ_LearnReason(const int lose_row, const int orders, const double net, const double equity)
  {
   if(net >= 0.0)
      return(0);
   if(lose_row >= JJ_LEARN_LOSING_GROUPS)
      return(1);
   if(orders >= JJ_LEARN_BURST)
      return(2);
   return(equity > 0.0 && -net > equity * JJ_LEARN_LOSS_PERCENT / 100.0 ? 3 : 0);
  }

struct JJStatsSnapshot
  {
   JJStatBucket today;
   JJStatBucket week;
   JJStatBucket month;
   JJStatBucket setup[JJ_SETUP_COUNT];
   int          loss_streak;        // consecutive losing positions, most recent
   int          max_loss_streak;    // worst run in 30 days
   datetime     last_loss_time;
   int          window_entries;     // entries in the last 300 s
   int          today_entries;
   JJStatBucket context[JJ_CONTEXT_COUNT];
   int          fail_count;         // losing trades inside the failure window, newest first
   double       fail_price[JJ_FAIL_MAX];
   int          fail_side[JJ_FAIL_MAX];
   datetime     fail_time[JJ_FAIL_MAX];
   int          setup_streak[JJ_SETUP_COUNT];     // consecutive losses per setup (newest)
   datetime     setup_last_loss[JJ_SETUP_COUNT];
   JJManualGroups manual;
   JJHistory    history;
  };

JJStatsSnapshot g_stats;
bool g_stats_phone = false;      // count trades opened in the MT5 phone app as manual trades

bool JJ_StatsPhoneDeal(const ulong deal)
  {
   return(g_stats_phone && HistoryDealGetInteger(deal, DEAL_MAGIC) == 0 &&
          (ENUM_DEAL_REASON)HistoryDealGetInteger(deal, DEAL_REASON) == DEAL_REASON_MOBILE);
  }

string   g_log_text[JJ_LOG_SIZE];
color    g_log_color[JJ_LOG_SIZE];
int      g_log_count = 0;

void JJ_StatsBucketReset(JJStatBucket &b)
  {
   b.trades = 0;
   b.wins = 0;
   b.losses = 0;
   b.net = 0.0;
   b.gross_win = 0.0;
   b.gross_loss = 0.0;
  }

void JJ_StatsBucketAdd(JJStatBucket &b, const double net)
  {
   b.trades++;
   b.net += net;
   if(net >= 0.0)
     {
      b.wins++;
      b.gross_win += net;
     }
   else
     {
      b.losses++;
      b.gross_loss += -net;
     }
  }

double JJ_StatsWinRate(const JJStatBucket &b)
  {
   return(b.trades > 0 ? 100.0 * b.wins / b.trades : 0.0);
  }

// win rate in % at which this average win and loss give zero, -1 = not known yet
double JJ_StatsNeededWin(const JJStatBucket &b)
  {
   if(b.wins <= 0 || b.losses <= 0 || b.gross_win <= 0.0 || b.gross_loss <= 0.0)
      return(-1.0);
   double win = b.gross_win / b.wins;
   double loss = b.gross_loss / b.losses;
   return(100.0 * loss / (win + loss));
  }

double JJ_StatsProfitFactor(const JJStatBucket &b)
  {
   if(b.gross_loss > 0.0)
      return(b.gross_win / b.gross_loss);
   return(b.gross_win > 0.0 ? 99.0 : 0.0);
  }

int JJ_SetupIndexFromComment(const string comment)
  {
   int at = StringFind(comment, "s=");
   if(at < 0)
      return(-1);
   string code = StringSubstr(comment, at + 2, 2);
   for(int i = 0; i < JJ_SETUP_COUNT; i++)
      if(JJ_SETUP_CODE[i] == code)
         return(i);
   return(-1);
  }

void JJ_StatsRefresh(const long magic, const string symbol,
                     const datetime now, const datetime day_start,
                     const int server_minus_utc, const int fail_window_seconds)
  {
   for(int i = 0; i < JJ_CONTEXT_COUNT; i++)
      JJ_StatsBucketReset(g_stats.context[i]);
   g_stats.fail_count = 0;
   for(int i = 0; i < 2; i++)
     {
      g_stats.manual.net[i] = 0.0;
      g_stats.manual.last[i] = 0;
      g_stats.manual.before[i] = 0;
      g_stats.manual.loss[i] = 0;
      g_stats.manual.count[i] = 0;
      g_stats.manual.lose_before[i] = 0;
      g_stats.manual.lose_row[i] = 0;
      g_stats.manual.today_net[i] = 0.0;
      g_stats.manual.today_count[i] = 0;
      g_stats.manual.day[i] = 0.0;
      g_stats.manual.day_orders[i] = 0;
     }
   g_stats.history.count = 0;
   JJ_StatsBucketReset(g_stats.today);
   JJ_StatsBucketReset(g_stats.week);
   JJ_StatsBucketReset(g_stats.month);
   for(int i = 0; i < JJ_SETUP_COUNT; i++)
     {
      JJ_StatsBucketReset(g_stats.setup[i]);
      g_stats.setup_streak[i] = 0;
      g_stats.setup_last_loss[i] = 0;
     }
   g_stats.loss_streak = 0;
   g_stats.max_loss_streak = 0;
   g_stats.last_loss_time = 0;
   g_stats.window_entries = 0;
   g_stats.today_entries = 0;

   if(!HistorySelect(now - JJ_STATS_DAYS * 86400, now + 60))
      return;
   int total = HistoryDealsTotal();

   CHashMap<ulong, int> index_of;
   ulong    pos_id[];
   double   pos_net[];
   datetime pos_close[];
   datetime pos_open[];
   double   pos_lots[];
   double   pos_out_lots[];
   double   pos_out_value[];
   int      pos_how[];
   int      pos_setup[];
   ulong    pos_last_deal[];
   int      pos_side[];
   int      pos_session[];
   double   pos_price[];

   // pass 1: aggregate per position
   for(int d = 0; d < total; d++)
     {
      ulong deal = HistoryDealGetTicket(d);
      if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != symbol)
         continue;
      ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(deal, DEAL_ENTRY);
      ulong position = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      datetime when = (datetime)HistoryDealGetInteger(deal, DEAL_TIME);
      double net = HistoryDealGetDouble(deal, DEAL_PROFIT) +
                   HistoryDealGetDouble(deal, DEAL_COMMISSION) +
                   HistoryDealGetDouble(deal, DEAL_SWAP);
      int k = -1;
      if(entry == DEAL_ENTRY_IN)
        {
         if(HistoryDealGetInteger(deal, DEAL_MAGIC) != magic && !JJ_StatsPhoneDeal(deal))
            continue;
         if(!index_of.TryGetValue(position, k))
           {
            k = ArraySize(pos_id);
            ArrayResize(pos_id, k + 1);
            ArrayResize(pos_net, k + 1);
            ArrayResize(pos_close, k + 1);
            ArrayResize(pos_open, k + 1);
            pos_open[k] = when;
            ArrayResize(pos_lots, k + 1);
            ArrayResize(pos_out_lots, k + 1);
            ArrayResize(pos_out_value, k + 1);
            ArrayResize(pos_how, k + 1);
            pos_lots[k] = 0.0;
            pos_out_lots[k] = 0.0;
            pos_out_value[k] = 0.0;
            pos_how[k] = JJ_HIST_CLOSED;
            ArrayResize(pos_setup, k + 1);
            ArrayResize(pos_last_deal, k + 1);
            ArrayResize(pos_side, k + 1);
            ArrayResize(pos_session, k + 1);
            ArrayResize(pos_price, k + 1);
            pos_id[k] = position;
            pos_side[k] = (ENUM_DEAL_TYPE)HistoryDealGetInteger(deal, DEAL_TYPE) ==
                          DEAL_TYPE_BUY ? 1 : -1;
            pos_session[k] = JJ_SmcSessionIndex(when - server_minus_utc);
            pos_price[k] = HistoryDealGetDouble(deal, DEAL_PRICE);
            pos_net[k] = 0.0;
            pos_close[k] = 0;
            pos_last_deal[k] = 0;
            index_of.Add(position, k);
           }
         pos_setup[k] = JJ_StatsPhoneDeal(deal) ? JJ_SETUP_MANUAL :
                        JJ_SetupIndexFromComment(HistoryDealGetString(deal, DEAL_COMMENT));
         pos_net[k] += net;   // entry commission
         pos_lots[k] += HistoryDealGetDouble(deal, DEAL_VOLUME);
         if(now - when < 300)
            g_stats.window_entries++;
         if(when >= day_start)
            g_stats.today_entries++;
         continue;
        }
      if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY)
         continue;
      if(!index_of.TryGetValue(position, k))
         continue;
      pos_net[k] += net;
      pos_out_lots[k] += HistoryDealGetDouble(deal, DEAL_VOLUME);
      pos_out_value[k] += HistoryDealGetDouble(deal, DEAL_VOLUME) * HistoryDealGetDouble(deal, DEAL_PRICE);
      ENUM_DEAL_REASON why = (ENUM_DEAL_REASON)HistoryDealGetInteger(deal, DEAL_REASON);
      pos_how[k] = why == DEAL_REASON_TP ? JJ_HIST_TARGET :
                   (why == DEAL_REASON_SL ? (net >= 0.0 ? JJ_HIST_LOCK : JJ_HIST_STOP) : JJ_HIST_CLOSED);
      pos_close[k] = when;
      pos_last_deal[k] = deal;
     }

   // positions still open are not finished results
   for(int p = PositionsTotal() - 1; p >= 0; p--)
     {
      if(PositionGetTicket(p) == 0)
         continue;
      int k = -1;
      if(index_of.TryGetValue((ulong)PositionGetInteger(POSITION_IDENTIFIER), k))
         pos_last_deal[k] = 0;
     }

   // pass 2: finished positions in the order they closed
   int run = 0;
   for(int d = 0; d < total; d++)
     {
      ulong deal = HistoryDealGetTicket(d);
      if(deal == 0)
         continue;
      int k = -1;
      if(!index_of.TryGetValue((ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID), k))
         continue;
      if(pos_last_deal[k] != deal)
         continue;
      double net = pos_net[k];
      datetime closed = pos_close[k];
      JJ_StatsBucketAdd(g_stats.month, net);
      if(pos_out_lots[k] > 0.0)
         JJ_HistoryAdd(g_stats.history, pos_side[k], pos_lots[k], pos_price[k],
                       pos_out_value[k] / pos_out_lots[k], net, pos_open[k], closed, pos_how[k]);
      if(now - closed < 7 * 86400)
         JJ_StatsBucketAdd(g_stats.week, net);
      if(closed >= day_start)
         JJ_StatsBucketAdd(g_stats.today, net);
      if(pos_setup[k] >= 0)
        {
         JJ_StatsBucketAdd(g_stats.setup[pos_setup[k]], net);
         if(net < 0.0)
           {
            g_stats.setup_streak[pos_setup[k]]++;
            g_stats.setup_last_loss[pos_setup[k]] = closed;
           }
         else
            g_stats.setup_streak[pos_setup[k]] = 0;
        }
      // the owner's own trades must not change how strict the bot is
      if(pos_setup[k] >= JJ_SETUP_MANUAL)
        {
         JJ_ManualGroupAdd(g_stats.manual, pos_side[k], pos_open[k], closed, net,
                           closed >= day_start);
         continue;
        }
      int context = JJ_ContextIndex(pos_setup[k], pos_side[k], pos_session[k]);
      if(context >= 0)
         JJ_StatsBucketAdd(g_stats.context[context], net);
      // remember where recent losers were entered (newest first)
      if(net < 0.0 && now - closed < fail_window_seconds && pos_price[k] > 0.0)
        {
         for(int f = MathMin(g_stats.fail_count, JJ_FAIL_MAX - 1); f > 0; f--)
           {
            g_stats.fail_price[f] = g_stats.fail_price[f - 1];
            g_stats.fail_side[f] = g_stats.fail_side[f - 1];
            g_stats.fail_time[f] = g_stats.fail_time[f - 1];
           }
         g_stats.fail_price[0] = pos_price[k];
         g_stats.fail_side[0] = pos_side[k];
         g_stats.fail_time[0] = closed;
         g_stats.fail_count = MathMin(g_stats.fail_count + 1, JJ_FAIL_MAX);
        }
      if(net < 0.0)
        {
         run++;
         g_stats.last_loss_time = closed;
         g_stats.max_loss_streak = MathMax(g_stats.max_loss_streak, run);
        }
      else
         run = 0;
     }
   g_stats.loss_streak = run;
  }

void JJ_LogEvent(const string text, const color clr)
  {
   for(int i = JJ_LOG_SIZE - 1; i > 0; i--)
     {
      g_log_text[i] = g_log_text[i - 1];
      g_log_color[i] = g_log_color[i - 1];
     }
   g_log_text[0] = TimeToString(TimeCurrent(), TIME_SECONDS) + "   " + text;
   g_log_color[0] = clr;
   g_log_count = MathMin(g_log_count + 1, JJ_LOG_SIZE);
   Print("JJ | ", text);
  }

#endif
