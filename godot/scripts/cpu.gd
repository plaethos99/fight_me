class_name FightCPU
extends RefCounted
## CPU opponent. Port of class CPU from the web game.

const LEVELS := [
	{"react": .5, "agg": .75, "block": .18, "dodge": .08, "combo": .25},
	{"react": .3, "agg": 1.3, "block": .45, "dodge": .14, "combo": .5},
	{"react": .16, "agg": 2.0, "block": .68, "dodge": .18, "combo": .8},
]

var f: Fighter
var lvl: int
var t := randf_range(.3, .8)
var block_t := 0.0
var strafe := 0.0
var strafe_t := 0.0
var reacted := false
var react_t := 0.0
var drift := randf_range(-.3, .3)

func _init(fighter: Fighter, level: int) -> void:
	f = fighter
	lvl = level

func think(dt: float, now: float) -> void:
	var o := f.opp
	var inp := f.input
	var P: Dictionary = LEVELS[lvl]
	var dist := f.dist_to(o)
	var dx := (o.pos.x - f.pos.x) / (dist if dist > 0 else 1.0)
	var dz := (o.pos.z - f.pos.z) / (dist if dist > 0 else 1.0)
	if block_t > 0:
		block_t -= dt
		inp.block = true
	else:
		inp.block = false
	if o.state == "attack" and o.ct < .2 and dist < 2.4:
		if not reacted:
			reacted = true
			react_t = P.react * randf_range(.6, 1.3)
	else:
		reacted = false
	if reacted and react_t > 0:
		react_t -= dt
		if react_t <= 0:
			var r := randf()
			if r < P.block:
				block_t = randf_range(.3, .6)
			elif r < P.block + P.dodge:
				strafe = -1.0 if randf() < .5 else 1.0
				strafe_t = .4
	strafe_t -= dt
	if strafe_t <= 0:
		strafe = ((-1.0 if randf() < .5 else 1.0) if randf() < .25 * dt * 60 * .05 else 0.0)
		if strafe != 0:
			strafe_t = randf_range(.3, .8)
	var want: float = f.S.range
	var m := 0.0
	if dist > want + .25:
		m = 1.0
	elif dist < want - .45:
		m = -.7
	else:
		m = drift * .4
	if randf() < dt * .6:
		drift = randf_range(-.6, .6)
	var stf := strafe * .9
	inp.mx = dx * m + (-dz) * stf
	inp.mz = dz * m + dx * stf
	inp.fwd = m > 0
	if f.state == "attack" and f.hit_landed and inp.buf == null and randf() < P.combo * dt * 8:
		inp.buf = {"type": ["light", "heavy", "kick"].pick_random(), "t": now, "fwd": randf() < .4}
	t -= dt
	if t <= 0 and (f.state == "idle" or f.state == "block"):
		t = randf_range(.25, .9) / P.agg
		if f.meter >= 100 and dist < 2.1 and randf() < .45:
			inp.buf = {"type": "special", "t": now, "fwd": false}
			block_t = 0
			return
		if o.state == "block" and dist < 1.3 and randf() < .55:
			inp.buf = {"type": "grab", "t": now, "fwd": false}
			block_t = 0
			return
		if o.state in ["down", "getup", "ko"]:
			return
		if dist < want + .35:
			var r := randf()
			var type: String
			if dist < 1.05:
				type = "light" if r < .35 else ("heavy" if r < .6 else ("grab" if r < .8 else "kick"))
			else:
				type = "light" if r < .3 else ("heavy" if r < .55 else "kick")
			if dist < 1.32 and randf() < .18:
				type = "tech"
			inp.buf = {"type": type, "t": now, "fwd": randf() < .35}
			block_t = 0
