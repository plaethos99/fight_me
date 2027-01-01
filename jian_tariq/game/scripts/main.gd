extends Node3D

var p1: Fighter
var p2: Fighter
var cam: Camera3D
var hud: CombatHUD
var _hitstop := 0.0
var _sparks: Array = []
var _cam_shake := 0.0
var ko_impact: KOImpact         # the thump, and the wave of a knockout
var hit_impact: HitImpact       # the swoosh, burst and smack of a strike, and the combo count

# Level progression & persistent unlocks (Milestone 3)
var prog: ProgressionManager
var active_level := 0          # 0 = Free Fight / 2P Versus, 1..3 = Campaign Levels
var level_progress := 0.0
var level_cleared := false
var zone_mesh: MeshInstance3D
var zone_mat: StandardMaterial3D
var zone_pos := Vector3.ZERO
var zone_radius := 1.05
var zone_shift_timer := 0.0
var zone_slot := 0
const ZONE_SLOTS := [Vector3(-1.8, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(1.8, 0.0, 0.0)]

# Roster matchup (Milestone 5)
var p1_roster_id := "jian"
var p2_roster_id := "tariq"

# Online 1v1 UDP session (NetSim)
var net_sim: NetSim = null
var net_active := false
var net_role := ""
var _net_accum := 0.0
var _net_edge := {}
var _net_rules := ProgressionManager.new()     # online both players always have every combo, whatever each has unlocked

# Story mode (Chapter 1, F3). The dojo is hidden while a chapter's own arena is loaded.
var story: StoryChapter = null
var _dojo: Array[Node3D] = []
var _world_env: WorldEnvironment
var _dojo_env: Environment

func _ready() -> void:
	prog = ProgressionManager.new()
	prog.load_progress()
	_build_arena()
	_spawn_fighters()

	ko_impact = KOImpact.new()
	add_child(ko_impact)
	hit_impact = HitImpact.new()
	add_child(hit_impact)

	hud = CombatHUD.new()
	add_child(hud)

	# Check for automated Stage 3 CLI verification mode: --stage3-shots <dir>
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--stage3-shots")
	if idx != -1 and idx + 1 < args.size():
		call_deferred("_run_stage3_verification", args[idx + 1])
	elif args.has("--chapter1"):
		start_story()
	elif args.size() >= 4 and args[0] in ["--host", "--join"]:
		# --host|--join <own port> <other PC's address> <other PC's port>
		if args[0] == "--host":
			start_online_host(int(args[1]), args[2], int(args[3]))
		else:
			start_online_join(int(args[1]), args[2], int(args[3]))

func start_story() -> void:
	stop_online()
	stop_story()
	start_level(0)
	set_matchup("jian", "tariq")
	p2.is_player = false
	for n in _dojo:
		n.visible = false
	var yard := Dockyard.new()
	add_child(yard)
	_world_env.environment = yard.env
	story = StoryChapter.new(self, yard)
	add_child(story)

func stop_story() -> void:
	if story == null:
		return
	story.yard.queue_free()
	story.queue_free()
	story = null
	_world_env.environment = _dojo_env
	for n in _dojo:
		n.visible = true
	cam.fov = 38.0
	cam.position = Vector3(0.0, 1.42, 4.3)
	hud.visible = true
	p1.max_health = float(StanceData.ROSTER[p1_roster_id]["max_hp"])
	p2.max_health = float(StanceData.ROSTER[p2_roster_id]["max_hp"])
	_clear_effects()
	_reset_round()

func _clear_effects() -> void:
	for sp in _sparks:
		sp["node"].queue_free()
	_sparks.clear()
	_cam_shake = 0.0
	ko_impact.clear()
	hit_impact.clear()

func _build_arena() -> void:
	# Environment
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.068, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.35, 0.42)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_world_env = we
	_dojo_env = env

	# Warm overhead arena key light + cool rim light (highlights skin, hair, cotton contrast)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.93, 0.84)
	key.light_energy = 1.15
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-52, 28, 0)
	add_child(key)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.66, 0.80, 1.0)
	rim.light_energy = 0.72
	rim.rotation_degrees = Vector3(-26, -148, 0)
	add_child(rim)

	# Subtle warm floor bounce fill so skin/cloth shadows keep organic depth without crushing black
	var bounce := DirectionalLight3D.new()
	bounce.light_color = Color(0.92, 0.78, 0.64)
	bounce.light_energy = 0.24
	bounce.rotation_degrees = Vector3(32, -30, 0)
	add_child(bounce)

	# Dojo arena floor mat
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 10.0)
	floor_mi.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.165, 0.18)
	fmat.roughness = 0.78
	floor_mi.material_override = fmat
	add_child(floor_mi)

	# Subtle arena fighting ring line
	var ring_mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 4.35
	torus.outer_radius = 4.42
	ring_mi.mesh = torus
	ring_mi.position.y = 0.004
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.82, 0.62, 0.25)
	rmat.roughness = 0.65
	ring_mi.material_override = rmat
	add_child(ring_mi)
	_dojo = [key, rim, bounce, floor_mi, ring_mi]

	# Glowing objective zone disc for Level 2 (shifting zone) and Level 3 (rival pressure zone)
	zone_mesh = MeshInstance3D.new()
	var zdisc := CylinderMesh.new()
	zdisc.top_radius = zone_radius
	zdisc.bottom_radius = zone_radius
	zdisc.height = 0.014
	zone_mesh.mesh = zdisc
	zone_mat = StandardMaterial3D.new()
	zone_mat.albedo_color = Color(0.25, 0.82, 1.0, 0.36)
	zone_mat.emission_enabled = true
	zone_mat.emission = Color(0.25, 0.82, 1.0)
	zone_mat.emission_energy_multiplier = 1.4
	zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zone_mesh.material_override = zone_mat
	zone_mesh.position = Vector3(0.0, 0.008, 0.0)
	zone_mesh.visible = false
	add_child(zone_mesh)

	# Dynamic fighting camera
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.position = Vector3(0.0, 1.42, 4.3)
	add_child(cam)
	cam.make_current()

func _spawn_fighters() -> void:
	p1 = Fighter.new()
	p1.fighter_name = "Jian"
	p1.is_player = true
	p1.mirror_tint = false
	p1.specialty = StanceData.Stance.KUNG_FU
	add_child(p1)

	p2 = Fighter.new()
	p2.fighter_name = "Tariq"
	p2.is_player = false
	p2.ai_mode = 2
	p2.mirror_tint = false
	p2.specialty = StanceData.Stance.MMA
	p2.model_path = "res://models/tariq.glb"
	add_child(p2)

	p1.opponent = p2
	p2.opponent = p1
	p1.move_event.connect(_on_move_event)
	p1.hit_landed.connect(_on_hit_landed)
	p2.move_event.connect(_on_move_event)
	p2.hit_landed.connect(_on_hit_landed)

	_reset_round()

func _reset_round() -> void:
	_hitstop = 0.0
	var s1: int = int(StanceData.ROSTER.get(p1_roster_id, StanceData.ROSTER["jian"])["start_stance"])
	var s2: int = int(StanceData.ROSTER.get(p2_roster_id, StanceData.ROSTER["tariq"])["start_stance"])
	p1.reset_fighter(Vector3(-0.95, 0.0, 0.0), 1.0, s1)
	p2.reset_fighter(Vector3(0.95, 0.0, 0.0), -1.0, s2)
	if active_level > 0:
		start_level(active_level)

func cycle_fighter(slot: int) -> void:
	var order: Array = StanceData.ROSTER_ORDER
	if slot == 0:
		var idx := (order.find(p1_roster_id) + 1) % order.size()
		set_matchup(order[idx], p2_roster_id)
	else:
		var idx := (order.find(p2_roster_id) + 1) % order.size()
		set_matchup(p1_roster_id, order[idx])

func set_matchup(id1: String, id2: String) -> void:
	if not StanceData.ROSTER.has(id1) or not StanceData.ROSTER.has(id2):
		return
	p1_roster_id = id1
	p2_roster_id = id2
	var is_mirror := id1 == id2
	p1.configure_profile(StanceData.ROSTER[id1], false)
	p2.configure_profile(StanceData.ROSTER[id2], is_mirror)
	_reset_round()
	if hud:
		var tag := " (MIRROR)" if is_mirror else ""
		hud.show_callout("%s vs %s%s" % [p1.fighter_name.to_upper(), p2.fighter_name.to_upper(), tag], Color(1.0, 0.85, 0.35))

func start_level(level_id: int) -> void:
	var lv := ProgressionManager.get_level(level_id)
	if lv.is_empty():
		if level_cleared:                    # practice against a still opponent ends with the level
			p2.ai_mode = 2
		active_level = 0
		level_progress = 0.0
		level_cleared = false
		if zone_mesh:
			zone_mesh.visible = false
		return
	active_level = level_id
	level_progress = 0.0
	level_cleared = false
	_hitstop = 0.0
	p2.is_player = false
	p2.ai_mode = int(lv["p2_ai"])
	p1.reset_fighter(Vector3(-0.95, 0.0, 0.0), 1.0, StanceData.Stance.KUNG_FU)
	p2.reset_fighter(Vector3(0.95, 0.0, 0.0), -1.0, StanceData.Stance.MMA)
	p2.health = float(lv["p2_hp"])
	zone_slot = 1
	zone_shift_timer = 3.5
	if lv["type"] == "zone":
		zone_pos = ZONE_SLOTS[zone_slot]
		zone_radius = 1.05
		if zone_mesh:
			zone_mesh.position = Vector3(zone_pos.x, 0.008, zone_pos.z)
			zone_mesh.visible = true
	elif lv["type"] == "position":
		zone_pos = Vector3(2.1, 0.0, 0.0)
		zone_radius = 1.25
		if zone_mesh:
			zone_mesh.position = Vector3(zone_pos.x, 0.008, zone_pos.z)
			zone_mesh.visible = true
	else:
		if zone_mesh:
			zone_mesh.visible = false
	if hud:
		hud.show_callout("%s — %s" % [lv["title"], lv["objective_text"]], Color(1.0, 0.85, 0.35))

func _complete_active_level() -> void:
	if level_cleared or active_level <= 0:
		return
	level_cleared = true
	var res := prog.grant_level_reward(active_level)
	# Immediate practice: put Tariq passive with full HP and switch P1 to the reward stance
	p2.ai_mode = 0
	p2.health = p2.max_health
	p2.down_time = 0.0
	p2.hitstun_time = 0.0
	p1.stance = int(res["stance"])
	if hud:
		var tag := "NEW UNLOCK" if res["newly_unlocked"] else "ALREADY UNLOCKED (REPLAY)"
		hud.show_callout("LEVEL %d CLEARED! %s: %s — Press [O] to practice!" % [active_level, tag, res["combo_label"]], Color(0.45, 1.0, 0.55))

func _update_level_objective(dt: float) -> void:
	if active_level <= 0 or level_cleared:
		return
	var lv := ProgressionManager.get_level(active_level)
	if lv.is_empty():
		return
	match lv["type"]:
		"duel":
			if p2.health <= 0.0:
				level_progress = 1.0
				_complete_active_level()
		"zone":
			zone_shift_timer -= dt
			if zone_shift_timer <= 0.0:
				zone_shift_timer = 3.5
				zone_slot = (zone_slot + 1) % ZONE_SLOTS.size()
				zone_pos = ZONE_SLOTS[zone_slot]
				if zone_mesh:
					zone_mesh.position = Vector3(zone_pos.x, 0.008, zone_pos.z)
			var in_zone := Vector2(p1.global_position.x - zone_pos.x, p1.global_position.z - zone_pos.z).length() <= zone_radius
			if in_zone and p1.hitstun_time <= 0.0 and p1.down_time <= 0.0 and p1.health > 0.0:
				level_progress = minf(float(lv["target"]), level_progress + dt)
				if zone_mat:
					zone_mat.albedo_color = Color(1.0, 0.85, 0.25, 0.48)
					zone_mat.emission = Color(1.0, 0.85, 0.25)
			else:
				if zone_mat:
					zone_mat.albedo_color = Color(0.25, 0.82, 1.0, 0.34)
					zone_mat.emission = Color(0.25, 0.82, 1.0)
			if level_progress >= float(lv["target"]):
				_complete_active_level()
		"position":
			var p2_in := Vector2(p2.global_position.x - zone_pos.x, p2.global_position.z - zone_pos.z).length() <= zone_radius
			if zone_mat:
				zone_mat.albedo_color = Color(1.0, 0.45, 0.25, 0.46) if p2_in else Color(0.95, 0.35, 0.35, 0.28)
				zone_mat.emission = Color(1.0, 0.45, 0.25) if p2_in else Color(0.85, 0.28, 0.28)
			if level_progress >= float(lv["target"]) or (p2.health <= 0.0 and p2_in):
				level_progress = float(lv["target"])
				_complete_active_level()

func _on_move_event(_who: String, text: String, col: Color) -> void:
	if hud:
		hud.show_callout(text, col)

func _on_hit_landed(_att: Fighter, _def: Fighter, dmg: float, blocked: bool, pos: Vector3, label: String) -> void:
	if story != null:
		story.on_hit(_att, blocked)
	var is_sig: bool = _att._sig_moves.has(_att.active_move_id)
	_hitstop = 0.045 if blocked else (0.115 if is_sig else (0.065 if dmg < 15.0 else 0.095))
	_cam_shake = 0.03 if blocked else (0.16 if is_sig else (0.06 if dmg < 15.0 else 0.11))
	var style_col: Color = Color(0.45, 0.78, 1.0) if blocked else (Color(1.0, 0.88, 0.22) if is_sig else StanceData.STANCE_COLORS[_att.stance])
	if hit_impact.land(_att, _def, dmg, blocked, pos, style_col, is_sig) and story != null:
		story.stir(_def, dmg, blocked, is_sig, hit_impact.combo[0 if _att == p1 else 1])
	if hud:
		hud.show_callout(label, Color(0.55, 0.85, 1.0) if blocked else style_col)
	if active_level == 3 and not level_cleared and _att == p1 and not blocked:
		var p2_in := Vector2(p2.global_position.x - zone_pos.x, p2.global_position.z - zone_pos.z).length() <= zone_radius
		if p2_in:
			level_progress += 1.0
			var lv := ProgressionManager.get_level(3)
			if level_progress >= float(lv["target"]):
				_complete_active_level()

func _spawn_ring(pos: Vector3, col: Color, life := 0.18) -> void:
	var mi := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.06
	tor.outer_radius = 0.095
	mi.mesh = tor
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	add_child(mi)
	mi.global_position = pos
	mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_sparks.append({"node": mi, "t": life, "max_t": life, "grow": 16.0, "mat": mat})

func set_p2_human(enabled: bool) -> void:
	p2.is_player = enabled
	if not enabled:
		p2.ai_mode = 2
	if hud:
		hud.show_callout("2P LOCAL VERSUS" if enabled else "VS AI MODE", Color(0.55, 0.85, 1.0))

func start_online_host(listen_port: int, peer_ip: String, peer_port: int) -> Error:
	return _start_online_session("host", 0, listen_port, peer_ip, peer_port)

func start_online_join(listen_port: int, peer_ip: String, peer_port: int) -> Error:
	return _start_online_session("join", 1, listen_port, peer_ip, peer_port)

func _start_online_session(role: String, slot: int, listen_port: int, peer_ip: String, peer_port: int) -> Error:
	stop_online()
	stop_story()
	active_level = 0
	if zone_mesh:
		zone_mesh.visible = false
	p2.is_player = true
	_hud_panels_closed()
	_reset_round()
	net_sim = NetSim.new(self, slot, p1_roster_id if slot == 0 else p2_roster_id)
	var err := net_sim.bind_udp(listen_port, peer_ip, peer_port)
	if err != OK:
		net_sim.close_udp()
		net_sim = null
		if hud:
			hud.show_callout("COULD NOT OPEN PORT %d OR FIND THAT ADDRESS" % listen_port, Color(1.0, 0.35, 0.35))
		return err
	net_active = true
	net_role = role
	_net_accum = 0.0
	_net_edge.clear()
	net_sim.send()
	if hud:
		hud.show_callout("ONLINE %s (PORT %d -> %s:%d)" % [role.to_upper(), listen_port, peer_ip, peer_port], Color(0.45, 0.9, 1.0))
	return OK

func _hud_panels_closed() -> void:
	if hud:
		hud.close_panels()

# Online, each player picks only their own fighter. The host then restarts the round on both machines.
func choose_online_fighter(id: String) -> void:
	if net_sim == null or not StanceData.ROSTER.has(id):
		return
	net_sim.choose_fighter(id)
	if hud:
		hud.show_callout("YOUR FIGHTER: %s" % String(StanceData.ROSTER[id]["name"]).to_upper(), Color(1.0, 0.85, 0.35))

func _advance_online(dt: float, held: Dictionary) -> void:
	net_sim.poll_udp()
	if net_sim.match_changed:
		net_sim.match_changed = false
		_net_edge.clear()
		_clear_effects()
		if net_sim.picks[0] != "" and net_sim.picks[1] != "":
			set_matchup(net_sim.picks[0], net_sim.picks[1])
	_net_accum = minf(_net_accum + dt, NetSim.FIXED_DT * 4.0)
	while _net_accum >= NetSim.FIXED_DT:
		_net_accum -= NetSim.FIXED_DT
		if not net_sim.peer_connected or not net_sim.can_step():
			continue           # presses stay in _net_edge until the match moves again
		net_sim.step_local(NetSim.make_input(held["mv"], bool(held["blk"]), int(_net_edge.get("st", -1)),
			_net_edge.has("l"), _net_edge.has("h"), _net_edge.has("k"), _net_edge.has("c"), _net_edge.has("u"), _net_edge.has("e"), _net_edge.has("s")))
		_net_edge.clear()
	net_sim.send()

func stop_online() -> void:
	if net_active and p2 != null:            # the other player has gone: the computer takes over
		p2.is_player = false
		p2.ai_mode = 2
	if net_sim != null:
		net_sim.close_udp()
		net_sim = null
	net_active = false
	net_role = ""
	_net_accum = 0.0
	_net_edge.clear()

func _exit_tree() -> void:
	stop_online()

func cycle_p2_mode() -> void:
	if p2.is_player:
		p2.is_player = false
		p2.ai_mode = 0
	elif p2.ai_mode < 2:
		p2.ai_mode += 1
	else:
		p2.is_player = true
	if hud:
		var now: String = "SECOND PLAYER" if p2.is_player else ["STANDS STILL", "ONLY GUARDS", "COMPUTER FIGHTS"][p2.ai_mode]
		hud.show_callout("OPPONENT: %s   |   T TO CHANGE" % now, Color(0.55, 0.85, 1.0))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F3 and not net_active and not hud.is_lobby_open() and not hud.is_roster_open():
			start_story()
			return
		if story != null:
			if event.keycode == KEY_F8:
				stop_story()
				return
			if story.is_scene():
				story.handle_scene_input(event)
				return
			if event.keycode == KEY_R:
				story.start_fight()
				return
			# These would swap fighters, levels or modes in the middle of the chapter
			if event.keycode in [KEY_Q, KEY_C, KEY_T, KEY_F2, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F9, KEY_F10]:
				return
	elif story != null and story.is_scene():
		story.handle_scene_input(event)
		return
	elif story != null and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		story.start_fight()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F9 and hud != null:
			hud.toggle_lobby(self)
			return
		if event.keycode == KEY_F10 and hud != null:
			hud.toggle_roster(self)
			return
		if hud != null and (hud.is_lobby_open() or hud.is_roster_open()):
			return
		if net_active and net_sim != null:
			match event.keycode:
				KEY_1: _net_edge["st"] = StanceData.Stance.KUNG_FU
				KEY_2: _net_edge["st"] = StanceData.Stance.KARATE
				KEY_3: _net_edge["st"] = StanceData.Stance.MMA
				KEY_J: _net_edge["l"] = true
				KEY_K: _net_edge["h"] = true
				KEY_U: _net_edge["k"] = true
				KEY_L: _net_edge["c"] = true
				KEY_O: _net_edge["u"] = true
				KEY_I: _net_edge["s"] = true
				KEY_E: _net_edge["e"] = true
				KEY_H: hud.visible = not hud.visible
				KEY_R: net_sim.request_rematch()
				KEY_Q, KEY_C:
					var order: Array = StanceData.ROSTER_ORDER
					choose_online_fighter(order[(order.find(net_sim.my_pick) + 1) % order.size()])
			return
		match event.keycode:
			# P1 controls
			KEY_E:
				p1.evade()
			KEY_1:
				p1.set_stance(StanceData.Stance.KUNG_FU)
			KEY_2:
				p1.set_stance(StanceData.Stance.KARATE)
			KEY_3:
				p1.set_stance(StanceData.Stance.MMA)
			KEY_J:
				p1.trigger_light()
			KEY_K:
				p1.trigger_heavy()
			KEY_U:
				p1.trigger_kick()
			KEY_L:
				p1.trigger_cross_style_combo()
			KEY_O:
				p1.trigger_unlocked_combo(prog, p2.is_player)
			KEY_I:
				p1.trigger_signature_skill()
			KEY_Q:
				cycle_fighter(0)
			KEY_C:
				cycle_fighter(1)
			# Global controls
			KEY_H:
				hud.visible = not hud.visible
			KEY_T:
				if story == null:            # in the story the opponent is always the computer
					cycle_p2_mode()
			KEY_F2:
				if story == null:
					set_p2_human(not p2.is_player)
			KEY_F4:
				prog.competitive_equal_access = not prog.competitive_equal_access
				prog.save_progress()
				if hud:
					hud.show_callout("2P COMPETITIVE UNLOCKS: " + ("EQUAL ACCESS" if prog.competitive_equal_access else "EARNED ONLY"), Color(0.7, 0.85, 1.0))
			KEY_F5:
				start_level(1)
			KEY_F6:
				start_level(2)
			KEY_F7:
				start_level(3)
			KEY_F8:
				start_level(0)
				_reset_round()
			KEY_R:
				_reset_round()
			_:
				if p2.is_player:
					match event.keycode:
						KEY_8, KEY_KP_7:
							p2.set_stance(StanceData.Stance.KUNG_FU)
						KEY_9, KEY_KP_8:
							p2.set_stance(StanceData.Stance.KARATE)
						KEY_0, KEY_KP_9:
							p2.set_stance(StanceData.Stance.MMA)
						KEY_COMMA, KEY_KP_1:
							p2.trigger_light()
						KEY_PERIOD, KEY_KP_2:
							p2.trigger_heavy()
						KEY_SLASH, KEY_KP_3:
							p2.trigger_kick()
						KEY_SEMICOLON, KEY_KP_4:
							p2.trigger_cross_style_combo()
						KEY_BACKSLASH, KEY_KP_6:
							p2.trigger_unlocked_combo(prog, true)
						KEY_P, KEY_KP_ADD:
							p2.trigger_signature_skill()
						KEY_APOSTROPHE, KEY_KP_5:
							p2.evade()
	elif event is InputEventJoypadButton and event.pressed and net_active and net_sim != null:
		# Every online press goes through the shared input, never straight to a fighter
		match event.button_index:
			JOY_BUTTON_X: _net_edge["l"] = true
			JOY_BUTTON_Y: _net_edge["h"] = true
			JOY_BUTTON_A: _net_edge["k"] = true
			JOY_BUTTON_B: _net_edge["c"] = true
			JOY_BUTTON_LEFT_SHOULDER: _net_edge["e"] = true
			JOY_BUTTON_RIGHT_STICK: _net_edge["s"] = true
			JOY_BUTTON_DPAD_LEFT: _net_edge["st"] = StanceData.Stance.KUNG_FU
			JOY_BUTTON_DPAD_UP: _net_edge["st"] = StanceData.Stance.KARATE
			JOY_BUTTON_DPAD_RIGHT: _net_edge["st"] = StanceData.Stance.MMA
			JOY_BUTTON_START: net_sim.request_rematch()
	elif event is InputEventJoypadButton and event.pressed:
		var target: Fighter = p1 if event.device == 0 else (p2 if p2.is_player and event.device == 1 else null)
		if target == null:
			return
		match event.button_index:
			JOY_BUTTON_X:
				target.trigger_light()
			JOY_BUTTON_Y:
				target.trigger_heavy()
			JOY_BUTTON_A:
				target.trigger_kick()
			JOY_BUTTON_B:
				target.trigger_cross_style_combo()
			JOY_BUTTON_LEFT_SHOULDER:
				target.evade()
			JOY_BUTTON_RIGHT_STICK:
				target.trigger_signature_skill()
			JOY_BUTTON_DPAD_LEFT:
				target.set_stance(StanceData.Stance.KUNG_FU)
			JOY_BUTTON_DPAD_UP:
				target.set_stance(StanceData.Stance.KARATE)
			JOY_BUTTON_DPAD_RIGHT:
				target.set_stance(StanceData.Stance.MMA)
			JOY_BUTTON_START:
				_reset_round()

func _read_player_input(slot: int) -> Dictionary:
	var mv := Vector2.ZERO
	var blk := false
	if slot == 0:
		if Input.is_key_pressed(KEY_A) or (not p2.is_player and Input.is_key_pressed(KEY_LEFT)):
			mv.x -= 1.0
		if Input.is_key_pressed(KEY_D) or (not p2.is_player and Input.is_key_pressed(KEY_RIGHT)):
			mv.x += 1.0
		if Input.is_key_pressed(KEY_W) or (not p2.is_player and Input.is_key_pressed(KEY_UP)):
			mv.y -= 1.0
		if Input.is_key_pressed(KEY_S) or (not p2.is_player and Input.is_key_pressed(KEY_DOWN)):
			mv.y += 1.0
		blk = Input.is_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_SHIFT)
	else:
		if Input.is_key_pressed(KEY_LEFT):
			mv.x -= 1.0
		if Input.is_key_pressed(KEY_RIGHT):
			mv.x += 1.0
		if Input.is_key_pressed(KEY_UP):
			mv.y -= 1.0
		if Input.is_key_pressed(KEY_DOWN):
			mv.y += 1.0
		blk = Input.is_key_pressed(KEY_KP_0) or Input.is_key_pressed(KEY_BRACKETRIGHT)
	if slot < Input.get_connected_joypads().size():
		var ax := Input.get_joy_axis(slot, JOY_AXIS_LEFT_X)
		var ay := Input.get_joy_axis(slot, JOY_AXIS_LEFT_Y)
		if absf(ax) > 0.25:
			mv.x += ax
		if absf(ay) > 0.25:
			mv.y += ay
		if Input.is_joy_button_pressed(slot, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(slot, JOY_AXIS_TRIGGER_LEFT) > 0.5:
			blk = true
	if mv.length() > 1.0:
		mv = mv.normalized()
	return {"mv": mv, "blk": blk}

func save_match_state() -> Dictionary:
	return {
		"hitstop": _hitstop,
		"p1": p1.save_state(),
		"p2": p2.save_state(),
	}

func load_match_state(s: Dictionary) -> void:
	_hitstop = float(s["hitstop"])
	p1.load_state(s["p1"])
	p2.load_state(s["p2"])

func match_state_hash() -> int:
	return hash([roundi(_hitstop * 1000.0), p1.state_hash(), p2.state_hash()])

func step_net_tick(dt: float, p1_frame: Dictionary, p2_frame: Dictionary) -> void:
	# Presses count during the brief freeze of a hit, as they do in local play
	p1.apply_input_frame(p1_frame, _net_rules, true)
	p2.apply_input_frame(p2_frame, _net_rules, true)
	if _hitstop > 0.0:
		_hitstop = maxf(0.0, _hitstop - dt)
		return
	var p1_in := {"mv": Vector2(float(p1_frame.get("mx", 0.0)), float(p1_frame.get("my", 0.0))), "blk": bool(p1_frame.get("blk", false))}
	var p2_in := {"mv": Vector2(float(p2_frame.get("mx", 0.0)), float(p2_frame.get("my", 0.0))), "blk": bool(p2_frame.get("blk", false))}
	_step_match_frame(dt, p1_in, p2_in)

func _step_match_frame(dt: float, p1_in: Dictionary, p2_in: Dictionary = {}) -> void:
	if p1.health > 0.0 and p2.health > 0.0:
		p1.step_simulation(dt, p1_in["mv"], p1_in["blk"], true)
		if p2.is_player:
			p2.step_simulation(dt, p2_in.get("mv", Vector2.ZERO), bool(p2_in.get("blk", false)), true)
		else:
			p2.step_ai(dt, true)
		# Sample both hits before applying either so simultaneous strikes trade fairly.
		var h1 := p1.sample_pending_hit()
		var h2 := p2.sample_pending_hit()
		if not h1.is_empty():
			p1.apply_pending_hit(h1)
		if not h2.is_empty():
			p2.apply_pending_hit(h2)
		p1.resolve_body_overlap()
		_update_level_objective(dt)
	else:
		_update_level_objective(dt)
		for fighter in [p1, p2]:
			if fighter.health <= 0.0:
				fighter.step_defeat(dt)
			else:
				fighter.step_victory(dt)
		if hud and not level_cleared and story == null:
			var win_lbl := "DOUBLE KO   |   R TO REMATCH"
			if p1.health > 0.0:
				win_lbl = "%s WINS!   |   R TO REMATCH" % p1.fighter_name.to_upper()
			elif p2.health > 0.0:
				win_lbl = "%s WINS!   |   R TO REMATCH" % p2.fighter_name.to_upper()
			hud.show_callout(win_lbl, Color.GOLD)
	if story != null:
		story.fight_tick(dt)

func _physics_process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	if story != null and story.is_scene():
		story.step_scene(dt)
		return

	ko_impact.watch()
	hit_impact.watch()

	# Update rings
	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		sp["t"] -= dt
		var n: MeshInstance3D = sp["node"]
		var max_t: float = float(sp.get("max_t", 0.14))
		var elapsed: float = max_t - float(sp["t"])
		n.scale = Vector3.ONE * (0.75 + elapsed * float(sp.get("grow", 8.0)))
		if sp.has("mat"):
			var mat: StandardMaterial3D = sp["mat"]
			mat.albedo_color.a = clampf(float(sp["t"]) / maxf(max_t, 0.01), 0.0, 1.0)
		if sp["t"] <= 0.0:
			n.queue_free()
			_sparks.remove_at(i)

	if net_active and net_sim != null:
		var menu: bool = hud != null and (hud.is_lobby_open() or hud.is_roster_open())
		_advance_online(dt, {"mv": Vector2.ZERO, "blk": false} if menu else _read_player_input(0))
	else:
		if _hitstop > 0.0:
			_hitstop -= dt
			return

		var p1_in := _read_player_input(0)
		var p2_in := _read_player_input(1) if p2.is_player else {}
		_step_match_frame(dt, p1_in, p2_in)
		if story != null and story.is_scene():
			return

	# Smooth fighting camera tracking both fighters + impact punch-shake
	cam.fov = 38.0 - hit_impact.punch
	var mid := (p1.global_position + p2.global_position) * 0.5
	var dist := p1.global_position.distance_to(p2.global_position)
	var cam_z := clampf(3.3 + dist * 0.65, 3.6, 5.8)
	var shake_off := Vector3.ZERO
	if _cam_shake > 0.001:
		shake_off = Vector3(sin(Time.get_ticks_msec() * 0.07) * _cam_shake, cos(Time.get_ticks_msec() * 0.09) * _cam_shake * 0.6, -_cam_shake * 1.4)
		_cam_shake = maxf(0.0, _cam_shake - dt * 0.85)
	cam.position = cam.position.lerp(Vector3(mid.x, 1.38, mid.z + cam_z) + shake_off, min(1.0, dt * 8.0))
	cam.look_at(Vector3(mid.x, 1.02, mid.z), Vector3.UP)

	if hud:
		hud.update_hud(p1, p2, dt, self)

# ---------------------------------------------------------------------------
# Stage 3 Automated Verification (--stage3-shots <dir>)
# ---------------------------------------------------------------------------
func _run_stage3_verification(out_dir: String) -> void:
	set_physics_process(false)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var log_lines: PackedStringArray = []

	# 1. HUD-OFF readability check of all 3 stances (close 3/4 view on Jian)
	hud.visible = false
	p2.visible = false
	cam.position = Vector3(0.45, 1.18, 2.75)
	cam.look_at(Vector3(0.0, 0.96, 0.0), Vector3.UP)

	for st in [StanceData.Stance.KUNG_FU, StanceData.Stance.KARATE, StanceData.Stance.MMA]:
		p1.reset_fighter(Vector3.ZERO, 1.0, st)
		for _i in range(12):
			p1.step_simulation(1.0 / 60.0, Vector2.ZERO, false)
		await RenderingServer.frame_post_draw
		var sname: String = StanceData.STANCE_NAMES[st].to_lower().replace(" ", "_")
		var path := out_dir.path_join("stance_%s_hud_off.png" % sname)
		get_viewport().get_texture().get_image().save_png(path)
		log_lines.append("SHOT_OK " + path)

	# 2. Gameplay distance combat outcomes test against Auto-Guard opponent!
	p2.visible = true
	p2.ai_mode = 1 # Auto-Guard!
	cam.position = Vector3(0.0, 1.38, 4.1)
	cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)

	# Test A: Kung Fu Chain Palm -> Branch Light (Quick Low Sweep beats standing guard!)
	p1.reset_fighter(Vector3(-0.55, 0.0, 0.0), 1.0, StanceData.Stance.KUNG_FU)
	p2.reset_fighter(Vector3(0.55, 0.0, 0.0), -1.0, StanceData.Stance.MMA)
	p1.trigger_light()
	var branched_low := false
	for step in range(42):
		p1.step_simulation(1.0 / 60.0, Vector2.ZERO, false)
		p2.step_ai(1.0 / 60.0)
		if not branched_low and p1.in_branch_window():
			p1.trigger_light()
			branched_low = true
		if step == 24:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("branch_low_sweep.png"))
	log_lines.append("TEST_BRANCH_LOW branched=%s opp_hp=%.1f" % [str(branched_low), p2.health])

	# Test B: Kung Fu Chain Palm -> Branch Heavy (Delayed Overhead Crane Snap breaks guard!)
	p1.reset_fighter(Vector3(-0.55, 0.0, 0.0), 1.0, StanceData.Stance.KUNG_FU)
	p2.reset_fighter(Vector3(0.55, 0.0, 0.0), -1.0, StanceData.Stance.MMA)
	p1.trigger_light()
	var branched_high := false
	for step in range(60):
		p1.step_simulation(1.0 / 60.0, Vector2.ZERO, false)
		p2.step_ai(1.0 / 60.0)
		if not branched_high and p1.in_branch_window():
			p1.trigger_heavy()
			branched_high = true
		if step == 36:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("branch_crane_snap.png"))
	log_lines.append("TEST_BRANCH_CRANE branched=%s opp_hp=%.1f" % [str(branched_high), p2.health])

	# Test C: Cross-Style Combo (Karate opener -> transitions cleanly into Kung Fu stance!)
	hud.visible = true
	p1.reset_fighter(Vector3(-0.55, 0.0, 0.0), 1.0, StanceData.Stance.KARATE)
	p2.reset_fighter(Vector3(0.55, 0.0, 0.0), -1.0, StanceData.Stance.MMA)
	p2.ai_mode = 0
	p1.trigger_cross_style_combo()
	for step in range(52):
		p1.step_simulation(1.0 / 60.0, Vector2.ZERO, false)
		p2.step_ai(1.0 / 60.0)
		hud.update_hud(p1, p2, 1.0 / 60.0)
		if step == 24:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("combo_karate_to_kungfu.png"))
	log_lines.append("TEST_CROSS_COMBO end_stance=%s opp_hp=%.1f" % [StanceData.STANCE_NAMES[p1.stance], p2.health])

	for ln in log_lines:
		print(ln)
	print("STAGE3_VERIFY_OK")
	get_tree().quit(0)

