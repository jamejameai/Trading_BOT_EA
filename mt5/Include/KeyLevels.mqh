//+------------------------------------------------------------------+
//| JJ key levels + FVG zones (S7), rebuilt once per closed M1 bar     |
//|                                                                    |
//| Key levels: prior-day high/low (PDH/PDL), today's high/low (DH/DL),|
//|   the last two confirmed M15 swing highs/lows (SH/SL) and round    |
//|   numbers (RN). Levels closer than 0.3 ATR are merged into one.    |
//| FVG zones: unfilled 3-candle gaps on M1 (30 bars) and M5 (24 bars).|
//|   A gap that was partly traded into keeps only its unfilled part;  |
//|   a gap traded through completely is dropped.                      |
//| Tap zones (used by the "Level / FVG tap" setup):                   |
//|   buy  = bullish FVGs + levels below price (support)               |
//|   sell = bearish FVGs + levels above price (resistance)            |
//| Drawing (v0.60): FVG boxes with border + 50% CE line, order blocks,|
//| M5 BOS/CHoCH swing lines, liquidity sweep arrows, M15 premium /    |
//| discount range, key-level lines (thicker when several reasons      |
//| meet), armed triggers, and a risk/reward box per open trade.       |
//| Labels are stacked so they never overlap. Objects start with       |
//| "JJK_" (analysis) or "JJT_" (trades) and are deleted with the EA.  |
//+------------------------------------------------------------------+
#ifndef JJ_KEY_LEVELS_MQH
#define JJ_KEY_LEVELS_MQH

#include "SmcAnalysis.mqh"

#define JJ_KL_PREFIX          "JJK_"
#define JJ_KL_TRADE_PREFIX    "JJT_"
#define JJ_KL_MAX_LEVELS      12
#define JJ_KL_MAX_ZONES       8
#define JJ_KL_MAX_TAPS        20
#define JJ_KL_M1_FVG_BARS     30
#define JJ_KL_M5_FVG_BARS     24
#define JJ_KL_FVG_PER_SIDE    2
#define JJ_KL_FVG_MIN_ATR     0.10
#define JJ_KL_SWING_BARS      96
#define JJ_KL_MERGE_ATR       0.30
#define JJ_KL_NEAR_ATR        0.50     // "at a key level" for confluence
#define JJ_KL_TAP_ABOVE_ATR   0.15     // level tap band: level -0.10 .. +0.15 ATR
#define JJ_KL_TAP_BELOW_ATR   0.10
#define JJ_KL_MAX_DISTANCE_ATR 4.0     // ignore zones far from price

#define JJ_KL_CLR_BULL_FILL   C'18,64,42'
#define JJ_KL_CLR_BEAR_FILL   C'84,28,34'
#define JJ_KL_CLR_BULL_TEXT   C'74,222,128'
#define JJ_KL_CLR_BEAR_TEXT   C'248,113,113'
#define JJ_KL_CLR_DAY         C'245,158,11'
#define JJ_KL_CLR_SWING       C'96,165,250'
#define JJ_KL_CLR_ROUND       C'120,132,150'
#define JJ_KL_CLR_BUY         C'34,197,94'
#define JJ_KL_CLR_SELL        C'239,68,68'

struct JJLevel
  {
   double   price;
   string   tag;       // PDH, PDL, DH, DL, SH, SL, RN (merged: "PDL+RN")
   datetime from;
  };

struct JJZone
  {
   double   top;
   double   bottom;
   int      side;      // +1 buy zone, -1 sell zone
   string   tag;       // "FVG M1", "FVG M5", or a level tag
   datetime from;
   bool     is_fvg;
   double   anchor;    // stable identity: level price, or the FVG edge that never moves
   bool     mitigated; // FVG partly traded into
  };

JJLevel g_kl_level[JJ_KL_MAX_LEVELS];
int     g_kl_level_count = 0;
JJZone  g_kl_fvg[JJ_KL_MAX_ZONES];
int     g_kl_fvg_count = 0;
JJZone  g_kl_tap[JJ_KL_MAX_TAPS];
int     g_kl_tap_count = 0;
bool    g_kl_ready = false;

//--- build ---------------------------------------------------------------
void JJ_KlAddLevel(const double price, const string tag, const datetime from,
                   const double atr)
  {
   if(price <= 0.0)
      return;
   for(int i = 0; i < g_kl_level_count; i++)
     {
      if(MathAbs(g_kl_level[i].price - price) <= atr * JJ_KL_MERGE_ATR)
        {
         if(StringFind(g_kl_level[i].tag, tag) < 0)
            g_kl_level[i].tag += "+" + tag;
         if(from > 0 && (g_kl_level[i].from == 0 || from < g_kl_level[i].from))
            g_kl_level[i].from = from;
         return;
        }
     }
   if(g_kl_level_count >= JJ_KL_MAX_LEVELS)
      return;
   g_kl_level[g_kl_level_count].price = price;
   g_kl_level[g_kl_level_count].tag = tag;
   g_kl_level[g_kl_level_count].from = from;
   g_kl_level_count++;
  }

void JJ_KlAddFvg(const double top, const double bottom, const int side,
                 const string tag, const datetime from, const bool mitigated)
  {
   if(g_kl_fvg_count >= JJ_KL_MAX_ZONES || top <= bottom)
      return;
   g_kl_fvg[g_kl_fvg_count].top = top;
   g_kl_fvg[g_kl_fvg_count].bottom = bottom;
   g_kl_fvg[g_kl_fvg_count].side = side;
   g_kl_fvg[g_kl_fvg_count].tag = tag;
   g_kl_fvg[g_kl_fvg_count].from = from;
   g_kl_fvg[g_kl_fvg_count].is_fvg = true;
   g_kl_fvg[g_kl_fvg_count].anchor = side > 0 ? bottom : top;
   g_kl_fvg[g_kl_fvg_count].mitigated = mitigated;
   g_kl_fvg_count++;
  }

// unfilled 3-candle gaps; a partly filled gap keeps only its unfilled part
bool JJ_KlScanFvg(const string symbol, const ENUM_TIMEFRAMES tf, const int bars,
                  const double atr, const string tag)
  {
   int bulls = 0, bears = 0;
   for(int i = 1; i <= bars; i++)
     {
      double low_i = iLow(symbol, tf, i), high_i = iHigh(symbol, tf, i);
      double low_a = iLow(symbol, tf, i + 2), high_a = iHigh(symbol, tf, i + 2);
      if(low_i <= 0.0 || high_i <= 0.0 || low_a <= 0.0 || high_a <= 0.0)
         return(false);
      datetime from = iTime(symbol, tf, i + 1);
      if(bulls < JJ_KL_FVG_PER_SIDE && low_i - high_a >= atr * JJ_KL_FVG_MIN_ATR)
        {
         double top = low_i;                          // later candles eat the gap from above
         for(int j = 1; j < i; j++)
            top = MathMin(top, iLow(symbol, tf, j));
         if(top - high_a >= atr * JJ_KL_FVG_MIN_ATR * 0.5)
           {
            JJ_KlAddFvg(top, high_a, 1, tag, from, top < low_i);
            bulls++;
           }
        }
      if(bears < JJ_KL_FVG_PER_SIDE && low_a - high_i >= atr * JJ_KL_FVG_MIN_ATR)
        {
         double bottom = high_i;                      // later candles eat the gap from below
         for(int j = 1; j < i; j++)
            bottom = MathMax(bottom, iHigh(symbol, tf, j));
         if(low_a - bottom >= atr * JJ_KL_FVG_MIN_ATR * 0.5)
           {
            JJ_KlAddFvg(low_a, bottom, -1, tag, from, bottom > high_i);
            bears++;
           }
        }
     }
   return(true);
  }

// last two confirmed M15 swing highs and lows (strength 2, closed bars)
void JJ_KlAddSwings(const string symbol, const double atr)
  {
   int highs = 0, lows = 0;
   for(int shift = JJ_SMC_SWING_STRENGTH + 1;
       shift <= JJ_KL_SWING_BARS && (highs < 2 || lows < 2); shift++)
     {
      if(highs < 2 && JJ_SmcIsSwing(symbol, PERIOD_M15, shift, true))
        {
         JJ_KlAddLevel(iHigh(symbol, PERIOD_M15, shift), "SH",
                       iTime(symbol, PERIOD_M15, shift), atr);
         highs++;
        }
      if(lows < 2 && JJ_SmcIsSwing(symbol, PERIOD_M15, shift, false))
        {
         JJ_KlAddLevel(iLow(symbol, PERIOD_M15, shift), "SL",
                       iTime(symbol, PERIOD_M15, shift), atr);
         lows++;
        }
     }
  }

void JJ_KlAddTap(const double top, const double bottom, const int side,
                 const string tag, const datetime from, const bool is_fvg,
                 const double anchor)
  {
   if(g_kl_tap_count >= JJ_KL_MAX_TAPS || top <= bottom)
      return;
   g_kl_tap[g_kl_tap_count].top = top;
   g_kl_tap[g_kl_tap_count].bottom = bottom;
   g_kl_tap[g_kl_tap_count].side = side;
   g_kl_tap[g_kl_tap_count].tag = tag;
   g_kl_tap[g_kl_tap_count].from = from;
   g_kl_tap[g_kl_tap_count].is_fvg = is_fvg;
   g_kl_tap[g_kl_tap_count].anchor = anchor;
   g_kl_tap[g_kl_tap_count].mitigated = false;
   g_kl_tap_count++;
  }

bool JJ_KlCompute(const string symbol, const double atr, const double price,
                  const double round_step)
  {
   g_kl_ready = false;
   g_kl_level_count = 0;
   g_kl_fvg_count = 0;
   g_kl_tap_count = 0;
   if(atr <= 0.0 || price <= 0.0)
      return(false);

   // key levels
   JJ_KlAddLevel(iHigh(symbol, PERIOD_D1, 1), "PDH", iTime(symbol, PERIOD_D1, 1), atr);
   JJ_KlAddLevel(iLow(symbol, PERIOD_D1, 1), "PDL", iTime(symbol, PERIOD_D1, 1), atr);
   // today's extremes from closed M1 bars only
   datetime day_open = iTime(symbol, PERIOD_D1, 0);
   int day_bars = day_open > 0 ? iBarShift(symbol, PERIOD_M1, day_open, false) : -1;
   if(day_bars >= 2)
     {
      int hi_at = iHighest(symbol, PERIOD_M1, MODE_HIGH, day_bars, 1);
      int lo_at = iLowest(symbol, PERIOD_M1, MODE_LOW, day_bars, 1);
      if(hi_at > 0)
         JJ_KlAddLevel(iHigh(symbol, PERIOD_M1, hi_at), "DH", day_open, atr);
      if(lo_at > 0)
         JJ_KlAddLevel(iLow(symbol, PERIOD_M1, lo_at), "DL", day_open, atr);
     }
   JJ_KlAddSwings(symbol, atr);
   if(round_step > 0.0)
     {
      double below = MathFloor(price / round_step) * round_step;
      JJ_KlAddLevel(below, "RN", 0, atr);
      JJ_KlAddLevel(below + round_step, "RN", 0, atr);
     }

   // fair value gaps
   if(!JJ_KlScanFvg(symbol, PERIOD_M5, JJ_KL_M5_FVG_BARS, atr, "FVG M5"))
      return(false);
   if(!JJ_KlScanFvg(symbol, PERIOD_M1, JJ_KL_M1_FVG_BARS, atr, "FVG M1"))
      return(false);

   // tap zones: buy below price, sell above price, never far away
   double reach = atr * JJ_KL_MAX_DISTANCE_ATR;
   for(int i = 0; i < g_kl_fvg_count; i++)
     {
      JJZone z = g_kl_fvg[i];
      if(z.side > 0 && z.top <= price && price - z.top <= reach)
         JJ_KlAddTap(z.top, z.bottom, 1, z.tag, z.from, true, z.anchor);
      if(z.side < 0 && z.bottom >= price && z.bottom - price <= reach)
         JJ_KlAddTap(z.top, z.bottom, -1, z.tag, z.from, true, z.anchor);
     }
   for(int i = 0; i < g_kl_level_count; i++)
     {
      double p = g_kl_level[i].price;
      if(p < price && price - p <= reach)
         JJ_KlAddTap(p + atr * JJ_KL_TAP_ABOVE_ATR, p - atr * JJ_KL_TAP_BELOW_ATR, 1,
                     g_kl_level[i].tag, g_kl_level[i].from, false, p);
      if(p > price && p - price <= reach)
         JJ_KlAddTap(p + atr * JJ_KL_TAP_BELOW_ATR, p - atr * JJ_KL_TAP_ABOVE_ATR, -1,
                     g_kl_level[i].tag, g_kl_level[i].from, false, p);
     }
   g_kl_ready = true;
   return(true);
  }

//--- queries ---------------------------------------------------------------
// price sits at support: within 0.5 ATR above a level, or inside / just above a bull FVG
bool JJ_KlNearSupport(const double price, const double atr)
  {
   for(int i = 0; i < g_kl_level_count; i++)
     {
      double d = price - g_kl_level[i].price;
      if(d >= -atr * JJ_KL_TAP_BELOW_ATR && d <= atr * JJ_KL_NEAR_ATR)
         return(true);
     }
   for(int i = 0; i < g_kl_fvg_count; i++)
      if(g_kl_fvg[i].side > 0 && price >= g_kl_fvg[i].bottom &&
         price <= g_kl_fvg[i].top + atr * JJ_KL_NEAR_ATR)
         return(true);
   return(false);
  }

bool JJ_KlNearResistance(const double price, const double atr)
  {
   for(int i = 0; i < g_kl_level_count; i++)
     {
      double d = g_kl_level[i].price - price;
      if(d >= -atr * JJ_KL_TAP_BELOW_ATR && d <= atr * JJ_KL_NEAR_ATR)
         return(true);
     }
   for(int i = 0; i < g_kl_fvg_count; i++)
      if(g_kl_fvg[i].side < 0 && price <= g_kl_fvg[i].top &&
         price >= g_kl_fvg[i].bottom - atr * JJ_KL_NEAR_ATR)
         return(true);
   return(false);
  }

// nearest level below (support) or above (resistance); -1 if none
int JJ_KlNearestLevel(const double price, const bool below)
  {
   int best = -1;
   double best_gap = DBL_MAX;
   for(int i = 0; i < g_kl_level_count; i++)
     {
      double gap = below ? price - g_kl_level[i].price : g_kl_level[i].price - price;
      if(gap > 0.0 && gap < best_gap)
        {
         best_gap = gap;
         best = i;
        }
     }
   return(best);
  }

// closest tap zone of a side to the current price; -1 if none
int JJ_KlNearestTap(const double price, const int side)
  {
   int best = -1;
   double best_gap = DBL_MAX;
   for(int i = 0; i < g_kl_tap_count; i++)
     {
      if(g_kl_tap[i].side != side)
         continue;
      double gap = side > 0 ? price - g_kl_tap[i].top : g_kl_tap[i].bottom - price;
      if(gap >= 0.0 && gap < best_gap)
        {
         best_gap = gap;
         best = i;
        }
     }
   return(best);
  }

string JJ_KlZoneKey(const JJZone &z, const int digits)
  {
   return(IntegerToString(z.side) + z.tag + DoubleToString(z.anchor, digits));
  }

//--- drawing -----------------------------------------------------------------
#define JJ_KL_CLR_BULL_EDGE   C'34,150,96'
#define JJ_KL_CLR_BEAR_EDGE   C'176,64,74'
#define JJ_KL_CLR_BULL_DIM    C'13,42,30'
#define JJ_KL_CLR_BEAR_DIM    C'52,22,26'
#define JJ_KL_CLR_OB_BULL     C'20,40,72'
#define JJ_KL_CLR_OB_BULL_E   C'59,130,246'
#define JJ_KL_CLR_OB_BEAR     C'66,38,12'
#define JJ_KL_CLR_OB_BEAR_E   C'217,119,6'
#define JJ_KL_CLR_EQ          C'148,163,184'
#define JJ_KL_CLR_MUTED       C'100,116,139'
#define JJ_KL_CLR_ENTRY       C'226,232,240'
#define JJ_KL_CLR_RISK        C'64,22,28'
#define JJ_KL_CLR_REWARD      C'14,50,34'
#define JJ_KL_MAX_LABELS      48
#define JJ_KL_LABEL_COLUMNS   4
#define JJ_KL_LABEL_GAP_PX    13      // at 96 DPI

string g_kl_lab_name[JJ_KL_MAX_LABELS];
double g_kl_lab_price[JJ_KL_MAX_LABELS];
string g_kl_lab_text[JJ_KL_MAX_LABELS];
color  g_kl_lab_clr[JJ_KL_MAX_LABELS];
int    g_kl_lab_count = 0;

void JJ_KlObjectBase(const string name, const color clr, const bool back)
  {
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_BACK, back);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void JJ_KlText(const string name, const datetime when, const double price,
               const string text, const color clr, const ENUM_ANCHOR_POINT anchor)
  {
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, when, price))
      return;
   JJ_KlObjectBase(name, clr, false);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
  }

void JJ_KlLine(const string name, const datetime from, const datetime to,
               const double price, const color clr, const ENUM_LINE_STYLE style,
               const int width)
  {
   if(!ObjectCreate(0, name, OBJ_TREND, 0, from, price, to, price))
      return;
   JJ_KlObjectBase(name, clr, true);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_RAY_LEFT, false);
  }

void JJ_KlBox(const string name, const datetime from, const datetime to,
              const double top, const double bottom, const color fill, const color edge)
  {
   if(ObjectCreate(0, name, OBJ_RECTANGLE, 0, from, top, to, bottom))
     {
      JJ_KlObjectBase(name, fill, true);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
     }
   if(edge != clrNONE && ObjectCreate(0, name + "_e", OBJ_RECTANGLE, 0, from, top, to, bottom))
     {
      JJ_KlObjectBase(name + "_e", edge, true);
      ObjectSetInteger(0, name + "_e", OBJPROP_FILL, false);
      ObjectSetInteger(0, name + "_e", OBJPROP_WIDTH, 1);
     }
  }

color JJ_KlLevelColor(const string tag)
  {
   if(StringFind(tag, "PD") == 0 || StringFind(tag, "D") == 0)
      return(JJ_KL_CLR_DAY);
   if(StringFind(tag, "S") == 0)
      return(JJ_KL_CLR_SWING);
   return(JJ_KL_CLR_ROUND);
  }

//--- right-edge labels, stacked so none overlap ---------------------------------
void JJ_KlQueueLabel(const string name, const double price, const string text,
                     const color clr)
  {
   if(g_kl_lab_count >= JJ_KL_MAX_LABELS || price <= 0.0)
      return;
   g_kl_lab_name[g_kl_lab_count] = name;
   g_kl_lab_price[g_kl_lab_count] = price;
   g_kl_lab_text[g_kl_lab_count] = text;
   g_kl_lab_clr[g_kl_lab_count] = clr;
   g_kl_lab_count++;
  }

void JJ_KlFlushLabels(const datetime right, const int bar)
  {
   int order[JJ_KL_MAX_LABELS];
   for(int i = 0; i < g_kl_lab_count; i++)
      order[i] = i;
   for(int i = 1; i < g_kl_lab_count; i++)   // highest price first
     {
      int key = order[i];
      int j = i - 1;
      while(j >= 0 && g_kl_lab_price[order[j]] < g_kl_lab_price[key])
        {
         order[j + 1] = order[j];
         j--;
        }
      order[j + 1] = key;
     }
   double pmax = ChartGetDouble(0, CHART_PRICE_MAX);
   double pmin = ChartGetDouble(0, CHART_PRICE_MIN);
   long height = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   double px_per_price = (pmax > pmin && height > 0) ? height / (pmax - pmin) : 0.0;
   int dpi = (int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   double gap = JJ_KL_LABEL_GAP_PX * MathMax(1.0, (dpi > 0 ? dpi : 96) / 96.0);
   double last_y[JJ_KL_LABEL_COLUMNS];
   for(int c = 0; c < JJ_KL_LABEL_COLUMNS; c++)
      last_y[c] = -1e9;
   for(int n = 0; n < g_kl_lab_count; n++)
     {
      int i = order[n];
      double y = px_per_price > 0.0 ? (pmax - g_kl_lab_price[i]) * px_per_price : n * 2.0 * gap;
      int column = JJ_KL_LABEL_COLUMNS - 1;
      for(int c = 0; c < JJ_KL_LABEL_COLUMNS; c++)
         if(y - last_y[c] >= gap)
           {
            column = c;
            break;
           }
      last_y[column] = y;
      JJ_KlText(g_kl_lab_name[i], right - column * 18 * bar, g_kl_lab_price[i],
                g_kl_lab_text[i], g_kl_lab_clr[i], ANCHOR_RIGHT_LOWER);
     }
   g_kl_lab_count = 0;
  }

void JJ_KlClear()
  {
   ObjectsDeleteAll(0, JJ_KL_PREFIX);
  }

bool g_kl_trades_drawn = true;     // leftovers of an earlier start are removed once

void JJ_KlClearTrades()
  {
   if(!g_kl_trades_drawn)
      return;                         // deleting waits for the chart, so never without a reason
   g_kl_trades_drawn = false;
   ObjectsDeleteAll(0, JJ_KL_TRADE_PREFIX);
  }

//--- smart-money context: structure, sweep, order blocks, dealing range ------------
void JJ_KlDrawSmc(const JJSmcState &s, const datetime now_bar, const datetime zone_right,
                  const datetime left_cap, const int bar, const int digits)
  {
   if(!s.ready)
      return;
   // M5 structure: last swing high / low; the broken one is labelled BOS / CHoCH
   if(s.m5_swing_high > 0.0)
     {
      bool broke = s.broken > 0;
      string text = broke ? (StringFind(s.structure_text, "CHoCH") >= 0 ? "CHoCH UP" : "BOS UP")
                          : "M5 swing high";
      color clr = broke ? JJ_KL_CLR_BULL_TEXT : JJ_KL_CLR_MUTED;
      JJ_KlLine(JJ_KL_PREFIX + "ms_h", MathMax(s.m5_swing_high_time, left_cap), zone_right,
                s.m5_swing_high, clr, broke ? STYLE_SOLID : STYLE_DOT, 1);
      JJ_KlText(JJ_KL_PREFIX + "ms_h_t", MathMax(s.m5_swing_high_time, left_cap),
                s.m5_swing_high, text, clr, ANCHOR_LEFT_LOWER);
     }
   if(s.m5_swing_low > 0.0)
     {
      bool broke = s.broken < 0;
      string text = broke ? (StringFind(s.structure_text, "CHoCH") >= 0 ? "CHoCH DOWN" : "BOS DOWN")
                          : "M5 swing low";
      color clr = broke ? JJ_KL_CLR_BEAR_TEXT : JJ_KL_CLR_MUTED;
      JJ_KlLine(JJ_KL_PREFIX + "ms_l", MathMax(s.m5_swing_low_time, left_cap), zone_right,
                s.m5_swing_low, clr, broke ? STYLE_SOLID : STYLE_DOT, 1);
      JJ_KlText(JJ_KL_PREFIX + "ms_l_t", MathMax(s.m5_swing_low_time, left_cap),
                s.m5_swing_low, text, clr, ANCHOR_LEFT_UPPER);
     }
   // liquidity sweep marker at the swept wick
   if(s.sweep != 0 && s.sweep_time > 0 && s.sweep_extreme > 0.0)
     {
      string name = JJ_KL_PREFIX + "sweep";
      bool bull = s.sweep > 0;
      if(ObjectCreate(0, name, bull ? OBJ_ARROW_UP : OBJ_ARROW_DOWN, 0, s.sweep_time,
                      s.sweep_extreme))
        {
         JJ_KlObjectBase(name, bull ? JJ_KL_CLR_BULL_TEXT : JJ_KL_CLR_BEAR_TEXT, false);
         ObjectSetInteger(0, name, OBJPROP_ANCHOR, bull ? ANCHOR_TOP : ANCHOR_BOTTOM);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
        }
      JJ_KlText(name + "_t", s.sweep_time, s.sweep_extreme,
                bull ? "SSL swept" : "BSL swept",
                bull ? JJ_KL_CLR_BULL_TEXT : JJ_KL_CLR_BEAR_TEXT,
                bull ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER);
     }
   // order blocks
   if(s.bull_ob && s.bull_ob_time > 0)
     {
      JJ_KlBox(JJ_KL_PREFIX + "ob_b", MathMax(s.bull_ob_time, left_cap), zone_right,
               s.bull_ob_top, s.bull_ob_bottom, JJ_KL_CLR_OB_BULL, JJ_KL_CLR_OB_BULL_E);
      JJ_KlText(JJ_KL_PREFIX + "ob_b_t", MathMax(s.bull_ob_time, left_cap), s.bull_ob_bottom,
                "Bull OB", JJ_KL_CLR_OB_BULL_E, ANCHOR_LEFT_UPPER);
     }
   if(s.bear_ob && s.bear_ob_time > 0)
     {
      JJ_KlBox(JJ_KL_PREFIX + "ob_s", MathMax(s.bear_ob_time, left_cap), zone_right,
               s.bear_ob_top, s.bear_ob_bottom, JJ_KL_CLR_OB_BEAR, JJ_KL_CLR_OB_BEAR_E);
      JJ_KlText(JJ_KL_PREFIX + "ob_s_t", MathMax(s.bear_ob_time, left_cap), s.bear_ob_top,
                "Bear OB", JJ_KL_CLR_OB_BEAR_E, ANCHOR_LEFT_LOWER);
     }
   // M15 dealing range: premium above equilibrium, discount below
   if(s.range_high > s.range_low && s.range_from > 0)
     {
      double eq = (s.range_high + s.range_low) / 2.0;
      datetime from = MathMax(s.range_from, left_cap);
      JJ_KlLine(JJ_KL_PREFIX + "rg_h", from, zone_right, s.range_high, JJ_KL_CLR_MUTED, STYLE_DOT, 1);
      JJ_KlLine(JJ_KL_PREFIX + "rg_l", from, zone_right, s.range_low, JJ_KL_CLR_MUTED, STYLE_DOT, 1);
      JJ_KlLine(JJ_KL_PREFIX + "rg_eq", from, zone_right, eq, JJ_KL_CLR_EQ, STYLE_DASHDOT, 1);
      JJ_KlQueueLabel(JJ_KL_PREFIX + "rg_eq_t", eq, "EQ 50%  " + DoubleToString(eq, digits),
                      JJ_KL_CLR_EQ);
      JJ_KlText(JJ_KL_PREFIX + "rg_p", from, (s.range_high + eq) / 2.0, "PREMIUM",
                JJ_KL_CLR_BEAR_EDGE, ANCHOR_LEFT);
      JJ_KlText(JJ_KL_PREFIX + "rg_d", from, (s.range_low + eq) / 2.0, "DISCOUNT",
                JJ_KL_CLR_BULL_EDGE, ANCHOR_LEFT);
     }
  }

// redraws all analysis objects; called once per closed bar and on chart zoom/scroll
void JJ_KlDraw(const string symbol, const JJSmcState &smc, const bool buy_armed,
               const double buy_level, const bool sell_armed, const double sell_level)
  {
   JJ_KlClear();
   if(!g_kl_ready)
      return;
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   int bar = PeriodSeconds(PERIOD_CURRENT);
   datetime now_bar = iTime(symbol, PERIOD_CURRENT, 0);
   if(now_bar == 0 || bar <= 0)
      return;
   datetime zone_right = now_bar + 6 * bar;    // boxes and lines stop here
   datetime label_right = now_bar + 30 * bar;  // labels stack to the right of them
   datetime left_cap = now_bar - 300 * bar;    // very old levels do not span the chart
   g_kl_lab_count = 0;

   JJ_KlDrawSmc(smc, now_bar, zone_right, left_cap, bar, digits);

   for(int i = 0; i < g_kl_fvg_count; i++)
     {
      JJZone z = g_kl_fvg[i];
      bool bull = z.side > 0;
      string name = JJ_KL_PREFIX + "fvg" + IntegerToString(i);
      datetime from = MathMax(z.from, left_cap);
      color fill = bull ? (z.mitigated ? JJ_KL_CLR_BULL_DIM : JJ_KL_CLR_BULL_FILL)
                        : (z.mitigated ? JJ_KL_CLR_BEAR_DIM : JJ_KL_CLR_BEAR_FILL);
      color edge = bull ? JJ_KL_CLR_BULL_EDGE : JJ_KL_CLR_BEAR_EDGE;
      JJ_KlBox(name, from, zone_right, z.top, z.bottom, fill, edge);
      // consequent encroachment: the 50% line ICT traders watch inside a gap
      JJ_KlLine(name + "_ce", from, zone_right, (z.top + z.bottom) / 2.0, edge, STYLE_DOT, 1);
      string tf = StringSubstr(z.tag, StringLen(z.tag) - 2);
      JJ_KlText(name + "_t", from, bull ? z.top : z.bottom,
                tf + (bull ? " Bull FVG " : " Bear FVG ") +
                DoubleToString(z.top - z.bottom, digits) + (z.mitigated ? "  partly filled" : ""),
                bull ? JJ_KL_CLR_BULL_TEXT : JJ_KL_CLR_BEAR_TEXT,
                bull ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
     }

   for(int i = 0; i < g_kl_level_count; i++)
     {
      JJLevel l = g_kl_level[i];
      string name = JJ_KL_PREFIX + "lvl" + IntegerToString(i);
      datetime from = l.from > 0 ? MathMax(l.from, left_cap) : now_bar - 60 * bar;
      color clr = JJ_KlLevelColor(l.tag);
      bool strong = StringFind(l.tag, "+") >= 0;   // several reasons at one price
      JJ_KlLine(name, from, label_right, l.price, clr, strong ? STYLE_SOLID : STYLE_DASH,
                strong ? 2 : 1);
      JJ_KlQueueLabel(name + "_t", l.price, l.tag + "  " + DoubleToString(l.price, digits), clr);
     }

   // EMA pullback band (trend scalp zone), drawn only while it is tradeable
   for(int i = 0; i < g_kl_tap_count; i++)
     {
      if(g_kl_tap[i].tag != "EMA")
         continue;
      string name = JJ_KL_PREFIX + "pb" + IntegerToString(i);
      JJ_KlBox(name, now_bar - 8 * bar, zone_right, g_kl_tap[i].top, g_kl_tap[i].bottom,
               JJ_KL_CLR_OB_BULL, JJ_KL_CLR_SWING);
      JJ_KlText(name + "_t", now_bar - 8 * bar, g_kl_tap[i].side > 0 ? g_kl_tap[i].bottom
                                                                    : g_kl_tap[i].top,
                g_kl_tap[i].side > 0 ? "EMA pullback BUY zone" : "EMA pullback SELL zone",
                JJ_KL_CLR_SWING, g_kl_tap[i].side > 0 ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
     }

   if(buy_armed && buy_level > 0.0)
     {
      JJ_KlLine(JJ_KL_PREFIX + "buy", now_bar - 2 * bar, label_right, buy_level,
                JJ_KL_CLR_BUY, STYLE_DOT, 2);
      JJ_KlQueueLabel(JJ_KL_PREFIX + "buy_t", buy_level,
                      "BUY TRIGGER  " + DoubleToString(buy_level, digits), JJ_KL_CLR_BUY);
     }
   if(sell_armed && sell_level > 0.0)
     {
      JJ_KlLine(JJ_KL_PREFIX + "sell", now_bar - 2 * bar, label_right, sell_level,
                JJ_KL_CLR_SELL, STYLE_DOT, 2);
      JJ_KlQueueLabel(JJ_KL_PREFIX + "sell_t", sell_level,
                      "SELL TRIGGER  " + DoubleToString(sell_level, digits), JJ_KL_CLR_SELL);
     }
   JJ_KlFlushLabels(label_right, bar);
   ChartRedraw();
  }

// one open trade as a risk / reward box with entry, stop and target labels
void JJ_KlDrawTrade(const int index, const bool is_buy, const datetime opened,
                    const double entry, const double stop, const double target,
                    const string title, const double pnl, const double pnl_r,
                    const string currency, const int digits)
  {
   int bar = PeriodSeconds(PERIOD_CURRENT);
   datetime now_bar = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(bar <= 0 || now_bar == 0 || entry <= 0.0)
      return;
   string base = JJ_KL_TRADE_PREFIX + IntegerToString(index);
   g_kl_trades_drawn = true;
   datetime from = MathMax(opened, now_bar - 120 * bar);
   datetime right = now_bar + 6 * bar;
   if(stop > 0.0)
     {
      // once the stop is past entry the box is profit already locked in, not risk
      bool locked = is_buy ? stop >= entry : stop <= entry;
      JJ_KlBox(base + "_risk", from, right, MathMax(entry, stop), MathMin(entry, stop),
               locked ? JJ_KL_CLR_BULL_FILL : JJ_KL_CLR_RISK, clrNONE);
      JJ_KlText(base + "_sl", right, stop,
                (locked ? "PROFIT LOCK " : "SL ") + DoubleToString(stop, digits),
                locked ? JJ_KL_CLR_BULL_TEXT : JJ_KL_CLR_SELL,
                is_buy ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER);
     }
   if(target > 0.0)
     {
      JJ_KlBox(base + "_rew", from, right, MathMax(entry, target), MathMin(entry, target),
               JJ_KL_CLR_REWARD, clrNONE);
      JJ_KlText(base + "_tp", right, target, "TP " + DoubleToString(target, digits),
                JJ_KL_CLR_BUY, is_buy ? ANCHOR_RIGHT_LOWER : ANCHOR_RIGHT_UPPER);
     }
   JJ_KlLine(base + "_in", from, right, entry, JJ_KL_CLR_ENTRY, STYLE_SOLID, 1);
   string sign = pnl >= 0.0 ? "+" : "";
   JJ_KlText(base + "_t", from, entry,
             title + "   " + sign + DoubleToString(pnl, 2) + " " + currency + "  (" +
             (pnl_r >= 0.0 ? "+" : "") + DoubleToString(pnl_r, 2) + "R)",
             pnl >= 0.0 ? JJ_KL_CLR_BULL_TEXT : JJ_KL_CLR_BEAR_TEXT,
             is_buy ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
  }

#endif
