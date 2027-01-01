# Version: 0.3.0-dev | 2027-01-01
## Content autoload (spec §4.3): loads and freezes the 48 JSON registries,
## thaws rows into typed Resource definitions, exposes read-only copies and
## text lookup, and runs ContentAudit.audit in dev/test builds.
##
## RULING (T3 minor reconciliation): ContentLoad.check() keeps Python's
## exact summary line ("<N> registry files; <ANCHOR_CHECKS+1> anchor suites")
## because Python's ANCHOR_CHECKS is empty today and the count is parity
## contract; the Godot content audit is enforced here via ContentAudit.audit
## when OS.is_debug_build() is true (dev/test), and `check()` stays unchanged.
##
## Headless note: autoload identifiers are unavailable in `-s` test runs, so
## tests preload this script and call .new() + load_content(); `_ready()`
## also loads the shipped pack for normal app boot.
extends Node

const ContentLoad := preload("res://platform/contentload.gd")
const ContentAudit := preload("res://platform/contentaudit.gd")
const CradleEngine := preload("res://sim/engine.gd")
const ItemDef := preload("res://platform/defs/item_def.gd")
const MenaceDef := preload("res://platform/defs/menace_def.gd")
const FeatDef := preload("res://platform/defs/feat_def.gd")
const StrainDef := preload("res://platform/defs/strain_def.gd")
const ProfessionDef := preload("res://platform/defs/profession_def.gd")
const PostDef := preload("res://platform/defs/post_def.gd")
const MapDef := preload("res://platform/defs/map_def.gd")
const SiteDef := preload("res://platform/defs/site_def.gd")
const ScriptDef := preload("res://platform/defs/script_def.gd")

const ITEM_REGISTRIES := ["items", "tonics", "folio_items", "valuables"]
const WORLD_MAPS := ["province", "ziggurat_sun", "ziggurat_drowned", "deeps"]

var last_error := ""
var _regs: Dictionary = {}
var _data: Dictionary = {}
var _items: Array = []
var _menaces: Array = []
var _feats: Array = []
var _strains: Array = []
var _professions: Array = []
var _posts: Array = []
var _maps: Array = []
var _sites: Array = []
var _scripts: Array = []


func _ready() -> void:
	if _regs.is_empty():
		load_content()


func load_content(content_dir: String = "res://content", run_audit: bool = OS.is_debug_build()) -> bool:
	last_error = ""
	var regs: Dictionary = ContentLoad.load_all(content_dir)
	if regs.is_empty():
		last_error = ContentLoad.last_error
		return false
	if not ContentLoad.lint_strings(regs):
		last_error = ContentLoad.last_error
		return false
	return load_regs(regs, run_audit)


func load_regs(regs: Dictionary, run_audit: bool = true) -> bool:
	last_error = ""
	if run_audit:
		var violations: Array = ContentAudit.audit(regs)
		if not violations.is_empty():
			last_error = str(violations[0])
			return false
	_regs = regs.duplicate(true)
	_data = CradleEngine.data_from_regs(_regs)
	_build_defs()
	return true


func registries() -> Dictionary:
	return _regs.duplicate(true)


func data() -> Dictionary:
	return _data.duplicate(true)


func items() -> Array:
	return _items.duplicate()


func menaces() -> Array:
	return _menaces.duplicate()


func feats() -> Array:
	return _feats.duplicate()


func strains() -> Array:
	return _strains.duplicate()


func professions() -> Array:
	return _professions.duplicate()


func posts() -> Array:
	return _posts.duplicate()


func maps() -> Array:
	return _maps.duplicate()


func sites() -> Array:
	return _sites.duplicate()


func scripts() -> Array:
	return _scripts.duplicate()


func text(ident: String) -> String:
	for name in ["strings", "dialogue", "runtime"]:
		for r in _data.get(name, []):
			if r.get("id", null) == ident:
				return str(r.get("text", ident))
	return ident


func _build_defs() -> void:
	_items = []
	for registry_name in ITEM_REGISTRIES:
		for row in _data.get(registry_name, []):
			var d := ItemDef.new()
			d.id = str(row.get("id", ""))
			d.name = str(row.get("name", ""))
			d.registry = registry_name
			d.family = str(row.get("family", ""))
			d.value = int(row.get("value", 0))
			d.cost = int(row.get("cost", 0))
			d.data = (row as Dictionary).duplicate(true)
			d.freeze()
			_items.append(d)
	_menaces = []
	for row in _data.get("menaces", []):
		var d := MenaceDef.new()
		d.id = int(row.get("id", 0))
		d.name = str(row.get("name", ""))
		d.tier = str(row.get("tier", ""))
		d.disp = str(row.get("disp", ""))
		d.hp = int(row.get("hp", 0))
		d.xp = int(row.get("xp", 0))
		d.band_min = int(row.get("band_min", 0))
		d.pack_max = int(row.get("pack_max", 0))
		d.data = (row as Dictionary).duplicate(true)
		d.freeze()
		_menaces.append(d)
	_feats = []
	for row in _data.get("feats", []):
		var d := FeatDef.new()
		d.id = int(row.get("id", 0))
		d.name = str(row.get("name", ""))
		d.mp = int(row.get("mp", 0))
		d.domain = str(row.get("domain", ""))
		d.feat_class = str(row.get("class", ""))
		d.vacant = bool(row.get("vacant", false))
		d.data = (row as Dictionary).duplicate(true)
		d.freeze()
		_feats.append(d)
	_strains = []
	for row in _data.get("strains", []):
		var d := StrainDef.new()
		d.id = str(row.get("id", ""))
		d.name = str(row.get("name", ""))
		d.kind = str(row.get("kind", ""))
		d.lifespan_years = int(row.get("lifespan_years", 0))
		d.data = (row as Dictionary).duplicate(true)
		d.freeze()
		_strains.append(d)
	_professions = []
	for row in _data.get("professions", []):
		var d := ProfessionDef.new()
		d.id = str(row.get("id", ""))
		d.name = str(row.get("name", ""))
		d.feat_rate = int(row.get("feat_rate", 0))
		d.data = (row as Dictionary).duplicate(true)
		d.freeze()
		_professions.append(d)
	_posts = []
	for row in _data.get("posts", []):
		var d := PostDef.new()
		d.id = int(row.get("id", 0))
		d.name = str(row.get("name", ""))
		d.kind = str(row.get("kind", ""))
		d.map_id = str(row.get("map_id", ""))
		d.pos = (row.get("pos", []) as Array).duplicate(true)
		d.data = (row as Dictionary).duplicate(true)
		d.freeze()
		_posts.append(d)
	_maps = []
	for map_name in WORLD_MAPS:
		var doc: Dictionary = _regs["world/%s.json" % map_name]
		var row: Dictionary = doc["rows"][0]
		var d := MapDef.new()
		d.id = str(row.get("id", ""))
		d.name = str(row.get("name", ""))
		d.width = int(row.get("width", 0))
		d.height = int(row.get("height", 0))
		d.grid = (row.get("grid", []) as Array).duplicate(true)
		d.features = (row.get("features", []) as Array).duplicate(true)
		d.data = row.duplicate(true)
		d.freeze()
		_maps.append(d)
	_sites = []
	for path in _sorted_keys("world/sites/"):
		var row: Dictionary = _regs[path]["rows"][0]
		var d := SiteDef.new()
		d.id = str(row.get("id", ""))
		d.name = str(row.get("name", ""))
		d.width = int(row.get("width", 0))
		d.height = int(row.get("height", 0))
		d.grid = (row.get("grid", []) as Array).duplicate(true)
		d.data = row.duplicate(true)
		d.freeze()
		_sites.append(d)
	_scripts = []
	for path in _sorted_keys("world/scripts/"):
		for row in _regs[path]["rows"]:
			var d := ScriptDef.new()
			d.id = str(row.get("id", ""))
			d.at = (row.get("at", []) as Array).duplicate(true)
			d.on = str(row.get("on", ""))
			d.data = (row as Dictionary).duplicate(true)
			d.freeze()
			_scripts.append(d)


## Sorted top-level registry paths under a prefix (deterministic build order).
func _sorted_keys(prefix: String) -> Array:
	var paths: Array = []
	for path in _regs:
		if str(path).begins_with(prefix):
			paths.append(str(path))
	paths.sort()
	return paths
