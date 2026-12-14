extends CanvasLayer
## Fight HUD (health, meter, names, timer, round pips, combo, announcements, special banner,
## screen flash) plus the title / pause / result menus. Built in code, styled after the web HUD.

var game
var font: SystemFont
var font_reg: SystemFont
var root: Control
var fight_ui: Control
var sides := []          # per player: {hp, trail, meter, mlabel, name, pips}
var timer_l: Label
var round_l: Label
var combo_l := []
var announce_l: Label
var banner: Control
var banner_txt: Label
var banner_sub: Label
var banner_strip: ColorRect
var flash_r: ColorRect
var help_l: Label
var menu: Control
var trail_w := [1.0, 1.0]

func _init(g) -> void:
	game = g
	layer = 5

func _ready() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI Black", "Arial Black", "Segoe UI"])
	font.font_italic = true
	font.font_weight = 900
	font_reg = SystemFont.new()
	font_reg.font_names = PackedStringArray(["Segoe UI", "Arial"])
	font_reg.font_weight = 600
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# vignette
	var vg := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(.5, .5)
	gt.fill_to = Vector2(1.05, 1.05)
	var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0))
	gr.set_color(1, Color(0, 0, 0, .65))
	gr.add_point(.55, Color(0, 0, 0, 0))
	gt.gradient = gr
	vg.texture = gt
	vg.stretch_mode = TextureRect.STRETCH_SCALE
	vg.set_anchors_preset(Control.PRESET_FULL_RECT)
	vg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vg)
	fight_ui = Control.new()
	fight_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	fight_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fight_ui)
	for i in 2:
		sides.append(_make_side(i))
	timer_l = _label("60", 58, Color.WHITE, fight_ui)
	_place(timer_l, .5, 0, .5, 0, -70, 22, 70, 90)
	timer_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_l.add_theme_color_override("font_outline_color", Color(1, .45, 0, .8))
	round_l = _label("ROUND 1", 14, Color(1, 1, 1, .8), fight_ui)
	_place(round_l, .5, 0, .5, 0, -70, 6, 70, 26)
	round_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 2:
		var c := _label("", 50, Color(1, .82, .25), root)
		if i == 0:
			_place(c, 0, 0, 0, 0, 30, 130, 430, 250)
		else:
			_place(c, 1, 0, 1, 0, -430, 130, -30, 250)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		c.add_theme_color_override("font_outline_color", Color(1, .43, 0))
		c.modulate.a = 0
		combo_l.append(c)
	help_l = _label("", 13, Color(1, 1, 1, .75), fight_ui, font_reg)
	_place(help_l, 0, 1, 1, 1, 20, -30, -20, -8)
	help_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# special banner
	banner = Control.new()
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0
	root.add_child(banner)
	banner_strip = ColorRect.new()
	banner_strip.anchor_left = 0; banner_strip.anchor_right = 1; banner_strip.anchor_top = .58; banner_strip.anchor_bottom = .58
	banner_strip.offset_top = 0; banner_strip.offset_bottom = 100
	banner_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(banner_strip)
	banner_txt = _label("", 58, Color.WHITE, banner)
	banner_txt.anchor_left = 0; banner_txt.anchor_right = 1; banner_txt.anchor_top = .58; banner_txt.anchor_bottom = .58
	banner_txt.offset_top = 14; banner_txt.offset_bottom = 96
	banner_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub = _label("", 14, Color.WHITE, banner)
	banner_sub.anchor_left = 0; banner_sub.anchor_right = 1; banner_sub.anchor_top = .58; banner_sub.anchor_bottom = .58
	banner_sub.offset_top = 4; banner_sub.offset_bottom = 22
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# announcement
	announce_l = _label("", 150, Color(1, .9, .55), root)
	announce_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	announce_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	announce_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	announce_l.add_theme_constant_override("outline_size", 28)
	announce_l.add_theme_color_override("font_outline_color", Color(.55, .12, 0))
	announce_l.modulate.a = 0
	flash_r = ColorRect.new()
	flash_r.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_r.color = Color(1, 1, 1, 0)
	root.add_child(flash_r)
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	fight_ui.visible = false

func _label(txt: String, size: int, col: Color, parent: Control, f: Font = null) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", f if f else font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, .85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _bar(parent: Control, rect: Rect2, bg: Color) -> ColorRect:
	var b := ColorRect.new()
	b.color = bg
	b.position = rect.position
	b.size = rect.size
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b

func _make_side(i: int) -> Dictionary:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if i == 0:
		box.anchor_left = 0; box.anchor_right = .5
		box.offset_left = 26; box.offset_right = -70
	else:
		box.anchor_left = .5; box.anchor_right = 1
		box.offset_left = 70; box.offset_right = -26
	box.offset_top = 14; box.offset_bottom = 120
	fight_ui.add_child(box)
	var name_l := _label("", 22, Color.WHITE, box)
	_place(name_l, 0, 0, 1, 0, 0, 0, 0, 30)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var frame := Panel.new()
	frame.anchor_right = 1
	frame.offset_top = 36; frame.offset_bottom = 64
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(.09, .035, .035)
	sb.border_color = Color(1, 1, 1, .3)
	sb.set_border_width_all(2)
	sb.skew = Vector2(-.35 if i == 0 else .35, 0)
	sb.shadow_color = Color(0, 0, 0, .6)
	sb.shadow_size = 12
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.clip_contents = true
	box.add_child(frame)
	var trail := _bar(frame, Rect2(0, 0, 0, 0), Color(1, .18, .18))
	var hp := _bar(frame, Rect2(0, 0, 0, 0), Color(1, .75, .15))
	var mframe := Panel.new()
	mframe.anchor_right = .66 if i == 0 else 1.0
	mframe.anchor_left = 0.0 if i == 0 else .34
	mframe.offset_top = 70; mframe.offset_bottom = 80
	var sb2 := sb.duplicate()
	sb2.bg_color = Color(.03, .07, .17)
	sb2.shadow_size = 0
	sb2.set_border_width_all(1)
	mframe.add_theme_stylebox_override("panel", sb2)
	mframe.clip_contents = true
	mframe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(mframe)
	var meter := _bar(mframe, Rect2(0, 0, 0, 0), Color(.25, .6, 1))
	var ml := _label("SPECIAL READY", 12, Color(1, .82, .25), box)
	_place(ml, 0, 0, 1, 0, 0, 82, 0, 100)
	ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	ml.visible = false
	var pips := []
	for r in 2:
		var p := Panel.new()
		var ps := StyleBoxFlat.new()
		ps.set_corner_radius_all(8)
		ps.set_border_width_all(2)
		ps.border_color = Color(1, 1, 1, .6)
		ps.bg_color = Color(0, 0, 0, .4)
		p.add_theme_stylebox_override("panel", ps)
		var px: float = (-48 + r * 20) if i == 0 else (14 + r * 20)
		_place(p, .5, 0, .5, 0, px, 96, px + 15, 111)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fight_ui.add_child(p)
		pips.append(ps)
	return {"box": box, "name": name_l, "frame": frame, "hp": hp, "trail": trail, "mframe": mframe, "meter": meter, "ml": ml, "pips": pips}

func setup_fight(f: Array, vs_cpu: bool) -> void:
	fight_ui.visible = true
	for i in 2:
		var s: Dictionary = sides[i]
		var who := "CPU" if f[i].is_cpu else "P%d" % (i + 1)
		var nm: String = f[i].S.fighter
		var st: String = f[i].S.name
		s.name.text = ("[%s]  %s   %s" % [who, nm, st]) if i == 0 else ("%s   %s  [%s]" % [st, nm, who])
		trail_w[i] = 1.0
	if game.touch_ui != null and game.touch_ui.enabled:
		help_l.visible = false
	else:
		help_l.visible = true
		if vs_cpu:
			help_l.text = "WASD move · F punch · G heavy · H kick | Y technique · R grab · T special · V/Space block · hold toward foe + G/H = alt move · Esc pause"
		else:
			help_l.text = "P1: WASD · F G H R T | Y technique · V block        P2: Arrows · J K L U I | P technique · O block        Esc pause"

func hide_fight() -> void:
	fight_ui.visible = false

func update_hud(dt: float, f: Array, timer: float, rnd: int, wins: Array) -> void:
	if not fight_ui.visible or f.is_empty() or f[0] == null:
		return
	for i in 2:
		var s: Dictionary = sides[i]
		var pct: float = clampf(f[i].hp / f[i].max_hp, 0, 1)
		var w: float = s.frame.size.x
		var h: float = s.frame.size.y
		trail_w[i] = maxf(pct, trail_w[i] - dt * .5) if trail_w[i] > pct else pct
		_fill(s.hp, pct, w, h, i)
		_fill(s.trail, trail_w[i], w, h, i)
		s.hp.color = Color(1, .24, .24) if pct < .25 else Color(1, .78, .2)
		if pct < .25:
			s.hp.color = s.hp.color.lightened(.25 * (sin(Time.get_ticks_msec() / 60.0) * .5 + .5))
		var m: float = clampf(f[i].meter / 100.0, 0, 1)
		_fill(s.meter, m, s.mframe.size.x, s.mframe.size.y, i)
		s.meter.color = Color(1, .85, .3).lerp(Color.WHITE, sin(Time.get_ticks_msec() / 80.0) * .5 + .5) if m >= 1 else Color(.25, .6, 1)
		s.ml.visible = m >= 1
		s.ml.modulate.a = .55 + .45 * sin(Time.get_ticks_msec() / 90.0)
		for r in 2:
			(s.pips[r] as StyleBoxFlat).bg_color = Color(1, .82, .25) if wins[i] > r else Color(0, 0, 0, .4)
	timer_l.text = str(ceili(timer))
	round_l.text = "ROUND %d" % rnd

func _fill(bar: ColorRect, pct: float, w: float, h: float, side: int) -> void:
	bar.size = Vector2(w * pct + 12, h)
	bar.position = Vector2(-6 if side == 0 else w - w * pct - 6, 0)

# ---------------------------------------------------------------- effects
func announce(txt: String, cls := "", dur := 1.1) -> void:
	announce_l.text = txt
	var big := 150 if cls == "" or cls == "ko" else 96
	announce_l.add_theme_font_size_override("font_size", big)
	announce_l.add_theme_color_override("font_color", Color(1, .35, .3) if cls == "ko" else Color(1, .9, .55))
	announce_l.pivot_offset = announce_l.size / 2
	var tw := create_tween()
	announce_l.modulate.a = 0
	announce_l.scale = Vector2(3, 3)
	announce_l.rotation = -.1
	tw.set_parallel(true)
	tw.tween_property(announce_l, "modulate:a", 1.0, .25)
	tw.tween_property(announce_l, "scale", Vector2.ONE, .55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(announce_l, "rotation", 0.0, .55)
	tw.chain().tween_interval(dur - .55)
	tw.chain().set_parallel(true)
	tw.tween_property(announce_l, "modulate:a", 0.0, .35)
	tw.tween_property(announce_l, "scale", Vector2(.6, .6), .35)

func combo_show(slot: int, n: int) -> void:
	var c: Label = combo_l[slot]
	var sub := "BRUTAL!" if n >= 6 else ("GREAT COMBO" if n >= 4 else "COMBO")
	c.text = "%d HITS\n%s" % [n, sub]
	c.pivot_offset = Vector2(0 if slot == 0 else c.size.x, 30)
	var tw := create_tween()
	c.modulate.a = 1
	c.scale = Vector2(1.6, 1.6)
	tw.tween_property(c, "scale", Vector2.ONE, .25).set_ease(Tween.EASE_OUT)
	tw.tween_interval(.85)
	tw.tween_property(c, "modulate:a", 0.0, .3)

func special_banner(title: String, sub: String, col: Color) -> void:
	banner_txt.text = title
	banner_sub.text = sub
	banner_strip.color = Color(col.r, col.g, col.b, .8)
	banner.position.x = -root.size.x * .6
	banner.modulate.a = 0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(banner, "modulate:a", 1.0, .18)
	tw.tween_property(banner, "position:x", 0.0, .18)
	tw.chain().tween_property(banner, "position:x", root.size.x * .03, 1.0)
	tw.chain().set_parallel(true)
	tw.tween_property(banner, "modulate:a", 0.0, .3)
	tw.tween_property(banner, "position:x", root.size.x * .4, .3)

func screen_flash(col: Color, o := .6, ms := 180.0) -> void:
	flash_r.color = Color(col.r, col.g, col.b, o)
	create_tween().tween_property(flash_r, "color:a", 0.0, ms / 1000.0)

# ---------------------------------------------------------------- menus
func clear_menu() -> void:
	for c in menu.get_children():
		c.queue_free()

func _button(txt: String, cb: Callable, parent: Control) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 24)
	b.custom_minimum_size = Vector2(340, 54)
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0, 0, 0, .65)
	n.border_color = Color(1, 1, 1, .35)
	n.set_border_width_all(2)
	n.skew = Vector2(.25, 0)
	var h := n.duplicate()
	h.bg_color = Color(1, .35, .05)
	h.border_color = Color.WHITE
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", h)
	b.add_theme_stylebox_override("pressed", h)
	b.pressed.connect(_on_button.bind(cb))
	b.focus_entered.connect(func(): game.sfx.play("select"))
	parent.add_child(b)
	return b

func _column(parent: Control) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(cc)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	cc.add_child(v)
	return v

func _picker(parent: Control, label: String, items: Array, sel: int, cb: Callable) -> OptionButton:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(h)
	var l := _label(label, 18, Color(1, .82, .25), h)
	l.custom_minimum_size = Vector2(150, 0)
	var o := OptionButton.new()
	o.add_theme_font_override("font", font)
	o.add_theme_font_size_override("font_size", 20)
	o.custom_minimum_size = Vector2(300, 44)
	for it in items:
		o.add_item(it)
	o.select(sel)
	o.item_selected.connect(cb)
	h.add_child(o)
	return o

func show_title() -> void:
	clear_menu()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, .4)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(dim)
	var v := _column(menu)
	var logo := _label("FIGHT ME", 150, Color(1, .85, .3), v)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_constant_override("outline_size", 26)
	logo.add_theme_color_override("font_outline_color", Color(.5, .1, 0))
	var names := []
	for k in PL.SKEYS:
		names.append("%s  (%s)" % [PL.STYLES[k].name, PL.STYLES[k].fighter])
	var sub := _label("MMA · BOXING · WRESTLING · KUNG FU · JIU-JITSU · KALARIPAYATTU · MUAY THAI · KARATE · TAEKWONDO · CAPOEIRA", 14, Color.WHITE, v, font_reg)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 16)
	v.add_child(sp)
	_picker(v, "PLAYER 1", names, PL.SKEYS.find(game.picks[0]), _pick.bind(0))
	_picker(v, "OPPONENT", names, PL.SKEYS.find(game.picks[1]), _pick.bind(1))
	_picker(v, "CPU LEVEL", ["EASY", "NORMAL", "HARD"], game.lvl, _set_lvl)
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0, 10)
	v.add_child(sp2)
	var b1 := _button("VS CPU", _start.bind(true), v)
	_button("2 PLAYER VERSUS", _start.bind(false), v)
	_button("QUIT", func(): get_tree().quit(), v)
	var is_touch: bool = game.touch_ui != null and game.touch_ui.enabled
	var hint_txt := "Tap to pick fighters and start" if is_touch else "Arrow keys / gamepad to move between items · Enter to choose"
	var hint := _label(hint_txt, 13, Color(1, 1, 1, .7), v, font_reg)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b1.call_deferred("grab_focus")

func show_pause() -> void:
	clear_menu()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, .55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(dim)
	var v := _column(menu)
	var t := _label("PAUSED", 90, Color(1, .85, .3), v)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := _button("RESUME", func(): game.toggle_pause(), v)
	_button("RESTART MATCH", _restart, v)
	_button("MAIN MENU", _to_title, v)
	b.call_deferred("grab_focus")

func show_result(winner) -> void:
	clear_menu()
	hide_fight()
	var v := _column(menu)
	v.size_flags_vertical = Control.SIZE_SHRINK_END
	var who: String = "CPU" if winner.is_cpu else "PLAYER %d" % (winner.slot + 1)
	var t := _label("%s WINS" % who, 96, Color(1, .85, .3), v)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var n := _label("%s  ·  %s" % [winner.S.fighter, winner.S.name], 24, Color.WHITE, v, font_reg)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b := _button("REMATCH", _restart, v)
	_button("MAIN MENU", _to_title, v)
	b.call_deferred("grab_focus")

func _on_button(cb: Callable) -> void:
	game.sfx.play("confirm")
	cb.call()

func _pick(i: int, who: int) -> void:
	game.picks[who] = PL.SKEYS[i]

func _set_lvl(i: int) -> void:
	game.lvl = i

func _start(vs: bool) -> void:
	game.vs_cpu = vs
	game.start_match(game.picks[0], game.picks[1])

func _restart() -> void:
	game.paused = false
	game.start_match(game.f[0].key, game.f[1].key)

func _to_title() -> void:
	game.paused = false
	game.to_title()
func _place(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob