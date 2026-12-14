extends Node
## Pose system and move data (autoload "PL"). Port of the web game's POSE SYSTEM.
## Data comes from data/fightme_data.json, written by godot_tools/export_data.mjs from index.html.
## A pose is a Dictionary: joint name -> Vector3 (Euler degrees), scalar name -> float.

const D := PI / 180.0
const JN := ["hip", "sp", "ch", "hd", "ls", "le", "rs", "re", "lh", "lk", "rh", "rk", "lf", "rf"]
const SCAL := ["y", "f", "s", "ry", "vx", "vy", "vz", "vyaw"]
const SDEF := {"y": 0.0, "f": 0.0, "s": 0.0, "ry": 0.0, "vx": 0.0, "vy": 0.0, "vz": 0.75, "vyaw": 180.0}
const YXZ := {"hip": true, "sp": true, "ch": true, "hd": true}   # Euler order of the torso groups

var BASE := {}
var HURT := {}
var LY := {}
var BLOCK := {}
var STYLES := {}
var SKEYS: Array = []
var M := {}
var THROWS := {}
var WIN := {}
var GETUP := {}

func _init() -> void:
	var f := FileAccess.open("res://data/fightme_data.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	BASE = conv_pose(d.BASE)
	HURT = conv_pose(d.HURT)
	LY = conv_pose(d.LY)
	BLOCK = conv_pose(d.BLOCK)
	SKEYS = d.SKEYS
	for k in d.STYLES:
		var s: Dictionary = d.STYLES[k]
		s["stance"] = conv_pose(s["stance"])
		s["key"] = k
		STYLES[k] = s
	for k in d.M:
		M[k] = conv_clip(d.M[k])
		M[k]["name"] = k
	for k in d.THROWS:
		var t: Dictionary = d.THROWS[k]
		THROWS[k] = {"a": conv_clip(t.a), "v": conv_clip(t.v), "ev": t.ev, "end": t.end}
		THROWS[k].a["name"] = "throw." + k + ".a"
		THROWS[k].v["name"] = "throw." + k + ".v"
	for k in d.WIN:
		WIN[k] = conv_clip(d.WIN[k])
		WIN[k]["name"] = "win." + k
	GETUP = conv_clip(d.GETUP)
	GETUP["name"] = "getup"
	# motion-captured moves (mocap/build_moves.py) and which style slots use them
	if FileAccess.file_exists("res://data/mocap_moves.json"):
		var mc: Dictionary = JSON.parse_string(FileAccess.open("res://data/mocap_moves.json", FileAccess.READ).get_as_text())
		for k in mc.moves:
			M[k] = conv_clip(mc.moves[k])
			M[k]["name"] = k
		for st in mc.get("assign", {}):
			for slot in mc.assign[st]:
				STYLES[st].moves[slot] = mc.assign[st][slot]
		# captured guard: the style idles with this loop, and its average pose is the base stance
		for st in mc.get("stances", {}):
			STYLES[st]["stance"] = conv_pose(mc.stances[st])
		for st in mc.get("idles", {}):
			STYLES[st]["idle_clip"] = mc.idles[st]
		# style stat overrides that go with the captured motion (e.g. walking speed)
		for st in mc.get("styles", {}):
			for key in mc.styles[st]:
				STYLES[st][key] = mc.styles[st][key]
		# captured step cycles (fwd/back/left/right) used while moving
		for st in mc.get("steps", {}):
			if mc.steps[st].size() == 4:
				STYLES[st]["step_clips"] = mc.steps[st]

	_tune_moves()

# ---------------------------------------------------------------- conversion
func nv(v):
	if v == null:
		return null
	if v is Array:
		return Vector3(v[0], v[1], v[2])
	return Vector3(float(v), 0, 0)

func conv_pose(src: Dictionary) -> Dictionary:
	var p := {}
	for k in src:
		if k in JN:
			if src[k] != null:
				p[k] = nv(src[k])
		elif src[k] != null and (src[k] is float or src[k] is int):
			p[k] = float(src[k])
	return p

func conv_clip(c: Dictionary) -> Dictionary:
	var keys := []
	for k in c.keys:
		keys.append({"t": float(k.t), "p": conv_pose(k.p), "e": k.e})
	return {"dur": float(c.dur), "keys": keys, "hits": c.get("hits", []), "cancel": float(c.get("cancel", c.dur)), "base": c.get("base", ""), "loop": c.get("loop", false), "stride": c.get("stride", [0, 0])}

## Port of C(dur, keys, o): keys are [t, rawPose, ease?] with JS-style raw values.
func make_clip(dur: float, raw_keys: Array, o := {}) -> Dictionary:
	var ks := []
	for k in raw_keys:
		ks.append({"t": float(k[0]), "p": k[1].duplicate() if k[1] is Dictionary else {}, "e": k[2] if k.size() > 2 else "io"})
	if ks.is_empty() or ks[0].t > 0:
		ks.push_front({"t": 0.0, "p": {}, "e": "io"})
	if ks[ks.size() - 1].t < dur:
		ks.append({"t": dur, "p": {}, "e": "io"})
	var f := 0.0
	for k in ks:
		if not k.p.has("f"):
			k.p["f"] = f
		else:
			f = k.p.f
	var c := {"dur": dur, "keys": ks, "hits": [], "cancel": dur * .62, "base": ""}
	for key in o:
		c[key] = o[key]
	var hits := []
	for h in c.hits:
		var hh := {"d": .1, "dmg": 0.0, "kb": 1.5, "stun": .3, "r": .36}
		hh.merge(h, true)
		hits.append(hh)
	c.hits = hits
	return c

## raw JS-style pose -> converted pose (joint arrays/numbers -> Vector3)
func P(raw: Dictionary) -> Dictionary:
	var p := {}
	for k in raw:
		if k in JN:
			p[k] = nv(raw[k])
		else:
			p[k] = float(raw[k])
	return p

func ly(raw := {}) -> Dictionary:
	var p := LY.duplicate()
	p.merge(P(raw), true)
	return p

# ---------------------------------------------------------------- pose maths
func mk(base: Dictionary, ov) -> Dictionary:
	var p := {}
	for n in JN:
		if ov != null and ov.get(n) != null:
			p[n] = ov[n]
		else:
			p[n] = base.get(n)
	for s in SCAL:
		if ov != null and ov.get(s) != null:
			p[s] = ov[s]
		elif base.get(s) != null:
			p[s] = base[s]
		else:
			p[s] = SDEF[s]
	return p

func auto_foot(p: Dictionary, s: String) -> Vector3:
	var h = p.get(s + "h")
	var k = p.get(s + "k")
	var hp = p.get("hip")
	if h == null: h = Vector3.ZERO
	if k == null: k = Vector3.ZERO
	if hp == null: hp = Vector3.ZERO
	return Vector3(clampf(-(hp.x + h.x + k.x), -75, 75), 0, 0)

func jv(p: Dictionary, n: String) -> Vector3:
	var v = p.get(n)
	if v != null:
		return v
	if n == "lf" or n == "rf":
		return auto_foot(p, n.substr(0, 1))
	return Vector3.ZERO

func lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var o := {}
	for n in JN:
		o[n] = jv(a, n).lerp(jv(b, n), t)
	for s in SCAL:
		var x: float = a.get(s, SDEF[s])
		o[s] = x + (float(b.get(s, SDEF[s])) - x) * t
	return o

static func wrap_deg(a: float) -> float:
	return fposmod(a + 180.0, 360.0) - 180.0

func norm_pose(p: Dictionary) -> Dictionary:
	var o := {}
	for n in JN:
		var v := jv(p, n)
		o[n] = Vector3(wrap_deg(v.x), wrap_deg(v.y), wrap_deg(v.z))
	for s in SCAL:
		o[s] = p.get(s, SDEF[s])
	o["ry"] = wrap_deg(o.ry)
	return o

## Segment eases. The web game's "out" (1-(1-t)^3) and "in" (t^3) jump from rest to full speed (or
## from full speed to rest) in one frame, which reads as a pop at every strike. These keep the same
## character with zero speed at both ends:
##   out  = 1-(1-t)^4 (1+4t): speed 20t(1-t)^3, peaks a quarter of the way in (snappy strike)
##   in   = mirror of out: speed peaks three quarters of the way in (drop / landing)
##   back = the web's overshoot curve, entered from rest
static func ease_fn(kind: String, t: float) -> float:
	match kind:
		"out": return 1.0 - pow(1.0 - t, 4) * (1.0 + 4.0 * t)
		"in": return pow(t, 4) * (5.0 - 4.0 * t)
		"lin": return t
		"back":
			var s := t * t * (2.0 - t)
			var c1 := 1.9
			var c3 := c1 + 1.0
			return 1.0 + c3 * pow(s - 1.0, 3) + c1 * pow(s - 1.0, 2)
		_:
			return 2 * t * t if t < .5 else 1.0 - pow(-2 * t + 2, 2) / 2.0

## Pose <-> flat channel array: 14 joints x 3 Euler angles (0..41), then SCAL (42..49: y f s ry vx vy vz vyaw)
const NCH := 50
const CH_Y := 42
const CH_RY := 45

func pose_to_arr(p: Dictionary) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(NCH)
	for i in 14:
		var v := jv(p, JN[i])
		a[i * 3] = v.x
		a[i * 3 + 1] = v.y
		a[i * 3 + 2] = v.z
	for s in 8:
		a[42 + s] = float(p.get(SCAL[s], SDEF[SCAL[s]]))
	return a

func arr_to_pose(a: PackedFloat32Array) -> Dictionary:
	var o := {}
	for i in 14:
		o[JN[i]] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	for s in 8:
		o[SCAL[s]] = a[42 + s]
	return o

## Full key poses for one base pose, plus tangents for smooth (Hermite) interpolation, cached per clip.
## A key in the middle of a flowing motion (an "io" segment on both sides) gets a monotone tangent
## (harmonic mean of the neighbouring slopes, 0 at turning points), so the limb passes through it
## instead of stopping. Keys next to an authored snap ("out", "in", "back", "lin") keep velocity 0
## there, which keeps strike extensions, impacts and landings crisp.
func _clip_curve(c: Dictionary, base: Dictionary) -> Dictionary:
	var bh := base.hash()
	if not c.has("_curves"):
		c["_curves"] = {}
	var cache: Dictionary = c["_curves"]
	if cache.has(bh):
		return cache[bh]
	var ks: Array = c.keys
	var n := ks.size()
	var ts := PackedFloat32Array()
	var vs := []
	for k in ks:
		ts.append(k.t)
		vs.append(pose_to_arr(mk(base, k.p)))
	# A joint that jumps by ~a full turn between keys (e.g. capoeira's special: a cartwheel ending at hip
	# -360 joined to a kick starting at 0) means the same angle; take the short way instead of spinning
	# the body a full turn. Authored multi-turn spins move < 300 degrees per key, so they are unchanged.
	for i in range(1, n):
		var cur: PackedFloat32Array = vs[i]
		for ch in 42:
			var d: float = cur[ch] - vs[i - 1][ch]
			if absf(d) > 300.0:
				cur[ch] -= 360.0 * roundf(d / 360.0)
		vs[i] = cur
	var ms := []
	var looping: bool = c.get("loop", false) and n > 2
	for i in n:
		var m := PackedFloat32Array()
		m.resize(NCH)
		if looping and (i == 0 or i == n - 1):
			# a loop's last key equals its first: take the speed across the wrap, so it never pauses there
			var hp := maxf(1e-4, ts[n - 1] - ts[n - 2])
			var hn := maxf(1e-4, ts[1] - ts[0])
			for ch in NCH:
				var dp: float = (vs[n - 1][ch] - vs[n - 2][ch]) / hp
				var dn: float = (vs[1][ch] - vs[0][ch]) / hn
				m[ch] = 0.0 if dp * dn <= 0 else 2.0 * dp * dn / (dp + dn)
		elif i > 0 and i < n - 1 and ks[i].e in ["io", "lin"] and ks[i + 1].e in ["io", "lin"]:
			var hp := maxf(1e-4, ts[i] - ts[i - 1])
			var hn := maxf(1e-4, ts[i + 1] - ts[i])
			for ch in NCH:
				var dp: float = (vs[i][ch] - vs[i - 1][ch]) / hp
				var dn: float = (vs[i + 1][ch] - vs[i][ch]) / hn
				m[ch] = 0.0 if dp * dn <= 0 else 2.0 * dp * dn / (dp + dn)
		ms.append(m)
	var cv := {"t": ts, "v": vs, "m": ms}
	cache[bh] = cv
	return cv

func sample_arr(c: Dictionary, t: float, base: Dictionary) -> PackedFloat32Array:
	var cv := _clip_curve(c, base)
	var ts: PackedFloat32Array = cv.t
	var vs: Array = cv.v
	var n := ts.size()
	if t <= ts[0]:
		return (vs[0] as PackedFloat32Array).duplicate()
	if t >= ts[n - 1]:
		return (vs[n - 1] as PackedFloat32Array).duplicate()
	var i := 0
	while i < n - 2 and t >= ts[i + 1]:
		i += 1
	var h := maxf(1e-4, ts[i + 1] - ts[i])
	var u := clampf((t - ts[i]) / h, 0, 1)
	var a: PackedFloat32Array = vs[i]
	var b: PackedFloat32Array = vs[i + 1]
	var out := PackedFloat32Array()
	out.resize(NCH)
	var e: String = c.keys[i + 1].e
	if e == "io" or e == "lin":    # spins: Hermite too, so they flow into the keys around them
		var ma: PackedFloat32Array = cv.m[i]
		var mb: PackedFloat32Array = cv.m[i + 1]
		var u2 := u * u
		var u3 := u2 * u
		var h00 := 2 * u3 - 3 * u2 + 1
		var h10 := (u3 - 2 * u2 + u) * h
		var h01 := -2 * u3 + 3 * u2
		var h11 := (u3 - u2) * h
		for ch in NCH:
			out[ch] = h00 * a[ch] + h10 * ma[ch] + h01 * b[ch] + h11 * mb[ch]
	else:
		var w := ease_fn(e, u)
		for ch in NCH:
			out[ch] = a[ch] + (b[ch] - a[ch]) * w
	return out

func sample(c: Dictionary, t: float, base: Dictionary) -> Dictionary:
	return arr_to_pose(sample_arr(c, t, base))

## joint Euler (degrees) -> quaternion, matching three.js orders XYZ / YXZ
static func euler_q(v: Vector3, yxz: bool) -> Quaternion:
	var qx := Quaternion(Vector3.RIGHT, v.x * D)
	var qy := Quaternion(Vector3.UP, v.y * D)
	var qz := Quaternion(Vector3(0, 0, 1), v.z * D)
	return qy * qx * qz if yxz else qx * qy * qz

# ---------------------------------------------------------------- parametric clips (ported by hand)
func FALL(l: float) -> Dictionary:
	return make_clip(.78, [
		[.12, P({"hip": [-28, 0, 0], "sp": [-24, 0, 0], "hd": [-36, 0, 0], "ls": [-150, 0, 50], "le": -40, "rs": [-150, 0, -50], "re": -40, "lk": 22, "rk": 42, "rh": [-30, 0, 0], "y": .25 + l * .7}), "out"],
		[.38, P({"hip": [-72, 0, 0], "sp": [-10, 0, 0], "hd": [-20, 0, 0], "ls": [-120, 0, 70], "rs": [-120, 0, -70], "lh": [-42, 0, 10], "lk": 30, "rh": [-52, 0, -10], "rk": 40, "y": l * .55 + .1})],
		[.52, ly({"y": 0}), "in"],
		[.6, ly({"y": .09, "hd": [-28, 0, 0], "ls": [-60, 0, 80], "rs": [-60, 0, -80]}), "out"],
		[.68, ly({"y": 0}), "in"],
		[.78, ly({})]], {"name": "fall"})

func REACT(kind: String, stun: float, s: float) -> Dictionary:
	var k: Dictionary
	if kind == "head":
		k = P({"hd": [-38, 26 * s, 0], "ch": [-14, 16 * s, 0], "sp": [-12, 0, 0], "ls": [-60, -20, 42], "le": -60, "rs": [-50, 20, -42], "re": -70})
	elif kind == "leg":
		k = P({"lk": 66, "lh": [-36, 0, 8], "sp": [12, 0, 12 * s], "hd": [10, 0, 0]})
	else:
		k = P({"sp": [36, 0, 0], "ch": [16, 0, 0], "hd": [22, 0, 0], "ls": [-30, -40, 0], "le": -112, "rs": [-30, 40, 0], "re": -112, "lk": 44, "rk": 44})
	return make_clip(stun, [[.05, k, "out"], [maxf(.1, stun * .55), k], [stun, {}]], {"name": "react." + kind})

func BLOCKSTUN(d: float) -> Dictionary:
	var k := BLOCK.duplicate()
	k.merge(P({"sp": [4, 0, 0], "hd": [8, 0, 0]}), true)
	return make_clip(d, [[.04, k, "out"], [d, BLOCK.duplicate()]], {"name": "blockstun"})

# Adjust the Godot clips after the data import so asset sync preserves the edits.
func _tune_moves() -> void:
	# Neutralize stance yaw during straight strikes. Otherwise a bladed guard
	# sends the foot or hand past the opponent even at full extension.
	for id in ["axe","kaalettu","knee","jab","grab","upper","cross","gyaku","kpalm","chain3"]:
		var keys: Array = M[id].keys
		for i in range(1,keys.size()-1):
			var p: Dictionary = keys[i].p
			if p.size() <= 1: continue
			p.hip = Vector3(0, 8 if id in ["axe","kaalettu","knee","grab"] else 0, 0)
			if id in ["jab","grab","cross","gyaku","kpalm","chain3"]:
				if not p.has("sp"): p.sp = Vector3(6,0,0)
				if id == "grab": p.ch = Vector3.ZERO
				if id in ["cross","gyaku"] and p.has("rs") and p.rs.x < -70:
					p.ch = Vector3(6,17,0)
					p.rs = Vector3(-90,2,0)
			if id == "upper" and i >= 2:
				p.rs = Vector3(-84,9,-4)
				p.re = Vector3(-65,0,0)
				p.ch = Vector3(2,16,0)
				p.sp = Vector3(3,0,0)
	# Turn the hip through the arc and fold the knee before stepping down.
	for id in ["round","headkick","lowkick","side","front","teep","boot"]:
		var c: Dictionary = M[id]
		var keys: Array = c.keys
		var lead: bool = id == "teep"
		for i in [2,3]:
			var p: Dictionary = keys[i].p
			if id in ["round","headkick","lowkick"]:
				p.hip.y = 87 if id == "lowkick" else 94
				p.rh.y = 4
				p.rf = Vector3(45,0,0)
				p.hd = Vector3(6,-62,14)
				p.ch = Vector3(5,-22,0)
			if id == "side":
				p.rs = Vector3(30,0,-20)
				p.re = Vector3(-60,0,0)
			if lead:
				p.rh = Vector3(-6,0,-6)
			else:
				p.lh = Vector3(-8,0,7)
		var fold: Dictionary = keys[1].p.duplicate()
		fold.f = keys[3].p.f
		fold["lk" if lead else "rk"] = Vector3(78,0,0)
		keys.insert(4,{"t":lerpf(keys[3].t,c.dur,.46),"p":fold,"e":"io"})
	# Axe kick rises in a bent chamber before the heel descends.
	M.axe.keys.insert(1,{"t":.12,"p":P({"hip":[0,8,0],"rh":[-105,0,-8],"rk":74,"sp":-10,"lk":18}),"e":"io"})
	M.axe.keys[2].e = "io"
	M.axe.keys[3].e = "io"
	M.axe.hits[0].t = .255
	M.kaalettu.keys[2].e = "io"
	M.kaalettu.keys[2].p.rh.x = -145
	M.kaalettu.hits[0].t = .199
	for k in M.mayil.keys:
		if k.p.has("y"): k.p.y *= .64
	for k in M.lariat.keys:
		k.p.f *= .75
	for k in M.sp_kf.keys:
		if k.t > 0 and k.t <= .7:
			k.p.hip = Vector3.ZERO
			k.p.sp = Vector3(9,0,0)
	for k in M.sp_mma.keys:
		if k.t > 0 and k.t < M.sp_mma.dur:
			k.p.hip = Vector3(0,-3 if k.t < .8 else 12,0)
	# Let the jump turn continuously rather than whipping through 180 degrees
	# at takeoff and again just before landing.
	for i in [2,3]:
		M.sp_kalari.keys[i].e = "io"
		M.sp_kalari.keys[i].p.hip = Vector3.ZERO
	M.sp_kalari.hits[0].t = .60
	M.sp_kalari.hits[1].t = .65

	# Limit the forward leap so there is a usable mid-range contact window.
	for k in M.flyside.keys:
		k.p.f *= .50
	M.flyside.keys[2].e = "io"
	# Spread the karate dash over the last part of the windup. The old
	# easing advanced 1.3 metres in .12 s, peaking above 22 m/s.
	M.sp_karate.keys[2].t = .46
	M.sp_karate.keys[3].e = "io"
	M.sp_bjj.keys[2].e = "io"
	_add_techniques()

func _tech(id: String, duration: float, frames: Array, hits: Array) -> void:
	for frame in frames:
		frame[1] = P(frame[1])
	M[id] = make_clip(duration, frames, {"name":id,"hits":hits,"cancel":duration*.78})

func _add_techniques() -> void:
	_tech("double_jab", .57, [
		[.1,{"hip":0,"ch":[6,-10,0],"ls":[-88,-9,0],"le":-8,"f":.1}],
		[.2,{"hip":0,"ch":5,"ls":[-52,-6,8],"le":-98,"f":.12}],
		[.32,{"hip":0,"ch":[8,-12,0],"ls":[-90,-8,0],"le":-5,"f":.24}],
		[.42,{"hip":0,"ls":[-60,-8,8],"le":-82,"f":.24}]],
		[{"t":.075,"d":.07,"limb":"lh","dmg":4,"kb":.45,"stun":.23},{"t":.29,"d":.08,"limb":"lh","dmg":6,"kb":1.5}])
	_tech("switch_knee", .64, [
		[.12,{"hip":[0,14,0],"lh":-14,"lk":30,"rh":-22,"rk":46,"sp":12}],
		[.27,{"hip":[0,-10,0],"lh":[-116,0,6],"lk":136,"rh":-6,"rk":12,"sp":-10,"rs":[-80,10,-8],"re":-58,"f":.35,"y":.08}],
		[.35,{"hip":[0,-12,0],"lh":-108,"lk":132,"rh":-6,"rk":10,"sp":-6,"f":.4,"y":.04}],
		[.48,{"hip":0,"lh":-54,"lk":88,"rk":25,"f":.4}]],
		[{"t":.232,"d":.13,"limb":"lk","r":.4,"dmg":11,"kb":2.2,"stun":.42}])
	_tech("double_snap", .92, [
		[.14,{"hip":[0,8,0],"rh":-86,"rk":108,"lh":-10,"lk":20}],
		[.25,{"hip":[0,8,0],"rh":-78,"rk":8,"rf":10,"lh":-6,"lk":14,"sp":-8,"f":.08}],
		[.39,{"hip":[0,9,0],"rh":-108,"rk":105,"lh":-6,"lk":14,"sp":-12,"f":.1}],
		[.53,{"hip":[0,8,0],"rh":-125,"rk":6,"rf":22,"lh":-4,"lk":12,"sp":-22,"hd":16,"f":.19}],
		[.68,{"hip":[0,8,0],"rh":-85,"rk":90,"lh":-10,"lk":20,"sp":-6,"f":.19}]],
		[{"t":.216,"d":.08,"limb":"rf","dmg":5,"kb":.4,"stun":.3},{"t":.494,"d":.09,"limb":"rf","dmg":9,"kb":2.4,"react":"head"}])
	_tech("lead_sweep", .72, [
		[.15,{"hip":[0,24,0],"lh":[-54,0,41],"lk":64,"rh":-36,"rk":64,"sp":18}],
		[.32,{"hip":[0,-72,8],"lh":[-14,4,52],"lk":10,"lf":38,"rh":-25,"rk":52,"sp":[4,0,18],"ch":[0,20,0],"hd":[0,40,0],"f":.15}],
		[.43,{"hip":[0,-116,8],"lh":[-12,4,48],"lk":14,"lf":38,"rh":-25,"rk":50,"sp":[4,0,18],"ch":[0,32,0],"hd":[0,58,0],"f":.18}],
		[.56,{"hip":[0,-54,0],"lh":-38,"lk":60,"rh":-18,"rk":38,"f":.18}]],
		[{"t":.275,"d":.15,"limb":"lf","r":.41,"dmg":9,"kb":1.8,"react":"leg","stun":.48}])
	for st in SKEYS:
		var id := "switch_knee"
		if st == "boxing": id = "double_jab"
		elif st in ["karate","tkd","kungfu","kalari"]: id = "double_snap"
		elif st in ["bjj","capoeira"]: id = "lead_sweep"
		STYLES[st].moves.tech = id

