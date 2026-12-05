//+------------------------------------------------------------------+
//| Independent absolute risk gates for JJ Trading EA                |
//+------------------------------------------------------------------+
#ifndef JJ_RISK_MANAGER_MQH
#define JJ_RISK_MANAGER_MQH

#include "MarketData.mqh"

input double JJ_DefaultRiskPercent = 0.5;
input double JJ_MaximumRiskPercent = 1.0;
input double JJ_MaximumCombinedRiskPercent = 1.0;
input double JJ_DailyLossLimitPercent = 2.0;
input double JJ_MinimumRiskReward = 2.0;

#define JJ_HARD_MAX_RISK_PERCENT 1.0
#define JJ_HARD_MAX_COMBINED_RISK_PERCENT 1.0
#define JJ_HARD_MAX_DAILY_LOSS_PERCENT 2.0
#define JJ_HARD_MIN_RISK_REWARD 2.0

struct JJRiskDecision
  {
   bool   accepted;
   double lots;
   double monetary_risk;
   double risk_reward;
   string reason;
  };

double JJ_NormalizeLot(double lots,
                       const JJSymbolSpecification &specification)
  {
   if(lots < specification.minimum_lot)
      return(0.0);
   double normalized =
      MathFloor(lots / specification.lot_step) * specification.lot_step;
   normalized = MathMin(normalized, specification.maximum_lot);
   normalized = NormalizeDouble(normalized, 8);
   if(normalized < specification.minimum_lot)
      return(0.0);
   return(normalized);
  }

bool JJ_IsProtectedDirection(const ENUM_ORDER_TYPE type,
                             const double entry,
                             const double stop_loss)
  {
   if(type == ORDER_TYPE_BUY)
      return(stop_loss > 0.0 && stop_loss < entry);
   if(type == ORDER_TYPE_SELL)
      return(stop_loss > 0.0 && stop_loss > entry);
   return(false);
  }

JJRiskDecision JJ_CalculateLotSize(const double equity,
                                   const double risk_percent,
                                   const double entry,
                                   const double stop_loss,
                                   const ENUM_ORDER_TYPE type,
                                   const JJSymbolSpecification &specification)
  {
   JJRiskDecision decision;
   decision.accepted = false;
   decision.lots = 0.0;
   decision.monetary_risk = 0.0;
   decision.risk_reward = 0.0;
   decision.reason = "";

   if(equity <= 0.0)
     {
      decision.reason = "equity must be positive";
      return(decision);
     }
   if(risk_percent <= 0.0 ||
      risk_percent > MathMin(JJ_MaximumRiskPercent, JJ_HARD_MAX_RISK_PERCENT))
     {
      decision.reason = "risk percent exceeds absolute limit";
      return(decision);
     }
   if(!JJ_IsProtectedDirection(type, entry, stop_loss))
     {
      decision.reason = "stop loss is on the wrong side of entry";
      return(decision);
     }

   double stop_distance = MathAbs(entry - stop_loss);
   if(specification.tick_size <= 0.0 ||
      specification.tick_value <= 0.0)
     {
      decision.reason = "broker tick specification is invalid";
      return(decision);
     }

   double risk_money = equity * risk_percent / 100.0;
   double loss_per_lot =
      (stop_distance / specification.tick_size) * specification.tick_value;
   double lots = JJ_NormalizeLot(risk_money / loss_per_lot,
                                  specification);
   if(lots <= 0.0)
     {
      decision.reason = "lot size is below broker minimum";
      return(decision);
     }

   double monetary_risk = lots * loss_per_lot;
   if(monetary_risk > risk_money)
     {
      decision.reason = "lot size exceeds configured risk";
      return(decision);
     }

   decision.accepted = true;
   decision.lots = lots;
   decision.monetary_risk = monetary_risk;
   decision.reason = "approved";
   return(decision);
  }

bool JJ_ValidateRiskReward(const ENUM_ORDER_TYPE type,
                           const double entry,
                           const double stop_loss,
                           const double take_profit,
                           double &risk_reward)
  {
   double stop_risk = 0.0;
   double reward = 0.0;
   if(type == ORDER_TYPE_BUY)
     {
      if(stop_loss >= entry || take_profit <= entry)
         return(false);
      stop_risk = entry - stop_loss;
      reward = take_profit - entry;
     }
   else if(type == ORDER_TYPE_SELL)
     {
      if(stop_loss <= entry || take_profit >= entry)
         return(false);
      stop_risk = stop_loss - entry;
      reward = entry - take_profit;
     }
   else
      return(false);

   if(stop_risk <= 0.0 || reward <= 0.0)
      return(false);
   risk_reward = reward / stop_risk;
   return(
      risk_reward + 1e-9 >=
      MathMax(JJ_MinimumRiskReward, JJ_HARD_MIN_RISK_REWARD)
   );
  }

bool JJ_DailyLossLockReached(const double realized_pnl,
                             const double floating_pnl,
                             const double equity)
  {
   if(equity <= 0.0)
      return(true);
   double loss_percent =
      -((realized_pnl + floating_pnl) / equity) * 100.0;
   return(
      JJ_DailyLossLimitPercent <= 0.0 ||
      loss_percent >=
      MathMin(JJ_DailyLossLimitPercent, JJ_HARD_MAX_DAILY_LOSS_PERCENT)
   );
  }

#endif
