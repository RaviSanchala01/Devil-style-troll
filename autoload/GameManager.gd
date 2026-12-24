extends Node
## Player progress for Trick Door: coins, hints, skips, skins, level stars + deaths,
## daily challenge, 7-day login calendar and the JSON save.

signal currency_changed
signal progress_changed
signal settings_changed

const SAVE_PATH := "user://save_data.json"
const SAVE_VERSION := 1
const START_COINS := 100
const START_HINTS := 3
const START_SKIPS := 1

## Skins: id -> {name, price (coins, 0 = free, -1 = shop pack only), body, accent, style}
const SKINS := {
	"blob": {"name": "Blobby", "price": 0, "body": "#FFFFFF", "accent": "#2B1B33", "style": "plain"},
	"imp": {"name": "Lil' Imp", "price": 400, "body": "#FF5A5F", "accent": "#7A0010", "style": "horns"},
	"ninja": {"name": "Ninja", "price": 600, "body": "#2E2E3A", "accent": "#E53935", "style": "band"},
	"frog": {"name": "Froggo", "price": 800, "body": "#7BD389", "accent": "#1E6B34", "style": "frog"},
	"ghost": {"name": "Boo", "price": 1000, "body": "#E8F1FF", "accent": "#5C6BC0", "style": "ghost"},
	"robo": {"name": "Robo", "price": 1500, "body": "#B0BEC5", "accent": "#00ACC1", "style": "antenna"},
	"cat": {"name": "Kitty", "price": 2000, "body": "#FFB74D", "accent": "#6D4C41", "style": "ears"},
	"gold": {"name": "Golden One", "price": -1, "body": "#FFD54F", "accent": "#B8860B", "style": "crown"},
}
const SKIN_ORDER := ["blob", "imp", "ninja", "frog", "ghost", "robo", "cat", "gold"]

# --- Saved state -----------------------------------------------------------
var coins: int = START_COINS
var hints: int = START_HINTS
var skips: int = START_SKIPS
var skin: String = "blob"
var owned_skins: Array = ["blob"]
var level_stars: Dictionary = {}         # "1" -> 3
var level_deaths: Dictionary = {}        # deaths on the current attempt of a level ("1", "daily")
var best_deaths: Dictionary = {}         # fewest deaths a level was ever cleared with
var unlocked: int = 1
var total_deaths: int = 0
var sound_on: bool = true
var music_on: bool = true
var haptics_on: bool = true
var no_ads: bool = false
var is_payer: bool = false
var starter_bought: bool = false
var rated: bool = false
var first_play_unix: int = 0
var levels_played: int = 0               # levels WON (ad + review pacing, Live Ops engagement)
var sessions: int = 0
var tutorial_done: bool = false
var daily: Dictionary = {"last_done": "", "streak": 0, "best": 0}
var login: Dictionary = {"last_date": "", "day": 0}
var stats: Dictionary = {"wins": 0, "skips_used": 0, "hints_used": 0, "daily_wins": 0}


## Test builds (the GitHub test APK is a debug build) open rooms up to here, so new rooms can
## be tried without playing everything before them. Release/Play builds are never affected.
const TEST_UNLOCK := 40


func _ready() -> void:
	load_game()
	if OS.is_debug_build() and not OS.get_cmdline_user_args().has("--selftest") and not Engine.is_editor_hint():
		unlocked = maxi(unlocked, TEST_UNLOCK)
	if first_play_unix == 0:
		first_play_unix = now()
		coins = LiveOps.get_int("economy.startCoins", START_COINS)
		hints = LiveOps.get_int("puzzle.hintFree", START_HINTS)
		save_game()
	sessions += 1


func now() -> int:
	return int(Time.get_unix_time_from_system())


# --- Levels -----------------------------------------------------------------
## The game is endless: there's always a next room.
func level_count() -> int:
	return 1 << 30


func stars_for(n: int) -> int:
	return int(level_stars.get(str(n), 0))


func total_stars() -> int:
	var t := 0
	for k in level_stars:
		t += int(level_stars[k])
	return t


func is_cleared(n: int) -> bool:
	return level_stars.has(str(n))


func next_level() -> int:
	return unlocked


func all_cleared() -> bool:
	return false


func deaths_on(key: String) -> int:
	return int(level_deaths.get(key, 0))


func record_death(key: String) -> int:
	var d := deaths_on(key) + 1
	level_deaths[key] = d
	total_deaths += 1
	save_game()
	return d


## Stars by deaths on this attempt (Live Ops can loosen it). Hard rooms allow twice as many.
func stars_for_deaths(d: int, hard: bool = false) -> int:
	var m := 2 if hard else 1
	if d <= LiveOps.get_int("trickdoor.star3Deaths", 3) * m:
		return 3
	if d <= LiveOps.get_int("trickdoor.star2Deaths", 8) * m:
		return 2
	return 1


## Applies a cleared level. key = "7" or "daily". Returns reward info for the result screen.
func finish_level(key: String, skipped: bool = false) -> Dictionary:
	var d := deaths_on(key)
	var hard := key != "daily" and Levels.is_hard(int(key))
	var rage: bool = key != "daily" and not hard and bool(Levels.get_level(int(key)).get("rage", false))
	var stars := 1 if skipped else stars_for_deaths(d, hard or rage)   # rage rooms: same lenient stars as hard
	var res := {"deaths": d, "stars": stars, "coins": 0, "first": false, "streak_bonus": 0, "skipped": skipped, "hard": hard}
	levels_played += 1
	stats["wins"] = int(stats.get("wins", 0)) + 1
	level_deaths.erase(key)
	if key == "daily":
		if is_daily_done():
			res["coins"] = 20
		else:
			var sb := _complete_daily()
			res["streak_bonus"] = sb
			res["coins"] = LiveOps.get_int("daily.reward", 150) + sb
			stats["daily_wins"] = int(stats.get("daily_wins", 0)) + 1
	else:
		var n := int(key)
		var first := not is_cleared(n)
		res["first"] = first
		if skipped:
			res["coins"] = 0
		elif first:
			res["coins"] = LiveOps.get_int("economy.coinsPerWin", 30) + stars * LiveOps.get_int("economy.coinsPerStar", 10)
			if hard:
				res["coins"] = int(res["coins"]) * LiveOps.get_int("trickdoor.hardCoinsMultiplier", 3)
		else:
			res["coins"] = 10 + (5 if stars > stars_for(n) else 0)
		if stars > stars_for(n) or first:
			level_stars[str(n)] = maxi(stars, stars_for(n))
		if not skipped:
			best_deaths[str(n)] = mini(int(best_deaths.get(str(n), 9999)), d)
		if n >= unlocked:
			unlocked = n + 1
	coins += int(res["coins"])
	save_game()
	currency_changed.emit()
	progress_changed.emit()
	return res


## Daily challenge: a mirrored room, the same for everybody on a UTC day.
func daily_unlocked() -> bool:
	return LiveOps.get_bool("features.dailyChallenge", true) and unlocked > LiveOps.get_int("trickdoor.dailyMinLevel", 3)


func daily_level() -> Dictionary:
	var dn := _day_number(today())
	var hand := Levels.all()
	var src: Dictionary = hand[posmod(dn * 7 + 3, hand.size())]
	var lv := World.mirror_level(src)
	lv["daily"] = true
	lv["name"] = "Daily Mirror: " + str(src["name"])
	return lv


# --- Currency / items ---------------------------------------------------------
func add_coins(n: int) -> void:
	coins += n
	save_game()
	currency_changed.emit()


func spend_coins(n: int) -> bool:
	if coins < n:
		return false
	coins -= n
	save_game()
	currency_changed.emit()
	return true


func add_items(h: int, s: int) -> void:
	hints += h
	skips += s
	save_game()
	currency_changed.emit()


func use_hint() -> bool:
	if hints <= 0:
		return false
	hints -= 1
	stats["hints_used"] = int(stats.get("hints_used", 0)) + 1
	save_game()
	currency_changed.emit()
	return true


func use_skip() -> bool:
	if skips <= 0:
		return false
	skips -= 1
	stats["skips_used"] = int(stats.get("skips_used", 0)) + 1
	save_game()
	currency_changed.emit()
	return true


func owns_skin(id: String) -> bool:
	return owned_skins.has(id)


func buy_skin(id: String) -> bool:
	if owns_skin(id):
		return true
	var price := int(SKINS[id]["price"])
	if price < 0 or not spend_coins(price):
		return false
	owned_skins.append(id)
	skin = id
	save_game()
	progress_changed.emit()
	Studio.log_event("skin_buy", {"skin": id})
	return true


func grant_skin(id: String) -> void:
	if not owns_skin(id):
		owned_skins.append(id)
	skin = id
	save_game()
	progress_changed.emit()


func equip_skin(id: String) -> void:
	if owns_skin(id):
		skin = id
		save_game()
		progress_changed.emit()


func set_sound(on: bool) -> void:
	sound_on = on
	save_game()
	settings_changed.emit()


func mark_payer() -> void:
	is_payer = true
	save_game()
	LiveOps.recompute()


# --- Dates / engagement -----------------------------------------------------
func today() -> String:
	return Time.get_date_string_from_system(true)  # UTC, matches Live Ops schedules


func _day_number(date: String) -> int:
	if date == "":
		return -99999
	return int(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400)


func install_days() -> int:
	return int((Time.get_unix_time_from_system() - first_play_unix) / 86400.0)


func engagement() -> String:
	var per_day := float(levels_played) / float(maxi(1, install_days() + 1))
	if per_day < 3.0:
		return "light"
	if per_day >= 15.0:
		return "heavy"
	return "normal"


# --- Daily challenge (studio rule) -------------------------------------------
func is_daily_done() -> bool:
	return daily.get("last_done", "") == today()


func daily_streak() -> int:
	var gap := _day_number(today()) - _day_number(daily.get("last_done", ""))
	return int(daily.get("streak", 0)) if gap <= 1 else 0


func _complete_daily() -> int:
	if is_daily_done():
		return 0
	var streak := daily_streak() + 1
	daily["streak"] = streak
	daily["best"] = maxi(int(daily.get("best", 0)), streak)
	daily["last_done"] = today()
	var marks := [3, 7, 14, 30]
	var rewards: Array = LiveOps.get_list("streak.rewards", [100, 300, 700, 1500])
	for i in marks.size():
		if streak == marks[i] and i < rewards.size():
			hints += i + 1
			return int(rewards[i])
	return 0


## 7-day login calendar. Returns {} if already claimed today.
func check_login_reward() -> Dictionary:
	if not LiveOps.get_bool("features.loginCalendar", true):
		return {}
	if login.get("last_date", "") == today():
		return {}
	var gap := _day_number(today()) - _day_number(login.get("last_date", ""))
	var day := int(login.get("day", 0))
	day = (day % 7) + 1 if gap == 1 else 1
	var rewards: Array = LiveOps.get_list("login.rewards", [40, 60, 80, 100, 130, 160, 250])
	var amount := int(rewards[mini(day - 1, rewards.size() - 1)])
	return {"day": day, "coins": amount, "hints": 2 if day == 7 else 0}


func claim_login_reward(info: Dictionary, multiplier: int = 1) -> void:
	login["last_date"] = today()
	login["day"] = int(info.get("day", 1))
	coins += int(info.get("coins", 0)) * multiplier
	hints += int(info.get("hints", 0))
	save_game()
	currency_changed.emit()


# --- Save / load -------------------------------------------------------------
func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION, "coins": coins, "hints": hints, "skips": skips, "skin": skin,
		"owned_skins": owned_skins, "level_stars": level_stars, "level_deaths": level_deaths,
		"best_deaths": best_deaths, "unlocked": unlocked, "total_deaths": total_deaths,
		"sound_on": sound_on, "music_on": music_on, "haptics_on": haptics_on, "no_ads": no_ads, "is_payer": is_payer, "starter_bought": starter_bought,
		"rated": rated, "first_play_unix": first_play_unix, "levels_played": levels_played,
		"sessions": sessions, "tutorial_done": tutorial_done, "daily": daily, "login": login, "stats": stats,
	}


func save_game() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict(), "\t"))


func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		push_warning("Save file unreadable, starting fresh")
		return
	coins = int(d.get("coins", coins))
	hints = int(d.get("hints", hints))
	skips = int(d.get("skips", skips))
	skin = str(d.get("skin", skin))
	owned_skins = []
	for s in d.get("owned_skins", ["blob"]):
		if SKINS.has(str(s)):
			owned_skins.append(str(s))
	if not owned_skins.has("blob"):
		owned_skins.append("blob")
	if not owned_skins.has(skin):
		skin = "blob"
	level_stars = {}
	for k in d.get("level_stars", {}):
		level_stars[str(k)] = int(d["level_stars"][k])
	level_deaths = {}
	for k in d.get("level_deaths", {}):
		level_deaths[str(k)] = int(d["level_deaths"][k])
	best_deaths = {}
	for k in d.get("best_deaths", {}):
		best_deaths[str(k)] = int(d["best_deaths"][k])
	unlocked = int(d.get("unlocked", 1))
	total_deaths = int(d.get("total_deaths", 0))
	sound_on = bool(d.get("sound_on", true))
	music_on = bool(d.get("music_on", true))
	haptics_on = bool(d.get("haptics_on", true))
	no_ads = bool(d.get("no_ads", false))
	is_payer = bool(d.get("is_payer", false))
	starter_bought = bool(d.get("starter_bought", false))
	rated = bool(d.get("rated", false))
	first_play_unix = int(d.get("first_play_unix", 0))
	levels_played = int(d.get("levels_played", 0))
	sessions = int(d.get("sessions", 0))
	tutorial_done = bool(d.get("tutorial_done", false))
	daily = d.get("daily", daily)
	login = d.get("login", login)
	stats = d.get("stats", stats)


func reset_progress() -> void:
	var keep := [is_payer, no_ads, starter_bought, first_play_unix, owned_skins.duplicate(), skin]
	coins = START_COINS
	hints = START_HINTS
	skips = START_SKIPS
	level_stars = {}
	level_deaths = {}
	best_deaths = {}
	unlocked = 1
	total_deaths = 0
	levels_played = 0
	tutorial_done = false
	daily = {"last_done": "", "streak": 0, "best": 0}
	stats = {"wins": 0, "skips_used": 0, "hints_used": 0, "daily_wins": 0}
	is_payer = keep[0]          # purchases survive a progress reset
	no_ads = keep[1]
	starter_bought = keep[2]
	first_play_unix = keep[3]
	owned_skins = keep[4]
	skin = keep[5]
	save_game()
	currency_changed.emit()
	progress_changed.emit()
