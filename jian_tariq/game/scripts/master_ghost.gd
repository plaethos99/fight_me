class_name MasterGhost
extends Node3D
# The master who last carried a fighter's part of the Form, standing behind them and moving a moment late.
# Only a picture: it reads the fighter and never writes to them, draws no random numbers, and is not part of
# any saved match state, so it cannot change a fight or an online match.

const DELAY := 9                    # ticks behind the fighter when the pull is weak
const BEHIND := Vector2(.70, -.42)  # metres back from the fighter, and away from the camera

const SHADER := "
shader_type spatial;
render_mode unshaded, %s, depth_draw_%s, cull_back, shadows_disabled, fog_disabled;
uniform vec3 tint = vec3(1.0);
uniform float level = 0.0;
uniform float clock = 0.0;
uniform bool cards = false;
uniform sampler2D card_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 dye = vec3(1.0);
uniform float plain = -1.0;     // 0 or more replaces the material's own brightness
varying vec3 wpos;
float hash(vec3 p) { p = fract(p * .3183099 + .1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (cards && texture(card_tex, UV).a < .45) discard;
	float smoke = noise(wpos * vec3(5.0, 3.2, 5.0) - vec3(0.0, clock * .75, clock * .2)) * .65 + noise(wpos * 13.0 - vec3(0.0, clock * 1.5, 0.0)) * .35;
	// legs trail away into smoke; the whole body holds together better as the pull grows
	float body = smoothstep(.02, .80, wpos.y + (smoke - .5) * .55);
	float whole = smoothstep(.40 - level * .75, .85 - level * .55, smoke + body * .55);
	if (body * whole < .02) discard;
	%s
}
"
const DEPTH_PART := "ALBEDO = vec3(0.0); ALPHA = 0.0;"
const COLOR_PART := "
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float soft = .5 + .5 * dot(NORMAL, normalize(vec3(-.35, .8, .45)));
	float cloth = sqrt(dot(texture(card_tex, UV).rgb * dye, vec3(.3, .59, .11)));   // keeps the clothes readable
	if (plain >= 0.0) cloth = plain;
	ALBEDO = tint * ((.08 + .30 * soft) * (.25 + 1.1 * cloth) + 1.15 * edge) * (.85 + .4 * smoke) * 1.4 * mix(1.0, max(level, 1.0), .4);
	ALBEDO /= 1.0 + .28 * max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b));      // keeps the colour instead of burning out to white
	ALPHA = clamp(body * whole * level * 1.15, 0.0, 1.0);"

var home: Fighter                   # whose master this is
var host: Fighter                   # whom they stand behind now
var tint := Color.WHITE
var level := 0.0                    # how clearly they show, 0 to about 1.6
var show_level := -1.0              # set by a scene; below 0 the skill bar decides
var scene_place := Vector2.ZERO     # a scene can stand them where its camera sees them
var hushed := false                 # another master has taken this place

var _body: Fighter
var _stoop := 0.0
var _size := 1.0
var _mats: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _past: Array[PackedFloat32Array] = []
var _pose := PackedFloat32Array()
var _yaw := 0.0
var _merge := 0.0                   # 1 while they step into the fighter's body
var _clock := 0.0

static var _shaders: Array[Shader] = []

func _init(fighter: Fighter, body_id: String, colour: Color, stoop := 0.0, size := 1.0) -> void:
	home = fighter
	host = fighter
	tint = colour
	_stoop = stoop
	_size = size
	_body = Fighter.new()
	_body.roster_id = body_id
	_body.model_path = StanceData.ROSTER[body_id]["model"]

func _ready() -> void:
	add_child(_body)
	_body.reset_fighter(Vector3.ZERO, 1.0, home.stance)
	_mats = paint(_body, tint)
	_light = OmniLight3D.new()
	_light.light_color = tint
	_light.omni_range = 2.2
	_light.shadow_enabled = false
	_light.position = Vector3(0, 1.35, 0)
	add_child(_light)
	reset()

# Turns every part of a body into a ghost. Returns the materials that need "level" and "clock".
static func paint(body: Fighter, colour: Color) -> Array[ShaderMaterial]:
	if _shaders.is_empty():
		for part in [["blend_mix", "always", DEPTH_PART], ["blend_add", "never", COLOR_PART]]:
			var sh := Shader.new()
			sh.code = SHADER % part
			_shaders.append(sh)
	var mats: Array[ShaderMaterial] = []
	for n in body._find_all(body):
		if n is MeshInstance3D and n.mesh != null:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for s in n.mesh.get_surface_count():
				var worn: Material = n.get_active_material(s)
				if worn is ShaderMaterial and n.mesh.surface_get_material(s) != null:
					worn = n.mesh.surface_get_material(s)      # the plain paint under a fighter's dressed look
				n.set_surface_override_material(s, _ghost_material(worn, String(n.name), colour, mats))
	return mats

static func _ghost_material(old: Material, part: String, colour: Color, mats: Array[ShaderMaterial]) -> ShaderMaterial:
	var pair: Array[ShaderMaterial] = []
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = _shaders[i]
		m.render_priority = i - 1        # the depth pass goes first, so only the nearest surface glows
		m.set_shader_parameter("tint", Vector3(colour.r, colour.g, colour.b))
		if old is BaseMaterial3D:
			m.set_shader_parameter("dye", Vector3(old.albedo_color.r, old.albedo_color.g, old.albedo_color.b))
			if old.albedo_texture != null:
				m.set_shader_parameter("card_tex", old.albedo_texture)
				m.set_shader_parameter("cards", old.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
		var tag := (String(old.resource_name) + " " + part).to_lower() if old != null else part.to_lower()
		if "hair" in tag or "scalp" in tag or "brow" in tag or "bun" in tag:
			m.set_shader_parameter("plain", 1.15)      # white with age
		elif "skin" in tag or "head" in tag or "face" in tag or "eye" in tag or "mouth" in tag or "body" in tag or "genesis" in tag:
			m.set_shader_parameter("plain", 0.0)      # the face stays in shadow
		pair.append(m)
		mats.append(m)
	pair[0].next_pass = pair[1]
	return pair[0]

func reset() -> void:
	host = home
	hushed = false
	level = 0.0
	_merge = 0.0
	_past.clear()
	_pose = PackedFloat32Array()
	visible = false

func haunt(other: Fighter) -> void:
	if other != host:
		host = other
		_past.clear()

func _physics_process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	if not is_instance_valid(host) or host.motion == null or host.motion.out.size() != MotionBody.STRIDE:
		visible = false
		return
	_clock += dt
	var away := host != home
	var striking := host.active_move_id == home.sig_move_id and host.move_time < .42
	var goal := lerpf(.62, 1.15, smoothstep(0.0, 1.0, host.skill_meter / 100.0))     # always there, stronger as the bar fills
	if away:
		goal = 1.2
	if hushed or host.health <= 0.0:
		goal = 0.0
	if show_level >= 0.0:
		goal = show_level
	elif striking:
		goal = 1.6
	level = lerpf(level, goal, 1.0 - exp(-dt * (16.0 if striking else 3.2)))
	_merge = lerpf(_merge, 1.0 if striking else 0.0, 1.0 - exp(-dt * (15.0 if striking else 4.0)))
	visible = level > .02
	# remember the fighter's movement; a fallen fighter's master stays on their feet
	if host.motion.fall == "":
		_past.append(_fitted(host.motion))
	var late := roundi(lerpf(DELAY, 3.0, clampf(maxf(level, _merge), 0.0, 1.0)))
	while _past.size() > late + 1:
		_past.pop_front()
	if _past.is_empty():
		return
	var target := _past[0].duplicate()
	if _stoop > 0.0:
		MotionBody._turn(target, 7, Vector3(_stoop * (1.0 - _merge), 0, 0))
		MotionBody._turn(target, 11, Vector3(_stoop * .4 * (1.0 - _merge), 0, 0))
	var fresh := _pose.size() != MotionBody.STRIDE or not visible
	if fresh:
		_pose = target
	else:
		MotionBody._mix(_pose, target, 1.0 - exp(-dt * 24.0))
		for i in MotionBody.DIRS:
			var d := MotionBody._v(_pose, i).normalized()
			for j in 3:
				_pose[i + j] = d[j]
	var back := (scene_place if show_level > 0.0 else BEHIND) * (1.0 - _merge)
	var drift := Vector3(sin(_clock * .9) * .03, .03 + sin(_clock * 1.3) * .02, 0) * (1.0 - _merge)
	var place := host.global_position + Vector3(-host.facing * back.x, 0, back.y) + drift
	var yaw := host.facing * PI * .5
	if fresh:
		global_position = place
		_yaw = yaw
	else:
		global_position = global_position.lerp(place, 1.0 - exp(-dt * (18.0 if striking else 7.0)))
		_yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-dt * 8.0))
	if not visible:
		return
	_body.rotation.y = _yaw
	_body._grip = host._grip
	_body.scale = Vector3.ONE           # the body is posed at full size, then drawn smaller
	_body.motion._pose_skeleton(_pose)
	_body.scale = Vector3.ONE * lerpf(_size, 1.0, _merge)
	_light.light_energy = level * (.55 + .9 * _merge)
	for m in _mats:
		m.set_shader_parameter("level", level)
		m.set_shader_parameter("clock", _clock)

# A pose in the fighter's proportions, refitted to the master's own legs.
func _fitted(from: MotionBody) -> PackedFloat32Array:
	var p := from.out.duplicate()
	var r := _body.motion.k / from.k
	for i in [0, 1, 2, 27, 29, 37, 39]:
		p[i] *= r
	for i in [28, 38]:
		p[i] = (p[i] - from._ankle_y) * r + _body.motion._ankle_y
	return p
