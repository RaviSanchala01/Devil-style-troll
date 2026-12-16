extends Control
## Rooms: rows of 10, stars earned, locks. Endless: rows keep appearing as you progress.
## Hard rooms (multi-story towers) are marked red with a warning sign.

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("ROOMS", 50, Color.WHITE, Color("#2B1B33")))
	slot.add_child(UITheme.label("★ %d" % GameManager.total_stars(), 36, UITheme.GOLD, Color("#2B1B33")))


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)
	# show every row up to the one after the player's current room
	var rows := maxi(3, (GameManager.unlocked - 1) / Levels.PER_WORLD + 2)
	var focus: Control = null
	for wi in rows:
		var first := wi * Levels.PER_WORLD + 1
		var w := Levels.world_of(first)
		var card := UITheme.card(UITheme.CREAM, Color(w["accent"]).darkened(0.2), 16)
		col.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		card.add_child(v)
		var label := "WORLD %d · %s" % [wi + 1, Levels.world_name(first).to_upper()] if wi < Levels.WORLDS.size() else Levels.world_name(first).to_upper()
		v.add_child(UITheme.label(label, 32, Color(w["accent"]).lightened(0.25)))
		var grid := HBoxContainer.new()
		grid.add_theme_constant_override("separation", 10)
		v.add_child(grid)
		for k in Levels.PER_WORLD:
			grid.add_child(_room_button(first + k, w))
		if GameManager.unlocked >= first and GameManager.unlocked < first + Levels.PER_WORLD:
			focus = card
	if focus:
		(func() -> void: scroll.ensure_control_visible(focus)).call_deferred()


func _room_button(n: int, w: Dictionary) -> Button:
	var open := n <= GameManager.unlocked
	var cleared := GameManager.is_cleared(n)
	var hard := Levels.is_hard(n)
	var bg := (UITheme.RED if hard else Color(w["accent"])) if open else (UITheme.RED_DARK.darkened(0.3) if hard else UITheme.GREY)
	var b := UITheme.make_button("" if not open else str(n), bg, bg.darkened(0.35), 40, 120)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.name = "Room%d" % n
	if hard:
		var tag := UITheme.label("HARD", 18, Color.WHITE, Color(0, 0, 0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
		tag.set_anchors_preset(Control.PRESET_TOP_WIDE)
		tag.offset_top = 4
		tag.offset_bottom = 28
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tag)
	if not open:
		var ic := IconRect.new()
		ic.kind = "lock"
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 30
		ic.offset_right = -30
		ic.offset_top = 26
		ic.offset_bottom = -30
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
	if cleared:
		var st := UITheme.label("★".repeat(GameManager.stars_for(n)) + "☆".repeat(3 - GameManager.stars_for(n)), 22, UITheme.GOLD, Color("#2B1B33"), HORIZONTAL_ALIGNMENT_CENTER)
		st.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		st.offset_top = -34
		st.offset_bottom = -6
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(st)
	b.pressed.connect(func() -> void:
		if open:
			main.play_level(str(n))
		else:
			main.toast("Clear room %d first." % (n - 1)))
	return b
