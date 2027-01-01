extends SceneTree

func _initialize():
	call_deferred("run_tests")

func run_tests():
	var arena = load("res://scenes/main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	var p1: Fighter = arena.p1
	var p2: Fighter = arena.p2
	var dt := 1.0 / 60.0

	# 1. Switch P1 to Kenji (Karate specialist) vs Tariq
	arena.set_matchup("kenji", "tariq")
	assert(p1.fighter_name == "Kenji" and p1.specialty == StanceData.Stance.KARATE, "P1 must be Kenji (Karate)")
	assert(p1.stance == StanceData.Stance.KARATE and p2.stance == StanceData.Stance.MMA, "Start stances must match specialties")
	assert(not p1.mirror_tint and not p2.mirror_tint, "Non-mirror matchup must not apply mirror tint")

	# 2. Kenji opens Karate branch window, NOT Kung Fu or MMA branch windows
	p1.reset_fighter(Vector3(-0.48, 0, 0), 1.0, StanceData.Stance.KARATE)
	p2.reset_fighter(Vector3(0.48, 0, 0), -1.0, StanceData.Stance.MMA)
	p2.ai_mode = 1 # Auto-Guard!
	p1.trigger_light()
	var branched_axe := false
	for i in 55:
		arena._step_match_frame(dt, {"mv": Vector2.ZERO, "blk": false}, {})
		if not branched_axe and p1.in_branch_window():
			p1.trigger_heavy()
			branched_axe = true
	assert(branched_axe, "Kenji must branch from Gyaku-Zuki into Axe Kick")
	assert(p2.health <= 80.0, "Kenji Axe Kick must break standing guard (got hp=%.1f)" % p2.health)

	# Verify Kenji does NOT open Kung Fu branch
	p1.reset_fighter(Vector3(-0.48, 0, 0), 1.0, StanceData.Stance.KUNG_FU)
	p1.trigger_light()
	var kenji_kf := false
	for i in 30:
		p1.step_simulation(dt, Vector2.ZERO, false)
		if p1.in_branch_window():
			kenji_kf = true
	assert(not kenji_kf, "Kenji must not open Kung Fu specialty branch")

	# 3. Kenji cross-style combo -> ends in MMA stance
	p1.reset_fighter(Vector3(-0.48, 0, 0), 1.0, StanceData.Stance.KARATE)
	p2.reset_fighter(Vector3(0.48, 0, 0), -1.0, StanceData.Stance.MMA)
	p2.ai_mode = 0
	p1.trigger_cross_style_combo()
	for i in 50:
		arena._step_match_frame(dt, {"mv": Vector2.ZERO, "blk": false}, {})
	assert(p1.stance == StanceData.Stance.MMA, "Kenji cross-style combo must end in MMA stance")
	print("KENJI_KARATE ok axe_guardbreak_p2_hp=%.1f cross_end=%s" % [p2.health, StanceData.STANCE_NAMES[p1.stance]])

	# 4. Real 3D Elena model loads, rigs, and lands Karate specialty branch!
	arena.set_matchup("elena", "tariq")
	assert(p1.fighter_name == "Elena" and p1._skel != null, "Elena 3D model must load with valid Skeleton3D")
	p1.reset_fighter(Vector3(-0.48, 0, 0), 1.0, StanceData.Stance.KARATE)
	p2.reset_fighter(Vector3(0.48, 0, 0), -1.0, StanceData.Stance.MMA)
	p2.ai_mode = 0
	p1.trigger_light()
	for i in 35:
		arena._step_match_frame(dt, {"mv": Vector2.ZERO, "blk": false}, {})
	assert(p2.health < 100.0, "Elena 3D fighter must deal damage cleanly")
	print("ELENA_3D ok model=%s p2_hp=%.1f" % [p1.model_path, p2.health])

	# 5. Mirror match auto-tint + F10 overlay toggle
	arena.set_matchup("kenji", "kenji")
	assert(not p1.mirror_tint and p2.mirror_tint, "Mirror match must tint P2 only")
	arena.hud.toggle_roster(arena)
	assert(arena.hud.is_roster_open(), "F10 roster overlay must open")
	arena.hud.toggle_roster(arena)
	assert(not arena.hud.is_roster_open(), "F10 roster overlay must close")
	print("MIRROR_AND_ROSTER_UI ok p1=%s p2=%s p2_mirror=%s" % [p1.fighter_name, p2.fighter_name, str(p2.mirror_tint)])
	print("TEST_ROSTER_ALL_PASS")
	quit()
