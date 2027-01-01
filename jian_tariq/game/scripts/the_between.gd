class_name TheBetween
extends Node3D
# When two signature moves meet, the fight slips for a few seconds into the place the masters watch from:
# the rain hangs still, the ground turns to black glass, and the other eight masters stand around.
# Only a picture. It reads the fight and never changes it: no slow motion, no random numbers, no saved match state.

const HOLD := 5.0                   # seconds before it lets go
const REST := 12.0                  # seconds before it can open again
const CLASH := 1.2                  # two signature moves started this close together count as meeting
const NEAR := -2.35
const FAR := -7.6
# body, metres across, metres back, size. With the two behind the fighters that makes ten, one for each part.
const WATCHERS := [
	["bintang", -.62, -3.3, 1.05], ["nadia", .66, -3.35, .98], ["jian", -1.75, -3.05, 1.02], ["bintang", 1.80, -3.1, .97],
	["nadia", -2.75, -2.6, .94], ["tariq", 2.80, -2.65, 1.04], ["bintang", -3.65, -1.9, 1.0], ["jian", 3.65, -1.95, .96],
]

var yard: Dockyard
var arena
var amount := 0.0                   # 0 the dockyard, 1 the Between
var open_for := 0.0
var rest := 0.0
var times_opened := 0

var _since := {}                    # fighter -> seconds since their last signature move began
var _was := {}
var _age := 0.0
var _center := Vector3.ZERO
var _glass: MeshInstance3D
var _glass_mat: ShaderMaterial
var _wall: MeshInstance3D
var _wall_mat: ShaderMaterial
var _mirror: SubViewport
var _eye: Camera3D
var _watchers: Array = []           # [holder, materials, place, delay]
var _warm := 0                      # frames left of drawing everything once behind the black title
var _calm := {}                     # the dockyard's own light, put back afterwards

func _init(dock: Dockyard, owner_arena) -> void:
	yard = dock
	arena = owner_arena

func _ready() -> void:
	_mirror = SubViewport.new()
	_mirror.size = Vector2i(640, 360)
	_mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mirror.positional_shadow_atlas_size = 512      # not 0: Godot then draws nothing see-through beside a shadowed lamp
	add_child(_mirror)
	_eye = Camera3D.new()
	_eye.cull_mask = 0xFFFFF & ~Dockyard.FLOOR_LAYER
	_mirror.add_child(_eye)
	var plane := PlaneMesh.new()
	plane.size = Vector2(44, 15.2)
	_glass_mat = ShaderMaterial.new()
	_glass_mat.render_priority = -2
	_glass_mat.shader = yard._shader("""
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D mirror : source_color, filter_linear, repeat_disable;
uniform vec3 center;
uniform float reach = 0.0;
uniform float amount = 0.0;
uniform float clock = 0.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = distance(w.xz, center.xz);
	float wave = sin(d * 7.0 - clock * 2.2) * exp(-d * .45);
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(wave * .003, wave * .005);
	float graze = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 seen = vec3(0.0);
	for (int i = -3; i <= 3; i++) {
		seen += texture(mirror, uv + vec2(float(i % 2) * .0012, float(i) * .0034)).rgb * (.25 - abs(float(i)) * .0595);
	}
	seen *= mix(.5, 1.0, graze);
	float front = exp(-pow((d - reach) * 2.6, 2.0));
	ALBEDO = vec3(.004, .007, .012) + seen + vec3(.03, .05, .07) * max(wave, 0.0) + vec3(.75, .88, 1.0) * front * (1.0 - smoothstep(2.0, 9.0, reach));
	ALPHA = max(smoothstep(reach, reach - .7, d), front) * amount;
}""")
	_glass_mat.set_shader_parameter("mirror", _mirror.get_texture())
	_glass = yard._mesh(plane, Vector3(0, .012, -.4), _glass_mat, self)
	_glass.layers = Dockyard.FLOOR_LAYER
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Darkness first drawn just behind the fight, then moved to the horizon once nothing shows through it.
	var quad := QuadMesh.new()
	quad.size = Vector2(60, 30)
	_wall_mat = ShaderMaterial.new()
	_wall_mat.render_priority = -3
	_wall_mat.shader = yard._shader("""
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float amount = 0.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float up = normalize(w - CAMERA_POSITION_WORLD).y + .11;      // by direction, so moving the wall does not show
	float haze = exp(-abs(up) * 9.0) * .55 + exp(-abs(up) * 2.6) * .25;
	ALBEDO = vec3(.004, .006, .012) + vec3(.11, .17, .27) * haze;
	ALPHA = amount;
}""")
	_wall = yard._mesh(quad, Vector3(0, 8, NEAR), _wall_mat, self)
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in WATCHERS.size():
		_add_watcher(i)
	reset()
	_warm_up()

# The first drawing of all this takes the graphics card a moment. Do it while the title screen is black.
func _warm_up() -> void:
	_warm = 6
	visible = true
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_glass_mat.set_shader_parameter("amount", .01)
	_wall_mat.set_shader_parameter("amount", .01)
	for w in _watchers:
		w[0].visible = true
		for m in w[1]:
			m.set_shader_parameter("level", .5)

func _add_watcher(i: int) -> void:
	var w: Array = WATCHERS[i]
	var body := Fighter.new()
	body.roster_id = w[0]
	body.model_path = StanceData.ROSTER[w[0]]["model"]
	var holder := Node3D.new()
	add_child(holder)
	holder.add_child(body)
	body.reset_fighter(Vector3.ZERO, 1.0, StanceData.Stance.KUNG_FU)
	body.anim_clock = i * 1.7
	for n in 60:
		body.step_scene(1.0 / 60.0, "hold" if i % 3 == 1 else "stand", 1.0)
	body.position = Vector3.ZERO
	body.rotation = Vector3.ZERO
	holder.scale = Vector3.ONE * float(w[3])
	var mats := MasterGhost.paint(body, Color(.62, .80, 1.0) if i % 2 == 0 else Color(.86, .88, .92))
	_watchers.append([holder, mats, Vector3(w[1], 0, w[2]), .55 + .16 * ((i * 5) % 8)])

func reset() -> void:
	_warm = 0
	_since.clear()
	_was.clear()
	open_for = 0.0
	rest = 0.0
	amount = 0.0
	_leave()

func is_open() -> bool:
	return open_for > 0.0

# Called on every tick of the fight. Reads the fighters, nothing else.
func watch(dt: float) -> void:
	rest = maxf(0.0, rest - dt)
	var live := true
	for f in [arena.p1, arena.p2]:
		var now: String = f.active_move_id
		_since[f] = _since.get(f, 99.0) + dt
		if now.begins_with("sig_") and _was.get(f, "") != now:
			_since[f] = 0.0
		_was[f] = now
		live = live and f.health > 0.0
	if not live:
		open_for = 0.0
	elif rest <= 0.0 and _since[arena.p1] < CLASH and _since[arena.p2] < CLASH:
		open()

func open() -> void:
	if is_open():
		return
	_warm = 0
	open_for = HOLD
	rest = HOLD + REST
	times_opened += 1
	if amount <= 0.0:
		_enter()

func _enter() -> void:
	_age = 0.0
	_center = (arena.p1.global_position + arena.p2.global_position) * .5
	_center.y = 0.0
	visible = true
	_wall.position.z = NEAR
	_calm = {"amb": yard.env.ambient_light_color, "amb_e": yard.env.ambient_light_energy, "bg": yard.env.background_color,
		"key": yard.key.light_color, "key_e": yard.key.light_energy, "lamp_e": yard.lamp.light_energy}
	_mirror.size = Vector2i(get_viewport().get_visible_rect().size * .5)
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for w in _watchers:
		var place: Vector3 = w[2] + Vector3(_center.x, 0, 0)
		var to := _center - place
		w[0].position = place
		w[0].rotation.y = atan2(to.x, to.z)

func _leave() -> void:
	visible = false
	_mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED
	yard.still = 0.0
	yard.show_scenery(true)
	if arena.story != null and arena.story._rope != null:
		arena.story._rope.visible = true
	if not _calm.is_empty():
		_light(0.0)
		_calm.clear()

func _light(a: float) -> void:
	yard.env.ambient_light_color = (_calm["amb"] as Color).lerp(Color(.42, .52, .70), a)
	yard.env.ambient_light_energy = lerpf(_calm["amb_e"], .50, a)
	yard.env.background_color = (_calm["bg"] as Color).lerp(Color(.004, .006, .012), a)
	yard.key.light_color = (_calm["key"] as Color).lerp(Color(.80, .90, 1.0), a)
	yard.key.light_energy = lerpf(_calm["key_e"], .95, a)
	yard.lamp.light_energy = lerpf(_calm["lamp_e"], 1.2, a)

func _process(dt: float) -> void:
	step(dt)

func step(dt: float) -> void:
	if not visible:
		return
	if _warm > 0:
		_warm -= 1
		var ahead: Transform3D = arena.cam.global_transform
		for w in _watchers:
			w[0].global_position = ahead.origin - ahead.basis.z * 5.0 + ahead.basis.x * w[2].x * .5 - Vector3(0, .9, 0)
		_eye.global_transform = ahead
		if _warm == 0:
			_leave()
		return
	open_for = maxf(0.0, open_for - dt)
	_age += dt
	amount = move_toward(amount, 1.0 if is_open() else 0.0, dt / (.40 if is_open() else .85))
	if amount <= 0.0:
		_leave()
		return
	var a := smoothstep(0.0, 1.0, amount)
	yard.still = a
	_light(a)
	var hidden := amount >= 1.0
	if arena.story != null and arena.story._rope != null:
		arena.story._rope.visible = not hidden
	yard.show_scenery(not hidden)
	_wall.position.z = FAR if hidden else NEAR
	_wall_mat.set_shader_parameter("amount", a)
	_glass_mat.set_shader_parameter("amount", clampf(amount * 3.0, 0.0, 1.0) if is_open() else a)
	_glass_mat.set_shader_parameter("center", _center)
	_glass_mat.set_shader_parameter("reach", .2 + 15.0 * pow(clampf(_age / 1.1, 0.0, 1.0), 1.6) + (4.0 if _age > 1.1 else 0.0))
	_glass_mat.set_shader_parameter("clock", _age)
	for w in _watchers:
		var level := smoothstep(0.0, .9, _age - float(w[3])) * a * .85
		w[0].visible = level > .02
		for m in w[1]:
			m.set_shader_parameter("level", level)
			m.set_shader_parameter("clock", _age)
	# the reflection: the same camera turned upside down under the floor
	var cam: Camera3D = arena.cam
	var t := cam.global_transform
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	_eye.global_transform = Transform3D(Basis(flip.call(t.basis.x), -flip.call(t.basis.y), flip.call(t.basis.z)), flip.call(t.origin))
	_eye.fov = cam.fov
	_eye.near = cam.near
	_eye.far = cam.far
