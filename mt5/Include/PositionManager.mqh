//+------------------------------------------------------------------+
//| Phase 5 position-management declarations                          |
//+------------------------------------------------------------------+
#ifndef JJ_POSITION_MANAGER_MQH
#define JJ_POSITION_MANAGER_MQH

struct JJPositionState
  {
   ulong ticket;
   string symbol;
   double protected_stop_loss;
   double take_profit;
  };

bool JJ_IsProtectedStopValid(const double stop_loss,
                             const ENUM_ORDER_TYPE type,
                             const double entry)
  {
   if(type == ORDER_TYPE_BUY)
      return(stop_loss > 0.0 && stop_loss < entry);
   if(type == ORDER_TYPE_SELL)
      return(stop_loss > 0.0 && stop_loss > entry);
   return(false);
  }

#endif
