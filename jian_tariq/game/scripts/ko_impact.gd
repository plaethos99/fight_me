class_name KOImpact
extends Node3D
# The moment a falling body meets the ground: a deep thump, and for a knockout a wave rolling out over the floor,
# dust and a shaken camera. It only watches the fighters and never changes them, so an online match plays the same with it.

const LANDS := {"sweep": .46, "high": .52, "drop": .57, "mid": .62}     # seconds into each recorded fall when the back lands
const REACH := 3.2             # how far the wave runs, in metres
const LASTS := .95
const SAND := Color(.85, .78, .66)

var arena: Node3D
var waves := 0                 # knockouts and plain falls landed so far (for the tests)
var thumps := 0
var _armed := [true, true]
var _t := 9.0
var _warm := 5
var _ground: MeshInstance3D
var _wall: MeshInstance3D
var _dust: CPUParticles3D
var _grit: CPUParticles3D
var _boom: AudioStreamPlayer
var _thud: AudioStreamPlayer

const NOISE := """
float grain(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float cloud(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(i), grain(i + vec2(1, 0)), f.x), mix(grain(i + vec2(0, 1)), grain(i + vec2(1, 1)), f.x), f.y);
}
"""
const GROUND := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform float front = 0.0;
uniform float power = 0.0;
uniform vec3 sand : source_color;
varying vec2 flat_at;
""" + NOISE + """
void vertex() { flat_at = VERTEX.xz; }
void fragment() {
	float d = length(flat_at);
	vec2 way = flat_at / max(d, .001);
	float wide = .10 + front * .07;
	float rough = cloud(way * 9.0 + front) * .12 + cloud(way * 31.0) * .05;
	float x = d + rough - front;
	float crest = exp(-x * x / (wide * wide));
	float wake = smoothstep(-1.2, 0.0, x) * (1.0 - smoothstep(-.05, .05, x)) * cloud(vec2(atan(way.y, way.x) * 22.0, d * 3.0));
	ALBEDO = sand * (.75 + crest * .5);
	ALPHA = clamp(crest * .8 + wake * .4, 0.0, 1.0) * power;
}
"""
const WALL := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float power = 0.0;
uniform float clock = 0.0;
uniform vec3 sand : source_color;
""" + NOISE + """
void fragment() {
	float up = 1.0 - UV.y * 2.0;       // the side of a cylinder uses the upper half of the picture
	float body = cloud(vec2(UV.x * 46.0, up * 2.2 - clock * 2.0)) * .6 + cloud(vec2(UV.x * 120.0, up * 5.0 - clock * 3.0)) * .4;
	ALBEDO = sand * (1.0 - up * .35);
	ALPHA = smoothstep(up * .85, up * .85 + .4, body) * pow(1.0 - up, 1.3) * power * .85;
}
"""
const PUFF := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
varying vec2 own;
""" + NOISE + """
void vertex() {
	own = vec2(float(INSTANCE_ID) * 7.3, float(INSTANCE_ID) * 3.1);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - .5) * 2.0;
	ALBEDO = COLOR.rgb;
	float smoke = cloud(UV * 3.0 + own) * .6 + cloud(UV * 7.0 + own) * .4;
	ALPHA = smoothstep(r * .9, r * .9 + .5, smoke + .15) * smoothstep(1.0, .7, r) * COLOR.a;
}
"""

func _ready() -> void:
	arena = get_parent()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (REACH + .6) * 2.0
	_ground = _piece(plane, GROUND)
	_ground.layers = 2              # the wet ground's own layer: the puddle mirrors look past it
	_ground.position.y = .02
	_ground.material_override.render_priority = -1      # flat on the floor, so spray, dust and rain come after it
	var tube := CylinderMesh.new()
	tube.top_radius = 1.04
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.cap_top = false
	tube.cap_bottom = false
	tube.radial_segments = 72
	tube.rings = 1
	_wall = _piece(tube, WALL)
	_dust = _spray(44, .55, 1.5, Color(.62, .56, .47, .42), Vector2(.9, 2.6), 2.2, -.25)
	_grit = _spray(70, .045, .8, Color(1.25, 1.1, .85, .9), Vector2(1.6, 4.2), .6, -8.0)
	_boom = _player(_thump(1.0), 1.0)
	_thud = _player(_thump(.55), -8.0)
	for p in [_dust, _grit]:
		p.scale = Vector3.ONE * .002      # see _process: drawn too small to notice
		p.restart()

func _piece(mesh: Mesh, code: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := Shader.new()
	s.code = code
	var mat := ShaderMaterial.new()
	mat.shader = s
	mat.set_shader_parameter("sand", SAND)
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _spray(n: int, size: float, life: float, col: Color, speed: Vector2, drag: float, pull: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var s := Shader.new()
	s.code = PUFF
	var mat := ShaderMaterial.new()
	mat.shader = s
	q.material = mat
	p.mesh = q
	p.amount = n
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(.5, .03, .3)
	p.direction = Vector3.UP
	p.spread = 82.0
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.damping_min = drag
	p.damping_max = drag * 1.6
	p.gravity = Vector3(0, pull, 0)
	p.scale_amount_min = .5
	p.scale_amount_max = 1.3
	var grow := Curve.new()
	grow.max_value = 2.0
	grow.add_point(Vector2(0, .5))
	grow.add_point(Vector2(1, 1.9 if size > .2 else .5))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, col)
	fade.set_color(1, Color(col, 0.0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _player(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume
	add_child(p)
	return p

# The first game's slam, remade: a tone dropping from 90 to 25 Hz under a dull burst and a short slap.
static func _thump(weight: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * .75)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var low := 0.0
	var mid := 0.0
	var top := 0.0
	for i in n:
		var t := float(i) / rate
		phase += TAU * maxf(25.0, 90.0 * pow(25.0 / 90.0, t / .5)) / rate
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * .08
		mid += (white - mid) * .35
		var slap := mid - low
		out[i] = (sin(phase) + .35 * sin(phase * 2.0)) * exp(-t * 7.0) * weight + low * 3.2 * exp(-t * 11.0) + slap * .8 * exp(-t * 45.0)
		out[i] *= minf(1.0, t / .003)
		top = maxf(top, absf(out[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(out[i] / top * 31000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w

# Called once a frame while a fight runs. Online play may rewind a few ticks and run them again, so a landing
# is only made ready again once the fighter is clearly out of that fall.
func watch() -> void:
	for i in 2:
		var f: Fighter = arena.p1 if i == 0 else arena.p2
		if f == null or f.motion == null:
			continue
		var how: String = f.motion.fall
		var at: float = LANDS.get(how, .55)
		if how == "" or f.motion.fall_time < at - .25:
			_armed[i] = true
		elif _armed[i] and f.motion.fall_time >= at:
			_armed[i] = false
			land(f)

func land(f: Fighter) -> void:
	thumps += 1
	if f.health > 0.0:             # floored but not beaten: only the thud
		_thud.play()
		arena._cam_shake = maxf(arena._cam_shake, .07)
		return
	waves += 1
	var at := f.to_global((f._joint("hip") + f._joint("head")) * .5)
	global_position = Vector3(at.x, 0.0, at.z)
	_boom.play()
	arena._cam_shake = .42
	_t = 0.0
	for p in [_dust, _grit]:
		p.visible = true
		p.scale = Vector3.ONE
		p.restart()

func clear() -> void:
	_t = LASTS
	_armed = [true, true]
	for p in [_dust, _grit]:
		p.visible = false
		p.emitting = false

func _process(dt: float) -> void:
	if _warm > 0:                  # drawn unseen at the start, so the first knockout does not stutter
		_warm -= 1
		_show(0.0, 0.0)
		if _warm == 0:
			_t = LASTS
			for p in [_dust, _grit]:
				p.visible = false
				p.emitting = false
				p.scale = Vector3.ONE
		return
	if _t >= LASTS:
		_ground.visible = false
		_wall.visible = false
		return
	_t += dt
	_show(minf(1.0, _t / LASTS), 1.0 - pow(minf(1.0, _t / LASTS), 1.8))

func _show(u: float, power: float) -> void:
	var front := lerpf(.4, REACH, 1.0 - pow(1.0 - u, 2.4))
	_ground.visible = true
	_wall.visible = true
	_ground.material_override.set_shader_parameter("front", front)
	_ground.material_override.set_shader_parameter("power", power)
	_wall.material_override.set_shader_parameter("power", power)
	_wall.material_override.set_shader_parameter("clock", _t if _t < LASTS else 0.0)
	var high := .12 + .34 * sin(PI * minf(1.0, u * 1.15 + .12))
	_wall.scale = Vector3(front, high, front)
	_wall.position.y = high * .5
