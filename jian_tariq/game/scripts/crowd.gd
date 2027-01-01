class_name Crowd
extends Node3D
# The night shift. They hear the argument, drift in while the talk ends, watch the fight, and slip away before the last
# scene. They only watch: nothing here touches the fighters, the rules or the match, and they use their own random numbers.
# The people are built by pipeline/runs/crowd_build (MakeHuman, CC0; walking and standing from ACCAD recordings, CC BY 3.0).

enum Doing { AWAY, COMING, WATCHING, LEAVING }

const DIR := "res://assets/crowd/"
const LAYER := 64
const SPEED := {"foreman": 1.59, "docker": 1.45, "welder": 1.79, "clerk": 1.41, "old": 1.37, "driver": 1.44, "big": 1.91, "hooded": 1.58, "kid": 1.54, "cook": 1.28}
const TALL := {"foreman": 1.77, "docker": 1.64, "welder": 1.97, "clerk": 1.61, "old": 1.53, "driver": 1.64, "big": 2.05, "hooded": 1.74, "kid": 1.73, "cook": 1.47}
const LEFT := [Vector2(-8.3, -2.75), Vector2(-5.6, -2.55)]
const BACK := [Vector2(-5.5, -10.2), Vector2(-2.9, -8.75)]
const RIGHT := [Vector2(8.2, -2.9), Vector2(5.6, -2.9)]
# who, where, how they stand, which way they come, when they set off, and the colours of top, trousers and hat
const PEOPLE := [
	["foreman", Vector2(3.35, -4.35), "cross", RIGHT, 0.0, Color(.55, .55, .5), Color(.55, .55, .6), Color(.95, .95, .92)],
	["docker", Vector2(2.35, -5.0), "pocket", RIGHT, .7, Color(.16, .20, .34), Color(.7, .68, .62), Color(.10, .11, .13)],
	["welder", Vector2(4.35, -3.85), "hips", RIGHT, 1.7, Color(.62, .60, .56), Color(.45, .5, .62), Color(1.0, .66, .08)],
	["clerk", Vector2(1.45, -4.45), "film", BACK, .4, Color(.50, .46, .40), Color(.5, .5, .55), Color.WHITE],
	["hooded", Vector2(.55, -5.05), "pocket", BACK, 0.0, Color(.50, .55, .62), Color(.42, .43, .48), Color(.17, .20, .25)],
	["old", Vector2(-.35, -4.5), "smoke", BACK, 1.1, Color(.62, .56, .48), Color(.55, .52, .5), Color(.34, .20, .12)],
	["big", Vector2(-1.15, -5.05), "cross", BACK, 2.0, Color(.8, .8, .8), Color(.5, .5, .55), Color(.09, .10, .11)],
	["kid", Vector2(-2.75, -4.15), "hang", LEFT, .9, Color(.62, .24, .15), Color(.32, .34, .42), Color.WHITE],
	["driver", Vector2(-1.45, -4.05), "umbrella", LEFT, 0.0, Color(.72, .55, .36), Color(.5, .5, .58), Color(.42, .10, .09)],
	["cook", Vector2(2.75, -6.3), "pocket", BACK, 1.6, Color(.9, .92, .95), Color(.45, .45, .5), Color.WHITE],
	["docker", Vector2(-5.7, -3.2), "film", LEFT, .2, Color(.24, .34, .22), Color(.5, .55, .62), Color(.45, .33, .10)],
	["foreman", Vector2(-6.6, -2.95), "hips", LEFT, .8, Color(.4, .45, .6), Color(.4, .38, .36), Color(.12, .25, .55)],
	["hooded", Vector2(5.45, -4.2), "film", RIGHT, 1.2, Color(.9, .60, .12), Color(.35, .35, .4), Color(.80, .54, .10)],
	["kid", Vector2(6.35, -4.45), "pocket", RIGHT, .3, Color(.30, .36, .50), Color(.55, .5, .42), Color.WHITE],
	["driver", Vector2(1.75, -7.1), "hang", BACK, 2.4, Color(.45, .5, .62), Color(.34, .34, .4), Color(.75, .72, .66)],
	["welder", Vector2(-.05, -7.5), "cross", BACK, 2.9, Color(.34, .36, .34), Color(.5, .5, .5), Color(.9, .9, .88)],
	["clerk", Vector2(3.55, -7.6), "pocket", BACK, 3.2, Color(.15, .30, .32), Color(.4, .4, .45), Color.WHITE],
	["old", Vector2(6.0, -6.9), "smoke", RIGHT, 2.2, Color(.42, .48, .42), Color(.5, .5, .48), Color(.11, .13, .18)],
]
const STILL_HANDS := ["umbrella", "film", "smoke"]      # hands are busy: they do not clap
const COLD := Color(.62, .78, 1.0)

const SKIN := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D look : source_color, filter_linear_mipmap;
uniform vec3 top : source_color;
uniform vec3 legs : source_color;
uniform vec3 hat : source_color;
uniform float worn = .5;
varying flat float part;
varying float high;
void vertex() { part = floor(COLOR.r * 8.0 + .5); high = VERTEX.y; }
void fragment() {
	vec4 t = texture(look, UV);
	if (part == 2.0 && t.a < .42) { discard; }
	vec3 c = t.rgb;
	float g = dot(c, vec3(.3, .6, .1));
	if (part == 3.0) { c = mix(vec3(g), c, .35); c = (c * 1.5 + .05) * top; }
	else if (part == 4.0) { c = mix(vec3(g), c, .35); c = (c * 1.35 + .05) * legs; }
	else if (part == 5.0) { c = vec3(g) * vec3(.16, .13, .11); }
	else if (part == 6.0) { c *= hat; }
	else if (part == 1.0) { c *= .8; }
	else if (part == 7.0) { c *= vec3(.62, .55, .5); }
	else if (part == 2.0) { c *= .55; }
	else if (part == 0.0) { c = c * vec3(.86, .80, .78) + vec3(.022, .014, .010); }
	bool cloth = part >= 3.0 && part != 6.0;
	if (cloth) { c *= mix(.62, .86, smoothstep(.0, .7, high)); }           // soaked and dirty towards the ground
	ALBEDO = c;
	ROUGHNESS = part == 6.0 ? .34 : (part == 0.0 ? .42 : (part == 5.0 ? .3 : (part == 7.0 ? .5 : .80))); SPECULAR = part == 3.0 || part == 4.0 ? .3 : .5; METALLIC = 0.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, 0.0, 1.0);
	EMISSION = c * vec3(.10, .125, .165) + vec3(.30, .42, .60) * edge * (.07 + .26 * up) + (part == 7.0 && g > .55 ? vec3(.10, .10, .09) : vec3(0.0));      // wet shoulders catch the harbour light
}
"""

var arena
var yard: Dockyard
var here := false                   # they are in the yard, or on their way
var hype := 0.0                     # 0 watching quietly, 1 roaring
var noise := {}                     # sounds started so far, by name, for the tests
var people: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _shadows: MultiMesh
var _voices := {}
var _last_sound := {}
var _warm := 4
var _over := false
var _flash_t := 0.0

func _init(owner_arena, dock: Dockyard) -> void:
	arena = owner_arena
	yard = dock
	name = "Crowd"
	_rng.seed = 2207

func _ready() -> void:
	var sh := Shader.new()
	sh.code = SKIN + Dockyard.LIGHT_CODE.replace("= 0.30", "= 0.34")
	for i in PEOPLE.size():
		_add(i, PEOPLE[i], sh)
	_build_shadows()
	for n in ["murmur", "clapping", "cheer", "ooh", "oh", "gasp"]:
		var p := AudioStreamPlayer.new()
		p.stream = load(DIR + n + ".wav")
		if n in ["murmur", "clapping"]:
			p.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			p.stream.loop_end = int(p.stream.get_length() * p.stream.mix_rate)
		p.volume_db = -60.0
		add_child(p)
		_voices[n] = p
	clear()

func _add(i: int, d: Array, sh: Shader) -> void:
	var who: Node3D = (load(DIR + d[0] + ".glb") as PackedScene).instantiate()
	add_child(who)
	var mi: MeshInstance3D = who.find_children("*", "MeshInstance3D", true, false)[0]
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("look", load(DIR + d[0] + ".png"))
	m.set_shader_parameter("top", d[5])
	m.set_shader_parameter("legs", d[6])
	m.set_shader_parameter("hat", d[7])
	mi.material_override = m
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2.6, 2))
	var ap: AnimationPlayer = who.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ap.get_animation_list():
		ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR if String(a).begins_with("idle") or a in ["clap", "cheer", "fist", "walk"] else Animation.LOOP_NONE
	var route: Array = d[3].duplicate()
	if d[3] == LEFT and d[1].x > -4.0:
		route.append(Vector2(-2.7, -2.75))      # round the bins
	for k in route.size():                          # nobody walks in quite the same line
		route[k] += Vector2(((i * 5) % 7 - 3) * .13, ((i * 3) % 5 - 2) * .13)
	route.append(d[1])
	var p := {"node": who, "anim": ap, "skel": who.find_children("*", "Skeleton3D", true, false)[0], "name": d[0], "idle": "idle_" + d[2], "hands": d[2], "route": route, "wait": d[4], "doing": Doing.AWAY, "leg": 0,
		"yaw": 0.0, "turning": false, "todo": "", "todo_in": 0.0, "until": 0.0, "clip": "", "taste": _rng.randf(), "prop": null, "speed": SPEED[d[0]] * 1.02, "tall": TALL[d[0]]}
	p["hand"] = p.skel.find_bone("hand_r")
	if d[2] in STILL_HANDS:
		p.prop = _prop(d[2], i)
	people.append(p)

# --- things people hold -------------------------------------------------------

func _prop(kind: String, i: int) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	if kind == "umbrella":
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var at := func(a: float, k: float) -> Vector3:
			var r := sin(k * 1.12) * .60 * lerpf(1.0, cos(PI / 8.0) / cos(fposmod(a, TAU / 8.0) - PI / 8.0), k)
			return Vector3(cos(a) * r, .80 + cos(k * 1.12) * .42 - .42 - (.03 * absf(sin(a * 4.0 + PI / 2.0)) if k > .99 else 0.0), sin(a) * r)
		for s in 32:
			for k in 5:
				var a := TAU * s / 32.0
				var b := TAU * (s + 1) / 32.0
				var q := [at.call(a, k / 5.0), at.call(b, k / 5.0), at.call(b, (k + 1) / 5.0), at.call(a, (k + 1) / 5.0)]
				for v in [0, 1, 2, 0, 2, 3]:
					st.add_vertex(q[v])
		st.generate_normals()
		var cloth := yard._mat(Color(.035, .05, .075), .28)
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		cloth.rim_enabled = true
		cloth.rim = .5
		_put(st.commit(), cloth, Vector3.ZERO, n)
		var stick := CylinderMesh.new()
		stick.top_radius = .008
		stick.bottom_radius = .008
		stick.height = .98
		_put(stick, yard._mat(Color(.3, .3, .32), .3, .6), Vector3(0, .38, 0), n)
	elif kind == "film":
		var b := BoxMesh.new()
		b.size = Vector3(.152, .076, .010)
		_put(b, yard._mat(Color(.02, .02, .025), .3), Vector3.ZERO, n)
		var glow := QuadMesh.new()              # the screen, seen past the edge of the phone and on the holder's face
		glow.size = Vector2(.144, .068)
		var lit := StandardMaterial3D.new()
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lit.albedo_color = Color(.55, .75, 1.0) * 1.6
		var scr := _put(glow, lit, Vector3(0, 0, -.006), n)
		scr.rotation.y = PI
		var led := QuadMesh.new()
		led.size = Vector2(.16, .16)
		var lm := yard._shader_mat("""
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float flash = 0.0;
void fragment() { float r = length(UV * 2.0 - 1.0); float a = exp(-r * r * 26.0) + .16 * exp(-r * r * 4.0) * (1.0 - r); ALBEDO = vec3(.85, .93, 1.0) * max(a, 0.0) * (.55 + flash * 5.0); }""")
		var l := _put(led, lm, Vector3(-.055, .02, .012), n)
		n.set_meta("led", lm)
		l.layers = Dockyard.RAIN_LAYER
	else:
		var tip := SphereMesh.new()
		tip.radius = .006
		tip.height = .012
		tip.radial_segments = 6
		tip.rings = 3
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = Color(1.0, .32, .08) * 2.2
		_put(tip, em, Vector3.ZERO, n)
		n.set_meta("ember", em)
	return n

func _put(mesh: Mesh, mat: Material, at: Vector3, to: Node3D) -> MeshInstance3D:
	var mi := yard._mesh(mesh, at, mat, to)
	mi.layers = LAYER
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_shadows() -> void:
	var q := PlaneMesh.new()
	q.size = Vector2(1.15, .85)
	_shadows = MultiMesh.new()
	_shadows.transform_format = MultiMesh.TRANSFORM_3D
	_shadows.mesh = q
	_shadows.instance_count = PEOPLE.size()
	var m := MultiMeshInstance3D.new()
	m.multimesh = _shadows
	m.material_override = yard._shader_mat("shader_type spatial;\nrender_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;\nvoid fragment() { float r = length(UV * 2.0 - 1.0); ALBEDO = vec3(0.0); ALPHA = .62 * pow(max(1.0 - r, 0.0), 1.3); }")
	m.layers = Dockyard.FLOOR_LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-12, -1, -12), Vector3(24, 3, 20))
	add_child(m)

# --- coming and going ---------------------------------------------------------

# Nobody in the yard.
func clear() -> void:
	here = false
	hype = 0.0
	_over = false
	for p in people:
		p.doing = Doing.AWAY
		p.node.visible = _warm > 0              # drawn once behind the black title, so their first step does not stutter
		if p.prop != null:
			p.prop.visible = _warm > 0

func arrive() -> void:
	if here:
		return
	here = true
	_over = false
	hype = .1
	for p in people:
		p.doing = Doing.COMING
		p.leg = 1
		p.todo = ""
		p.until = 0.0
		p.left = p.wait
		var a: Vector2 = p.route[0]
		p.node.position = Vector3(a.x, 0, a.y)
		p.yaw = _toward(a, p.route[1])
		p.clip = ""

# The fight is on. If the talk was skipped, they are most of the way here already.
func fight_begins() -> void:
	_over = false
	if not here:
		arrive()
		for k in 110:
			for p in people:
				_walk(p, .05)
	hype = maxf(hype, .3)
	_say("oh", -15.0)

func leave() -> void:
	if not here:
		return
	for p in people:
		if p.doing != Doing.AWAY:
			p.doing = Doing.LEAVING
			p.leg = p.route.size() - 2
			p.left = .15 + .42 * ((people.find(p) * 5) % 9) * .7
			p.until = 0.0
			p.todo = ""
	here = false

func _toward(a: Vector2, b: Vector2) -> float:
	return atan2(b.x - a.x, b.y - a.y)

func _walk(p: Dictionary, dt: float) -> void:
	if p.doing != Doing.COMING and p.doing != Doing.LEAVING:
		return
	p.left = float(p.left) - dt
	if p.left > 0.0:
		return
	var n: Node3D = p.node
	var at := Vector2(n.position.x, n.position.z)
	var to: Vector2 = p.route[p.leg]
	var step: float = p.speed * dt
	if at.distance_to(to) <= step + .02:
		if p.doing == Doing.COMING and p.leg == p.route.size() - 1:
			p.doing = Doing.WATCHING
			return
		if p.doing == Doing.LEAVING and p.leg == 0:
			p.doing = Doing.AWAY
			return
		p.leg += 1 if p.doing == Doing.COMING else -1
		return
	p.yaw = lerp_angle(p.yaw, _toward(at, to), minf(1.0, dt * 5.0))
	at = at.move_toward(to, step)
	n.position = Vector3(at.x, 0, at.y)

# --- what they make of it -------------------------------------------------------

func on_hit(dmg: float, blocked: bool, signature: bool, combo: int, down: bool) -> void:
	if not here or _over:
		return
	if blocked:
		hype = minf(1.0, hype + .03)
		_some(.10, ["wince"], .1)
		return
	hype = minf(1.0, hype + .05 + dmg * .006 + (.25 if signature else 0.0) + .05 * combo)
	if signature or combo >= 4:
		_some(.75, ["cheer", "fist", "clap", "gasp_head"], .5)
		_say("cheer", -11.0)
		_flash_t = .6
	elif dmg >= 18.0 or down:
		_some(.55, ["wince", "gasp_mouth", "gasp_head", "fist", "point"], .35)
		_say("ooh", -11.0)
	elif combo >= 2:
		_some(.35, ["fist", "clap", "wince"], .3)
		_say("oh", -13.0)
	else:
		_some(.18, ["wince", "wince", "fist"], .2)
		if _rng.randf() < .4:
			_say("oh", -17.0)

func knockout() -> void:
	if not here or _over:
		return
	_over = true
	hype = 1.0
	_flash_t = 1.5
	for p in people:
		if p.doing == Doing.WATCHING:
			p.todo = "gasp_head" if p.taste < .28 else ["cheer", "cheer", "clap", "fist"][_rng.randi() % 4]
			p.todo_in = .12 + _rng.randf() * .55
	_say("gasp", -9.0)
	_say("cheer", -6.0)

func _some(share: float, moves: Array, within: float) -> void:
	for p in people:
		if p.doing == Doing.WATCHING and p.todo == "" and _clock > p.until and _rng.randf() < share:
			p.todo = moves[_rng.randi() % moves.size()]
			p.todo_in = .10 + _rng.randf() * within

func _say(what: String, db: float) -> void:
	if _clock - float(_last_sound.get(what, -9.0)) < .9:
		return
	_last_sound[what] = _clock
	noise[what] = int(noise.get(what, 0)) + 1
	var v: AudioStreamPlayer = _voices[what]
	v.volume_db = db
	v.pitch_scale = _rng.randf_range(.94, 1.06)
	v.play()

# --- per frame --------------------------------------------------------------------

func _play(p: Dictionary, clip: String, blend: float) -> void:
	if p.clip == clip:
		return
	p.clip = clip
	var ap: AnimationPlayer = p.anim
	ap.play(clip, blend, 1.0 if clip == "walk" else _rng.randf_range(.92, 1.08))
	if ap.get_animation(clip).loop_mode == Animation.LOOP_LINEAR and clip != "walk":
		ap.seek(_rng.randf() * ap.get_animation(clip).length)

func _process(dt: float) -> void:
	dt = minf(dt, .05)
	if _warm > 0:
		_warm -= 1
		if _warm == 0 and not here:
			clear()
		return
	var flow := 1.0 - yard.still                # in the Between even the crowd hangs still
	_clock += dt * flow
	hype = move_toward(hype, .85 if _over else .22, dt * flow * (.10 if hype > .5 else .06))
	_flash_t -= dt
	var mid: Vector3 = (arena.p1.global_position + arena.p2.global_position) * .5
	for i in people.size():
		var p: Dictionary = people[i]
		var n: Node3D = p.node
		n.visible = p.doing != Doing.AWAY
		if p.prop != null:
			p.prop.visible = n.visible
		_shadows.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(n.position.x, .006, n.position.z)) if n.visible else Transform3D(Basis.from_scale(Vector3.ONE * .001), Vector3(0, -5, 0)))
		if not n.visible:
			continue
		p.anim.speed_scale = flow
		if p.doing == Doing.WATCHING:
			_watch(p, mid, dt * flow)
		else:
			var before := n.position
			_walk(p, dt * flow)
			_play(p, "walk" if n.position != before or flow < 1.0 else p.idle, .3)
		n.rotation.y = p.yaw
		if p.prop != null:
			_hold(p, i)
	_listen(dt)

func _watch(p: Dictionary, mid: Vector3, dt: float) -> void:
	var want := _toward(Vector2(p.node.position.x, p.node.position.z), Vector2(mid.x, mid.z))
	var off := absf(angle_difference(p.yaw, want))
	if off > .30:
		p.turning = true
	elif off < .05:
		p.turning = false
	if p.turning:
		p.yaw = rotate_toward(p.yaw, want, dt * minf(1.6, .3 + off * 2.5))
	if p.todo != "":
		p.todo_in -= dt
		if p.todo_in <= 0.0:
			var c: String = p.todo
			p.todo = ""
			if p.hands in STILL_HANDS and c not in ["wince"]:
				return                              # still filming, or holding the umbrella
			_play(p, c, .22)
			var once: bool = p.anim.get_animation(c).loop_mode == Animation.LOOP_NONE
			p.until = _clock + (p.anim.get_animation(c).length - .25 if once else _rng.randf_range(1.3, 2.8) + (2.0 if _over else 0.0))
	elif _clock > p.until:
		_play(p, p.idle, .4)
		if _rng.randf() < dt * (.012 + .10 * maxf(0.0, hype - .45)):          # now and then someone acts on their own
			p.todo = ["clap", "point", "fist", "clap"][_rng.randi() % 4]
			p.todo_in = 0.0

func _hold(p: Dictionary, i: int) -> void:
	var sk: Skeleton3D = p.skel
	var hand: Transform3D = sk.global_transform * sk.get_bone_global_pose(p.hand)
	var turn := Basis(Vector3.UP, p.yaw)
	var n: Node3D = p.prop
	var fist: Vector3 = hand.origin + hand.basis.y.normalized() * .085
	match p.hands:
		"umbrella":
			n.global_transform = Transform3D(turn * Basis(Vector3.RIGHT, -.10 + .02 * sin(_clock * 1.1)) * Basis(Vector3.BACK, .10 + .025 * sin(_clock * .8)), fist)
		"film":
			var up: bool = p.clip == p.idle
			n.global_transform = Transform3D(turn * Basis(Vector3.RIGHT, .12 if up else 1.2), fist + (Vector3(0, .03, 0) if up else Vector3.ZERO))
			n.get_meta("led").set_shader_parameter("flash", 1.0 if _flash_t > 0.0 and fposmod(_clock * 1.7 + i * .37, 1.0) < .06 else 0.0)
		_:
			n.global_position = fist
			var near := 1.0 - clampf((n.global_position.distance_to(p.node.global_position + Vector3(0, p.tall * .9, 0)) - .16) / .25, 0.0, 1.0)
			(n.get_meta("ember") as StandardMaterial3D).albedo_color = Color(1.0, .32, .08) * lerpf(1.2, 4.0, near)

func _listen(dt: float) -> void:
	var there := 0
	var clapping := 0
	for p in people:
		there += 1 if p.doing == Doing.WATCHING else 0
		clapping += 1 if p.clip == "clap" and p.doing == Doing.WATCHING else 0
	var quiet: float = yard.still * 60.0
	_steer("murmur", (-34.0 + 9.0 * hype + 6.0 * there / people.size() if there > 0 else -60.0) - quiet, dt)
	_steer("clapping", (-30.0 + minf(12.0, clapping * 2.2) if clapping > 0 else -60.0) - quiet, dt)
	if quiet > 30.0:
		for n in ["cheer", "ooh", "oh", "gasp"]:
			_voices[n].volume_db = minf(_voices[n].volume_db, -quiet)

func _steer(n: String, db: float, dt: float) -> void:
	var v: AudioStreamPlayer = _voices[n]
	v.volume_db = move_toward(v.volume_db, maxf(db, -60.0), dt * 40.0)
	if v.volume_db > -59.0 and not v.playing:
		v.play(_rng.randf() * v.stream.get_length())
	elif v.volume_db <= -59.0 and v.playing:
		v.stop()

# Where breath shows: mouth, which way it blows. Used by YardLife.
func mouths() -> Array:
	var out := []
	for p in people:
		if p.doing != Doing.AWAY:
			out.append([p.node.position + Vector3(sin(p.yaw) * .13, p.tall * .895, cos(p.yaw) * .13), p.yaw])
	return out
