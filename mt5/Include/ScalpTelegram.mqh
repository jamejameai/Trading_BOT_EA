//+------------------------------------------------------------------+
//| JJ event files for the Telegram helper (telegram/jj_telegram.py)   |
//|                                                                    |
//| The EA never talks to the internet: a slow request could delay a   |
//| stop. It only writes two small files in MQL5/Files:                |
//|   jj_events.jsonl  one JSON line per event (signal, open, locked,  |
//|                    closed, start)                                  |
//|   jj_status.json   snapshot every 5 seconds                        |
//| No token and no chat id in here. Nothing is read back, so Telegram |
//| cannot place, change or close a trade.                             |
//+------------------------------------------------------------------+
#ifndef JJ_SCALP_TELEGRAM_MQH
#define JJ_SCALP_TELEGRAM_MQH

#define JJ_TG_EVENTS "jj_events.jsonl"
#define JJ_TG_STATUS "jj_status.json"
#define JJ_TG_BARS   "jj_m1.csv"      // closed M1 candles: utc,open,high,low,close (for the stop check)
#define JJ_TG_BARS_START 14400        // candles written when the EA starts

string JJ_TgText(const string key, const string value)
  {
   string clean = value;
   StringReplace(clean, "\\", "/");
   StringReplace(clean, "\"", "'");
   StringReplace(clean, "\n", " ");
   return(",\"" + key + "\":\"" + clean + "\"");
  }

string JJ_TgNumber(const string key, const double value, const int digits)
  {
   return(",\"" + key + "\":" + DoubleToString(MathIsValidNumber(value) ? value : 0.0, digits));
  }

bool JJ_TgWrite(const string file, const string line, const bool append)
  {
   if(MQLInfoInteger(MQL_TESTER) != 0)
      return(false);
   int flags = FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ | FILE_SHARE_WRITE;
   int handle = FileOpen(file, append ? flags | FILE_READ : flags, 0, CP_UTF8);
   if(handle == INVALID_HANDLE)
      return(false);
   if(append)
      FileSeek(handle, 0, SEEK_END);
   FileWriteString(handle, line + "\n");
   FileClose(handle);
   return(true);
  }

bool JJ_TgEvent(const string type, const string fields)
  {
   return(JJ_TgWrite(JJ_TG_EVENTS, "{\"utc\":" + IntegerToString((long)TimeGMT()) + ",\"type\":\"" + type + "\"" +
              JJ_TgText("symbol", _Symbol) + fields + "}", true));
  }

void JJ_TgStatus(const string fields)
  {
   JJ_TgWrite(JJ_TG_STATUS, "{\"utc\":" + IntegerToString((long)TimeGMT()) +
              JJ_TgText("symbol", _Symbol) + fields + "}", false);
  }

#endif
