class_name CombatHUD
extends CanvasLayer

var p1_bar: ProgressBar
var p2_bar: ProgressBar
var p1_skill_bar: ProgressBar
var p2_skill_bar: ProgressBar
var p1_stance_lbl: Label
var p2_mode_lbl: Label
var level_lbl: Label
var move_callout_lbl: Label
var branch_prompt_lbl: Label
var controls_lbl: Label
var lobby_panel: PanelContainer
var lobby_status_lbl: Label
var lobby_ip_edit: LineEdit
var lobby_lport_edit: LineEdit
var lobby_pport_edit: LineEdit
var _lobby_arena = null
var roster_panel: PanelContainer
var roster_p1_lbl: Label
var roster_p2_lbl: Label
var _sel_p1 := "jian"
var _sel_p2 := "tariq"
var _callout_timer := 0.0
var _combo_boxes: Array[Control] = []       # "3 HITS / COMBO", left for the first player, right for the second
var _combo_moves: Array[Tween] = [null, null]

func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Top health bars
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 36
	top.offset_right = -36
	top.offset_top = 20
	top.offset_bottom = 86
	top.add_theme_constant_override("separation", 40)
	root.add_child(top)

	var p1_box := VBoxContainer.new()
	p1_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(p1_box)
	p1_stance_lbl = Label.new()
	p1_stance_lbl.text = "JIAN  |  KUNG FU (SPECIALTY)"
	p1_stance_lbl.add_theme_font_size_override("font_size", 18)
	p1_box.add_child(p1_stance_lbl)
	p1_bar = _make_bar(Color(0.95, 0.72, 0.25))
	p1_box.add_child(p1_bar)
	p1_skill_bar = _make_bar(Color(0.32, 0.86, 0.98))
	p1_skill_bar.custom_minimum_size = Vector2(0, 10)
	p1_skill_bar.value = 50.0
	p1_box.add_child(p1_skill_bar)

	var p2_box := VBoxContainer.new()
	p2_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(p2_box)
	p2_mode_lbl = Label.new()
	p2_mode_lbl.text = "TARIQ  |  SPARRING AI (T)"
	p2_mode_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p2_mode_lbl.add_theme_font_size_override("font_size", 18)
	p2_box.add_child(p2_mode_lbl)
	p2_bar = _make_bar(Color(0.38, 0.56, 0.96))
	p2_box.add_child(p2_bar)
	p2_skill_bar = _make_bar(Color(0.95, 0.45, 0.35))
	p2_skill_bar.custom_minimum_size = Vector2(0, 10)
	p2_skill_bar.value = 50.0
	p2_box.add_child(p2_skill_bar)

	# Top-center level objective & unlock status
	level_lbl = Label.new()
	level_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	level_lbl.offset_top = 92
	level_lbl.offset_left = -360
	level_lbl.offset_right = 360
	level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_lbl.add_theme_font_size_override("font_size", 15)
	level_lbl.modulate = Color(0.82, 0.92, 1.0)
	root.add_child(level_lbl)

	# Center move / hit callout
	move_callout_lbl = Label.new()
	move_callout_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	move_callout_lbl.offset_top = 120
	move_callout_lbl.offset_left = -280
	move_callout_lbl.offset_right = 280
	move_callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	move_callout_lbl.add_theme_font_size_override("font_size", 24)
	root.add_child(move_callout_lbl)

	# Kung Fu branch window prompt
	branch_prompt_lbl = Label.new()
	branch_prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	branch_prompt_lbl.offset_top = 142
	branch_prompt_lbl.offset_left = -340
	branch_prompt_lbl.offset_right = 340
	branch_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	branch_prompt_lbl.add_theme_font_size_override("font_size", 18)
	branch_prompt_lbl.modulate = Color(1.0, 0.85, 0.3)
	branch_prompt_lbl.visible = false
	root.add_child(branch_prompt_lbl)

	# Bottom controls legend
	controls_lbl = Label.new()
	controls_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	controls_lbl.offset_bottom = -14
	controls_lbl.offset_top = -46
	controls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls_lbl.add_theme_font_size_override("font_size", 14)
	controls_lbl.modulate = Color(0.86, 0.88, 0.92, 0.9)
	controls_lbl.text = "WASD: Move  |  1: Kung Fu  2: Karate  3: MMA  |  J: Hand/Combo  K: Heavy/Double Kick  U: Kick  L: Cross-Style  |  Space: Guard  E: Evade  |  H: Hide HUD  |  T: AI  |  R: Reset"
	root.add_child(controls_lbl)

	for i in 2:
		_combo_boxes.append(_make_combo(root, i))
	_build_lobby_overlay(root)
	_build_roster_overlay(root)

func _build_lobby_overlay(root: Control) -> void:
	lobby_panel = PanelContainer.new()
	lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
	lobby_panel.offset_left = -240
	lobby_panel.offset_right = 240
	lobby_panel.offset_top = -175
	lobby_panel.offset_bottom = 175
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.10, 0.92)
	sb.border_color = Color(0.42, 0.78, 1.0, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	lobby_panel.add_theme_stylebox_override("panel", sb)
	lobby_panel.visible = false
	root.add_child(lobby_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	lobby_panel.add_child(v)

	var title := Label.new()
	title.text = "ONLINE 1v1 LOBBY (UDP ROLLBACK)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 18)
	title.modulate = Color(0.55, 0.88, 1.0)
	v.add_child(title)

	lobby_status_lbl = Label.new()
	lobby_status_lbl.text = "Status: OFFLINE"
	lobby_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lobby_status_lbl.add_theme_font_size_override("font_size", 14)
	v.add_child(lobby_status_lbl)

	lobby_ip_edit = _make_field(v, "Peer IP:", "127.0.0.1")
	lobby_lport_edit = _make_field(v, "Local Port:", "7777")
	lobby_pport_edit = _make_field(v, "Peer Port:", "7778")

	var row1 := HBoxContainer.new()
	row1.alignment = BoxContainer.ALIGNMENT_CENTER
	row1.add_theme_constant_override("separation", 10)
	v.add_child(row1)
	var b_host := Button.new()
	b_host.text = "HOST (P1)"
	b_host.pressed.connect(func():
		if _lobby_arena != null:
			_lobby_arena.start_online_host(int(lobby_lport_edit.text), lobby_ip_edit.text.strip_edges(), int(lobby_pport_edit.text))
	)
	row1.add_child(b_host)
	var b_join := Button.new()
	b_join.text = "JOIN (P2)"
	b_join.pressed.connect(func():
		if _lobby_arena != null:
			_lobby_arena.start_online_join(int(lobby_lport_edit.text), lobby_ip_edit.text.strip_edges(), int(lobby_pport_edit.text))
	)
	row1.add_child(b_join)

	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	row2.add_theme_constant_override("separation", 10)
	v.add_child(row2)
	var b_disc := Button.new()
	b_disc.text = "DISCONNECT"
	b_disc.pressed.connect(func():
		if _lobby_arena != null:
			_lobby_arena.stop_online()
			show_callout("DISCONNECTED FROM ONLINE SESSION", Color(0.85, 0.85, 0.9))
	)
	row2.add_child(b_disc)
	var b_close := Button.new()
	b_close.text = "CLOSE (F9)"
	b_close.pressed.connect(func():
		lobby_panel.visible = false
	)
	row2.add_child(b_close)

func _make_field(parent: Control, label_txt: String, default_val: String) -> LineEdit:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	parent.add_child(h)
	var l := Label.new()
	l.text = label_txt
	l.custom_minimum_size = Vector2(110, 0)
	h.add_child(l)
	var e := LineEdit.new()
	e.text = default_val
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(e)
	return e

func toggle_lobby(arena) -> void:
	_lobby_arena = arena
	lobby_panel.visible = not lobby_panel.visible

func close_panels() -> void:
	if lobby_panel != null:
		lobby_panel.visible = false
	if roster_panel != null:
		roster_panel.visible = false

func is_lobby_open() -> bool:
	return lobby_panel != null and lobby_panel.visible

func _build_roster_overlay(root: Control) -> void:
	roster_panel = PanelContainer.new()
	roster_panel.set_anchors_preset(Control.PRESET_CENTER)
	roster_panel.offset_left = -380
	roster_panel.offset_right = 380
	roster_panel.offset_top = -230
	roster_panel.offset_bottom = 230
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.10, 0.94)
	sb.border_color = Color(0.95, 0.72, 0.25, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	roster_panel.add_theme_stylebox_override("panel", sb)
	roster_panel.visible = false
	root.add_child(roster_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	roster_panel.add_child(v)

	var title := Label.new()
	title.text = "FIGHTER SELECT (F10)"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.modulate = Color(1.0, 0.85, 0.32)
	v.add_child(title)

	roster_p1_lbl = Label.new()
	roster_p1_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(roster_p1_lbl)
	var row1 := GridContainer.new()
	row1.columns = 5
	row1.add_theme_constant_override("h_separation", 8)
	row1.add_theme_constant_override("v_separation", 6)
	v.add_child(row1)
	for rid in StanceData.ROSTER_ORDER:
		var prof: Dictionary = StanceData.ROSTER[rid]
		var b := Button.new()
		b.text = "%s\n(%s)" % [prof["name"], StanceData.STANCE_NAMES[prof["specialty"]]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_sel_p1 = rid
			_refresh_roster_labels()
		)
		row1.add_child(b)

	roster_p2_lbl = Label.new()
	roster_p2_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(roster_p2_lbl)
	var row2 := GridContainer.new()
	row2.columns = 5
	row2.add_theme_constant_override("h_separation", 8)
	row2.add_theme_constant_override("v_separation", 6)
	v.add_child(row2)
	for rid in StanceData.ROSTER_ORDER:
		var prof: Dictionary = StanceData.ROSTER[rid]
		var b := Button.new()
		b.text = "%s\n(%s)" % [prof["name"], StanceData.STANCE_NAMES[prof["specialty"]]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			_sel_p2 = rid
			_refresh_roster_labels()
		)
		row2.add_child(b)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	v.add_child(actions)
	var b_apply := Button.new()
	b_apply.text = "APPLY MATCHUP"
	b_apply.pressed.connect(func():
		if _lobby_arena != null and _lobby_arena.net_active:
			_lobby_arena.choose_online_fighter(_sel_p1 if _lobby_arena.net_sim.local_slot == 0 else _sel_p2)
		elif _lobby_arena != null:
			_lobby_arena.set_matchup(_sel_p1, _sel_p2)
		roster_panel.visible = false
	)
	actions.add_child(b_apply)
	var b_close := Button.new()
	b_close.text = "CLOSE (F10)"
	b_close.pressed.connect(func():
		roster_panel.visible = false
	)
	actions.add_child(b_close)
	_refresh_roster_labels()

func _refresh_roster_labels() -> void:
	if roster_p1_lbl != null:
		var p1p: Dictionary = StanceData.ROSTER[_sel_p1]
		roster_p1_lbl.text = "P1: %s (%s)  |  Passive: %s — %s" % [p1p["name"], p1p.get("discipline", ""), p1p.get("passive_name", ""), p1p.get("passive_desc", "")]
	if roster_p2_lbl != null:
		var p2p: Dictionary = StanceData.ROSTER[_sel_p2]
		var mir := "  (MIRROR)" if _sel_p1 == _sel_p2 else ""
		roster_p2_lbl.text = "P2: %s (%s)%s  |  Passive: %s — %s" % [p2p["name"], p2p.get("discipline", ""), mir, p2p.get("passive_name", ""), p2p.get("passive_desc", "")]

func toggle_roster(arena) -> void:
	_lobby_arena = arena
	_sel_p1 = arena.p1_roster_id
	_sel_p2 = arena.p2_roster_id
	_refresh_roster_labels()
	roster_panel.visible = not roster_panel.visible

func is_roster_open() -> bool:
	return roster_panel != null and roster_panel.visible

func _make_bar(fill_col: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 22)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.13, 0.16, 0.85)
	bg.corner_radius_top_left = 4
	bg.corner_radius_top_right = 4
	bg.corner_radius_bottom_left = 4
	bg.corner_radius_bottom_right = 4
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.corner_radius_top_left = 4
	fg.corner_radius_top_right = 4
	fg.corner_radius_bottom_left = 4
	fg.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	return bar

func _make_combo(root: Control, slot: int) -> Control:
	var lean := FontVariation.new()              # heavy and slanted, as in the first game
	lean.base_font = ThemeDB.fallback_font
	lean.variation_embolden = 1.1
	lean.variation_transform = Transform2D(Vector2(1, 0), Vector2(.22, 1), Vector2.ZERO)
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size = Vector2(330, 110)
	box.set_anchors_preset(Control.PRESET_TOP_LEFT if slot == 0 else Control.PRESET_TOP_RIGHT)
	box.offset_left = 44 if slot == 0 else -374
	box.offset_right = 374 if slot == 0 else -44
	box.offset_top = 128
	box.offset_bottom = 238
	box.pivot_offset = Vector2(40 if slot == 0 else 290, 50)
	box.visible = false
	root.add_child(box)
	for row in 2:
		var l := Label.new()
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.offset_top = 0 if row == 0 else 64
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if slot == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_font_override("font", lean)
		l.add_theme_font_size_override("font_size", 50 if row == 0 else 21)
		l.add_theme_constant_override("outline_size", 14 if row == 0 else 8)
		l.add_theme_color_override("font_outline_color", Color(.10, .03, .0, .92))
		box.add_child(l)
	return box

func show_combo(slot: int, hits: int) -> void:
	var box := _combo_boxes[slot]
	var hot := clampf((hits - 2) / 5.0, 0.0, 1.0)
	var number: Label = box.get_child(0)
	var word: Label = box.get_child(1)
	number.text = "%d HITS" % hits
	number.add_theme_color_override("font_color", Color(1.0, .84, .30).lerp(Color(1.0, .36, .16), hot))
	word.text = "BRUTAL!" if hits >= 6 else ("GREAT COMBO" if hits >= 4 else "COMBO")
	if _combo_moves[slot] != null:
		_combo_moves[slot].kill()
	box.visible = true
	box.modulate = Color(1.6, 1.6, 1.6, 1.0)
	box.scale = Vector2.ONE * (1.45 + .25 * hot)
	var t := create_tween()
	_combo_moves[slot] = t
	t.set_parallel(true)
	t.tween_property(box, "scale", Vector2.ONE * (1.0 + .18 * hot), .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(box, "modulate", Color.WHITE, .22)
	t.tween_property(box, "modulate:a", 0.0, .30).set_delay(1.1)
	t.chain().tween_callback(box.hide)

func hide_combo() -> void:
	for i in _combo_boxes.size():
		if _combo_moves[i] != null:
			_combo_moves[i].kill()
		_combo_boxes[i].visible = false

func show_callout(text: String, col: Color) -> void:
	move_callout_lbl.text = text
	move_callout_lbl.modulate = col
	_callout_timer = 1.4

func update_hud(p1: Fighter, p2: Fighter, dt: float, arena = null) -> void:
	p1_bar.max_value = p1.max_health
	p1_bar.value = p1.health
	p2_bar.max_value = p2.max_health
	p2_bar.value = p2.health
	if p1_skill_bar != null:
		p1_skill_bar.value = p1.skill_meter
	if p2_skill_bar != null:
		p2_skill_bar.value = p2.skill_meter
	var s1: String = StanceData.STANCE_NAMES[p1.stance]
	var spec1 := " (SPEC)" if p1.stance == p1.specialty else ""
	var rdy1 := "  [I: SKILL READY]" if p1.skill_meter >= 50.0 else ""
	p1_stance_lbl.text = "%s  |  %s%s%s" % [p1.fighter_name.to_upper(), s1, spec1, rdy1]
	p1_stance_lbl.modulate = StanceData.STANCE_COLORS[p1.stance]

	var s2: String = StanceData.STANCE_NAMES[p2.stance]
	var spec2 := " (SPEC)" if p2.stance == p2.specialty else ""
	var rdy2 := "  [P: SKILL]" if p2.is_player and p2.skill_meter >= 50.0 else ""
	if p2.is_player:
		p2_mode_lbl.text = "%s  |  %s%s%s  [2P (T)]" % [p2.fighter_name.to_upper(), s2, spec2, rdy2]
		p2_mode_lbl.modulate = StanceData.STANCE_COLORS[p2.stance]
		controls_lbl.text = "P1: WASD · 1/2/3 · J/K/U/L/O · I: Signature · Space/E  ||  P2: Arrows · 8/9/0 · , . / ; \\ · P/Num+: Signature · ]/Num0  ||  F10: 10 Fighters"
	else:
		var modes := ["PASSIVE", "AUTO-GUARD", "SPARRING AI"]
		p2_mode_lbl.text = "%s  |  %s  [%s (T)]" % [p2.fighter_name.to_upper(), s2, modes[p2.ai_mode]]
		p2_mode_lbl.modulate = Color.WHITE
		controls_lbl.text = "WASD · 1/2/3 · J/K/U/L · I: Signature · O: Unlocked · Q/C: Next P1/P2 Fighter · F10: All 10 · Space/E Guard/Evade · R: Reset"

	if arena != null and arena.prog != null:
		var unlocked_n: int = arena.prog.unlocked_combos.size()
		if arena.net_active and arena.net_sim != null:
			var conn: String = arena.net_sim.problem if arena.net_sim.problem != "" else ("CONNECTED" if arena.net_sim.peer_connected else "WAITING FOR THE OTHER PLAYER...")
			if arena.net_sim.problem != "":
				level_lbl.text = "ONLINE  |  " + conn
			else:
				level_lbl.text = "ONLINE: YOU ARE %s  |  %s  |  Q/F10: YOUR FIGHTER  |  R: REMATCH  |  F9: LOBBY" % [(arena.p1 if arena.net_sim.local_slot == 0 else arena.p2).fighter_name.to_upper(), conn]
			controls_lbl.text = "WASD · 1/2/3 · J/K/U/L · I: Signature · O: Unlocked · Space/E Guard/Evade · Q or F10: Your Fighter · R: Rematch"
			if lobby_status_lbl != null:
				lobby_status_lbl.text = "Status: %s (%s)" % [conn, arena.net_role.to_upper()]
		else:
			if lobby_status_lbl != null:
				lobby_status_lbl.text = "Status: OFFLINE"
			if arena.story != null:
				level_lbl.text = "THE BROKEN FORM  |  CHAPTER 1: THE OPENING  |  F8: LEAVE STORY"
				p2_mode_lbl.text = "%s  |  %s" % [p2.fighter_name.to_upper(), s2]
				controls_lbl.text = "WASD · 1/2/3 · J/K/U/L · I: Dragon Palm · O: Unlocked · Space/E Guard/Evade · R: Restart fight"
			elif arena.active_level > 0:
				var lv := ProgressionManager.get_level(arena.active_level)
				var status := "CLEARED — Press [O] to practice!" if arena.level_cleared else ("%s (%.1f / %.1f)" % [lv["objective_text"], arena.level_progress, float(lv["target"])])
				level_lbl.text = "%s  |  %s  |  UNLOCKS: %d/3" % [lv["title"], status, unlocked_n]
			else:
				var rule := "2P: EQUAL" if arena.prog.competitive_equal_access else "2P: EARNED"
				level_lbl.text = "F3: STORY  |  FREE FIGHT  |  UNLOCKS: %d/3 [O]  |  F5-F7: LEVELS  |  %s (F4)  |  F9: ONLINE  |  F10: FIGHTERS" % [unlocked_n, rule]

	var prompts: PackedStringArray = []
	if p1.in_branch_window():
		prompts.append(_branch_hint_for(p1, true))
	if p2.is_player and p2.in_branch_window():
		prompts.append(_branch_hint_for(p2, false))
	branch_prompt_lbl.visible = not prompts.is_empty()
	if branch_prompt_lbl.visible:
		branch_prompt_lbl.text = "   ||   ".join(prompts)

	if _callout_timer > 0.0:
		_callout_timer -= dt
		if _callout_timer <= 0.0:
			move_callout_lbl.text = ""

func _branch_hint_for(f: Fighter, is_p1: bool) -> String:
	var k_l := "J" if is_p1 else ",/Num1"
	var k_h := "K" if is_p1 else "./Num2"
	var k_k := "U" if is_p1 else "//Num3"
	var nm := f.fighter_name.to_upper()
	match f.specialty:
		StanceData.Stance.KARATE:
			return "%s BRANCH! [%s] Ashi-Barai | [%s] Axe Kick | [%s] Side Kick" % [nm, k_l, k_h, k_k]
		StanceData.Stance.MMA:
			return "%s BRANCH! [%s] Body Rip | [%s] Overhand | [%s] Switch Knee" % [nm, k_l, k_h, k_k]
		_:
			return "%s BRANCH! [%s] Low Sweep | [%s] Crane Snap | [%s] Lotus Snap" % [nm, k_l, k_h, k_k]
