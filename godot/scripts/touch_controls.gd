extends CanvasLayer
## Multi-touch on-screen controls for mobile (Android / iOS).
## Provides a left virtual analog joystick for 3D movement, right-side fighting action
## buttons (PUNCH, HEAVY, KICK, GRAB, TECH, BLOCK, SPECIAL), and a top PAUSE button.

var game
var enabled := false
var pad: Control
var font: SystemFont
var font_small: SystemFont

var joy_vec := Vector2.ZERO      # x: right (+1), y: up (+1)
var block_held := false

var _joy_touch_id := -1
var _joy_center := Vector2.ZERO
var _joy_knob := Vector2.ZERO
var _joy_radius := 86.0

# Button definitions rebuilt on viewport resize:
# {id, label, sub, center, radius, color, hold, pressed_ids, special}
var _buttons: Array = []
var _pause_rect := Rect2()
var _resign_rect := Rect2()
var _pause_touch_id := -1
var _resign_touch_id := -1
var _last_size := Vector2.ZERO
var _last_vs_cpu := true
var _special_ready := false
var _pulse_t := 0.0

func _init(g) -> void:
	game = g
	layer = 8

func _ready() -> void:
	enabled = (
		OS.has_feature("mobile")
		or OS.get_name() in ["Android", "iOS"]
		or DisplayServer.is_touchscreen_available()
		or game.args.has("touch-ui")
	)
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI Black", "Arial Black", "Roboto", "Helvetica Neue"])
	font.font_weight = 900
	font_small = SystemFont.new()
	font_small.font_names = PackedStringArray(["Segoe UI", "Arial", "Roboto", "Helvetica Neue"])
	font_small.font_weight = 700

	pad = _TouchPadView.new(self)
	pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pad)
	visible = false

func is_active() -> bool:
	return enabled and game.mode == "fight" and not game.paused

func clear_state() -> void:
	_joy_touch_id = -1
	joy_vec = Vector2.ZERO
	block_held = false
	_pause_touch_id = -1
	_resign_touch_id = -1
	for b in _buttons:
		b.pressed_ids.clear()
	_joy_knob = _joy_center
	if pad:
		pad.queue_redraw()

func _process(delta: float) -> void:
	var want_vis := is_active()
	if visible != want_vis:
		visible = want_vis
		if not want_vis:
			clear_state()
	if not visible:
		return

	var sz := get_viewport().get_visible_rect().size
	if (sz != _last_size or game.vs_cpu != _last_vs_cpu) and sz.x > 0 and sz.y > 0:
		_layout(sz)

	var ready_now := false
	if game.f.size() > 0 and game.f[0] != null:
		ready_now = game.f[0].meter >= 100.0
	if ready_now != _special_ready or ready_now:
		_special_ready = ready_now
		_pulse_t += delta
		pad.queue_redraw()

func _layout(sz: Vector2) -> void:
	_last_size = sz
	_last_vs_cpu = game.vs_cpu
	var s := clampf(sz.y / 900.0, 0.55, 1.35)
	var margin_x := maxf(48.0 * s, sz.x * 0.045)
	var margin_b := maxf(42.0 * s, sz.y * 0.055)

	# Left virtual joystick
	_joy_radius = 96.0 * s
	_joy_center = Vector2(margin_x + _joy_radius + 26.0 * s, sz.y - margin_b - _joy_radius - 18.0 * s)
	if _joy_touch_id == -1:
		_joy_knob = _joy_center

	# Right action cluster (ergonomic fighting layout)
	# Bottom row: BLOCK (inner-low), PUNCH (center-low), KICK (outer-low)
	# Middle row: GRAB (inner-mid), HEAVY (outer-mid)
	# Upper row:  SPECIAL (inner-high, glows when ready), TECH (outer-high)
	var r_main := 52.0 * s
	var r_sub := 44.0 * s
	var rx := sz.x - margin_x - r_main - 10.0 * s
	var by := sz.y - margin_b - r_main - 12.0 * s
	var dx := 124.0 * s
	var dy := 116.0 * s

	_buttons = [
		{
			"id": "kick",
			"label": "KICK",
			"center": Vector2(rx, by),
			"radius": r_main,
			"color": Color(1.0, 0.42, 0.14),
			"hold": false,
			"special": false,
			"pressed_ids": {},
		},
		{
			"id": "light",
			"label": "PUNCH",
			"center": Vector2(rx - dx, by + 10.0 * s),
			"radius": r_main,
			"color": Color(1.0, 0.76, 0.18),
			"hold": false,
			"special": false,
			"pressed_ids": {},
		},
		{
			"id": "block",
			"label": "BLOCK",
			"center": Vector2(rx - dx * 2.02, by + 18.0 * s),
			"radius": r_sub,
			"color": Color(0.28, 0.68, 1.0),
			"hold": true,
			"special": false,
			"pressed_ids": {},
		},
		{
			"id": "heavy",
			"label": "HEAVY",
			"center": Vector2(rx - dx * 0.28, by - dy),
			"radius": r_main,
			"color": Color(0.95, 0.22, 0.26),
			"hold": false,
			"special": false,
			"pressed_ids": {},
		},
		{
			"id": "grab",
			"label": "GRAB",
			"center": Vector2(rx - dx * 1.32, by - dy + 8.0 * s),
			"radius": r_sub,
			"color": Color(0.76, 0.34, 0.96),
			"hold": false,
			"special": false,
			"pressed_ids": {},
		},
		{
			"id": "tech",
			"label": "TECH",
			"center": Vector2(rx - dx * 0.55, by - dy * 1.98),
			"radius": r_sub,
			"color": Color(0.18, 0.86, 0.78),
			"hold": false,
			"special": false,
			"pressed_ids": {},
		},
		{
			"id": "special",
			"label": "SPECIAL",
			"center": Vector2(rx - dx * 1.62, by - dy * 1.88),
			"radius": r_sub * 1.06,
			"color": Color(1.0, 0.86, 0.22),
			"hold": false,
			"special": true,
			"pressed_ids": {},
		},
	]

	# Top-center match control buttons (below round pips):
	# VS CPU: PAUSE + RESIGN; Multiplayer: RESIGN only
	var bw := 126.0 * s
	var bh := 48.0 * s
	var top_y := 120.0 * s
	if game.vs_cpu:
		var gap := 14.0 * s
		_pause_rect = Rect2(sz.x * 0.5 - bw - gap * 0.5, top_y, bw, bh)
		_resign_rect = Rect2(sz.x * 0.5 + gap * 0.5, top_y, bw, bh)
	else:
		_pause_rect = Rect2()
		_resign_rect = Rect2(sz.x * 0.5 - bw * 0.5, top_y, bw, bh)
	pad.queue_redraw()

func _input(e: InputEvent) -> void:
	if not is_active():
		return
	if e is InputEventScreenTouch:
		_handle_touch(e.index, e.position, e.pressed)
	elif e is InputEventScreenDrag:
		_handle_drag(e.index, e.position)

func _handle_touch(idx: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		# Check pause button (VS CPU only)
		if game.vs_cpu and _pause_rect.size.x > 0 and _pause_rect.grow(10.0).has_point(pos):
			_pause_touch_id = idx
			game.toggle_pause()
			get_viewport().set_input_as_handled()
			return

		# Check resign button (both VS CPU and Multiplayer)
		if _resign_rect.size.x > 0 and _resign_rect.grow(10.0).has_point(pos):
			_resign_touch_id = idx
			game.resign_match()
			get_viewport().set_input_as_handled()
			return

		# Check right-side action buttons
		for b in _buttons:
			if pos.distance_to(b.center) <= b.radius * 1.18:
				b.pressed_ids[idx] = true
				if b.hold:
					_sync_block()
				else:
					game.on_action(0, b.id)
				pad.queue_redraw()
				get_viewport().set_input_as_handled()
				return

		# Check left-side joystick area (bottom-left half of screen)
		var sz := _last_size
		if _joy_touch_id == -1 and pos.x < sz.x * 0.45 and pos.y > sz.y * 0.35:
			_joy_touch_id = idx
			_update_joy(pos)
			get_viewport().set_input_as_handled()
			return
	else:
		var handled := false
		if idx == _pause_touch_id:
			_pause_touch_id = -1
			handled = true
		if idx == _resign_touch_id:
			_resign_touch_id = -1
			handled = true
		if idx == _joy_touch_id:
			_joy_touch_id = -1
			joy_vec = Vector2.ZERO
			_joy_knob = _joy_center
			handled = true
		for b in _buttons:
			if b.pressed_ids.has(idx):
				b.pressed_ids.erase(idx)
				if b.hold:
					_sync_block()
				handled = true
		if handled:
			pad.queue_redraw()
			get_viewport().set_input_as_handled()

func _handle_drag(idx: int, pos: Vector2) -> void:
	if idx == _joy_touch_id:
		_update_joy(pos)
		get_viewport().set_input_as_handled()

func _update_joy(pos: Vector2) -> void:
	var delta := pos - _joy_center
	var dist := delta.length()
	var max_r := _joy_radius
	if dist > max_r:
		delta = delta / dist * max_r
		dist = max_r
	_joy_knob = _joy_center + delta
	var norm := delta / maxf(1.0, max_r)
	if norm.length() < 0.14:
		joy_vec = Vector2.ZERO
	else:
		# Screen Y is down; game Y (cam_fwd) is up
		joy_vec = Vector2(norm.x, -norm.y)
	pad.queue_redraw()

func _sync_block() -> void:
	block_held = false
	for b in _buttons:
		if b.id == "block" and not b.pressed_ids.is_empty():
			block_held = true
			break

class _TouchPadView extends Control:
	var owner_layer

	func _init(o) -> void:
		owner_layer = o

	func _draw() -> void:
		var o = owner_layer
		if o._last_size == Vector2.ZERO:
			return
		var s := clampf(o._last_size.y / 900.0, 0.55, 1.35)

		# --- Virtual Joystick ---
		var jc: Vector2 = o._joy_center
		var jr: float = o._joy_radius
		draw_circle(jc, jr, Color(0.05, 0.07, 0.12, 0.36))
		draw_arc(jc, jr, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0 * s, true)
		draw_arc(jc, jr * 0.5, 0.0, TAU, 36, Color(1, 1, 1, 0.14), 1.5 * s, true)

		# Subtle cardinal direction ticks
		for ang in [0.0, PI * 0.5, PI, PI * 1.5]:
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(jc + dir * (jr * 0.72), jc + dir * (jr * 0.9), Color(1, 1, 1, 0.32), 2.5 * s, true)

		# Joystick knob
		var knob_r := jr * 0.42
		var active_joy: bool = o._joy_touch_id != -1
		var knob_col := Color(1.0, 0.78, 0.25, 0.78) if active_joy else Color(1, 1, 1, 0.48)
		draw_circle(o._joy_knob, knob_r, knob_col)
		draw_arc(o._joy_knob, knob_r, 0.0, TAU, 32, Color(1, 1, 1, 0.85 if active_joy else 0.45), 2.5 * s, true)

		# --- Action Buttons ---
		for b in o._buttons:
			var c: Vector2 = b.center
			var r: float = b.radius
			var col: Color = b.color
			var is_down: bool = not b.pressed_ids.is_empty()
			var is_spec: bool = b.special
			var ready: bool = o._special_ready

			var alpha_bg := 0.72 if is_down else (0.42 if (not is_spec or ready) else 0.18)
			var alpha_ring := 0.95 if is_down else (0.85 if (not is_spec or ready) else 0.30)

			# Special ready pulse halo
			if is_spec and ready:
				var pulse := 0.5 + 0.5 * sin(o._pulse_t * 8.0)
				draw_arc(c, r + (4.0 + 5.0 * pulse) * s, 0.0, TAU, 40, Color(1.0, 0.9, 0.3, 0.35 + 0.45 * pulse), 4.0 * s, true)

			# Shadow
			draw_circle(c + Vector2(0, 3.0 * s), r, Color(0, 0, 0, 0.35))
			# Fill
			var fill := col.lightened(0.25) if is_down else col.darkened(0.38 if (not is_spec or ready) else 0.65)
			fill.a = alpha_bg
			draw_circle(c, r, fill)
			# Border
			var ring := Color.WHITE if is_down else col.lightened(0.2)
			ring.a = alpha_ring
			draw_arc(c, r, 0.0, TAU, 40, ring, (3.5 if is_down else 2.5) * s, true)

			# Label
			var fsize := int(round((16.0 if b.label.length() <= 5 else 13.0) * s))
			var txt: String = b.label
			var tsize: Vector2 = o.font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
			var tpos := Vector2(c.x - tsize.x * 0.5, c.y + tsize.y * 0.28)
			var tcol := Color(1, 1, 1, 0.96 if (not is_spec or ready) else 0.42)
			draw_string_outline(o.font, tpos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, int(maxf(2.0, 3.0 * s)), Color(0, 0, 0, 0.75))
			draw_string(o.font, tpos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, tcol)

		# --- Top Match Control Buttons (PAUSE + RESIGN in VS CPU, RESIGN only in Multiplayer) ---
		var top_fs := int(round(18.0 * s))
		if o.game.vs_cpu and o._pause_rect.size.x > 0:
			var pr: Rect2 = o._pause_rect
			var sb_p := StyleBoxFlat.new()
			sb_p.bg_color = Color(0.08, 0.1, 0.16, 0.72)
			sb_p.border_color = Color(1, 1, 1, 0.55)
			sb_p.set_border_width_all(2)
			sb_p.set_corner_radius_all(10)
			draw_style_box(sb_p, pr)
			var pt := "PAUSE"
			var pts: Vector2 = o.font.get_string_size(pt, HORIZONTAL_ALIGNMENT_CENTER, -1, top_fs)
			var ppos := Vector2(pr.position.x + (pr.size.x - pts.x) * 0.5, pr.position.y + (pr.size.y + pts.y * 0.55) * 0.5)
			draw_string_outline(o.font, ppos, pt, HORIZONTAL_ALIGNMENT_LEFT, -1, top_fs, int(maxf(2.0, 2.5 * s)), Color(0, 0, 0, 0.8))
			draw_string(o.font, ppos, pt, HORIZONTAL_ALIGNMENT_LEFT, -1, top_fs, Color(1, 1, 1, 0.95))

		if o._resign_rect.size.x > 0:
			var rr: Rect2 = o._resign_rect
			var sb_r := StyleBoxFlat.new()
			sb_r.bg_color = Color(0.55, 0.1, 0.1, 0.78)
			sb_r.border_color = Color(1, 0.45, 0.35, 0.85)
			sb_r.set_border_width_all(2)
			sb_r.set_corner_radius_all(10)
			draw_style_box(sb_r, rr)
			var rt := "RESIGN"
			var rts: Vector2 = o.font.get_string_size(rt, HORIZONTAL_ALIGNMENT_CENTER, -1, top_fs)
			var rpos := Vector2(rr.position.x + (rr.size.x - rts.x) * 0.5, rr.position.y + (rr.size.y + rts.y * 0.55) * 0.5)
			draw_string_outline(o.font, rpos, rt, HORIZONTAL_ALIGNMENT_LEFT, -1, top_fs, int(maxf(2.0, 2.5 * s)), Color(0, 0, 0, 0.8))
			draw_string(o.font, rpos, rt, HORIZONTAL_ALIGNMENT_LEFT, -1, top_fs, Color(1, 0.92, 0.88, 0.98))
