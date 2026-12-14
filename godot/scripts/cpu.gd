class_name FightCPU
extends RefCounted
## CPU opponent. Port of class CPU from the web game.
## Difficulty tiers:
##   0 (EASY)   = former Normal
##   1 (NORMAL) = former Hard
##   2 (HARD)   = very, very hard (instant reactions, punish counters, relentless combos)

const LEVELS := [
	{"react": .30, "agg": 1.3, "block": .45, "dodge": .14, "combo": .50, "counter": .00, "special_p": .45, "grab_p": .55, "tech_p": .18},
	{"react": .16, "agg": 2.0, "block": .68, "dodge": .18, "combo": .80, "counter": .15, "special_p": .55, "grab_p": .65, "tech_p": .22},
	{"react": .045, "agg": 3.8, "block": .84, "dodge": .14, "combo": 1.0, "counter": .92, "special_p": .92, "grab_p": .88, "tech_p": .34},
]

var f: Fighter
var lvl: int
var t := randf_range(.2, .6)
var block_t := 0.0
var strafe := 0.0
var strafe_t := 0.0
var reacted := false
var react_t := 0.0
var drift := randf_range(-.3, .3)
var was_blockstun := false

func _init(fighter: Fighter, level: int) -> void:
	f = fighter
	lvl = clampi(level, 0, LEVELS.size() - 1)
	if lvl == 2:
		t = randf_range(.05, .15)

func think(dt: float, now: float) -> void:
	var o := f.opp
	var inp := f.input
	var P: Dictionary = LEVELS[lvl]
	var dist := f.dist_to(o)
	var dx := (o.pos.x - f.pos.x) / (dist if dist > 0 else 1.0)
	var dz := (o.pos.z - f.pos.z) / (dist if dist > 0 else 1.0)
	var is_hard := lvl >= 2

	if block_t > 0:
		block_t -= dt
		inp.block = true
	else:
		inp.block = false

	# React to incoming attacks (wider detection window on Hard)
	var atk_window := .35 if is_hard else .20
	var atk_range := 2.8 if is_hard else 2.4
	if o.state == "attack" and o.ct < atk_window and dist < atk_range:
		if not reacted:
			reacted = true
			react_t = P.react * (randf_range(.5, 1.0) if is_hard else randf_range(.6, 1.3))
	else:
		reacted = false

	if reacted and react_t > 0:
		react_t -= dt
		if react_t <= 0:
			var r := randf()
			if r < P.block:
				block_t = randf_range(.22, .42) if is_hard else randf_range(.3, .6)
			elif r < P.block + P.dodge:
				strafe = -1.0 if randf() < .5 else 1.0
				strafe_t = .35 if is_hard else .4

	# Instant counter-punish right after blocking an opponent's strike
	if f.state == "blockstun":
		was_blockstun = true
	elif was_blockstun and (f.state == "idle" or f.state == "block"):
		was_blockstun = false
		if dist < 2.1 and randf() < P.counter:
			block_t = 0
			inp.block = false
			if f.meter >= 100 and randf() < P.special_p:
				inp.buf = {"type": "special", "t": now, "fwd": false}
			elif dist < 1.25 and randf() < .45:
				inp.buf = {"type": "grab", "t": now, "fwd": false}
			else:
				inp.buf = {"type": ["light", "kick", "heavy", "tech"].pick_random(), "t": now, "fwd": randf() < .5}
			t = randf_range(.12, .32) / P.agg
			return

	strafe_t -= dt
	if strafe_t <= 0:
		strafe = ((-1.0 if randf() < .5 else 1.0) if randf() < .25 * dt * 60 * .05 else 0.0)
		if strafe != 0:
			strafe_t = randf_range(.25, .65) if is_hard else randf_range(.3, .8)

	var want: float = f.S.range
	var m := 0.0
	if dist > want + (.12 if is_hard else .25):
		m = 1.0
	elif dist < want - (.58 if is_hard else .45):
		m = -.55 if is_hard else -.7
	else:
		m = (0.35 if is_hard else drift * .4)
	if randf() < dt * .6:
		drift = randf_range(-.6, .6)
	var stf := strafe * .9
	inp.mx = dx * m + (-dz) * stf
	inp.mz = dz * m + dx * stf
	inp.fwd = m > 0

	# Combo follow-ups on hit
	var combo_rate := 24.0 if is_hard else 8.0
	if f.state == "attack" and f.hit_landed and inp.buf == null and randf() < P.combo * dt * combo_rate:
		if is_hard and f.meter >= 100 and dist < 2.2 and randf() < .65:
			inp.buf = {"type": "special", "t": now, "fwd": false}
		else:
			var pool := ["light", "heavy", "kick", "tech"] if is_hard else ["light", "heavy", "kick"]
			inp.buf = {"type": pool.pick_random(), "t": now, "fwd": randf() < (.55 if is_hard else .4)}

	# Hard AI also punishes opponent recovery/whiff immediately
	if is_hard and (f.state == "idle" or f.state == "block") and o.state == "hit" and dist < want + .45 and inp.buf == null:
		block_t = 0
		inp.block = false
		inp.buf = {"type": ["heavy", "kick", "tech"].pick_random(), "t": now, "fwd": randf() < .5}
		t = randf_range(.1, .25) / P.agg
		return

	t -= dt
	if t <= 0 and (f.state == "idle" or f.state == "block"):
		t = (randf_range(.12, .45) if is_hard else randf_range(.25, .9)) / P.agg
		if f.meter >= 100 and dist < 2.25 and randf() < P.special_p:
			inp.buf = {"type": "special", "t": now, "fwd": false}
			block_t = 0
			return
		if o.state == "block" and dist < 1.35 and randf() < P.grab_p:
			inp.buf = {"type": "grab", "t": now, "fwd": false}
			block_t = 0
			return
		if o.state in ["down", "getup", "ko"]:
			return
		if dist < want + (.45 if is_hard else .35):
			var r := randf()
			var type: String
			if dist < 1.1:
				type = "light" if r < .3 else ("heavy" if r < .55 else ("grab" if r < .78 else "kick"))
			else:
				type = "light" if r < .25 else ("heavy" if r < .55 else "kick")
			if dist < 1.4 and randf() < P.tech_p:
				type = "tech"
			inp.buf = {"type": type, "t": now, "fwd": randf() < (.5 if is_hard else .35)}
			block_t = 0
