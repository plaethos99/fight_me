class_name Fighter
extends Node3D
## One fighter. Port of class Fighter from the web game (index.html).
## The game poses an invisible joint skeleton (self.j, same offsets as the web buildRig) every frame.
## Hit detection, ground snapping and the camera use those joints; the rigged model (models/<style>.glb,
## made by blender_scripts/rig_for_game.py) is driven from them in sync_model(), like the web syncModel.

const D := PI / 180.0
const GROUND_PTS := [["hd", .12], ["lh", .05], ["rh", .05], ["lf", .03], ["rf", .03], ["lheel", .03], ["rheel", .03], ["lk", .07], ["rk", .07], ["hipc", .12], ["chc", .15], ["le", .05], ["re", .05], ["ls0", .07], ["rs0", .07]]
const MID := {"lh": "le", "rh": "re", "lf": "lk", "rf": "rk", "lk": "lh0", "rk": "rh0", "le": "ls0", "re": "rs0", "hd": "chc", "ch": "hipc"}
const MODEL_DIR := {"ls": Vector3.DOWN, "le": Vector3.DOWN, "rs": Vector3.DOWN, "re": Vector3.DOWN, "lh": Vector3.DOWN, "lk": Vector3.DOWN, "rh": Vector3.DOWN, "rk": Vector3.DOWN, "hip": Vector3.UP, "sp": Vector3.UP, "ch": Vector3.UP}
const MODEL_CHILD := {"ls": "le", "le": "lhand", "rs": "re", "re": "rhand", "lh": "lk", "lk": "lf", "rh": "rk", "rk": "rf", "hip": "sp", "sp": "ch", "ch": "hd"}
const TURN := {"idle": 14.0, "block": 14.0, "attack": 2.5, "hit": 4.0, "blockstun": 8.0, "getup": 5.0, "salute": 4.0}

var game  # main.gd
var key: String
var S: Dictionary
var slot: int
var alt: bool
var stance: Dictionary
var j := {}
var pts := {}
var scale_f := 1.0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var hp := 100.0
var max_hp := 100.0
var meter := 0.0
var state := "idle"
var st := 0.0
var clip = null
var ct := 0.0
var rate := 1.0
var pose := {}
# inertialization (smooth transitions): per channel offset x and its velocity v decay like a critically
# damped spring; out_prev/out_vel are the last shown pose and its velocity (see update())
var inert_x := PackedFloat32Array()
var inert_v := PackedFloat32Array()
var out_prev := PackedFloat32Array()
var out_vel := PackedFloat32Array()
var inert_hl := .08
var inert_pending := -1.0
var VIS: Array = []
var kick := Vector3.ZERO          # knockback not yet applied to vel
var yaw_vel := 0.0
var step_ph := 0.0               # phase (0..1) of the captured step cycles
# foot locking: per foot {planted, pos (world ankle), from, to, t, dur}; ik_w fades the IK in/out
var feet := {}
var ik_w := 0.0
var prev_root := Vector3.ZERO
var vel_s := Vector3.ZERO
var hip_drop := 0.0            # how far the hips sink so planted feet stay in reach (m)
var dbg_clamp := 0
var dbg_hand := {"l": 0.0, "r": 0.0}   # test: last palm-turn angle per hand             # test counter: IK targets out of the leg's reach
var play_n := 0                # counts play() calls (a move can follow itself)
var walk_ph := 0.0
var idle_t := 0.0
var ml := Vector2.ZERO          # x = forward, y = side
var input := {"mx": 0.0, "mz": 0.0, "block": false, "buf": null, "fwd": false}
var combo := 0
var combo_t := 0.0
var juggle := 0
var ko := false
var jit := 0.0
var done := {}
var wh := {}
var ev_i := 0
var hit_landed := false
var prev_f := 0.0
var opp: Fighter
var ground_y := 0.0
var frozen := false
var is_cpu := false
var atk_type := ""
var advance_scale := 1.0

# Shorten the run-up at close range. Decide once on startup so a sidestep
# or retreat can still avoid the move, and leave shared clip data unchanged.
func approach_scale(move: String, distance: float) -> float:
	match move:
		"sp_karate": return clampf((distance-.54)/1.3,.34,1.0)
		"sp_kalari": return clampf((distance-.88)/1.25,.12,1.0)
		"sp_mma": return clampf((distance-.60)/.82,.46,1.0)
		"sp_capo": return clampf((distance-.60)/.8,.50,1.0)
		"sp_kf": return clampf((distance-.46)/.74,.72,1.0)
	return 1.0

var th = null
var victim: Fighter = null
var thrower: Fighter = null
var show_t := 0.0
var mdl = null                  # model drive data
var model: Node3D = null

func setup(g, k: String, sl: int, is_alt: bool) -> void:
	game = g
	key = k
	S = PL.STYLES[k]
	slot = sl
	alt = is_alt
	stance = PL.mk(PL.BASE, S.stance)
	build_rig()
	hp = float(S.hp)
	max_hp = hp
	for i in 42:
		VIS.append(i)
	VIS.append(PL.CH_Y)
	VIS.append(PL.CH_RY)
	snap_pose(PL.mk(stance, {}))
	idle_t = randf() * 10.0

func _ready() -> void:
	attach_model()
	apply_pose(pose)

# ---------------------------------------------------------------- rig
func grp(parent: Node3D, x: float, y: float, z: float) -> Node3D:
	var g := Node3D.new()
	g.position = Vector3(x, y, z)
	parent.add_child(g)
	return g

func build_rig() -> void:
	var b: Dictionary = S.get("build", {})
	var w: float = b.get("w", 1.0)
	scale_f = b.get("h", 1.0)
	scale = Vector3.ONE * scale_f
	j.hip = grp(self, 0, 1, 0)
	j.sp = grp(j.hip, 0, .09, 0)
	j.ch = grp(j.sp, 0, .2, 0)
	j.hd = grp(j.ch, 0, .3, 0)
	for s in [1.0, -1.0]:
		var L := "l" if s > 0 else "r"
		j[L + "s"] = grp(j.ch, s * .19 * w, .23, 0)
		j[L + "e"] = grp(j[L + "s"], 0, -.29, 0)
		j[L + "h"] = grp(j.hip, s * .1 * w, -.06, 0)
		j[L + "k"] = grp(j[L + "h"], 0, -.44, 0)
		j[L + "f"] = grp(j[L + "k"], 0, -.42, 0)
	pts = {"lh": [j.le, Vector3(0, -.29, 0)], "rh": [j.re, Vector3(0, -.29, 0)], "lf": [j.lf, Vector3(0, -.03, .15)], "rf": [j.rf, Vector3(0, -.03, .15)],
		"lheel": [j.lf, Vector3(0, -.04, -.05)], "rheel": [j.rf, Vector3(0, -.04, -.05)], "lk": [j.lk, Vector3.ZERO], "rk": [j.rk, Vector3.ZERO],
		"le": [j.le, Vector3.ZERO], "re": [j.re, Vector3.ZERO], "hd": [j.hd, Vector3(0, .11, 0)], "chc": [j.ch, Vector3(0, .14, 0)], "ch": [j.ch, Vector3(0, .15, .1)],
		"hipc": [j.hip, Vector3.ZERO], "ls0": [j.ls, Vector3.ZERO], "rs0": [j.rs, Vector3.ZERO], "lh0": [j.lh, Vector3.ZERO], "rh0": [j.rh, Vector3.ZERO]}

func limb(n: String) -> Vector3:
	var p: Array = pts[n]
	return (p[0] as Node3D).global_transform * (p[1] as Vector3)

# ---------------------------------------------------------------- model
func attach_model() -> void:
	var path := "res://models/%s.glb" % key
	if not ResourceLoader.exists(path):
		_add_primitive_body()
		return
	model = (load(path) as PackedScene).instantiate()
	add_child(model)
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		push_warning("model %s has no skeleton" % key)
		return
	var sk: Skeleton3D = skels[0]
	var tint := Color(.72, .82, 1.25) if alt else Color(1, 1, 1)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		for i in m.get_surface_override_material_count():
			var mat = m.get_active_material(i)
			if mat is BaseMaterial3D:
				var c: BaseMaterial3D = mat.duplicate()
				c.albedo_color = c.albedo_color * tint
				m.set_surface_override_material(i, c)
	# rest data in fighter-root space (the model sits at the root's origin, unrotated)
	var rel: Transform3D = global_transform.affine_inverse() * sk.global_transform
	var bones := {}
	var R := {}
	var bpos := {}
	for n in PL.JN + ["lhand", "rhand"]:
		var bi := _find_bone_alias(sk, n)
		if bi < 0:
			push_warning("model %s has no bone %s" % [key, n])
			model.queue_free()
			model = null
			_add_primitive_body()
			return
		bones[n] = bi
		var rest: Transform3D = rel * sk.get_bone_global_rest(bi)
		R[n] = rest.basis.get_rotation_quaternion()
		bpos[n] = rest.origin
	# Optional UniRig/humanoid helper bones (clavicles, neck) for smoother shoulder & neck deformation
	var opt := {}
	for n in ["neck", "lclav", "rclav", "lelbow", "relbow", "lknee", "rknee", "lroll", "rroll",
			"ldeltoid", "rdeltoid", "lthigh", "rthigh",
			"lbicep", "rbicep", "lbrachial", "rbrachial"]:
		var bi := _find_bone_alias(sk, n)
		if bi >= 0 and not bones.values().has(bi):
			opt[n] = bi
			var rest: Transform3D = rel * sk.get_bone_global_rest(bi)
			R[n] = rest.basis.get_rotation_quaternion()
	var Q := {}
	for n in PL.JN:
		Q[n] = Quaternion.IDENTITY
		if MODEL_CHILD.has(n):
			var d: Vector3 = (bpos[MODEL_CHILD[n]] - bpos[n]).normalized()
			Q[n] = Quaternion(d, MODEL_DIR[n])
	var parent_rest := {}
	for n in PL.JN:
		var pb := sk.get_bone_parent(bones[n])
		parent_rest[n] = sk.get_bone_global_rest(pb) if pb >= 0 else Transform3D.IDENTITY
	mdl = {"sk": sk, "bones": bones, "opt": opt, "R": R, "Q": Q, "pos": bpos, "rel": rel, "rel_inv": rel.affine_inverse(),
		"srot_inv": rel.basis.get_rotation_quaternion().inverse(), "parent_rest": parent_rest,
		"leg_ratio": bpos.lh.y / 0.94, "W": {}}

const BONE_ALIASES := {
	"hip": ["hip", "Hips", "mixamorig:Hips", "J_Bip_C_Hips", "pelvis"],
	"sp": ["sp", "Spine", "mixamorig:Spine", "J_Bip_C_Spine"],
	"ch": ["ch", "Spine2", "Chest", "UpperChest", "mixamorig:Spine2", "J_Bip_C_Chest", "J_Bip_C_UpperChest"],
	"neck": ["neck", "Neck", "mixamorig:Neck", "J_Bip_C_Neck"],
	"hd": ["hd", "Head", "mixamorig:Head", "J_Bip_C_Head"],
	"lclav": ["lclav", "LeftShoulder", "mixamorig:LeftShoulder", "J_Bip_L_Shoulder"],
	"ls": ["ls", "LeftArm", "LeftUpperArm", "mixamorig:LeftArm", "J_Bip_L_UpperArm"],
	"le": ["le", "LeftForeArm", "LeftLowerArm", "mixamorig:LeftForeArm", "J_Bip_L_LowerArm"],
	"lhand": ["lhand", "LeftHand", "mixamorig:LeftHand", "J_Bip_L_Hand"],
	"rclav": ["rclav", "RightShoulder", "mixamorig:RightShoulder", "J_Bip_R_Shoulder"],
	"rs": ["rs", "RightArm", "RightUpperArm", "mixamorig:RightArm", "J_Bip_R_UpperArm"],
	"re": ["re", "RightForeArm", "RightLowerArm", "mixamorig:RightForeArm", "J_Bip_R_LowerArm"],
	"rhand": ["rhand", "RightHand", "mixamorig:RightHand", "J_Bip_R_Hand"],
	"lh": ["lh", "LeftUpLeg", "LeftThigh", "mixamorig:LeftUpLeg", "J_Bip_L_UpperLeg"],
	"lk": ["lk", "LeftLeg", "LeftCalf", "mixamorig:LeftLeg", "J_Bip_L_LowerLeg"],
	"lf": ["lf", "LeftFoot", "mixamorig:LeftFoot", "J_Bip_L_Foot"],
	"rh": ["rh", "RightUpLeg", "RightThigh", "mixamorig:RightUpLeg", "J_Bip_R_UpperLeg"],
	"rk": ["rk", "RightLeg", "RightCalf", "mixamorig:RightLeg", "J_Bip_R_LowerLeg"],
	"rf": ["rf", "RightFoot", "mixamorig:RightFoot", "J_Bip_R_Foot"],
}

static func _find_bone_alias(sk: Skeleton3D, canonical: String) -> int:
	var bi := sk.find_bone(canonical)
	if bi >= 0:
		return bi
	for alias in BONE_ALIASES.get(canonical, []):
		bi = sk.find_bone(alias)
		if bi >= 0:
			return bi
	return -1

func _blend_helper(sk: Skeleton3D, helper_name: String, child_name: String, W_child: Quaternion, weight: float) -> void:
	if not mdl.opt.has(helper_name):
		return
	var hi: int = mdl.opt[helper_name]
	var pb := sk.get_bone_parent(hi)
	var par_q: Quaternion = sk.get_bone_global_pose(pb).basis.get_rotation_quaternion() if pb >= 0 else Quaternion.IDENTITY
	var h_rest_local: Quaternion = sk.get_bone_rest(hi).basis.get_rotation_quaternion()
	var W_h_rest: Quaternion = (par_q * h_rest_local).normalized()
	var rel_ch: Quaternion = (mdl.R[helper_name] as Quaternion).inverse() * (mdl.R[child_name] as Quaternion)
	var W_ch_rest: Quaternion = (W_h_rest * rel_ch).normalized()
	var delta: Quaternion = (W_child * W_ch_rest.inverse()).normalized()
	var W_h: Quaternion = (Quaternion.IDENTITY.slerp(delta, weight) * W_h_rest).normalized()
	sk.set_bone_pose_rotation(hi, (par_q.inverse() * W_h).normalized())

# Sibling bones at the shoulder and hip share the swing while letting the
# outer arm/thigh rotate independently. Bone-local +Y is Blender's long axis.
func _proximal_skin(sk: Skeleton3D, bone: int, helper: String, fraction: float) -> void:
	if not mdl.opt.has(helper):
		return
	var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
	var delta := (rest.inverse() * sk.get_bone_pose_rotation(bone)).normalized()
	var axis := (delta * Vector3.UP).normalized()
	var swing := Quaternion(Vector3.UP, axis)
	var twist := (swing.inverse() * delta).normalized()
	# Fade toward pure swing at the twist wrap to avoid a half-turn pop.
	var roll := smoothstep(0.0, .35, absf(twist.w)) * .32
	var partial := Quaternion.IDENTITY.slerp(swing, fraction) * Quaternion.IDENTITY.slerp(twist, roll)
	# At opposite axes the swing plane is undefined. Use the full pose there.
	var q := partial.slerp(delta, 1.0 - smoothstep(-.999, -.88, axis.y))
	sk.set_bone_pose_rotation(mdl.opt[helper], (rest * q).normalized())

# Dedicated thigh skinning helper: splits axial twist 50/50 continuously (no sudden
# untwist/candy-wrapper pinch during roundhouse/head kicks) and tracks thigh swing
# closely as the leg lifts high.
func _thigh_skin(sk: Skeleton3D, bone: int, side: String) -> void:
	var helper := side + "thigh"
	if not mdl.opt.has(helper):
		return
	var hi: int = mdl.opt[helper]
	var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
	var h_rest := sk.get_bone_rest(hi).basis.get_rotation_quaternion()
	var delta := (rest.inverse() * sk.get_bone_pose_rotation(bone)).normalized()
	var axis := (delta * Vector3.UP).normalized()
	var swing := Quaternion(Vector3.UP, axis)
	var twist := (swing.inverse() * delta).normalized()
	var twist_ang := wrapf(2.0 * atan2(twist.y, twist.w), -PI, PI)
	var lift := clampf((1.0 - axis.y) * 0.5, 0.0, 1.0)
	var sw_w := lerpf(0.85, 0.96, lift)
	var partial := Quaternion.IDENTITY.slerp(swing, sw_w) * Quaternion(Vector3.UP, twist_ang * 0.5)
	var q := partial.slerp(delta, 1.0 - smoothstep(-0.999, -0.90, axis.y))
	sk.set_bone_pose_rotation(hi, (h_rest * q).normalized())

# The swing is shared almost completely. Roll progresses along the arm.
# Choose the mirrored twist branch from arm elevation so that crossing 180
# degrees during a lift never reverses the direction of the upper-arm skin.
func _arm_skin(sk: Skeleton3D, bone: int, side: String, dir: Vector3) -> void:
	if not mdl.opt.has(side+"bicep") or not mdl.opt.has(side+"brachial"):
		_proximal_skin(sk, bone, side+"deltoid", .72)
		return
	var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
	var delta := (rest.inverse() * sk.get_bone_pose_rotation(bone)).normalized()
	var axis := (delta * Vector3.UP).normalized()
	var swing := Quaternion(Vector3.UP, axis)
	var twist := (swing.inverse() * delta).normalized()
	var mirror := -1.0 if side == "l" else 1.0
	var reference := mirror * smoothstep(-.85, .85, dir.y) * 2.25
	var angle := reference + wrapf(2.0 * atan2(twist.y, twist.w) - reference, -PI, PI)
	var cap := Quaternion.IDENTITY.slerp(swing, .66) * Quaternion(Vector3.UP, angle * .19)
	var mid := Quaternion.IDENTITY.slerp(swing, .93) * Quaternion(Vector3.UP, angle * .46)
	var low := swing * Quaternion(Vector3.UP, angle * .73)
	sk.set_bone_pose_rotation(mdl.opt[side+"deltoid"], (rest * cap).normalized())
	sk.set_bone_pose_rotation(mdl.opt[side+"bicep"], (rest * mid).normalized())
	sk.set_bone_pose_rotation(mdl.opt[side+"brachial"], (rest * low).normalized())

func sync_model() -> void:
	if mdl == null:
		return
	var sk: Skeleton3D = mdl.sk
	var root_inv := global_basis.get_rotation_quaternion().inverse()
	var Wsk: Dictionary = mdl.W
	for n in PL.JN:
		var G: Quaternion = root_inv * (j[n] as Node3D).global_basis.get_rotation_quaternion()
		var W: Quaternion = mdl.srot_inv * (G * mdl.Q[n] * mdl.R[n])     # skeleton space
		var arm_dir := Vector3.DOWN
		# Share a fraction of head/arm rotation with optional neck/clavicle bones (UniRig humanoid rigs)
		if n == "hd":
			_blend_helper(sk, "neck", "hd", W, 0.35)
		elif n in ["ls","rs"] and mdl.opt.has(n[0]+"clav"):
			# Protract on reach, elevate overhead. Axial twist stays in the arm.
			var clav: int = mdl.opt[n[0]+"clav"]
			var chest: Quaternion = Wsk.ch * (mdl.R.ch as Quaternion).inverse()
			var dir: Vector3 = chest.inverse() * (mdl.srot_inv * (G * Vector3.DOWN))
			arm_dir = dir
			var side := 1.0 if n == "ls" else -1.0
			var shift := Quaternion(Vector3.UP, -side * dir.z * .31) * Quaternion(Vector3.BACK, side * maxf(dir.y,0) * .36)
			var local: Quaternion = (mdl.R.ch as Quaternion).inverse() * shift * mdl.R[n[0]+"clav"]
			sk.set_bone_pose_rotation(clav, local.normalized())
		Wsk[n] = W
		var bi: int = mdl.bones[n]
		var pb := sk.get_bone_parent(bi)
		var par_q: Quaternion = sk.get_bone_global_pose(pb).basis.get_rotation_quaternion() if pb >= 0 else Quaternion.IDENTITY
		sk.set_bone_pose_rotation(bi, (par_q.inverse() * W).normalized())
		if n in ["ls","rs"]:
			_arm_skin(sk, bi, n[0], arm_dir)
		elif n in ["lh","rh"]:
			_thigh_skin(sk, bi, n[0])
	_hands(sk, Wsk)
	# hip height follows the game's hip (jumps, crouches, knockdowns)
	var jh: Vector3 = j.hip.position
	var ph: Vector3 = mdl.pos.hip
	var p_root := Vector3(ph.x + jh.x, ph.y + (jh.y - 1.0) * mdl.leg_ratio, ph.z + jh.z)
	var p_sk: Vector3 = mdl.rel_inv * p_root
	sk.set_bone_pose_position(mdl.bones.hip, (mdl.parent_rest.hip as Transform3D).affine_inverse() * p_sk)

func _add_primitive_body() -> void:
	# fallback for a style without a rigged model: simple capsules on the joints
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.html(S.color)
	for pair in [["hip", .12, .2], ["sp", .12, .2], ["ch", .14, .3], ["hd", .11, .22], ["ls", .055, .3], ["le", .05, .3], ["rs", .055, .3], ["re", .05, .3], ["lh", .08, .44], ["lk", .06, .42], ["rh", .08, .44], ["rk", .06, .42]]:
		var m := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = pair[1]
		c.height = maxf(pair[2], pair[1] * 2.1)
		m.mesh = c
		m.material_override = mat
		var down: bool = pair[0] in ["ls", "le", "rs", "re", "lh", "lk", "rh", "rk"]
		m.position = Vector3(0, -pair[2] / 2.0 if down else pair[2] / 2.0, 0)
		j[pair[0]].add_child(m)

# ---------------------------------------------------------------- posing
func apply_pose(p: Dictionary) -> void:
	for n in PL.JN:
		(j[n] as Node3D).quaternion = PL.euler_q(PL.jv(p, n), PL.YXZ.has(n))
	j.hip.position.y = 1.0
	# hit shake during hit-stop: a small smooth wobble, not a random teleport every frame
	var jx := sin(game.now * 75.0) * .008 * jit
	var jz := cos(game.now * 62.0) * .008 * jit
	position = Vector3(pos.x + jx, 0, pos.z + jz)
	rotation = Vector3(0, yaw + float(p.ry) * D, 0)
	var m := 1e9
	for gp in GROUND_PTS:
		var y: float = limb(gp[0]).y - gp[1] * scale_f
		if y < m:
			m = y
	var snap := (ground_y + float(p.y) - m) / scale_f
	# pose channel "s" = airborne weight (captured jumps): at 1 the hips sit at standing height plus the jump
	# height and the legs hang free (a tucked leg must not pull the body down to the floor); at 0 (all
	# hand-made moves) the lowest body point rests on the floor as before
	var air: float = clampf(float(p.get("s", 0.0)), 0, 1)
	j.hip.position.y += lerpf(snap, (ground_y + float(p.y)) / scale_f, air)
	sync_model()

func fwd() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))

func dist_to(o: Fighter) -> float:
	return Vector2(o.pos.x - pos.x, o.pos.z - pos.z).length()

static func seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(1e-6, ab.length_squared()), 0, 1)
	return (a + ab * t).distance_to(p)

func body_dist(p: Vector3) -> float:
	var a := limb("hipc")
	var d := seg_dist(p, a, limb("hd"))
	d = minf(d, seg_dist(p, a, limb("lk")) + .04)
	d = minf(d, seg_dist(p, a, limb("rk")) + .04)
	return d

func hittable() -> bool:
	return state in ["idle", "block", "blockstun", "attack", "hit", "salute"] or (state == "fall" and ct < .32 and juggle < 3)

func grabbable() -> bool:
	return state in ["idle", "block", "blockstun", "hit", "attack"] and float(pose.y) < .12

func play(c: Dictionary, new_state: String, r := 1.0, blend := .07) -> void:
	state = new_state
	st = 0.0
	clip = c
	ct = 0.0
	rate = r
	done = {}
	wh = {}
	ev_i = 0
	hit_landed = false
	prev_f = float(c.keys[0].p.get("f", 0.0))
	play_n += 1
	inert_pending = clampf(blend * .9, .065, .16)

func go_free(new_state := "idle", blend := .14) -> void:
	state = new_state
	st = 0.0
	clip = null
	inert_pending = clampf(blend * .9, .065, .16)

func try_attack() -> bool:
	var b = input.buf
	if b == null or game.now - float(b.t) > .22:
		return false
	input.buf = null
	var k: String = b.type
	var mv: Dictionary = S.moves
	if k == "heavy" and b.fwd and mv.has("heavy2"):
		k = "heavy2"
	if k == "kick" and b.fwd and mv.has("kick2"):
		k = "kick2"
	if k == "special":
		if meter < 100:
			game.popup(limb("hd") + Vector3(0, .3, 0), "NEED METER", "blk")
			return false
		meter = 0
		game.special_start(self)
	var name = mv.get(k)
	if name is Array:                 # a slot can hold variants (e.g. several captured takes): pick one
		name = name.pick_random() if not name.is_empty() else null
	if name == null or not PL.M.has(name):
		return false
	advance_scale = approach_scale(name, dist_to(opp))
	atk_type = k
	play(PL.M[name], "attack", float(S.spd), .05)
	return true

# ---------------------------------------------------------------- update
func update(dt: float) -> void:
	if dt <= 0:
		jit = maxf(0, jit - 1.0 / 60.0)
		apply_pose(pose)
		foot_lock(0.0)
		return
	jit = 0
	st += dt
	idle_t += dt
	var o := opp
	# knockback arrives over a few frames instead of all at once
	var kt := kick * (1.0 - exp(-dt / .03))
	kick -= kt
	vel += kt
	if state != "thrown":
		pos += vel * dt
		vel *= exp(-(2.2 if state == "fall" else 7.0) * dt)
	var want_yaw := atan2(o.pos.x - pos.x, o.pos.z - pos.z)
	if TURN.has(state) and not frozen:
		turn_toward(want_yaw, TURN[state], dt)
	else:
		yaw_vel = 0.0
	if combo_t > 0:
		combo_t -= dt
		if combo_t <= 0:
			combo = 0
	var target = null
	var src = null          # what `target` was sampled from: a clip, "free" or "down"
	var src_n := play_n
	ground_y = 0
	match state:
		"idle", "block":
			target = update_free(dt)
			src = clip if clip != null and not (state in ["idle", "block"]) else "free"
			src_n = play_n
		"down", "ko":
			target = PL.mk(stance, PL.ly({"hd": [-15 + sin(idle_t * 2) * 3, 0, 0]}))
			src = "down"
			if state == "down" and st > .75 and not ko and not game.ko_lock:
				play(PL.GETUP, "getup", 1, .05)
		"thrown":
			var a: Fighter = thrower
			ct = a.ct
			target = PL.sample(clip, minf(ct, clip.dur), PL.HURT)
			src = clip
			var c := cos(a.yaw)
			var s := sin(a.yaw)
			pos = Vector3(a.pos.x + target.vx * c + target.vz * s, 0, a.pos.z - target.vx * s + target.vz * c)
			yaw = a.yaw + target.vyaw * D
			ground_y = target.vy
		_:
			ct += dt * rate
			var c: Dictionary = clip
			target = PL.sample(c, minf(ct, c.dur), PL.HURT if c.base == "hurt" else stance)
			src = c
			var df: float = target.f - prev_f
			if state == "attack": df *= advance_scale
			prev_f = target.f
			pos.x += sin(yaw) * df
			pos.z += cos(yaw) * df
			if state == "throw":
				update_throw()
			if ct >= c.dur and state != "win" and state != "throw":
				if state == "fall":
					go_free("ko" if ko else "down", .05)
					juggle = 0
					if ko:
						game.on_ko_land(self)
					else:
						game.sfx.play("slam")
				elif state == "attack" and not frozen and try_attack():
					pass
				else:
					go_free("block" if input.block and not frozen else "idle")
	# A new move (or the return to stance) can start after `target` was sampled, e.g. at clip end.
	# Sample the new one now, so the transition starts from the pose actually shown.
	if target != null and inert_pending > 0:
		if state in ["idle", "block"]:
			if not (src is String and src == "free"):
				target = free_pose(minf(1.0, ml.length()))
		elif state in ["down", "ko"]:
			pass
		elif clip != null and (src_n != play_n or not (src is Dictionary and is_same(src, clip))):
			target = PL.sample(clip, minf(ct, clip.dur), PL.HURT if (state == "thrown" or clip.base == "hurt") else stance)
	if target != null:
		pose = inertialize(target, dt)
	apply_pose(pose)
	foot_lock(dt)

func update_free(dt: float) -> Dictionary:
	var inp: Dictionary = {"mx": 0.0, "mz": 0.0, "block": false} if frozen else input
	if not frozen:
		if try_attack():
			return PL.sample(clip, 0, stance)
		if inp.block and state != "block":
			go_free("block", .08)
		elif not inp.block and state == "block":
			go_free("idle", .1)
	var mx: float = inp.mx
	var mz: float = inp.mz
	var l := Vector2(mx, mz).length()
	if l > 1:
		mx /= l
		mz /= l
	var fx := sin(yaw)
	var fz := cos(yaw)
	var lx := cos(yaw)
	var lz := -sin(yaw)
	var lf := mx * fx + mz * fz
	var ls := mx * lx + mz * lz
	if lf < 0:
		lf *= .78
	ls *= .85
	var spd: float = 2.15 * float(S.walk) * (.4 if state == "block" else 1.0)
	pos.x += (fx * lf + lx * ls) * spd * dt
	pos.z += (fz * lf + lz * ls) * spd * dt
	var k := 1.0 - exp(-10 * dt)
	ml.x = lerpf(ml.x, lf, k)
	ml.y = lerpf(ml.y, ls, k)
	var amt := minf(1.0, ml.length())
	walk_ph += dt * amt * 10 * float(S.walk)
	if S.has("step_clips"):
		# captured step cycles advance with distance travelled (feet plant instead of sliding), but at most
		# 1.6x the real fighter's pace: the game moves faster than he did, and a frantic shuffle looks worse
		var w := step_weights(amt)
		var stride := 0.0
		var cyc := 0.0
		for d in w:
			var c: Dictionary = PL.M[S.step_clips[d]]
			stride += w[d] * anim_stride(c)
			cyc += w[d] * float(c.dur)
		var speed := Vector2(lf, ls).length() * spd
		if stride > 0.01 and cyc > 0.01:
			step_ph = fposmod(step_ph + dt * minf(speed / stride, 1.6 / cyc), 1.0)
	return free_pose(amt)

## Distance the body travels over one step cycle if the foot on the floor never slides: play the cycle on
## the game skeleton and add up how far the lower foot moves backward relative to the body. Measured
## once per clip (cached on it); the stride estimated from the video picture is only a fallback.
func anim_stride(c: Dictionary) -> float:
	if c.has("_anim_stride"):
		return c._anim_stride
	var saved := pose
	var n := 60
	var prev := {}
	var disp := Vector2.ZERO
	for i in n + 1:
		apply_pose(PL.sample(c, float(c.dur) * i / n, stance))
		var feet := {"lf": to_local(limb("lf")), "rf": to_local(limb("rf"))}
		if prev.size() == 2:
			var planted := "lf" if prev.lf.y < prev.rf.y else "rf"
			var d: Vector3 = feet[planted] - prev[planted]
			disp -= Vector2(d.z, d.x) / scale_f        # forward (+Z local), left (+X local)
		prev = feet
	apply_pose(saved)
	c["_anim_stride"] = disp.length()
	return c._anim_stride

## How much of each captured step cycle (fwd/back/left/right) to use for the current movement direction.
func step_weights(amt: float) -> Dictionary:
	var f := ml.x / maxf(.01, amt)
	var sd := ml.y / maxf(.01, amt)
	var w := {"fwd": maxf(0, f), "back": maxf(0, -f), "left": maxf(0, sd), "right": maxf(0, -sd)}
	var tot := 0.0
	for d in w:
		tot += w[d]
	var out := {}
	for d in w:
		if w[d] > 0.001 and tot > 0:
			out[d] = w[d] / tot
	return out

func free_pose(amt: float) -> Dictionary:
	var I: Dictionary = S.idle
	var t := idle_t
	var p := PL.mk(stance, PL.BLOCK if state == "block" else null)
	var add := func(n: String, x: float, y := 0.0, z := 0.0):
		p[n] = PL.jv(p, n) + Vector3(x, y, z)
	if S.has("idle_clip") and state != "block":
		# motion-captured guard, looped (mocap/landmarks_to_game.py loop)
		var ic: Dictionary = PL.M[S.idle_clip]
		p = PL.sample(ic, fposmod(t, ic.dur), stance)
	elif I.get("ginga") and state != "block":
		var u := sin(t * PI * 1.25)
		var R := maxf(0, u)
		var Lb := maxf(0, -u)
		p.hip = Vector3(0, u * 18, 0)
		p.sp = Vector3(18 + absf(u) * 8, 0, 0)
		p.rh = Vector3(-10 + R * 48, 0, -14)
		p.rk = Vector3(30 + R * 30, 0, 0)
		p.lh = Vector3(-10 + Lb * 48, 0, 14)
		p.lk = Vector3(30 + Lb * 30, 0, 0)
		p.ls = Vector3(lerpf(-30, -90, Lb), lerpf(-20, -50, Lb), lerpf(24, 10, Lb))
		p.le = Vector3(lerpf(-70, -110, Lb), 0, 0)
		p.rs = Vector3(lerpf(-30, -90, R), lerpf(20, 50, R), lerpf(-24, -10, R))
		p.re = Vector3(lerpf(-70, -110, R), 0, 0)
		p.hd = Vector3(-6, -u * 10, 0)
	else:
		var ph: float = t * float(I.get("hz", 1.0)) * PI * 2
		var bob: float = I.get("bob", 0.0)
		if I.get("bounce"):
			p.y += absf(sin(ph)) * bob
		else:
			p.y += (sin(ph) * .5 + .5) * bob
		add.call("ch", sin(ph) * 1.5)
		add.call("ls", sin(ph + 1) * 3)
		add.call("rs", sin(ph + 2) * 3)
		if I.get("bounce"):
			add.call("lk", absf(sin(ph)) * 6)
			add.call("rk", absf(sin(ph + .5)) * 6)
		if I.get("flow"):
			add.call("ls", sin(ph * .7) * 8, sin(ph * .5) * 12, 0)
			add.call("rs", sin(ph * .6 + 2) * 6, 0, sin(ph * .8) * 6)
			add.call("hip", 0, sin(ph * .5) * 6, 0)
		if I.get("rock"):
			add.call("rh", sin(ph) * 4)
			add.call("lk", maxf(0, sin(ph)) * 12)
			add.call("hip", 0, sin(ph) * 4, 0)
		if I.get("low"):
			add.call("sp", sin(ph) * 2)
	if amt > .02 and S.has("step_clips") and state != "block":
		# motion-captured footwork: blend the step cycles by direction, then mix with the guard by speed
		var base := PL.pose_to_arr(p)
		var acc := PackedFloat32Array()
		acc.resize(PL.NCH)
		var w := step_weights(amt)
		for d in w:
			var c: Dictionary = PL.M[S.step_clips[d]]
			var sa := PL.sample_arr(c, step_ph * float(c.dur), stance)
			for ch in PL.NCH:
				# loops can differ from the guard by whole turns in an angle: compare the short way round
				var v: float = sa[ch]
				if ch < 42:
					v = base[ch] + PL.wrap_deg(v - base[ch])
				acc[ch] += w[d] * v
		var k := clampf(amt * 1.6, 0, 1)
		for ch in PL.NCH:
			# the steps drive hips, spine and legs; arms and head keep the guard (he punched while moving)
			if ch >= 9 and ch < 24:
				continue
			base[ch] = lerpf(base[ch], acc[ch], k)
		return PL.arr_to_pose(base)
	if amt > .02:
		var w := walk_ph
		var s := sin(w)
		var c := cos(w)
		var f := ml.x / maxf(.01, amt)
		var sd := ml.y / maxf(.01, amt)
		add.call("lh", -s * 24 * f * amt, 0, s * 12 * sd * amt)
		add.call("rh", s * 24 * f * amt, 0, -s * 12 * sd * amt)
		add.call("lk", maxf(0, c) * 30 * amt)
		add.call("rk", maxf(0, -c) * 30 * amt)
		p.y += absf(s) * .02 * amt
		add.call("sp", f * 5 * amt)
	return p

func update_attack() -> void:
	var c: Dictionary = clip
	var o := opp
	for i in c.hits.size():
		var h: Dictionary = c.hits[i]
		var ht: float = h.t
		if not wh.has(i) and ct >= ht - .04:
			wh[i] = true
			if not h.get("grab"):
				game.sfx.play("whoosh", .7 + minf(.8, float(h.get("dmg", 0)) / 15.0))
		if done.has(i) or ct < ht:
			continue
		if ct > ht + float(h.d):
			done[i] = true
			continue
		var p := limb(h.limb)
		if h.get("grab"):
			if not game.no_hits and o.grabbable() and o.body_dist(p) < float(h.r) * 1.25:
				done[i] = true
				game.start_throw(self, o, PL.THROWS[h.get("throw", S.throw)])
				return
			continue
		if game.no_hits or not o.hittable():
			continue
		if o.body_dist(p) < float(h.r):
			done[i] = true
			game.resolve_hit(self, o, h, p)
	if hit_landed and ct >= float(c.cancel) and input.buf != null and not frozen:
		try_attack()

func update_throw() -> void:
	var v := victim
	var evs: Array = th.ev
	while ev_i < evs.size() and ct >= float(evs[ev_i].t):
		var e: Dictionary = evs[ev_i]
		ev_i += 1
		var dmg: float = float(e.dmg) * float(S.pow) * .85
		v.hp = maxf(0, v.hp - dmg)
		meter = minf(100, meter + dmg * .7)
		v.meter = minf(100, v.meter + dmg * .4)
		var p := v.limb("chc")
		if e.fx == "slam":
			game.sfx.play("slam")
			game.shake = .45
			game.hitstop = .09
			game.fx.ring(Vector3(p.x, .03, p.z), Color(.78, .69, .56), .3, 2.4, .5, true, .8)
			game.fx.sparks(Vector3(p.x, .1, p.z), Vector3.UP, 40, Color(.85, .78, .66), 3.5, 8, .6, 1.4)
			game.crowd_hype(1.3)
		else:
			game.sfx.play("hit", dmg / 10.0)
			game.shake = .2
			game.hitstop = .05
			game.fx.sparks(p, Vector3.UP, 18, game.trail_color(self), 4)
			game.fx.flash(p, Color.WHITE, .8)
		game.popup(p + Vector3(0, .3, 0), str(roundi(dmg)), "big" if dmg > 12 else "")
		combo += 1
		combo_t = 1.2
		game.combo_show(self)
		if v.hp <= 0 and not v.ko:
			v.ko = true
			game.on_ko(v, self)
	if ct >= clip.dur:
		go_free("idle")
		var end: String = th.end
		if v.ko:
			v.go_free("ko", .05)
			game.on_ko_land(v)
		elif end == "fall":
			v.yaw = yaw + PI
			v.knockdown(fwd(), .4, self)
		else:
			v.go_free("down", .05)
		victim = null
		v.thrower = null

func knockdown(dir: Vector3, launch: float, att: Fighter) -> void:
	push(dir * (2.2 + launch * 3.5))
	juggle += 1
	if att:
		yaw = atan2(att.pos.x - pos.x, att.pos.z - pos.z)
	play(PL.FALL(launch), "fall", 1, .04)

## Shows `target` with any transition offset still decaying on top of it. On the first frame after
## play()/go_free(), the offset is set to (last shown pose - new target) and its velocity to
## (last shown velocity - new target velocity), so a new move starts exactly where and as fast as the
## body was moving, then settles onto the new animation (spring inertialization).
func inertialize(target: Dictionary, dt: float) -> Dictionary:
	var ta := PL.pose_to_arr(target)
	if inert_pending > 0:
		var tv := PackedFloat32Array()
		tv.resize(PL.NCH)
		if clip != null and not (state in ["idle", "block", "down", "ko"]):
			var base: Dictionary = PL.HURT if (state == "thrown" or clip.base == "hurt") else stance
			var t2 := PL.sample_arr(clip, minf(ct + dt * rate, clip.dur), base)
			for ch in VIS:
				tv[ch] = (t2[ch] - ta[ch]) / dt
		for ch in VIS:
			# the old motion carries on for this frame (no one-frame stall), then settles onto the new one
			inert_x[ch] = PL.wrap_deg(out_prev[ch] + out_vel[ch] * dt - ta[ch])
			inert_v[ch] = out_vel[ch] - tv[ch]
		inert_hl = inert_pending
		inert_pending = -1.0
	else:
		var y := 1.3862944 / (inert_hl + 1e-5)      # 2 ln2 / half-life
		var e := exp(-y * dt)
		for ch in VIS:
			var j1: float = inert_v[ch] + inert_x[ch] * y
			inert_x[ch] = e * (inert_x[ch] + j1 * dt)
			inert_v[ch] = e * (inert_v[ch] - j1 * y * dt)
	for ch in VIS:
		var o: float = ta[ch] + inert_x[ch]
		out_vel[ch] = PL.wrap_deg(o - out_prev[ch]) / dt
		out_prev[ch] = o
		ta[ch] = o
	return PL.arr_to_pose(ta)

## Jump straight to a pose with no transition (round start).
func snap_pose(p: Dictionary) -> void:
	pose = p
	out_prev = PL.pose_to_arr(p)
	out_vel = PackedFloat32Array()
	out_vel.resize(PL.NCH)
	inert_x = PackedFloat32Array()
	inert_x.resize(PL.NCH)
	inert_v = PackedFloat32Array()
	inert_v.resize(PL.NCH)
	inert_pending = -1.0
	yaw_vel = 0.0
	kick = Vector3.ZERO

func push(v: Vector3) -> void:
	kick += v

## Turn toward `want` with a critically damped spring, so turning starts and stops smoothly. The
## state's old turn rate (rad/s) sets how quickly: fast while idle, slow mid-attack, and it caps speed.
func turn_toward(want: float, rate: float, dt: float) -> void:
	var x := wrapf(yaw - want, -PI, PI)
	var hl := clampf(1.1 / rate, .06, .45)
	var y := 1.3862944 / hl
	var e := exp(-y * dt)
	var j1 := yaw_vel + x * y
	var nx := e * (x + j1 * dt)
	yaw_vel = clampf(e * (yaw_vel - j1 * y * dt), -rate * 1.2, rate * 1.2)
	yaw = want + nx
# ---------------------------------------------------------------- foot locking
## Planted feet stay where they are on the floor; the legs bend (2-bone IK) to reach them. A foot that falls
## too far from where the animation wants it lifts and steps there, landing a little ahead in the direction
## of travel; one foot at a time (step-drag). Only while standing/walking/blocking: during moves the IK fades
## out in 0.15 s so their own leg animation plays. Works on the game joints, so the model and the hit
## detection see the same feet.
const THIGH := 0.44
const SHIN := 0.42
const STEP_DIST := 0.16          # metres of drift before a foot re-steps
const STEP_TURN := 0.6           # radians the body can turn over a planted foot before it re-steps
const LOCK_STATES := ["idle", "block"]

func foot_lock(dt: float) -> void:
	var want := 1.0 if state in LOCK_STATES and not game.args.has("no-ik") else 0.0
	if dt > 0:
		# Release foot IK rapidly on attack/kick start so the kicking leg is never pinned to the floor.
		var fade_t := 0.15 if want > ik_w else 0.035
		ik_w = move_toward(ik_w, want, dt / fade_t)
	var root := global_position
	var vel_h := Vector3.ZERO
	if dt > 0:
		vel_h = (root - prev_root) / dt
		vel_h.y = 0
		if vel_h.length() > 6.0:          # teleport (round reset)
			vel_h = Vector3.ZERO
			feet = {}
		# steps aim with a smoothed velocity (the CPU changes direction constantly)
		vel_s = vel_s.lerp(vel_h, 1.0 - exp(-dt / .1))
		vel_h = vel_s
	prev_root = root
	if ik_w <= 0.0:
		feet = {}
		return
	var homes := {}
	for s in ["l", "r"]:
		homes[s] = ankle_world(s)
		# Keep a wide stance reachable when the raised rear leg comes down.
		if mdl != null:
			var hip_pos := bone_world(s+"h")
			var offset: Vector3 = homes[s] - hip_pos
			offset.y = 0
			var home := hip_pos + offset.limit_length(.48 * _leg_len(s))
			home.y = homes[s].y
			homes[s] = home
	if feet.is_empty():
		# coming back from a move: a foot still off the floor (end of a kick) steps down instead of being
		# pinned in mid-air; the lower foot always starts planted
		var lowest := minf(homes.l.y, homes.r.y)
		for s in ["l", "r"]:
			var down: bool = homes[s].y < lowest + .08 * scale_f
			var plant: Vector3 = homes[s]
			if mdl != null:
				plant.y = ground_y + mdl.pos[s+"f"].y * scale_f
			feet[s] = {"planted": down, "pos": plant, "yaw": yaw, "from": homes[s], "to": homes[s], "t": 0.0, "dur": .25}
	# start a step: the planted foot that has drifted furthest, if the other one is down
	var speed := vel_h.length()
	var worst := ""
	var worst_err := 0.0
	for s in ["l", "r"]:
		var ft: Dictionary = feet[s]
		if not ft.planted:
			continue
		var d: Vector3 = ft.pos - homes[s]
		d.y = 0
		var err := d.length() / (STEP_DIST * scale_f * clampf(1.0 - speed * .35, .3, 1.0))   # step sooner when moving fast
		err = maxf(err, absf(wrapf(yaw - ft.yaw, -PI, PI)) / STEP_TURN)
		# also step before the leg runs out of reach (wide or crouched stances start near the limit)
		var hp_w := bone_world(s + "h") if mdl != null else (j[s + "h"] as Node3D).global_position
		hp_w.y -= hip_drop
		err = maxf(err, ((ft.pos as Vector3) - hp_w).length() / (_leg_len(s) * 0.98))
		if d.length() > 1.2:
			err = 99.0
		if err > 1.0 and err > worst_err:
			worst = s
			worst_err = err
	if worst != "" and feet["l" if worst == "r" else "r"].planted:
		var ft: Dictionary = feet[worst]
		ft.planted = false
		ft.from = ft.pos
		ft.t = 0.0
		ft.dur = clampf(.28 - speed * .04, .18, .28)
	# move stepping feet; collect targets
	var targets := {}
	for s in ["l", "r"]:
		var ft: Dictionary = feet[s]
		if ft.planted:
			targets[s] = ft.pos
			continue
		ft.t += dt
		var u := clampf(ft.t / ft.dur, 0, 1)
		var land: Vector3 = homes[s] + vel_h * (ft.dur * (1.0 - u) + .1)       # land ahead of the body's travel
		if mdl != null:
			var pivot: Vector3 = bone_world(s+"h") + vel_h * ft.dur * (1.0 - u)
			var stride: Vector3 = land - pivot
			stride.y = 0
			land = pivot + stride.limit_length(.5 * _leg_len(s))
		land.y = ground_y + mdl.pos[s+"f"].y * scale_f if mdl != null else homes[s].y
		# the landing spot drifts toward where it should be instead of jumping
		land = (ft.to as Vector3).lerp(land, 1.0 - exp(-dt / .05)) if ft.t > dt else land
		ft.to = land
		var e := u * u * (3.0 - 2.0 * u)
		var p: Vector3 = (ft.from as Vector3).lerp(land, e)
		p.y += sin(u * PI) * .06 * scale_f
		targets[s] = p
		if u >= 1.0:
			ft.planted = true
			ft.pos = land
			ft.yaw = yaw
	# a planted foot the leg can't reach: sink the hips (bend the knees) just enough, like a real fighter
	var need := 0.0
	for s in ["l", "r"]:
		var hp := bone_world(s + "h") if mdl != null else (j[s + "h"] as Node3D).global_position
		var reach := _leg_len(s) * 0.95
		var tg: Vector3 = targets[s]
		var hd := Vector2(tg.x - hp.x, tg.z - hp.z).length()
		var v_now := hp.y - tg.y
		var v_ok := sqrt(maxf(0.0, reach * reach - hd * hd))
		need = maxf(need, minf(v_now - v_ok, .25 * scale_f))
	need = maxf(0.0, need)
	if dt > 0:
		hip_drop = lerpf(hip_drop, need, 1.0 - exp(-dt / (.03 if need > hip_drop else .12)))
	if hip_drop > 1e-4:
		var per_unit: float = (mdl.leg_ratio if mdl != null else 1.0) * scale_f
		j.hip.position.y -= hip_drop * ik_w / per_unit
		sync_model()
	for s in ["l", "r"]:
		_leg_ik(s, targets[s])
	sync_model()

## Bend one leg so its ankle reaches `target` (world), keeping the animation's knee direction, then keep the
## foot flat. Blended with the animated leg by ik_w.
func _leg_ik(s: String, target: Vector3) -> void:
	var hj: Node3D = j[s + "h"]
	var kj: Node3D = j[s + "k"]
	var fj: Node3D = j[s + "f"]
	# solve with the visible model's own leg (its proportions differ from the game skeleton's), so the foot
	# you see is the one that stays planted
	var a := THIGH * scale_f
	var b := SHIN * scale_f
	var H := hj.global_position
	if mdl != null:
		a = (mdl.pos[s + "k"] - mdl.pos[s + "h"]).length() * scale_f
		b = (mdl.pos[s + "f"] - mdl.pos[s + "k"]).length() * scale_f
		H = bone_world(s + "h")
	var t := target - H
	if t.length() > (a + b) * 0.999:
		dbg_clamp += 1
	var d := clampf(t.length(), absf(a - b) + 1e-3, (a + b) * 0.999)
	var tn := t.normalized()
	var hinge := hj.global_basis.x.normalized()               # knee axis from the animated thigh
	hinge = (hinge - tn * hinge.dot(tn)).normalized()
	var fwd := tn.cross(hinge).normalized()                   # side the knee points to
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1, 1)
	var thigh := tn * ca + fwd * sqrt(1.0 - ca * ca)
	var ck := clampf((a * a + b * b - d * d) / (2.0 * a * b), -1, 1)
	var bend := PI - acos(ck)
	var yl := -thigh
	var xl := (hinge - yl * hinge.dot(yl)).normalized()
	var zl := xl.cross(yl)
	var world := Basis(xl, yl, zl)
	var parent := (j.hip as Node3D).global_basis.orthonormalized()
	var q_thigh := (parent.inverse() * world).get_rotation_quaternion()
	var q_knee := Quaternion(Vector3.RIGHT, bend)
	var shin := world * Basis(Vector3.RIGHT, bend)
	# A pitch correction alone leaves the sole tilted on a splayed leg.
	var ft: Dictionary = feet[s]
	var heading: float = ft.yaw if ft.planted else lerp_angle(ft.yaw, yaw, clampf(ft.t / ft.dur, 0, 1))
	var flat := Basis(Vector3.UP, heading + (.23 if s == "l" else -.23))
	var q_foot := (shin.inverse() * flat).get_rotation_quaternion()
	hj.quaternion = hj.quaternion.slerp(q_thigh, ik_w)
	kj.quaternion = kj.quaternion.slerp(q_knee, ik_w)
	fj.quaternion = fj.quaternion.slerp(q_foot, ik_w)
func bone_world(n: String) -> Vector3:
	var sk: Skeleton3D = mdl.sk
	return sk.global_transform * sk.get_bone_global_pose(mdl.bones[n]).origin

## The ankle the feet are planted by: the model's when there is one (that's the foot you see).
func ankle_world(s: String) -> Vector3:
	if mdl != null:
		return bone_world(s + "f")
	return (j[s + "f"] as Node3D).global_position
func _leg_len(s: String) -> float:
	if mdl != null:
		return ((mdl.pos[s + "k"] - mdl.pos[s + "h"]).length() + (mdl.pos[s + "f"] - mdl.pos[s + "k"]).length()) * scale_f
	return (THIGH + SHIN) * scale_f
## The exported fists are closed. Roll the distal forearm with the glove.
const WRIST_TURN := deg_to_rad(45.0)
func _hands(sk: Skeleton3D, Wsk: Dictionary) -> void:
	var srot_inv: Quaternion = mdl.srot_inv
	for s in ["l", "r"]:
		var e: String = s + "e"
		var h: String = s + "hand"
		if not mdl.bones.has(h) or not Wsk.has(e):
			continue
		var hb: int = mdl.bones[h]
		var We: Quaternion = Wsk[e]
		var rel_rest: Quaternion = (mdl.R[e] as Quaternion).inverse() * mdl.R[h]
		var Wh: Quaternion = We * rel_rest                       # hand following the forearm (skeleton space)
		var d: Vector3 = (We * Vector3.UP).normalized()          # along the hand / forearm
		var n: Vector3 = Wh * ((mdl.R[h] as Quaternion).inverse() * Vector3.DOWN)                  # palm normal (palm faces down in model space)
		# target palm direction: inward across the chest in guard, down when the arm is straight
		var side := 1.0 if s == "l" else -1.0
		var chest: Quaternion = Wsk.get("ch", srot_inv)
		var inward: Vector3 = chest * ((mdl.R.ch as Quaternion).inverse() * Vector3(-side, 0, 0))
		var down: Vector3 = srot_inv * Vector3.DOWN
		var bend := absf(PL.jv(pose, e).x)                       # elbow bend in degrees (0 = straight)
		var straight := clampf(1.0 - bend / 90.0, 0, 1)
		var t := inward.lerp(down, straight).normalized()
		var n_p := (n - d * n.dot(d))
		var t_p := (t - d * t.dot(d))
		var ang := 0.0
		if n_p.length() > 1e-3 and t_p.length() > 1e-3:
			ang = n_p.normalized().signed_angle_to(t_p.normalized(), d)
			# a real wrist only turns so far (the forearm does most of it): beyond ~45 degrees the wrist skin
			# wrings and the hand looks broken (seen on the roundhouse, where it asked for 130)
			var fade := 1.0 - smoothstep(2.25, PI, absf(ang))
			ang = clampf(ang, -WRIST_TURN, WRIST_TURN) * clampf(t_p.length() * 3.0, 0, 1) * fade
		dbg_hand[s] = ang
		var W_hand := (Quaternion(d, ang) * Wh).normalized()
		sk.set_bone_pose_rotation(hb, (We.inverse() * W_hand).normalized())
		if mdl.opt.has(s+"roll"):
			var roll := Quaternion(Vector3.UP, ang * .82)
			sk.set_bone_pose_rotation(mdl.opt[s+"roll"], sk.get_bone_pose_rotation(mdl.bones[e]) * roll)
		for pair in [["elbow","e"],["knee","k"]]:
			var helper: String = s + str(pair[0])
			if mdl.opt.has(helper):
				var bi: int = mdl.bones[s+pair[1]]
				var hi: int = mdl.opt[helper]
				var rest := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
				var h_rest := sk.get_bone_rest(hi).basis.get_rotation_quaternion()
				var delta := (rest.inverse() * sk.get_bone_pose_rotation(bi)).normalized()
				sk.set_bone_pose_rotation(hi, (h_rest * Quaternion.IDENTITY.slerp(delta, 0.5)).normalized())
