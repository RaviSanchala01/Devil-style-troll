extends Node
## Real AdMob (Poing Studios plugin v5.1, Google Mobile Ads next-gen SDK).
## Studio.gd owns WHEN ads show (pacing, guardrails); this node only loads and shows them.
##
## Ad unit IDs: put the real ones from admob.google.com in REAL_UNITS. Until then, and always
## in debug builds, Google's official TEST units are used (safe to tap, earn nothing).

signal ad_revenue(format: String, value_usd: float)
signal banner_height_changed(px: int)

const TEST_UNITS := {
	"banner": "ca-app-pub-3940256099942544/6300978111",
	"interstitial": "ca-app-pub-3940256099942544/1033173712",
	"rewarded": "ca-app-pub-3940256099942544/5224354917",
	"app_open": "ca-app-pub-3940256099942544/9257395921",
}
## Trick Door's real AdMob units (app ca-app-pub-9516969566846714~4924495246, created 16 Dec 2026).
## Release builds only; debug/test builds keep Google's test units. Unity Ads bids through AdMob mediation.
const REAL_UNITS := {
	"banner": "ca-app-pub-9516969566846714/4523848027",
	"interstitial": "ca-app-pub-9516969566846714/9231260121",
	"rewarded": "ca-app-pub-9516969566846714/1706112993",
	"app_open": "ca-app-pub-9516969566846714/8892348778",
}
const RETRY_SECONDS := [10.0, 30.0, 60.0, 120.0]

var initialized := false
var interstitial: InterstitialAd
var rewarded: RewardedAd
var app_open: AppOpenAd
var banner: AdView
var banner_wanted := false
var banner_loaded := false
var _retries := {"interstitial": 0, "rewarded": 0, "app_open": 0}
var _loading := {"interstitial": false, "rewarded": false, "app_open": false}
var _app_open_loaded_at := 0.0


static func available() -> bool:
	return OS.get_name() == "Android" and Engine.has_singleton("PoingGodotAdMob")


func unit(format: String) -> String:
	var real: String = REAL_UNITS.get(format, "")
	if real != "" and not OS.is_debug_build():
		return real
	return TEST_UNITS[format]


func using_test_units() -> bool:
	return unit("interstitial") == TEST_UNITS["interstitial"]


# --- Consent (GDPR/UMP) then initialise --------------------------------------
func start() -> void:
	var params := ConsentRequestParameters.new()
	UserMessagingPlatform.consent_information.update(params,
		func() -> void:
			if UserMessagingPlatform.consent_information.get_is_consent_form_available():
				UserMessagingPlatform.load_consent_form(
					func(form: ConsentForm) -> void:
						var status := UserMessagingPlatform.consent_information.get_consent_status()
						if status == ConsentInformation.ConsentStatus.REQUIRED:
							form.show(func(_e: FormError) -> void: _init_sdk())
						else:
							_init_sdk(),
					func(_e: FormError) -> void: _init_sdk())
			else:
				_init_sdk(),
		func(_e: FormError) -> void: _init_sdk())


func show_privacy_options() -> void:
	UserMessagingPlatform.show_privacy_options_form(func(_e: FormError) -> void: pass)


func _init_sdk() -> void:
	if initialized:
		return
	var listener := OnInitializationCompleteListener.new()
	listener.on_initialization_complete = func(_s: InitializationStatus) -> void:
		initialized = true
		print("[ads] AdMob ready (test units: %s)" % using_test_units())
		_load("interstitial")
		_load("rewarded")
		_load("app_open")
		if banner_wanted:
			set_banner(true)
	MobileAds.set_request_configuration(RequestConfiguration.new())
	MobileAds.initialize(listener)


# --- Loading with back-off ----------------------------------------------------
func _load(format: String) -> void:
	if not initialized or _loading[format]:
		return
	_loading[format] = true
	var fail := func(err: LoadAdError) -> void:
		_loading[format] = false
		print("[ads] %s failed to load: %s" % [format, err.message])
		var wait: float = RETRY_SECONDS[min(_retries[format], RETRY_SECONDS.size() - 1)]
		_retries[format] += 1
		get_tree().create_timer(wait).timeout.connect(func() -> void: _load(format))
	match format:
		"interstitial":
			var cb := InterstitialAdLoadCallback.new()
			cb.on_ad_loaded = func(ad: InterstitialAd) -> void:
				interstitial = ad
				ad.on_ad_paid = func(v: AdValue) -> void: _paid("interstitial", v)
				_loaded(format)
			cb.on_ad_failed_to_load = fail
			InterstitialAdLoader.new().load(unit(format), AdRequest.new(), cb)
		"rewarded":
			var cb := RewardedAdLoadCallback.new()
			cb.on_ad_loaded = func(ad: RewardedAd) -> void:
				rewarded = ad
				ad.on_ad_paid = func(v: AdValue) -> void: _paid("rewarded", v)
				_loaded(format)
			cb.on_ad_failed_to_load = fail
			RewardedAdLoader.new().load(unit(format), AdRequest.new(), cb)
		"app_open":
			var cb := AppOpenAdLoadCallback.new()
			cb.on_ad_loaded = func(ad: AppOpenAd) -> void:
				app_open = ad
				_app_open_loaded_at = Time.get_unix_time_from_system()
				ad.on_ad_paid = func(v: AdValue) -> void: _paid("app_open", v)
				_loaded(format)
			cb.on_ad_failed_to_load = fail
			AppOpenAdLoader.new().load(unit(format), AdRequest.new(), cb)


func _loaded(format: String) -> void:
	_loading[format] = false
	_retries[format] = 0
	print("[ads] %s loaded" % format)


func _paid(format: String, v: AdValue) -> void:
	ad_revenue.emit(format, float(v.value_micros) / 1000000.0)


# --- Full-screen ---------------------------------------------------------------
func is_ready(format: String) -> bool:
	match format:
		"interstitial":
			return interstitial != null
		"rewarded":
			return rewarded != null
		"app_open":
			# app-open ads expire after 4 hours
			return app_open != null and Time.get_unix_time_from_system() - _app_open_loaded_at < 4 * 3600
	return false


## done(shown: bool)
func show_fullscreen(format: String, done: Callable) -> void:
	if not is_ready(format):
		_load(format)
		done.call(false)
		return
	var ad: Object = interstitial if format == "interstitial" else app_open
	var finished := [false]
	var finish := func(shown: bool) -> void:
		if finished[0]:
			return
		finished[0] = true
		ad.destroy()
		if format == "interstitial":
			interstitial = null
		else:
			app_open = null
		_load(format)
		AudioServer.set_bus_mute(0, false)
		done.call(shown)
	var cbs := FullScreenContentCallback.new()
	cbs.on_ad_dismissed_full_screen_content = func() -> void: finish.call(true)
	cbs.on_ad_failed_to_show_full_screen_content = func(_e: AdError) -> void: finish.call(false)
	ad.full_screen_content_callback = cbs
	AudioServer.set_bus_mute(0, true)
	ad.show()


## done(rewarded: bool). The reward is only given after the user earned it.
func show_rewarded(done: Callable) -> void:
	if rewarded == null:
		_load("rewarded")
		done.call(false)
		return
	var ad := rewarded
	var earned := [false]
	var finished := [false]
	var finish := func() -> void:
		if finished[0]:
			return
		finished[0] = true
		ad.destroy()
		rewarded = null
		_load("rewarded")
		AudioServer.set_bus_mute(0, false)
		done.call(earned[0])
	var cbs := FullScreenContentCallback.new()
	cbs.on_ad_dismissed_full_screen_content = func() -> void: finish.call()
	cbs.on_ad_failed_to_show_full_screen_content = func(_e: AdError) -> void: finish.call()
	ad.full_screen_content_callback = cbs
	var listener := OnUserEarnedRewardListener.new()
	listener.on_user_earned_reward = func(_item: RewardedItem) -> void: earned[0] = true
	AudioServer.set_bus_mute(0, true)
	ad.show(listener)


# --- Banner (anchored adaptive, bottom of the screen) ------------------------------
func set_banner(on: bool) -> void:
	banner_wanted = on
	if not initialized:
		return
	if on:
		if banner == null:
			var size := AdSize.get_current_orientation_anchored_adaptive_banner_ad_size(AdSize.FULL_WIDTH)
			banner = AdView.new(unit("banner"), size, AdPosition.BOTTOM)
			var l := AdListener.new()
			l.on_ad_loaded = func() -> void:
				banner_loaded = true
				if banner_wanted:
					banner.show()
					banner_height_changed.emit(banner.get_height_in_pixels())
				else:
					banner.hide()
			l.on_ad_failed_to_load = func(err: LoadAdError) -> void:
				print("[ads] banner failed: ", err.message)
				banner_height_changed.emit(0)
			banner.ad_listener = l
			banner.on_ad_paid = func(v: AdValue) -> void: _paid("banner", v)
			banner.load_ad(AdRequest.new())
		elif banner_loaded:
			banner.show()
			banner_height_changed.emit(banner.get_height_in_pixels())
	elif banner != null:
		banner.hide()
		banner_height_changed.emit(0)
