extends Control
## Shop: Starter Pack, No Ads, Helper Pack (hints + skips), coin packs, free coins video.

var main: Node


func build_header(slot: HBoxContainer) -> void:
	slot.add_child(UITheme.label("SHOP", 50, UITheme.GOLD, Color("#2B1B33")))
	slot.add_child(UITheme.label("hints %d · skips %d" % [GameManager.hints, GameManager.skips], 30, Color.WHITE, Color("#2B1B33")))


func _ready() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 16)
	scroll.add_child(col)
	Studio.log_event("shop_open")

	var offers := HBoxContainer.new()
	offers.add_theme_constant_override("separation", 16)
	col.add_child(offers)
	var store_open: bool = Studio.store_ready()
	if not store_open:
		var soon := UITheme.card(Color("#3A2140"), UITheme.GOLD_DARK, 16)
		soon.add_child(UITheme.rich("[b]Starter Pack, No Ads and coin packs arrive in the next update.[/b] Earn coins by clearing rooms and from free videos below.", 28, UITheme.INK, true))
		col.add_child(soon)
		col.move_child(soon, offers.get_index())
		offers.visible = false
	if not GameManager.starter_bought and LiveOps.get_bool("shop.starterPack.enabled", true):
		offers.add_child(_offer("skin_gold", "STARTER PACK", "Golden One skin + 2,000 coins + 10 hints + 3 skips. One time only.", Studio.product_price("starter_pack"), UITheme.PURPLE, func() -> void: _buy("starter_pack")))
	if not GameManager.no_ads:
		var rid := LiveOps.get_str("shop.removeAdsProductId", "remove_ads")
		offers.add_child(_offer("noads", "NO ADS", "Removes all full-screen and banner ads forever. Videos for rewards stay optional.", Studio.product_price(rid), UITheme.RED, func() -> void: _buy(rid)))
	offers.add_child(_offer("hint", "HELPER PACK", "15 hints + 5 skips for the meanest rooms.", Studio.product_price("helper_pack"), UITheme.GOLD_DARK, func() -> void: _buy("helper_pack")))

	col.add_child(UITheme.label("COINS", 34, UITheme.GOLD, Color("#2B1B33")))
	var coins := HBoxContainer.new()
	coins.add_theme_constant_override("separation", 14)
	col.add_child(coins)
	if Studio.rewarded_enabled("freeCoins"):
		var amt := LiveOps.get_int("economy.videoCoins", 100)
		coins.add_child(_tile("video", "%d coins" % amt, "FREE", UITheme.RED, func() -> void:
			Studio.show_rewarded("freeCoins", func() -> void:
				GameManager.add_coins(amt)
				AudioSynth.play_coin()
				main.toast("+%d coins!" % amt)
				main.show_screen("shop"))))
	for id in (["coins_small", "coins_medium", "coins_large"] if store_open else []):
		var n := int(Studio.PRODUCT_GIVES[id]["coins"])
		coins.add_child(_tile("coin", "%s coins" % UITheme.format_int(n), Studio.product_price(id), UITheme.GOLD, func() -> void: _buy(id), "BEST VALUE" if id == "coins_large" else ""))

	col.add_child(UITheme.label("USE COINS", 34, UITheme.GOLD, Color("#2B1B33")))
	var items := HBoxContainer.new()
	items.add_theme_constant_override("separation", 14)
	col.add_child(items)
	var hp := LiveOps.get_int("puzzle.hintPrice", 120)
	items.add_child(_tile("hint", "1 hint", "%d coins" % hp, UITheme.GOLD, func() -> void:
		if GameManager.spend_coins(hp):
			GameManager.add_items(1, 0)
			main.toast("+1 hint")
			main.show_screen("shop")
		else:
			main.not_enough_coins()))
	var sp := LiveOps.get_int("trickdoor.skipPrice", 300)
	items.add_child(_tile("skip", "1 skip", "%d coins" % sp, UITheme.PURPLE, func() -> void:
		if GameManager.spend_coins(sp):
			GameManager.add_items(0, 1)
			main.toast("+1 skip")
			main.show_screen("shop")
		else:
			main.not_enough_coins()))
	if not store_open:
		return
	var restore := UITheme.make_button("Restore purchases", UITheme.GREY, UITheme.GREY_DARK, 28, 80)
	restore.pressed.connect(func() -> void:
		Studio.restore_purchases()
		main.toast("Purchases restored."))
	items.add_child(restore)


func _offer(icon: String, title: String, desc: String, price: String, c: Color, cb: Callable) -> Control:
	var card := UITheme.card(c.darkened(0.55), c.darkened(0.1), 18)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(110, 110)
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UITheme.label(title, 34, Color.WHITE, c.darkened(0.5)))
	v.add_child(UITheme.rich(desc, 24, UITheme.INK))
	var b := UITheme.make_button(price, UITheme.GREEN, UITheme.GREEN_DARK, 32, 80)
	b.name = "Buy_" + title.replace(" ", "_")
	b.pressed.connect(cb)
	v.add_child(b)
	h.add_child(v)
	return card


func _tile(icon: String, title: String, price: String, c: Color, cb: Callable, tag: String = "") -> Control:
	var card := UITheme.card(UITheme.CREAM, c.darkened(0.3), 12)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	if tag != "":
		v.add_child(UITheme.label(tag, 20, UITheme.PINK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var ic := IconRect.new()
	ic.kind = icon
	ic.custom_minimum_size = Vector2(0, 80)
	v.add_child(ic)
	v.add_child(UITheme.label(title, 26, UITheme.INK, Color(0, 0, 0, 0), HORIZONTAL_ALIGNMENT_CENTER))
	var b := UITheme.make_button(price, UITheme.GREEN, UITheme.GREEN_DARK, 28, 76)
	b.pressed.connect(cb)
	v.add_child(b)
	return card


func _buy(id: String) -> void:
	Studio.purchase(id, func(ok: bool) -> void:
		if ok:
			main.toast("Thank you! Purchase complete.")
			main.show_screen("shop"))
