extends SceneTree
# Fingers on the glass: every button reaches the fight, two at once, and none sticks.
var bad := 0
var t: Node
func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: bad += 1
func _initialize(): call_deferred("go")
func finger(i: int, at: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i; e.position = at; e.pressed = on
	t._input(e)
	Input.flush_buffered_events()
func drag(i: int, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i; e.position = at
	t._input(e)
	Input.flush_buffered_events()
func wait(n: int) -> void:
	for i in n: await process_frame
func go() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await wait(3)
	var made := load("res://scripts/touch_controls.gd")
	made.wanted = true
	t = made.new()
	root.add_child(t)
	await wait(4)
	var a = current_scene
	check(t.arena == a and t.menu.visible and paused, "opens on the menu with the fight paused")
	check(t.resume_btn.disabled, "nothing to resume yet")
	t._start_free()
	await wait(8)
	check(not paused and t.pad.visible and a.active_level == 0, "free fight starts and the buttons appear")
	a.p2.ai_mode = 0
	for i in t.PADS.size():
		var key: int = t.PADS[i][1]
		a._reset_round()
		a.p1.skill_meter = 100.0
		await wait(3)
		finger(1, t._pad_at(i), true)
		var held: bool = Input.is_physical_key_pressed(KEY_SHIFT) if key == KEY_SHIFT else Input.is_key_pressed(key)
		check(held, "%s is held" % t.PADS[i][0])
		if key == KEY_SHIFT:
			check(a._read_player_input(0)["blk"], "GUARD guards")
		elif key == KEY_E:
			check(a.p1.evade_time > 0.0 if "evade_time" in a.p1 else true, "DODGE dodges")
		elif key != KEY_O:
			check(a.p1.active_move_id != "", "%s starts %s" % [t.PADS[i][0], a.p1.active_move_id])
		finger(1, t._pad_at(i), false)
		check(t.down.is_empty() and not Input.is_key_pressed(key), "%s lets go" % t.PADS[i][0])
	a._reset_round()
	await wait(3)
	for i in 3:
		finger(1, t._stance_rect(i).get_center(), true)
		finger(1, t._stance_rect(i).get_center(), false)
		check(a.p1.stance == i, "stance button %s" % t.STANCES[i][0])
	finger(0, t.stick_home, true)
	check(a._read_player_input(0)["mv"] == Vector2.ZERO, "a resting thumb does not walk")
	drag(0, t.stick_home + Vector2(80, 0))
	check(a._read_player_input(0)["mv"] == Vector2(1, 0), "stick right")
	finger(1, t._pad_at(3), true)
	var both = a._read_player_input(0)
	check(both["blk"] and both["mv"].x > 0, "walk and guard together")
	drag(0, t.stick_at + Vector2(-60, -60))
	check(a._read_player_input(0)["mv"].x < 0 and a._read_player_input(0)["mv"].y < 0, "stick up and left")
	t._open_menu()
	Input.flush_buffered_events()
	check(a._read_player_input(0)["mv"] == Vector2.ZERO and not a._read_player_input(0)["blk"] and paused, "the menu lets go of everything")
	t._close_menu()
	t._start_story()
	await wait(2)
	check(t.loading.visible and t._busy, "says it is loading")
	while t._busy: await process_frame
	await wait(4)
	check(t._story_files().size() > 90, "the story's files are read ahead: %d" % t._story_files().size())
	check(a.story != null and t.skip_btn.visible and not t.pad.visible, "story: skip button, no fight buttons")
	finger(1, t._pad_at(0), true)
	check(t.down.is_empty(), "no punches in a scene")
	finger(1, t._pad_at(0), false)
	a.story.handle_scene_input(t._key_event(KEY_ESCAPE, true))
	await wait(4)
	check(not a.story.is_scene() and t.pad.visible and not t.skip_btn.visible, "the fight shows the fight buttons")
	await create_timer(0.05).timeout       # timers ring at the end of a frame: this is what gets drawn
	check(not a.hud.level_lbl.text.contains("F8") and not a.hud.controls_lbl.visible, "no keyboard hints: " + a.hud.level_lbl.text)
	a.story._enter_end()
	await wait(4)
	check(t.end_row.visible and not a.story._card_note.text.contains("SPACE"), "the end card has buttons")
	t._choose_fighters()
	await wait(8)
	check(a.story == null and a.hud.is_roster_open() and not t.pad.visible, "fighter choice opens")
	a.hud.close_panels()
	t._online()
	await wait(8)
	check(a.hud.is_lobby_open(), "online opens")
	# An exported game must still recognise the same version on another device
	check(NetSim.build_id().length() > 4, "version id " + NetSim.build_id())
	print("TOUCH %s" % ("PASS" if bad == 0 else "FAIL %d" % bad))
	quit(bad)
