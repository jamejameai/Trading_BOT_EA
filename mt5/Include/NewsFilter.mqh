//+------------------------------------------------------------------+
//| JJ news filter — MetaTrader 5 built-in economic calendar           |
//|                                                                    |
//| Scheduled macro releases only (CPI, NFP, FOMC, GDP, ...). Calendar |
//| times are trade-server time, so everything here uses               |
//| TimeTradeServer(). The calendar does not exist in the Strategy     |
//| Tester: the filter reports itself unavailable there.               |
//| Unscheduled headlines cannot be known in advance; the ATR spike    |
//| gate in MarketFlow.mqh is the defence against those.               |
//+------------------------------------------------------------------+
#ifndef JJ_NEWS_FILTER_MQH
#define JJ_NEWS_FILTER_MQH

#define JJ_NEWS_RELOAD_SECONDS  300
#define JJ_NEWS_LOOKBACK        3600
#define JJ_NEWS_LOOKAHEAD       86400
#define JJ_NEWS_MAX_EVENTS      64

struct JJNewsEvent
  {
   datetime time;
   string   name;
   string   currency;
   bool     high;
  };

JJNewsEvent g_news_events[];
datetime    g_news_loaded_at = 0;
bool        g_news_available = false;
string      g_news_status = "not loaded";

string JJ_NewsShortName(const string name)
  {
   return(StringLen(name) > 26 ? StringSubstr(name, 0, 25) + "." : name);
  }

string JJ_NewsInText(const long seconds)
  {
   long minutes = seconds / 60;
   if(minutes < 60)
      return(IntegerToString(minutes) + "m");
   return(IntegerToString(minutes / 60) + "h " + IntegerToString(minutes % 60) + "m");
  }

void JJ_NewsRefresh(const string currencies, const bool include_moderate)
  {
   if(MQLInfoInteger(MQL_TESTER) != 0)
     {
      g_news_available = false;
      g_news_status = "not in tester";
      return;
     }
   datetime now = TimeTradeServer();
   if(g_news_loaded_at > 0 && now - g_news_loaded_at < JJ_NEWS_RELOAD_SECONDS)
      return;
   g_news_loaded_at = now;

   string list[];
   int parts = StringSplit(currencies, ',', list);
   ArrayResize(g_news_events, 0);
   bool any_ok = false;
   for(int p = 0; p < parts; p++)
     {
      string currency = list[p];
      StringTrimLeft(currency);
      StringTrimRight(currency);
      if(currency == "")
         continue;
      MqlCalendarValue values[];
      ResetLastError();
      int count = CalendarValueHistory(values, now - JJ_NEWS_LOOKBACK,
                                       now + JJ_NEWS_LOOKAHEAD, NULL, currency);
      if(count < 0 || (count == 0 && GetLastError() != 0))
         continue;
      any_ok = true;
      for(int i = 0; i < count; i++)
        {
         MqlCalendarEvent event;
         if(!CalendarEventById(values[i].event_id, event))
            continue;
         bool high = event.importance == CALENDAR_IMPORTANCE_HIGH;
         bool moderate = event.importance == CALENDAR_IMPORTANCE_MODERATE;
         if(!high && !(include_moderate && moderate))
            continue;
         int size = ArraySize(g_news_events);
         if(size >= JJ_NEWS_MAX_EVENTS)
            break;
         ArrayResize(g_news_events, size + 1);
         g_news_events[size].time = values[i].time;
         g_news_events[size].name = event.name;
         g_news_events[size].currency = currency;
         g_news_events[size].high = high;
        }
     }

   // sort by time (small list)
   int n = ArraySize(g_news_events);
   for(int a = 1; a < n; a++)
     {
      JJNewsEvent key = g_news_events[a];
      int b = a - 1;
      while(b >= 0 && g_news_events[b].time > key.time)
        {
         g_news_events[b + 1] = g_news_events[b];
         b--;
        }
      g_news_events[b + 1] = key;
     }

   g_news_available = any_ok;
   g_news_status = any_ok ? IntegerToString(n) + " events / 24h" : "calendar unavailable";
  }

// true while inside [event - before, event + after]
bool JJ_NewsBlocked(const int before_minutes, const int after_minutes, string &why)
  {
   why = "";
   if(!g_news_available)
      return(false);
   datetime now = TimeTradeServer();
   for(int i = 0; i < ArraySize(g_news_events); i++)
     {
      long delta = (long)(g_news_events[i].time - now);
      if(delta <= before_minutes * 60 && delta >= -after_minutes * 60)
        {
         why = g_news_events[i].currency + " " + JJ_NewsShortName(g_news_events[i].name) +
               (delta >= 0 ? " in " + JJ_NewsInText(delta) : " just out");
         return(true);
        }
     }
   return(false);
  }

// a high-impact event starts within the next `minutes`
bool JJ_NewsFlatNow(const int minutes)
  {
   if(!g_news_available || minutes <= 0)
      return(false);
   datetime now = TimeTradeServer();
   for(int i = 0; i < ArraySize(g_news_events); i++)
     {
      long delta = (long)(g_news_events[i].time - now);
      if(g_news_events[i].high && delta >= 0 && delta <= minutes * 60)
         return(true);
     }
   return(false);
  }

string JJ_NewsNextText()
  {
   if(!g_news_available)
      return(g_news_status);
   datetime now = TimeTradeServer();
   for(int i = 0; i < ArraySize(g_news_events); i++)
     {
      long delta = (long)(g_news_events[i].time - now);
      if(delta >= 0)
         return(g_news_events[i].currency + " " + JJ_NewsShortName(g_news_events[i].name) +
                " in " + JJ_NewsInText(delta));
     }
   return("no high impact 24h");
  }

#endif
