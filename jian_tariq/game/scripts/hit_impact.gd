class_name HitImpact
extends Node3D
# What makes a strike feel good: a swoosh behind the leg or fist, and where it lands a burst, flying drops, a smack and
# a camera punch. Stronger strikes get more of everything and kicks more than punches. It also counts combos for the
# screen. It only watches the fighters and never changes them.

const HOLD := .17              # how long the swoosh hangs behind the limb
const AGAIN := .32             # online play may run a landing twice after a rewind; show it once
const CHAIN := 1.5             # seconds to land the next hit of a combo
const BLUE := Color(.40, .74, 1.0)

var arena: Node3D
var landed := 0                # for the tests
var punch := 0.0
var _clock := 0.0
var combo := [0, 0]
var _chain := [-9.0, -9.0]
var _last := [{}, {}]          # when each move last landed
var _swung := ["", ""]
var _paths := [[], []]
var _ribbons: Array[MeshInstance3D] = []
var _bursts: Array[Dictionary] = []
var _next := 0
var _drops: CPUParticles3D
var _dust: CPUParticles3D
var _voices := {}
var _warm := 5

const BURST := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float age = 0.0;        // 0 at contact, 1 when gone
uniform float power = 1.0;
uniform float seed = 0.0;
uniform vec3 tint : source_color;
""" + KOImpact.NOISE + """
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_MATRIX[3].z += .32;             // in front of the body it hits
}
void fragment() {
	vec2 p = (UV - .5) * 2.0;
	float r = length(p), a = atan(p.y, p.x);
	float fade = 1.0 - age;
	float core = exp(-r * r * (70.0 + age * 300.0)) * fade * fade * fade * 2.4;
	float n = floor((a + PI) * 5.2 + seed);                       // uneven rays
	float spot = fract((a + PI) * 5.2 + seed) - .5;
	float reach = .22 + .72 * pow(grain(vec2(n, seed)), 1.6);
	float thin = mix(.42, .04, clamp(r / reach, 0.0, 1.0));
	float ray = smoothstep(thin, 0.0, abs(spot)) * smoothstep(reach, reach * .35, r) * smoothstep(age * .9 - .12, age * .9 + .10, r);
	float at = .10 + .52 * (1.0 - pow(1.0 - age, 3.0)) + .05 * (cloud(vec2(a * 2.0 + seed, age * 2.0)) - .5);
	float wide = .030 * fade + .005;
	float ring = exp(-pow((r - at) / wide, 2.0)) * smoothstep(.25, .75, cloud(vec2(a * 2.5, seed)));
	vec3 hot = mix(tint, vec3(1.0), .75);
	vec3 c = hot * core + mix(tint, vec3(1.0), .35) * ray * fade * 1.5 + mix(tint, vec3(1.0), .25) * ring * fade * fade * .9;
	ALBEDO = c * power * (1.0 - smoothstep(.9, 1.0, r));
}
"""
const DROP := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() {                 // a streak along its own flight, always facing the camera
	vec3 along = MODEL_MATRIX[1].xyz;
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz)) * length(along);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(along, 0.0), vec4(0.0, 0.0, 1.0, 0.0), MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = abs(UV - .5) * 2.0;
	ALBEDO = COLOR.rgb * COLOR.a * pow(max(0.0, 1.0 - p.x), 1.5) * (1.0 - p.y);
}
"""
const SWOOSH := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {               // UV.x along the path (1 = newest), UV.y across it (1 = toe)
	float edge = pow(UV.y, 3.0) * 1.7 + pow(UV.y, .8) * .34;
	float lines = .7 + .3 * sin(UV.y * 34.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), pow(UV.y, 6.0) * UV.x * .6) * edge * lines * pow(UV.x, 1.5) * COLOR.a * smoothstep(1.0, .97, UV.y);
}
"""

func _ready() -> void:
	arena = get_parent()
	for i in 3:
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var m := _piece(q, BURST)
		m.custom_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0)
		_bursts.append({"node": m, "t": 9.0, "life": .3})
	for i in 2:
		var m := _piece(ImmediateMesh.new(), SWOOSH)
		_ribbons.append(m)
	_drops = _spray(DROP, Vector2(.022, .17), 46, .5, 1.0, -7.5)
	_drops.particle_flag_align_y = true
	_dust = _spray(KOImpact.PUFF, Vector2(.30, .30), 12, .7, 2.6, .3)
	_voices = {"punch": _voice(_slap(false), -5.0), "cross": _voice(_slap(true), -2.0), "kick": _voice(_smack(false), -3.0), "heavy": _voice(_smack(true), 0.0), "block": _voice(_guard(), -7.0), "whoosh": _voice(_whoosh(), -13.0)}

func _shaded(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var mat := ShaderMaterial.new()
	mat.shader = s
	return mat

func _piece(mesh: Mesh, code: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _shaded(code)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m

func _spray(code: String, size: Vector2, n: int, life: float, drag: float, pull: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = size
	q.material = _shaded(code)
	p.mesh = q
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = .06
	p.damping_min = drag
	p.damping_max = drag * 1.6
	p.gravity = Vector3(0, pull, 0)
	p.lifetime_randomness = .5
	p.scale_amount_min = .5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

# The limb doing the work right now. The jab-cross and the reverse punch open with a fist and bring the leg after it.
static func limb_of(f: Fighter) -> String:
	var limb := String(f._get_move(f.active_move_id).get("limb", "r_hand"))
	var legs: Array = Fighter.LEG_ACTIONS.get(f.active_move_id, [])
	if not limb.ends_with("hand") and not legs.is_empty() and f.move_time < float(legs[0][0]):
		return "l_hand" if f._joint("l_hand").z > f._joint("r_hand").z else "r_hand"
	return limb

static func is_kick(f: Fighter) -> bool:
	return f.active_move_id != "" and not limb_of(f).ends_with("hand")

# True for a landing that is new, not one replayed after an online rewind.
func land(att: Fighter, foe: Fighter, dmg: float, blocked: bool, at: Vector3, tint: Color, signature: bool) -> bool:
	var who := 0 if att == arena.p1 else 1
	if _clock - float(_last[who].get(att.active_move_id, -9.0)) < AGAIN:
		return false
	_last[who][att.active_move_id] = _clock
	landed += 1
	_count(who, blocked)
	var kick := is_kick(att)
	var power := .45 if blocked else clampf(dmg / 17.0, .65, 1.35)
	if not blocked and (signature or foe.health <= 0.0):
		power = 1.5
	if not kick:                   # a fist is quicker and smaller than a leg
		power *= .72
	var col := BLUE if blocked else tint
	var away := Vector3(foe.global_position.x - att.global_position.x, 0, foe.global_position.z - att.global_position.z).normalized()
	at = _on_body(att, foe, at, away)
	_burst(at, col, .75 + power * .85, .20 + power * .10, power)
	if power >= (1.2 if kick else 1.0):
		_burst(at, Color(1.0, .62, .25), 1.5 + power * .7, .42, .55)
	_throw(_drops, at, (away + Vector3(0, .55, 0)).normalized(), 58.0, Vector2(1.6, 3.2 + power * 2.0), Color(col.lerp(Color.WHITE, .55) * 1.6, 1.0), 1.0 if kick else .7)
	if kick and not blocked:
		_throw(_dust, Vector3(at.x, .08, at.z) if at.y < .35 else at, (away + Vector3(0, .5, 0)).normalized(), 70.0, Vector2(.4, 1.5), Color(.66, .62, .56, .30))
	punch = maxf(punch, power if blocked else (1.6 if kick else .7) + power * 2.0)
	arena._cam_shake = maxf(arena._cam_shake, .04 if blocked else (.07 if kick else .04) + .09 * power)
	var sound := "block"
	if not blocked and kick:
		sound = "heavy" if power >= 1.15 else "kick"
	elif not blocked:
		sound = "cross" if power >= .75 else "punch"
	_voices[sound].pitch_scale = randf_range(.93, 1.05) * (1.0 + .035 * clampi(combo[who] - 1, 0, 7))      # each hit of a combo sounds a little higher
	_voices[sound].play()
	return true

# The rules count a hit a moment before the limb is fully out, so the burst goes on the body it is about to meet.
func _on_body(att: Fighter, foe: Fighter, at: Vector3, away: Vector3) -> Vector3:
	var front := foe.global_position - away * .17
	if not is_kick(att) and att._get_move(att.active_move_id).get("limb", "r_hand") != limb_of(att):
		at.y = clampf(att.to_global(att._joint(limb_of(att))).y, 1.05, 1.55)
		return Vector3(front.x, at.y, front.z)
	var band: Vector2 = {"low": Vector2(.22, .55), "mid": Vector2(.92, 1.25), "high": Vector2(1.30, 1.60), "overhead": Vector2(1.35, 1.65)}.get(String(att._get_move(att.active_move_id).get("hit_height", "mid")), Vector2(.92, 1.25))
	return Vector3(front.x, clampf(at.y, band.x, band.y), front.z)

# A combo is hits in a row, each soon after the last, with none blocked and none taken in between.
func _count(who: int, blocked: bool) -> void:
	if blocked:
		combo[who] = 0
		return
	combo[1 - who] = 0
	combo[who] = combo[who] + 1 if _clock - _chain[who] < CHAIN else 1
	_chain[who] = _clock
	if combo[who] >= 2 and arena.hud != null:
		arena.hud.show_combo(who, combo[who])

func _burst(at: Vector3, tint: Color, size: float, life: float, power: float) -> void:
	var b := _bursts[_next]
	_next = (_next + 1) % _bursts.size()
	b["t"] = 0.0
	b["life"] = life
	var m: MeshInstance3D = b["node"]
	m.global_position = at
	m.scale = Vector3.ONE * size
	m.visible = true
	var mat: ShaderMaterial = m.material_override
	mat.set_shader_parameter("tint", Color(tint, 1.0))
	mat.set_shader_parameter("power", minf(power, 1.25))
	mat.set_shader_parameter("seed", float(randi() % 97))
	mat.set_shader_parameter("age", 0.0)

func _throw(p: CPUParticles3D, at: Vector3, way: Vector3, spread: float, speed: Vector2, col: Color, size := 1.0) -> void:
	p.global_position = at
	p.scale = Vector3.ONE
	p.direction = way
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.scale_amount_min = .5 * size
	p.scale_amount_max = 1.2 * size
	var fade := Gradient.new()
	fade.set_color(0, col)
	fade.set_color(1, Color(col, 0.0))
	p.color_ramp = fade
	p.visible = true
	p.restart()

# Once a frame while a fight runs: follow each striking leg or fist.
func watch() -> void:
	for i in 2:
		var f: Fighter = arena.p1 if i == 0 else arena.p2
		if f == null or f._skel == null:
			continue
		if f.active_move_id == "":
			_swung[i] = ""
			continue
		var m: Dictionary = f._get_move(f.active_move_id)
		if f.move_time < float(m.get("hit_start", .12)) - .20 or f.move_time > float(m.get("hit_end", .35)) + .05:
			continue
		var tint: Color = Color(1.0, .88, .25) if f._sig_moves.has(f.active_move_id) else StanceData.STANCE_COLORS[int(m.get("stance", f.stance))]
		var limb := limb_of(f)
		var fist := limb.ends_with("hand")
		if _swung[i] != f.active_move_id + limb:
			_swung[i] = f.active_move_id + limb
			_paths[i] = []
			_voices["whoosh"].pitch_scale = randf_range(.9, 1.12) * (1.45 if fist else 1.0)
			_voices["whoosh"].volume_db = -18.0 if fist else -13.0
			_voices["whoosh"].play()
		var toe: Vector3
		var inner: Vector3
		var knee := f.to_global(f._joint(limb.left(2) + "shin"))
		if limb.ends_with("hand"):
			var wrist := f.to_global(f._joint(limb))
			var elbow := f.to_global(f._joint(limb.left(2) + "forearm"))
			toe = wrist + (wrist - elbow) * .30
			inner = wrist.lerp(elbow, .25)
		elif limb.ends_with("foot"):
			var ankle := f.to_global(f._joint(limb))
			toe = ankle + (ankle - knee) * .22
			inner = ankle.lerp(knee, .55)
		else:
			toe = knee
			inner = knee.lerp(f.to_global(f._joint(limb.left(2) + "thigh")), .5)
		var path: Array = _paths[i]
		var now := [toe, inner, _clock, tint]
		if path.size() >= 2 and path[-2][0].distance_to(toe) < .035:
			path[-1] = now         # the swoosh always ends at the foot
		else:
			path.append(now)

func clear() -> void:
	punch = 0.0
	_paths = [[], []]
	_swung = ["", ""]
	_last = [{}, {}]
	combo = [0, 0]
	_chain = [-9.0, -9.0]
	if arena.hud != null:
		arena.hud.hide_combo()
	for m in _ribbons:
		m.visible = false
	for b in _bursts:
		b["t"] = 9.0
		b["node"].visible = false
	for p in [_drops, _dust]:
		p.visible = false
		p.emitting = false

func _process(dt: float) -> void:
	_clock += dt
	if _warm > 0:                  # drawn too small to notice at the start, so the first kick does not stutter
		_prepare()
		return
	for b in _bursts:
		if b["t"] < b["life"]:
			b["t"] += dt
			b["node"].material_override.set_shader_parameter("age", minf(1.0, b["t"] / b["life"]))
			b["node"].visible = b["t"] < b["life"]
	for i in 2:
		_draw_path(i)
	if punch > 0.0:
		punch = maxf(0.0, punch - dt * (4.0 + punch * 7.0))
		if arena.story == null or not arena.story.is_scene():
			arena.cam.fov = 38.0 - punch

func _prepare() -> void:
	_warm -= 1
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null or _warm == 0:
		clear()
		return
	var spot := eye.global_position - eye.global_basis.z * 4.0
	for b in _bursts:
		b["node"].global_position = spot
		b["node"].scale = Vector3.ONE * .002
		b["node"].visible = true
	for p in [_drops, _dust]:
		if not p.visible or _warm == 4:
			_throw(p, spot, Vector3.UP, 90.0, Vector2(.1, .2), Color(.1, .1, .1, .1))
			p.scale = Vector3.ONE * .002
	for i in 2:
		_paths[i] = [[spot, spot + Vector3(0, .002, 0), _clock, Color.BLACK], [spot + Vector3(.002, 0, 0), spot + Vector3(.002, .002, 0), _clock, Color.BLACK]]
		_draw_path(i)

func _draw_path(i: int) -> void:
	var path: Array = _paths[i]
	while not path.is_empty() and _clock - path[0][2] > HOLD:
		path.remove_at(0)
	var m := _ribbons[i]
	var mesh: ImmediateMesh = m.mesh
	mesh.clear_surfaces()
	m.visible = path.size() >= 2
	if path.size() < 2:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var last := path.size() - 1
	var gone := clampf(1.0 - (_clock - path[last][2]) / .09, 0.0, 1.0)      # the leg has moved on: fade all of it
	for j in last:
		var a: Array = path[maxi(0, j - 1)]
		var b: Array = path[j]
		var c: Array = path[j + 1]
		var d: Array = path[mini(last, j + 2)]
		for s in 5 if j == last - 1 else 4:
			var k := s / 4.0
			var young := clampf(1.0 - (_clock - lerpf(b[2], c[2], k)) / HOLD, 0.0, 1.0)
			var col := Color(b[3], gone)
			mesh.surface_set_color(col)
			mesh.surface_set_uv(Vector2(young, 1.0))
			mesh.surface_add_vertex(b[0].cubic_interpolate(c[0], a[0], d[0], k))
			mesh.surface_set_color(col)
			mesh.surface_set_uv(Vector2(young, 0.0))
			mesh.surface_add_vertex(b[1].cubic_interpolate(c[1], a[1], d[1], k))
	mesh.surface_end()

# --- sound, remade from the first game's recipes ---------------------------------

func _voice(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume
	p.max_polyphony = 3
	add_child(p)
	return p

static func _wav(out: PackedFloat32Array) -> AudioStreamWAV:
	var top := .001
	for x in out:
		top = maxf(top, absf(x))
	var data := PackedByteArray()
	data.resize(out.size() * 2)
	for i in out.size():
		data.encode_s16(i * 2, int(out[i] / top * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = data
	return w

static func _smack(heavy: bool) -> AudioStreamWAV:
	var long := .30 if heavy else .20
	var out := PackedFloat32Array()
	out.resize(int(22050 * (long + .12)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var phase := 0.0
	var deep := 0.0
	var low := 0.0
	var mid := 0.0
	for i in out.size():
		var t := i / 22050.0
		phase += TAU * maxf(40.0, 150.0 * pow(40.0 / 150.0, t / long)) / 22050.0
		deep += TAU * maxf(30.0, 90.0 * pow(30.0 / 90.0, t / .35)) / 22050.0
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * .11
		mid += (white - mid) * .42
		out[i] = sin(phase) * .9 * exp(-t * 4.6 / long) + (mid - low) * 1.5 * exp(-t * 58.0) + low * 1.5 * exp(-t * 32.0)
		if heavy:
			out[i] += sin(deep) * .65 * exp(-t * 12.0) + white * .5 * exp(-t * 160.0)
		out[i] = tanh(out[i] * 1.3) * minf(1.0, t / .0015) * minf(1.0, (out.size() - i) / 400.0)
	return _wav(out)

# A fist: a short bright slap over a small, quick body thud. The heavier one goes lower.
static func _slap(heavy: bool) -> AudioStreamWAV:
	var long := .17 if heavy else .11
	var out := PackedFloat32Array()
	out.resize(int(22050 * (long + .08)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var phase := 0.0
	var low := 0.0
	var mid := 0.0
	var top := 165.0 if heavy else 215.0
	for i in out.size():
		var t := i / 22050.0
		phase += TAU * maxf(60.0, top * pow(60.0 / top, t / long)) / 22050.0
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * .16
		mid += (white - mid) * .55
		out[i] = sin(phase) * .7 * exp(-t * 5.0 / long) + (mid - low) * 2.0 * exp(-t * (62.0 if heavy else 85.0)) + low * 1.1 * exp(-t * 45.0)
		out[i] = tanh(out[i] * 1.3) * minf(1.0, t / .001) * minf(1.0, (out.size() - i) / 300.0)
	return _wav(out)

static func _guard() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(3300)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var phase := 0.0
	var low := 0.0
	for i in out.size():
		var t := i / 22050.0
		phase += TAU * lerpf(220.0, 120.0, minf(1.0, t / .08)) / 22050.0
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * .5
		out[i] = (sin(phase) * .6 * exp(-t * 34.0) + (white - low) * .5 * exp(-t * 75.0)) * minf(1.0, t / .0015)
	return _wav(out)

static func _whoosh() -> AudioStreamWAV:
	var out := PackedFloat32Array()
	out.resize(5300)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var lo := 0.0
	var band := 0.0
	for i in out.size():
		var u := i / 5300.0
		var f := 2.0 * sin(PI * lerpf(420.0, 2000.0, u * u) / 22050.0)      # a band of noise that rises
		lo += f * band
		band += f * (rng.randf_range(-1.0, 1.0) - lo - .7 * band)
		out[i] = band * pow(sin(PI * u), 1.6)
	return _wav(out)
