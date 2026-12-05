//+------------------------------------------------------------------+
//| Broker-aware market-data discovery for JJ Trading EA              |
//+------------------------------------------------------------------+
#ifndef JJ_MARKET_DATA_MQH
#define JJ_MARKET_DATA_MQH

struct JJSymbolSpecification
  {
   string name;
   int    digits;
   double point;
   double tick_size;
   double tick_value;
   double contract_size;
   double minimum_lot;
   double maximum_lot;
   double lot_step;
   long   stop_level;
   long   freeze_level;
   ENUM_SYMBOL_TRADE_MODE execution_mode;
  };

bool JJ_GetSymbolSpecification(const string symbol,
                                JJSymbolSpecification &specification)
  {
   if(symbol == "")
      return(false);
   if(!SymbolSelect(symbol, true))
      return(false);

   specification.name = symbol;
   specification.digits = (int)SymbolInfoInteger(symbol, SYMBOL_DIGITS);
   specification.point = SymbolInfoDouble(symbol, SYMBOL_POINT);
   specification.tick_size =
      SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_SIZE);
   specification.tick_value =
      SymbolInfoDouble(symbol, SYMBOL_TRADE_TICK_VALUE);
   specification.contract_size =
      SymbolInfoDouble(symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   specification.minimum_lot =
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_MIN);
   specification.maximum_lot =
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_MAX);
   specification.lot_step =
      SymbolInfoDouble(symbol, SYMBOL_VOLUME_STEP);
   specification.stop_level =
      SymbolInfoInteger(symbol, SYMBOL_TRADE_STOPS_LEVEL);
   specification.freeze_level =
      SymbolInfoInteger(symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   specification.execution_mode =
      (ENUM_SYMBOL_TRADE_MODE)
      SymbolInfoInteger(symbol, SYMBOL_TRADE_MODE);

   if(specification.point <= 0.0 ||
      specification.contract_size <= 0.0 ||
      specification.minimum_lot <= 0.0 ||
      specification.maximum_lot < specification.minimum_lot ||
      specification.lot_step <= 0.0)
      return(false);

   return(true);
  }

bool JJ_ResolveConfiguredSymbol(const string configured,
                                const string canonical,
                                string &resolved)
  {
   resolved = "";
   if(configured != "")
     {
      if(!SymbolSelect(configured, true))
         return(false);
      resolved = configured;
      return(true);
     }

   if(canonical == "XAUUSD")
     {
      if(SymbolSelect("XAUUSDc", true))
        {
         resolved = "XAUUSDc";
         return(true);
        }
     }
   if(SymbolSelect(canonical, true))
     {
      resolved = canonical;
      return(true);
     }
   return(false);
  }

#endif
