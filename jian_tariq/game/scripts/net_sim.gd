class_name NetSim
extends RefCounted
# Online 1v1 over UDP with rollback. UDP may lose, repeat, delay or reorder packets, so nothing is sent as a one-off:
# every packet carries the sender's whole situation, plus every input the other side has not confirmed yet.
# The host owns the round number and the matchup. The joiner asks for changes and follows the host.

const FIXED_DT := 1.0 / 60.0
const MAX_ROLLBACK := 16      # wait for the other player rather than guess further ahead than this
const MAX_INPUTS := 64        # most inputs accepted from one packet
const PROTOCOL := 2
const LOST_AFTER_MS := 3000

static func make_input(
	mv := Vector2.ZERO,
	blk := false,
	stance_req := -1,
	light := false,
	heavy := false,
	kick := false,
	cross := false,
	unlocked := false,
	evade_req := false,
	signature := false
) -> Dictionary:
	return {
		"mx": roundi(clampf(mv.x, -1.0, 1.0) * 100.0) / 100.0,
		"my": roundi(clampf(mv.y, -1.0, 1.0) * 100.0) / 100.0,
		"blk": blk,
		"st": stance_req,
		"l": light,
		"h": heavy,
		"k": kick,
		"c": cross,
		"u": unlocked,
		"e": evade_req,
		"s": signature,
	}

static func inputs_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return (
		absf(float(a.get("mx", 0.0)) - float(b.get("mx", 0.0))) < 0.005
		and absf(float(a.get("my", 0.0)) - float(b.get("my", 0.0))) < 0.005
		and bool(a.get("blk", false)) == bool(b.get("blk", false))
		and int(a.get("st", -1)) == int(b.get("st", -1))
		and bool(a.get("l", false)) == bool(b.get("l", false))
		and bool(a.get("h", false)) == bool(b.get("h", false))
		and bool(a.get("k", false)) == bool(b.get("k", false))
		and bool(a.get("c", false)) == bool(b.get("c", false))
		and bool(a.get("u", false)) == bool(b.get("u", false))
		and bool(a.get("e", false)) == bool(b.get("e", false))
		and bool(a.get("s", false)) == bool(b.get("s", false))
	)

const BUTTONS := ["blk", "l", "h", "k", "c", "u", "e", "s"]

# Whole numbers only, so both machines rebuild exactly the same input.
static func pack_input(i: Dictionary) -> Array:
	var bits := 0
	for b in BUTTONS.size():
		if bool(i.get(BUTTONS[b], false)):
			bits |= 1 << b
	return [roundi(float(i.get("mx", 0.0)) * 100.0), roundi(float(i.get("my", 0.0)) * 100.0), int(i.get("st", -1)), bits]

# Returns {} for anything malformed: this data comes from the network.
static func unpack_input(a: Variant) -> Dictionary:
	if not (a is Array) or a.size() != 4:
		return {}
	for n in a:
		if not (n is float or n is int):
			return {}
	var r := {"mx": clampi(int(a[0]), -100, 100) / 100.0, "my": clampi(int(a[1]), -100, 100) / 100.0, "st": clampi(int(a[2]), -1, 2)}
	for b in BUTTONS.size():
		r[BUTTONS[b]] = (int(a[3]) >> b) & 1 == 1
	return r

static func _int(d: Dictionary, key: String, fallback := 0) -> int:
	var v = d.get(key, fallback)
	return int(v) if v is float or v is int else fallback

static func _text(d: Dictionary, key: String) -> String:
	var v = d.get(key, "")
	return v if v is String else ""

# Two copies with different moves or motion would drift apart, so they refuse to play each other.
static var _build := ""
static func build_id() -> String:
	if _build == "":
		var all := ""
		for f in ["res://scripts/fighter.gd", "res://scripts/stance_data.gd", "res://scripts/net_sim.gd", "res://data/motion.json"]:
			all += FileAccess.get_md5(f)
		_build = all.md5_text().left(12)
	return _build

var arena
var local_slot := 0            # 0 = P1 (host), 1 = P2 (joiner)
var tick := 0
var local_inputs: Dictionary = {}       # tick -> input dict, kept until the other side confirms it
var remote_confirmed: Dictionary = {}   # tick -> input dict
var remote_predicted: Dictionary = {}   # tick -> input dict
var snapshots: Dictionary = {}          # tick (pre-step) -> arena state dict
var remote_next := 0           # every remote input before this tick has arrived
var peer_has := 0              # every local input before this tick has arrived there
var rollback_count := 0
var udp: PacketPeerUDP = null
var peer_connected := false
var problem := ""              # why the match cannot run, for the screen

# --- agreed match, decided by the host ---
var session := 0               # tells one run of the host from another
var epoch := 0                 # round number: inputs from any other round are ignored
var picks: Array = ["", ""]    # [host's fighter, joiner's fighter]
var my_pick := ""
var my_requests := 0           # joiner: goes up by one for each rematch or fighter change asked for
var match_changed := false     # Fighter choice or round changed: the arena must reset

var _peer_requests := -1
var _peer_ready := false       # the other side has shown it is in this same round
var _peer_tick := 0
var _peer_lead := 0
var _wait := 0
var _last_heard := 0

func _init(arena_ref, slot := 0, pick := "") -> void:
	arena = arena_ref
	local_slot = slot
	my_pick = pick
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if slot == 0:
		session = rng.randi_range(1, 1 << 30)
		epoch = 1
		picks = [pick, ""]
	else:
		my_requests = rng.randi_range(1, 1 << 30)

func reset_session() -> void:
	tick = 0
	local_inputs.clear()
	remote_confirmed.clear()
	remote_predicted.clear()
	snapshots.clear()
	rollback_count = 0
	remote_next = 0
	peer_has = 0
	_peer_ready = false
	_peer_tick = 0
	_peer_lead = 0
	_wait = 0

func bind_udp(listen_port: int, peer_host: String, peer_port: int) -> Error:
	udp = PacketPeerUDP.new()
	var err := udp.bind(listen_port)
	if err == OK:
		err = udp.set_dest_address(peer_host, peer_port)
	return err

func close_udp() -> void:
	if udp != null:
		udp.close()
		udp = null
	peer_connected = false

# --------------------------------------------------------------------------- rounds and fighters
func _new_round() -> void:
	epoch += 1
	reset_session()
	match_changed = true

func request_rematch() -> void:
	if local_slot == 0:
		_new_round()
	else:
		my_requests += 1

func choose_fighter(id: String) -> void:
	if id == my_pick:
		return
	my_pick = id
	if local_slot == 0:
		picks[0] = id
		_new_round()
	else:
		my_requests += 1

# --------------------------------------------------------------------------- packets
func make_packet() -> PackedByteArray:
	var list := []
	var first := peer_has
	while local_inputs.has(first + list.size()) and list.size() < MAX_INPUTS:
		list.append(pack_input(local_inputs[first + list.size()]))
	return JSON.stringify({"v": PROTOCOL, "b": build_id(), "from": local_slot, "s": session, "e": epoch, "p": picks, "w": my_pick, "q": my_requests,
		"n": tick, "f": first, "i": list, "a": remote_next, "d": tick - _peer_tick}).to_utf8_buffer()

func send() -> void:
	if udp != null:
		udp.put_packet(make_packet())

func poll_udp() -> void:
	if udp == null:
		return
	var dirty := -1
	while udp.get_available_packet_count() > 0:
		dirty = _earliest(dirty, _read_packet(udp.get_packet()))
	_roll_back(dirty)
	if peer_connected and Time.get_ticks_msec() - _last_heard > LOST_AFTER_MS:
		peer_connected = false
		problem = "CONNECTION LOST, WAITING..."

func accept_packet(buf: PackedByteArray) -> void:
	_roll_back(_read_packet(buf))

static func _earliest(a: int, b: int) -> int:
	return b if a < 0 else (a if b < 0 else mini(a, b))

# Takes in one packet. Returns the earliest tick that was guessed wrongly, or -1.
func _read_packet(buf: PackedByteArray) -> int:
	if buf.size() > 8192:
		return -1
	var json := JSON.new()
	if json.parse(buf.get_string_from_utf8()) != OK or not (json.data is Dictionary):
		return -1
	var d: Dictionary = json.data
	if not d.has("v"):
		return -1
	if _int(d, "v") != PROTOCOL or _text(d, "b") != build_id():
		problem = "DIFFERENT GAME VERSIONS: COPY THE SAME GAME TO BOTH PCS"
		return -1
	if _int(d, "from", -1) != 1 - local_slot:
		problem = "ONE PLAYER MUST HOST AND THE OTHER JOIN"
		return -1
	peer_connected = true
	problem = ""
	_last_heard = Time.get_ticks_msec()
	if local_slot == 0:
		var wanted := _text(d, "w")
		var asked := _int(d, "q")
		# a delayed older packet must not undo a newer request; a big jump back means the joiner restarted
		if StanceData.ROSTER.has(wanted) and (asked > _peer_requests or asked < _peer_requests - 1000):
			picks[1] = wanted
			_peer_requests = asked
			_new_round()
	else:
		var p = d.get("p")
		var theirs := _int(d, "s")
		if p is Array and p.size() == 2 and p[0] is String and p[1] is String and StanceData.ROSTER.has(p[0]) and StanceData.ROSTER.has(p[1]):
			if theirs != session or _int(d, "e") > epoch:
				session = theirs
				epoch = _int(d, "e")
				picks = [p[0], p[1]]
				reset_session()
				match_changed = true
	if _int(d, "s") != session or _int(d, "e") != epoch:
		return -1
	_peer_ready = true
	peer_has = clampi(_int(d, "a"), peer_has, tick)
	if _int(d, "n") >= _peer_tick:
		_peer_tick = _int(d, "n")
		_peer_lead = _int(d, "d")
	for t in local_inputs.keys():
		if t < peer_has and t < tick - MAX_ROLLBACK - 2:
			local_inputs.erase(t)
	var dirty := -1
	var list = d.get("i")
	var first := _int(d, "f")
	if list is Array and first >= 0:
		for j in mini(list.size(), MAX_INPUTS):
			var inp := unpack_input(list[j])
			if inp.is_empty() or first + j > tick + 2 * MAX_ROLLBACK:
				break
			dirty = _earliest(dirty, _store_remote(first + j, inp))
	return dirty

# --------------------------------------------------------------------------- simulation
# False while the other player's inputs are too far behind, or while they need a moment to catch up.
func can_step() -> bool:
	if not _peer_ready or picks[0] == "" or picks[1] == "":
		return false
	if tick - remote_next >= MAX_ROLLBACK:
		return false
	_wait = maxi(0, _wait - 1)
	if _wait == 0 and (tick - _peer_tick) - _peer_lead >= 4:
		_wait = 10          # running ahead of the other machine: skip one tick in ten until level
		return false
	return true

func _predict_remote(for_tick: int) -> Dictionary:
	# Repeat most recent confirmed movement/guard (never repeat one-shot attack triggers!)
	for prev in range(for_tick - 1, maxi(-1, for_tick - MAX_ROLLBACK - 2), -1):
		if remote_confirmed.has(prev):
			var c: Dictionary = remote_confirmed[prev]
			return make_input(Vector2(float(c["mx"]), float(c["my"])), bool(c["blk"]))
	return make_input()

func _remote_for_tick(for_tick: int) -> Dictionary:
	if remote_confirmed.has(for_tick):
		return remote_confirmed[for_tick]
	var pred := _predict_remote(for_tick)
	remote_predicted[for_tick] = pred
	return pred

func _step(local_inp: Dictionary) -> void:
	snapshots[tick] = arena.save_match_state()
	var rem_inp := _remote_for_tick(tick)
	arena.step_net_tick(FIXED_DT, local_inp if local_slot == 0 else rem_inp, rem_inp if local_slot == 0 else local_inp)
	tick += 1

func step_local(local_inp: Dictionary) -> void:
	local_inputs[tick] = local_inp.duplicate()
	_step(local_inp)
	var oldest := tick - MAX_ROLLBACK - 2
	snapshots.erase(oldest)
	remote_confirmed.erase(oldest)
	remote_predicted.erase(oldest)

# Returns the tick if it had been guessed differently, else -1.
func _store_remote(remote_tick: int, inp: Dictionary) -> int:
	if remote_tick < remote_next or remote_confirmed.has(remote_tick):
		return -1
	remote_confirmed[remote_tick] = inp
	while remote_confirmed.has(remote_next):
		remote_next += 1
	if remote_tick >= tick or inputs_equal(remote_predicted.get(remote_tick, {}), inp):
		return -1
	return remote_tick

func _roll_back(from: int) -> void:
	if from < 0 or from >= tick or not snapshots.has(from):
		return
	rollback_count += 1
	arena.load_match_state(snapshots[from])
	var target := tick
	tick = from
	while tick < target:
		_step(local_inputs.get(tick, make_input()))
