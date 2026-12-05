"""The Telegram helper: texts, grouping, one private chat only, no trading, no secrets."""

import importlib.util
import json
import re
import tempfile
import threading
import time
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "telegram/jj_telegram.py"
spec = importlib.util.spec_from_file_location("jj_telegram", SOURCE)
tg = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tg)


class HelperTest(unittest.TestCase):
    def setUp(self) -> None:
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        Path(self.dir.name, "config.json").write_text(json.dumps({"token": "1:test", "chat_id": 42}))
        for name in ("WORK", "FILES"):
            patcher = mock.patch.object(tg, name, self.dir.name)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.helper = tg.Helper()
        self.sent = []
        self.helper.send = lambda text, *a, **k: self.sent.append(text) or True

    def _write(self, *lines) -> None:
        with open(Path(self.dir.name, "jj_events.jsonl"), "a") as f:
            f.writelines(lines)

    def test_no_secret_and_no_way_to_trade_in_the_source(self) -> None:
        text = SOURCE.read_text()
        self.assertIsNone(re.search(r"\d{9,10}:[A-Za-z0-9_-]{30,}", text))
        self.assertNotIn("import MetaTrader5", text)
        self.assertEqual(text.count('"w")'), 2)          # only its own state file and lock file
        self.assertNotIn("subprocess", text)

    def test_only_the_owner_in_the_private_chat_is_answered(self) -> None:
        def ask(chat, sender):
            return self.helper.allowed({"message": {"chat": {"id": chat}, "from": {"id": sender}}})
        self.assertTrue(ask(42, 42))
        self.assertFalse(ask(42, 7))
        self.assertFalse(ask(-100, 42))
        self.assertFalse(self.helper.allowed({"callback_query": {"from": {"id": 7}, "message": {"chat": {"id": 42}}}}))

    def test_signal_is_short_bold_and_honest(self) -> None:
        text = tg.signal_text({"kind": "SCALP", "side": "SELL", "price": 3624.82, "stop": 3635.01, "target": 3614.6, "symbol": "XAUUSD",
                               "why": "3.1 ATR above average, often returns. Tested: break-even"})
        self.assertTrue(text.startswith("🔴 <b>SELL 3624.82 · STOP 3635.01</b>"))
        self.assertIn("🛑 <b>STOP AT</b>  <code>3635.01</code>  (10.19 away)", text)
        self.assertIn("🎯 <b>TAKE PROFIT AT</b>  <code>3614.60</code>  (10.22 away)", text)
        self.assertEqual(text.count("<b>"), 3)                                   # headline + STOP AT + TAKE PROFIT AT
        self.assertNotIn("<i>", text)
        self.assertLess(len(re.sub("<[^>]+>", "", text)), 170)
    AUTO = {"type": "signal", "kind": "AUTO", "side": "SELL", "setup": "Breakout", "price": 3648.85, "stop": 3652.75, "target": 3644.95,
            "limit": 3648.2, "lot": 0.08, "risk": 30.48, "conf": 62, "exit": "SMART EXIT", "currency": "USD"}

    OWNER = {"type": "signal", "kind": "AUTO", "side": "SELL", "setup": "FVG retest", "conf": 60, "price": 3721.06, "stop": 3732.4,
             "target": 3709.72, "limit": 3720.5, "lot": 0.02, "risk": 22.68, "exit": "SMART 1:1", "hold": 0, "mins": 15,
             "holdwhy": "the market is BAD now", "secure": 3718.35, "tight": 2.71, "plan_stop": 11.34, "travel": 19.0, "level": -1,
             "why": "outside tested hours", "currency": "USD", "utc": 1796358523}

    def test_signal_is_exactly_the_owner_layout(self) -> None:
        """4 Dec: mobile-first signal card with dividers, bold SL/TP + emojis, and concise footer."""
        self.assertEqual(tg.signal_text(self.OWNER),
                         "🔴 <b>SELL 3721.06 · STOP 3732.40 · LOT 0.02</b>\n"
                         "──────────────────────\n"
                         "🛑 <b>STOP AT</b>  <code>3732.40</code>  (11.34 away)\n"
                         "🎯 <b>TAKE PROFIT AT</b>  <code>3718.35</code>  (2.71 away)\n"
                         "──────────────────────\n"
                         "⚠️ NOT PROVEN: smallest lot only\n"
                         "⛔ BAD MARKET (outside tested hours): 0.02 lot or skip it\n"
                         "💸 Risk: −22.68 USD")
        buy = tg.signal_text({**self.OWNER, "side": "BUY", "stop": 3709.72, "secure": 3723.77, "level": 1})
        self.assertTrue(buy.startswith("🟢 <b>BUY 3721.06 · STOP 3709.72 · LOT 0.02</b>\n──────────────────────"))
        self.assertNotIn("BAD MARKET", buy)
        for gone in ("ENTRY", "Enter now", "No order was opened", "FAST", "DO:", "M5", "<i>"):
            self.assertNotIn(gone, tg.signal_text(self.OWNER))
    def test_auto_entry_is_sent_once_and_never_late(self) -> None:
        self.helper.send_soon = lambda text, *a: self.sent.append(text)
        self.helper.handle({**self.AUTO, "utc": time.time() - 61})
        self.assertEqual(self.sent, [])
        self.helper.handle({**self.AUTO, "utc": time.time()})
        self.helper.handle({**self.AUTO, "utc": time.time()})
        self.assertEqual(len(self.sent), 1)

    def test_market_message_says_what_to_do_and_stays_honest(self) -> None:
        e = {"type": "market", "level": 1, "why": "calm, tested hours", "state": "RANGE", "chance": 28, "price": 3650.0, "trend": "M5+ M15+ H1+", "news": "none", "plan": "Buy near 3642.64"}
        text = tg.market_text(e)
        for part in ("MARKET GOOD", "Open the laptop", "28%", "Buy near 3642.64", "not a signal"):
            self.assertIn(part, text)
        bad = tg.market_text({**e, "level": -1, "why": "fast move", "chance": 8})
        self.assertIn("MARKET BAD", bad)
        self.assertIn("fast move", bad)
        self.assertNotIn("Open the laptop", bad)

    def test_market_and_pause_messages_follow_the_market_switch(self) -> None:
        self.helper.send_soon = lambda text, *a: self.sent.append(text)
        e = {"type": "market", "utc": time.time(), "level": 1, "why": "calm", "state": "RANGE", "chance": 28, "price": 1, "trend": "", "news": "", "plan": ""}
        p = {"type": "pause", "utc": time.time(), "side": "SELL", "minutes": 15}
        self.assertTrue(self.helper.state["market"])
        self.helper.handle(e)
        self.helper.handle(p)
        self.helper.handle({**e, "utc": time.time() - 700})       # old news is no news
        self.assertEqual(len(self.sent), 2)
        self.assertIn("STOP SELL · wait 15 min", self.sent[1])
        self.helper.state["market"] = False
        self.helper.handle(e)
        self.assertEqual(len(self.sent), 2)

    def test_lessons_join_trades_into_ideas_and_count_the_repeat_after_a_loss(self) -> None:
        now = time.time()
        def opened(i, at, side="SELL", risk=30.0, level=1, by="you"):
            return {"type": "open", "id": str(i), "utc": now - at, "side": side, "lots": 0.1, "price": 1, "risk": risk, "equity": 3000, "level": level, "by": by}
        def closed(i, at, net):
            return {"type": "closed", "id": "d" + str(i), "pos": str(i), "utc": now - at, "side": "SELL", "lots": 0.1, "price": 1, "net": net}
        events = [opened(1, 5000, risk=90, level=-1), opened(2, 4990, risk=90, level=-1), closed(1, 4900, -50), closed(2, 4899, -50),
                  opened(3, 4800), closed(3, 4700, -20), opened(4, 1000), closed(4, 900, 15), opened(5, 100)]
        ideas = tg.ideas_of(events)
        self.assertEqual([round(i["net"]) for i in ideas], [-100, -20, 15])      # the open trade is not counted
        self.assertEqual([i["repeat"] for i in ideas], [False, True, False])
        text = tg.lessons_text(ideas, "USD")
        for part in ("3 ideas", "Same side within 15 min of a loss", "Risk above 1.5%", "too few"):
            self.assertIn(part, text)
        self.assertIn("No finished trades", tg.lessons_text([], "USD"))

    def test_stop_check_finds_a_stop_that_was_hit_before_the_move(self) -> None:
        # flat with 1.00 candles, one dip to -4, then up 12: the 1.5 ATR stop is hit, the 5 ATR stop wins
        start = 1796200020 // 60 * 60
        bars = {}
        for i in range(200):
            o = 100.0 if i < 104 else min(112.0, 100.0 + (i - 103))
            bars[start + 60 * i] = (o, o + 0.5, o - (4.0 if i == 103 else 0.5), o)
        event = {"type": "open", "id": "1", "utc": start + 60 * 100 - 5, "side": "BUY", "price": 100.0, "stop": 98.5, "by": "you"}
        check = tg.stop_check([event, {**event, "id": "2"}], bars)
        self.assertEqual(check["n"], 1)                                          # orders within 60 s are one entry
        self.assertEqual((check[1.5]["stopped"], check[1.5]["back"]), (1, 1))
        self.assertEqual((check[5.0]["stopped"], check[5.0]["sum"]), (0, 1.0))
        text = tg.stop_text(check, "USD")
        for part in ("STOP CHECK", "1 entries", "5 ATR", "too few"):
            self.assertIn(part, text)
        self.assertEqual(tg.stop_text(tg.stop_check([], bars), "USD"), "")

    def test_market_message_names_the_balanced_lot(self) -> None:
        e = {"level": 1, "why": "calm", "state": "UP", "chance": 28, "trend": "M5+", "bal_lot": 0.02, "bal_stop": 14.8}
        self.assertIn("lot <b>0.02</b>", tg.market_text(e))
        self.assertIn("14.80", tg.market_text(e))
        self.assertIn("too big", tg.market_text({**e, "bal_lot": 0.0}))

    def test_buy_signal_names_the_lot_and_what_the_stop_costs(self) -> None:
        e = {"kind": "SCALP", "side": "BUY", "price": 3650.0, "stop": 3640.4, "target": 3659.6, "symbol": "XAUUSD", "lot": 0.03,
             "why": "3.1 ATR below average"}
        text = tg.signal_text(e)
        self.assertIn("⭐ BEST SIGNAL", text)
        self.assertIn("LOT 0.03", text)
        self.assertIn("Risk: −28.80 USD", text)                                  # 9.60 x 0.03 x 100
        self.assertIn("too big", tg.signal_text({**e, "lot": 0.0}))
        self.assertNotIn("LOT", tg.signal_text({k: v for k, v in e.items() if k != "lot"}))     # older EA
    def test_old_signals_are_dropped(self) -> None:
        base = {"type": "signal", "kind": "SCALP", "side": "BUY", "price": 1, "stop": 1, "target": 1, "why": "x"}
        with mock.patch.object(self.helper, "log"):
            self.helper.handle({**base, "utc": time.time() - 300})
        self.assertEqual(self.sent, [])
        self.helper.handle({**base, "utc": time.time()})
        time.sleep(0.1)
        self.assertEqual(len(self.sent), 1)

    def test_spammed_orders_become_one_message_and_repeats_are_ignored(self) -> None:
        g = tg.Grouper()
        for n in list(range(7)) + [3, 3]:
            g.add({"type": "closed", "id": str(n), "side": "SELL", "net": 3.0, "lots": 0.1, "price": 1, "what": "x"}, 100.0)
        self.assertEqual(g.ready(101.0), [])
        (group,) = g.ready(103.0)
        self.assertEqual(len(group), 7)
        self.assertIn("CLOSED +21.00 USD", tg.closed_text(group))

    def test_history_is_not_replayed_and_half_lines_wait(self) -> None:
        self._write('{"type":"open"}\r\n')
        self.assertEqual(self.helper.new_events(), [])
        self._write('{"type":"closed"}\r\n', '{"type":"op')
        self.assertEqual([e["type"] for e in self.helper.new_events()], ["closed"])
        self.assertEqual(self.helper.new_events(), [])
        self._write('en"}\n')
        self.assertEqual([e["type"] for e in self.helper.new_events()], ["open"])

    def test_status_today_and_silence(self) -> None:
        s = {"mode": "DEMO", "account": "1234567890", "currency": "USD", "equity": 3100.0, "bid": 3624.1, "ask": 3624.25, "buys": 0, "sells": 7,
             "lots": 0.7, "floating": 23.2, "stop_loss": 210.0, "scalp": "NO TRADE NOW", "scalp_plan": "Buy near 1 <2", "long": "LONG  WAIT",
             "trend": "M5+", "exit": "SMART EXIT", "auto": 1, "limits_off": 1, "connected": 1, "day_trades": 14, "day_wins": 14, "day_net": 101.8,
             "day_pf": 99, "day_win_sum": 101.8, "day_loss_sum": 0.0}
        text = tg.status_text(s, 3)
        for part in ("7 open", "−210.00 USD", "Risk limits are OFF", "&lt;2"):
            self.assertIn(part, text)
        self.assertNotIn("1234567890", text)
        self.assertIn("EA NOT RUNNING", tg.status_text(s, 600))
        self.assertIn("14 trades", tg.today_text(s))

    def test_risk_warning_comes_once_and_ignores_mute(self) -> None:
        s = {"connected": 1, "buys": 0, "sells": 14, "lots": 1.4, "stop_loss": 389.0, "equity": 2800.0, "currency": "USD", "day_trades": 0}
        self.helper.state["mute_until"] = time.time() + 999
        self.helper.state["warnings"] = True
        self.helper.status = lambda: (s, 1)
        self.helper.watch()
        self.helper.watch()
        time.sleep(0.1)
        self.assertEqual(sum("HIGH RISK 14%" in t for t in self.sent), 1)

    def test_get_ready_says_it_is_not_a_signal(self) -> None:
        text = tg.ready_text({"side": "SELL", "trigger": 3629.41, "price": 3627.9, "score": 84})
        self.assertIn("Not a signal yet", text)
        self.helper.handle({"type": "ready", "side": "SELL", "trigger": 1, "price": 1, "score": 84, "utc": time.time() - 300})
        self.assertEqual(self.sent, [])

    def test_watching_update_only_after_silence_and_without_open_trades(self) -> None:
        s = {"connected": 1, "buys": 0, "sells": 0, "lots": 0, "stop_loss": 0, "equity": 3000.0, "currency": "USD", "day_trades": 0, "signal_hours": 1,
             "scalp_plan": "Buy near 1", "scalp_why": "0.6 ATR", "trend": "M5+"}
        self.helper.status = lambda: (s, 1)
        self.helper.state["updates"] = True
        self.helper.state["decide"] = False                    # else the WAIT message comes first
        self.helper.watch()
        self.helper.last_news = time.time() - 1900
        self.helper.watch()
        self.helper.watch()
        time.sleep(0.1)
        self.assertEqual(sum("WATCHING" in t for t in self.sent), 1)
        s["sells"] = 3
        self.helper.last_news = time.time() - 1900
        self.helper.watch()
        time.sleep(0.1)
        self.assertEqual(sum("WATCHING" in t for t in self.sent), 1)

    def test_get_ready_comes_with_the_market_switch(self) -> None:
        event = {"type": "ready", "side": "BUY", "trigger": 3654.23, "price": 3656.27, "score": 81}
        self.helper.status = lambda: ({"bal_stop": 10.0, "level": 1, "why": "calm"}, 1)
        for market, updates, expected in ((True, False, 1), (False, True, 1), (False, False, 0)):
            with self.subTest(market=market, updates=updates):
                self.sent.clear()
                self.helper.state.update(market=market, updates=updates)
                self.helper.handle({**event, "utc": time.time()})
                time.sleep(0.1)
                self.assertEqual(len(self.sent), expected)
        self.helper.state.update(market=True)
        self.helper.handle({**event, "utc": time.time()})
        time.sleep(0.1)
        for part in ("GET READY", "3638.23", "3670.23", "Market GOOD", "Not a signal yet"):     # 8 ATR = 16.00 each way
            self.assertIn(part, self.sent[-1])
        self.helper.status = lambda: (None, 1e9)                                               # no status: still sent
        self.helper.handle({**event, "utc": time.time()})
        time.sleep(0.1)
        self.assertNotIn("Likely stop", self.sent[-1])

    def test_hold_or_fast_label(self) -> None:
        now = time.time()
        fast = {"hold": 0, "holdwhy": "no SELL was worth holding in the tests", "secure": 3650.10, "travel": 14.2}
        label = {"type": "label", "utc": now, "side": "SELL", "price": 3653.2, **fast}
        self.helper.handle(label)
        self.helper.handle({**label, "utc": now - 100})                        # too old to be useful
        time.sleep(0.05)
        self.assertEqual(len(self.sent), 1)
        for part in ("FAST", "SELL", "3650.10", "no SELL was worth", "14.20"):
            self.assertIn(part, self.sent[0])
        auto = {"type": "signal", "kind": "AUTO", "side": "SELL", "setup": "Level", "conf": 60, "price": 3653.2, "stop": 3663.2,
                "target": 3643.2, "limit": 3652.0, "lot": 0.02, "risk": 20.0, "exit": "SMART 1:1", "currency": "USD"}
        self.assertIn("TAKE PROFIT AT</b>  <code>3650.10</code>", tg.signal_text({**auto, **fast}))     # FAST: out at the secure price
        self.assertIn("TAKE PROFIT AT</b>  <code>3643.20</code>", tg.signal_text(auto))                 # an older EA sends no label
        self.assertIn("CAN HOLD A LITTLE", tg.hold_text({**fast, "hold": 1, "mins": 60}))
        clock = lambda minutes: time.strftime("%H:%M", time.localtime(now + minutes * 60))
        self.assertIn(f"JUST ORDER · hold max 15 min, out by {clock(15)}", tg.hold_text({**fast, "utc": now, "mins": 15}))
        self.assertIn(f"hold up to 60 min, until {clock(60)}", tg.hold_text({**fast, "utc": now, "hold": 1, "mins": 60}))

    # ---- v4.60: was the bot wrong, and why ----
    SELL = {"type": "signal", "kind": "AUTO", "utc": 600000, "side": "SELL", "setup": "Breakout", "conf": 60, "price": 100.0, "stop": 110.0,
            "target": 90.0, "limit": 99.0, "lot": 0.02, "risk": 20.0, "exit": "SMART 1:1", "currency": "USD", "hold": 0, "mins": 15, "secure": 97.0,
            "holdwhy": "x", "travel": 10.0, "tf": 2, "level": 0, "stretch": -2.5}

    @staticmethod
    def bars_of(*rows, start=600060):
        return {start + 60 * i: (a, h, l, c) for i, (a, h, l, c) in enumerate(rows)}

    def test_signal_result_follows_the_message(self) -> None:
        up = self.bars_of(*[(100, 101, 99.8, 101)] * 3, (101, 110, 101, 109))
        r = tg.signal_result(self.SELL, up)
        self.assertEqual((r["end"], r["minutes"]), ("stop", 4))
        self.assertAlmostEqual(r["usd"], -20.0)
        self.assertIsNone(tg.signal_result(self.SELL, self.bars_of((100, 101, 99, 100))))              # still running
        good = tg.signal_result(self.SELL, self.bars_of((100, 101, 96.5, 97)))
        self.assertEqual(good["end"], "profit")                                                      # FAST: out at the take-profit price
        self.assertAlmostEqual(good["usd"], 6.0)
        both = tg.signal_result(self.SELL, self.bars_of((100, 110, 96, 100)))
        self.assertEqual(both["end"], "stop")                                                        # unknown order inside a candle counts as lost
        flat = tg.signal_result(self.SELL, self.bars_of(*[(100, 102, 99, 101)] * 14))
        self.assertEqual(flat["end"], "time")
        self.assertLess(flat["usd"], 0)
        gap = self.bars_of(*[(100, 102, 99, 101)] * 14)
        gap.pop(600060 + 300)
        self.assertEqual(tg.signal_result(self.SELL, gap), {})                                        # a missing candle is never guessed

    def test_why_message_names_measured_causes_only(self) -> None:
        r = tg.signal_result(self.SELL, self.bars_of(*[(100, 101, 99.8, 101)] * 3, (101, 110, 101, 109)))
        text = tg.wrong_text(self.SELL, r, "")
        for part in ("SIGNAL WAS WRONG", "SELL", "never went more than", "trend was against", "late"):
            self.assertIn(part, text)
        old = {k: v for k, v in self.SELL.items() if k not in ("tf", "level", "stretch")}
        self.assertNotIn("trend was against", tg.wrong_text(old, r, ""))

    def test_score_of_the_signals(self) -> None:
        bars = self.bars_of(*[(100, 101, 99.8, 101)] * 3, (101, 110, 101, 109))
        line = tg.score_line([self.SELL], bars, "AUTO", "SELL", "USD")
        for part in ("0 of 1", "too few"):
            self.assertIn(part, line)
        self.assertIn("lost so far", tg.score_line([{**self.SELL}] * 25, bars, "AUTO", "SELL", "USD"))
        self.assertEqual(tg.score_line([], bars, "AUTO", "SELL", "USD"), "")
        self.assertEqual(tg.score_line([{k: v for k, v in self.SELL.items() if k not in ("risk", "lot")}], bars, "AUTO", "SELL", "USD"), "")

    def test_why_a_trade_of_the_owner_lost(self) -> None:
        signal = {**self.SELL, "side": "BUY", "price": 3658.75, "stop": 3649.58, "limit": 3659.08, "lot": 0.03, "utc": 600000}
        opens = [{"type": "open", "utc": 600031, "id": str(i), "side": "BUY", "by": "phone", "lots": 0.1, "price": 3660.06, "stop": 3657.39,
                  "risk": 26.7, "equity": 2958.0, "level": 1, "stretch": 2.1, "tf": 1} for i in range(8)]
        closes = [{"type": "closed", "utc": 600210, "id": f"c{i}", "pos": str(i), "side": "BUY", "lots": 0.1, "price": 3657.39, "net": -26.7,
                   "what": "Stop loss hit", "currency": "USD"} for i in range(8)]
        bars = {600240 + 60 * i: (3658.0, 3662.0, 3656.0, 3661.0) for i in range(16)}
        ideas = tg.lost_ideas([signal, *opens, *closes], 600210 + 900)
        self.assertEqual(len(ideas), 1)
        text = tg.lost_text(ideas[0], bars)
        for part in ("−213.60", "0.80", "0.03", "past the limit", "stop was too tight"):
            self.assertIn(part, text)
        self.assertEqual(tg.lost_ideas([signal, *opens, *closes], 600210 + 100), [])                   # wait 15 min, then judge

    def test_fast_signal_shows_the_fast_take_profit(self) -> None:
        text = tg.signal_text({**self.AUTO, "hold": 0, "mins": 15, "holdwhy": "x", "secure": 3646.1, "travel": 9.0, "utc": time.time()})
        self.assertIn("TAKE PROFIT AT</b>  <code>3646.10</code>", text)
        self.assertNotIn("3644.95", text)                                      # one take profit, not two
        self.assertNotIn("Take profit from", text)

    def test_trade_message_gives_the_stop_and_the_total_risk(self) -> None:
        now = time.time()
        label = {"type": "label", "utc": now, "side": "BUY", "price": 3717.42, "stop": 3711.95, "hold": 0, "mins": 15, "holdwhy": "x", "secure": 3721.25, "travel": 9.0}
        self.helper.status = lambda: ({"utc": now + 5, "buys": 7, "sells": 0, "lots": 0.7, "stop_loss": 383.0, "equity": 2800.0, "currency": "USD"}, 1)
        self.helper.handle(label)
        time.sleep(0.1)
        for part in ("YOUR BUY 3717.42 · STOP 3711.95", "0.70 lot", "−383.00", "14%"):
            self.assertIn(part, self.sent[-1])
        self.helper.status = lambda: ({"utc": now + 5, "buys": 0, "sells": 0}, 1)
        self.helper.handle(label)
        time.sleep(0.1)
        self.assertEqual(len(self.sent), 1)                                    # closed again already: nothing to say

    def test_style_shows_win_rate_next_to_the_needed_one(self) -> None:
        events = []
        for k, net in enumerate((10.0, 10.0, 10.0, -60.0)):
            events += [{"type": "open", "utc": 1000 + 300 * k, "id": str(k), "side": "BUY", "by": "phone", "lots": 0.7, "price": 100.0, "risk": 60.0, "equity": 3000},
                       {"type": "closed", "utc": 1000 + (10, 20, 50, 90)[k] + 300 * k, "id": f"c{k}", "pos": str(k), "lots": 0.7, "price": 100.0, "net": net, "what": "x"}]
        text = tg.style_text(events, "USD")
        for part in ("0.70 lot", "3 of 4", "75%", "86%", "+10.00", "−60.00", "too few", "Held 20 s when winning, 90 s when losing"):
            self.assertIn(part, text)
        self.assertEqual(tg.style_text(events[:2], "USD"), "")

    def test_warning_when_signals_are_switched_off(self) -> None:
        s = {"connected": 1, "buys": 0, "sells": 0, "lots": 0, "stop_loss": 0, "equity": 3000.0, "currency": "USD", "day_trades": 0,
             "signal_hours": 1, "auto": 0, "signal_only": 1}
        self.helper.status = lambda: (s, 1)
        self.helper.state["decide"] = False
        def look(later):
            with mock.patch.object(tg.time, "time", return_value=base + later):
                self.helper.watch()
            time.sleep(0.05)
        base = time.time()
        look(0)
        self.assertEqual(self.sent, [])                                        # the owner may be attaching it right now
        look(70)
        look(5000)
        self.assertEqual(len(self.sent), 1)                                    # once, not again and again
        self.assertIn("GET SIGNALS", self.sent[0])
        s["auto"] = 1
        look(5010)
        s["auto"] = 0
        look(5020)
        look(5090)
        self.assertEqual(len(self.sent), 2)                                    # switched off again
        s["signal_hours"] = 0
        self.helper.flags.clear()
        look(6000)
        look(6100)
        self.assertEqual(len(self.sent), 2)                                    # nobody waits outside the hours

    def test_time_is_up(self) -> None:
        now = time.time()
        self.helper.status = lambda: ({"buys": 0, "sells": 7}, 1)
        self.helper.handle({"type": "label", "utc": now - 5, "side": "SELL", "price": 100.0, "hold": 0, "mins": 15, "holdwhy": "x", "secure": 97.0, "travel": 1.0})
        time.sleep(0.05)
        self.helper.time_up(now + 60)
        self.assertEqual(len(self.sent), 1)
        self.helper.time_up(now + 901)
        self.helper.time_up(now + 910)                                                              # only once
        time.sleep(0.05)
        self.assertEqual(len(self.sent), 2)
        self.assertIn("TIME IS UP", self.sent[-1])

    def test_touch_and_answer_messages(self) -> None:
        now = time.time()
        touch = {"type": "touch", "side": "BUY", "trigger": 3654.23, "price": 3654.1, "left": 35}
        cancel = {"type": "cancel", "side": "BUY", "why": "closed 2.82 ATR away, needs 3.0"}
        for e in ({**touch, "utc": now}, {**cancel, "utc": now}, {**touch, "utc": now - 100}, {**cancel, "utc": now - 300}):
            self.helper.handle(e)
            time.sleep(0.05)
        self.assertEqual(len(self.sent), 2)                                    # old ones are dropped
        for part in ("PRICE TOUCHED", "under <b>3654.23</b>", "35 s", "Do not enter yet"):
            self.assertIn(part, self.sent[0])
        for part in ("NO BUY", "2.82"):
            self.assertIn(part, self.sent[1])
        self.helper.state["market"] = False
        self.helper.handle({**touch, "utc": now})
        time.sleep(0.05)
        self.assertEqual(len(self.sent), 2)

    def test_sent_messages_are_logged_by_title_only(self) -> None:
        lines = []
        helper = tg.Helper()
        helper.log, helper.post = lines.append, lambda *a, **k: {}
        helper.send("🟡 <b>GET READY · BUY</b>\nSignal near 1")
        self.assertEqual(lines, ["sent: 🟡 GET READY · BUY · 0.0 s"])

    def test_by_default_no_trade_reports_only_signals(self) -> None:
        now = time.time()
        for e in ({"type": "open", "id": "1", "side": "BUY", "lots": 0.1, "price": 1},
                  {"type": "closed", "id": "2", "side": "BUY", "lots": 0.1, "price": 1, "net": 1.0, "what": "x"},
                  {"type": "locked", "id": "3", "side": "BUY", "money": 1.0}):
            self.helper.handle({**e, "utc": now})
        with mock.patch.object(tg, "GROUP_WAIT", 0):
            self.helper.flush_groups()
        s = {"connected": 0, "buys": 9, "sells": 0, "lots": 1, "stop_loss": 900, "equity": 1000.0, "currency": "USD", "day_trades": 3, "signal_hours": 1}
        self.helper.status = lambda: (s, 1)
        self.helper.last_news = now - 9999
        self.helper.watch()
        time.sleep(0.1)
        self.assertEqual(self.sent, [])
        for kind in ("SCALP", "LONG"):
            for _ in range(3):                       # the same signal again is not repeated
                self.helper.handle({"type": "signal", "kind": kind, "side": "BUY", "price": 1, "stop": 1, "target": 1, "why": "x", "utc": now})
        time.sleep(0.1)
        self.assertEqual(len(self.sent), 2)

    def test_old_settings_are_moved_to_signals_only_once(self) -> None:
        path = Path(self.dir.name, "state.json")
        path.write_text(json.dumps({"offset": 5, "trades": True, "locks": True, "updates": True}))
        helper = tg.Helper()
        self.assertEqual((helper.state["offset"], helper.state["trades"], helper.state["warnings"]), (5, False, False))
        helper.state["trades"] = True
        helper.save()
        self.assertTrue(tg.Helper().state["trades"])


class OnlyTestedClaimsTest(unittest.TestCase):
    def test_grade_line_only_says_what_was_tested(self) -> None:
        self.assertIn("WEAK SIGNAL", tg.signal_text({**HelperTest.AUTO, "setup": "EMA pullback", "side": "BUY"}))
        text = tg.signal_text({**HelperTest.AUTO, "setup": "Liquidity sweep", "side": "BUY"})
        self.assertIn("NOT PROVEN: smallest lot only", text)
        self.assertNotIn("18 months", text)
class M5ViewTest(unittest.TestCase):
    NOW = 1796300100                                             # an M5 candle closes exactly here

    def bars(self, step, newest=0.0):
        out, p = {}, 3700.0
        for i in range(600, 0, -1):
            move = newest if i <= 5 else step
            out[self.NOW - 60 * i] = (p, p + abs(move) + .5, p - abs(move) - .5, p + move)
            p += move
        return out

    def test_agrees_against_and_mixed(self) -> None:
        self.assertEqual(self.NOW % 300, 0)
        up, turn = self.bars(.2, .2), self.bars(.2, -.3)
        self.assertIn("M5 agrees", tg.m5_text("BUY", up, self.NOW + 20))
        self.assertIn("M5 is against it", tg.m5_text("SELL", up, self.NOW + 20))
        self.assertIn("M5 is mixed", tg.m5_text("BUY", turn, self.NOW + 20))
        self.assertIn("trend UP, last candle DOWN -1.50", tg.m5_text("BUY", turn, self.NOW + 20))

    def test_a_running_or_missing_candle_is_never_used(self) -> None:
        bars = self.bars(.2, .2)
        bars[self.NOW] = (9999, 9999, 9999, 9999)                 # the candle that is still running
        self.assertIn("M5 agrees", tg.m5_text("BUY", bars, self.NOW + 70))
        del bars[self.NOW - 60]
        self.assertEqual(tg.m5_text("BUY", bars, self.NOW + 20), "")
        self.assertEqual(tg.m5_text("BUY", {}, self.NOW), "")


class OldPythonTest(unittest.TestCase):
    """3 Dec 20:28: the helper did not start, the Python of macOS is older than the one of the tests."""

    def test_the_python_that_runs_the_helper_can_read_it(self) -> None:
        import pathlib
        import subprocess
        if not pathlib.Path("/usr/bin/python3").exists():
            self.skipTest("no system Python")
        code = "import sys; compile(open(sys.argv[1], encoding='utf-8').read(), 'helper', 'exec')"
        done = subprocess.run(["/usr/bin/python3", "-c", code, tg.__file__], capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)


class LotAndBadMarketFirstTest(unittest.TestCase):
    """v4.80: the 20:17 signal said lot 0.01 and BAD in small letters, 0.70 lot was opened."""

    EVENT = {"side": "BUY", "price": 3768.66, "stop": 3749.35, "target": 3787.97, "lot": 0.01, "level": -1, "why": "candles too wild"}

    def test_headline(self) -> None:
        lines = tg.signal_text(self.EVENT).split("\n")
        self.assertIn("BUY 3768.66 · STOP 3749.35 · LOT 0.01", lines[0])
        bad = [l for l in lines if "BAD MARKET" in l]
        self.assertEqual(len(bad), 1)
        self.assertIn("0.01 lot or skip it", bad[0])

    def test_no_warning_in_a_good_market_and_no_lot_that_is_not_known(self) -> None:
        self.assertNotIn("BAD", tg.signal_text({**self.EVENT, "level": 1}))
        self.assertNotIn("LOT", tg.signal_text({k: v for k, v in self.EVENT.items() if k != "lot"}))


class TightStopLessonTest(unittest.TestCase):
    """v4.80: the newest entries of the owner say how often a near stop was hit; it is told before the order."""

    CHECK = {"n": 96, 1.5: {"stopped": 57, "back": 34, "sum": -18.0}, 3.0: {"stopped": 48, "back": 9, "sum": -8.4},
             5.0: {"stopped": 28, "back": 2, "sum": -5.1}, 8.0: {"stopped": 17, "back": 1, "sum": -6.9}}
    EVENT = {"side": "BUY", "price": 3731.84, "stop": 3720.18, "lot": 0.03, "tight": 3.50, "plan_stop": 11.66, "currency": "USD"}

    def test_numbers_come_from_the_own_entries(self) -> None:
        text = tg.tight_text(self.EVENT, 3.5, self.CHECK, 3000)
        self.assertIn("59%", text)
        self.assertIn("29%", text)
        self.assertIn("96 entries", text)
        self.assertIn("0.02 lot", text)                       # 30 USD / (100 x 11.66) rounded down

    def test_silent_for_a_normal_stop_or_too_few_entries(self) -> None:
        self.assertEqual(tg.tight_text(self.EVENT, 11.66, self.CHECK, 3000), "")
        self.assertEqual(tg.tight_text(self.EVENT, 3.5, {**self.CHECK, "n": 12}, 3000), "")
        self.assertEqual(tg.tight_text(self.EVENT, 3.5, None, 3000), "")
        self.assertEqual(tg.tight_text({"side": "BUY", "price": 1}, 3.5, self.CHECK, 3000), "")

    def test_silent_when_the_near_stop_was_not_worse(self) -> None:
        better = {**self.CHECK, 1.5: {"stopped": 20, "back": 2, "sum": 4.0}}
        self.assertEqual(tg.tight_text(self.EVENT, 3.5, better, 3000), "")

    def test_in_the_label(self) -> None:
        label = {**self.EVENT, "stop": 3728.34, "hold": 0, "mins": 15, "secure": 3735.0, "holdwhy": "x", "travel": 8.0}
        self.assertIn("59%", tg.label_text(label, {"equity": 3000, "lots": 0.7, "stop_loss": 245, "currency": "USD"}, self.CHECK))


NOON = 1_800_000_000


class CoachTest(unittest.TestCase):
    """BUY at 4000, stop 3990, take profit 4010, not above 4001, 15 minutes."""
    BUY = {"type": "signal", "kind": "SCALP", "side": "BUY", "price": 4000.0, "stop": 3990.0, "target": 4010.0, "limit": 4001.0, "lot": 0.02,
           "mins": 15, "utc": NOON}
    SELL = {**BUY, "side": "SELL", "stop": 4010.0, "target": 3990.0, "limit": 3999.0}

    def setUp(self) -> None:
        self.coach, self.now = tg.Coach(), NOON
        self.s = {"utc": NOON, "connected": 1, "bid": 4000.0, "ask": 4000.2, "buys": 0, "sells": 0, "lots": 0.0, "floating": 0.0,
                  "day_trades": 5, "day_net": -10.0, "currency": "USD", "why": "calm", "level": 1, "scalp_plan": "Buy near 3995"}
        self.look()

    def look(self, seconds=5, **change):
        self.now += seconds
        bid = change.get("bid", self.s["bid"] + (0.01 if self.s["bid"] % 1 < 0.5 else -0.01))
        self.s.update({"utc": self.now, "bid": bid, "ask": bid + 0.2, **change})
        step = self.coach.step(self.s, 1, {}, self.now)
        return step[0] if step else ""

    def go(self, event=None):
        return self.coach.start(event or self.BUY, self.s, NOON + 5)

    def trade(self, money, side="buys", count=1):
        """One finished trade, seen in two status files."""
        self.look(**{side: 1, "lots": 0.02, "floating": money})
        first = self.look(**{side: 0, "lots": 0.0, "floating": 0.0, "day_trades": self.s["day_trades"] + count, "day_net": self.s["day_net"] + money})
        return first or self.look()

    def test_signal_says_what_to_do(self) -> None:
        text = self.go()
        for part in ("DO: BUY once with 0.02 lot", "4010.00", "BUY AGAIN or STOP BUY"):
            self.assertIn(part, text)

    def test_again_once_after_a_profit_then_stop(self) -> None:
        self.go()
        text = self.trade(4.0)
        for part in ("BUY AGAIN OK · LOT 0.02", "4001.00", "3990.00", "4010.00", "last one"):
            self.assertIn(part, text)
        self.assertEqual(self.look(), "")
        text = self.trade(3.0)
        self.assertIn("STOP BUY", text)
        self.assertIn("2 trades", text)
        self.assertIsNone(self.coach.plan)
        self.assertEqual(self.trade(3.0), "")                                   # no plan, no AGAIN

    def test_a_trade_too_quick_to_be_seen_open_still_counts(self) -> None:
        self.go()
        self.look(day_trades=6, day_net=-6.0)
        self.assertIn("BUY AGAIN OK", self.look())

    def test_loss_is_stop(self) -> None:
        self.go()
        text = self.trade(-5.0)
        self.assertIn("STOP BUY", text)
        self.assertIn("−5.00 USD", text)
        self.assertNotIn("AGAIN", text)

    def test_past_the_limit_is_do_not_add_then_again_once_when_it_comes_back(self) -> None:
        self.go()
        self.look(bid=4003.0)
        text = self.trade(4.0)
        self.assertIn("DO NOT BUY MORE NOW", text)
        self.assertEqual(self.look(bid=4002.5), "")
        self.assertIn("BUY AGAIN OK", self.look(bid=4000.5))
        self.assertEqual(self.look(bid=4000.6), "")

    def test_half_closed_burst_is_not_a_finished_trade(self) -> None:
        self.go()
        self.look(buys=3, lots=0.06)
        self.assertEqual(self.look(buys=1, day_trades=7, day_net=-2.0), "")
        self.assertEqual(self.look(), "")
        self.assertEqual(self.look(buys=0, lots=0.0, day_trades=8, day_net=-1.0), "")
        self.assertEqual(self.look(day_trades=9, day_net=0.0), "")              # the history was still filling
        self.assertIn("BUY AGAIN OK", self.look())

    def test_every_reason_to_stop(self) -> None:
        for change, part in (({"bid": 3989.9}, "stop price"), ({"bid": 4010.0}, "take profit price"), ({"bid": 3994.9}, "half of the way"),
                             ({"why": "big news near"}, "news"), ({"connected": 0}, "No new prices"), ({"seconds": 900}, "time of this signal")):
            with self.subTest(part):
                self.setUp()
                self.go()
                text = self.look(**change)
                self.assertIn("STOP BUY", text)
                self.assertIn(part, text)
                self.assertIn("WAIT", text)
                self.assertEqual(self.look(), "")                               # said once

    def test_old_status_or_a_frozen_price_is_stop(self) -> None:
        self.go()
        self.assertIn("No new prices", self.coach.step(self.s, 61, {}, self.now + 61)[0])
        self.setUp()
        self.go()
        frozen = self.s["bid"]
        texts = [self.look(bid=frozen) for _ in range(20)]
        self.assertEqual(sum("No new prices" in t for t in texts), 1)
        self.assertIsNone(self.coach.step(None, 1e9, {}, self.now))

    def test_profit_too_late_for_another_trade(self) -> None:
        self.go()
        self.look(seconds=730)
        self.assertIn("no time left", self.trade(4.0))

    def test_open_trades_take_profit_and_keep_the_stop(self) -> None:
        self.go()
        self.look(buys=2, lots=0.04, floating=40.0)
        text = self.look(bid=4010.1)
        self.assertIn("TAKE PROFIT NOW, then STOP BUY", text)
        self.assertIn("0.04 lot", text)
        self.assertIn("Close it now", text)
        self.setUp()
        self.go()
        self.look(buys=1, lots=0.02, floating=-10.0)
        text = self.look(bid=3994.0)
        self.assertIn("Do not add. Its stop stays", text)
        self.assertNotIn("Close it now", text)

    def test_sell_is_the_mirror(self) -> None:
        self.assertIn("DO: SELL once", self.go(self.SELL))
        self.assertIn("SELL AGAIN OK", self.trade(4.0, "sells"))
        self.assertIn("not below <b>3999.00", self.coach.now_text(self.s, 1, {}, self.now))
        self.assertIn("half of the way", self.look(bid=4005.0))
        self.setUp()
        self.go(self.SELL)
        self.assertIn("take profit price", self.look(bid=3989.7))               # a SELL is closed at ASK

    def test_other_side_and_older_trades_do_not_count(self) -> None:
        self.go()
        self.assertEqual(self.trade(4.0, "sells"), "")
        self.assertEqual(self.coach.plan["rounds"], 0)
        self.setUp()
        self.look(buys=1, lots=0.02)
        self.go()                                                               # the open trade is older than the signal
        self.assertEqual(self.trade(-9.0), "")
        self.assertIn("BUY AGAIN OK", self.trade(4.0))

    def test_signal_inside_the_pause_is_not_a_go(self) -> None:
        self.go()
        self.coach.pause({"side": "BUY", "utc": NOON, "minutes": 15})
        self.assertIsNone(self.coach.plan)
        text = self.go()
        self.assertIn("STOP BUY is on until", text)
        self.assertNotIn("DO: BUY", text)
        self.assertIsNone(self.coach.plan)
        self.assertIn("DO: SELL", self.go(self.SELL))                           # the other side is free

    def test_lot_too_big_is_skip_not_do(self) -> None:
        text = self.go({**self.BUY, "lot": 0.0})
        self.assertIn("DO: SKIP this one, no BUY", text)
        self.assertIn("−10.00 USD", text)
        self.assertNotIn("BUY once", text)
        self.assertIsNone(self.coach.plan)

    def test_other_signal_ends_the_first_plan(self) -> None:
        self.go()
        self.assertIn("The BUY plan is over", self.go(self.SELL))
        self.assertEqual(self.coach.plan["side"], "SELL")

    def test_new_day_starts_a_new_count(self) -> None:
        self.go()
        self.assertEqual(self.look(day_trades=0, day_net=0.0), "")
        self.assertEqual(self.look(), "")
        self.assertIn("BUY AGAIN OK", self.trade(2.0))

    def test_now_always_answers(self) -> None:
        text = self.coach.now_text(self.s, 1, {}, self.now)
        self.assertIn("WAIT · no BUY, no SELL now", text)
        self.assertIn("Buy near 3995", text)
        self.go()
        self.assertIn("BUY is OK", self.coach.now_text(self.s, 1, {}, self.now))
        self.look(bid=4002.0)
        self.assertIn("Do not BUY now", self.coach.now_text(self.s, 1, {}, self.now))
        self.look(buys=1, lots=0.02)
        self.assertIn("Do not add", self.coach.now_text(self.s, 1, {}, self.now))
        self.assertIn("NO PRICES", self.coach.now_text(self.s, 300, {}, self.now))
        self.assertIn("NO PRICES", self.coach.now_text(None, 1e9, {}, self.now))


class DecisionsInTheHelperTest(unittest.TestCase):
    _write = HelperTest._write

    def setUp(self) -> None:
        HelperTest.setUp(self)
        self.helper.send_soon = lambda text, *a: self.sent.append((text, a))
        self.s = {"utc": time.time(), "connected": 1, "bid": 4000.0, "ask": 4000.2, "buys": 0, "sells": 0, "lots": 0.0, "floating": 0.0, "stop_loss": 0,
                  "equity": 3000.0, "day_trades": 0, "day_net": 0.0, "currency": "USD", "why": "calm", "level": 1, "scalp_plan": "Buy near 3995",
                  "signal_hours": 1, "auto": 1}
        self.event = {**CoachTest.BUY, "utc": time.time(), "why": "x", "symbol": "XAUUSD"}

    def test_plan_survives_a_restart_and_a_pause_ends_it(self) -> None:
        self.helper.status = lambda: (self.s, 1)
        self.helper.handle(self.event)
        self.assertNotIn("DO:", self.sent[0][0])                                   # the signal is only the signal
        self.assertEqual(self.helper.coach.plan["side"], "BUY")                    # the coach still follows it
        self.assertEqual(tg.Helper().coach.plan["side"], "BUY")
        pause = {"type": "pause", "utc": time.time(), "side": "BUY", "minutes": 15}
        self._write(json.dumps(pause) + "\n")
        self.helper.handle(pause)
        self.assertIn("STOP BUY", self.sent[1][0])
        again = tg.Helper()
        self.assertIsNone(again.coach.plan)
        self.assertGreater(again.coach.paused["BUY"], time.time())

    def test_switched_off_or_long_has_no_plan(self) -> None:
        self.helper.status = lambda: (self.s, 1)
        self.assertEqual(self.helper.plan({**self.event, "kind": "LONG"}, time.time()), "")
        self.helper.state["decide"] = False
        self.assertEqual(self.helper.plan(self.event, time.time()), "")

    def test_a_broken_plan_never_costs_the_signal_or_the_warnings(self) -> None:
        self.helper.status = lambda: (self.s, 1)
        self.helper.coach.start = self.helper.coach.step = mock.Mock(side_effect=KeyError("x"))
        self.helper.handle(self.event)
        self.assertIn("BUY 4000.00", self.sent[0][0])
        self.s["stop_loss"] = 900.0
        self.helper.state["warnings"] = True
        self.helper.watch()
        self.assertTrue(any("HIGH RISK" in t for t, _ in self.sent))

    def test_quiet_wait_message_once_and_only_in_signal_hours(self) -> None:
        self.helper.status = lambda: (self.s, 1)
        self.helper.last_news = time.time() - 700
        self.s["signal_hours"] = 0
        self.helper.watch()
        self.assertEqual(self.sent, [])
        self.s["signal_hours"] = 1
        self.helper.watch()
        self.helper.watch()
        self.assertEqual(len(self.sent), 1)
        text, (age, keyboard, silent) = self.sent[0]
        self.assertIn("WAIT", text)
        self.assertTrue(silent)


class FitAndGradeTest(unittest.TestCase):
    """The real SCALP BUY of 3 Dec 21:10: stop 33.53 away, lot 0.00."""
    HOT = {"type": "signal", "kind": "SCALP", "side": "BUY", "price": 3738.91, "stop": 3705.38, "target": 3772.44, "lot": 0.0, "hold": 0, "mins": 15,
           "secure": 3745.25, "tight": 6.34, "plan_stop": 20.96, "utc": NOON, "holdwhy": "the market is BAD now", "travel": 36.13, "why": "3.0 ATR below average"}

    def test_the_smaller_stop_fits_one_percent(self) -> None:
        e = tg.fit(self.HOT, 2483.65)
        self.assertEqual((e["stop"], e["target"], e["lot"]), (3717.95, 3759.87, 0.01))
        self.assertLessEqual(e["risk"], 24.84)
        self.assertGreaterEqual(e["target"] - e["price"], e["price"] - e["stop"] - 1e-6)      # never nearer than 1:1
        text = tg.signal_text(e)
        for part in ("BUY 3738.91 · STOP 3717.95 · LOT 0.01", "BEST SIGNAL", "Risk: −20.96 USD"):
            self.assertIn(part, text)
        self.assertNotIn("too big", text)
        self.assertIn("DO: BUY once with 0.01 lot", tg.Coach().start(e, None, NOON))

    def test_never_more_than_one_percent(self) -> None:
        for equity in (500.0, 2095.0, 2096.0, 5000.0, 10000.0):
            e = tg.fit(self.HOT, equity)
            self.assertLessEqual(e["lot"] * 100 * 20.96, 0.01 * equity + 1e-9)
        self.assertEqual(tg.fit(self.HOT, 2095.0)["stop"], 3705.38)                           # still SKIP
        self.assertEqual(tg.fit(self.HOT, 2096.0)["lot"], 0.01)

    def test_nothing_else_is_changed(self) -> None:
        for change in ({"lot": 0.02}, {"side": "SELL"}, {"kind": "AUTO"}, {"kind": "LONG"}, {"plan_stop": 40.0}, {"plan_stop": 0}):
            e = {**self.HOT, **change}
            self.assertIs(tg.fit(e, 10000.0), e)
        old = {k: v for k, v in self.HOT.items() if k != "lot"}
        self.assertIs(tg.fit(old, 10000.0), old)
        self.assertIs(tg.fit(self.HOT, 0), self.HOT)

    def test_label_claims_only_what_was_tested(self) -> None:
        auto = {"kind": "AUTO", "side": "BUY", "setup": "Breakout"}
        self.assertIn("WEAK", tg.grade_text(auto))
        self.assertIn("NOT PROVEN", tg.grade_text({**auto, "setup": "FVG retest"}))
        self.assertIn("NOT PROVEN", tg.grade_text({**auto, "side": "SELL"}))
        self.assertEqual(tg.grade_text({"kind": "SCALP", "side": "SELL"}), "")
        self.assertEqual(tg.grade_text({"kind": "LONG", "side": "BUY"}), "")


class OpenLineTest(unittest.TestCase):
    def setUp(self) -> None:
        self.made, self.plan = [], []
        self.helper = object.__new__(tg.Helper)
        self.helper.token, self.helper.line, self.helper.line_lock = "1:test", None, threading.Lock()
        self.helper.api = mock.Mock(return_value="api")
        test = self

        class Line:
            def __init__(self, host, timeout):
                test.made.append(host)

            def request(self, *a):
                self.step = test.plan.pop(0) if test.plan else 200
                if isinstance(self.step, Exception):
                    raise self.step

            def getresponse(self):
                body = json.dumps({"result": "ok"} if self.step == 200 else {"parameters": {"retry_after": 7}}).encode()
                return mock.Mock(status=self.step, reason="x", headers={}, read=lambda: body)

            def close(self):
                pass
        patcher = mock.patch.object(tg.http.client, "HTTPSConnection", Line)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_one_line_for_many_messages(self) -> None:
        self.assertEqual([self.helper.post("sendMessage", {}) for _ in range(3)], ["ok"] * 3)
        self.assertEqual(self.made, ["api.telegram.org"])

    def test_a_line_closed_by_the_server_is_opened_again_at_once(self) -> None:
        self.helper.post("getMe", {})
        self.plan = [ConnectionResetError()]
        self.assertEqual(self.helper.post("sendMessage", {}), "ok")
        self.assertEqual(len(self.made), 2)

    def test_no_internet_and_a_timeout_go_back_to_send(self) -> None:
        self.plan = [OSError("no route")]
        self.assertRaises(OSError, self.helper.post, "sendMessage", {})
        self.assertIsNone(self.helper.line)
        self.helper.post("getMe", {})
        self.plan = [tg.socket.timeout()]                                                   # it may have arrived: send() decides
        self.assertRaises(OSError, self.helper.post, "sendMessage", {})
        self.assertFalse(self.helper.line_lock.locked())
        self.assertEqual(self.helper.post("sendMessage", {}), "ok")

    def test_busy_line_does_not_hold_a_message(self) -> None:
        with self.helper.line_lock:
            self.assertEqual(self.helper.post("sendMessage", {}), "api")

    def test_errors_look_like_before_and_never_show_the_token(self) -> None:
        self.plan = [429]
        with self.assertRaises(tg.urllib.error.HTTPError) as caught:
            self.helper.post("sendMessage", {})
        self.assertEqual(caught.exception.code, 429)
        self.assertIn(b"retry_after", caught.exception.read())
        self.assertNotIn("1:test", str(caught.exception) + str(caught.exception.url))


if __name__ == "__main__":
    unittest.main()


class HalfStopLessonTest(unittest.TestCase):
    """4 Dec lesson: FAST take 0.25-0.38 of the stop, 12 of 20 won, about 0 in total. lesson4dec.py: half the stop, same take,
    same lot = same average, half the worst loss."""

    E = {**HelperTest.OWNER, "utc": tg.HALF_SINCE + 60}

    def test_half_the_stop_same_take_same_lot(self) -> None:
        e = tg.half_stop(self.E)
        self.assertEqual((e["stop"], e["secure"], e["lot"], e["risk"]), (3726.73, 3718.35, 0.02, 11.34))
        buy = tg.half_stop({**self.E, "side": "BUY", "stop": 3709.72, "secure": 3723.77})
        self.assertEqual(buy["stop"], 3715.39)
        self.assertIs(tg.half_stop(e), e)                                         # once only
        text = tg.signal_text(e)
        for part in ("STOP 3726.73 · LOT 0.02", "STOP AT</b>  <code>3726.73</code>  (5.67 away)", "(2.71 away)", "Risk: −11.34 USD"):
            self.assertIn(part, text)

    def test_only_where_it_was_tested(self) -> None:
        for change in ({"utc": tg.HALF_SINCE - 1}, {"kind": "SCALP"}, {"kind": "LONG"}, {"hold": 1}, {"secure": 3716.0}):
            e = {**self.E, **change}
            self.assertIs(tg.half_stop(e), e, change)                            # take 5.06 of 11.34 is more than 0.4
        old = {k: v for k, v in self.E.items() if k not in ("hold", "secure")}
        self.assertIs(tg.half_stop(old), old)                                     # an older EA sends no FAST label

    def test_message_scores_and_plan_use_the_same_stop(self) -> None:
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        Path(d.name, "config.json").write_text(json.dumps({"token": "1:test", "chat_id": 42}))
        now = time.time()
        e = {**self.E, "utc": now}
        Path(d.name, "jj_events.jsonl").write_text(json.dumps(e) + "\n")
        with mock.patch.object(tg, "WORK", d.name), mock.patch.object(tg, "FILES", d.name):
            helper = tg.Helper()
            sent = []
            helper.send_soon = lambda text, *a: sent.append(text)
            helper.status = lambda: ({"equity": 2483.65}, 1)
            helper.handle(e)
            self.assertEqual(sent, [tg.signal_text(tg.half_stop(e))])           # only the signal, nothing added
            self.assertEqual(helper.coach.plan["stop"], 3726.73)
            self.assertEqual(helper.recent()[0]["stop"], 3726.73)
