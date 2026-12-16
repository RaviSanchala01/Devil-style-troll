extends Node
## Snug Live Ops client (port of LiveOpsResolver.kt, see claude/liveops-connect-a-game.md).
## Golden rule: the game never depends on the server. Built-in defaults always work,
## the last download is cached, downloads run in the background with a 5 s timeout.

signal updated

const GAME_ID := "trickdoor"
const BASE_URL := "https://snug-liveops.vercel.app"
const CACHE_PATH := "user://liveops_cache.json"
const APP_VERSION_CODE := 1
const BUILD_STAMP := "local"   # CI replaces this with the run number

## Built-in defaults. MUST match the game's entry in snug-liveops games.ts.
const DEFAULTS := {
	"liveops.enabled": true,
	"liveops.refreshHours": 6,
	"maintenance.enabled": false,
	"maintenance.message": "We're fixing something. Back soon!",
	"update.minVersionCode": 0,
	"update.mode": "soft",
	"update.message": "A new version of Trick Door is ready.",
	"announce.enabled": false,
	"announce.title": "",
	"announce.text": "",
	"announce.button": "",
	"announce.link": "",
	# Full-screen ads: only after a cleared room (never mid-level), or as a "breather"
	# every trickdoor.adEveryDeaths deaths (same 60 s+ gap guardrails).
	"ads.interstitial.enabled": true,
	"ads.interstitial.startLevel": 4,
	"ads.graceLevels": 3,
	"ads.interstitial.gapNew": 120,
	"ads.interstitial.gapWeek": 100,
	"ads.interstitial.gapLoyal": 90,
	"ads.interstitial.afterLoss": true,
	"ads.interstitial.maxPerSession": 8,
	"ads.interstitial.maxPerDay": 30,
	"ads.payersNoInterstitials": true,
	"ads.rewardedResetsTimer": true,
	# Videos
	"ads.rewarded.skipLevel": true,
	"ads.rewarded.boosters": true,
	"ads.rewarded.doubleCoins": true,
	"ads.rewarded.freeCoins": true,
	"ads.rewarded.freeCoinsPerDay": 5,
	# Banner / app open
	"ads.banner.enabled": true,
	"ads.banner.startLevel": 3,
	"ads.banner.screens": "menus",
	"ads.appOpen.enabled": true,
	"ads.appOpen.hoursAway": 4,
	"ads.appOpen.startLevel": 5,
	# Economy
	"economy.startCoins": 100,
	"economy.coinsPerWin": 30,
	"economy.coinsPerStar": 10,
	"economy.videoCoins": 100,
	# Shop
	"shop.removeAdsProductId": "remove_ads",
	"shop.notEnoughCoinsOpensShop": true,
	"shop.starterPack.enabled": true,
	# Daily + rewards (studio rule)
	"features.dailyChallenge": true,
	"features.loginCalendar": true,
	"daily.reward": 150,
	"streak.rewards": [100, 300, 700, 1500],
	"login.rewards": [40, 60, 80, 100, 130, 160, 250],
	"rewards.doubleWithVideo": true,
	# Rating (studio rule): after the 3rd cleared room with 2+ stars, then every 6
	"rating.enabled": true,
	"rating.firstLevel": 3,
	"rating.every": 6,
	"rating.minStars": 2,
	# Difficulty / fairness
	"difficulty.skipAfterLosses": 8,
	# Family A: hints
	"puzzle.hintFree": 3,
	"puzzle.hintPrice": 120,
	# Look
	"theme.active": "default",
	"sound.default": true,
	# Game extras (trickdoor.*)
	"trickdoor.star3Deaths": 3,
	"trickdoor.star2Deaths": 8,
	"trickdoor.skipPrice": 300,
	"trickdoor.tipAfterDeaths": 3,
	"trickdoor.solutionAfterDeaths": 5,
	"trickdoor.adEveryDeaths": 15,
	"trickdoor.respawnDelay": 0.25,
	"trickdoor.dailyMinLevel": 3,
	"trickdoor.mercyAfterDeaths": 20,
	# Endless: hard multi-story tower at room 15, then every difficulty.hardEvery rooms
	"difficulty.hardEvery": 7,
	"trickdoor.hardStart": 15,
	"trickdoor.hardCoinsMultiplier": 3,
	"trickdoor.controlsSideDp": 34.0,
	"trickdoor.controlsBottomDp": 30.0,
}

var payload: Dictionary = {}
var values: Dictionary = DEFAULTS.duplicate(true)
var version: int = 0
var revision: int = 0
var _http: HTTPRequest
var _last_fetch := 0.0
var _busy := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_cache()
	recompute()
	_http = HTTPRequest.new()
	_http.timeout = 5.0
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	refresh.call_deferred(OS.is_debug_build())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		refresh(OS.is_debug_build())


## Downloads settings in the background. Debug builds use the "test" channel.
func refresh(force: bool = false) -> void:
	if _busy or _http == null:
		return
	if (DisplayServer.get_name() == "headless") or OS.get_cmdline_user_args().has("--offline"):
		return
	var hours := float(get_int("liveops.refreshHours", 6))
	if not force and Time.get_unix_time_from_system() - _last_fetch < hours * 3600.0:
		return
	var url := "%s/api/v1/config/%s" % [BASE_URL, GAME_ID]
	if OS.is_debug_build():
		url += "?channel=test"
	_busy = true
	var err := _http.request(url)
	if err != OK:
		_busy = false


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	_last_fetch = Time.get_unix_time_from_system()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY or int(parsed.get("schema", 0)) != 1:
		return
	payload = parsed
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(body.get_string_from_utf8())
	recompute()


func _load_cache() -> void:
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		payload = parsed


# --- Resolver (exact order from the Live Ops doc, step 3) ------------------
func recompute() -> void:
	values = resolve(payload, player_context())
	version = int(payload.get("version", 0))
	revision += 1
	updated.emit()


func player_context() -> Dictionary:
	return {
		"country": country_code(),
		"installDays": GameManager.install_days(),
		"payer": GameManager.is_payer,
		"engagement": GameManager.engagement(),
		"appVersion": APP_VERSION_CODE,
		"today": Time.get_date_string_from_system(true),
	}


static func country_code() -> String:
	var loc := OS.get_locale()  # e.g. "en_US"
	var parts := loc.split("_")
	return parts[1].to_upper() if parts.size() > 1 else ""


## Pure function: payload + player -> values. Unit-tested by tests/selftest.
static func resolve(p: Dictionary, ctx: Dictionary) -> Dictionary:
	var v: Dictionary = DEFAULTS.duplicate(true)
	var server: Dictionary = p.get("values", {})
	for k in server:
		v[k] = server[k]
	var tiers: Dictionary = p.get("countryTiers", {})
	var tier := "T3"
	var cc: String = ctx.get("country", "")
	if cc in tiers.get("T1", []):
		tier = "T1"
	elif cc in tiers.get("T2", []):
		tier = "T2"
	# 2. segments, in order, later wins
	for seg in p.get("segments", []):
		if not bool(seg.get("enabled", false)):
			continue
		if _segment_matches(seg.get("when", {}), ctx, tier):
			var sv: Dictionary = seg.get("values", {})
			for k in sv:
				v[k] = sv[k]
	# 3. schedules (UTC dates, inclusive)
	var today: String = ctx.get("today", "")
	for sch in p.get("schedules", []):
		if bool(sch.get("enabled", false)) and str(sch.get("from", "")) <= today and today <= str(sch.get("to", "")):
			var schv: Dictionary = sch.get("values", {})
			for k in schv:
				v[k] = schv[k]
	# 4. Firebase A/B overrides (only values whose source is REMOTE)
	var ab: Dictionary = p.get("abKeys", {})
	var studio := _studio()
	if studio != null:
		for k in ab:
			var fb: Variant = studio.call("firebase_remote_value", str(ab[k]))
			if fb != null:
				v[k] = fb
	# 5. kill switch
	if not bool(v.get("liveops.enabled", true)):
		v = DEFAULTS.duplicate(true)
		v["liveops.enabled"] = false
	return v


static func _studio() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("Studio")


static func _segment_matches(when: Dictionary, ctx: Dictionary, tier: String) -> bool:
	if when.has("countryTiers") and not (tier in when["countryTiers"]):
		return false
	var days := int(ctx.get("installDays", 0))
	if when.has("installDaysMin") and days < int(when["installDaysMin"]):
		return false
	if when.has("installDaysMax") and days > int(when["installDaysMax"]):
		return false
	if when.has("payer"):
		var want_payer: bool = str(when["payer"]) == "payer"
		if want_payer != bool(ctx.get("payer", false)):
			return false
	if when.has("engagement") and not (str(ctx.get("engagement", "light")) in when["engagement"]):
		return false
	var ver := int(ctx.get("appVersion", 0))
	if when.has("appVersionMin") and ver < int(when["appVersionMin"]):
		return false
	if when.has("appVersionMax") and ver > int(when["appVersionMax"]):
		return false
	return true


# --- Typed getters ----------------------------------------------------------
func get_bool(key: String, def: bool) -> bool:
	var x: Variant = values.get(key, def)
	return bool(x) if (typeof(x) == TYPE_BOOL or typeof(x) == TYPE_INT or typeof(x) == TYPE_FLOAT) else def


func get_int(key: String, def: int) -> int:
	var x: Variant = values.get(key, def)
	return int(x) if (typeof(x) == TYPE_INT or typeof(x) == TYPE_FLOAT) else def


func get_float(key: String, def: float) -> float:
	var x: Variant = values.get(key, def)
	return float(x) if (typeof(x) == TYPE_INT or typeof(x) == TYPE_FLOAT) else def


func get_str(key: String, def: String) -> String:
	var x: Variant = values.get(key, def)
	return str(x) if typeof(x) == TYPE_STRING else def


func get_list(key: String, def: Array) -> Array:
	var x: Variant = values.get(key, def)
	return x if typeof(x) == TYPE_ARRAY and (x as Array).size() > 0 else def


func status_line() -> String:
	return "build #%s · live settings v%d" % [BUILD_STAMP, version]
