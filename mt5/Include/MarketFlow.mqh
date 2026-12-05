//+------------------------------------------------------------------+
//| JJ market-flow analysis                                            |
//|                                                                    |
//| One score from -100 (strong sell flow) to +100 (strong buy flow),  |
//| built from closed bars only (no repainting):                       |
//|   M15 EMA50 side ............ +/-15                                |
//|   M5 EMA21/EMA50 stack ...... +/-20                                |
//|   M5 EMA50 slope ............ +/-10                                |
//|   M1 EMA8/EMA21 stack ....... +/-15                                |
//|   M1 close vs EMA21 ......... +/-5                                 |
//|   M1 swing structure (HH/HL vs LH/LL over 6 bars) ... +/-15        |
//|   M1 RSI(7) momentum ........ +/-10                                |
//| Then a regime gate: ADX (M1+M5) for trend strength, ATR versus its |
//| 50-bar average for spikes and dead markets.                        |
//+------------------------------------------------------------------+
#ifndef JJ_MARKET_FLOW_MQH
#define JJ_MARKET_FLOW_MQH

enum JJ_FLOW_STATE
  {
   JJ_FLOW_NOT_READY = 0,
   JJ_FLOW_STRONG_UP,
   JJ_FLOW_UP,
   JJ_FLOW_RANGE,
   JJ_FLOW_DOWN,
   JJ_FLOW_STRONG_DOWN,
   JJ_FLOW_CHOPPY,
   JJ_FLOW_SPIKE,
   JJ_FLOW_QUIET
  };

struct JJMarketFlow
  {
   bool          ready;
   int           score;        // -100 .. +100
   double        adx;          // mean of M1 and M5 ADX(14)
   double        atr;          // M1 ATR(14), last closed bar
   double        atr_average;  // mean of the last 50 ATR values
   double        rsi;          // M1 RSI(7), last closed bar
   double        ema_m1;       // M1 EMA(21), last closed bar (stretch filter)
   double        ema_m1_fast;  // M1 EMA(8), last closed bar (pullback zone)
   bool          tradeable;    // regime allows new entries
   JJ_FLOW_STATE state;
   string        label;
   string        detail;
  };

#define JJ_FLOW_MAX_POINTS   90.0
#define JJ_FLOW_ATR_BARS     50
#define JJ_FLOW_QUIET_RATIO  0.40

int g_flow_m1_fast  = INVALID_HANDLE;   // M1 EMA 8
int g_flow_m1_slow  = INVALID_HANDLE;   // M1 EMA 21
int g_flow_m5_fast  = INVALID_HANDLE;   // M5 EMA 21
int g_flow_m5_slow  = INVALID_HANDLE;   // M5 EMA 50
int g_flow_m15_slow = INVALID_HANDLE;   // M15 EMA 50
int g_flow_adx_m1   = INVALID_HANDLE;   // M1 ADX 14
int g_flow_adx_m5   = INVALID_HANDLE;   // M5 ADX 14
int g_flow_atr_m1   = INVALID_HANDLE;   // M1 ATR 14
int g_flow_rsi_m1   = INVALID_HANDLE;   // M1 RSI 7

void JJ_FlowReset(JJMarketFlow &flow)
  {
   flow.ready = false;
   flow.ema_m1 = 0.0;
   flow.ema_m1_fast = 0.0;
   flow.score = 0;
   flow.adx = 0.0;
   flow.atr = 0.0;
   flow.atr_average = 0.0;
   flow.rsi = 50.0;
   flow.tradeable = false;
   flow.state = JJ_FLOW_NOT_READY;
   flow.label = "ANALYSING";
   flow.detail = "waiting for closed bars";
  }

void JJ_FlowReleaseOne(int &handle)
  {
   if(handle != INVALID_HANDLE)
      IndicatorRelease(handle);
   handle = INVALID_HANDLE;
  }

int g_flow_atr_hour = INVALID_HANDLE;  // M1 ATR over the last 60 bars
int g_flow_atr_day = INVALID_HANDLE;   // M1 ATR over the last 1440 bars, for the market speed

void JJ_FlowRelease()
  {
   JJ_FlowReleaseOne(g_flow_m1_fast);
   JJ_FlowReleaseOne(g_flow_m1_slow);
   JJ_FlowReleaseOne(g_flow_m5_fast);
   JJ_FlowReleaseOne(g_flow_m5_slow);
   JJ_FlowReleaseOne(g_flow_m15_slow);
   JJ_FlowReleaseOne(g_flow_adx_m1);
   JJ_FlowReleaseOne(g_flow_adx_m5);
   JJ_FlowReleaseOne(g_flow_atr_m1);
   JJ_FlowReleaseOne(g_flow_atr_day);
   JJ_FlowReleaseOne(g_flow_atr_hour);
   JJ_FlowReleaseOne(g_flow_rsi_m1);
  }

bool JJ_FlowInit(const string symbol)
  {
   JJ_FlowRelease();
   g_flow_m1_fast  = iMA(symbol, PERIOD_M1, 8, 0, MODE_EMA, PRICE_CLOSE);
   g_flow_m1_slow  = iMA(symbol, PERIOD_M1, 21, 0, MODE_EMA, PRICE_CLOSE);
   g_flow_m5_fast  = iMA(symbol, PERIOD_M5, 21, 0, MODE_EMA, PRICE_CLOSE);
   g_flow_m5_slow  = iMA(symbol, PERIOD_M5, 50, 0, MODE_EMA, PRICE_CLOSE);
   g_flow_m15_slow = iMA(symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   g_flow_adx_m1   = iADX(symbol, PERIOD_M1, 14);
   g_flow_adx_m5   = iADX(symbol, PERIOD_M5, 14);
   g_flow_atr_m1   = iATR(symbol, PERIOD_M1, 14);
   g_flow_atr_hour = iATR(symbol, PERIOD_M1, 60);
   g_flow_atr_day  = iATR(symbol, PERIOD_M1, 1440);
   g_flow_rsi_m1   = iRSI(symbol, PERIOD_M1, 7, PRICE_CLOSE);
   if(g_flow_m1_fast == INVALID_HANDLE || g_flow_m1_slow == INVALID_HANDLE ||
      g_flow_m5_fast == INVALID_HANDLE || g_flow_m5_slow == INVALID_HANDLE ||
      g_flow_m15_slow == INVALID_HANDLE || g_flow_adx_m1 == INVALID_HANDLE ||
      g_flow_adx_m5 == INVALID_HANDLE || g_flow_atr_m1 == INVALID_HANDLE ||
      g_flow_rsi_m1 == INVALID_HANDLE)
     {
      JJ_FlowRelease();
      return(false);
     }
   return(true);
  }

bool JJ_FlowValue(const int handle, const int shift, double &value)
  {
   double buffer[];
   ArraySetAsSeries(buffer, true);
   if(CopyBuffer(handle, 0, shift, 1, buffer) != 1)
      return(false);
   value = buffer[0];
   return(MathIsValidNumber(value) && value != EMPTY_VALUE);
  }

// how fast the market moves against its last day, 0 = not known yet
double JJ_FlowSpeed()
  {
   double now = 0.0;
   double day = 0.0;
   if(g_flow_atr_day == INVALID_HANDLE || !JJ_FlowValue(g_flow_atr_m1, 1, now) ||
      !JJ_FlowValue(g_flow_atr_day, 1, day) || day <= 0.0)
      return(0.0);
   return(now / day);
  }

int JJ_FlowSign(const double a, const double b)
  {
   if(a > b)
      return(1);
   if(a < b)
      return(-1);
   return(0);
  }

string JJ_FlowSigned(const int value)
  {
   return(value > 0 ? "+" + IntegerToString(value) : IntegerToString(value));
  }

bool JJ_FlowCompute(const string symbol,
                    const double min_adx,
                    const double spike_ratio,
                    const int min_score,
                    const int strong_score,
                    JJMarketFlow &flow)
  {
   JJ_FlowReset(flow);

   double m1_fast = 0.0, m1_slow = 0.0, m5_fast = 0.0, m5_slow = 0.0;
   double m5_slow_prev = 0.0, m15_slow = 0.0, adx_m1 = 0.0, adx_m5 = 0.0;
   double rsi = 0.0;
   double atr_values[];
   ArraySetAsSeries(atr_values, true);
   if(!JJ_FlowValue(g_flow_m1_fast, 1, m1_fast) ||
      !JJ_FlowValue(g_flow_m1_slow, 1, m1_slow) ||
      !JJ_FlowValue(g_flow_m5_fast, 1, m5_fast) ||
      !JJ_FlowValue(g_flow_m5_slow, 1, m5_slow) ||
      !JJ_FlowValue(g_flow_m5_slow, 2, m5_slow_prev) ||
      !JJ_FlowValue(g_flow_m15_slow, 1, m15_slow) ||
      !JJ_FlowValue(g_flow_adx_m1, 1, adx_m1) ||
      !JJ_FlowValue(g_flow_adx_m5, 1, adx_m5) ||
      !JJ_FlowValue(g_flow_rsi_m1, 1, rsi) ||
      CopyBuffer(g_flow_atr_m1, 0, 1, JJ_FLOW_ATR_BARS, atr_values) != JJ_FLOW_ATR_BARS)
      return(false);

   double close_m1 = iClose(symbol, PERIOD_M1, 1);
   double close_m5 = iClose(symbol, PERIOD_M5, 1);
   double close_m15 = iClose(symbol, PERIOD_M15, 1);
   if(close_m1 <= 0.0 || close_m5 <= 0.0 || close_m15 <= 0.0)
      return(false);

   // swing structure over the last 6 closed M1 bars
   int structure = 0;
   for(int shift = 1; shift <= 5; shift++)
     {
      double high_now = iHigh(symbol, PERIOD_M1, shift);
      double high_before = iHigh(symbol, PERIOD_M1, shift + 1);
      double low_now = iLow(symbol, PERIOD_M1, shift);
      double low_before = iLow(symbol, PERIOD_M1, shift + 1);
      if(high_now <= 0.0 || high_before <= 0.0 || low_now <= 0.0 || low_before <= 0.0)
         return(false);
      structure += JJ_FlowSign(high_now, high_before);   // HH +1, LH -1
      structure += JJ_FlowSign(low_now, low_before);     // HL +1, LL -1
     }

   double atr_sum = 0.0;
   for(int index = 0; index < JJ_FLOW_ATR_BARS; index++)
      atr_sum += atr_values[index];
   flow.atr = atr_values[0];
   flow.atr_average = atr_sum / JJ_FLOW_ATR_BARS;
   flow.ema_m1 = m1_slow;
   flow.ema_m1_fast = m1_fast;
   if(flow.atr <= 0.0 || flow.atr_average <= 0.0)
      return(false);

   double points = 0.0;
   points += 15.0 * JJ_FlowSign(close_m15, m15_slow);
   if(m5_fast > m5_slow && close_m5 > m5_fast)
      points += 20.0;
   else if(m5_fast < m5_slow && close_m5 < m5_fast)
      points -= 20.0;
   points += 10.0 * JJ_FlowSign(m5_slow, m5_slow_prev);
   points += 15.0 * JJ_FlowSign(m1_fast, m1_slow);
   points += 5.0 * JJ_FlowSign(close_m1, m1_slow);
   points += 1.5 * structure;
   if(rsi > 55.0)
      points += 10.0;
   else if(rsi < 45.0)
      points -= 10.0;

   flow.score = (int)MathRound(points * 100.0 / JJ_FLOW_MAX_POINTS);
   flow.score = MathMax(-100, MathMin(100, flow.score));
   flow.adx = (adx_m1 + adx_m5) / 2.0;
   flow.rsi = rsi;
   flow.ready = true;
   flow.tradeable = true;

   if(flow.atr > flow.atr_average * spike_ratio)
     {
      flow.state = JJ_FLOW_SPIKE;
      flow.label = "SPIKE";
      flow.tradeable = false;
     }
   else if(flow.atr < flow.atr_average * JJ_FLOW_QUIET_RATIO)
     {
      flow.state = JJ_FLOW_QUIET;
      flow.label = "TOO QUIET";
      flow.tradeable = false;
     }
   else if(flow.adx < min_adx)
     {
      flow.state = JJ_FLOW_CHOPPY;
      flow.label = "CHOPPY";
      flow.tradeable = false;
     }
   else if(flow.score >= strong_score)
     {
      flow.state = JJ_FLOW_STRONG_UP;
      flow.label = "STRONG UP";
     }
   else if(flow.score >= min_score)
     {
      flow.state = JJ_FLOW_UP;
      flow.label = "UP";
     }
   else if(flow.score <= -strong_score)
     {
      flow.state = JJ_FLOW_STRONG_DOWN;
      flow.label = "STRONG DOWN";
     }
   else if(flow.score <= -min_score)
     {
      flow.state = JJ_FLOW_DOWN;
      flow.label = "DOWN";
     }
   else
     {
      flow.state = JJ_FLOW_RANGE;
      flow.label = "RANGE";
     }

   flow.detail = "ADX " + DoubleToString(flow.adx, 0) +
                 "  |  RSI " + DoubleToString(flow.rsi, 0) +
                 "  |  ATR " + DoubleToString(flow.atr, (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS));
   return(true);
  }

#endif
