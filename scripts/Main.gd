extends Control
## Root controller: backdrop, top HUD, bottom navigation, screen switching, modals, toasts,
## and the simulated ad / purchase / review screens used by the Studio kit.

const SCREENS := {
	"home": preload("res://scripts/screens/HomeScreen.gd"),
	"levels": preload("res://scripts/screens/LevelsScreen.gd"),
	"skins": preload("res://scripts/screens/SkinsScreen.gd"),
	"shop": preload("res://scripts/screens/ShopScreen.gd"),
	"gameplay": preload("res://scripts/screens/GameScreen.gd"),
}
const NAV := [["home", "Play", "play"], ["levels", "Rooms", "map"], ["skins", "Skins", "skin"], ["shop", "Shop", "shop"]]

var backdrop: Control
var ui_layer: CanvasLayer
var modal_layer: CanvasLayer
var top_hud: HBoxContainer
var header_slot: HBoxContainer
var coins_pill: PanelContainer
var hints_pill: PanelContainer
var screen_host: Control
var banner_slot: PanelContainer
var bottom_nav: HBoxContainer
var nav_buttons := {}
var current: Control
var current_name := ""
var _modal: Control
var _modal_stack: Array[Control] = []
var _toast: PanelContainer
var _safe: MarginContainer
var _t := 0.0


func _ready() -> void:
	_apply_theme()
	backdrop = Control.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.draw.connect(_draw_backdrop)
	add_child(backdrop)

	ui_layer = CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	var safe := _safe_margin()
	_safe = safe
	ui_layer.add_child(safe)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	safe.add_child(col)

	top_hud = HBoxContainer.new()
	top_hud.add_theme_constant_override("separation", 10)
	top_hud.custom_minimum_size = Vector2(0, 100)
	col.add_child(top_hud)
	header_slot = HBoxContainer.new()
	header_slot.add_theme_constant_override("separation", 10)
	header_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_slot.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_hud.add_child(header_slot)
	coins_pill = UITheme.pill("0", UITheme.GOLD, UITheme.GOLD_DARK, "coin", 34)
	hints_pill = UITheme.pill("0", UITheme.PURPLE, UITheme.PURPLE_DARK, "bulb", 34)
	for p in [coins_pill, hints_pill]:
		p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_hud.add_child(p)
	coins_pill.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: show_screen("shop"))
	hints_pill.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed: show_screen("shop"))
	var note := MusicManager.make_toggle(80)
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_hud.add_child(note)
	var gear := UITheme.icon_button("gear", UITheme.GREY, UITheme.GREY_DARK, 92)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.pressed.connect(show_settings)
	top_hud.add_child(gear)

	screen_host = Control.new()
	screen_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen_host.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(screen_host)

	banner_slot = PanelContainer.new()
	banner_slot.custom_minimum_size = Vector2(0, 70)
	banner_slot.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.07, 0.16, 0.95), Color.BLACK, 12, 0, 0, 8))
	banner_slot.add_child(UITheme.label("TEST AD · banner 320x50 (simulated)", 26, Color("#B0BEC5"), Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(banner_slot)

	bottom_nav = HBoxContainer.new()
	bottom_nav.add_theme_constant_override("separation", 0)
	bottom_nav.custom_minimum_size = Vector2(0, 112)
	col.add_child(bottom_nav)
	for n in NAV:
		var b := _nav_button(n[0], n[1], n[2])
		bottom_nav.add_child(b)
		nav_buttons[n[0]] = b

	modal_layer = CanvasLayer.new()
	modal_layer.layer = 10
	add_child(modal_layer)

	Studio.host = self
	GameManager.currency_changed.connect(_refresh_hud)
	GameManager.progress_changed.connect(_refresh_hud)
	LiveOps.updated.connect(_apply_live_messages)
	Studio.ads_state_changed.connect(_update_banner)
	_refresh_hud()
	show_screen("home")
	_apply_live_messages()

	if OS.get_cmdline_user_args().has("--selftest") or OS.get_cmdline_user_args().has("--shots"):
		var st: Node = load("res://tests/SelfTest.gd").new()
		st.main = self
		add_child(st)


func _process(delta: float) -> void:
	_t += delta
	backdrop.visible = current_name != "gameplay"
	if backdrop.visible:
		backdrop.queue_redraw()


func _apply_theme() -> void:
	var t := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Nunito", "Baloo 2", "Fredoka", "Arial Rounded MT Bold", "Roboto", "Noto Sans", "sans-serif"])
	f.font_weight = 800
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	t.default_font = f
	t.default_font_size = 36
	t.set_color("font_color", "Label", UITheme.INK)
	get_window().theme = t
	theme = t


func _safe_margin() -> MarginContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_top", 20)
	m.add_theme_constant_override("margin_bottom", 20)
	m.add_theme_constant_override("margin_left", 60)
	m.add_theme_constant_override("margin_right", 60)
	return m


func _nav_button(id: String, caption: String, icon: String) -> Button:
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 112)
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("id", id)
	var v := HBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 14)
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(72, 72)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var l := UITheme.label(caption, 36, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.name = "Caption"
	var dot := ColorRect.new()
	dot.name = "Dot"
	dot.color = UITheme.PINK
	dot.size = Vector2(22, 22)
	dot.position = Vector2(20, 14)
	dot.visible = false
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(dot)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	b.add_child(v)
	b.pressed.connect(func() -> void:
		UITheme.bounce(b)
		show_screen(id))
	return b


func _style_nav() -> void:
	var i := 0
	for id in nav_buttons:
		var b: Button = nav_buttons[id]
		var active: bool = id == current_name
		var bg := UITheme.NEON if active else UITheme.CREAM
		var edge := UITheme.ORANGE_DARK if active else UITheme.CREAM_EDGE
		var sb := UITheme.box(bg, edge, 0, 6, 0, 0)
		if i == 0:
			sb.corner_radius_top_left = 24
			sb.corner_radius_bottom_left = 24
		if i == nav_buttons.size() - 1:
			sb.corner_radius_top_right = 24
			sb.corner_radius_bottom_right = 24
		for s in ["normal", "hover", "pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(s, sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for c in b.get_child(0).get_children():
			if c is Label:
				c.add_theme_color_override("font_color", Color.WHITE if active else UITheme.INK_SOFT)
				c.add_theme_constant_override("outline_size", 6 if active else 0)
				c.add_theme_color_override("font_outline_color", UITheme.ORANGE_DARK)
		i += 1


# --- Screens ----------------------------------------------------------------
func show_screen(screen_name: String, params: Dictionary = {}) -> void:
	if not SCREENS.has(screen_name):
		return
	close_all_modals()
	if current:
		current.queue_free()
		current = null
	var s: Control = SCREENS[screen_name].new()
	s.set("main", self)
	if s.has_method("setup"):
		s.setup(params)
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	current = s
	current_name = screen_name
	screen_host.add_child(s)
	var full := screen_name == "gameplay"
	top_hud.visible = not full
	bottom_nav.visible = not full
	# gameplay uses the whole screen (the room view handles its own letterboxing)
	for side in ["margin_top", "margin_bottom", "margin_left", "margin_right"]:
		_safe.add_theme_constant_override(side, 0 if full else (20 if side in ["margin_top", "margin_bottom"] else 60))
	_safe.get_child(0).add_theme_constant_override("separation", 0 if full else 12)
	for c in header_slot.get_children():
		c.queue_free()
	if s.has_method("build_header"):
		s.build_header(header_slot)
	_style_nav()
	_update_banner()
	s.modulate.a = 0.0
	var tw := s.create_tween()
	tw.tween_property(s, "modulate:a", 1.0, 0.18)
	Studio.log_event("screen_view", {"screen": screen_name})


func _update_banner() -> void:
	var where := "gameplay" if current_name == "gameplay" else "menus"
	var show := Studio.banner_visible(where)
	Studio.update_banner(where)
	# The grey placeholder strip only appears in SIMULATED mode (editor / desktop).
	banner_slot.visible = show and Studio.is_simulated()


## Real banner sits at the bottom edge of the screen: push the UI up by its height.
func set_banner_inset(px: int) -> void:
	var win_h := float(DisplayServer.window_get_size().y)
	var vp_h := get_viewport().get_visible_rect().size.y
	var inset := int(px * vp_h / max(1.0, win_h)) if px > 0 else 0
	_safe.add_theme_constant_override("margin_bottom", 48 if inset == 0 else inset + 12)


func _refresh_hud() -> void:
	UITheme.set_pill_text(coins_pill, UITheme.format_int(GameManager.coins))
	UITheme.set_pill_text(hints_pill, str(GameManager.hints))
	if current and current.has_method("refresh"):
		current.refresh()


## Starts a room: key = "7" or "daily".
func play_level(key: String) -> void:
	show_screen("gameplay", {"key": key})


func not_enough_coins() -> void:
	toast("Not enough coins.")
	if LiveOps.get_bool("shop.notEnoughCoinsOpensShop", true):
		show_screen("shop")


## Growth: the death count is the meme. Copies a brag line to share anywhere.
func share_death_count(key: String, deaths: int) -> void:
	var where := "today's Daily Mirror" if key == "daily" else "room " + key
	var text := "I died %d time%s on %s of Trick Door. Every door lies. Your turn: %s" % [deaths, "" if deaths == 1 else "s", where, Studio.STORE_URL]
	DisplayServer.clipboard_set(text)
	Studio.log_event("share", {"level": key, "deaths": deaths})
	toast("Copied! Paste it to your friends.")


# --- Modals -----------------------------------------------------------------
func open_modal(title: String = "", accent: Color = UITheme.BLUE, closable: bool = true, width: int = 900) -> VBoxContainer:
	if current and current_name == "gameplay" and current.get("pad") != null:
		current.get("pad").release_all()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.08, 0.15, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var safe := _safe_margin()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(safe)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(center)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	outer.custom_minimum_size = Vector2(width, 0)
	center.add_child(outer)
	if title != "":
		var head := PanelContainer.new()
		var hs := UITheme.box(accent, accent.darkened(0.3), 24, 6, 0, 24)
		hs.corner_radius_bottom_left = 0
		hs.corner_radius_bottom_right = 0
		head.add_theme_stylebox_override("panel", hs)
		var hh := HBoxContainer.new()
		head.add_child(hh)
		var tl := UITheme.label(title, 44, Color.WHITE, accent.darkened(0.45), HORIZONTAL_ALIGNMENT_CENTER)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hh.add_child(tl)
		if closable:
			var x := UITheme.icon_button("close", UITheme.RED, UITheme.RED_DARK, 76)
			x.pressed.connect(close_modal)
			hh.add_child(x)
		outer.add_child(head)
	var card := UITheme.card()
	if title != "":
		var cs: StyleBoxFlat = card.get_theme_stylebox("panel").duplicate()
		cs.corner_radius_top_left = 0
		cs.corner_radius_top_right = 0
		card.add_theme_stylebox_override("panel", cs)
	outer.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	card.add_child(vb)
	outer.resized.connect(func() -> void: outer.pivot_offset = outer.size / 2.0)
	outer.scale = Vector2(0.86, 0.86)
	var tw := outer.create_tween()
	tw.tween_property(outer, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	root.set_meta("back_closes", closable)
	_modal_stack.append(root)
	_modal = root
	return vb


func close_modal() -> void:
	if _modal_stack.is_empty():
		return
	var m: Control = _modal_stack.pop_back()
	if is_instance_valid(m):
		m.queue_free()
	_modal = _modal_stack.back() if not _modal_stack.is_empty() else null


func close_all_modals() -> void:
	while not _modal_stack.is_empty():
		close_modal()


## Android back (button or edge swipe). The app never quits by itself any more.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if has_modal():
		var top: Control = _modal_stack.back()
		if is_instance_valid(top) and top.get_meta("back_closes", false):
			close_modal()
		return
	if current_name == "gameplay" and current and current.has_method("show_pause"):
		current.show_pause()
	elif current_name != "home":
		show_screen("home")
	else:
		_confirm_quit()


func _confirm_quit() -> void:
	var vb := open_modal("LEAVE?", UITheme.ORANGE, true, 760)
	vb.add_child(UITheme.label("The doors will miss you.", 38, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	modal_buttons(vb, [
		["Stay", UITheme.GREEN, UITheme.GREEN_DARK, close_modal],
		["Quit", UITheme.GREY, UITheme.GREY_DARK, func() -> void: get_tree().quit()],
	])


func has_modal() -> bool:
	return not _modal_stack.is_empty()


func modal_buttons(vb: VBoxContainer, specs: Array) -> HBoxContainer:
	## specs: [[text, bg, edge, callable], ...]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	for s in specs:
		var b := UITheme.make_button(s[0], s[1], s[2], 36, 96)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(s[3])
		h.add_child(b)
	vb.add_child(h)
	return h


func toast(text: String) -> void:
	if _toast and is_instance_valid(_toast):
		_toast.queue_free()
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UITheme.box(Color(0.12, 0.15, 0.22, 0.94), Color.BLACK, 30, 4, 0, 28))
	var l := UITheme.label(text, 34, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(760, 0)
	_toast.add_child(l)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_layer.add_child(_toast)
	_toast.reset_size()
	var vw := get_viewport_rect().size
	_toast.position = Vector2((vw.x - _toast.size.x) / 2.0, vw.y * 0.2)
	_toast.modulate.a = 0.0
	var t := _toast
	var tw := t.create_tween()
	tw.tween_property(t, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.0)
	tw.tween_property(t, "modulate:a", 0.0, 0.3)
	tw.tween_callback(t.queue_free)


# --- Studio hooks (SIMULATED mode) ------------------------------------------
func show_simulated_ad(kind: String, done: Callable) -> void:
	var vb := open_modal("TEST AD", Color("#455A64"), false, 820)
	var what := {"interstitial": "Full-screen ad", "rewarded": "Rewarded video", "app_open": "App-open ad"}
	vb.add_child(UITheme.rich("[b]%s[/b]\nOn the phone AdMob shows a real ad here. This is the simulated test ad used on a computer." % what.get(kind, kind), 34, UITheme.INK, true))
	var ic := IconRect.new()
	ic.kind = "video"
	ic.custom_minimum_size = Vector2(0, 120)
	vb.add_child(ic)
	var btn := UITheme.make_button("Close (2)", UITheme.GREY, UITheme.GREY_DARK, 36, 96)
	btn.disabled = true
	vb.add_child(btn)
	var finished := [false]
	btn.pressed.connect(func() -> void:
		if finished[0]:
			return
		finished[0] = true
		close_modal()
		done.call(true))
	var tw := create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(func() -> void: btn.text = "Close (1)")
	tw.tween_interval(1.0)
	tw.tween_callback(func() -> void:
		btn.text = "Close" if kind != "rewarded" else "Claim reward"
		btn.disabled = false
		UITheme.style_button(btn, UITheme.GREEN, UITheme.GREEN_DARK, 40))


func show_simulated_purchase(id: String, product: Dictionary, done: Callable) -> void:
	var vb := open_modal("TEST PURCHASE", UITheme.PURPLE, false, 820)
	vb.add_child(UITheme.rich("[b]%s[/b]  %s\nGoogle Play Billing takes over here once the plugin is added." % [product.get("title", id), product.get("test_price", "")], 34, UITheme.INK, true))
	modal_buttons(vb, [
		["Cancel", UITheme.GREY, UITheme.GREY_DARK, func() -> void:
			close_modal()
			done.call(false)],
		["Buy", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			close_modal()
			AudioSynth.play_coin()
			done.call(true)],
	])


## Our own pre-prompt: happy players go to Google Play, unhappy ones to feedback.
func show_review_prompt(on_close: Callable = func() -> void: pass) -> void:
	Studio.log_event("review_prompt")
	var vb := open_modal("ENJOYING TRICK DOOR?", UITheme.GOLD_DARK, false, 860)
	vb.add_child(UITheme.rich("Your rating helps other players find (and fall for) our doors!", 34, UITheme.INK, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	for i in 5:
		var star := Button.new()
		star.flat = true
		star.custom_minimum_size = Vector2(120, 120)
		star.focus_mode = Control.FOCUS_NONE
		var ic := IconRect.new()
		ic.kind = "star"
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		star.add_child(ic)
		var rating := i + 1
		star.pressed.connect(func() -> void:
			close_modal()
			if rating >= 4:
				Studio.open_store_review()
				toast("Thank you! The doors love you.")
				on_close.call()
			else:
				_show_feedback(on_close))
		row.add_child(star)
	var later := UITheme.make_button("Not now", UITheme.GREY, UITheme.GREY_DARK, 32, 84)
	later.pressed.connect(func() -> void:
		close_modal()
		on_close.call())
	vb.add_child(later)


func _show_feedback(on_close: Callable) -> void:
	var vb := open_modal("HELP US IMPROVE", UITheme.BLUE, false, 820)
	vb.add_child(UITheme.rich("Sorry it's not 5 stars yet! Tell us what to fix and we'll work on it.", 34, UITheme.INK, true))
	modal_buttons(vb, [
		["Close", UITheme.GREY, UITheme.GREY_DARK, func() -> void:
			close_modal()
			on_close.call()],
		["Send feedback", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void:
			close_modal()
			Studio.send_feedback()
			on_close.call()],
	])


func show_settings() -> void:
	var vb := open_modal("SETTINGS", UITheme.BLUE)
	var snd := UITheme.make_button("Sound: " + ("ON" if not AudioSynth.muted else "OFF"), UITheme.SKY, UITheme.SKY_DARK, 36, 96)
	snd.pressed.connect(func() -> void:
		var m := AudioSynth.toggle_mute()
		snd.text = "Sound: " + ("OFF" if m else "ON"))
	vb.add_child(snd)
	var mus := UITheme.make_button("Music: " + ("ON" if GameManager.music_on else "OFF"), UITheme.SKY, UITheme.SKY_DARK, 36, 96)
	mus.pressed.connect(func() -> void:
		var on: bool = MusicManager.toggle()
		mus.text = "Music: " + ("ON" if on else "OFF"))
	vb.add_child(mus)
	var vib := UITheme.make_button("Vibration: " + ("ON" if GameManager.haptics_on else "OFF"), UITheme.SKY, UITheme.SKY_DARK, 36, 96)
	vib.pressed.connect(func() -> void:
		GameManager.haptics_on = not GameManager.haptics_on
		GameManager.save_game()
		vib.text = "Vibration: " + ("ON" if GameManager.haptics_on else "OFF"))
	vb.add_child(vib)
	var rate := UITheme.make_button("Rate Trick Door", UITheme.GOLD, UITheme.GOLD_DARK, 36, 96)
	rate.pressed.connect(func() -> void:
		close_modal()
		show_review_prompt())
	vb.add_child(rate)
	var restore := UITheme.make_button("Restore purchases", UITheme.PURPLE, UITheme.PURPLE_DARK, 36, 96)
	restore.pressed.connect(func() -> void:
		Studio.restore_purchases()
		toast("Purchases restored."))
	vb.add_child(restore)
	if Studio.ads:
		var privacy := UITheme.make_button("Privacy choices", UITheme.GREY, UITheme.GREY_DARK, 36, 100)
		privacy.pressed.connect(func() -> void: Studio.ads.show_privacy_options())
		vb.add_child(privacy)
	vb.add_child(UITheme.label(LiveOps.status_line() + ("  ·  ads: simulated" if Studio.is_simulated() else ("  ·  ads: AdMob TEST units" if Studio.ads.using_test_units() else "  ·  ads: AdMob live")), 26, UITheme.INK_SOFT, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))


# --- Live Ops messages ------------------------------------------------------
func _apply_live_messages() -> void:
	if LiveOps.get_bool("maintenance.enabled", false):
		close_all_modals()
		var vb := open_modal("MAINTENANCE", UITheme.ORANGE_DARK, false)
		vb.add_child(UITheme.rich(LiveOps.get_str("maintenance.message", "Back soon!"), 36, UITheme.INK, true))
		return
	if LiveOps.get_int("update.minVersionCode", 0) > LiveOps.APP_VERSION_CODE:
		var forced := LiveOps.get_str("update.mode", "soft") == "forced"
		var vb := open_modal("UPDATE READY", UITheme.GREEN_DARK, false)
		vb.add_child(UITheme.rich(LiveOps.get_str("update.message", "Please update."), 36, UITheme.INK, true))
		var specs := [["Update", UITheme.GREEN, UITheme.GREEN_DARK, func() -> void: OS.shell_open(Studio.STORE_URL)]]
		if not forced:
			specs.push_front(["Later", UITheme.GREY, UITheme.GREY_DARK, close_modal])
		modal_buttons(vb, specs)
	if current and current.has_method("refresh"):
		current.refresh()


# --- Backdrop ---------------------------------------------------------------
## A little troll room behind the menus: sunset sky, ground, a door that keeps peeking.
func _draw_backdrop() -> void:
	var s := backdrop.size
	var pal: Dictionary = Levels.WORLDS[0]
	var top := Color(pal["bg2"])
	var bot := Color(pal["bg"])
	backdrop.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]), PackedColorArray([top, top, bot, bot]))
	for i in 7:
		var x := fmod(i * 330.0 + 90.0, s.x)
		backdrop.draw_circle(Vector2(x, s.y * 0.3 + sin(i * 1.3 + _t * 0.3) * 30.0), 120.0 + i * 10.0, Color(1, 1, 1, 0.08))
	var block := Color(pal["block"])
	var gy := s.y - 90.0
	backdrop.draw_rect(Rect2(0, gy, s.x, 90), block)
	backdrop.draw_rect(Rect2(0, gy, s.x, 6), block.lightened(0.2))
	for k in 5:
		var bx := 140.0 + k * 420.0
		var h := 60.0 + (k % 3) * 60.0
		backdrop.draw_rect(Rect2(bx, gy - h, 60, h), block)
	var px := fmod(_t * 160.0, s.x + 200.0) - 100.0
	PlayerArt.paint_player(backdrop, Vector2(px, gy), Vector2(1.4, 1.4), GameManager.skin, 1, _t, 0.9)
	var dx := s.x - 240.0 + sin(_t * 1.7) * 40.0
	PlayerArt.paint_door(backdrop, Rect2(dx, gy - 130, 80, 130), block, Color(pal["accent"]), 0.6)
