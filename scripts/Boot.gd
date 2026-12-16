extends Control
## Boot / loading screen (the project's main scene). Replaces the Godot splash entirely:
## Project Settings → Application → Boot Splash shows only our dark #1D1E2C colour (no image),
## then this scene drops the Trick Door logo in with a screen shake, shows a loading bar,
## loads Main.tscn on a background thread and fades into it after ~1.2 s.

const MAIN := "res://scenes/Main.tscn"
const BG := Color("#1D1E2C")
const MIN_TIME := 1.2

var _t := 0.0
var _logo: TextureRect
var _stage: Control
var _bar_fill := 0.0
var _shake := 0.0
var _dots: Array = []
var _leaving := false
var _label: Label
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var args := OS.get_cmdline_user_args()
	if args.has("--selftest") and not _has_prefix(args, "--bootshot="):
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	_font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	ResourceLoader.load_threaded_request(MAIN)
	for i in 46:
		_dots.append({"p": Vector2(randf(), randf()), "s": randf_range(2.0, 6.0), "v": randf_range(0.02, 0.07), "a": randf_range(0.08, 0.3)})
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_logo = TextureRect.new()
	_logo.texture = load("res://assets/brand/logo_640.png")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_stage.add_child(_logo)
	_label = Label.new()
	_label.add_theme_font_override("font", _font)
	_label.add_theme_font_size_override("font_size", 34)
	_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_child(_label)
	_layout()
	resized.connect(_layout)
	# the drop: fall from above, slam, shake
	var target := _logo.position
	_logo.position.y = -_logo.size.y - 40.0
	_logo.rotation = -0.12
	_logo.pivot_offset = _logo.size / 2.0
	var tw := create_tween()
	tw.tween_interval(0.12)
	tw.tween_property(_logo, "position", target, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_logo, "rotation", 0.0, 0.32)
	tw.tween_callback(func() -> void:
		_shake = 1.0
		_logo.scale = Vector2(1.12, 0.86)
		AudioSynth.play_land())
	tw.tween_property(_logo, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for a in args:
		if a.begins_with("--bootshot="):
			get_tree().create_timer(0.95).timeout.connect(func() -> void: _shot(a.substr(11)))


func _has_prefix(args: PackedStringArray, p: String) -> bool:
	for a in args:
		if a.begins_with(p):
			return true
	return false


func _layout() -> void:
	if _logo == null:
		return
	var side := minf(size.y * 0.56, size.x * 0.5)
	_logo.size = Vector2(side, side)
	_logo.pivot_offset = _logo.size / 2.0
	_logo.position = Vector2((size.x - side) / 2.0, size.y * 0.42 - side / 2.0)
	_label.size = Vector2(600, 50)
	_label.position = Vector2((size.x - 600) / 2.0, size.y * 0.42 + side / 2.0 + 64)


func _process(delta: float) -> void:
	_t += delta
	_shake = maxf(0.0, _shake - delta * 4.0)
	if _stage:
		_stage.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 18.0 * _shake * _shake
	for d in _dots:
		d["p"] = Vector2(d["p"].x + sin(_t + d["s"]) * 0.0006, fposmod(d["p"].y - d["v"] * delta, 1.0))
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(MAIN, progress) if not _leaving else ResourceLoader.THREAD_LOAD_LOADED
	var real: float = 1.0 if status == ResourceLoader.THREAD_LOAD_LOADED else (float(progress[0]) if progress.size() > 0 else 0.0)
	_bar_fill = minf(minf(real, _t / MIN_TIME), _bar_fill + delta * 2.5)
	if _label:
		_label.text = "LOADING" + ".".repeat(int(_t * 3.0) % 4)
	queue_redraw()
	if not _leaving and status == ResourceLoader.THREAD_LOAD_LOADED and _t >= MIN_TIME and not _has_prefix(OS.get_cmdline_user_args(), "--bootshot="):
		_leave()
	elif status == ResourceLoader.THREAD_LOAD_FAILED and not _leaving:
		_leaving = true
		get_tree().change_scene_to_file(MAIN)


func _leave() -> void:
	_leaving = true
	var scene: PackedScene = ResourceLoader.load_threaded_get(MAIN)
	var tw := create_tween()
	tw.tween_property(self, "modulate", Color(0, 0, 0, 1), 0.25)
	tw.tween_callback(func() -> void: get_tree().change_scene_to_packed(scene))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	for d in _dots:
		draw_circle(Vector2(d["p"].x * size.x, d["p"].y * size.y), d["s"], Color(1, 0.75, 0.45, d["a"]))
	if _logo == null:
		return
	# soft glow behind the logo
	var c := _logo.position + _logo.size / 2.0 + (_stage.position if _stage else Vector2.ZERO)
	for i in 6:
		draw_circle(c, _logo.size.x * (0.55 + i * 0.05), Color(0.97, 0.63, 0.36, 0.035))
	# loading bar
	var w := 420.0
	var h := 18.0
	var r := Rect2(Vector2((size.x - w) / 2.0, _label.position.y - 34), Vector2(w, h))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.12)
	sb.set_corner_radius_all(9)
	draw_style_box(sb, r)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#FFD54F")
	fill.set_corner_radius_all(9)
	if _bar_fill > 0.02:
		draw_style_box(fill, Rect2(r.position, Vector2(maxf(h, w * _bar_fill), h)))
	draw_string(get_theme_default_font(), Vector2(0, size.y - 34), "SNUG PUZZLE STUDIO", HORIZONTAL_ALIGNMENT_CENTER, size.x, 24, Color(1, 1, 1, 0.35))


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()
