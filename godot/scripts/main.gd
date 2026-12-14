extends Node3D
## FIGHT ME game controller. Port of the web game's GAME, INPUT, CAMERA and hit-resolution code.
## Command-line test modes (after "--"):
##   --test-bones          check model bones against the game skeleton for every move, then quit
##   --shots <dir>         play a CPU-vs-CPU fight and save screenshots, then quit
##   --p1 <style> --p2 <style>   fighters for the shots run

const D := PI / 180.0
const R_OCT := 6.6
var MOVE_R := R_OCT * cos(PI / 8) - .65

var sfx
var fx
var hud
var touch_ui
var camera: Camera3D
var arena: Node3D
var fence := []          # {nodes, ang}
var audience := preload("res://scripts/audience.gd").new()

var mode := "title"
var f: Array = [null, null]
var cpu: Array = [null, null]
var vs_cpu := true
var lvl := 1
var rnd := 1
var wins := [0, 0]
var timer := 60.0
var phase := ""
var phase_t := 0.0
var hitstop := 0.0
var slow_t := 0.0
var slow_s := 1.0
var shake := 0.0
var now := 0.0
var picks := ["mma", "mma"]
var paused := false
var no_hits := false
var ko_lock := false
var ko_loser: Fighter
var ko_winner: Fighter
var cam_n := Vector3(0, 0, 1)
var cam_pos := Vector3(0, 2, 8)
var cam_look := Vector3(0, 1, 0)
var focus: Fighter = null
var focus_t := 0.0
var flags := {}
var hype := 0.0
var result_winner: Fighter = null
var cam_right := Vector3.RIGHT
var cam_fwd := Vector3.FORWARD
var pad_prev := [{}, {}]
var args := {}
var manual := false      # tests step the game themselves
var slow_debug := false  # F9 slow motion

const KB := [
	{"up": [KEY_W], "down": [KEY_S], "left": [KEY_A], "right": [KEY_D], "light": [KEY_F], "heavy": [KEY_G], "tech": [KEY_Y], "kick": [KEY_H], "grab": [KEY_R], "special": [KEY_T], "block": [KEY_V, KEY_SHIFT, KEY_SPACE]},
	{"up": [KEY_UP], "down": [KEY_DOWN], "left": [KEY_LEFT], "right": [KEY_RIGHT], "light": [KEY_J, KEY_KP_1], "heavy": [KEY_K, KEY_KP_2], "tech": [KEY_P, KEY_KP_6], "kick": [KEY_L, KEY_KP_3], "grab": [KEY_U, KEY_KP_4], "special": [KEY_I, KEY_KP_5], "block": [KEY_O, KEY_KP_0]},
]
const ACTS := ["light", "heavy", "kick", "grab", "special", "tech"]
const PADMAP := {JOY_BUTTON_RIGHT_STICK: "tech", JOY_BUTTON_X: "light", JOY_BUTTON_Y: "heavy", JOY_BUTTON_A: "kick", JOY_BUTTON_B: "grab", JOY_BUTTON_LEFT_SHOULDER: "special"}

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		if a[i].begins_with("--") and i + 1 < a.size() and not a[i + 1].begins_with("--"):
			args[a[i].substr(2)] = a[i + 1]
			i += 2
		elif a[i].begins_with("--"):
			args[a[i].substr(2)] = "1"
			i += 1
		else:
			i += 1
	sfx = preload("res://scripts/sfx.gd").new()
	add_child(sfx)
	build_world()
	fx = preload("res://scripts/fx.gd").new()
	add_child(fx)
	fx.camera = camera
	hud = preload("res://scripts/hud.gd").new(self)
	add_child(hud)
	touch_ui = preload("res://scripts/touch_controls.gd").new(self)
	add_child(touch_ui)
	if args.has("crowd-shots"):
		manual = true
		var folder := String(args["crowd-shots"])
		DirAccess.make_dir_recursive_absolute(folder)
		var count := 0
		for batch in audience.get_children():
			count += batch.multimesh.instance_count
		print("SPECTATORS ",count)
		camera.look_at_from_position(Vector3(2,1.5,-7.8),Vector3(2,1.27,-11),Vector3.UP)
		for shot in 4:
			for frame in 30:
				audience.advance(1.0/60,0.0 if shot==0 else 2.0)
			for frame in 4:
				await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(folder.path_join("crowd_%d.png" % shot))
		get_tree().quit()
		return
	if args.has("roster"):
		manual = true
		await get_tree().process_frame
		await roster_shots(args.roster)
		return
	if args.has("strike-test"):
		manual = true
		await get_tree().process_frame
		await strike_test()
		return
	if args.has("test-bones"):
		await get_tree().process_frame
		test_bones()
		return
	if args.has("shots"):
		run_shots()
		return
	if args.has("pose-shots"):
		await get_tree().process_frame
		pose_shots(args["pose-shots"])
		return
	if args.has("slide-test"):
		await get_tree().process_frame
		slide_test()
		return
	if args.has("hand-axes"):
		manual = true
		await get_tree().process_frame
		set_fighters(args.get("p1", "mma"), "mma")
		var fi: Fighter = f[0]
		var sk: Skeleton3D = fi.mdl.sk
		for n in ["le", "lhand", "re", "rhand"]:
			var bi: int = fi.mdl.bones[n]
			var rest := sk.get_bone_global_rest(bi)
			var child := "lhand" if n == "le" else ("rhand" if n == "re" else "")
			var dir := Vector3.ZERO
			if child != "":
				dir = (sk.get_bone_global_rest(fi.mdl.bones[child]).origin - rest.origin).normalized()
			print("AXES %s y=%s x=%s z=%s scale=%s along_child=%.3f" % [n, rest.basis.y.normalized().snapped(Vector3.ONE * .01), rest.basis.x.normalized().snapped(Vector3.ONE * .01), rest.basis.z.normalized().snapped(Vector3.ONE * .01), rest.basis.get_scale().snapped(Vector3.ONE * .01), rest.basis.y.normalized().dot(dir) if child != "" else 0.0])
		get_tree().quit()
		return
	if args.has("trace-move"):
		await get_tree().process_frame
		trace_move(args["trace-move"])
		return
	if args.has("motion-test"):
		await get_tree().process_frame
		motion_test(float(args["motion-test"]))
		return
	to_title()
	if args.has("title-shot"):
		await get_tree().create_timer(4.0).timeout
		get_viewport().get_texture().get_image().save_png(args["title-shot"])
		get_tree().quit()

# ---------------------------------------------------------------- world
func build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(6, 7, 11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(110, 120, 150)
	env.ambient_light_energy = .45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = .45
	env.glow_bloom = .08
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color8(6, 7, 11)
	env.fog_density = .012
	env.fog_sky_affect = 0
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color8(255, 240, 220)
	key.light_energy = 1.6
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 20
	add_child(key)
	key.look_at_from_position(Vector3(3, 12, 5), Vector3.ZERO)
	for l in [[Color8(95, 157, 255), .9, Vector3(-7, 5, -6)], [Color8(255, 112, 64), .6, Vector3(7, 4, -5)]]:
		var r := DirectionalLight3D.new()
		r.light_color = l[0]
		r.light_energy = l[1]
		add_child(r)
		r.look_at_from_position(l[2], Vector3.ZERO)
	for k in 4:
		var a := k * PI / 2 + PI / 4
		var s := SpotLight3D.new()
		s.light_color = Color8(255, 230, 176)
		s.light_energy = 6
		s.spot_range = 14
		s.spot_angle = 26
		s.spot_attenuation = .6
		add_child(s)
		s.look_at_from_position(Vector3(cos(a) * 2.4, 10.4, sin(a) * 2.4), Vector3(cos(a) * 1.2, 0, sin(a) * 1.2))
	var fill := OmniLight3D.new()
	fill.light_color = Color8(255, 217, 168)
	fill.light_energy = 1.2
	fill.omni_range = 14
	fill.position = Vector3(0, 5, 0)
	add_child(fill)
	camera = Camera3D.new()
	camera.fov = 42
	camera.near = .1
	camera.far = 200
	add_child(camera)
	camera.current = true
	var ps: PackedScene = load("res://arena/cage_arena.glb")
	arena = ps.instantiate()
	add_child(arena)
	arena.add_child(audience)
	for n in arena.find_children("*", "MeshInstance3D", true, false):
		var nm: String = n.name
		if nm.begins_with("Crowd"):
			n.visible = false
		elif nm.begins_with("LightCone"):
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = Color(1, .9, .69, .022)
			n.material_override = m
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nm.begins_with("FencePanel"):
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 8:
		var nodes := []
		var ang := 0.0
		for pre in ["FencePanel_", "Rail_", "Post_", "Pad_"]:
			var nd := arena.find_child(pre + str(i), true, false)
			if nd:
				nodes.append(nd)
		var a := PI / 8 + i * PI / 4
		var b := a + PI / 4
		var mid := (Vector3(cos(a), 0, -sin(a)) + Vector3(cos(b), 0, -sin(b))) * .5
		fence.append({"nodes": nodes, "ang": atan2(mid.x, mid.z), "post_ang": atan2(cos(a), -sin(a))})

func crowd_hype(v: float) -> void:
	hype = minf(2.0, maxf(hype, v))
	sfx.cheer(minf(1, v))

func trail_color(fi: Fighter) -> Color:
	return Color.hex((int(fi.S.trail) << 8) | 0xff)

# ---------------------------------------------------------------- fighters
func set_fighters(k1: String, k2: String) -> void:
	for x in f:
		if x:
			x.queue_free()
	var a := Fighter.new()
	a.setup(self, k1, 0, false)
	var b := Fighter.new()
	b.setup(self, k2, 1, k1 == k2)
	a.opp = b
	b.opp = a
	f = [a, b]
	add_child(a)
	add_child(b)
	reset_positions()

func reset_positions() -> void:
	f[0].pos = Vector3(-1.5, 0, 0)
	f[1].pos = Vector3(1.5, 0, 0)
	f[0].yaw = PI / 2
	f[1].yaw = -PI / 2
	for x in f:
		x.vel = Vector3.ZERO
		x.go_free("idle", .01)
		x.snap_pose(PL.mk(x.stance, {}))
		x.ko = false
		x.combo = 0
		x.juggle = 0
		x.apply_pose(x.pose)
	cam_n = Vector3(0, 0, 1)

func to_title() -> void:
	mode = "title"
	paused = false
	set_fighters(PL.SKEYS.pick_random(), PL.SKEYS.pick_random())
	cpu = [FightCPU.new(f[0], 1), FightCPU.new(f[1], 1)]
	for x in f:
		x.is_cpu = true
		x.frozen = false
	phase = "fight"
	no_hits = false
	hud.hide_fight()
	hud.show_title()

func start_match(k1: String, k2: String) -> void:
	set_fighters(k1, k2)
	mode = "fight"
	rnd = 1
	wins = [0, 0]
	paused = false
	no_hits = false
	cpu = [null, FightCPU.new(f[1], lvl) if vs_cpu else null]
	f[1].is_cpu = vs_cpu
	hud.clear_menu()
	hud.setup_fight(f, vs_cpu)
	start_round(true)

func start_round(first: bool) -> void:
	for x in f:
		x.hp = x.max_hp
		x.ko = false
		x.frozen = true
		x.input.buf = null
	if rnd == 1:
		for x in f:
			x.meter = 0
	reset_positions()
	timer = 60
	phase = "intro"
	phase_t = 0
	ko_lock = false
	focus = null
	slow_t = 0
	flags = {}
	cam_pos = Vector3(0, 1.8, 9.5)
	if touch_ui != null:
		touch_ui.clear_state()
	if first:
		for x in f:
			if x.S.win in ["bow", "salute", "wai", "kalari"]:
				x.play(PL.WIN[x.S.win], "salute", 1, .2)

func special_start(fi: Fighter) -> void:
	slow_t = .5
	slow_s = .22
	focus = fi
	focus_t = 1.0
	sfx.play("special")
	var col := Color.html(fi.S.color)
	hud.screen_flash(col, .45, 350)
	hud.special_banner(fi.S.special, fi.S.get("specialSub", fi.S.name + " SPECIAL"), col)
	var p := fi.limb("chc")
	var tc := trail_color(fi)
	fx.ring(p, tc, .2, 2.2, .5)
	fx.ring(Vector3(fi.pos.x, .05, fi.pos.z), tc, .2, 2.5, .6, true)
	fx.sparks(p, Vector3.UP, 60, tc, 5, 2, .8, 1.5)
	crowd_hype(1.5)

func combo_show(fi: Fighter) -> void:
	if mode == "fight":
		hud.combo_show(fi.slot, fi.combo)

func popup(p: Vector3, txt: String, cls := "") -> void:
	fx.popup(p, txt, cls)

func on_ko(loser: Fighter, winner: Fighter) -> void:
	if mode != "fight":
		loser.hp = loser.max_hp
		loser.ko = false
		return
	if phase != "fight":
		return
	phase = "ko"
	phase_t = 0
	ko_loser = loser
	ko_winner = winner
	slow_t = 1.4
	slow_s = .2
	ko_lock = true
	hud.screen_flash(Color(1, .13, .13), .5, 500)
	crowd_hype(2)
	hud.announce("K.O.", "ko")
	sfx.say("K O!")

func on_ko_land(fi: Fighter) -> void:
	fx.ring(Vector3(fi.pos.x, .03, fi.pos.z), Color(.85, .78, .66), .4, 3, .7, true, .9)
	fx.sparks(Vector3(fi.pos.x, .1, fi.pos.z), Vector3.UP, 50, Color(.85, .78, .66), 3, 8, .7, 1.5)
	sfx.play("slam")
	shake = .5

func toggle_pause() -> void:
	if mode != "fight" or not vs_cpu:
		return
	paused = not paused
	if touch_ui != null:
		touch_ui.clear_state()
	if paused:
		hud.show_pause()
	else:
		hud.clear_menu()

func resign_match() -> void:
	if mode != "fight":
		return
	paused = false
	if touch_ui != null:
		touch_ui.clear_state()
	if vs_cpu and f.size() > 1 and f[1] != null:
		mode = "result"
		phase = "done"
		ko_lock = false
		slow_t = 0.0
		result_winner = f[1]
		hud.show_result(f[1])
	else:
		to_title()

func turn_to(a: float, b: float, mx: float) -> float:
	var d := b - a
	while d > PI: d -= TAU
	while d < -PI: d += TAU
	return a + clampf(d, -mx, mx)

# ---------------------------------------------------------------- hits and throws
func resolve_hit(a: Fighter, d: Fighter, h: Dictionary, p: Vector3) -> void:
	var dir := a.fwd()
	var facing := d.fwd().dot(dir) < -.2
	var blocked: bool = (d.state == "block" or d.state == "blockstun") and facing and not h.get("unb")
	a.hit_landed = true
	var dmg: float = float(h.dmg) * float(a.S.pow) * .85
	if blocked:
		dmg *= .12
		d.hp = maxf(1, d.hp - dmg)
		d.push(dir * (float(h.kb) * .7 + .6))
		a.push(dir * -.8)
		d.play(PL.BLOCKSTUN(.12 + float(h.stun) * .5), "blockstun", 1, .03)
		d.meter = minf(100, d.meter + 3)
		sfx.play("block")
		fx.sparks(p, -dir, 14, Color(.4, .8, 1), 4, 6, .3)
		fx.flash(p, Color(.4, .8, 1), .6, .1)
		hitstop = .045
		shake = .06
		popup(p, "BLOCK", "blk")
		return
	if d.state == "hit" or d.state == "fall":
		a.combo += 1
	else:
		a.combo = 1
	a.combo_t = 1.1
	var sc := maxf(.55, 1 - (a.combo - 3) * .09) if a.combo > 3 else 1.0
	dmg *= sc
	d.hp = maxf(0, d.hp - dmg)
	a.meter = minf(100, a.meter + dmg * .9)
	d.meter = minf(100, d.meter + dmg * .55)
	var pw := dmg / 12.0
	d.push(dir * float(h.kb))
	var tc := trail_color(a)
	fx.sparks(p, dir, roundi(12 + dmg * 2), tc, 3 + pw * 3)
	fx.sparks(p, dir, 8, Color.WHITE, 6 + pw * 2, 4, .2)
	fx.flash(p, Color.WHITE, .5 + pw * .8)
	fx.flash(p, tc, .9 + pw * 1.2, .2)
	fx.ring(p, Color(1, .82, .25) if h.get("unb") else Color.WHITE, .1, .6 + pw * .9, .25)
	if dmg >= 14:
		fx.ring(p, tc, .2, 1.6, .4)
	sfx.play("hit", pw)
	hitstop = clampf(.03 + dmg * .003, .035, .08)
	shake = minf(.5, .05 + dmg * .017)
	d.jit = 1
	popup(p + Vector3(0, .25, 0), str(roundi(dmg)), "big" if dmg >= 13 else "")
	hype = minf(1.5, hype + dmg * .06)
	if dmg >= 12:
		sfx.cheer(minf(1, dmg / 20.0))
	if a.combo >= 2:
		combo_show(a)
	if d.hp <= 0 and not d.ko:
		d.ko = true
		d.knockdown(dir, maxf(.6, float(h.get("launch", 0))), a)
		on_ko(d, a)
		return
	if h.get("kd") or d.state == "fall":
		d.knockdown(dir, float(h.get("launch", .3)) if h.get("launch") else .3, a)
		return
	var chest_y := d.limb("chc").y
	var kind: String = h.get("react", "head" if p.y > chest_y + .12 else "body")
	d.play(PL.REACT(kind, float(h.stun), 1.0 if randf() < .5 else -1.0), "hit", 1, .03)

func start_throw(a: Fighter, v: Fighter, t: Dictionary) -> void:
	a.th = t
	a.victim = v
	v.thrower = a
	a.hit_landed = true
	a.play(t.a, "throw", 1, .08)
	v.play(t.v, "thrown", 1, .1)
	a.vel = Vector3.ZERO
	v.vel = Vector3.ZERO
	sfx.play("grab")
	fx.flash(v.limb("chc"), Color.WHITE, .7)

# ---------------------------------------------------------------- input
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			toggle_pause()
			return
		if e.keycode == KEY_F12:
			# screenshot for bug reports: Fight_me/godot_tools/renders/user_shots/shot_<time>.png
			var dir := ProjectSettings.globalize_path("res://").path_join("../godot_tools/renders/user_shots").simplify_path()
			DirAccess.make_dir_recursive_absolute(dir)
			var file := dir.path_join("shot_%s.png" % Time.get_datetime_string_from_system().replace(":", "-"))
			get_viewport().get_texture().get_image().save_png(file)
			popup((f[0].limb("hd") if f[0] else Vector3.ZERO) + Vector3(0, .5, 0), "SCREENSHOT SAVED", "blk")
			return
		if e.keycode == KEY_F9:
			# slow motion toggle (quarter speed) to look at moves closely
			slow_debug = not slow_debug
			Engine.time_scale = .25 if slow_debug else 1.0
			popup((f[0].limb("hd") if f[0] else Vector3.ZERO) + Vector3(0, .5, 0), "SLOW MOTION " + ("ON" if slow_debug else "OFF"), "blk")
			return
		if mode != "fight" or paused:
			return
		for p in 2:
			for a in ACTS:
				if e.keycode in KB[p][a]:
					on_action(p, a)
	elif e is InputEventJoypadButton and e.pressed:
		var p: int = clampi(e.device, 0, 1)
		if e.button_index == JOY_BUTTON_START:
			toggle_pause()
			return
		if mode == "fight" and not paused and PADMAP.has(e.button_index):
			on_action(p, PADMAP[e.button_index])

func on_action(p: int, a: String) -> void:
	var hp := 0 if vs_cpu else p
	var fi: Fighter = f[hp]
	if fi == null or fi.is_cpu:
		return
	fi.input.buf = {"type": a, "t": now, "fwd": fi.input.fwd}

func read_human(fi: Fighter, p: int) -> void:
	var x := 0.0
	var y := 0.0
	var block := false
	var lists := [KB[0], KB[1]] if vs_cpu else [KB[p]]
	for k in lists:
		if _any(k.left): x -= 1
		if _any(k.right): x += 1
		if _any(k.up): y += 1
		if _any(k.down): y -= 1
		if _any(k.block): block = true
	var pads := [0, 1] if vs_cpu else [p]
	for dev in pads:
		if dev >= Input.get_connected_joypads().size():
			continue
		var ax := Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
		var ay := Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
		if absf(ax) > .25: x += ax
		if absf(ay) > .25: y -= ay
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT): x -= 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT): x += 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP): y += 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN): y -= 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT) > .5:
			block = true
		var rt := Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) > .5
		if rt and not pad_prev[dev].get("rt", false):
			on_action(dev, "special")
		pad_prev[dev]["rt"] = rt
	if touch_ui != null and touch_ui.is_active() and (p == 0 or vs_cpu):
		x += touch_ui.joy_vec.x
		y += touch_ui.joy_vec.y
		if touch_ui.block_held:
			block = true
	x = clampf(x, -1, 1)
	y = clampf(y, -1, 1)
	fi.input.mx = cam_right.x * x + cam_fwd.x * y
	fi.input.mz = cam_right.z * x + cam_fwd.z * y
	fi.input.block = block
	var o := fi.opp
	var dx := o.pos.x - fi.pos.x
	var dz := o.pos.z - fi.pos.z
	var l := maxf(.001, Vector2(dx, dz).length())
	fi.input.fwd = (fi.input.mx * dx + fi.input.mz * dz) / l > .5

func _any(codes: Array) -> bool:
	for c in codes:
		if Input.is_physical_key_pressed(c) or Input.is_key_pressed(c):
			return true
	return false

# ---------------------------------------------------------------- loop
func _process(delta: float) -> void:
	var rdt := minf(.05, delta)
	now += rdt
	if f[0] == null or manual:
		return
	if mode == "fight" and not paused:
		update_fight(rdt)
	elif mode == "title":
		update_demo(rdt)
	elif mode == "result":
		for x in f:
			x.update(rdt)
	if not paused:
		fx.update(rdt)
		hype = maxf(0, hype - rdt * .6)
		audience.advance(rdt,hype)
	update_camera(rdt)
	hud.update_hud(rdt, f, timer, rnd, wins)

## Hit impact: instead of freezing the action (which reads as a hitch), time slows briefly and eases
## back to full speed. hitstop is the remaining impact time (set by hits, at most ~0.09 s).
func impact_scale(rdt: float) -> float:
	if hitstop <= 0:
		return 1.0
	hitstop -= rdt
	var k := clampf(hitstop / .09, 0, 1)
	return lerpf(1.0, .3, k * k * (3.0 - 2.0 * k))

## Game speed this frame: slow motion (specials, KO) times the hit-impact dip, eased over ~2-3 frames
## so limbs never change speed abruptly.
var ts_cur := 1.0
func time_scale(rdt: float) -> float:
	var want: float = (slow_s if slow_t > 0 else 1.0) * impact_scale(rdt)
	ts_cur += (want - ts_cur) * (1.0 - exp(-rdt / .03))
	return ts_cur

func update_demo(rdt: float) -> void:
	if slow_t > 0: slow_t -= rdt
	var dt := rdt * time_scale(rdt)
	if focus_t > 0: focus_t -= rdt
	for p in 2:
		cpu[p].think(dt, now)
	_step_fighters(dt)

func _step_fighters(dt: float) -> void:
	var order := f.duplicate()
	order.sort_custom(func(x, y): return int(x.state == "thrown") < int(y.state == "thrown"))
	for x in order:
		x.update(dt)
	# Both poses must be current before resolving contact. Freeze during hitstop.
	if dt > 0:
		for x in order:
			if x.state == "attack":
				x.update_attack()
	separate(f[0], f[1])

func update_fight(rdt: float) -> void:
	phase_t += rdt
	if slow_t > 0:
		slow_t -= rdt
	var dt := rdt * time_scale(rdt)
	if focus_t > 0:
		focus_t -= rdt
	if phase == "intro":
		if phase_t > .25 and not flags.get("a1"):
			flags.a1 = true
			var last: bool = wins[0] == 1 and wins[1] == 1
			hud.announce("FINAL ROUND" if last else "ROUND %d" % rnd, "small", .9)
			sfx.say("Final round" if last else "Round " + ["one", "two", "three", "four", "five"][mini(rnd - 1, 4)])
		if phase_t > 1.7 and not flags.get("a2"):
			flags.a2 = true
			hud.announce("FIGHT!", "", .7)
			sfx.play("bell")
			sfx.say("Fight!")
		if phase_t > 2.0:
			phase = "fight"
			flags = {}
			for x in f:
				x.frozen = false
				if x.state == "salute":
					x.go_free("idle")
	if phase == "fight":
		timer -= dt
		if timer <= 0:
			timer = 0
			time_up()
	for p in 2:
		var fi: Fighter = f[p]
		if fi.frozen or phase != "fight":
			fi.input.mx = 0.0
			fi.input.mz = 0.0
			fi.input.block = false
			continue
		if cpu[p]:
			cpu[p].think(dt, now)
		else:
			read_human(fi, p)
	_step_fighters(dt)
	if phase == "ko":
		if phase_t > 2.6 and not flags.get("w"):
			flags.w = true
			var w := ko_winner
			wins[w.slot] += 1
			w.frozen = true
			w.play(PL.WIN[w.S.win], "win", 1, .25)
			hud.announce(("CPU" if w.is_cpu else "PLAYER %d" % (w.slot + 1)) + " WINS", "small", 1.6)
			sfx.say(String(w.S.name).to_lower().replace("mma", "M M A") + " wins")
		if phase_t > 5:
			flags = {}
			next_round()
	if phase == "timeup":
		if phase_t > 1.3 and not flags.get("tu"):
			flags.tu = true
			var ra: float = f[0].hp / f[0].max_hp
			var rb: float = f[1].hp / f[1].max_hp
			if absf(ra - rb) < .001:
				hud.announce("DRAW", "small")
			else:
				var w: Fighter = f[0] if ra > rb else f[1]
				wins[w.slot] += 1
				w.play(PL.WIN[w.S.win], "win", 1, .25)
				hud.announce(("CPU" if w.is_cpu else "PLAYER %d" % (w.slot + 1)) + " WINS", "small", 1.6)
		if phase_t > 4:
			flags = {}
			next_round()

func time_up() -> void:
	phase = "timeup"
	phase_t = 0
	for x in f:
		x.frozen = true
	hud.announce("TIME!", "", 1.2)
	sfx.say("Time")

func next_round() -> void:
	if wins[0] >= 2 or wins[1] >= 2:
		match_end()
		return
	rnd += 1
	start_round(false)

func match_end() -> void:
	mode = "result"
	var w: Fighter = f[0] if wins[0] >= 2 else f[1]
	result_winner = w
	hud.show_result(w)

func separate(a: Fighter, b: Fighter) -> void:
	var down := ["thrown", "down", "ko", "fall", "getup"]
	if not (a.state in down or b.state in down):
		var dx := b.pos.x - a.pos.x
		var dz := b.pos.z - a.pos.z
		var d := maxf(.001, Vector2(dx, dz).length())
		var mn := .62 * (a.scale_f + b.scale_f) / 2.0
		if d < mn:
			var push := (mn - d) / 2.0
			a.pos.x -= dx / d * push
			a.pos.z -= dz / d * push
			b.pos.x += dx / d * push
			b.pos.z += dz / d * push
	for x in [a, b]:
		if x.state == "thrown":
			continue
		var l := Vector2(x.pos.x, x.pos.z).length()
		var lim := MOVE_R - (.4 if x.state in ["down", "ko", "fall"] else 0.0)
		if l > lim:
			x.pos.x *= lim / l
			x.pos.z *= lim / l
			if x.state == "fall":
				x.vel *= -.3
				shake = maxf(shake, .25)

# ---------------------------------------------------------------- camera
func update_camera(rdt: float) -> void:
	var a: Fighter = f[0]
	var b: Fighter = f[1]
	var mid := Vector3((a.pos.x + b.pos.x) / 2, 0, (a.pos.z + b.pos.z) / 2)
	var ax := b.pos.x - a.pos.x
	var az := b.pos.z - a.pos.z
	var d := maxf(.001, Vector2(ax, az).length())
	var n := Vector3(-az / d, 0, ax / d)
	if n.dot(cam_n) < 0:
		n = -n
	cam_n = cam_n.lerp(n, 1 - exp(-3 * rdt)).normalized()
	var dist := clampf(2.8 + d * 1.05, 3.9, 8.5)
	var h := 1.45 + d * .12
	var tp := mid + cam_n * dist
	tp.y = h
	var look := Vector3(mid.x, 1.05, mid.z)
	var k := 4.0
	if mode == "title":
		var t := now * .12
		tp = Vector3(sin(t) * 7.5, 2.4 + sin(t * .7) * .6, cos(t) * 7.5)
		look = Vector3(mid.x, 1, mid.z)
		k = 2
	if mode == "result" and result_winner:
		var w := result_winner
		var t := now * .3
		tp = Vector3(w.pos.x + sin(t) * 2.8, 1.5, w.pos.z + cos(t) * 2.8)
		look = Vector3(w.pos.x, 1.15, w.pos.z)
		k = 2
	if mode == "fight":
		if phase == "intro":
			var u := clampf(phase_t / 2, 0, 1)
			var ang := (1 - PL.ease_fn("out", u)) * 1.2
			var c := cos(ang)
			var s := sin(ang)
			var nn := Vector3(cam_n.x * c - cam_n.z * s, 0, cam_n.x * s + cam_n.z * c)
			tp = mid + nn * (dist + (1 - u) * 2)
			tp.y = h + (1 - u) * 1.2
			k = 6
		if focus and focus_t > 0:
			var fp := focus.limb("chc")
			var side := Vector3(sin(focus.yaw + 1.1), 0, cos(focus.yaw + 1.1))
			if side.dot(cam_n) < 0:
				side = Vector3(sin(focus.yaw - 1.1), 0, cos(focus.yaw - 1.1))
			tp = Vector3(fp.x, 0, fp.z) + side * 2.6
			tp.y = 1.3
			look = fp
			k = 7
		if phase == "ko" and ko_loser:
			var t := phase_t * .5
			var lp := ko_loser.limb("chc")
			var base := atan2(cam_n.x, cam_n.z)
			tp = Vector3(lp.x + sin(base + t) * 3.4, 1.0 + phase_t * .15, lp.z + cos(base + t) * 3.4)
			look = Vector3(lp.x, .6, lp.z)
			k = 3
			if phase_t > 2.6:
				var wp := ko_winner.limb("chc")
				tp = Vector3(wp.x, 0, wp.z) + cam_n * 3.2
				tp.y = 1.5
				look = wp
	cam_pos = cam_pos.lerp(tp, 1 - exp(-k * rdt))
	cam_look = cam_look.lerp(look, 1 - exp(-k * 1.4 * rdt))
	var cp := cam_pos
	if shake > 0:
		# smooth shake (sum of sines), not a random jump every frame
		cp += Vector3(sin(now * 37.0) + .5 * sin(now * 71.0), sin(now * 43.0 + 1.0) + .5 * sin(now * 83.0), sin(now * 31.0 + 2.0)) * shake * .06
		shake = maxf(0, shake - rdt * 2.2)
	camera.look_at_from_position(cp, cam_look, Vector3.UP)
	var tf := 36.0 if mode == "fight" and focus_t > 0 else 42.0
	camera.fov = lerpf(camera.fov, tf, 1 - exp(-6 * rdt))
	cam_right = camera.global_basis.x
	cam_right.y = 0
	cam_right = cam_right.normalized()
	cam_fwd = -camera.global_basis.z
	cam_fwd.y = 0
	cam_fwd = cam_fwd.normalized()
	# hide the fence between the camera and the fighters
	var ca := atan2(camera.position.x, camera.position.z)
	var cr := Vector2(camera.position.x, camera.position.z).length()
	var outside := cr > R_OCT - 1.2
	for fp in fence:
		var near := outside and absf(fposmod(fp.ang - ca + PI * 3, TAU) - PI) < 1.1
		for nd in fp.nodes:
			nd.visible = not near
		# posts sit at the panel's first corner
		var pnear := outside and absf(fposmod(fp.post_ang - ca + PI * 3, TAU) - PI) < 1.0
		for nd in fp.nodes:
			if String(nd.name).begins_with("Post_") or String(nd.name).begins_with("Pad_"):
				nd.visible = not pnear

# ---------------------------------------------------------------- tests
func test_bones() -> void:
	set_fighters(args.get("p1", "mma"), args.get("p2", "mma"))
	mode = "test"
	var out := {}
	for fi in f:
		if fi.mdl == null:
			out[fi.key] = "NO MODEL"
			continue
		var segs := [["ls", "le", "ls", "le"], ["le", "lh*", "le", "lhand"], ["rs", "re", "rs", "re"], ["re", "rh*", "re", "rhand"],
			["lh", "lk", "lh", "lk"], ["lk", "lf", "lk", "lf"], ["rh", "rk", "rh", "rk"], ["rk", "rf", "rk", "rf"], ["hip", "ch", "hip", "ch"], ["ch", "hd", "ch", "hd"]]
		var sk: Skeleton3D = fi.mdl.sk
		var worst := 0.0
		var spine_w := 0.0
		var worst_at := ""
		var nposes := 0
		var dump: FileAccess
		if args.has("skin-dump"):
			var folder := String(args["skin-dump"])
			DirAccess.make_dir_recursive_absolute(folder)
			dump = FileAccess.open(folder.path_join(fi.key + ".jsonl"), FileAccess.WRITE)
			assert(dump != null)
		var clips := {}
		for k in PL.M: clips["M." + k] = PL.M[k]
		for k in PL.THROWS:
			clips["T." + k + ".a"] = PL.THROWS[k].a
			clips["T." + k + ".v"] = PL.THROWS[k].v
		for k in PL.WIN: clips["W." + k] = PL.WIN[k]
		clips["GETUP"] = PL.GETUP
		clips["FALL"] = PL.FALL(.5)
		for cn in clips:
			var c: Dictionary = clips[cn]
			if args.has("arm-sweep") and fi.mdl.opt.has("lbicep"):
				var previous := {}
				for frame in range(ceili(c.dur * 60) + 1):
					fi.apply_pose(PL.sample(c, minf(frame / 60.0, c.dur), fi.stance))
					for side in ["l","r"]:
						var q := sk.get_bone_pose_rotation(fi.mdl.opt[side+"bicep"])
						var arm := sk.get_bone_pose_rotation(fi.mdl.bones[side+"s"])
						if previous.has(side):
							var step := rad_to_deg(q.angle_to(previous[side][0]))
							var source_step := rad_to_deg(arm.angle_to(previous[side][1]))
							if step > source_step + 40.0:
								print("ARM_FLIP ", fi.key, " ", cn, " ", frame, " ", side, " ", step, " source ", source_step)
						previous[side] = [q, arm]
			for key in c.keys:
				var p := PL.sample(c, key.t, fi.stance)
				fi.apply_pose(p)
				nposes += 1
				var capture: bool = nposes % 10 == 1 or cn in ["M.mc_jab", "M.mc_round", "M.mc_cross"]
				if args.has("arm-check"):
					capture = cn in ["M.upper","M.elbow","M.hook","M.superman","M.mc_jab","M.mc_cross","W.armsUp","W.flex","W.glove"]
				if dump and capture:
					var matrices := {}
					for i in sk.get_bone_count():
						var tr: Transform3D = fi.mdl.rel * sk.get_bone_global_pose(i) * sk.get_bone_global_rest(i).affine_inverse() * fi.mdl.rel_inv
						var b := tr.basis
						var o := tr.origin
						matrices[sk.get_bone_name(i)] = [b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z,o.x,o.y,o.z]
					dump.store_line(JSON.stringify([cn, key.t, matrices]))
				for sg in segs:
					var ga: Vector3 = fi.j[sg[0]].global_position
					var gb: Vector3 = fi.limb(sg[1].trim_suffix("*")) if sg[1].ends_with("*") else fi.j[sg[1]].global_position
					var ma: Vector3 = sk.global_transform * sk.get_bone_global_pose(fi.mdl.bones[sg[2]]).origin
					var mb: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(sg[3])).origin
					var ang := rad_to_deg((gb - ga).normalized().angle_to((mb - ma).normalized()))
					if sg[0] in ["hip", "ch"]:
						spine_w = maxf(spine_w, ang)
					elif ang > worst:
						worst = ang
						worst_at = "%s@%.2f %s" % [cn, key.t, sg[0]]
		fi.apply_pose(PL.mk(fi.stance, {}))
		var ls := sk.global_transform * sk.get_bone_global_pose(fi.mdl.bones.ls).origin
		out[fi.key + "#" + str(fi.slot)] = {"poses": nposes, "limbs_worst_deg": snappedf(worst, .1), "worst_at": worst_at, "spine_worst_deg": snappedf(spine_w, .1), "left_shoulder_local_x": snappedf(fi.to_local(ls).x, .001)}
	print("BONES_TEST ", JSON.stringify(out))
	get_tree().quit()

## Steps a CPU-vs-CPU fight at a fixed 60 fps and measures how smoothly the model's hands, feet,
## head and pelvis move: per-frame acceleration (m/s^2) from second differences of world positions.
## Real fast strikes peak around 100-300 m/s^2 at the fist; frame-to-frame pops show up as spikes far
## above that, or as high acceleration on body parts that are not striking.
func motion_test(seconds: float) -> void:
	seed(int(args.get("seed", "7")))
	manual = true
	vs_cpu = true
	lvl = 2
	start_match(args.get("p1", "mma"), args.get("p2", "muaythai"))
	cpu[0] = FightCPU.new(f[0], 2)
	f[0].is_cpu = true
	var dt := 1.0 / 60.0
	var parts := ["lhand", "rhand", "lf", "rf", "hd", "hip"]
	var hist := [{}, {}]
	var acc := {}           # part -> PackedFloat32Array of |a|
	var spikes := []
	var steps := int(seconds * 60)
	var prev_state := ["", ""]
	var ring := [[], []]
	var dumped := false
	var cur_state := ["", ""]
	for s in steps:
		for q in 2:
			if f[q].state != cur_state[q]:
				prev_state[q] = cur_state[q]
				cur_state[q] = f[q].state
		for q in 2:
			ring[q].append(_frame_info(f[q], "lf"))
			if ring[q].size() > 3:
				ring[q].pop_front()
		update_fight(dt)
		now += dt
		for fi_i in 2:
			var fi: Fighter = f[fi_i]
			if fi.mdl == null:
				continue
			var sk: Skeleton3D = fi.mdl.sk
			for part in parts:
				var p: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part)).origin
				var h: Array = hist[fi_i].get(part, [])
				if h.size() > 0 and (p - h[h.size() - 1]).length() > .5:
					h.clear()      # round reset teleport, not animation
				h.append(p)
				if h.size() > 3:
					h.pop_front()
				hist[fi_i][part] = h
				if h.size() == 3:
					var a: float = ((h[2] - 2.0 * h[1] + h[0]) / (dt * dt)).length()
					if not acc.has(part):
						acc[part] = PackedFloat32Array()
					acc[part].append(a)
					if a > 1500.0 and not dumped:
						dumped = true
						for fr in ring[fi_i]:
							print("FRAME ", fr)
						print("FRAME now ", _frame_info(fi, part))
					if a > 400.0:
						spikes.append([a, "%s %s %s ct=%.2f hitstop=%s slow=%s st=%s pos=%s yaw=%.2f" % [fi.key, part, (fi.clip.get("name", "?") if fi.clip else fi.state), fi.ct, hitstop > 0, slow_t > 0, fi.state, fi.pos.snapped(Vector3.ONE * .001), fi.yaw] + " prev=%s yawv=%.1f d=%.2f" % [prev_state[fi_i], fi.yaw_vel, fi.dist_to(fi.opp)]])
	var rep := {}
	for part in acc:
		var arr: Array = Array(acc[part])
		arr.sort()
		var n := arr.size()
		var sum := 0.0
		for v in arr: sum += v
		rep[part] = {"mean": snappedf(sum / n, .1), "p50": snappedf(arr[n / 2], .1), "p95": snappedf(arr[int(n * .95)], .1), "p99": snappedf(arr[int(n * .99)], .1), "max": snappedf(arr[n - 1], .1)}
	spikes.sort_custom(func(x, y): return x[0] > y[0])
	var top := []
	for sp in spikes.slice(0, 12):
		top.append("%d %s" % [roundi(sp[0]), sp[1]])
	# where do the spikes come from (by clip)
	var by_clip := {}
	for sp in spikes:
		var k: String = sp[1].split(" ")[2]
		by_clip[k] = by_clip.get(k, 0) + 1
	print("MOTION_TEST ", JSON.stringify({"hp": [roundi(f[0].hp), roundi(f[1].hp)], "wins": wins, "round": rnd, "frames": steps, "spikes_over_400": spikes.size(), "parts": rep, "spikes_by_clip": by_clip, "top": top}))
	get_tree().quit()

## Frame-by-frame trace of one move from idle: model foot/hand vs game joint, hip height, pose y.
func trace_move(move: String) -> void:
	manual = true
	set_fighters(args.get("p1", "muaythai"), args.get("p2", "mma"))
	mode = "test"
	var fi: Fighter = f[0]
	var sk: Skeleton3D = fi.mdl.sk
	var dt := 1.0 / 60.0
	if args.has("walk"):
		fi.input.mx = 1.0
	for i in 30:
		now += dt
		fi.update(dt)
	fi.meter = 100.0          # so "--act special" can fire
	fi.input.buf = {"type": args.get("act", "kick2"), "t": now, "fwd": args.has("fwd")}
	var prev := []
	for i in int(args.get("frames", "24")):
		now += dt
		fi.update(dt)
		var b := {}
		for part in ["lf", "rf", "lhand", "rhand", "hd"]:
			b[part] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part)).origin
		var acc := {}
		if prev.size() == 2:
			for part in b:
				acc[part] = roundi(((b[part] - 2.0 * prev[1][part] + prev[0][part]) / (dt * dt)).length())
		prev.append(b)
		if prev.size() > 2:
			prev.pop_front()
		print("HANDS %2d l=%+.0f r=%+.0f" % [i, rad_to_deg(fi.dbg_hand.l), rad_to_deg(fi.dbg_hand.r)])
		if args.has("shots-dir") and i % 3 == 0:
			# rendered check of the real in-game move: side camera, close on the upper body
			hud.hide_fight()
			hud.clear_menu()
			camera.fov = 34
			camera.look_at_from_position(fi.global_position + Vector3(0, 1.25, 2.6), fi.global_position + Vector3(0, 1.15, 0), Vector3.UP)
			await get_tree().process_frame
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(String(args["shots-dir"]).path_join("f_%03d.png" % i))
		print("TRACE %2d %s ct=%.3f st=%s hipY=%.3f pose.y=%.3f lf=%s gameLF=%s acc=%s inert_lh=%.1f" % [i, fi.clip.get("name", "") if fi.clip else "-", fi.ct, fi.state, fi.j.hip.position.y, fi.pose.y, b.lf.snapped(Vector3.ONE * .01), fi.limb("lf").snapped(Vector3.ONE * .01), acc, fi.inert_x[24]])
	get_tree().quit()

func _frame_info(fi: Fighter, part: String) -> String:
	var sk: Skeleton3D = fi.mdl.sk
	var bp: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part)).origin
	return "%s %s ct=%.3f pos=%s yaw=%.3f hipY=%.3f bone=%s game=%s lh=%s lk=%s lf=%s hip=%s ry=%.1f" % [fi.key, fi.state, fi.ct, fi.pos.snapped(Vector3.ONE * .001), fi.yaw, fi.j.hip.position.y, bp.snapped(Vector3.ONE * .001), (fi.limb(part) if fi.pts.has(part) else Vector3.ZERO).snapped(Vector3.ONE * .001), PL.jv(fi.pose, "lh").snapped(Vector3.ONE * .1), PL.jv(fi.pose, "lk").snapped(Vector3.ONE * .1), PL.jv(fi.pose, "lf").snapped(Vector3.ONE * .1), PL.jv(fi.pose, "hip").snapped(Vector3.ONE * .1), fi.pose.ry]

## Renders one move at evenly spaced times from a side camera (fighter faces screen-right), for
## side-by-side checks against the source video. Writes <dir>/<move>_<i>.png and prints the times.
func roster_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	mode = "test"
	hud.hide_fight()
	hud.clear_menu()
	camera.fov = 34
	camera.look_at_from_position(Vector3(1.95, 1.25, 2.85), Vector3(0, .92, 0), Vector3.UP)
	for id in ["mma","muaythai","boxing","bjj","capoeira","kalari","karate","kungfu","tkd","wrestling"]:
		set_fighters(id, "mma")
		f[1].visible = false
		var fi: Fighter = f[0]
		fi.pos = Vector3.ZERO
		fi.yaw = PI / 2
		fi.snap_pose(fi.stance)
		for step in 45:
			fi.apply_pose(fi.pose)
			fi.foot_lock(1.0/60)
		for k in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(dir.path_join(id + ".png"))
	get_tree().quit()

func pose_shots(move: String) -> void:
	manual = true
	var dir: String = args.get("dir", "user://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	set_fighters(args.get("p1", "mma"), args.get("p1", "mma"))
	mode = "test"
	hud.hide_fight()
	hud.clear_menu()
	var fi: Fighter = f[0]
	f[1].pos = Vector3(60, 0, 0)
	f[1].apply_pose(f[1].pose)
	f[1].visible = false
	fi.pos = Vector3.ZERO
	fi.yaw = PI / 2
	var c: Dictionary = PL.WIN[move] if PL.WIN.has(move) else PL.M[move]
	var n := int(args.get("n", "6"))
	camera.fov = 40
	camera.look_at_from_position(Vector3(.35, 1.05, 3.6), Vector3(.35, .95, 0), Vector3.UP)
	if args.get("cam", "") == "front":
		# roughly the game camera's view of a fighter: front three-quarter, close on the upper body
		camera.fov = 32
		camera.look_at_from_position(Vector3(2.2, 1.45, 2.0), Vector3(0, 1.15, 0), Vector3.UP)
	elif args.get("cam", "") == "shoulder":
		camera.fov = 31
		camera.look_at_from_position(Vector3(2.5, 1.15, .55), Vector3(0, 1.42, 0), Vector3.UP)
	for i in n:
		var t: float = c.dur * i / maxf(1, n - 1)
		fi.snap_pose(PL.sample(c, t, fi.stance))
		fi.apply_pose(fi.pose)
		for k in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%d.png" % [move, i]))
		print("POSE_SHOT ", i, " t=", snappedf(t, .001))
	get_tree().quit()

## Walks a fighter forward / back / left / right for 3 s each and measures foot sliding: the horizontal
## speed of whichever foot is on the floor (within 3 cm of the lower foot). 0 = perfectly planted.
## --walk <factor> overrides the style's walking speed for comparison.
func slide_test() -> void:
	manual = true
	set_fighters(args.get("p1", "mma"), "mma")
	mode = "test"
	var fi: Fighter = f[0]
	if args.has("walk"):
		fi.S = fi.S.duplicate()
		fi.S.walk = float(args.walk)
	f[1].pos = Vector3(40, 0, 0)
	var sk: Skeleton3D = fi.mdl.sk
	var dt := 1.0 / 60.0
	var res := {}
	for dir in ["fwd", "back", "left", "right"]:
		fi.pos = Vector3.ZERO
		fi.yaw = PI / 2
		var mv: Vector2 = {"fwd": Vector2(1, 0), "back": Vector2(-1, 0), "left": Vector2(0, -1), "right": Vector2(0, 1)}[dir]
		var prev := {}
		var slides := []
		var moved := 0.0
		var p0 := fi.pos
		fi.dbg_clamp = 0
		var both := 0
		for i in 180:
			if fi.feet.size() == 2 and not fi.feet.l.planted and not fi.feet.r.planted:
				both += 1
			fi.input.mx = mv.x
			fi.input.mz = mv.y
			now += dt
			fi.update(dt)
			var feet := {}
			for part in ["lf", "rf"]:
				feet[part] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part)).origin
			var low: float = minf(feet.lf.y, feet.rf.y)
			if i > 40 and prev.size() == 2:
				# the stiller of the two feet (in a step-drag at least one foot is always down)
				var sp := 1e9
				for part in feet:
					var d: Vector3 = feet[part] - prev[part]
					sp = minf(sp, Vector2(d.x, d.z).length() / dt)
				slides.append(sp)
			prev = feet
		moved = Vector2(fi.pos.x - p0.x, fi.pos.z - p0.z).length() / 3.0
		slides.sort()
		res[dir] = {"body_mps": snappedf(moved, .01), "stiller_foot_median_mps": snappedf(slides[slides.size() / 2], .01), "stiller_foot_p90_mps": snappedf(slides[int(slides.size() * .9)], .01), "ik_out_of_reach_frames": fi.dbg_clamp, "both_feet_up_frames": both}
	for d in fi.S.get("step_clips", {}):
		var c: Dictionary = PL.M[fi.S.step_clips[d]]
		res["stride_" + d] = {"anim_m": snappedf(fi.anim_stride(c), .01), "video_m": snappedf(Vector2(c.stride[0], c.stride[1]).length(), .01), "dur": c.dur,
			"max_no_slide_mps": snappedf(fi.anim_stride(c) * 1.6 / c.dur, .01)}
	print("SLIDE_TEST ", JSON.stringify(res))
	for d in (["fwd", "back"] if fi.S.has("step_clips") else []):
		var c: Dictionary = PL.M[fi.S.step_clips[d]]
		for i in 13:
			fi.apply_pose(PL.sample(c, c.dur * i / 12.0, fi.stance))
			var a := fi.to_local(fi.limb("lf"))
			var b := fi.to_local(fi.limb("rf"))
			print("FEET %s %2d  lf y=%.3f z=%+.3f   rf y=%.3f z=%+.3f   hipY=%.3f" % [d, i, a.y, a.z, b.y, b.z, fi.j.hip.position.y])
	get_tree().quit()

func run_shots() -> void:
	var dir: String = args.shots
	DirAccess.make_dir_recursive_absolute(dir)
	vs_cpu = true
	lvl = 2
	start_match(args.get("p1", "mma"), args.get("p2", "mma"))
	cpu[0] = FightCPU.new(f[0], 2)
	f[0].is_cpu = true
	var times := [1.0, 3.5, 6.0, 9.0, 12.0, 16.0, 20.0, 25.0]
	var t0 := now
	for i in times.size():
		while now - t0 < times[i]:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join("shot_%02d.png" % i))
		print("SHOT ", i, " t=", snappedf(now - t0, .1), " states=", f[0].state, "/", f[1].state, " hp=", roundi(f[0].hp), "/", roundi(f[1].hp))
	get_tree().quit()


# Report the closest point to a standing target for each active strike.
func strike_test() -> void:
	mode = "test"
	seed(7)
	var failed := 0
	for style in PL.SKEYS:
		set_fighters(style, "mma")
		await get_tree().process_frame
		var fi: Fighter = f[0]
		var target: Fighter = f[1]
		fi.yaw = 0
		target.yaw = PI
		target.pos = Vector3(0,0,.98)
		target.apply_pose(target.stance)
		for slot in fi.S.moves:
			var moves = fi.S.moves[slot]
			for key in (moves if moves is Array else [moves]):
				var c: Dictionary = PL.M[key]
				for h in c.hits:
					var best := 100.0
					var point := Vector3.ZERO
					var time := 0.0
					for i in range(ceili(c.dur*60)+1):
						var t := i/60.0
						if t<h.t or t>h.t+h.d: continue
						var p := PL.sample(c,t,fi.stance)
						fi.pos = Vector3(0,0,p.f * fi.approach_scale(key,target.pos.z))
						fi.apply_pose(p)
						var v := fi.limb(h.limb)
						var dist := target.body_dist(v)
						if dist<best:
							best = dist
							point = v
							time = t
					if best >= h.r: failed += 1
					print("STRIKE ",style," ",key," ",h.limb," ",point.snapped(Vector3.ONE*.01)," ",snappedf(time,.001)," margin ",snappedf(h.r-best,.01))
		# Check the actual input buffer, movement, pose transitions and damage.
		reset_positions()
		fi.pos.x = -.49
		target.pos.x = .49
		for i in 20:
			now += 1.0/60
			_step_fighters(1.0/60)
		on_action(0,"tech")
		var tech: Dictionary = PL.M[fi.S.moves.tech]
		for i in range(ceili(tech.dur*60/fi.S.spd)+18):
			now += 1.0/60
			_step_fighters(1.0/60)
		print("TECH_TEST ", style, " ", tech.name, " combo=",fi.combo," expected=",tech.hits.size()," state=",fi.state)
		if fi.combo != tech.hits.size() or fi.state != "idle":
			failed += 1
	print("STRIKE_FAILURES ",failed)
	get_tree().quit(1 if failed else 0)
