//+------------------------------------------------------------------+
//| JJ Trading EA — demo-only execution baseline                       |
//| Live trading is prohibited; demo execution is opt-in.              |
//+------------------------------------------------------------------+
#property copyright "JJ Trading EA"
#property link      ""
#property version   "4.90"

#include <TradeExecutor.mqh>
#include <PositionManager.mqh>
#include <ResearchBridge.mqh>
#include <ScalpEngine.mqh>

input group "Safety and Python research bridge"
input bool EnableLiveTrading = false;
input bool EnableDemoResearchBridge = false;
input bool EnableDemoOrderExecution = false;
input bool EnableOneTimeDemoBuyTestOrder = false;
input string StrategyMode = "m1_scalp";
input string ResearchBridgeToken = "";
input int ResearchBridgeIntervalSeconds = 60;
input long DemoTradeMagicNumber = 26012026;

int OnInit()
  {
   if(EnableLiveTrading)
     {
      Print("Refusing initialization: live trading must remain disabled");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(EnableOneTimeDemoBuyTestOrder && EnableDemoOrderExecution)
     {
      Print("Refusing initialization: disable strategy execution while running the one-time test order");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(EnableNativeScalper &&
      (EnableDemoOrderExecution || EnableOneTimeDemoBuyTestOrder))
     {
      Print("Refusing initialization: run the native scalper alone, without bridge execution or the test order");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(EnableNativeScalper)
     {
      string scalp_reason = "";
      if(!JJ_ScalpInit(scalp_reason))
        {
         Print("Refusing native scalper: ", scalp_reason);
         return(INIT_PARAMETERS_INCORRECT);
        }
     }
   if(EnableDemoOrderExecution && !EnableDemoResearchBridge)
     {
      Print("Refusing demo execution: enable the research bridge first");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(StrategyMode != "m1_scalp" &&
      StrategyMode != "multi_timeframe")
     {
      Print("Refusing initialization: StrategyMode must be m1_scalp or multi_timeframe");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(DemoTradeMagicNumber <= 0 ||
      DemoTradeMagicNumber > 2147483647)
     {
      Print("Refusing initialization: DemoTradeMagicNumber is invalid");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if((EnableDemoOrderExecution || EnableOneTimeDemoBuyTestOrder) &&
      !JJ_DemoRiskInputsAreSafe())
     {
      Print("Refusing demo execution: risk inputs exceed hard limits");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(EnableDemoResearchBridge || EnableDemoOrderExecution ||
      EnableOneTimeDemoBuyTestOrder)
     {
      if((ENUM_ACCOUNT_TRADE_MODE)AccountInfoInteger(ACCOUNT_TRADE_MODE) !=
         ACCOUNT_TRADE_MODE_DEMO)
        {
         Print("Refusing research/execution: terminal account is not demo");
         return(INIT_PARAMETERS_INCORRECT);
        }
     }
   if(EnableDemoResearchBridge || EnableDemoOrderExecution)
     {
      if(!JJ_IsResearchTokenValid(ResearchBridgeToken))
        {
         Print("Refusing research bridge: provide a 64-character lowercase hex token");
         return(INIT_PARAMETERS_INCORRECT);
        }
     }
   if(EnableDemoResearchBridge || EnableDemoOrderExecution ||
      EnableOneTimeDemoBuyTestOrder)
     {
      if(ResearchBridgeIntervalSeconds < 15 ||
         ResearchBridgeIntervalSeconds > 3600)
        {
         Print("Refusing timer startup: interval must be from 15 to 3600 seconds");
         return(INIT_PARAMETERS_INCORRECT);
        }
      if(EnableOneTimeDemoBuyTestOrder &&
         !JJ_InitializeOneTimeDemoBuyTest(_Symbol, DemoTradeMagicNumber))
        {
         Print("Unable to initialize the one-time demo test-order guard");
         return(INIT_FAILED);
        }
      if(!EventSetTimer(ResearchBridgeIntervalSeconds))
        {
         Print("Unable to start the EA timer");
         return(INIT_FAILED);
        }
     }
   else if(EnableNativeScalper && !JJ_ScalpIsTester() && !EventSetTimer(1))
      Print("JJ scalper: panel timer not started; the panel refreshes on prices only");
   Print("JJ Trading EA initialized; live trading remains disabled");
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(EnableNativeScalper)
      JJ_ScalpDeinit();
  }

void OnTick()
  {
   if(EnableNativeScalper)
      JJ_ScalpOnTick(EnableLiveTrading);
  }

void OnTradeTransaction(const MqlTradeTransaction &transaction,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
  {
   if(EnableNativeScalper)
      JJ_ScalpOnTradeTransaction(transaction);
  }

void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
  {
   if(EnableNativeScalper)
      JJ_ScalpOnChartEvent(id, lparam, dparam, sparam);
  }

void OnTimer()
  {
   if(EnableNativeScalper)
      JJ_ScalpOnTimer();
   if(EnableOneTimeDemoBuyTestOrder)
     {
      JJ_ExecuteOneTimeDemoBuyTest(
         _Symbol,
         StrategyMode,
         EnableLiveTrading,
         DemoTradeMagicNumber
      );
      return;
     }
   if(!EnableDemoResearchBridge)
      return;
   string response = "";
   if(!JJ_SendDemoResearchSnapshot(
         ResearchBridgeToken,
         StrategyMode,
         response
      ))
      return;
   if(EnableDemoOrderExecution)
      JJ_ExecuteDemoProposal(
         response,
         _Symbol,
         StrategyMode,
         EnableDemoOrderExecution,
         EnableLiveTrading,
         DemoTradeMagicNumber,
         ""
      );
  }
