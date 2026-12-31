# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/outfitter.py. Task 13 lands only open_stock
## (the core session.new / arrive dependency); Task 19 adds the remaining
## outfitter handlers. Handler convention: method (engine, args Dictionary)
## returns events or an error record.
class_name OutfitterDirector
extends RefCounted

const DIRECTOR_NAME := "outfitter"

const PyCompat := preload("res://sim/py_compat.gd")

const STOCK_FAMILIES := ["weapon", "armor", "shield", "fire", "tonic"]


static func _is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Python truthiness for post/vendor arguments.
static func _py_truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0
		TYPE_STRING:
			return (v as String) != ""
		TYPE_ARRAY:
			return not (v as Array).is_empty()
		TYPE_DICTIONARY:
			return not (v as Dictionary).is_empty()
		_:
			return true


## Port of open_stock(e, post=None, vendor=False): build the post stock from
## the eligible item rungs (family filter, band cap or vendor threshold),
## rotate the choices by one rng.pick draw, append folios in content order,
## and record the ids in state with shop_page reset to 0.
func open_stock(e, args: Dictionary = {}) -> Variant:
	var post_arg: Variant = args.get("post", null)
	var post_id: Variant = post_arg if _py_truthy(post_arg) else e.s["post_context"]
	var p_v: Variant = e.lookup("posts", post_id)
	if _is_error(p_v):
		return p_v
	var p: Dictionary = p_v
	var band := 3
	if p["map_id"] == "province":
		var pos: Array = p["pos"]
		# Python floor division via PyCompat (raw int division is forbidden
		# in the sim purity audit).
		var dx: int = int(abs(PyCompat.py_floor_div(int(pos[0]), 15) - 2))
		var dy: int = int(abs(PyCompat.py_floor_div(int(pos[1]), 10) - 2))
		band = 1 + maxi(dx, dy)
	var is_vendor: bool = _py_truthy(args.get("vendor", false))
	var max_value: int = maxi(3, band * 5)
	var choices: Array = []
	var item_values: Array = (e.items as Dictionary).values()
	for row_v in item_values:
		var row: Dictionary = row_v
		var family_v: Variant = row.get("family", null)
		if typeof(family_v) != TYPE_STRING or not STOCK_FAMILIES.has(family_v):
			continue
		var value: int = int(row.get("value", 0))
		var eligible := false
		if is_vendor:
			eligible = value >= 8
		else:
			eligible = value <= max_value
		if eligible:
			choices.append(row)
	if not choices.is_empty():
		var indices: Array = []
		for i in choices.size():
			indices.append(i)
		var offset: int = int(e.rng.pick(indices))
		choices = choices.slice(offset) + choices.slice(0, offset)
	var folios: Array = []
	for r_v in e.data["folio_items"]:
		var r: Dictionary = r_v
		var loc_v: Variant = r.get("location", "")
		var location: String = loc_v if typeof(loc_v) == TYPE_STRING else ""
		var cond: bool = location.contains("Terminus") and p["id"] == 1
		cond = cond or location.contains(str(p["name"]))
		cond = cond or _py_truthy(r.get("sealed", false))
		cond = cond or str(r["id"]).begins_with("club_gazette")
		if cond:
			folios.append(r)
	var stock: Array = []
	for row in choices:
		stock.append(row["id"])
	for r in folios:
		stock.append(r["id"])
	e.s["stock"] = stock
	e.s["shop_page"] = 0
	return []
