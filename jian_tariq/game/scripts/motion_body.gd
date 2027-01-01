class_name MotionBody
extends RefCounted
# Plays recorded human motion on a Fighter's skeleton. Fighter keeps deciding position, damage and timing;
# this class only decides how the body looks. Data: data/motion.json, built by 3d/pipeline/motion/bake_moves.py.
#
# A pose is a flat array (fighter space: +z forward, +x the fighter's left, metres):
#   0 hip pos 3 | 3 pelvis quat | 7 chest quat | 11 head quat | 15 l upper arm dir | 18 l forearm dir | 21 r upper arm | 24 r forearm
#   27 l ankle pos | 30 l knee pole | 33 l foot quat | 37 r ankle pos | 40 r knee pole | 43 r foot quat | 47/48 foot contact | 49 limb reach
const STRIDE := 50
const BODY := 47
const QUATS := [3, 7, 11, 33, 43]
const DIRS := [15, 18, 21, 24, 30, 40]
const DATA_PATH := "res://data/motion.json"

static var _data: Dictionary = {}

var fighter: Fighter
var skel: Skeleton3D
var k := 1.0                       # fighter leg length / performer leg length
var _hip_rest := Vector3.ZERO      # hip joint at rest, fighter space with the model at the origin
var _pivot := Vector3.ZERO         # from the hip bone down to the middle of the two thigh joints, which is where the recordings measure the hip
var _ankle_y := .08
var _ball := {}                    # side -> ankle-to-ball offset at rest
var _necks: Array = []             # [bone, share of the way from chest to head]

# --- state, all of it saved for rollback ---
var out := PackedFloat32Array()    # last pose shown
var vel := PackedFloat32Array()    # its rate of change
var off := PackedFloat32Array()    # difference still being blended away after a change of motion
var offv := PackedFloat32Array()
var omega := 18.0
var source := ""
var phase := 0.0                   # walk cycle
var last_pos := Vector3.ZERO
var speed := 0.0                   # signed forward speed, smoothed
var planted := {1: false, -1: false}
var plant := {1: Vector3.ZERO, -1: Vector3.ZERO}   # world position of the ball of the foot
var stepping := {1: 0.0, -1: 0.0}
var springs := PackedFloat32Array()                # 5 springs x (value 3, velocity 3): head, chest, pelvis, arms, hip offset
var fall := ""
var fall_time := 0.0

static func available() -> bool:
	if _data.is_empty() and FileAccess.file_exists(DATA_PATH):
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		for group in ["moves", "clips"]:
			for id in raw[group]:
				raw[group][id] = PackedFloat32Array(raw[group][id])
		for group in ["loops", "falls"]:
			for id in raw[group]:
				raw[group][id]["data"] = PackedFloat32Array(raw[group][id]["data"])
		_data = raw
	return not _data.is_empty()

func _init(f: Fighter) -> void:
	fighter = f
	skel = f._skel
	var bones: Dictionary = f._bone_idx
	var at := func(id: int) -> Vector3: return f.to_local(skel.to_global(skel.get_bone_global_rest(id).origin))
	_hip_rest = at.call(bones["hip"]) - f._model_root.position
	_pivot = (at.call(bones["l_thigh"]) + at.call(bones["r_thigh"])) * .5 - f._model_root.position - _hip_rest
	_pivot.x = 0.0
	_pivot.z = 0.0
	var leg := 0.0
	for side in [1, -1]:
		var p := "l_" if side == 1 else "r_"
		var ankle: Vector3 = at.call(bones[p + "foot"])
		leg += at.call(bones[p + "thigh"]).distance_to(at.call(bones[p + "shin"])) + at.call(bones[p + "shin"]).distance_to(ankle)
		var toe := -1
		for n in ["ball_l", "l_toes", "l_toebase"] if side == 1 else ["ball_r", "r_toes", "r_toebase"]:
			toe = maxi(toe, skel.find_bone(n))
		_ball[side] = (at.call(toe) as Vector3) - ankle if toe >= 0 else Vector3(0, -.06, .12)
	k = leg * .5 / .857
	_ankle_y = f._rest_foot_y
	var chain := []
	var b: int = skel.get_bone_parent(bones["head"])
	while b >= 0 and b != bones["spine2"] and chain.size() < 4:
		if "neck" in skel.get_bone_name(b).to_lower():
			chain.push_front(b)
		b = skel.get_bone_parent(b)
	for i in chain.size():
		_necks.append([chain[i], float(i + 1) / float(chain.size() + 1)])
	reset()

func reset() -> void:
	off.resize(BODY)
	off.fill(0.0)
	offv = off.duplicate()
	vel = off.duplicate()
	springs.resize(30)
	springs.fill(0.0)
	fall = ""
	fall_time = 0.0
	source = ""
	phase = 0.0
	speed = 0.0
	last_pos = fighter.global_position
	out = PackedFloat32Array()
	planted = {1: false, -1: false}
	stepping = {1: 0.0, -1: 0.0}

func save() -> Dictionary:
	return {"out": out.duplicate(), "vel": vel.duplicate(), "off": off.duplicate(), "offv": offv.duplicate(), "omega": omega, "source": source, "phase": phase,
		"last_pos": last_pos, "speed": speed, "planted": planted.duplicate(), "plant": plant.duplicate(), "stepping": stepping.duplicate(),
		"springs": springs.duplicate(), "fall": fall, "fall_time": fall_time}

func restore(s: Dictionary) -> void:
	for key in s:
		var v = s[key]
		set(key, v.duplicate() if v is Dictionary or v is PackedFloat32Array else v)
	if out.size() == STRIDE:
		_pose_skeleton(out)

# --------------------------------------------------------------------------- sampling
func _frame(data: PackedFloat32Array, f: float, wrap: bool) -> PackedFloat32Array:
	var n := data.size() / STRIDE
	var a: int
	var b: int
	if wrap:
		f = fposmod(f, float(n))
		a = int(f) % n
		b = (a + 1) % n
	else:
		f = clampf(f, 0.0, float(n - 1))
		a = int(f)
		b = mini(a + 1, n - 1)
	var w := f - floorf(f)
	var r := data.slice(a * STRIDE, a * STRIDE + STRIDE)
	if w > .001:
		var q := data.slice(b * STRIDE, b * STRIDE + STRIDE)
		_mix(r, q, w)
	_fit(r)
	return r

static func _mix(r: PackedFloat32Array, q: PackedFloat32Array, w: float, from := 0, to := STRIDE) -> void:
	for i in QUATS:
		if i >= from and i < to and r[i] * q[i] + r[i + 1] * q[i + 1] + r[i + 2] * q[i + 2] + r[i + 3] * q[i + 3] < 0.0:
			for j in 4:
				q[i + j] = -q[i + j]
	for i in range(from, to):
		r[i] += (q[i] - r[i]) * w

func _fit(r: PackedFloat32Array) -> void:
	for i in [0, 1, 2, 27, 29, 37, 39]:
		r[i] *= k
	for i in [28, 38]:
		r[i] = (r[i] - .078) * k + _ankle_y

func _loop(id: String, t: float) -> PackedFloat32Array:
	var l: Dictionary = _data["loops"][id]
	return _frame(l["data"], t * 60.0, true)

const IDLES := ["idle_kf", "idle_karate", "idle_mma"]

func _neutral(clock: float) -> PackedFloat32Array:
	var idle: String = IDLES[fighter.stance]
	# a slightly uneven clock keeps the bounce from ticking like a metronome
	var t := clock * (.62 if fighter.stance != 2 else .86) + .10 * sin(clock * .73) + .05 * sin(clock * 1.9)
	var base := _loop(idle, t)
	if fighter.is_blocking:
		var g := _loop("guard", t)
		_mix(base, g, 1.0, 7, 27)
		_mix(base, g, .6, 0, 7)
	return base

func _walk(id: String, neutral: PackedFloat32Array) -> PackedFloat32Array:
	var n: float = _data["loops"][id]["data"].size() / STRIDE
	var r := _frame(_data["loops"][id]["data"], phase * n, true)
	# keep the stance's own width, depth and guard; take the steps and the body's rise and fall from the walk
	var mid := _frame(_data["loops"]["idle_mma"]["data"], 0.0, true)
	for i in [27, 29, 37, 39]:
		r[i] += (neutral[i] - mid[i]) * .8
	r[1] += (neutral[1] - mid[1]) * .75
	_mix(r, neutral, .8, 15, 27)
	_mix(r, neutral, .45, 3, 15)
	return r

# --------------------------------------------------------------------------- entry points used by Fighter
func reach(id: String, t: float) -> float:
	var row: Array = _data["reach"][fighter.roster_id].get(id, [])
	return -1.0 if row.is_empty() else float(row[clampi(roundi(t * 60.0) - 1, 0, row.size() - 1)])

func hit(height: String, side: int, power: float, blocked: bool) -> void:
	# power about 1 for a clean heavy strike. Velocities in rad/s (or m/s for the hip).
	var p := power * (.38 if blocked else 1.0)
	var s := float(side)
	match height:
		"high", "overhead":
			_kick(0, Vector3(-9.0 if height == "high" else 8.0, 7.5 * s, 4.5 * s) * p)
			_kick(1, Vector3(-4.6 if height == "high" else 5.0, 3.6 * s, 1.6 * s) * p)
			_kick(2, Vector3(-1.2, 1.2 * s, 0) * p)
			_kick(4, Vector3(.25 * s, -.45 if height == "high" else -1.3, -.8) * p)
		"low":
			_kick(0, Vector3(3.0, 0, -2.4 * s) * p)
			_kick(1, Vector3(3.8, 0, -4.2 * s) * p)
			_kick(2, Vector3(1.4, 2.2 * s, 3.4 * s) * p)
			_kick(4, Vector3(.7 * s, -1.9, -.2) * p)
		_:
			_kick(0, Vector3(7.5, 1.5 * s, 0) * p)
			_kick(1, Vector3(7.2, 2.6 * s, 0) * p)
			_kick(2, Vector3(-3.4, .8 * s, 0) * p)
			_kick(4, Vector3(0, -1.2, -1.5) * p)
	_kick(3, Vector3(springs[9], springs[10], springs[11]) * -.6)

func _kick(i: int, v: Vector3) -> void:
	for j in 3:
		springs[i * 6 + 3 + j] += v[j]

func start_fall(id: String) -> void:
	fall = id
	fall_time = 0.0
	source = ""

func fall_duration() -> float:
	return float(_data["fall_times"]["up"])

# Root travel during a fall, so the fighter gets up where the body landed.
func fall_step(dt: float) -> Vector3:
	var lie: float = _data["fall_times"]["lie"]
	var r: Array = _data["falls"][fall]["root"]
	var a := smoothstep(0.0, lie, fall_time)
	fall_time += dt
	var b := smoothstep(0.0, lie, fall_time)
	return Vector3(r[0], 0, r[1]) * k * (b - a)

func _fall_pose(lose: bool) -> PackedFloat32Array:
	var times: Dictionary = _data["fall_times"]
	var t := fall_time
	if lose:       # beaten: stay down, breathe, then get no further than one knee
		var rest := 1.1
		var lie: float = times["lie"]
		if t > lie:
			t = lie if t < lie + rest else minf(float(times["kneel"]), lie + (t - lie - rest) * .75)
	var p := _frame(_data["falls"][fall]["data"], t * 60.0, false)
	var r: Array = _data["falls"][fall]["root"]
	var moved := smoothstep(0.0, float(times["lie"]), fall_time) * k
	for i in [0, 27, 37]:
		p[i] -= r[0] * moved
		p[i + 2] -= r[1] * moved
	# real bodies are thicker than the simulated one
	p[1] += .035 * (1.0 - smoothstep(.16, .45, p[1]))
	if lose and fall_time > float(times["lie"]) - .1:
		var b := sin(fighter.anim_clock * 4.2) * smoothstep(0.0, 1.0, fall_time - float(times["lie"]))
		_turn(p, 7, Vector3(-.035 - .035 * b, 0, 0))
		_turn(p, 11, Vector3(.05 * b + .22 * smoothstep(1.2, 1.7, t), 0, 0))
	return p

func step(dt: float, mode := "fight", scene := {}) -> void:
	var travel := fighter.global_position - last_pos
	last_pos = fighter.global_position
	if travel.length() > .6:        # placed somewhere else: nothing to blend from
		travel = Vector3.ZERO
		out = PackedFloat32Array()
	var local := travel * Basis(Vector3.UP, fighter.rotation.y)      # inverse rotation
	speed = lerpf(speed, local.z / dt, 1.0 - exp(-dt * 20.0))
	var id := ""
	var src: PackedFloat32Array
	var blend := 15.0
	var clock := fighter.anim_clock
	if fall != "":
		id = "fall" + fall
		src = _fall_pose(fighter.health <= 0.0)
		blend = 22.0
	elif mode == "scene":
		id = "scene:" + String(scene["id"])
		src = _scene_pose(scene, clock)
		blend = 6.5
	elif fighter.active_move_id != "":
		id = "move:" + fighter.active_move_id + (":" if fighter.move_time > .02 else ";")
		src = _frame(_data["moves"][fighter.active_move_id], fighter.move_time * 60.0, false)
		blend = 27.0
	elif fighter.evade_time > 0.0:
		id = "evade"
		src = _frame(_data["clips"]["duck"], lerpf(6.0, 40.0, 1.0 - fighter.evade_time / .29), false)
		blend = 26.0
	else:
		src = _neutral(clock)
		id = IDLES[fighter.stance] + ("guard" if fighter.is_blocking else "")
		var side := "walk_f" if speed > 0.0 else "walk_b"
		if absf(speed) > (.30 if source.begins_with("walk") else .55):
			var l: Dictionary = _data["loops"][side]
			if not source.begins_with(side):
				phase = 0.0
			phase = fposmod(phase + absf(local.z) / (absf(float(l["move"][1])) * k), 1.0)
			src = _walk(side, src)
			id = side + id
			blend = 20.0
		elif source.begins_with("move") or source.begins_with("fall"):
			blend = 11.0
	if mode == "victory" and fighter.active_move_id == "":
		id = "victory"
		_raise_fist(src, clock)
		blend = 7.0
	_advance(dt, src, id, blend)

func _advance(dt: float, src: PackedFloat32Array, id: String, blend: float) -> void:
	# springs: reactions to being hit
	var stiff := [12.5, 11.0, 12.0, 8.5, 10.0]
	var damp := [.42, .52, .62, .45, .62]
	for i in 5:
		for j in 3:
			var a := i * 6 + j
			var goal := springs[6 + j] if i == 3 else 0.0       # arms trail the chest
			var w: float = stiff[i]
			springs[a + 3] += (-(springs[a] - goal) * w * w - 2.0 * damp[i] * w * springs[a + 3]) * dt
			springs[a] += springs[a + 3] * dt
	if fall == "":
		_turn(src, 3, _spring(2, .5))
		_turn(src, 7, _spring(1, .85))
		_turn(src, 11, _spring(0, .9) + _spring(1, .85) * .6)
		var lag := _spring(3, .9)
		var q := Quaternion(lag.normalized(), lag.length()) if lag.length() > .001 else Quaternion.IDENTITY
		for i in [15, 18, 21, 24]:
			var d := q * Vector3(src[i], src[i + 1], src[i + 2])
			src[i] = d.x
			src[i + 1] = d.y
			src[i + 2] = d.z
		var h := _spring(4, .16)
		src[0] += h.x
		src[1] += minf(0.0, h.y)
		src[2] += h.z
	# change of motion: remember the gap in position and speed, then let it melt away
	var fresh := out.size() != STRIDE
	if fresh:
		off.fill(0.0)
		offv.fill(0.0)
		vel.fill(0.0)
	elif id != source:
		for i in QUATS:
			if out[i] * src[i] + out[i + 1] * src[i + 1] + out[i + 2] * src[i + 2] + out[i + 3] * src[i + 3] < 0.0:
				for j in 4:
					src[i + j] = -src[i + j]
		for i in BODY:
			off[i] = out[i] - src[i]
			offv[i] = clampf(vel[i], -9.0, 9.0) * .8
		omega = blend
	source = id
	var prev := out
	var e := exp(-omega * dt)
	for i in BODY:
		var c := (offv[i] + omega * off[i]) * dt
		off[i] = (off[i] + c) * e
		offv[i] = (offv[i] - omega * c) * e
	for i in QUATS:      # stay on the same side of the quaternion sphere as last frame
		if not fresh and prev[i] * src[i] + prev[i + 1] * src[i + 1] + prev[i + 2] * src[i + 2] + prev[i + 3] * src[i + 3] < -.0001:
			for j in 4:
				src[i + j] = -src[i + j]
	for i in BODY:
		src[i] += off[i]
	for i in QUATS:
		var q := Vector4(src[i], src[i + 1], src[i + 2], src[i + 3]).normalized()
		for j in 4:
			src[i + j] = q[j]
	for i in DIRS:
		var d := Vector3(src[i], src[i + 1], src[i + 2]).normalized()
		for j in 3:
			src[i + j] = d[j]
	_plant_feet(src, dt, fresh)
	if not fresh:
		for i in BODY:
			vel[i] = lerpf(vel[i], (src[i] - prev[i]) / dt, .7)
	out = src
	_pose_skeleton(out)

func _spring(i: int, limit: float) -> Vector3:
	return Vector3(springs[i * 6], springs[i * 6 + 1], springs[i * 6 + 2]).limit_length(limit)

static func _turn(p: PackedFloat32Array, i: int, rot: Vector3) -> void:
	var a := rot.length()
	if a < .0005:
		return
	var q := Quaternion(rot / a, a) * Quaternion(p[i], p[i + 1], p[i + 2], p[i + 3]).normalized()
	p[i] = q.x
	p[i + 1] = q.y
	p[i + 2] = q.z
	p[i + 3] = q.w

static func _q(p: PackedFloat32Array, i: int) -> Quaternion:
	return Quaternion(p[i], p[i + 1], p[i + 2], p[i + 3]).normalized()

static func _v(p: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(p[i], p[i + 1], p[i + 2])

# --------------------------------------------------------------------------- feet that stay where they are put
func _plant_feet(p: PackedFloat32Array, dt: float, fresh: bool) -> void:
	for side in [1, -1]:
		var i := 27 if side == 1 else 37
		var turn := Basis(_q(p, i + 6))
		var ball: Vector3 = _v(p, i) + turn * _ball[side]
		var floor_y: float = _ankle_y + _ball[side].y
		var world := fighter.to_global(ball)
		var on := p[47 if side == 1 else 48] > .5 and fall == ""
		if fresh:
			planted[side] = on
			plant[side] = world
			stepping[side] = 0.0
		if stepping[side] > 0.0:
			stepping[side] = maxf(0.0, stepping[side] - dt)
			var u: float = 1.0 - stepping[side] / .17
			var goal := world
			world = (plant[side] as Vector3).lerp(goal, smoothstep(0.0, 1.0, u))
			world.y += .045 * sin(PI * u)
			if stepping[side] <= 0.0 and on:
				planted[side] = true
				plant[side] = goal
		elif planted[side]:
			var gap := Vector2(world.x - plant[side].x, world.z - plant[side].z).length()
			var busy: bool = stepping[-side] > 0.0
			if not on:
				_release(side, i, world)
				world = plant[side]
			elif gap > (.26 if busy else .075):
				planted[side] = false
				stepping[side] = .17
				world = plant[side]
			else:
				world = Vector3(plant[side].x, world.y, plant[side].z)
		elif on and world.y < fighter.global_position.y + floor_y + .03:
			planted[side] = true
			plant[side] = world
		var b := fighter.to_local(world)
		b.y = maxf(b.y, floor_y)
		var ankle: Vector3 = b - turn * _ball[side]
		if fall == "":
			ankle.y = maxf(ankle.y, _ankle_y * .9)
			_stop_at_opponent(p, i, ankle)
		for j in 3:
			p[i + j] = p[i + j] if fall != "" and j != 1 else ankle[j]

# The foot leaves the ground from where it really stood, not from where the recording had it.
func _release(side: int, i: int, world: Vector3) -> void:
	planted[side] = false
	var d := fighter.to_local(plant[side]) - fighter.to_local(world)
	off[i] += d.x
	off[i + 2] += d.z

func _stop_at_opponent(p: PackedFloat32Array, i: int, ankle: Vector3) -> void:
	var foe := fighter.opponent
	if foe == null or foe.down_time > 0.0 or ankle.y < .22 or fighter.active_move_id == "":
		return
	var o := fighter.to_local(foe.global_position)
	if o.z < .3 or absf(ankle.x - o.x) > .42:
		return
	var over := ankle.z - (o.z - .17)
	if over > 0.0:           # the kick lands on the body: the knee gives and the hips stay back
		ankle.z -= over
		p[2] -= over * .35

# --------------------------------------------------------------------------- skeleton
func _pose_skeleton(p: PackedFloat32Array) -> void:
	var f := fighter
	var root := f._model_root
	skel.reset_bone_poses()
	root.rotation = Vector3.ZERO
	var pel := _q(p, 3)
	var hip := _v(p, 0) - pel * _pivot
	root.position = hip - _hip_rest
	# never ask a leg to be longer than it is
	if fall == "" or fall_time > 1.0:
		for side in [1, -1]:
			var i := 27 if side == 1 else 37
			var key := "l_thigh" if side == 1 else "r_thigh"
			var joint: Vector3 = hip + pel * (f.to_local(skel.to_global(skel.get_bone_global_rest(f._bone_idx[key]).origin)) - root.position - _hip_rest)
			var d := joint - _v(p, i)
			if p[i + 1] > _ankle_y + .10 and fall == "":
				continue
			var l: Vector2 = f._leg_lengths[side]
			var room := sqrt(maxf(.01, pow((l.x + l.y) * .997, 2.0) - d.x * d.x - d.z * d.z))
			root.position.y -= maxf(0.0, d.y - room)
	var c := f._char_to_skel_basis()
	var chest := _q(p, 7)
	var head := _q(p, 11)
	_set_global(f._bone_idx["hip"], c, pel)
	_set_global(f._bone_idx["pelvis"], c, pel)
	_set_global(f._bone_idx["spine1"], c, pel.slerp(chest, .45))
	_set_global(f._bone_idx["spine2"], c, chest)
	for n in _necks:
		_set_global(n[0], c, chest.slerp(head, n[1]))
	_set_global(f._bone_idx["head"], c, head)
	f._aim_bone_char("l_upperarm", _v(p, 15))
	f._aim_bone_char("l_forearm", _v(p, 18))
	f._aim_bone_char("r_upperarm", _v(p, 21))
	f._aim_bone_char("r_forearm", _v(p, 24))
	if fall == "":
		f._clamp_arms_to_opponent()
	else:
		_hands_on_floor()
	if fall != "":        # a longer thigh than the performer's must not push the kneeling knee into the floor
		var sink := 0.0
		for side in [1, -1]:
			var i := 27 if side == 1 else 37
			var s := "l_" if side == 1 else "r_"
			f._two_bone(s, f._joint(s + "thigh"), _v(p, i), _v(p, i + 3), f._leg_lengths[side])
			sink = maxf(sink, .062 - f._joint(s + "shin").y)
		root.position.y += sink * 1.25
	for side in [1, -1]:
		var i := 27 if side == 1 else 37
		var s := "l_" if side == 1 else "r_"
		f._two_bone(s, f._joint(s + "thigh"), _v(p, i), _v(p, i + 3), f._leg_lengths[side])
		_set_global(f._bone_idx[s + "foot"], c, _q(p, i + 6))
	f._finish_pose()

func _hands_on_floor() -> void:
	for s in ["l_", "r_"]:
		var sh := fighter._joint(s + "upperarm")
		var el := fighter._joint(s + "forearm")
		var hd := fighter._joint(s + "hand")
		if el.y < .055:
			var v := el - sh
			v.y += .055 - el.y
			fighter._aim_bone_char(s + "upperarm", v.normalized())
			el = fighter._joint(s + "forearm")
			hd = fighter._joint(s + "hand")
		if hd.y < .045:
			var v := hd - el
			v.y += .045 - hd.y
			fighter._aim_bone_char(s + "forearm", v.normalized())

func _set_global(id: int, c: Basis, q: Quaternion) -> void:
	var parent := skel.get_bone_parent(id)
	var pb := skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var rest := skel.get_bone_global_rest(id).basis.orthonormalized()
	skel.set_bone_pose_rotation(id, (pb.inverse() * (c * Basis(q) * c.inverse()) * rest).get_rotation_quaternion().normalized())

# --------------------------------------------------------------------------- acting
func _raise_fist(p: PackedFloat32Array, clock: float) -> void:
	var b := sin(clock * 2.6)
	var set_dir := func(i: int, v: Vector3):
		v = v.normalized()
		for j in 3:
			p[i + j] = v[j]
	set_dir.call(21, Vector3(-.35, .85 + .06 * b, .32))
	set_dir.call(24, Vector3(-.18, .94, .25))
	set_dir.call(15, Vector3(.45, -.72, .30))
	set_dir.call(18, Vector3(.12, .10 + .05 * b, .92))
	_turn(p, 7, Vector3(-.10 + .03 * b, -.10, 0))
	_turn(p, 11, Vector3(-.12, .12, 0))

# Story poses are authored as angles and directions; the feet and breathing come from the recordings.
func _scene_pose(s: Dictionary, clock: float) -> PackedFloat32Array:
	var a: Dictionary = s["pose"]
	var r: PackedFloat32Array
	var walking: float = s["walk"]
	if String(s["id"]) == "guard":
		return _neutral(clock)
	if walking > 0.0:
		r = _frame(_data["loops"]["walk"]["data"], phase * _data["loops"]["walk"]["data"].size() / STRIDE, true)
		phase = fposmod(phase + absf(walking) * s["dt"] / (float(_data["loops"]["walk"]["move"][1]) * k), 1.0)
	else:
		r = _loop("stand", clock)
	var pel := Quaternion(Vector3.UP, deg_to_rad(a.get("pelvis_yaw", 0.0)))
	var pitch := deg_to_rad(a.get("torso_pitch", 0.0))
	var chest := pel * Quaternion(Vector3.UP, deg_to_rad(a.get("torso_yaw", 0.0))) * Quaternion(Vector3.RIGHT, pitch)
	var head := chest * Quaternion(Vector3.UP, deg_to_rad(a.get("head_yaw", 0.0)))
	var w := .35 if walking > 0.0 else 1.0
	_turn_to(r, 3, pel, w)
	_turn_to(r, 7, chest, w)
	_turn_to(r, 11, head, w)
	var arms := .45 if walking > 0.0 else 1.0
	for pair in [[15, "lu"], [18, "lf"], [21, "ru"], [24, "rf"]]:
		var v: Vector3 = _v(r, pair[0]).lerp(a[pair[1]], arms).normalized()
		for j in 3:
			r[pair[0] + j] = v[j]
	var kneel := String(s["id"]) == "kneel"
	if walking <= 0.0:
		r[1] -= clampf(float(a.get("hip_drop", 0.0)), 0.0, .47) - .02
		var shift: Vector3 = a.get("hip_shift", Vector3.ZERO)
		r[0] += shift.x * .48
		r[2] += shift.z * .48
	if kneel:
		var feet := [.13, _ankle_y, .27, -.12, _ankle_y + .045, -.36]
		for j in 3:
			r[27 + j] = feet[j]
			r[37 + j] = feet[3 + j]
		_turn_to(r, 43, Quaternion(Vector3.RIGHT, .95), 1.0)
	return r

static func _turn_to(p: PackedFloat32Array, i: int, q: Quaternion, w: float) -> void:
	# lay an authored rotation over the recorded sway
	var r := Quaternion.IDENTITY.slerp(q, w) * _q(p, i)
	p[i] = r.x
	p[i + 1] = r.y
	p[i + 2] = r.z
	p[i + 3] = r.w
