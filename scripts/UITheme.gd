class_name UITheme
extends RefCounted
## Shared colours and StyleBoxFlat factories (tactile "3D" buttons on a dark neon theme).

const NIGHT := Color("#1E1426")
const NIGHT_2 := Color("#140D1A")
const NEON := Color("#FF8A3D")
const CYAN := Color("#22D3EE")
const PINK := Color("#FF4D6D")

const CREAM := Color("#2A1E33")   # card / panel (dark plum)
const CREAM_EDGE := Color("#4E3760")
const SKY := Color("#4FC3F7")
const SKY_DARK := Color("#0288D1")
const SKY_TOP := Color("#7ED0F5")
const ASPHALT := Color("#37474F")
const ASPHALT_DARK := Color("#263238")
const GREEN := Color("#22C98E")
const GREEN_DARK := Color("#14855E")
const GOLD := Color("#FFC93C")
const GOLD_DARK := Color("#C98A0B")
const ORANGE := Color("#FFA726")
const ORANGE_DARK := Color("#D35400")
const PURPLE := Color("#A43BFF")
const PURPLE_DARK := Color("#6A1FB0")
const BLUE := Color("#4C5BF5")
const BLUE_DARK := Color("#2D37B0")
const RED := Color("#E74C3C")
const RED_DARK := Color("#A93226")
const BROWN := Color("#8D6E63")
const BROWN_DARK := Color("#5D4037")
const DOCK := Color("#F0B27A")
const DOCK_EDGE := Color("#B9773F")
const INK := Color("#EEF1FF")
const INK_SOFT := Color("#C9B6D6")
const GREY := Color("#5A4A66")
const GREY_DARK := Color("#3A2E44")

const RADIUS := 24
const DEPTH := 6


static func box(bg: Color, edge: Color = Color(0, 0, 0, 0), radius: int = RADIUS, depth: int = DEPTH, border: int = 0, pad: int = 20) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge if edge.a > 0.0 else bg.darkened(0.3)
	sb.set_corner_radius_all(radius)
	sb.border_width_left = border
	sb.border_width_right = border
	sb.border_width_top = border
	sb.border_width_bottom = depth
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	sb.anti_aliasing = true
	return sb


static func card_box(bg: Color = CREAM, edge: Color = CREAM_EDGE, pad: int = 28) -> StyleBoxFlat:
	var sb := box(bg, edge, RADIUS, DEPTH, 3, pad)
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0, 0, 0, 0.18)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 5)
	return sb


static func card(bg: Color = CREAM, edge: Color = CREAM_EDGE, pad: int = 28) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", card_box(bg, edge, pad))
	return p


static func label(text: String, size: int = 36, color: Color = INK, outline: Color = Color(0, 0, 0, 0), align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline.a > 0.0:
		l.add_theme_color_override("font_outline_color", outline)
		l.add_theme_constant_override("outline_size", max(4, size / 7))
	return l


static func rich(bbcode: String, size: int = 34, color: Color = INK, center: bool = false) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_font_size_override("italics_font_size", size)
	r.add_theme_color_override("default_color", color)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = ("[center]%s[/center]" % bbcode) if center else bbcode
	return r


static func style_button(b: Button, bg: Color, edge: Color, font_size: int = 44) -> void:
	var normal := box(bg, edge, RADIUS, DEPTH, 0, 24)
	var hover := box(bg.lightened(0.07), edge, RADIUS, DEPTH, 0, 24)
	var pressed := box(bg.darkened(0.06), edge, RADIUS, 2, 0, 24)
	pressed.content_margin_top += 4
	var disabled := box(GREY, GREY_DARK, RADIUS, DEPTH, 0, 24)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.8))
	b.add_theme_color_override("font_outline_color", edge.darkened(0.1))
	b.add_theme_constant_override("outline_size", max(4, font_size / 6))
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	if not b.has_meta("bq_bounce"):
		b.set_meta("bq_bounce", true)
		b.button_down.connect(func() -> void: UITheme.bounce(b))


## Primary action button (GO, PLAY NOW, START, NEXT LEVEL): vivid green + bounce.
static func primary_button(text: String, font_size: int = 52, min_h: int = 120) -> Button:
	return make_button(text, GREEN, GREEN_DARK, font_size, min_h)


static func make_button(text: String, bg: Color, edge: Color, font_size: int = 40, min_h: int = 100) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	style_button(b, bg, edge, font_size)
	return b


## Square icon button (Back, Hint, Restart, Settings).
static func icon_button(kind: String, bg: Color, edge: Color, side: int = 112) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	style_button(b, bg, edge, 30)
	var ic := IconRect.new()
	ic.kind = kind
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.offset_left = side * 0.2
	ic.offset_top = side * 0.16
	ic.offset_right = -side * 0.2
	ic.offset_bottom = -side * 0.24
	b.add_child(ic)
	return b


## Dock-style button: icon on top, caption below.
static func dock_button(kind: String, caption: String, bg: Color, edge: Color, side: int = 150) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 4)
	var b := icon_button(kind, bg, edge, side)
	b.name = "Btn"
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	v.add_child(label(caption, 34, Color.WHITE, edge.darkened(0.2), HORIZONTAL_ALIGNMENT_CENTER))
	return v


## Rounded pill with optional icon (currency, IQ, level title).
static func pill(text: String, bg: Color, edge: Color, icon_kind: String = "", font_size: int = 36) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(bg, edge, 40, 5, 3, 16)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(h)
	if icon_kind != "":
		var ic := IconRect.new()
		ic.kind = icon_kind
		ic.custom_minimum_size = Vector2(font_size * 1.5, font_size * 1.5)
		h.add_child(ic)
	var l := label(text, font_size, Color.WHITE, edge.darkened(0.15))
	l.name = "Text"
	h.add_child(l)
	return p


static func set_pill_text(p: PanelContainer, text: String) -> void:
	var l := p.find_child("Text", true, false) as Label
	if l:
		l.text = text


static func progress_bar(fill: Color = GREEN, bg: Color = BROWN, h: int = 48) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.custom_minimum_size = Vector2(0, h)
	pb.show_percentage = false
	var back := box(bg, bg.darkened(0.25), int(h / 2.0), 0, 0, 0)
	back.content_margin_top = 0
	back.content_margin_bottom = 0
	var f := box(fill, fill.darkened(0.25), int(h / 2.0), 4, 0, 0)
	f.content_margin_top = 0
	f.content_margin_bottom = 0
	pb.add_theme_stylebox_override("background", back)
	pb.add_theme_stylebox_override("fill", f)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return pb


static func bounce(node: Control) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	node.pivot_offset = node.size / 2.0
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector2(0.94, 0.94), 0.06).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(node, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var audio := node.get_node_or_null("/root/AudioSynth")
	if audio:
		audio.play_tap()


static func pop_in(node: Control, delay: float = 0.0) -> void:
	node.pivot_offset = node.size / 2.0
	node.scale = Vector2(0.85, 0.85)
	node.modulate.a = 0.0
	var tw := node.create_tween().set_parallel(true)
	tw.tween_property(node, "scale", Vector2.ONE, 0.28).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "modulate:a", 1.0, 0.18).set_delay(delay)


static func spacer(h: int = 0, w: int = 0, expand: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func format_int(n: int) -> String:
	var s := str(abs(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


static var _title_font: Font


## Chunky comic font (Lilita One, OFL) for the logo, PLAY and big titles.
static func title_font() -> Font:
	if _title_font == null:
		_title_font = load("res://assets/fonts/LilitaOne-Regular.ttf")
	return _title_font
