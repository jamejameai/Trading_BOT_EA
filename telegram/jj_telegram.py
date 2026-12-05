#!/usr/bin/env python3
"""JJ Telegram helper: reads the EA's event files and sends short messages to ONE chat.

- Read-only towards trading: there is no code path to the terminal, so no message can place or close a trade.
- Token and chat id live in ~/.jj-ea-work/telegram/config.json (mode 600), never in the repository or the log.
- Commands are answered only in the configured private chat; everyone else is ignored silently.
- Old signals are dropped: a scalp signal that is minutes late is worse than none.
"""
import datetime as dt
import fcntl
import html
import http.client
import io
import json
import math
import re
import statistics
import os
import socket
import sys
import threading
import time
import urllib.error
import urllib.request

HOME = os.path.expanduser("~")
WORK = os.environ.get("JJ_TG_WORK", os.path.join(HOME, ".jj-ea-work/telegram"))
FILES = os.environ.get("JJ_TG_FILES", os.path.join(
    HOME, "Library/Application Support/net.metaquotes.wine.metatrader5/drive_c/Program Files/MetaTrader 5/MQL5/Files"))
SIGNAL_MAX_AGE = 90        # seconds; later signals are not sent
AUTO_MAX_AGE = 60          # an auto entry is old sooner
SAME_SIGNAL = {"SCALP": 300, "LONG": 3600, "AUTO": 60}   # seconds before the same side is announced again
PROFILE = 2                # 2 = signals only (owner's choice, 2 Dec 2026)
SWITCHES = (("signals", "Signals"), ("market", "Market"), ("trades", "Trades"), ("locks", "Locks"), ("updates", "Updates"), ("warnings", "Warnings"), ("decide", "Decisions"))
GROUP_WAIT = 2.5           # collect spammed orders this long after the last one
GROUP_MAX = 8.0
EA_SILENT = 120            # no status file update for this long = EA or MT5 stopped
RISK_ALERT = 5.0           # % of equity lost if every open stop is hit
SUMMARY_HOUR = 23
MARKET_MAX_AGE = 600
REPEAT_SECONDS = 900       # same side again this soon after a losing idea
LESSON_DAYS = 7
STOPS = (1.5, 3.0, 5.0, 8.0)   # stop sizes in M1 ATR that the stop check compares, target the same distance
SPREAD = 0.15              # normal spread of this demo account, to judge SELL signals
FEW = 20                   # fewer ideas than this prove nothing
WATCH_EVERY = 1800         # quiet update when nothing happened for this long
HALF_SINCE = 1796359800  # 4 Dec 2026 11:50 local: FAST signals from here on get the half stop (half_stop)
HALF_TAKE_MAX = 0.4        # lesson4dec.py tested a take of about 0.3 of the stop
ROUNDS = 2                 # again.py: trade 2 after a profit was about as good as trade 1, from trade 3 on it was worse
AGAIN_LEFT = 180           # seconds a plan must still have for another entry
NO_PRICE = 60              # no new price for this long: nobody should trade
KEEP_WARM = 25             # seconds between two calls that keep the sending line open
WAIT_EVERY = 600           # quiet WAIT message inside the signal hours
BUTTONS = {"inline_keyboard": [[{"text": "Status", "callback_data": "status"},
                                {"text": "Market", "callback_data": "market"},
                                {"text": "Today", "callback_data": "today"},
                                {"text": "Alerts", "callback_data": "alerts"}]]}


def money(value, currency="USD"):
    sign = "+" if value > 0 else ("−" if value < 0 else "")
    return f"{sign}{abs(value):,.2f} {currency}"


def esc(value):
    return html.escape(str(value), quote=False)


def price(value):
    return f"{float(value):.2f}"


# ---- message texts (pure functions, tested) --------------------------------------------------

def hold_text(e, signal=False):
    """HOLD A LITTLE or FAST. Tested: only a BUY in a deep dip was worth holding; FAST wins more often but smaller."""
    if "hold" not in e:
        return ""
    mins = int(e.get("mins", 60 if e["hold"] else 15))
    until = f" {time.strftime('%H:%M', time.localtime(e['utc'] + 60 * mins))}" if "utc" in e else ""
    do = (f"⏳ <b>CAN HOLD A LITTLE · hold up to {mins} min{', until' + until if until else ''}</b>\nPhone order. Stop moves into profit from <b>{price(e['secure'])}</b>" if e["hold"] else
          f"⚡ <b>FAST · JUST ORDER · hold max {mins} min{', out by' + until if until else ''}</b>" +
          ("" if signal else f"\nTake profit from <b>{price(e['secure'])}</b>, do not wait for more"))
    travel = f"\nExpected move next hour (high to low) <b>{e['travel']:.2f}</b>" if e.get("travel", 0) > 0 else ""
    return f"{do}\n{esc(e['holdwhy'])}{travel}\n"


def fit(e, equity):
    """SCALP BUY in a hot market: the wide stop is too big for 1% even with 0.01 lot. The plan stop is the one the EA gives a small phone order anyway.
    scalpstop.py: with that stop the average stayed above zero in both halves (hot market: few signals, weak proof)."""
    if e.get("kind") != "SCALP" or e.get("side") != "BUY" or e.get("lot", 1) > 0 or not e.get("plan_stop") or not equity:
        return e
    stop = e["plan_stop"]
    lot = math.floor(equity / 100 / stop + 1e-9) / 100                 # 1% of the equity, 0.01 lot = 1 USD for each 1.00 in price
    if lot < 0.01 or stop >= abs(e["price"] - e["stop"]):
        return e
    return {**e, "stop": round(e["price"] - stop, 2), "target": round(e["price"] + stop, 2), "lot": lot, "risk": 100 * lot * stop, "small": 1}


def half_stop(e):
    """Lesson of 4 Dec: 20 real FAST signals won 12 times but made about 0, because the take profit was only 0.25-0.38 of a stop
    that was hit twice; the losses came from the 15-min time-out. Gold lab lesson4dec.py (18 months, AUTO setup copies + random
    minutes as control): half the stop, same take-profit price, same lot = the same average in both halves, worst loss halved
    (-1.00 -> -0.51), no cost on random minutes either. So the money at risk halves for the same expected result.
    Only AUTO FAST signals with a take of at most 0.4 of the stop (what was tested); signals sent before HALF_SINCE stay as sent."""
    if (e.get("kind") != "AUTO" or e.get("hold") != 0 or "secure" not in e or e.get("half")
            or e.get("utc", HALF_SINCE) < HALF_SINCE):
        return e
    size, take = abs(e["price"] - e["stop"]), abs(e["secure"] - e["price"])
    if size <= 0 or take > HALF_TAKE_MAX * size:
        return e
    side = 1 if e["side"] == "BUY" else -1
    out = {**e, "stop": round(e["price"] - side * size / 2, 2), "half": 1}
    if "risk" in e:
        out["risk"] = round(e["risk"] / 2, 2)
    return out


def grade_text(e):
    """How good this kind of signal was in the tests: one plain line, empty when there is nothing to say."""
    if e.get("kind") == "SCALP" and e["side"] == "BUY":
        return "⭐ BEST SIGNAL: the only kind with a small edge in tests"
    if e.get("kind") == "AUTO":
        if e.get("setup") in ("EMA pullback", "Breakout") and e["side"] == "BUY":
            return "⚠️ WEAK SIGNAL: lost a little in tests, smallest lot only"
        return "⚠️ NOT PROVEN: smallest lot only"
    return ""


def signal_text(e):
    """Mobile-first signal card: lock-screen header, bold SL/TP with tap-to-copy numbers, concise footer.
    <code> = one tap copies the number on the phone."""
    take = e["secure"] if e.get("hold") == 0 and "secure" in e else e["target"]
    lot = e.get("lot")
    has_lot = lot is not None and lot > 0
    size = abs(e["price"] - e["stop"])
    rule = "──────────────────────"
    lines = [
        f"{'🟢' if e['side'] == 'BUY' else '🔴'} <b>{esc(e['side'])} {price(e['price'])} · STOP {price(e['stop'])}"
        + (f" · LOT {lot:.2f}" if has_lot else "") + "</b>",
        rule,
        f"🛑 <b>STOP AT</b>  <code>{price(e['stop'])}</code>  ({size:.2f} away)",
        f"🎯 <b>TAKE PROFIT AT</b>  <code>{price(take)}</code>  ({abs(e['price'] - take):.2f} away)",
        rule,
    ]
    if grade_text(e):
        lines.append(grade_text(e))
    if e.get("level", 0) < 0 and has_lot:
        lines.append(f"⛔ BAD MARKET ({esc(e.get('why', ''))}): {lot:.2f} lot or skip it")
    if has_lot:
        risk = e["risk"] if "risk" in e else 100 * lot * size                  # 0.01 lot = 1 USD for each 1.00 in price
        lines.append(f"💸 Risk: {money(-risk, esc(e.get('currency', 'USD')))}")
    elif lot is not None:
        lines.append("⛔ Lot too big for 1% risk now — skip it")
    return "\n".join(lines)


def tight_text(e, away, check, equity):
    """What a stop this near did to the owner's own last entries. Only when it is near, proven worse and not a few trades."""
    near, normal = STOPS[0], STOPS[2]
    if not check or check["n"] < FEW or not e.get("tight") or e.get("plan_stop", 0) <= 0 or away > 1.4 * e["tight"]:
        return ""
    n, a, b = check["n"], check[near], check[normal]
    if not a["stopped"] or a["sum"] >= b["sum"] or a["stopped"] <= b["stopped"]:
        return ""
    lot = math.floor(equity / (100 * e["plan_stop"])) / 100 if equity else 0              # 1% of the account, like the bot
    return (f"\n\n⚠️ <b>This stop is too near.</b> On your last {n} entries a {near:g} ATR stop was hit {100 * a['stopped'] / n:.0f}% of the time "
            f"({100 * a['back'] / a['stopped']:.0f}% of those came back after). The normal stop: {100 * b['stopped'] / n:.0f}%"
            + (f"\nAbout <b>{lot:.2f} lot</b> gets the normal stop" if lot >= 0.01 else ""))


def m5_text(side, bars, now):
    """What M5 shows, from the closed M1 candles. Information only: 100 M5 rules were tested, none had a clear edge."""
    groups = {}
    for t in range(int(now) // 300 * 300 - 300 * 120, int(now) // 300 * 300, 60):
        if t in bars:
            groups.setdefault(t // 300, []).append(bars[t])
    if len(groups) < 60 or len(groups.get(int(now) // 300 - 1, [])) < 5:      # the newest closed M5 candle must be complete
        return ""
    candles = [(g[0][0], max(b[1] for b in g), min(b[2] for b in g), g[-1][3]) for _, g in sorted(groups.items())]
    fast = slow = candles[0][3]
    for c in candles:
        fast, slow = fast + (c[3] - fast) * 2 / 9, slow + (c[3] - slow) * 2 / 22
    atr = sum(max(c[1], p[3]) - min(c[2], p[3]) for p, c in zip(candles[-15:], candles[-14:])) / 14
    if atr <= 0:
        return ""
    want, trend, move = 1 if side == "BUY" else -1, 1 if fast > slow else -1, candles[-1][3] - candles[-1][0]
    last = 0 if abs(move) < 0.1 * atr else 1 if move > 0 else -1
    agree = "✅ M5 agrees" if trend == want and last == want else "⛔ M5 is against it" if trend == -want and last == -want else "⚠️ M5 is mixed"
    return (f"\n\n<b>{agree}</b>: trend {'UP' if trend > 0 else 'DOWN'}, last candle {('FLAT', 'UP', 'DOWN')[last]} {move:+.2f}, "
            f"average {price(slow)}\n<i>To look at, not a win chance</i>")


def label_text(e, status=None, check=None):
    """For the owner's own trade, right after it opened."""
    head = f"<b>YOUR {esc(e['side'])} {price(e['price'])}" + (f" · STOP {price(e['stop'])}</b>\n" if "stop" in e else "</b>\n")
    if status and status.get("stop_loss", 0) > 0 and status.get("equity", 0) > 0:
        head += (f"{status['lots']:.2f} lot open. If every stop is hit <b>{money(-status['stop_loss'], esc(status.get('currency', 'USD')))}</b> "
                 f"({100 * status['stop_loss'] / status['equity']:.0f}% of the account)\n")
    tight = tight_text(e, abs(e["price"] - e["stop"]), check, (status or {}).get("equity", 0)) if "stop" in e else ""
    return f"{head}\n{hold_text(e)}\n<i>In tests about half of the trades that were in profit came back to the entry.</i>{tight}"


def ready_text(e, status=None):
    s, plan = status or {}, ""
    if s.get("bal_stop", 0) > 0:
        away = s["bal_stop"] * 8 / 5 * (1 if e["side"] == "BUY" else -1)      # bal_stop = 5 ATR, the SCALP plan uses 8 ATR each way
        plan = f"Likely stop <b>{price(e['trigger'] - away)}</b>, target <b>{price(e['trigger'] + away)}</b>\n"
    if "level" in s:
        plan += f"Market {'GOOD' if s['level'] > 0 else 'CAREFUL' if s['level'] == 0 else 'BAD'} · {esc(s.get('why', ''))}\n"
    return (f"🟡 <b>GET READY · {esc(e['side'])}</b>\nSignal near <b>{price(e['trigger'])}</b>\nNow {price(e['price'])} · {e['score']:.0f}% there\n{plan}\n"
            "<i>Not a signal yet. About half become one. You get YES (the signal with exact price, stop and lot) or NO within about 10 minutes.</i>")


def touch_text(e):
    return (f"🟠 <b>PRICE TOUCHED · {esc(e['side'])}</b>\nThe candle must close {'under' if e['side'] == 'BUY' else 'over'} <b>{price(e['trigger'])}</b>\n"
            f"Answer in {e['left']:.0f} s: YES or NO\n\n<i>Do not enter yet. Entering on the touch lost a little in 18 months of tests.</i>")


def cancel_text(e):
    return f"⚪ <b>NO {esc(e['side'])}</b>\n{esc(e['why'])}\n\n<i>Do not enter. If that changes, the signal message comes by itself.</i>"


def market_text(e):
    """When to sit at the laptop. Numbers from 18 months of M1 gold."""
    level = e["level"]
    head = ("🟢 <b>MARKET GOOD</b>" if level > 0 else "🟡 <b>MARKET CAREFUL</b>" if level == 0 else "🔴 <b>MARKET BAD</b>") + f" · {esc(e['why'])}"
    todo = ("<b>Open the laptop and stand by.</b>" if level > 0 else "Signals are rarer now." if level == 0 else "No need to wait at the laptop.")
    lines = [head, todo, ""]
    if e["chance"] > 0:
        lines.append(f"Tested BUY signal within 1 hour: <b>{e['chance']:.0f}%</b> of past cases")
    lines.append(f"Market {esc(e['state'])} · {esc(e['trend'])}")
    if e.get("plan"):
        lines.append(esc(e["plan"]))
    if "bal_lot" in e:
        lines.append(f"1% risk: lot <b>{e['bal_lot']:.2f}</b>, stop and target {e['bal_stop']:.2f} away" if e["bal_lot"] > 0
                     else "1% risk: even the smallest lot is too big now")
    if e.get("news"):
        lines.append(f"News: {esc(e['news'])}")
    return "\n".join(lines) + "\n\n<i>This is not a signal. Wait for the BUY or AUTO ENTRY message.</i>"


def pause_text(e):
    return (f"🛑 <b>STOP {esc(e['side'])} · wait {e['minutes']:.0f} min</b>\nThe last {esc(e['side'])} lost. Open no new {esc(e['side'])}.\n\n"
            "<i>2-3 Dec: 20 times the same side again within 15 min of a loss = −645 USD. Phone orders are not blocked, so please wait.</i>")


# ---- was the signal right, and why not ---------------------------------------------------------

def signal_result(e, bars):
    """What following the message would have given, on closed M1 candles. None = still running, {} = candles missing.
    FAST: out at the take-profit price. HOLD and older signals: target. Both inside one candle counts as the stop."""
    side = 1 if e["side"] == "BUY" else -1
    size, mins = abs(e["price"] - e["stop"]), int(e.get("mins", 60))
    money_per_price = e["risk"] / size if size > 0 and "risk" in e else 100 * e.get("lot", 0)
    if size <= 0 or not bars or money_per_price <= 0:                  # no lot in the message: no honest USD result
        return {}
    take = e["secure"] if e.get("hold") == 0 else e["target"]
    cost = 0 if side > 0 else SPREAD                                   # candles are BID prices, a SELL is closed at ASK
    first, newest, best, result = (int(e["utc"]) // 60 + 1) * 60, max(bars), 0.0, None
    for t in range(first, int(e["utc"]) + 60 * mins, 60):
        if t not in bars:
            return {} if newest > t else None
        o, h, l, c = (p + cost for p in bars[t])
        good, bad = (h, l) if side > 0 else (l, h)
        if side * (bad - e["stop"]) <= 0:
            result = ("stop", e["stop"], t)
        else:
            best = max(best, side * (good - e["price"]))
            if side * (good - take) >= 0:
                result = ("profit", take, t)
        if result:
            break
    else:
        if first not in bars:
            return {}
        result = ("time", c, t)
    gain = side * (result[1] - e["price"])
    return {"end": result[0], "minutes": round((result[2] - e["utc"]) / 60), "at": result[2] + 60, "gain": gain, "usd": gain * money_per_price, "best": best}


def causes(e):
    """Facts known at the entry, only when the EA sent them."""
    side, out = 1 if e["side"] == "BUY" else -1, []
    if side * e.get("tf", 0) < 0:
        out.append("The M5, M15 and H1 trend was against it")
    if side * e.get("stretch", 0) > 2:
        out.append("It was late, the price had already run")
    if e.get("level", 1) <= 0:
        out.append(f"The market was {'CAREFUL' if e['level'] == 0 else 'BAD'}")
    return out


def wrong_text(e, r, score):
    take = abs((e["secure"] if e.get("hold") == 0 else e["target"]) - e["price"])
    why = [f"The direction was wrong: the price never went more than {r['best']:.2f} our way" if r["best"] < 0.5 * take else
           f"It went {r['best']:.2f} our way, then turned before the take profit at {take:.2f}"] + causes(e)
    end = "Stop hit" if r["end"] == "stop" else "Time was up with a loss"
    return (f"❌ <b>SIGNAL WAS WRONG · {esc(e['side'])} {time.strftime('%H:%M', time.localtime(e['utc']))}</b>\n{price(e['price'])} · {end} after {r['minutes']} min\n"
            f"With the lot in the message <b>{money(r['usd'], esc(e.get('currency', 'USD')))}</b>\n\n<b>Why</b>\n" + "\n".join("• " + w for w in why) +
            (f"\n\n{score}" if score else ""))


def score_line(signals, bars, kind, side, currency):
    """Real result of the signals already sent, not a backtest."""
    done = [r for r in (signal_result(e, bars) for e in signals if e.get("kind") == kind and e["side"] == side) if r]
    if not done:
        return ""
    total = sum(r["usd"] for r in done)
    verdict = "too few to judge" if len(done) < FEW else "<b>lost so far, better skip it</b>" if total < 0 else "positive so far"
    return f"{kind} {side}, {LESSON_DAYS} days: <b>{sum(r['usd'] > 0 for r in done)} of {len(done)} won</b>, {money(total, currency)} · {verdict}"


def closed_of(events):
    closed = {}
    for e in events:
        if e.get("type") == "closed" and e.get("pos"):
            closed.setdefault(e["pos"], {})[e["id"]] = e
    return closed


def bursts_of(events):
    """Orders of the owner on one side with at most a minute between them are one trade idea."""
    bursts = []
    for e in sorted((e for e in events if e.get("type") == "open" and e.get("by") != "bot"), key=lambda e: e["utc"]):
        if bursts and bursts[-1][0]["side"] == e["side"] and e["utc"] - bursts[-1][-1]["utc"] <= 60:
            bursts[-1].append(e)
        else:
            bursts.append([e])
    return bursts


def style_text(events, currency):
    """How the owner trades and whether the numbers can work."""
    closed, done = closed_of(events), []
    for g in bursts_of(events):
        parts = [c for e in g for c in closed.get(e["id"], {}).values()]
        lots = sum(e["lots"] for e in g)
        if parts and sum(c["lots"] for c in parts) >= lots - 0.001:
            done.append((sum(c["net"] for c in parts), max(c["utc"] for c in parts) - g[0]["utc"], lots))
    wins, losses = [d for d in done if d[0] > 0], [d for d in done if d[0] <= 0]
    if not wins or not losses:
        return ""
    def mean(part):
        return sum(d[0] for d in part) / len(part)
    win, loss = mean(wins), mean(losses)
    return (f"<b>YOUR STYLE</b> · {len(done)} finished ideas{' · too few to judge' if len(done) < FEW else ''}\n"
            f"Usual size <b>{statistics.median([d[2] for d in done]):.2f} lot</b>\n"
            f"Won <b>{len(wins)} of {len(done)}</b> = {100 * len(wins) / len(done):.0f}%, you need <b>{100 * loss / (loss - win):.0f}%</b> to break even\n"
            f"Average win <b>{money(win, currency)}</b>, loss <b>{money(loss, currency)}</b>\n"
            f"Held {statistics.median([d[1] for d in wins]):.0f} s when winning, {statistics.median([d[1] for d in losses]):.0f} s when losing")


def lost_ideas(events, now):
    """Losing bursts of the owner that ended 15 to 25 minutes ago, with the signal they followed."""
    closed, bursts = closed_of(events), bursts_of(events)
    out = []
    for g in bursts:
        parts = [c for e in g for c in closed.get(e["id"], {}).values()]
        lots = sum(e["lots"] for e in g)
        if not parts or sum(c["lots"] for c in parts) < lots - 0.001:
            continue
        end, net = max(c["utc"] for c in parts), sum(c["net"] for c in parts)
        if net >= 0 or not 900 <= now - end <= 1500:
            continue
        signal = [e for e in events if e.get("type") == "signal" and e.get("kind") != "LONG" and e["side"] == g[0]["side"] and 0 <= g[0]["utc"] - e["utc"] <= 600]
        out.append({"key": f"lost{g[0]['id']}", "open": g[0], "lots": lots, "price": sum(e["price"] * e["lots"] for e in g) / lots, "net": net, "end": end,
                    "currency": parts[0].get("currency", "USD"), "stopped": "stop" in parts[0].get("what", "").lower(),
                    "risk": sum(e.get("risk", 0) for e in g), "signal": signal[-1] if signal else None})
    return out


def lost_text(i, bars):
    e, s, side = i["open"], i["signal"], 1 if i["open"]["side"] == "BUY" else -1
    why, after = [], [bars[t] for t in range((int(i["end"]) // 60 + 1) * 60, int(i["end"]) + 900, 60) if t in bars]
    if s and s.get("lot", 0) > 0 and i["lots"] > 1.5 * s["lot"]:
        why.append(f"Lot {i['lots']:.2f}, the signal said {s['lot']:.2f}. A big lot only gets a tight stop")
    elif e.get("equity") and i["risk"] > 0.015 * e["equity"]:
        why.append(f"{100 * i['risk'] / e['equity']:.1f}% of the account was at risk, the plan is 1%")
    if s and "limit" in s and side * (i["price"] - s["limit"]) > 0:
        why.append(f"Entry {price(i['price'])} was {side * (i['price'] - s['limit']):.2f} past the limit {price(s['limit'])}")
    away = abs(i["price"] - e["stop"]) if e.get("stop") else 0
    if after:
        best = max(side * ((b[1] if side > 0 else b[2]) - i["price"]) for b in after)
        if i["stopped"] and away > 0 and best >= 0.5 * away:
            why.append(f"The stop was too tight ({away:.2f}): within 15 min after it the price came back and went {best:.2f} past your entry")
        elif best <= 0:
            why.append("The direction was wrong: the price did not come back to your entry within 15 min")
    why += causes(e)
    if not s:
        why.append(f"There was no {e['side']} signal in the 10 minutes before")
    return (f"📘 <b>WHY YOUR {esc(e['side'])} LOST</b> · {time.strftime('%H:%M', time.localtime(e['utc']))}\n{i['lots']:.2f} lot · <b>{money(i['net'], esc(i['currency']))}</b>\n\n"
            + "\n".join("• " + w for w in why))


# ---- learning from finished trades ------------------------------------------------------------

def ideas_of(events):
    """Orders of one side that overlap are one idea. Only finished trades that carry the journal fields."""
    closed = {}
    for e in events:
        if e.get("type") == "closed" and e.get("pos"):
            c = closed.setdefault(e["pos"], {"ids": set(), "net": 0.0, "lots": 0.0, "end": 0})
            if e["id"] not in c["ids"]:
                c["ids"].add(e["id"])
                c["net"] += e["net"]
                c["lots"] += e["lots"]
                c["end"] = max(c["end"], e["utc"])
    ideas, seen = [], set()
    for e in sorted((e for e in events if e.get("type") == "open" and "level" in e), key=lambda e: e["utc"]):
        c = closed.get(e["id"])
        if c is None or e["id"] in seen or c["lots"] < e["lots"] - 0.001:
            continue
        seen.add(e["id"])
        bot = e.get("by") == "bot"
        risk = 100 * e["risk"] / e["equity"] if e.get("equity") else 0.0
        same = next((i for i in reversed(ideas) if i["side"] == e["side"] and i["bot"] == bot), None)
        if same and e["utc"] <= same["end"]:
            same.update(net=same["net"] + c["net"], risk=same["risk"] + risk, end=max(same["end"], c["end"]), orders=same["orders"] + 1)
            continue
        ideas.append({"side": e["side"], "bot": bot, "start": e["utc"], "end": c["end"], "net": c["net"], "risk": risk, "orders": 1,
                      "good": e["level"] > 0, "repeat": bool(same and same["net"] < 0 and e["utc"] - same["end"] <= REPEAT_SECONDS)})
    return ideas


def lessons_text(ideas, currency):
    if not ideas:
        return "<b>LESSONS</b>\nNo finished trades with a journal yet. It fills from the next trade on."

    def row(name, part):
        if not part:
            return f"{name}: none"
        won = 100 * sum(i["net"] > 0 for i in part) / len(part)
        return f"{name}: <b>{money(sum(i['net'] for i in part), currency)}</b>\n   {len(part)} ideas · {won:.0f}% won{' · too few to judge' if len(part) < FEW else ''}"

    mine = [i for i in ideas if not i["bot"]]
    rows = [f"<b>LESSONS</b> · last {LESSON_DAYS} days", "", row("All", ideas), row("Auto bot", [i for i in ideas if i["bot"]]), "", "<b>Your trades</b>",
            row("Same side within 15 min of a loss", [i for i in mine if i["repeat"]]), row("All other ideas", [i for i in mine if not i["repeat"]]),
            row("Risk above 1.5%", [i for i in mine if i["risk"] > 1.5]), row("Risk up to 1.5%", [i for i in mine if i["risk"] <= 1.5]),
            row("Market GOOD", [i for i in mine if i["good"]]), row("Market not GOOD", [i for i in mine if not i["good"]])]
    worst = min(ideas, key=lambda i: i["net"])
    if worst["net"] < 0:
        rows += ["", f"Worst: {esc(worst['side'])} ×{worst['orders']} at {worst['risk']:.1f}% risk, <b>{money(worst['net'], currency)}</b>"
                 + (", right after a loss" if worst["repeat"] else "")]
    return "\n".join(rows)


def stop_check(events, bars):
    """Every entry replayed on the M1 candles with several stop sizes, target as far as the stop, 60 minutes.
    stopped = stop first. back = after that the price still went one stop size our way within the hour."""
    out = {"n": 0, **{k: {"stopped": 0, "back": 0, "sum": 0.0} for k in STOPS}}
    last = {}
    for e in sorted((e for e in events if e.get("type") == "open"), key=lambda e: e["utc"]):
        if e["utc"] - last.get(e["side"], 0) < 60:                # a burst is one entry
            last[e["side"]] = e["utc"]
            continue
        last[e["side"]] = e["utc"]
        first = (int(e["utc"]) // 60 + 1) * 60                      # the entry minute itself is not known well enough
        before = [bars.get(first - 60 * i) for i in range(16, 1, -1)]
        path = [bars.get(first + 60 * i) for i in range(60)]
        if None in before or None in path:
            continue
        atr = sum(max(b[1], a[3]) - min(b[2], a[3]) for a, b in zip(before, before[1:])) / 14
        if atr <= 0:
            continue
        side = 1 if e["side"] == "BUY" else -1
        points = [side * (p - e["price"]) for o, h, l, c in path for p in ((o, l, h, c) if c >= o else (o, h, l, c))]
        out["n"] += 1
        for k in STOPS:
            size, hit = k * atr, None
            result = points[-1] / size
            for i, gain in enumerate(points):
                if gain <= -size or gain >= size:
                    hit, result = i, 1.0 if gain > 0 else -1.0
                    break
            row = out[k]
            row["sum"] += result
            if hit is not None and result < 0:
                row["stopped"] += 1
                row["back"] += any(gain >= size for gain in points[hit:])
    return out


def stop_text(check, currency):
    n = check["n"]
    if not n:
        return ""
    lines = [f"<b>STOP CHECK</b> · {n} entries{' · too few to judge' if n < FEW else ''}", "Same entries, stop = target, 30 a trade at risk, before spread"]
    for k in STOPS:
        row = check[k]
        back = f", then {100 * row['back'] / row['stopped']:.0f}% came back" if row["stopped"] else ""
        lines.append(f"{k:g} ATR: <b>{money(30 * row['sum'], currency)}</b>\n   stopped {100 * row['stopped'] / n:.0f}%{back}")
    return "\n".join(lines)


def watching_text(s):
    return f"<b>WATCHING</b> · no signal\n{esc(s['scalp_plan'])}\n<i>{esc(s['scalp_why'])}</i>\n{esc(s['trend'])}"


def open_text(group):
    lots = sum(e["lots"] for e in group)
    avg = sum(e["price"] * e["lots"] for e in group) / lots if lots else 0.0
    risk = sum(e.get("risk", 0.0) for e in group)
    by = {"you": "Panel", "phone": "Phone", "bot": "Auto bot"}.get(group[0].get("by"), "")
    many = f" ×{len(group)}" if len(group) > 1 else ""
    return (f"<b>OPENED {esc(group[0]['side'])}{many}</b>\n{lots:.2f} lot · {price(avg)}\n\n"
            f"If stopped <b>{money(-risk, esc(group[0].get('currency', 'USD')))}</b>\n<i>{by}</i>")


def locked_text(group):
    total = sum(e["money"] for e in group)
    many = f" ×{len(group)}" if len(group) > 1 else ""
    return (f"🔒 <b>PROFIT LOCKED{many}</b>\n{esc(group[0]['side'])} · stop is in profit\n\n"
            f"At the stop <b>{money(total, esc(group[0].get('currency', 'USD')))}</b>")


def closed_text(group):
    net = sum(e["net"] for e in group)
    wins = sum(e["net"] > 0 for e in group)
    head = f"{'✅' if net > 0 else '❌'} <b>CLOSED {money(net, esc(group[0].get('currency', 'USD')))}</b>"
    if len(group) == 1:
        e = group[0]
        return f"{head}\n{esc(e['side'])} {e['lots']:.2f} · {price(e['price'])}\n<i>{esc(e['what'])}</i>"
    return f"{head}\n{len(group)} trades · {wins} won · {len(group) - wins} lost"


def status_text(s, age):
    if s is None:
        return "<b>STATUS</b>\nNo data from the EA yet."
    if age > EA_SILENT:
        return f"⚠️ <b>EA NOT RUNNING</b>\nLast data {int(age // 60)} min ago. Open MT5 on the Mac."
    cur = esc(s.get("currency", "USD"))
    count = int(s["buys"] + s["sells"])
    lines = [f"<b>STATUS</b>  {esc(s['mode'])} ·{esc(s['account'])[-4:]}",
             f"Equity <b>{money(s['equity'], cur).lstrip('+')}</b>",
             f"Gold {price(s['bid'])} / {price(s['ask'])}", ""]
    if count:
        side = "BUY" if s["buys"] and not s["sells"] else ("SELL" if s["sells"] and not s["buys"] else "mixed")
        lines += [f"<b>{count} open</b> · {side} · {s['lots']:.2f} lot", f"Now <b>{money(s['floating'], cur)}</b>",
                  f"If all stops hit <b>{money(-s['stop_loss'], cur)}</b>", ""]
    else:
        lines += ["No open trades", ""]
    lines += [f"<b>{esc(s['scalp'])}</b>", esc(s["scalp_plan"]), f"<b>{esc(s['long'])}</b>", esc(s["trend"]), "",
              f"Exit {esc(s['exit'])} · Auto {'off' if not s['auto'] else 'SIGNALS ONLY' if s.get('signal_only') else 'ON'}"]
    if s.get("limits_off"):
        lines.append("⚠️ Risk limits are OFF")
    if not s.get("connected", 1):
        lines.append("⚠️ No broker connection")
    return "\n".join(lines)


def today_text(s):
    if s is None:
        return "<b>TODAY</b>\nNo data from the EA yet."
    cur, n, w = esc(s.get("currency", "USD")), int(s["day_trades"]), int(s["day_wins"])
    if not n:
        return "<b>TODAY</b>\nNo closed trades."
    lines = [f"<b>TODAY {money(s['day_net'], cur)}</b>", f"{n} trades · {w} won · {100 * w / n:.0f}%", ""]
    if w:
        lines.append(f"Average win <b>{money(s['day_win_sum'] / w, cur)}</b>")
    if n - w:
        lines.append(f"Average loss <b>{money(-s['day_loss_sum'] / (n - w), cur)}</b>")
        lines.append(f"Profit factor <b>{s['day_pf']:.2f}</b>")
    return "\n".join(lines)


def help_text():
    return ("<b>JJ TRADING</b>\n\n/now  what to do now\n/status  account and signals\n/market  good or bad now\n/lessons  what my trades teach\n/today  results\n/signal  signal now\n"
            "/alerts  choose messages\n/mute 60  quiet for 60 min\n/unmute\n\n<i>Trades cannot be placed from Telegram.</i>")


class Grouper:
    """Collects spammed orders so ten clicks become one message."""

    def __init__(self):
        self.groups = {}

    def add(self, event, now):
        key = (event["type"], event.get("side") if event["type"] != "closed" else "", event.get("by", ""))
        group = self.groups.setdefault(key, {"events": [], "first": now, "last": now, "ids": set()})
        if event.get("id") in group["ids"]:
            return
        group["ids"].add(event.get("id"))
        group["events"].append(event)
        group["last"] = now

    def ready(self, now):
        out = []
        for key in list(self.groups):
            g = self.groups[key]
            if now - g["last"] >= GROUP_WAIT or now - g["first"] >= GROUP_MAX:
                out.append(g["events"])
                del self.groups[key]
        return out


# ---- the running program -----------------------------------------------------------------------

class Coach:
    """One decision at a time: BUY (the signal), BUY AGAIN, DO NOT ADD, STOP, WAIT. It only reads, it never opens or closes anything."""

    def __init__(self, plan=None):
        self.plan, self.paused = plan, {}
        self.bid, self.bid_at, self.seen = None, 0.0, set()
        self.base, self.last = None, None

    def start(self, e, status, now):
        """A signal was sent. Returns the lines that go with it."""
        side = e["side"]
        other = self.plan and self.plan["side"] != side and now < self.plan["until"]
        text = f"\n\n🛑 <b>The {esc(self.plan['side'])} plan is over</b>, do not hold both" if other else ""
        if self.paused.get(side, 0) > now:
            self.plan = None
            return text + (f"\n\n🛑 <b>STOP {esc(side)} is on until {time.strftime('%H:%M', time.localtime(self.paused[side]))}</b> "
                           f"(your last {esc(side)} lost). Better skip this one")
        if "lot" in e and e["lot"] <= 0:                                 # the headline says "too big": never say DO next to it
            self.plan = None
            return text + (f"\n\n✋ <b>DO: SKIP this one, no {esc(side)}</b>. Even 0.01 lot can lose {money(-abs(e['price'] - e['stop']), 'USD')} "
                           "at this stop, more than 1%. WAIT for the next signal")
        take = e["secure"] if e.get("hold") == 0 else e["target"]
        self.plan = {"event": e, "side": side, "price": e["price"], "stop": e["stop"], "take": take, "lot": e.get("lot", 0),
                     "limit": e.get("limit", e["price"] + 0.1 * (e["price"] - e["stop"])), "until": e["utc"] + 60 * e.get("mins", 15),
                     "rounds": 0, "wish": False, "old": bool(status and status.get("buys", 0) + status.get("sells", 0))}
        lot = f" with {e['lot']:.2f} lot" if e.get("lot", 0) > 0 else ""
        return text + (f"\n\n👉 <b>DO: {esc(side)} once{lot}{' only, or skip it' if e.get('kind') == 'AUTO' else ''}</b>, take profit at {price(take)}. "
                       f"Then wait for my message: {esc(side)} AGAIN or STOP {esc(side)}")

    def pause(self, e):
        self.paused[e["side"]] = e["utc"] + 60 * e["minutes"]
        if self.plan and self.plan["side"] == e["side"]:
            self.plan = None                                             # the pause message itself says STOP

    def stale(self, status, age, now):
        if status and status.get("bid") != self.bid:
            self.bid, self.bid_at = status.get("bid"), now - min(age, 3600)
        return not status or age > NO_PRICE or not status.get("connected") or now - self.bid_at > NO_PRICE

    def closed(self, status):
        """Money of a finished round (all own trades closed), None = nothing new. From the account history, so very quick trades count too."""
        count, net, held = status.get("day_trades", 0), status.get("day_net", 0.0), status.get("buys", 0) + status.get("sells", 0)
        before, self.last = self.last, (status.get("utc"), count)
        self.seen |= ({"BUY"} if status.get("buys") else set()) | ({"SELL"} if status.get("sells") else set())
        if self.base is None or count < self.base[0]:                    # first look or a new day
            self.base, self.seen = (count, net), set()
            return None
        if held or count == self.base[0] or not before or before[1] != count or before[0] == status.get("utc"):
            return None                                                  # still open, or the history is still filling
        money_, sides, self.base, self.seen = net - self.base[1], self.seen, (count, net), set()
        return money_, sides

    @staticmethod
    def mine(status, side):
        n = status.get("buys" if side == "BUY" else "sells", 0) if status else 0
        return (f"You have {status['lots']:.2f} lot open, now <b>{money(status['floating'], esc(status.get('currency', 'USD')))}</b>. " if n else ""), n

    def stop(self, why, status, take=False):
        p, self.plan = self.plan, None
        side = esc(p["side"])
        text, held = self.mine(status, p["side"])
        head = f"💰 <b>TAKE PROFIT NOW, then STOP {side}</b>" if take and held else f"🛑 <b>STOP {side}</b>"
        do = "" if not held else text + ("Close it now.\n" if take else "Do not add. Its stop stays at the broker.\n")
        return f"{head}\n{why}.\n\n{do}Open no new {side}. <b>WAIT</b> for the next signal"

    def again(self, now):
        p = self.plan
        p["wish"] = False
        lot = f" · LOT {p['lot']:.2f}" if p["lot"] > 0 else ""
        return (f"🔁 <b>{esc(p['side'])} AGAIN OK{lot}</b>\nOnly until <b>{time.strftime('%H:%M', time.localtime(min(p['until'], now + 120)))}</b>, not {'above' if p['side'] == 'BUY' else 'below'} <b>{price(p['limit'])}</b>\n"
                f"STOP AT  <code>{price(p['stop'])}</code>\nTAKE PROFIT AT  <code>{price(p['take'])}</code>\n\n"
                f"This is the <b>last one</b> for this signal, then stop.\n<i>In tests trade 2 was as good as trade 1, trade 3 was worse. No sure profit.</i>")

    def step(self, status, age, bars, now):
        """Looks every few seconds. Returns (text, seconds it stays true) or None."""
        stale = self.stale(status, age, now)
        done = None if stale else self.closed(status)
        p = self.plan
        if not p:
            return None
        if stale:
            return self.stop("No new prices for 1 minute (internet, broker or MT5). Do not trade blind", status), 600
        sign = 1 if p["side"] == "BUY" else -1
        out, into = (status["bid"], status["ask"]) if sign > 0 else (status["ask"], status["bid"])
        result = signal_result(p["event"], bars) or {}
        if sign * (out - p["stop"]) <= 0 or result.get("end") == "stop":
            return self.stop(f"The stop price {price(p['stop'])} of the signal was reached", status), 600
        if done and p["old"]:
            p["old"], done = False, None                                 # that trade was older than the signal
        if done and done[1] and p["side"] not in done[1]:
            done = None                                                  # it was the other side
        if done:
            p["rounds"] += 1
            if done[0] <= 0:
                return self.stop(f"Your last trade closed with {money(done[0], esc(status.get('currency', 'USD')))}", status), 600
        if sign * (out - p["take"]) >= 0 or result.get("end") == "profit":
            return self.stop(f"The take profit price {price(p['take'])} was reached", status, True), 300
        if now >= p["until"]:
            return self.stop("The time of this signal is over", status), 600
        if status.get("why") == "big news near":
            return self.stop("Big news is near", status), 600
        if sign * (out - p["price"]) <= -0.5 * abs(p["price"] - p["stop"]):
            return self.stop("The price went half of the way to the stop", status), 600
        if p["rounds"] >= ROUNDS:
            return self.stop(f"{ROUNDS} trades on one signal are enough", status), 600
        if done:
            p["wish"] = True
        if p["wish"] and p["until"] - now < AGAIN_LEFT:
            return self.stop("You closed with profit and the signal has no time left", status), 600
        if p["wish"] and not status.get("buys", 0) + status.get("sells", 0):
            if sign * (into - p["limit"]) <= 0:
                return self.again(now), 30
            if done:
                return (f"✋ <b>DO NOT {esc(p['side'])} MORE NOW</b>\nGood, you closed with <b>{money(done[0], esc(status.get('currency', 'USD')))}</b>. "
                        f"The price {price(into)} is past the limit {price(p['limit'])}.\n\n<b>WAIT.</b> I tell you when it comes back, or STOP"), 60
        return None

    def now_text(self, status, age, bars, now):
        """The decision at this moment, for /now and the quiet message."""
        if not status or age > NO_PRICE or not status.get("connected") or (self.bid_at and now - self.bid_at > NO_PRICE):
            return "⏸ <b>WAIT · NO PRICES</b>\nInternet, broker or MT5 is not answering. Do not trade blind"
        p = self.plan
        if p and now < p["until"]:
            side = esc(p["side"])
            text, held = self.mine(status, p["side"])
            past = (status["ask"] - p["limit"] if p["side"] == "BUY" else p["limit"] - status["bid"]) > 0
            do = (f"{text}Do not add. Take profit at <b>{price(p['take'])}</b>" if held else
                  f"✋ Do not {side} now: the price is past the limit {price(p['limit'])}" if past else
                  f"{side} is OK{', the last one' if p['rounds'] else ''}, not {'above' if p['side'] == 'BUY' else 'below'} <b>{price(p['limit'])}</b>, stop {price(p['stop'])}"
                  + (f", lot <b>{p['lot']:.2f}</b>" if p["lot"] > 0 else ""))
            return f"{'🟢' if p['side'] == 'BUY' else '🔴'} <b>{side} PLAN</b> until {time.strftime('%H:%M', time.localtime(p['until']))}\n{do}"
        held = status.get("buys", 0) + status.get("sells", 0)
        have = (f"You have {status['lots']:.2f} lot open, now <b>{money(status['floating'], esc(status.get('currency', 'USD')))}</b>. No signal is behind it, do not add.\n" if held else "")
        pause = "".join(f"STOP {side} is on until {time.strftime('%H:%M', time.localtime(t))}\n" for side, t in self.paused.items() if t > now)
        m5 = re.sub(r"<b>.*?</b>: ", "M5: ", m5_text("BUY", bars, now).strip().split("\n")[0])
        level = {1: "GOOD", 0: "CAREFUL"}.get(status.get("level"), "BAD")
        return (f"⏸ <b>WAIT · no BUY, no SELL now</b>\n{have}{pause}Market <b>{level}</b> ({esc(status.get('why', ''))})\n"
                f"Next: {esc(status.get('scalp_plan', ''))}" + (f"\n{m5}" if m5 else ""))


class Helper:
    def __init__(self):
        with open(os.path.join(WORK, "config.json")) as f:
            config = json.load(f)
        self.token, self.chat = config["token"], int(config["chat_id"])
        self.state_path = os.path.join(WORK, "state.json")
        self.state = {"offset": None, "update": 0, "signals": True, "trades": False, "locks": False, "updates": False, "market": True,
                      "warnings": False, "decide": True, "mute_until": 0, "summary": ""}
        try:
            with open(self.state_path) as f:
                self.state.update(json.load(f))
        except (OSError, ValueError):
            pass
        if self.state.get("profile") != PROFILE:  # settings saved by the older, chattier version
            self.state.update(profile=PROFILE, signals=True, trades=False, locks=False, updates=False, warnings=False)
        self.lock = threading.Lock()
        self.grouper = Grouper()
        self.flags = {}
        self.told = {}
        self.labels, self.last_review = {}, 0.0
        self.last_news = time.time()
        self.line, self.line_lock = None, threading.Lock()
        self.coach = Coach(self.state.get("plan"))
        for e in self.recent():
            if e.get("type") == "pause":
                self.coach.paused[e["side"]] = e["utc"] + 60 * e["minutes"]

    def log(self, text):
        print(time.strftime("%m-%d %H:%M:%S"), str(text).replace(self.token, "***"), flush=True)

    def save(self):
        with self.lock:
            tmp = self.state_path + ".tmp"
            with open(tmp, "w") as f:
                json.dump(self.state, f)
            os.replace(tmp, self.state_path)

    def api(self, method, data, timeout=15):
        request = urllib.request.Request(f"https://api.telegram.org/bot{self.token}/{method}",
                                         json.dumps(data).encode(), {"Content-Type": "application/json"})
        with urllib.request.urlopen(request, timeout=timeout) as response:
            return json.load(response)["result"]

    def post(self, method, data):
        """Like api(), but over a line that stays open: a new secure connection alone takes about 0.8 s."""
        if not self.line_lock.acquire(blocking=False):
            return self.api(method, data)                                # another message is on the line: do not wait for it
        try:
            for again in (True, False):
                fresh = self.line is None
                try:
                    if fresh:
                        self.line = http.client.HTTPSConnection("api.telegram.org", timeout=15)
                    self.line.request("POST", f"/bot{self.token}/{method}", json.dumps(data).encode(), {"Content-Type": "application/json"})
                    answer = self.line.getresponse()
                    body = answer.read()
                    break
                except (ConnectionError, http.client.HTTPException, OSError) as error:
                    self.drop_line()
                    if fresh or not again or isinstance(error, socket.timeout):
                        raise
        finally:
            self.line_lock.release()
        if answer.status != 200:
            raise urllib.error.HTTPError("telegram", answer.status, answer.reason, answer.headers, io.BytesIO(body))
        return json.loads(body)["result"]

    def drop_line(self):
        if self.line is not None:
            self.line.close()
            self.line = None

    def keep_warm(self):
        while True:
            try:
                self.post("getMe", {})
            except Exception:
                pass                                                     # send() reports real problems
            time.sleep(KEEP_WARM)

    def send(self, text, max_age=600, buttons=False, silent=False):
        born = time.time()
        data = {"chat_id": self.chat, "text": text, "parse_mode": "HTML", "disable_notification": silent}
        if buttons:
            data["reply_markup"] = BUTTONS
        wait = 2
        while time.time() - born < max_age:
            try:
                self.post("sendMessage", data)
                self.log("sent: " + re.sub("<[^>]+>", "", text.split("\n")[0]) + f" · {time.time() - born:.1f} s")
                return True
            except urllib.error.HTTPError as error:
                body = error.read().decode(errors="replace")[:200]
                if error.code != 429 and error.code < 500:
                    self.log(f"telegram refused a message: {error.code} {body}")
                    return False
                try:
                    wait = max(wait, int(json.loads(body)["parameters"]["retry_after"]))
                except (ValueError, KeyError):
                    pass
            except Exception as error:
                self.log(f"send failed, trying again: {type(error).__name__} {error}")
            time.sleep(min(wait, 30))
            wait = min(wait * 2, 30)
        self.log("message dropped, too old")
        return False

    def send_soon(self, *args):
        threading.Thread(target=self.send, args=args, daemon=True).start()

    def muted(self):
        return time.time() < self.state["mute_until"]

    def status(self):
        path = os.path.join(FILES, "jj_status.json")
        for _ in range(3):                       # the EA may be writing right now
            try:
                age = time.time() - os.path.getmtime(path)
                with open(path, encoding="utf-8-sig") as f:
                    return json.load(f), age
            except ValueError:
                time.sleep(0.1)
            except OSError:
                break
        return None, 1e9

    def new_events(self):
        path = os.path.join(FILES, "jj_events.jsonl")
        try:
            size = os.path.getsize(path)
        except OSError:
            if self.state["offset"] is None:
                self.state["offset"] = 0         # no file yet: everything in it later is new
            return []
        if self.state["offset"] is None:
            self.state["offset"] = size          # first start: do not replay history
        if size < self.state["offset"]:
            self.state["offset"] = 0
        if size == self.state["offset"]:
            return []
        with open(path, "rb") as f:
            f.seek(self.state["offset"])
            data = f.read()
        cut = data.rfind(b"\n") + 1               # only complete lines
        if not cut:
            return []
        self.state["offset"] += cut
        self.save()
        events = []
        for line in data[:cut].decode("utf-8", errors="replace").splitlines():
            try:
                if line.strip().lstrip("﻿"):
                    events.append(json.loads(line.strip().lstrip("﻿")))
            except ValueError:
                self.log("unreadable event line skipped")
        return events

    def bars(self):
        bars = {}
        try:
            with open(os.path.join(FILES, "jj_m1.csv"), encoding="utf-8-sig", errors="replace") as f:
                for line in f:
                    try:
                        t, o, h, l, c = line.strip().lstrip("\ufeff").split(",")
                        bars[int(t)] = (float(o), float(h), float(l), float(c))
                    except ValueError:
                        continue
        except OSError:
            pass
        return bars

    def signals_off(self, status, now):
        """The button is a toggle and the EA remembers it: one press on a running bot switches it off (3 Dec 16:31). Say it once."""
        if not (status.get("signal_only") and status.get("auto") == 0 and status.get("signal_hours")):
            self.flags.pop("off_since", None)
            self.flags.pop("off_told", None)
            return
        since = self.flags.setdefault("off_since", now)
        if now - since >= 60 and not self.flags.get("off_told") and self.state["market"] and not self.muted():
            self.flags["off_told"] = True
            self.send_soon("⏸ <b>AUTO SIGNALS ARE OFF</b>\nPress <b>GET SIGNALS</b> on the panel. The button must change to STOP SIGNALS.\n\n"
                           "<i>SCALP BUY and LONG signals still come. AUTO ENTRY messages do not.</i>", 300)

    def m5(self, e):
        """Never a reason to lose the message. Waits a moment when the M5 candle closed just now."""
        try:
            text = m5_text(e["side"], self.bars(), e["utc"])
            if not text and e["utc"] % 300 < 10:
                time.sleep(0.3)
                text = m5_text(e["side"], self.bars(), e["utc"])
            return text
        except Exception as error:
            self.log(f"M5 not added: {type(error).__name__}")
            return ""

    def tell_trade(self, e):
        """Wait a few seconds so the whole burst is counted; a trade that is closed again needs no message."""
        status, age = self.status()
        for _ in range(16):
            if not status or age >= EA_SILENT or status.get("utc", 9e12) >= e["utc"] + 3:
                break
            time.sleep(0.5)
            status, age = self.status()
        if status and age < EA_SILENT and status.get("buys" if e["side"] == "BUY" else "sells") == 0:
            return
        try:
            check = stop_check(self.recent(), self.bars())
        except Exception as error:                                       # a lesson is never a reason to lose the message
            self.log(f"stop lesson not added: {type(error).__name__}")
            check = None
        self.send(label_text(e, status if status and age < EA_SILENT else None, check) + self.m5(e), 45)

    def keep(self):
        """The plan survives a restart of the helper."""
        if self.state.get("plan") != self.coach.plan:
            self.state["plan"] = json.loads(json.dumps(self.coach.plan))
            self.save()

    def plan(self, e, now):
        """Never a reason to lose the signal."""
        try:
            if e["kind"] == "LONG" or not self.state["decide"]:
                return ""
            status, age = self.status()
            text = self.coach.start(e, status if age < EA_SILENT else None, now)
            self.keep()
            return text
        except Exception as error:
            self.log(f"plan not added: {type(error).__name__}")
            return ""

    def decide(self, status, age, now):
        step = self.coach.step(status, age, self.bars() if self.coach.plan else {}, now)
        self.keep()
        if step and self.state["decide"] and not self.muted():
            self.last_news = now
            self.send_soon(step[0], step[1])
        elif (not self.coach.plan and self.state["decide"] and not self.muted() and now - self.last_news > WAIT_EVERY
              and status and status.get("signal_hours") and status.get("connected") and age < NO_PRICE):
            self.last_news = now
            self.send_soon(self.coach.now_text(status, age, self.bars(), now), 60, False, True)

    def time_up(self, now):
        status, age = self.status()
        for side, (until, mins) in list(self.labels.items()):
            if now < until or not status or age >= EA_SILENT:
                continue
            del self.labels[side]
            if status["buys" if side == "BUY" else "sells"] > 0 and now - until < 120 and self.state["market"] and not self.muted():
                self.send_soon(f"⏰ <b>TIME IS UP · {side}</b>\nThe {mins:.0f} min are over and the trade is still open.\n\n<i>The bot does not close it now. Its stop stays.</i>", 60)

    def review(self, now):
        """Tell why a signal or a losing trade was wrong, once."""
        events, bars, done = self.recent(), self.bars(), self.state.setdefault("reviewed", [])
        signals, news = [e for e in events if e.get("type") == "signal" and e.get("kind") != "LONG"], []
        for e in signals:
            key = f"{e['kind']}{e['side']}{e['utc']}"
            if now - e["utc"] > 5400 or key in done:
                continue
            r = signal_result(e, bars)
            if r and r["usd"] < 0 and now - r["at"] <= 600:
                news.append((key, wrong_text(e, r, score_line(signals, bars, e["kind"], e["side"], esc(e.get("currency", "USD"))))))
        news += [(i["key"], lost_text(i, bars)) for i in lost_ideas(events, now) if i["key"] not in done]
        for key, text in news:
            done.append(key)
            self.state["reviewed"] = done = done[-60:]
            self.save()
            if self.state["market"] and not self.muted():
                self.send_soon(text, 600)

    def lessons(self, currency):
        events = self.recent()
        signals, bars = [e for e in events if e.get("type") == "signal"], self.bars()
        lines = [x for x in (score_line(signals, bars, k, d, currency) for k in ("AUTO", "SCALP") for d in ("BUY", "SELL")) if x]
        board = "<b>BOT SIGNALS</b> · if you follow the message exactly\n" + "\n".join(lines) if lines else ""
        return "\n\n".join(t for t in (board, style_text(events, currency), lessons_text(ideas_of(events), currency), stop_text(stop_check(events, self.bars()), currency)) if t)

    def recent(self):
        """Events of the last days, read again from the event file."""
        events, since = [], time.time() - LESSON_DAYS * 86400
        try:
            with open(os.path.join(FILES, "jj_events.jsonl"), encoding="utf-8-sig", errors="replace") as f:
                for line in f:
                    try:
                        e = json.loads(line.strip().lstrip("\ufeff"))
                    except ValueError:
                        continue
                    if e.get("utc", 0) >= since:
                        events.append(half_stop(e) if e.get("type") == "signal" else e)   # the stop the message showed
        except OSError:
            pass
        return events

    def handle(self, event):
        now = time.time()
        if event["type"] == "signal":
            age = now - event.get("utc", 0)
            limit = AUTO_MAX_AGE if event["kind"] == "AUTO" else SIGNAL_MAX_AGE
            if age > limit:
                self.log(f"signal dropped, {int(age)} s old")
            elif self.state["signals"] and not self.muted():
                key = (event["kind"], event["side"])
                if now - self.told.get(key, 0) < SAME_SIGNAL.get(event["kind"], 300):
                    return
                self.told[key] = self.last_news = now
                status, _ = self.status()
                event = half_stop(fit(event, (status or {}).get("equity", 0)))
                self.plan(event, now)                                    # the coach keeps the plan for its later messages, its text is not added
                self.send_soon(signal_text(event), max(5, limit - age))
        elif event["type"] == "ready":
            if (self.state["market"] or self.state["updates"]) and not self.muted() and now - event.get("utc", 0) <= SIGNAL_MAX_AGE:
                self.last_news = now
                status, age = self.status()
                self.send_soon(ready_text(event, status if age < EA_SILENT else None), 60)
        elif event["type"] in ("touch", "cancel"):
            touch = event["type"] == "touch"
            age = now - event.get("utc", 0)
            if self.state["market"] and not self.muted() and age <= (45 if touch else 180):
                self.last_news = now
                self.send_soon(touch_text({**event, "left": max(0, event["left"] - age)}) if touch else cancel_text(event), 45 if touch else 180)
        elif event["type"] == "label":
            if self.state["market"] and not self.muted() and now - event.get("utc", 0) <= 45 and "hold" in event:
                self.last_news = now
                threading.Thread(target=self.tell_trade, args=(event,), daemon=True).start()
            if "hold" in event:
                self.labels[event["side"]] = (event["utc"] + 60 * event.get("mins", 60 if event["hold"] else 15), event.get("mins", 60 if event["hold"] else 15))
        elif event["type"] in ("market", "pause"):
            if event["type"] == "pause":
                self.coach.pause(event)
                self.keep()
            wanted = self.state["market"] or (event["type"] == "pause" and self.state["decide"])
            if wanted and not self.muted() and now - event.get("utc", 0) <= MARKET_MAX_AGE:
                self.last_news = now
                self.send_soon(market_text(event) if event["type"] == "market" else pause_text(event), 300)
        elif event["type"] in ("open", "locked", "closed"):
            self.grouper.add(event, now)

    def flush_groups(self):
        for group in self.grouper.ready(time.time()):
            kind = group[0]["type"]
            if self.muted() or not self.state["locks" if kind == "locked" else "trades"]:
                continue
            text = {"open": open_text, "locked": locked_text, "closed": closed_text}[kind](group)
            self.send_soon(text, 600, kind == "closed", kind == "open")

    def once(self, name, active, text):
        """One message when a problem starts; switched on in /alerts, then it ignores mute."""
        if active and not self.flags.get(name) and self.state["warnings"]:
            self.send_soon(text)
        self.flags[name] = active

    def watch(self):
        status, age = self.status()
        try:
            self.decide(status, age, time.time())
        except Exception as error:                                       # the warnings below must always run
            self.log(f"decision failed: {type(error).__name__} {error}")
        if status is None:
            return
        held = int(status["buys"] + status["sells"])
        if age < EA_SILENT:
            self.flags["seen"] = True             # only complain after fresh data was seen once
        if self.flags.get("seen"):
            self.once("silent", age >= EA_SILENT, "⚠️ <b>EA STOPPED</b>\nNo data for 2 minutes." +
                      (f"\n<b>{held} trades open</b>, only their broker stops protect them now." if held else ""))
        if age >= EA_SILENT:
            return
        if status["connected"]:
            self.flags.pop("lost", None)
        else:
            self.flags.setdefault("lost", time.time())
        self.once("offline", time.time() - self.flags.get("lost", time.time()) > 60,
                  "⚠️ <b>NO BROKER CONNECTION</b>\nStops stay at the broker, but cannot move.")
        percent = 100 * status["stop_loss"] / status["equity"] if status["equity"] > 0 else 0
        if percent >= RISK_ALERT or percent < RISK_ALERT * 0.6:
            self.once("risk", percent >= RISK_ALERT,
                      f"⚠️ <b>HIGH RISK {percent:.0f}%</b>\n{held} trades · {status['lots']:.2f} lot\n"
                      f"If all stops hit <b>{money(-status['stop_loss'], esc(status['currency']))}</b>")
        # inside the signal hours nobody should wonder whether the bot is alive
        if time.time() - self.last_news > WATCH_EVERY and status.get("signal_hours") and status["connected"]:
            self.last_news = time.time()
            if self.state["updates"] and not self.muted() and not held:
                self.send_soon(watching_text(status), 120, False, True)
        self.signals_off(status, time.time())
        self.time_up(time.time())
        if time.time() - self.last_review > 30:
            self.last_review = time.time()
            self.review(time.time())
        today = dt.date.today().isoformat()
        if dt.datetime.now().hour >= SUMMARY_HOUR and self.state["summary"] != today:
            self.state["summary"] = today
            self.save()
            if status["day_trades"] and self.state["updates"]:
                self.send_soon(today_text(status), 3600, False, True)
            if status["day_trades"] and self.state["updates"]:
                self.send_soon(self.lessons(esc(status.get("currency", "USD"))), 3600, False, True)

    # ---- commands -------------------------------------------------------------------------------
    def alerts_keyboard(self):
        row = [{"text": f"{'✓' if self.state[k] else '✕'} {n}", "callback_data": "toggle:" + k} for k, n in SWITCHES]
        return {"inline_keyboard": [row[:3], row[3:]]}

    def answer(self, command):
        word, _, rest = command.strip().lower().partition(" ")
        word = word.lstrip("/").split("@")[0]
        status, age = self.status()
        if word == "status":
            self.send(status_text(status, age), 60, True)
        elif word == "today":
            self.send(today_text(status), 60, True)
        elif word == "market":
            fresh = status is not None and age < EA_SILENT and "level" in status
            self.send(market_text({**status, "plan": status["scalp_plan"]}) if fresh else
                      "<b>MARKET</b>\nNo market data. Is the new EA version on the chart?", 60)
        elif word == "now":
            self.send(self.coach.now_text(status, age, self.bars(), time.time()), 60)
        elif word == "lessons":
            self.send(self.lessons(esc((status or {}).get("currency", "USD"))), 60)
        elif word == "signal":
            fresh = status is not None and age < EA_SILENT
            self.send(f"<b>{esc(status['scalp'])}</b>\n{esc(status['scalp_plan'])}\n<i>{esc(status['scalp_why'])}</i>\n\n"
                      f"<b>{esc(status['long'])}</b>\n{esc(status['trend'])}" if fresh else status_text(status, age), 60)
        elif word == "alerts":
            self.api("sendMessage", {"chat_id": self.chat, "text": "<b>ALERTS</b>\nTap to switch.", "parse_mode": "HTML",
                                     "reply_markup": self.alerts_keyboard()})
        elif word == "mute":
            minutes = max(1, min(1440, int(rest))) if rest.isdigit() else 60
            self.state["mute_until"] = time.time() + minutes * 60
            self.save()
            self.send(f"🔕 <b>Quiet for {minutes} min</b>", 60)
        elif word == "unmute":
            self.state["mute_until"] = 0
            self.save()
            self.send("🔔 <b>Messages on</b>", 60)
        else:
            self.send(help_text(), 60)

    def allowed(self, update):
        message = update.get("message") or (update.get("callback_query") or {}).get("message") or {}
        sender = (update.get("message") or update.get("callback_query") or {}).get("from", {})
        return message.get("chat", {}).get("id") == self.chat and sender.get("id") == self.chat

    def one_update(self, update):
        if not self.allowed(update):
            return
        query = update.get("callback_query")
        if query and query["data"].startswith("toggle:"):
            key = query["data"].split(":")[1]
            if key in dict(SWITCHES):
                self.state[key] = not self.state[key]
                self.save()
            self.api("editMessageReplyMarkup", {"chat_id": self.chat, "message_id": query["message"]["message_id"],
                                                "reply_markup": self.alerts_keyboard()})
        elif query:
            self.answer(query["data"])
        elif update["message"].get("text") and time.time() - update["message"]["date"] < 300:
            self.answer(update["message"]["text"])
        if query:
            self.api("answerCallbackQuery", {"callback_query_id": query["id"]})

    def commands(self):
        wait = 2
        while True:
            try:
                for update in self.api("getUpdates", {"offset": self.state["update"] + 1, "timeout": 25,
                                                      "allowed_updates": ["message", "callback_query"]}, 40):
                    self.state["update"] = update["update_id"]
                    self.save()
                    try:
                        self.one_update(update)
                    except Exception as error:
                        self.log(f"command failed: {type(error).__name__} {error}")
                wait = 2
            except Exception as error:
                self.log(f"waiting for Telegram: {type(error).__name__} {error}")
                time.sleep(wait)
                wait = min(wait * 2, 60)

    def run(self):
        self.log("helper started")
        try:
            self.api("setMyCommands", {"commands": [{"command": c, "description": d} for c, d in (
                ("now", "What to do now"), ("status", "Account and signals"), ("market", "Good or bad for scalping now"), ("lessons", "What my trades teach"), ("today", "Results today"), ("signal", "Signal now"), ("alerts", "Choose messages"),
                ("mute", "Quiet, e.g. /mute 60"), ("unmute", "Messages on"), ("help", "All commands"))]})
        except Exception as error:
            self.log(f"command list not set: {type(error).__name__}")
        threading.Thread(target=self.commands, daemon=True).start()
        threading.Thread(target=self.keep_warm, daemon=True).start()
        last_watch = 0.0
        while True:
            try:
                for event in self.new_events():
                    self.handle(event)
                self.flush_groups()
                if time.time() - last_watch > 5:
                    last_watch = time.time()
                    self.watch()
            except Exception as error:
                self.log(f"loop error: {type(error).__name__} {error}")
            time.sleep(0.1)


if __name__ == "__main__":
    only_one = open(os.path.join(WORK, "lock"), "w")
    try:
        fcntl.flock(only_one, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        sys.exit("already running")
    Helper().run()
