# Version: 0.2.0 | 2026-12-31
## Port of tests/harness.py: command-only game setup and recorded production
## journeys (Doc 2 §12a). GDScript has no exceptions, so Python's two
## AssertionErrors become assert() calls with the same messages; early bare
## returns return null like Python.
class_name Journey
extends RefCounted

const CradleEngine := preload("res://sim/engine.gd")


var e
var commands: Array = []


## Python __init__(self, home, seed=7): build the engine for an isolated home.
func _init(home = null, seed: int = 7) -> void:
	var home_str := "" if home == null else str(home)
	e = CradleEngine.build_engine(seed, home_str)
	commands = []


## Python do(self, verb, actor=None, allow_error=False, **args): kwargs are
## passed as an explicit args Dictionary. commands records only non-allow_error
## calls (exact placement of Python's commands.append).
func do(verb: String, args: Dictionary = {}, actor = null, allow_error := false) -> Array:
	var cmd: Dictionary = {
		"verb": verb,
		"actor": actor,
		"args": args.duplicate(false),
	}
	var result: Array = e.dispatch(cmd)
	if not allow_error:
		var errors: Array = []
		for r in result:
			if r["kind"] == "ERROR":
				errors.append(r)
		assert(
			errors.is_empty(),
			"Journey.do %s: ERROR events %s" % [str(cmd), str(errors)]
		)
		commands.append(cmd)
	return result


## session.new then chr.add members 1..6; returns self (chainable).
func muster():
	do("session.new")
	for mid in range(1, 7):
		do("chr.add", {"member": mid})
	return self


## Settle encounters/combat via production commands (Python command order).
func settle(max_rounds := 100):
	for _round in range(max_rounds):
		var phase: String = e.s["phase"]
		if phase == "encounter":
			do("enc.flee")
			continue
		if phase == "combat":
			var c: Dictionary = e.s["combat"]
			if c["redo_open"]:
				do("menu.return")
				continue
			var members: Array = e.s["expedition"]["members"]
			for i in members.size():
				var index: int = i + 1
				var mid = members[i]
				var m: Dictionary = {}
				var found := false
				for row in e.s["roster"]:
					if row["id"] == mid:
						m = row
						found = true
						break
				if not found:
					assert(false, "Journey.settle: roster member %s missing" % str(mid))
					return null
				if m["vital"] != "dead" and not (c["assign"] as Dictionary).has(mid):
					do("cmb.parry", {}, index)
			continue
		return null
	assert(false, "Encounter did not settle")
	return null


## BFS route over the current map, avoiding lava (except goal), site sets/traps,
## trail features (except goal) and scripted menu/damage squares in sites
## (except goal); province border squares 0/74 and 0/49 are excluded. Falls
## back to avoid=false if no path is found with avoidance.
func path(destination, avoid := true) -> Array:
	var s: Dictionary = e.s
	var doc_v: Variant = e.lookup(s["world"]["map_id"], s["world"]["map_id"])
	if CradleEngine.is_error(doc_v):
		assert(false, "Journey.path: unknown map %s" % str(s["world"]["map_id"]))
		return []
	var doc: Dictionary = doc_v
	var start := _point(s["world"]["pos"])
	var goal := _point(destination)
	var blocked: Dictionary = {}
	if avoid:
		var grid: Array = doc["grid"]
		for y in grid.size():
			var row: Array = grid[y]
			for x in row.size():
				if row[x] == "lava" and Vector2i(x, y) != goal:
					blocked[Vector2i(x, y)] = true
		for f in doc.get("sets", []):
			blocked[_point(f["at"])] = true
		for f in doc.get("traps", []):
			blocked[_point(f["at"])] = true
		if s["phase"] == "trail":
			for f in doc["features"]:
				var at := _point(f["pos"])
				if at != goal:
					blocked[at] = true
		# Do not accidentally open unrelated scripted menus along a route.
		if s["phase"] == "site":
			for r in e.data[doc["id"] + "_scripts"]:
				var has_action := false
				for a in r["then"]:
					if ["menu", "damage"].has(a["verb"]):
						has_action = true
						break
				var at := _point(r["at"])
				if has_action and at != goal:
					blocked[at] = true
	var prev: Dictionary = {start: null}
	var queue: Array = [start]
	var found := false
	var directions := [["N", 0, -1], ["S", 0, 1], ["E", 1, 0], ["W", -1, 0]]
	var head := 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		if p == goal:
			found = true
			break
		for entry in directions:
			var d: String = entry[0]
			var q := Vector2i(p.x + int(entry[1]), p.y + int(entry[2]))
			if (
				0 <= q.x
				and q.x < int(doc["width"])
				and 0 <= q.y
				and q.y < int(doc["height"])
				and not prev.has(q)
				and not blocked.has(q)
				and not ["wall", "solid", "water"].has(doc["grid"][q.y][q.x])
			):
				if (
					doc["id"] == "province"
					and (q.x == 0 or q.x == 74 or q.y == 0 or q.y == 49)
				):
					continue
				prev[q] = [p, d]
				queue.append(q)
	if not found and avoid:
		return path(destination, false)
	if not found:
		assert(
			false,
			"Journey.path: no route %s %s -> %s" % [str(doc["id"]), str(start), str(goal)]
		)
		return []
	var result: Array = []
	var p: Vector2i = goal
	while prev[p] != null:
		var pair: Array = prev[p]
		p = pair[0]
		result.append(pair[1])
	result.reverse()
	return result


## Walk the BFS route one production move at a time; returns on map change or
## arrival at a post, settles encounters/combat, and answers door_continue
## prompts. Returns self when the route completes (null on early return,
## matching Python's bare returns).
func walk(destination, avoid := true):
	var phase: String = e.s["phase"]
	var original: String = e.s["world"]["map_id"]
	for direction in path(destination, avoid):
		do(phase + ".move", {"dir": direction})
		if e.s["world"]["map_id"] != original:
			return null
		if ["encounter", "combat"].has(e.s["phase"]):
			settle()
		if e.s["phase"] == "post":
			return null
		var site: Dictionary = e.s["world"]["sites"].get(original, {})
		if bool(site.get("door_continue", false)):
			do("site.listen_continue", {"proceed": true})
	return self


static func _point(v) -> Vector2i:
	if typeof(v) == TYPE_VECTOR2I:
		return v
	return Vector2i(int(v[0]), int(v[1]))
