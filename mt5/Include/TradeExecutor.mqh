//+------------------------------------------------------------------+
//| Demo-only order validation and execution                          |
//+------------------------------------------------------------------+
#ifndef JJ_TRADE_EXECUTOR_MQH
#define JJ_TRADE_EXECUTOR_MQH

#include <Trade/Trade.mqh>
#include "SignalValidator.mqh"
#include "RiskManager.mqh"

bool JJ_RefuseOrderSubmission(const string reason)
  {
   Print("JJ Trading EA refused demo order: ", reason);
   return(false);
  }

bool JJ_DemoRiskInputsAreSafe()
  {
   return(
      JJ_DefaultRiskPercent > 0.0 &&
      JJ_DefaultRiskPercent <= 0.5 &&
      JJ_MaximumRiskPercent >= JJ_DefaultRiskPercent &&
      JJ_MaximumRiskPercent <= 1.0 &&
      JJ_MaximumCombinedRiskPercent > 0.0 &&
      JJ_MaximumCombinedRiskPercent <= 1.0 &&
      JJ_DailyLossLimitPercent > 0.0 &&
      JJ_DailyLossLimitPercent <= 2.0 &&
      JJ_MinimumRiskReward >= 2.0
   );
  }

bool JJ_JsonFieldStart(const string json,
                       const string key,
                       int &value_start)
  {
   string marker = "\"" + key + "\":";
   int position = StringFind(json, marker);
   if(position < 0)
      return(false);

   value_start = position + StringLen(marker);
   while(value_start < StringLen(json))
     {
      ushort character = StringGetCharacter(json, value_start);
      if(character != ' ' && character != '\t' &&
         character != '\r' && character != '\n')
         break;
      value_start++;
     }
   return(value_start < StringLen(json));
  }

bool JJ_GetJsonString(const string json,
                      const string key,
                      string &value)
  {
   int start = 0;
   if(!JJ_JsonFieldStart(json, key, start) ||
      StringGetCharacter(json, start) != '"')
      return(false);

   int end = start + 1;
   while(end < StringLen(json))
     {
      ushort character = StringGetCharacter(json, end);
      if(character == '\\')
         return(false);
      if(character == '"')
         break;
      end++;
     }
   if(end >= StringLen(json))
      return(false);

   value = StringSubstr(json, start + 1, end - start - 1);
   return(true);
  }

bool JJ_GetJsonNumber(const string json,
                      const string key,
                      double &value)
  {
   int start = 0;
   if(!JJ_JsonFieldStart(json, key, start))
      return(false);

   int end = start;
   while(end < StringLen(json))
     {
      ushort character = StringGetCharacter(json, end);
      if(character == ',' || character == '}' ||
         character == ']' || character == ' ' ||
         character == '\t' || character == '\r' ||
         character == '\n')
         break;
      end++;
     }
   if(end == start)
      return(false);

   string text = StringSubstr(json, start, end - start);
   value = StringToDouble(text);
   return(MathIsValidNumber(value));
  }

bool JJ_GetJsonInteger(const string json,
                       const string key,
                       long &value)
  {
   double parsed = 0.0;
   if(!JJ_GetJsonNumber(json, key, parsed) ||
      parsed < 0.0 || parsed > 9007199254740991.0 ||
      MathFloor(parsed) != parsed)
      return(false);
   value = (long)parsed;
   return(true);
  }

bool JJ_GetJsonBoolean(const string json,
                       const string key,
                       bool &value)
  {
   int start = 0;
   if(!JJ_JsonFieldStart(json, key, start))
      return(false);
   if(StringSubstr(json, start, 4) == "true")
     {
      value = true;
      return(true);
     }
   if(StringSubstr(json, start, 5) == "false")
     {
      value = false;
      return(true);
     }
   return(false);
  }

bool JJ_ExtractTradeProposalObject(const string json,
                                   string &proposal_json)
  {
   int start = 0;
   if(!JJ_JsonFieldStart(json, "trade_proposal", start) ||
      StringGetCharacter(json, start) != '{')
      return(false);

   int depth = 0;
   bool in_string = false;
   bool escaped = false;
   for(int index = start; index < StringLen(json); index++)
     {
      ushort character = StringGetCharacter(json, index);
      if(in_string)
        {
         if(escaped)
            escaped = false;
         else if(character == '\\')
            escaped = true;
         else if(character == '"')
            in_string = false;
         continue;
        }

      if(character == '"')
         in_string = true;
      else if(character == '{')
         depth++;
      else if(character == '}')
        {
         depth--;
         if(depth == 0)
           {
            proposal_json = StringSubstr(
               json,
               start,
               index - start + 1
            );
            return(true);
           }
        }
     }
   return(false);
  }

bool JJ_ParseTradeProposal(const string response,
                           JJTradeProposal &proposal)
  {
   string proposal_json = "";
   string response_schema_version = "";
   string schema_version = "";
   bool execution_enabled = true;
   bool accepted_for_research = false;

   if(!JJ_GetJsonString(
         response,
         "schema_version",
         response_schema_version
      ) ||
      response_schema_version != "2" ||
      !JJ_ExtractTradeProposalObject(response, proposal_json) ||
      !JJ_GetJsonString(proposal_json, "schema_version", schema_version) ||
      schema_version != "1" ||
      !JJ_GetJsonInteger(
         proposal_json,
         "timestamp_epoch",
         proposal.timestamp
      ) ||
      !JJ_GetJsonInteger(
         proposal_json,
         "expires_at_epoch",
         proposal.expires_at
      ) ||
      !JJ_GetJsonBoolean(
         response,
         "accepted_for_research",
         accepted_for_research
      ) ||
      !accepted_for_research)
      return(false);

   if(!JJ_GetJsonString(proposal_json, "signal_id", proposal.signal_id) ||
      !JJ_GetJsonString(proposal_json, "symbol", proposal.symbol) ||
      !JJ_GetJsonString(proposal_json, "direction", proposal.direction) ||
      !JJ_GetJsonString(proposal_json, "strategy", proposal.strategy) ||
      !JJ_GetJsonInteger(
         proposal_json,
         "signal_epoch",
         proposal.signal_epoch
      ) ||
      !JJ_GetJsonNumber(proposal_json, "entry", proposal.entry) ||
      !JJ_GetJsonNumber(proposal_json, "stop_loss", proposal.stop_loss) ||
      !JJ_GetJsonNumber(proposal_json, "take_profit", proposal.take_profit) ||
      !JJ_GetJsonNumber(proposal_json, "risk_percent", proposal.risk_percent))
      return(false);

   double score = 0.0;
   if(!JJ_GetJsonNumber(proposal_json, "signal_score", score) ||
      MathFloor(score) != score || score < 0.0 || score > 100.0)
      return(false);
   proposal.signal_score = (int)score;

   if(!JJ_GetJsonBoolean(response, "execution_enabled", execution_enabled) ||
      execution_enabled)
      return(false);

   return(true);
  }

bool JJ_HasPositionForSymbol(const string symbol)
  {
   for(int index = 0; index < PositionsTotal(); index++)
     {
      if(PositionGetSymbol(index) == symbol)
         return(true);
     }
   return(false);
  }

bool JJ_HasOrderForSymbol(const string symbol)
  {
   for(int index = 0; index < OrdersTotal(); index++)
     {
      ulong ticket = OrderGetTicket(index);
      if(ticket == 0)
         return(true);
      if(OrderGetString(ORDER_SYMBOL) == symbol)
         return(true);
     }
   return(false);
  }

bool JJ_GetDailyPnl(double &realized_pnl,
                    double &floating_pnl)
  {
   realized_pnl = 0.0;
   floating_pnl = 0.0;

   datetime now = TimeCurrent();
   MqlDateTime day_start;
   if(!TimeToStruct(now, day_start))
      return(false);
   day_start.hour = 0;
   day_start.min = 0;
   day_start.sec = 0;
   datetime start = StructToTime(day_start);
   if(!HistorySelect(start, now))
      return(false);

   for(int index = 0; index < HistoryDealsTotal(); index++)
     {
      ulong ticket = HistoryDealGetTicket(index);
      if(ticket == 0)
         continue;
      ENUM_DEAL_TYPE deal_type =
         (ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket, DEAL_TYPE);
      if(deal_type != DEAL_TYPE_BUY && deal_type != DEAL_TYPE_SELL)
         continue;
      realized_pnl += HistoryDealGetDouble(ticket, DEAL_PROFIT);
      realized_pnl += HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      realized_pnl += HistoryDealGetDouble(ticket, DEAL_SWAP);
     }

   for(int index = 0; index < PositionsTotal(); index++)
     {
      string symbol = PositionGetSymbol(index);
      if(symbol == "")
         return(false);
      floating_pnl += PositionGetDouble(POSITION_PROFIT);
      floating_pnl += PositionGetDouble(POSITION_SWAP);
     }
   return(true);
  }

bool JJ_CombinedRiskWithinLimit(const double proposed_risk,
                                const double equity,
                                string &reason)
  {
   if(equity <= 0.0 || proposed_risk < 0.0)
     {
      reason = "equity or proposed risk is invalid";
      return(false);
     }

   double combined_risk = proposed_risk;
   for(int index = 0; index < PositionsTotal(); index++)
     {
      string symbol = PositionGetSymbol(index);
      if(symbol == "")
        {
         reason = "unable to inspect open position";
         return(false);
        }

      double stop_loss = PositionGetDouble(POSITION_SL);
      double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
      double volume = PositionGetDouble(POSITION_VOLUME);
      if(stop_loss <= 0.0 || open_price <= 0.0 || volume <= 0.0)
        {
         reason = "existing EA position lacks a valid protective stop";
         return(false);
        }

      ENUM_POSITION_TYPE position_type =
         (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      ENUM_ORDER_TYPE order_type =
         position_type == POSITION_TYPE_BUY ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      double position_risk = 0.0;
      if(!OrderCalcProfit(
            order_type,
            symbol,
            volume,
            open_price,
            stop_loss,
            position_risk
         ))
        {
         reason = "unable to calculate risk for an existing EA position";
         return(false);
        }
      combined_risk += MathMax(0.0, -position_risk);
     }

   double combined_percent = combined_risk / equity * 100.0;
   if(combined_percent >
      MathMin(
         JJ_MaximumCombinedRiskPercent,
         JJ_HARD_MAX_COMBINED_RISK_PERCENT
      ))
     {
      reason = "combined EA open risk exceeds configured limit";
      return(false);
     }
   return(true);
  }

string JJ_SignalGlobalVariableName(const string symbol,
                                   const long magic_number)
  {
   string name = "JJ_LAST_" + symbol + "_" +
                 IntegerToString((int)magic_number);
   if(StringLen(name) > 63)
      return("");
   return(name);
  }

string JJ_OneTimeDemoBuyTestKey(const string symbol,
                                const long magic_number)
  {
   string account_login = StringFormat(
      "%I64d",
      AccountInfoInteger(ACCOUNT_LOGIN)
   );
   string name = "JJ_TST_" + account_login + "_" + symbol + "_" +
                 IntegerToString((int)magic_number);
   if(StringLen(name) > 63)
      return("");
   return(name);
  }

bool JJ_InitializeOneTimeDemoBuyTest(const string symbol,
                                     const long magic_number)
  {
   string test_order_key = JJ_OneTimeDemoBuyTestKey(symbol, magic_number);
   if(test_order_key == "")
      return(false);
   if(GlobalVariableCheck(test_order_key))
      return(true);
   return(GlobalVariableSet(test_order_key, 0.0) != 0);
  }

double JJ_AlignPriceToTick(const double price,
                           const double tick_size,
                           const int digits)
  {
   if(price <= 0.0 || tick_size <= 0.0)
      return(0.0);
   return(NormalizeDouble(MathRound(price / tick_size) * tick_size, digits));
  }

bool JJ_ExecuteDemoProposal(const string response,
                            const string current_symbol,
                            const string strategy_mode,
                            const bool demo_execution_enabled,
                            const bool live_trading_enabled,
                            const long magic_number,
                            const string one_time_test_key)
  {
   if(live_trading_enabled)
      return(JJ_RefuseOrderSubmission("live trading is prohibited"));
   if(!demo_execution_enabled)
      return(false);
   if((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) !=
      ACCOUNT_TRADE_MODE_DEMO)
      return(JJ_RefuseOrderSubmission("terminal account is not demo"));
   if(!JJ_DemoRiskInputsAreSafe())
      return(JJ_RefuseOrderSubmission("demo risk inputs exceed hard limits"));
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) ||
      !MQLInfoInteger(MQL_TRADE_ALLOWED))
      return(JJ_RefuseOrderSubmission("terminal or EA trading permission is disabled"));
   if(one_time_test_key != "" &&
      (!GlobalVariableCheck(one_time_test_key) ||
       GlobalVariableGet(one_time_test_key) != 0.0))
      return(JJ_RefuseOrderSubmission("one-time test order was already attempted"));

   string status = "";
   string response_mode = "";
   if(!JJ_GetJsonString(response, "status", status) ||
      status != "analysis_complete" ||
      !JJ_GetJsonString(response, "strategy_mode", response_mode) ||
      response_mode != strategy_mode)
      return(JJ_RefuseOrderSubmission("analysis response mode is invalid"));

   JJTradeProposal proposal;
   if(!JJ_ParseTradeProposal(response, proposal))
      return(false);

   long server_time = (long)TimeGMT();
   if(!JJ_ValidateProposal(proposal, current_symbol, server_time, status))
      return(JJ_RefuseOrderSubmission(status));

   string expected_strategy =
      strategy_mode == "m1_scalp" ? "m1_scalp" : "structure_confirmation";
   if(proposal.strategy != expected_strategy)
      return(JJ_RefuseOrderSubmission("proposal strategy does not match mode"));
   long maximum_signal_age = strategy_mode == "m1_scalp" ? 120 : 1800;
   long signal_age = server_time - proposal.signal_epoch;
   if(signal_age < 0 || signal_age > maximum_signal_age)
      return(JJ_RefuseOrderSubmission("signal candle is stale"));
   if(proposal.risk_percent > JJ_DefaultRiskPercent)
      return(JJ_RefuseOrderSubmission("proposal risk exceeds default risk"));

   string signal_key = JJ_SignalGlobalVariableName(
      current_symbol,
      magic_number
   );
   if(signal_key == "")
      return(JJ_RefuseOrderSubmission("symbol is too long for deduplication"));
   if(GlobalVariableCheck(signal_key) &&
      GlobalVariableGet(signal_key) >= (double)proposal.signal_epoch)
      return(JJ_RefuseOrderSubmission("proposal signal was already processed"));

   if(JJ_HasPositionForSymbol(current_symbol))
      return(JJ_RefuseOrderSubmission("a position already exists for this symbol"));
   if(JJ_HasOrderForSymbol(current_symbol))
      return(JJ_RefuseOrderSubmission("an order already exists for this symbol"));

   JJSymbolSpecification specification;
   if(!JJ_GetSymbolSpecification(current_symbol, specification))
      return(JJ_RefuseOrderSubmission("broker symbol specification is invalid"));
   if(specification.execution_mode == SYMBOL_TRADE_MODE_DISABLED ||
      specification.execution_mode == SYMBOL_TRADE_MODE_CLOSEONLY)
      return(JJ_RefuseOrderSubmission("broker symbol does not allow new entries"));
   if(proposal.direction == "buy" &&
      specification.execution_mode == SYMBOL_TRADE_MODE_SHORTONLY)
      return(JJ_RefuseOrderSubmission("broker symbol is short-only"));
   if(proposal.direction == "sell" &&
      specification.execution_mode == SYMBOL_TRADE_MODE_LONGONLY)
      return(JJ_RefuseOrderSubmission("broker symbol is long-only"));

   MqlTick tick;
   if(!SymbolInfoTick(current_symbol, tick) ||
      tick.bid <= 0.0 || tick.ask < tick.bid ||
      tick.time <= 0 || TimeCurrent() - tick.time < -5 ||
      TimeCurrent() - tick.time > 120)
      return(JJ_RefuseOrderSubmission("current broker quote is invalid or stale"));

   ENUM_ORDER_TYPE order_type =
      proposal.direction == "buy" ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double entry = order_type == ORDER_TYPE_BUY ? tick.ask : tick.bid;
   double stop_loss = JJ_AlignPriceToTick(
      proposal.stop_loss,
      specification.tick_size,
      specification.digits
   );
   double take_profit = JJ_AlignPriceToTick(
      proposal.take_profit,
      specification.tick_size,
      specification.digits
   );
   double original_risk = MathAbs(proposal.entry - proposal.stop_loss);
   if(original_risk <= 0.0 ||
      MathAbs(entry - proposal.entry) > original_risk * 0.1)
      return(JJ_RefuseOrderSubmission("market price moved too far from proposal"));

   double risk_reward = 0.0;
   if(!JJ_IsProtectedDirection(order_type, entry, stop_loss) ||
      !JJ_ValidateRiskReward(
         order_type,
         entry,
         stop_loss,
         take_profit,
         risk_reward
      ))
      return(JJ_RefuseOrderSubmission("current entry no longer meets SL/TP rules"));

   long required_distance_points = MathMax(
      specification.stop_level,
      specification.freeze_level
   );
   double minimum_distance = required_distance_points * specification.point;
   if(order_type == ORDER_TYPE_BUY)
     {
      if(tick.bid - stop_loss < minimum_distance ||
         take_profit - tick.bid < minimum_distance)
         return(JJ_RefuseOrderSubmission("SL/TP violates broker distance limits"));
     }
   else if(stop_loss - tick.ask < minimum_distance ||
           tick.ask - take_profit < minimum_distance)
      return(JJ_RefuseOrderSubmission("SL/TP violates broker distance limits"));

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   JJRiskDecision risk = JJ_CalculateLotSize(
      equity,
      proposal.risk_percent,
      entry,
      stop_loss,
      order_type,
      specification
   );
   if(!risk.accepted)
      return(JJ_RefuseOrderSubmission(risk.reason));
   if(one_time_test_key != "" &&
      MathAbs(risk.lots - specification.minimum_lot) >
      specification.lot_step * 1e-6)
      return(JJ_RefuseOrderSubmission(
         "market move changed the test order from broker minimum volume"
      ));

   string reason = "";
   if(!JJ_CombinedRiskWithinLimit(
         risk.monetary_risk,
         equity,
         reason
      ))
      return(JJ_RefuseOrderSubmission(reason));

   double realized_pnl = 0.0;
   double floating_pnl = 0.0;
   if(!JJ_GetDailyPnl(realized_pnl, floating_pnl))
      return(JJ_RefuseOrderSubmission("unable to reconcile daily PnL"));
   if(JJ_DailyLossLockReached(realized_pnl, floating_pnl, equity))
      return(JJ_RefuseOrderSubmission("daily loss limit reached"));

   if(GlobalVariableSet(signal_key, (double)proposal.signal_epoch) == 0)
      return(JJ_RefuseOrderSubmission("unable to persist duplicate-signal guard"));

   CTrade trade;
   trade.SetExpertMagicNumber((ulong)magic_number);
   trade.SetDeviationInPoints(20);
   if(!trade.SetTypeFillingBySymbol(current_symbol))
      return(JJ_RefuseOrderSubmission("unable to set broker filling policy"));

   if(one_time_test_key != "" &&
      !GlobalVariableSetOnCondition(
         one_time_test_key,
         (double)server_time,
         0.0
      ))
      return(JJ_RefuseOrderSubmission("unable to claim one-time test-order guard"));

   bool submitted = false;
   if(order_type == ORDER_TYPE_BUY)
      submitted = trade.Buy(
         risk.lots,
         current_symbol,
         0.0,
         stop_loss,
         take_profit,
         "JJ demo " + proposal.signal_id
      );
   else
      submitted = trade.Sell(
         risk.lots,
         current_symbol,
         0.0,
         stop_loss,
         take_profit,
         "JJ demo " + proposal.signal_id
      );

   uint retcode = trade.ResultRetcode();
   if(!submitted ||
      (retcode != TRADE_RETCODE_DONE &&
       retcode != TRADE_RETCODE_DONE_PARTIAL))
     {
      Print(
         "JJ demo order failed; retcode=",
         retcode,
         " description=",
         trade.ResultRetcodeDescription()
      );
      return(false);
     }

   Print(
      "JJ demo order accepted; direction=",
      proposal.direction,
      " symbol=",
      current_symbol,
      " lots=",
      DoubleToString(risk.lots, 8),
      " SL=",
      DoubleToString(stop_loss, specification.digits),
      " TP=",
      DoubleToString(take_profit, specification.digits),
      " risk_percent=",
      DoubleToString(proposal.risk_percent, 2),
      " risk_reward=",
      DoubleToString(risk_reward, 2)
   );
   return(true);
  }

bool JJ_ExecuteOneTimeDemoBuyTest(const string current_symbol,
                                  const string strategy_mode,
                                  const bool live_trading_enabled,
                                  const long magic_number)
  {
   if(live_trading_enabled)
      return(JJ_RefuseOrderSubmission("live trading is prohibited"));
   if((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) !=
      ACCOUNT_TRADE_MODE_DEMO)
      return(JJ_RefuseOrderSubmission("terminal account is not demo"));
   if(!JJ_DemoRiskInputsAreSafe())
      return(JJ_RefuseOrderSubmission("demo risk inputs exceed hard limits"));

   string test_order_key = JJ_OneTimeDemoBuyTestKey(
      current_symbol,
      magic_number
   );
   if(test_order_key == "" || !GlobalVariableCheck(test_order_key))
      return(JJ_RefuseOrderSubmission("one-time test-order guard is unavailable"));
   if(GlobalVariableGet(test_order_key) != 0.0)
      return(true);

   JJSymbolSpecification specification;
   if(!JJ_GetSymbolSpecification(current_symbol, specification) ||
      specification.minimum_lot <= 0.0 ||
      specification.lot_step <= 0.0)
      return(JJ_RefuseOrderSubmission("broker symbol specification is invalid"));

   MqlTick tick;
   if(!SymbolInfoTick(current_symbol, tick) ||
      tick.bid <= 0.0 || tick.ask < tick.bid)
      return(JJ_RefuseOrderSubmission("current broker quote is invalid"));

   double entry = JJ_AlignPriceToTick(
      tick.ask,
      specification.tick_size,
      specification.digits
   );
   double spread = tick.ask - tick.bid;
   long required_distance_points = MathMax(
      specification.stop_level,
      specification.freeze_level
   );
   double minimum_distance =
      required_distance_points * specification.point;
   double stop_distance = MathMax(
      10.0 * specification.tick_size,
      MathMax(
         minimum_distance + 2.0 * specification.tick_size,
         spread * 10.0
      )
   );
   double stop_loss = JJ_AlignPriceToTick(
      entry - stop_distance,
      specification.tick_size,
      specification.digits
   );
   double take_profit = JJ_AlignPriceToTick(
      entry + 2.0 * stop_distance,
      specification.tick_size,
      specification.digits
   );
   double actual_stop_distance = entry - stop_loss;
   if(entry <= 0.0 || actual_stop_distance <= 0.0 ||
      take_profit <= entry)
      return(JJ_RefuseOrderSubmission("unable to construct protected test prices"));

   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double loss_per_lot =
      (actual_stop_distance / specification.tick_size) *
      specification.tick_value;
   double risk_budget_lots =
      specification.minimum_lot + specification.lot_step * 0.01;
   if(equity <= 0.0 || loss_per_lot <= 0.0)
      return(JJ_RefuseOrderSubmission("account or broker risk values are invalid"));

   double risk_percent =
      risk_budget_lots * loss_per_lot / equity * 100.0;
   if(risk_percent <= 0.0 ||
      risk_percent > JJ_DefaultRiskPercent)
      return(JJ_RefuseOrderSubmission(
         "broker minimum lot exceeds the demo test risk limit"
      ));

   JJRiskDecision minimum_lot_check = JJ_CalculateLotSize(
      equity,
      risk_percent,
      entry,
      stop_loss,
      ORDER_TYPE_BUY,
      specification
   );
   if(!minimum_lot_check.accepted ||
      MathAbs(minimum_lot_check.lots - specification.minimum_lot) >
      specification.lot_step * 1e-6)
      return(JJ_RefuseOrderSubmission(
         "unable to size the test order at broker minimum volume"
      ));

   long server_time = (long)TimeGMT();
   string expected_strategy =
      strategy_mode == "m1_scalp" ? "m1_scalp" : "structure_confirmation";
   string signal_id = StringFormat("JJ_TEST_BUY_%I64d", server_time);
   string response = StringFormat(
      "{\"schema_version\":\"2\",\"status\":\"analysis_complete\","
      "\"strategy_mode\":\"%s\",\"accepted_for_research\":true,"
      "\"execution_enabled\":false,\"trade_proposal\":{"
      "\"schema_version\":\"1\",\"signal_id\":\"%s\","
      "\"symbol\":\"%s\",\"direction\":\"buy\","
      "\"strategy\":\"%s\",\"timestamp_epoch\":%I64d,"
      "\"expires_at_epoch\":%I64d,\"signal_epoch\":%I64d,"
      "\"entry\":%.10f,\"stop_loss\":%.10f,"
      "\"take_profit\":%.10f,\"risk_percent\":%.12f,"
      "\"signal_score\":100}}",
      strategy_mode,
      signal_id,
      current_symbol,
      expected_strategy,
      server_time,
      server_time + 30,
      server_time,
      entry,
      stop_loss,
      take_profit,
      risk_percent
   );

   Print(
      "JJ one-time demo BUY test: submitting broker-minimum volume with SL and 2R TP"
   );
   return(JJ_ExecuteDemoProposal(
      response,
      current_symbol,
      strategy_mode,
      true,
      live_trading_enabled,
      magic_number,
      test_order_key
   ));
  }

#endif
