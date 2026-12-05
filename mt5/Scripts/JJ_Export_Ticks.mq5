//+------------------------------------------------------------------+
//| Export real ticks of this chart's symbol for the gold lab          |
//| (exit rules inside a candle cannot be tested on M1 bars).          |
//| Drag onto the chart, wait for "done". Sends no orders.             |
//| Output: MQL5/Files/jj_ticks_<symbol>.csv  (utc-like server ms,bid,ask)
//+------------------------------------------------------------------+
#property script_show_inputs
input int DaysBack = 15;

void OnStart()
  {
   string file = "jj_ticks_" + _Symbol + ".csv";
   int handle = FileOpen(file, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(handle == INVALID_HANDLE)
     {
      Print("JJ ticks: cannot write ", file, " error ", GetLastError());
      return;
     }
   long total = 0;
   datetime today = (datetime)(TimeTradeServer() / 86400 * 86400);
   for(int day = MathMax(1, MathMin(60, DaysBack)); day >= 0 && !IsStopped(); day--)
     {
      ulong from = (ulong)(today - day * 86400) * 1000;
      MqlTick ticks[];
      int got = -1;
      for(int attempt = 0; attempt < 10 && got < 0 && !IsStopped(); attempt++)
        {
         ResetLastError();
         got = CopyTicksRange(_Symbol, ticks, COPY_TICKS_INFO, from, from + 86400000 - 1);
         if(got < 0)
            Sleep(2000);   // history is still downloading
        }
      for(int i = 0; i < got; i++)
         FileWriteString(handle, IntegerToString(ticks[i].time_msc) + "," +
                         DoubleToString(ticks[i].bid, _Digits) + "," +
                         DoubleToString(ticks[i].ask, _Digits) + "\n");
      total += MathMax(0, got);
      Comment("JJ ticks: ", day, " days left, ", total, " ticks");
      Print("JJ ticks ", TimeToString((datetime)(from / 1000), TIME_DATE), ": ", got);
     }
   FileClose(handle);
   Comment("");
   Alert("JJ ticks done: ", total, " ticks in MQL5/Files/", file);
  }
