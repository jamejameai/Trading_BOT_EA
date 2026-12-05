import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


class MQL5SafetyTest(unittest.TestCase):
    def test_ea_compilation_unit_includes_safety_modules(self) -> None:
        source = (ROOT / "mt5/Experts/JJ_Trading_EA.mq5").read_text()
        self.assertIn("#include <TradeExecutor.mqh>", source)
        self.assertIn("#include <PositionManager.mqh>", source)
        self.assertIn("input bool EnableLiveTrading = false;", source)

    def test_demo_executor_is_opt_in_and_rejects_non_demo_accounts(self) -> None:
        ea_source = (ROOT / "mt5/Experts/JJ_Trading_EA.mq5").read_text()
        executor_source = (ROOT / "mt5/Include/TradeExecutor.mqh").read_text()
        self.assertIn("input bool EnableDemoOrderExecution = false;", ea_source)
        self.assertIn("EnableLiveTrading = false;", ea_source)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", executor_source)
        self.assertIn("CTrade", executor_source)

    def test_executor_checks_demo_account_before_submitting_orders(self) -> None:
        source = (ROOT / "mt5/Include/TradeExecutor.mqh").read_text()
        ea_source = (ROOT / "mt5/Experts/JJ_Trading_EA.mq5").read_text()
        self.assertLess(
            source.index("ACCOUNT_TRADE_MODE_DEMO"),
            source.index("trade.Buy("),
        )
        self.assertLess(
            source.index("ACCOUNT_TRADE_MODE_DEMO"),
            source.index("trade.Sell("),
        )
        self.assertIn("EnableDemoOrderExecution", ea_source)
        self.assertIn("demo_execution_enabled", source)
        self.assertIn("if(!demo_execution_enabled)", source)
        self.assertIn("JJ_DemoRiskInputsAreSafe", source)
        self.assertIn("JJ_ExtractTradeProposalObject", source)
        self.assertIn('JJ_GetJsonString(proposal_json, "symbol"', source)

    def test_risk_inputs_cannot_loosen_demo_hard_limits(self) -> None:
        source = (ROOT / "mt5/Include/RiskManager.mqh").read_text()
        self.assertIn("JJ_HARD_MAX_RISK_PERCENT", source)
        self.assertIn("JJ_HARD_MAX_COMBINED_RISK_PERCENT", source)
        self.assertIn("JJ_HARD_MAX_DAILY_LOSS_PERCENT", source)
        self.assertIn("JJ_HARD_MIN_RISK_REWARD", source)

    def test_mql5_live_trading_input_defaults_to_false(self) -> None:
        source = (ROOT / "mt5/Experts/JJ_Trading_EA.mq5").read_text()
        self.assertIn("input bool EnableLiveTrading = false;", source)

    def test_research_bridge_is_opt_in_and_demo_only(self) -> None:
        source = (ROOT / "mt5/Experts/JJ_Trading_EA.mq5").read_text()
        self.assertIn("input bool EnableDemoResearchBridge = false;", source)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", source)
        self.assertIn("EventSetTimer", source)

    def test_research_bridge_adds_no_order_submission(self) -> None:
        source = (ROOT / "mt5/Include/ResearchBridge.mqh").read_text()
        for call in ("OrderSend(", "OrderSendAsync(", ".Buy(", ".Sell("):
            with self.subTest(call=call):
                self.assertNotIn(call, source)
        self.assertIn("WebRequest(", source)
        self.assertIn('"M5", PERIOD_M5', source)
        self.assertIn('"M1", PERIOD_M1', source)

    def test_one_time_demo_buy_test_is_opt_in_and_keeps_order_safety_gates(self) -> None:
        ea_source = (ROOT / "mt5/Experts/JJ_Trading_EA.mq5").read_text()
        executor_source = (ROOT / "mt5/Include/TradeExecutor.mqh").read_text()
        test_order_source = executor_source[
            executor_source.index("bool JJ_ExecuteOneTimeDemoBuyTest") :
        ]

        self.assertIn("input bool EnableOneTimeDemoBuyTestOrder = false;", ea_source)
        self.assertIn("JJ_ExecuteOneTimeDemoBuyTest", ea_source)
        self.assertIn("JJ_ExecuteDemoProposal(", executor_source)
        self.assertIn("specification.minimum_lot", test_order_source)
        self.assertIn(r'\"direction\":\"buy\"', test_order_source)
        self.assertNotIn(r'\"direction\":\"sell\"', test_order_source)
        self.assertIn("entry - stop_distance", test_order_source)
        self.assertIn("entry + 2.0 * stop_distance", test_order_source)
        self.assertIn("risk_budget_lots", test_order_source)
        self.assertIn("market move changed the test order", executor_source)
        self.assertIn("JJ_ValidateRiskReward(", executor_source)
        self.assertIn("GlobalVariableCheck(test_order_key)", executor_source)
        self.assertIn("GlobalVariableSet(test_order_key", executor_source)
        self.assertIn("GlobalVariableSetOnCondition(", executor_source)
        self.assertLess(
            executor_source.index("GlobalVariableSetOnCondition("),
            executor_source.index("trade.Buy("),
        )


if __name__ == "__main__":
    unittest.main()
