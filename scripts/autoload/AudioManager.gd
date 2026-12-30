extends Node
## Procedural Retro Arcade Audio Synthesizer & Mobile Haptics (Autoload: AudioManager)
## Uses Godot 4 AudioStreamGenerator — zero external audio assets required!

var muted: bool = false
var haptics_enabled: bool = true

const SAMPLE_RATE := 22050.0
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

func _ready() -> void:
	for _i in range(6):
		var p := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = SAMPLE_RATE
		gen.buffer_length = 0.25
		p.stream = gen
		p.volume_db = -10.0
		add_child(p)
		_players.append(p)

func haptic(duration_ms: int = 25) -> void:
	if not haptics_enabled:
		return
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(duration_ms)

func play_tone(freq: float, dur: float = 0.055, wave: String = "triangle", vol: float = 0.32) -> void:
	if muted or _players.is_empty():
		return
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	if not p.playing:
		p.play()
	var pb := p.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var frames := mini(pb.get_frames_available(), int(SAMPLE_RATE * dur))
	var phase := 0.0
	var inc := freq / SAMPLE_RATE
	for i in range(frames):
		var env := 1.0 - (float(i) / float(maxi(1, frames)))
		var sample := 0.0
		if wave == "square":
			sample = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
		elif wave == "saw":
			sample = 2.0 * fmod(phase, 1.0) - 1.0
		else:
			sample = 4.0 * absf(fmod(phase, 1.0) - 0.5) - 1.0
		var v := sample * vol * env
		pb.push_frame(Vector2(v, v))
		phase += inc

func play_sfx(event_name: String) -> void:
	match event_name:
		"tick":
			play_tone(420.0 + randf_range(-30.0, 90.0), 0.025, "square", 0.22)
		"coin":
			play_tone(987.0, 0.05, "triangle", 0.35)
			haptic(15)
		"summon":
			play_tone(587.0, 0.07, "triangle", 0.34)
			haptic(20)
		"hit":
			play_tone(155.0, 0.06, "saw", 0.30)
		"ult":
			play_tone(880.0, 0.11, "saw", 0.35)
			haptic(45)
		"hero_ult":
			play_tone(1046.0, 0.16, "saw", 0.42)
			haptic(80)
		"jackpot":
			play_tone(1318.0, 0.14, "square", 0.36)
			haptic(60)
		"fail":
			play_tone(210.0, 0.12, "saw", 0.34)
			haptic(50)
