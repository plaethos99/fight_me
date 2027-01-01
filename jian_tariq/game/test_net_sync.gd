extends SceneTree

func _initialize():
	call_deferred("run_tests")

func _scripted_p1(t: int) -> Dictionary:
	# Walk in, simultaneous light strike, Kung Fu branch low sweep, switch to Karate, cross-style combo
	if t < 18:
		return NetSim.make_input(Vector2(1.0, 0.0))
	if t == 18:
		return NetSim.make_input(Vector2.ZERO, false, -1, true)
	if t == 32:
		return NetSim.make_input(Vector2.ZERO, false, -1, true) # branch low sweep if in window
	if t >= 70 and t < 82:
		return NetSim.make_input(Vector2(1.0, 0.0))
	if t == 82:
		return NetSim.make_input(Vector2.ZERO, false, -1, false, true) # heavy double crescent
	if t == 150:
		return NetSim.make_input(Vector2.ZERO, false, StanceData.Stance.KARATE)
	if t == 156:
		return NetSim.make_input(Vector2.ZERO, false, -1, false, false, false, true) # cross-style
	return NetSim.make_input()

func _scripted_p2(t: int) -> Dictionary:
	# Walk in, simultaneous light strike at t=18, guard during t=80..100, MMA branch overhand at t=115..135
	if t < 18:
		return NetSim.make_input(Vector2(-1.0, 0.0))
	if t == 18:
		return NetSim.make_input(Vector2.ZERO, false, -1, true)
	if t >= 80 and t <= 102:
		return NetSim.make_input(Vector2.ZERO, true)
	if t == 115:
		return NetSim.make_input(Vector2.ZERO, false, -1, true)
	if t == 130:
		return NetSim.make_input(Vector2.ZERO, false, -1, false, true) # Tariq MMA branch overhand
	return NetSim.make_input()

func run_tests():
	var scene: PackedScene = load("res://scenes/main.tscn")
	var client_a = scene.instantiate()
	var client_b = scene.instantiate()
	root.add_child(client_a)
	root.add_child(client_b)
	client_a.set_physics_process(false)
	client_b.set_physics_process(false)

	# Both clients run 2P local-sim mode with equal competitive access
	for c in [client_a, client_b]:
		c.set_p2_human(true)
		c.prog.competitive_equal_access = true
		c._reset_round()

	var sim_a := NetSim.new(client_a, 0)
	var sim_b := NetSim.new(client_b, 1)
	sim_b.session = sim_a.session
	sim_b.epoch = sim_a.epoch

	# Simulated delayed network queues: {deliver_at: int, pkt: PackedByteArray}
	var to_b: Array = []
	var to_a: Array = []

	var total_ticks := 210
	for t in total_ticks:
		# Deliver packets scheduled for tick t
		for i in range(to_a.size() - 1, -1, -1):
			if int(to_a[i]["deliver_at"]) <= t:
				sim_a.accept_packet(to_a[i]["pkt"])
				to_a.remove_at(i)
		for i in range(to_b.size() - 1, -1, -1):
			if int(to_b[i]["deliver_at"]) <= t:
				sim_b.accept_packet(to_b[i]["pkt"])
				to_b.remove_at(i)

		var in1 := _scripted_p1(t)
		var in2 := _scripted_p2(t)

		# Simulated asymmetric latency + jitter (3..6 frames = 50..100 ms)
		var lat_ab := 4 + (t % 3)
		var lat_ba := 3 + ((t * 2) % 4)
		sim_a.step_local(in1)
		sim_b.step_local(in2)
		to_b.append({"deliver_at": t + lat_ab, "pkt": sim_a.make_packet()})
		to_a.append({"deliver_at": t + lat_ba, "pkt": sim_b.make_packet()})

	# Flush all remaining in-flight packets
	for item in to_a:
		sim_a.accept_packet(item["pkt"])
	for item in to_b:
		sim_b.accept_packet(item["pkt"])

	var ha: int = client_a.match_state_hash()
	var hb: int = client_b.match_state_hash()
	assert(sim_a.rollback_count > 0 and sim_b.rollback_count > 0, "Latency simulation must trigger rollbacks")
	assert(client_a.p1.health < 100.0 and client_a.p2.health < 100.0, "Scripted bout must land hits on both fighters")
	assert(is_equal_approx(client_a.p1.health, client_b.p1.health), "P1 health mismatch: %.2f vs %.2f" % [client_a.p1.health, client_b.p1.health])
	assert(is_equal_approx(client_a.p2.health, client_b.p2.health), "P2 health mismatch: %.2f vs %.2f" % [client_a.p2.health, client_b.p2.health])
	assert(client_a.p1.global_position.distance_to(client_b.p1.global_position) < 0.0005, "P1 position mismatch")
	assert(client_a.p2.global_position.distance_to(client_b.p2.global_position) < 0.0005, "P2 position mismatch")
	assert(client_a.p1.stance == client_b.p1.stance and client_a.p2.stance == client_b.p2.stance, "Stance mismatch")
	assert(ha == hb, "State hash mismatch after rollback convergence: %d vs %d" % [ha, hb])
	print("NET_SYNC_BOUT1 ok rollbacks=(%d,%d) hp=(%.1f,%.1f) hash=%d" % [sim_a.rollback_count, sim_b.rollback_count, client_a.p1.health, client_a.p2.health, ha])

	# Rematch convergence check
	for c in [client_a, client_b]:
		c._reset_round()
	sim_a.reset_session()
	sim_b.reset_session()
	to_a.clear()
	to_b.clear()
	for t in 60:
		for i in range(to_a.size() - 1, -1, -1):
			if int(to_a[i]["deliver_at"]) <= t:
				sim_a.accept_packet(to_a[i]["pkt"])
				to_a.remove_at(i)
		for i in range(to_b.size() - 1, -1, -1):
			if int(to_b[i]["deliver_at"]) <= t:
				sim_b.accept_packet(to_b[i]["pkt"])
				to_b.remove_at(i)
		var in1 := NetSim.make_input(Vector2(1.0, 0.0) if t < 16 else Vector2.ZERO, false, -1, t == 16)
		var in2 := NetSim.make_input(Vector2(-1.0, 0.0) if t < 16 else Vector2.ZERO, false, -1, false, t == 20)
		sim_a.step_local(in1)
		sim_b.step_local(in2)
		to_b.append({"deliver_at": t + 5, "pkt": sim_a.make_packet()})
		to_a.append({"deliver_at": t + 5, "pkt": sim_b.make_packet()})
	for item in to_a:
		sim_a.accept_packet(item["pkt"])
	for item in to_b:
		sim_b.accept_packet(item["pkt"])
	assert(client_a.match_state_hash() == client_b.match_state_hash(), "Rematch state hash mismatch")
	print("NET_SYNC_REMATCH ok hp=(%.1f,%.1f) hash=%d" % [client_a.p1.health, client_a.p2.health, client_a.match_state_hash()])
	print("TEST_NET_SYNC_ALL_PASS")
	quit()
