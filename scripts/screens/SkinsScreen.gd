extends Control
## Skins: cosmetic characters bought with coins (the Golden One comes with the Starter Pack).

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("SKINS", 50, Color.WHITE, Color("#2B1B33")))


func _ready() -> void:
	var grid := GridContainer.new()
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	add_child(grid)
	for id in GameManager.SKIN_ORDER:
		grid.add_child(_skin_card(id))


func refresh() -> void:
	pass


func _skin_card(id: String) -> Control:
	var sk: Dictionary = GameManager.SKINS[id]
	var owned := GameManager.owns_skin(id)
	var equipped := GameManager.skin == id
	var card := UITheme.card(UITheme.CREAM, UITheme.NEON if equipped else UITheme.CREAM_EDGE, 12)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var ic := IconRect.new()
	ic.kind = "skin_" + id
	ic.custom_minimum_size = Vector2(0, 120)
	v.add_child(ic)
	v.add_child(UITheme.label(sk["name"], 30, Color.WHITE, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var price := int(sk["price"])
	var b: Button
	if equipped:
		b = UITheme.make_button("Wearing", UITheme.GREY, UITheme.GREY_DARK, 28, 76)
	elif owned:
		b = UITheme.make_button("Wear", UITheme.BLUE, UITheme.BLUE_DARK, 28, 76)
		b.pressed.connect(func() -> void:
			GameManager.equip_skin(id)
			main.show_screen("skins"))
	elif price < 0:
		var open: bool = Studio.store_ready()
		b = UITheme.make_button("Starter Pack" if open else "Coming soon", UITheme.PURPLE if open else UITheme.GREY, UITheme.PURPLE_DARK if open else UITheme.GREY_DARK, 26, 76)
		b.pressed.connect(func() -> void:
			if open:
				main.show_screen("shop")
			else:
				main.toast("The Golden One comes with the Starter Pack in the next update!"))
	else:
		b = UITheme.make_button("%s coins" % UITheme.format_int(price), UITheme.GOLD, UITheme.GOLD_DARK, 28, 76)
		b.pressed.connect(func() -> void:
			if GameManager.buy_skin(id):
				AudioSynth.play_unlock()
				main.toast("%s unlocked!" % sk["name"])
				main.show_screen("skins")
			else:
				main.not_enough_coins())
	b.name = "Btn_" + id
	v.add_child(b)
	return card
