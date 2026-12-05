//+------------------------------------------------------------------+
//| JJ SCALPER PRO chart panel                                         |
//|                                                                    |
//| Always: account + win rate | signals | buttons + risk | trades.     |
//| Below, when they fit: history + activity on the left, results +    |
//| analysis on the right. A chart too narrow shrinks the whole panel. |
//| Buttons sit at the top so a small chart can never hide them.       |
//| Sections that do not fit the chart height are left out, the last   |
//| one first.                                                         |
//| Compact mode ends after the buttons, so the candles are visible.   |
//|                                                                    |
//| DPI aware: fonts are in points (the OS scales them with DPI) while |
//| object positions are in pixels, so every coordinate is designed at |
//| 96 DPI and multiplied by g_panel_scale. On a Retina Mac under wine |
//| (192 DPI) the scale is 2.0. Long texts are shortened to fit their  |
//| column so nothing can overlap.                                     |
//| Drag the header to move the panel (the engine saves the position). |
//| Pure drawing: the engine fills JJPanelData and handles actions.    |
//+------------------------------------------------------------------+
#ifndef JJ_SCALP_PANEL_MQH
#define JJ_SCALP_PANEL_MQH

#include <Generic\HashMap.mqh>
#include "ScalpFlow.mqh"

#define JJ_PANEL_PREFIX     "JJS_"
#define JJ_PANEL_DETAIL     "JJS_d_"      // objects hidden in compact mode
#define JJ_PANEL_BTN_RUN    "JJS_btn_run"
#define JJ_PANEL_BTN_CLOSE  "JJS_btn_close"
#define JJ_PANEL_BTN_MIN    "JJS_btn_min"
#define JJ_PANEL_BTN_BUY    "JJS_btn_buy"
#define JJ_PANEL_BTN_SELL   "JJS_btn_sell"
#define JJ_PANEL_BTN_LESS   "JJS_btn_less"
#define JJ_PANEL_BTN_MORE   "JJS_btn_more"
#define JJ_PANEL_BTN_EXIT   "JJS_btn_exit"
#define JJ_PANEL_BTN_FOLLOW "JJS_btn_follow"  // open the signal exactly as tested
#define JJ_PANEL_BTN_VIEW   "JJS_btn_view"    // market flow or tables
#define JJ_PANEL_FLOW_IMAGE "JJS_d_flowchart"
#define JJ_PANEL_BTN_SAFE   "JJS_btn_safe"    // scalping rules ON / OFF
#define JJ_PANEL_BTN_SLOT   "JJS_btn_slot"    // how many orders share the 1% risk
#define JJ_PANEL_EDIT_LOT   "JJS_edit_lot"
#define JJ_PANEL_EDIT_GAIN  "JJS_edit_gain"
#define JJ_PANEL_BTN_UNIT   "JJS_btn_unit"    // profit target in USD or in price
#define JJ_PANEL_BTN_GAIN   "JJS_btn_gain"    // + 0, 1, 2 = preset

// layout in 96-DPI units
#define JJ_PANEL_W          594
#define JJ_PANEL_PAD        10
#define JJ_PANEL_COL        282    // width of one column
#define JJ_PANEL_COL2       302    // left edge of the right column
#define JJ_PANEL_TILE_Y     46     // left: 2 rows of 3 account tiles, right: win rate card
#define JJ_PANEL_TILE_H     29
#define JJ_PANEL_WIN_H      61     // win rate card, as high as the two tile rows
#define JJ_PANEL_ADV_Y      111     // SCALP signal (or the open trade) left, LONG signal right
#define JJ_PANEL_ADV_H      98
#define JJ_PANEL_TRADE_Y    213    // SELL / BUY row
#define JJ_PANEL_TRADE_H    28
#define JJ_PANEL_LOT_Y      245    // my lot - / box / + and the exit mode
#define JJ_PANEL_LOT_H      20
#define JJ_PANEL_GAIN_Y     269    // profit target: box and presets
#define JJ_PANEL_GAIN_H     20
#define JJ_PANEL_BTN_Y      293    // auto START / STOP, SAFE and CLOSE ALL row
#define JJ_PANEL_BTN_H      20
#define JJ_PANEL_OPEN_Y     321    // open trades (= compact height)
#define JJ_PANEL_HEAD_H     28
#define JJ_PANEL_H_BASE     398    // everything up to the open trades total
#define JJ_PANEL_H_PERF     69
#define JJ_PANEL_FLOW_MIN   100    // market flow view
#define JJ_PANEL_FLOW_MAX   190
#define JJ_PANEL_FLOW_W     366    // chart width, the facts stand to the right of it
#define JJ_PANEL_FLOW_X     388
#define JJ_PANEL_FLOW_ROWS  8
#define JJ_PANEL_H_LIVE     88
#define JJ_PANEL_H_SIG      66     // signals of today
#define JJ_PANEL_H_HIST_BASE 22    // plus 11 per row
#define JJ_PANEL_H_ACT_BASE 22     // plus 11 per row
#define JJ_PANEL_HIST_ROWS  10
#define JJ_PANEL_HIST_MIN   3
#define JJ_PANEL_ACT_MIN    2

#define JJ_PANEL_ACTION_NONE   0
#define JJ_PANEL_ACTION_RUN    1
#define JJ_PANEL_ACTION_CLOSE  2
#define JJ_PANEL_ACTION_MIN    3
#define JJ_PANEL_ACTION_BUY    4
#define JJ_PANEL_ACTION_SELL   5
#define JJ_PANEL_ACTION_LESS   6
#define JJ_PANEL_ACTION_MORE   7
#define JJ_PANEL_ACTION_EXIT   8
#define JJ_PANEL_ACTION_GAIN   9      // 9, 10, 11 = preset 0, 1, 2
#define JJ_PANEL_GAINS         3
#define JJ_PANEL_ACTION_UNIT   12
#define JJ_PANEL_ACTION_SLOT   13
#define JJ_PANEL_ACTION_SAFE   14
#define JJ_PANEL_ACTION_VIEW   15
#define JJ_PANEL_ACTION_FOLLOW 16
#define JJ_PANEL_VIEW_TABLES   0
#define JJ_PANEL_VIEW_FLOW     1

#define JJ_CLR_BG      C'11,15,22'
#define JJ_CLR_HEADER  C'19,25,35'
#define JJ_CLR_BORDER  C'34,42,56'
#define JJ_CLR_TEXT    C'230,235,242'
#define JJ_CLR_MUTED   C'148,160,178'
#define JJ_CLR_DIM     C'112,124,143'
#define JJ_CLR_GREEN   C'38,194,129'
#define JJ_CLR_RED     C'242,92,92'
#define JJ_CLR_AMBER   C'240,173,60'
#define JJ_CLR_BLUE    C'96,165,250'
#define JJ_CLR_GREY    C'58,70,90'      // button without a state, never a text colour
#define JJ_CLR_TRACK   C'30,38,51'
#define JJ_CLR_BTN_TXT C'255,255,255'
#define JJ_CLR_BTN_AUTO C'37,99,235'
#define JJ_CLR_BTN_STOP C'180,83,9'
#define JJ_CLR_BTN_BUY  C'20,134,84'    // white text stays readable on both
#define JJ_CLR_BTN_SELL C'200,52,58'
#define JJ_CLR_TINT_G   C'16,50,40'     // quiet state background, text in the full colour
#define JJ_CLR_TINT_R   C'60,28,34'
#define JJ_CLR_TINT_A   C'58,43,18'

#define JJ_PANEL_STATUS_STOPPED 0
#define JJ_PANEL_STATUS_RUNNING 1
#define JJ_PANEL_STATUS_PAUSED  2
#define JJ_PANEL_STATUS_OFFLINE 3

#define JJ_PANEL_GRID       4
#define JJ_PANEL_TILES      6
#define JJ_PANEL_TF         5    // M5, M15, H1, H4, D1
#define JJ_PANEL_RISK       8
#define JJ_PANEL_STEPS      6
#define JJ_PANEL_SIG_ROWS   3
#define JJ_PANEL_SIG_CELLS  5    // time, side, entry, result, money
#define JJ_PANEL_SIG        15
#define JJ_PANEL_PERF       12   // 4 values x 3 periods
#define JJ_PANEL_POS_ROWS   4
#define JJ_PANEL_POS_CELLS  10   // side+lot, who+age, entry, now, SL, money, TP, money, R, P/L
#define JJ_PANEL_POS        40
#define JJ_PANEL_HIST_CELLS 7    // time, side, lots, entry, exit, how, P/L
#define JJ_PANEL_HIST       70   // 10 rows
#define JJ_PANEL_ACT        5

// what fits below the open trades
struct JJPanelFit
  {
   int hist;     // rows
   int act;      // rows
   int sig;      // 1 = shown
   int perf;     // 1 = shown
   int live;
   int flow;     // height of the market flow view, 0 = tables
   int height;
  };

// the part that moves with every price ("" = keep the text of the full refresh)
struct JJPanelLive
  {
   int    pct;             // how far the SCALP setup is, not a win chance
   string setup;
   string market;
   color  market_clr;
   color  bar_clr;
   string head;
   string strength;
   string why;
  };

struct JJPanelData
  {
   int    status;
   bool   running;
   bool   signal_only;     // auto sends signals, no orders
   bool   has_trades;
   string close_text;
   string exit_text;
   string slot_text;
   string safe_text;
   string follow_text;
   color  follow_clr;
   bool   safe_on;
   double gain;            // profit target in price
   bool   gain_on;         // target is in use for the buttons
   string gain_note;
   string gain_unit;
   string lot_note;
   color  lot_note_clr;
   string subtitle;
   int    adv_action;
   string adv_head;
   string adv_strength;
   string adv_plan;
   string adv_reason;
   string adv_wait;
   string adv_next;        // time of the next entry
   string adv_note;        // the plan to write down
   bool   step[JJ_PANEL_STEPS];
   string steps_text;
   string sit_head;        // market situation: GOOD, CAREFUL, BAD
   color  sit_clr;
   string sig[JJ_PANEL_SIG];
   color  sig_clr[JJ_PANEL_SIG];
   string sig_total;
   string sig_net;
   color  sig_net_clr;
   JJPanelLive live;
   int    long_action;
   string long_head;
   string long_strength;
   string long_plan;
   int    long_tf[JJ_PANEL_TF];   // +1 up, -1 down, 0 none
   int    hint;            // +1 / -1 = dim the other button
   string sell_text;
   string buy_text;
   string status_note;
   string heartbeat;
   string flow_label;
   int    flow_score;
   color  flow_color;
   string grid[JJ_PANEL_GRID];
   color  grid_clr[JJ_PANEL_GRID];
   string next_entry;
   color  next_entry_clr;
   string perf[JJ_PANEL_PERF];
   color  perf_clr[JJ_PANEL_PERF];
   string tile[JJ_PANEL_TILES];
   color  tile_clr[JJ_PANEL_TILES];
   string risk[JJ_PANEL_RISK];
   color  risk_clr[JJ_PANEL_RISK];
   JJFlowView flow;
   bool   flow_draw;         // time to redraw the chart
   string flow_head;
   color  flow_head_clr;
   int    flow_gauge;        // -100 .. +100
   string flow_row[JJ_PANEL_FLOW_ROWS];
   color  flow_row_clr[JJ_PANEL_FLOW_ROWS];
   string flow_note[2];
   string perf_extra;
   string win_today;         // win rate card
   color  win_clr;
   string win_count;
   string win_cell[3];       // 7 days, 30 days, break-even
   color  win_cell_clr[3];
   double win_part;          // 0..100, -1 = no trades today
   double win_need;          // 0..100, -1 = not known
   string day_text;
   color  day_clr;
   string one_text;        // my orders today: one at a time against several at once
   color  one_clr;
   string many_text;
   color  many_clr;
   string pos[JJ_PANEL_POS];
   color  pos_clr[JJ_PANEL_POS];
   string total_text;
   color  total_clr;
   string total_pnl;
   color  total_pnl_clr;
   string hist[JJ_PANEL_HIST];
   color  hist_clr[JJ_PANEL_HIST];
   string act[JJ_PANEL_ACT];
   color  act_clr[JJ_PANEL_ACT];
  };

int    g_panel_x = 12;
int    g_panel_y = 30;
bool   g_panel_compact = false;
double g_panel_scale = 1.0;
double g_panel_font = 1.0;         // below 1 when the chart is too narrow
CCanvas g_flow_canvas;
int    g_panel_view = JJ_PANEL_VIEW_FLOW;
int    g_panel_flow_h = 0;         // height of the flow view now, 0 = not shown
int    g_panel_percent = 0;        // the size the user asked for, 0 = screen DPI
long   g_panel_fit_w = -1;         // chart width the layout was built for
long   g_panel_fit_px = -1;        // chart height the layout was built for
bool   g_panel_dragging = false;
string g_panel_lot_text = "0.01";   // shown in the lot box; never rewritten while typing
string g_panel_gain_text = "0.50";
bool   g_panel_mouse_down = false;
bool   g_panel_scroll_off = false;  // chart scrolling paused while the mouse is on the header
int    g_panel_grab_x = 0;          // mouse offset inside the panel, pixels
int    g_panel_grab_y = 0;

// analysis rows (single column: key left, value right)
string JJ_PANEL_GRID_KEY[JJ_PANEL_GRID] =
  {"Structure M5", "Key levels", "Learning", "News"};
string JJ_PANEL_FLOW_KEY[JJ_PANEL_FLOW_ROWS] =
  {"Trend M5 M15 H1", "Last 15 minutes", "Place in the hour", "Speed", "Shape, 30 minutes", "Next 15 min, usual travel",
   "Spread costs", "Past: next 15 min closed up"};
string JJ_PANEL_TILE_KEY[JJ_PANEL_TILES] =
  {"BALANCE", "EQUITY", "TODAY", "FREE MARGIN", "SPREAD", "MARKET NOW"};
string JJ_PANEL_RISK_KEY[JJ_PANEL_RISK] =
  {"BUY button", "SELL button", "Next click risks", "Spread costs", "Largest lot now", "Open trades can lose",
   "Daily loss limit", "Lesson today"};
string JJ_PANEL_STEP_KEY[JJ_PANEL_STEPS] =
  {"1 HOURS", "2 SPREAD", "3 CALM", "4 NEWS OK", "5 DISTANCE", "6 ALLOWED"};
double JJ_PANEL_GAIN_VALUE[JJ_PANEL_GAINS] = {0.0, 0.50, 1.00};   // 0 = ANY profit
int    JJ_PANEL_PERF_X[4] = {424, 466, 518, 584};                              // right edges
int    JJ_PANEL_POS_X[10] = {10, 72, 182, 236, 290, 344, 398, 452, 506, 584};   // first two are left edges
int    JJ_PANEL_SIG_X[5] = {10, 45, 122, 200, 292};                            // first two are left edges
int    JJ_PANEL_HIST_X[7] = {10, 45, 114, 162, 210, 247, 292};                 // first two are left edges

// column character budgets (keep text inside its column)
#define JJ_FIT_NOTE     80
#define JJ_FIT_GRID     46
#define JJ_FIT_ENTRY    46
#define JJ_FIT_EXTRA    64
#define JJ_FIT_ACT      70
#define JJ_FIT_FLOW     22
#define JJ_FIT_PLAN     58
#define JJ_FIT_NEXT     62
#define JJ_FIT_RISK     42

// ObjectFind waits until the chart has drawn everything before it answers. The panel asked about 100 times per
// refresh, and stops and messages had to wait behind the drawing. So the panel remembers its own objects and
// what they show, and writes only what changed.
#define JJ_PANEL_FIT_MS  2000     // chart size and leftovers are checked at most this often
CHashMap<string, string> g_panel_shown;
uint g_panel_fit_ms = 0;

bool JJ_PanelKnown(const string name)
  {
   return(g_panel_shown.ContainsKey(name));
  }

void JJ_PanelRemember(const string name)
  {
   if(!g_panel_shown.Add(name, ""))
      g_panel_shown.TrySetValue(name, "");
  }

// false = not on the panel (section left out) or it already shows exactly this
bool JJ_PanelChanged(const string name, const string what)
  {
   string shown = "";
   if(!g_panel_shown.TryGetValue(name, shown) || shown == what)
      return(false);
   g_panel_shown.TrySetValue(name, what);
   return(true);
  }

// removes the whole panel, the chart picture and its memory first
void JJ_PanelClear()
  {
   g_panel_shown.Clear();
   g_flow_canvas.Destroy();
   g_panel_flow_h = 0;
   ObjectsDeleteAll(0, JJ_PANEL_PREFIX);
  }

//--- scale ----------------------------------------------------------------
double JJ_PanelAutoScale(const int percent)
  {
   if(percent > 0)
      return(MathMax(0.5, MathMin(4.0, percent / 100.0)));
   int dpi = (int)TerminalInfoInteger(TERMINAL_SCREEN_DPI);
   if(dpi <= 0)
      dpi = 96;
   return(MathMax(1.0, MathMin(4.0, dpi / 96.0)));
  }

int JJ_PanelPx(const int units)
  {
   return((int)MathRound(units * g_panel_scale));
  }

string JJ_PanelFit(const string text, const int max_chars)
  {
   if(StringLen(text) <= max_chars)
      return(text);
   return(StringSubstr(text, 0, max_chars - 2) + "..");
  }

// font size, smaller when the whole panel had to shrink
int JJ_PanelFont(const int size)
  {
   return((int)MathMax(5, MathFloor(size * g_panel_font)));
  }

//--- primitives -------------------------------------------------------------
void JJ_PanelBase(const string name, const int x, const int y, const long zorder)
  {
   JJ_PanelRemember(name);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, JJ_PanelPx(g_panel_x + x));
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, JJ_PanelPx(g_panel_y + y));
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, zorder);
   bool hidden = g_panel_compact && StringFind(name, JJ_PANEL_DETAIL) == 0;
   ObjectSetInteger(0, name, OBJPROP_TIMEFRAMES, hidden ? OBJ_NO_PERIODS : OBJ_ALL_PERIODS);
  }

void JJ_PanelRect(const string name, const int x, const int y,
                  const int w, const int h, const color bg, const color border)
  {
   if(!JJ_PanelKnown(name))
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   JJ_PanelBase(name, x, y, 0);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, MathMax(1, JJ_PanelPx(w)));
   ObjectSetInteger(0, name, OBJPROP_YSIZE, MathMax(1, JJ_PanelPx(h)));
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
  }

void JJ_PanelLabel(const string name, const int x, const int y, const string text,
                   const color clr, const int size, const bool bold,
                   const ENUM_ANCHOR_POINT anchor)
  {
   if(!JJ_PanelKnown(name))
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   JJ_PanelBase(name, x, y, 1);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, JJ_PanelFont(size));
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetString(0, name, OBJPROP_TEXT, text == "" ? " " : text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

void JJ_PanelButton(const string name, const int x, const int y, const int w,
                    const int h, const string text, const color bg, const int size)
  {
   if(!JJ_PanelKnown(name))
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   JJ_PanelBase(name, x, y, 10);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, JJ_PanelPx(w));
   ObjectSetInteger(0, name, OBJPROP_YSIZE, JJ_PanelPx(h));
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, JJ_CLR_BTN_TXT);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, JJ_PanelFont(size));
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
  }

void JJ_PanelEdit(const string name, const int x, const int y, const int w, const int h,
                  const string text)
  {
   if(!JJ_PanelKnown(name))
      ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0);
   JJ_PanelBase(name, x, y, 10);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, MathMax(1, JJ_PanelPx(w)));
   ObjectSetInteger(0, name, OBJPROP_YSIZE, MathMax(1, JJ_PanelPx(h)));
   ObjectSetInteger(0, name, OBJPROP_READONLY, false);
   ObjectSetInteger(0, name, OBJPROP_ALIGN, ALIGN_CENTER);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, JJ_CLR_TRACK);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, JJ_CLR_BORDER);
   ObjectSetInteger(0, name, OBJPROP_COLOR, JJ_CLR_BTN_TXT);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, JJ_PanelFont(8));
   ObjectSetString(0, name, OBJPROP_TEXT, text);
  }

void JJ_PanelSetLot(const string text)
  {
   g_panel_lot_text = text;
   if(JJ_PanelKnown(JJ_PANEL_EDIT_LOT))
      ObjectSetString(0, JJ_PANEL_EDIT_LOT, OBJPROP_TEXT, text);
  }

void JJ_PanelSetGain(const string text)
  {
   g_panel_gain_text = text;
   if(JJ_PanelKnown(JJ_PANEL_EDIT_GAIN))
      ObjectSetString(0, JJ_PANEL_EDIT_GAIN, OBJPROP_TEXT, text);
  }

void JJ_PanelSet(const string name, const string text, const color clr)
  {
   if(!JJ_PanelChanged(name, text + "|" + IntegerToString((int)clr)))
      return;
   ObjectSetString(0, name, OBJPROP_TEXT, text == "" ? " " : text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

// strip behind the headings of a table
void JJ_PanelDivider(const string id, const int x, const int y, const int w)
  {
   JJ_PanelRect(JJ_PANEL_DETAIL + "div_" + id, x - 4, y + 3, w + 8, 13, JJ_CLR_HEADER, JJ_CLR_HEADER);
  }

void JJ_PanelPaintRect(const string name, const color bg)
  {
   if(!JJ_PanelChanged(name, "|" + IntegerToString((int)bg)))
      return;
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, bg);
  }

void JJ_PanelPaintButton(const string name, const string text, const color bg, const color text_clr)
  {
   if(!JJ_PanelChanged(name, text + "|" + IntegerToString((int)bg) + "|" + IntegerToString((int)text_clr)))
      return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, text_clr);
  }

// quiet chip: tinted background, text in the full colour, 0 = no state
void JJ_PanelChip(const string rect, const string label, const string text, const int state)
  {
   JJ_PanelPaintRect(rect, state > 0 ? JJ_CLR_TINT_G : (state < 0 ? JJ_CLR_TINT_R : JJ_CLR_TRACK));
   JJ_PanelSet(label, text, state > 0 ? JJ_CLR_GREEN : (state < 0 ? JJ_CLR_RED : JJ_CLR_MUTED));
  }

void JJ_PanelHeading(const string name, const int x, const int y, const string text,
                     const ENUM_ANCHOR_POINT anchor)
  {
   JJ_PanelLabel(name, x, y, text, JJ_CLR_DIM, 6, true, anchor);
  }

void JJ_PanelSection(const string name, const int x, const int y, const string text)
  {
   JJ_PanelLabel(name, x, y, text, JJ_CLR_MUTED, 6, true, ANCHOR_LEFT_UPPER);
  }

//--- moving -------------------------------------------------------------------
void JJ_PanelClamp(int &x, int &y)
  {
   long width = ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   long height = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(width > 0)
      x = (int)MathMin(x, width / g_panel_scale - JJ_PANEL_W);
   if(height > 0)
      y = (int)MathMin(y, height / g_panel_scale - (g_panel_compact ? JJ_PANEL_OPEN_Y : JJ_PANEL_H_BASE));   // buttons stay visible
   x = MathMax(0, x);
   y = MathMax(0, y);
  }

void JJ_PanelScroll(const bool allowed)
  {
   if(allowed != g_panel_scroll_off)
      return;   // already in that state
   ChartSetInteger(0, CHART_MOUSE_SCROLL, allowed);
   g_panel_scroll_off = !allowed;
  }

// mouse move event: returns true when a drag has just ended
bool JJ_PanelMouse(const int mouse_x, const int mouse_y, const bool left_down)
  {
   int px = JJ_PanelPx(g_panel_x);
   int py = JJ_PanelPx(g_panel_y);
   bool on_header = mouse_x >= px && mouse_x < px + JJ_PanelPx(JJ_PANEL_W - (g_panel_compact ? 34 : 96)) &&
                    mouse_y >= py && mouse_y < py + JJ_PanelPx(JJ_PANEL_HEAD_H);
   bool pressed = left_down && !g_panel_mouse_down;
   g_panel_mouse_down = left_down;

   if(g_panel_dragging)
     {
      int x = (int)MathRound((mouse_x - g_panel_grab_x) / g_panel_scale);
      int y = (int)MathRound((mouse_y - g_panel_grab_y) / g_panel_scale);
      JJ_PanelClamp(x, y);
      int dx = JJ_PanelPx(x) - px;
      int dy = JJ_PanelPx(y) - py;
      if(dx != 0 || dy != 0)
        {
         for(int i = ObjectsTotal(0) - 1; i >= 0; i--)
           {
            string name = ObjectName(0, i);
            if(StringFind(name, JJ_PANEL_PREFIX) != 0)
               continue;
            ObjectSetInteger(0, name, OBJPROP_XDISTANCE,
                             ObjectGetInteger(0, name, OBJPROP_XDISTANCE) + dx);
            ObjectSetInteger(0, name, OBJPROP_YDISTANCE,
                             ObjectGetInteger(0, name, OBJPROP_YDISTANCE) + dy);
           }
         g_panel_x = x;
         g_panel_y = y;
         ChartRedraw();
        }
      if(left_down)
         return(false);
      g_panel_dragging = false;
      JJ_PanelScroll(true);
      // rebuild once: exact pixels and the sections that fit at the new height
      JJ_PanelClear();
      JJ_PanelCreate(g_panel_x, g_panel_y, g_panel_compact,
                     g_panel_percent);
      return(true);
     }
   if(on_header && pressed)
     {
      g_panel_dragging = true;
      g_panel_grab_x = mouse_x - px;
      g_panel_grab_y = mouse_y - py;
     }
   JJ_PanelScroll(!on_header || (left_down && !g_panel_dragging));
   return(false);
  }

//--- layout -------------------------------------------------------------------
// room = free height below the open trades
void JJ_PanelChoose(JJPanelFit &f, const int room, const bool compact, const int view)
  {
   f.hist = 0;
   f.act = 0;
   f.sig = 0;
   f.perf = 0;
   f.live = 0;
   f.flow = 0;
   f.height = 0;
   if(compact)
      return;
   if(view == JJ_PANEL_VIEW_FLOW)
     {
      if(room >= JJ_PANEL_FLOW_MIN)
         f.flow = room < JJ_PANEL_FLOW_MAX ? room : JJ_PANEL_FLOW_MAX;
      f.height = f.flow;
      return;
     }
   int left = 0;
   if(room >= JJ_PANEL_H_HIST_BASE + JJ_PANEL_HIST_MIN * 11)
     {
      f.sig = room >= JJ_PANEL_H_SIG + JJ_PANEL_H_HIST_BASE + JJ_PANEL_HIST_MIN * 11 ? 1 : 0;
      f.hist = (room - f.sig * JJ_PANEL_H_SIG - JJ_PANEL_H_HIST_BASE) / 11;
      if(f.hist > JJ_PANEL_HIST_ROWS)
         f.hist = JJ_PANEL_HIST_ROWS;
      left = f.sig * JJ_PANEL_H_SIG + JJ_PANEL_H_HIST_BASE + f.hist * 11;
     }
   if(f.hist > 0 && room - left >= JJ_PANEL_H_ACT_BASE + JJ_PANEL_ACT_MIN * 11)
     {
      f.act = (room - left - JJ_PANEL_H_ACT_BASE) / 11;
      if(f.act > JJ_PANEL_ACT)
         f.act = JJ_PANEL_ACT;
      left += JJ_PANEL_H_ACT_BASE + f.act * 11;
     }
   int right = 0;
   if(room >= JJ_PANEL_H_PERF)
     {
      f.perf = 1;
      right = JJ_PANEL_H_PERF;
      if(room >= right + JJ_PANEL_H_LIVE)
        {
         f.live = 1;
         right += JJ_PANEL_H_LIVE;
        }
     }
   f.height = left > right ? left : right;
  }

void JJ_PanelCreate(const int x, const int y, const bool compact, const int scale_percent)
  {
   g_panel_x = x;
   g_panel_y = y;
   g_panel_compact = compact;
   g_panel_percent = scale_percent;
   g_panel_scale = JJ_PanelAutoScale(scale_percent);
   g_panel_font = 1.0;
   int w = JJ_PANEL_W;
   int p = JJ_PANEL_PAD;
   int right = w - p;
   int col = JJ_PANEL_COL;
   int two = JJ_PANEL_COL2;
   int left_end = p + col;

   // too narrow a chart: everything smaller together, nothing cut off
   g_panel_fit_w = ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   g_panel_fit_px = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);
   if(g_panel_fit_w > 0 && g_panel_fit_w < (w + 4) * g_panel_scale)
     {
      g_panel_font = MathMax(0.5, g_panel_fit_w / ((w + 4) * g_panel_scale));
      g_panel_scale *= g_panel_font;
     }
   JJ_PanelClamp(g_panel_x, g_panel_y);

   // choose the sections that fit below the panel's top edge
   int room = 100000;   // chart not laid out yet: show everything, re-fit later
   if(g_panel_fit_px > 0)
      room = (int)(g_panel_fit_px / g_panel_scale) - g_panel_y - 4 - JJ_PANEL_H_BASE;
   JJPanelFit fit;
   JJ_PanelChoose(fit, room, compact, g_panel_view);
   int h = compact ? JJ_PANEL_OPEN_Y : JJ_PANEL_H_BASE + fit.height;

   // frame + header
   JJ_PanelRect(JJ_PANEL_PREFIX + "bg", 0, 0, w, h, JJ_CLR_BG, JJ_CLR_BORDER);
   JJ_PanelRect(JJ_PANEL_PREFIX + "head", 0, 0, w, JJ_PANEL_HEAD_H, JJ_CLR_HEADER, JJ_CLR_BORDER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "title", p, 6, "JJ SCALPER PRO", JJ_CLR_TEXT, 10, true,
                 ANCHOR_LEFT_UPPER);
   JJ_PanelRect(JJ_PANEL_PREFIX + "pill", p + 132, 6, 58, 16, JJ_CLR_TRACK, JJ_CLR_TRACK);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "pill_t", p + 161, 8, "LOADING", JJ_CLR_MUTED, 7, true, ANCHOR_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "sub", w - (compact ? 36 : 98), 8, "", JJ_CLR_AMBER, 7, true,
                 ANCHOR_RIGHT_UPPER);
   if(!compact)
      JJ_PanelButton(JJ_PANEL_BTN_VIEW, w - 90, 6, 56, 16,
                     g_panel_view == JJ_PANEL_VIEW_FLOW ? "TABLES" : "FLOW", JJ_CLR_GREY, 7);
   JJ_PanelButton(JJ_PANEL_BTN_MIN, w - 28, 6, 18, 16, compact ? "+" : "-", JJ_CLR_TRACK, 8);

   // last message
   JJ_PanelLabel(JJ_PANEL_PREFIX + "note", p, 32, "", JJ_CLR_MUTED, 7, false, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "beat", right, 33, "", JJ_CLR_DIM, 6, false, ANCHOR_RIGHT_UPPER);

   // account: two rows of three
   for(int i = 0; i < JJ_PANEL_TILES; i++)
     {
      int tx = p + (i % 3) * 96;
      int ty = JJ_PANEL_TILE_Y + (i / 3) * (JJ_PANEL_TILE_H + 3);
      JJ_PanelRect(JJ_PANEL_PREFIX + "tile" + IntegerToString(i), tx, ty, 90, JJ_PANEL_TILE_H,
                   JJ_CLR_HEADER, JJ_CLR_BORDER);
      JJ_PanelHeading(JJ_PANEL_PREFIX + "tk" + IntegerToString(i), tx + 6, ty + 3,
                      JJ_PANEL_TILE_KEY[i], ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_PREFIX + "tv" + IntegerToString(i), tx + 6, ty + 12, "-",
                    JJ_CLR_TEXT, 9, true, ANCHOR_LEFT_UPPER);
     }

   // win rate, with the rate that is needed to break even
   int wy = JJ_PANEL_TILE_Y;
   JJ_PanelRect(JJ_PANEL_PREFIX + "win_bg", two, wy, col, JJ_PANEL_WIN_H, JJ_CLR_HEADER, JJ_CLR_BORDER);
   JJ_PanelHeading(JJ_PANEL_PREFIX + "win_k", two + 6, wy + 4, "WIN RATE TODAY", ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "win_v", two + 5, wy + 12, "-", JJ_CLR_TEXT, 17, true, ANCHOR_LEFT_UPPER);
   string win_head[3] = {"7 DAYS", "30 DAYS", "BREAK-EVEN"};
   int win_x[3] = {158, 208, 276};
   for(int i = 0; i < 3; i++)
     {
      JJ_PanelHeading(JJ_PANEL_PREFIX + "wk" + IntegerToString(i), two + win_x[i], wy + 16, win_head[i],
                      ANCHOR_RIGHT_UPPER);
      JJ_PanelLabel(JJ_PANEL_PREFIX + "wv" + IntegerToString(i), two + win_x[i], wy + 25, "-", JJ_CLR_TEXT, 9,
                    true, ANCHOR_RIGHT_UPPER);
     }
   JJ_PanelLabel(JJ_PANEL_PREFIX + "win_c", right - 6, wy + 3, "", JJ_CLR_MUTED, 7, true, ANCHOR_RIGHT_UPPER);
   JJ_PanelRect(JJ_PANEL_PREFIX + "win_bar", two + 6, wy + 42, col - 12, 4, JJ_CLR_TRACK, JJ_CLR_TRACK);
   JJ_PanelRect(JJ_PANEL_PREFIX + "win_fill", two + 6, wy + 42, 1, 4, JJ_CLR_TRACK, JJ_CLR_TRACK);
   JJ_PanelRect(JJ_PANEL_PREFIX + "win_tick", two + 6, wy + 40, 2, 8, JJ_CLR_TRACK, JJ_CLR_TRACK);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "pextra", two + 6, wy + 50, "", JJ_CLR_MUTED, 6, false, ANCHOR_LEFT_UPPER);

   // signals: scalp left, long hold right
   int ay = JJ_PANEL_ADV_Y;
   JJ_PanelRect(JJ_PANEL_PREFIX + "adv_bg", p, ay, col, JJ_PANEL_ADV_H, JJ_CLR_HEADER, JJ_CLR_BORDER);
   JJ_PanelRect(JJ_PANEL_PREFIX + "long_bg", two, ay, col, 50, JJ_CLR_HEADER, JJ_CLR_BORDER);
   JJ_PanelRect(JJ_PANEL_PREFIX + "step_bg", two, ay + 53, col, JJ_PANEL_ADV_H - 53, JJ_CLR_HEADER, JJ_CLR_BORDER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_h", p + 6, ay + 2, "LOADING", JJ_CLR_MUTED, 10, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_s", left_end - 6, ay + 5, "", JJ_CLR_MUTED, 7, true, ANCHOR_RIGHT_UPPER);
   JJ_PanelRect(JJ_PANEL_PREFIX + "adv_bar", p + 6, ay + 19, col - 12, 4, JJ_CLR_TRACK, JJ_CLR_TRACK);
   JJ_PanelRect(JJ_PANEL_PREFIX + "adv_fill", p + 6, ay + 19, 1, 4, JJ_CLR_GREY, JJ_CLR_GREY);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_k", p + 6, ay + 25, "", JJ_CLR_TEXT, 7, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_m", left_end - 6, ay + 25, "", JJ_CLR_MUTED, 7, true, ANCHOR_RIGHT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_p", p + 6, ay + 36, "", JJ_CLR_TEXT, 7, false, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_r", p + 6, ay + 47, "", JJ_CLR_MUTED, 7, false, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_w", p + 6, ay + 58, "", JJ_CLR_MUTED, 7, false, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_t", p + 6, ay + 69, "", JJ_CLR_TEXT, 7, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_o", p + 6, ay + 79, "", JJ_CLR_TEXT, 7, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "adv_n", p + 6, ay + 89,
                 "Live % is not a win chance. BUY won ~60% in tests, not proven live", JJ_CLR_DIM, 6, false,
                 ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "long_h", two + 6, ay + 2, "LONG", JJ_CLR_MUTED, 10, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "long_s", right - 6, ay + 5, "", JJ_CLR_MUTED, 7, true, ANCHOR_RIGHT_UPPER);
   string frames[JJ_PANEL_TF] = {"M5", "M15", "H1", "H4", "D1"};
   for(int i = 0; i < JJ_PANEL_TF; i++)
     {
      int fx = two + 6 + i * 55;
      JJ_PanelRect(JJ_PANEL_PREFIX + "lf" + IntegerToString(i), fx, ay + 21, 50, 13, JJ_CLR_TRACK, JJ_CLR_TRACK);
      JJ_PanelLabel(JJ_PANEL_PREFIX + "lt" + IntegerToString(i), fx + 25, ay + 22, frames[i], JJ_CLR_BTN_TXT, 7,
                    true, ANCHOR_UPPER);
     }
   JJ_PanelLabel(JJ_PANEL_PREFIX + "long_p", two + 6, ay + 38, "", JJ_CLR_TEXT, 7, false, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "sit", two + 6, ay + 52, "MARKET -", JJ_CLR_MUTED, 9, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "step_s", right - 6, ay + 55, "", JJ_CLR_TEXT, 7, true, ANCHOR_RIGHT_UPPER);
   for(int i = 0; i < JJ_PANEL_STEPS; i++)
     {
      int sx = two + 6 + (i % 3) * 91;
      int sy = ay + 67 + (i / 3) * 14;
      JJ_PanelRect(JJ_PANEL_PREFIX + "sr" + IntegerToString(i), sx, sy, 88, 12, JJ_CLR_TRACK, JJ_CLR_TRACK);
      JJ_PanelLabel(JJ_PANEL_PREFIX + "st" + IntegerToString(i), sx + 44, sy, JJ_PANEL_STEP_KEY[i],
                    JJ_CLR_BTN_TXT, 7, true, ANCHOR_UPPER);
     }

   // left: trade by hand (SELL left, BUY right), then the auto-trading controls
   int bw = (col - 10) / 3;
   JJ_PanelButton(JJ_PANEL_BTN_SELL, p, JJ_PANEL_TRADE_Y, bw, JJ_PANEL_TRADE_H, "SELL", JJ_CLR_RED, 8);
   JJ_PanelButton(JJ_PANEL_BTN_FOLLOW, p + bw + 5, JJ_PANEL_TRADE_Y, bw, JJ_PANEL_TRADE_H, "NO SIGNAL", JJ_CLR_TRACK, 8);
   JJ_PanelButton(JJ_PANEL_BTN_BUY, p + 2 * (bw + 5), JJ_PANEL_TRADE_Y, bw, JJ_PANEL_TRADE_H, "BUY", JJ_CLR_GREEN, 8);
   JJ_PanelButton(JJ_PANEL_BTN_LESS, p, JJ_PANEL_LOT_Y, 22, JJ_PANEL_LOT_H, "-", JJ_CLR_TRACK, 9);
   JJ_PanelEdit(JJ_PANEL_EDIT_LOT, p + 25, JJ_PANEL_LOT_Y, 48, JJ_PANEL_LOT_H, g_panel_lot_text);
   JJ_PanelButton(JJ_PANEL_BTN_MORE, p + 76, JJ_PANEL_LOT_Y, 22, JJ_PANEL_LOT_H, "+", JJ_CLR_TRACK, 9);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "lot_n", p + 102, JJ_PANEL_LOT_Y + 5, "my lot", JJ_CLR_MUTED, 6,
                 false, ANCHOR_LEFT_UPPER);
   JJ_PanelButton(JJ_PANEL_BTN_SLOT, left_end - 127, JJ_PANEL_LOT_Y, 30, JJ_PANEL_LOT_H, "x4", JJ_CLR_TRACK, 7);
   JJ_PanelButton(JJ_PANEL_BTN_EXIT, left_end - 94, JJ_PANEL_LOT_Y, 94, JJ_PANEL_LOT_H, "EXIT", JJ_CLR_TRACK, 7);
   JJ_PanelButton(JJ_PANEL_BTN_UNIT, p, JJ_PANEL_GAIN_Y, 40, JJ_PANEL_GAIN_H, "USD", JJ_CLR_TRACK, 7);
   JJ_PanelEdit(JJ_PANEL_EDIT_GAIN, p + 43, JJ_PANEL_GAIN_Y, 43, JJ_PANEL_GAIN_H, g_panel_gain_text);
   for(int i = 0; i < JJ_PANEL_GAINS; i++)
      JJ_PanelButton(JJ_PANEL_BTN_GAIN + IntegerToString(i), p + 89 + i * 41, JJ_PANEL_GAIN_Y, 38,
                     JJ_PANEL_GAIN_H,
                     JJ_PANEL_GAIN_VALUE[i] > 0.0 ? DoubleToString(JJ_PANEL_GAIN_VALUE[i], 2) : "ANY",
                     JJ_CLR_TRACK, 7);
   JJ_PanelLabel(JJ_PANEL_PREFIX + "gain_n", left_end, JJ_PANEL_GAIN_Y + 5, "", JJ_CLR_MUTED, 7, true,
                 ANCHOR_RIGHT_UPPER);
   JJ_PanelButton(JJ_PANEL_BTN_RUN, p, JJ_PANEL_BTN_Y, 76, JJ_PANEL_BTN_H, "START AUTO", JJ_CLR_BTN_AUTO, 7);
   JJ_PanelButton(JJ_PANEL_BTN_SAFE, p + 80, JJ_PANEL_BTN_Y, 76, JJ_PANEL_BTN_H, "SAFE", JJ_CLR_GREY, 7);
   JJ_PanelButton(JJ_PANEL_BTN_CLOSE, p + 160, JJ_PANEL_BTN_Y, col - 160, JJ_PANEL_BTN_H, "CLOSE ALL",
                  JJ_CLR_GREY, 7);

   // right: what the next click may do and can cost
   JJ_PanelRect(JJ_PANEL_PREFIX + "risk_bg", two, JJ_PANEL_TRADE_Y, col, 102, JJ_CLR_HEADER, JJ_CLR_BORDER);
   JJ_PanelSection(JJ_PANEL_PREFIX + "sec_risk", two + 6, JJ_PANEL_TRADE_Y + 3, "RISK AND SAFETY");
   for(int i = 0; i < JJ_PANEL_RISK; i++)
     {
      int ry = JJ_PANEL_TRADE_Y + 13 + i * 11;
      JJ_PanelLabel(JJ_PANEL_PREFIX + "rk" + IntegerToString(i), two + 6, ry, JJ_PANEL_RISK_KEY[i], JJ_CLR_MUTED,
                    7, false, ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_PREFIX + "rv" + IntegerToString(i), right - 6, ry, "-", JJ_CLR_TEXT, 7, true,
                    ANCHOR_RIGHT_UPPER);
     }
   if(compact)
     {
      ChartRedraw();
      return;
     }

   // open trades over the full width
   int top = JJ_PANEL_OPEN_Y;
   JJ_PanelDivider("open", p, top - 2, w - 2 * p);
   JJ_PanelSection(JJ_PANEL_DETAIL + "sec_open", p, top + 4, "OPEN TRADES");
   string open_head[10] = {"", "", "ENTRY", "NOW", "SL", "AT SL", "TP", "AT TP", "R", "P/L"};
   for(int c = 2; c < JJ_PANEL_POS_CELLS; c++)
      JJ_PanelHeading(JJ_PANEL_DETAIL + "oh" + IntegerToString(c), JJ_PANEL_POS_X[c], top + 4,
                      open_head[c], ANCHOR_RIGHT_UPPER);
   for(int i = 0; i < JJ_PANEL_POS; i++)
     {
      int c = i % JJ_PANEL_POS_CELLS;
      JJ_PanelLabel(JJ_PANEL_DETAIL + "ov" + IntegerToString(i), JJ_PANEL_POS_X[c],
                    top + 16 + (i / JJ_PANEL_POS_CELLS) * 11, "", JJ_CLR_TEXT, 7, c == 0 || c == 9,
                    c < 2 ? ANCHOR_LEFT_UPPER : ANCHOR_RIGHT_UPPER);
     }
   JJ_PanelLabel(JJ_PANEL_DETAIL + "total", p, top + 62, "", JJ_CLR_DIM, 7, true, ANCHOR_LEFT_UPPER);
   JJ_PanelLabel(JJ_PANEL_DETAIL + "total_v", right, top + 62, "", JJ_CLR_TEXT, 7, true, ANCHOR_RIGHT_UPPER);

   // market flow: line chart left, facts right
   int at = JJ_PANEL_H_BASE;
   g_panel_flow_h = fit.flow;
   if(fit.flow > 0)
     {
      JJ_PanelDivider("flow", p, at - 1, JJ_PANEL_FLOW_W);
      JJ_PanelSection(JJ_PANEL_DETAIL + "sec_flow", p, at + 5, "MARKET FLOW, LAST 2 HOURS");
      JJ_PanelLabel(JJ_PANEL_DETAIL + "fl_k1", p + 214, at + 5, "price", JJ_CLR_BLUE, 6, true, ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_DETAIL + "fl_k2", p + 244, at + 5, "EMA21", JJ_CLR_AMBER, 6, true, ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_DETAIL + "fl_k3", p + JJ_PANEL_FLOW_W, at + 5, "grey = usual travel", JJ_CLR_MUTED, 6,
                    false, ANCHOR_RIGHT_UPPER);
      if(g_flow_canvas.CreateBitmapLabel(0, 0, JJ_PANEL_FLOW_IMAGE, JJ_PanelPx(g_panel_x + p),
                                         JJ_PanelPx(g_panel_y + at + 16), JJ_PanelPx(JJ_PANEL_FLOW_W),
                                         JJ_PanelPx(fit.flow - 20), COLOR_FORMAT_XRGB_NOALPHA))
        {
         ObjectSetInteger(0, JJ_PANEL_FLOW_IMAGE, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, JJ_PANEL_FLOW_IMAGE, OBJPROP_HIDDEN, true);
         ObjectSetInteger(0, JJ_PANEL_FLOW_IMAGE, OBJPROP_ZORDER, 1);
        }
      else
         Print("JJ market flow: the chart picture could not be created, error ", GetLastError());
      int fx = JJ_PANEL_FLOW_X;
      JJ_PanelLabel(JJ_PANEL_DETAIL + "fl_h", fx, at + 5, "LOADING", JJ_CLR_MUTED, 11, true, ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_DETAIL + "fl_s", right, at + 9, "", JJ_CLR_TEXT, 7, true, ANCHOR_RIGHT_UPPER);
      JJ_PanelRect(JJ_PANEL_DETAIL + "fl_bar", fx, at + 24, right - fx, 5, JJ_CLR_TRACK, JJ_CLR_TRACK);
      JJ_PanelRect(JJ_PANEL_DETAIL + "fl_fill", (fx + right) / 2, at + 24, 1, 5, JJ_CLR_GREY, JJ_CLR_GREY);
      for(int i = 0; i < JJ_PANEL_FLOW_ROWS && 34 + (i + 1) * 12 <= fit.flow; i++)
        {
         JJ_PanelLabel(JJ_PANEL_DETAIL + "fk" + IntegerToString(i), fx, at + 34 + i * 12, JJ_PANEL_FLOW_KEY[i],
                       JJ_CLR_MUTED, 7, false, ANCHOR_LEFT_UPPER);
         JJ_PanelLabel(JJ_PANEL_DETAIL + "fv" + IntegerToString(i), right, at + 34 + i * 12, "-", JJ_CLR_TEXT, 7, true,
                       ANCHOR_RIGHT_UPPER);
        }
      for(int i = 0; i < 2 && 134 + (i + 1) * 11 <= fit.flow; i++)
         JJ_PanelLabel(JJ_PANEL_DETAIL + "fn" + IntegerToString(i), fx, at + 134 + i * 11, "", JJ_CLR_AMBER, 7,
                       i == 0, ANCHOR_LEFT_UPPER);
     }

   // left column: history, activity
   if(fit.hist > 0)
     {
      JJ_PanelDivider("hist", p, at, col);
      JJ_PanelSection(JJ_PANEL_DETAIL + "sec_hist", p, at + 6, "HISTORY");
      string hist_head[7] = {"", "", "LOT", "ENTRY", "EXIT", "BY", "P/L"};
      for(int c = 2; c < JJ_PANEL_HIST_CELLS; c++)
         JJ_PanelHeading(JJ_PANEL_DETAIL + "hh" + IntegerToString(c), JJ_PANEL_HIST_X[c], at + 6,
                         hist_head[c], ANCHOR_RIGHT_UPPER);
      for(int i = 0; i < fit.hist * JJ_PANEL_HIST_CELLS; i++)
        {
         int c = i % JJ_PANEL_HIST_CELLS;
         JJ_PanelLabel(JJ_PANEL_DETAIL + "hv" + IntegerToString(i), JJ_PANEL_HIST_X[c],
                       at + 18 + (i / JJ_PANEL_HIST_CELLS) * 11, "", JJ_CLR_TEXT, 7, c == 6,
                       c < 2 ? ANCHOR_LEFT_UPPER : ANCHOR_RIGHT_UPPER);
        }
      at += JJ_PANEL_H_HIST_BASE + fit.hist * 11;
     }
   if(fit.sig > 0)
     {
      JJ_PanelDivider("sig", p, at, col);
      JJ_PanelSection(JJ_PANEL_DETAIL + "sec_sig", p, at + 6, "SCALP SIGNALS");
      string sig_head[5] = {"", "", "ENTRY", "RESULT", "AT 0.10 LOT"};
      for(int c = 2; c < JJ_PANEL_SIG_CELLS; c++)
         JJ_PanelHeading(JJ_PANEL_DETAIL + "gh" + IntegerToString(c), JJ_PANEL_SIG_X[c], at + 6, sig_head[c],
                         ANCHOR_RIGHT_UPPER);
      for(int i = 0; i < JJ_PANEL_SIG; i++)
        {
         int c = i % JJ_PANEL_SIG_CELLS;
         JJ_PanelLabel(JJ_PANEL_DETAIL + "sv" + IntegerToString(i), JJ_PANEL_SIG_X[c],
                       at + 18 + (i / JJ_PANEL_SIG_CELLS) * 11, "", JJ_CLR_TEXT, 7, c == 4,
                       c < 2 ? ANCHOR_LEFT_UPPER : ANCHOR_RIGHT_UPPER);
        }
      JJ_PanelLabel(JJ_PANEL_DETAIL + "sig_t", p, at + 52, "", JJ_CLR_TEXT, 7, true, ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_DETAIL + "sig_n", p + col, at + 52, "", JJ_CLR_TEXT, 7, true, ANCHOR_RIGHT_UPPER);
      at += JJ_PANEL_H_SIG;
     }
   if(fit.act > 0)
     {
      JJ_PanelDivider("act", p, at, col);
      JJ_PanelSection(JJ_PANEL_DETAIL + "sec_act", p, at + 6, "ACTIVITY");
      for(int i = 0; i < fit.act; i++)
         JJ_PanelLabel(JJ_PANEL_DETAIL + "av" + IntegerToString(i), p, at + 18 + i * 11, "",
                       JJ_CLR_MUTED, 6, false, ANCHOR_LEFT_UPPER);
     }

   // right column: results, analysis
   at = JJ_PANEL_H_BASE;
   if(fit.perf > 0)
     {
      JJ_PanelDivider("perf", two, at, col);
      JJ_PanelSection(JJ_PANEL_DETAIL + "sec_perf", two, at + 6, "RESULTS");
      string heads[4] = {"TRADES", "WIN", "FACTOR", "NET"};
      string periods[3] = {"Today", "7 days", "30 days"};
      for(int c = 0; c < 4; c++)
         JJ_PanelHeading(JJ_PANEL_DETAIL + "ph" + IntegerToString(c), JJ_PANEL_PERF_X[c], at + 6,
                         heads[c], ANCHOR_RIGHT_UPPER);
      for(int r = 0; r < 3; r++)
        {
         JJ_PanelLabel(JJ_PANEL_DETAIL + "pk" + IntegerToString(r), two, at + 18 + r * 11, periods[r],
                       JJ_CLR_MUTED, 7, false, ANCHOR_LEFT_UPPER);
         for(int c = 0; c < 4; c++)
            JJ_PanelLabel(JJ_PANEL_DETAIL + "pv" + IntegerToString(c * 3 + r), JJ_PANEL_PERF_X[c],
                          at + 18 + r * 11, "-", JJ_CLR_TEXT, 7, c == 3, ANCHOR_RIGHT_UPPER);
        }
      JJ_PanelLabel(JJ_PANEL_DETAIL + "one", two, at + 53, "", JJ_CLR_DIM, 7, true, ANCHOR_LEFT_UPPER);
      JJ_PanelLabel(JJ_PANEL_DETAIL + "many", right, at + 53, "", JJ_CLR_DIM, 7, true, ANCHOR_RIGHT_UPPER);
      at += JJ_PANEL_H_PERF;
     }
   if(fit.live > 0)
     {
      JJ_PanelDivider("live", two, at, col);
      JJ_PanelSection(JJ_PANEL_DETAIL + "sec_live", two, at + 6, "ANALYSIS");
      for(int i = 0; i < JJ_PANEL_GRID + 2; i++)
        {
         string key = i == 0 ? "Market flow" : (i <= JJ_PANEL_GRID ? JJ_PANEL_GRID_KEY[i - 1] : "Auto entry");
         string name = i == 0 ? "flow_v" : (i <= JJ_PANEL_GRID ? "gv" + IntegerToString(i - 1) : "entry_v");
         JJ_PanelLabel(JJ_PANEL_DETAIL + "gk" + IntegerToString(i), two, at + 18 + i * 11, key,
                       JJ_CLR_MUTED, 7, false, ANCHOR_LEFT_UPPER);
         JJ_PanelLabel(JJ_PANEL_DETAIL + name, right, at + 18 + i * 11, "-", JJ_CLR_TEXT, 7,
                       i == 0, ANCHOR_RIGHT_UPPER);
        }
     }
   ChartRedraw();
  }

void JJ_PanelDestroy()
  {
   JJ_PanelClear();
   ChartRedraw();
  }

void JJ_PanelSetView(const int view)
  {
   g_panel_view = view == JJ_PANEL_VIEW_TABLES ? JJ_PANEL_VIEW_TABLES : JJ_PANEL_VIEW_FLOW;
   JJ_PanelDestroy();
   JJ_PanelCreate(g_panel_x, g_panel_y, g_panel_compact, g_panel_percent);
  }

void JJ_PanelFlow(const JJPanelData &data)
  {
   if(g_panel_flow_h <= 0)
      return;
   JJ_PanelSet(JJ_PANEL_DETAIL + "fl_h", data.flow_head, data.flow_head_clr);
   JJ_PanelSet(JJ_PANEL_DETAIL + "fl_s", "flow " + (string)(data.flow_gauge > 0 ? "+" : "") +
               IntegerToString(data.flow_gauge), JJ_CLR_TEXT);
   int fx = JJ_PANEL_FLOW_X;
   int half = (JJ_PANEL_W - JJ_PANEL_PAD - fx) / 2;
   int part = (int)MathMax(1, MathRound(half * MathMin(100, MathAbs(data.flow_gauge)) / 100.0));
   color fill = data.flow_gauge >= 0 ? JJ_CLR_GREEN : JJ_CLR_RED;
   ObjectSetInteger(0, JJ_PANEL_DETAIL + "fl_fill", OBJPROP_XDISTANCE,
                    JJ_PanelPx(g_panel_x + fx + half - (data.flow_gauge < 0 ? part : 0)));
   ObjectSetInteger(0, JJ_PANEL_DETAIL + "fl_fill", OBJPROP_XSIZE, MathMax(1, JJ_PanelPx(part)));
   ObjectSetInteger(0, JJ_PANEL_DETAIL + "fl_fill", OBJPROP_BGCOLOR, fill);
   ObjectSetInteger(0, JJ_PANEL_DETAIL + "fl_fill", OBJPROP_COLOR, fill);
   for(int i = 0; i < JJ_PANEL_FLOW_ROWS; i++)
      JJ_PanelSet(JJ_PANEL_DETAIL + "fv" + IntegerToString(i), data.flow_row[i], data.flow_row_clr[i]);
   for(int i = 0; i < 2; i++)
      JJ_PanelSet(JJ_PANEL_DETAIL + "fn" + IntegerToString(i), data.flow_note[i], i == 0 ? JJ_CLR_AMBER : JJ_CLR_MUTED);
   if(data.flow_draw && g_flow_canvas.Width() > 0)
      JJ_FlowDraw(g_flow_canvas, data.flow, g_panel_scale, (int)MathMax(50, 70 * g_panel_font), JJ_CLR_BG, JJ_CLR_TRACK,
                  JJ_CLR_TEXT, JJ_CLR_MUTED, JJ_CLR_GREEN, JJ_CLR_RED, JJ_CLR_BLUE, JJ_CLR_AMBER);
  }

void JJ_PanelSetCompact(const bool compact)
  {
   int percent = g_panel_percent;
   JJ_PanelDestroy();
   JJ_PanelCreate(g_panel_x, g_panel_y, compact, percent);
  }

void JJ_PanelLive(const JJPanelLive &v)
  {
   if(g_panel_dragging || !JJ_PanelKnown(JJ_PANEL_PREFIX + "adv_fill"))
      return;
   int part = (int)MathMax(1, MathRound((JJ_PANEL_COL - 12) * MathMin(100, MathMax(0, v.pct)) / 100.0));
   ObjectSetInteger(0, JJ_PANEL_PREFIX + "adv_fill", OBJPROP_XSIZE, MathMax(1, JJ_PanelPx(part)));
   ObjectSetInteger(0, JJ_PANEL_PREFIX + "adv_fill", OBJPROP_BGCOLOR, v.bar_clr);
   ObjectSetInteger(0, JJ_PANEL_PREFIX + "adv_fill", OBJPROP_COLOR, v.bar_clr);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_k", v.setup, JJ_CLR_TEXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_m", v.market, v.market_clr);
   if(v.head != "")
      JJ_PanelSet(JJ_PANEL_PREFIX + "adv_h", v.head, JJ_CLR_TEXT);
   if(v.strength != "")
      JJ_PanelSet(JJ_PANEL_PREFIX + "adv_s", v.strength, JJ_CLR_TEXT);
   if(v.why != "")
      JJ_PanelSet(JJ_PANEL_PREFIX + "adv_r", JJ_PanelFit(v.why, JJ_FIT_PLAN), JJ_CLR_MUTED);
  }

// bar = today's win rate, white mark = rate needed to break even (30 days)
void JJ_PanelWinRate(const JJPanelData &data)
  {
   if(!JJ_PanelKnown(JJ_PANEL_PREFIX + "win_fill"))
      return;
   JJ_PanelSet(JJ_PANEL_PREFIX + "win_v", data.win_today, data.win_clr);
   JJ_PanelSet(JJ_PANEL_PREFIX + "win_c", data.win_count, JJ_CLR_MUTED);
   for(int i = 0; i < 3; i++)
      JJ_PanelSet(JJ_PANEL_PREFIX + "wv" + IntegerToString(i), data.win_cell[i], data.win_cell_clr[i]);
   JJ_PanelSet(JJ_PANEL_PREFIX + "pextra", JJ_PanelFit(data.perf_extra, JJ_FIT_EXTRA), JJ_CLR_MUTED);
   int length = JJ_PANEL_COL - 12;
   int part = (int)MathMax(1, MathRound(length * MathMin(100.0, MathMax(0.0, data.win_part)) / 100.0));
   ObjectSetInteger(0, JJ_PANEL_PREFIX + "win_fill", OBJPROP_XSIZE, MathMax(1, JJ_PanelPx(part)));
   JJ_PanelPaintRect(JJ_PANEL_PREFIX + "win_bar", data.win_part < 0.0 ? JJ_CLR_TRACK : JJ_CLR_TINT_R);
   JJ_PanelPaintRect(JJ_PANEL_PREFIX + "win_fill", data.win_part < 0.0 ? JJ_CLR_TRACK :
                     (data.win_part > 0.0 ? data.win_clr : JJ_CLR_TINT_R));
   bool known = data.win_need >= 0.0;
   int at = known ? (int)MathRound((length - 2) * MathMin(100.0, data.win_need) / 100.0) : 0;
   ObjectSetInteger(0, JJ_PANEL_PREFIX + "win_tick", OBJPROP_XDISTANCE,
                    JJ_PanelPx(g_panel_x + JJ_PANEL_COL2 + 6 + at));
   ObjectSetInteger(0, JJ_PANEL_PREFIX + "win_tick", OBJPROP_TIMEFRAMES, known ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
   JJ_PanelPaintRect(JJ_PANEL_PREFIX + "win_tick", JJ_CLR_TEXT);
  }

void JJ_PanelUpdate(const JJPanelData &data)
  {
   if(g_panel_dragging)
      return;   // do not rebuild under the mouse
   bool rebuild = !JJ_PanelKnown(JJ_PANEL_PREFIX + "bg");
   uint now_ms = GetTickCount();
   if(!rebuild && now_ms - g_panel_fit_ms >= JJ_PANEL_FIT_MS)
     {
      g_panel_fit_ms = now_ms;
      rebuild = ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS) != g_panel_fit_px ||
                ChartGetInteger(0, CHART_WIDTH_IN_PIXELS) != g_panel_fit_w ||
                ObjectFind(0, JJ_PANEL_PREFIX + "bg") < 0;
      if(rebuild)
         JJ_PanelClear();   // chart size changed or the panel was deleted: fit the sections again
     }
   if(rebuild)
      JJ_PanelCreate(g_panel_x, g_panel_y, g_panel_compact,
                     g_panel_percent);

   JJ_PanelSet(JJ_PANEL_PREFIX + "sub", data.subtitle, JJ_CLR_AMBER);
   color pill = JJ_CLR_TRACK;
   color pill_clr = JJ_CLR_MUTED;
   string pill_text = "STOPPED";
   if(data.status == JJ_PANEL_STATUS_RUNNING)
     {
      pill = JJ_CLR_TINT_G;
      pill_clr = JJ_CLR_GREEN;
      pill_text = data.signal_only ? "SIGNALS" : "RUNNING";
     }
   else if(data.status == JJ_PANEL_STATUS_PAUSED || data.status == JJ_PANEL_STATUS_OFFLINE)
     {
      pill = JJ_CLR_TINT_A;
      pill_clr = JJ_CLR_AMBER;
      pill_text = data.status == JJ_PANEL_STATUS_PAUSED ? "PAUSED" : "OFFLINE";
     }
   JJ_PanelPaintRect(JJ_PANEL_PREFIX + "pill", pill);
   JJ_PanelSet(JJ_PANEL_PREFIX + "pill_t", pill_text, pill_clr);
   JJ_PanelSet(JJ_PANEL_PREFIX + "note", JJ_PanelFit(data.status_note, JJ_FIT_NOTE), JJ_CLR_TEXT);
   JJ_PanelWinRate(data);

   JJ_PanelSet(JJ_PANEL_PREFIX + "beat", data.heartbeat, JJ_CLR_DIM);
   for(int i = 0; i < JJ_PANEL_TILES; i++)
      JJ_PanelSet(JJ_PANEL_PREFIX + "tv" + IntegerToString(i), data.tile[i], data.tile_clr[i]);
   JJ_PanelSet(JJ_PANEL_PREFIX + "tk2", JJ_PANEL_TILE_KEY[2] + "  " + data.day_text, data.day_clr);
   for(int i = 0; i < JJ_PANEL_RISK; i++)
      JJ_PanelSet(JJ_PANEL_PREFIX + "rv" + IntegerToString(i), JJ_PanelFit(data.risk[i], JJ_FIT_RISK),
                  data.risk_clr[i]);

   if(!g_panel_compact)
     {
      for(int i = 0; i < JJ_PANEL_POS; i++)
         JJ_PanelSet(JJ_PANEL_DETAIL + "ov" + IntegerToString(i), data.pos[i], data.pos_clr[i]);
      JJ_PanelSet(JJ_PANEL_DETAIL + "total", data.total_text, data.total_clr);
      JJ_PanelSet(JJ_PANEL_DETAIL + "total_v", data.total_pnl, data.total_pnl_clr);
      for(int i = 0; i < JJ_PANEL_SIG; i++)
         JJ_PanelSet(JJ_PANEL_DETAIL + "sv" + IntegerToString(i), data.sig[i], data.sig_clr[i]);
      JJ_PanelSet(JJ_PANEL_DETAIL + "sig_t", data.sig_total, JJ_CLR_TEXT);
      JJ_PanelSet(JJ_PANEL_DETAIL + "sig_n", data.sig_net, data.sig_net_clr);
      for(int i = 0; i < JJ_PANEL_HIST; i++)
         JJ_PanelSet(JJ_PANEL_DETAIL + "hv" + IntegerToString(i), data.hist[i], data.hist_clr[i]);
      for(int i = 0; i < JJ_PANEL_PERF; i++)
         JJ_PanelSet(JJ_PANEL_DETAIL + "pv" + IntegerToString(i), data.perf[i], data.perf_clr[i]);
      JJ_PanelSet(JJ_PANEL_DETAIL + "one", data.one_text, data.one_clr);
      JJ_PanelSet(JJ_PANEL_DETAIL + "many", data.many_text, data.many_clr);
      JJ_PanelSet(JJ_PANEL_DETAIL + "flow_v", JJ_PanelFit(data.flow_label, JJ_FIT_FLOW) + "  " +
                  (data.flow_score > 0 ? "+" : "") + IntegerToString(data.flow_score), data.flow_color);
      for(int i = 0; i < JJ_PANEL_GRID; i++)
         JJ_PanelSet(JJ_PANEL_DETAIL + "gv" + IntegerToString(i),
                     JJ_PanelFit(data.grid[i], JJ_FIT_GRID), data.grid_clr[i]);
      JJ_PanelSet(JJ_PANEL_DETAIL + "entry_v", JJ_PanelFit(data.next_entry, JJ_FIT_ENTRY),
                  data.next_entry_clr);
      for(int i = 0; i < JJ_PANEL_ACT; i++)
         JJ_PanelSet(JJ_PANEL_DETAIL + "av" + IntegerToString(i),
                     JJ_PanelFit(data.act[i], JJ_FIT_ACT), data.act_clr[i]);
     }

   JJ_PanelFlow(data);
   color adv = data.adv_action > 0 ? JJ_CLR_GREEN : (data.adv_action < 0 ? JJ_CLR_RED : JJ_CLR_TEXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_h", data.adv_head, adv);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_s", data.adv_strength, JJ_CLR_TEXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_w", JJ_PanelFit(data.adv_wait, JJ_FIT_PLAN), JJ_CLR_MUTED);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_p", JJ_PanelFit(data.adv_plan, JJ_FIT_PLAN), JJ_CLR_TEXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_r", JJ_PanelFit(data.adv_reason, JJ_FIT_PLAN), JJ_CLR_MUTED);
   JJ_PanelLive(data.live);
   color long_clr = data.long_action > 0 ? JJ_CLR_GREEN : (data.long_action < 0 ? JJ_CLR_RED : JJ_CLR_TEXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "long_h", data.long_head, long_clr);
   JJ_PanelSet(JJ_PANEL_PREFIX + "long_s", data.long_strength, JJ_CLR_MUTED);
   JJ_PanelSet(JJ_PANEL_PREFIX + "long_p", JJ_PanelFit(data.long_plan, JJ_FIT_PLAN), JJ_CLR_TEXT);
   string frames[JJ_PANEL_TF] = {"M5", "M15", "H1", "H4", "D1"};
   for(int i = 0; i < JJ_PANEL_TF; i++)
      JJ_PanelChip(JJ_PANEL_PREFIX + "lf" + IntegerToString(i), JJ_PANEL_PREFIX + "lt" + IntegerToString(i),
                   frames[i], data.long_tf[i]);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_t", JJ_PanelFit(data.adv_next, JJ_FIT_NEXT), JJ_CLR_TEXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "adv_o", JJ_PanelFit(data.adv_note, JJ_FIT_NEXT), JJ_CLR_BLUE);
   JJ_PanelSet(JJ_PANEL_PREFIX + "step_s", data.steps_text, JJ_CLR_MUTED);
   JJ_PanelSet(JJ_PANEL_PREFIX + "sit", data.sit_head, data.sit_clr);
   for(int i = 0; i < JJ_PANEL_STEPS; i++)
      JJ_PanelChip(JJ_PANEL_PREFIX + "sr" + IntegerToString(i), JJ_PANEL_PREFIX + "st" + IntegerToString(i),
                   JJ_PANEL_STEP_KEY[i], data.step[i] ? 1 : 0);
   // the side the signal is against is dimmed
   // no signal: both are grey (they still work)
   JJ_PanelPaintButton(JJ_PANEL_BTN_SELL, data.sell_text, data.hint < 0 ? JJ_CLR_BTN_SELL : JJ_CLR_GREY, JJ_CLR_BTN_TXT);
   JJ_PanelPaintButton(JJ_PANEL_BTN_BUY, data.buy_text, data.hint > 0 ? JJ_CLR_BTN_BUY : JJ_CLR_GREY, JJ_CLR_BTN_TXT);
   JJ_PanelPaintButton(JJ_PANEL_BTN_RUN, data.signal_only ? (data.running ? "STOP SIGNALS" : "GET SIGNALS") :
                       (data.running ? "STOP AUTO" : "START AUTO"),
                       data.running ? JJ_CLR_TINT_A : JJ_CLR_BTN_AUTO, data.running ? JJ_CLR_AMBER : JJ_CLR_BTN_TXT);
   JJ_PanelSet(JJ_PANEL_PREFIX + "lot_n", data.lot_note, data.lot_note_clr);
   for(int i = 0; i < JJ_PANEL_GAINS; i++)
     {
      bool chosen = data.gain_on && MathAbs(data.gain - JJ_PANEL_GAIN_VALUE[i]) < 1e-6;
      string preset = JJ_PANEL_BTN_GAIN + IntegerToString(i);
      ObjectSetInteger(0, preset, OBJPROP_BGCOLOR, chosen ? JJ_CLR_TINT_G : JJ_CLR_TRACK);
      ObjectSetInteger(0, preset, OBJPROP_BORDER_COLOR, chosen ? JJ_CLR_GREEN : JJ_CLR_TRACK);
      ObjectSetInteger(0, preset, OBJPROP_COLOR, chosen ? JJ_CLR_GREEN : JJ_CLR_TEXT);
     }
   ObjectSetString(0, JJ_PANEL_BTN_UNIT, OBJPROP_TEXT, data.gain_unit);
   JJ_PanelSet(JJ_PANEL_PREFIX + "gain_n", data.gain_note,
               data.gain_on ? JJ_CLR_GREEN : JJ_CLR_DIM);
   ObjectSetString(0, JJ_PANEL_BTN_EXIT, OBJPROP_TEXT, data.exit_text);
   ObjectSetString(0, JJ_PANEL_BTN_SLOT, OBJPROP_TEXT, data.slot_text);
   JJ_PanelPaintButton(JJ_PANEL_BTN_FOLLOW, data.follow_text, data.follow_clr,
                       data.follow_clr == JJ_CLR_TRACK ? JJ_CLR_MUTED : JJ_CLR_BTN_TXT);
   bool calm = data.safe_text == "SAFE ON";
   JJ_PanelPaintButton(JJ_PANEL_BTN_SAFE, data.safe_text,
                       !data.safe_on ? JJ_CLR_TRACK : (calm ? JJ_CLR_TINT_G : JJ_CLR_TINT_A),
                       !data.safe_on ? JJ_CLR_MUTED : (calm ? JJ_CLR_GREEN : JJ_CLR_AMBER));
   JJ_PanelPaintButton(JJ_PANEL_BTN_CLOSE, data.close_text, data.has_trades ? JJ_CLR_BTN_STOP : JJ_CLR_TRACK,
                       data.has_trades ? JJ_CLR_BTN_TXT : JJ_CLR_MUTED);
   ChartRedraw();
  }

int JJ_PanelButtonClicked(const string object_name)
  {
   if(object_name == JJ_PANEL_BTN_RUN)
     {
      ObjectSetInteger(0, JJ_PANEL_BTN_RUN, OBJPROP_STATE, false);
      return(JJ_PANEL_ACTION_RUN);
     }
   if(object_name == JJ_PANEL_BTN_CLOSE)
     {
      ObjectSetInteger(0, JJ_PANEL_BTN_CLOSE, OBJPROP_STATE, false);
      return(JJ_PANEL_ACTION_CLOSE);
     }
   if(object_name == JJ_PANEL_BTN_BUY)
     {
      ObjectSetInteger(0, JJ_PANEL_BTN_BUY, OBJPROP_STATE, false);
      return(JJ_PANEL_ACTION_BUY);
     }
   if(object_name == JJ_PANEL_BTN_SELL)
     {
      ObjectSetInteger(0, JJ_PANEL_BTN_SELL, OBJPROP_STATE, false);
      return(JJ_PANEL_ACTION_SELL);
     }
   for(int i = 0; i < JJ_PANEL_GAINS; i++)
      if(object_name == JJ_PANEL_BTN_GAIN + IntegerToString(i))
        {
         ObjectSetInteger(0, object_name, OBJPROP_STATE, false);
         return(JJ_PANEL_ACTION_GAIN + i);
        }
   string extra[8] = {JJ_PANEL_BTN_LESS, JJ_PANEL_BTN_MORE, JJ_PANEL_BTN_EXIT, JJ_PANEL_BTN_UNIT,
                      JJ_PANEL_BTN_SAFE, JJ_PANEL_BTN_SLOT, JJ_PANEL_BTN_VIEW, JJ_PANEL_BTN_FOLLOW};
   int extra_action[8] = {JJ_PANEL_ACTION_LESS, JJ_PANEL_ACTION_MORE, JJ_PANEL_ACTION_EXIT,
                          JJ_PANEL_ACTION_UNIT, JJ_PANEL_ACTION_SAFE, JJ_PANEL_ACTION_SLOT, JJ_PANEL_ACTION_VIEW, JJ_PANEL_ACTION_FOLLOW};
   for(int i = 0; i < 8; i++)
      if(object_name == extra[i])
        {
         ObjectSetInteger(0, extra[i], OBJPROP_STATE, false);
         return(extra_action[i]);
        }
   if(object_name == JJ_PANEL_BTN_MIN)
     {
      ObjectSetInteger(0, JJ_PANEL_BTN_MIN, OBJPROP_STATE, false);
      return(JJ_PANEL_ACTION_MIN);
     }
   return(JJ_PANEL_ACTION_NONE);
  }

#endif
