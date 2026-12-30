extends Node
## Procedural Retro Arcade Audio + Chiptune BGM Synthesizer & Mobile Haptics (Autoload: AudioManager)
## Uses Godot 4 AudioStreamGenerator — zero external audio assets required!

var sfx_enabled: bool = true
var bgm_enabled: bool = true
var haptics_enabled: bool = true
var bgm_mode: String = "lobby" # "lobby" | "battle" | "boss" | "off"

const SAMPLE_RATE := 22050.0
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

var _bgm_player: AudioStreamPlayer
var _bgm_pb: AudioStreamGeneratorPlayback
var _bgm_phase_lead: float = 0.0
var _bgm_phase_bass: float = 0.0
var _bgm_step_samples: int = 0
var _bgm_step_idx: int = 0

# Musical frequencies (Hz) for catchy 16-step arcade loops
const TRACKS := {
	"lobby": {
		"bpm": 116.0,
		"lead": [523.25, 0.0, 659.25, 783.99, 659.25, 0.0, 587.33, 523.25, 440.0, 0.0, 523.25, 659.25, 587.33, 0.0, 392.0, 0.0],
		"bass": [130.81, 130.81, 196.0, 196.0, 174.61, 174.61, 146.83, 146.83, 110.0, 110.0, 164.81, 164.81, 146.83, 146.83, 196.0, 196.0]
	},
	"battle": {
		"bpm": 146.0,
		"lead": [440.0, 523.25, 659.25, 523.25, 587.33, 659.25, 783.99, 659.25, 880.0, 0.0, 783.99, 659.25, 587.33, 523.25, 659.25, 0.0],
		"bass": [110.0, 110.0, 220.0, 110.0, 146.83, 146.83, 293.66, 146.83, 130.81, 130.81, 261.63, 130.81, 164.81, 164.81, 196.0, 164.81]
	},
	"boss": {
		"bpm": 168.0,
		"lead": [440.0, 466.16, 440.0, 392.0, 440.0, 523.25, 587.33, 523.25, 659.25, 587.33, 523.25, 466.16, 440.0, 392.0, 329.63, 0.0],
		"bass": [110.0, 110.0, 116.54, 110.0, 110.0, 110.0, 130.81, 110.0, 146.83, 146.83, 130.81, 116.54, 110.0, 98.0, 82.41, 98.0]
	}
}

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

	_bgm_player = AudioStreamPlayer.new()
	var bgen := AudioStreamGenerator.new()
	bgen.mix_rate = SAMPLE_RATE
	bgen.buffer_length = 0.18
	_bgm_player.stream = bgen
	_bgm_player.volume_db = -16.0
	add_child(_bgm_player)
	_bgm_player.play()
	_bgm_pb = _bgm_player.get_stream_playback() as AudioStreamGeneratorPlayback

func set_bgm_mode(mode: String) -> void:
	if bgm_mode == mode:
		return
	bgm_mode = mode
	_bgm_step_idx = 0
	_bgm_step_samples = 0

func _process(_delta: float) -> void:
	if _bgm_pb == null:
		return
	if not bgm_enabled or bgm_mode == "off" or not TRACKS.has(bgm_mode):
		return
	var avail := _bgm_pb.get_frames_available()
	if avail <= 0:
		return
	var tr: Dictionary = TRACKS[bgm_mode]
	var lead_arr: Array = tr["lead"]
	var bass_arr: Array = tr["bass"]
	var sp_step := int(SAMPLE_RATE * (60.0 / float(tr["bpm"]) / 2.0)) # 8th-note steps

	var to_fill := mini(avail, 1024)
	for _i in range(to_fill):
		if _bgm_step_samples >= sp_step:
			_bgm_step_samples = 0
			_bgm_step_idx = (_bgm_step_idx + 1) % lead_arr.size()
		var t_step := float(_bgm_step_samples) / float(maxi(1, sp_step))
		var env_lead := maxf(0.0, 1.0 - t_step * 1.15)
		var env_bass := maxf(0.0, 1.0 - t_step * 0.85)
		var lf: float = float(lead_arr[_bgm_step_idx])
		var bf: float = float(bass_arr[_bgm_step_idx])

		var s_lead := 0.0
		if lf > 0.0:
			_bgm_phase_lead = fmod(_bgm_phase_lead + lf / SAMPLE_RATE, 1.0)
			# Pulse 25% retro arcade lead
			s_lead = (0.75 if _bgm_phase_lead < 0.25 else -0.25) * env_lead * 0.22
		var s_bass := 0.0
		if bf > 0.0:
			_bgm_phase_bass = fmod(_bgm_phase_bass + bf / SAMPLE_RATE, 1.0)
			# Warm triangle bass
			s_bass = (4.0 * absf(_bgm_phase_bass - 0.5) - 1.0) * env_bass * 0.28

		var out := clampf(s_lead + s_bass, -0.85, 0.85)
		_bgm_pb.push_frame(Vector2(out, out))
		_bgm_step_samples += 1

func haptic(duration_ms: int = 25) -> void:
	if not haptics_enabled:
		return
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(duration_ms)

func play_tone(freq: float, dur: float = 0.055, wave: String = "triangle", vol: float = 0.32) -> void:
	if not sfx_enabled or _players.is_empty():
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
