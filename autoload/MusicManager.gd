extends Node
## Seamless background music (autoload). Lives for the whole app, so deaths, respawns and
## screen changes never restart or stutter it.
##
## The track is generated, not a file: a playful "sneaky" loop at 120 BPM in A minor
## (staccato marimba melody, walking bass, soft hats and finger snaps, 8 bars = 16 s).
## It is rendered ONCE on a worker thread into a looping AudioStreamWAV; note tails wrap around
## the end of the buffer, so the loop point is inaudible. Plays on its own "Music" bus.

signal changed(on: bool)

const RATE := 22050
const BPM := 120.0
const BARS := 8
const VOLUME_DB := -9.0

## 8 eighth notes per bar (MIDI numbers, -1 = rest). Ends in a chromatic creep back to A.
const MELODY := [
	[69, -1, 72, 74, 76, -1, 74, -1],
	[72, -1, 69, -1, 67, 68, 69, -1],
	[74, -1, 77, 76, 74, -1, 69, -1],
	[68, -1, 71, -1, 74, 73, 71, -1],
	[69, -1, 72, 74, 76, -1, 79, -1],
	[77, -1, 76, -1, 72, -1, 69, -1],
	[74, 72, 74, -1, 77, -1, 76, -1],
	[76, -1, 75, 74, 73, 72, 71, 68],
]
const BASS_ROOTS := [45, 45, 38, 40, 45, 41, 38, 40]   # Am Am Dm E Am F Dm E
const BASS_STEPS := [0, 7, 12, 7]

var player: AudioStreamPlayer
var stream: AudioStreamWAV
var _bars := []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	player = AudioStreamPlayer.new()
	player.bus = "Music"
	player.volume_db = VOLUME_DB
	add_child(player)
	if OS.get_cmdline_user_args().has("--selftest") and DisplayServer.get_name() == "headless":
		return   # the self-test renders the track itself; no audio device in CI
	WorkerThreadPool.add_task(func() -> void:
		var data := render()
		_on_rendered.call_deferred(data))


func _ensure_bus() -> void:
	if AudioServer.get_bus_index("Music") >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, "Music")
	AudioServer.set_bus_send(idx, "Master")


func _on_rendered(data: PackedByteArray) -> void:
	stream = make_stream(data)
	player.stream = stream
	if GameManager.music_on:
		player.play()


## Safety pad after the loop end. Phones mix at 44.1/48 kHz, so the 22 kHz loop is resampled
## and the mixer reads a few samples AHEAD of the play position. With loop_end on the very
## last sample it read past the buffer at the wrap and crashed the game (SIGSEGV in the
## AudioTrack thread, 1.0.0-1.0.4). The pad repeats the loop's first frames, so the wrap
## sounds identical and the look-ahead always lands inside the buffer.
const PAD_FRAMES := 256


static func make_stream(data: PackedByteArray) -> AudioStreamWAV:
	var frames := data.size() / 2
	var padded := data.duplicate()
	padded.append_array(data.slice(0, mini(PAD_FRAMES * 2, data.size())))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = padded
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = frames
	return s


func is_on() -> bool:
	return GameManager.music_on


## Turns music on/off (saved). Returns the new state.
func toggle() -> bool:
	set_on(not GameManager.music_on)
	return GameManager.music_on


func set_on(on: bool) -> void:
	GameManager.music_on = on
	GameManager.save_game()
	if player.stream:
		if on:
			if not player.playing:
				player.play()
			player.stream_paused = false
		else:
			player.stream_paused = true
	changed.emit(on)


## A ♪ button for any HUD. Keeps its icon in sync with the setting.
func make_toggle(side: int = 80) -> Button:
	var b := UITheme.icon_button("music" if GameManager.music_on else "music_off", UITheme.GREY, UITheme.GREY_DARK, side)
	b.name = "MusicToggle"
	var ic := b.get_child(0) as IconRect
	b.pressed.connect(func() -> void:
		toggle()
		AudioSynth.play_tap())
	var cb := func(on: bool) -> void:
		if is_instance_valid(ic):
			ic.kind = "music" if on else "music_off"
			ic.queue_redraw()
	changed.connect(cb)
	b.tree_exiting.connect(func() -> void:
		if changed.is_connected(cb):
			changed.disconnect(cb))
	return b


# --- The track ---------------------------------------------------------------------
static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Renders the whole loop as 16-bit mono PCM. Pure function: safe on a worker thread.
static func render() -> PackedByteArray:
	var beat := 60.0 / BPM
	var n := int(round(BARS * 4 * beat * RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	for bar in BARS:
		var t0 := bar * 4 * beat
		# walking staccato bass (quarter notes)
		for q in 4:
			var f := _hz(float(BASS_ROOTS[bar] + BASS_STEPS[q]))
			_note(buf, n, t0 + q * beat, f, 0.24, "bass", 0.34)
		# marimba melody (swung eighths)
		var mel: Array = MELODY[bar]
		for e in 8:
			var m: int = mel[e]
			if m < 0:
				continue
			var swing := 0.06 if e % 2 == 1 else 0.0
			_note(buf, n, t0 + e * beat / 2.0 + swing, _hz(float(m)), 0.55, "marimba", 0.26 if e % 2 == 0 else 0.2)
		# soft hats on the off-beats, snaps on 2 and 4
		for e in 8:
			if e % 2 == 1:
				_noise(buf, n, t0 + e * beat / 2.0 + 0.06, 0.045, 70.0, 0.05, rng)
		for q in [1, 3]:
			_noise(buf, n, t0 + q * beat, 0.09, 32.0, 0.11, rng)
	var peak := 0.001
	for v in buf:
		peak = maxf(peak, absf(v))
	var gain := 0.85 / peak
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		out.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))
	return out


## Adds a pitched note; tails past the end wrap to the start (seamless loop).
static func _note(buf: PackedFloat32Array, n: int, start: float, f: float, dur: float, kind: String, vol: float) -> void:
	var s0 := int(start * RATE)
	var len := int(dur * RATE)
	var w := TAU * f / RATE
	for i in len:
		var t := float(i) / RATE
		var v := 0.0
		if kind == "marimba":
			var env := exp(-t * 7.5) * minf(1.0, t / 0.003)
			v = (sin(w * i) + 0.1 * sin(2.0 * w * i) + 0.25 * sin(4.0 * w * i) * exp(-t * 28.0)) * env
		else:
			var env := exp(-t * 9.0) * minf(1.0, t / 0.004)
			v = (sin(w * i) + 0.3 * sin(3.0 * w * i) + 0.12 * sin(2.0 * w * i)) * env
		var idx := (s0 + i) % n
		buf[idx] += v * vol


static func _noise(buf: PackedFloat32Array, n: int, start: float, dur: float, decay: float, vol: float, rng: RandomNumberGenerator) -> void:
	var s0 := int(start * RATE)
	var len := int(dur * RATE)
	var last := 0.0
	for i in len:
		var t := float(i) / RATE
		var raw := rng.randf_range(-1.0, 1.0)
		var hp := raw - last   # crude high-pass so it sounds like a hat/snap, not a thump
		last = raw
		buf[(s0 + i) % n] += hp * exp(-t * decay) * vol
