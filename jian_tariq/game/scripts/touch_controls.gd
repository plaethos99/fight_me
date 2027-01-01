extends CanvasLayer
# Phone and tablet controls. Every on-screen button presses the same key the keyboard player uses, so the
# fight, the story and online play need no changes. Only active on a phone, or on a PC started with --touch.

const MOVE_KEYS := [KEY_A, KEY_D, KEY_W, KEY_S]
const STICK_R := 92.0
const ACCENT := Color(1.0, 0.80, 0.36)
# label, key, x and y from the bottom right corner, radius, colour
const PADS := [
	["PUNCH", KEY_J, -250, -92, 56, Color(1.0, 0.78, 0.30)],
	["KICK", KEY_U, -118, -116, 62, Color(1.0, 0.50, 0.26)],
	["HEAVY", KEY_K, -212, -214, 52, Color(0.96, 0.34, 0.28)],
	["GUARD", KEY_SHIFT, -372, -76, 48, Color(0.46, 0.72, 1.0)],
	["DODGE", KEY_E, -340, -184, 42, Color(0.50, 0.90, 0.86)],
	["SKILL", KEY_I, -84, -244, 46, Color(0.44, 0.90, 1.0)],
	["COMBO", KEY_L, -288, -286, 38, Color(0.86, 0.66, 1.0)],
	["BONUS", KEY_O, -176, -312, 38, Color(0.66, 1.0, 0.62)],
]
const STANCES := [["KUNG FU", KEY_1], ["KARATE", KEY_2], ["MMA", KEY_3]]
const STANCE_SIZE := Vector2(104, 42)

static var wanted := false      # the test asks for the buttons on a PC

var arena: Node
var pad: Control
var menu: Control
var menu_btn: Button
var skip_btn: Button
var end_row: HBoxContainer
var loading: Label
var address_lbl: Label
var resume_btn: Button
var touches := {}              # finger -> what it holds: {"key": ..} or {"stick": true}
var down := {}                 # keys held down right now
var stick_home := Vector2.ZERO
var stick_at := Vector2.ZERO
var stick_thumb := Vector2.ZERO
var safe := Vector4.ZERO       # left, top, right, bottom: room for the camera hole and rounded corners
var started := false
var _slow_t := 0.0
var _level := 0
var _busy := false
var _shown := ""
var _shown_n := 0
const QUALITY := [[1.0, Viewport.MSAA_2X], [0.80, Viewport.MSAA_2X], [0.66, Viewport.MSAA_DISABLED], [0.5, Viewport.MSAA_DISABLED]]

func _ready() -> void:
	if not (wanted or OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--touch")):
		queue_free()
		return
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000           # after the game has written its keyboard hints for this frame
	await get_tree().process_frame
	arena = get_tree().current_scene
	_build()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_strip_keys(arena.hud)
	_open_menu()
	print("touch: ready, version %s" % NetSim.build_id())

# --- building ---------------------------------------------------------------

func _build() -> void:
	pad = Control.new()
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.draw.connect(_draw_pad)
	add_child(pad)
	menu_btn = _button("MENU", _open_menu, Vector2(104, 44), 17)
	add_child(menu_btn)
	skip_btn = _button("SKIP SCENE", func(): arena.story.handle_scene_input(_key_event(KEY_ESCAPE, true)), Vector2(150, 44), 17)
	add_child(skip_btn)
	end_row = HBoxContainer.new()
	end_row.add_theme_constant_override("separation", 20)
	add_child(end_row)
	for d in [["FIGHT AGAIN", func(): arena.story.start_fight()], ["REPLAY CHAPTER", _start_story], ["FREE FIGHT", _start_free]]:
		end_row.add_child(_button(d[0], d[1], Vector2(200, 56), 19))

	menu = ColorRect.new()
	menu.color = Color(0.02, 0.025, 0.04, 0.86)
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.add_child(mid)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	mid.add_child(v)
	v.add_child(_text("THE BROKEN FORM", 46, ACCENT))
	v.add_child(_text("Jian vs Tariq", 20, Color(0.75, 0.82, 0.92)))
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	resume_btn = _button("RESUME", _close_menu, Vector2(270, 66), 21)
	for b in [
		_button("STORY: CHAPTER 1", _start_story, Vector2(270, 66), 21),
		_button("FREE FIGHT", _start_free, Vector2(270, 66), 21),
		_button("CHOOSE FIGHTERS", _choose_fighters, Vector2(270, 66), 21),
		_button("LEVEL 1", _start_level.bind(1), Vector2(270, 66), 21),
		_button("LEVEL 2", _start_level.bind(2), Vector2(270, 66), 21),
		_button("LEVEL 3", _start_level.bind(3), Vector2(270, 66), 21),
		_button("ONLINE", _online, Vector2(270, 66), 21),
		_button("RESTART FIGHT", _restart, Vector2(270, 66), 21),
		resume_btn,
	]:
		g.add_child(b)
	address_lbl = _text("", 15, Color(0.66, 0.74, 0.84))
	v.add_child(address_lbl)
	v.add_child(_text("Motion capture: Open Motion Project, ACCAD / The Ohio State University, CC BY 3.0 (changed)", 13, Color(0.55, 0.60, 0.68)))
	loading = _text("LOADING...", 34, ACCENT)
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading.visible = false
	add_child(loading)

func _text(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func _button(t: String, what: Callable, size: Vector2, font: int) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = size
	b.size = size
	b.focus_mode = Control.FOCUS_NONE      # or a fight key could press it
	b.add_theme_font_size_override("font_size", font)
	for s in [["normal", 0.72], ["hover", 0.72], ["pressed", 1.0], ["disabled", 0.3]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.09, 0.11, 0.16, s[1]) if s[0] != "pressed" else Color(0.50, 0.38, 0.12, 0.95)
		sb.border_color = Color(ACCENT, 0.55)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		b.add_theme_stylebox_override(s[0], sb)
	b.pressed.connect(what)
	return b

func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	safe = Vector4.ZERO
	if OS.has_feature("mobile"):
		var win := Vector2(DisplayServer.window_get_size())
		var area := DisplayServer.get_display_safe_area()
		if win.x > 0.0 and area.size.x > 0:
			var k := view / win
			safe = Vector4(maxf(0, area.position.x) * k.x, 0, maxf(0, win.x - area.end.x) * k.x, 0)
	stick_home = Vector2(safe.x + 168, view.y - 158)
	stick_at = stick_home
	menu_btn.position = Vector2(view.x - safe.z - 140, 92)
	skip_btn.position = Vector2(view.x - safe.z - 186, 24)
	end_row.position = Vector2(view.x * 0.5 - 320, view.y - 150)
	pad.queue_redraw()

# --- menu -------------------------------------------------------------------

func _open_menu() -> void:
	_let_go()
	resume_btn.disabled = not started
	var mine: PackedStringArray = []
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			mine.append(a)
	address_lbl.text = ("For online play, this phone's address is " + ", ".join(mine)) if not mine.is_empty() else ""
	menu.visible = true
	get_tree().paused = not arena.net_active      # an online match cannot wait

func _close_menu() -> void:
	started = true
	menu.visible = false
	get_tree().paused = false

# Loading takes a moment on a phone, so say so before starting
func _run(what: Callable, files: PackedStringArray = []) -> void:
	if _busy:
		return
	_busy = true
	menu.visible = false
	loading.visible = true
	var held: Array[Resource] = []             # kept until the scene itself uses them
	for f in files:
		ResourceLoader.load_threaded_request(f)
	for i in files.size():
		while ResourceLoader.load_threaded_get_status(files[i]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			loading.text = "LOADING...  %d%%" % (100 * i / files.size())
			await get_tree().process_frame
		held.append(ResourceLoader.load_threaded_get(files[i]))
	loading.text = "LOADING..."
	for i in 3:
		await get_tree().process_frame
	arena.hud.close_panels()
	what.call()
	loading.visible = false
	_busy = false
	_slow_t = -6.0                 # the first seconds after loading say nothing about the speed of the phone
	_close_menu()

func _start_story() -> void:
	_run(func():
		arena.start_story()
		print("touch: story"), _story_files())

# Everything big in chapter 1, read in the background so the phone never seems to hang
func _story_files() -> PackedStringArray:
	var out: PackedStringArray = ["res://models/nadia.glb", "res://models/bintang.glb"]
	for dir in ["res://assets/dockyard/", "res://assets/dockyard/tex/", "res://assets/crowd/"]:
		for f in ResourceLoader.list_directory(dir):
			if f.get_extension() in ["glb", "jpg", "png", "hdr", "wav"]:
				out.append(dir + f)
	return out

func _leave() -> void:
	arena.stop_online()
	arena.stop_story()

func _start_free() -> void:
	_run(func():
		_leave()
		arena.start_level(0)
		arena._reset_round()
		print("touch: free fight"))

func _start_level(n: int) -> void:
	_run(func():
		_leave()
		arena.start_level(n))

func _choose_fighters() -> void:
	_run(func():
		if arena.story != null:
			arena.stop_story()
		if not arena.net_active:
			arena.start_level(0)
		arena.hud.toggle_roster(arena))

func _online() -> void:
	_run(func():
		if arena.story != null:
			arena.stop_story()
		arena.hud.toggle_lobby(arena))

func _restart() -> void:
	_run(func():
		if arena.story != null:
			arena.story.start_fight()
		elif arena.net_active and arena.net_sim != null:
			arena.net_sim.request_rematch()
		else:
			arena._reset_round())

func _notification(what: int) -> void:
	if arena == null:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if menu.visible and started:
			_close_menu()
		elif not menu.visible and not _busy:
			_open_menu()
	elif what == NOTIFICATION_APPLICATION_PAUSED and not menu.visible and not _busy:
		_open_menu()

# --- touch ------------------------------------------------------------------

func _fighting() -> bool:
	return arena != null and not menu.visible and not _busy and not arena.hud.is_lobby_open() and not arena.hud.is_roster_open() and (arena.story == null or not arena.story.is_scene())

func _input(event: InputEvent) -> void:
	if arena == null or not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return
	if event is InputEventScreenTouch:
		_lift(event.index)
		if event.pressed and _fighting():
			_press(event.index, event.position)
	elif touches.has(event.index) and touches[event.index].has("stick"):
		_steer(event.position)
	pad.queue_redraw()

func _pad_at(i: int) -> Vector2:
	var view := get_viewport().get_visible_rect().size
	return Vector2(view.x - safe.z + PADS[i][2], view.y + PADS[i][3])

func _stance_rect(i: int) -> Rect2:
	var view := get_viewport().get_visible_rect().size
	return Rect2(Vector2(view.x * 0.5 - 220 + i * 112, view.y - 52), STANCE_SIZE)

func _press(finger: int, at: Vector2) -> void:
	var best := -1
	var near := 1.0
	for i in PADS.size():
		var d: float = at.distance_to(_pad_at(i)) / (float(PADS[i][4]) + 12.0)      # a little forgiving round the edge
		if d < near:
			near = d
			best = i
	if best >= 0:
		touches[finger] = {"key": PADS[best][1]}
		_send(PADS[best][1], true)
		return
	for i in 3:
		if _stance_rect(i).grow(6).has_point(at):
			touches[finger] = {"key": STANCES[i][1]}
			_send(STANCES[i][1], true)
			return
	var view := get_viewport().get_visible_rect().size
	if at.x < view.x * 0.42 and at.y > view.y * 0.30 and not touches.values().any(func(t): return t.has("stick")):
		touches[finger] = {"stick": true}
		stick_at = at                          # the stick comes to the thumb
		_steer(at)

func _steer(at: Vector2) -> void:
	var v := at - stick_at
	if v.length() > STICK_R:                   # and follows it when it slides too far
		stick_at = at - v.normalized() * STICK_R
		v = at - stick_at
	stick_thumb = at
	var on := [false, false, false, false]
	if v.length() > STICK_R * 0.28:
		var d := v.normalized()
		on = [d.x < -0.38, d.x > 0.38, d.y < -0.38, d.y > 0.38]
	for i in 4:
		_send(MOVE_KEYS[i], on[i])

func _lift(finger: int) -> void:
	if not touches.has(finger):
		return
	var t: Dictionary = touches[finger]
	touches.erase(finger)
	if t.has("stick"):
		stick_at = stick_home
		for k in MOVE_KEYS:
			_send(k, false)
	elif not touches.values().any(func(o): return o.get("key") == t["key"]):
		_send(t["key"], false)

func _let_go() -> void:
	touches.clear()
	stick_at = stick_home
	for k in down.keys():
		_send(k, false)
	pad.queue_redraw()

func _key_event(key: int, pressed: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = key as Key
	e.physical_keycode = key as Key
	e.pressed = pressed
	return e

func _send(key: int, pressed: bool) -> void:
	if down.has(key) == pressed:
		return
	if pressed:
		down[key] = true
	else:
		down.erase(key)
	Input.parse_input_event(_key_event(key, pressed))

# --- every frame ------------------------------------------------------------

func _process(dt: float) -> void:
	if arena == null:
		return
	var fight := _fighting()
	if not fight and not touches.is_empty():
		_let_go()
	if pad.visible != fight:
		pad.visible = fight
	var scene: bool = arena.story != null and arena.story.is_scene() and not menu.visible and not _busy
	var ending: bool = scene and arena.story.phase == StoryChapter.Phase.END
	skip_btn.visible = scene and not ending
	end_row.visible = ending
	menu_btn.visible = not menu.visible and not _busy and not scene
	if fight:
		pad.queue_redraw()
	_rewrite_hints()
	_keep_pace(dt)
	# The phone test waits for these lines before it taps
	var now := "menu" if menu.visible else ("loading" if _busy else ("scene" if scene else "fight"))
	_shown_n = _shown_n + 1 if now == _shown else 0
	_shown = now
	if _shown_n == 4:
		print("touch: showing %s, %d frames a second" % [now, Engine.get_frames_per_second()])

func _draw_pad() -> void:
	var font := ThemeDB.fallback_font
	var thumb := stick_at
	for t in touches.values():
		if t.has("stick"):
			thumb = stick_thumb
	pad.draw_circle(stick_at, STICK_R, Color(0.05, 0.07, 0.10, 0.34))
	pad.draw_arc(stick_at, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.38), 2.5, true)
	pad.draw_circle(thumb, 38, Color(1, 1, 1, 0.34))
	for i in PADS.size():
		var p: Array = PADS[i]
		var at := _pad_at(i)
		var r := float(p[4])
		var col: Color = p[5]
		var held: bool = down.has(p[1])
		var ready: bool = p[1] != KEY_I or _me().skill_meter >= 50.0
		var see := 1.0 if ready else 0.45
		pad.draw_circle(at, r, Color(col, 0.62) if held else Color(0.05, 0.07, 0.10, 0.46 * see + 0.1))
		pad.draw_arc(at, r, 0, TAU, 40, Color(col, (1.0 if held else 0.8) * see), 3.0, true)
		_word(font, p[0], at, 15 if r < 44 else 18, Color(1, 1, 1, 0.95 * see))
	for i in 3:
		var box := _stance_rect(i)
		var mine: bool = _me().stance == i
		pad.draw_rect(box, Color(0.50, 0.38, 0.12, 0.75) if mine else Color(0.05, 0.07, 0.10, 0.50))
		pad.draw_rect(box, Color(ACCENT, 0.9 if mine else 0.35), false, 2.0)
		_word(font, STANCES[i][0], box.get_center(), 16, Color(1, 1, 1, 0.95))

func _word(font: Font, t: String, at: Vector2, size: int, col: Color) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	pad.draw_string_outline(font, at + Vector2(-w.x * 0.5, size * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, col.a * 0.7))
	pad.draw_string(font, at + Vector2(-w.x * 0.5, size * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _me() -> Fighter:
	return arena.p2 if arena.net_active and arena.net_sim != null and arena.net_sim.local_slot == 1 else arena.p1

# --- keyboard hints become button names --------------------------------------

func _tidy(t: String) -> String:
	for p in [["[J]", "[PUNCH]"], ["[K]", "[HEAVY]"], ["[U]", "[KICK]"], ["[O]", "[BONUS]"], ["[I: SKILL READY]", "[SKILL READY]"], [" (T)", ""], ["   |   T TO CHANGE", ""]]:
		t = t.replace(p[0], p[1])
	return t

func _rewrite_hints() -> void:
	var hud = arena.hud
	hud.controls_lbl.visible = false
	var keep: PackedStringArray = []
	for part in hud.level_lbl.text.split("  |  "):
		if not (part.begins_with("F") and part.substr(1, 1).is_valid_int()) and not part.begins_with("R: ") and not part.begins_with("Q/") and not part.contains("(F4)"):
			keep.append(part)
	_set_text(hud.level_lbl, _tidy("  |  ".join(keep)))
	for l in [hud.p1_stance_lbl, hud.p2_mode_lbl, hud.branch_prompt_lbl, hud.move_callout_lbl]:
		_set_text(l, _tidy(l.text))
	if arena.story != null:
		var s = arena.story
		if s._hint_lbl.text != "":
			_set_text(s._hint_lbl, "TAP  next")
		if s._card_note.text != "":
			_set_text(s._card_note, " ")

func _set_text(l: Label, t: String) -> void:
	if l.text != t:
		l.text = t

func _strip_keys(n: Node) -> void:
	if n is Button or n is Label:
		for k in [" (F9)", " (F10)"]:
			n.text = n.text.replace(k, "")
	if n is Button:
		n.custom_minimum_size.y = maxf(n.custom_minimum_size.y, 52)
		n.focus_mode = Control.FOCUS_NONE
	for c in n.get_children():
		_strip_keys(c)

# --- a slower phone gets a slightly softer picture, never a slower fight --------

func _keep_pace(dt: float) -> void:
	if menu.visible or _busy or _level >= QUALITY.size() - 1:
		return
	if _slow_t < 0.0 or Engine.get_frames_per_second() < 50:
		_slow_t += dt
	else:
		_slow_t = maxf(0.0, _slow_t - dt * 0.5)
	if _slow_t > 2.5:
		_slow_t = -2.0
		_level += 1
		get_viewport().scaling_3d_scale = QUALITY[_level][0]
		get_viewport().msaa_3d = QUALITY[_level][1]
		print("touch: picture level %d" % _level)
