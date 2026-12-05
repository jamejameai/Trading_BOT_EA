//+------------------------------------------------------------------+
//| Loopback research bridge; EA validates any demo proposal locally   |
//+------------------------------------------------------------------+
#ifndef JJ_RESEARCH_BRIDGE_MQH
#define JJ_RESEARCH_BRIDGE_MQH

#define JJ_RESEARCH_BRIDGE_URL "http://127.0.0.1:8765/v1/analyze"
#define JJ_RESEARCH_CANDLE_COUNT 200

bool JJ_IsResearchTokenValid(const string token)
  {
   if(StringLen(token) != 64)
      return(false);
   for(int index = 0; index < StringLen(token); index++)
     {
      ushort character = StringGetCharacter(token, index);
      if(!((character >= '0' && character <= '9') ||
           (character >= 'a' && character <= 'f')))
         return(false);
     }
   return(true);
  }

bool JJ_IsResearchSymbolSafe(const string symbol)
  {
   if(symbol == "" || StringLen(symbol) > 64)
      return(false);
   for(int index = 0; index < StringLen(symbol); index++)
     {
      ushort character = StringGetCharacter(symbol, index);
      if(!((character >= 'A' && character <= 'Z') ||
           (character >= 'a' && character <= 'z') ||
           (character >= '0' && character <= '9') ||
           character == '.' || character == '_' || character == '-'))
         return(false);
     }
   return(true);
  }

bool JJ_IsResearchStrategyModeValid(const string strategy_mode)
  {
   return(
      strategy_mode == "m1_scalp" ||
      strategy_mode == "multi_timeframe"
   );
  }

bool JJ_AppendResearchTimeframe(string &body,
                                const string label,
                                const ENUM_TIMEFRAMES timeframe,
                                const long server_utc_offset)
  {
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(
      _Symbol,
      timeframe,
      1,
      JJ_RESEARCH_CANDLE_COUNT,
      rates
   );
   if(copied != JJ_RESEARCH_CANDLE_COUNT)
     {
      Print("JJ research bridge: insufficient closed ", label, " candles");
      return(false);
     }

   body += "\"" + label + "\":[";
   for(int index = 0; index < copied; index++)
     {
      if(index > 0)
         body += ",";
      long utc_candle_time = (long)rates[index].time - server_utc_offset;
      body += StringFormat(
         "{\"time\":%I64d,\"open\":%s,\"high\":%s,\"low\":%s," +
         "\"close\":%s,\"tick_volume\":%I64d,\"spread\":%d," +
         "\"real_volume\":%I64d}",
         utc_candle_time,
         DoubleToString(rates[index].open, _Digits),
         DoubleToString(rates[index].high, _Digits),
         DoubleToString(rates[index].low, _Digits),
         DoubleToString(rates[index].close, _Digits),
         rates[index].tick_volume,
         rates[index].spread,
         rates[index].real_volume
      );
     }
   body += "]";
   return(true);
  }

bool JJ_SendDemoResearchSnapshot(const string token,
                                 const string strategy_mode,
                                 string &response_text)
  {
   response_text = "";
   if((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) !=
      ACCOUNT_TRADE_MODE_DEMO)
     {
      Print("JJ research bridge refused: terminal account is not demo");
      return(false);
     }
   if(!JJ_IsResearchTokenValid(token))
     {
      Print("JJ research bridge refused: token must be 64 lowercase hex characters");
      return(false);
     }
   if(!JJ_IsResearchSymbolSafe(_Symbol))
     {
      Print("JJ research bridge refused: chart symbol contains unsupported characters");
      return(false);
     }
   if(!JJ_IsResearchStrategyModeValid(strategy_mode))
     {
      Print("JJ research bridge refused: strategy mode is invalid");
      return(false);
     }

   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick) || tick.bid <= 0.0 || tick.ask < tick.bid)
     {
      Print("JJ research bridge refused: current quote is invalid");
      return(false);
     }

   long server_utc_offset = (long)TimeCurrent() - (long)TimeGMT();
   string body = StringFormat(
      "{\"schema_version\":\"2\",\"sent_at\":%I64d,"
      "\"demo_mode\":true,\"symbol\":\"%s\",\"current_price\":%s,"
      "\"strategy_mode\":\"%s\",\"timeframes\":{",
      (long)TimeGMT(),
      _Symbol,
      DoubleToString((tick.bid + tick.ask) / 2.0, _Digits),
      strategy_mode
   );
   if(!JJ_AppendResearchTimeframe(body, "D1", PERIOD_D1, server_utc_offset))
      return(false);
   body += ",";
   if(!JJ_AppendResearchTimeframe(body, "H4", PERIOD_H4, server_utc_offset))
      return(false);
   body += ",";
   if(!JJ_AppendResearchTimeframe(body, "H1", PERIOD_H1, server_utc_offset))
      return(false);
   body += ",";
   if(!JJ_AppendResearchTimeframe(body, "M15", PERIOD_M15, server_utc_offset))
      return(false);
   body += ",";
   if(!JJ_AppendResearchTimeframe(body, "M5", PERIOD_M5, server_utc_offset))
      return(false);
   body += ",";
   if(!JJ_AppendResearchTimeframe(body, "M1", PERIOD_M1, server_utc_offset))
      return(false);
   body += "}}";

   char request[];
   int request_size = StringToCharArray(body, request, 0, WHOLE_ARRAY, CP_UTF8);
   if(request_size <= 1)
     {
      Print("JJ research bridge refused: unable to encode request");
      return(false);
     }
   ArrayResize(request, request_size - 1);

   char response[];
   string response_headers;
   string headers =
      "Authorization: Bearer " + token + "\r\n"
      + "Content-Type: application/json\r\n";
   ResetLastError();
   int status = WebRequest(
      "POST",
      JJ_RESEARCH_BRIDGE_URL,
      headers,
      5000,
      request,
      response,
      response_headers
   );
   if(status < 0)
     {
      Print(
         "JJ research bridge request failed; MT5 error=",
         GetLastError(),
         ". Allow http://127.0.0.1:8765 in Expert Advisors options."
      );
      return(false);
     }

   response_text = CharArrayToString(
      response,
      0,
      ArraySize(response),
      CP_UTF8
   );
   if(status != 200)
     {
      Print("JJ research bridge returned HTTP ", status, ": ", response_text);
      return(false);
     }

   Print("JJ research analysis: ", response_text);
   return(true);
  }

#endif
