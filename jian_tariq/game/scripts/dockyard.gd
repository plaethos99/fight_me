class_name Dockyard
extends Node3D
# Chapter 1 arena: a rain-soaked dockyard at night. The set is one model, put together and lit in Blender
# (pipeline/runs/dockyard_build/), from parts made there and scanned models and surfaces from polyhaven.com (CC0).
# Its light is stored in the vertex colours; the lamp over the fight, the camera-side key and the moon are live.
# Scenery stays behind z = -2.4; the fighters use x +-4.2 and z +-1.6.

const FLOOR_LAYER := 2             # the ground, so the mirrors can look up through it
const RAIN_LAYER := 8              # left out of the puddles
const LAMP_LAYER := 16             # so is the lamp itself: its shadow is dear, and the puddles do not need it
const SET_LAYER := 32              # not lit by the key light, which is there for the fighters
const DIR := "res://assets/dockyard/"
const CRANE_CAM := Vector3(2.6, 6.2, -5.4)   # where the hidden camera hangs

# material -> [surface scan, tint, metres per tile, rust, shine]
const PAINTED := {
	"paint_red": ["green_metal_rust", Color(.34, .095, .07), 1.0, .42, .5], "frame_red": ["green_metal_rust", Color(.26, .075, .055), .8, .5, .5],
	"paint_blue": ["green_metal_rust", Color(.075, .15, .24), 1.0, .34, .5], "frame_blue": ["green_metal_rust", Color(.055, .11, .18), .8, .42, .5],
	"paint_green": ["green_metal_rust", Color(.075, .22, .15), 1.0, .4, .5], "frame_green": ["green_metal_rust", Color(.06, .17, .12), .8, .45, .5],
	"paint_ochre": ["green_metal_rust", Color(.45, .24, .06), 1.0, .45, .5], "frame_ochre": ["green_metal_rust", Color(.36, .19, .05), .8, .5, .5],
	"paint_grey": ["green_metal_rust", Color(.30, .32, .33), 1.0, .4, .5], "frame_grey": ["green_metal_rust", Color(.25, .26, .27), .8, .5, .5],
	"casting": ["green_metal_rust", Color(.16, .15, .14), .5, .62, .5], "steel": ["green_metal_rust", Color(.34, .35, .36), .5, .36, .7],
	"steel_paint": ["green_metal_rust", Color(.13, .17, .18), .9, .4, .5], "galv": ["green_metal_rust", Color(.36, .38, .39), .7, .2, .6],
	"iron": ["green_metal_rust", Color(.07, .07, .075), .6, .35, .8], "crane": ["green_metal_rust", Color(.40, .30, .11), 1.4, .26, .5],
	"white": ["green_metal_rust", Color(.60, .60, .57), 2.0, .3, .4], "hull": ["green_metal_rust", Color(.05, .065, .095), 3.0, .36, .4],
	"hull_low": ["green_metal_rust", Color(.28, .055, .04), 3.0, .4, .4], "deck": ["green_metal_rust", Color(.17, .12, .1), 2.0, .5, .4],
	"stack": ["green_metal_rust", Color(.36, .13, .07), 2.0, .3, .4], "stack0": ["green_metal_rust", Color(.25, .085, .07), 2.0, .35, .4],
	"stack1": ["green_metal_rust", Color(.08, .14, .21), 2.0, .35, .4], "stack2": ["green_metal_rust", Color(.4, .25, .08), 2.0, .35, .4],
	"stack3": ["green_metal_rust", Color(.28, .3, .3), 2.0, .35, .4], "rubber": ["green_metal_rust", Color(.022, .022, .024), .5, 0.0, .5],
	"dark": ["green_metal_rust", Color(.012, .012, .014), .5, 0.0, .1], "glass": ["green_metal_rust", Color(.02, .028, .035), 1.0, 0.0, 1.0],
	"plate": ["green_metal_rust", Color(.55, .54, .5), .4, .2, .5], "letter": ["green_metal_rust", Color(.74, .72, .66), 1.0, .34, .4],
	"camera": ["green_metal_rust", Color(.10, .105, .11), .5, .12, .8],
	"rope": ["wet_mossy_concrete_wall", Color(.42, .33, .20), .12, 0.0, .2],
}
const SCANNED_SURFACE := {"wall": ["wet_mossy_concrete_wall", 2.4], "clad": ["worn_corrugated_iron", 1.6]}
const GLOWS := {"lampglass": Color(1.0, .74, .40) * 9.0, "industrial_wall_lamp_glass": Color(1.0, .66, .30) * 4.5, "window": Color(1.0, .72, .38) * 1.3, "window_dim": Color(.35, .5, .6) * .25}

var env: Environment
var key: DirectionalLight3D
var lamp: SpotLight3D
var still := 0.0                    # 1 stops the rain in the air
var _rain_clock := 0.0
var _rain_mats: Array[ShaderMaterial] = []
var _scenery: Array[Node3D] = []    # everything behind the fight
var _scenery_shown := true
var crane_led: OmniLight3D
var _led_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _set_shader: Shader
var _sky_tex: Texture2D
var _night: Texture2D
var _noise_tex: Texture2D
var _ground_mat: ShaderMaterial
var _mirror: SubViewport            # what the puddles see
var _eye: Camera3D

func _init() -> void:
	name = "Dockyard"
	_rng.seed = 71

func _ready() -> void:
	process_priority = 100          # after the camera has moved
	_sky_tex = load(DIR + "night_harbour.png")
	_night = load(DIR + "night_reflections.hdr")
	_noise_tex = load(DIR + "noise.png")
	_build_environment()
	_build_mirror()
	_build_ground()
	var first := get_child_count()
	_build_set()
	_build_lamp()
	_build_camera()
	_build_backdrop()
	for i in range(first, get_child_count()):
		if not get_child(i) is Light3D:
			_scenery.append(get_child(i))
	first = get_child_count()
	_build_rain()
	for i in range(first, get_child_count()):
		(get_child(i) as VisualInstance3D).layers = RAIN_LAYER

func show_scenery(on: bool) -> void:
	if on != _scenery_shown:
		_scenery_shown = on
		for n in _scenery:
			n.visible = on
		_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED

func _process(dt: float) -> void:
	_rain_clock += dt * (1.0 - still)
	for m in _rain_mats:
		m.set_shader_parameter("clock", _rain_clock)
		m.set_shader_parameter("still", still)
	if _scenery_shown:
		_look_in_puddles()

# The puddles show the same view turned upside down under the ground.
func _look_in_puddles() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var want := Vector2i(get_viewport().get_visible_rect().size * .4)
	if _mirror.size != want:
		_mirror.size = want
	var t := cam.global_transform
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	_eye.global_transform = Transform3D(Basis(flip.call(t.basis.x), -flip.call(t.basis.y), flip.call(t.basis.z)), flip.call(t.origin))
	_eye.fov = cam.fov
	_eye.near = cam.near
	_eye.far = cam.far

func set_crane_led(on: bool) -> void:
	crane_led.visible = on
	_led_mat.emission_enabled = on
	_led_mat.albedo_color = Color(1.0, 0.1, 0.06) if on else Color(0.08, 0.01, 0.01)

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.022, 0.030, 0.046)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.38, 0.52)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.085, 0.105, 0.145)
	env.fog_density = 0.030
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.0
	# Key from the camera side keeps faces readable; the lamp and moon are the visible sources.
	key = _sun(Vector3(-46, 30, 0), Color(1.0, 0.90, 0.78), 0.80, true)
	key.light_cull_mask = 0xFFFFF & ~SET_LAYER
	# A soft light from the front left, on the fighters only, so the one facing left has a face too
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.78, 0.87, 1.0)
	fill.light_energy = 0.75
	fill.omni_range = 9.0
	fill.omni_attenuation = 0.6
	fill.light_specular = 0.3
	fill.light_cull_mask = 1
	fill.position = Vector3(-2.6, 1.9, 3.4)
	add_child(fill)
	_sun(Vector3(-28, -150, 0), Color(0.55, 0.74, 1.0), 0.70, false)

func _sun(rot: Vector3, col: Color, energy: float, shadow: bool) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = rot
	l.light_color = col
	l.light_energy = energy
	l.shadow_enabled = shadow
	l.directional_shadow_max_distance = 16.0
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(l)
	return l

func _build_mirror() -> void:
	_mirror = SubViewport.new()
	_mirror.size = Vector2i(512, 288)
	_mirror.positional_shadow_atlas_size = 512      # not 0: Godot then draws nothing see-through beside a shadowed lamp
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_mirror)
	_eye = Camera3D.new()
	_eye.cull_mask = 0xFFFFF & ~(FLOOR_LAYER | RAIN_LAYER | LAMP_LAYER)
	_mirror.add_child(_eye)

func _tex(n: String) -> Texture2D:
	return load(DIR + "tex/" + n + ".jpg")

# Live light on the set: soft daylight-style shading plus one tight highlight. The key is mostly for the fighters.
const LIGHT_CODE := """
uniform float key_share = 0.30;
void light() {
	float k = LIGHT_IS_DIRECTIONAL ? key_share : 1.0;
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, .012);
	float nh = max(dot(NORMAL, h), 0.0);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float f = .04 + .96 * pow(1.0 - max(dot(LIGHT, h), 0.0), 5.0);
	DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR * k / PI;
	SPECULAR_LIGHT += min(a * a / (PI * d * d) * .25, 40.0) * f * nl * ATTENUATION * LIGHT_COLOR * k;
}
"""

func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(48, 24.05)
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = _shader("""
shader_type spatial;
render_mode ambient_light_disabled;
uniform sampler2D slab : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slab_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slab_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D worn : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D worn_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D baked : filter_linear;
uniform sampler2D mirror : source_color, filter_linear, repeat_disable;
uniform sampler2D paint : source_color, repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
uniform float still = 0.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float h1(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
vec2 drops(vec2 p, float t) {                         // slope of the rings left by raindrops
	vec2 c = floor(p); vec2 g = vec2(0.0);
	float n = h1(c); float life = fract(t + n); float turn = floor(t + n);
	vec2 o = vec2(h1(c + turn * 7.1), h1(c + turn * 3.3 + 5.0)) * .5 + .25;
	vec2 d = fract(p) - o; float r = length(d);
	float ring = sin((r - life * .42) * 52.0) * smoothstep(.10, .0, abs(r - life * .42)) * (1.0 - life);
	return d / max(r, .01) * ring;
}
float line(float d, float half_w) { float e = fwidth(d) + .004; return 1.0 - smoothstep(half_w - e, half_w + e, abs(d)); }
void fragment() {
	vec2 p = w.xz;
	vec4 big = texture(noise, p * .021);
	vec4 mid = texture(noise, p * .11 + .3);
	vec4 fine = texture(noise, p * .53);
	float swap = smoothstep(.42, .62, big.r * .7 + mid.r * .3);
	vec2 u1 = p / 2.6; vec2 u2 = mat2(vec2(.8, .6), vec2(-.6, .8)) * p / 3.3;
	vec3 arm = texture(slab_arm, u1).rgb;
	vec3 c1 = texture(slab, u1).rgb; vec3 c2 = texture(worn, u2).rgb;
	vec3 col = mix(c1, c2 * 1.35, swap); col = mix(vec3(dot(col, vec3(.3, .6, .1))), col, .30) * vec3(.97, 1.0, 1.05) * mix(.76, 1.22, big.g * .5 + mid.r * .5);
	vec3 n = mix(texture(slab_n, u1).xyz, texture(worn_n, u2).xyz, swap) * 2.0 - 1.0;
	// expansion joints, filled with dirt
	float jx = line(mod(p.x + 2.25, 4.5) - 2.25, .011); float jz = line(mod(p.y + 4.6 + 2.6, 5.2) - 2.6, .011);
	float joint = max(jx, jz); float near_joint = max(line(mod(p.x + 2.25, 4.5) - 2.25, .09 * fine.r + .02), line(mod(p.y + 7.2, 5.2) - 2.6, .09 * fine.r + .02));
	col *= mix(1.0, .62, near_joint * .6);
	// worn loading-bay lines that mark the fight
	float inside = step(-2.21, p.y) * step(p.y, 2.15);
	float mark = max(line(abs(p.x) - 4.75, .055) * inside, line(p.y + 2.15, .055) * step(abs(p.x), 4.805));
	mark *= smoothstep(.30, .52, fine.r * .55 + arm.g * .25 + mid.b * .3);
	col = mix(col, texture(paint, p * .4).rgb * vec3(1.15, .92, .40) * .8 + vec3(.05, .04, .01), mark * .72);
	col *= 1.0 - joint * .8;
	// water lies in the low places, along the joints and in the pores
	float low = big.b * .62 + mid.b * .30 + (1.0 - arm.g) * .06 + near_joint * .05 + (fine.r - .5) * .05;
	float pool = smoothstep(.545, .595, low);
	float damp = smoothstep(.36, .56, low);
	col *= mix(.80, .40, max(pool * .9, damp * .62));
	vec2 ring = (drops(p * 2.3, clock * 1.5) + drops(p * 3.4 + 7.7, clock * 1.9) + .7 * drops(p * 5.1 + 3.1, clock * 2.3)) * (1.0 - still * .999);
	float away = smoothstep(16.0, 3.0, length(VERTEX));
	vec3 nw = normalize(vec3(n.x * .85, max(n.z, .3), -n.y * .85));
	nw = normalize(mix(nw, vec3(0.0, 1.0, 0.0), pool * .985));
	nw = normalize(nw + vec3(ring.x, 0.0, ring.y) * .16 * away * mix(.10, 1.0, pool));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	float rough = mix(mix(.62, .34, damp) * mix(.8, 1.15, arm.g), .05, pool);
	ROUGHNESS = rough; METALLIC = 0.0; SPECULAR = .5;
	// reflection: sharp in the pools, drawn out and faint on damp concrete
	float seen_dist = length(VERTEX);
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + nw.xz * vec2(.10, .16) / (1.0 + seen_dist * .12);
	float spread = mix(.034, .0016, pool) ;
	vec3 seen = vec3(0.0); float sum = 0.0;
	float jit = (h1(floor(FRAGCOORD.xy)) - .5);
	for (int i = -3; i <= 3; i++) {
		float s = float(i) + jit * .9; float g = exp(-s * s * .16);
		seen += texture(mirror, clamp(uv + vec2(s * spread * .16, s * spread), .002, .998)).rgb * g; sum += g;
	}
	seen /= sum; seen = seen / max(vec3(1.0) - seen * .55, vec3(.3));
	float graze = pow(1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0), 4.0);
	float shine = mix(mix(.018, .12, damp), .10, pool) + graze * mix(mix(.05, .42, damp), .90, pool);
	vec2 b = vec2((w.x + 14.0) / 28.0, (7.0 + w.z) / 24.0); b.y = (w.z + 17.0) / 24.0;
	vec3 L = texture(baked, clamp(b, .002, .998)).rgb; L = L * L * 2.0; L = mix(L, vec3(dot(L, vec3(.35, .5, .15))), .30) + vec3(.012, .017, .026);
	ALBEDO = col;
	EMISSION = col * L * 1.25 * (.72 + .5 * nw.y * arm.r - .2) + seen * shine;
	AO = arm.r;
}
""" + LIGHT_CODE)
	for t in [["slab", "damaged_concrete_floor_diffuse"], ["slab_n", "damaged_concrete_floor_nor_gl"], ["slab_arm", "damaged_concrete_floor_arm"],
			["worn", "hangar_concrete_floor_diffuse"], ["worn_n", "hangar_concrete_floor_nor_gl"], ["paint", "rusty_metal_02_diffuse"]]:
		_ground_mat.set_shader_parameter(t[0], _tex(t[1]))
	_ground_mat.set_shader_parameter("noise", _noise_tex)
	_ground_mat.set_shader_parameter("baked", load(DIR + "ground_light.png"))
	_ground_mat.set_shader_parameter("mirror", _mirror.get_texture())
	_ground_mat.set_shader_parameter("key_share", .55)
	_rain_mats.append(_ground_mat)
	var g := _mesh(plane, Vector3(0, 0, -4.325), _ground_mat)
	g.layers = FLOOR_LAYER
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_set() -> void:
	_set_shader = _shader("""
shader_type spatial;
render_mode ambient_light_disabled;
uniform sampler2D map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D map_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D map_arm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rust_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D night : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float painted = 0.0;                 // 1: keep only the light and dark of the scan and use the tint as paint
uniform float tile = 1.0;
uniform float rust = 0.0;
uniform float shine = .5;
uniform float bump = 1.0;
uniform float streaks = 1.0;
uniform float gain = 1.85;
varying vec3 w; varying vec3 wn; varying vec3 lit;
void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lit = COLOR.rgb * COLOR.rgb * 2.0;
	lit = mix(lit, vec3(dot(lit, vec3(.35, .5, .15))), .30);
}
void fragment() {
	vec2 uv = UV * tile;
	vec3 c = texture(map, uv).rgb; vec3 arm = texture(map_arm, uv).rgb; vec3 n = texture(map_n, uv).xyz * 2.0 - 1.0;
	float side = abs(wn.x) > abs(wn.z) ? w.z : w.x;
	vec2 wall = vec2(side, w.y);
	float blot = texture(noise, wall * .27 + .13).r; float run = texture(noise, vec2(side * .33, w.y * .09)).g; float speck = texture(noise, wall * 1.7).r;
	if (painted > .5) {
		float v = dot(c, vec3(.3, .6, .1));
		c = tint.rgb * clamp(.55 + v * 2.4, .6, 1.35) * mix(1.0, mix(.72, 1.15, run), streaks);
	} else { c *= tint.rgb * mix(.82, 1.08, blot); }
	float low = exp(-max(w.y, 0.0) * 1.6) * .20;
	float eat = blot * mix(.72, .50, streaks) + run * .32 * streaks + speck * mix(.28, .18, streaks) + low;
	float edge = 1.0 - rust * .62;
	float rusty = smoothstep(edge, edge + .10, eat) * step(.001, rust);
	float stain = smoothstep(edge - .16, edge + .04, mix(eat, blot * .30 + run * .55 + speck * .15 + low, streaks)) * step(.001, rust);
	vec3 r = texture(rust_map, wall * .55).rgb; r = mix(r * vec3(.62, .36, .22), vec3(.13, .055, .026), speck * .55);
	c = mix(c, c * vec3(.62, .45, .33), stain * .6);
	c = mix(c, r, rusty);
	float up = clamp(wn.y, 0.0, 1.0);
	float wet = .55 + .45 * up;
	c *= mix(1.0, .72, wet); c = mix(vec3(dot(c, vec3(.3, .6, .1))), c, .86);
	float rough = mix(mix(.62, .26, shine) * mix(.75, 1.2, arm.g), .72, rusty); rough = clamp(mix(rough, .22, up * .6), .08, 1.0);
	ALBEDO = c; ROUGHNESS = rough; METALLIC = 0.0; SPECULAR = .5; AO = arm.r;
	NORMAL_MAP = n * .5 + .5; NORMAL_MAP_DEPTH = bump * (1.0 + rusty * .5);
	vec3 seen_from = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 bn = normalize(wn + (TANGENT * 0.0) + vec3(n.x, 0.0, n.y) * .16 * bump);
	vec3 refl = reflect(seen_from, bn);
	vec2 e = vec2(atan(refl.x, -refl.z) / TAU + .5, acos(clamp(refl.y, -1.0, 1.0)) / PI);
	vec3 sky = textureLod(night, e, 2.0 + rough * 5.0).rgb;
	float f = .035 + .75 * pow(1.0 - clamp(dot(-seen_from, bn), 0.0, 1.0), 4.0) * (1.0 - rough * .75);
	float open = clamp(dot(lit, vec3(.4)) * 5.0, .05, 1.0);         // dark corners do not see the sky
	vec3 front = vec3(1.0, .90, .78) * max(dot(bn, vec3(.35, .72, .60)), 0.0) * .23;      // what the key light would add
	EMISSION = c * (lit + front + vec3(.042, .054, .075)) * gain * (.62 + .38 * arm.r + n.y * .28) + sky * f * open * 1.4 + lit * f * .35;
}
""" + LIGHT_CODE)
	var model: Node3D = (load(DIR + "dockyard_set.glb") as PackedScene).instantiate()
	add_child(model)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var n: String = String(mi.name).trim_prefix("set_")
		mi.material_override = _surface(n)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # its shadows are already in the stored light
		mi.layers = SET_LAYER

func _surface(n: String) -> Material:
	if n in GLOWS:
		var g := _shader_mat("shader_type spatial;\nrender_mode unshaded, shadows_disabled;\nuniform vec3 glow;\nvoid fragment() { float e = abs(dot(NORMAL, VIEW)); ALBEDO = glow * mix(.55, 1.0, e); }")
		var c: Color = GLOWS[n]
		g.set_shader_parameter("glow", Vector3(c.r, c.g, c.b))
		return g
	if n == "modular_chainlink_fence_wire":
		var wire := StandardMaterial3D.new()
		wire.albedo_texture = _tex(n + "_diff_1k")
		wire.albedo_color = Color(.45, .48, .52)
		wire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		wire.cull_mode = BaseMaterial3D.CULL_DISABLED
		return wire
	var m := ShaderMaterial.new()
	m.shader = _set_shader
	var scan := ""
	if n in PAINTED:
		var d: Array = PAINTED[n]
		scan = d[0]
		m.set_shader_parameter("painted", 1.0)
		m.set_shader_parameter("tint", d[1])
		m.set_shader_parameter("tile", 1.0 / float(d[2]))
		m.set_shader_parameter("rust", d[3])
		m.set_shader_parameter("shine", d[4])
		m.set_shader_parameter("streaks", 1.0 if n.begins_with("paint_") or n.begins_with("hull") or n == "white" else .15)
	elif n in SCANNED_SURFACE:
		scan = SCANNED_SURFACE[n][0]
		m.set_shader_parameter("tile", 1.0 / float(SCANNED_SURFACE[n][1]))
	if scan != "":
		for t in [["map", "_diffuse"], ["map_n", "_nor_gl"], ["map_arm", "_arm"]]:
			m.set_shader_parameter(t[0], _tex(scan + t[1]))
	else:
		var base := "Barrel_01_explosive" if n == "Barrel_01" else n
		for t in [["map", "_diff_1k"], ["map_n", "_nor_gl_1k"], ["map_arm", "_arm_1k"]]:
			m.set_shader_parameter(t[0], _tex(base + t[1]))
		m.set_shader_parameter("shine", .45)
		m.set_shader_parameter("bump", .45 if n == "trashbag" else 1.0)
	m.set_shader_parameter("rust_map", _tex("rusty_metal_02_diffuse"))
	m.set_shader_parameter("noise", _noise_tex)
	m.set_shader_parameter("night", _night)
	return m

func _shader_mat(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	return m

func _build_lamp() -> void:
	var spot := SpotLight3D.new()
	spot.light_color = Color(1.0, 0.74, 0.42)
	spot.light_energy = 9.0
	spot.spot_range = 11.0
	spot.spot_angle = 52.0
	spot.spot_attenuation = 0.8
	spot.shadow_enabled = true
	spot.shadow_bias = 0.12      # less, and a body lying under the lamp gets striped by its own shadow; more, and it seems to float
	spot.layers = LAMP_LAYER
	add_child(spot)
	lamp = spot
	spot.position = Vector3(-0.95, 4.45, -3.05)
	spot.look_at_from_position(spot.position, Vector3(-0.1, 0.0, -0.4), Vector3.UP)
	# Visible shaft of wet air under the lamp
	var cone := CylinderMesh.new()
	cone.top_radius = 0.16
	cone.bottom_radius = 2.4
	cone.height = 4.7
	cone.cap_top = false
	cone.cap_bottom = false
	var shaft := _shader_mat("""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.6);
	ALBEDO = vec3(1.0, 0.70, 0.38) * edge * pow(max(1.0 - UV.y * 2.0, 0.0), 1.7) * 0.22;
}""")
	_mesh(cone, Vector3(-0.95, 2.42, -3.1), shaft)
	# Halos: lamplight caught in the rain around every lamp
	var halo := _shader_mat("""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 glow = vec3(1.0, .62, .30);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() { float r = length(UV * 2.0 - 1.0); ALBEDO = glow * (pow(max(1.0 - r, 0.0), 2.6) * .42 + pow(max(1.0 - r, 0.0), 9.0) * .6); }""")
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var a := deg_to_rad(-63.0)
	for h in [[Vector3(-.95, 4.74, -3.05), 2.9, null], [null, 1.7, -2.35], [null, 1.7, 2.35], [null, 1.5, 5.6], [null, 1.5, -5.6]]:
		var at: Vector3 = h[0] if h[0] != null else Vector3(8.5 + cos(a) * float(h[2]) + sin(a) * .40, 3.05, -(3.9 + sin(a) * float(h[2]) - cos(a) * .40))
		_mesh(quad, at, halo).scale = Vector3.ONE * float(h[1])

# The hidden camera slung under the crane's boom
func _build_camera() -> void:
	_led_mat = _mat(Color(1.0, 0.1, 0.06), 0.4)
	_led_mat.emission = Color(1.0, 0.08, 0.04)
	_led_mat.emission_energy_multiplier = 5.0
	var sph := SphereMesh.new()
	sph.radius = 0.0095
	sph.height = 0.019
	_mesh(sph, CRANE_CAM + Vector3(0.055, 0.045, 0.218), _led_mat)
	crane_led = OmniLight3D.new()
	crane_led.light_color = Color(1.0, 0.12, 0.06)
	crane_led.light_energy = 0.35
	crane_led.omni_range = 0.5
	crane_led.position = CRANE_CAM + Vector3(0.055, 0.045, 0.27)
	add_child(crane_led)
	set_crane_led(true)

func _build_backdrop() -> void:
	# The harbour front across the water: a real one, photographed all round, turned to night
	var dome := SphereMesh.new()
	dome.radius = 95.0
	dome.height = 190.0
	dome.radial_segments = 48
	dome.rings = 24
	var look := """
vec3 harbour(sampler2D t, vec3 d, float lod) {
	float az = atan(d.x, -d.z) / radians(160.0) + .5 + .045;
	az = 1.0 - abs(1.0 - mod(az, 2.0));
	float el = degrees(asin(clamp(d.y, -1.0, 1.0)));
	return textureLod(t, vec2(az, clamp((37.0 - el) / 40.0, .004, .996)), lod).rgb;
}
"""
	var dm := _shader_mat("""
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
uniform sampler2D pano : source_color, filter_linear_mipmap;
varying vec3 w;
""" + look + """
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() { vec3 d = normalize(w - CAMERA_POSITION_WORLD); ALBEDO = harbour(pano, d, 0.0) * 1.15; }""")
	dm.set_shader_parameter("pano", _sky_tex)
	dm.render_priority = -10
	_mesh(dome, Vector3.ZERO, dm).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sea := PlaneMesh.new()
	sea.size = Vector2(190, 74)
	var sm := _shader_mat("""
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D pano : source_color, filter_linear_mipmap;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
varying vec3 w;
""" + look + """
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = texture(noise, w.xz * vec2(.05, .11) + vec2(TIME * .006, TIME * .013)).rb - .5;
	vec2 b = texture(noise, w.xz * vec2(.16, .31) - vec2(TIME * .011, TIME * .017)).rb - .5;
	vec3 n = normalize(vec3((a.x + b.x) * .10, 1.0, (a.y + b.y) * .34));
	vec3 v = normalize(w - CAMERA_POSITION_WORLD);
	vec3 r = reflect(v, n); r.y = abs(r.y);
	float f = .06 + .80 * pow(1.0 - max(dot(-v, n), 0.0), 3.0);
	ALBEDO = vec3(.007, .011, .017) + (harbour(pano, r, 2.0) + harbour(pano, normalize(r + vec3(0.0, .035, 0.0)), 3.0)) * .62 * f;
}""")
	sm.set_shader_parameter("pano", _sky_tex)
	sm.set_shader_parameter("noise", _noise_tex)
	_mesh(sea, Vector3(0, -1.35, -53.4), sm)

func _build_rain() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.007, 0.34)
	var mat := ShaderMaterial.new()
	mat.shader = _shader("""
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform float clock = 0.0;
uniform float still = 0.0;
varying float fade;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float speed = 8.5 + INSTANCE_CUSTOM.x * 3.0;
	origin.y = mod(origin.y - clock * speed, 7.5);
	origin.x -= origin.y * 0.05;
	vec3 view_origin = (VIEW_MATRIX * vec4(origin, 1.0)).xyz;
	vec3 fall = normalize((VIEW_MATRIX * vec4(0.05, 1.0, 0.0, 0.0)).xyz);
	vec3 side = normalize(cross(fall, view_origin));
	VERTEX = view_origin + side * VERTEX.x * mix(1.0, 2.6, still) + fall * VERTEX.y * mix(1.0, .17, still);     // streaks draw up into hanging drops
	fade = smoothstep(0.9, 2.4, -view_origin.z);
}
void fragment() { ALBEDO = vec3(0.50, 0.62, 0.78) * mix(0.30, 1.25, still) * fade * (1.0 - abs(UV.y * 2.0 - 1.0)) * mix(1.0, 1.0 - abs(UV.x * 2.0 - 1.0), still); }""")
	_rain_mats.append(mat)
	_scatter(quad, mat, 1500, AABB(Vector3(-9, 0, -9), Vector3(18, 7.5, 13)))
	# Drops bursting on the concrete
	var disc := PlaneMesh.new()
	disc.size = Vector2(0.16, 0.16)
	var smat := ShaderMaterial.new()
	smat.shader = _shader("""
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock = 0.0;
uniform float still = 0.0;
varying float life;
float h(float n) { return fract(sin(n * 78.233) * 43758.5453); }
void vertex() {
	float t = clock * 2.6 + INSTANCE_CUSTOM.x * 20.0;
	life = fract(t);
	float seed = floor(t) + INSTANCE_CUSTOM.y * 97.0;
	VERTEX *= 0.25 + life;
	VERTEX.x += (h(seed) - 0.5) * 1.6;
	VERTEX.z += (h(seed + 4.0) - 0.5) * 1.6;
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.62, 0.82, r) * (1.0 - smoothstep(0.82, 1.0, r));
	ALBEDO = vec3(0.42, 0.52, 0.64) * ring * (1.0 - life) * 0.55 * (1.0 - still);
}""")
	_rain_mats.append(smat)
	_scatter(disc, smat, 420, AABB(Vector3(-8, 0.012, -6), Vector3(16, 0, 9)))

func _scatter(mesh: Mesh, mat: Material, count: int, area: AABB) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var p := area.position + Vector3(_rng.randf() * area.size.x, _rng.randf() * area.size.y, _rng.randf() * area.size.z)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-12, -1, -12), Vector3(24, 10, 20))
	add_child(mi)

# --- small builders ---------------------------------------------------------

func _shader(code: String) -> Shader:
	var s := Shader.new()
	s.code = code
	return s

func _mat(col: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _mesh(mesh: Mesh, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	(parent if parent != null else self).add_child(mi)
	return mi

func _box(pos: Vector3, size: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(b, pos, mat, parent)

func _cyl(pos: Vector3, top: float, bottom: float, height: float, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 24
	return _mesh(c, pos, mat)
