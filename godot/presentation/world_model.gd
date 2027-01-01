# Version: 0.3.0-dev | 2027-01-01
## Presentation world model (spec §6.1): turns the sim's detached projection
## plus raw content registries into render-ready grid, fog, features and
## entities. Presentation-only; the sim never reads this file. Raw content
## numbers arrive as JSON floats, so every id/coord/stat exposed here is
## cast to int.
extends RefCounted

const Errors := preload("res://sim/errors.gd")

const FEATURE_SYMBOLS := {
	"post": 321,
	"resthouse": 322,
	"site": 323,
	"return": 311,
}
const SITE_FEATURE_GROUPS := [
	["doors", "door"],
	["panels", "panel"],
	["traps", "trap"],
]
const SITE_FEATURE_SYMBOLS := {"door": 309, "panel": 310, "trap": 318}
const PROFESSION_SYMBOLS := {
	"white_hunter": 256,
	"pugilist": 257,
	"expedition_doctor": 258,
	"scout": 259,
	"cat_burglar": 260,
	"antiquarian_mesmerist": 261,
}
const SECTOR_COLUMNS := "ABCDE"
const SECTOR_ROWS := ["I", "II", "III", "IV", "V"]

var _regs: Dictionary
var _menace_symbols: Dictionary = {}


func _init(regs: Dictionary) -> void:
	_regs = regs
	var doc_v: Variant = regs.get("registries/menaces.json", null)
	if not (doc_v is Dictionary):
		return
	var rows_v: Variant = (doc_v as Dictionary).get("rows", [])
	if not (rows_v is Array):
		return
	for row_v in (rows_v as Array):
		if row_v is Dictionary:
			var row: Dictionary = row_v
			_menace_symbols[int(row.get("id", 0))] = int(row.get("glyph_symbol_id", -1))


## Builds the render model for the projection's current map. Unknown map ids
## return a ContentError record instead of throwing.
func model(projection: Dictionary) -> Dictionary:
	var world: Dictionary = {}
	var world_v: Variant = projection.get("world", null)
	if world_v is Dictionary:
		world = world_v
	var map_id: String = str(world.get("map_id", ""))
	var is_site: bool = map_id.begins_with("site")
	var path: String = ("world/sites/" + map_id + ".json") if is_site else ("world/" + map_id + ".json")
	var doc_v: Variant = _regs.get(path, null)
	if not (doc_v is Dictionary):
		return Errors.content("world", map_id, "unknown map")
	var rows_v: Variant = (doc_v as Dictionary).get("rows", [])
	if not (rows_v is Array) or (rows_v as Array).is_empty():
		return Errors.content("world", map_id, "unknown map")
	var row: Dictionary = (rows_v as Array)[0]
	var width: int = int(row.get("width", 0))
	var height: int = int(row.get("height", 0))

	var grid_v: Variant = row.get("grid", [])
	var grid: Array = grid_v if grid_v is Array else []
	var tiles: Array = []
	for y in height:
		var grid_row: Array = grid[y] if y < grid.size() and grid[y] is Array else []
		var out_row: Array = []
		for x in width:
			out_row.append(str(grid_row[x]) if x < grid_row.size() else "")
		tiles.append(out_row)

	var visible: Array = []
	if is_site:
		var explored: Dictionary = {}
		var sites_v: Variant = world.get("sites", null)
		if sites_v is Dictionary:
			var site_v: Variant = (sites_v as Dictionary).get(map_id, null)
			if site_v is Dictionary:
				var pairs_v: Variant = (site_v as Dictionary).get("explored", [])
				if pairs_v is Array:
					for pair_v in (pairs_v as Array):
						if pair_v is Array and (pair_v as Array).size() >= 2:
							explored[Vector2i(int(pair_v[0]), int(pair_v[1]))] = true
		for y in height:
			var out_row: Array = []
			for x in width:
				out_row.append(explored.has(Vector2i(x, y)))
			visible.append(out_row)
	else:
		for y in height:
			var out_row: Array = []
			for x in width:
				out_row.append(true)
			visible.append(out_row)

	var features: Array = []
	if is_site:
		var serial := 0
		for group in SITE_FEATURE_GROUPS:
			var entries_v: Variant = row.get(str(group[0]), [])
			if not (entries_v is Array):
				continue
			for entry_v in (entries_v as Array):
				var xy_v: Variant = null
				var name := ""
				if entry_v is Dictionary:
					var entry: Dictionary = entry_v
					xy_v = entry.get("at", null)
					name = str(entry.get("name", entry.get("kind", "")))
				elif entry_v is Array:
					xy_v = entry_v
				if not (xy_v is Array) or (xy_v as Array).size() < 2:
					continue
				serial += 1
				var kind: String = str(group[1])
				features.append({
					"kind": "feature",
					"feature_kind": kind,
					"id": serial,
					"name": name,
					"pos": Vector2i(int(xy_v[0]), int(xy_v[1])),
					"symbol_id": int(SITE_FEATURE_SYMBOLS.get(kind, -1)),
				})
	else:
		var feature_rows_v: Variant = row.get("features", [])
		if feature_rows_v is Array:
			for feature_v in (feature_rows_v as Array):
				if not (feature_v is Dictionary):
					continue
				var feature: Dictionary = feature_v
				var kind: String = str(feature.get("kind", ""))
				var pos_v: Variant = feature.get("pos", [0, 0])
				var fx := 0
				var fy := 0
				if pos_v is Array and (pos_v as Array).size() >= 2:
					fx = int(pos_v[0])
					fy = int(pos_v[1])
				features.append({
					"kind": "feature",
					"feature_kind": kind,
					"id": int(feature.get("id", 0)),
					"name": str(feature.get("name", "")),
					"pos": Vector2i(fx, fy),
					"symbol_id": int(FEATURE_SYMBOLS.get(kind, -1)),
				})

	var camera := _pos(world.get("pos", null))
	var entities: Array = []
	var expedition: Dictionary = {}
	var exp_v: Variant = projection.get("expedition", null)
	if exp_v is Dictionary:
		expedition = exp_v
	var roster_by_id: Dictionary = {}
	var roster_v: Variant = projection.get("roster", null)
	if roster_v is Array:
		for member_v in (roster_v as Array):
			if member_v is Dictionary:
				var member: Dictionary = member_v
				roster_by_id[int(member.get("id", 0))] = member
	var member_ids_v: Variant = expedition.get("members", [])
	if member_ids_v is Array:
		for i in (member_ids_v as Array).size():
			var member_id: int = int((member_ids_v as Array)[i])
			var member_row: Dictionary = roster_by_id.get(member_id, {})
			var profession: String = str(member_row.get("profession", ""))
			entities.append({
				"kind": "member",
				"member_id": member_id,
				"profession": profession,
				"symbol_id": profession_symbol_id(profession),
				"pos": camera,
				"index": i,
				"vital": str(member_row.get("vital", "okay")),
			})
	var combat_v: Variant = projection.get("combat", null)
	if combat_v is Dictionary:
		var foes_v: Variant = (combat_v as Dictionary).get("foes", [])
		if foes_v is Array:
			for foe_v in (foes_v as Array):
				if not (foe_v is Dictionary):
					continue
				var foe: Dictionary = foe_v
				var menace_id: int = int(foe.get("menace_id", 0))
				entities.append({
					"kind": "menace",
					"foe_id": int(foe.get("id", 0)),
					"menace_id": menace_id,
					"symbol_id": int(_menace_symbols.get(menace_id, -1)),
					"pos": camera,
					"rank": int(foe.get("rank", 0)),
					"vital": str(foe.get("vital", "okay")),
				})

	return {
		"map_id": map_id,
		"map_kind": "site" if is_site else "world",
		"width": width,
		"height": height,
		"tiles": tiles,
		"visible": visible,
		"features": features,
		"entities": entities,
		"camera": camera,
		"sector_label": "" if is_site else sector_label(camera),
	}


## Exact profession → symbol map; unknown professions return -1 so views can
## render a tinted placeholder.
static func profession_symbol_id(profession: String) -> int:
	return int(PROFESSION_SYMBOLS.get(profession, -1))


## Sector grid: columns A-E (15 cells each), rows I-V (10 cells each, Roman
## numerals), e.g. (37, 24) → "CIII".
static func sector_label(pos: Vector2i) -> String:
	var col: int = clampi(int(floor(float(pos.x) / 15.0)), 0, SECTOR_COLUMNS.length() - 1)
	var row: int = clampi(int(floor(float(pos.y) / 10.0)), 0, SECTOR_ROWS.size() - 1)
	return SECTOR_COLUMNS[col] + str(SECTOR_ROWS[row])


static func _pos(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i.ZERO
