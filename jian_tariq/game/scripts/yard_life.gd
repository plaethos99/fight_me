class_name YardLife
extends Node3D
# The small things that make the dockyard breathe: warm breath in the cold, gulls on the barriers, moths at a lamp, steam from
# a drain, paper in the wind, water thrown up by the fighters' feet, and the harbour's own sounds. Only pictures and sound.

const DIR := "res://assets/crowd/"
const DRAIN := Vector3(-3.0, 0, -7.4)
const LAMP := Vector3(6.75, 2.85, -5.85)
const PERCH := [Vector3(-2.15, .82, -9.4), Vector3(-.55, .82, -9.42), Vector3(-.05, .82, -9.4), Vector3(1.55, .82, -9.42)]
const BREATHS := 22
const SPLASHES := 14

var arena
var yard: Dockyard
var crowd: Crowd
var steps := 0                      # for the tests
var gulls_up := false
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _breath: MultiMesh
var _mats: Array[ShaderMaterial] = []
var _splash: MultiMesh
var _next := 0
var _drops: CPUParticles3D
var _feet := {}
var _gulls: Array[Dictionary] = []
var _papers: Array[Dictionary] = []
var _sounds := {}
var _horn_in := 11.0
var _cry_in := 5.0

func _init(owner_arena, dock: Dockyard, watchers: Crowd) -> void:
	arena = owner_arena
	yard = dock
	crowd = watchers
	name = "YardLife"
	_rng.seed = 411

func _ready() -> void:
	_build_breath()
	_build_steam()
	_build_moths()
	_build_gulls()
	_build_paper()
	_build_splash()
	for n in ["water", "foghorn", "gull"]:
		var p := AudioStreamPlayer.new()
		p.stream = load(DIR + n + ".wav")
		p.volume_db = {"water": -27.0, "foghorn": -22.0, "gull": -24.0}[n]
		add_child(p)
		_sounds[n] = p
	_sounds["water"].stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	_sounds["water"].stream.loop_end = int(_sounds["water"].stream.get_length() * _sounds["water"].stream.mix_rate)
	_sounds["water"].play()

func _shaded(code: String) -> ShaderMaterial:
	var m := yard._shader_mat(code)
	m.set_shader_parameter("noise", yard._noise_tex)
	_mats.append(m)
	return m

func _many(mesh: Mesh, mat: Material, n: int, colors := true) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = colors
	mm.mesh = mesh
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -9, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.layers = Dockyard.RAIN_LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-12, -1, -14), Vector3(24, 10, 20))
	add_child(mi)
	return mm

func _build_breath() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_breath = _many(q, _shaded("""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform, cull_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
varying float age; varying float seed;
void vertex() {                             // custom: seed, breaths a second, way it blows, how thick
	seed = INSTANCE_CUSTOM.x;
	age = fract(clock * INSTANCE_CUSTOM.y + seed * 7.0) / .55;
	float a = INSTANCE_CUSTOM.z;
	vec3 at = MODEL_MATRIX[3].xyz + vec3(sin(a), 0.0, cos(a)) * (.05 + .24 * sqrt(age)) + vec3(-.05 * age, .09 * age * age, 0.0);
	float size = age > 1.0 ? 0.0 : .06 + .26 * sqrt(age);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(VERTEX.xy * size, 0.0);
	seed += INSTANCE_CUSTOM.w * 0.0;
	COLOR.a = INSTANCE_CUSTOM.w;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(noise, UV * .34 + vec2(seed * 3.1, seed * 5.3 - clock * .05)).r * .6 + texture(noise, UV * .9 + seed).g * .4;
	float a = smoothstep(1.0, .0, length(p) + (n - .5) * .7) * smoothstep(0.0, .10, age) * pow(max(1.0 - age, 0.0), 1.4);
	ALBEDO = vec3(.62, .68, .78); ALPHA = a * COLOR.a;
}"""), BREATHS)

func _build_steam() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(1.7, 3.0)
	q.center_offset = Vector3(0, 1.45, 0)
	var m := yard._mesh(q, DRAIN, _shaded("""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
void fragment() {
	float up = 1.0 - UV.y;
	float x = (UV.x - .5) * 2.0 + up * up * .55 + (texture(noise, vec2(.3, up * .25 - clock * .06)).r - .5) * up * 1.1;
	float body = smoothstep(.16 + up * .55, .0, abs(x));
	float n = texture(noise, vec2(x * .22, up * .32 - clock * .10)).r * .6 + texture(noise, vec2(x * .5 + .4, up * .8 - clock * .21)).g * .4;
	ALBEDO = mix(vec3(.60, .52, .42), vec3(.36, .42, .52), up);
	ALPHA = body * smoothstep(.34, .72, n) * smoothstep(0.0, .06, up) * pow(1.0 - up, 1.2) * .55;
}"""), self)
	m.layers = Dockyard.RAIN_LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_moths() -> void:
	var q := QuadMesh.new()
	q.size = Vector2(.05, .035)
	var mm := _many(q, _shaded("""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
varying float lit;
void vertex() {
	float s = INSTANCE_CUSTOM.x * 40.0; float t = clock * (1.1 + INSTANCE_CUSTOM.y);
	vec3 o = vec3(sin(t * 2.3 + s) + .5 * sin(t * 5.1 + s * 2.0), .8 * sin(t * 3.1 + s * 3.0) + .4 * cos(t * 6.3 + s), cos(t * 1.9 + s * 1.7)) * (.13 + .30 * INSTANCE_CUSTOM.z);
	lit = 1.0 / (1.0 + dot(o, o) * 9.0);
	float flap = abs(sin(clock * 34.0 + s));
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + o, 1.0)).xyz + vec3(VERTEX.x * mix(.25, 1.0, flap), VERTEX.y, 0.0);
}
void fragment() { vec2 p = abs(UV * 2.0 - 1.0); ALBEDO = vec3(1.0, .82, .55) * 1.3 * lit; ALPHA = smoothstep(.1, 0.0, p.y - (1.0 - pow(p.x - .5, 2.0) * 3.0) * .7) * .9; }"""), 11)
	for i in 11:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, LAMP))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), 0))

# --- gulls ---------------------------------------------------------------------

func _build_gulls() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# a body of rings from tail to beak: how far along, height, half width, half height, shade
	var rows := [[-.24, .115, .004, .004, .15], [-.17, .12, .035, .016, .2], [-.08, .125, .055, .045, .75], [.02, .13, .062, .060, .95], [.10, .145, .048, .052, 1.0], [.145, .185, .032, .034, 1.0], [.18, .20, .033, .032, 1.0], [.215, .197, .014, .013, .6], [.26, .188, .003, .004, .5]]
	var ring := func(r: Array, k: int) -> Vector3: return Vector3(cos(TAU * k / 8.0) * r[2], r[1] + sin(TAU * k / 8.0) * r[3], r[0])
	for i in rows.size() - 1:
		for k in 8:
			var q := [ring.call(rows[i], k), ring.call(rows[i + 1], k), ring.call(rows[i + 1], k + 1), ring.call(rows[i], k + 1)]
			for v in [0, 1, 2, 0, 2, 3]:
				var sh: float = rows[i + (1 if v in [1, 2] else 0)][4]
				st.set_color(Color(0, sh, 0))
				st.set_uv(Vector2.ZERO)
				st.add_vertex(q[v])
	for s in [-1.0, 1.0]:                           # wings: red marks how far out along the wing
		var w := [[0.0, .10, -.10, .55], [.24, .13, -.06, .5], [.56, .02, -.10, .08]]
		for i in 2:
			var a: Array = w[i]
			var b: Array = w[i + 1]
			for v in [a.slice(0, 2) + [a[3]], b.slice(0, 2) + [b[3]], [b[0], b[2], b[3]], a.slice(0, 2) + [a[3]], [b[0], b[2], b[3]], [a[0], a[2], a[3]]]:
				st.set_color(Color(clampf(v[0] / .56, 0, 1), v[2], 1.0))
				st.set_uv(Vector2(s, 1))
				st.add_vertex(Vector3(s * (.04 + v[0]), .155, v[1]))
		for v in [Vector3(s * .02, .09, .0), Vector3(s * .026, .0, .01), Vector3(s * .014, .0, .01)]:
			st.set_color(Color(0, .4, 0))
			st.set_uv(Vector2.ZERO)
			st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	for i in PERCH.size():
		var m := _shaded("""
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
uniform float fly = 0.0;
uniform float seed = 0.0;
void vertex() {
	if (UV.y > .5) {                            // wings fold along the back, or beat
		float out_ = COLOR.r; float beat = sin(clock * 13.0 + seed * 9.0 - out_ * 1.1);
		vec3 open = VERTEX + vec3(0.0, out_ * (.10 + .30 * beat), -out_ * .05); open.x *= 1.0 - .18 * out_ * abs(beat);
		vec3 shut = vec3(UV.x * (.052 - out_ * .035), .165 - out_ * .035 + VERTEX.z * .10, .02 + VERTEX.z * .55 - out_ * .26);
		VERTEX = mix(shut, open, fly);
	} else { VERTEX.x += step(.14, VERTEX.z) * .02 * sin(clock * .7 + seed * 20.0); }
}
void fragment() { ALBEDO = vec3(.62, .64, .66) * COLOR.g * (COLOR.b > .5 ? .62 : 1.0); ROUGHNESS = .7; EMISSION = ALBEDO * vec3(.07, .09, .12); }
""")
		m.set_shader_parameter("seed", i * .23)
		var g := yard._mesh(mesh, PERCH[i], m, self)
		g.layers = Crowd.LAYER
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.scale = Vector3.ONE * 1.25
		_gulls.append({"node": g, "mat": m, "t": -1.0, "yaw": [.7, -.5, 2.6, -1.1][i], "wait": i * .13})
	_settle()

func _settle() -> void:
	gulls_up = false
	for i in _gulls.size():
		var g: Dictionary = _gulls[i]
		g.t = -1.0
		g.node.visible = true
		g.node.position = PERCH[i]
		g.node.rotation = Vector3(0, g.yaw, 0)
		g.mat.set_shader_parameter("fly", 0.0)

func scare() -> void:
	if gulls_up:
		return
	gulls_up = true
	for g in _gulls:
		g.t = -float(g.wait)
	_sounds["gull"].play()

func _fly(dt: float) -> void:
	for i in _gulls.size():
		var g: Dictionary = _gulls[i]
		if not gulls_up or not g.node.visible:
			continue
		g.t += dt
		if g.t < 0.0:
			continue
		var t: float = g.t
		var side := -1.0 if i < 2 else 1.0
		var at := func(u: float) -> Vector3: return PERCH[i] + Vector3(side * (u * 1.1 + u * u * .35), 1.5 * u + .10 * u * u, -1.3 * u - .3 * u * u + .8 * sin(u * 1.2 + i))
		var dir: Vector3 = (at.call(t + .05) as Vector3) - (at.call(t) as Vector3)
		g.node.position = at.call(t)
		g.node.rotation = Vector3(-asin(clampf(dir.normalized().y, -1, 1)) * .7, atan2(dir.x, dir.z), -.25 * side)
		g.mat.set_shader_parameter("fly", smoothstep(0.0, .18, t))
		if t > 7.0:
			g.node.visible = false

# --- paper ---------------------------------------------------------------------

func _build_paper() -> void:
	for i in 2:
		var q := PlaneMesh.new()
		q.size = Vector2(.30, .21)
		q.subdivide_width = 5
		q.subdivide_depth = 4
		var m := _shaded("""
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
uniform float gust = 0.0;
void vertex() { VERTEX.y += (sin(VERTEX.x * 17.0 + clock * 9.0) * .018 + sin(VERTEX.z * 23.0 + VERTEX.x * 9.0 - clock * 7.0) * .014) * (.35 + gust); }
void fragment() {
	float rows_ = step(.45, fract(UV.y * 17.0)) * step(.25, texture(noise, vec2(UV.x * 2.3, floor(UV.y * 17.0) * .13)).r) * step(.06, UV.x) * step(UV.x, .94);
	float pic = step(.12, UV.x) * step(UV.x, .48) * step(.2, UV.y) * step(UV.y, .55);
	ALBEDO = mix(vec3(.46, .44, .38), vec3(.14), max(rows_ * .55, pic * .75)) * (.7 + .4 * texture(noise, UV).g); ROUGHNESS = .6;
}""")
		var n := yard._mesh(q, Vector3(-20, 0, 0), m, self)
		n.layers = Crowd.LAYER
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_papers.append({"node": n, "mat": m, "x": -8.0 - i * 9.0, "z": [-2.95, -6.1][i], "seed": i * 3.7, "roll": 0.0})

# Wind comes in gusts; the paper lies flat, slides, lifts and tumbles.
func wind(t: float) -> float:
	return smoothstep(.15, .95, sin(t * .43) * .6 + sin(t * .19 + 1.3) * .6)

func _blow(dt: float) -> void:
	for p in _papers:
		var g := wind(_clock + p.seed)
		p.x += dt * (.02 + 2.3 * g * g)
		if p.x > 9.5:
			p.x = -9.5 - _rng.randf() * 8.0
		var hop := g * absf(sin(p.x * 1.9 + p.seed))
		p.roll += dt * 5.5 * g * smoothstep(.02, .3, hop)
		if g < .05:
			p.roll = lerpf(p.roll, roundf(p.roll / PI) * PI, minf(1.0, dt * 4.0))
		p.node.position = Vector3(p.x, .03 + .55 * hop, p.z + .25 * sin(p.x * .9 + p.seed))
		p.node.rotation = Vector3(.5 * hop, p.x * .35 + p.seed, -p.roll)
		p.mat.set_shader_parameter("gust", g)

# --- water under the feet ---------------------------------------------------------

func _build_splash() -> void:
	var q := PlaneMesh.new()
	q.size = Vector2(1, 1)
	_splash = _many(q, _shaded("""
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
varying float age;
void vertex() { age = clamp((clock - INSTANCE_CUSTOM.x) / .75, 0.0, 1.0); VERTEX *= (.16 + .62 * sqrt(age)) * INSTANCE_CUSTOM.y; }
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float r = length(p); float n = texture(noise, vec2(atan(p.y, p.x) * .5, clock * .1)).r;
	float ring = exp(-pow((r - .82) * 13.0, 2.0)) + .5 * exp(-pow((r - .52) * 15.0, 2.0)) * smoothstep(.2, .5, age);
	ALBEDO = vec3(.52, .60, .70) * ring * (.45 + n) * pow(1.0 - age, 1.6) * .55;
}"""), SPLASHES)
	for i in SPLASHES:
		_splash.set_instance_custom_data(i, Color(-9, 1, 0, 0))
	_drops = CPUParticles3D.new()
	var d := QuadMesh.new()
	d.size = Vector2(.010, .045)
	d.material = yard._shader_mat("shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;\nvoid fragment() { vec2 p = UV * 2.0 - 1.0; ALBEDO = vec3(.60, .70, .82) * max(1.0 - dot(p, p), 0.0) * COLOR.a; }")
	_drops.mesh = d
	_drops.amount = 40
	_drops.use_fixed_seed = true        # its own luck, or it would use up numbers the computer opponent draws from
	_drops.seed = 9
	_drops.lifetime = .42
	_drops.emitting = false
	_drops.one_shot = true
	_drops.explosiveness = 1.0
	_drops.particle_flag_align_y = true
	_drops.direction = Vector3.UP
	_drops.spread = 62.0
	_drops.initial_velocity_min = .5
	_drops.initial_velocity_max = 1.7
	_drops.gravity = Vector3(0, -7.5, 0)
	_drops.layers = Dockyard.RAIN_LAYER
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drops)

func _tread() -> void:
	for f in [arena.p1, arena.p2]:
		for side in ["l_foot", "r_foot"]:
			var at: Vector3 = f.to_global(f._joint(side))
			var key := "%d%s" % [0 if f == arena.p1 else 1, side]
			var was: Dictionary = _feet.get(key, {"low": at.y, "up": false, "y": at.y, "at": at})
			was.low = minf(lerpf(was.low, at.y, .002), at.y)          # the height of a planted ankle
			if at.y > was.low + .055:
				was.up = true
				was.fall = maxf(float(was.get("fall", 0.0)) * .8, was.y - at.y)
			elif was.up and at.y < was.low + .022:
				was.up = false
				_step(Vector3(at.x, .012, at.z), clampf(.65 + float(was.get("fall", 0.0)) * 9.0, .65, 1.5))
				was.fall = 0.0
			was.y = at.y
			_feet[key] = was

func _step(at: Vector3, big: float) -> void:
	steps += 1
	_splash.set_instance_transform(_next, Transform3D(Basis.IDENTITY, at))
	_splash.set_instance_custom_data(_next, Color(_clock, big, 0, 0))
	_next = (_next + 1) % SPLASHES
	_drops.position = at
	_drops.scale_amount_max = big
	_drops.restart()

# --- per frame ---------------------------------------------------------------------

func reset() -> void:
	_settle()
	_feet.clear()

func _process(dt: float) -> void:
	dt = minf(dt, .05) * (1.0 - yard.still)
	_clock += dt
	for m in _mats:
		m.set_shader_parameter("clock", _clock)
	var there := []
	for f in [arena.p1, arena.p2]:
		var face: float = atan2(f.global_basis.z.x, f.global_basis.z.z)
		there.append([f.to_global(f._joint("head")) + Vector3(sin(face) * .13, .04, cos(face) * .13), face, .55, .42 if f.health < f.max_health * .4 else .30])
	for m in crowd.mouths():
		there.append([m[0], m[1], .45, .23])
	for i in BREATHS:
		if i < there.size():
			_breath.set_instance_transform(i, Transform3D(Basis.IDENTITY, there[i][0]))
			_breath.set_instance_custom_data(i, Color(fposmod(i * .377, 1.0), there[i][3] * (1.0 + .1 * sin(i * 2.4)), there[i][1], there[i][2]))
		else:
			_breath.set_instance_custom_data(i, Color(0, 0, 0, 0))
			_breath.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, -9, 0)))
	_fly(dt)
	_blow(dt)
	if yard.still < .01:
		_tread()
	_sounds["water"].volume_db = lerpf(-27.0, -60.0, yard.still)
	_horn_in -= dt
	if _horn_in < 0.0:
		_horn_in = _rng.randf_range(34.0, 58.0)
		_sounds["foghorn"].play()
	_cry_in -= dt
	if _cry_in < 0.0:
		_cry_in = _rng.randf_range(16.0, 34.0)
		_sounds["gull"].pitch_scale = _rng.randf_range(.9, 1.1)
		_sounds["gull"].play()
