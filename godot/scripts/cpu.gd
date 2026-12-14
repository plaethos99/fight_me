class_name FightCPU
extends RefCounted
## CPU opponent.
## Difficulty tiers:
##   0 (EASY)   = solid baseline opponent
##   1 (NORMAL) = tough, aggressive, blocks strings, counters & juggles
##   2 (HARD)   = brutal master AI (frame-tight defense, instant punish, relentless cancel combos & juggles)

const LEVELS := [
	{"react": .30, "agg": 1.3, "block": .45, "dodge": .14, "combo": .50, "counter": .00, "special_p": .45, "grab_p": .55, "tech_p": .18, "juggle": .00, "whiff": .00},
	{"react": .09, "agg": 3.0, "block": .78, "dodge": .14, "combo": .92, "counter": .62, "special_p": .80, "grab_p": .80, "tech_p": .28, "juggle": .65, "whiff": .45},
	{"react": .015, "agg": 5.5, "block": .93, "dodge": .06, "combo": 1.0, "counter": .98, "special_p": .98, "grab_p": .96, "tech_p": .38, "juggle": 1.0, "whiff": .95},
]

var f: Fighter
var lvl: int
var t := randf_range(.18, .45)
var block_t := 0.0
var strafe := 0.0
var strafe_t := 0.0
var reacted := false
var react_t := 0.0
var drift := randf_range(-.3, .3)
var was_blockstun := false
var last_opp_clip = null

func _init(fighter: Fighter, level: int) -> void:
	f = fighter
	lvl = clampi(level, 0, LEVELS.size() - 1)
	if lvl == 1:
		t = randf_range(.08, .22)
	elif lvl == 2:
		t = randf_range(.02, .08)

func think(dt: float, now: float) -> void:
	var o: Fighter = f.opp
	var inp: Dictionary = f.input
	var P: Dictionary = LEVELS[lvl]
	var dist: float = f.dist_to(o)
	var dx: float = (o.pos.x - f.pos.x) / (dist if dist > 0.0 else 1.0)
	var dz: float = (o.pos.z - f.pos.z) / (dist if dist > 0.0 else 1.0)
	var is_norm: bool = lvl >= 1
	var is_hard: bool = lvl >= 2

	var p_react: float = float(P.react)
	var p_agg: float = float(P.agg)
	var p_block: float = float(P.block)
	var p_dodge: float = float(P.dodge)
	var p_combo: float = float(P.combo)
	var p_counter: float = float(P.counter)
	var p_special: float = float(P.special_p)
	var p_grab: float = float(P.grab_p)
	var p_tech: float = float(P.tech_p)
	var p_juggle: float = float(P.juggle)
	var p_whiff: float = float(P.whiff)

	if block_t > 0.0:
		block_t -= dt
		inp.block = true
	else:
		inp.block = false

	# Reset reaction whenever opponent starts a new attack or cancels into a combo follow-up
	if o.state == "attack":
		if not is_same(o.clip, last_opp_clip):
			last_opp_clip = o.clip
			reacted = false
		var atk_window: float = .42 if is_hard else (.32 if is_norm else .20)
		var atk_range: float = 3.0 if is_hard else (2.7 if is_norm else 2.4)
		if o.ct < atk_window and dist < atk_range:
			if not reacted:
				reacted = true
				react_t = p_react * (randf_range(.4, .9) if is_hard else (randf_range(.5, 1.0) if is_norm else randf_range(.6, 1.3)))
	else:
		reacted = false
		last_opp_clip = null

	if reacted and react_t > 0.0:
		react_t -= dt
		if react_t <= 0.0:
			var r: float = randf()
			if r < p_block:
				block_t = randf_range(.20, .38) if is_hard else (randf_range(.25, .48) if is_norm else randf_range(.3, .6))
				inp.block = true
			elif r < p_block + p_dodge:
				strafe = -1.0 if randf() < .5 else 1.0
				strafe_t = .32 if is_hard else .38

	# Instant counter-punish right after blocking an opponent's strike
	if f.state == "blockstun":
		was_blockstun = true
	elif was_blockstun and (f.state == "idle" or f.state == "block"):
		was_blockstun = false
		if dist < 2.25 and randf() < p_counter:
			block_t = 0.0
			inp.block = false
			if f.meter >= 100.0 and randf() < p_special:
				inp.buf = {"type": "special", "t": now, "fwd": false}
			elif dist < 1.3 and randf() < .42:
				inp.buf = {"type": "grab", "t": now, "fwd": false}
			else:
				inp.buf = {"type": ["light", "kick", "heavy", "tech"].pick_random(), "t": now, "fwd": randf() < .55}
			t = randf_range(.06, .18) / p_agg
			return

	# Immediate anti-block grab punish on Normal/Hard when player turtles up close
	if is_norm and (f.state == "idle" or f.state == "block") and o.state == "block" and dist < 1.35 and inp.buf == null:
		if randf() < p_grab * dt * (14.0 if is_hard else 6.0):
			block_t = 0.0
			inp.block = false
			inp.buf = {"type": "grab", "t": now, "fwd": false}
			t = randf_range(.08, .22) / p_agg
			return

	# Strafe / spacing movement
	strafe_t -= dt
	if strafe_t <= 0.0:
		strafe = ((-1.0 if randf() < .5 else 1.0) if randf() < .25 * dt * 60.0 * .05 else 0.0)
		if strafe != 0.0:
			strafe_t = randf_range(.20, .55) if is_hard else randf_range(.3, .75)

	var want: float = float(f.S.range)
	var m: float = 0.0
	if o.state in ["down", "getup"] and is_norm:
		if dist > want + .15:
			m = 1.0
		elif dist < want - .25:
			m = -.4
	elif dist > want + (.08 if is_hard else (.16 if is_norm else .25)):
		m = 1.0
	elif dist < want - (.62 if is_hard else (.52 if is_norm else .45)):
		m = -.45 if is_hard else (-.6 if is_norm else -.7)
	else:
		m = .48 if is_hard else (.25 if is_norm else drift * .4)
	if randf() < dt * .6:
		drift = randf_range(-.6, .6)
	var stf: float = strafe * .9
	inp.mx = dx * m + (-dz) * stf
	inp.mz = dz * m + dx * stf
	inp.fwd = m > 0.0

	# Cancel-combo follow-ups on hit (instant queue on Hard, very high on Normal)
	if f.state == "attack" and f.hit_landed and inp.buf == null:
		var trigger: bool = is_hard or (randf() < p_combo * dt * (20.0 if is_norm else 8.0))
		if trigger:
			if is_norm and f.meter >= 100.0 and dist < 2.3 and randf() < (.85 if is_hard else .55):
				inp.buf = {"type": "special", "t": now, "fwd": false}
			else:
				var pool: Array = ["light", "heavy", "kick", "tech"] if is_norm else ["light", "heavy", "kick"]
				inp.buf = {"type": pool.pick_random(), "t": now, "fwd": randf() < (.6 if is_hard else .45)}

	# Air juggle follow-ups when opponent is launched
	if p_juggle > 0.0 and (f.state == "idle" or f.state == "block") and o.state == "fall" and o.ct < .30 and o.juggle < 3 and dist < want + .5 and inp.buf == null:
		if randf() < p_juggle:
			block_t = 0.0
			inp.block = false
			if f.meter >= 100.0 and randf() < p_special:
				inp.buf = {"type": "special", "t": now, "fwd": false}
			else:
				inp.buf = {"type": ["kick", "heavy", "light"].pick_random(), "t": now, "fwd": randf() < .5}
			t = randf_range(.05, .15) / p_agg
			return

	# Punish hitstun or whiffed attacks in recovery
	if is_norm and (f.state == "idle" or f.state == "block") and inp.buf == null and dist < want + .45:
		var opp_whiff: bool = (o.state == "attack" and o.clip != null and not o.hit_landed and o.ct > float(o.clip.dur) * .52)
		if (o.state == "hit" and (is_hard or randf() < .65)) or (opp_whiff and randf() < p_whiff):
			block_t = 0.0
			inp.block = false
			if f.meter >= 100.0 and randf() < p_special:
				inp.buf = {"type": "special", "t": now, "fwd": false}
			else:
				inp.buf = {"type": ["heavy", "kick", "tech", "light"].pick_random(), "t": now, "fwd": randf() < .55}
			t = randf_range(.06, .18) / p_agg
			return

	t -= dt
	if t <= 0.0 and (f.state == "idle" or f.state == "block"):
		if f.meter >= 100.0 and dist < 2.3 and randf() < p_special:
			inp.buf = {"type": "special", "t": now, "fwd": false}
			block_t = 0.0
			t = randf_range(.10, .25) / p_agg
			return
		if o.state == "block" and dist < 1.35 and randf() < p_grab:
			inp.buf = {"type": "grab", "t": now, "fwd": false}
			block_t = 0.0
			t = randf_range(.10, .25) / p_agg
			return
		if o.state in ["down", "getup", "ko"]:
			t = .06
			return
		if dist < want + (.55 if is_hard else (.45 if is_norm else .35)):
			t = (randf_range(.06, .24) if is_hard else (randf_range(.14, .48) if is_norm else randf_range(.25, .9))) / p_agg
			var r: float = randf()
			var type: String
			if dist < 1.15:
				type = "light" if r < .28 else ("heavy" if r < .52 else ("grab" if r < .76 else "kick"))
			else:
				type = "light" if r < .22 else ("heavy" if r < .54 else "kick")
			if dist < 1.45 and randf() < p_tech:
				type = "tech"
			inp.buf = {"type": type, "t": now, "fwd": randf() < (.55 if is_hard else .45)}
			block_t = 0.0
		else:
			# Out of strike range: keep checking frequently so CPU attacks immediately on arrival
			t = .05
