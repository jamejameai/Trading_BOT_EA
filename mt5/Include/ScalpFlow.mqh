//+------------------------------------------------------------------+
//| Market flow view: what the market does now, drawn as a line chart. |
//|                                                                    |
//| Trained and judged on 18 months of M1 gold (flowtrain.py):         |
//|  - how far price travels in 15 minutes can be estimated: the truth |
//|    was within x1.5 of the estimate 70% of the time (learned) and   |
//|    71% (judged on June to December 2026)                           |
//|  - which way it goes cannot: strong flow did not continue more     |
//|    often. The view describes, it never decides a trade.            |
//| Pure maths and drawing: the engine fills JJFlowView.               |
//+------------------------------------------------------------------+
#ifndef JJ_SCALP_FLOW_MQH
#define JJ_SCALP_FLOW_MQH

#include <Canvas/Canvas.mqh>

#define JJ_FLOWV_POINTS   121    // closed candles plus the live price (2 hours)
#define JJ_FLOWV_AHEAD    15     // minutes of the expected move
#define JJ_FLOWV_TAGS     6

struct JJFlowView
  {
   bool   ready;
   int    count;                  // points in close[] and ema[], the last one is live
   double close[JJ_FLOWV_POINTS];
   double ema[JJ_FLOWV_POINTS];
   double high;                   // last hour
   double low;
   double buy_at;                 // candle close that gives the signal, 0 = not now
   double sell_at;
   double entry;                  // newest open trade, 0 = none
   double range;                  // expected high - low of the next 15 minutes
   int    digits;
  };

// expected high - low of the next 15 minutes, from the M1 ATR of 14, 60 and 1440 candles and the server hour
double JJ_ExpectedRange(const double atr14, const double atr60, const double atr1440, const int hour)
  {
   double by_hour[24] = {0.0, -0.097, 0.004, 0.007, -0.065, -0.197, -0.199, -0.030, -0.016, -0.088, -0.061, -0.143,
                         -0.110, -0.091, -0.012, 0.114, 0.133, -0.025, -0.094, -0.137, -0.099, -0.144, -0.124, -0.340};
   if(atr14 <= 0.0 || atr60 <= 0.0 || atr1440 <= 0.0 || hour < 0 || hour > 23)
      return(0.0);
   return(MathExp(1.445 + 0.438 * MathLog(atr14) + 0.280 * MathLog(atr60) + 0.258 * MathLog(atr1440) + by_hour[hour]));
  }

// -100 strong down .. +100 strong up: trend of M5, M15, H1 (45), last 15 minutes in H1 ATR (30), place in the hour (25)
int JJ_FlowScore(const int trend_sum, const double move15_atr, const double place)
  {
   double move = move15_atr > 1.0 ? 1.0 : (move15_atr < -1.0 ? -1.0 : move15_atr);
   double spot = place > 1.0 ? 1.0 : (place < -1.0 ? -1.0 : place);
   return((int)MathRound(15.0 * trend_sum + 30.0 * move + 25.0 * spot));
  }

// 1 = straight line, 0 = back and forth: net move / path of the last steps
double JJ_FlowEfficiency(const double &price[], const int count, const int steps)
  {
   int from = count - 1 - steps;
   if(from < 0)
      from = 0;
   double path = 0.0;
   for(int i = from + 1; i < count; i++)
      path += MathAbs(price[i] - price[i - 1]);
   return(path > 0.0 ? MathAbs(price[count - 1] - price[from]) / path : 0.0);
  }

// how often the next 15 minutes closed up after this state, %, June to December 2026 (judged part).
// The error is 2 to 6 points, 15 for WILD: none of these is an edge.
int JJ_FlowPastUp(const int state)
  {
   int past[6] = {52, 48, 50, 49, 47, 49};      // FALLING, RISING, WILD, DOWN, UP, RANGE
   int index = state == -2 ? 0 : (state == 2 ? 1 : (state == 3 ? 2 : (state == -1 ? 3 : (state == 1 ? 4 : 5))));
   return(past[index]);
  }

//--- drawing -------------------------------------------------------------------
int JJ_FlowY(const double price, const double bottom, const double top, const int y1, const int y2)
  {
   return(y2 - (int)MathRound((price - bottom) / (top - bottom) * (y2 - y1)));
  }

void JJ_FlowDash(CCanvas &cv, const int x1, const int x2, const int y, const int step, const uint clr)
  {
   for(int x = x1; x < x2; x += 2 * step)
      cv.LineHorizontal(x, (int)MathMin(x2, x + step), y, clr);
  }

// unit = pixels per 96-DPI unit, so the picture grows with the panel
void JJ_FlowDraw(CCanvas &cv, const JJFlowView &v, const double unit, const int font_tenths, const color bg,
                 const color grid, const color text, const color muted, const color up, const color down,
                 const color line, const color warn)
  {
   int w = cv.Width();
   int h = cv.Height();
   cv.Erase(COLOR2RGB(bg));
   cv.FontSet("Arial", -font_tenths);
   if(!v.ready || v.count < 10)
     {
      cv.TextOut(w / 2, h / 2, "loading the last two hours", COLOR2RGB(muted), TA_CENTER | TA_VCENTER);
      cv.Update(false);
      return;
     }
   int left = (int)(4 * unit);
   int right = w - (int)(68 * unit);                 // price tags live right of here
   int y1 = (int)(8 * unit);
   int y2 = h - (int)(15 * unit);
   double last = v.close[v.count - 1];
   double top = MathMax(v.high, last + v.range * 0.5);
   double bottom = MathMin(v.low, last - v.range * 0.5);
   for(int i = 0; i < v.count; i++)
     {
      top = MathMax(top, v.close[i]);
      bottom = MathMin(bottom, v.close[i]);
     }
   double room = MathMax(top - bottom, 0.01);
   if(v.sell_at > top && v.sell_at - top < room * 0.5)
      top = v.sell_at;
   if(v.buy_at > 0.0 && v.buy_at < bottom && bottom - v.buy_at < room * 0.5)
      bottom = v.buy_at;
   room = MathMax(top - bottom, 0.01);
   top += room * 0.04;
   bottom -= room * 0.04;
   double per_minute = (double)(right - left) / (v.count - 1 + JJ_FLOWV_AHEAD);
   int now_x = left + (int)MathRound((v.count - 1) * per_minute);

   for(int g = 0; g <= 4; g++)
      cv.LineHorizontal(left, right, y1 + (y2 - y1) * g / 4, COLOR2RGB(grid));
   for(int m = 0; m < v.count; m += 30)
      cv.LineVertical(now_x - (int)MathRound(m * per_minute), y1, y2, COLOR2RGB(grid));

   // usual travel of the next 15 minutes: a range, not a direction
   int now_y = JJ_FlowY(last, bottom, top, y1, y2);
   for(int x = now_x; x <= right; x++)
     {
      double part = right > now_x ? MathSqrt((double)(x - now_x) / (right - now_x)) : 1.0;
      cv.LineVertical(x, JJ_FlowY(last + v.range * 0.5 * part, bottom, top, y1, y2),
                      JJ_FlowY(last - v.range * 0.5 * part, bottom, top, y1, y2), COLOR2RGB(grid));
     }

   // average and price
   int thick = (int)MathMax(1, MathRound(1.4 * unit));
   color price_clr = last >= v.ema[v.count - 1] ? up : down;
   for(int i = 1; i < v.count; i++)
     {
      int xa = left + (int)MathRound((i - 1) * per_minute);
      int xb = left + (int)MathRound(i * per_minute);
      cv.LineAA(xa, JJ_FlowY(v.ema[i - 1], bottom, top, y1, y2), xb, JJ_FlowY(v.ema[i], bottom, top, y1, y2),
                COLOR2RGB(warn));
      cv.LineThick(xa, JJ_FlowY(v.close[i - 1], bottom, top, y1, y2), xb, JJ_FlowY(v.close[i], bottom, top, y1, y2),
                   COLOR2RGB(line), thick, UINT_MAX, LINE_END_ROUND);
     }
   cv.FillCircle(now_x, now_y, (int)MathRound(2.5 * unit), COLOR2RGB(price_clr));

   // tags on the right, the most important first; a tag that would cover another one is left out
   double at[JJ_FLOWV_TAGS];
   string name[JJ_FLOWV_TAGS];
   color clr[JJ_FLOWV_TAGS];
   at[0] = last;       name[0] = "";       clr[0] = price_clr;
   at[1] = v.entry;    name[1] = "IN ";    clr[1] = text;
   at[2] = v.sell_at;  name[2] = "SELL ";  clr[2] = down;
   at[3] = v.buy_at;   name[3] = "BUY ";   clr[3] = up;
   at[4] = v.high;     name[4] = "H ";     clr[4] = muted;
   at[5] = v.low;      name[5] = "L ";     clr[5] = muted;
   int used[JJ_FLOWV_TAGS];
   int placed = 0;
   int gap = (int)(10 * unit);
   for(int i = 0; i < JJ_FLOWV_TAGS; i++)
     {
      if(at[i] <= 0.0 || at[i] > top || at[i] < bottom)
         continue;
      int y = JJ_FlowY(at[i], bottom, top, y1, y2);
      if(i > 0)
         JJ_FlowDash(cv, left, right, y, (int)MathMax(2, 2 * unit), COLOR2RGB(clr[i]));
      bool covered = false;
      for(int k = 0; k < placed; k++)
         covered = covered || MathAbs(used[k] - y) < gap;
      if(covered)
         continue;
      used[placed] = y;
      placed++;
      if(i == 0)
         cv.FillRectangle(right + (int)(2 * unit), y - (int)(6 * unit), w - 1, y + (int)(6 * unit), COLOR2RGB(clr[0]));
      cv.TextOut(right + (int)(5 * unit), y, name[i] + DoubleToString(at[i], v.digits),
                 COLOR2RGB(i == 0 ? bg : clr[i]), TA_LEFT | TA_VCENTER);
     }

   int base = h - (int)(7 * unit);
   for(int m = 30; m < v.count; m += 30)
      cv.TextOut(now_x - (int)MathRound(m * per_minute), base, "-" + IntegerToString(m) + "m", COLOR2RGB(muted),
                 (m * per_minute > now_x - left - 14 * unit ? TA_LEFT : TA_CENTER) | TA_VCENTER);
   cv.TextOut(now_x, base, "now", COLOR2RGB(text), TA_CENTER | TA_VCENTER);
   cv.TextOut(right, base, "+15m", COLOR2RGB(muted), TA_CENTER | TA_VCENTER);
   cv.Update(false);
  }

#endif
