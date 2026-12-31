# Version: 0.2.0 | 2026-12-31
## Full-pack counts, anchor values, reference integrity and reachability
## (AC-Content / D01–04). Port of src/cradle/platform/contentaudit.py —
## on any disagreement with the Python oracle the port is wrong, never
## the content. Where the oracle raises ContentError at its first
## violation, GDScript has no exceptions, so audit() collects the same
## messages — ContentError's exact rendering "<file>: row <row>: <why>"
## — into the returned Array[String]; one corruption may therefore
## surface its primary violation plus the downstream echoes the oracle's
## raise would have skipped. The audit consumes ContentLoad.load_all
## output and trusts its envelope exactly as the oracle does: docs are
## objects, rows are arrays of objects (loader checks). Row FIELDS are
## not envelope-guaranteed, so they are read via .get — where the oracle
## would KeyError/TypeError on a missing or malformed field, the port
## records the check's own violation or skips the block that cannot run.
## The shipped pack and every seeded corruption stay on the paths the
## oracle defines; input outside the load_all envelope fails the way the
## oracle fails — an engine error, not a violation list.
##
## Number typing: Godot's JSON parser types every number as float, so
## numeric ids and counts arrive as 1.0 where CPython sees 1. Contract
## literals below are written as floats to match, and integral floats
## render without the fractional tail exactly like CPython's int str().
class_name ContentAudit
extends RefCounted

## Python COUNTS: the full-pack row contracts, verbatim and in order.
const COUNTS := {
	"strains": 15,
	"professions": 6,
	"items": 101,
	"tonics": 20,
	"folio_items": 20,
	"valuables": 41,
	"feats": 58,
	"menaces": 78,
	"posts": 17,
	"symbols": 112,
	"folios": 15,
}

## The oracle's item identity sources, in its comprehension order —
## duplicate ids overwrite earlier rows, like the dict comprehension.
const ITEM_REGISTRIES := ["items", "tonics", "folio_items", "valuables"]

## cradle.engine.commands.VERBS — the closed command vocabulary exactly
## as registered in commands.py (phase routing is irrelevant here; the
## audit only needs membership).
const VERBS := {
	"session.new": true,
	"session.continue": true,
	"session.demo": true,
	"session.save": true,
	"session.quit_to_menu": true,
	"util.backup": true,
	"util.restore": true,
	"util.new_game_erase": true,
	"chr.begin_recruit": true,
	"chr.pick_strain": true,
	"chr.pick_profession": true,
	"chr.accept": true,
	"chr.reject": true,
	"chr.list": true,
	"chr.purge": true,
	"chr.add": true,
	"chr.drop": true,
	"chr.rename": true,
	"chr.designate_auto": true,
	"adv.train": true,
	"adv.train_skill": true,
	"adv.learn_feat": true,
	"credit.withdraw": true,
	"credit.deposit": true,
	"shop.list": true,
	"shop.buy": true,
	"shop.sell": true,
	"post.debrief": true,
	"post.infirmary": true,
	"post.use_feat": true,
	"post.use_item": true,
	"post.distribute": true,
	"post.trade": true,
	"post.inspect": true,
	"post.leave": true,
	"trail.move": true,
	"trail.perform": true,
	"trail.use_tonic": true,
	"trail.inspect": true,
	"trail.camp_rest": true,
	"site.move": true,
	"site.look": true,
	"site.listen_continue": true,
	"site.pick_lock": true,
	"site.spot_trap": true,
	"site.disarm": true,
	"site.leave_trap": true,
	"site.choose": true,
	"site.exit": true,
	"enc.fight": true,
	"enc.accept_surrender": true,
	"enc.parley": true,
	"enc.beg_mercy": true,
	"enc.flee": true,
	"cmb.thrust": true,
	"cmb.attack": true,
	"cmb.slash": true,
	"cmb.lunge": true,
	"cmb.aim": true,
	"cmb.feat": true,
	"cmb.parry": true,
	"cmb.fire": true,
	"cmb.rank": true,
	"cmb.redo": true,
	"cmb.config": true,
	"menu.choose": true,
	"menu.return": true,
}

## The site-script DSL verbs the oracle allows (Python "allowed").
const ALLOWED_ACTIONS := {
	"msg": true,
	"menu": true,
	"combat": true,
	"give_item": true,
	"take_item": true,
	"set_flag": true,
	"damage": true,
	"mp_zero": true,
	"transport": true,
	"award_con": true,
	"award_xp": true,
	"journal_hint": true,
	"infamy": true,
	"ending": true,
}

## Mummified menace ids and learnable feat coverage — the oracle's two
## anchor sets (floats: parsed JSON ids arrive as floats).
const MUMMIFIED_ANCHOR := {
	25.0: true, 26.0: true, 39.0: true, 54.0: true,
	55.0: true, 76.0: true, 77.0: true, 78.0: true,
}

## Fixed world-map dimensions (Python's trailing registry loop).
const WORLD_MAPS := [
	["province", 75.0, 50.0],
	["ziggurat_sun", 18.0, 9.0],
	["ziggurat_drowned", 18.0, 9.0],
	["deeps", 30.0, 15.0],
]

## BFS neighbor order: left, right, up, down — the oracle's exact list.
const NEIGHBOR_STEPS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]


## Port of audit(regs): full-pack integrity over load_all output. Returns
## every violation found (empty = clean). regs is the load_all() result
## itself — the oracle's `data` copy of regs.files is the identity here.
static func audit(regs: Dictionary) -> Array[String]:
	var out: Array[String] = []

	# Exact row counts, in the oracle's COUNTS order.
	for name in COUNTS:
		if _registry(regs, name, out).size() != COUNTS[name]:
			out.append(_violation(name, "rows", "expected %d rows" % COUNTS[name]))

	# D01: 182 unique item identities across the four item registries;
	# a duplicate id shrinks the merge and fails here, as in the oracle.
	var items := {}
	for name in ITEM_REGISTRIES:
		for r in _registry(regs, name, out):
			if r.has("id"):
				items[r["id"]] = r
	if items.size() != 182:
		out.append(_violation("items", "rows", "expected 182 unique item identities (D01)"))

	var symbols := _by_id(_registry(regs, "symbols", out))
	var colors := _id_set(_registry(regs, "color_tokens", out))
	var menaces := _by_id(_registry(regs, "menaces", out))
	var feats := _by_id(_registry(regs, "feats", out))

	for ident in symbols:
		var srow: Dictionary = symbols[ident]
		if not colors.has(srow.get("fg")) or not colors.has(srow.get("bg")):
			out.append(_violation("symbols", ident, "unknown color token"))

	for ident in menaces:
		var mrow: Dictionary = menaces[ident]
		var xp: Variant = mrow.get("xp")
		if not symbols.has(mrow.get("glyph_symbol_id")) or not _is_num(xp) or float(xp) > 65535.0:
			out.append(_violation("menaces", ident, "invalid symbol or XP"))
		if not _all_known(mrow.get("feats", []), feats):
			out.append(_violation("menaces", ident, "unknown feat"))

	var mummified := {}
	for ident in menaces:
		var flags: Variant = menaces[ident].get("flags", [])
		if flags is Array and (flags as Array).has("M"):
			mummified[ident] = true
	if not _set_eq(mummified, MUMMIFIED_ANCHOR):
		out.append(_violation("menaces", "flags", "mummified set differs from anchor"))

	var offers := {}
	for p in _registry(regs, "feat_matrix", out):
		var levels: Variant = p.get("levels", [])
		if not (levels is Array):
			continue
		for level in levels:
			if not (level is Array):
				continue
			for n in level:
				offers[n] = true
	# Python offers contract: set(range(1, 53)) | {54, 55, 56}.
	var learnable := {}
	for i in range(1, 53):
		learnable[float(i)] = true
	learnable[54.0] = true
	learnable[55.0] = true
	learnable[56.0] = true
	if not _set_eq(offers, learnable):
		out.append(_violation("feat_matrix", "rows", "learnable coverage incomplete"))

	if not _row_truthy(feats.get(53.0), "vacant") or not _num_eq(_row_value(feats.get(56.0), "mp"), 2.0):
		out.append(_violation("feats", 53, "vacancy/trance anchor mismatch"))
	if not _num_eq(_row_value(items.get("armor_20"), "value"), 11.0) or not _num_eq(
		_row_value(items.get("melee_41"), "value"), 25.0
	):
		out.append(_violation("items", "anchor", "elder value mismatch"))

	for menu_row in _registry(regs, "menus", out):
		var options: Variant = menu_row.get("options", [])
		if not (options is Array):
			continue
		for option in options:
			if option is Dictionary and not VERBS.has(option.get("verb")):
				out.append(_violation("menus", menu_row.get("id"), "unregistered verb"))

	for n in range(1, 12):
		var site := "site%02d" % n
		var map_path := "world/sites/%s.json" % site
		var scripts_path := "world/scripts/%s.json" % site
		if not regs.has(map_path) or not regs.has(scripts_path):
			out.append(_violation(site, "header", "missing map/scripts"))
			continue
		var map_doc: Dictionary = regs[map_path]
		var map_rows: Array = map_doc["rows"]
		if map_rows.is_empty():
			continue  # the oracle would IndexError on rows[0]; nothing to check
		var map_row: Dictionary = map_rows[0]
		var w: Variant = map_row.get("width")
		var h: Variant = map_row.get("height")
		var grid: Variant = map_row.get("grid")
		var shape_ok := _grid_shape_ok(w, h, grid)
		if not _num_eq(w, 30.0) or not _num_eq(h, 24.0) or not shape_ok:
			out.append(_violation(map_path, "grid", "invalid dimensions"))
		# Reachability is judged only when the flood fill could run at all;
		# a structurally unusable grid or entry skips it (the oracle's
		# raise would never have reached the scripts either).
		var seen := {}
		var entry: Variant = _cell(map_row.get("entry"))
		var reach_ok := shape_ok and entry != null
		if reach_ok:
			seen[entry] = true
			# collections.deque port: Array-as-queue, head index = popleft.
			var queue: Array = [entry]
			var head := 0
			while head < queue.size():
				var at: Vector2i = queue[head]
				head += 1
				for step in NEIGHBOR_STEPS:
					var nxt: Vector2i = at + step
					if nxt.x < 0 or nxt.x >= int(w) or nxt.y < 0 or nxt.y >= int(h):
						continue
					var occupied: Variant = grid[nxt.y][nxt.x]
					if occupied != "wall" and occupied != "solid" and not seen.has(nxt):
						seen[nxt] = true
						queue.append(nxt)
		var scripts_doc: Dictionary = regs[scripts_path]
		for script_row in scripts_doc["rows"]:
			if reach_ok and not seen.has(_cell(script_row.get("at"))):
				out.append(_violation(scripts_path, script_row.get("id"), "script square unreachable"))
			_actions(scripts_path, script_row.get("then"), items, menaces, out)

	for spec in WORLD_MAPS:
		var wrows: Array = _registry(regs, spec[0], out)
		if wrows.is_empty():
			continue  # the oracle would IndexError; the miss is already recorded
		var wrow: Dictionary = wrows[0]
		if not _num_eq(wrow.get("width"), spec[1]) or not _num_eq(wrow.get("height"), spec[2]) or not _grid_shape_ok(
			wrow.get("width"), wrow.get("height"), wrow.get("grid")
		):
			out.append(_violation(spec[0], "grid", "dimensions mismatch"))

	return out


# --- internals -----------------------------------------------------------


## Python registry(): the single doc claiming this registry name,
## excluding world/scripts/** (siteNN names are shared by each site's
## map and scripts pair). Missing or ambiguous records the oracle's
## error and yields no rows.
static func _registry(data: Dictionary, name: String, out: Array[String]) -> Array:
	var docs: Array = []
	for path in data:
		if String(path).begins_with("world/scripts/"):
			continue
		var doc: Dictionary = data[path]
		if doc.get("registry") == name:
			docs.append(doc)
	if docs.size() != 1:
		out.append(_violation(name, "header", "required registry missing or ambiguous"))
		return []
	return docs[0]["rows"]


## Python's actions(): DSL verb membership, item/foe references, and the
## on_win / options recursion. One violation per failed condition, as
## the oracle's fail sites.
static func _actions(file: String, rows: Variant, items: Dictionary, menaces: Dictionary, out: Array[String]) -> void:
	if not (rows is Array):
		return  # the oracle would TypeError; the port skips the block
	for a in rows:
		if not (a is Dictionary):
			continue
		var verb: Variant = a.get("verb")
		if not ALLOWED_ACTIONS.has(verb):
			out.append(_violation(file, verb, "unknown DSL action"))
		var ident: Variant = a.get("id")
		if (verb == "give_item" or verb == "take_item") and not items.has(ident) and not a.get("treasure"):
			out.append(_violation(file, ident, "unknown item"))
		if verb == "combat" and not _all_known(a.get("foes", []), menaces):
			out.append(_violation(file, "combat", "unknown menace"))
		var on_win: Variant = a.get("on_win")
		if on_win is Array and not (on_win as Array).is_empty():
			_actions(file, on_win, items, menaces, out)
		var options: Variant = a.get("options", [])
		if options is Array:
			for option in options:
				if option is Dictionary:
					_actions(file, option.get("then", []), items, menaces, out)


## ContentError's exact rendering: "<file>: row <row>: <why>".
static func _violation(file: String, row: Variant, why: String) -> String:
	return "%s: row %s: %s" % [file, _py_str(row), why]


## CPython str() for row identifiers: strings as-is, null as "None",
## integral floats (parsed JSON ints) without the fractional tail — the
## oracle's rows are Python ints and render "1", not "1.0".
static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_STRING:
			return v
		TYPE_FLOAT:
			if float(v) == floorf(float(v)) and absf(float(v)) < 9007199254740992.0:
				return str(int(v))
			return str(v)
		TYPE_NIL:
			return "None"
		_:
			return str(v)


## The (x, y) square an "at"/"entry" pair points at, or null when it is
## not two numbers. The oracle's tuple() accepts any shape and simply
## never matches a seen square when it is not one; non-numbers must not
## be coerced (int("x") == 0 would fabricate squares).
static func _cell(pair: Variant) -> Variant:
	if pair is Array and (pair as Array).size() == 2 and _is_num(pair[0]) and _is_num(pair[1]):
		return Vector2i(int(pair[0]), int(pair[1]))
	return null


## {r["id"]: r} — the oracle's row dicts. Rows without an id are skipped
## (the oracle would KeyError; the loader's envelope does not require one).
static func _by_id(rows: Array) -> Dictionary:
	var out := {}
	for r in rows:
		if r.has("id"):
			out[r["id"]] = r
	return out


## {r["id"]} as a set.
static func _id_set(rows: Array) -> Dictionary:
	var out := {}
	for r in rows:
		if r.has("id"):
			out[r["id"]] = true
	return out


## Python any(n not in known ...) — a single violation covers a whole list.
static func _all_known(values: Variant, known: Dictionary) -> bool:
	if not (values is Array):
		return true  # the oracle iterates its lists as-is; never other shapes
	for n in values:
		if not known.has(n):
			return false
	return true


## Set equality via size + membership (Dictionary keys are unique).
static func _set_eq(have: Dictionary, want: Dictionary) -> bool:
	if have.size() != want.size():
		return false
	for k in want:
		if not have.has(k):
			return false
	return true


## Structural precondition of the oracle's len()/indexing: w/h numbers,
## grid an h-row array of w-cell arrays. The oracle reports the dimension
## violation for a bad tuple and would TypeError past it; the port
## records the violation and skips only what cannot run.
static func _grid_shape_ok(w: Variant, h: Variant, grid: Variant) -> bool:
	if not _is_num(w) or not _is_num(h):
		return false
	if not (grid is Array) or (grid as Array).size() != int(h):
		return false
	for r in grid:
		if not (r is Array) or (r as Array).size() != int(w):
			return false
	return true


## CPython numeric equality across int/float (the loader's int/float blur:
## parsed JSON numbers are floats, contract literals match as floats).
static func _num_eq(a: Variant, b: float) -> bool:
	return _is_num(a) and float(a) == b


static func _is_num(v: Variant) -> bool:
	return v is float or v is int


## A row's field, null when the row is missing or lacks the key (the
## oracle would KeyError; the port lets the caller's check fail instead).
static func _row_value(row: Variant, key: String) -> Variant:
	return row.get(key) if row is Dictionary else null


## CPython truthiness of a row's field.
static func _row_truthy(row: Variant, key: String) -> bool:
	return bool(_row_value(row, key))
