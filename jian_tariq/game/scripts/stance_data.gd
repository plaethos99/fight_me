class_name StanceData
extends RefCounted

# Character-local pose convention (model faces +Z toward opponent, +Y is up, +X is fighter's left):
# Each pose dictionary specifies:
#   hip_drop: float (meters down from standing)
#   hip_shift: Vector3 (local x, y, z offset)
#   pelvis_yaw: float (deg, + turns torso to fighter's left)
#   torso_pitch: float (deg, + leans forward)
#   torso_yaw: float (deg, extra chest twist)
#   head_yaw: float (deg, counter-rotation to keep eyes on opponent)
#   lu, lf: Vector3 (left upperarm & forearm aim directions in character space)
#   ru, rf: Vector3 (right upperarm & forearm aim directions)
#   lt, ls: Vector3 (left thigh & shin aim directions)
#   rt, rs: Vector3 (right thigh & shin aim directions)

enum Stance { KUNG_FU, KARATE, MMA }

const STANCE_NAMES := {
	Stance.KUNG_FU: "KUNG FU",
	Stance.KARATE: "KARATE",
	Stance.MMA: "MMA",
}

const STANCE_COLORS := {
	Stance.KUNG_FU: Color(0.95, 0.72, 0.25),
	Stance.KARATE: Color(0.35, 0.78, 0.96),
	Stance.MMA: Color(0.95, 0.36, 0.32),
}

const ROSTER := {
	"jian": {
		"id": "jian", "name": "Jian", "discipline": "Wushu / Kung Fu",
		"specialty": Stance.KUNG_FU, "start_stance": Stance.KUNG_FU,
		"model": "res://models/jian_gpt.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 100.0, "speed_mult": 1.0, "dmg_mult": 1.0, "branch_window_bonus": 0.08,
		"passive_name": "Flowing Chain", "passive_desc": "Wider Kung Fu branch window",
		"sig_move": "sig_jian_dragon_palm",
	},
	"tariq": {
		"id": "tariq", "name": "Tariq", "discipline": "MMA / Boxing",
		"specialty": Stance.MMA, "start_stance": Stance.MMA,
		"model": "res://models/tariq.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 100.0, "speed_mult": 1.0, "dmg_mult": 1.0,
		"passive_name": "Cage Brawler", "passive_desc": "Heavy MMA branch guard-breakers",
		"sig_move": "sig_tariq_superman",
	},
	"elena": {
		"id": "elena", "name": "Elena", "discipline": "Sambo / BJJ",
		"specialty": Stance.KARATE, "start_stance": Stance.KARATE,
		"model": "res://models/elena.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 100.0, "speed_mult": 1.04, "dmg_mult": 1.0, "counter_bonus": 0.45,
		"passive_name": "Sambo Counter", "passive_desc": "+45% evade-counter damage",
		"sig_move": "sig_elena_sambo_trip",
	},
	"amara": {
		"id": "amara", "name": "Amara", "discipline": "Muay Thai / Boxing",
		"specialty": Stance.MMA, "start_stance": Stance.MMA,
		"model": "res://models/amara.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 98.0, "speed_mult": 1.08, "dmg_mult": 1.06,
		"passive_name": "Eight Limbs", "passive_desc": "High speed +6% strike power",
		"sig_move": "sig_amara_flying_knee",
	},
	"vikram": {
		"id": "vikram", "name": "Vikram", "discipline": "Kalaripayattu",
		"specialty": Stance.KUNG_FU, "start_stance": Stance.KUNG_FU,
		"model": "res://models/vikram.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 104.0, "speed_mult": 1.03, "dmg_mult": 1.03, "evade_cd_mult": 0.72,
		"passive_name": "Kalari Stance", "passive_desc": "28% faster evade recovery",
		"sig_move": "sig_vikram_kalari_vault",
	},
	"freja": {
		"id": "freja", "name": "Freja", "discipline": "Judo / Kyokushin",
		"specialty": Stance.KARATE, "start_stance": Stance.KARATE,
		"model": "res://models/freja.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 108.0, "speed_mult": 0.97, "dmg_mult": 1.06, "guard_chip_mult": 0.65,
		"passive_name": "Iron Guard", "passive_desc": "Takes 35% less guard chip damage",
		"sig_move": "sig_freja_osoto_reap",
	},
	"bintang": {
		"id": "bintang", "name": "Bintang", "discipline": "Pencak Silat",
		"specialty": Stance.KUNG_FU, "start_stance": Stance.KUNG_FU,
		"model": "res://models/bintang.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 96.0, "speed_mult": 1.10, "dmg_mult": 0.98, "evade_cd_mult": 0.80, "counter_bonus": 0.40,
		"passive_name": "Silat Shadow", "passive_desc": "Fastest footwork +40% counter",
		"sig_move": "sig_bintang_harimau_slash",
	},
	"tane": {
		"id": "tane", "name": "Tane", "discipline": "Samoan Heavy MMA",
		"specialty": Stance.MMA, "start_stance": Stance.MMA,
		"model": "res://models/tane.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 118.0, "speed_mult": 0.92, "dmg_mult": 1.14, "armor_heavy": true,
		"passive_name": "Unstoppable", "passive_desc": "118 HP + hyper-armor on heavies",
		"sig_move": "sig_tane_haymaker",
	},
	"nadia": {
		"id": "nadia", "name": "Nadia", "discipline": "Kyokushin / Kickboxing",
		"specialty": Stance.KARATE, "start_stance": Stance.KARATE,
		"model": "res://models/nadia.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 100.0, "speed_mult": 1.05, "dmg_mult": 1.04, "combo_ramp": 0.10,
		"passive_name": "Relentless", "passive_desc": "+10% damage per consecutive hit",
		"sig_move": "sig_nadia_spinning_heel",
	},
	"mateo": {
		"id": "mateo", "name": "Mateo", "discipline": "Capoeira",
		"specialty": Stance.KUNG_FU, "start_stance": Stance.KUNG_FU,
		"model": "res://models/mateo.glb", "tint": Color(1.0, 1.0, 1.0), "tint_mix": 0.0,
		"max_hp": 96.0, "speed_mult": 1.12, "dmg_mult": 1.00, "evade_cd_mult": 0.78,
		"passive_name": "Ginga Rhythm", "passive_desc": "1.12x speed + fluid evade",
		"sig_move": "sig_mateo_meia_lua",
	},
	"kenji": {
		"id": "kenji", "name": "Kenji", "discipline": "Shotokan Karate",
		"specialty": Stance.KARATE, "start_stance": Stance.KARATE,
		"model": "res://models/jian_gpt.glb", "tint": Color(0.84, 0.90, 1.0), "tint_mix": 0.42,
		"max_hp": 100.0, "speed_mult": 1.0, "dmg_mult": 1.0,
		"passive_name": "Karate Focus", "passive_desc": "Precision Karate branch specialist",
		"sig_move": "sig_nadia_spinning_heel",
	},
}
const ROSTER_ORDER := ["jian", "tariq", "elena", "amara", "vikram", "freja", "bintang", "tane", "nadia", "mateo"]

# Acting poses for story scenes. Same convention as the fighting poses: +x is the fighter's left.
static func get_scene_pose(pose_name: String, t: float) -> Dictionary:
	var breath := sin(t * 1.7)
	var p := {
		"hip_drop": 0.047 + 0.004 * breath, "hip_shift": Vector3(0.0, 0.0, 0.0),
		"pelvis_yaw": 0.0, "torso_pitch": 2.0 + 0.8 * breath, "torso_yaw": 0.0, "head_yaw": 2.0 * sin(t * 0.6),
		"lu": Vector3(0.17, -0.98, 0.02), "lf": Vector3(0.05, -0.95, 0.26),
		"ru": Vector3(-0.17, -0.98, 0.02), "rf": Vector3(-0.05, -0.95, 0.26),
		"lt": Vector3(0.05, -0.99, 0.05), "ls": Vector3(0.0, -1.0, 0.0),
		"rt": Vector3(-0.05, -0.99, 0.05), "rs": Vector3(0.0, -1.0, 0.0),
	}
	match pose_name:
		"coil":
			var a := t * 3.4
			p["torso_pitch"] = 9.0
			p["lu"] = Vector3(0.20, -0.90, 0.34)
			p["lf"] = Vector3(-0.34, 0.12, 0.93)
			p["ru"] = Vector3(-0.24, -0.88 + 0.08 * sin(a), 0.36 + 0.08 * cos(a))
			p["rf"] = Vector3(0.36, 0.12 + 0.30 * sin(a), 0.90 + 0.12 * cos(a))
		"offer":
			p["lu"] = Vector3(0.14, -0.72, 0.68)
			p["lf"] = Vector3(-0.05, 0.10, 0.99)
			p["torso_yaw"] = -8.0
		"hold":
			p["torso_pitch"] = 7.0 + breath
			p["lu"] = Vector3(0.18, -0.96, 0.20)
			p["lf"] = Vector3(-0.22, -0.30, 0.93)
		"phone":
			p["head_yaw"] = -6.0
			p["lu"] = Vector3(0.52, -0.66, 0.54)
			p["lf"] = Vector3(-0.40, 0.90, -0.10)
		"kneel":
			p["hip_drop"] = 0.45 + 0.006 * breath
			p["torso_pitch"] = 22.0 + 3.0 * breath
			p["head_yaw"] = 0.0
			p["lu"] = Vector3(0.12, -0.78, 0.62)
			p["lf"] = Vector3(-0.10, -0.42, 0.90)
			p["ru"] = Vector3(-0.24, -0.96, 0.10)
			p["rf"] = Vector3(0.02, -0.92, 0.38)
	return p

static func get_idle_pose(stance: int, t: float) -> Dictionary:
	match stance:
		Stance.KUNG_FU:
			# Deep, low, wide bladed Wushu / Crane-Dragon stance:
			# Very low hip drop, heavily bladed torso (-62 deg), lead open-palm spear hand extended high & forward,
			# rear crane-hook hand lifted high behind shoulder/ear, flowing circular weight sway.
			var sway := sin(t * 2.6)
			var breath := sin(t * 5.2) * 0.018
			return {
				"hip_drop": 0.25 + breath,
				"hip_shift": Vector3(0.0, 0.0, sway * 0.055),
				"pelvis_yaw": -62.0 + sway * 6.0,
				"torso_pitch": 12.0,
				"torso_yaw": 18.0 - sway * 4.0,
				"head_yaw": 46.0 - sway * 4.0,
				"lu": Vector3(0.18, -0.22, 0.96),
				"lf": Vector3(-0.04, 0.36 + sway * 0.08, 0.93),
				"ru": Vector3(-0.56, 0.14, -0.81),
				"rf": Vector3(0.28, 0.58 - sway * 0.06, 0.76),
				"lt": Vector3(0.22, -0.62, 0.75),
				"ls": Vector3(0.10, -0.96, 0.22),
				"rt": Vector3(-0.26, -0.60, -0.76),
				"rs": Vector3(-0.14, -0.90, -0.42),
			}
		Stance.KARATE:
			# Tall, razor-upright, square-chested Kyokushin / Shotokan Zenkutsu-Dachi:
			# Minimal hip drop, straight spine (-3 deg pitch), rear tight fist locked sharply to the hip (hikite),
			# lead forearm crisp angled block across centerline, rigid disciplined poise.
			var breath := sin(t * 1.8) * 0.005
			return {
				"hip_drop": 0.05 + breath,
				"hip_shift": Vector3.ZERO,
				"pelvis_yaw": -14.0,
				"torso_pitch": -3.0,
				"torso_yaw": 4.0,
				"head_yaw": 10.0,
				"lu": Vector3(0.26, -0.64, 0.72),
				"lf": Vector3(-0.26, 0.18, 0.95),
				"ru": Vector3(-0.18, -0.78, -0.60),
				"rf": Vector3(0.08, -0.18, 0.98),
				"lt": Vector3(0.10, -0.86, 0.50),
				"ls": Vector3(0.05, -0.99, 0.03),
				"rt": Vector3(-0.10, -0.88, -0.46),
				"rs": Vector3(-0.05, -0.92, -0.38),
			}
		_:
			# Compact hunched Boxing / Muay Thai high-guard shell:
			# Fast bouncy rhythm, forward chin-tucked hunch (24 deg), BOTH forearms glued tight up to cheekbones,
			# elbows tucked into ribs, subtle shoulder roll.
			var bob: float = absf(sin(t * 7.2))
			var roll := sin(t * 3.6)
			return {
				"hip_drop": 0.18 + bob * 0.048,
				"hip_shift": Vector3(roll * 0.025, 0.0, sin(t * 3.6) * 0.04),
				"pelvis_yaw": -32.0 + roll * 5.0,
				"torso_pitch": 24.0 + bob * 3.0,
				"torso_yaw": 8.0 + roll * 6.0,
				"head_yaw": 24.0 - roll * 6.0,
				"lu": Vector3(0.22, -0.78, 0.58),
				"lf": Vector3(-0.34, 0.86, 0.38),
				"ru": Vector3(-0.22, -0.80, 0.55),
				"rf": Vector3(0.36, 0.88, 0.32),
				"lt": Vector3(0.16, -0.84, 0.52),
				"ls": Vector3(0.10, -0.96, -0.24),
				"rt": Vector3(-0.16, -0.84, -0.52),
				"rs": Vector3(-0.10, -0.92, -0.36),
			}

static func get_guard_pose(stance: int) -> Dictionary:
	var base := get_idle_pose(stance, 0.0)
	base["hip_drop"] += 0.04
	base["torso_pitch"] = 18.0
	base["lu"] = Vector3(0.22, -0.42, 0.88)
	base["lf"] = Vector3(-0.28, 0.85, 0.44)
	base["ru"] = Vector3(-0.22, -0.42, 0.88)
	base["rf"] = Vector3(0.28, 0.85, 0.44)
	return base

static func get_hit_react_pose(heavy: bool) -> Dictionary:
	return {
		"hip_drop": 0.08 if not heavy else 0.18,
		"hip_shift": Vector3(0.0, 0.0, -0.08 if not heavy else -0.18),
		"pelvis_yaw": -10.0,
		"torso_pitch": -18.0 if not heavy else -34.0,
		"torso_yaw": -22.0,
		"head_yaw": 12.0,
		"lu": Vector3(0.55, -0.45, 0.70),
		"lf": Vector3(0.30, 0.60, 0.74),
		"ru": Vector3(-0.55, -0.45, 0.70),
		"rf": Vector3(-0.30, 0.60, 0.74),
		"lt": Vector3(0.15, -0.90, 0.40),
		"ls": Vector3(0.10, -0.98, 0.10),
		"rt": Vector3(-0.15, -0.90, -0.40),
		"rs": Vector3(-0.10, -0.94, -0.32),
	}

static func get_moves() -> Dictionary:
	return {
		# ---------------- KUNG FU (Jian's Specialty — with Branching Window) ----------------
		"kf_chain_palm": {
			"name": "Chain Palm Thrust",
			"stance": Stance.KUNG_FU,
			"duration": 0.52,
			"hit_start": 0.14,
			"hit_end": 0.28,
			"damage": 10.0,
			"knockback": 0.45,
			"hit_height": "mid",
			"limb": "l_hand",
			"reach": 1.18,
			"lunge": 0.24,
			"branch_start": 0.18,
			"branch_end": 0.44,
			"branch_specialty": Stance.KUNG_FU,
			"branch_light": "kf_branch_low_sweep",
			"branch_heavy": "kf_branch_crane_snap",
			"branch_kick": "kf_lotus_snap",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.10, "pose": {
					"hip_drop": 0.16, "hip_shift": Vector3(0, 0, -0.04),
					"pelvis_yaw": -54.0, "torso_pitch": 10.0, "torso_yaw": -8.0, "head_yaw": 54.0,
					"lu": Vector3(0.35, -0.35, 0.87), "lf": Vector3(-0.20, 0.45, 0.87),
					"ru": Vector3(-0.58, -0.52, 0.62), "rf": Vector3(0.25, 0.55, 0.79),
					"lt": Vector3(0.18, -0.76, 0.62), "ls": Vector3(0.10, -0.98, 0.14),
					"rt": Vector3(-0.20, -0.78, -0.59), "rs": Vector3(-0.12, -0.93, -0.35),
				}},
				{"t": 0.20, "pose": {
					"hip_drop": 0.12, "hip_shift": Vector3(0, 0, 0.18),
					"pelvis_yaw": 26.0, "torso_pitch": 16.0, "torso_yaw": 24.0, "head_yaw": -42.0,
					"lu": Vector3(0.04, 0.08, 0.99), "lf": Vector3(0.0, 0.10, 0.99),
					"ru": Vector3(-0.52, -0.50, -0.69), "rf": Vector3(0.15, 0.35, 0.92),
					"lt": Vector3(0.14, -0.74, 0.66), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.18, -0.74, -0.65), "rs": Vector3(-0.10, -0.84, -0.53),
				}},
				{"t": 0.34, "pose": {
					"hip_drop": 0.13, "hip_shift": Vector3(0, 0, 0.22),
					"pelvis_yaw": -28.0, "torso_pitch": 14.0, "torso_yaw": -18.0, "head_yaw": 40.0,
					"lu": Vector3(0.45, -0.55, 0.70), "lf": Vector3(-0.10, 0.50, 0.86),
					"ru": Vector3(-0.04, 0.10, 0.99), "rf": Vector3(0.0, 0.12, 0.99),
					"lt": Vector3(0.14, -0.76, 0.63), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.18, -0.76, -0.62), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.52, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		# Kung Fu Specialty Branch A (Left-Leg Quick Low Sweep — hits LOW, fast knockdown!)
		"kf_branch_low_sweep": {
			"name": "BRANCH: Left-Leg Low Sweep",
			"stance": Stance.KUNG_FU,
			"duration": 0.44,
			"hit_start": 0.12,
			"hit_end": 0.25,
			"damage": 14.0,
			"knockback": 1.05,
			"hit_height": "low",
			"limb": "l_foot",
			"reach": 1.32,
			"lunge": 0.28,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.16, "pose": {
					"hip_drop": 0.46, "hip_shift": Vector3(0, 0, 0.22),
					"pelvis_yaw": 56.0, "torso_pitch": 26.0, "torso_yaw": 18.0, "head_yaw": -60.0,
					"lu": Vector3(0.70, 0.30, -0.64), "lf": Vector3(0.55, 0.55, -0.62),
					"ru": Vector3(-0.55, -0.72, 0.42), "rf": Vector3(-0.20, -0.95, 0.24),
					"lt": Vector3(0.18, -0.22, 0.96), "ls": Vector3(0.08, -0.18, 0.98),
					"rt": Vector3(-0.22, -0.45, -0.86), "rs": Vector3(-0.14, -0.96, 0.24),
				}},
				{"t": 0.44, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		# Kung Fu Specialty Branch B (Delayed High Overhead Crane Snap — breaks standing guard!)
		"kf_branch_crane_snap": {
			"name": "BRANCH: Delayed Crane Snap",
			"stance": Stance.KUNG_FU,
			"duration": 0.68,
			"hit_start": 0.34,
			"hit_end": 0.48,
			"damage": 20.0,
			"knockback": 1.35,
			"hit_height": "overhead",
			"limb": "r_foot",
			"reach": 1.36,
			"lunge": 0.32,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				# Deliberate crane chamber pause (telegraphs delayed timing!)
				{"t": 0.22, "pose": {
					"hip_drop": 0.02, "hip_shift": Vector3(0, 0.08, 0.04),
					"pelvis_yaw": -24.0, "torso_pitch": -4.0, "torso_yaw": 12.0, "head_yaw": 12.0,
					"lu": Vector3(0.65, 0.62, 0.44), "lf": Vector3(0.30, 0.85, 0.43),
					"ru": Vector3(-0.65, 0.62, 0.44), "rf": Vector3(-0.30, 0.85, 0.43),
					"lt": Vector3(0.08, -0.96, 0.26), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.10, 0.48, 0.87), "rs": Vector3(-0.08, -0.92, -0.38),
				}},
				# Explosive high overhead snap kick!
				{"t": 0.38, "pose": {
					"hip_drop": 0.04, "hip_shift": Vector3(0, 0.10, 0.24),
					"pelvis_yaw": 34.0, "torso_pitch": -22.0, "torso_yaw": 18.0, "head_yaw": -42.0,
					"lu": Vector3(0.70, 0.20, -0.68), "lf": Vector3(0.50, 0.45, -0.74),
					"ru": Vector3(-0.50, -0.40, 0.76), "rf": Vector3(-0.20, 0.30, 0.93),
					"lt": Vector3(0.06, -0.98, 0.16), "ls": Vector3(0.04, -0.99, 0.04),
					"rt": Vector3(-0.08, 0.56, 0.82), "rs": Vector3(-0.04, 0.62, 0.78),
				}},
				{"t": 0.68, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		"kf_crescent_kick": {
			"name": "Double Crescent Kick (L -> R)",
			"stance": Stance.KUNG_FU,
			"duration": 1.02,
			"hit_start": 0.18,
			"hit_end": 0.79,
			"damage": 18.0,
			"knockback": 1.20,
			"hit_height": "high",
			"limb": "r_foot",
			"reach": 1.38,
			"lunge": 0.08,
			"lunge2": 0.26,
			"lunge2_start": 0.44,
			"lunge2_end": 0.68,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				# Beat 1: Lead LEFT-leg inside crescent kick!
				{"t": 0.22, "pose": {
					"hip_drop": 0.06, "hip_shift": Vector3(0, 0.03, 0.08),
					"pelvis_yaw": -46.0, "torso_pitch": -14.0, "torso_yaw": -20.0, "head_yaw": 54.0,
					"lu": Vector3(0.35, -0.15, 0.92), "lf": Vector3(-0.10, 0.45, 0.89),
					"ru": Vector3(-0.60, 0.10, -0.79), "rf": Vector3(-0.35, 0.40, -0.85),
					"lt": Vector3(-0.22, 0.36, 0.91), "ls": Vector3(-0.28, 0.42, 0.86),
					"rt": Vector3(-0.06, -0.98, -0.16), "rs": Vector3(-0.02, -0.99, -0.04),
				}},
				# Compact upright transfer onto planted left foot before launching rear right leg
				{"t": 0.44, "pose": {
					"hip_drop": 0.08, "hip_shift": Vector3(0, 0.01, 0.06),
					"pelvis_yaw": -8.0, "torso_pitch": 4.0, "torso_yaw": 6.0, "head_yaw": 4.0,
					"lu": Vector3(0.24, -0.45, 0.86), "lf": Vector3(-0.14, 0.30, 0.94),
					"ru": Vector3(-0.34, -0.68, -0.32), "rf": Vector3(0.24, 0.34, 0.91),
					"lt": Vector3(0.14, -0.82, 0.55), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.16, -0.82, -0.55), "rs": Vector3(-0.10, -0.94, -0.30),
				}},
				# Beat 2: Rear RIGHT-leg high crescent kick!
				{"t": 0.73, "pose": {
					"hip_drop": 0.05, "hip_shift": Vector3(0, 0.05, 0.24),
					"pelvis_yaw": 48.0, "torso_pitch": -18.0, "torso_yaw": 26.0, "head_yaw": -56.0,
					"lu": Vector3(0.65, -0.15, -0.74), "lf": Vector3(0.35, 0.35, -0.87),
					"ru": Vector3(-0.35, 0.10, 0.93), "rf": Vector3(0.10, 0.50, 0.86),
					"lt": Vector3(0.06, -0.98, 0.16), "ls": Vector3(0.02, -0.99, 0.04),
					"rt": Vector3(0.28, 0.44, 0.85), "rs": Vector3(0.36, 0.50, 0.79),
				}},
				{"t": 1.02, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		"kf_lotus_snap": {
			"name": "Lotus Left Snap Kick",
			"stance": Stance.KUNG_FU,
			"duration": 0.48,
			"hit_start": 0.14,
			"hit_end": 0.28,
			"damage": 15.0,
			"knockback": 1.15,
			"hit_height": "mid",
			"limb": "l_foot",
			"reach": 1.36,
			"lunge": 0.22,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.10, "pose": {
					"hip_drop": 0.06, "hip_shift": Vector3(0, 0, 0.06),
					"pelvis_yaw": -38.0, "torso_pitch": -4.0, "torso_yaw": 8.0, "head_yaw": 30.0,
					"lu": Vector3(0.25, -0.45, 0.86), "lf": Vector3(-0.15, 0.55, 0.82),
					"ru": Vector3(-0.45, -0.60, 0.66), "rf": Vector3(0.25, 0.55, 0.80),
					"lt": Vector3(0.12, 0.45, 0.88), "ls": Vector3(0.08, -0.88, -0.46),
					"rt": Vector3(-0.08, -0.98, -0.18), "rs": Vector3(-0.04, -0.99, -0.05),
				}},
				{"t": 0.22, "pose": {
					"hip_drop": 0.05, "hip_shift": Vector3(0, 0.02, 0.18),
					"pelvis_yaw": -28.0, "torso_pitch": -16.0, "torso_yaw": 10.0, "head_yaw": 20.0,
					"lu": Vector3(0.35, -0.35, 0.87), "lf": Vector3(-0.10, 0.50, 0.86),
					"ru": Vector3(-0.55, -0.45, -0.70), "rf": Vector3(0.15, 0.35, 0.92),
					"lt": Vector3(0.06, 0.26, 0.96), "ls": Vector3(0.04, 0.30, 0.95),
					"rt": Vector3(-0.08, -0.98, -0.16), "rs": Vector3(-0.04, -0.99, -0.04),
				}},
				{"t": 0.48, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		# ---------------- KARATE (Kenji's Specialty — with Branching Window) ----------------
		"karate_gyaku_zuki": {
			"name": "Gyaku-Zuki -> Left Mae-Geri",
			"stance": Stance.KARATE,
			"duration": 0.64,
			"hit_start": 0.12,
			"hit_end": 0.42,
			"damage": 16.0,
			"knockback": 1.15,
			"hit_height": "mid",
			"limb": "l_foot",
			"reach": 1.34,
			"lunge": 0.36,
			"branch_start": 0.16,
			"branch_end": 0.44,
			"branch_specialty": Stance.KARATE,
			"branch_light": "karate_branch_gedan_barai",
			"branch_heavy": "karate_branch_axe_kick",
			"branch_kick": "karate_yoko_geri",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				# Beat 1: Right hand straight reverse punch
				{"t": 0.16, "pose": {
					"hip_drop": 0.15, "hip_shift": Vector3(0, 0, 0.24),
					"pelvis_yaw": 34.0, "torso_pitch": 12.0, "torso_yaw": 24.0, "head_yaw": -48.0,
					"lu": Vector3(0.45, -0.74, -0.50), "lf": Vector3(-0.15, -0.18, 0.97),
					"ru": Vector3(-0.04, 0.05, 0.99), "rf": Vector3(0.0, 0.04, 0.99),
					"lt": Vector3(0.10, -0.68, 0.72), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.10, -0.74, -0.66), "rs": Vector3(-0.06, -0.80, -0.60),
				}},
				# Beat 2: Left-leg Mae-Geri front snap kick!
				{"t": 0.36, "pose": {
					"hip_drop": 0.06, "hip_shift": Vector3(0, 0.02, 0.32),
					"pelvis_yaw": -14.0, "torso_pitch": -14.0, "torso_yaw": -6.0, "head_yaw": 18.0,
					"lu": Vector3(0.28, -0.68, 0.68), "lf": Vector3(-0.20, 0.65, 0.73),
					"ru": Vector3(-0.30, -0.72, -0.62), "rf": Vector3(0.10, 0.10, 0.99),
					"lt": Vector3(0.06, 0.22, 0.97), "ls": Vector3(0.04, 0.28, 0.96),
					"rt": Vector3(-0.08, -0.98, -0.18), "rs": Vector3(-0.04, -0.99, -0.05),
				}},
				{"t": 0.64, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},

		"karate_mawashi_geri": {
			"name": "Mawashi-Geri (Right Roundhouse)",
			"stance": Stance.KARATE,
			"duration": 0.56,
			"hit_start": 0.18,
			"hit_end": 0.34,
			"damage": 19.0,
			"knockback": 1.40,
			"hit_height": "high",
			"limb": "r_foot",
			"reach": 1.40,
			"lunge": 0.24,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.24, "pose": {
					"hip_drop": 0.05, "hip_shift": Vector3(0, 0.04, 0.20),
					"pelvis_yaw": 68.0, "torso_pitch": -20.0, "torso_yaw": 18.0, "head_yaw": -72.0,
					"lu": Vector3(0.55, -0.45, -0.70), "lf": Vector3(0.25, 0.55, -0.80),
					"ru": Vector3(-0.30, -0.55, 0.78), "rf": Vector3(0.15, 0.65, 0.74),
					"lt": Vector3(0.08, -0.98, 0.16), "ls": Vector3(0.04, -0.99, 0.04),
					"rt": Vector3(0.18, 0.42, 0.89), "rs": Vector3(0.26, 0.46, 0.85),
				}},
				{"t": 0.56, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},

		"karate_yoko_geri": {
			"name": "Yoko-Geri (Snap Side Kick)",
			"stance": Stance.KARATE,
			"duration": 0.54,
			"hit_start": 0.18,
			"hit_end": 0.32,
			"damage": 18.0,
			"knockback": 1.45,
			"hit_height": "mid",
			"limb": "l_foot",
			"reach": 1.42,
			"lunge": 0.20,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.12, "pose": {
					"hip_drop": 0.06, "hip_shift": Vector3(0, 0, 0.06),
					"pelvis_yaw": -78.0, "torso_pitch": -4.0, "torso_yaw": 0.0, "head_yaw": 74.0,
					"lu": Vector3(0.20, -0.55, 0.81), "lf": Vector3(-0.20, 0.70, 0.68),
					"ru": Vector3(-0.45, -0.70, -0.55), "rf": Vector3(0.15, 0.25, 0.95),
					"lt": Vector3(0.15, 0.38, 0.91), "ls": Vector3(0.10, -0.90, -0.42),
					"rt": Vector3(-0.08, -0.98, -0.18), "rs": Vector3(-0.04, -0.99, -0.06),
				}},
				{"t": 0.24, "pose": {
					"hip_drop": 0.06, "hip_shift": Vector3(0, 0.02, 0.16),
					"pelvis_yaw": -84.0, "torso_pitch": -24.0, "torso_yaw": 6.0, "head_yaw": 78.0,
					"lu": Vector3(0.35, -0.40, 0.85), "lf": Vector3(-0.15, 0.65, 0.74),
					"ru": Vector3(-0.50, -0.65, -0.57), "rf": Vector3(0.20, 0.30, 0.93),
					"lt": Vector3(0.05, 0.18, 0.98), "ls": Vector3(0.02, 0.20, 0.98),
					"rt": Vector3(-0.08, -0.98, -0.16), "rs": Vector3(-0.04, -0.99, -0.04),
				}},
				{"t": 0.54, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},

		# Kenji Karate Specialty Branch A (Fast Low Ashi-Barai Ankle Sweep — hits LOW!)
		"karate_branch_gedan_barai": {
			"name": "BRANCH: Karate Ashi-Barai Sweep",
			"stance": Stance.KARATE,
			"duration": 0.46,
			"hit_start": 0.12,
			"hit_end": 0.26,
			"damage": 14.0,
			"knockback": 0.95,
			"hit_height": "low",
			"limb": "l_foot",
			"reach": 1.34,
			"lunge": 0.24,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.18, "pose": {
					"hip_drop": 0.32, "hip_shift": Vector3(0, 0, 0.20),
					"pelvis_yaw": 44.0, "torso_pitch": 18.0, "torso_yaw": 16.0, "head_yaw": -52.0,
					"lu": Vector3(0.42, -0.58, 0.70), "lf": Vector3(-0.18, 0.42, 0.89),
					"ru": Vector3(-0.32, -0.78, -0.54), "rf": Vector3(0.10, 0.08, 0.99),
					"lt": Vector3(0.16, -0.24, 0.96), "ls": Vector3(0.10, -0.20, 0.97),
					"rt": Vector3(-0.18, -0.62, -0.76), "rs": Vector3(-0.10, -0.96, 0.22),
				}},
				{"t": 0.46, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},

		# Kenji Karate Specialty Branch B (Delayed Overhead Kakato-Otoshi Axe Kick — breaks guard!)
		"karate_branch_axe_kick": {
			"name": "BRANCH: Karate Axe Kick",
			"stance": Stance.KARATE,
			"duration": 0.64,
			"hit_start": 0.30,
			"hit_end": 0.46,
			"damage": 21.0,
			"knockback": 1.35,
			"hit_height": "overhead",
			"limb": "r_foot",
			"reach": 1.38,
			"lunge": 0.28,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.20, "pose": {
					"hip_drop": 0.04, "hip_shift": Vector3(0, 0.06, 0.08),
					"pelvis_yaw": -12.0, "torso_pitch": -16.0, "torso_yaw": 6.0, "head_yaw": 10.0,
					"lu": Vector3(0.32, -0.55, 0.77), "lf": Vector3(-0.18, 0.58, 0.79),
					"ru": Vector3(-0.36, -0.58, 0.73), "rf": Vector3(0.18, 0.55, 0.81),
					"lt": Vector3(0.08, -0.98, 0.16), "ls": Vector3(0.04, -0.99, 0.04),
					"rt": Vector3(-0.08, 0.68, 0.73), "rs": Vector3(-0.06, 0.62, 0.78),
				}},
				{"t": 0.36, "pose": {
					"hip_drop": 0.08, "hip_shift": Vector3(0, 0.02, 0.24),
					"pelvis_yaw": 18.0, "torso_pitch": 12.0, "torso_yaw": 10.0, "head_yaw": -22.0,
					"lu": Vector3(0.40, -0.68, -0.61), "lf": Vector3(0.14, 0.32, -0.94),
					"ru": Vector3(-0.28, -0.72, 0.63), "rf": Vector3(0.12, 0.28, 0.95),
					"lt": Vector3(0.08, -0.98, 0.16), "ls": Vector3(0.04, -0.99, 0.04),
					"rt": Vector3(-0.06, 0.24, 0.97), "rs": Vector3(-0.04, 0.18, 0.98),
				}},
				{"t": 0.64, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},

		# Kenji Cross-Style Combo (Karate Opener -> MMA Pressure Stance + Karate Branch!)
		"combo_karate_to_mma": {
			"name": "COMBO: Karate -> MMA Drive",
			"stance": Stance.KARATE,
			"end_stance": Stance.MMA,
			"duration": 0.68,
			"hit_start": 0.14,
			"hit_end": 0.42,
			"damage": 17.0,
			"knockback": 0.80,
			"hit_height": "mid",
			"limb": "r_hand",
			"reach": 1.28,
			"lunge": 0.36,
			"branch_start": 0.32,
			"branch_end": 0.58,
			"branch_specialty": Stance.KARATE,
			"branch_light": "karate_branch_gedan_barai",
			"branch_heavy": "karate_branch_axe_kick",
			"branch_kick": "karate_yoko_geri",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.16, "pose": {
					"hip_drop": 0.12, "hip_shift": Vector3(0, 0, 0.22),
					"pelvis_yaw": 34.0, "torso_pitch": 10.0, "torso_yaw": 22.0, "head_yaw": -46.0,
					"lu": Vector3(0.42, -0.74, -0.52), "lf": Vector3(-0.14, -0.14, 0.98),
					"ru": Vector3(-0.04, 0.06, 0.99), "rf": Vector3(0.0, 0.06, 0.99),
					"lt": Vector3(0.10, -0.74, 0.66), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.10, -0.76, -0.64), "rs": Vector3(-0.06, -0.82, -0.57),
				}},
				{"t": 0.36, "pose": {
					"hip_drop": 0.16, "hip_shift": Vector3(0, 0, 0.34),
					"pelvis_yaw": -28.0, "torso_pitch": 20.0, "torso_yaw": -16.0, "head_yaw": 38.0,
					"lu": Vector3(0.06, 0.10, 0.99), "lf": Vector3(0.0, 0.12, 0.99),
					"ru": Vector3(-0.26, -0.88, 0.39), "rf": Vector3(0.28, 0.64, 0.71),
					"lt": Vector3(0.16, -0.82, 0.55), "ls": Vector3(0.10, -0.96, -0.22),
					"rt": Vector3(-0.16, -0.82, -0.55), "rs": Vector3(-0.10, -0.92, -0.36),
				}},
				{"t": 0.68, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},

		# ---------------- MMA (Tariq's Specialty — with Pressure Branch Window) ----------------
		"mma_jab_cross": {
			"name": "1-2 Jab-Cross -> Left Leg Kick",
			"stance": Stance.MMA,
			"duration": 0.68,
			"hit_start": 0.10,
			"hit_end": 0.46,
			"damage": 16.0,
			"knockback": 0.90,
			"hit_height": "low",
			"limb": "l_foot",
			"reach": 1.28,
			"lunge": 0.32,
			"branch_start": 0.20,
			"branch_end": 0.48,
			"branch_specialty": Stance.MMA,
			"branch_light": "mma_branch_body_rip",
			"branch_heavy": "mma_branch_overhand",
			"branch_kick": "mma_switch_knee",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.12, "pose": {
					"hip_drop": 0.12, "hip_shift": Vector3(0, 0, 0.14),
					"pelvis_yaw": 12.0, "torso_pitch": 18.0, "torso_yaw": 16.0, "head_yaw": -24.0,
					"lu": Vector3(0.06, 0.10, 0.99), "lf": Vector3(0.0, 0.12, 0.99),
					"ru": Vector3(-0.34, -0.68, 0.65), "rf": Vector3(0.24, 0.82, 0.52),
					"lt": Vector3(0.16, -0.82, 0.55), "ls": Vector3(0.10, -0.97, -0.20),
					"rt": Vector3(-0.16, -0.84, -0.52), "rs": Vector3(-0.10, -0.92, -0.36),
				}},
				{"t": 0.24, "pose": {
					"hip_drop": 0.13, "hip_shift": Vector3(0, 0, 0.24),
					"pelvis_yaw": -32.0, "torso_pitch": 20.0, "torso_yaw": -26.0, "head_yaw": 48.0,
					"lu": Vector3(0.34, -0.68, 0.65), "lf": Vector3(-0.24, 0.82, 0.52),
					"ru": Vector3(-0.04, 0.12, 0.99), "rf": Vector3(0.0, 0.12, 0.99),
					"lt": Vector3(0.14, -0.80, 0.58), "ls": Vector3(0.08, -0.97, -0.18),
					"rt": Vector3(-0.16, -0.80, -0.58), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				# Beat 3: Snapping LEFT-leg inside calf/thigh kick!
				{"t": 0.42, "pose": {
					"hip_drop": 0.08, "hip_shift": Vector3(0, 0, 0.28),
					"pelvis_yaw": -54.0, "torso_pitch": -8.0, "torso_yaw": -14.0, "head_yaw": 58.0,
					"lu": Vector3(0.42, -0.65, -0.63), "lf": Vector3(0.18, 0.45, -0.87),
					"ru": Vector3(-0.26, -0.78, 0.57), "rf": Vector3(0.24, 0.72, 0.65),
					"lt": Vector3(-0.18, -0.18, 0.97), "ls": Vector3(-0.24, -0.24, 0.94),
					"rt": Vector3(-0.08, -0.98, -0.18), "rs": Vector3(-0.04, -0.99, -0.05),
				}},
				{"t": 0.68, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},

		"mma_roundhouse": {
			"name": "MMA Rear High Roundhouse",
			"stance": Stance.MMA,
			"duration": 0.58,
			"hit_start": 0.18,
			"hit_end": 0.34,
			"damage": 20.0,
			"knockback": 1.45,
			"hit_height": "high",
			"limb": "r_foot",
			"reach": 1.38,
			"lunge": 0.26,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.26, "pose": {
					"hip_drop": 0.05, "hip_shift": Vector3(0, 0.03, 0.22),
					"pelvis_yaw": 74.0, "torso_pitch": -22.0, "torso_yaw": 20.0, "head_yaw": -78.0,
					"lu": Vector3(0.50, -0.55, -0.67), "lf": Vector3(0.25, 0.55, -0.80),
					"ru": Vector3(-0.45, -0.75, 0.48), "rf": Vector3(-0.20, -0.85, 0.48),
					"lt": Vector3(0.08, -0.98, 0.16), "ls": Vector3(0.04, -0.99, 0.04),
					"rt": Vector3(0.22, 0.44, 0.87), "rs": Vector3(0.28, 0.48, 0.83),
				}},
				{"t": 0.58, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},

		"mma_switch_knee": {
			"name": "Switch Knee Strike",
			"stance": Stance.MMA,
			"duration": 0.54,
			"hit_start": 0.18,
			"hit_end": 0.32,
			"damage": 19.0,
			"knockback": 1.25,
			"hit_height": "mid",
			"limb": "r_shin",
			"reach": 1.15,
			"lunge": 0.36,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.24, "pose": {
					"hip_drop": -0.05, "hip_shift": Vector3(0, 0.12, 0.30),
					"pelvis_yaw": 18.0, "torso_pitch": -14.0, "torso_yaw": 10.0, "head_yaw": -22.0,
					"lu": Vector3(0.20, -0.10, 0.97), "lf": Vector3(-0.15, -0.65, 0.74),
					"ru": Vector3(-0.20, -0.10, 0.97), "rf": Vector3(0.15, -0.65, 0.74),
					"lt": Vector3(0.08, -0.96, -0.26), "ls": Vector3(0.05, -0.95, -0.30),
					"rt": Vector3(-0.08, 0.46, 0.88), "rs": Vector3(-0.06, -0.78, -0.62),
				}},
				{"t": 0.54, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},

		# Tariq MMA Specialty Branch A (Fast Liver Hook / Body Rip — quick close-range pressure)
		"mma_branch_body_rip": {
			"name": "BRANCH: MMA Body Rip",
			"stance": Stance.MMA,
			"duration": 0.44,
			"hit_start": 0.12,
			"hit_end": 0.26,
			"damage": 15.0,
			"knockback": 0.75,
			"hit_height": "mid",
			"limb": "l_hand",
			"reach": 1.16,
			"lunge": 0.26,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.09, "pose": {
					"hip_drop": 0.24, "hip_shift": Vector3(0.06, 0, 0.06),
					"pelvis_yaw": -38.0, "torso_pitch": 26.0, "torso_yaw": -20.0, "head_yaw": 44.0,
					"lu": Vector3(0.38, -0.78, 0.48), "lf": Vector3(-0.34, 0.12, 0.93),
					"ru": Vector3(-0.26, -0.88, 0.39), "rf": Vector3(0.28, 0.68, 0.67),
					"lt": Vector3(0.18, -0.78, 0.60), "ls": Vector3(0.10, -0.96, -0.22),
					"rt": Vector3(-0.18, -0.80, -0.57), "rs": Vector3(-0.10, -0.90, -0.42),
				}},
				{"t": 0.20, "pose": {
					"hip_drop": 0.18, "hip_shift": Vector3(-0.04, 0, 0.22),
					"pelvis_yaw": 32.0, "torso_pitch": 22.0, "torso_yaw": 28.0, "head_yaw": -46.0,
					"lu": Vector3(-0.08, -0.18, 0.98), "lf": Vector3(-0.32, 0.24, 0.91),
					"ru": Vector3(-0.32, -0.82, 0.47), "rf": Vector3(0.30, 0.68, 0.66),
					"lt": Vector3(0.16, -0.80, 0.58), "ls": Vector3(0.10, -0.96, -0.20),
					"rt": Vector3(-0.18, -0.78, -0.59), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.44, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},

		# Tariq MMA Specialty Branch B (Delayed Overhand Right — heavy overhead guard-breaker!)
		"mma_branch_overhand": {
			"name": "BRANCH: MMA Overhand Right",
			"stance": Stance.MMA,
			"duration": 0.64,
			"hit_start": 0.28,
			"hit_end": 0.44,
			"damage": 21.0,
			"knockback": 1.45,
			"hit_height": "overhead",
			"limb": "r_hand",
			"reach": 1.26,
			"lunge": 0.36,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.18, "pose": {
					"hip_drop": 0.26, "hip_shift": Vector3(0.08, 0, 0.02),
					"pelvis_yaw": -46.0, "torso_pitch": 24.0, "torso_yaw": -28.0, "head_yaw": 58.0,
					"lu": Vector3(0.28, -0.72, 0.63), "lf": Vector3(-0.28, 0.68, 0.67),
					"ru": Vector3(-0.56, 0.18, -0.80), "rf": Vector3(-0.18, 0.62, -0.76),
					"lt": Vector3(0.18, -0.76, 0.62), "ls": Vector3(0.10, -0.96, -0.22),
					"rt": Vector3(-0.18, -0.78, -0.59), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.34, "pose": {
					"hip_drop": 0.16, "hip_shift": Vector3(-0.06, 0, 0.30),
					"pelvis_yaw": 48.0, "torso_pitch": 30.0, "torso_yaw": 34.0, "head_yaw": -64.0,
					"lu": Vector3(0.48, -0.68, -0.55), "lf": Vector3(0.16, 0.45, -0.88),
					"ru": Vector3(0.08, 0.12, 0.99), "rf": Vector3(0.22, -0.06, 0.97),
					"lt": Vector3(0.16, -0.76, 0.62), "ls": Vector3(0.10, -0.97, -0.18),
					"rt": Vector3(-0.18, -0.76, -0.62), "rs": Vector3(-0.10, -0.84, -0.53),
				}},
				{"t": 0.64, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},

		# ---------------- CROSS-STYLE COMBO (Karate Opener -> Kung Fu Flow + Live Branch!) ----------------
		"combo_karate_to_kungfu": {
			"name": "COMBO: Karate -> Kung Fu Flow",
			"stance": Stance.KARATE,
			"end_stance": Stance.KUNG_FU,
			"duration": 0.72,
			"hit_start": 0.14,
			"hit_end": 0.44,
			"damage": 16.0,
			"knockback": 0.55,
			"hit_height": "mid",
			"limb": "l_hand",
			"reach": 1.26,
			"lunge": 0.38,
			"branch_start": 0.36,
			"branch_end": 0.64,
			"branch_specialty": Stance.KUNG_FU,
			"branch_light": "kf_branch_low_sweep",
			"branch_heavy": "kf_branch_crane_snap",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				# Beat 1: Crisp Karate Gyaku-Zuki reverse straight punch
				{"t": 0.16, "pose": {
					"hip_drop": 0.15, "hip_shift": Vector3(0, 0, 0.24),
					"pelvis_yaw": 34.0, "torso_pitch": 12.0, "torso_yaw": 24.0, "head_yaw": -48.0,
					"lu": Vector3(0.45, -0.74, -0.50), "lf": Vector3(-0.15, -0.18, 0.97),
					"ru": Vector3(-0.04, 0.05, 0.99), "rf": Vector3(0.0, 0.04, 0.99),
					"lt": Vector3(0.10, -0.68, 0.72), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.10, -0.74, -0.66), "rs": Vector3(-0.06, -0.80, -0.60),
				}},
				# Beat 2: Fluid hip blade into Kung Fu open-palm thrust (opens branch window!)
				{"t": 0.38, "pose": {
					"hip_drop": 0.14, "hip_shift": Vector3(0, 0, 0.36),
					"pelvis_yaw": -44.0, "torso_pitch": 14.0, "torso_yaw": -12.0, "head_yaw": 48.0,
					"lu": Vector3(0.05, 0.12, 0.99), "lf": Vector3(0.0, 0.16, 0.98),
					"ru": Vector3(-0.56, -0.45, 0.69), "rf": Vector3(0.28, 0.65, 0.70),
					"lt": Vector3(0.16, -0.74, 0.65), "ls": Vector3(0.08, -0.98, 0.14),
					"rt": Vector3(-0.20, -0.76, -0.61), "rs": Vector3(-0.12, -0.92, -0.37),
				}},
				{"t": 0.72, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		# ---------------- TARIQ CROSS-STYLE COMBO (MMA Step-In -> Karate Snap + MMA Branch!) ----------------
		"combo_mma_to_karate": {
			"name": "COMBO: MMA -> Karate Snap",
			"stance": Stance.MMA,
			"end_stance": Stance.KARATE,
			"duration": 0.70,
			"hit_start": 0.14,
			"hit_end": 0.42,
			"damage": 17.0,
			"knockback": 0.70,
			"hit_height": "mid",
			"limb": "r_hand",
			"reach": 1.26,
			"lunge": 0.36,
			"branch_start": 0.34,
			"branch_end": 0.62,
			"branch_specialty": Stance.MMA,
			"branch_light": "mma_branch_body_rip",
			"branch_heavy": "mma_branch_overhand",
			"branch_kick": "mma_switch_knee",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				# Beat 1: Tight MMA right cross step-in
				{"t": 0.16, "pose": {
					"hip_drop": 0.14, "hip_shift": Vector3(0, 0, 0.22),
					"pelvis_yaw": 28.0, "torso_pitch": 18.0, "torso_yaw": 24.0, "head_yaw": -44.0,
					"lu": Vector3(0.34, -0.70, 0.62), "lf": Vector3(-0.24, 0.78, 0.58),
					"ru": Vector3(-0.04, 0.08, 0.99), "rf": Vector3(0.0, 0.08, 0.99),
					"lt": Vector3(0.14, -0.80, 0.58), "ls": Vector3(0.08, -0.97, -0.18),
					"rt": Vector3(-0.16, -0.80, -0.58), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				# Beat 2: Rise into upright Karate reverse snap (opens Tariq's MMA branch window!)
				{"t": 0.36, "pose": {
					"hip_drop": 0.08, "hip_shift": Vector3(0, 0, 0.32),
					"pelvis_yaw": -20.0, "torso_pitch": 4.0, "torso_yaw": -14.0, "head_yaw": 28.0,
					"lu": Vector3(0.04, 0.06, 0.99), "lf": Vector3(0.0, 0.08, 0.99),
					"ru": Vector3(-0.24, -0.82, -0.52), "rf": Vector3(0.06, -0.02, 0.99),
					"lt": Vector3(0.10, -0.82, 0.56), "ls": Vector3(0.05, -0.99, 0.04),
					"rt": Vector3(-0.12, -0.84, -0.53), "rs": Vector3(-0.06, -0.88, -0.47),
				}},
				{"t": 0.70, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},

		# ---------------- LEVEL PROGRESSION UNLOCKABLE COMBOS ----------------
		# Level 1 Reward: Kung Fu Twin Dragon Sequence (opens quick/delayed branch finish!)
		"unlock_kf_twin_dragon": {
			"name": "UNLOCKED: Twin Dragon Sequence",
			"stance": Stance.KUNG_FU,
			"end_stance": Stance.KUNG_FU,
			"duration": 0.66,
			"hit_start": 0.14,
			"hit_end": 0.42,
			"damage": 17.0,
			"knockback": 0.75,
			"hit_height": "mid",
			"limb": "r_hand",
			"reach": 1.24,
			"lunge": 0.34,
			"branch_start": 0.24,
			"branch_end": 0.52,
			"branch_light": "kf_branch_low_sweep",
			"branch_heavy": "kf_branch_crane_snap",
			"branch_kick": "kf_lotus_snap",
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.16, "pose": {
					"hip_drop": 0.14, "hip_shift": Vector3(0, 0, 0.18),
					"pelvis_yaw": 28.0, "torso_pitch": 14.0, "torso_yaw": 22.0, "head_yaw": -42.0,
					"lu": Vector3(0.05, 0.10, 0.99), "lf": Vector3(0.0, 0.14, 0.99),
					"ru": Vector3(-0.48, -0.52, -0.70), "rf": Vector3(0.18, 0.36, 0.91),
					"lt": Vector3(0.14, -0.74, 0.66), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.18, -0.76, -0.62), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.34, "pose": {
					"hip_drop": 0.12, "hip_shift": Vector3(0, 0.02, 0.30),
					"pelvis_yaw": -44.0, "torso_pitch": 10.0, "torso_yaw": -32.0, "head_yaw": 62.0,
					"lu": Vector3(0.46, -0.45, -0.76), "lf": Vector3(0.16, 0.45, -0.88),
					"ru": Vector3(-0.04, 0.16, 0.99), "rf": Vector3(0.06, 0.18, 0.98),
					"lt": Vector3(0.16, -0.74, 0.65), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.18, -0.76, -0.62), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.66, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		# Level 2 Reward: Karate Opener flowing directly into Kung Fu Stance
		"unlock_karate_flow_kf": {
			"name": "UNLOCKED: Shuto -> Kung Fu Flow",
			"stance": Stance.KARATE,
			"end_stance": Stance.KUNG_FU,
			"duration": 0.68,
			"hit_start": 0.14,
			"hit_end": 0.42,
			"damage": 18.0,
			"knockback": 0.85,
			"hit_height": "mid",
			"limb": "r_hand",
			"reach": 1.28,
			"lunge": 0.36,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.16, "pose": {
					"hip_drop": 0.10, "hip_shift": Vector3(0, 0, 0.16),
					"pelvis_yaw": -36.0, "torso_pitch": 6.0, "torso_yaw": -20.0, "head_yaw": 48.0,
					"lu": Vector3(0.06, 0.12, 0.99), "lf": Vector3(-0.12, 0.16, 0.98),
					"ru": Vector3(-0.34, -0.74, -0.58), "rf": Vector3(0.14, 0.12, 0.98),
					"lt": Vector3(0.12, -0.78, 0.61), "ls": Vector3(0.06, -0.99, 0.06),
					"rt": Vector3(-0.12, -0.80, -0.58), "rs": Vector3(-0.06, -0.86, -0.50),
				}},
				{"t": 0.36, "pose": {
					"hip_drop": 0.16, "hip_shift": Vector3(0, 0, 0.32),
					"pelvis_yaw": -50.0, "torso_pitch": 12.0, "torso_yaw": 18.0, "head_yaw": 34.0,
					"lu": Vector3(0.24, -0.45, 0.86), "lf": Vector3(-0.12, 0.25, 0.96),
					"ru": Vector3(-0.04, 0.12, 0.99), "rf": Vector3(0.08, 0.16, 0.98),
					"lt": Vector3(0.18, -0.74, 0.65), "ls": Vector3(0.10, -0.98, 0.14),
					"rt": Vector3(-0.22, -0.74, -0.63), "rs": Vector3(-0.12, -0.92, -0.37),
				}},
				{"t": 0.68, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},

		# Level 3 Reward: MMA Reposition Pivot ending in Karate Stance
		"unlock_mma_reposition_karate": {
			"name": "UNLOCKED: MMA Pivot -> Karate",
			"stance": Stance.MMA,
			"end_stance": Stance.KARATE,
			"duration": 0.68,
			"hit_start": 0.14,
			"hit_end": 0.42,
			"damage": 19.0,
			"knockback": 1.05,
			"hit_height": "mid",
			"limb": "r_hand",
			"reach": 1.28,
			"lunge": 0.40,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.16, "pose": {
					"hip_drop": 0.24, "hip_shift": Vector3(0.12, 0, 0.18),
					"pelvis_yaw": -34.0, "torso_pitch": 24.0, "torso_yaw": -18.0, "head_yaw": 46.0,
					"lu": Vector3(0.20, -0.42, 0.88), "lf": Vector3(-0.34, 0.42, 0.84),
					"ru": Vector3(-0.30, -0.78, 0.55), "rf": Vector3(0.28, 0.65, 0.70),
					"lt": Vector3(0.16, -0.78, 0.60), "ls": Vector3(0.10, -0.96, -0.20),
					"rt": Vector3(-0.16, -0.80, -0.58), "rs": Vector3(-0.10, -0.90, -0.42),
				}},
				{"t": 0.36, "pose": {
					"hip_drop": 0.08, "hip_shift": Vector3(-0.04, 0, 0.34),
					"pelvis_yaw": 26.0, "torso_pitch": 4.0, "torso_yaw": 18.0, "head_yaw": -36.0,
					"lu": Vector3(0.32, -0.76, -0.56), "lf": Vector3(-0.12, -0.06, 0.99),
					"ru": Vector3(-0.04, 0.08, 0.99), "rf": Vector3(0.0, 0.08, 0.99),
					"lt": Vector3(0.10, -0.80, 0.59), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.10, -0.82, -0.56), "rs": Vector3(-0.05, -0.88, -0.47),
				}},
				{"t": 0.68, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},
	}

static func get_signature_moves() -> Dictionary:
	return {
		# 1. Jian — Wushu 3-Beat Wing Chun Chain Palm Flurry (coil -> L palm -> R palm -> explosive double palm!)
		"sig_jian_dragon_palm": {
			"name": "SIGNATURE: Whirlwind Dragon Palm",
			"stance": Stance.KUNG_FU, "duration": 0.72, "hit_start": 0.14, "hit_end": 0.46,
			"damage": 22.0, "knockback": 1.45, "hit_height": "mid", "limb": "r_hand",
			"reach": 1.38, "lunge": 0.48, "knockdown": false, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.09, "pose": {
					"hip_drop": 0.28, "hip_shift": Vector3(0, 0, -0.06),
					"pelvis_yaw": -68.0, "torso_pitch": 14.0, "torso_yaw": -24.0, "head_yaw": 74.0,
					"lu": Vector3(0.35, -0.35, 0.87), "lf": Vector3(-0.15, 0.45, 0.88),
					"ru": Vector3(-0.62, 0.10, -0.78), "rf": Vector3(0.25, 0.55, 0.79),
					"lt": Vector3(0.20, -0.64, 0.74), "ls": Vector3(0.10, -0.96, 0.20),
					"rt": Vector3(-0.24, -0.62, -0.74), "rs": Vector3(-0.14, -0.90, -0.40),
				}},
				{"t": 0.17, "pose": {
					"hip_drop": 0.20, "hip_shift": Vector3(0, 0, 0.18),
					"pelvis_yaw": 34.0, "torso_pitch": 18.0, "torso_yaw": 30.0, "head_yaw": -54.0,
					"lu": Vector3(0.02, 0.14, 0.99), "lf": Vector3(0.0, 0.16, 0.99),
					"ru": Vector3(-0.56, -0.40, -0.72), "rf": Vector3(0.18, 0.40, 0.90),
					"lt": Vector3(0.16, -0.70, 0.69), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.20, -0.70, -0.68), "rs": Vector3(-0.10, -0.84, -0.53),
				}},
				{"t": 0.28, "pose": {
					"hip_drop": 0.18, "hip_shift": Vector3(0, 0, 0.28),
					"pelvis_yaw": -36.0, "torso_pitch": 18.0, "torso_yaw": -28.0, "head_yaw": 54.0,
					"lu": Vector3(0.55, -0.40, -0.73), "lf": Vector3(-0.18, 0.40, 0.90),
					"ru": Vector3(-0.02, 0.16, 0.99), "rf": Vector3(0.0, 0.18, 0.98),
					"lt": Vector3(0.16, -0.70, 0.69), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.20, -0.70, -0.68), "rs": Vector3(-0.10, -0.84, -0.53),
				}},
				{"t": 0.42, "pose": {
					"hip_drop": 0.14, "hip_shift": Vector3(0, 0.02, 0.38),
					"pelvis_yaw": 6.0, "torso_pitch": 24.0, "torso_yaw": 6.0, "head_yaw": -10.0,
					"lu": Vector3(0.10, 0.12, 0.99), "lf": Vector3(0.04, 0.14, 0.99),
					"ru": Vector3(-0.10, 0.12, 0.99), "rf": Vector3(-0.04, 0.14, 0.99),
					"lt": Vector3(0.14, -0.74, 0.66), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.18, -0.74, -0.65), "rs": Vector3(-0.10, -0.82, -0.56),
				}},
				{"t": 0.72, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},
		# 2. Tariq — MMA Bob-Slip + Leaping Cage Superman Punch (fake knee lift -> mid-air rear-leg kickback + diving right bomb!)
		"sig_tariq_superman": {
			"name": "SIGNATURE: Cage Superman Punch",
			"stance": Stance.MMA, "duration": 0.72, "hit_start": 0.24, "hit_end": 0.44,
			"damage": 24.0, "knockback": 1.65, "hit_height": "overhead", "limb": "r_hand",
			"reach": 1.44, "lunge": 0.56, "knockdown": true, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.12, "pose": {
					"hip_drop": 0.30, "hip_shift": Vector3(0.08, 0, 0.04),
					"pelvis_yaw": -42.0, "torso_pitch": 30.0, "torso_yaw": -24.0, "head_yaw": 54.0,
					"lu": Vector3(0.24, -0.55, 0.80), "lf": Vector3(-0.32, 0.82, 0.47),
					"ru": Vector3(-0.42, -0.65, 0.63), "rf": Vector3(0.32, 0.82, 0.47),
					"lt": Vector3(0.16, -0.74, 0.65), "ls": Vector3(0.10, -0.96, -0.22),
					"rt": Vector3(-0.16, -0.74, -0.65), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.21, "pose": {
					"hip_drop": -0.06, "hip_shift": Vector3(0, 0.18, 0.22),
					"pelvis_yaw": -20.0, "torso_pitch": 18.0, "torso_yaw": -22.0, "head_yaw": 34.0,
					"lu": Vector3(0.32, 0.28, 0.90), "lf": Vector3(-0.22, 0.70, 0.68),
					"ru": Vector3(-0.62, 0.24, -0.75), "rf": Vector3(0.08, 0.62, 0.78),
					"lt": Vector3(0.12, -0.35, 0.93), "ls": Vector3(0.06, -0.94, -0.34),
					"rt": Vector3(-0.14, 0.22, 0.96), "rs": Vector3(-0.08, -0.90, -0.42),
				}},
				{"t": 0.34, "pose": {
					"hip_drop": -0.04, "hip_shift": Vector3(0, 0.22, 0.46),
					"pelvis_yaw": 48.0, "torso_pitch": 34.0, "torso_yaw": 34.0, "head_yaw": -66.0,
					"lu": Vector3(0.62, -0.32, -0.71), "lf": Vector3(0.35, 0.32, -0.88),
					"ru": Vector3(-0.02, 0.20, 0.98), "rf": Vector3(0.02, 0.04, 0.99),
					"lt": Vector3(0.12, -0.82, 0.56), "ls": Vector3(0.06, -0.98, 0.12),
					"rt": Vector3(-0.14, -0.18, -0.97), "rs": Vector3(-0.10, -0.36, -0.93),
				}},
				{"t": 0.48, "pose": {
					"hip_drop": 0.22, "hip_shift": Vector3(0, 0.0, 0.40),
					"pelvis_yaw": 26.0, "torso_pitch": 26.0, "torso_yaw": 18.0, "head_yaw": -36.0,
					"lu": Vector3(0.36, -0.60, 0.71), "lf": Vector3(-0.28, 0.74, 0.61),
					"ru": Vector3(-0.16, -0.30, 0.94), "rf": Vector3(0.16, 0.55, 0.82),
					"lt": Vector3(0.16, -0.78, 0.60), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.16, -0.76, -0.63), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.72, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},
		# 3. Elena — Sambo Collar-Clinch Step-In + Explosive Inside Leg Trip (clinch grab -> drop low -> whip leg reap!)
		"sig_elena_sambo_trip": {
			"name": "SIGNATURE: Sambo Inside Trip",
			"stance": Stance.KARATE, "duration": 0.62, "hit_start": 0.18, "hit_end": 0.36,
			"damage": 20.0, "knockback": 1.30, "hit_height": "low", "limb": "l_foot",
			"reach": 1.38, "lunge": 0.42, "knockdown": true, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.11, "pose": {
					"hip_drop": 0.14, "hip_shift": Vector3(0, 0, 0.14),
					"pelvis_yaw": -18.0, "torso_pitch": 16.0, "torso_yaw": -10.0, "head_yaw": 24.0,
					"lu": Vector3(0.24, 0.18, 0.95), "lf": Vector3(-0.20, 0.36, 0.91),
					"ru": Vector3(-0.24, 0.12, 0.96), "rf": Vector3(0.20, 0.32, 0.93),
					"lt": Vector3(0.14, -0.82, 0.56), "ls": Vector3(0.08, -0.98, 0.10),
					"rt": Vector3(-0.14, -0.82, -0.56), "rs": Vector3(-0.08, -0.92, -0.38),
				}},
				{"t": 0.24, "pose": {
					"hip_drop": 0.48, "hip_shift": Vector3(0, 0, 0.32),
					"pelvis_yaw": 64.0, "torso_pitch": 28.0, "torso_yaw": 24.0, "head_yaw": -70.0,
					"lu": Vector3(0.58, 0.22, 0.78), "lf": Vector3(-0.18, 0.42, 0.89),
					"ru": Vector3(-0.60, -0.58, 0.55), "rf": Vector3(0.12, 0.28, 0.95),
					"lt": Vector3(0.22, -0.18, 0.96), "ls": Vector3(0.10, -0.14, 0.98),
					"rt": Vector3(-0.22, -0.46, -0.86), "rs": Vector3(-0.14, -0.96, 0.24),
				}},
				{"t": 0.40, "pose": {
					"hip_drop": 0.32, "hip_shift": Vector3(0, 0, 0.24),
					"pelvis_yaw": 36.0, "torso_pitch": 18.0, "torso_yaw": 12.0, "head_yaw": -40.0,
					"lu": Vector3(0.35, -0.35, 0.87), "lf": Vector3(-0.20, 0.40, 0.89),
					"ru": Vector3(-0.35, -0.55, 0.76), "rf": Vector3(0.20, 0.35, 0.91),
					"lt": Vector3(0.14, -0.78, 0.61), "ls": Vector3(0.08, -0.98, 0.10),
					"rt": Vector3(-0.16, -0.76, -0.63), "rs": Vector3(-0.10, -0.90, -0.42),
				}},
				{"t": 0.62, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},
		# 4. Amara — Muay Thai Double-Hand Clinch Pull + Explosive Airborne Flying Knee!
		"sig_amara_flying_knee": {
			"name": "SIGNATURE: Muay Thai Flying Knee",
			"stance": Stance.MMA, "duration": 0.66, "hit_start": 0.20, "hit_end": 0.38,
			"damage": 23.0, "knockback": 1.55, "hit_height": "mid", "limb": "r_shin",
			"reach": 1.42, "lunge": 0.54, "knockdown": false, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.12, "pose": {
					"hip_drop": 0.28, "hip_shift": Vector3(0, 0, 0.10),
					"pelvis_yaw": -18.0, "torso_pitch": 22.0, "torso_yaw": -8.0, "head_yaw": 22.0,
					"lu": Vector3(0.26, 0.28, 0.92), "lf": Vector3(-0.22, 0.64, 0.74),
					"ru": Vector3(-0.26, 0.28, 0.92), "rf": Vector3(0.22, 0.64, 0.74),
					"lt": Vector3(0.14, -0.74, 0.66), "ls": Vector3(0.08, -0.96, -0.24),
					"rt": Vector3(-0.16, -0.74, -0.65), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.27, "pose": {
					"hip_drop": -0.14, "hip_shift": Vector3(0, 0.24, 0.42),
					"pelvis_yaw": 28.0, "torso_pitch": -16.0, "torso_yaw": 18.0, "head_yaw": -36.0,
					"lu": Vector3(0.30, -0.45, 0.84), "lf": Vector3(-0.28, 0.22, 0.93),
					"ru": Vector3(-0.34, -0.52, 0.78), "rf": Vector3(0.26, 0.18, 0.95),
					"lt": Vector3(0.08, -0.94, 0.32), "ls": Vector3(0.04, -0.98, -0.16),
					"rt": Vector3(-0.08, 0.62, 0.78), "rs": Vector3(-0.06, -0.86, -0.50),
				}},
				{"t": 0.42, "pose": {
					"hip_drop": 0.12, "hip_shift": Vector3(0, 0.04, 0.32),
					"pelvis_yaw": 12.0, "torso_pitch": 12.0, "torso_yaw": 6.0, "head_yaw": -14.0,
					"lu": Vector3(0.24, -0.72, 0.65), "lf": Vector3(-0.32, 0.80, 0.50),
					"ru": Vector3(-0.24, -0.72, 0.65), "rf": Vector3(0.32, 0.80, 0.50),
					"lt": Vector3(0.14, -0.84, 0.52), "ls": Vector3(0.08, -0.98, 0.08),
					"rt": Vector3(-0.14, -0.84, -0.52), "rs": Vector3(-0.08, -0.92, -0.38),
				}},
				{"t": 0.66, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},
		# 5. Vikram — Kalaripayattu Low Tiger Coil -> Acrobatic Leaping High Vault Kick!
		"sig_vikram_kalari_vault": {
			"name": "SIGNATURE: Kalari Vaulting Kick",
			"stance": Stance.KUNG_FU, "duration": 0.70, "hit_start": 0.22, "hit_end": 0.42,
			"damage": 23.0, "knockback": 1.55, "hit_height": "high", "limb": "r_foot",
			"reach": 1.50, "lunge": 0.52, "knockdown": false, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.13, "pose": {
					"hip_drop": 0.38, "hip_shift": Vector3(0, 0, 0.06),
					"pelvis_yaw": -54.0, "torso_pitch": 26.0, "torso_yaw": -16.0, "head_yaw": 58.0,
					"lu": Vector3(0.45, -0.55, 0.70), "lf": Vector3(0.10, -0.45, 0.89),
					"ru": Vector3(-0.55, -0.20, -0.81), "rf": Vector3(-0.20, 0.45, -0.87),
					"lt": Vector3(0.22, -0.58, 0.78), "ls": Vector3(0.10, -0.96, 0.24),
					"rt": Vector3(-0.24, -0.58, -0.78), "rs": Vector3(-0.14, -0.90, -0.40),
				}},
				{"t": 0.29, "pose": {
					"hip_drop": -0.10, "hip_shift": Vector3(0, 0.22, 0.42),
					"pelvis_yaw": 44.0, "torso_pitch": -28.0, "torso_yaw": 26.0, "head_yaw": -56.0,
					"lu": Vector3(0.75, 0.38, -0.54), "lf": Vector3(0.55, 0.58, -0.60),
					"ru": Vector3(-0.50, -0.20, 0.84), "rf": Vector3(-0.15, 0.45, 0.88),
					"lt": Vector3(0.06, -0.96, 0.24), "ls": Vector3(0.04, -0.98, -0.12),
					"rt": Vector3(-0.06, 0.64, 0.77), "rs": Vector3(-0.04, 0.68, 0.73),
				}},
				{"t": 0.46, "pose": {
					"hip_drop": 0.16, "hip_shift": Vector3(0, 0.02, 0.28),
					"pelvis_yaw": 12.0, "torso_pitch": 8.0, "torso_yaw": 8.0, "head_yaw": -16.0,
					"lu": Vector3(0.32, -0.35, 0.88), "lf": Vector3(-0.10, 0.35, 0.93),
					"ru": Vector3(-0.42, -0.45, -0.78), "rf": Vector3(0.22, 0.40, 0.89),
					"lt": Vector3(0.14, -0.82, 0.56), "ls": Vector3(0.08, -0.98, 0.12),
					"rt": Vector3(-0.16, -0.80, -0.58), "rs": Vector3(-0.10, -0.92, -0.38),
				}},
				{"t": 0.70, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},
		# 6. Freja — Judo Collar-Sleeve Step-In + Deep Outer Leg Reap (Osoto-Gari!)
		"sig_freja_osoto_reap": {
			"name": "SIGNATURE: Osoto-Gari Reap",
			"stance": Stance.KARATE, "duration": 0.68, "hit_start": 0.22, "hit_end": 0.40,
			"damage": 24.0, "knockback": 1.55, "hit_height": "low", "limb": "r_foot",
			"reach": 1.36, "lunge": 0.42, "knockdown": true, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.14, "pose": {
					"hip_drop": 0.12, "hip_shift": Vector3(0.06, 0, 0.16),
					"pelvis_yaw": -20.0, "torso_pitch": 12.0, "torso_yaw": -12.0, "head_yaw": 26.0,
					"lu": Vector3(0.22, 0.18, 0.96), "lf": Vector3(-0.24, 0.42, 0.87),
					"ru": Vector3(-0.22, 0.10, 0.97), "rf": Vector3(0.24, 0.34, 0.91),
					"lt": Vector3(0.10, -0.88, 0.46), "ls": Vector3(0.06, -0.99, 0.06),
					"rt": Vector3(-0.12, -0.88, -0.46), "rs": Vector3(-0.06, -0.92, -0.38),
				}},
				{"t": 0.28, "pose": {
					"hip_drop": 0.20, "hip_shift": Vector3(0, 0.04, 0.32),
					"pelvis_yaw": 52.0, "torso_pitch": 30.0, "torso_yaw": 28.0, "head_yaw": -62.0,
					"lu": Vector3(0.32, -0.25, 0.91), "lf": Vector3(-0.22, 0.15, 0.96),
					"ru": Vector3(-0.34, -0.35, 0.87), "rf": Vector3(0.20, 0.08, 0.98),
					"lt": Vector3(0.10, -0.96, 0.24), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.22, -0.14, 0.96), "rs": Vector3(-0.16, -0.20, 0.97),
				}},
				{"t": 0.44, "pose": {
					"hip_drop": 0.24, "hip_shift": Vector3(0, 0, 0.28),
					"pelvis_yaw": 28.0, "torso_pitch": 26.0, "torso_yaw": 16.0, "head_yaw": -34.0,
					"lu": Vector3(0.32, -0.55, 0.77), "lf": Vector3(-0.18, -0.15, 0.97),
					"ru": Vector3(-0.32, -0.60, 0.73), "rf": Vector3(0.18, -0.15, 0.97),
					"lt": Vector3(0.10, -0.88, 0.46), "ls": Vector3(0.05, -0.99, 0.05),
					"rt": Vector3(-0.14, -0.78, -0.61), "rs": Vector3(-0.08, -0.90, -0.42),
				}},
				{"t": 0.68, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},
		# 7. Bintang — Pencak Silat Harimau Tiger-Crouch Floor Slide + Low Whipping Slash!
		"sig_bintang_harimau_slash": {
			"name": "SIGNATURE: Harimau Low Slash",
			"stance": Stance.KUNG_FU, "duration": 0.60, "hit_start": 0.14, "hit_end": 0.34,
			"damage": 21.0, "knockback": 1.30, "hit_height": "low", "limb": "l_foot",
			"reach": 1.44, "lunge": 0.48, "knockdown": true, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.10, "pose": {
					"hip_drop": 0.54, "hip_shift": Vector3(0, 0, 0.10),
					"pelvis_yaw": -46.0, "torso_pitch": 38.0, "torso_yaw": -18.0, "head_yaw": 54.0,
					"lu": Vector3(0.35, -0.86, 0.36), "lf": Vector3(0.10, -0.96, 0.24),
					"ru": Vector3(-0.48, -0.80, 0.36), "rf": Vector3(-0.15, -0.94, 0.28),
					"lt": Vector3(0.22, -0.44, 0.87), "ls": Vector3(0.10, -0.92, -0.36),
					"rt": Vector3(-0.24, -0.46, -0.85), "rs": Vector3(-0.14, -0.92, 0.36),
				}},
				{"t": 0.23, "pose": {
					"hip_drop": 0.56, "hip_shift": Vector3(0, 0, 0.36),
					"pelvis_yaw": 68.0, "torso_pitch": 36.0, "torso_yaw": 26.0, "head_yaw": -74.0,
					"lu": Vector3(0.72, 0.24, -0.65), "lf": Vector3(0.54, 0.48, -0.69),
					"ru": Vector3(-0.56, -0.78, 0.28), "rf": Vector3(-0.22, -0.95, 0.20),
					"lt": Vector3(0.18, -0.14, 0.97), "ls": Vector3(0.08, -0.10, 0.99),
					"rt": Vector3(-0.22, -0.42, -0.88), "rs": Vector3(-0.14, -0.96, 0.24),
				}},
				{"t": 0.40, "pose": {
					"hip_drop": 0.42, "hip_shift": Vector3(0, 0, 0.26),
					"pelvis_yaw": 28.0, "torso_pitch": 26.0, "torso_yaw": 10.0, "head_yaw": -32.0,
					"lu": Vector3(0.35, -0.45, 0.82), "lf": Vector3(-0.10, 0.30, 0.95),
					"ru": Vector3(-0.48, -0.60, 0.64), "rf": Vector3(0.15, 0.25, 0.96),
					"lt": Vector3(0.20, -0.64, 0.74), "ls": Vector3(0.10, -0.96, 0.20),
					"rt": Vector3(-0.24, -0.62, -0.74), "rs": Vector3(-0.14, -0.90, -0.40),
				}},
				{"t": 0.60, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},
		# 8. Tane — Armored 110-Degree Windup Samoan Haymaker (huge rear coil -> explosive overhead smash -> heavy follow-through!)
		"sig_tane_haymaker": {
			"name": "SIGNATURE: Samoan Haymaker",
			"stance": Stance.MMA, "duration": 0.76, "hit_start": 0.26, "hit_end": 0.46,
			"damage": 27.0, "knockback": 1.95, "hit_height": "overhead", "limb": "r_hand",
			"reach": 1.38, "lunge": 0.42, "knockdown": true, "armor": true,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.MMA, 0.0)},
				{"t": 0.19, "pose": {
					"hip_drop": 0.28, "hip_shift": Vector3(0, 0, -0.04),
					"pelvis_yaw": -64.0, "torso_pitch": 18.0, "torso_yaw": -38.0, "head_yaw": 78.0,
					"lu": Vector3(0.32, -0.18, 0.93), "lf": Vector3(-0.24, 0.72, 0.65),
					"ru": Vector3(-0.78, 0.24, -0.58), "rf": Vector3(-0.42, 0.56, -0.71),
					"lt": Vector3(0.18, -0.74, 0.65), "ls": Vector3(0.10, -0.98, 0.12),
					"rt": Vector3(-0.20, -0.74, -0.64), "rs": Vector3(-0.10, -0.88, -0.46),
				}},
				{"t": 0.34, "pose": {
					"hip_drop": 0.18, "hip_shift": Vector3(0, 0, 0.36),
					"pelvis_yaw": 58.0, "torso_pitch": 28.0, "torso_yaw": 42.0, "head_yaw": -76.0,
					"lu": Vector3(0.62, -0.45, -0.64), "lf": Vector3(0.30, 0.28, -0.91),
					"ru": Vector3(-0.02, 0.18, 0.98), "rf": Vector3(0.24, 0.06, 0.97),
					"lt": Vector3(0.18, -0.76, 0.62), "ls": Vector3(0.10, -0.98, 0.12),
					"rt": Vector3(-0.20, -0.76, -0.62), "rs": Vector3(-0.10, -0.84, -0.53),
				}},
				{"t": 0.52, "pose": {
					"hip_drop": 0.22, "hip_shift": Vector3(0, 0, 0.32),
					"pelvis_yaw": 68.0, "torso_pitch": 30.0, "torso_yaw": 38.0, "head_yaw": -78.0,
					"lu": Vector3(0.65, -0.55, -0.52), "lf": Vector3(0.32, 0.15, -0.93),
					"ru": Vector3(0.28, -0.10, 0.95), "rf": Vector3(0.55, -0.18, 0.81),
					"lt": Vector3(0.18, -0.76, 0.62), "ls": Vector3(0.10, -0.98, 0.12),
					"rt": Vector3(-0.20, -0.76, -0.62), "rs": Vector3(-0.10, -0.86, -0.50),
				}},
				{"t": 0.76, "pose": get_idle_pose(Stance.MMA, 0.0)},
			],
		},
		# 9. Nadia — Kyokushin 360-Degree Spinning Back-Heel Kick (deep back-turn pivot -> whip high heel -> crisp Karate kime!)
		"sig_nadia_spinning_heel": {
			"name": "SIGNATURE: Spinning Heel Kick",
			"stance": Stance.KARATE, "duration": 0.70, "hit_start": 0.24, "hit_end": 0.44,
			"damage": 24.0, "knockback": 1.65, "hit_height": "high", "limb": "r_foot",
			"reach": 1.52, "lunge": 0.40, "knockdown": false, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KARATE, 0.0)},
				{"t": 0.14, "pose": {
					"hip_drop": 0.14, "hip_shift": Vector3(0, 0, 0.12),
					"pelvis_yaw": -78.0, "torso_pitch": 12.0, "torso_yaw": -36.0, "head_yaw": 84.0,
					"lu": Vector3(0.35, -0.55, 0.76), "lf": Vector3(-0.22, 0.55, 0.80),
					"ru": Vector3(-0.35, -0.60, -0.72), "rf": Vector3(0.22, 0.45, 0.86),
					"lt": Vector3(0.08, -0.94, 0.32), "ls": Vector3(0.04, -0.99, 0.06),
					"rt": Vector3(-0.14, -0.76, -0.63), "rs": Vector3(-0.08, -0.92, -0.38),
				}},
				{"t": 0.31, "pose": {
					"hip_drop": 0.06, "hip_shift": Vector3(0, 0.08, 0.30),
					"pelvis_yaw": 68.0, "torso_pitch": -28.0, "torso_yaw": 34.0, "head_yaw": -74.0,
					"lu": Vector3(0.72, -0.08, -0.69), "lf": Vector3(0.42, 0.36, -0.83),
					"ru": Vector3(-0.38, 0.16, 0.91), "rf": Vector3(0.14, 0.56, 0.82),
					"lt": Vector3(0.06, -0.98, 0.16), "ls": Vector3(0.02, -0.99, 0.04),
					"rt": Vector3(0.28, 0.54, 0.79), "rs": Vector3(0.34, 0.60, 0.72),
				}},
				{"t": 0.48, "pose": {
					"hip_drop": 0.08, "hip_shift": Vector3(0, 0.02, 0.22),
					"pelvis_yaw": 22.0, "torso_pitch": -4.0, "torso_yaw": 12.0, "head_yaw": -24.0,
					"lu": Vector3(0.28, -0.60, 0.75), "lf": Vector3(-0.24, 0.25, 0.94),
					"ru": Vector3(-0.22, -0.76, -0.61), "rf": Vector3(0.10, -0.10, 0.99),
					"lt": Vector3(0.10, -0.88, 0.46), "ls": Vector3(0.05, -0.99, 0.04),
					"rt": Vector3(-0.12, -0.86, -0.50), "rs": Vector3(-0.06, -0.92, -0.38),
				}},
				{"t": 0.70, "pose": get_idle_pose(Stance.KARATE, 0.0)},
			],
		},
		# 10. Mateo — Capoeira Hand-Planted Meia Lua de Compasso (deep ginga dip -> hands reach mat while rear leg whips high!)
		"sig_mateo_meia_lua": {
			"name": "SIGNATURE: Meia Lua de Compasso",
			"stance": Stance.KUNG_FU, "duration": 0.74, "hit_start": 0.24, "hit_end": 0.46,
			"damage": 22.0, "knockback": 1.55, "hit_height": "overhead", "limb": "r_foot",
			"reach": 1.54, "lunge": 0.44, "knockdown": false, "armor": false,
			"keys": [
				{"t": 0.0, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
				{"t": 0.14, "pose": {
					"hip_drop": 0.44, "hip_shift": Vector3(0.10, 0, 0.14),
					"pelvis_yaw": -64.0, "torso_pitch": 48.0, "torso_yaw": -22.0, "head_yaw": 62.0,
					"lu": Vector3(0.28, -0.94, 0.18), "lf": Vector3(0.12, -0.98, 0.14),
					"ru": Vector3(-0.34, -0.92, 0.20), "rf": Vector3(-0.14, -0.98, 0.16),
					"lt": Vector3(0.14, -0.82, 0.56), "ls": Vector3(0.06, -0.98, 0.10),
					"rt": Vector3(-0.20, -0.70, -0.68), "rs": Vector3(-0.12, -0.90, -0.42),
				}},
				{"t": 0.33, "pose": {
					"hip_drop": 0.42, "hip_shift": Vector3(-0.06, 0.0, 0.30),
					"pelvis_yaw": 74.0, "torso_pitch": 58.0, "torso_yaw": 34.0, "head_yaw": -74.0,
					"lu": Vector3(0.26, -0.95, 0.18), "lf": Vector3(0.14, -0.98, 0.14),
					"ru": Vector3(-0.36, -0.90, 0.24), "rf": Vector3(-0.16, -0.97, 0.18),
					"lt": Vector3(0.08, -0.96, 0.26), "ls": Vector3(0.04, -0.99, 0.04),
					"rt": Vector3(0.36, 0.52, 0.77), "rs": Vector3(0.42, 0.58, 0.70),
				}},
				{"t": 0.52, "pose": {
					"hip_drop": 0.32, "hip_shift": Vector3(0, 0, 0.24),
					"pelvis_yaw": 26.0, "torso_pitch": 24.0, "torso_yaw": 12.0, "head_yaw": -28.0,
					"lu": Vector3(0.30, -0.45, 0.84), "lf": Vector3(-0.10, 0.35, 0.93),
					"ru": Vector3(-0.45, -0.35, -0.82), "rf": Vector3(0.20, 0.45, 0.87),
					"lt": Vector3(0.18, -0.68, 0.71), "ls": Vector3(0.08, -0.96, 0.18),
					"rt": Vector3(-0.22, -0.68, -0.70), "rs": Vector3(-0.12, -0.90, -0.40),
				}},
				{"t": 0.74, "pose": get_idle_pose(Stance.KUNG_FU, 0.0)},
			],
		},
	}

static func lerp_pose(a: Dictionary, b: Dictionary, w: float, ease := true) -> Dictionary:
	var t := clampf(w, 0.0, 1.0)
	# Smooth Hermite ease
	if ease:
		t = t * t * (3.0 - 2.0 * t)
	var out := {}
	for k in a.keys():
		if not b.has(k):
			out[k] = a[k]
			continue
		var va = a[k]
		var vb = b[k]
		if va is float:
			out[k] = lerpf(va, vb, t)
		elif va is Vector3:
			var v: Vector3 = (va as Vector3).lerp(vb as Vector3, t)
			out[k] = v.normalized() if k != "hip_shift" and v.length_squared() > 1e-6 else v
		else:
			out[k] = vb
	return out

static func sample_move_pose(move_def: Dictionary, t: float) -> Dictionary:
	var keys: Array = move_def["keys"]
	if t <= keys[0]["t"]:
		return keys[0]["pose"]
	for i in range(keys.size() - 1):
		var k0: Dictionary = keys[i]
		var k1: Dictionary = keys[i + 1]
		if t <= k1["t"]:
			var span: float = max(k1["t"] - k0["t"], 1e-4)
			return lerp_pose(k0["pose"], k1["pose"], (t - k0["t"]) / span)
	return keys[-1]["pose"]
