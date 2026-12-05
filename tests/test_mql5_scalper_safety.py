"""Static safety checks for the native MQL5 fast scalper.

These read the MQL5 source; they do not compile it or prove profitability.
Compile with MetaEditor and run the MT5 Strategy Tester for that.
"""

import math
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
ENGINE = ROOT / "mt5/Include/ScalpEngine.mqh"
EA = ROOT / "mt5/Experts/JJ_Trading_EA.mq5"


def _define(source: str, name: str) -> float:
    match = re.search(rf"#define\s+{name}\s+([0-9.]+)", source)
    if match is None:
        raise AssertionError(f"{name} is not defined")
    return float(match.group(1))


def _function_body(source: str, signature: str) -> str:
    start = source.index(signature)
    brace = source.index("{", start)
    depth = 0
    for index in range(brace, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[brace : index + 1]
    raise AssertionError(f"unbalanced body for {signature}")


def _run_mql(test: unittest.TestCase, source: str, structs: list, functions: list, main: str,
             defines: str = "JJ_HIST_", prefix: str = "") -> str:
    """Compiles real MQL5 structs and functions as C++ and returns what main prints."""
    compiler = shutil.which("c++") or shutil.which("clang++")
    if compiler is None:
        test.skipTest("no C++ compiler")
    code = "#include <cstdio>\n#include <algorithm>\ntypedef long long datetime;\n"
    code += "#define MathMin std::min\n#define MathMax std::max\n"
    code += "\n".join(re.findall(r"#define " + defines + r"\w+[ ]+-?\d+", source)) + "\n"
    code += prefix + "\n"
    for name in structs:
        test.assertIn(name, source)
        start = source.index(name)
        code += source[start:source.index("};", start) + 2] + "\n"
    for name in functions:
        test.assertIn(name, source)
        start = source.index(name)
        code += source[start:source.index("{", start)] + _function_body(source, name) + "\n"
    code = re.sub(r"&(\w+)\[\]", r"*\1", code)     # MQL5 array parameters
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "g.cpp"
        path.write_text(code + "int main(){" + main + "}")
        subprocess.run([compiler, "-std=c++17", str(path), "-o", folder + "/g"], check=True)
        return subprocess.run([folder + "/g"], capture_output=True, text=True, check=True).stdout


class NativeScalperSafetyTest(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.ea = EA.read_text()

    def test_scalper_is_opt_in_and_wired_into_the_ea(self) -> None:
        self.assertIn("input bool   EnableNativeScalper           = false;", self.engine)
        self.assertIn("#include <ScalpEngine.mqh>", self.ea)
        self.assertIn("JJ_ScalpOnTick(EnableLiveTrading)", self.ea)
        self.assertIn("JJ_ScalpInit(", self.ea)
        self.assertIn("JJ_ScalpDeinit()", self.ea)
        self.assertIn("input bool EnableLiveTrading = false;", self.ea)

    def test_scalper_cannot_run_together_with_bridge_execution(self) -> None:
        self.assertIn(
            "EnableNativeScalper &&\n      (EnableDemoOrderExecution || EnableOneTimeDemoBuyTestOrder)",
            self.ea,
        )

    def test_level_fvg_tap_setup_is_paused_by_default(self) -> None:
        self.assertRegex(
            self.engine,
            r"input bool\s+ScalpEnableZoneTapSetup\s*=\s*false;",
        )
        setup_gate = _function_body(self.engine, "bool JJ_ScalpSetupAllowed")
        self.assertIn("return(ScalpEnableZoneTapSetup);", setup_gate)

    def test_hard_limits_cap_trade_rate_and_risk(self) -> None:
        self.assertEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_TRADES_5MIN"), 10)
        self.assertEqual(_define(self.engine, "JJ_SCALP_WINDOW_SECONDS"), 300)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_OPEN"), 3)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_RISK_PERCENT"), 0.25)
        self.assertGreaterEqual(_define(self.engine, "JJ_SCALP_HARD_MIN_RISK_REWARD"), 1.0)
        self.assertGreaterEqual(_define(self.engine, "JJ_SCALP_HARD_MIN_ENTRY_GAP_SECONDS"), 5)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_HOLD_SECONDS"), 900)

    def test_inputs_are_checked_against_hard_limits(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpInputsAreSafe")
        for name in (
            "JJ_SCALP_HARD_MAX_TRADES_5MIN",
            "JJ_SCALP_HARD_MAX_OPEN",
            "JJ_SCALP_HARD_MAX_RISK_PERCENT",
            "JJ_SCALP_HARD_MIN_RISK_REWARD",
            "JJ_SCALP_HARD_MIN_ENTRY_GAP_SECONDS",
            "JJ_SCALP_HARD_MAX_HOLD_SECONDS",
            "JJ_HARD_MAX_DAILY_LOSS_PERCENT",
        ):
            with self.subTest(limit=name):
                self.assertIn(name, body)
        self.assertIn("loss-streak inputs are invalid", body)
        self.assertIn("JJ_HARD_MAX_DAILY_LOSS_PERCENT", body)  # daily loss lock stays mandatory

    def test_only_demo_or_strategy_tester_accounts(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpAccountAllowed")
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", body)
        self.assertIn("MQL_TESTER", body)
        self.assertNotIn("ACCOUNT_TRADE_MODE_REAL", self.engine)
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertLess(
            open_body.index("JJ_ScalpAccountAllowed()"),
            open_body.index("OrderSend("),
        )

    def test_every_order_carries_stop_loss_and_take_profit(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("request.sl = stop_loss;", body)
        self.assertIn("request.tp = take_profit;", body)
        self.assertLess(body.index("JJ_IsProtectedDirection("), body.index("OrderSend("))
        self.assertLess(body.index("JJ_CalculateLotSize("), body.index("OrderSend("))
        self.assertLess(body.index("JJ_CombinedRiskWithinLimit("), body.index("OrderSend("))
        self.assertLess(body.index("OrderCalcMargin("), body.index("OrderSend("))
        self.assertLess(body.index("OrderCheck("), body.index("OrderSend("))
        self.assertEqual(self.engine.count("OrderSend("), 1)
        self.assertNotIn("OrderSendAsync(", self.engine)

    def test_retries_only_on_definite_non_fills(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpRetryable")
        self.assertIn("TRADE_RETCODE_REQUOTE", body)
        self.assertIn("TRADE_RETCODE_PRICE_CHANGED", body)
        self.assertIn("TRADE_RETCODE_PRICE_OFF", body)
        # a timeout or lost connection may already have filled: never resend
        self.assertNotIn("TRADE_RETCODE_TIMEOUT", body)
        self.assertNotIn("TRADE_RETCODE_CONNECTION", body)

    def test_unprotected_positions_get_a_stop_or_are_closed(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn("if(stop_loss <= 0.0)", body)
        self.assertIn('JJ_ScalpClose(ticket, "stop could not be attached")', body)
        self.assertIn('JJ_ScalpClose(ticket, "time stop")', body)
        self.assertLess(body.index("if(stop_loss <= 0.0)"), body.index("time stop"))

    def test_entry_gate_enforces_rate_spread_and_day_locks(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpEntryAllowed")
        for marker in (
            "g_scalp_daily_loss_lock",
            "g_scalp_daily_profit_lock",
            "JJ_ScalpCoolingDown(now)",
            "ScalpMaxSpreadPoints",
            "JJ_ScalpEntriesInWindow(now) >= ScalpMaxTradesPer5Min",
            "ScalpMinSecondsBetweenEntries",
            "g_scalp_max_open",
            "JJ_SCALP_MAX_TICK_AGE_SECONDS",
        ):
            with self.subTest(marker=marker):
                self.assertIn(marker, body)

    def test_loss_streak_cooldown_rule(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpCoolingDown")
        self.assertIn("g_scalp_loss_streak >= ScalpMaxConsecutiveLosses", body)
        self.assertIn("ScalpLossCooldownMinutes * 60", body)
        self.assertIn("ScalpLossCooldownMinutes > 0", body)  # 0 switches the pause off

    def test_daily_profit_lock_stays_on_for_the_day(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshStats")
        self.assertIn("g_scalp_profit_lock_day = day_start;", body)
        self.assertIn("g_scalp_daily_profit_lock = !JJ_ScalpProfitLockOff() && g_scalp_profit_lock_day == day_start;", body)

    def test_positions_are_managed_even_when_entries_are_blocked(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpOnTick")
        self.assertLess(
            body.index("JJ_ScalpManagePositions(tick)"),
            body.index("JJ_ScalpEntryAllowed(tick, reason)"),
        )

    def test_scalper_only_touches_its_own_magic_number(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpIsOwnPosition")
        self.assertIn("POSITION_MAGIC) == ScalpMagicNumber", body)
        self.assertIn("POSITION_SYMBOL) == _Symbol", body)

    # --- v0.30: buttons, market flow, slippage, candle trail, riding ---

    def test_stop_button_blocks_entries_first(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpEntryAllowed")
        self.assertIn('"auto is off - BUY / SELL still work";', body)
        self.assertLess(body.index("if(!g_scalp_running)"), body.index("JJ_ScalpAccountAllowed()"))

    def test_run_state_is_saved_and_tester_always_runs(self) -> None:
        load = _function_body(self.engine, "bool JJ_ScalpLoadRunState")
        self.assertIn("JJ_ScalpIsTester()", load)
        self.assertIn("GlobalVariableCheck(key)", load)
        self.assertIn("return(ScalpAutoStart);", load)
        self.assertIn("input bool   ScalpAutoStart                = false;", self.engine)
        save = _function_body(self.engine, "void JJ_ScalpSetRunning")
        self.assertIn("GlobalVariableSet(JJ_ScalpRunKey()", save)

    def test_close_all_is_one_click_retries_and_tells_the_truth(self) -> None:
        event = _function_body(self.engine, "void JJ_ScalpOnChartEvent")
        self.assertIn('JJ_ScalpCloseAll("CLOSE ALL button")', event)
        self.assertNotIn("confirm", event)
        body = _function_body(self.engine, "void JJ_ScalpCloseAll")
        self.assertIn("attempt <= JJ_SCALP_CLOSE_ATTEMPTS && !done", body)
        self.assertIn("STILL OPEN", body)
        self.assertIn("JJ_ScalpIsOwnPosition()", body)
        close = _function_body(self.engine, "bool JJ_ScalpClose(")
        self.assertIn("TRADE_RETCODE_DONE ", close)
        self.assertIn("if(!PositionSelectByTicket(ticket))", close)
        self.assertIn("JJ_ScalpOnChartEvent(id, lparam, dparam, sparam)", self.ea)
        self.assertIn("void OnChartEvent(", self.ea)

    def test_entries_follow_the_market_flow(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn("flow.tradeable && flow.score >= ScalpMinFlowScore", body)
        self.assertIn("flow.tradeable && flow.score <= -ScalpMinFlowScore", body)
        gate = _function_body(self.engine, "bool JJ_ScalpEntryAllowed")
        self.assertIn("!g_scalp_flow.tradeable", gate)

    def test_market_flow_blocks_chop_spikes_and_dead_markets(self) -> None:
        flow = (ROOT / "mt5/Include/MarketFlow.mqh").read_text()
        body = _function_body(flow, "bool JJ_FlowCompute")
        self.assertIn("flow.adx < min_adx", body)
        self.assertIn("flow.atr > flow.atr_average * spike_ratio", body)
        self.assertIn("JJ_FLOW_QUIET_RATIO", body)
        self.assertEqual(body.count("flow.tradeable = false;"), 3)
        # closed bars only: every indicator read starts at shift 1 or later
        self.assertNotIn(", 0, buffer", flow)
        self.assertNotIn("JJ_FlowValue(g_flow_m1_fast, 0", body)

    def test_fill_slippage_is_reanchored_once(self) -> None:
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("g_scalp_requested[tracked] = entry;", open_body)
        self.assertIn("JJ_ScalpReanchorToFill(result.order", open_body)
        body = _function_body(self.engine, "bool JJ_ScalpReanchorToFill")
        self.assertIn("g_scalp_requested[tracked] = 0.0;", body)
        self.assertIn("fill - risk_distance", body)
        manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertLess(manage.index("JJ_ScalpReanchorToFill("), manage.index("if(stop_loss <= 0.0)"))

    def test_stop_follows_the_last_closed_candle_and_only_tightens(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn("g_scalp_last_low - buffer", body)
        self.assertIn("g_scalp_last_high + spread + buffer", body)
        self.assertIn("MathMax(desired, candle)", body)
        self.assertIn("MathMin(desired, candle)", body)
        self.assertIn("desired >= stop_loss + min_step", body)
        self.assertIn("desired <= stop_loss - min_step", body)

    def test_riding_is_limited_and_only_when_secured(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn("if(flow_with && secured && take_profit > 0.0 && ScalpMaxTpExtensions > 0)", body)
        self.assertIn("extensions < ScalpMaxTpExtensions", body)
        self.assertIn('JJ_ScalpClose(ticket, "max ride time")', body)
        self.assertIn('JJ_ScalpClose(ticket, "market flow turned against")', body)
        self.assertIn("hold_limit = manual ? ManualMaxHoldSeconds : ScalpMaxHoldSeconds", body)
        self.assertIn("if(!secured && age >= hold_limit)", body)
        self.assertIn("ride_limit = manual ? JJ_SCALP_HARD_MAX_HOLD_SECONDS : ScalpMaxRideSeconds", body)
        self.assertIn("if(age >= ride_limit)", body)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_RIDE_SECONDS"), 1800)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_TP_EXTENSIONS"), 10)


class SafeScalpTest(unittest.TestCase):
    """v2.80: one unlocked order at a time, pause after a losing group; SAFE button."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _run_groups(self, lines: str) -> str:
        return _run_mql(self, self.stats, ["struct JJManualGroups"], ["void JJ_ManualGroupAdd"],
                        "JJManualGroups g={};" + lines + 'printf("%lld %lld", g.loss[0], g.loss[1]);')

    def test_losing_group_is_remembered_for_its_side_only(self) -> None:
        self.assertEqual(self._run_groups("JJ_ManualGroupAdd(g,1,100,200,-25,true);"), "200 0")
        self.assertEqual(self._run_groups("JJ_ManualGroupAdd(g,-1,100,200,-25,true);"), "0 200")

    def test_group_that_ends_in_profit_is_no_loss(self) -> None:
        self.assertEqual(self._run_groups("JJ_ManualGroupAdd(g,1,100,200,-5,true);"
                                          "JJ_ManualGroupAdd(g,1,150,260,9,true);"), "0 0")

    def test_small_winner_after_a_losing_group_does_not_end_the_pause(self) -> None:
        self.assertEqual(self._run_groups("JJ_ManualGroupAdd(g,1,100,200,-25,true);"
                                          "JJ_ManualGroupAdd(g,1,300,400,2,true);"), "200 0")

    def test_manual_results_reach_the_groups_before_bot_learning_skips_them(self) -> None:
        body = _function_body(self.stats, "void JJ_StatsRefresh")
        self.assertLess(body.index("JJ_ManualGroupAdd("), body.index("int context = JJ_ContextIndex("))

    def test_every_open_order_must_be_locked_first(self) -> None:
        count = _function_body(self.engine, "int JJ_SafeUnlockedCount")
        self.assertIn("JJ_ScalpIsOwnPosition()", count)
        self.assertIn("stop <= 0.0 || side * (stop - open) <= 0.0", count)
        reason = _function_body(self.engine, "string JJ_SafeReason")
        self.assertIn("JJ_SafeUnlockedCount() > 0", reason)
        self.assertIn("JJ_SafePauseMinutes(is_buy)", reason)
        self.assertIn("JJ_SAFE_PAUSE_SECONDS", _function_body(self.engine, "int JJ_SafePauseMinutes"))
        self.assertEqual(_define(self.engine, "JJ_SAFE_PAUSE_SECONDS"), 900)
        self.assertIn("JJ_SafeReason(is_buy)", _function_body(self.engine, "bool JJ_ScalpManualAllowed"))

    def test_fast_second_click_waits_for_the_first_order_to_show(self) -> None:
        self.assertIn("now_ms - g_safe_open_ms < JJ_SAFE_SETTLE_MS", _function_body(self.engine, "string JJ_SafeReason"))
        click = _function_body(self.engine, "void JJ_ScalpManualTrade")
        self.assertLess(click.index("JJ_ScalpOpen("), click.index("g_safe_open_ms = GetTickCount();"))
        self.assertGreaterEqual(_define(self.engine, "JJ_SAFE_SETTLE_MS"), 1000)

    def test_safe_is_always_on_for_real_money(self) -> None:
        body = _function_body(self.engine, "bool JJ_SafeScalp()")
        self.assertIn("g_safe_scalp ||", body)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", body)
        self.assertIn("input bool   SafeScalpStart                = true;", self.engine)

    def test_panel_button_switches_and_remembers(self) -> None:
        self.assertIn("JJ_PANEL_ACTION_SAFE", self.panel)
        self.assertIn("JJ_PANEL_BTN_SAFE, JJ_PANEL_BTN_SLOT", self.panel)
        self.assertIn("JJ_ScalpToggleSafe();", self.engine)
        self.assertIn('JJ_ScalpManualKey("SAFE")', _function_body(self.engine, "void JJ_ScalpToggleSafe"))
        self.assertIn('JJ_ScalpManualKey("SAFE")', _function_body(self.engine, "void JJ_ScalpLoadManualSettings"))


class CleanPanelTest(unittest.TestCase):
    """v2.90: open trades with SL / TP price and money, trade history, one at a time against bursts."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _history(self, lines: str) -> str:
        return _run_mql(self, self.stats, ["struct JJHistoryRow", "struct JJHistory\n"], ["void JJ_HistoryAdd"],
                        "JJHistory h={};" + lines +
                        'printf("%d|%d %.2f %.2f %.2f %.1f %d", h.count, h.row[0].orders, h.row[0].lots, '
                        'h.row[0].entry, h.row[0].exit, h.row[0].net, h.row[0].how);')

    def test_orders_of_one_burst_are_one_history_row(self) -> None:
        out = self._history("JJ_HistoryAdd(h,1,0.1,100,98,-20,10,50,1);JJ_HistoryAdd(h,1,0.1,102,98,-40,12,51,1);")
        self.assertEqual(out, "1|2 0.20 101.00 98.00 -60.0 1")

    def test_different_endings_in_a_burst_are_marked_mixed(self) -> None:
        out = self._history("JJ_HistoryAdd(h,1,0.1,100,98,-20,10,50,1);JJ_HistoryAdd(h,1,0.1,100,101,10,12,51,2);")
        self.assertTrue(out.endswith(" 4"), out)

    def test_separate_trades_get_their_own_row_newest_first(self) -> None:
        out = self._history("JJ_HistoryAdd(h,1,0.1,100,98,-20,10,50,1);JJ_HistoryAdd(h,1,0.1,100,105,50,60,70,3);")
        self.assertEqual(out, "2|1 0.10 100.00 105.00 50.0 3")

    def test_other_side_is_never_merged_and_rows_are_limited(self) -> None:
        lines = "".join(f"JJ_HistoryAdd(h,{1 if i % 2 else -1},0.1,100,101,{i},10,50,0);" for i in range(14))
        self.assertTrue(self._history(lines).startswith("10|1 "))

    def test_one_at_a_time_and_bursts_are_counted_apart(self) -> None:
        out = _run_mql(self, self.stats, ["struct JJManualGroups"], ["void JJ_ManualGroupAdd"],
                       "JJManualGroups g={};"
                       "JJ_ManualGroupAdd(g,1,10,20,5,true);"                                       # alone
                       "JJ_ManualGroupAdd(g,-1,30,50,-7,true);JJ_ManualGroupAdd(g,-1,31,51,-8,true);"  # burst
                       "JJ_ManualGroupAdd(g,1,90,95,-99,false);"                                    # another day
                       'printf("%.0f %d %.0f %d", g.day[0], g.day_orders[0], g.day[1], g.day_orders[1]);')
        self.assertEqual(out, "5 1 -15 2")

    def test_open_trades_show_price_and_money_at_stop_and_target(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpPanelTrades")
        for part in ("POSITION_SL", "POSITION_TP", "JJ_ScalpMoneyAt(stop", "JJ_ScalpMoneyAt(target"):
            self.assertIn(part, body)

    def test_margin_refusal_says_the_largest_lot(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn('"not enough free margin (max "', body)

class WidePanelTest(unittest.TestCase):
    """v3.00: 180% width, two columns. The real layout code runs as C++ for several chart sizes."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def test_width_is_180_percent_of_the_old_panel(self) -> None:
        self.assertEqual(_define(self.panel, "JJ_PANEL_W"), 594)   # 330 x 1.8

    def _fit(self, room: int) -> tuple:
        out = _run_mql(self, self.panel, ["struct JJPanelFit"], ["void JJ_PanelChoose"],
                       f"JJPanelFit f={{}};JJ_PanelChoose(f,{room},false,0);"
                       'printf("%d %d %d %d %d", f.hist, f.sig, f.perf, f.live, f.height);', "JJ_PANEL_")
        return tuple(int(n) for n in out.split())

    def test_everything_fits_the_owners_laptop_chart(self) -> None:
        room = 1185 // 2 - 20 - 4 - int(_define(self.panel, "JJ_PANEL_H_BASE"))
        for lower in (room, room - 10):                          # panel at y = 20 and y = 30
            hist, sig, perf, live, height = self._fit(lower)
            self.assertEqual((sig, perf, live), (1, 1, 1))
            self.assertGreaterEqual(hist, 6)
        self.assertLessEqual(height, room)

    def test_lower_part_never_leaves_the_chart(self) -> None:
        for room in range(-50, 400, 7):
            with self.subTest(room=room):
                self.assertLessEqual(self._fit(room)[4], max(0, room))

    def test_small_chart_shrinks_the_panel_instead_of_cutting_it(self) -> None:
        body = _function_body(self.panel, "void JJ_PanelCreate")
        self.assertIn("CHART_WIDTH_IN_PIXELS", body)
        self.assertIn("g_panel_scale *= g_panel_font;", body)
        self.assertIn("JJ_PanelFont(size)", _function_body(self.panel, "void JJ_PanelLabel"))
        self.assertNotIn("g_panel_scale * 100.0", self.panel)     # a shrunk size is never the next start size

    def test_risk_box_asks_the_real_button_gate(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpPanelRisk")
        for part in ("JJ_ScalpManualAllowed(true, tick", "JJ_ScalpManualAllowed(false, tick", "OrderCalcMargin(",
                     "JJ_ScalpOpenStopLoss()", "JJ_HARD_MAX_DAILY_LOSS_PERCENT"):
            self.assertIn(part, body)

    def test_account_tiles(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpPanelAccount")
        for part in ("ACCOUNT_BALANCE", "ACCOUNT_EQUITY", "ACCOUNT_MARGIN_FREE", "g_scalp_account_day_pnl"):
            self.assertIn(part, body)

class YesOrNoTest(unittest.TestCase):
    """v4.40: the shown price is the exact close that gives the signal, and every watch ends with YES or NO."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def _trigger(self, ema, sum13, high, low, prev, side) -> float:
        return float(_run_mql(self, self.advisor, [], ["double JJ_CloseTrigger"],
                              f'printf("%.8f", JJ_CloseTrigger({ema},{sum13},{high},{low},{prev},{side}));', "JJ_NONE_",
                              "#define JJ_FADE_STRETCH_ATR 3.0\n#define JJ_FADE_EMA_K (2.0 / 22.0)"))

    def test_shown_price_is_exactly_the_close_that_gives_the_signal(self) -> None:
        ema, sum13, prev, k = 3660.0, 22.0, 3656.0, 2.0 / 22.0
        def stretch(close, high, low):                     # the signal's own arithmetic once the candle is closed
            atr = (sum13 + max(high, close, prev) - min(low, close, prev)) / 14
            return (close - (ema + k * (close - ema))) / atr
        for side, high, low in ((1, 3656.5, 3655.0), (1, 3657.0, 3640.0), (-1, 3657.0, 3655.5), (-1, 3680.0, 3655.0)):
            with self.subTest(side=side, high=high, low=low):
                price = self._trigger(ema, sum13, high, low, prev, side)
                self.assertGreaterEqual(-side * stretch(price - side * 0.001, high, low), 3.0)
                self.assertLess(-side * stretch(price + side * 0.001, high, low), 3.0)

    def test_every_watch_ends(self) -> None:
        def result(state, signal, new_bar, past, age, second):
            return int(_run_mql(self, self.advisor, [], ["int JJ_WatchResult"],
                                f'printf("%d", JJ_WatchResult({state},{signal},{new_bar},{past},{age},{second}));', "JJ_WATCH_"))
        self.assertEqual(result(1, "true", "true", "true", 30, 1), 1)          # signal = YES from every state
        self.assertEqual(result(2, "true", "true", "true", 30, 1), 1)
        self.assertEqual(result(2, "false", "false", "false", 30, 40), 0)      # the candle is still open
        self.assertEqual(result(2, "false", "true", "false", 30, 1), -1)       # closed back = NO at once
        self.assertEqual(result(2, "false", "true", "true", 30, 5), 0)         # closed past, but blocked (spike, spread): short wait
        self.assertEqual(result(2, "false", "true", "true", 80, 50), -1)       # then NO as well
        self.assertEqual(result(1, "false", "true", "false", 599, 1), 0)
        self.assertEqual(result(1, "false", "true", "false", 600, 1), -1)

    def test_watch_only_talks_and_never_orders(self) -> None:
        body = _function_body(self.engine, "void JJ_WatchRefresh")
        for part in ('JJ_TgEvent("touch"', 'JJ_TgEvent("cancel"', "JJ_WatchResult(", "JJ_SignalPrice(", "JJ_MarketBlocks("):
            self.assertIn(part, body)
        for word in ("JJ_ScalpOpen(", "OrderSend", "JJ_ScalpClose", "g_fast.action ="):
            self.assertNotIn(word, body)

    def test_no_get_ready_on_top_of_a_watch_or_a_fresh_no(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpGetReady")
        self.assertLess(body.index("g_watch != JJ_WATCH_NONE || tick.time < g_watch_quiet"), body.index('JJ_TgEvent("ready"'))

    def test_every_shown_price_comes_from_the_same_place(self) -> None:
        self.assertEqual(self.engine.count("JJ_FadeTrigger("), 1)              # only the fallback while data is loading
        self.assertIn("JJ_FadeTrigger(", _function_body(self.engine, "double JJ_SignalPrice"))


class HoldOrFastTest(unittest.TestCase):
    """v4.50: the stop follows the travel forecast, every signal and trade is HOLD A LITTLE or FAST (holdfast*.py)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def _out(self, names, body) -> str:
        return _run_mql(self, self.advisor, [], names, body, "JJ_NONE_",
                        "#include <cmath>\n#include <algorithm>\n#define MathLog std::log\n#define MathExp std::exp\n"
                        "#define JJ_BAL_STOP_ATR 5.0\n#define JJ_BAL_LOCK_R 0.7\n#define JJ_BAL_KEEP 0.5\n"
                        "#define JJ_TRAVEL_SHARE 0.58\n#define JJ_STOP_ATR_MIN 3.0\n#define JJ_STOP_ATR_MAX 7.5\n"
                        "#define JJ_FAST_LOCK_ATR 1.5\n#define JJ_HOLD_DIP_ATR 3.0\n#define JJ_LATE_ATR 2.0")

    def test_numbers_are_the_tested_ones(self) -> None:
        for name, value in (("JJ_TRAVEL_SHARE", 0.58), ("JJ_STOP_ATR_MIN", 3.0), ("JJ_STOP_ATR_MAX", 7.5),
                            ("JJ_FAST_LOCK_ATR", 1.5), ("JJ_HOLD_DIP_ATR", 3.0), ("JJ_LATE_ATR", 2.0)):
            self.assertEqual(_define(self.advisor, name), value)

    def test_travel_forecast_equals_the_lab(self) -> None:
        out = self._out(["double JJ_Travel60"], 'printf("%.2f %.1f %.1f", JJ_Travel60(2.12786,2.6655,2.12737,17), JJ_Travel60(2,2,2,22), JJ_Travel60(0,2,2,15));')
        travel, night, empty = map(float, out.split())
        self.assertAlmostEqual(travel, 21.95, delta=0.05)
        self.assertEqual((night, empty), (0.0, 0.0))                      # no data for that hour: no estimate

    def test_stop_follows_the_market_inside_limits(self) -> None:
        out = self._out(["double JJ_ScaledStopAtr"], 'printf("%.2f %.2f %.2f %.2f %.2f", JJ_ScaledStopAtr(2.12786,21.952), JJ_ScaledStopAtr(2,0), JJ_ScaledStopAtr(0,9), JJ_ScaledStopAtr(9,9), JJ_ScaledStopAtr(1,90));')
        self.assertEqual(out.split(), ["5.98", "5.00", "5.00", "3.00", "7.50"])

    def test_only_a_deep_buy_dip_may_be_held(self) -> None:
        out = self._out(["bool JJ_CanHold"], 'printf("%d%d%d%d%d%d", JJ_CanHold(1,-3.0,1), JJ_CanHold(1,-3.5,0), JJ_CanHold(1,-2.9,1), JJ_CanHold(1,-3.5,-1), JJ_CanHold(-1,3.5,1), JJ_CanHold(-1,-3.5,1));')
        self.assertEqual(out, "110000")

    def test_fast_locks_earlier_but_never_later_than_before(self) -> None:
        out = self._out(["double JJ_LockAt"], 'printf("%.2f %.2f %.2f %.2f", JJ_LockAt(10,2,true), JJ_LockAt(10,2,false), JJ_LockAt(3,2,false), JJ_LockAt(10,0,false));')
        self.assertEqual(out.split(), ["7.00", "3.00", "2.10", "7.00"])

    def test_one_stop_number_everywhere(self) -> None:
        self.assertIn("JJ_BalancedOn(manual) ? g_plan_atr", _function_body(self.engine, "double JJ_StopAtr"))
        for f in ("double JJ_PhoneStop", "double JJ_ButtonLot", "double JJ_PlanStop", "string JJ_SituationFields"):
            self.assertIn("g_plan_atr", _function_body(self.engine, f))
        body = _function_body(self.engine, "void JJ_SituationRefresh")
        self.assertIn("FollowMarketPlan ? JJ_ScaledStopAtr(", body)
        self.assertLess(body.index("g_plan_atr = JJ_BAL_STOP_ATR;"), body.index("return;                                  // asked again"))

    def test_trades_opened_before_the_update_keep_their_exit(self) -> None:
        body = _function_body(self.engine, "bool JJ_TradeHold")
        self.assertIn("else if(TimeCurrent() - opened <= JJ_LABEL_SECONDS)", body)
        for word in ("PositionModify", "JJ_ScalpClose", "PositionSelect", "OrderSend"):
            self.assertNotIn(word, body)

    def test_an_order_after_the_signal_gets_the_answer_of_the_signal(self) -> None:
        body = _function_body(self.engine, "bool JJ_TradeHold")
        self.assertIn("stretch = MathMin(stretch, -JJ_HOLD_DIP_ATR);", body)
        self.assertIn("side > 0 && g_scalp_signal_side[1] > 0", body)
        self.assertIn("g_scalp_atr * g_plan_atr, a.stretch)", _function_body(self.engine, "void JJ_ScalpAnnounce"))   # phone stop

    def test_label_reaches_telegram(self) -> None:
        for f in ("bool JJ_ScalpAutoSignal", "void JJ_ScalpAnnounce", "bool JJ_TradeHold"):
            self.assertIn("JJ_HoldFields(", _function_body(self.engine, f))
        self.assertIn('JJ_TgEvent("label"', _function_body(self.engine, "bool JJ_TradeHold"))


class EntryAndStopMessageTest(unittest.TestCase):
    """v4.70: every label and signal carries the stop a big phone order would really get."""

    def test_fields(self) -> None:
        engine = ENGINE.read_text()
        fields = _function_body(engine, "string JJ_HoldFields")
        self.assertIn('JJ_TgNumber("tight", g_scalp_atr * ManualStopAtrMultiplier, 2)', fields)
        self.assertIn('JJ_TgNumber("plan_stop", g_scalp_atr * JJ_StopAtr(true), 2)', fields)
        self.assertIn('JJ_TgNumber("stop", open_price - side * risk, _Digits)', _function_body(engine, "bool JJ_TradeHold"))
        self.assertRegex(engine, r"#define\s+JJ_LABEL_GAP\s+10")


class UnusedSideTest(unittest.TestCase):
    """v4.61: a full bar for a SELL that is never signalled looked like a missing Telegram message."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_live_bar_names_the_side_and_is_grey_when_unused(self) -> None:
        body = _function_body(self.engine, "void JJ_LiveTexts")
        self.assertIn("bool unused = live > 0.0 && !ScalpSellSignals;", body)
        self.assertIn('"% off"', body)
        self.assertLess(body.index("v.bar_clr = unused ? JJ_CLR_GREY"), body.index("if(g_fast.action != 0)"))
        self.assertIn("(g_fast.score >= 100 && !unused)", body)          # says "no SELL now" instead of "blocked now"

    def test_distance_step_is_not_green_for_an_unused_sell(self) -> None:
        self.assertIn("data.step[4] = g_fast.score >= 100 && (ScalpSellSignals || g_fast.stretch < 0.0);", self.engine)

    def test_off_text_names_the_button(self) -> None:
        self.assertIn('"SIGNALS ARE OFF - press GET SIGNALS"', self.engine)


class OneSignalAtATimeTest(unittest.TestCase):
    """v4.60: three SELL signals in 20 minutes lost on one idea (3 Dec). repeat.py: one at a time, worst days -5R instead of -15R."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.signal = _function_body(self.engine, "bool JJ_ScalpAutoSignal")

    def test_minutes_are_the_tested_ones(self) -> None:
        self.assertEqual((_define(self.advisor, "JJ_FAST_MINUTES"), _define(self.advisor, "JJ_HOLD_MINUTES")), (15, 60))
        self.assertIn('JJ_TgNumber("mins", hold ? JJ_HOLD_MINUTES : JJ_FAST_MINUTES, 0)', _function_body(self.engine, "string JJ_HoldFields"))

    def test_signal_ends_at_stop_or_take_profit(self) -> None:
        out = _run_mql(self, self.advisor, [], ["bool JJ_SignalOver"],
                       'printf("%d%d%d%d%d%d", JJ_SignalOver(1,90,105,104,91), JJ_SignalOver(1,90,105,104,90), JJ_SignalOver(1,90,105,105,91),'
                       ' JJ_SignalOver(-1,110,95,109,96), JJ_SignalOver(-1,110,95,110,96), JJ_SignalOver(-1,110,95,109,95));', "JJ_NONE_")
        self.assertEqual(out, "011011")

    def test_no_second_signal_while_one_runs(self) -> None:
        gate = self.signal.index("JJ_PaperRunning(side)")
        self.assertLess(gate, self.signal.index("g_auto_signal_time[side] = now;"))       # refused before anything is counted
        self.assertLess(gate, self.signal.index('JJ_TgEvent("signal"'))
        self.assertIn('JJ_TgText("against"', self.signal)                                 # the other side still runs: say it
        body = _function_body(self.engine, "bool JJ_PaperRunning")
        self.assertIn("JJ_SignalOver(", body)
        self.assertIn("g_paper_until[index]", body)


class BalancedPlanTest(unittest.TestCase):
    """v4.30: SMART trades get a 5 ATR stop, a target at the same distance and a smaller lot (sltp.py)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def _number(self, name, call) -> float:
        return float(_run_mql(self, self.advisor, [], [name], f'printf("%.4f", {call});', "JJ_NONE_",
                              "#include <cmath>\n#define MathFloor std::floor\n"
                              "#define JJ_BAL_STOP_ATR 5.0\n#define JJ_BAL_LOCK_R 0.7\n#define JJ_BAL_KEEP 0.5"))

    def test_tested_numbers(self) -> None:
        self.assertIn("input bool   BalancedPlan                  = true;", self.engine)
        for name, value in (("JJ_BAL_STOP_ATR", 5.0), ("JJ_BAL_LOCK_R", 0.7), ("JJ_BAL_KEEP", 0.5)):
            self.assertEqual(_define(self.advisor, name), value)

    def test_target_is_as_far_as_the_stop(self) -> None:
        self.assertIn("JJ_BalancedOn(manual) ? 1.0", _function_body(self.engine, "double JJ_TargetRR"))

    def test_lock_starts_at_70_percent_and_keeps_half(self) -> None:
        f = "double JJ_BalancedKeep"
        self.assertEqual(self._number(f, "JJ_BalancedKeep(6.9, 7.0)"), 0.0)
        self.assertEqual(self._number(f, "JJ_BalancedKeep(7.0, 7.0)"), 3.5)
        self.assertEqual(self._number(f, "JJ_BalancedKeep(9.0, 7.0)"), 4.5)

    def test_balanced_rule_replaces_the_early_lock(self) -> None:
        body = _function_body(self.engine, "void JJ_SmartExit")
        self.assertIn("bool hold = balanced || JJ_SmartHold(side);", body)        # no cut at market
        self.assertLess(body.index("SmartFollowPrice);"), body.index("keep = JJ_BalancedKeep(gain, JJ_LockAt("))
        self.assertLess(body.index("keep = JJ_BalancedKeep("), body.index("if(keep > 0.0)\n     {\n      double lock"))

    def test_wider_stop_never_costs_more_money(self) -> None:
        f = "double JJ_BalancedLot"
        self.assertAlmostEqual(self._number(f, "JJ_BalancedLot(0.60, 1.5, 5.0, 0.01, 0.01)"), 0.18)
        self.assertAlmostEqual(self._number(f, "JJ_BalancedLot(0.10, 1.5, 5.0, 0.01, 0.01)"), 0.03)
        self.assertAlmostEqual(self._number(f, "JJ_BalancedLot(0.01, 1.5, 5.0, 0.01, 0.01)"), 0.01)      # broker minimum
        self.assertIn("JJ_ButtonLot()", _function_body(self.engine, "bool JJ_ScalpOpen"))

    def test_phone_stop_gets_room_only_inside_one_percent(self) -> None:
        f = "double JJ_BalancedPhoneStop"
        self.assertEqual(self._number(f, "JJ_BalancedPhoneStop(3.0, 1.5, 5.0, 26.0, 60.0)"), 4.5)       # 0.60 lot: as before
        self.assertEqual(self._number(f, "JJ_BalancedPhoneStop(3.0, 1.5, 5.0, 26.0, 1.0)"), 15.0)       # 0.01 lot: full plan
        self.assertEqual(self._number(f, "JJ_BalancedPhoneStop(3.0, 1.5, 5.0, 26.0, 2.0)"), 13.0)
        self.assertEqual(self._number(f, "JJ_BalancedPhoneStop(3.0, 1.5, 5.0, -9.0, 1.0)"), 4.5)        # budget already used
        self.assertIn("JJ_PhoneStop(", _function_body(self.engine, "bool JJ_PhoneAdopt"))
        self.assertIn("PositionSelectByTicket(ticket)", _function_body(self.engine, "double JJ_PhoneStop"))

    def test_every_lot_and_risk_number_uses_the_same_stop(self) -> None:
        self.assertIn("JJ_StopAtr(true)", _function_body(self.engine, "double JJ_ButtonStop"))
        self.assertIn("JJ_StopAtr(manual)", _function_body(self.engine, "bool JJ_ScalpOpen"))
        for f in ("double JJ_SafeMaxLot", "double JJ_ScalpManualLotNow"):
            self.assertIn("JJ_ButtonStop()", _function_body(self.engine, f))

    def test_bars_are_written_for_the_stop_check(self) -> None:
        body = _function_body(self.engine, "void JJ_BarsExport")
        for part in ("JJ_ScalpIsTester()", "CopyRates(_Symbol, PERIOD_M1, 1,", "JJ_TG_BARS"):
            self.assertIn(part, body)


class MarketSituationTest(unittest.TestCase):
    """v4.20: GOOD / CAREFUL / BAD = when to sit at the laptop (goodmarket.py), pause after a loss, journal."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def _why(self, day=3, hour=12, speed=0.8, fall=0.3, rise=0.3, spread="true", news="false") -> tuple:
        out = _run_mql(self, self.advisor, [], ["int JJ_SituationWhy", "int JJ_SituationLevel"],
                       f"int w=JJ_SituationWhy({day},{hour},{speed},{fall},{rise},{spread},{news});"
                       'printf("%d %d", JJ_SituationLevel(w), w);', "JJ_(?:SIT_|FADE_HOUR_)",
                       "#define JJ_FAST_MARKET_ATR 1.5")
        return tuple(int(v) for v in out.split())

    def test_good_only_when_every_tested_condition_holds(self) -> None:
        self.assertEqual(self._why()[0], 1)
        self.assertEqual(self._why(hour=9)[0], 1)
        for case in ({"hour": 8}, {"hour": 17}, {"day": 6}, {"day": 0}, {"speed": 1.4}, {"fall": 1.6}, {"rise": 1.6}, {"spread": "false"}):
            with self.subTest(case=case):
                self.assertEqual(self._why(**case)[0], -1)
        for case in ({"hour": 16}, {"speed": 1.0}, {"fall": 1.2}, {"news": "true"}):
            with self.subTest(case=case):
                self.assertEqual(self._why(**case)[0], 0)
        self.assertEqual(self._why(speed=0.0)[0], -1)            # unknown is never good

    def test_telegram_message_needs_ten_steady_minutes_and_closed_candles(self) -> None:
        self.assertEqual(_define(self.advisor, "JJ_SIT_STEADY_BARS"), 10)
        body = _function_body(self.engine, "void JJ_SituationRefresh")
        for part in ("iClose(_Symbol, PERIOD_M1, 1)", "JJ_SIT_STEADY_BARS", 'JJ_TgEvent("market"'):
            self.assertIn(part, body)
        for word in ("JJ_ScalpOpen(", "OrderSend", "JJ_ScalpClose"):
            self.assertNotIn(word, body)                          # information only
        self.assertIn('GlobalVariableGet(JJ_ScalpManualKey("SITGOOD"))', self.engine)   # no repeated message after a re-attach

    def test_same_side_rests_after_a_loss_also_with_safe_off(self) -> None:
        self.assertRegex(self.engine, r"input bool   LearnPauseAfterLoss\s+= true;")
        gate = _function_body(self.engine, "bool JJ_ScalpManualAllowed")
        self.assertIn("JJ_SafeScalp() ? JJ_SafeReason(is_buy) : JJ_LossPauseReason(is_buy)", gate)
        body = _function_body(self.engine, "string JJ_LossPauseReason")
        self.assertIn("LearnPauseAfterLoss", body)
        self.assertIn("JJ_SafePauseMinutes(is_buy)", body)

    def test_every_trade_is_written_with_its_market_and_can_be_joined(self) -> None:
        self.assertEqual(self.engine.count("JJ_JournalFields()"), 4)      # definition, panel or bot, phone, auto signal
        self.assertIn('JJ_TgText("pos"', _function_body(self.engine, "void JJ_ScalpOnTradeTransaction"))


class SignalOnlyTest(unittest.TestCase):
    """v4.10: the auto bot sends its ready entry to Telegram and places no order; buttons still work."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.open = _function_body(self.engine, "bool JJ_ScalpOpen(")

    def test_default_is_signal_only_but_the_strategy_tester_still_trades(self) -> None:
        self.assertRegex(self.engine, r"input bool   AutoSignalOnly\s+= true;")
        body = _function_body(self.engine, "bool JJ_ScalpSignalOnly")
        self.assertIn("AutoSignalOnly && !JJ_ScalpIsTester()", body)

    def test_bot_returns_before_the_order_is_sent_and_after_every_check(self) -> None:
        gate = self.open.index("if(!manual && JJ_ScalpSignalOnly())\n         return(JJ_ScalpAutoSignal(")
        self.assertLess(gate, self.open.index("OrderSend(request, result)"))
        for check in ("JJ_ScalpLearnedBadPrice(", "JJ_CombinedRiskWithinLimit(", "OrderCalcMargin(", "OrderCheck(request, check)"):
            self.assertLess(self.open.index(check), gate)
        self.assertEqual(self.engine.count("OrderSend("), 1)      # no other way for the bot to open a trade

    def test_signal_function_cannot_trade_and_keeps_the_pace_limits(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpAutoSignal")
        for word in ("OrderSend", "g_scalp_trade", "PositionOpen"):
            self.assertNotIn(word, body)
        for part in ('JJ_TgText("kind", "AUTO")', "g_scalp_entries_this_bar++", "g_scalp_entry_times[size] = now;",
                     "AutoSignalGapSeconds"):
            self.assertIn(part, body)

    def test_panel_and_status_say_signals_only(self) -> None:
        panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()
        self.assertIn('"STOP SIGNALS"', panel)
        self.assertIn('JJ_TgNumber("signal_only"', self.engine)


class WinRateCardTest(unittest.TestCase):
    """v4.00: win rate always on the panel, next to the rate that is needed to break even."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _needed(self, wins: int, losses: int, gross_win: float, gross_loss: float) -> float:
        return float(_run_mql(self, self.stats, ["struct JJStatBucket"], ["double JJ_StatsNeededWin"],
                              f"JJStatBucket b={{{wins + losses},{wins},{losses},0,{gross_win},{gross_loss}}};"
                              'printf("%.2f", JJ_StatsNeededWin(b));'))

    def test_break_even_rate_comes_from_average_win_and_loss(self) -> None:
        self.assertEqual(self._needed(10, 10, 100, 100), 50.0)
        self.assertEqual(self._needed(9, 1, 9, 27), 96.43)      # wins of 1, losses of 27

    def test_break_even_rate_is_unknown_without_both_sides(self) -> None:
        self.assertEqual(self._needed(5, 0, 50, 0), -1.0)
        self.assertEqual(self._needed(0, 5, 0, 50), -1.0)
        self.assertEqual(self._needed(0, 0, 0, 0), -1.0)

    def test_card_uses_real_results_and_is_shown_in_both_views_and_compact(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpPanelWinRate")
        for part in ("g_stats.today", "g_stats.week", "g_stats.month", "JJ_StatsNeededWin("):
            self.assertIn(part, body)
        create = _function_body(self.panel, "void JJ_PanelCreate")
        self.assertLess(create.index('"WIN RATE TODAY"'), create.index("if(compact)\n"))
        self.assertNotIn('JJ_PANEL_DETAIL + "win', self.panel)


class ScalpSignalDetailTest(unittest.TestCase):
    """v3.10: market speed, setup %, measured chance and waiting time. Numbers come from ready.py (18 months of M1)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _run(self, functions: list, main: str) -> str:
        return _run_mql(self, self.advisor, [], functions, main, "JJ_FADE_HOUR_")

    def test_chance_and_wait_follow_the_measured_table(self) -> None:
        out = self._run(["int JJ_FastBucket", "int JJ_FastChance15", "int JJ_FastWaitMinutes"],
                        'for(double s : {0.0, 0.7, 1.2, -1.7, 2.2, -2.9, 5.0}) '
                        'printf("%d/%d ", JJ_FastChance15(s), JJ_FastWaitMinutes(s));')
        self.assertEqual(out.split(), ["11/64", "13/63", "15/62", "20/60", "30/44", "43/26", "43/26"])

    def test_time_until_the_signal_hours(self) -> None:
        out = self._run(["int JJ_SecondsToSession"],
                        'printf("%d %d %d %d %d", JJ_SecondsToSession(3, 10*3600), JJ_SecondsToSession(3, 8*3600), '
                        'JJ_SecondsToSession(3, 18*3600), JJ_SecondsToSession(5, 18*3600), JJ_SecondsToSession(0, 9*3600));')
        # open now | one hour before | Wednesday 18:00 -> Thursday 9:00 | Friday 18:00 -> Monday 9:00 | Sunday -> Monday
        self.assertEqual([int(n) for n in out.split()], [0, 3600, 15 * 3600, 63 * 3600, 24 * 3600])

    def test_market_speed_limits(self) -> None:
        out = self._run(["int JJ_SpeedClass"], 'printf("%d %d %d %d", JJ_SpeedClass(0.5), JJ_SpeedClass(1.0), '
                        'JJ_SpeedClass(1.5), JJ_SpeedClass(0.0));')
        self.assertEqual(out, "-1 0 1 -2")     # slow, normal, fast, not known yet

    def test_speed_and_chance_never_change_the_tested_rule(self) -> None:
        fast = _function_body(self.advisor, "void JJ_FastCompute")
        for word in ("JJ_SpeedClass", "JJ_FastChance15", "JJ_FastWaitMinutes"):
            self.assertNotIn(word, fast)
            self.assertNotIn(word, _function_body(self.engine, "bool JJ_ScalpManualAllowed"))

    def test_the_panel_says_what_the_percent_is_not(self) -> None:
        self.assertIn("Live % is not a win chance", self.panel)
        self.assertIn("not proven", self.panel)
        body = _function_body(self.engine, "void JJ_ScalpPanelSignal") + _function_body(self.engine, "void JJ_LiveTexts")
        for part in ("JJ_SignalChance(", "JJ_SignalWait(", "JJ_SecondsToSession(", "JJ_SpeedClass(", "next check "):
            self.assertIn(part, body)

class LearnAndNextEntryTest(unittest.TestCase):
    """v3.20: repeated losses switch SAFE on, the next entry has a time, every SCALP signal gets a result."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _row(self, lines: str) -> str:
        return _run_mql(self, self.stats, ["struct JJManualGroups"], ["void JJ_ManualGroupAdd"],
                        "JJManualGroups g={};" + lines + 'printf("%d %d", g.lose_row[0], g.lose_row[1]);')

    def test_losing_groups_in_a_row_are_counted_per_side(self) -> None:
        # the SELL groups of 2 Dec 17:25 - 17:34: lost, lost, won, lost, lost, lost
        nets = (-90.5, -90.0, 25.75, -99.5, -52.25, -122.55)
        lines = "".join(f"JJ_ManualGroupAdd(g,-1,{i * 100 + 10},{i * 100 + 60},{n},true);" for i, n in enumerate(nets))
        self.assertEqual(self._row(lines), "0 3")
        self.assertEqual(self._row(lines + "JJ_ManualGroupAdd(g,1,900,910,-5,true);"), "1 3")

    def test_a_burst_counts_once(self) -> None:
        burst = "".join(f"JJ_ManualGroupAdd(g,-1,{10 + i},{60 + i},-18,true);" for i in range(7))
        self.assertEqual(self._row(burst), "0 1")

    def test_second_losing_group_switches_safe_on_once(self) -> None:
        body = _function_body(self.engine, "void JJ_LearnGuard")
        for part in ("LearnFromMyMistakes", "JJ_LearnReason(", "g_safe_scalp = true;",
                     "> g_learn_done", 'JJ_ScalpManualKey("SAFE")', 'JJ_ScalpManualKey("LEARN")'):
            self.assertIn(part, body)
        self.assertNotIn("g_safe_scalp = false", body)
        self.assertNotIn("JJ_ScalpClose", body)        # open trades keep their own stops
        self.assertEqual(_define(self.stats, "JJ_LEARN_LOSING_GROUPS"), 2)
        self.assertIn("JJ_LearnGuard();", _function_body(self.engine, "void JJ_ScalpRefreshStats"))

    def _signal(self, side: int, highs: list, lows: list, closes: list, done: str) -> str:
        arrays = "".join(f"double {n}[]={{{','.join(map(str, v))}}};" for n, v in
                         (("h", highs), ("l", lows), ("c", closes)))
        return _run_mql(self, self.advisor, [], ["int JJ_SignalOutcome"], arrays + "double p=0;"
                        f"int s=JJ_SignalOutcome({side},100,5,0.15,h,l,c,0,{len(highs) - 1},{done},p);"
                        'printf("%d %.2f", s, p);')

    def test_signal_results(self) -> None:
        self.assertEqual(self._signal(1, [106], [99], [105], "false"), "1 4.85")             # target
        self.assertEqual(self._signal(1, [106], [94], [105], "false"), "2 -5.15")            # both: stop first
        self.assertEqual(self._signal(-1, [101], [99], [99], "true"), "1 0.85")              # time over, sell won
        self.assertEqual(self._signal(-1, [101], [99], [99.9], "true"), "2 -0.05")           # the spread decides
        self.assertEqual(self._signal(-1, [101], [99], [99], "false"), "0 0.85")             # still running

    def test_signal_log_uses_the_tested_rule(self) -> None:
        body = _function_body(self.advisor, "bool JJ_SignalLogBuild")
        for part in ("JJ_FADE_STRETCH_ATR", "JJ_FADE_STOP_ATR", "JJ_FADE_HOUR_FROM", "JJ_FADE_HOUR_TO", "JJ_SIGNAL_BARS"):
            self.assertIn(part, body)
        self.assertEqual(_define(self.advisor, "JJ_SIGNAL_BARS") * 60, _define(self.advisor, "JJ_FADE_SECONDS"))

    def test_next_entry_has_a_time_for_every_reason(self) -> None:
        body = _function_body(self.engine, "string JJ_NextEntryText")
        for part in ("g_scalp_daily_loss_lock", "JJ_SafePauseMinutes(", "JJ_SecondsToSession(", "at the earliest",
                     "JJ_SignalWait(", "Enter now, before "):
            self.assertIn(part, body)

    def test_note_line_fits_the_lot_to_the_tested_stop(self) -> None:
        body = _function_body(self.engine, "string JJ_SignalNote")
        self.assertIn("JJ_PlanStop(JJ_SETUP_SCALP)", body)
        self.assertIn("JJ_PlanLot(JJ_SETUP_SCALP, 1.0)", body)

    def test_steps(self) -> None:
        self.assertEqual(_define(self.panel, "JJ_PANEL_STEPS"), 6)
        body = _function_body(self.engine, "void JJ_ScalpPanelSteps")
        self.assertEqual({int(n) for n in re.findall(r"data\.step\[(\d)\] =", body)}, set(range(6)))

class HoldStopTest(unittest.TestCase):
    """v3.20: while trend and candle can hold, the stop keeps 10% of the profit; otherwise the tight stop stays."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.smart = _function_body(self.engine, "void JJ_SmartExit")

    def _keep(self, hold: bool, gain: float, best: float = 0.0, room: float = 1.0, atr: float = 2.0) -> float:
        """Runs the real lines of JJ_SmartExit that decide how much profit the stop keeps."""
        start = self.smart.index("   double keep = 0.0;")
        code = self.smart[start:self.smart.index("   double desired = stop_loss;")]
        inputs = {name: float(re.search(rf"input double {name}\s*= ([\d.]+);", self.engine).group(1)) for name in
                  ("SmartLockAtPrice", "SmartLockPrice", "SmartKeepFromPrice", "SmartKeepPercent", "SmartFollowPrice",
                   "SmartHoldPercent", "SmartHoldFollowPrice")}
        main = "".join(f"double {k}={v};" for k, v in inputs.items())
        main += (f"double JJ_SMART_LOCK_ATR={_define(self.engine, 'JJ_SMART_LOCK_ATR')};bool hold={str(hold).lower()};"
                 f"double gain={gain},best={best},room={room},atr={atr};" + code + 'printf("%.4f", keep);')
        return float(_run_mql(self, "", [], [], main))

    def test_ten_percent_while_it_can_hold(self) -> None:
        self.assertEqual(self._keep(True, 0.5), 0.0)          # not yet at the first lock
        self.assertEqual(self._keep(True, 1.0), 0.10)
        self.assertAlmostEqual(self._keep(True, 2.5), 0.25)
        self.assertAlmostEqual(self._keep(True, 8.0), 0.80)
        self.assertAlmostEqual(self._keep(True, 8.0, best=7.5), 0.80)     # no candle trail while holding

    def test_current_stop_when_it_cannot_hold(self) -> None:
        for gain, kept in ((0.39, 0.0), (0.5, 0.30), (2.0, 1.20), (3.0, 2.0), (8.0, 7.0)):
            self.assertAlmostEqual(self._keep(False, gain), kept)
        self.assertAlmostEqual(self._keep(False, 1.2, best=2.5, room=1.0), 1.5)

    def test_when_the_trend_turns_the_tight_stop_takes_over(self) -> None:
        for gain in (0.3, 0.5, 1.0, 1.7, 3.0, 8.0, 20.0):
            self.assertGreaterEqual(self._keep(False, gain), self._keep(True, gain) if gain >= 1.0 else 0.0)
        self.assertIn("only ever tighter", self.smart)
        self.assertIn("side * (lock - stop_loss) >= JJ_SCALP_SECURE_STEP_PRICE - 1e-9", self.smart)

    def test_holding_never_closes_at_market(self) -> None:
        self.assertIn("if(!hold && side * (price - lock) <= 0.0", self.smart)

    def _verdicts(self, steps: list, always: str = "false") -> str:
        """Real JJ_SmartHold for a list of (milliseconds, verdict); -1 = data missing right now."""
        prefix = (f"bool SmartHoldAlways={always};" "typedef unsigned int uint;double SmartHoldPercent=10;uint g_hold_ms[2]={0,0};int g_hold_last[2]={1,1};"
                  "uint g_now=0;int g_v=0;uint GetTickCount(){return g_now;}int JJ_HoldVerdict(int){return g_v;}")
        main = "".join(f'g_now={ms};g_v={v};printf("%d", JJ_SmartHold(1));' for ms, v in steps)
        return _run_mql(self, self.engine, [], ["bool JJ_SmartHold"], main, "JJ_HOLD_GRACE_", prefix)

    def test_fixed_ten_percent_never_goes_tight(self) -> None:
        self.assertEqual(self._verdicts([(1000, 0), (2000, -1), (90000, -1), (91000, 1)], "true"), "1111")
        self.assertIn("input bool   SmartHoldAlways               = true;", self.engine)

    def test_short_data_gap_keeps_the_last_answer(self) -> None:
        self.assertEqual(self._verdicts([(1000, 1), (2000, -1), (30000, -1), (32000, -1), (33000, 1)]), "11101")
        self.assertEqual(self._verdicts([(1000, 0), (2000, -1), (3000, 1)]), "001")

    def test_first_seconds_after_attaching_do_not_tighten_a_held_trade(self) -> None:
        self.assertEqual(self._verdicts([(1000, -1), (20000, -1), (32000, -1)]), "110")
        self.assertEqual(self._verdicts([(1000, -1), (3000, 0)]), "10")       # a real "cannot hold" counts at once

    def test_can_hold_needs_trend_and_candle_and_fresh_data(self) -> None:
        self.assertIn("SmartHoldPercent <= 0.0", _function_body(self.engine, "bool JJ_SmartHold"))
        body = _function_body(self.engine, "int JJ_HoldVerdict")
        for part in ("g_mtf.ready", "JJ_SmartWait(side)", "g_scalp_flow.ema_m1", "g_scalp_last_close",
                     "JJ_HOLD_MAX_AGAINST_ATR", "JJ_HOLD_DATA_SECONDS"):
            self.assertIn(part, body)
        self.assertEqual(_define(self.engine, "JJ_HOLD_MAX_AGAINST_ATR"), 0.5)
        self.assertIn("input double SmartHoldPercent              = 10.0;", self.engine)

class LiveAnalysisTest(unittest.TestCase):
    """v3.30: the SCALP analysis moves with every price; BUY / SELL NOW still needs the closed candle (livetest.py)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _live(self, main: str) -> str:
        return _run_mql(self, self.advisor, [], ["double JJ_LiveStretch", "double JJ_FadeTrigger"], main, "JJ_NONE_",
                        "#define JJ_FADE_STRETCH_ATR 3.0\n#define JJ_FADE_EMA_K (2.0 / 22.0)")

    def test_live_value_equals_the_closed_value_at_the_close(self) -> None:
        ema, atr, price = 3620.0, 1.25, 3623.7
        closed_ema = ema + 2 / 22 * (price - ema)
        out = float(self._live(f'printf("%.6f", JJ_LiveStretch({price},{ema},{atr}));'))
        self.assertAlmostEqual(out, (price - closed_ema) / atr, places=5)

    def test_missing_data_is_zero(self) -> None:
        self.assertEqual(self._live('printf("%.1f %.1f", JJ_LiveStretch(3620,0,1), JJ_LiveStretch(3620,3600,0));'), "0.0 0.0")

    def test_trigger_price_really_is_three_atr(self) -> None:
        out = self._live('double up=JJ_FadeTrigger(3620,1.25,-1), down=JJ_FadeTrigger(3620,1.25,1);'
                         'printf("%.4f %.4f %d", JJ_LiveStretch(up,3620,1.25), JJ_LiveStretch(down,3620,1.25), up > down);')
        self.assertEqual(out, "3.0000 -3.0000 1")
        self.assertNotIn("JJ_FADE_STRETCH_ATR * atr", _function_body(self.advisor, "void JJ_FastCompute"))   # the old, too near price
        self.assertNotIn("JJ_FADE_STRETCH_ATR * g_scalp_atr", self.engine)

    def test_live_value_never_makes_a_signal_or_an_order(self) -> None:
        self.assertNotIn("JJ_LiveStretch", _function_body(self.advisor, "void JJ_FastCompute"))
        for name in ("bool JJ_ScalpManualAllowed", "void JJ_ScalpAdvise(", "void JJ_ScalpGetReady", "bool JJ_ScalpOpen("):
            self.assertNotIn("JJ_LiveStretch", _function_body(self.engine, name))

    def test_live_line_is_light_and_runs_on_every_price(self) -> None:
        body = _function_body(self.panel, "void JJ_PanelLive")
        self.assertLessEqual(body.count("JJ_PanelSet("), 5)
        self.assertNotIn("JJ_PanelCreate", body)
        tick = _function_body(self.engine, "void JJ_ScalpOnTick")
        self.assertLess(tick.index("JJ_ScalpManagePositions(tick)"), tick.index("JJ_ScalpLive();"))   # stops come first
        self.assertEqual(_define(self.engine, "JJ_LIVE_THROTTLE_MS"), 200)

    def test_touch_before_the_close_is_called_confirming(self) -> None:
        body = _function_body(self.engine, "void JJ_LiveTexts")
        for part in ("confirming ", "decides in ", "JJ_LiveStretch("):
            self.assertIn(part, body)

class LearnAllMistakesTest(unittest.TestCase):
    """v3.50: repeated losses, a losing burst or one big loss switch SAFE on; SAFE limits the size to 1%."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()

    def _reason(self, lose_row: int, orders: int, net: float, equity: float = 3000.0) -> str:
        return _run_mql(self, self.stats, [], ["int JJ_LearnReason"],
                        f'printf("%d", JJ_LearnReason({lose_row},{orders},{net},{equity}));', "JJ_LEARN_")

    def test_the_real_mistakes_of_2_december(self) -> None:
        self.assertEqual(self._reason(2, 2, -90.0), "1")       # 17:26 second losing SELL idea
        self.assertEqual(self._reason(1, 7, -118.5), "2")      # 16:52 seven BUYs
        self.assertEqual(self._reason(1, 2, -90.5), "3")       # 17:25 one idea, 3% of the account

    def test_normal_results_do_not_trigger(self) -> None:
        for lose_row, orders, net in ((1, 1, -18.4), (1, 3, -40.0), (0, 7, 99.6), (0, 1, 3.0), (2, 1, 5.0)):
            self.assertEqual(self._reason(lose_row, orders, net), "0")

    def test_guard_uses_it_and_only_ever_switches_on(self) -> None:
        body = _function_body(self.engine, "void JJ_LearnGuard")
        self.assertIn("JJ_LearnReason(", body)
        self.assertIn("LearnFromMyMistakes", body)
        self.assertNotIn("g_safe_scalp = false", body)

    def test_safe_limits_the_size_and_names_the_largest_lot(self) -> None:
        self.assertEqual(_define(self.engine, "JJ_SAFE_RISK_PERCENT"), 1.0)
        size = _function_body(self.engine, "double JJ_SafeMaxLot")
        for part in ("JJ_ScalpOpenStopLoss()", "JJ_SAFE_RISK_PERCENT", "lot_step", "JJ_ButtonStop()"):
            self.assertIn(part, size)
        reason = _function_body(self.engine, "string JJ_SafeReason")
        self.assertIn("JJ_ScalpPlannedLot() > most", reason)
        self.assertIn('"SAFE: lot too big, max "', reason)

class PhoneBurstTest(unittest.TestCase):
    """v3.60: 67 phone trades waited up to 27 s for their stop, SAFE came on one price too late, a lock used an old price."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.adopt = _function_body(self.engine, "bool JJ_PhoneAdopt")

    def test_every_phone_trade_gets_its_stop_in_the_same_pass(self) -> None:
        self.assertNotIn("g_phone_try_msc", self.engine)          # one throttle for all trades made them queue
        self.assertIn("JJ_PhoneSentRecently(id)", self.adopt)
        self.assertLess(self.adopt.index("SetAsyncMode(true)"), self.adopt.index("PositionModify(ticket, sl, tp)"))
        self.assertLess(self.adopt.index("PositionModify(ticket, sl, tp)"), self.adopt.index("SetAsyncMode(false)"))

    def test_protection_is_reported_only_when_the_broker_has_the_stop(self) -> None:
        send = self.adopt.index("PositionModify(ticket, sl, tp)")
        self.assertIn("return(true);", self.adopt[send:self.adopt.index("JJ_LogEvent(")])     # a sent stop is not a set stop

    def test_protection_uses_the_newest_price(self) -> None:
        self.assertLess(self.adopt.index("SymbolInfoTick(_Symbol, fresh)"), self.adopt.index("PositionModify(ticket, sl, tp)"))

    def test_a_rejected_target_never_blocks_the_stop(self) -> None:
        retry = self.adopt.index("if(JJ_PhoneTried(id))\n      tp = take_profit;")
        self.assertLess(retry, self.adopt.index("if(sl != stop_loss || tp != take_profit)"))
        self.assertIn("g_phone_sent_id[i] == id", _function_body(self.engine, "bool JJ_PhoneTried"))

    def test_retry_waits_per_trade_not_for_all(self) -> None:
        body = _function_body(self.engine, "bool JJ_PhoneSentRecently")
        self.assertIn("g_phone_sent_id[i] == id", body)
        self.assertEqual(_define(self.engine, "JJ_PHONE_RETRY_MS"), 1500)

    def test_new_phone_trade_is_seen_at_once_without_waiting_for_a_price(self) -> None:
        for name in ("void JJ_ScalpOnTradeTransaction", "void JJ_ScalpOnTimer"):
            self.assertIn("JJ_PhoneSweep();", _function_body(self.engine, name))
        sweep = _function_body(self.engine, "void JJ_PhoneSweep")
        self.assertIn("POSITION_SL) > 0.0", sweep)                # only unprotected trades
        self.assertNotIn("JJ_ScalpClose", sweep)

    def test_safe_from_the_guard_locks_the_day_in_the_same_moment(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshStats")
        self.assertLess(body.index("JJ_LearnGuard();"), body.index("if(!JJ_ScalpLossLimitOff())\n      g_scalp_daily_loss_lock = limit_reached;"))
        self.assertIn("bool limit_reached = true;", body)         # unknown result counts as reached

    def test_fast_lock_uses_a_fresh_price_and_does_not_wait(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpSecure(")
        self.assertLess(body.index("SymbolInfoTick(_Symbol, tick)"), body.index("PositionModify(ticket, desired, take_profit)"))
        self.assertLess(body.index("SetAsyncMode(true)"), body.index("PositionModify(ticket, desired, take_profit)"))
        self.assertLess(body.index("PositionModify(ticket, desired, take_profit)"), body.index("SetAsyncMode(false)"))

class FastMarketTest(unittest.TestCase):
    """v3.70: the bot knows a falling or rising market and gives no SCALP signal against it (hightest.py)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def _state(self, high: float, low: float, price: float, atr: float, trend: int) -> str:
        return _run_mql(self, self.advisor, [], ["int JJ_MarketState"],
                        f'printf("%d", JJ_MarketState({high},{low},{price},{atr},{trend}));', "JJ_MARKET_",
                        "#define JJ_FAST_MARKET_ATR 1.5")

    def test_the_fall_of_2_december_evening(self) -> None:
        # high 3663, price 3643, H1 ATR about 10; the hour began near the same price, only the high shows the fall
        self.assertEqual(self._state(3663.0, 3642.0, 3643.0, 10.0, 1), "-2")

    def test_other_states(self) -> None:
        self.assertEqual(self._state(3664.0, 3642.0, 3663.0, 10.0, 0), "2")     # rising fast
        self.assertEqual(self._state(3690.0, 3640.0, 3665.0, 10.0, 0), "3")     # wild: far from both ends
        self.assertEqual(self._state(3645.0, 3640.0, 3642.0, 10.0, -3), "-1")   # calm down trend
        self.assertEqual(self._state(3645.0, 3640.0, 3642.0, 10.0, 3), "1")
        self.assertEqual(self._state(3645.0, 3640.0, 3642.0, 10.0, 1), "0")     # range
        self.assertEqual(self._state(0.0, 0.0, 3642.0, 10.0, 3), "-9")          # no data
        self.assertEqual(self._state(3645.0, 3640.0, 3642.0, 0.0, 3), "-9")

    def _against(self, side: int, state: int) -> str:
        return _run_mql(self, self.advisor, [], ["bool JJ_AgainstMarket"],
                        f'printf("%d", JJ_AgainstMarket({side},{state}));', "JJ_MARKET_")

    def test_only_the_side_against_the_move_is_skipped(self) -> None:
        self.assertEqual([self._against(1, s) for s in (-2, 2, 3, -1, 0, 1, -9)], ["1", "0", "1", "0", "0", "0", "0"])
        self.assertEqual([self._against(-1, s) for s in (-2, 2, 3, -1, 0, 1, -9)], ["0", "1", "1", "0", "0", "0", "0"])

    def test_signal_ready_and_hint_all_follow_it(self) -> None:
        self.assertIn("input bool   ScalpSkipFastMarket           = true;", self.engine)
        self.assertEqual(_define(self.advisor, "JJ_FAST_MARKET_ATR"), 1.5)
        self.assertEqual(_define(self.engine, "JJ_FAST_MARKET_BARS"), 60)
        advise = _function_body(self.engine, "void JJ_ScalpAdvise(")
        self.assertLess(advise.index("JJ_MarketBlocks("), advise.index("JJ_FastCompute("))
        self.assertIn("JJ_MarketBlocks(", _function_body(self.engine, "void JJ_ScalpGetReady"))
        self.assertIn("JJ_MarketBlocks(", _function_body(self.engine, "void JJ_LiveTexts"))

    def test_plan_line_and_next_entry_never_offer_a_blocked_side(self) -> None:
        for name in ("string JJ_SignalNote", "string JJ_NextEntryText"):
            self.assertIn("JJ_MarketBlocks(", _function_body(self.engine, name))

    def test_missing_data_means_no_signal(self) -> None:
        body = _function_body(self.engine, "string JJ_MarketBlocks")
        self.assertIn('if(state == JJ_MARKET_NONE)\n      return("market data still loading");', body)
        self.assertLess(body.index("if(!ScalpSkipFastMarket)"), body.index("JJ_MARKET_NONE"))

    def test_buttons_still_work_but_warn(self) -> None:
        self.assertNotIn("JJ_MarketBlocks(", _function_body(self.engine, "bool JJ_ScalpManualAllowed"))
        self.assertIn("ready, but market is ", _function_body(self.engine, "void JJ_ScalpPanelRisk"))

    def test_journal_marks_signals_that_were_not_given(self) -> None:
        self.assertIn("JJ_AgainstMarket(", _function_body(self.advisor, "bool JJ_SignalLogBuild"))
        self.assertIn('"not given"', _function_body(self.engine, "void JJ_ScalpPanelJournal"))

    def test_panel_shows_the_market(self) -> None:
        self.assertIn('"MARKET NOW"', self.panel)
        self.assertIn("JJ_MarketText(", _function_body(self.engine, "void JJ_ScalpPanelAccount"))

class MarketFlowViewTest(unittest.TestCase):
    """v3.80: market flow view with a line chart. Numbers come from flowtrain.py (learned on older, judged on newer months)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()
        self.flow = (ROOT / "mt5/Include/ScalpFlow.mqh").read_text()

    def _run(self, functions: list, main: str) -> str:
        return _run_mql(self, self.flow, [], functions, main, "JJ_FLOWV_",
                        "#include <cmath>\n#define MathLog std::log\n#define MathExp std::exp\n#define MathAbs std::fabs\n"
                        "#define MathRound std::round")

    def test_expected_range_is_the_trained_formula(self) -> None:
        out = self._run(["double JJ_ExpectedRange"],
                        'printf("%.3f %.3f %.1f", JJ_ExpectedRange(1.2,1.3,1.4,0), JJ_ExpectedRange(1.2,1.3,1.4,16), JJ_ExpectedRange(0,1,1,5));')
        plain = math.exp(1.445 + 0.438 * math.log(1.2) + 0.280 * math.log(1.3) + 0.258 * math.log(1.4))
        self.assertEqual(out.split(), [f"{plain:.3f}", f"{plain * math.exp(0.133):.3f}", "0.0"])

    def test_score_is_the_tested_one_and_stays_inside_100(self) -> None:
        out = self._run(["int JJ_FlowScore"], 'printf("%d %d %d", JJ_FlowScore(3,5.0,1.0), JJ_FlowScore(-3,-5.0,-1.0), JJ_FlowScore(1,0.5,0.0));')
        self.assertEqual(out, "100 -100 30")

    def test_efficiency_tells_trend_from_chop(self) -> None:
        out = self._run(["double JJ_FlowEfficiency"], 'double up[]={1,2,3,4};double zig[]={1,2,1,2,1};double flat[]={1,1,1};'
                        'printf("%.2f %.2f %.2f", JJ_FlowEfficiency(up,4,30), JJ_FlowEfficiency(zig,5,30), JJ_FlowEfficiency(flat,3,30));')
        self.assertEqual(out, "1.00 0.00 0.00")

    def test_panel_says_that_flow_is_not_a_forecast(self) -> None:
        self.assertIn("closed up", self.panel)
        self.assertIn("{52, 48, 50, 49, 47, 49}", self.flow)        # judged months: falling, rising, wild, down, up, range

    def test_flow_never_decides_a_trade(self) -> None:
        for name in ("bool JJ_ScalpManualAllowed", "bool JJ_ScalpEntryAllowed", "void JJ_SmartExit", "bool JJ_ScalpOpen("):
            body = _function_body(self.engine, name)
            for word in ("JJ_FlowScore", "JJ_ExpectedRange", "JJ_FlowEfficiency", "JJ_FlowBuild"):
                self.assertNotIn(word, body)

    def test_chart_is_drawn_at_most_once_a_second_and_freed(self) -> None:
        self.assertEqual(_define(self.engine, "JJ_FLOW_DRAW_MS"), 1000)
        self.assertIn("g_flow_canvas.Destroy();", _function_body(self.panel, "void JJ_PanelClear"))
        self.assertEqual(self.panel.count("ObjectsDeleteAll(0, JJ_PANEL_PREFIX)"), 1)      # only JJ_PanelClear removes the panel

    def test_view_button_switches_and_remembers(self) -> None:
        self.assertIn("JJ_PANEL_ACTION_VIEW", self.engine)
        self.assertIn('JJ_ScalpManualKey("VIEW")', self.engine)

    def test_flow_view_fits_the_owners_laptop_chart(self) -> None:
        for y in (20, 30):
            room = 1185 // 2 - y - 4 - int(_define(self.panel, "JJ_PANEL_H_BASE"))
            out = _run_mql(self, self.panel, ["struct JJPanelFit"], ["void JJ_PanelChoose"],
                           f"JJPanelFit f={{}};JJ_PanelChoose(f,{room},false,1);printf(\"%d %d\", f.flow, f.height);", "JJ_PANEL_")
            flow, height = (int(n) for n in out.split())
            self.assertGreaterEqual(flow, 160)
            self.assertLessEqual(height, room)

class FollowTheTestedSignalTest(unittest.TestCase):
    """v3.90: stops that noise does not hit, only the side with an edge, one button for the exact tested plan."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def test_stops_are_the_tested_ones_everywhere(self) -> None:
        self.assertEqual(_define(self.advisor, "JJ_FADE_STOP_ATR"), 8.0)
        self.assertEqual(_define(self.advisor, "JJ_TREND_STOP_ATR"), 2.0)
        self.assertIn("g_mtf.atr_h1 * JJ_TREND_STOP_ATR", _function_body(self.engine, "double JJ_PlanStop"))
        advice = _function_body(self.advisor, "void JJ_AdviceCompute")
        self.assertIn("side * mtf.atr_h1 * JJ_TREND_STOP_ATR", advice)
        self.assertIn("mtf.atr_h1 * JJ_TREND_STOP_ATR * JJ_TREND_RR", advice)

    def test_sell_signals_are_off_and_marked_in_the_journal(self) -> None:
        self.assertIn("input bool   ScalpSellSignals              = false;", self.engine)
        body = _function_body(self.engine, "string JJ_MarketBlocks")
        self.assertLess(body.index("side < 0 && !ScalpSellSignals"), body.index("if(!ScalpSkipFastMarket)"))
        self.assertIn("(log.row[0].side < 0 && !sells)", _function_body(self.advisor, "bool JJ_SignalLogBuild"))

    def test_plan_text_names_only_the_side_in_use(self) -> None:
        advise = _function_body(self.engine, "void JJ_ScalpAdvise(")
        self.assertIn('if(!ScalpSellSignals && g_fast.action == 0 && g_fast.plan != "")', advise)
        self.assertGreater(advise.index('g_fast.plan = "BUY if the candle closes under "'), advise.index("JJ_FastCompute("))

    def test_buy_waiting_table_is_the_measured_one(self) -> None:
        out = _run_mql(self, self.advisor, [], ["int JJ_BuyBucket", "int JJ_BuyChance15", "int JJ_BuyWaitMinutes"],
                       'for(double s : {1.0, -0.2, -0.7, -1.2, -1.7, -2.2, -2.9, -5.0}) '
                       'printf("%d/%d ", JJ_BuyChance15(s), JJ_BuyWaitMinutes(s));', "JJ_NONE_")
        self.assertEqual(out.split(), ["2/217", "5/190", "7/188", "10/178", "14/179", "22/143", "35/103", "35/103"])

    def test_follow_uses_the_plan_the_one_percent_lot_and_the_normal_gate(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpFollow")
        self.assertIn("JJ_PlanLot(setup, 1.0)", body)
        self.assertIn("JJ_ScalpManualTrade(", body)                 # the same protected path as BUY / SELL
        self.assertNotIn("JJ_ScalpOpen(", body)
        self.assertNotIn("GlobalVariableSet", body)                 # the owner's lot and exit mode are not changed
        trade = body.index("JJ_ScalpManualTrade(")
        for line in ("g_manual_lot = own_lot;", "g_manual_exit = own_exit;"):
            self.assertGreater(body.index(line), trade)
        self.assertLess(body.index("no signal now"), trade)

    def test_plan_lot_rounds_down(self) -> None:
        body = _function_body(self.engine, "double JJ_PlanLot")
        self.assertIn("MathFloor(", body)
        self.assertIn("ACCOUNT_EQUITY", body)

    def test_wide_stops_have_a_hard_ceiling_also_with_safe_off(self) -> None:
        self.assertEqual(_define(self.engine, "JJ_PLAN_MAX_RISK_PERCENT"), 2.0)
        gate = _function_body(self.engine, "bool JJ_ScalpManualAllowed")
        self.assertIn("JJ_PLAN_MAX_RISK_PERCENT", gate)
        self.assertIn('"lot too big for this plan, max "', gate)

    def test_button_exists_and_is_wired(self) -> None:
        self.assertIn("JJ_PANEL_ACTION_FOLLOW", self.panel)
        self.assertIn("JJ_ScalpFollow();", self.engine)

    def test_phone_message_gets_the_lot(self) -> None:
        self.assertIn('JJ_TgNumber("lot"', _function_body(self.engine, "void JJ_ScalpAnnounce"))


if __name__ == "__main__":
    unittest.main()


class StrategyLibrarySafetyTest(unittest.TestCase):
    """v0.40: ICT/SMC library, news filter, statistics, partial take."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.smc = (ROOT / "mt5/Include/SmcAnalysis.mqh").read_text()
        self.news = (ROOT / "mt5/Include/NewsFilter.mqh").read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.library = (ROOT / "documentation/STRATEGY_LIBRARY.md").read_text()

    def test_smc_reads_closed_bars_only(self) -> None:
        body = _function_body(self.smc, "bool JJ_SmcCompute")
        for forbidden in ("PERIOD_M1, 0)", "PERIOD_M5, 0)", "PERIOD_M15, 0)"):
            with self.subTest(read=forbidden):
                self.assertNotIn(forbidden, body)

    def test_swing_definition_matches_python_research(self) -> None:
        self.assertIn("#define JJ_SMC_SWING_STRENGTH   2", self.smc)
        body = _function_body(self.smc, "bool JJ_SmcIsSwing")
        self.assertIn("pivot <= left || pivot <= right", body)

    def test_sweep_needs_wick_beyond_and_close_back_inside(self) -> None:
        body = _function_body(self.smc, "bool JJ_SmcCompute")
        self.assertIn("lo < swing_low && cl > swing_low", body)
        self.assertIn("hi > swing_high && cl < swing_high", body)
        self.assertIn("k + JJ_SMC_SWING_STRENGTH + 1", body)

    def test_confluence_weights_total_100_per_side(self) -> None:
        body = _function_body(self.smc, "bool JJ_SmcCompute")
        buy = sum(int(n) for n in re.findall(r"s\.buy_points \+= (\d+)", body))
        sell = sum(int(n) for n in re.findall(r"s\.sell_points \+= (\d+)", body))
        self.assertEqual(buy, 100)
        self.assertEqual(sell, 100)

    def test_killzones_use_new_york_time_with_dst(self) -> None:
        body = _function_body(self.smc, "int JJ_SmcNewYorkHour")
        self.assertIn("JJ_SmcNthSunday(u.year, 3, 2)", body)
        self.assertIn("JJ_SmcNthSunday(u.year, 11, 1)", body)

    def test_trades_never_go_against_m5_structure(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn("g_scalp_smc.structure >= 0", body)
        self.assertIn("g_scalp_smc.structure <= 0", body)
        self.assertIn("g_scalp_buy_conf >= need_buy", body)
        self.assertIn("g_scalp_sell_conf >= need_sell", body)
        need = _function_body(self.engine, "int JJ_ScalpRequiredConfluence")
        self.assertIn("int need = ScalpMinConfluence;", need)

    def test_news_filter_uses_calendar_and_closes_before_release(self) -> None:
        self.assertIn("CalendarValueHistory(", self.news)
        self.assertIn("CALENDAR_IMPORTANCE_HIGH", self.news)
        self.assertIn("TimeTradeServer()", self.news)
        self.assertIn("MQL_TESTER", self.news)
        gate = _function_body(self.engine, "bool JJ_ScalpEntryAllowed")
        self.assertIn("JJ_NewsBlocked(ScalpNewsBlockBeforeMin, ScalpNewsBlockAfterMin", gate)
        manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn('JJ_ScalpClose(ticket, "high-impact news imminent")', manage)
        self.assertLess(manage.index("if(stop_loss <= 0.0)"), manage.index("if(news_flat)"))

    def test_stats_count_whole_positions_from_broker_history(self) -> None:
        body = _function_body(self.stats, "void JJ_StatsRefresh")
        self.assertIn("DEAL_POSITION_ID", body)
        self.assertIn("HistoryDealGetInteger(deal, DEAL_MAGIC) != magic", body)
        self.assertIn("pos_last_deal[k] = 0;", body)   # open positions excluded
        self.assertIn("pos_last_deal[k] != deal", body)

    def test_losing_setup_pauses_itself(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshStats")
        self.assertIn("g_stats.setup[i].trades >= ScalpAdaptiveMinTrades", body)
        self.assertIn("< ScalpAdaptiveMinProfitFactor", body)
        allowed = _function_body(self.engine, "bool JJ_ScalpSetupAllowed")
        self.assertIn("g_scalp_setup_paused[setup]", allowed)

    def test_partial_close_keeps_a_valid_remainder_once(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn("volume > initial - g_scalp_spec.lot_step * 0.5", body)
        self.assertIn("part >= g_scalp_spec.minimum_lot", body)
        self.assertIn("volume - part >= g_scalp_spec.minimum_lot", body)
        self.assertIn('" v=" + DoubleToString(risk.lots, 2)', self.engine)

    def test_structural_stop_is_clamped(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("MathMax(atr_stop, MathMin(atr_stop * 1.3, structural))", body)

    def test_library_documents_every_rule_and_the_limits(self) -> None:
        for marker in ("S1", "S2", "S3", "S4", "S5", "S6", "Confluence",
                       "Breakeven win rate", "cannot guarantee"):
            with self.subTest(marker=marker):
                self.assertIn(marker, self.library)


class TickRoundingTest(unittest.TestCase):
    def test_target_never_rounds_below_the_risk(self) -> None:
        body = _function_body(ENGINE.read_text(), "bool JJ_ScalpOpen")
        self.assertIn("MathCeil(stop_distance / tick_size - 1e-9)", body)
        self.assertIn("MathCeil(risk_ticks * (trend ? JJ_PlanRR(setup) : JJ_TargetRR(manual)) - 1e-9)", body)
        # simulate the rounding for many stop sizes and ratios
        import math
        tick = 0.01
        for raw in [i * 0.0037 + 0.5 for i in range(500)]:
            for rr in (1.0, 1.25, 1.5, 2.0):
                risk_ticks = math.ceil(raw / tick - 1e-9)
                reward_ticks = math.ceil(risk_ticks * rr - 1e-9)
                self.assertGreaterEqual(reward_ticks / risk_ticks + 1e-9, rr)


class PanelLayoutTest(unittest.TestCase):
    def setUp(self) -> None:
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def test_layout_scales_with_screen_dpi(self) -> None:
        body = _function_body(self.panel, "double JJ_PanelAutoScale")
        self.assertIn("TERMINAL_SCREEN_DPI", body)
        self.assertIn("dpi / 96.0", body)
        base = _function_body(self.panel, "void JJ_PanelBase")
        self.assertIn("JJ_PanelPx(g_panel_x + x)", base)
        self.assertIn("JJ_PanelPx(g_panel_y + y)", base)

    def test_long_texts_are_shortened_to_their_column(self) -> None:
        body = _function_body(self.panel, "void JJ_PanelUpdate") + _function_body(self.panel, "void JJ_PanelWinRate")
        for budget in ("JJ_FIT_NOTE", "JJ_FIT_GRID", "JJ_FIT_ENTRY", "JJ_FIT_EXTRA", "JJ_FIT_ACT"):
            with self.subTest(budget=budget):
                self.assertIn(budget, body)

    def test_columns_fit_inside_the_panel(self) -> None:
        width = int(re.search(r"#define JJ_PANEL_W\s+(\d+)", self.panel).group(1))
        pad = int(re.search(r"#define JJ_PANEL_PAD\s+(\d+)", self.panel).group(1))
        for name in ("JJ_PANEL_PERF_X", "JJ_PANEL_HIST_X", "JJ_PANEL_POS_X"):
            values = [int(v) for v in re.search(name + r"\[\d+\] = \{([^}]*)\}", self.panel)
                      .group(1).split(",")]
            with self.subTest(columns=name):
                self.assertEqual(values, sorted(values))
                self.assertLessEqual(max(values), width - pad)
                gaps = [b - a for a, b in zip(values, values[1:])]
                self.assertGreaterEqual(min(gaps), 35)


class FixedLotTest(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_auto_mode_uses_fixed_lots_on_cent_and_standard_lot_elsewhere(self) -> None:
        self.assertIn("ScalpLotMode        = JJ_LOT_AUTO", self.engine)
        self.assertIn("input double ScalpFixedLots                = 0.10;", self.engine)
        uses = _function_body(self.engine, "bool JJ_ScalpUsesFixedLots")
        self.assertIn("return(JJ_ScalpIsCentAccount() || ScalpStandardLots > 0.0);", uses)
        cent = _function_body(self.engine, "bool JJ_ScalpIsCentAccount")
        self.assertIn('currency == "USC"', cent)

    def test_fixed_lot_is_refused_when_it_risks_too_much(self) -> None:
        body = _function_body(self.engine, "JJRiskDecision JJ_ScalpFixedLotDecision")
        self.assertIn("JJ_NormalizeLot(wanted_lots + g_scalp_spec.lot_step * 1e-6, g_scalp_spec)", body)
        self.assertIn("percent > cap", body)
        self.assertIn("MathMin(ScalpFixedLotMaxRiskPercent, JJ_SCALP_HARD_MAX_FIXED_RISK)", body)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_FIXED_RISK"), 1.0)
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertLess(open_body.index("JJ_ScalpFixedLotDecision("), open_body.index("OrderSend("))
        self.assertLess(open_body.index("JJ_CombinedRiskWithinLimit("), open_body.index("OrderSend("))

    def test_real_accounts_stay_refused(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpAccountAllowed")
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", body)
        self.assertNotIn("ACCOUNT_TRADE_MODE_REAL", self.engine)


class QuickScalpTest(unittest.TestCase):
    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_min_lot_fallback_respects_hard_risk_ceiling(self) -> None:
        body = _function_body(self.engine, "JJRiskDecision JJ_ScalpMinLotDecision")
        self.assertIn("percent > JJ_SCALP_HARD_MAX_RISK_PERCENT", body)
        self.assertIn("g_scalp_spec.minimum_lot", body)
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertLess(open_body.index("JJ_ScalpMinLotDecision("), open_body.index("OrderSend("))

    def test_quick_profit_banks_small_wins(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn("age >= ScalpQuickProfitSeconds", body)
        self.assertIn("profit_r >= ScalpQuickProfitR", body)
        self.assertLess(body.index("if(stop_loss <= 0.0)"), body.index("ScalpQuickProfitSeconds"))
        self.assertIn("input bool   ScalpRideStrongFlow           = false;", self.engine)


class FastEntryKeyLevelLearningTest(unittest.TestCase):
    """v0.50: fast entries, key levels / FVG zones, learning from mistakes."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.levels = (ROOT / "mt5/Include/KeyLevels.mqh").read_text()
        self.smc = (ROOT / "mt5/Include/SmcAnalysis.mqh").read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def test_instant_entry_still_refuses_to_chase(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpTryEntry")
        self.assertIn("ScalpInstantArmedEntry && g_scalp_buy_fresh", body)
        self.assertIn("ScalpInstantArmedEntry && g_scalp_sell_fresh", body)
        self.assertIn("g_scalp_buy_fresh = false;", body)
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("price ran away - not chasing", open_body)
        self.assertLess(open_body.index("price ran away"), open_body.index("OrderSend("))

    def test_zone_tap_needs_a_pullback_and_a_bounce(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpTapStep")
        self.assertIn("prev > z.top && price <= z.top", body)
        self.assertIn("prev < z.bottom && price >= z.bottom", body)
        self.assertIn("price >= tap.extreme + bounce", body)
        self.assertIn("price <= tap.extreme - bounce", body)
        self.assertIn("JJ_ScalpMarkZoneUsed(tap.key)", body)   # broken zone never retried
        self.assertIn("ScalpTapMaxSeconds", body)

    def test_zone_tap_follows_flow_and_structure(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn("flow_buy && !against_buy &&\n                       JJ_ScalpSetupAllowed(JJ_SETUP_ZONE_TAP)", body)
        self.assertIn("g_scalp_smc.structure >= 0 &&\n", body)
        self.assertIn("g_scalp_zt_buy_conf >= need_zt_buy", body)
        self.assertIn("g_scalp_zt_sell_conf >= need_zt_sell", body)

    def test_fvg_zones_use_closed_bars_and_drop_filled_gaps(self) -> None:
        body = _function_body(self.levels, "bool JJ_KlScanFvg")
        self.assertIn("for(int i = 1; i <= bars; i++)", body)
        self.assertIn("for(int j = 1; j < i; j++)", body)
        self.assertIn("top - high_a >=", body)
        self.assertIn("low_a - bottom >=", body)

    def test_drawings_are_cleaned_up(self) -> None:
        self.assertIn('#define JJ_KL_PREFIX          "JJK_"', self.levels)
        self.assertIn("ObjectsDeleteAll(0, JJ_KL_PREFIX)", self.levels)
        deinit = _function_body(self.engine, "void JJ_ScalpDeinit")
        self.assertIn("JJ_KlClear()", deinit)

    def test_level_weight_matches_the_score(self) -> None:
        body = _function_body(self.smc, "bool JJ_SmcCompute")
        self.assertIn(f"if(level_buy)          {{ s.buy_points += {int(_define(self.smc, 'JJ_SMC_LEVEL_POINTS'))};", body)

    def test_learning_blocks_repeat_losses_before_sending(self) -> None:
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertLess(open_body.index("JJ_ScalpLearnedBadPrice("), open_body.index("OrderSend("))
        refresh = _function_body(self.stats, "void JJ_StatsRefresh")
        self.assertIn("HistoryDealGetDouble(deal, DEAL_PRICE)", refresh)
        self.assertIn("now - closed < fail_window_seconds", refresh)
        learn = _function_body(self.engine, "void JJ_ScalpLearnUpdate")
        self.assertIn("b.trades >= ScalpLearnMinTrades", learn)
        self.assertIn("JJ_LEARN_BLOCK", learn)
        self.assertIn("g_stats.loss_streak >= 2", learn)

    def test_spread_floor_never_passes_the_stop_clamp(self) -> None:
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("spread_floor <= atr_stop * 1.3", open_body)
        self.assertLess(open_body.index("spread_floor"), open_body.index("JJ_CalculateLotSize("))

    def test_setup_tables_match(self) -> None:
        codes = re.search(r"JJ_SETUP_CODE\[JJ_SETUP_COUNT\] = \{([^}]*)\}", self.stats).group(1)
        self.assertEqual(len(codes.split(",")), int(_define(self.stats, "JJ_SETUP_COUNT")))

    def test_buttons_are_at_the_top_and_the_panel_fits_the_chart(self) -> None:
        d = lambda name: int(_define(self.panel, name))
        self.assertLess(d("JJ_PANEL_TRADE_Y") + d("JJ_PANEL_TRADE_H"), d("JJ_PANEL_BTN_Y"))
        self.assertLess(d("JJ_PANEL_BTN_Y") + d("JJ_PANEL_BTN_H"), d("JJ_PANEL_OPEN_Y"))


class ExpectancyAndChartTest(unittest.TestCase):
    """v0.60: smaller losses, climbing profit lock, entry quality, pro chart."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.levels = (ROOT / "mt5/Include/KeyLevels.mqh").read_text()
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")

    def test_trade_that_never_worked_is_cut_early(self) -> None:
        self.assertIn("best_r < ScalpEarlyCutMfeR && profit_r <= -ScalpEarlyCutR", self.manage)
        self.assertLess(self.manage.index("if(stop_loss <= 0.0)"), self.manage.index("ScalpEarlyCutR"))
        checks = _function_body(self.engine, "bool JJ_ScalpInputsAreSafe")
        self.assertIn("ScalpEarlyCutR >= 1.0", checks)   # never wider than the stop
        self.assertIn("input double ScalpEarlyCutR                = 0.0;", self.engine)   # off since v1.10

    def test_profit_lock_only_climbs(self) -> None:
        self.assertIn("lock_r = lock_first + steps * ScalpLockStepR", self.manage)
        self.assertIn("desired = is_buy ? MathMax(desired, lock) : MathMin(desired, lock);", self.manage)
        self.assertIn("is_buy ? desired >= stop_loss + min_step", self.manage)

    def test_no_chasing_and_no_entry_into_a_strong_candle_against(self) -> None:
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("stretch > ScalpMaxStretchAtr", open_body)
        self.assertLess(open_body.index("ScalpMaxStretchAtr"), open_body.index("OrderSend("))
        signal = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn("if(flow_buy && !against_buy &&", signal)
        self.assertIn("if(flow_sell && !against_sell &&", signal)

    def test_chart_draws_structure_zones_and_trades(self) -> None:
        for needle in ("CHoCH UP", "BOS DOWN", "SSL swept", "Bull OB", "EQ 50%", "PREMIUM",
                       "DISCOUNT", "_ce", "partly filled", "JJ_KlFlushLabels"):
            with self.subTest(needle=needle):
                self.assertIn(needle, self.levels)
        self.assertIn('#define JJ_KL_TRADE_PREFIX    "JJT_"', self.levels)
        deinit = _function_body(self.engine, "void JJ_ScalpDeinit")
        self.assertIn("JJ_KlClearTrades()", deinit)

    def test_labels_never_stack_on_the_same_spot(self) -> None:
        body = _function_body(self.levels, "void JJ_KlFlushLabels")
        self.assertIn("y - last_y[c] >= gap", body)
        self.assertIn("CHART_HEIGHT_IN_PIXELS", body)
        event = _function_body(self.engine, "void JJ_ScalpOnChartEvent")
        self.assertIn("CHARTEVENT_CHART_CHANGE", event)


class PaceTest(unittest.TestCase):
    """v0.70: 2-3 trades per 5 minutes without loosening the risk limits."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_pace_cap_and_hard_limits_stay(self) -> None:
        self.assertIn("input int    ScalpMaxTradesPer5Min         = 5;", self.engine)
        self.assertEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_TRADES_5MIN"), 10)
        self.assertLessEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_RISK_PERCENT"), 0.25)
        self.assertEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_OPEN"), 3)

    def test_ema_pullback_trades_only_with_trend_and_structure(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn("ema_fast > ema_slow && bid > ema_fast", body)
        self.assertIn("ema_fast < ema_slow && bid < ema_fast", body)
        self.assertIn("g_scalp_pb_buy_ok = levels_ok && flow_buy && !against_buy", body)
        self.assertIn("g_scalp_buy_conf >= need_pb_buy", body)

    def test_each_tap_kind_needs_its_own_permission(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpTapStep")
        self.assertIn('z.tag == "EMA" ? !allow_ema : !allow_levels', body)
        signal = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn('g_scalp_tap_buy.zone.tag == "EMA" ? g_scalp_pb_buy_ok : g_scalp_zt_buy_ok', signal)

    def test_pace_report_explains_waiting(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpPaceCount")
        self.assertIn("JJ_SCALP_PACE_REPORT_SECONDS", body)
        self.assertIn("waited: ", body)


class MicroScalpTest(unittest.TestCase):
    """v0.80: many small, short trades; risk limits unchanged."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def _input(self, name: str) -> float:
        match = re.search(rf"input (?:int|double)\s+{name}\s*=\s*([0-9.]+);", self.engine)
        self.assertIsNotNone(match, name)
        return float(match.group(1))

    def test_trades_are_short(self) -> None:
        # v1.10: time to come back, but never longer than 15 minutes
        self.assertLessEqual(self._input("ScalpMaxHoldSeconds"), 900)
        self.assertLessEqual(self._input("ScalpMaxRideSeconds"), 900)
        self.assertLessEqual(self._input("ScalpQuickProfitSeconds"), 10)

    def test_small_profit_is_banked_and_protected(self) -> None:
        quick = self._input("ScalpQuickProfitR")
        be_at = self._input("ScalpBreakEvenAtR")
        self.assertLess(be_at, quick)                              # secured before banking
        self.assertLess(quick, self._input("ScalpTakeProfitRiskReward"))
        self.assertLess(self._input("ScalpBreakEvenLockR"), be_at)
        self.assertLessEqual(self._input("ScalpEarlyCutMfeR"), be_at)   # input check holds

    def test_pace_is_about_one_per_minute_under_the_hard_cap(self) -> None:
        self.assertEqual(self._input("ScalpMaxTradesPer5Min"), 5)
        self.assertLessEqual(self._input("ScalpMaxTradesPer5Min"),
                             _define(self.engine, "JJ_SCALP_HARD_MAX_TRADES_5MIN"))
        self.assertLessEqual(self._input("ScalpRiskPercent"),
                             _define(self.engine, "JJ_SCALP_HARD_MAX_RISK_PERCENT"))


class StandardLotTest(unittest.TestCase):
    """0.10 lot on normal accounts, 1.0 on cent accounts, same 1% ceiling."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_lot_sizes_per_account_type(self) -> None:
        self.assertIn("input double ScalpStandardLots             = 0.10;", self.engine)
        self.assertIn("input double ScalpFixedLots                = 0.10;", self.engine)
        size = _function_body(self.engine, "double JJ_ScalpFixedLotSize")
        self.assertIn("JJ_ScalpIsCentAccount()", size)
        self.assertIn("return(ScalpStandardLots);", size)

    def test_every_fixed_lot_still_passes_the_risk_ceiling(self) -> None:
        body = _function_body(self.engine, "JJRiskDecision JJ_ScalpFixedLotDecision")
        self.assertIn("percent > cap", body)
        self.assertIn("MathMin(ScalpFixedLotMaxRiskPercent, JJ_SCALP_HARD_MAX_FIXED_RISK)", body)


class LessonsOf2DecTest(unittest.TestCase):
    """v0.82: fixes for the losing trades of 2 Dec 09:30-09:45."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()

    def test_stop_is_never_tighter_than_the_atr_stop(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertNotIn("atr_stop * 0.6", body)
        self.assertIn("MathMax(atr_stop, MathMin(atr_stop * 1.3, structural))", body)

    def test_no_entry_inside_a_price_spike(self) -> None:
        gate = _function_body(self.engine, "bool JJ_ScalpEntryAllowed")
        self.assertIn("JJ_ScalpRecentRange(tick.time_msc) > g_scalp_atr * ScalpSpikeRangeAtr", gate)
        on_tick = _function_body(self.engine, "void JJ_ScalpOnTick")
        self.assertLess(on_tick.index("JJ_ScalpRecordTick(tick)"), on_tick.index("JJ_ScalpEntryAllowed("))
        window = _function_body(self.engine, "double JJ_ScalpRecentRange")
        self.assertIn("JJ_SCALP_SPIKE_WINDOW_MS", window)

    def test_losing_setup_rests_and_comes_back(self) -> None:
        refresh = _function_body(self.stats, "void JJ_StatsRefresh")
        self.assertIn("g_stats.setup_streak[pos_setup[k]]++;", refresh)
        self.assertIn("g_stats.setup_streak[pos_setup[k]] = 0;", refresh)
        learn = _function_body(self.engine, "void JJ_ScalpLearnUpdate")
        self.assertIn("TimeCurrent() - g_stats.setup_last_loss[i] < ScalpSetupRestMinutes * 60", learn)
        allowed = _function_body(self.engine, "bool JJ_ScalpSetupAllowed")
        self.assertIn("g_scalp_setup_resting[setup]", allowed)

    def test_bad_price_memory_covers_one_atr(self) -> None:
        self.assertIn("input double ScalpLearnLevelAtr            = 1.0;", self.engine)


class ManualTradeTest(unittest.TestCase):
    """v0.90: BUY / SELL buttons; the bot manages the trade, safety rules stay."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.ea = EA.read_text()
        self.stats = (ROOT / "mt5/Include/ScalpStats.mqh").read_text()
        self.click = _function_body(self.engine, "void JJ_ScalpManualTrade")
        self.gate = _function_body(self.engine, "bool JJ_ScalpManualAllowed")
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")

    def test_click_uses_the_one_protected_order_path(self) -> None:
        self.assertIn("JJ_ScalpOpen(", self.click)
        self.assertLess(self.click.index("JJ_ScalpManualAllowed("), self.click.index("JJ_ScalpOpen("))
        self.assertEqual(self.engine.count("OrderSend("), 1)

    def test_click_keeps_every_safety_rule(self) -> None:
        for rule in ("JJ_ScalpAccountAllowed()", "TERMINAL_CONNECTED", "MQL_TRADE_ALLOWED",
                     "JJ_SCALP_MAX_TICK_AGE_SECONDS", "g_scalp_daily_loss_lock",
                     "ScalpMaxSpreadPoints", "JJ_MANUAL_HARD_MAX_OPEN",
                     "JJ_MANUAL_HARD_MAX_TRADES_5MIN", "opposite"):
            with self.subTest(rule=rule):
                self.assertIn(rule, self.gate)
        self.assertNotIn("g_scalp_running", self.gate)   # works while auto is off

    def test_double_click_opens_one_trade(self) -> None:
        self.assertLess(self.click.index("JJ_SCALP_MANUAL_GAP_MS"), self.click.index("JJ_ScalpOpen("))

    def test_bot_never_opens_manual_trades_and_waits_while_one_is_open(self) -> None:
        allowed = _function_body(self.engine, "bool JJ_ScalpSetupAllowed")
        self.assertIn("if(setup >= JJ_SETUP_MANUAL)\n      return(false);", allowed)
        self.assertIn("JJ_ScalpManualOpen()", _function_body(self.engine, "bool JJ_ScalpEntryAllowed"))

    def test_manual_exits_let_the_stop_follow_instead_of_auto_closing(self) -> None:
        self.assertIn("flow_against = !manual &&", self.manage)
        self.assertIn("if(!manual && ScalpQuickProfitSeconds > 0", self.manage)
        self.assertIn("manual ? ManualLockAtR : ScalpBreakEvenAtR", self.manage)
        self.assertIn("manual ? ManualCandleTrailAtR : ScalpCandleTrailStartR", self.manage)
        # losers are cut for manual too, just not within the first seconds of noise
        self.assertIn("cut_age = manual ? ManualEarlyCutSeconds : JJ_SCALP_EARLY_CUT_MIN_SECONDS", self.manage)
        self.assertIn("if(ScalpEarlyCutR > 0.0 && age >= cut_age &&", self.manage)

    def test_manual_results_do_not_teach_the_bot(self) -> None:
        refresh = _function_body(self.stats, "void JJ_StatsRefresh")
        skip = refresh.index("if(pos_setup[k] >= JJ_SETUP_MANUAL)")
        self.assertLess(skip, refresh.index("g_stats.fail_price[0] = pos_price[k]"))
        self.assertLess(skip, refresh.index("run++"))
        self.assertLess(refresh.index("JJ_StatsBucketAdd(g_stats.today, net)"), skip)

    def test_panel_refreshes_without_prices(self) -> None:
        self.assertIn("JJ_ScalpOnTimer();", self.ea)
        self.assertIn("EventSetTimer(1)", self.ea)
        self.assertIn("JJ_PANEL_STATUS_OFFLINE", self.engine)


class InstantProfitAndAdvisorTest(unittest.TestCase):
    """v1.00: first small profit closes the trade; advisor; movable panel."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def test_instant_target_sits_at_the_broker_with_ea_backup(self) -> None:
        anchor = _function_body(self.engine, "bool JJ_ScalpReanchorToFill")
        self.assertIn("is_buy ? fill + instant : fill - instant", anchor)
        self.assertIn("instant <= 0.0 && MathAbs(fill - requested_price)", anchor)  # also without slippage
        manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertIn("gain >= instant - 1e-9 && !broker_does_it", manage)
        self.assertLess(manage.index('"instant profit"'), manage.index("JJ_ScalpReanchorToFill("))
        self.assertIn("manual ? g_manual_exit == JJ_EXIT_FAST : InstantProfitAuto", self.engine)
        self.assertIn("input bool   InstantProfitAuto             = true;", self.engine)

    def test_manual_trade_is_still_known_after_a_partial_close(self) -> None:
        body = _function_body(self.engine, "int JJ_ScalpSetupOfPosition")
        self.assertLess(body.index("g_scalp_setup_pos[i] == id"), body.index("POSITION_COMMENT"))
        self.assertIn("HistorySelectByPosition(id)", body)
        self.assertIn("JJ_ScalpRememberSetup(result.order, setup);", self.engine)
        for name in ("void JJ_ScalpManagePositions", "void JJ_ScalpDrawTrades", "void JJ_ScalpPanelRefresh"):
            self.assertNotIn("JJ_SetupIndexFromComment(", _function_body(self.engine, name))

    def test_advisor_never_trades(self) -> None:
        for word in ("OrderSend", "CTrade", "PositionClose", "JJ_ScalpOpen"):
            self.assertNotIn(word, self.advisor)
        self.assertNotIn("g_advice", _function_body(self.engine, "void JJ_ScalpTryEntry"))

    def test_paper_score_pays_the_spread_and_follows_both_exits(self) -> None:
        body = _function_body(self.advisor, "void JJ_PaperUpdate")
        self.assertIn("g_paper.side > 0 ? tick.bid : tick.ask", body)
        self.assertIn("JJ_PaperBook(0,", body)
        self.assertIn("JJ_PaperBook(3,", body)

    def test_panel_drag_starts_on_the_header_and_restores_the_chart(self) -> None:
        mouse = _function_body(self.panel, "bool JJ_PanelMouse")
        self.assertIn("on_header && pressed", mouse)
        self.assertIn("JJ_PanelClamp(x, y)", mouse)
        deinit = _function_body(self.engine, "void JJ_ScalpDeinit")
        self.assertIn("JJ_PanelScroll(true)", deinit)
        self.assertIn("CHART_EVENT_MOUSE_MOVE, false", deinit)


class PatienceTest(unittest.TestCase):
    """v1.10: no early cut, room for noise, the stop and the 1% ceiling stay."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def test_losing_trades_are_not_cut_early(self) -> None:
        for line in ("ScalpEarlyCutR                = 0.0;", "ScalpCloseOnFlowFlip          = false;",
                     "ScalpStopAtrMultiplier        = 1.5;", "ManualStopAtrMultiplier       = 1.5;"):
            self.assertIn(line, self.engine)

    def test_the_stop_stays_and_no_averaging_down(self) -> None:
        self.assertIn("request.sl = stop_loss;", self.engine)
        self.assertIn("never leave a position without a stop", self.engine)
        manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertNotIn("JJ_ScalpOpen(", manage)
        self.assertIn("is_buy ? desired >= stop_loss + min_step", manage)   # stop never moves away

    def test_lot_shrinks_to_fit_and_is_still_checked_afterwards(self) -> None:
        body = _function_body(self.engine, "JJRiskDecision JJ_ScalpFixedLotDecision")
        self.assertLess(body.index("MathFloor(equity * cap * 0.97"), body.index("percent > cap)"))
        self.assertIn("MathMin(fit, lots)", body)   # never bigger than asked
        for equity, atr in ((2945.0, 2.15), (2945.0, 3.76), (2945.0, 1.0)):
            with self.subTest(equity=equity, atr=atr):
                per_lot, lots = 1.5 * atr * 100.0, 0.10
                if lots * per_lot > equity * 0.0097:
                    lots = min(lots, int(equity * 0.0097 / per_lot / 0.01 + 1e-9) * 0.01)
                self.assertGreaterEqual(lots, 0.01)
                self.assertLessEqual(lots * per_lot, equity * 0.01)

    def test_open_trade_advice_never_closes_anything(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpTradeAdvice")
        self.assertNotIn("JJ_ScalpClose", body)


class MyLotMyExitTest(unittest.TestCase):
    """v1.20: the owner sets the lot and closes the buttons' trades."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")

    def test_in_me_mode_no_bot_exit_is_reachable(self) -> None:
        stop = self.manage.index("if(manual && g_manual_exit != JJ_EXIT_BOT)\n         continue;")
        for exit_rule in ('"market flow turned against"', '"time stop"', '"max ride time"',
                          "cut early", '"quick profit', "PositionClosePartial", "lock_first"):
            with self.subTest(rule=exit_rule):
                self.assertLess(stop, self.manage.index(exit_rule))

    def test_in_me_mode_the_protective_stop_is_still_enforced(self) -> None:
        stop = self.manage.index("if(manual && g_manual_exit != JJ_EXIT_BOT)\n         continue;")
        self.assertLess(self.manage.index("if(stop_loss <= 0.0)"), stop)
        self.assertLess(self.manage.index("JJ_ScalpReanchorToFill("), stop)

    def test_lot_box_changes_only_button_trades_and_keeps_the_ceiling(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("manual ? JJ_ButtonLot() : JJ_ScalpFixedLotSize()", body)
        self.assertIn("percent > cap)", _function_body(self.engine, "JJRiskDecision JJ_ScalpFixedLotDecision"))
        clamp = _function_body(self.engine, "void JJ_ScalpSetManualLot")
        self.assertIn("g_scalp_spec.minimum_lot", clamp)
        self.assertIn("g_scalp_spec.maximum_lot", clamp)

    def test_every_two_decimal_lot_survives_rounding(self) -> None:
        step = 0.01
        for n in range(1, 1001):
            lots = round(round((n / 100) / step) * step, 8)
            self.assertEqual(round(int((lots + step * 1e-6) / step) * step, 2), n / 100)

    def test_typing_a_lot_is_not_overwritten_by_the_refresh(self) -> None:
        self.assertNotIn("JJ_PANEL_EDIT_LOT", _function_body(self.panel, "void JJ_PanelUpdate"))
        self.assertIn("CHARTEVENT_OBJECT_ENDEDIT", self.engine)

    def test_new_row_does_not_overlap(self) -> None:
        d = lambda name: int(_define(self.panel, name))
        rows = [("JJ_PANEL_ADV_Y", "JJ_PANEL_ADV_H"), ("JJ_PANEL_TRADE_Y", "JJ_PANEL_TRADE_H"),
                ("JJ_PANEL_LOT_Y", "JJ_PANEL_LOT_H"), ("JJ_PANEL_BTN_Y", "JJ_PANEL_BTN_H")]
        ends = [d(y) + d(h) for y, h in rows]
        starts = [d(y) for y, _ in rows[1:]] + [d("JJ_PANEL_OPEN_Y")]
        for end, start in zip(ends, starts):
            self.assertLessEqual(end, start)


class ProfitTargetAndFastLockTest(unittest.TestCase):
    """v1.30: profit target in price, stop moves into profit fast in every mode."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.secure = _function_body(self.engine, "bool JJ_ScalpSecure(")

    def test_fast_lock_runs_before_the_exit_mode_is_looked_at(self) -> None:
        lock = self.manage.index("JJ_ScalpSecure(ticket")
        self.assertLess(lock, self.manage.index("if(manual && g_manual_exit != JJ_EXIT_BOT)"))
        self.assertLess(self.manage.index("if(stop_loss <= 0.0)"), lock)

    def test_fast_lock_only_tightens_and_locks_a_profit(self) -> None:
        self.assertIn("is_buy ? desired >= stop_loss + step - 1e-9 : desired <= stop_loss - step + 1e-9", self.secure)
        value = lambda n: float(re.search(rf"input double {n}\s*=\s*([0-9.]+);", self.engine).group(1))
        at, trail = value("SecureAtPrice"), value("SecureTrailPrice")
        self.assertGreaterEqual(at - trail, 0.10)
        # replay a price path with the same rule: SELL from 3660
        entry, stop, locked = 3660.0, 3664.4, []
        for ask in (3660.1, 3659.7, 3659.6, 3659.0, 3659.2, 3658.5, 3658.7):
            if entry - ask >= at - 1e-9 and ask + trail <= stop - 0.05 + 1e-9:
                self.assertLess(ask + trail, stop)
                stop = round(ask + trail, 2)
            locked.append(round(entry - stop, 2))
            self.assertGreater(stop, ask)
        self.assertEqual(locked, [-4.4, -4.4, 0.15, 0.75, 0.75, 1.25, 1.25])

    def test_panel_target_is_used_by_broker_target_and_open_trades(self) -> None:
        self.assertIn("? JJ_ScalpTargetDistance(volume) : 0.0", _function_body(self.engine, "double JJ_ScalpInstantDistance"))
        self.assertIn("wanted = instant;", self.manage)
        self.assertIn("{0.0, 0.50, 1.00}", self.panel)   # 0 = ANY
        self.assertNotIn("JJ_PANEL_EDIT_GAIN", _function_body(self.panel, "void JJ_PanelUpdate"))

    def test_target_row_fits_between_lot_and_auto_buttons(self) -> None:
        d = lambda name: int(_define(self.panel, name))
        self.assertLessEqual(d("JJ_PANEL_LOT_Y") + d("JJ_PANEL_LOT_H"), d("JJ_PANEL_GAIN_Y"))
        self.assertLessEqual(d("JJ_PANEL_GAIN_Y") + d("JJ_PANEL_GAIN_H"), d("JJ_PANEL_BTN_Y"))


class DollarTargetTest(unittest.TestCase):
    """v1.40: the target can be money, as shown in MT5's Profit column."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.body = _function_body(self.engine, "double JJ_ScalpTargetDistance")

    @staticmethod
    def _distance(money: float, lots: float, tick: float = 0.01, tick_value: float = 1.0) -> float:
        per_price = lots * tick_value / tick            # same formula as the MQL5 function
        return max(2.0, math.ceil(money / per_price / tick - 1e-6)) * tick

    def test_formula_is_the_one_checked_here(self) -> None:
        self.assertIn("MathCeil(g_profit_target / per_price / g_scalp_spec.tick_size - 1e-6)", self.body)
        self.assertIn("MathMax(2.0, ticks) * g_scalp_spec.tick_size", self.body)
        self.assertIn("volume * g_scalp_spec.tick_value / g_scalp_spec.tick_size", self.body)

    def test_money_is_never_less_than_asked(self) -> None:
        for lots in (0.01, 0.03, 0.06, 0.07, 0.08, 0.10, 0.21, 0.50, 1.00):
            for money in (0.20, 0.50, 1.00, 5.00):
                with self.subTest(lots=lots, money=money):
                    self.assertGreaterEqual(self._distance(money, lots) * lots * 100 + 1e-6, money)
        self.assertAlmostEqual(self._distance(0.50, 0.10), 0.05)
        self.assertAlmostEqual(self._distance(5.00, 0.10), 0.50)   # the real trades of 2 Dec 12:50

    def test_panel_unit_is_remembered_and_moves_open_trades(self) -> None:
        self.assertIn('JJ_ScalpManualKey("UNIT")', self.engine)
        self.assertIn("JJ_ScalpInstantDistance(manual, volume)", _function_body(self.engine, "void JJ_ScalpManagePositions"))
        self.assertIn("!g_target_money, true)", _function_body(self.engine, "void JJ_ScalpOnChartEvent"))


class AnyProfitTest(unittest.TestCase):
    """v1.50: close as soon as a trade is in profit, small or big."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_any_profit_is_a_real_profit_after_spread(self) -> None:
        self.assertGreaterEqual(_define(self.engine, "JJ_SCALP_ANY_PROFIT_TICKS"), 1)
        body = _function_body(self.engine, "double JJ_ScalpTargetDistance")
        self.assertLess(body.index("if(g_target_any)"), body.index("if(!g_target_money)"))
        anchor = _function_body(self.engine, "bool JJ_ScalpReanchorToFill")
        self.assertIn("double price = is_buy ? tick.bid : tick.ask;", anchor)   # exit side = spread paid

    def test_profit_already_there_at_the_fill_is_taken_at_once(self) -> None:
        anchor = _function_body(self.engine, "bool JJ_ScalpReanchorToFill")
        self.assertLess(anchor.index('"profit at once"'), anchor.index("if(!valid)"))
        self.assertLess(anchor.index('"profit at once"'), anchor.index("PositionModify("))

    def test_backup_close_still_runs_first_on_every_price(self) -> None:
        manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.assertLess(manage.index('"instant profit"'), manage.index("JJ_ScalpSecure(ticket"))
        self.assertIn("if(!target_first &&", manage)

    def test_choosing_a_number_switches_any_off_and_it_is_remembered(self) -> None:
        self.assertIn("g_target_any = false;", _function_body(self.engine, "void JJ_ScalpSetProfitTarget"))
        self.assertIn('JJ_ScalpManualKey("ANY")', _function_body(self.engine, "void JJ_ScalpLoadManualSettings"))

    def test_losing_trades_keep_their_stop(self) -> None:
        self.assertIn("request.sl = stop_loss;", self.engine)
        self.assertIn("input double ManualStopAtrMultiplier       = 1.5;", self.engine)


class SpamOrderTest(unittest.TestCase):
    """v1.60: several button orders share ONE 1% risk budget."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.lot = _function_body(self.engine, "JJRiskDecision JJ_ScalpFixedLotDecision")

    def test_total_risk_limits_are_unchanged(self) -> None:
        risk = (ROOT / "mt5/Include/RiskManager.mqh").read_text()
        self.assertEqual(_define(risk, "JJ_HARD_MAX_COMBINED_RISK_PERCENT"), 1.0)
        self.assertEqual(_define(risk, "JJ_HARD_MAX_DAILY_LOSS_PERCENT"), 2.0)
        self.assertEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_FIXED_RISK"), 1.0)
        self.assertIn("JJ_CombinedRiskWithinLimit(", _function_body(self.engine, "bool JJ_ScalpOpen"))

    def test_bot_limits_are_unchanged(self) -> None:
        self.assertEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_OPEN"), 3)
        self.assertEqual(_define(self.engine, "JJ_SCALP_HARD_MAX_TRADES_5MIN"), 10)
        self.assertIn("manual ? JJ_ManualShare() : 1", self.engine)
        self.assertNotIn("JJ_MANUAL_HARD", _function_body(self.engine, "bool JJ_ScalpEntryAllowed"))

    def test_split_orders_fit_the_budget_together(self) -> None:
        self.assertIn("equity * cap * 0.97 / share / 100.0", self.lot)
        self.assertLess(self.lot.index("MathMax(fit, g_scalp_spec.minimum_lot)"), self.lot.index("percent > cap)"))
        for share in (1, 2, 4, 8):
            with self.subTest(share=share):
                equity, per_lot = 3005.0, 356.0      # 3.56 stop, the owner's account on 2 Dec
                lots = max(0.01, int(equity * 0.0097 / share / per_lot / 0.01 + 1e-9) * 0.01)
                self.assertLessEqual(share * lots * per_lot, equity * 0.01)


class DemoLossLimitSwitchTest(unittest.TestCase):
    """v1.61: the daily loss limit can be off for testing, never on a real account."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_switch_needs_a_demo_account_or_the_tester(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpLossLimitOff")
        self.assertIn("TestNoDailyLossLimit &&", body)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", body)
        self.assertEqual(self.engine.count("if(JJ_ScalpLossLimitOff())"), 1)

    def test_day_locks_are_off_on_demo_with_safe_on_or_off_never_on_real(self) -> None:
        for name, switch in (("JJ_ScalpLossLimitOff", "TestNoDailyLossLimit"),
                             ("JJ_ScalpProfitLockOff", "TestNoDailyProfitLock")):
            body = _function_body(self.engine, "bool " + name)
            self.assertIn(switch + " &&", body)
            self.assertIn("JJ_ScalpIsTester()", body)
            self.assertIn("ACCOUNT_TRADE_MODE_DEMO", body)
            self.assertNotIn("Safe", body)
            self.assertRegex(self.engine, r"input bool   " + switch + r"\s+= true;")

    def test_profit_target_is_not_announced_while_the_lock_is_off(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpRefreshStats")
        self.assertLess(body.index("if(!JJ_ScalpProfitLockOff() && ScalpDailyProfitTargetPercent > 0.0"),
                        body.index("Daily target reached"))

    def test_everything_else_stays(self) -> None:
        risk = (ROOT / "mt5/Include/RiskManager.mqh").read_text()
        self.assertEqual(_define(risk, "JJ_HARD_MAX_DAILY_LOSS_PERCENT"), 2.0)
        self.assertEqual(_define(risk, "JJ_HARD_MAX_COMBINED_RISK_PERCENT"), 1.0)
        self.assertNotIn("LossLimitOff", _function_body(self.engine, "bool JJ_ScalpOpen"))
        self.assertNotIn("LossLimitOff", (ROOT / "mt5/Include/TradeExecutor.mqh").read_text())
        self.assertIn("NO LOSS LIMIT", self.engine)   # always visible on the panel


class TrendModeTest(unittest.TestCase):
    """v2.00: the one rule that survived the 18-month test, built exactly as tested."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.mtf = (ROOT / "mt5/Include/MultiTimeframe.mqh").read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")

    def test_trend_rule_uses_closed_candles_of_five_timeframes(self) -> None:
        self.assertIn("{PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1}", self.mtf)
        body = _function_body(self.mtf, "void JJ_MtfRefresh")
        self.assertIn("fast > slow && close > fast ? 1 : (fast < slow && close < fast ? -1 : 0)", body)
        self.assertEqual(body.count("CopyBuffer("), 3)
        self.assertEqual(body.count(", 0, 1, 1, value)"), 3)       # shift 1 = closed
        self.assertIn("iClose(symbol, JJ_MTF_PERIOD[i], 1)", body)

    def test_signal_needs_all_five_and_says_it_is_not_proven(self) -> None:
        body = _function_body(self.advisor, "void JJ_AdviceCompute")
        self.assertEqual(body.count("a.action = side * 2;"), 1)
        self.assertLess(body.index("MathAbs(mtf.sum) < JJ_MTF_COUNT"), body.index("a.action = side * 2;"))
        self.assertIn("not proven", body)

    def test_trend_trade_is_opened_as_tested(self) -> None:
        self.assertEqual(_define(self.advisor, "JJ_TREND_RR"), 2.0)
        self.assertEqual(_define(self.advisor, "JJ_TREND_MAX_SECONDS"), 8 * 3600)
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("atr_stop = trend ? JJ_PlanStop(setup) :", open_body)
        self.assertIn("setup == JJ_SETUP_TREND ? g_mtf.atr_h1 * JJ_TREND_STOP_ATR :", _function_body(self.engine, "double JJ_PlanStop"))
        self.assertIn("double rr = trend ? JJ_PlanRR(plan_setup)", _function_body(self.engine, "bool JJ_ScalpReanchorToFill"))
        self.assertIn("g_mtf.sum != (is_buy ? 1 : -1) * JJ_MTF_COUNT", _function_body(self.engine, "bool JJ_ScalpManualAllowed"))

    def test_no_scalp_exit_touches_a_trend_trade(self) -> None:
        block = self.manage.index("      if(trend)\n        {")
        self.assertLess(self.manage.index("if(stop_loss <= 0.0)"), block)        # stop protection first
        for later in ("JJ_ScalpSecure(ticket", "wanted = instant;", '"time stop"', "PositionClosePartial"):
            self.assertLess(block, self.manage.index(later))
        self.assertIn("instant = trend ? 0.0 :", self.manage)

    def test_trend_trades_use_the_same_risk_limits(self) -> None:
        open_body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertIn("bool manual = setup == JJ_SETUP_MANUAL || trend;", open_body)
        self.assertIn("JJ_CombinedRiskWithinLimit(", open_body)


class TwoSignalsTest(unittest.TestCase):
    """v2.10: SCALP and LONG are separate signals with separate tested plans."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()
        self.fast = _function_body(self.advisor, "void JJ_FastCompute")

    def test_scalp_signal_is_the_tested_rule(self) -> None:
        self.assertEqual(_define(self.advisor, "JJ_FADE_STRETCH_ATR"), 3.0)
        self.assertEqual(_define(self.advisor, "JJ_FADE_STOP_ATR"), 8.0)
        self.assertEqual(_define(self.advisor, "JJ_FADE_SECONDS"), 900)
        self.assertEqual((_define(self.advisor, "JJ_FADE_HOUR_FROM"), _define(self.advisor, "JJ_FADE_HOUR_TO")), (9, 18))
        self.assertIn("stretch > 0.0 ? -1 : 1", self.fast)
        self.assertIn('if(setup && hours && block == "")', self.fast)
        self.assertEqual(self.fast.count("a.action = side * 2;"), 1)
        self.assertIn("break-even", self.fast)

    def test_scalp_signal_uses_the_closed_candle(self) -> None:
        advise = _function_body(self.engine, "void JJ_ScalpAdvise")
        self.assertIn("JJ_FastCompute(tick, iClose(_Symbol, PERIOD_M1, 1)", advise)

    def test_waiting_text_explains_where_price_is(self) -> None:
        for part in ('"Buy near "', '"   Sell near "', "ATR ", "candle up", '" M15"'):
            self.assertIn(part, self.fast)

    def test_each_mode_refuses_clicks_without_its_signal(self) -> None:
        gate = _function_body(self.engine, "bool JJ_ScalpManualAllowed")
        self.assertIn("g_manual_exit == JJ_EXIT_SCALP && g_fast.action != (is_buy ? 2 : -2)", gate)
        self.assertIn("g_manual_exit == JJ_EXIT_TREND && g_mtf.sum !=", gate)

    def test_neither_signal_sends_orders(self) -> None:
        for word in ("OrderSend", "CTrade", "PositionClose", "JJ_ScalpOpen"):
            self.assertNotIn(word, self.advisor)

    def test_analysis_rows_match_the_panel(self) -> None:
        rows = re.search(r"JJ_PANEL_GRID_KEY\[JJ_PANEL_GRID\] =\s*\{([^}]*)\}", self.panel).group(1)
        self.assertEqual(len(rows.split(",")), int(_define(self.panel, "JJ_PANEL_GRID")))
        used = {int(n) for n in re.findall(r"data\.grid\[(\d)\] =", self.engine)}
        self.assertEqual(used, set(range(int(_define(self.panel, "JJ_PANEL_GRID")))))


class SmartExitTest(unittest.TestCase):
    """v2.20: no fixed target; the stop locks profit, then waits or tightens."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")
        self.smart = _function_body(self.engine, "void JJ_SmartExit")

    def test_smart_never_loosens_the_stop(self) -> None:
        self.assertIn("side * (lock - stop_loss) >= JJ_SCALP_SECURE_STEP_PRICE - 1e-9", self.smart)
        self.assertEqual(self.smart.count("desired = "), 2)     # start value and the tighter lock

    def test_first_lock_is_a_real_profit(self) -> None:
        lock = float(re.search(r"input double SmartLockPrice\s*=\s*([0-9.]+);", self.engine).group(1))
        self.assertGreater(lock, 0.0)
        self.assertIn("SmartLockPrice * 2.5", self.smart)        # price is well past the lock when it is set

    def test_plans_and_stop_protection_come_first_other_exits_later(self) -> None:
        here = self.manage.index("if(JJ_SmartOn(manual))")
        self.assertLess(self.manage.index("if(stop_loss <= 0.0)"), here)
        self.assertLess(self.manage.index("if(trend)\n"), here)
        for later in ("JJ_ScalpSecure(ticket", "wanted = instant;", "JJ_EXIT_BOT)\n         continue;", '"quick profit'):
            self.assertLess(here, self.manage.index(later))

    def test_only_closed_candles_move_the_trailing_stop(self) -> None:
        body = _function_body(self.engine, "double JJ_SmartBestClose")
        self.assertIn("for(int bar = 1;", body)
        self.assertIn("start + 60 <= opened", body)

    def test_rule_replayed_on_a_price_path(self) -> None:
        # SELL 3660, ATR 2.0: same arithmetic as JJ_SmartExit
        def step(gain, best, stop, wide):
            atr, keep, room = 2.0, 0.0, 2.0 if wide else 1.0
            if gain >= max(min(1.0, 0.5 * atr), 0.25): keep = 0.10
            if best >= room: keep = max(keep, best - room, 0.10)
            return max(stop, keep) if keep and keep - stop >= 0.05 and gain > keep else stop
        stop = -3.0
        stop = step(0.6, 0.6, stop, False); self.assertEqual(stop, -3.0)      # too small: wait
        stop = step(1.1, 0.6, stop, False); self.assertEqual(stop, 0.10)      # 0.5 ATR live: locked at once
        stop = step(3.0, 3.0, stop, True); self.assertEqual(stop, 1.0)        # trend agrees: 1 ATR behind
        stop = step(3.0, 3.0, stop, False); self.assertEqual(stop, 2.0)       # trend gone: tighter
        stop = step(2.5, 3.0, stop, True); self.assertEqual(stop, 2.0)        # never back

    def test_fixed_target_is_off_in_smart_mode(self) -> None:
        self.assertIn("InstantProfitAuto && !SmartExitAuto", self.engine)
        self.assertEqual(_define(self.engine, "JJ_SMART_RR"), 5.0)


class DemoRiskSwitchTest(unittest.TestCase):
    """v2.21: the buttons may ignore the 1% limits on demo only; the bot never does."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.open = _function_body(self.engine, "bool JJ_ScalpOpen")

    def test_switch_needs_a_demo_account_or_the_tester(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpRiskLimitOff")
        self.assertIn("TestNoRiskLimit &&", body)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", body)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", _function_body(self.engine, "bool JJ_ScalpAccountAllowed"))

    def test_bot_trades_keep_every_limit(self) -> None:
        self.assertIn("manual ? JJ_ManualShare() : 1", self.open)
        self.assertIn("if(!(manual && JJ_ScalpRiskLimitOff()) &&", self.open)
        self.assertNotIn("RiskLimitOff", _function_body(self.engine, "bool JJ_ScalpEntryAllowed"))

    def test_stop_and_margin_checks_stay_for_everyone(self) -> None:
        self.assertIn("request.sl = stop_loss;", self.open)
        self.assertIn("ACCOUNT_MARGIN_FREE) * 0.5", self.open)
        self.assertLess(_define(self.engine, "JJ_TEST_MAX_OPEN"), _define(self.engine, "JJ_SCALP_TRACKED_MAX"))

    def test_smart_exit_reads_a_fresh_price_per_trade(self) -> None:
        self.assertIn("SymbolInfoTick(_Symbol, tick)", _function_body(self.engine, "void JJ_SmartExit"))


class FastLockEveryPriceTest(unittest.TestCase):
    """v2.31: +1.00 locks +0.10 on every price, then the stop follows 1.00 behind."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.smart = _function_body(self.engine, "void JJ_SmartExit")

    @staticmethod
    def _keep(gain: float, atr: float, at: float = 1.0, lock: float = 0.10) -> float:
        keep = 0.0                                   # same arithmetic as JJ_SmartExit, live part
        if gain >= max(min(at, 0.5 * atr), lock * 2.5) - 1e-9:
            keep = lock
        if gain >= 0.40 - 1e-9:
            keep = max(keep, gain * 0.60)
        if keep > 0.0:
            keep = max(keep, gain - 1.0)
        return round(keep, 2)

    def test_formula_is_the_one_replayed_here(self) -> None:
        self.assertIn("MathMax(MathMin(SmartLockAtPrice, JJ_SMART_LOCK_ATR * atr), SmartLockPrice * 2.5)", self.smart)
        self.assertIn("keep = MathMax(keep, gain - SmartFollowPrice);", self.smart)
        for line in ("SmartLockAtPrice              = 1.00;", "SmartLockPrice                = 0.10;", "SmartFollowPrice              = 1.00;"):
            self.assertIn(line, self.engine)

    def test_one_dollar_of_price_locks_ten_cents_in_any_market(self) -> None:
        for atr in (0.8, 1.5, 2.0, 3.0, 6.0, 12.0):
            with self.subTest(atr=atr):
                self.assertEqual(self._keep(1.00, atr), 0.60)     # at least the 0.10 asked for first
        self.assertEqual(self._keep(0.39, 6.0), 0.0)
        self.assertEqual([self._keep(g, 6.0) for g in (0.5, 0.8, 2.0, 3.0, 5.0, 5.6)], [0.30, 0.48, 1.20, 2.00, 4.00, 4.60])

    def test_lock_is_always_behind_the_price_and_never_falls(self) -> None:
        last = 0.0
        for cents in range(25, 2000):
            keep = self._keep(cents / 100, 2.0)
            self.assertLess(keep, cents / 100)
            self.assertGreaterEqual(keep, last)
            last = keep

    def test_open_trades_are_looked_at_first_on_every_price(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpOnTick")
        manage = body.index("JJ_ScalpManagePositions(tick)")
        self.assertEqual(body.count("JJ_ScalpManagePositions(tick)"), 1)
        for later in ("JJ_ScalpRefreshStats(tick)", "JJ_ScalpRefreshSignal()", "JJ_ScalpDrawTrades(", "JJ_ScalpEntryAllowed("):
            self.assertLess(manage, body.index(later))

    def test_restart_does_not_tighten_before_the_timeframes_are_loaded(self) -> None:
        self.assertIn("!g_mtf.ready || JJ_SmartWait(side) ? JJ_SMART_WIDE_ATR", self.smart)


class ClearSignalTest(unittest.TestCase):
    """v2.40: no made-up direction, and the total risk of open trades is visible."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.fast = _function_body((ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text(), "void JJ_FastCompute")
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()

    def test_without_a_signal_the_panel_says_no_trade(self) -> None:
        self.assertNotIn("WAIT TO", self.fast)     # read as an order to sell: the side is named apart
        self.assertIn('"WAIT   next: BUY"', self.fast)
        self.assertIn('a.headline = "WAIT";', self.fast)
        self.assertIn("data.hint < 0 ? JJ_CLR_BTN_SELL : JJ_CLR_GREY", self.panel)
        self.assertIn("data.hint > 0 ? JJ_CLR_BTN_BUY : JJ_CLR_GREY", self.panel)

    def test_total_stop_loss_is_shown_and_counts_only_losing_stops(self) -> None:
        body = _function_body(self.engine, "double JJ_ScalpOpenStopLoss")
        self.assertIn("is_buy ? entry - stop : stop - entry", body)
        self.assertIn("stop > 0.0 && distance > 0.0", body)
        self.assertIn("ALL STOPS HIT = -", self.engine)
        # the 14 SELL orders of 2 Dec 15:17: 0.10 lot, stop 2.78 away
        self.assertAlmostEqual(sum(2.78 * 0.10 * 1.0 / 0.01 for _ in range(14)), 389.2, places=1)


class TelegramAndPhoneTest(unittest.TestCase):
    """v2.50: event files without internet, phone trades protected, faster locks."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.tg = (ROOT / "mt5/Include/ScalpTelegram.mqh").read_text()
        self.manage = _function_body(self.engine, "void JJ_ScalpManagePositions")

    def test_the_ea_has_no_internet_and_no_secret(self) -> None:
        for source in (self.engine, self.tg):
            self.assertNotIn("WebRequest(", source)
            self.assertNotRegex(source, r"\d{9,10}:[A-Za-z0-9_-]{30,}")
        self.assertNotIn("FileReadString", self.tg)          # Telegram cannot tell the EA anything

    def test_event_is_written_after_the_order_not_before(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpOpen")
        self.assertLess(body.index("OrderSend("), body.index('JJ_TgEvent("open"'))
        self.assertLess(body.index("JJ_ScalpReanchorToFill(result.order"), body.index('JJ_TgEvent("open"'))

    def test_only_phone_trades_of_this_symbol_are_adopted(self) -> None:
        body = _function_body(self.engine, "bool JJ_IsPhonePosition")
        for part in ("AdoptPhoneTrades", "POSITION_SYMBOL) == _Symbol", "POSITION_MAGIC) == 0", "POSITION_REASON_MOBILE"):
            self.assertIn(part, body)

    def test_adopting_never_closes_and_waits_for_the_atr(self) -> None:
        body = _function_body(self.engine, "bool JJ_PhoneAdopt")
        self.assertNotIn("JJ_ScalpClose", body)
        self.assertLess(body.index("if(g_scalp_atr <= 0.0)"), body.index("PositionModify("))
        self.assertLess(self.manage.index("JJ_PhoneAdopt("), self.manage.index("no stop and no risk reference"))
        self.assertLess(self.manage.index("JJ_PhoneAdopt("), self.manage.index('"instant profit"'))

    def test_own_stop_and_target_from_the_phone_are_kept(self) -> None:
        body = _function_body(self.engine, "bool JJ_PhoneAdopt")
        self.assertIn("if(stop_loss <= 0.0)", body)
        self.assertIn("if(take_profit <= 0.0 && !known)", body)
        self.assertIn("if(!JJ_IsPhonePosition() &&", _function_body(self.engine, "void JJ_SmartExit"))

    def test_smart_stops_are_sent_without_waiting_then_sync_mode_returns(self) -> None:
        body = _function_body(self.engine, "void JJ_SmartExit")
        self.assertLess(body.index("SetAsyncMode(true)"), body.index("PositionModify(ticket, desired, target)"))
        self.assertLess(body.index("PositionModify(ticket, desired, target)"), body.index("SetAsyncMode(false)"))
        note = _function_body(self.engine, "void JJ_SmartNoteLock")
        self.assertIn("side * (stop_loss - open_price) <= 0.0", note)   # reported only when the broker has it

    def test_each_closing_deal_is_reported_once(self) -> None:
        body = _function_body(self.engine, "void JJ_ScalpOnTradeTransaction")
        self.assertLess(body.index("g_seen_deal[i] == deal"), body.index("JJ_LogEvent("))


class KeepMostOfTheProfitTest(unittest.TestCase):
    """v2.60: the BUY of 2 Dec 15:58 saw about +8.50 USD and closed at +1.50."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()

    def test_rule_is_in_the_code_before_the_follow_rule(self) -> None:
        body = _function_body(self.engine, "void JJ_SmartExit")
        self.assertIn("keep = MathMax(keep, gain * SmartKeepPercent / 100.0);", body)
        self.assertLess(body.index("SmartKeepPercent / 100.0"), body.index("gain - SmartFollowPrice"))

    def test_the_real_trade_would_have_locked_about_five_dollars(self) -> None:
        keep = FastLockEveryPriceTest._keep(0.85, 1.69)            # ATR = 2.54 stop / 1.5
        self.assertAlmostEqual(keep * 0.10 * 100, 5.1, places=1)

    def test_the_stop_keeps_more_distance_than_the_spread(self) -> None:
        for cents in range(40, 3000):
            gain = cents / 100
            self.assertGreaterEqual(gain - FastLockEveryPriceTest._keep(gain, 2.0), 0.155)


class GetReadyTest(unittest.TestCase):
    """v2.70: a heads-up before the SCALP signal, never an order and never a lower bar."""

    def test_heads_up_is_separate_from_the_signal(self) -> None:
        engine = ENGINE.read_text()
        advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        body = _function_body(engine, "void JJ_ScalpGetReady")
        self.assertIn("g_fast.action != 0", body)
        self.assertIn("g_fast.score >= 100", body)
        self.assertNotIn("JJ_ScalpOpen", body)
        self.assertEqual(_define(advisor, "JJ_FADE_STRETCH_ATR"), 3.0)      # the tested threshold stays
        self.assertEqual(_define(engine, "JJ_READY_SCORE"), 80)


class NeverWaitForTheChartTest(unittest.TestCase):
    """v4.80: ObjectFind and ObjectsDeleteAll wait until the chart has drawn everything; the panel asked about 100 times
    per refresh, so stops and messages waited up to seconds behind the drawing."""

    def setUp(self) -> None:
        self.panel = (ROOT / "mt5/Include/ScalpPanel.mqh").read_text()
        self.levels = (ROOT / "mt5/Include/KeyLevels.mqh").read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()
        self.engine = ENGINE.read_text()

    def test_only_one_question_to_the_chart_and_not_every_time(self) -> None:
        self.assertEqual(self.panel.count("ObjectFind("), 1)
        update = _function_body(self.panel, "void JJ_PanelUpdate")
        self.assertIn("ObjectFind(0, JJ_PANEL_PREFIX + \"bg\")", update)
        self.assertIn("JJ_PANEL_FIT_MS", update)
        self.assertNotIn("ObjectFind", _function_body(self.panel, "void JJ_PanelSet("))

    def test_a_text_is_written_only_when_it_changed(self) -> None:
        for name in ("void JJ_PanelSet(", "void JJ_PanelPaintRect", "void JJ_PanelPaintButton"):
            body = _function_body(self.panel, name)
            self.assertLess(body.index("JJ_PanelChanged("), body.index("ObjectSet"))

    def test_the_memory_follows_the_objects(self) -> None:
        self.assertIn("g_panel_shown.Clear();", _function_body(self.panel, "void JJ_PanelClear"))
        self.assertIn("JJ_PanelRemember(name)", _function_body(self.panel, "void JJ_PanelBase"))

    def test_nothing_drawn_means_nothing_to_delete(self) -> None:
        self.assertIn("if(!g_kl_trades_drawn)", _function_body(self.levels, "void JJ_KlClearTrades"))
        self.assertIn("if(g_adv_drawn)", _function_body(self.advisor, "void JJ_AdviceDraw"))
        self.assertIn("bool g_kl_trades_drawn = true;", self.levels)      # leftovers of an earlier start are removed once
        self.assertIn("bool g_adv_drawn = true;", self.advisor)

    def test_slow_steps_are_written_down(self) -> None:
        tick = _function_body(self.engine, "void JJ_ScalpOnTick")
        self.assertLess(tick.index("JJ_ScalpManagePositions(tick)"), tick.index('JJ_StepDone("manage")'))
        self.assertIn('JJ_StepEnd("tick")', tick)
        self.assertIn('JJ_StepEnd("timer")', _function_body(self.engine, "void JJ_ScalpOnTimer"))
        self.assertIn("JJ_SLOW_LINES", _function_body(self.engine, "void JJ_SlowWrite"))


class NoSignalAgainstTheLastMinutesTest(unittest.TestCase):
    """v4.80: 3 Dec 20:17 BUY 3768.66, five minutes earlier the price was 3775.01 (ATR 5.37)."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def test_rule(self) -> None:
        out = _run_mql(self, self.advisor, [], ["bool JJ_PriceAgainst"],
                       'printf("%d%d%d%d%d%d", JJ_PriceAgainst(1,3768.66,3775.01,5.37), JJ_PriceAgainst(1,3731.84,3725,3.3),'
                       ' JJ_PriceAgainst(-1,105,100,4), JJ_PriceAgainst(-1,95,100,4), JJ_PriceAgainst(1,99,100,4), JJ_PriceAgainst(1,100,0,4));',
                       "JJ_NONE_", prefix="#define JJ_AGAINST_ATR 0.5\n")
        self.assertEqual(out, "101001")

    def test_it_stands_before_the_signal_counts(self) -> None:
        body = _function_body(self.engine, "bool JJ_ScalpAutoSignal")
        self.assertLess(body.index("JJ_PriceAgainst("), body.index("g_paper_until[side] = now"))
        self.assertIn("input bool   SignalNotAgainst              = true;", self.engine)


class NoWrongSignalsV490Test(unittest.TestCase):
    """v4.90: block 5m spike chasing, learn from AUTO paper losses, require honest ZT confluence, disable 2-bar breakout, block opposing SCALP."""

    def setUp(self) -> None:
        self.engine = ENGINE.read_text()
        self.advisor = (ROOT / "mt5/Include/ScalpAdvisor.mqh").read_text()

    def test_spike_rule_blocks_chasing(self) -> None:
        out = _run_mql(self, self.advisor, [], ["bool JJ_PriceSpiked"],
                       'printf("%d%d%d%d%d", JJ_PriceSpiked(1,3744.49,3736.90,3.03), JJ_PriceSpiked(1,3740.0,3736.90,3.03),'
                       ' JJ_PriceSpiked(-1,90,100,4), JJ_PriceSpiked(-1,95,100,4), JJ_PriceSpiked(1,100,0,4));',
                       "JJ_NONE_", prefix="#define JJ_SPIKE_ATR 2.0\n")
        self.assertEqual(out, "10100")

    def test_auto_learning_and_conflict_guards_in_place(self) -> None:
        auto = _function_body(self.engine, "bool JJ_ScalpAutoSignal")
        self.assertLess(auto.index("JJ_ScalpFadeRunning(1 - side)"), auto.index("g_paper_until[side] = now"))
        self.assertLess(auto.index("JJ_PriceSpiked("), auto.index("g_paper_until[side] = now"))
        self.assertIn("JJ_PaperRecordOutcome(", _function_body(self.engine, "bool JJ_PaperRunning"))
        self.assertIn("g_auto_fail_count", _function_body(self.engine, "bool JJ_ScalpLearnedBadPrice"))
        self.assertIn("g_auto_setup_streak[i]", _function_body(self.engine, "void JJ_ScalpLearnUpdate"))
        self.assertIn("input bool   ScalpEnableBreakoutSetup      = false;", self.engine)
        refresh = _function_body(self.engine, "void JJ_ScalpRefreshSignal")
        self.assertIn("g_scalp_zt_buy_conf = g_scalp_buy_conf;", refresh)
        self.assertIn("g_scalp_zt_sell_conf = g_scalp_sell_conf;", refresh)


