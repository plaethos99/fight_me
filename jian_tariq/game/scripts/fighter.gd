class_name Fighter
extends Node3D

signal move_event(fighter_name: String, text: String, color: Color)
signal hit_landed(attacker: Fighter, defender: Fighter, damage: float, blocked: bool, hit_pos: Vector3, label: String)

@export var fighter_name := "Jian"
@export var is_player := true
@export var mirror_tint := false
@export var model_path := "res://models/jian_gpt.glb"
@export var specialty: int = StanceData.Stance.KUNG_FU
var roster_id := "jian"
var discipline := "Wushu / Kung Fu"
var passive_name := "Flowing Chain"
var passive_desc := "Wider Kung Fu branch window"
var sig_move_id := "sig_jian_dragon_palm"
var custom_tint := Color(1.0, 1.0, 1.0)
var custom_tint_mix := 0.0
var speed_mult := 1.0
var dmg_mult := 1.0
var guard_chip_mult := 1.0
var evade_cd_mult := 1.0
var counter_bonus := 0.25
var armor_heavy := false
var combo_ramp := 0.0
var branch_window_bonus := 0.0

var stance: int = StanceData.Stance.KUNG_FU
var health := 100.0
var max_health := 100.0
var skill_meter := 50.0
var consecutive_hits := 0
var facing := 1.0 # +1 faces +X (right), -1 faces -X (left)
var opponent: Fighter = null

# Movement & Combat State
var velocity := Vector3.ZERO
var is_blocking := false
var active_move_id := ""
var move_time := 0.0
var move_hit_done := false
var hitstun_time := 0.0
var hitstun_heavy := false
var anim_clock := 0.0

var ai_mode := 0 # 0=Passive, 1=Auto-Guard, 2=Sparring AI
var ai_timer := 0.8
var ai_waiting := 0.0               # how long the opponent has done nothing
var evade_time := 0.0
var evade_cooldown := 0.0
var counter_time := 0.0
var down_time := 0.0
var _counter_strike := false

var _moves: Dictionary = {}
var _sig_moves: Dictionary = {}
var _model_root: Node3D = null
var motion: MotionBody = null       # recorded motion; null keeps the older key-pose animation
var _skel: Skeleton3D = null
var _bone_idx: Dictionary = {}
var _rest_global_dir: Dictionary = {} # bone_name -> Vector3 rest direction in skeleton space
var _g9_fingers: Array = []      # [bone, rest rotation, local curl axis, full-fist angle]
var _rest_hip_y := 0.95
var _rest_foot_y := 0.08
var _cur_pose: Dictionary = {}

# The same for every fighter, whichever animation they use: versus play must be even. Matches "up" in data/motion.json.
const KNOCKDOWN_TIME := 2.1
# Fighters on recorded motion. One left out falls back to the older key-pose animation.
const MOTION_FIGHTERS := ["jian", "tariq", "elena", "amara", "vikram", "freja", "bintang", "tane", "nadia", "mateo"]
const MODEL_PATH := "res://models/jian_gpt.glb"

# Canonical bone name -> candidate skeleton bone names (supports both MPFB Human.rig and Daz G9!)
const BONE_ALIASES := {
	"hip": ["hip", "pelvis", "Root"],
	"pelvis": ["pelvis", "hip"],
	"spine1": ["spine1", "spine_01"],
	"spine2": ["spine2", "spine_02"],
	"head": ["head"],
	"l_upperarm": ["l_upperarm", "upperarm_l"],
	"l_forearm": ["l_forearm", "lowerarm_l"],
	"l_hand": ["l_hand", "hand_l"],
	"r_upperarm": ["r_upperarm", "upperarm_r"],
	"r_forearm": ["r_forearm", "lowerarm_r"],
	"r_hand": ["r_hand", "hand_r"],
	"l_thigh": ["l_thigh", "thigh_l"],
	"l_shin": ["l_shin", "calf_l"],
	"l_foot": ["l_foot", "foot_l"],
	"r_thigh": ["r_thigh", "thigh_r"],
	"r_shin": ["r_shin", "calf_r"],
	"r_foot": ["r_foot", "foot_r"],
}

func _ready() -> void:
	_moves = StanceData.get_moves()
	_sig_moves = StanceData.get_signature_moves()
	_cur_pose = StanceData.get_idle_pose(stance, 0.0)
	_load_model()

func _get_move(id: String) -> Dictionary:
	if _moves.has(id):
		return _moves[id]
	return _sig_moves.get(id, {})

func _load_model() -> void:
	var scene: PackedScene = load(model_path)
	if scene == null:
		push_error("Could not load fighter model: " + model_path)
		return
	_model_root = scene.instantiate()
	add_child(_model_root)
	# Stop any embedded glTF AnimationPlayer so our procedural stance/move rig drives cleanly
	for n in _find_all(_model_root):
		if n is MeshInstance3D and n.mesh != null:
			_register_flex(n)
			_apply_organic_materials(n)
		if n is AnimationPlayer:
			n.stop()
	_skel = _find_skeleton(_model_root)
	if _skel == null:
		push_error("No Skeleton3D found in " + MODEL_PATH)
		return

	# Apply custom roster tint (e.g. Kenji Karate palette) or mirror-match cool-indigo palette shift
	var apply_tint := mirror_tint or custom_tint_mix > 0.001
	var tint_col := Color(0.32, 0.42, 0.72) if mirror_tint else custom_tint
	var tint_w := 0.35 if mirror_tint else custom_tint_mix
	if apply_tint:
		for n in _find_all(_model_root):
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				for s in range(mi.get_surface_override_material_count()):
					var mat := mi.get_active_material(s)
					if mat is StandardMaterial3D:
						var dup := mat.duplicate() as StandardMaterial3D
						if not ("skin" in dup.resource_name.to_lower() or "face" in dup.resource_name.to_lower() or "head" in dup.resource_name.to_lower() or "body" in dup.resource_name.to_lower()):
							dup.albedo_color = dup.albedo_color.lerp(tint_col, tint_w)
						mi.set_surface_override_material(s, dup)
	FighterLook.dress(_find_all(_model_root), model_path, Color(tint_col, tint_w) if apply_tint else Color(0, 0, 0, 0))

	_skel.reset_bone_poses()
	for canon in BONE_ALIASES.keys():
		for cand in BONE_ALIASES[canon]:
			var idx := _skel.find_bone(cand)
			if idx != -1:
				_bone_idx[canon] = idx
				break

	# Measure rest limb directions in skeleton space (parent -> child)
	var pairs := [
		["l_upperarm", "l_forearm"], ["l_forearm", "l_hand"],
		["r_upperarm", "r_forearm"], ["r_forearm", "r_hand"],
		["l_thigh", "l_shin"], ["l_shin", "l_foot"],
		["r_thigh", "r_shin"], ["r_shin", "r_foot"],
	]
	for pair in pairs:
		var a: String = pair[0]
		var b: String = pair[1]
		if _bone_idx.has(a) and _bone_idx.has(b):
			var pa := _skel.get_bone_global_rest(_bone_idx[a]).origin
			var pb := _skel.get_bone_global_rest(_bone_idx[b]).origin
			_rest_global_dir[a] = (pb - pa).normalized()

	_setup_g9_fingers()
	if _bone_idx.has("hip"):
		_rest_hip_y = _skel.get_bone_global_rest(_bone_idx["hip"]).origin.y
	if _bone_idx.has("l_foot"):
		_rest_foot_y = (_skel.global_transform * _skel.get_bone_global_rest(_bone_idx["l_foot"]).origin).y

# Genesis 9 fighters name their fingers l_index1..l_pinky3 and have no shared curl axis,
# so the axis of every joint is worked out from the hand's own rest shape.
func _setup_g9_fingers() -> void:
	_g9_fingers.clear()
	for side in ["l_", "r_"]:
		var ids := {}
		for n in ["hand", "index1", "mid1", "pinky1", "thumb1", "thumb2", "thumb3"]:
			ids[n] = _skel.find_bone(side + n)
			if ids[n] < 0:
				return
		var at := func(n: String) -> Vector3: return _skel.get_bone_global_rest(ids[n]).origin
		var along: Vector3 = (at.call("mid1") - at.call("hand")).normalized()
		var across: Vector3 = at.call("pinky1") - at.call("index1")
		across = (across - along * across.dot(along)).normalized()
		var inward := Vector3(-signf(at.call("hand").x) * .5, -1.0, 0.0)
		var axis := across if across.cross(along).dot(inward) > 0.0 else -across
		var palm := axis.cross(along).normalized()
		for finger in ["index", "mid", "ring", "pinky"]:
			for seg in [1, 2, 3]:
				_add_g9_joint(side + finger + str(seg), axis, [1.25, 1.65, 1.05][seg - 1])
		var tdir: Vector3 = (at.call("thumb3") - at.call("thumb1")).normalized()
		var taxis := tdir.cross((palm * .75 + across * .65).normalized()).normalized()
		for seg in [1, 2, 3]:
			_add_g9_joint(side + "thumb" + str(seg), taxis, [.35, .55, .75][seg - 1])

func _add_g9_joint(bone_name: String, axis: Vector3, amount: float) -> void:
	var id := _skel.find_bone(bone_name)
	if id >= 0:
		var local := (_skel.get_bone_global_rest(id).basis.orthonormalized().inverse() * axis).normalized()
		_g9_fingers.append([id, _skel.get_bone_rest(id).basis.get_rotation_quaternion(), local, amount])

func _apply_organic_materials(mi: MeshInstance3D) -> void:
	var nlow := mi.name.to_lower()
	for s in range(mi.get_surface_override_material_count()):
		var mat := mi.get_active_material(s)
		if not (mat is StandardMaterial3D):
			continue
		var dup := mat.duplicate() as StandardMaterial3D
		var mlow := dup.resource_name.to_lower()
		var tag := nlow + " " + mlow
		if "hair" in tag or "eyebrow" in tag or "scalp" in tag or "eyelash" in tag:
			dup.roughness = maxf(dup.roughness, 0.62)
			dup.metallic = 0.0
			dup.metallic_specular = 0.25
		elif "skin" in tag or "body" in tag or "face" in tag or "ear" in tag or "lip" in tag:
			dup.roughness = clampf(dup.roughness, 0.48, 0.60)
			dup.metallic = 0.0
			dup.metallic_specular = 0.36
			dup.subsurf_scatter_enabled = true
			dup.subsurf_scatter_strength = 0.25
			dup.subsurf_scatter_skin_mode = true
		elif "shoe" in tag or "boot" in tag or "leather" in tag:
			dup.roughness = clampf(dup.roughness, 0.52, 0.66)
			dup.metallic = 0.0
			dup.metallic_specular = 0.42
		else:
			# Cotton, linen, hemp, trousers, wraps, vests: matte organic cloth response
			dup.roughness = maxf(dup.roughness, 0.86)
			dup.metallic = 0.0
			dup.metallic_specular = 0.18
		mi.set_surface_override_material(s, dup)

func _find_all(node: Node) -> Array:
	var out := [node]
	for c in node.get_children():
		out.append_array(_find_all(c))
	return out

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for c in node.get_children():
		var s := _find_skeleton(c)
		if s != null:
			return s
	return null

func reset_fighter(pos: Vector3, face_dir: float, start_stance: int = StanceData.Stance.KUNG_FU) -> void:
	global_position = pos
	facing = face_dir
	rotation.y = facing * PI * .5
	anim_clock = 0.0
	evade_time = 0.0
	evade_cooldown = 0.0
	down_time = 0.0
	counter_time = 0.0
	ai_timer = .8
	ai_waiting = 0.0
	_counter_strike = false
	_model_root.rotation = Vector3.ZERO
	_scene_feet.clear()
	_scene_pitch.clear()
	_scene_drop = .32
	stance = start_stance
	_grip = .9 if stance != StanceData.Stance.KUNG_FU else .15
	_reset_feet()
	health = max_health
	skill_meter = 50.0
	consecutive_hits = 0
	velocity = Vector3.ZERO
	is_blocking = false
	active_move_id = ""
	move_time = 0.0
	move_hit_done = false
	hitstun_time = 0.0
	_cur_pose = StanceData.get_idle_pose(stance, 0.0)
	_setup_motion()
	if motion != null:
		motion.reset()
		motion.step(1.0 / 60.0)
		return
	_apply_pose_to_skeleton(_cur_pose)

func _setup_motion() -> void:
	var wanted: bool = roster_id in MOTION_FIGHTERS and MotionBody.available()
	if not wanted:
		motion = null
	elif motion == null or motion.skel != _skel:
		_model_root.position = Vector3.ZERO
		motion = MotionBody.new(self)

func set_stance(new_stance: int) -> void:
	if active_move_id != "" or hitstun_time > 0.0 or health <= 0. or new_stance == stance:
		return
	stance = new_stance
	move_event.emit(fighter_name, "STANCE: " + StanceData.STANCE_NAMES[stance], StanceData.STANCE_COLORS[stance])

func in_branch_window() -> bool:
	if active_move_id == "":
		return false
	var m: Dictionary = _get_move(active_move_id)
	if not m.has("branch_start"):
		return false
	if m.has("branch_specialty") and int(m["branch_specialty"]) != specialty:
		return false
	return move_time >= m["branch_start"] and move_time <= float(m["branch_end"]) + branch_window_bonus

func trigger_light() -> void:
	if hitstun_time > 0.0 or health <= 0.0:
		return
	# Kung Fu Branching Specialty: Light input in branch window -> Quick Low Sweep!
	if in_branch_window():
		var m: Dictionary = _moves[active_move_id]
		if m.has("branch_light"):
			_start_move(m["branch_light"])
			return
	if active_move_id != "":
		return
	match stance:
		StanceData.Stance.KUNG_FU:
			_start_move("kf_chain_palm")
		StanceData.Stance.KARATE:
			_start_move("karate_gyaku_zuki")
		StanceData.Stance.MMA:
			_start_move("mma_jab_cross")

func trigger_heavy() -> void:
	if hitstun_time > 0.0 or health <= 0.0:
		return
	# Kung Fu Branching Specialty: Heavy input in branch window -> Delayed High Crane Snap!
	if in_branch_window():
		var m: Dictionary = _moves[active_move_id]
		if m.has("branch_heavy"):
			_start_move(m["branch_heavy"])
			return
	if active_move_id != "":
		return
	match stance:
		StanceData.Stance.KUNG_FU:
			_start_move("kf_crescent_kick")
		StanceData.Stance.KARATE:
			_start_move("karate_yoko_geri")
		StanceData.Stance.MMA:
			_start_move("mma_switch_knee")

func trigger_kick() -> void:
	if hitstun_time > 0.0 or health <= 0.0:
		return
	if in_branch_window():
		var m: Dictionary = _moves[active_move_id]
		if m.has("branch_kick"):
			_start_move(m["branch_kick"])
			return
	if active_move_id != "":
		return
	match stance:
		StanceData.Stance.KUNG_FU:
			_start_move("kf_lotus_snap")
		StanceData.Stance.KARATE:
			_start_move("karate_mawashi_geri")
		StanceData.Stance.MMA:
			_start_move("mma_roundhouse")

func configure_profile(profile: Dictionary, is_mirror: bool) -> void:
	roster_id = String(profile["id"])
	fighter_name = String(profile["name"])
	discipline = String(profile.get("discipline", StanceData.STANCE_NAMES[int(profile["specialty"])]))
	passive_name = String(profile.get("passive_name", ""))
	passive_desc = String(profile.get("passive_desc", ""))
	sig_move_id = String(profile.get("sig_move", "sig_jian_dragon_palm"))
	specialty = int(profile["specialty"])
	model_path = String(profile["model"])
	custom_tint = profile.get("tint", Color(1.0, 1.0, 1.0))
	custom_tint_mix = float(profile.get("tint_mix", 0.0))
	max_health = float(profile.get("max_hp", 100.0))
	speed_mult = float(profile.get("speed_mult", 1.0))
	dmg_mult = float(profile.get("dmg_mult", 1.0))
	guard_chip_mult = float(profile.get("guard_chip_mult", 1.0))
	evade_cd_mult = float(profile.get("evade_cd_mult", 1.0))
	counter_bonus = float(profile.get("counter_bonus", 0.25))
	armor_heavy = bool(profile.get("armor_heavy", false))
	combo_ramp = float(profile.get("combo_ramp", 0.0))
	branch_window_bonus = float(profile.get("branch_window_bonus", 0.0))
	mirror_tint = is_mirror
	if _model_root != null:
		_model_root.free()
		_model_root = null
	_skel = null
	_bone_idx.clear()
	_rest_global_dir.clear()
	_flex_targets.clear()
	_load_model()

func trigger_signature_skill() -> bool:
	if health <= 0.0 or hitstun_time > 0.0 or active_move_id != "":
		return false
	if skill_meter < 50.0 or not _sig_moves.has(sig_move_id):
		if skill_meter < 50.0:
			move_event.emit(fighter_name, "NEED 50 SKILL METER (%d/50)" % int(skill_meter), Color(0.85, 0.55, 0.45))
		return false
	skill_meter = maxf(0.0, skill_meter - 50.0)
	_start_move(sig_move_id)
	return true

func trigger_cross_style_combo() -> void:
	if health <= 0.0 or hitstun_time > 0.0 or active_move_id != "":
		return
	if specialty == StanceData.Stance.MMA and _moves.has("combo_mma_to_karate"):
		_start_move("combo_mma_to_karate")
	elif specialty == StanceData.Stance.KARATE and _moves.has("combo_karate_to_mma"):
		_start_move("combo_karate_to_mma")
	else:
		_start_move("combo_karate_to_kungfu")

func trigger_unlocked_combo(prog: ProgressionManager, is_competitive_2p := false) -> bool:
	if health <= 0.0 or hitstun_time > 0.0 or active_move_id != "":
		return false
	var cid := prog.combo_for_stance(stance)
	if cid == "" or not _moves.has(cid):
		return false
	if not prog.is_combo_unlocked(cid, is_competitive_2p):
		var req := prog.required_level_for_stance(stance)
		move_event.emit(fighter_name, "LOCKED: Clear Level %d (F%d) to unlock" % [req, 4 + req], Color(0.85, 0.45, 0.45))
		return false
	_start_move(cid)
	return true

func apply_input_frame(frame: Dictionary, prog: ProgressionManager = null, is_competitive_2p := true) -> void:
	var st_req := int(frame.get("st", -1))
	if st_req >= 0:
		set_stance(st_req)
	if bool(frame.get("e", false)):
		evade()
	if bool(frame.get("l", false)):
		trigger_light()
	elif bool(frame.get("h", false)):
		trigger_heavy()
	elif bool(frame.get("k", false)):
		trigger_kick()
	elif bool(frame.get("c", false)):
		trigger_cross_style_combo()
	elif bool(frame.get("u", false)) and prog != null:
		trigger_unlocked_combo(prog, is_competitive_2p)
	elif bool(frame.get("s", false)):
		trigger_signature_skill()

func save_state() -> Dictionary:
	return {
		"pos": global_position,
		"rot_y": rotation.y,
		"facing": facing,
		"stance": stance,
		"health": health,
		"skill_meter": skill_meter,
		"consecutive_hits": consecutive_hits,
		"velocity": velocity,
		"is_blocking": is_blocking,
		"active_move_id": active_move_id,
		"move_time": move_time,
		"move_hit_done": move_hit_done,
		"hitstun_time": hitstun_time,
		"hitstun_heavy": hitstun_heavy,
		"anim_clock": anim_clock,
		"evade_time": evade_time,
		"evade_cooldown": evade_cooldown,
		"counter_time": counter_time,
		"down_time": down_time,
		"_counter_strike": _counter_strike,
		"_grip": _grip,
		"_anchors": _anchors.duplicate(true),
		"_plant_offset": _plant_offset,
		"_pivot_origin": _pivot_origin,
		"_pivot_yaw": _pivot_yaw,
		"_plant_turn": _plant_turn,
		"_swing_side": _swing_side,
		"_swing_elapsed": _swing_elapsed,
		"_swing_origin": _swing_origin,
		"_last_position": _last_position,
		"_kick_side": _kick_side,
		"_last_kick_foot_pos": _last_kick_foot_pos,
		"_cur_pose": _cur_pose.duplicate(true),
		"motion": motion.save() if motion != null else {},
		"model_rot": _model_root.rotation if _model_root != null else Vector3.ZERO,
		"model_pos": _model_root.position if _model_root != null else Vector3.ZERO,
	}

func load_state(s: Dictionary) -> void:
	global_position = s["pos"]
	rotation.y = float(s["rot_y"])
	facing = float(s["facing"])
	stance = int(s["stance"])
	health = float(s["health"])
	skill_meter = float(s.get("skill_meter", 50.0))
	consecutive_hits = int(s.get("consecutive_hits", 0))
	velocity = s["velocity"]
	is_blocking = bool(s["is_blocking"])
	active_move_id = String(s["active_move_id"])
	move_time = float(s["move_time"])
	move_hit_done = bool(s["move_hit_done"])
	hitstun_time = float(s["hitstun_time"])
	hitstun_heavy = bool(s["hitstun_heavy"])
	anim_clock = float(s["anim_clock"])
	evade_time = float(s["evade_time"])
	evade_cooldown = float(s["evade_cooldown"])
	counter_time = float(s["counter_time"])
	down_time = float(s["down_time"])
	_counter_strike = bool(s["_counter_strike"])
	_grip = float(s["_grip"])
	_anchors = (s["_anchors"] as Dictionary).duplicate(true)
	_plant_offset = s["_plant_offset"]
	_pivot_origin = s["_pivot_origin"]
	_pivot_yaw = float(s["_pivot_yaw"])
	_plant_turn = float(s["_plant_turn"])
	_swing_side = int(s["_swing_side"])
	_swing_elapsed = float(s["_swing_elapsed"])
	_swing_origin = s["_swing_origin"]
	_last_position = s["_last_position"]
	_kick_side = int(s["_kick_side"])
	_last_kick_foot_pos = s["_last_kick_foot_pos"]
	_cur_pose = (s["_cur_pose"] as Dictionary).duplicate(true)
	if _model_root != null:
		_model_root.rotation = s["model_rot"]
		_model_root.position = s["model_pos"]
	if motion != null and not (s.get("motion", {}) as Dictionary).is_empty():
		motion.restore(s["motion"])
		return
	_apply_pose_to_skeleton(_cur_pose)

func state_hash() -> int:
	var parts := [
		roundi(global_position.x * 1000.0),
		roundi(global_position.z * 1000.0),
		roundi(health * 100.0),
		stance,
		active_move_id,
		roundi(move_time * 1000.0),
		int(move_hit_done),
		roundi(hitstun_time * 1000.0),
		roundi(evade_time * 1000.0),
		roundi(down_time * 1000.0),
		roundi(velocity.x * 1000.0),
	]
	return hash(parts)

func evade() -> void:
	if active_move_id != "" or hitstun_time > 0. or health <= 0. or evade_cooldown > 0.:
		return
	evade_time = .29
	evade_cooldown = .74 * evade_cd_mult
	is_blocking = false

func _start_move(move_id: String) -> void:
	if evade_time > .07 or down_time > 0.:
		return
	evade_time = 0.
	_counter_strike = counter_time > 0.
	counter_time = 0.
	active_move_id = move_id
	move_time = 0.0
	move_hit_done = false
	is_blocking = false
	var m: Dictionary = _get_move(move_id)
	var col: Color = Color(1.0, 0.85, 0.25) if _sig_moves.has(move_id) else StanceData.STANCE_COLORS[m.get("end_stance", m["stance"])]
	move_event.emit(fighter_name, m["name"], col)

func step_simulation(dt: float, move_input: Vector2, block_held: bool, defer_hit := false) -> void:
	anim_clock += dt
	evade_cooldown = maxf(0.,evade_cooldown-dt)
	counter_time = maxf(0.,counter_time-dt)
	if down_time > 0.:
		_fall(dt)
		return
	if health <= 0.:
		return
	if motion != null:
		motion.fall = ""
	var fist := .94 if stance != StanceData.Stance.KUNG_FU or is_blocking else .15
	_grip = lerpf(_grip, fist,1.0-exp(-dt*22.0))

	# Keep facing opponent when neutral
	if opponent != null and active_move_id == "" and hitstun_time <= 0.0:
		var dx := opponent.global_position.x - global_position.x
		if abs(dx) > 0.08:
			facing = 1.0 if dx > 0.0 else -1.0

	# Smoothly rotate model toward facing (+X => yaw +90 deg, -X => yaw -90 deg since model faces +Z)
	var target_yaw := PI * 0.5 if facing > 0.0 else -PI * 0.5
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, dt * 14.0))

	if hitstun_time > 0.0:
		hitstun_time = maxf(0.0, hitstun_time - dt)
		global_position += velocity * dt
		velocity = velocity.move_toward(Vector3.ZERO, dt * 6.5)
	elif evade_time > 0.:
		var t := evade_time
		evade_time = maxf(0.,evade_time-dt)
		global_position.x -= facing*.19*(smoothstep(.05,.29,t)-smoothstep(.05,.29,evade_time))
	elif active_move_id != "":
		var m: Dictionary = _get_move(active_move_id)
		move_time += dt
		var lunge_scale := 1.0
		if opponent != null and opponent.down_time <= 0.0 and opponent.health > 0.0:
			var sep_x := (opponent.global_position.x - global_position.x) * facing
			var sep_z := absf(opponent.global_position.z - global_position.z)
			if sep_x > 0.0 and sep_z < 0.55:
				lunge_scale = clampf((sep_x - 0.84) / 0.14, 0.0, 1.0)
		var drive_end := maxf(.09,float(m.hit_start))
		var drive := smoothstep(0.,drive_end,move_time)-smoothstep(0.,drive_end,move_time-dt)
		global_position.x += facing*float(m.get("lunge",0.0))*drive*lunge_scale
		if m.has("lunge2"):
			var d2_start := float(m.get("lunge2_start", drive_end))
			var d2_end := maxf(d2_start + .05, float(m.get("lunge2_end", m.duration)))
			var drive2 := smoothstep(d2_start, d2_end, move_time) - smoothstep(d2_start, d2_end, move_time - dt)
			global_position.x += facing * float(m.get("lunge2", 0.0)) * drive2 * lunge_scale
		if move_time >= m["duration"]:
			if m.has("end_stance"):
				stance = m["end_stance"]
			active_move_id = ""
			move_time = 0.0
	else:
		is_blocking = block_held
		var speed := (1.45 if stance == StanceData.Stance.KUNG_FU else (1.30 if stance == StanceData.Stance.KARATE else 1.55)) * speed_mult
		if is_blocking:
			speed *= 0.4
		var move_vec := Vector3(move_input.x, 0.0, move_input.y) * speed
		global_position += move_vec * dt


	# Keep fighters inside dojo arena bounds and prevent overlapping bodies
	resolve_body_overlap()

	if motion != null:
		motion.step(dt)
		if not defer_hit and active_move_id != "" and not move_hit_done:
			var strike := sample_pending_hit()
			if not strike.is_empty():
				apply_pending_hit(strike)
		return

	# Sample target pose & smoothly inertialize into current pose
	var target_pose: Dictionary
	if hitstun_time > 0.0:
		target_pose = StanceData.get_hit_react_pose(hitstun_heavy)
	elif active_move_id != "":
		target_pose = StanceData.sample_move_pose(_get_move(active_move_id), move_time)
	elif evade_time > 0.:
		target_pose = StanceData.get_guard_pose(stance)
		var tuck := sin(PI*evade_time/.29)
		target_pose.hip_drop += .086*tuck
		target_pose.torso_pitch -= 31.*tuck
		target_pose.torso_yaw += 18.*tuck
	elif is_blocking:
		target_pose = StanceData.get_guard_pose(stance)
	else:
		target_pose = StanceData.get_idle_pose(stance, anim_clock)
	_advance_feet(dt)
	var rate := 18.0
	if active_move_id != "":
		var cur_m: Dictionary = _get_move(active_move_id)
		var m_st: int = int(cur_m.get("stance", stance))
		# Style-distinct motion feel: Karate crisp kime snap, MMA tight explosive burst, Kung Fu flowing whip
		rate = 62.0 if m_st == StanceData.Stance.KARATE else (50.0 if m_st == StanceData.Stance.MMA else 34.0)
	var weight := 1.0-exp(-rate*dt)
	_cur_pose = StanceData.lerp_pose(_cur_pose, target_pose, weight, false)
	_apply_pose_to_skeleton(_cur_pose)

	if not defer_hit and active_move_id != "" and not move_hit_done:
		var hit := sample_pending_hit()
		if not hit.is_empty():
			apply_pending_hit(hit)

func resolve_body_overlap() -> void:
	global_position.x = clampf(global_position.x, -4.2, 4.2)
	global_position.z = clampf(global_position.z, -1.6, 1.6)
	if opponent == null or down_time > 0.0 or health <= 0.0:
		return
	var opp_down := opponent.down_time > 0.0 or opponent.health <= 0.0
	var min_sep := 1.02 if opp_down else 0.86
	var sep := global_position - opponent.global_position
	sep.y = 0.0
	var d := sep.length()
	if d < min_sep:
		var dir := sep / d if d > 0.001 else Vector3(-facing, 0.0, 0.0)
		var deficit := min_sep - d
		if opp_down:
			# Keep standing fighter clear of fallen/KO'd body without sliding the downed body
			global_position += dir * deficit
			global_position.x = clampf(global_position.x, -4.2, 4.2)
			global_position.z = clampf(global_position.z, -1.6, 1.6)
		else:
			var push := dir * deficit * 0.5
			global_position += push
			opponent.global_position -= push
			global_position.x = clampf(global_position.x, -4.2, 4.2)
			global_position.z = clampf(global_position.z, -1.6, 1.6)
			opponent.global_position.x = clampf(opponent.global_position.x, -4.2, 4.2)
			opponent.global_position.z = clampf(opponent.global_position.z, -1.6, 1.6)
			# If one fighter hit the arena wall, push the other out for any remaining overlap
			var post_sep := global_position - opponent.global_position
			post_sep.y = 0.0
			var post_d := post_sep.length()
			if post_d < min_sep:
				var rem_dir := post_sep / post_d if post_d > 0.001 else dir
				global_position += rem_dir * (min_sep - post_d)
				global_position.x = clampf(global_position.x, -4.2, 4.2)
				global_position.z = clampf(global_position.z, -1.6, 1.6)

func step_victory(dt: float) -> void:
	anim_clock += dt
	hitstun_time = maxf(0.0, hitstun_time - dt)
	evade_time = maxf(0.0, evade_time - dt)
	is_blocking = false
	if velocity.length_squared() > 0.0001:
		global_position += velocity * dt
		velocity = velocity.move_toward(Vector3.ZERO, dt * 6.5)
	if opponent != null:
		var dx := opponent.global_position.x - global_position.x
		if absf(dx) > 0.08:
			facing = 1.0 if dx > 0.0 else -1.0
	var target_yaw := PI * 0.5 if facing > 0.0 else -PI * 0.5
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, dt * 10.0))
	if active_move_id != "":
		var m: Dictionary = _get_move(active_move_id)
		move_time += dt * 1.15
		if move_time >= float(m.get("duration", 0.5)):
			if m.has("end_stance"):
				stance = m["end_stance"]
			active_move_id = ""
			move_time = 0.0
	resolve_body_overlap()
	if motion != null:
		if motion.fall != "":      # won while on the floor: get up first
			down_time = maxf(0.0, down_time - dt)
			_motion_fall(dt)
			return
		_grip = lerpf(_grip, 0.95, 1.0 - exp(-dt * 12.0))
		motion.step(dt, "victory")
		return
	var target_pose: Dictionary
	if active_move_id != "":
		target_pose = StanceData.sample_move_pose(_get_move(active_move_id), move_time)
	else:
		# Live breathing victory stance: upright chest, triumphant raised fist, gentle sway
		target_pose = StanceData.get_idle_pose(stance, anim_clock)
		var breath := sin(anim_clock * 2.6)
		target_pose["hip_drop"] = 0.02 + 0.01 * breath
		target_pose["torso_pitch"] = -5.0 + 2.0 * breath
		target_pose["torso_yaw"] = -12.0
		target_pose["head_yaw"] = 10.0
		target_pose["ru"] = Vector3(-0.35, 0.85 + 0.06 * breath, 0.32).normalized()
		target_pose["rf"] = Vector3(-0.18, 0.94, 0.25).normalized()
		target_pose["lu"] = Vector3(0.45, -0.58, 0.48).normalized()
		target_pose["lf"] = Vector3(0.18, 0.28 + 0.05 * breath, 0.82).normalized()
	_grip = lerpf(_grip, 0.95, 1.0 - exp(-dt * 12.0))
	_advance_feet(dt)
	var rate := 16.0 if active_move_id != "" else 7.5
	_cur_pose = StanceData.lerp_pose(_cur_pose, target_pose, 1.0 - exp(-rate * dt), false)
	_apply_pose_to_skeleton(_cur_pose)

# Story scenes: hold a named acting pose and optionally walk forward. No combat runs here.
func step_scene(dt: float, pose_name: String, face_dir: float, walk_speed := 0.0) -> void:
	anim_clock += dt
	facing = face_dir
	rotation.y = lerp_angle(rotation.y, facing * PI * 0.5, minf(1.0, dt * 6.0))
	if motion != null:
		var hands := .22
		if pose_name in ["coil", "offer", "hold", "phone"]:
			hands = .62
		elif pose_name == "guard" and stance != StanceData.Stance.KUNG_FU:
			hands = .94
		_grip = lerpf(_grip, hands, 1.0 - exp(-dt * 9.0))
		global_position.x += facing * walk_speed * dt
		motion.fall = ""
		motion.step(dt, "scene", {"id": pose_name, "pose": StanceData.get_idle_pose(stance, 0.0) if pose_name == "guard" else StanceData.get_scene_pose(pose_name, anim_clock), "walk": walk_speed, "dt": dt})
		return
	var kneel := pose_name == "kneel"
	_scene_drop = .47 if kneel else .32
	_scene_pitch = {-1: .95} if kneel else {}
	if kneel:
		_scene_feet = {1: Vector3(.13, _rest_foot_y, .27), -1: Vector3(-.12, _rest_foot_y + .045, -.36)}
	elif pose_name == "guard":
		_scene_feet = {}
	else:
		_scene_feet = {1: Vector3(.115, _rest_foot_y, .045), -1: Vector3(-.115, _rest_foot_y, -.045)}
	var target := StanceData.get_idle_pose(stance, anim_clock) if pose_name == "guard" else StanceData.get_scene_pose(pose_name, anim_clock)
	if walk_speed > 0.0:
		global_position.x += facing * walk_speed * dt
		_last_position = global_position
		_swing_side = 0
		_walk_phase = fposmod(_walk_phase + dt / .95, 1.0)
		var stride := walk_speed * .95 * .6
		for side in [1, -1]:
			var ph := fposmod(_walk_phase + (0.0 if side == 1 else .5), 1.0)
			var foot := Vector3(side * .09, _rest_foot_y, stride * (.5 - ph / .6))
			if ph > .6:
				var k := (ph - .6) / .4
				foot.z = stride * (smoothstep(0., 1., k) - .5)
				foot.y += .085 * sin(PI * k)
			_anchors[side] = to_global(foot)
		var swing := sin(TAU * _walk_phase) * walk_speed
		target["lu"] = (target["lu"] as Vector3 + Vector3(0, 0, -.30 * swing)).normalized()
		target["ru"] = (target["ru"] as Vector3 + Vector3(0, 0, .30 * swing)).normalized()
	else:
		_advance_feet(dt)
	var fist := .22
	if pose_name in ["coil", "offer", "hold", "phone"]:
		fist = .62
	elif pose_name == "guard" and stance != StanceData.Stance.KUNG_FU:
		fist = .94
	_grip = lerpf(_grip, fist, 1.0 - exp(-dt * 9.0))
	_cur_pose = StanceData.lerp_pose(_cur_pose, target, 1.0 - exp(-dt * 6.5), false)
	_apply_pose_to_skeleton(_cur_pose)

func step_defeat(dt: float) -> void:
	anim_clock += dt
	active_move_id = ""
	is_blocking = false
	hitstun_time = 0.0
	evade_time = 0.0
	if motion != null:
		_grip = lerpf(_grip, 0.15, 1.0 - exp(-dt * 8.0))
		down_time = maxf(0.0, down_time - dt)
		_motion_fall(dt)
		return
	if down_time > 0.0:
		_fall(dt)
		# Relax limbs out of stiff guard/hitstun while hitting the mat
		var sprawl := StanceData.get_idle_pose(stance, anim_clock)
		sprawl["hip_drop"] = 0.06
		sprawl["torso_pitch"] = -14.0
		sprawl["torso_yaw"] = 10.0
		sprawl["head_yaw"] = -18.0
		sprawl["lu"] = Vector3(0.68, -0.52, 0.50).normalized()
		sprawl["lf"] = Vector3(0.55, -0.35, 0.76).normalized()
		sprawl["ru"] = Vector3(-0.62, -0.58, 0.52).normalized()
		sprawl["rf"] = Vector3(-0.42, -0.30, 0.85).normalized()
		_grip = lerpf(_grip, 0.15, 1.0 - exp(-dt * 8.0))
		_cur_pose = StanceData.lerp_pose(_cur_pose, sprawl, 1.0 - exp(-dt * 8.0), false)
		_apply_pose_to_skeleton(_cur_pose)
		return
	# After the knockdown, push back up into a live, winded defeat stance (never a frozen corpse)
	if _model_root != null:
		var k := 1.0 - exp(-dt * 3.8)
		_model_root.rotation.x = lerpf(_model_root.rotation.x, 0.0, k)
		_model_root.position = _model_root.position.lerp(Vector3.ZERO, k)
	var breath := sin(anim_clock * 3.2)
	var target_pose := StanceData.get_idle_pose(stance, anim_clock)
	target_pose["hip_drop"] = 0.28 + 0.016 * breath
	target_pose["torso_pitch"] = 38.0 + 4.5 * breath
	target_pose["torso_yaw"] = -8.0 + 3.0 * sin(anim_clock * 1.3)
	target_pose["head_yaw"] = 14.0 * sin(anim_clock * 0.95)
	target_pose["lu"] = Vector3(0.28, -0.82, 0.48).normalized()
	target_pose["lf"] = Vector3(-0.15, -0.68, 0.72).normalized()
	target_pose["ru"] = Vector3(-0.22, -0.86, 0.44).normalized()
	target_pose["rf"] = Vector3(0.72, -0.18 + 0.06 * breath, 0.65).normalized()
	_grip = lerpf(_grip, 0.18, 1.0 - exp(-dt * 8.0))
	_advance_feet(dt)
	_cur_pose = StanceData.lerp_pose(_cur_pose, target_pose, 1.0 - exp(-dt * 5.5), false)
	_apply_pose_to_skeleton(_cur_pose)

func get_active_strike_info() -> Dictionary:
	if active_move_id == "" or _skel == null:
		return {}
	var m: Dictionary = _get_move(active_move_id)
	if m.is_empty():
		return {}
	var t0: float = maxf(0.02, float(m.get("hit_start", 0.12)) - 0.06)
	var t1: float = float(m.get("hit_end", 0.35)) + 0.04
	if move_time < t0 or move_time > t1:
		return {}
	var limb: String = String(m.get("limb", "r_hand"))
	if not _bone_idx.has(limb):
		return {}
	var wpos: Vector3 = _skel.to_global(_skel.get_bone_global_pose(_bone_idx[limb]).origin)
	var is_sig: bool = _sig_moves.has(active_move_id)
	var col: Color = Color(1.0, 0.88, 0.25) if is_sig else StanceData.STANCE_COLORS[int(m.get("stance", stance))]
	return {"pos": wpos, "color": col, "is_sig": is_sig}

func sample_pending_hit() -> Dictionary:
	if active_move_id == "" or move_hit_done:
		return {}
	var m: Dictionary = _get_move(active_move_id)
	# Two distinct attack windows. A missed first kick cannot hit during the plant.
	var transfer := active_move_id == "kf_crescent_kick" and move_time > .28 and move_time < .68
	if transfer or move_time < m.hit_start or move_time > m.hit_end:
		return {}
	if opponent == null or opponent.down_time > 0. or opponent.health <= 0.:
		return {}
	var dist := Vector2(global_position.x - opponent.global_position.x, global_position.z - opponent.global_position.z).length()
	var towards := to_local(opponent.global_position)
	if towards.z < .0 or absf(towards.x) > .42:
		return {}
	var action := _leg_action()
	var point := _joint("l_hand")
	var other := _joint("r_hand")
	if other.z > point.z:
		point = other
	var padding := .34
	if action.size() > 0 and move_time >= float(action[0])+.02:
		var prefix := "l_" if action[3]==1 else "r_"
		var leg := _joint(prefix+("shin" if action[4]=="knee" else "foot"))
		if active_move_id not in ["karate_gyaku_zuki","mma_jab_cross"] or leg.z > point.z:
			point = leg
			padding = .38 if action[4]=="knee" else .39
	var limit := point.z + padding
	if motion != null:       # contact follows the move's own reach, not the pose on screen
		limit = motion.reach(active_move_id, move_time)
		point = _joint(String(m.get("limb", "r_hand")))
	if dist <= m["reach"] and towards.z <= limit:
		var hpos := to_global(Vector3(point.x, point.y, minf(point.z+.09,towards.z)))
		return {
			"move_id": active_move_id,
			"move": m,
			"pos": hpos,
			"evaded": opponent.evade_time > .065 and opponent.evade_time < .265,
			"opp_blocking": opponent.is_blocking,
			"counter": _counter_strike,
			"dir_x": facing,
		}
	return {}

func apply_pending_hit(hit: Dictionary) -> void:
	if hit.is_empty() or opponent == null:
		return
	move_hit_done = true
	if hit["evaded"]:
		opponent.counter_time = .43
		opponent.skill_meter = minf(100.0, opponent.skill_meter + 20.0)
		opponent.move_event.emit(opponent.fighter_name,"EVADE  /  COUNTER",Color.SKY_BLUE)
		return
	var m: Dictionary = hit["move"]
	var hit_h: String = m.get("hit_height", "mid")
	# Standing guard blocks high/mid, but Low Sweep hits low and Crane Snap / Overhand break guard as overhead!
	var blocked: bool = bool(hit["opp_blocking"]) and hit_h != "low" and hit_h != "overhead"
	var base_dmg: float = float(m["damage"]) * dmg_mult
	if not blocked and combo_ramp > 0.0 and consecutive_hits > 0:
		base_dmg *= 1.0 + minf(0.30, combo_ramp * float(consecutive_hits))
	var dmg: float = base_dmg * (0.2 * opponent.guard_chip_mult if blocked else 1.0)
	if bool(hit["counter"]) and not blocked:
		dmg *= 1.0 + counter_bonus
	if blocked:
		consecutive_hits = 0
		skill_meter = minf(100.0, skill_meter + 8.0)
		opponent.skill_meter = minf(100.0, opponent.skill_meter + 8.0)
	else:
		consecutive_hits += 1
		skill_meter = minf(100.0, skill_meter + 14.0)
		opponent.skill_meter = minf(100.0, opponent.skill_meter + 10.0)
	var was_up: bool = opponent.health > 0.0
	opponent.receive_hit(dmg, m["knockback"], float(hit["dir_x"]), blocked, hit_h)
	var floored: bool = not blocked and (String(hit["move_id"]) == "kf_branch_low_sweep" or bool(m.get("knockdown", false)))
	if opponent.motion != null:
		opponent.motion.hit(hit_h, -1 if String(m.get("limb", "r_hand")).begins_with("l_") else 1, clampf(dmg / 17.0, .45, 1.35), blocked)
		if floored or (was_up and opponent.health <= 0.0):
			var how := "sweep" if hit_h == "low" else ("mid" if hit_h == "mid" else ("high" if dmg >= 15.0 or opponent.health > 0.0 else "drop"))
			opponent.motion.start_fall(how)
	if floored:
		opponent.down_time = KNOCKDOWN_TIME
	var lbl: String = "BLOCKED" if blocked else ("%s (-%d)" % [hit_h.to_upper(), int(dmg)])
	hit_landed.emit(self, opponent, dmg, blocked, hit["pos"], lbl)

func receive_hit(dmg: float, knockback: float, dir_x: float, blocked: bool, hit_height: String) -> void:
	health = maxf(0.0, health - dmg)
	consecutive_hits = 0
	var armored := false
	if not blocked and active_move_id != "":
		var am: Dictionary = _get_move(active_move_id)
		if bool(am.get("armor", false)) or (armor_heavy and dmg < 15.0 and float(am.get("damage", 0.0)) >= 18.0):
			armored = true
	velocity.x = dir_x * knockback * (0.45 if blocked else (0.35 if armored else 1.35))
	if not blocked and not armored:
		active_move_id = ""
		evade_time = 0.
		is_blocking = false
		hitstun_time = 0.24 if dmg < 15.0 else 0.38
		hitstun_heavy = dmg >= 15.0
	elif armored:
		move_event.emit(fighter_name, "ARMOR!", Color(1.0, 0.72, 0.2))
	if health <= 0.0:
		down_time = KNOCKDOWN_TIME
		move_event.emit(fighter_name, "KO!", Color(1.0, 0.25, 0.25))

func _motion_fall(dt: float) -> void:
	if motion.fall == "":
		motion.start_fall("drop")
	global_position += Basis(Vector3.UP, rotation.y) * motion.fall_step(dt)
	global_position.x = clampf(global_position.x, -4.2, 4.2)
	global_position.z = clampf(global_position.z, -1.6, 1.6)
	motion.step(dt)
	if down_time <= 0.0 and health > 0.0:
		motion.fall = ""
		hitstun_time = 0.0
		velocity = Vector3.ZERO
		_reset_feet()

func _fall(dt: float) -> void:
	if motion != null:
		_grip = lerpf(_grip, .25, 1.0 - exp(-dt * 10.0))
		down_time = maxf(0.0, down_time - dt)
		_motion_fall(dt)
		return
	# Roll the model about its pelvis, keeping the back above the floor.
	down_time = maxf(0.,down_time-dt)
	var elapsed := KNOCKDOWN_TIME-down_time
	var fall := smoothstep(0.,.34,elapsed)
	if health > 0.:
		fall *= smoothstep(0.,.45,down_time)
	var angle := -1.49*fall
	_model_root.rotation.x = angle
	_model_root.position = Vector3(0.,.135*fall,-.12*fall)
	if down_time <= 0. and health > 0.:
		hitstun_time = 0.
		velocity = Vector3.ZERO
		_reset_feet()

func step_ai(dt: float, defer_hit := false) -> void:
	if down_time > 0.:
		_fall(dt)
		return
	if is_player or opponent == null:
		return
	if ai_mode == 0:
		step_simulation(dt, Vector2.ZERO, false, defer_hit)
		return
	if ai_mode == 1:
		# Auto-Guard mode (ideal for testing Jian's Low Sweep & Overhead Crane Snap guard-breaks!)
		step_simulation(dt, Vector2.ZERO, true, defer_hit)
		return
	# Sparring AI. It presses harder the longer the opponent stands idle; against an active one it fights as usual.
	var foe_busy := opponent.active_move_id != "" or opponent.is_blocking or opponent.evade_time > 0.0 or opponent.velocity.length() > .3
	if opponent.hitstun_time <= 0.0 and opponent.down_time <= 0.0:
		ai_waiting = 0.0 if foe_busy else ai_waiting + dt
	var press := clampf((ai_waiting - 1.6) / 1.5, 0.0, 1.0)
	ai_timer -= dt
	if press > 0.0:
		ai_timer = minf(ai_timer, lerpf(1.8, .8, press))
		if opponent.down_time > 0.0:
			ai_timer = maxf(ai_timer, .2)        # let them get up first
	var dx := opponent.global_position.x - global_position.x
	var move_in := Vector2.ZERO
	move_in.y = clampf((opponent.global_position.z-global_position.z)*3.,-.6,.6)
	var blk := false
	if abs(dx) > .96:
		move_in.x = sign(dx) * 0.75
	elif abs(dx) < 0.85:
		blk = opponent.active_move_id != ""
	if press > 0.0 and abs(dx) < 1.4:
		# stay on the move: step out and in, and around, instead of standing still
		var want := .92 if ai_timer < .25 else 1.02 + .14 * sin(anim_clock * 2.7)
		move_in.x = sign(dx) * clampf((abs(dx) - want) * 6.0, -.6, .75)
		move_in.y = clampf((opponent.global_position.z + .22 * sin(anim_clock * 1.3) - global_position.z) * 3., -.6, .6)
	if ai_timer <= 0.0 and active_move_id == "" and hitstun_time <= 0.0:
		ai_timer = randf_range(lerpf(0.9, .35, press), lerpf(1.8, .8, press))
		if randf() < 0.25:
			set_stance(randi() % 3)
			if press > 0.0:
				ai_timer = .2                    # a change of style is not a turn spent waiting
		elif press >= 1.0 and skill_meter >= 50.0 and abs(dx) < 1.2 and randf() < .3:
			trigger_signature_skill()
		elif abs(dx) < 1.3:
			var choice := randf()
			if choice < .38:
				trigger_light()
			elif choice < .73:
				trigger_kick()
			else:
				trigger_heavy()
	step_simulation(dt, move_in, blk, defer_hit)

# ---------------------------------------------------------------------------
# Skeleton Pose Application (clean character-space limb aiming + floor grounding)
# ---------------------------------------------------------------------------
func _apply_pose_to_skeleton(p: Dictionary) -> void:
	if _skel == null:
		return
	_skel.reset_bone_poses()

	# Torso & head yaw/pitch
	_rot_bone_char("pelvis", Vector3.UP, deg_to_rad(p.get("pelvis_yaw", 0.0)))
	_rot_bone_char("spine1", Vector3.RIGHT, deg_to_rad(p.get("torso_pitch", 0.0) * 0.5))
	_rot_bone_char("spine2", Vector3.RIGHT, deg_to_rad(p.get("torso_pitch", 0.0) * 0.5))
	_rot_bone_char("spine2", Vector3.UP, deg_to_rad(p.get("torso_yaw", 0.0)))
	_rot_bone_char("head", Vector3.UP, deg_to_rad(p.get("head_yaw", 0.0)))

	# Aim arms & legs in character space (parent -> child order!)
	_aim_bone_char("l_upperarm", p["lu"])
	_aim_bone_char("l_forearm", p["lf"])
	_aim_bone_char("r_upperarm", p["ru"])
	_aim_bone_char("r_forearm", p["rf"])
	_clamp_arms_to_opponent()

	_solve_legs(p)
	_finish_pose()

# Joint-crease shapes and fingers, shared by both animation systems.
func _finish_pose() -> void:
	_apply_flex()
	for side in ["l","r"]:
		for finger in ["index","middle","ring","pinky"]:
			for segment in [1,2,3]:
				var id := _skel.find_bone(finger+"_0"+str(segment)+"_"+side)
				if id >= 0:
					var rest := _skel.get_bone_rest(id).basis
					var amount := 1.23 if segment==2 else .84
					_skel.set_bone_pose_rotation(id,(rest*Basis(Vector3.RIGHT,amount*_grip)).get_rotation_quaternion())

	for j in _g9_fingers:
		_skel.set_bone_pose_rotation(j[0], j[1] * Quaternion(j[2], j[3] * _grip))

func _clamp_arms_to_opponent() -> void:
	if opponent == null or opponent.down_time > 0.0 or down_time > 0.0:
		return
	var opp_local := to_local(opponent.global_position)
	if opp_local.z < 0.25 or opp_local.z > 1.35 or absf(opp_local.x) > 0.44:
		return
	# Front surface of opponent's torso/guard in our character-local space
	var max_hand_z := opp_local.z - 0.22
	for side_tag in ["l_", "r_"]:
		if not (_bone_idx.has(side_tag + "upperarm") and _bone_idx.has(side_tag + "forearm") and _bone_idx.has(side_tag + "hand")):
			continue
		var sh := _joint(side_tag + "upperarm")
		var el := _joint(side_tag + "forearm")
		var hd := _joint(side_tag + "hand")
		if hd.z <= max_hand_z:
			continue
		# Clamp hand to opponent's front torso plane and solve 2-bone arm IK so hand lands ON body, never through it
		var l1 := maxf(0.18, sh.distance_to(el))
		var l2 := maxf(0.16, el.distance_to(hd))
		var target := Vector3(hd.x, hd.y, maxf(sh.z + 0.08, max_hand_z))
		var side_sign := 1.0 if side_tag == "l_" else -1.0
		var pole := Vector3(side_sign * 0.75, -0.55, -0.35).normalized()
		var axis := target - sh
		var d := clampf(axis.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.005)
		axis = axis.normalized()
		var along := (d * d + l1 * l1 - l2 * l2) / (2.0 * d)
		var bend := pole.slide(axis).normalized()
		var new_el := axis * along + bend * sqrt(maxf(0.0, l1 * l1 - along * along))
		var new_hd := axis * d - new_el
		_aim_bone_char(side_tag + "upperarm", new_el)
		_aim_bone_char(side_tag + "forearm", new_hd)

func _char_to_skel_basis() -> Basis:
	if _skel == null:
		return Basis.IDENTITY
	return (_skel.global_transform.basis.inverse() * global_transform.basis).orthonormalized()

func _rot_bone_char(bname: String, axis_char: Vector3, angle: float) -> void:
	if not _bone_idx.has(bname) or absf(angle) < 1e-4:
		return
	var idx: int = _bone_idx[bname]
	var parent_idx := _skel.get_bone_parent(idx)
	var parent_basis := Basis.IDENTITY
	if parent_idx != -1:
		parent_basis = _skel.get_bone_global_pose(parent_idx).basis
	var cur_global_basis := parent_basis * Basis(_skel.get_bone_pose_rotation(idx))
	var axis_skel: Vector3 = (_char_to_skel_basis() * axis_char).normalized()
	var new_global_basis := Basis(axis_skel, angle) * cur_global_basis
	var new_pose_basis := parent_basis.inverse() * new_global_basis
	_skel.set_bone_pose_rotation(idx, new_pose_basis.get_rotation_quaternion().normalized())

func _aim_bone_char(bname: String, target_dir_char: Vector3) -> void:
	if not _bone_idx.has(bname) or not _rest_global_dir.has(bname):
		return
	var idx: int = _bone_idx[bname]
	var parent_idx := _skel.get_bone_parent(idx)
	var parent_basis := Basis.IDENTITY
	if parent_idx != -1:
		parent_basis = _skel.get_bone_global_pose(parent_idx).basis
	var rest_basis := _skel.get_bone_rest(idx).basis
	var rest_global_basis := _skel.get_bone_global_rest(idx).basis
	var cur_global_basis := parent_basis * rest_basis
	var local_dir: Vector3 = rest_global_basis.inverse() * _rest_global_dir[bname]
	var cur_dir: Vector3 = (cur_global_basis * local_dir).normalized()
	var tgt: Vector3 = (_char_to_skel_basis() * target_dir_char).normalized()
	var dq := Quaternion(cur_dir, tgt)
	var desired_global_basis := Basis(dq) * cur_global_basis
	var pose_basis := parent_basis.inverse() * desired_global_basis
	_skel.set_bone_pose_rotation(idx, pose_basis.get_rotation_quaternion().normalized())

# Each leg action defines lift, contact, return, side and ankle path.
# Coordinates are in fighter space. Side +1 is the lead left leg.
const LEG_ACTIONS := {
	"kf_branch_low_sweep": [[0.0, .16, .42, 1, "sweep"]],
	"kf_branch_crane_snap": [[.04, .38, .66, -1, "crane"]],
	"kf_crescent_kick": [[.0, .22, .43, 1, "crescent"], [.46, .73, 1.0, -1, "crescent"]],
	"kf_lotus_snap": [[.0, .22, .465, 1, "snap"]],
	"karate_gyaku_zuki": [[.17, .36, .62, 1, "snap"]],
	"karate_branch_gedan_barai": [[.0, .18, .44, 1, "sweep"]],
	"karate_branch_axe_kick": [[.04, .36, .62, -1, "crane"]],
	"karate_mawashi_geri": [[.0, .24, .54, -1, "round"]],
	"karate_yoko_geri": [[.0, .24, .52, 1, "side"]],
	"mma_jab_cross": [[.25, .42, .66, 1, "low"]],
	"mma_roundhouse": [[.0, .26, .56, -1, "high"]],
	"mma_switch_knee": [[.0, .24, .52, -1, "knee"]],
	"sig_elena_sambo_trip": [[.0, .22, .52, 1, "sweep"]],
	"sig_amara_flying_knee": [[.0, .26, .58, -1, "knee"]],
	"sig_vikram_kalari_vault": [[.0, .28, .62, -1, "high"]],
	"sig_freja_osoto_reap": [[.0, .28, .60, -1, "sweep"]],
	"sig_bintang_harimau_slash": [[.0, .20, .50, 1, "sweep"]],
	"sig_nadia_spinning_heel": [[.0, .30, .62, -1, "high"]],
	"sig_mateo_meia_lua": [[.0, .32, .64, -1, "crescent"]],
}

var _grip := 0.0
var _anchors: Dictionary = {}
var _ball_offset := {}
var _plant_offset := Vector3.ZERO
var _pivot_origin := Vector3.ZERO
var _pivot_yaw := 0.0
var _plant_turn := 0.0

func _base_yaw(side: int) -> float:
	return .045 if side == 1 else -.38

func _plant_target(side: int) -> Vector3:
	if side == -_kick_side:
		return to_local(_anchors[side]) + _plant_offset
	return to_local(_anchors[side])

var _swing_side := 0
var _swing_elapsed := 0.0
var _swing_origin := Vector3.ZERO
var _last_position := Vector3.ZERO
var _kick_side := 0
var _last_kick_foot_pos := Vector3.ZERO
var _leg_lengths: Dictionary = {}


var _scene_feet := {}      # side -> local ankle position; empty means the fighting stance
var _scene_pitch := {}     # side -> foot pitch, for the raised heel when kneeling
var _scene_drop := .32     # deepest hip drop allowed
var _walk_phase := 0.0

func _ankle_home(side: int) -> Vector3:
	if _scene_feet.has(side):
		return to_global(_scene_feet[side])
	var width: float = [.18, .145, .155][stance]
	var depth: float = [.265, .245, .18][stance]
	return to_global(Vector3(side * width, _rest_foot_y, side * depth))

func _reset_feet() -> void:
	_anchors.clear()
	_swing_side = 0
	_kick_side = 0

	_last_position = global_position
	for side in [1,-1]:
		_anchors[side] = _ankle_home(side)
		var prefix := "l_" if side == 1 else "r_"
		var a := _skel.get_bone_global_rest(_bone_idx[prefix+"thigh"]).origin
		var b := _skel.get_bone_global_rest(_bone_idx[prefix+"shin"]).origin
		var c := _skel.get_bone_global_rest(_bone_idx[prefix+"foot"]).origin
		var scale_factor := _skel.global_basis.x.length()
		var toe := _skel.find_bone("ball_l" if side == 1 else "ball_r")
		var ball := _skel.get_bone_global_rest(toe).origin if toe >= 0 else c + Vector3(0,-.06,.12)
		_ball_offset[side] = (ball-c)*scale_factor
		_leg_lengths[side] = Vector2(a.distance_to(b),b.distance_to(c))*scale_factor

func _advance_feet(dt: float) -> void:
	var travel := global_position - _last_position
	_last_position = global_position
	if _kick_side != 0 or not _leg_action().is_empty():
		return
	if _swing_side == 0:
		var threshold := .088 if travel.length() > .001 else .042
		for side in [1,-1]:
			var gap := _ankle_home(side).distance_to(_anchors[side])
			if gap > threshold:
				threshold = gap
				_swing_side = side
		if _swing_side == 0:
			return
		_swing_origin = _anchors[_swing_side]
		_swing_elapsed = 0.0
	_swing_elapsed += dt
	var t := minf(1.0, _swing_elapsed / .155)
	var goal := _ankle_home(_swing_side) + travel.limit_length(1.6*dt) * (.085 / maxf(dt,.001))
	var foot := _swing_origin.lerp(goal,smoothstep(0.,1.,t))
	var arc_h := .048 * (1.0 - clampf((_swing_origin.y - _rest_foot_y) / .15, 0.0, 1.0))
	foot.y += arc_h*sin(PI*t)
	_anchors[_swing_side] = foot
	if t >= 1.0:
		_swing_side = 0

func _leg_action() -> Array:
	for action in LEG_ACTIONS.get(active_move_id, []):
		if move_time >= action[0] and move_time < action[2]:
			return action
	return []

func _solve_legs(p: Dictionary) -> void:
	var action := _leg_action()
	var side_now := 0 if action.is_empty() else int(action[3])
	if side_now != _kick_side:
		var interrupted_foot := 0
		var interrupted_pos := Vector3.ZERO
		if _kick_side != 0:
			if side_now == 0 and _last_kick_foot_pos.y > _rest_foot_y + .08:
				interrupted_foot = _kick_side
				interrupted_pos = _last_kick_foot_pos
				_anchors[_kick_side] = _last_kick_foot_pos
			else:
				_anchors[_kick_side] = _ankle_home(_kick_side)
		_kick_side = side_now
		if interrupted_foot != 0:
			_swing_side = interrupted_foot
			_swing_origin = interrupted_pos
			_swing_elapsed = 0.0
		else:
			_swing_side = 0
		if side_now != 0:
			_anchors[-side_now].y = _rest_foot_y
			_pivot_yaw = rotation.y + _base_yaw(-side_now)
			_pivot_origin = _anchors[-side_now] + Basis(Vector3.UP,_pivot_yaw)*_ball_offset[-side_now]
	var shift: Vector3 = p.hip_shift
	shift *= .48
	var drop := clampf(p.hip_drop,.045,_scene_drop)
	_plant_offset = Vector3.ZERO
	_plant_turn = 0.
	var lift := 0.0
	var extension := 0.0
	var arc := 0.0
	var progress := 0.0
	var style := ""
	if side_now != 0:
		style = action[4]
		var peak: float = action[1]
		var phase: float = (move_time-peak)/(peak-action[0] if move_time<peak else action[2]-peak)
		progress = 1.-absf(phase)
		lift = smoothstep(0.,.84,progress)
		extension = lerpf(smoothstep(.28,1.,progress),progress,.35)
		arc = sin(phase*PI)*lift
		# Turn around the metatarsal joint. The ankle travels with the heel.
		var pivot := smoothstep(.0,.85,progress)
		var turn := .32
		match style:
			"side": turn = 1.46
			"round","high": turn = 1.24
			"crescent","sweep","low": turn = .84
		_plant_turn = -side_now*turn*pivot
		var planted_yaw := _pivot_yaw-rotation.y+_plant_turn
		var support: Vector3 = to_local(_pivot_origin) - Basis(Vector3.UP,planted_yaw)*_ball_offset[-side_now]
		_plant_offset = support - to_local(_anchors[-side_now])
		shift.x = lerpf(shift.x,support.x*.74,lift)
		var z_goal := support.z*.62+.04 if (side_now == 1 and style == "crescent") else support.z*.34+.105
		shift.z = lerpf(shift.z,z_goal,lift)
		if opponent != null and style != "knee":
			var spacing := to_local(opponent.global_position).z
			shift.z -= clampf(.93-spacing,0.,.16)*extension
			if style == "sweep":
				shift.z += .11*extension
		drop = lerpf(drop,.30 if style=="sweep" else .052,lift)
	_model_root.position = Vector3(shift.x,-drop,shift.z)
	# Lower the centre of mass only as much as the furthest support leg requires.
	for side in [1,-1]:
		if side == side_now:
			continue
		var hip := _joint("l_thigh" if side==1 else "r_thigh")
		var offset := hip-_plant_target(side)
		var lengths: Vector2 = _leg_lengths[side]
		var max_height := sqrt(maxf(.01,pow(lengths.x+lengths.y-.005,2)-offset.x*offset.x-offset.z*offset.z))
		_model_root.position.y -= maxf(0.,offset.y-max_height)
	for side in [1,-1]:
		var prefix := "l_" if side == 1 else "r_"
		var hip := _joint(prefix+"thigh")
		var target := _plant_target(side)
		var pole := Vector3(side*.55,0,1)
		var pitch: float = _scene_pitch.get(side, 0.0)
		var yaw := _base_yaw(side)
		if side == side_now:
			var home := to_local(_ankle_home(side))
			target = target.lerp(home,smoothstep(float(action[1]),float(action[2]),move_time))
			yaw = lerpf(yaw,side*.12+arc*side*.46,lift)
		elif side_now != 0:
			yaw = _pivot_yaw-rotation.y+_plant_turn
			pole = pole.rotated(Vector3.UP,_plant_turn*.48)
		if side == side_now:
			_kick_chain(prefix,hip,target,pole,_leg_lengths[side],side,style,progress,extension,arc)
		else:
			_two_bone(prefix,hip,target,pole,_leg_lengths[side])
		if side == side_now:
			# Match the instep to the solved shin. Lead with the heel for side kicks.
			var shin := _joint(prefix+"foot")-_joint(prefix+"shin")
			var slope := atan2(-shin.y,maxf(.001,Vector2(shin.x,shin.z).length()))
			var strike := slope-.57
			match style:
				"high","round","low": strike = slope-.06
				"side": strike = slope-1.18
				"crescent": strike = slope-.35
				"sweep": strike = slope-.68
				"knee": strike = 1.14
			var fold := clampf(slope-.31,.14,1.08)
			pitch = lift*lerpf(fold,clampf(strike,-1.35,1.23),extension)
		_orient_foot(prefix+"foot",yaw,pitch)
	if side_now != 0:
		_last_kick_foot_pos = to_global(_joint("l_foot" if side_now == 1 else "r_foot"))

# Blend from the grounded leg frame into a knee-led strike. Angles in degrees.
# The hinge axis remains perpendicular to the thigh throughout the swing.
func _kick_chain(prefix: String, hip: Vector3, anchor: Vector3, pole: Vector3, lengths: Vector2, side: int, style: String, progress: float, extend: float, arc: float) -> void:
	var axis := (anchor-hip).normalized()
	var d := clampf(hip.distance_to(anchor),absf(lengths.x-lengths.y)+.001,lengths.x+lengths.y-.005)
	var along := (d*d+lengths.x*lengths.x-lengths.y*lengths.y)/(2.*d)
	var start := (axis*along+pole.slide(axis).normalized()*sqrt(maxf(0.,lengths.x*lengths.x-along*along))).normalized()
	var hinge := start.cross(axis).normalized()
	var initial := start.angle_to(axis*d-start*lengths.x)
	var raise := lerpf(smoothstep(0.,.84,progress),minf(1.,progress/.84),.53)
	var chamber := 16.
	var elevation := 22.
	var folded := 105.
	var contact := 14.
	var roll := 0.
	var lateral := 9.
	match style:
		"round","high":
			chamber = 14.
			elevation = 34. if style=="high" else 29.
			lateral = 17.
			roll = 35.
		"crescent":
			chamber = 15.
			elevation = 30.
			lateral = 27.
			folded = 83.
			roll = 15.
		"side":
			chamber = 12.
			elevation = 16.
			roll = 30.
			lateral = 14.
		"crane": elevation = 46.
		"low","sweep":
			chamber = -26.
			elevation = -17. if style=="sweep" else -14.
			lateral = 30.
			folded = 64.
			roll = 32.
		"knee":
			elevation = 30.
			contact = 126.
			folded = 107.
	var heading := side*deg_to_rad(lerpf(lateral,0.,extend))
	if style in ["high","round","sweep","crescent"]:
		heading -= side*arc*deg_to_rad(10.)
	var angle := deg_to_rad(lerpf(chamber,elevation,extend))
	var goal := Vector3(sin(heading)*cos(angle),sin(angle),cos(heading)*cos(angle))
	var thigh := start.slerp(goal,raise).normalized()
	var strike_axis := Vector3.RIGHT.rotated(Vector3.UP,heading).rotated(goal,deg_to_rad(roll*side*lerpf(.44,1.,extend)))
	var joint_axis := hinge.lerp(strike_axis,smoothstep(0.,.52,progress)).slide(thigh).normalized()
	var bend := lerpf(initial,deg_to_rad(folded),smoothstep(0.,.44,progress))
	bend = lerpf(bend,deg_to_rad(contact),extend)
	var shin := thigh.rotated(joint_axis,bend)
	# Rotate the whole pair for floor clearance, preserving knee bend and limb lengths.
	var leg := thigh*lengths.x + shin*lengths.y
	var clearance := _rest_foot_y + .18*smoothstep(0.,.84,progress)*(1.-extend)
	if hip.y+leg.y < clearance:
		var horizontal := Vector3(leg.x,0.,leg.z)
		var up_axis := horizontal.cross(Vector3.UP).normalized()
		if up_axis.length_squared() > .9:
			var correction := asin(clampf((clearance-hip.y)/leg.length(),-1.,1.))-atan2(leg.y,horizontal.length())
			thigh = thigh.rotated(up_axis,correction)
			shin = shin.rotated(up_axis,correction)
	_aim_bone_char(prefix+"thigh",thigh)
	_aim_bone_char(prefix+"shin",shin)

func _joint(key: String) -> Vector3:
	return to_local(_skel.to_global(_skel.get_bone_global_pose(_bone_idx[key]).origin))

func _two_bone(prefix: String, hip: Vector3, ankle: Vector3, pole: Vector3, lengths: Vector2) -> void:
	var axis := (ankle-hip).normalized()
	var d := clampf(hip.distance_to(ankle),absf(lengths.x-lengths.y)+.001,lengths.x+lengths.y-.001)
	var along := (d*d+lengths.x*lengths.x-lengths.y*lengths.y)/(2.*d)
	var bend := pole.slide(axis).normalized()
	var knee := axis*along + bend*sqrt(maxf(0.,lengths.x*lengths.x-along*along))
	_aim_bone_char(prefix+"thigh",knee)
	_aim_bone_char(prefix+"shin",axis*d-knee)

func _orient_foot(key: String,yaw: float,pitch: float) -> void:
	var id: int = _bone_idx[key]
	var parent := _skel.get_bone_global_pose(_skel.get_bone_parent(id)).basis.orthonormalized()
	var rest := _skel.get_bone_global_rest(id).basis.orthonormalized()
	var target := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,pitch)*rest
	_skel.set_bone_pose_rotation(id,(parent.inverse()*target).get_rotation_quaternion())






# Blend shapes use the final IK pose, independent of the current move or stance.
var _flex_targets: Dictionary = {}
func _register_flex(mi: MeshInstance3D) -> void:
	for i in mi.get_blend_shape_count():
		var label := String(mi.mesh.get_blend_shape_name(i))
		if label in ["elbow_l","elbow_r","knee_l","knee_r","hip_l","hip_r"]:
			if not _flex_targets.has(label):
				_flex_targets[label] = []
			_flex_targets[label].append([mi,i])

func _drive_flex(label: String, value: float) -> void:
	for pair in _flex_targets.get(label,[]):
		pair[0].set_blend_shape_value(pair[1],value)

func _apply_flex() -> void:
	if _flex_targets.is_empty():
		return
	var pelvis_id: int = _bone_idx["pelvis"]
	var relative := _skel.get_bone_global_pose(pelvis_id).basis * _skel.get_bone_global_rest(pelvis_id).basis.inverse()
	var basis_to_char := _char_to_skel_basis().inverse()
	for side in ["l","r"]:
		var prefix: String = side+"_"
		var elbow := _joint(prefix+"forearm")
		var knee := _joint(prefix+"shin")
		var thigh := knee-_joint(prefix+"thigh")
		var bend := (elbow-_joint(prefix+"upperarm")).angle_to(_joint(prefix+"hand")-elbow)
		var squat := thigh.angle_to(_joint(prefix+"foot")-knee)
		var lift := thigh.angle_to(basis_to_char * relative * Vector3(_rest_global_dir[prefix+"thigh"]))
		_drive_flex("elbow_"+side,smoothstep(.58,2.20,bend))
		_drive_flex("knee_"+side,smoothstep(.35,2.05,squat))
		_drive_flex("hip_"+side,smoothstep(.36,1.52,lift))
