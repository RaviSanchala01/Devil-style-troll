extends Node
## Procedural sound effects through AudioStreamGenerator. No audio files needed.
## Sounds are mixed into a mono sample queue and streamed to the generator each frame.

const RATE := 22050.0
const MAX_QUEUE := 22050 * 4

var muted: bool = false
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _queue: PackedFloat32Array = PackedFloat32Array()
var _read := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.15
	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -6.0
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	muted = not GameManager.sound_on
	GameManager.settings_changed.connect(func() -> void: muted = not GameManager.sound_on)


func set_muted(m: bool) -> void:
	muted = m
	GameManager.set_sound(not m)


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var avail := _playback.get_frames_available()
	if avail <= 0:
		return
	var remaining := _queue.size() - _read
	var n: int = min(avail, remaining)
	if n > 0:
		var frames := PackedVector2Array()
		frames.resize(n)
		for i in n:
			var s: float = clamp(_queue[_read + i], -1.0, 1.0)
			frames[i] = Vector2(s, s)
		_playback.push_buffer(frames)
		_read += n
	if _read >= _queue.size() and _queue.size() > 0:
		_queue = PackedFloat32Array()
		_read = 0
	# keep the generator fed with a little silence so it never underruns loudly
	var left := _playback.get_frames_available()
	if left > 0 and n == 0:
		var silence := PackedVector2Array()
		silence.resize(min(left, 256))
		_playback.push_buffer(silence)


## Mixes a generated sample array into the queue starting `delay` seconds from now.
func _mix(samples: PackedFloat32Array, delay: float = 0.0) -> void:
	if muted:
		return
	var start := _read + int(delay * RATE)
	var need := start + samples.size()
	if need - _read > MAX_QUEUE:
		return
	if _queue.size() < need:
		var old := _queue.size()
		_queue.resize(need)
		for i in range(old, need):
			_queue[i] = 0.0
	for i in samples.size():
		_queue[start + i] += samples[i]


static func _osc(wave: String, phase: float) -> float:
	match wave:
		"square":
			return 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
		"saw":
			return fmod(phase, 1.0) * 2.0 - 1.0
		"tri":
			var p := fmod(phase, 1.0)
			return 4.0 * p - 1.0 if p < 0.5 else 3.0 - 4.0 * p
		_:
			return sin(phase * TAU)


## Tone with a linear pitch slide and an attack/decay envelope.
func _tone(freq_from: float, freq_to: float, dur: float, vol: float = 0.35, wave: String = "sine", attack: float = 0.005) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f: float = lerp(freq_from, freq_to, t)
		phase += f / RATE
		var env: float = min(1.0, (float(i) / RATE) / attack) * pow(1.0 - t, 1.6)
		out[i] = _osc(wave, phase) * vol * env
	return out


# --- Public sound effects ---------------------------------------------------
func play_tap() -> void:
	_mix(_tone(900.0, 1300.0, 0.06, 0.25, "sine"))


func play_select() -> void:
	_mix(_tone(620.0, 880.0, 0.09, 0.28, "tri"))


func play_coin() -> void:
	_mix(_tone(988.0, 988.0, 0.07, 0.22, "square"))
	_mix(_tone(1319.0, 1319.0, 0.16, 0.22, "square"), 0.07)


func play_whoosh() -> void:
	_mix(_tone(400.0, 120.0, 0.25, 0.18, "tri"))


func play_victory() -> void:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for i in notes.size():
		_mix(_tone(notes[i], notes[i], 0.16, 0.26, "square"), i * 0.12)
	_mix(_tone(1046.5, 1046.5, 0.55, 0.24, "square"), 0.5)
	_mix(_tone(1318.5, 1318.5, 0.55, 0.16, "tri"), 0.5)
	_mix(_tone(1568.0, 1568.0, 0.6, 0.14, "sine"), 0.5)


func play_star(index: int) -> void:
	var f := 880.0 * pow(1.26, index)
	_mix(_tone(f, f * 1.5, 0.18, 0.25, "tri"))


func play_fail() -> void:
	_mix(_tone(180.0, 110.0, 0.55, 0.3, "square"))
	_mix(_tone(186.0, 112.0, 0.55, 0.2, "saw"))


func play_error() -> void:
	_mix(_tone(240.0, 200.0, 0.14, 0.25, "square"))


func play_unlock() -> void:
	_mix(_tone(660.0, 1320.0, 0.25, 0.25, "tri"))
	_mix(_tone(990.0, 1980.0, 0.25, 0.15, "sine"), 0.08)


# --- Trick Door sounds (rate-limited) ---------------------------------------
var _last_sfx := {}


func _limit(kind: String, gap: float) -> bool:
	var t := Time.get_ticks_msec() / 1000.0
	if t - float(_last_sfx.get(kind, -10.0)) < gap:
		return false
	_last_sfx[kind] = t
	return true


func play_jump() -> void:
	if _limit("jump", 0.05):
		_mix(_tone(320.0, 620.0, 0.11, 0.2, "square"))


func play_land() -> void:
	if _limit("land", 0.08):
		_mix(_tone(160.0, 90.0, 0.05, 0.16, "tri"))


func play_die() -> void:
	_mix(_tone(520.0, 70.0, 0.35, 0.3, "saw"))
	_mix(_tone(90.0, 40.0, 0.3, 0.25, "square"), 0.02)


func play_trap() -> void:
	if _limit("trap", 0.15):
		_mix(_tone(180.0, 120.0, 0.12, 0.18, "square"))


func play_spring() -> void:
	_mix(_tone(300.0, 1200.0, 0.18, 0.22, "tri"))


func play_door() -> void:
	_mix(_tone(660.0, 660.0, 0.08, 0.22, "square"))
	_mix(_tone(880.0, 880.0, 0.08, 0.22, "square"), 0.08)
	_mix(_tone(1320.0, 1320.0, 0.2, 0.22, "square"), 0.16)


func play_door_run() -> void:
	if _limit("door_run", 0.3):
		_mix(_tone(900.0, 300.0, 0.25, 0.16, "tri"))
		_mix(_tone(700.0, 1100.0, 0.12, 0.12, "square"), 0.25)
