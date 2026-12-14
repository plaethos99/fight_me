extends Node
## Synthesised sound effects, like the web game's WebAudio SFX: noise bursts and tone sweeps,
## rendered once into AudioStreamWAV buffers at start-up. Also the crowd loop and announcer (TTS).

const RATE := 22050
var streams := {}
var players: Array[AudioStreamPlayer] = []
var next := 0
var crowd: AudioStreamPlayer
var crowd_level := 0.0
var voice_id := ""

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	streams.hit_l = _render(.35, func(t, n): return _tone(t, 150, 40, .7, .22) + _noise_bp(n, t, .55, .08) + _noise_lp(n, t, .4, .12))
	streams.hit_h = _render(.5, func(t, n): return _tone(t, 150, 40, 1.0, .3) + _noise_bp(n, t, .8, .12) + _noise_lp(n, t, .5, .12) + _tone(t, 90, 30, .5, .35))
	streams.block = _render(.15, func(t, n): return _noise_hp(n, t, .35, .05) + _sq(t, 900, 600, .06, .05) + _tone(t, 220, 120, .3, .08))
	streams.whoosh = _render(.25, func(t, n): return _noise_bp(n, t, .3, .2) * (1.0 - absf(t / .2 - .5)))
	streams.slam = _render(.6, func(t, n): return _tone(t, 90, 25, 1.1, .5) + _noise_lp(n, t, .8, .35) + _noise_bp(n, t, .25, .1))
	streams.grab = _render(.12, func(t, n): return _noise_bp(n, t, .3, .08))
	streams.bell = _render(2.3, func(t, n): return (sin(TAU * 880 * t) + .5 * sin(TAU * 1333 * t) + .3 * sin(TAU * 2210 * t) + .15 * sin(TAU * 3100 * t)) * .3 * _env(t, .003, 2.2))
	streams.special = _render(.9, func(t, n): return _saw(t, 110, 880, .3, .6) + (_noise_bp(n, t - .45, .4, .45) if t > .45 else 0.0))
	streams.select = _render(.08, func(t, n): return _sq(t, 660, 660, .08, .06))
	streams.confirm = _render(.25, func(t, n): return _sq(t, 520, 1040, .1, .16) + (_tone(t - .06, 1040, 1040, .12, .2) if t > .06 else 0.0))
	var loop := _render(2.0, func(t, n): return n * .5, false)
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = int(RATE * 2.0)
	streams.crowd = loop
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	crowd = AudioStreamPlayer.new()
	crowd.stream = streams.crowd
	crowd.volume_db = -26
	add_child(crowd)
	crowd.play()
	if ProjectSettings.get_setting("audio/general/text_to_speech", false):
		var vs := DisplayServer.tts_get_voices_for_language("en")
		if vs.size() > 0:
			voice_id = vs[0]

# ---- synthesis helpers (t in seconds, n = white noise sample)
var _lp := 0.0
var _lp2 := 0.0
func _env(t: float, a: float, dec: float) -> float:
	if t < 0: return 0.0
	if t < a: return t / a
	return exp(-(t - a) / dec * 5.0)
func _tone(t: float, f0: float, f1: float, peak: float, dec: float) -> float:
	if t < 0: return 0.0
	var k := log(maxf(20, f1) / f0) / dec
	var ph := f0 * (exp(k * minf(t, dec)) - 1.0) / k if absf(k) > 1e-4 else f0 * t
	return sin(TAU * ph) * peak * _env(t, .004, dec)
func _sq(t: float, f0: float, f1: float, peak: float, dec: float) -> float:
	return signf(_tone(t, f0, f1, 1, dec)) * peak * _env(t, .004, dec)
func _saw(t: float, f0: float, f1: float, peak: float, dec: float) -> float:
	var f := f0 * pow(f1 / f0, clampf(t / .5, 0, 1))
	return (fposmod(f * t, 1.0) * 2.0 - 1.0) * peak * _env(t, .05, dec)
func _noise_lp(n: float, t: float, peak: float, dec: float) -> float:
	_lp += (n - _lp) * .08
	return _lp * 3.0 * peak * _env(t, .003, dec)
func _noise_bp(n: float, t: float, peak: float, dec: float) -> float:
	_lp2 += (n - _lp2) * .35
	return (n - _lp2) * 1.2 * peak * _env(t, .003, dec)
func _noise_hp(n: float, t: float, peak: float, dec: float) -> float:
	return n * peak * _env(t, .002, dec)

func _render(len_s: float, fn: Callable, clip := true) -> AudioStreamWAV:
	var count := int(RATE * len_s)
	var data := PackedByteArray()
	data.resize(count * 2)
	_lp = 0
	_lp2 = 0
	var x1 := 0.0
	for i in count:
		var t := float(i) / RATE
		var n := randf() * 2.0 - 1.0
		if not clip:
			x1 += (n - x1) * .2       # crowd: low rumble
			n = x1
		var v: float = clampf(fn.call(t, n), -1, 1)
		data.encode_s16(i * 2, int(v * 32000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s

func play(name: String, power := 1.0) -> void:
	var key := name
	if name == "hit":
		key = "hit_h" if power > .8 else "hit_l"
	if not streams.has(key):
		return
	var p := players[next]
	next = (next + 1) % players.size()
	p.stream = streams[key]
	p.pitch_scale = randf_range(.92, 1.08) if name in ["hit", "whoosh", "block"] else 1.0
	p.volume_db = linear_to_db(clampf(power, .3, 1.4)) - 4.0
	p.play()

func cheer(a := 1.0) -> void:
	crowd_level = maxf(crowd_level, a)

func _process(delta: float) -> void:
	crowd_level = maxf(0, crowd_level - delta * .6)
	crowd.volume_db = linear_to_db(.05 + .3 * crowd_level)

func say(txt: String) -> void:
	if voice_id != "":
		DisplayServer.tts_stop()
		DisplayServer.tts_speak(txt, voice_id, 80, .6, 0.92)
