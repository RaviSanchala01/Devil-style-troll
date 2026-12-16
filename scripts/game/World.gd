class_name World
extends RefCounted
## Deterministic troll-platformer simulation (no nodes, no drawing).
## WorldView draws it; the touch controls, the Bot and the self-test drive it with step().
##
## A level is a 32x18 tile room. Map characters:
##   #  solid block            ^ v < >  spikes (pointing up / down / left / right)
##   P  player start           D  exit door           X  fake door (it bites)
##   a-z  tiles of a trap group (what they are + what happens is in the level's "g" and "t")
##
## Group kinds ("g"):  block · hidden (appears later) · fake (looks solid, isn't) · ghost (solid,
##   invisible) · spike:dir (visible) · hspike:dir (hidden until "pop") · spring:<speed px/s>
##   · fakespike:dir (looks deadly, harmless) · vspring:<speed> (a spring that looks like one)
## Traps ("t"): {"if": [x0,y0,x1,y1]} zone (player centre, tiles, inclusive) or {"touch": "a"}
##   or {"stand": "a"} (standing on it)
##   or {"start": true}; optional "air" (only while jumping), "deaths" (only from the Nth try),
##   "maxdeaths" (only before the Nth try), "delay" (s), "do": list of effects:
##   ["drop", g] · ["move", g, dx, dy, tiles_per_s] · ["show", g] · ["hide", g] · ["pop", g]
##   ["door", x, y] (door runs to a new cell) · ["saw", id] (starts a saw)

const T := 60.0
const COLS := 32
const ROWS := 18
const DT := 1.0 / 120.0
const PW := 34.0
const PH := 46.0
const RUN := 330.0
const ACCEL := 3600.0
const DECEL := 4200.0
const AIR_ACCEL := 2600.0
const GRAV := 3000.0
const JUMP_V := 960.0
const MAX_FALL := 1500.0
const COYOTE := 0.08
const BUFFER := 0.12
const DOOR_SPEED := 1100.0

var level: Dictionary
var deaths_before := 0          # how many times the player already died on this level
var mercy := false              # Live Ops: easier after many losses (remove the "maxdeaths" gotchas)

var solid: PackedByteArray      # static tiles: 1 solid
var spikes: Array = []          # static spikes [{cell, dir}]
var groups: Dictionary = {}     # id -> group state
var traps: Array = []
var saws: Array = []
var door := {}
var fake_doors: Array = []

var pos := Vector2.ZERO          # player top-left (px)
var vel := Vector2.ZERO
var on_ground := false
var ground_group := ""
var facing := 1
var coyote := 0.0
var buffer := 0.0
var jumping := false
var _jump_prev := false
var time := 0.0
var dead := false
var won := false
var death_cause := ""
var death_pos := Vector2.ZERO
var events: Array = []          # drained by the view: [name, Vector2 pos]
var start_pos := Vector2.ZERO


func setup(lv: Dictionary, deaths: int = 0, easy: bool = false) -> void:
	level = lv
	deaths_before = deaths
	mercy = easy
	solid = PackedByteArray()
	solid.resize(COLS * ROWS)
	spikes = []
	groups = {}
	saws = []
	fake_doors = []
	door = {}
	var gdefs: Dictionary = lv.get("g", {})
	var rows: Array = lv["map"]
	for y in ROWS:
		var row: String = rows[y]
		for x in COLS:
			var ch := row[x]
			var cell := Vector2i(x, y)
			match ch:
				"#":
					solid[y * COLS + x] = 1
				"^", "v", "<", ">":
					spikes.append({"cell": cell, "dir": {"^": "up", "v": "down", "<": "left", ">": "right"}[ch]})
				"P":
					start_pos = Vector2(x * T + (T - PW) / 2.0, (y + 1) * T - PH)
				"D":
					door = {"pos": Vector2(x * T, y * T), "target": Vector2(x * T, y * T)}
				"X":
					fake_doors.append(Vector2(x * T, y * T))
				_:
					if ch >= "a" and ch <= "z":
						if not groups.has(ch):
							groups[ch] = _new_group(ch, str(gdefs.get(ch, "block")))
						groups[ch]["cells"].append(cell)
	traps = []
	for td in lv.get("t", []):
		var t: Dictionary = td.duplicate(true)
		t["fired"] = false
		t["timer"] = -1.0
		traps.append(t)
	for sd in lv.get("saws", []):
		var path: Array = []
		for p in sd["path"]:
			path.append(Vector2((float(p[0]) + 0.5) * T, (float(p[1]) + 0.5) * T))
		saws.append({"id": sd["id"], "path": path, "pos": path[0], "idx": 1 % path.size(),
			"speed": float(sd.get("speed", 6.0)) * T, "r": float(sd.get("r", 0.45)) * T,
			"active": bool(sd.get("start", false)), "hidden": bool(sd.get("hidden", false)),
			"loop": bool(sd.get("loop", true)), "spin": 0.0})
	pos = start_pos
	vel = Vector2.ZERO
	on_ground = true
	ground_group = ""
	facing = 1
	coyote = 0.0
	buffer = 0.0
	jumping = false
	_jump_prev = false
	time = 0.0
	dead = false
	won = false
	death_cause = ""
	events = []
	for t in traps:
		if t.get("start", false) and _trap_active(t):
			_arm(t)


func _new_group(id: String, def: String) -> Dictionary:
	var parts := def.split(":")
	var kind := parts[0]
	var g := {"id": id, "kind": kind, "cells": [], "offset": Vector2.ZERO, "vel": Vector2.ZERO,
		"target": Vector2.ZERO, "mode": "", "speed": 0.0, "delta": Vector2.ZERO,
		"solid": true, "visible": true, "hazard": false, "dir": "up", "rise": 1.0, "bounce": 0.0, "revealed": 0.0}
	match kind:
		"hidden":
			g["solid"] = false
			g["visible"] = false
		"fake":
			g["solid"] = false
		"ghost":
			g["visible"] = false
		"spike":
			g["solid"] = false
			g["hazard"] = true
			g["dir"] = parts[1] if parts.size() > 1 else "up"
		"fakespike":
			g["solid"] = false
			g["dir"] = parts[1] if parts.size() > 1 else "up"
		"hspike":
			g["solid"] = false
			g["visible"] = false
			g["rise"] = 0.0
			g["dir"] = parts[1] if parts.size() > 1 else "up"
		"spring", "vspring":
			g["bounce"] = float(parts[1]) if parts.size() > 1 else 1500.0
	return g


# --- Main step -----------------------------------------------------------------
## dir: -1 / 0 / 1, jump: button held.
func step(dir: int, jump: bool) -> void:
	if dead or won:
		return
	time += DT
	if jump and not _jump_prev:
		buffer = BUFFER
	_jump_prev = jump
	if dir != 0:
		facing = dir
	var target := dir * RUN
	var a := (ACCEL if on_ground else AIR_ACCEL) if dir != 0 else (DECEL if on_ground else AIR_ACCEL)
	vel.x = move_toward(vel.x, target, a * DT)
	if on_ground:
		coyote = COYOTE
	else:
		coyote -= DT
	if buffer > 0.0:
		buffer -= DT
		if coyote > 0.0:
			vel.y = -JUMP_V
			buffer = 0.0
			coyote = 0.0
			on_ground = false
			jumping = true
			events.append(["jump", center()])
	if jumping and not jump and vel.y < 0.0:
		vel.y *= 0.45
		jumping = false
	if vel.y >= 0.0:
		jumping = false
	vel.y = minf(vel.y + GRAV * DT, MAX_FALL)

	_update_traps()
	_update_groups()
	_update_saws()
	_update_door()
	_carry()
	_push_out_of_groups()
	if dead:
		return
	_move_x(vel.x * DT)
	var was_ground := on_ground
	_move_y(vel.y * DT)
	_check_spring()
	if on_ground and not was_ground:
		events.append(["land", center()])
	pos.x = clampf(pos.x, 0.0, COLS * T - PW)
	if pos.y > ROWS * T + 30.0:
		_die("fell")
		return
	_check_hazards()
	if not dead:
		_check_door()


func center() -> Vector2:
	return pos + Vector2(PW, PH) / 2.0


func center_tiles() -> Vector2:
	return center() / T


func player_rect() -> Rect2:
	return Rect2(pos, Vector2(PW, PH))


# --- Traps ---------------------------------------------------------------------
func _trap_active(t: Dictionary) -> bool:
	if deaths_before < int(t.get("deaths", 0)):
		return false
	if t.has("maxdeaths") and (deaths_before >= int(t["maxdeaths"]) or mercy):
		return false
	return true


func _arm(t: Dictionary) -> void:
	t["fired"] = true
	t["timer"] = float(t.get("delay", 0.0))
	if float(t["timer"]) <= 0.0:
		_run_fx(t)


func _update_traps() -> void:
	var c := center_tiles()
	var pr := player_rect().grow(2.0)
	for t in traps:
		if t["fired"]:
			if float(t["timer"]) > 0.0:
				t["timer"] = float(t["timer"]) - DT
				if float(t["timer"]) <= 0.0:
					_run_fx(t)
			continue
		if not _trap_active(t):
			continue
		if t.get("air", false) and on_ground:
			continue
		if t.has("after") and not traps[int(t["after"])]["fired"]:
			continue
		var hit := false
		if t.has("if"):
			var z: Array = t["if"]
			hit = c.x >= float(z[0]) and c.x < float(z[2]) + 1.0 and c.y >= float(z[1]) and c.y < float(z[3]) + 1.0
		elif t.has("stand"):
			hit = on_ground and ground_group == str(t["stand"])
		elif t.has("touch"):
			var g: Dictionary = groups.get(str(t["touch"]), {})
			if not g.is_empty() and (g["solid"] or g["kind"] == "fake"):
				for r in group_rects(g):
					if pr.intersects(r):
						hit = true
						break
		if hit:
			_arm(t)


func _run_fx(t: Dictionary) -> void:
	events.append(["trap", center()])
	for fx in t.get("do", []):
		var kind: String = fx[0]
		match kind:
			"door":
				door["target"] = Vector2(float(fx[1]) * T, float(fx[2]) * T)
				events.append(["door_run", door["pos"]])
			"saw":
				for s in saws:
					if s["id"] == fx[1]:
						s["active"] = true
						s["hidden"] = false
			_:
				var g: Dictionary = groups.get(str(fx[1]), {})
				if g.is_empty():
					continue
				match kind:
					"drop":
						g["mode"] = "drop"
						g["vel"] = Vector2.ZERO
					"move":
						g["mode"] = "move"
						g["target"] = g["offset"] + Vector2(float(fx[2]), float(fx[3])) * T
						g["speed"] = float(fx[4]) * T if fx.size() > 4 else 8.0 * T
					"show":
						g["visible"] = true
						if g["kind"] == "hspike" or g["kind"] == "spike":
							g["hazard"] = true
							g["rise"] = 1.0
						else:
							g["solid"] = true
					"hide":
						g["visible"] = false
						g["solid"] = false
						g["hazard"] = false
					"pop":
						g["visible"] = true
						g["mode"] = "pop"


func _update_groups() -> void:
	for id in groups:
		var g: Dictionary = groups[id]
		var before: Vector2 = g["offset"]
		match g["mode"]:
			"drop":
				g["vel"] = Vector2(0.0, minf(float(g["vel"].y) + GRAV * 1.25 * DT, 2200.0))
				g["offset"] = before + g["vel"] * DT
				if float(g["offset"].y) > ROWS * T + T:
					g["mode"] = "gone"
					g["solid"] = false
					g["hazard"] = false
					g["visible"] = false
			"move":
				g["offset"] = before.move_toward(g["target"], float(g["speed"]) * DT)
				if g["offset"] == g["target"]:
					g["mode"] = ""
			"pop":
				g["rise"] = minf(1.0, float(g["rise"]) + DT / 0.07)
				g["hazard"] = float(g["rise"]) >= 0.5
				if float(g["rise"]) >= 1.0:
					g["mode"] = ""
		g["delta"] = g["offset"] - before
		if float(g["revealed"]) > 0.0:
			g["revealed"] = float(g["revealed"]) - DT


func _update_saws() -> void:
	for s in saws:
		if not s["active"]:
			continue
		s["spin"] = float(s["spin"]) + DT * 14.0
		var path: Array = s["path"]
		if path.size() < 2:
			continue
		var tgt: Vector2 = path[s["idx"]]
		s["pos"] = (s["pos"] as Vector2).move_toward(tgt, float(s["speed"]) * DT)
		if s["pos"] == tgt:
			if int(s["idx"]) + 1 < path.size():
				s["idx"] = int(s["idx"]) + 1
			elif s["loop"]:
				s["idx"] = 0
			else:
				s["active"] = false
				s["hidden"] = true


func _update_door() -> void:
	if door.is_empty():
		return
	door["pos"] = (door["pos"] as Vector2).move_toward(door["target"], DOOR_SPEED * DT)


func door_moving() -> bool:
	return not door.is_empty() and door["pos"] != door["target"]


# --- Collision -----------------------------------------------------------------
func group_rects(g: Dictionary) -> Array:
	var out := []
	var off: Vector2 = g["offset"]
	for c in g["cells"]:
		out.append(Rect2(Vector2(c) * T + off, Vector2(T, T)))
	return out


func is_solid_cell(x: int, y: int) -> bool:
	if x < 0 or x >= COLS or y < 0 or y >= ROWS:
		return false
	return solid[y * COLS + x] == 1


## Every solid rect near `r`: [Rect2, group_id or ""].
func _solids_near(r: Rect2) -> Array:
	var out := []
	var x0 := int(floor(r.position.x / T)) - 1
	var x1 := int(floor(r.end.x / T)) + 1
	var y0 := int(floor(r.position.y / T)) - 1
	var y1 := int(floor(r.end.y / T)) + 1
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if is_solid_cell(x, y):
				out.append([Rect2(x * T, y * T, T, T), ""])
	for id in groups:
		var g: Dictionary = groups[id]
		if not g["solid"]:
			continue
		for gr in group_rects(g):
			if gr.grow(T).intersects(r):
				out.append([gr, id])
	return out


func _overlaps(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x - 0.01 and a.end.x > b.position.x + 0.01 and a.position.y < b.end.y - 0.01 and a.end.y > b.position.y + 0.01


func _move_x(dx: float) -> void:
	if dx == 0.0:
		return
	var x_before := pos.x
	pos.x += dx
	var pr := player_rect()
	for s in _solids_near(pr):
		var r: Rect2 = s[0]
		if _overlaps(pr, r):
			# only walls we actually walked into (never teleport out of something we're inside)
			if (dx > 0.0 and x_before + PW > r.position.x + 1.0) or (dx < 0.0 and x_before < r.end.x - 1.0):
				continue
			if dx > 0.0:
				pos.x = r.position.x - PW
			else:
				pos.x = r.end.x
			vel.x = 0.0
			pr = player_rect()


## Standing on (even partly) a spring launches you.
func _check_spring() -> void:
	if not on_ground:
		return
	var feet := Rect2(pos.x + 2.0, pos.y + PH, PW - 4.0, 2.0)
	for id in groups:
		var g: Dictionary = groups[id]
		if not g["solid"] or float(g["bounce"]) <= 0.0:
			continue
		for r in group_rects(g):
			if feet.intersects(r):
				vel.y = -float(g["bounce"])
				on_ground = false
				ground_group = ""
				jumping = false
				g["revealed"] = 9999.0
				events.append(["spring", center()])
				return


func _move_y(dy: float) -> void:
	on_ground = false
	ground_group = ""
	var y_before := pos.y
	pos.y += dy
	var pr := player_rect()
	for s in _solids_near(pr):
		var r: Rect2 = s[0]
		if _overlaps(pr, r):
			if (dy > 0.0 and y_before + PH > r.position.y + 1.0) or (dy < 0.0 and y_before < r.end.y - 1.0):
				continue
			if dy > 0.0:
				pos.y = r.position.y - PH
				on_ground = true
				ground_group = s[1]
				vel.y = 0.0
				if ground_group != "":
					var g: Dictionary = groups[ground_group]
					if g["kind"] == "ghost":
						g["revealed"] = 0.6

			else:
				pos.y = r.end.y
				vel.y = maxf(vel.y, 0.0)
				if s[1] != "" and groups[s[1]]["kind"] == "ghost":
					groups[s[1]]["revealed"] = 9999.0   # bumped from below: stays visible
			pr = player_rect()


## Standing on a moving block carries the player along (not when the block drops away).
func _carry() -> void:
	if not on_ground or ground_group == "":
		return
	var g: Dictionary = groups[ground_group]
	if g["mode"] == "drop":
		return
	var d: Vector2 = g["delta"]
	if d != Vector2.ZERO:
		pos += d


## A moving block that runs into the player pushes them; squeezed against a wall = crushed.
func _push_out_of_groups() -> void:
	for id in groups:
		var g: Dictionary = groups[id]
		if not g["solid"] or g["delta"] == Vector2.ZERO:
			continue
		var d: Vector2 = g["delta"]
		for r in group_rects(g):
			var pr := player_rect()
			if not _overlaps(pr, r):
				continue
			if absf(d.x) > absf(d.y):
				pos.x = r.end.x if d.x > 0.0 else r.position.x - PW
			elif d.y < 0.0:
				pos.y = r.position.y - PH
				vel.y = minf(vel.y, 0.0)
				on_ground = true
				ground_group = id
			else:
				pos.y = r.end.y
				vel.y = maxf(vel.y, d.y / DT)
			# squeezed?
			var pr2 := player_rect().grow(-0.5)
			for s in _solids_near(pr2):
				if s[1] != id and _overlaps(pr2, s[0]):
					_die("crushed")
					return
			if pos.x < -2.0 or pos.x > COLS * T - PW + 2.0:
				_die("crushed")
				return


# --- Hazards / door -------------------------------------------------------------
static func spike_rect(cell_pos: Vector2, dir: String, rise: float = 1.0) -> Rect2:
	var h := T * 0.5 * rise
	match dir:
		"down":
			return Rect2(cell_pos + Vector2(8, 0), Vector2(T - 16, h))
		"left":
			return Rect2(cell_pos + Vector2(T * 0.5 + (T * 0.5 - h), 8), Vector2(h, T - 16))
		"right":
			return Rect2(cell_pos + Vector2(0, 8), Vector2(h, T - 16))
		_:
			return Rect2(cell_pos + Vector2(8, T - h), Vector2(T - 16, h))


func hazard_rects() -> Array:
	var out := []
	for s in spikes:
		out.append(spike_rect(Vector2(s["cell"]) * T, s["dir"]))
	for id in groups:
		var g: Dictionary = groups[id]
		if g["hazard"]:
			for c in g["cells"]:
				out.append(spike_rect(Vector2(c) * T + g["offset"], g["dir"], g["rise"]))
	for f in fake_doors:
		out.append(door_rect_at(f))
	return out


static func door_rect_at(p: Vector2) -> Rect2:
	return Rect2(p + Vector2(14, -T * 0.55 + 12), Vector2(T - 28, T * 1.55 - 12))


func _check_hazards() -> void:
	var pr := player_rect().grow(-4.0)
	for h in hazard_rects():
		if pr.intersects(h):
			_die("spikes")
			return
	var c := center()
	for s in saws:
		if not s["active"] and s["hidden"]:
			continue
		var sp: Vector2 = s["pos"]
		var closest := Vector2(clampf(sp.x, pr.position.x, pr.end.x), clampf(sp.y, pr.position.y, pr.end.y))
		if closest.distance_to(sp) < float(s["r"]) * 0.85:
			_die("saw")
			return
	if c.y < -T * 4:
		return


func _check_door() -> void:
	if door.is_empty() or door_moving():
		return
	if player_rect().intersects(door_rect_at(door["pos"])):
		won = true
		events.append(["win", center()])


func _die(cause: String) -> void:
	dead = true
	death_cause = cause
	death_pos = center()
	events.append(["die", center()])


# --- Mirroring (daily challenge uses mirrored rooms) ----------------------------
static func mirror_level(lv: Dictionary) -> Dictionary:
	var m: Dictionary = lv.duplicate(true)
	var rows: Array = []
	var swap := {"<": ">", ">": "<"}
	for r in lv["map"]:
		var s := ""
		for i in range(COLS - 1, -1, -1):
			var ch: String = r[i]
			s += swap.get(ch, ch)
		rows.append(s)
	m["map"] = rows
	var g2 := {}
	for k in lv.get("g", {}):
		g2[k] = str(lv["g"][k]).replace("left", "§").replace("right", "left").replace("§", "right")
	m["g"] = g2
	var t2 := []
	for t in lv.get("t", []):
		var nt: Dictionary = t.duplicate(true)
		if nt.has("if"):
			var z: Array = nt["if"]
			nt["if"] = [COLS - 1 - int(z[2]), z[1], COLS - 1 - int(z[0]), z[3]]
		var fx2 := []
		for fx in nt.get("do", []):
			var f: Array = fx.duplicate()
			if f[0] == "move":
				f[2] = -float(f[2])
			elif f[0] == "door":
				f[1] = COLS - 1 - int(f[1])
			fx2.append(f)
		nt["do"] = fx2
		t2.append(nt)
	m["t"] = t2
	var s2 := []
	for sd in lv.get("saws", []):
		var ns: Dictionary = sd.duplicate(true)
		var p2 := []
		for p in sd["path"]:
			p2.append([COLS - 1 - float(p[0]), p[1]])
		ns["path"] = p2
		s2.append(ns)
	m["saws"] = s2
	var sol := []
	for st in lv.get("solve", []):
		var a: Array = st.duplicate()
		match a[0]:
			"go", "run", "jump", "hop":
				a[1] = COLS - float(a[1])
				if a.size() > 2:
					a[2] = COLS - float(a[2])
			"hold", "jumpd":
				a[1] = -int(a[1])
			"dodge":
				a[3] = COLS - float(a[3])
		sol.append(a)
	m["solve"] = sol
	m["mirrored"] = true
	return m
