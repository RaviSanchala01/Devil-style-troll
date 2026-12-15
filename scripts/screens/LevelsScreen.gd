extends Control
## Rooms: one row of 10 per world, stars earned, locks.

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("ROOMS", 50, Color.WHITE, Color("#2B1B33")))
	slot.add_child(UITheme.label("★ %d / %d" % [GameManager.total_stars(), Levels.count() * 3], 36, UITheme.GOLD, Color("#2B1B33")))


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)
	for wi in Levels.WORLDS.size():
		var w: Dictionary = Levels.WORLDS[wi]
		var card := UITheme.card(UITheme.CREAM, Color(w["accent"]).darkened(0.2), 16)
		col.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 8)
		card.add_child(v)
		v.add_child(UITheme.label("WORLD %d · %s" % [wi + 1, str(w["name"]).to_upper()], 32, Color(w["accent"]).lightened(0.25)))
		var grid := HBoxContainer.new()
		grid.add_theme_constant_override("separation", 10)
		v.add_child(grid)
		for k in Levels.PER_WORLD:
			var n := wi * Levels.PER_WORLD + k + 1
			if n > Levels.count():
				break
			grid.add_child(_room_button(n, w))


func _room_button(n: int, w: Dictionary) -> Button:
	var open := n <= GameManager.unlocked
	var cleared := GameManager.is_cleared(n)
	var bg := Color(w["accent"]) if open else UITheme.GREY
	var b := UITheme.make_button("" if not open else str(n), bg, bg.darkened(0.35), 40, 120)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.name = "Room%d" % n
	b.tooltip_text = str(Levels.get_level(n)["name"])
	if not open:
		var ic := IconRect.new()
		ic.kind = "lock"
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.offset_left = 30
		ic.offset_right = -30
		ic.offset_top = 22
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
