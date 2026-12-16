extends Node
## Snug Studio Kit for Godot: ads, in-app purchases, review prompt, Firebase A/B + analytics.
##
## Every feature talks to an Android plugin when it is present, and otherwise runs in
## SIMULATED mode (a clearly labelled test ad / test purchase screen) so the whole game
## loop can be played and tested in the editor and on CI before the plugins are added.
## Plugin hook-up points are marked with "PLUGIN:" (see docs/STUDIO_KIT.md).

signal purchase_completed(product_id: String)
signal ads_state_changed

const PACKAGE := "com.snugpuzzle.trickdoor"
const STORE_URL := "https://play.google.com/store/apps/details?id=" + PACKAGE
const FEEDBACK_MAIL := "mailto:support@snugpuzzlestudio.com?subject=Trick%20Door%20feedback"

## In-app products. Real prices come from Play Console; these labels are only for SIMULATED mode.
const PRODUCTS := {
	"remove_ads": {"title": "No Ads", "test_price": "$2.99", "kind": "non_consumable"},
	"starter_pack": {"title": "Starter Pack", "test_price": "$1.99", "kind": "non_consumable"},
	"helper_pack": {"title": "Helper Pack", "test_price": "$1.99", "kind": "consumable"},
	"coins_small": {"title": "Pile of Coins x1,000", "test_price": "$0.99", "kind": "consumable"},
	"coins_medium": {"title": "Bag of Coins x6,000", "test_price": "$4.99", "kind": "consumable"},
	"coins_large": {"title": "Vault of Coins x15,000", "test_price": "$9.99", "kind": "consumable"},
}
## What each product gives: coins, hints, skips, skin (shown in the shop, granted in _grant).
const PRODUCT_GIVES := {
	"starter_pack": {"coins": 2000, "hints": 10, "skips": 3, "skin": "gold"},
	"helper_pack": {"coins": 0, "hints": 15, "skips": 5},
	"coins_small": {"coins": 1000},
	"coins_medium": {"coins": 6000},
	"coins_large": {"coins": 15000},
}

# PLUGIN: singleton names checked at start-up. Change if you use different plugins.
const ADMOB_SINGLETON := "PoingGodotAdMob"
const BILLING_SINGLETON := "GodotGooglePlayBilling"
const REVIEW_SINGLETON := "GodotAndroidInAppReview"
const FIREBASE_RC_SINGLETON := "GodotFirebaseRemoteConfig"
const FIREBASE_ANALYTICS_SINGLETON := "GodotFirebaseAnalytics"

## Main sets this; it draws the simulated ad / purchase / review screens.
var host: Node = null

var _last_fullscreen := -1.0e9
var _session_fullscreen := 0
var _paused_at := 0.0
var _remote_config: Dictionary = {}   # values whose source is REMOTE (from an active A/B test)
## Real AdMob on Android (scripts/studio/AdMobAds.gd); null in the editor / on desktop = SIMULATED.
var ads: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_firebase()
	log_event("app_open", {"install_days": GameManager.install_days()})
	var AdMobAds: GDScript = load("res://scripts/studio/AdMobAds.gd")
	if AdMobAds.available():
		ads = AdMobAds.new()
		ads.name = "AdMob"
		add_child(ads)
		ads.ad_revenue.connect(_on_ad_revenue)
		ads.banner_height_changed.connect(func(px: int) -> void:
			if host and host.has_method("set_banner_inset"):
				host.set_banner_inset(px))
		ads.start()


func is_simulated() -> bool:
	return ads == null


## Can real-money products be sold right now? True with the Play Billing plugin. Without it,
## test/debug builds use the labelled simulated purchase screen, but a RELEASE build (the one
## uploaded to Google Play) must never hand out paid items for free, so the shop says
## "coming soon" there instead.
func store_ready() -> bool:
	if Engine.has_singleton(BILLING_SINGLETON):
		return true
	return OS.is_debug_build() or OS.get_cmdline_user_args().has("--selftest")


## Ad-revenue milestone events (ad_rev_01/02/05/10) so Google Ads can find valuable players.
func _on_ad_revenue(format: String, usd: float) -> void:
	var before := float(GameManager.stats.get("ad_rev_total", 0.0))
	var after := before + usd
	GameManager.stats["ad_rev_total"] = after
	log_event("ad_impression_revenue", {"format": format, "value": usd, "currency": "USD"})
	for m in [[0.01, "ad_rev_01"], [0.02, "ad_rev_02"], [0.05, "ad_rev_05"], [0.10, "ad_rev_10"]]:
		if before < m[0] and after >= m[0]:
			log_event(m[1], {"value": after})
	GameManager.save_game()


# --- Firebase A/B testing ---------------------------------------------------
func _init_firebase() -> void:
	if not Engine.has_singleton(FIREBASE_RC_SINGLETON):
		return
	# PLUGIN: fetch & activate Remote Config, then copy every key whose source is REMOTE
	# into _remote_config and call LiveOps.recompute().
	var rc := Engine.get_singleton(FIREBASE_RC_SINGLETON)
	if rc.has_method("fetchAndActivate"):
		rc.call("fetchAndActivate")


## Used by LiveOps step 4: returns a value only when it came from an active A/B experiment.
func firebase_remote_value(firebase_key: String) -> Variant:
	return _remote_config.get(firebase_key, null)


## For plugins / tests: feed experiment values in and re-resolve settings.
func set_remote_config(values: Dictionary) -> void:
	_remote_config = values
	LiveOps.recompute()


func log_event(event_name: String, params: Dictionary = {}) -> void:
	if Engine.has_singleton(FIREBASE_ANALYTICS_SINGLETON):
		var fa := Engine.get_singleton(FIREBASE_ANALYTICS_SINGLETON)
		if fa.has_method("logEvent"):
			fa.call("logEvent", event_name, params)
	elif OS.is_debug_build() and not (DisplayServer.get_name() == "headless"):
		print("[analytics] ", event_name, " ", params)


# --- Full-screen ads (interstitial + app open) -----------------------------
func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _ads_today() -> int:
	if GameManager.stats.get("ads_date", "") != GameManager.today():
		GameManager.stats["ads_date"] = GameManager.today()
		GameManager.stats["ads_today"] = 0
	return int(GameManager.stats.get("ads_today", 0))


func fullscreen_gap() -> float:
	var days: int = GameManager.install_days()
	var gap := LiveOps.get_int("ads.interstitial.gapNew", 120)
	if days >= 7:
		gap = LiveOps.get_int("ads.interstitial.gapLoyal", 90)
	elif days >= 2:
		gap = LiveOps.get_int("ads.interstitial.gapWeek", 100)
	return float(max(60, gap))   # guardrail: never below 60 s


func interstitial_allowed(after_loss: bool) -> bool:
	if GameManager.no_ads:
		return false
	if GameManager.is_payer and LiveOps.get_bool("ads.payersNoInterstitials", true):
		return false
	if not LiveOps.get_bool("ads.interstitial.enabled", true):
		return false
	if after_loss and not LiveOps.get_bool("ads.interstitial.afterLoss", true):
		return false
	var start: int = max(LiveOps.get_int("ads.interstitial.startLevel", 4), LiveOps.get_int("ads.graceLevels", 3) + 1)
	if GameManager.levels_played < start:
		return false
	if _now() - _last_fullscreen < fullscreen_gap():
		return false
	if _session_fullscreen >= LiveOps.get_int("ads.interstitial.maxPerSession", 8):
		return false
	if _ads_today() >= min(40, LiveOps.get_int("ads.interstitial.maxPerDay", 30)):   # guardrail: max 40/day
		return false
	if ads and not ads.is_ready("interstitial"):
		ads.call("_load", "interstitial")
		return false
	return true


## Shows an interstitial at a natural break if pacing allows; always calls `done` afterwards.
func maybe_show_interstitial(after_loss: bool, done: Callable) -> void:
	if not interstitial_allowed(after_loss):
		done.call()
		return
	_show_fullscreen("interstitial", done)


func _count_fullscreen(kind: String) -> void:
	_last_fullscreen = _now()
	_session_fullscreen += 1
	GameManager.stats["ads_today"] = _ads_today() + 1
	GameManager.save_game()
	log_event("ad_fullscreen", {"kind": kind})


func _show_fullscreen(kind: String, done: Callable) -> void:
	if ads:
		ads.show_fullscreen(kind, func(shown: bool) -> void:
			if shown:
				_count_fullscreen(kind)
			done.call())
		return
	_count_fullscreen(kind)
	if host and host.has_method("show_simulated_ad"):
		host.show_simulated_ad(kind, func(_ok: bool) -> void: done.call())
	else:
		done.call()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_paused_at = _now()
	elif what == NOTIFICATION_APPLICATION_RESUMED and _paused_at > 0.0:
		var away_h := (_now() - _paused_at) / 3600.0
		_paused_at = 0.0
		if LiveOps.get_bool("ads.appOpen.enabled", true) and away_h >= LiveOps.get_float("ads.appOpen.hoursAway", 4.0) \
				and GameManager.levels_played >= LiveOps.get_int("ads.appOpen.startLevel", 6) and not GameManager.no_ads \
				and _now() - _last_fullscreen >= 60.0 and (ads == null or ads.is_ready("app_open")):
			_show_fullscreen("app_open", func() -> void: pass)


# --- Rewarded videos --------------------------------------------------------
## placement: "skipLevel", "doubleCoins", "freeCoins", "boosters" (hint / watch the solution)
func rewarded_enabled(placement: String) -> bool:
	if not LiveOps.get_bool("ads.rewarded." + placement, true):
		return false
	if placement == "freeCoins":
		return int(GameManager.stats.get("free_coins_today", 0)) < LiveOps.get_int("ads.rewarded.freeCoinsPerDay", 5) \
			or GameManager.stats.get("free_coins_date", "") != GameManager.today()
	return true


func show_rewarded(placement: String, on_reward: Callable) -> void:
	log_event("ad_rewarded_start", {"placement": placement})
	var finish := func(ok: bool) -> void:
		if ok:
			if placement == "freeCoins":
				if GameManager.stats.get("free_coins_date", "") != GameManager.today():
					GameManager.stats["free_coins_date"] = GameManager.today()
					GameManager.stats["free_coins_today"] = 0
				GameManager.stats["free_coins_today"] = int(GameManager.stats.get("free_coins_today", 0)) + 1
			if LiveOps.get_bool("ads.rewardedResetsTimer", true):
				_last_fullscreen = _now()
			log_event("ad_rewarded_done", {"placement": placement})
			on_reward.call()
	if ads:
		ads.show_rewarded(func(ok: bool) -> void:
			if ok:
				finish.call(true)
			elif host and host.has_method("toast"):
				host.toast("The video isn't ready yet. Try again in a moment."))
		return
	if host and host.has_method("show_simulated_ad"):
		host.show_simulated_ad("rewarded", finish)
	else:
		finish.call(true)


# --- Banner -----------------------------------------------------------------
func update_banner(screen: String) -> void:
	if ads:
		ads.set_banner(banner_visible(screen))


func banner_visible(screen: String) -> bool:
	if GameManager.no_ads or not LiveOps.get_bool("ads.banner.enabled", true):
		return false
	if GameManager.levels_played < LiveOps.get_int("ads.banner.startLevel", 5):
		return false
	var where := LiveOps.get_str("ads.banner.screens", "menus")
	if screen == "gameplay":
		return where == "menus_and_game"
	return true


# --- In-app purchases -------------------------------------------------------
func product_price(id: String) -> String:
	# PLUGIN: return the localized price from the billing product details.
	return str(PRODUCTS.get(id, {}).get("test_price", ""))


func purchase(id: String, on_done: Callable = func(_ok: bool) -> void: pass) -> void:
	if not PRODUCTS.has(id):
		on_done.call(false)
		return
	if not store_ready():
		if host and host.has_method("toast"):
			host.toast("The shop opens in the next update!")
		on_done.call(false)
		return
	log_event("iap_start", {"product": id})
	var finish := func(ok: bool) -> void:
		if ok:
			_grant(id)
		on_done.call(ok)
	if Engine.has_singleton(BILLING_SINGLETON):
		# PLUGIN: launch the Play Billing flow; on a verified purchase call finish(true)
		# and acknowledge / consume it.
		finish.call(false)
		return
	if host and host.has_method("show_simulated_purchase"):
		host.show_simulated_purchase(id, PRODUCTS[id], finish)
	else:
		finish.call(true)


func _grant(id: String) -> void:
	if id == "remove_ads":
		GameManager.no_ads = true
		update_banner("menus")
		ads_state_changed.emit()
	if id == "starter_pack":
		GameManager.starter_bought = true
	var g: Dictionary = PRODUCT_GIVES.get(id, {})
	GameManager.coins += int(g.get("coins", 0))
	GameManager.hints += int(g.get("hints", 0))
	GameManager.skips += int(g.get("skips", 0))
	if g.has("skin"):
		GameManager.grant_skin(str(g["skin"]))
	GameManager.mark_payer()
	GameManager.save_game()
	GameManager.currency_changed.emit()
	log_event("iap_done", {"product": id})
	purchase_completed.emit(id)


func restore_purchases() -> void:
	# PLUGIN: query owned purchases and re-grant "remove_ads".
	pass


# --- Review prompt (studio rule) -------------------------------------------
## Ask after the Nth win (rating.firstLevel), then every rating.every wins, only after a win
## with >= rating.minStars, never after a loss. Shown INSTEAD of the full-screen ad that time.
func should_ask_review(stars: int) -> bool:
	if GameManager.rated or not LiveOps.get_bool("rating.enabled", true):
		return false
	if stars < LiveOps.get_int("rating.minStars", 2):
		return false
	var n: int = GameManager.levels_played
	var first := LiveOps.get_int("rating.firstLevel", 3)
	var every: int = max(1, LiveOps.get_int("rating.every", 6))
	return n == first or (n > first and (n - first) % every == 0)


## Called after the player gives 4-5 stars in our own pre-prompt.
func open_store_review() -> void:
	GameManager.rated = true
	GameManager.save_game()
	log_event("review_store")
	if Engine.has_singleton(REVIEW_SINGLETON):
		var r := Engine.get_singleton(REVIEW_SINGLETON)
		# PLUGIN: request + launch the Google Play in-app review flow.
		if r.has_method("launchReviewFlow"):
			r.call("launchReviewFlow")
			return
	OS.shell_open(STORE_URL)


func send_feedback() -> void:
	GameManager.rated = true
	GameManager.save_game()
	log_event("review_feedback")
	OS.shell_open(FEEDBACK_MAIL)
