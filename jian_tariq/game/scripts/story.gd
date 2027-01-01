class_name StoryChapter
extends CanvasLayer
# Plays Chapter 1 of The Broken Form: title -> intro -> fight -> outro (either winner) -> end card.
# main.gd owns the match. This node poses the fighters and drives the camera only outside the fight.
# To change the dialogue, edit INTRO, OUTRO_JIAN, OUTRO_TARIQ and BARKS below.

enum Phase { TITLE, INTRO, FIGHT, OUTRO, END }

const JIAN := "JIAN"
const TARIQ := "TARIQ"
const NAME_COLORS := {JIAN: Color(1.0, 0.80, 0.36), TARIQ: Color(0.52, 0.74, 1.0)}
# Chapter health: high enough that the fight lasts long enough for its dialogue
const JIAN_HP := 260.0
const TARIQ_HP := 280.0
const BARK_SECONDS := 2.8

# who, text, camera shot, and optionally "do": an action that starts with the line
const INTRO := [
	{"who": "", "text": "The dockyard. Past midnight. One lamp still works.", "shot": "wide", "do": "open"},
	{"who": TARIQ, "text": "You're hard to find for a man who never leaves.", "shot": "tariq", "do": "arrive"},
	{"who": JIAN, "text": "We're closed.", "shot": "jian_back"},
	{"who": TARIQ, "text": "Somebody wants to see your grandmother's palm strike. Once. They'll pay for the year.", "shot": "over_jian", "do": "offer"},
	{"who": JIAN, "text": "They already have.", "shot": "jian", "do": "turn"},
	{"who": TARIQ, "text": "...What?", "shot": "tariq"},
	{"who": JIAN, "text": "Last spring. I needed the money.", "shot": "jian", "do": "drop_rope"},
	{"who": JIAN, "text": "Two weeks later, she stopped answering the phone.", "shot": "jian_close", "ghost": Vector2(1.47, -0.38)},
	{"who": TARIQ, "text": "I coach kids. I didn't know.", "shot": "tariq_close", "do": "lower"},
	{"who": JIAN, "text": "Now you do. Go home.", "shot": "two"},
	{"who": TARIQ, "text": "I can't. They've got the lease on my gym.", "shot": "tariq"},
	{"who": JIAN, "text": "Then don't ask me nicely.", "shot": "two", "do": "guard"},
]
const OUTRO_JIAN := [
	{"who": TARIQ, "text": "That thing I did, at the end. Nobody taught me that.", "alt": "Your palm strike. For a second I knew exactly where it was going.", "shot": "tariq_low", "do": "tariq_down"},
	{"who": JIAN, "text": "I know. It fitted.", "shot": "jian", "ghost": Vector2(1.40, -0.36)},
]
const OUTRO_TARIQ := [
	{"who": JIAN, "text": "You felt it too.", "shot": "jian_low", "do": "jian_down"},
	{"who": TARIQ, "text": "I felt like I could have kept going.", "shot": "tariq"},
	{"who": TARIQ, "text": "I didn't like how much I wanted to.", "shot": "tariq_close"},
]
const OUTRO_BOTH := [
	{"who": "", "text": "A phone rings in Tariq's pocket.", "shot": "two", "do": "phone"},
	{"who": "", "text": "He listens. He doesn't speak.", "shot": "tariq", "do": "listen"},
	{"who": "", "text": "Above them, a small red light goes out.", "shot": "crane", "do": "led_off"},
	{"who": TARIQ, "text": "They said thank you.", "shot": "tariq_close", "do": "hang_up"},
]
const BARKS := {
	"jian_hits": [TARIQ, "Good. You're awake."],
	"tariq_hits": [TARIQ, "I'd rather have paid you."],
	"echo": [TARIQ, "That... wasn't mine."],
	"echo_reply": [JIAN, "No. It was hers."],
	"tariq_low": [TARIQ, "I should stop. Why can't I stop?"],
	"jian_low": [JIAN, "She'd have called that sloppy."],
}

var arena                       # main.gd
var yard: Dockyard
var phase: int = Phase.TITLE
var line_index := -1
var lines: Array = []
var jian_won := false
var echo_state := 0             # 0 waiting, 1 Tariq is about to copy the Dragon Palm, 2 done

var _t := 0.0                   # time in the current line, title or card
var _echo_t := 0.0
var _ko_t := 0.0
var _said := {}
var _queue: Array = []
var _bark_t := 0.0
var _unlocked := false

var _root: Control
var _bars: Array[ColorRect] = []
var _black: ColorRect
var _black_goal := 0.0
var _name_lbl: Label
var _text_lbl: Label
var _hint_lbl: Label
var _bark_box: PanelContainer
var _bark_lbl: RichTextLabel
var _card: VBoxContainer
var _card_title: Label
var _card_sub: Label
var _card_note: Label

var _pose := {JIAN: "coil", TARIQ: "stand"}
var _face := {JIAN: -1.0, TARIQ: -1.0}
var _walk_to := 99.0
var _rope: MeshInstance3D
var _envelope: MeshInstance3D
var _phone: MeshInstance3D
var _rope_fall := -1.0
var _env_fall := -1.0
var grandmother: MasterGhost    # Jian's; behind Tariq while he throws her palm
var leaper: MasterGhost         # whoever carried the Leap before Tariq
var between: TheBetween
var crowd: Crowd                # the night shift, watching
var life: YardLife              # breath, gulls, steam, wet footsteps
var _haunt_t := 0.0
var _rain_snd: AudioStreamPlayer
var _ring_snd: AudioStreamPlayer

func _init(owner_arena, dock: Dockyard) -> void:
	arena = owner_arena
	yard = dock
	layer = 5

func _ready() -> void:
	_build_ui()
	_build_props()
	grandmother = MasterGhost.new(arena.p1, "nadia", Color(1.35, 0.98, 0.46), 0.16, 0.93)
	leaper = MasterGhost.new(arena.p2, "bintang", Color(0.42, 0.72, 1.0))
	for g in [grandmother, leaper]:
		yard.add_child(g)
		g.show_level = 0.0
	crowd = Crowd.new(arena, yard)
	life = YardLife.new(arena, yard, crowd)
	for n in [crowd, life]:
		yard.add_child(n)
		yard._scenery.append(n)     # gone in the Between, like the rest of the yard
	between = TheBetween.new(yard, arena)
	yard.add_child(between)
	_rain_snd = _sound(_rain_stream(), -17.0)
	_rain_snd.play()
	_ring_snd = _sound(_buzz_stream(), -9.0)
	_enter_title()

func _process(_dt: float) -> void:
	_rain_snd.volume_db = lerpf(-17.0, -60.0, yard.still)       # rain that hangs in the air makes no sound

func is_scene() -> bool:
	return phase != Phase.FIGHT

# --- phases -----------------------------------------------------------------

func _enter_title() -> void:
	phase = Phase.TITLE
	_t = 0.0
	crowd.clear()
	life.reset()
	_stage()
	_set_scene_ui(true)
	_black.color.a = 1.0
	_black_goal = 1.0
	_show_card("THE BROKEN FORM", "Chapter 1: The Opening", "")

func _enter_intro() -> void:
	phase = Phase.INTRO
	_card.visible = false
	_black_goal = 0.0
	lines = INTRO
	line_index = -1
	_next_line()

func start_fight() -> void:
	phase = Phase.FIGHT
	_card.visible = false
	_black.color.a = 0.0
	_black_goal = 0.0
	_said.clear()
	_queue.clear()
	_bark_t = 0.0
	_ko_t = 0.0
	echo_state = 0
	_echo_t = 0.0
	_haunt_t = 0.0
	between.reset()
	for g in [grandmother, leaper]:
		g.reset()
		g.show_level = -1.0
	yard.set_crane_led(true)
	_set_scene_ui(false)
	for n in [_envelope, _phone]:
		n.visible = false
	_rope.visible = true
	_rope.global_position = Vector3(-1.5, 0.03, -2.35)
	_rope.rotation = Vector3.ZERO
	arena._clear_effects()
	arena.p2.is_player = false
	arena.p2.ai_mode = 2
	arena._reset_round()
	arena.p1.max_health = JIAN_HP
	arena.p1.health = JIAN_HP
	arena.p2.max_health = TARIQ_HP
	arena.p2.health = TARIQ_HP
	arena.hud.show_callout("FIGHT", Color(1.0, 0.85, 0.35))
	crowd.fight_begins()
	life.reset()

func _enter_outro() -> void:
	phase = Phase.OUTRO
	crowd.leave()
	between.reset()
	for g in [grandmother, leaper]:
		g.reset()
		g.show_level = 0.0
	arena._clear_effects()
	_set_scene_ui(true)
	_black.color.a = 1.0
	_black_goal = 0.0
	arena.p1.reset_fighter(Vector3(-0.85, 0, 0), 1.0, StanceData.Stance.KUNG_FU)
	arena.p2.reset_fighter(Vector3(0.85, 0, 0), -1.0, StanceData.Stance.MMA)
	_face = {JIAN: 1.0, TARIQ: -1.0}
	_pose = {JIAN: "stand", TARIQ: "stand"}
	_walk_to = 99.0
	lines = (OUTRO_JIAN if jian_won else OUTRO_TARIQ) + OUTRO_BOTH
	line_index = -1
	_next_line()
	# Already on one knee when the picture comes back
	for i in 70:
		_step_fighters(1.0 / 60.0)

func _enter_end() -> void:
	phase = Phase.END
	_t = 0.0
	_black_goal = 1.0
	_ring_snd.stop()
	_name_lbl.text = ""
	_text_lbl.text = ""
	_hint_lbl.text = ""
	var note := "Win the fight to learn your first combo."
	if jian_won:
		var res: Dictionary = arena.prog.grant_level_reward(1)
		_unlocked = bool(res["newly_unlocked"])
		note = "%s: %s.  Press O in Kung Fu stance." % ["New combo" if _unlocked else "Combo", res["combo_label"]]
	_show_card("CHAPTER 1 COMPLETE", note, "SPACE  free fight        R  fight again        F3  replay chapter")

func _next_line() -> void:
	line_index += 1
	if line_index >= lines.size():
		if phase == Phase.INTRO:
			start_fight()
		else:
			_enter_end()
		return
	_t = 0.0
	var ln: Dictionary = lines[line_index]
	if phase == Phase.INTRO and line_index == lines.size() - 3:
		crowd.arrive()              # raised voices carry
	grandmother.show_level = 1.1 if ln.has("ghost") else 0.0
	grandmother.scene_place = ln.get("ghost", MasterGhost.BEHIND)
	var who: String = ln["who"]
	_name_lbl.text = who
	_name_lbl.modulate = NAME_COLORS.get(who, Color.WHITE)
	_text_lbl.text = ln["alt"] if ln.has("alt") and echo_state < 2 else ln["text"]
	_text_lbl.modulate = Color.WHITE if who != "" else Color(0.74, 0.80, 0.88)
	_text_lbl.visible_characters = 0
	_hint_lbl.text = "SPACE  next        ESC  skip scene"
	_do(String(ln.get("do", "")))
	_aim_camera(0.0)

func _do(action: String) -> void:
	match action:
		"open":
			_stage()
		"arrive":
			_arrive()
			_walk_to = 0.95
		"offer":
			_pose[TARIQ] = "offer"
			_envelope.visible = true
		"turn":
			_face[JIAN] = 1.0
		"drop_rope":
			_pose[JIAN] = "stand"
			_rope_fall = 0.0
		"lower":
			_pose[TARIQ] = "hold"
		"guard":
			_pose = {JIAN: "guard", TARIQ: "guard"}
			_env_fall = 0.0
		"tariq_down":
			_pose[TARIQ] = "kneel"
		"jian_down":
			_pose[JIAN] = "kneel"
		"phone":
			_ring_snd.play()
		"listen":
			_ring_snd.stop()
			_pose[TARIQ] = "phone"
			_phone.visible = true
		"led_off":
			pass    # step_scene() waits a moment so the player sees it go out
		"hang_up":
			yard.set_crane_led(false)
			_pose[TARIQ] = "hold"

func _stage() -> void:
	arena.p1.reset_fighter(Vector3(-0.95, 0, 0), -1.0, StanceData.Stance.KUNG_FU)
	arena.p2.reset_fighter(Vector3(4.0, 0, 0), -1.0, StanceData.Stance.MMA)
	_pose = {JIAN: "coil", TARIQ: "stand"}
	_face = {JIAN: -1.0, TARIQ: -1.0}
	_walk_to = 99.0
	_rope_fall = -1.0
	_env_fall = -1.0
	_rope.visible = true
	_envelope.visible = false
	_phone.visible = false
	yard.set_crane_led(true)
	for i in 40:
		_step_fighters(1.0 / 60.0)

func _arrive() -> void:
	arena.p2.reset_fighter(Vector3(2.7, 0, 0), -1.0, StanceData.Stance.MMA)

# --- per frame --------------------------------------------------------------

func step_scene(dt: float) -> void:
	_fade(dt)
	_t += dt
	match phase:
		Phase.TITLE:
			if _t > 3.2:
				_enter_intro()
			return
		Phase.END:
			return
	var speed := 46.0
	_text_lbl.visible_characters = mini(_text_lbl.text.length(), int(_t * speed))
	_step_fighters(dt)
	_step_props(dt)
	if phase == Phase.OUTRO and line_index < lines.size() and lines[line_index].get("do", "") == "led_off" and _t > 1.3:
		yard.set_crane_led(false)
	_aim_camera(_t)

func fight_tick(dt: float) -> void:
	_fade(dt)
	_step_barks(dt)
	var jian: Fighter = arena.p1
	var tariq: Fighter = arena.p2
	_step_haunting(dt)
	between.watch(dt)
	if jian.health <= 0.0 or tariq.health <= 0.0:
		_ko_t += dt
		crowd.knockout()
		life.scare()
		if _ko_t > 1.9:
			_black_goal = 1.0
		if _ko_t > 2.6:
			jian_won = jian.health > 0.0
			_enter_outro()
		return
	if tariq.health <= tariq.max_health * 0.35:
		bark("tariq_low")
	if jian.health <= jian.max_health * 0.35:
		bark("jian_low")
	# The story beat: Tariq answers with Jian's own technique.
	if echo_state == 0 and (tariq.health <= tariq.max_health * 0.5 or jian.health <= jian.max_health * 0.5):
		echo_state = 1
		_echo_t = 0.0
	if echo_state == 1:
		_echo_t += dt
		var gap := absf(tariq.global_position.x - jian.global_position.x)
		var free := tariq.active_move_id == "" and tariq.hitstun_time <= 0.0 and tariq.down_time <= 0.0
		if free and _echo_t > 0.35 and (gap < 1.4 or _echo_t > 4.0):
			tariq._start_move("sig_jian_dragon_palm")
			echo_state = 2
			between.open()        # the two parts fit, and both men feel it
			arena._spawn_ring(tariq.global_position + Vector3(0, 1.1, 0), Color(1.0, 0.80, 0.30), 0.24)
			bark("echo")
			bark("echo_reply")

# She leaves Jian as Tariq is about to use her palm, stays while he wonders at it, then goes home.
func _step_haunting(dt: float) -> void:
	if echo_state == 0 or _haunt_t > 5.0:
		return
	if echo_state == 2:
		_haunt_t += dt
	# never in the middle of Jian's own strike
	var free: bool = echo_state == 2 or arena.p1.active_move_id == ""
	var there: bool = free and _haunt_t < 4.5 and arena.p2.health > 0.0
	grandmother.haunt(arena.p2 if there else arena.p1)
	leaper.hushed = there

# What the yard makes of a hit: the crowd stirs, and the gulls do not wait for a second big one.
func stir(defender: Fighter, dmg: float, blocked: bool, signature: bool, combo: int) -> void:
	if phase != Phase.FIGHT:
		return
	crowd.on_hit(dmg, blocked, signature, combo, defender.down_time > 0.0)
	if signature and not blocked:
		life.scare()

func on_hit(attacker: Fighter, blocked: bool) -> void:
	if phase != Phase.FIGHT or blocked:
		return
	if attacker == arena.p1:
		if attacker.active_move_id == "sig_jian_dragon_palm" and echo_state == 0:
			echo_state = 1
			_echo_t = 0.0
		bark("jian_hits")
	else:
		bark("tariq_hits")

func bark(id: String) -> void:
	if _said.has(id):
		return
	_said[id] = true
	if id.begins_with("echo"):
		# The echo is the point of the fight, so it cuts off anything less important.
		_queue = _queue.filter(func(q): return String(q).begins_with("echo"))
		if id == "echo":
			_bark_t = 0.0
	_queue.append(id)

func _step_barks(dt: float) -> void:
	_bark_t -= dt
	if _bark_t > 0.0:
		return
	if _queue.is_empty():
		_bark_box.visible = false
		return
	var b: Array = BARKS[_queue.pop_front()]
	_bark_lbl.text = "[center][color=#%s]%s[/color]   %s[/center]" % [(NAME_COLORS[b[0]] as Color).to_html(false), b[0], b[1]]
	_bark_box.visible = true
	_bark_t = BARK_SECONDS

# --- input (main.gd forwards everything here while a scene is on screen) -----

func handle_scene_input(event: InputEvent) -> void:
	var next := false
	var skip := false
	var again := false
	if event is InputEventKey and event.pressed and not event.echo:
		next = event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_J]
		skip = event.keycode == KEY_ESCAPE
		again = event.keycode == KEY_R
	elif event is InputEventMouseButton and event.pressed:
		next = event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventJoypadButton and event.pressed:
		next = event.button_index == JOY_BUTTON_A
		skip = event.button_index == JOY_BUTTON_START
		again = event.button_index == JOY_BUTTON_X
	if phase == Phase.END:
		if _t < 0.6:
			return
		if again:
			start_fight()
		elif next or skip:
			arena.stop_story()
		return
	if skip:
		if phase == Phase.OUTRO:
			_enter_end()
		else:
			start_fight()
	elif next and _t > (0.8 if phase == Phase.OUTRO and line_index == 0 else 0.2):
		advance()   # the short wait stops punches thrown at the knockout from skipping dialogue

func advance() -> void:
	if phase == Phase.TITLE:
		_enter_intro()
	elif phase == Phase.INTRO or phase == Phase.OUTRO:
		if _text_lbl.visible_characters < _text_lbl.text.length():
			_t = maxf(_t, 100.0 / 46.0 + 1.0)
			_text_lbl.visible_characters = _text_lbl.text.length()
		else:
			_next_line()

# --- staging ----------------------------------------------------------------

func _step_fighters(dt: float) -> void:
	var p2: Fighter = arena.p2
	var vel := 0.0
	if _walk_to < 90.0 and p2.global_position.x > _walk_to + 0.01:
		vel = minf(1.15, (p2.global_position.x - _walk_to) * 3.0 + 0.15)
	arena.p1.step_scene(dt, _pose[JIAN], _face[JIAN])
	p2.step_scene(dt, _pose[TARIQ], _face[TARIQ], vel)

func _hand(f: Fighter, side: String) -> Vector3:
	return f.to_global(f._joint(side + "_hand"))

func _step_props(dt: float) -> void:
	var jian: Fighter = arena.p1
	var tariq: Fighter = arena.p2
	if _rope_fall < 0.0:
		_rope.global_position = (_hand(jian, "l") + _hand(jian, "r")) * 0.5 + Vector3(0, -0.12, 0)
		_rope.rotation = Vector3(0, 0, PI * 0.5)
	elif _rope_fall < 1.0:
		_rope_fall = minf(1.0, _rope_fall + dt / 0.42)
		var k := _rope_fall * _rope_fall
		var from := jian.global_position + Vector3(0.36, 1.0, 0.1)
		_rope.global_position = from.lerp(jian.global_position + Vector3(0.42, 0.03, -0.45), k)
		_rope.rotation = Vector3(0, 0, PI * 0.5 * (1.0 - k))
	var hand := _hand(tariq, "l") + Vector3(-0.09, 0.0, 0.0)
	if _env_fall < 0.0:
		_envelope.global_position = hand
		_envelope.rotation = Vector3(0.35, 0.85, 0.1)
	elif _env_fall < 1.0:
		_env_fall = minf(1.0, _env_fall + dt / 0.7)
		_envelope.global_position.y = lerpf(_envelope.global_position.y, 0.012, _env_fall)
		_envelope.rotation = Vector3(PI * 0.5 * _env_fall, 0.25 + _env_fall * 2.0, 0.0)
	_phone.global_position = hand + (Vector3(0.05, 0.05, 0.0) if _pose[TARIQ] == "phone" else Vector3(0, -0.02, 0))
	_phone.rotation = Vector3(0.15, 0.2, 0.25) if _pose[TARIQ] == "phone" else Vector3(1.2, 0.0, 0.2)

func _aim_camera(t: float) -> void:
	if line_index < 0 or line_index >= lines.size():
		return
	var shot: String = lines[line_index]["shot"]
	var j: Vector3 = arena.p1.global_position
	var q: Vector3 = arena.p2.global_position
	var from := Vector3.ZERO
	var at := Vector3.ZERO
	var fov := 34.0
	match shot:
		"wide":
			from = Vector3(-3.4, 2.3, 6.6)
			at = Vector3(0.7, 1.45, -3.0)
			fov = 48.0
		"two":
			from = Vector3(0.0, 1.15, 4.7)
			at = Vector3(0.0, 0.70, 0.0)
		"jian":
			from = j + Vector3(1.25, 1.52, 1.25)
			at = j + Vector3(0.05, 1.42, 0)
		"jian_back":
			from = j + Vector3(-0.95, 1.42, 1.55)
			at = j + Vector3(0.12, 1.31, 0)
		"jian_close":
			from = j + Vector3(0.95, 1.56, 0.80)
			at = j + Vector3(0.03, 1.53, 0)
			fov = 27.0
		"jian_low":
			from = j + Vector3(1.25, 0.95, 1.35)
			at = j + Vector3(0.05, 0.95, 0)
		"tariq":
			from = q + Vector3(-1.25, 1.52, 1.25)
			at = q + Vector3(-0.05, 1.42, 0)
		"tariq_close":
			from = q + Vector3(-0.95, 1.56, 0.80)
			at = q + Vector3(-0.03, 1.53, 0)
			fov = 27.0
		"tariq_low":
			from = q + Vector3(-1.25, 0.95, 1.35)
			at = q + Vector3(-0.05, 0.95, 0)
		"over_jian":
			from = j + Vector3(-1.05, 1.68, 0.95)
			at = Vector3(q.x, 1.32, 0)
			fov = 36.0
		"crane":
			from = Dockyard.CRANE_CAM + Vector3(-0.85, -1.15, 2.3)
			at = Dockyard.CRANE_CAM + Vector3(0, 0.05, 0)
			fov = 34.0
	# Slow push-in keeps the still shots alive
	from = from.lerp(at, minf(0.10, t * 0.012))
	arena.cam.fov = fov
	arena.cam.look_at_from_position(from, at, Vector3.UP)

# --- presentation -----------------------------------------------------------

func _fade(dt: float) -> void:
	_black.color.a = move_toward(_black.color.a, _black_goal, dt * 1.6)

func _set_scene_ui(on: bool) -> void:
	for b in _bars:
		b.visible = on
	for l in [_name_lbl, _text_lbl, _hint_lbl]:
		l.visible = on
	_name_lbl.text = ""
	_text_lbl.text = ""
	_hint_lbl.text = ""
	_bark_box.visible = false
	arena.hud.visible = not on

func _show_card(title: String, sub: String, note: String) -> void:
	_card.visible = true
	_card_title.text = title
	_card_sub.text = sub
	_card_note.text = note

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_black = _rect(Color(0.005, 0.007, 0.012, 1.0))
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var top := _rect(Color.BLACK)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 62
	var bottom := _rect(Color.BLACK)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -146
	_bars = [top, bottom]
	_name_lbl = _label(17, -134, -108)
	_text_lbl = _label(25, -106, -40)
	_text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_lbl = _label(13, -32, -10)
	_hint_lbl.modulate = Color(0.55, 0.60, 0.68)

	_bark_box = PanelContainer.new()
	_bark_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bark_box.offset_left = 330
	_bark_box.offset_right = -330
	_bark_box.offset_top = -108
	_bark_box.offset_bottom = -62
	_bark_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.05, 0.78)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(9)
	_bark_box.add_theme_stylebox_override("panel", sb)
	_bark_lbl = RichTextLabel.new()
	_bark_lbl.bbcode_enabled = true
	_bark_lbl.fit_content = true
	_bark_lbl.scroll_active = false
	_bark_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bark_lbl.add_theme_font_size_override("normal_font_size", 20)
	_bark_box.add_child(_bark_lbl)
	_bark_box.visible = false
	_root.add_child(_bark_box)

	_card = VBoxContainer.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.add_theme_constant_override("separation", 14)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	_card_title = _card_label(46, Color(0.96, 0.93, 0.86))
	_card_sub = _card_label(22, Color(1.0, 0.80, 0.36))
	_card_note = _card_label(15, Color(0.60, 0.66, 0.74))

func _rect(col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(r)
	return r

func _label(size: int, top: float, bottom: float) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_left = 200
	l.offset_right = -200
	l.offset_top = top
	l.offset_bottom = bottom
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	_root.add_child(l)
	return l

func _card_label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.modulate = col
	_card.add_child(l)
	return l

func _build_props() -> void:
	var rope := TorusMesh.new()
	rope.inner_radius = 0.12
	rope.outer_radius = 0.185
	_rope = yard._mesh(rope, Vector3.ZERO, yard._mat(Color(0.42, 0.35, 0.22), 0.95))
	var env := BoxMesh.new()
	env.size = Vector3(0.17, 0.09, 0.006)
	_envelope = yard._mesh(env, Vector3.ZERO, yard._mat(Color(0.50, 0.45, 0.37), 0.9))
	var ph := BoxMesh.new()
	ph.size = Vector3(0.062, 0.128, 0.009)
	var glass := yard._mat(Color(0.05, 0.06, 0.08), 0.15)
	glass.emission_enabled = true
	glass.emission = Color(0.10, 0.15, 0.22)
	glass.emission_energy_multiplier = 0.6
	_phone = yard._mesh(ph, Vector3.ZERO, glass)
	_envelope.visible = false
	_phone.visible = false

# --- sound (made in code: no recordings are used) -----------------------------

func _sound(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume
	add_child(p)
	return p

static func _wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = samples.size()
	return w

static func _rain_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 3
	var fade := rate / 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var low := 0.0
	for i in raw.size():
		var white := rng.randf_range(-1.0, 1.0)
		low += (white - low) * 0.16
		raw[i] = low * 0.9 + white * 0.10
	# Blend the tail into the start so the loop has no click
	var out := raw.slice(0, n)
	for i in fade:
		var k := float(i) / fade
		out[i] = raw[i] * sqrt(k) + raw[n + i] * sqrt(1.0 - k)
	return _wav(out, rate)

static func _buzz_stream() -> AudioStreamWAV:
	var rate := 22050
	var out := PackedFloat32Array()
	out.resize(rate * 2)
	for i in out.size():
		var t := float(i) / rate
		var on := smoothstep(0.0, 0.02, t) * (1.0 - smoothstep(0.78, 0.80, t))
		out[i] = on * (0.45 * signf(sin(TAU * 148.0 * t)) * 0.4 + 0.30 * sin(TAU * 296.0 * t)) * (0.75 + 0.25 * sin(TAU * 24.0 * t))
	return _wav(out, rate)
