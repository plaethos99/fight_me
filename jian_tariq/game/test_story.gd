extends SceneTree
# Chapter 1 end to end, driven through the real input handler: both endings, skipping, restarting,
# mashing at the knockout, and a clean return to the dojo. Uses its own save file.
const TMP := "user://test_story_tmp.json"
var arena
var fails := 0

func _initialize():
	call_deferred("check")

func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
		print("FAIL ", what)

func key(code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	arena._unhandled_input(e)

func run(sec: float) -> void:
	for i in int(sec * 60.0):
		arena._physics_process(1.0 / 60.0)

func play_lines(expected: int) -> void:
	var seen := 0
	while arena.story.phase in [1, 3] and seen < 40:
		run(3.0)
		ok(arena.story._text_lbl.visible_characters == arena.story._text_lbl.text.length(), "line %d fully shown" % seen)
		key(KEY_SPACE)
		seen += 1
	ok(seen == expected, "expected %d lines, saw %d" % [expected, seen])

func fight(attack: bool) -> float:
	var t := 0.0
	while arena.story.phase == 2 and t < 150.0:
		if attack and arena.p1.health > 0.0:
			arena.p1.health = arena.p1.max_health
			if int(t * 60.0) % 24 == 0:
				[arena.p1.trigger_light, arena.p1.trigger_kick, arena.p1.trigger_heavy][randi() % 3].call()
			if absf(arena.p2.position.x - arena.p1.position.x) > 1.1 and arena.p1.active_move_id == "":
				arena.p1.position.x += .02 * arena.p1.facing
		run(1.0 / 60.0 + 0.0001)
		t += 1.0 / 60.0
	return t

func check():
	seed(5)
	arena = load("res://scenes/main.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.prog = ProgressionManager.new(TMP)
	arena.prog.reset_progress()
	var kids: int = arena.get_child_count()

	# 1. Watch the whole intro, then win
	key(KEY_F3)
	ok(arena.story != null and arena.story.phase == 0, "F3 opens the title")
	ok(not arena.hud.visible and not arena._dojo[0].visible, "HUD and dojo hidden in scenes")
	run(3.5)
	ok(arena.story.phase == 1, "title leads to the intro")
	play_lines(12)
	ok(arena.story.phase == 2 and arena.hud.visible, "intro leads to the fight")
	ok(absf(arena.p1.position.x + .95) < .01 and arena.p1.facing > 0, "fighters at their marks")
	key(KEY_Q); key(KEY_C); key(KEY_T); key(KEY_F2); key(KEY_F6); key(KEY_F9); key(KEY_F10)
	ok(arena.p1_roster_id == "jian" and arena.p2_roster_id == "tariq" and not arena.p2.is_player and arena.active_level == 0 and not arena.hud.is_roster_open() and not arena.hud.is_lobby_open(), "chapter cannot be scrambled mid-fight")
	var t := fight(true)
	ok(arena.story.phase == 3 and arena.story.jian_won, "Jian win reaches his ending")
	print("WIN %.1fs echo=%d" % [t, arena.story.echo_state])
	for i in 10:
		key(KEY_J)
	ok(arena.story.line_index == 0, "mashing at the knockout does not skip dialogue")
	play_lines(6)
	ok(arena.story.phase == 4, "ending leads to the card")
	ok(arena.prog.is_combo_unlocked("unlock_kf_twin_dragon", false), "win unlocks the first combo")
	ok(not arena.story.yard.crane_led.visible, "the red light went out")

	# 2. Fight again from the card and lose
	arena.prog.reset_progress()
	run(1.0)
	key(KEY_R)
	ok(arena.story.phase == 2 and arena.p2.health == StoryChapter.TARIQ_HP, "R on the card restarts the fight")
	t = fight(false)
	ok(arena.story.phase == 3 and not arena.story.jian_won, "Jian loss reaches Tariq's ending")
	print("LOSS %.1fs echo=%d" % [t, arena.story.echo_state])
	ok(arena.story.echo_state == 2, "Tariq answered with the Dragon Palm")
	play_lines(7)
	ok(not arena.prog.is_combo_unlocked("unlock_kf_twin_dragon", false), "a loss does not unlock the combo")
	run(1.0)
	key(KEY_SPACE)
	ok(arena.story == null and arena._dojo[0].visible and arena.hud.visible and arena.p1.max_health == 100.0 and arena.p2.max_health == 100.0, "back to the dojo")
	run(1.0)

	# 3. Skip, restart mid-fight, leave with F8, start twice
	key(KEY_F3)
	key(KEY_ESCAPE)
	ok(arena.story.phase == 2, "ESC skips to the fight")
	run(2.0)
	arena.p1.health = 40.0
	key(KEY_R)
	ok(arena.p1.health == StoryChapter.JIAN_HP and arena.p2.health == StoryChapter.TARIQ_HP and arena.story.phase == 2, "R restarts the fight")
	key(KEY_F3)
	ok(arena.story.phase == 0, "F3 restarts the chapter")
	key(KEY_F8)
	ok(arena.story == null and arena._world_env.environment == arena._dojo_env, "F8 leaves the story")
	key(KEY_F5)
	ok(arena.active_level == 1 and arena.p2.health == 70.0, "levels still work afterwards")
	await process_frame
	await process_frame
	for sp in arena._sparks: kids += 1
	ok(arena.get_child_count() == kids, "nothing left behind in the scene (%d vs %d)" % [arena.get_child_count(), kids])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	print("TEST_STORY_ALL_PASS" if fails == 0 else "TEST_STORY_FAILURES %d" % fails)
	quit(1 if fails else 0)
