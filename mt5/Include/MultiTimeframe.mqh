//+------------------------------------------------------------------+
//| JJ trend on five timeframes: M5, M15, H1, H4, D1 (closed candles)  |
//|                                                                    |
//| up   = EMA20 above EMA50 and the last close above EMA20            |
//| down = the opposite, otherwise no trend                            |
//| Same rule as ~/.jj-ea-work/2026-12-02-gold-lab/mtf.py, which was   |
//| tested on Jun 2025 - Dec 2026 (documentation/STRATEGY_LIBRARY.md). |
//+------------------------------------------------------------------+
#ifndef JJ_MULTI_TIMEFRAME_MQH
#define JJ_MULTI_TIMEFRAME_MQH

#define JJ_MTF_COUNT 5
ENUM_TIMEFRAMES JJ_MTF_PERIOD[JJ_MTF_COUNT] = {PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1};
string          JJ_MTF_NAME[JJ_MTF_COUNT] = {"M5", "M15", "H1", "H4", "D1"};

struct JJMtf
  {
   bool   ready;
   int    trend[JJ_MTF_COUNT];   // +1 up, -1 down, 0 none
   int    sum;                   // -5 .. +5
   double atr_h1;                // ATR(14) of the last closed H1 candle
   string text;                  // "M5+ M15+ H1- H4- D1-"
  };

JJMtf    g_mtf;
datetime g_mtf_bar = 0;
int      g_mtf_fast[JJ_MTF_COUNT];
int      g_mtf_slow[JJ_MTF_COUNT];
int      g_mtf_atr = INVALID_HANDLE;

bool JJ_MtfInit(const string symbol)
  {
   g_mtf.ready = false;
   g_mtf.sum = 0;
   g_mtf.atr_h1 = 0.0;
   g_mtf.text = "loading";
   g_mtf_bar = 0;
   bool ok = true;
   for(int i = 0; i < JJ_MTF_COUNT; i++)
     {
      g_mtf.trend[i] = 0;
      g_mtf_fast[i] = iMA(symbol, JJ_MTF_PERIOD[i], 20, 0, MODE_EMA, PRICE_CLOSE);
      g_mtf_slow[i] = iMA(symbol, JJ_MTF_PERIOD[i], 50, 0, MODE_EMA, PRICE_CLOSE);
      ok = ok && g_mtf_fast[i] != INVALID_HANDLE && g_mtf_slow[i] != INVALID_HANDLE;
     }
   g_mtf_atr = iATR(symbol, PERIOD_H1, 14);
   return(ok && g_mtf_atr != INVALID_HANDLE);
  }

void JJ_MtfRelease()
  {
   for(int i = 0; i < JJ_MTF_COUNT; i++)
     {
      if(g_mtf_fast[i] != INVALID_HANDLE)
         IndicatorRelease(g_mtf_fast[i]);
      if(g_mtf_slow[i] != INVALID_HANDLE)
         IndicatorRelease(g_mtf_slow[i]);
      g_mtf_fast[i] = INVALID_HANDLE;
      g_mtf_slow[i] = INVALID_HANDLE;
     }
   if(g_mtf_atr != INVALID_HANDLE)
      IndicatorRelease(g_mtf_atr);
   g_mtf_atr = INVALID_HANDLE;
  }

// recalculated once per new M1 candle; retried every tick until all data is there
void JJ_MtfRefresh(const string symbol)
  {
   datetime bar = iTime(symbol, PERIOD_M1, 0);
   if(g_mtf.ready && bar == g_mtf_bar)
      return;
   g_mtf.ready = false;
   int sum = 0;
   string text = "";
   double value[1];
   for(int i = 0; i < JJ_MTF_COUNT; i++)
     {
      // EMA50 needs real history behind it, as in the test (60 closed candles)
      if(Bars(symbol, JJ_MTF_PERIOD[i]) < 62 || CopyBuffer(g_mtf_fast[i], 0, 1, 1, value) != 1)
         return;
      double fast = value[0];
      if(CopyBuffer(g_mtf_slow[i], 0, 1, 1, value) != 1)
         return;
      double slow = value[0];
      double close = iClose(symbol, JJ_MTF_PERIOD[i], 1);
      if(close <= 0.0 || fast <= 0.0 || slow <= 0.0 || fast == EMPTY_VALUE || slow == EMPTY_VALUE)
         return;
      int trend = fast > slow && close > fast ? 1 : (fast < slow && close < fast ? -1 : 0);
      g_mtf.trend[i] = trend;
      sum += trend;
      text += (i > 0 ? " " : "") + JJ_MTF_NAME[i] + (trend > 0 ? "+" : (trend < 0 ? "-" : "0"));
     }
   if(CopyBuffer(g_mtf_atr, 0, 1, 1, value) != 1 || value[0] <= 0.0 || value[0] == EMPTY_VALUE)
      return;
   g_mtf.atr_h1 = value[0];
   g_mtf.sum = sum;
   g_mtf.text = text;
   g_mtf_bar = bar;
   g_mtf.ready = true;
  }

#endif
