//+------------------------------------------------------------------+
//| JJ smart-money analysis (ICT / SMC), closed bars only              |
//|                                                                    |
//| Definitions match python/analysis (swing strength 2, 3-candle FVG, |
//| wick-and-close-back sweep). Full rule book:                        |
//| documentation/STRATEGY_LIBRARY.md                                  |
//|   S1 market structure (M5): BOS / CHoCH from fractal swings        |
//|   S2 liquidity sweep (M1): wick beyond swing or prior-day H/L,     |
//|      close back inside                                             |
//|   S3 fair value gap (M1): unfilled 3-candle imbalance              |
//|   S4 order block (M1): last opposite candle before displacement    |
//|   S5 premium / discount (M15 dealing range, 8 h)                   |
//|   S6 ICT killzones in New York time (US daylight saving handled)   |
//|   S7 key level / FVG zone at price (computed in KeyLevels.mqh)     |
//+------------------------------------------------------------------+
#ifndef JJ_SMC_ANALYSIS_MQH
#define JJ_SMC_ANALYSIS_MQH

#define JJ_SMC_SWING_STRENGTH   2
#define JJ_SMC_M5_LOOKBACK      80
#define JJ_SMC_M1_LOOKBACK      40
#define JJ_SMC_SWEEP_BARS       3
#define JJ_SMC_FVG_BARS         12
#define JJ_SMC_FVG_MIN_ATR      0.10
#define JJ_SMC_OB_BARS          10
#define JJ_SMC_OB_DISPLACE_ATR  1.00
#define JJ_SMC_RANGE_BARS       32
#define JJ_SMC_LEVEL_POINTS     10      // must match the S7 weight below

struct JJSmcState
  {
   bool   ready;
   int    structure;          // +1 bullish, -1 bearish, 0 unclear (M5)
   string structure_text;
   int    sweep;              // +1 sell-side taken (bullish), -1 buy-side taken
   string sweep_text;
   double sweep_trigger;      // high (bull) / low (bear) of the sweep candle
   double sweep_extreme;      // wick extreme: structural stop reference
   bool   bull_fvg;
   double bull_fvg_top;
   double bull_fvg_bottom;
   bool   bear_fvg;
   double bear_fvg_top;
   double bear_fvg_bottom;
   bool   bull_ob;
   double bull_ob_top;
   double bull_ob_bottom;
   bool   bear_ob;
   double bear_ob_top;
   double bear_ob_bottom;
   double range_pos;          // 0 = M15 range low, 1 = range high
   string zone_text;
   string session_text;
   bool   killzone;
   int    buy_points;         // 0..100 confluence
   int    sell_points;
   double m5_swing_high;      // last confirmed M5 swing high / low (drawn)
   datetime m5_swing_high_time;
   double m5_swing_low;
   datetime m5_swing_low_time;
   int    broken;             // +1 M5 close above the swing high, -1 below the low
   datetime sweep_time;       // sweep candle (drawn)
   datetime bull_ob_time;
   datetime bear_ob_time;
   double range_high;         // M15 dealing range (drawn)
   double range_low;
   datetime range_from;
   bool   level_buy;          // price at support / bull FVG (S7)
   bool   level_sell;         // price at resistance / bear FVG (S7)
   string buy_reasons;
   string sell_reasons;
  };

void JJ_SmcReset(JJSmcState &s)
  {
   s.ready = false;
   s.structure = 0;
   s.structure_text = "-";
   s.sweep = 0;
   s.sweep_text = "none";
   s.sweep_trigger = 0.0;
   s.sweep_extreme = 0.0;
   s.bull_fvg = false;
   s.bull_fvg_top = 0.0;
   s.bull_fvg_bottom = 0.0;
   s.bear_fvg = false;
   s.bear_fvg_top = 0.0;
   s.bear_fvg_bottom = 0.0;
   s.bull_ob = false;
   s.bull_ob_top = 0.0;
   s.bull_ob_bottom = 0.0;
   s.bear_ob = false;
   s.bear_ob_top = 0.0;
   s.bear_ob_bottom = 0.0;
   s.range_pos = 0.5;
   s.zone_text = "-";
   s.session_text = "-";
   s.killzone = false;
   s.buy_points = 0;
   s.sell_points = 0;
   s.level_buy = false;
   s.level_sell = false;
   s.m5_swing_high = 0.0;
   s.m5_swing_high_time = 0;
   s.m5_swing_low = 0.0;
   s.m5_swing_low_time = 0;
   s.broken = 0;
   s.sweep_time = 0;
   s.bull_ob_time = 0;
   s.bear_ob_time = 0;
   s.range_high = 0.0;
   s.range_low = 0.0;
   s.range_from = 0;
   s.buy_reasons = "";
   s.sell_reasons = "";
  }

//--- S1 helpers: fractal swing points ---------------------------------
bool JJ_SmcIsSwing(const string symbol, const ENUM_TIMEFRAMES tf,
                   const int shift, const bool high)
  {
   double pivot = high ? iHigh(symbol, tf, shift) : iLow(symbol, tf, shift);
   if(pivot <= 0.0)
      return(false);
   for(int k = 1; k <= JJ_SMC_SWING_STRENGTH; k++)
     {
      double left = high ? iHigh(symbol, tf, shift + k) : iLow(symbol, tf, shift + k);
      double right = high ? iHigh(symbol, tf, shift - k) : iLow(symbol, tf, shift - k);
      if(left <= 0.0 || right <= 0.0)
         return(false);
      if(high && (pivot <= left || pivot <= right))
         return(false);
      if(!high && (pivot >= left || pivot >= right))
         return(false);
     }
   return(true);
  }

// first confirmed swing at or older than from_shift; -1 if none
int JJ_SmcFindSwing(const string symbol, const ENUM_TIMEFRAMES tf,
                    const int from_shift, const int max_shift, const bool high)
  {
   int start = MathMax(from_shift, JJ_SMC_SWING_STRENGTH + 1);
   for(int shift = start; shift <= max_shift; shift++)
      if(JJ_SmcIsSwing(symbol, tf, shift, high))
         return(shift);
   return(-1);
  }

//--- S6: New York clock (ICT killzones are defined in NY time) ---------
datetime JJ_SmcNthSunday(const int year, const int month, const int nth)
  {
   MqlDateTime t;
   t.year = year;
   t.mon = month;
   t.day = 1;
   t.hour = 0;
   t.min = 0;
   t.sec = 0;
   t.day_of_week = 0;
   t.day_of_year = 0;
   datetime first = StructToTime(t);
   MqlDateTime f;
   TimeToStruct(first, f);
   int offset = (7 - f.day_of_week) % 7;   // days to the first Sunday
   return(first + (offset + 7 * (nth - 1)) * 86400);
  }

int JJ_SmcNewYorkHour(const datetime utc)
  {
   MqlDateTime u;
   TimeToStruct(utc, u);
   // US DST: 2nd Sunday of March 07:00 UTC .. 1st Sunday of November 06:00 UTC
   datetime dst_start = JJ_SmcNthSunday(u.year, 3, 2) + 7 * 3600;
   datetime dst_end = JJ_SmcNthSunday(u.year, 11, 1) + 6 * 3600;
   int offset_hours = (utc >= dst_start && utc < dst_end) ? -4 : -5;
   MqlDateTime ny;
   TimeToStruct(utc + offset_hours * 3600, ny);
   return(ny.hour);
  }

void JJ_SmcSession(const datetime utc, string &text, bool &killzone)
  {
   int hour = JJ_SmcNewYorkHour(utc);
   killzone = false;
   if(hour == 3 || hour == 10 || hour == 14)
     {
      text = "SILVER BULLET";
      killzone = true;
     }
   else if(hour >= 2 && hour < 5)
     {
      text = "LONDON KILLZONE";
      killzone = true;
     }
   else if(hour >= 7 && hour < 10)
     {
      text = "NEW YORK KILLZONE";
      killzone = true;
     }
   else if(hour == 11)
      text = "LONDON CLOSE";
   else if(hour >= 20 || hour < 2)
      text = "ASIA";
   else
      text = "BETWEEN SESSIONS";
  }

// session bucket for learning: 0 ASIA, 1 LONDON, 2 NEW YORK, 3 OTHER
#define JJ_SMC_SESSION_COUNT 4
string JJ_SMC_SESSION_CODE[JJ_SMC_SESSION_COUNT] = {"ASIA", "LONDON", "NY", "OTHER"};

int JJ_SmcSessionIndex(const datetime utc)
  {
   int hour = JJ_SmcNewYorkHour(utc);
   if(hour >= 20 || hour < 2)
      return(0);
   if(hour >= 2 && hour < 6)
      return(1);
   if(hour >= 7 && hour < 12)
      return(2);
   return(3);
  }

//--- main --------------------------------------------------------------
bool JJ_SmcCompute(const string symbol,
                   const double atr,
                   const double price,
                   const datetime utc_now,
                   const bool flow_buy,
                   const bool flow_sell,
                   const bool level_buy,
                   const bool level_sell,
                   JJSmcState &s)
  {
   JJ_SmcReset(s);
   if(atr <= 0.0 || price <= 0.0)
      return(false);
   int digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);

   //--- S1 market structure on M5
   int sh2 = JJ_SmcFindSwing(symbol, PERIOD_M5, 3, JJ_SMC_M5_LOOKBACK, true);
   int sl2 = JJ_SmcFindSwing(symbol, PERIOD_M5, 3, JJ_SMC_M5_LOOKBACK, false);
   if(sh2 < 0 || sl2 < 0)
      return(false);
   int sh1 = JJ_SmcFindSwing(symbol, PERIOD_M5, sh2 + 1, JJ_SMC_M5_LOOKBACK, true);
   int sl1 = JJ_SmcFindSwing(symbol, PERIOD_M5, sl2 + 1, JJ_SMC_M5_LOOKBACK, false);
   if(sh1 < 0 || sl1 < 0)
      return(false);
   double h2 = iHigh(symbol, PERIOD_M5, sh2), h1 = iHigh(symbol, PERIOD_M5, sh1);
   double l2 = iLow(symbol, PERIOD_M5, sl2), l1 = iLow(symbol, PERIOD_M5, sl1);
   int swing_trend = (h2 > h1 && l2 > l1) ? 1 : ((h2 < h1 && l2 < l1) ? -1 : 0);
   int broken = 0;
   for(int k = 1; k <= 3 && broken == 0; k++)
     {
      double close_k = iClose(symbol, PERIOD_M5, k);
      if(k < sh2 && close_k > h2)
         broken = 1;
      else if(k < sl2 && close_k < l2)
         broken = -1;
     }
   s.structure = broken != 0 ? broken : swing_trend;
   s.broken = broken;
   s.m5_swing_high = h2;
   s.m5_swing_high_time = iTime(symbol, PERIOD_M5, sh2);
   s.m5_swing_low = l2;
   s.m5_swing_low_time = iTime(symbol, PERIOD_M5, sl2);
   if(broken > 0)
      s.structure_text = swing_trend >= 0 ? "BOS UP" : "CHoCH UP";
   else if(broken < 0)
      s.structure_text = swing_trend <= 0 ? "BOS DOWN" : "CHoCH DOWN";
   else
      s.structure_text = swing_trend > 0 ? "HH / HL" : (swing_trend < 0 ? "LH / LL" : "RANGE");

   //--- S2 liquidity sweep on M1 (swing levels and prior-day high/low)
   double pdh = iHigh(symbol, PERIOD_D1, 1);
   double pdl = iLow(symbol, PERIOD_D1, 1);
   for(int k = 1; k <= JJ_SMC_SWEEP_BARS && s.sweep == 0; k++)
     {
      double hi = iHigh(symbol, PERIOD_M1, k);
      double lo = iLow(symbol, PERIOD_M1, k);
      double cl = iClose(symbol, PERIOD_M1, k);
      if(hi <= 0.0 || lo <= 0.0 || cl <= 0.0)
         return(false);
      // the swept swing must have been confirmed before candle k
      int low_at = JJ_SmcFindSwing(symbol, PERIOD_M1, k + JJ_SMC_SWING_STRENGTH + 1,
                                   JJ_SMC_M1_LOOKBACK, false);
      int high_at = JJ_SmcFindSwing(symbol, PERIOD_M1, k + JJ_SMC_SWING_STRENGTH + 1,
                                    JJ_SMC_M1_LOOKBACK, true);
      double swing_low = low_at > 0 ? iLow(symbol, PERIOD_M1, low_at) : 0.0;
      double swing_high = high_at > 0 ? iHigh(symbol, PERIOD_M1, high_at) : 0.0;
      if(pdl > 0.0 && lo < pdl && cl > pdl)
        {
         s.sweep = 1;
         s.sweep_text = "PDL swept " + DoubleToString(pdl, digits);
        }
      else if(swing_low > 0.0 && lo < swing_low && cl > swing_low)
        {
         s.sweep = 1;
         s.sweep_text = "SSL swept " + DoubleToString(swing_low, digits);
        }
      else if(pdh > 0.0 && hi > pdh && cl < pdh)
        {
         s.sweep = -1;
         s.sweep_text = "PDH swept " + DoubleToString(pdh, digits);
        }
      else if(swing_high > 0.0 && hi > swing_high && cl < swing_high)
        {
         s.sweep = -1;
         s.sweep_text = "BSL swept " + DoubleToString(swing_high, digits);
        }
      if(s.sweep != 0)
         s.sweep_time = iTime(symbol, PERIOD_M1, k);
      if(s.sweep > 0)
        {
         s.sweep_trigger = hi;
         s.sweep_extreme = lo;
        }
      else if(s.sweep < 0)
        {
         s.sweep_trigger = lo;
         s.sweep_extreme = hi;
        }
     }

   //--- S3 fair value gaps on M1 (most recent unfilled of each side)
   for(int i = 1; i <= JJ_SMC_FVG_BARS; i++)
     {
      double low_i = iLow(symbol, PERIOD_M1, i), high_i = iHigh(symbol, PERIOD_M1, i);
      double low_a = iLow(symbol, PERIOD_M1, i + 2), high_a = iHigh(symbol, PERIOD_M1, i + 2);
      if(low_i <= 0.0 || high_i <= 0.0 || low_a <= 0.0 || high_a <= 0.0)
         return(false);
      if(!s.bull_fvg && low_i - high_a >= atr * JJ_SMC_FVG_MIN_ATR)
        {
         bool filled = false;
         for(int j = 1; j < i && !filled; j++)
            filled = iLow(symbol, PERIOD_M1, j) <= high_a;
         if(!filled)
           {
            s.bull_fvg = true;
            s.bull_fvg_top = low_i;
            s.bull_fvg_bottom = high_a;
           }
        }
      if(!s.bear_fvg && low_a - high_i >= atr * JJ_SMC_FVG_MIN_ATR)
        {
         bool filled = false;
         for(int j = 1; j < i && !filled; j++)
            filled = iHigh(symbol, PERIOD_M1, j) >= low_a;
         if(!filled)
           {
            s.bear_fvg = true;
            s.bear_fvg_top = low_a;
            s.bear_fvg_bottom = high_i;
           }
        }
     }

   //--- S4 order blocks on M1
   for(int d = 1; d <= JJ_SMC_OB_BARS; d++)
     {
      double open_d = iOpen(symbol, PERIOD_M1, d), close_d = iClose(symbol, PERIOD_M1, d);
      int hi_at = iHighest(symbol, PERIOD_M1, MODE_HIGH, 5, d + 1);
      int lo_at = iLowest(symbol, PERIOD_M1, MODE_LOW, 5, d + 1);
      if(hi_at < 0 || lo_at < 0)
         continue;
      double prior_high = iHigh(symbol, PERIOD_M1, hi_at);
      double prior_low = iLow(symbol, PERIOD_M1, lo_at);
      bool bull_displacement = !s.bull_ob &&
                               close_d - open_d >= atr * JJ_SMC_OB_DISPLACE_ATR &&
                               close_d > prior_high;
      bool bear_displacement = !s.bear_ob &&
                               open_d - close_d >= atr * JJ_SMC_OB_DISPLACE_ATR &&
                               close_d < prior_low;
      for(int c = d + 1; c <= d + 4 && (bull_displacement || bear_displacement); c++)
        {
         double o = iOpen(symbol, PERIOD_M1, c), cl = iClose(symbol, PERIOD_M1, c);
         double top = iHigh(symbol, PERIOD_M1, c), bottom = iLow(symbol, PERIOD_M1, c);
         if(bull_displacement && cl < o)
           {
            bool broken_ob = false;
            for(int j = 1; j <= d && !broken_ob; j++)
               broken_ob = iClose(symbol, PERIOD_M1, j) < bottom;
            if(!broken_ob)
              {
               s.bull_ob = true;
               s.bull_ob_time = iTime(symbol, PERIOD_M1, c);
               s.bull_ob_top = top;
               s.bull_ob_bottom = bottom;
              }
            bull_displacement = false;
           }
         if(bear_displacement && cl > o)
           {
            bool broken_ob = false;
            for(int j = 1; j <= d && !broken_ob; j++)
               broken_ob = iClose(symbol, PERIOD_M1, j) > top;
            if(!broken_ob)
              {
               s.bear_ob = true;
               s.bear_ob_time = iTime(symbol, PERIOD_M1, c);
               s.bear_ob_top = top;
               s.bear_ob_bottom = bottom;
              }
            bear_displacement = false;
           }
        }
     }

   //--- S5 premium / discount inside the M15 dealing range
   int range_hi_at = iHighest(symbol, PERIOD_M15, MODE_HIGH, JJ_SMC_RANGE_BARS, 1);
   int range_lo_at = iLowest(symbol, PERIOD_M15, MODE_LOW, JJ_SMC_RANGE_BARS, 1);
   if(range_hi_at < 0 || range_lo_at < 0)
      return(false);
   double range_high = iHigh(symbol, PERIOD_M15, range_hi_at);
   double range_low = iLow(symbol, PERIOD_M15, range_lo_at);
   s.range_high = range_high;
   s.range_low = range_low;
   s.range_from = iTime(symbol, PERIOD_M15, JJ_SMC_RANGE_BARS);
   if(range_high > range_low)
      s.range_pos = MathMax(0.0, MathMin(1.0, (price - range_low) / (range_high - range_low)));
   int pct = (int)MathRound(s.range_pos * 100.0);
   if(s.range_pos < 0.45)
      s.zone_text = "DISCOUNT " + IntegerToString(pct) + "%";
   else if(s.range_pos > 0.55)
      s.zone_text = "PREMIUM " + IntegerToString(pct) + "%";
   else
      s.zone_text = "EQUILIBRIUM " + IntegerToString(pct) + "%";

   //--- S6 session
   JJ_SmcSession(utc_now, s.session_text, s.killzone);

   //--- confluence score (documented weights, total 100 per side)
   s.level_buy = level_buy;
   s.level_sell = level_sell;
   if(flow_buy)           { s.buy_points += 25;  s.buy_reasons += "flow "; }
   if(flow_sell)          { s.sell_points += 25; s.sell_reasons += "flow "; }
   if(s.structure > 0)    { s.buy_points += 20;  s.buy_reasons += "structure "; }
   if(s.structure < 0)    { s.sell_points += 20; s.sell_reasons += "structure "; }
   if(s.sweep > 0)        { s.buy_points += 15;  s.buy_reasons += "sweep "; }
   if(s.sweep < 0)        { s.sell_points += 15; s.sell_reasons += "sweep "; }
   if(s.bull_fvg)         { s.buy_points += 10;  s.buy_reasons += "FVG "; }
   if(s.bear_fvg)         { s.sell_points += 10; s.sell_reasons += "FVG "; }
   if(s.bull_ob)          { s.buy_points += 5;   s.buy_reasons += "OB "; }
   if(s.bear_ob)          { s.sell_points += 5;  s.sell_reasons += "OB "; }
   if(level_buy)          { s.buy_points += 10;  s.buy_reasons += "level "; }
   if(level_sell)         { s.sell_points += 10; s.sell_reasons += "level "; }
   if(s.range_pos < 0.45) { s.buy_points += 10;  s.buy_reasons += "discount "; }
   if(s.range_pos > 0.55) { s.sell_points += 10; s.sell_reasons += "premium "; }
   if(s.killzone)
     {
      s.buy_points += 5;
      s.sell_points += 5;
      s.buy_reasons += "killzone";
      s.sell_reasons += "killzone";
     }
   s.ready = true;
   return(true);
  }

#endif
