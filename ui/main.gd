extends Control
## Crime Tycoon - playable UI for v0.1.
## All game rules live in res://sim/sim.gd. This script only shows state and
## sends player orders to the simulation.

const Sim = preload("res://sim/sim.gd")

const BG := Color("#10161b")
const PANEL := Color("#182129")
const PANEL2 := Color("#1f2b35")
const LINE := Color("#2c3b47")
const TEXT := Color("#e9eef2")
const MUTED := Color("#93a4b1")
const GOLD := Color("#e8b84b")
const RED := Color("#e05555")
const GREEN := Color("#5fbf7f")
const SAVE_PATH := "user://crime_tycoon_save.json"

const TABS := ["city", "family", "actions", "paper", "rules"]
const TAB_NAMES := {"city": "City", "family": "Family", "actions": "Actions", "paper": "Paper", "rules": "Rules"}

var state: Dictionary = {}
var tab := "city"
var speed := 0
var _timer := 0.0
var _selected_district := "old_harbor"
var _selected_action := "protection"
var _crew: Array = []
var _sheet_id := "c_mara"
var _toast := ""
var _toast_good := true
var _speed_before_event := 0
var _overlay_event_id := ""
var _resize_pending := false

var _week_lbl: Label
var _money_lbl: Label
var _status_lbl: Label
var _toast_lbl: Label
var _scroll: ScrollContainer
var _content: VBoxContainer
var _speed_btns: Dictionary = {}
var _tab_btns: Dictionary = {}
var _auto_btn: Button
var _overlay: Control
var _event_box: VBoxContainer
var _start_btn: Button
var _result_overlay: Control
var _result_box: VBoxContainer
var _result_shown := ""

# ---------------------------------------------------------------------------
# Setup
# ---------------------------------------------------------------------------

func _ready() -> void:
	state = Sim.new_game(int(Time.get_unix_time_from_system()) % 100000 + 1)
	_build_root()
	get_viewport().size_changed.connect(_on_viewport_resized)
	refresh()

func _on_viewport_resized() -> void:
	# Phone browsers resize the viewport when the address bar shows or hides.
	# Rebuild the current tab so wrapped text and touch targets stay in sync.
	if _resize_pending:
		return
	_resize_pending = true
	call_deferred("_after_resize")

func _after_resize() -> void:
	_resize_pending = false
	if not state.is_empty() and not _overlay.visible:
		refresh()

func _build_root() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 8)
	margin.add_child(root_box)

	# --- Header: title, week, money ---
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _sb(PANEL, LINE, 1, 12))
	root_box.add_child(header)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	header.add_child(hrow)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 0)
	hrow.add_child(title_box)
	title_box.add_child(_lbl("CRIME TYCOON", 27, GOLD))
	_status_lbl = _lbl("Port Vellich · v%s · PAUSED" % Sim.VERSION, 16, MUTED)
	title_box.add_child(_status_lbl)
	var stat_box := VBoxContainer.new()
	stat_box.add_theme_constant_override("separation", 0)
	hrow.add_child(stat_box)
	_week_lbl = _lbl("Week 1", 21, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_money_lbl = _lbl("$5,000", 25, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	stat_box.add_child(_week_lbl)
	stat_box.add_child(_money_lbl)

	# --- Speed controls ---
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 8)
	root_box.add_child(speed_row)
	var defs := [[0, "PAUSE"], [1, "PLAY"], [2, "FAST"]]
	for d in defs:
		var b := _btn(d[1], 21, 58)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_speed.bind(d[0]))
		speed_row.add_child(b)
		_speed_btns[d[0]] = b

	# --- Tabs ---
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 4)
	root_box.add_child(tab_row)
	for t in TABS:
		var b := _btn(TAB_NAMES[t], 17, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_btn(b, PANEL2, LINE, MUTED, 2, 10, 3)
		b.pressed.connect(_on_tab.bind(t))
		tab_row.add_child(b)
		_tab_btns[t] = b

	# --- Automation status: always visible, taps through to the rules ---
	_auto_btn = _btn("AUTOMATION ON", 18, 46)
	_auto_btn.pressed.connect(_on_tab.bind("rules"))
	root_box.add_child(_auto_btn)

	_toast_lbl = _wrap("", 18, GREEN)
	_toast_lbl.custom_minimum_size = Vector2(0, 24)
	root_box.add_child(_toast_lbl)

	# --- Scrollable content ---
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	root_box.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 10)
	_scroll.add_child(_content)

	# --- Pinned order button (Actions tab only) ---
	_start_btn = _btn("START", 23, 64)
	_style_btn(_start_btn, GOLD, GOLD, Color("#15100a"), 2)
	_start_btn.visible = false
	_start_btn.pressed.connect(_on_start_action)
	root_box.add_child(_start_btn)

	# --- Event overlay ---
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _sb(PANEL, GOLD, 2, 14))
	card.custom_minimum_size = Vector2(620, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(card)
	_event_box = VBoxContainer.new()
	_event_box.add_theme_constant_override("separation", 12)
	card.add_child(_event_box)

	# --- Win / lose overlay ---
	_result_overlay = Control.new()
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	add_child(_result_overlay)
	var rdim := ColorRect.new()
	rdim.color = Color(0.02, 0.03, 0.04, 0.90)
	rdim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(rdim)
	var rcenter := CenterContainer.new()
	rcenter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_overlay.add_child(rcenter)
	var rcard := PanelContainer.new()
	rcard.add_theme_stylebox_override("panel", _sb(PANEL, GOLD, 2, 14))
	rcard.custom_minimum_size = Vector2(620, 0)
	rcard.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rcenter.add_child(rcard)
	_result_box = VBoxContainer.new()
	_result_box.add_theme_constant_override("separation", 12)
	rcard.add_child(_result_box)

# ---------------------------------------------------------------------------
# Small UI helpers
# ---------------------------------------------------------------------------

func _sb(bg: Color, border: Color, border_w: int = 0, radius: int = 10, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = border_w
	s.border_width_right = border_w
	s.border_width_top = border_w
	s.border_width_bottom = border_w
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

func _lbl(text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	return l

func _wrap(text: String, size: int, color: Color) -> Label:
	var l := _lbl(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _style_btn(b: Button, bg: Color, border: Color, fg: Color, border_w: int = 2, radius: int = 10, pad: int = 12) -> void:
	b.add_theme_stylebox_override("normal", _sb(bg, border, border_w, radius, pad))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.08), border, border_w, radius, pad))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.12), border, border_w, radius, pad))
	b.add_theme_stylebox_override("disabled", _sb(bg.darkened(0.35), LINE.darkened(0.2), border_w, radius, pad))
	b.add_theme_stylebox_override("focus", _sb(bg, border, border_w, radius, pad))
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)
	b.add_theme_color_override("font_disabled_color", MUTED.darkened(0.25))

func _btn(text: String, size: int, min_h: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", size)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.focus_mode = Control.FOCUS_NONE
	_style_btn(b, PANEL2, LINE, TEXT, 2)
	return b

func _panel(border: Color = LINE, border_w: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(PANEL, border, border_w, 12))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return p

func _section(title: String) -> Label:
	var l := _lbl(title.to_upper(), 17, MUTED)
	return l

func _bar(value: float, color: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = 100.0
	pb.value = clampf(value, 0.0, 100.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 14)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override("background", _sb(Color("#24323c"), Color("#24323c"), 0, 6))
	pb.add_theme_stylebox_override("fill", _sb(color, color, 0, 6))
	return pb

func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

func _money_text(v: int) -> String:
	var neg := v < 0
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-$" if neg else "$") + out

func _char_names(ids: Array) -> String:
	var names := []
	for cid in ids:
		if state["characters"].has(cid):
			names.append(str(state["characters"][cid]["name"]).split(" ")[0])
	return ", ".join(names)

# ---------------------------------------------------------------------------
# Clock and refresh
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	if state.is_empty() or _overlay.visible or _result_overlay.visible or speed == 0:
		return
	var interval := 2.2 if speed == 1 else 0.6
	_timer += delta
	if _timer >= interval:
		_timer = 0.0
		_do_tick()

func _do_tick() -> void:
	Sim.tick(state)
	if Sim.game_result(state) != Sim.RESULT_PLAYING:
		_check_result()
		refresh()
		return
	if state["pending_event"] != null:
		_open_event()
	refresh()

func _on_speed(s: int) -> void:
	speed = s
	_timer = 0.0
	_refresh_chrome()

func _on_tab(t: String) -> void:
	tab = t
	_scroll.scroll_vertical = 0
	refresh()

func refresh() -> void:
	if state.is_empty():
		return
	var keep_scroll := _scroll.scroll_vertical
	_refresh_chrome()
	_clear(_content)
	match tab:
		"city":
			_build_city()
		"family":
			_build_family()
		"actions":
			_build_actions()
		"paper":
			_build_paper()
		"rules":
			_build_rules()
	if tab == "actions":
		var action := _action_def(_selected_action)
		_start_btn.text = "START %s" % str(action.get("name", "")).to_upper()
		_start_btn.visible = true
	else:
		_start_btn.visible = false
	_scroll.set_deferred("scroll_vertical", keep_scroll)

func _refresh_chrome() -> void:
	_week_lbl.text = "Week %d" % int(state["week"])
	_money_lbl.text = _money_text(int(state["money"]["player"]))
	for s in _speed_btns.keys():
		var b: Button = _speed_btns[s]
		if s == speed:
			_style_btn(b, Color("#3a2f14"), GOLD, GOLD, 2)
		else:
			_style_btn(b, PANEL2, LINE, TEXT, 2)
	_status_lbl.text = "Port Vellich · v%s · %s" % [Sim.VERSION, ["PAUSED", "NORMAL SPEED", "FAST SPEED"][speed]]
	_status_lbl.add_theme_color_override("font_color", GOLD if speed > 0 else MUTED)
	for t in _tab_btns.keys():
		var b2: Button = _tab_btns[t]
		if t == tab:
			_style_btn(b2, Color("#2b3742"), GOLD, GOLD, 2, 10, 3)
		else:
			_style_btn(b2, PANEL2, LINE, MUTED, 2, 10, 3)
	_toast_lbl.text = _toast
	_toast_lbl.add_theme_color_override("font_color", GREEN if _toast_good else RED)
	if Sim.policy_is_on(state):
		var total: int = Sim.data()["rules"].get("rules", []).size()
		_auto_btn.text = "AUTOMATION ON · %d of %d rules · tap to edit" % [Sim.active_rule_count(state), total]
		_style_btn(_auto_btn, Color("#3a2f14"), GOLD, GOLD, 2)
	else:
		_auto_btn.text = "AUTOMATION OFF · tap to set rules"
		_style_btn(_auto_btn, PANEL2, LINE, MUTED, 2)

func _set_toast(text: String, good: bool = true) -> void:
	_toast = text
	_toast_good = good

# ---------------------------------------------------------------------------
# City tab
# ---------------------------------------------------------------------------

func _heat_color(lvl: float) -> Color:
	var c0 := Color("#22303a")
	var c1 := Color("#7d4a28")
	var c2 := Color("#b23a2e")
	if lvl <= 50.0:
		return c0.lerp(c1, clampf(lvl / 50.0, 0.0, 1.0))
	return c1.lerp(c2, clampf((lvl - 50.0) / 50.0, 0.0, 1.0))

func _build_city() -> void:
	_content.add_child(_wrap("Heat: cool (dark) to hot (red). Gold border = your district. Red border = the Vaskos. Hold all 8 districts to control the city.", 17, MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(grid)
	for def in Sim.data()["city"]["districts"]:
		var did: String = def["id"]
		var dd: Dictionary = state["districts"][did]
		var lvl := Sim.heat_level(dd)
		var owner_id: String = str(dd["control"])
		var owner_txt := "OPEN"
		var border := LINE
		if owner_id == "player":
			owner_txt = "YOURS"
			border = GOLD
		elif owner_id == "rival":
			owner_txt = "VASKO"
			border = RED
		if owner_id != "":
			owner_txt += " · %s/wk" % _money_text(Sim.racket_income(state, did))
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 126)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.text = "%s\nHeat %d\n%s" % [def["name"], int(round(lvl)), owner_txt]
		b.add_theme_font_size_override("font_size", 21)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var selected := did == _selected_district
		var bw := 4 if owner_id != "" else 2
		if selected:
			bw = 5
		_style_btn(b, _heat_color(lvl), border, Color("#ffffff"), bw)
		if selected:
			b.add_theme_stylebox_override("normal", _sb(_heat_color(lvl).lightened(0.12), Color("#ffffff"), 4, 10))
		b.pressed.connect(_on_select_district.bind(did))
		grid.add_child(b)
	# District detail
	var ddef := Sim.district_def(_selected_district)
	var dstate: Dictionary = state["districts"][_selected_district]
	var panel := _panel(GOLD if dstate["control"] == "player" else (RED if dstate["control"] == "rival" else LINE), 2)
	_content.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_lbl(ddef["name"], 26, TEXT))
	var owner_line := "No family holds this district."
	if dstate["control"] == "player":
		owner_line = "Your district. Rackets pay %s a week." % _money_text(Sim.racket_income(state, _selected_district))
	elif dstate["control"] == "rival":
		owner_line = "Vasko district. They collect %s a week here." % _money_text(Sim.racket_income(state, _selected_district))
	box.add_child(_wrap(owner_line, 19, GOLD if dstate["control"] == "player" else TEXT))
	box.add_child(_lbl("HEAT BY LAYER", 16, MUTED))
	for layer in Sim.LAYERS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var name_lbl := _lbl(["City police", "State police", "National agency"][Sim.LAYERS.find(layer)], 18, TEXT)
		name_lbl.custom_minimum_size = Vector2(170, 0)
		row.add_child(name_lbl)
		var v := float(dstate["heat"][layer])
		row.add_child(_bar(v, _heat_color(v).lightened(0.15)))
		var num := _lbl(str(int(round(v))), 18, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		num.custom_minimum_size = Vector2(44, 0)
		row.add_child(num)
		box.add_child(row)
	box.add_child(_lbl("PRICES IN THIS DISTRICT (100 = base)", 16, MUTED))
	var prow := VBoxContainer.new()
	for p in Sim.data()["city"]["products"]:
		var price := float(dstate["price"][p])
		var base := Sim.base_price(_selected_district, p)
		var diff := int(round(price - base))
		var arrow := "steady"
		if diff > 1:
			arrow = "+%d vs base" % diff
		elif diff < -1:
			arrow = "%d vs base" % diff
		prow.add_child(_lbl("%s: $%d (%s)" % [Sim.product_name(p), int(round(price)), arrow], 19, TEXT))
	box.add_child(prow)
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 8)
	var go_btn := _btn("Work a job here", 20, 56)
	go_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_btn(go_btn, Color("#3a2f14"), GOLD, GOLD, 2)
	go_btn.pressed.connect(_on_job_here)
	quick.add_child(go_btn)
	var fam_btn := _btn("See the family", 20, 56)
	fam_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fam_btn.pressed.connect(_on_tab.bind("family"))
	quick.add_child(fam_btn)
	box.add_child(quick)

func _on_select_district(did: String) -> void:
	_selected_district = did
	refresh()

func _on_job_here() -> void:
	_crew = []
	tab = "actions"
	_scroll.scroll_vertical = 0
	refresh()

# ---------------------------------------------------------------------------
# Family tab
# ---------------------------------------------------------------------------

func _build_family() -> void:
	_content.add_child(_section("Your family"))
	for def in Sim.data()["characters"]["characters"]:
		if def["faction"] != "player":
			continue
		var cid: String = def["id"]
		var ch: Dictionary = state["characters"][cid]
		var s: Dictionary = ch["skills"]
		var selected := cid == _sheet_id
		var line := "%s · %s\nMUS %d · BRA %d · CHA %d · NER %d\n%s · %s" % [
			ch["name"], ch["role"],
			int(s["muscle"]), int(s["brains"]), int(s["charm"]), int(s["nerve"]),
			", ".join(ch["traits"]), Sim.status_of(state, cid),
		]
		var b := _btn(line, 19, 104)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if selected:
			_style_btn(b, Color("#2b3742"), GOLD, TEXT, 2)
		b.pressed.connect(_on_select_sheet.bind(cid))
		_content.add_child(b)
	_content.add_child(_sheet_panel(_sheet_id))
	_content.add_child(_section("The Vaskos (rival family)"))
	_content.add_child(_wrap("Rival funds: %s. They act every week using the same actions you have." % _money_text(int(state["money"]["rival"])), 17, MUTED))
	for def in Sim.data()["characters"]["characters"]:
		if def["faction"] != "rival":
			continue
		var cid2: String = def["id"]
		var ch2: Dictionary = state["characters"][cid2]
		var s2: Dictionary = ch2["skills"]
		var selected2 := cid2 == _sheet_id
		var line2 := "%s · %s\nMUS %d · BRA %d · CHA %d · NER %d\n%s · %s" % [
			ch2["name"], ch2["role"],
			int(s2["muscle"]), int(s2["brains"]), int(s2["charm"]), int(s2["nerve"]),
			", ".join(ch2["traits"]), Sim.status_of(state, cid2),
		]
		var b2 := _btn(line2, 19, 104)
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if selected2:
			_style_btn(b2, Color("#2b3742"), RED, TEXT, 2)
		b2.pressed.connect(_on_select_sheet.bind(cid2))
		_content.add_child(b2)
	if state["characters"][_sheet_id]["faction"] == "rival":
		_content.add_child(_sheet_panel(_sheet_id))

func _on_select_sheet(cid: String) -> void:
	_sheet_id = cid
	var keep := _scroll.scroll_vertical
	refresh()
	_scroll.set_deferred("scroll_vertical", mini(keep, 300))

func _sheet_panel(cid: String) -> PanelContainer:
	var ch: Dictionary = state["characters"][cid]
	var is_player: bool = ch["faction"] == "player"
	var panel := _panel(GOLD if is_player else RED, 2)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_lbl("%s — %s" % [ch["name"], ch["role"]], 24, TEXT))
	box.add_child(_wrap("Age %d · %s · Status %s" % [int(ch["age"]), Sim.family_name(ch["faction"]), Sim.status_of(state, cid)], 18, MUTED))
	box.add_child(_lbl("SKILLS", 16, MUTED))
	var skill_colors := {"muscle": Color("#d98a4a"), "brains": Color("#5fa8d3"), "charm": Color("#c77dba"), "nerve": Color("#5fbf7f")}
	for sk in Sim.SKILLS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var nl := _lbl(sk.capitalize(), 18, TEXT)
		nl.custom_minimum_size = Vector2(92, 0)
		row.add_child(nl)
		row.add_child(_bar(float(ch["skills"][sk]), skill_colors[sk]))
		var num := _lbl(str(int(ch["skills"][sk])), 18, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		num.custom_minimum_size = Vector2(40, 0)
		row.add_child(num)
		box.add_child(row)
	# Opinion and ambition
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 8)
	var ol := _lbl("Opinion", 18, TEXT)
	ol.custom_minimum_size = Vector2(92, 0)
	orow.add_child(ol)
	var op := int(ch["opinion"])
	orow.add_child(_bar(float(op + 100) * 0.5, GOLD if op >= 0 else RED))
	var onum := _lbl("%+d" % op, 18, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	onum.custom_minimum_size = Vector2(52, 0)
	orow.add_child(onum)
	box.add_child(orow)
	var arow := HBoxContainer.new()
	arow.add_theme_constant_override("separation", 8)
	var al := _lbl("Ambition", 18, TEXT)
	al.custom_minimum_size = Vector2(92, 0)
	arow.add_child(al)
	arow.add_child(_bar(float(ch["ambition"]), Color("#c77dba")))
	var anum := _lbl(str(int(ch["ambition"])), 18, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	anum.custom_minimum_size = Vector2(52, 0)
	arow.add_child(anum)
	box.add_child(arow)
	box.add_child(_lbl("TRAITS", 16, MUTED))
	var traits_tbl: Dictionary = Sim.data()["traits"]
	for t in ch["traits"]:
		var desc := str(traits_tbl.get(t, {}).get("desc", ""))
		box.add_child(_wrap("%s — %s" % [str(t).capitalize(), desc], 18, GOLD))
	box.add_child(_lbl("SECRETS HELD: %d" % int(ch["secrets"]), 16, MUTED))
	if not is_player:
		box.add_child(_wrap("Opinion of you: %+d. A Vasko with low opinion is an enemy." % op, 18, MUTED))
	if ch["memory"] is Array and not ch["memory"].is_empty():
		box.add_child(_lbl("MEMORIES", 16, MUTED))
		for m in ch["memory"]:
			box.add_child(_wrap("· %s" % str(m), 17, TEXT))
	return panel

# ---------------------------------------------------------------------------
# Actions tab
# ---------------------------------------------------------------------------

func _action_def(action_id: String) -> Dictionary:
	var d := Sim.data()
	if d["instant_by_id"].has(action_id):
		return d["instant_by_id"][action_id]
	return d["jobs_by_id"].get(action_id, {})

func _build_actions() -> void:
	var d := Sim.data()
	_content.add_child(_section("Pick an action"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(grid)
	var all_actions := []
	for j in d["jobs"]["jobs"]:
		all_actions.append(j)
	for j in d["jobs"]["instant"]:
		all_actions.append(j)
	for a in all_actions:
		var aid: String = a["id"]
		var selected := aid == _selected_action
		var meta := ""
		if a.has("duration"):
			meta = "%d wk%s" % [int(a["duration"]), "" if int(a["duration"]) == 1 else "s"]
			if int(a.get("cost", 0)) > 0:
				meta += " · $%d" % int(a["cost"])
			elif int(a.get("base_payout", 0)) > 0:
				meta += " · $%d" % int(a["base_payout"])
		else:
			meta = "instant"
		var b := _btn("%s\n%s" % [a["name"], meta], 20, 72)
		if selected:
			_style_btn(b, Color("#3a2f14"), GOLD, GOLD, 2)
		b.pressed.connect(_on_select_action.bind(aid))
		grid.add_child(b)

	var action := _action_def(_selected_action)
	var is_instant: bool = d["instant_by_id"].has(_selected_action)
	var desc_panel := _panel()
	_content.add_child(desc_panel)
	desc_panel.add_child(_wrap("%s (%s). %s" % [action["name"], action.get("family", ""), action.get("desc", "")], 18, TEXT))

	if not is_instant:
		# District picker
		_content.add_child(_section("District"))
		var dgrid := GridContainer.new()
		dgrid.columns = 2
		dgrid.add_theme_constant_override("h_separation", 6)
		dgrid.add_theme_constant_override("v_separation", 6)
		dgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_content.add_child(dgrid)
		for def in d["city"]["districts"]:
			var did: String = def["id"]
			var dd: Dictionary = state["districts"][did]
			var sel := did == _selected_district
			var owner_txt := "open"
			if dd["control"] == "player":
				owner_txt = "yours"
			elif dd["control"] == "rival":
				owner_txt = "Vasko"
			var pb := Sim.payout_preview(state, action, did) if int(action.get("base_payout", 0)) > 0 else 0
			var txt := "%s\n%s · heat %d" % [def["name"], owner_txt, int(round(Sim.heat_level(dd)))]
			if pb > 0:
				txt += " · $%d" % pb
			var b2 := _btn(txt, 17, 66)
			if sel:
				_style_btn(b2, Color("#3a2f14"), GOLD, GOLD, 2)
			b2.pressed.connect(_on_select_district_action.bind(did))
			dgrid.add_child(b2)

	# Crew picker
	var label_txt := "Crew (pick one or more)" if not is_instant else "Crew to lie low (optional)"
	_content.add_child(_section(label_txt))
	var cgrid := GridContainer.new()
	cgrid.columns = 2
	cgrid.add_theme_constant_override("h_separation", 6)
	cgrid.add_theme_constant_override("v_separation", 6)
	cgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(cgrid)
	var req: Dictionary = action.get("required", {})
	for def2 in d["characters"]["characters"]:
		if def2["faction"] != "player":
			continue
		var cid: String = def2["id"]
		var ch: Dictionary = state["characters"][cid]
		var available := Sim.is_available(state, cid)
		var picked := _crew.has(cid)
		var best_skill := ""
		var best_w := -1.0
		for k in req.keys():
			if float(req[k]) > best_w:
				best_w = float(req[k])
				best_skill = k
		var info := ""
		if best_skill != "":
			info = "%s %d" % [best_skill.capitalize(), int(ch["skills"][best_skill])]
		var txt2 := "%s\n%s" % [ch["name"], info if available else Sim.status_of(state, cid)]
		if available and info != "":
			txt2 += " · " + Sim.status_of(state, cid)
		var cb := _btn(txt2, 18, 72)
		cb.disabled = not available
		if picked:
			_style_btn(cb, Color("#3a2f14"), GOLD, GOLD, 2)
		cb.pressed.connect(_on_toggle_crew.bind(cid))
		cgrid.add_child(cb)

	# Preview and start
	var prev := _panel(GOLD, 2)
	_content.add_child(prev)
	var pbox := VBoxContainer.new()
	pbox.add_theme_constant_override("separation", 4)
	prev.add_child(pbox)
	if is_instant:
		var did_hot := Sim.hottest_district(state, "player")
		var relief := float(action.get("heat_relief", 10)) + 2.0 * float(_crew.size())
		pbox.add_child(_wrap("Cools about %d city heat in %s (the hottest district you hold)." % [int(round(relief)), Sim.district_name(did_hot)], 19, TEXT))
	else:
		var valid_crew := []
		for cid2 in _crew:
			if Sim.is_available(state, cid2):
				valid_crew.append(cid2)
		var dname := Sim.district_name(_selected_district)
		if valid_crew.is_empty():
			pbox.add_child(_wrap("Pick crew members above to see the odds.", 19, MUTED))
		else:
			var power := Sim.total_power(action, valid_crew, state)
			var chance := Sim.job_chance(state, action, valid_crew)
			var take := Sim.payout_preview(state, action, _selected_district)
			pbox.add_child(_lbl("Crew power %.0f vs difficulty %d" % [power, int(action["difficulty"])], 18, MUTED))
			pbox.add_child(_lbl("Success chance: %d%%" % int(round(chance * 100.0)), 22, GOLD))
			if take > 0:
				pbox.add_child(_lbl("Payout on success: %s (expected %s)" % [_money_text(take), _money_text(int(round(take * chance)))], 19, TEXT))
			if action.has("heat_relief"):
				var rel: Dictionary = action["heat_relief"]
				pbox.add_child(_wrap("Cools heat in %s: city -%d, state -%d, national -%d." % [dname, int(rel.get("city", 0)), int(rel.get("state", 0)), int(rel.get("national", 0))], 19, TEXT))
			else:
				pbox.add_child(_lbl("Adds about %d city heat in %s." % [int(action.get("heat", 0)), dname], 19, TEXT))
			if action.get("claim", false):
				pbox.add_child(_wrap("Success puts %s under your control." % dname, 19, TEXT))
			pbox.add_child(_wrap("Risk per crew member if things go wrong: %d%% arrest, %d%% injury." % [int(round(float(action["risk"]) * 100.0)), int(round(float(action["risk"]) * 60.0))], 18, MUTED))
		if int(action.get("cost", 0)) > 0:
			pbox.add_child(_lbl("Cost paid now: %s" % _money_text(int(action["cost"])), 19, RED))
	# Active jobs
	_content.add_child(_section("Jobs in progress"))
	if state["jobs"].is_empty():
		_content.add_child(_wrap("No crews are out this week. Pick an action above, then press PLAY or FAST to end the week.", 18, MUTED))
	for job in state["jobs"]:
		var ja: Dictionary = d["jobs_by_id"].get(job["job"], {})
		var is_mine: bool = job["faction"] == "player"
		var jl := "%s · %s · %s · %d week%s left" % [
			"YOURS" if is_mine else "VASKOS",
			ja.get("name", job["job"]),
			Sim.district_name(job["district"]),
			int(job["weeks_left"]), "" if int(job["weeks_left"]) == 1 else "s",
		]
		if is_mine:
			jl += "\n" + _char_names(job["crew"])
		var jp := _panel(GOLD if is_mine else RED, 1)
		jp.add_child(_wrap(jl, 18, TEXT))
		_content.add_child(jp)

func _on_select_action(aid: String) -> void:
	_selected_action = aid
	refresh()

func _on_select_district_action(did: String) -> void:
	_selected_district = did
	refresh()

func _on_toggle_crew(cid: String) -> void:
	if _crew.has(cid):
		_crew.erase(cid)
	else:
		if Sim.is_available(state, cid):
			_crew.append(cid)
	refresh()

func _on_start_action() -> void:
	var crew: Array = []
	for cid in _crew:
		if Sim.is_available(state, cid):
			crew.append(cid)
	var action := _action_def(_selected_action)
	var res := Sim.start_action(state, _selected_action, _selected_district, crew)
	if res["ok"]:
		_set_toast("Order given: %s in %s." % [action["name"], Sim.district_name(_selected_district)], true)
		_crew.clear()
	else:
		_set_toast(str(res["error"]), false)
	refresh()

# ---------------------------------------------------------------------------
# Paper tab (weekly report)
# ---------------------------------------------------------------------------

func _build_paper() -> void:
	var report: Dictionary = state["last_report"]
	var mast := _lbl(str(Sim.data()["city"].get("newspaper", "The Ledger")).to_upper(), 31, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_content.add_child(mast)
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 2)
	_content.add_child(line)
	if report.is_empty():
		_content.add_child(_wrap("The presses are quiet. Press PLAY or FAST to end the week and get the first edition.", 20, MUTED))
	else:
		_content.add_child(_lbl("WEEK %d EDITION · PORT VELLICH · ONE DOLLAR" % int(report["week"]), 16, MUTED, HORIZONTAL_ALIGNMENT_CENTER))
		var delta := int(report.get("money_delta", 0))
		_content.add_child(_lbl("Family funds: %s (%s%d this week)" % [_money_text(int(report["money"])), "+" if delta >= 0 else "-", absi(delta)], 19, GOLD if delta >= 0 else RED, HORIZONTAL_ALIGNMENT_CENTER))
		_content.add_child(_section("Front page"))
		if report["headlines"].is_empty():
			_content.add_child(_wrap("A quiet week in the city. No family job made the front page.", 20, MUTED))
		for h in report["headlines"]:
			_content.add_child(_wrap("· %s" % str(h), 21, TEXT))
		_content.add_child(_section("Rival watch"))
		if report["rival"].is_empty():
			_content.add_child(_wrap("The Vaskos kept to themselves this week.", 19, MUTED))
		for r in report["rival"]:
			_content.add_child(_wrap("· %s" % str(r), 19, TEXT))
		_content.add_child(_section("Police blotter"))
		if report["heat"].is_empty():
			_content.add_child(_wrap("The streets are cool. No district is drawing attention.", 19, MUTED))
		for hh in report["heat"]:
			_content.add_child(_wrap("· %s" % str(hh), 19, TEXT))
		_content.add_child(_section("Market prices"))
		for m in report["market"]:
			_content.add_child(_lbl(str(m), 19, TEXT))
		if not report["notices"].is_empty():
			_content.add_child(_section("Family notices"))
			for n in report["notices"]:
				_content.add_child(_wrap("· %s" % str(n), 19, TEXT))
		_content.add_child(_section("Automation"))
		var auto_lines: Array = report.get("automation", [])
		if auto_lines.is_empty():
			_content.add_child(_wrap("No automatic orders this week.", 19, MUTED))
		for a in auto_lines:
			_content.add_child(_wrap("· %s" % str(a), 19, GOLD))
	_content.add_child(_section("Saves"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var save_btn := _btn("SAVE GAME", 20, 58)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.pressed.connect(_on_save)
	row.add_child(save_btn)
	var load_btn := _btn("LOAD GAME", 20, 58)
	load_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	load_btn.pressed.connect(_on_load)
	row.add_child(load_btn)
	_content.add_child(row)

func _on_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		_set_toast("Could not save the game on this device.", false)
	else:
		f.store_string(Sim.to_json(state))
		f.close()
		_set_toast("Game saved (week %d)." % int(state["week"]), true)
	refresh()

func _on_load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_set_toast("No saved game found yet.", false)
		refresh()
		return
	var text := FileAccess.get_file_as_string(SAVE_PATH)
	var loaded := Sim.from_json(text)
	if loaded.is_empty():
		_set_toast("The save file is damaged.", false)
	else:
		state = loaded
		if state["pending_event"] != null:
			_open_event()
		_set_toast("Game loaded (week %d)." % int(state["week"]), true)
		_check_result()
	refresh()

# ---------------------------------------------------------------------------
# Rules tab (automation policy)
# ---------------------------------------------------------------------------

func _rule_label(field: Dictionary, value: Variant) -> String:
	var fmt := str(field.get("fmt", "number"))
	if fmt == "percent":
		return "%d%%" % int(round(float(value) * 100.0))
	if fmt == "money":
		return "$%d" % int(round(float(value)))
	return str(int(round(float(value))))

func _build_rules() -> void:
	var policy_on := Sim.policy_is_on(state)
	var master := _btn("AUTOMATION: %s" % ("ON (tap to turn off)" if policy_on else "OFF (tap to turn on)"), 21, 62)
	if policy_on:
		_style_btn(master, Color("#3a2f14"), GOLD, GOLD, 2)
	else:
		_style_btn(master, PANEL2, LINE, MUTED, 2)
	master.pressed.connect(_on_toggle_automation)
	_content.add_child(master)
	_content.add_child(_wrap("Each week the family follows these rules by itself. Turn a rule off or change its limits at any time. Every automatic order is listed on the Paper tab, so you can step in when you want.", 17, MUTED))
	for def in Sim.data()["rules"].get("rules", []):
		var rid: String = str(def["id"])
		var on := Sim.rule_is_on(state, def)
		var panel := _panel(GOLD if on and policy_on else LINE, 2 if on and policy_on else 1)
		_content.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		panel.add_child(box)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		box.add_child(head)
		var title := _lbl(str(def.get("name", rid)), 23, TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title)
		var toggle := _btn("ON" if on else "OFF", 20, 54)
		toggle.custom_minimum_size = Vector2(92, 54)
		toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
		if on:
			_style_btn(toggle, Color("#3a2f14"), GOLD, GOLD, 2)
		else:
			_style_btn(toggle, PANEL2, LINE, MUTED, 2)
		toggle.pressed.connect(_on_toggle_rule.bind(rid))
		head.add_child(toggle)
		box.add_child(_wrap(str(def.get("desc", "")), 17, MUTED))
		for field in def.get("fields", []):
			var key: String = str(field["key"])
			var value: Variant = Sim.rule_value(state, def, key)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			box.add_child(row)
			var fl := _lbl(str(field.get("label", key)), 19, TEXT)
			fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(fl)
			var minus := _btn("−", 26, 54)
			minus.custom_minimum_size = Vector2(54, 54)
			minus.size_flags_horizontal = Control.SIZE_SHRINK_END
			minus.disabled = not on or not policy_on
			minus.pressed.connect(_on_step_rule.bind(rid, key, -1.0))
			row.add_child(minus)
			var val_lbl := _lbl(_rule_label(field, value), 21, GOLD if on else MUTED, HORIZONTAL_ALIGNMENT_CENTER)
			val_lbl.custom_minimum_size = Vector2(84, 0)
			val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(val_lbl)
			var plus := _btn("+", 26, 54)
			plus.custom_minimum_size = Vector2(54, 54)
			plus.size_flags_horizontal = Control.SIZE_SHRINK_END
			plus.disabled = not on or not policy_on
			plus.pressed.connect(_on_step_rule.bind(rid, key, 1.0))
			row.add_child(plus)

func _on_toggle_automation() -> void:
	state["policy"]["enabled"] = not Sim.policy_is_on(state)
	_set_toast("Automation %s." % ("on" if Sim.policy_is_on(state) else "off"), true)
	refresh()

func _on_toggle_rule(rid: String) -> void:
	var def := _rule_def(rid)
	if def.is_empty():
		return
	Sim.ensure_policy(state)
	state["policy"]["rules"][rid]["enabled"] = not Sim.rule_is_on(state, def)
	_set_toast("%s rule %s." % [str(def.get("name", rid)), "on" if Sim.rule_is_on(state, def) else "off"], true)
	refresh()

func _rule_def(rid: String) -> Dictionary:
	for def in Sim.data()["rules"].get("rules", []):
		if str(def["id"]) == rid:
			return def
	return {}

func _on_step_rule(rid: String, key: String, direction: float) -> void:
	var def := _rule_def(rid)
	if def.is_empty():
		return
	var field := {}
	for f in def.get("fields", []):
		if str(f["key"]) == key:
			field = f
			break
	if field.is_empty():
		return
	Sim.ensure_policy(state)
	var cur := float(Sim.rule_value(state, def, key))
	var step := float(field.get("step", 1))
	var nxt := clampf(cur + step * direction, float(field.get("min", 0)), float(field.get("max", 99999)))
	# Keep whole numbers clean (JSON turns ints into floats on load).
	if step >= 1.0:
		nxt = float(int(round(nxt)))
	else:
		nxt = snappedf(nxt, 0.01)
	state["policy"]["rules"][rid][key] = nxt
	refresh()

# ---------------------------------------------------------------------------
# Event overlay
# ---------------------------------------------------------------------------

func _open_event() -> void:
	if state["pending_event"] == null:
		return
	var ev := Sim.event_definition(str(state["pending_event"]["id"]))
	if ev.is_empty():
		state["pending_event"] = null
		return
	if not _overlay.visible:
		_speed_before_event = speed
		speed = 0
	_overlay_event_id = str(ev["id"])
	_clear(_event_box)
	_event_box.add_child(_lbl("EVENT · WEEK %d" % int(state["week"]), 17, GOLD))
	_event_box.add_child(_wrap(str(ev["title"]), 28, TEXT))
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 2)
	_event_box.add_child(line)
	_event_box.add_child(_wrap(str(ev["text"]), 21, TEXT))
	var choices: Array = ev["choices"]
	for i in range(choices.size()):
		var c: Dictionary = choices[i]
		var b := _btn(str(c["label"]), 21, 62)
		b.pressed.connect(_on_event_choice.bind(i))
		_event_box.add_child(b)
	_overlay.visible = true
	_refresh_chrome()

func _on_event_choice(index: int) -> void:
	var outcome := Sim.resolve_event(state, index)
	_overlay.visible = false
	_overlay_event_id = ""
	_set_toast(outcome, true)
	if speed == 0 and _speed_before_event != 0:
		speed = _speed_before_event
		_timer = 0.0
	if Sim.game_result(state) != Sim.RESULT_PLAYING:
		_check_result()
	refresh()

# ---------------------------------------------------------------------------
# Win / lose screen
# ---------------------------------------------------------------------------

func _check_result() -> void:
	var result := Sim.game_result(state)
	if result == Sim.RESULT_PLAYING:
		_result_shown = ""
		_result_overlay.visible = false
		return
	if _result_overlay.visible and _result_shown == result:
		return
	_result_shown = result
	speed = 0
	_timer = 0.0
	_build_result(result)
	_result_overlay.visible = true
	_refresh_chrome()

func _build_result(result: String) -> void:
	_clear(_result_box)
	var win := result == Sim.RESULT_WIN
	var title_str := "THE CITY IS YOURS" if win else "THE FAMILY IS FINISHED"
	var color := GOLD if win else RED
	_result_box.add_child(_lbl("WEEK %d" % int(state["week"]), 17, MUTED))
	_result_box.add_child(_lbl(title_str, 32, color))
	var line := ColorRect.new()
	line.color = LINE
	line.custom_minimum_size = Vector2(0, 2)
	_result_box.add_child(line)
	if win:
		_result_box.add_child(_wrap("%s holds all %d districts of Port Vellich. Every racket in the city pays your family." % [Sim.family_name("player"), int(state["districts"].size())], 21, TEXT))
	else:
		_result_box.add_child(_wrap("The money is gone and the whole crew is in jail. The Vaskos take what is left.", 21, TEXT))
	_result_box.add_child(_lbl("Family funds: %s" % _money_text(int(state["money"]["player"])), 19, MUTED))
	var new_btn := _btn("NEW GAME", 23, 64)
	_style_btn(new_btn, GOLD, GOLD, Color("#15100a"), 2)
	new_btn.pressed.connect(_on_new_game)
	_result_box.add_child(new_btn)

func _on_new_game() -> void:
	_result_overlay.visible = false
	_result_shown = ""
	_overlay.visible = false
	_overlay_event_id = ""
	_crew.clear()
	_speed_before_event = 0
	state = Sim.new_game(int(Time.get_unix_time_from_system()) % 100000 + 1)
	speed = 0
	_timer = 0.0
	tab = "city"
	_selected_district = "old_harbor"
	_selected_action = "protection"
	_sheet_id = "c_mara"
	_toast = ""
	_scroll.scroll_vertical = 0
	refresh()
