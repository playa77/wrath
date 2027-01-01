# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/outfitter.py: registry-driven kit, stock,
## tonics, trade and distribution (BR-8-10). Handler convention: each verb
## method takes (engine, args Dictionary) and returns an Array of events or
## a single error record (Dictionary carrying __err__).
##
## Task 13 landed open_stock (the core session.new/arrive dependency); Task
## 19 adds the remaining handlers: list_page, buy, sell, use_item,
## distribute, trade and the internal give helper. give is NOT a verb: later
## combat/scripts/quests tasks call it through the engine's director bridge
## as e.call_director("outfitter", "give", {"ident": ident}) (args also
## accepts "unique", default false, matching Python's unused parameter).
## give returns the event Array on success, or the DomainError record when a
## require fails (Variant, matching the port's no-exception convention).
##
## usable and kit_item are static pure helpers so tests can call them with
## hand-built item/member dicts without injecting GameState. usable keeps
## the Python BR-9 prereq rules: twostr_plus_dex = 2*str + dex; an item
## instance carrying a truthy "elder" flag uses ceil(v * 2 / 3) per prereq
## unless the row itself is already flagged elder (Python math.ceil uses
## true division, via PyCompat.py_div).
##
## Type safety: GDScript Variant == raises across incompatible types where
## Python's == is False, and Python's int(page) accepts bool/float/strings;
## local helpers reproduce those verdicts without runtime script errors.
## Malformed args become bad_args records; Python's type(item) == int gates
## reject bool and float (TYPE_INT only).
##
## Runtime-locked branches (implemented exactly, unreachable via currently
## ported production verbs): the site04 phial scent branch (sites T23);
## non-empty post.distribute pool ordering/usability (found_items only from
## combat T21, scripts T24, or give); distribute's item-taking branch; the
## folio non-post error via trail.use_tonic (trail T20); sell's treasury
## overflow cap (needs wealth above 65000); and give itself (no verb).
class_name OutfitterDirector
extends RefCounted

const DIRECTOR_NAME := "outfitter"

const PyCompat := preload("res://sim/py_compat.gd")
const Body := preload("res://sim/body.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Support := preload("res://sim/support.gd")

const STOCK_FAMILIES := ["weapon", "armor", "shield", "fire", "tonic"]
const EQUIP_FAMILIES := ["weapon", "armor", "shield", "fire"]
const FIRE_SKINS := ["bow", "rifle"]
const PHIALS := ["sweet_phial", "foul_phial"]
const KEY_VALUABLES := ["sun_key", "drowned_key", "sun_gem"]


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


## Engine equality convention: same-type pairs and numeric int/float pairs
## compare like Python; every other cross-type pair is False (avoids the
## GDScript cross-type == runtime error).
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python `value in list`, safe across Variant types.
static func _contains(list: Array, value: Variant) -> bool:
	for item in list:
		if _safe_eq(item, value):
			return true
	return false


## CPython str() for argument-derived ids in error messages.
static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if v else "False"
		_:
			return str(v)


## CPython type(v).__name__ for the bad-args conversion messages.
static func _py_type_name(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "NoneType"
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "int"
		TYPE_FLOAT:
			return "float"
		TYPE_STRING:
			return "str"
		TYPE_ARRAY:
			return "list"
		TYPE_DICTIONARY:
			return "dict"
		_:
			return "object"


static func _bad_args(e, detail: String) -> Dictionary:
	return Errors.domain("", e.text("bad_args") + " " + detail)


## CPython's TypeError text for missing keyword-bound positional parameters.
static func _missing_args(e, handler: String, names: Array) -> Dictionary:
	var parts: Array = []
	for name in names:
		parts.append("'%s'" % name)
	var message: String
	if parts.size() == 1:
		message = "%s() missing 1 required positional argument: %s" % [
			handler, parts[0]
		]
	else:
		var joined: String = str(parts[0])
		for i in range(1, parts.size()):
			joined += " and " if i == parts.size() - 1 else ", "
			joined += str(parts[i])
		message = "%s() missing %d required positional arguments: %s" % [
			handler, parts.size(), joined
		]
	return _bad_args(e, message)


## Python member lookup: reject non-scalar ids before Support.member's
## row["id"] == mid scan so GDScript never raises a cross-type == error.
## int/float numeric equality is preserved; null defaults to the first
## expedition member (Support.member's own default).
static func _member(e, mid: Variant, living := false) -> Variant:
	var t := typeof(mid)
	if t != TYPE_NIL and t != TYPE_INT and t != TYPE_FLOAT:
		return Errors.domain("", "runtime_unknown_member")
	return Support.member(e, mid, living)


## Python int(v) for list_page's page argument: bool -> 0/1, float truncates
## toward zero, strings allow surrounding whitespace, sign and digits.
static func _py_int_arg(e, v: Variant) -> Variant:
	match typeof(v):
		TYPE_INT:
			return v
		TYPE_BOOL:
			return 1 if v else 0
		TYPE_FLOAT:
			if is_nan(v):
				return _bad_args(e, "cannot convert float NaN to integer")
			if is_inf(v):
				return _bad_args(e, "cannot convert float infinity to integer")
			return int(v)
		TYPE_STRING:
			var raw: String = v
			var s: String = raw.strip_edges()
			var n: int = s.length()
			var i := 0
			var neg := false
			if n > 0 and (s[0] == "+" or s[0] == "-"):
				neg = s[0] == "-"
				i = 1
			var digits_start := i
			while i < n and s[i] >= "0" and s[i] <= "9":
				i += 1
			if i == digits_start or i != n:
				return _bad_args(
					e,
					"invalid literal for int() with base 10: '%s'" % raw,
				)
			var value := 0
			for j in range(digits_start, n):
				value = value * 10 + (s.unicode_at(j) - 48)
			return -value if neg else value
		_:
			return _bad_args(
				e,
				"int() argument must be a string, a bytes-like object or a real number, not '%s'"
				% _py_type_name(v),
			)


## Python dict equality for item instances (first equal copy removal).
static func _inst_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) != TYPE_DICTIONARY or typeof(b) != TYPE_DICTIONARY:
		return false
	var da: Dictionary = a
	var db: Dictionary = b
	if da.size() != db.size():
		return false
	for k in da:
		if not db.has(k):
			return false
		if not _safe_eq(da[k], db[k]):
			return false
	return true


## Python list.remove(inst): drop the first element equal to inst.
static func _remove_inst(list: Array, inst: Dictionary) -> void:
	for i in list.size():
		if _inst_eq(list[i], inst):
			list.remove_at(i)
			return


static func _has_elder_flag(row: Dictionary) -> bool:
	var flags_v: Variant = row.get("flags", [])
	if typeof(flags_v) != TYPE_ARRAY:
		return false
	return _contains(flags_v, "elder")


## Python numeric >= (prereq value comparison; non-numeric never passes).
static func _num_ge(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a >= b
	return false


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


## Port of usable(e, m, item): true when the member's attrs satisfy the
## item row's prereq map (twostr_plus_dex = 2*str + dex; elder item
## instances reduce each prereq with ceil(v * 2 / 3) unless the row itself
## is flagged elder). Static pure helper over e.items.
static func usable(e, m: Dictionary, item: Variant) -> bool:
	var ident: Variant
	if typeof(item) == TYPE_DICTIONARY:
		ident = (item as Dictionary).get("item_id", null)
	else:
		ident = item
	var row_v: Variant = (e.items as Dictionary).get(ident, null)
	if typeof(row_v) != TYPE_DICTIONARY:
		return false
	var row: Dictionary = row_v
	var req_v: Variant = row.get("prereq", {})
	var req: Dictionary = req_v if typeof(req_v) == TYPE_DICTIONARY else {}
	if (
		typeof(item) == TYPE_DICTIONARY
		and _py_truthy((item as Dictionary).get("elder", null))
		and not _has_elder_flag(row)
	):
		var reduced: Dictionary = {}
		for k in req:
			var v: Variant = req[k]
			reduced[k] = int(ceil(PyCompat.py_div(int(v) * 2, 3)))
		req = reduced
	var attrs: Dictionary = m["attrs"]
	for key in req:
		var need: Variant = req[key]
		var have: Variant
		if typeof(key) == TYPE_STRING and key == "twostr_plus_dex":
			have = 2 * int(attrs["str"]) + int(attrs["dex"])
		else:
			have = attrs.get(key, 0)
		if not _num_ge(have, need):
			return false
	return true


## Port of list_page(e, page=0, member=None, **a): 12-at-a-time stock page
## rows (no,item_id,family,name,cost,value,unusable) plus the outfitter menu.
func list_page(e, args: Dictionary = {}) -> Variant:
	var stock_v: Variant = e.s.get("stock", [])
	if typeof(stock_v) != TYPE_ARRAY or (stock_v as Array).is_empty():
		var opened: Variant = open_stock(e)
		if _is_error(opened):
			return opened
	var page_v: Variant = args.get("page", 0)
	if _py_truthy(args.get("next", null)):
		page_v = int(e.s.get("shop_page", 0)) + 1
	var page_int_v: Variant = _py_int_arg(e, page_v)
	if _is_error(page_int_v):
		return page_int_v
	var page: int = int(page_int_v)
	var err: Dictionary = Support.require(page >= 0, "runtime_invalid_page")
	if not err.is_empty():
		return err
	e.s["shop_page"] = page
	var shopper_v: Variant = _member(e, args.get("member", null), false)
	if _is_error(shopper_v):
		return shopper_v
	var shopper: Dictionary = shopper_v
	var stock: Array = e.s["stock"]
	var rows: Array = []
	var start: int = page * 12
	var stop: int = (page + 1) * 12
	var i: int = start
	var row_no: int = start + 1
	while i < stop and i < stock.size():
		var ident: Variant = stock[i]
		var row: Dictionary = e.items[ident]
		rows.append({
			"no": row_no,
			"item_id": ident,
			"family": row["family"],
			"name": row["name"],
			"cost": int(row["cost"]),
			"value": int(row["value"]),
			"unusable": not usable(e, shopper, ident),
		})
		i += 1
		row_no += 1
	return [
		Events.state({"stock": rows}),
		Events.menu("outfitter", {"page": page}, rows),
	]


## Port of buy(e, member=None, item_no=None, item_id=None, skin="bow", **a):
## buy a stocked row by 1-based stock number or id, charge the member's
## strain fee multiplier (truncated), append the instance, and auto-equip
## usable weapon/armor/shield/fire pieces.
func buy(e, args: Dictionary = {}) -> Variant:
	var stock_v: Variant = e.s.get("stock", [])
	if typeof(stock_v) != TYPE_ARRAY or (stock_v as Array).is_empty():
		var opened: Variant = open_stock(e)
		if _is_error(opened):
			return opened
	var stock: Array = e.s["stock"]
	var item_id: Variant = args.get("item_id", null)
	if typeof(item_id) == TYPE_NIL:
		var item_no: Variant = args.get("item_no", null)
		var valid_no: bool = (
			typeof(item_no) == TYPE_INT
			and 1 <= int(item_no)
			and int(item_no) <= stock.size()
		)
		var no_err: Dictionary = Support.require(
			valid_no, "runtime_invalid_stock_number"
		)
		if not no_err.is_empty():
			return no_err
		item_id = stock[int(item_no) - 1]
	var stock_err: Dictionary = Support.require(
		_contains(stock, item_id), "runtime_item_is_not_stocked"
	)
	if not stock_err.is_empty():
		return stock_err
	var skin: Variant = args.get("skin", "bow")
	var skin_err: Dictionary = Support.require(
		_contains(FIRE_SKINS, skin), "runtime_invalid_fire_skin"
	)
	if not skin_err.is_empty():
		return skin_err
	var m_v: Variant = _member(e, args.get("member", null), true)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var row: Dictionary = e.items[item_id]
	var cap_err: Dictionary = Support.require(
		(m["items"] as Array).size() < int(e.rules["kit_cap"]), e.text("full")
	)
	if not cap_err.is_empty():
		return cap_err
	var strain_v: Variant = e.lookup("strains", m["strain"])
	if _is_error(strain_v):
		return strain_v
	var fee: float = float((strain_v as Dictionary)["fee_multiplier"])
	var price: int = int(float(int(row["cost"])) * fee)
	var exp: Dictionary = e.s["expedition"]
	var afford_err: Dictionary = Support.require(
		int(exp["treasury"]) >= price, e.text("afford")
	)
	if not afford_err.is_empty():
		return afford_err
	exp["treasury"] = int(exp["treasury"]) - price
	var inst: Dictionary = Support.item_instance(e, item_id, skin)
	(m["items"] as Array).append(inst)
	if usable(e, m, inst) and _contains(EQUIP_FAMILIES, row["family"]):
		m["in_use"][row["family"]] = item_id
	return [Events.state({"bought": item_id})]


## Port of kit_item(m, item): 1-based kit number (Python type(item) == int
## excludes bool) or first carried instance matching item_id; error record
## when out of range or not carried.
static func kit_item(m: Dictionary, item: Variant) -> Variant:
	var items: Array = m["items"]
	if typeof(item) == TYPE_INT:
		var num: int = int(item)
		if not (1 <= num and num <= items.size()):
			return Errors.domain("", "runtime_invalid_kit_number")
		return items[num - 1]
	for entry in items:
		var inst: Dictionary = entry
		if _safe_eq(inst.get("item_id", null), item):
			return inst
	return Errors.domain("", "runtime_item_is_not_carried")


## Port of sell(e, item, member=None, **a): sell a carried unbound item for
## int(cost * sell_fraction); remove the first equal instance and clear any
## in_use slot whose ident no longer remains in the kit.
func sell(e, args: Dictionary = {}) -> Variant:
	if not args.has("item"):
		return _missing_args(e, "sell", ["item"])
	var item: Variant = args.get("item", null)
	var m_v: Variant = _member(e, args.get("member", null), false)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var inst_v: Variant = kit_item(m, item)
	if _is_error(inst_v):
		return inst_v
	var inst: Dictionary = inst_v
	var bound_err: Dictionary = Support.require(
		not _py_truthy(inst.get("bound", false)), e.text("bound")
	)
	if not bound_err.is_empty():
		return bound_err
	var inst_id: Variant = inst["item_id"]
	var row: Dictionary = e.items[inst_id]
	var value: int = int(float(int(row["cost"])) * float(e.rules["sell_fraction"]))
	var exp: Dictionary = e.s["expedition"]
	var overflow_err: Dictionary = Support.require(
		int(exp["treasury"]) + value <= int(e.rules["treasury_cap"]),
		e.text("overflow"),
	)
	if not overflow_err.is_empty():
		return overflow_err
	exp["treasury"] = int(exp["treasury"]) + value
	_remove_inst(m["items"], inst)
	var in_use: Dictionary = m["in_use"]
	var keys: Array = in_use.keys()
	for key in keys:
		if not in_use.has(key):
			continue
		var ident: Variant = in_use[key]
		if _safe_eq(ident, inst_id):
			var remaining := false
			for entry in m["items"]:
				if _safe_eq((entry as Dictionary).get("item_id", null), ident):
					remaining = true
					break
			if not remaining:
				in_use.erase(key)
	return [Events.state({"sold": inst_id})]


## Port of use_item(e, item, member=None, target_member=None, **a): phial
## scent at site04, folio reading at a post, tonics healing the target and
## consuming the item, equipping weapon/armor/shield/fire, else name MSG.
func use_item(e, args: Dictionary = {}) -> Variant:
	if not args.has("item"):
		return _missing_args(e, "use_item", ["item"])
	var item: Variant = args.get("item", null)
	var m_v: Variant = _member(e, args.get("member", null), true)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var inst_v: Variant = kit_item(m, item)
	if _is_error(inst_v):
		return inst_v
	var inst: Dictionary = inst_v
	var row: Dictionary = e.items[inst["item_id"]]
	var row_id: Variant = row.get("id", null)
	var family: Variant = row.get("family", null)
	if (
		typeof(row_id) == TYPE_STRING
		and PHIALS.has(row_id)
	):
		var world: Dictionary = e.s["world"]
		if _safe_eq(world.get("map_id", null), "site04"):
			var sites_v: Variant = world.get("sites", null)
			if typeof(sites_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'sites'")
			var sites: Dictionary = sites_v
			if not sites.has("site04"):
				return _bad_args(e, "'site04'")
			var site_v: Variant = sites["site04"]
			if typeof(site_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'site04'")
			var site: Dictionary = site_v
			var flags_v: Variant = site.get("flags", null)
			if typeof(flags_v) != TYPE_DICTIONARY:
				return _bad_args(e, "'flags'")
			var site_flags: Dictionary = flags_v
			site_flags["scent"] = row_id
			if row_id == "sweet_phial":
				return Support.emit("DLG-045")
			return Support.emit("The foul scent drives the viper back.")
	if _safe_eq(family, "folio"):
		var phase_err: Dictionary = Support.require(
			_safe_eq(e.s["phase"], "post"), "runtime_read_folios_at_a_post"
		)
		if not phase_err.is_empty():
			return phase_err
		if _py_truthy(row.get("sealed", false)):
			return Support.emit("sealed")
		var text: String
		if _py_truthy(row.get("payload", null)):
			var folio_v: Variant = e.lookup("folios", row["payload"])
			if _is_error(folio_v):
				return folio_v
			text = str((folio_v as Dictionary)["text"])
		else:
			if not row.has("text"):
				return _bad_args(e, "'text'")
			text = str(row["text"])
		return Support.emit(text)
	if _safe_eq(family, "tonic"):
		var target_arg: Variant = args.get("target_member", null)
		var target_id: Variant = target_arg if _py_truthy(target_arg) else m["id"]
		var target_v: Variant = _member(e, target_id, true)
		if _is_error(target_v):
			return target_v
		var target: Dictionary = target_v
		var target_err: Dictionary = Support.require(
			_contains(e.s["expedition"]["members"], target["id"]),
			"runtime_target_is_not_in_expedition",
		)
		if not target_err.is_empty():
			return target_err
		if row.has("hp"):
			if not row.has("cure_tier"):
				return _bad_args(e, "'cure_tier'")
			Body.heal(e, target, row["hp"], row["cure_tier"])
		if row.has("mp"):
			target["mp_cur"] = mini(
				int(target["mp_max"]), int(target["mp_cur"]) + int(row["mp"])
			)
		_remove_inst(m["items"], inst)
		return [Events.state({"used": row["id"], "target": target["id"]})]
	if _contains(EQUIP_FAMILIES, family):
		var use_err: Dictionary = Support.require(
			usable(e, m, inst), e.text("unusable")
		)
		if not use_err.is_empty():
			return use_err
		m["in_use"][family] = row["id"]
		return [Events.state({"equipped": row["name"]})]
	return Support.emit(str(row["name"]))


## Python sorted(pool, key=(is_elder, value), reverse=True) order: elder
## rows first, then higher value, ties keep original pool index order.
static func _dist_comes_before(e, a: Array, b: Array) -> bool:
	var a_item: Dictionary = a[1]
	var b_item: Dictionary = b[1]
	var a_row: Dictionary = e.items[a_item["item_id"]]
	var b_row: Dictionary = e.items[b_item["item_id"]]
	var a_elder: bool = _has_elder_flag(a_row)
	var b_elder: bool = _has_elder_flag(b_row)
	if a_elder != b_elder:
		return a_elder
	var av: int = int(a_row["value"])
	var bv: int = int(b_row["value"])
	if av != bv:
		return av > bv
	return int(a[0]) < int(b[0])


## Port of distribute(e, item=None, member=None, **a): without item lists
## the expedition found_items pool sorted elder-first/high-value with per-
## member usability and the distribute menu; with a 1-based int item moves
## the instance to a member's kit (auto-equipping usable gear).
func distribute(e, args: Dictionary = {}) -> Variant:
	var item: Variant = args.get("item", null)
	var pool: Array = e.s["expedition"]["found_items"]
	if typeof(item) == TYPE_NIL:
		var pairs: Array = []
		for idx in pool.size():
			pairs.append([idx, pool[idx]])
		for i in range(1, pairs.size()):
			var cur: Array = pairs[i]
			var j := i - 1
			while j >= 0 and _dist_comes_before(e, cur, pairs[j]):
				pairs[j + 1] = pairs[j]
				j -= 1
			pairs[j + 1] = cur
		var party: Array = Support.party(e)
		var ordered: Array = []
		for pair in pairs:
			var inst: Dictionary = pair[1]
			var copy: Dictionary = {}
			for k in inst:
				copy[k] = inst[k]
			var usability: Dictionary = {}
			for m_row in party:
				var m: Dictionary = m_row
				usability[m["id"]] = usable(e, m, inst)
			copy["usability"] = usability
			ordered.append(copy)
		var options: Array = []
		for index in pool.size():
			var p_item: Dictionary = pool[index]
			options.append({
				"key": str(index + 1),
				"label": e.items[p_item["item_id"]]["name"],
				"verb": "post.distribute",
				"args": {"item": index + 1},
			})
		return [
			Events.state({"pool": ordered}),
			Events.menu("distribute", {}, options),
		]
	var valid_item: bool = (
		typeof(item) == TYPE_INT
		and 1 <= int(item)
		and int(item) <= pool.size()
	)
	var item_err: Dictionary = Support.require(
		valid_item, "runtime_invalid_pool_number"
	)
	if not item_err.is_empty():
		return item_err
	var m_v: Variant = _member(e, args.get("member", null), false)
	if _is_error(m_v):
		return m_v
	var m: Dictionary = m_v
	var cap_err: Dictionary = Support.require(
		(m["items"] as Array).size() < int(e.rules["kit_cap"]), e.text("full")
	)
	if not cap_err.is_empty():
		return cap_err
	var inst_v: Variant = pool.pop_at(int(item) - 1)
	var inst: Dictionary = inst_v
	(m["items"] as Array).append(inst)
	var row: Dictionary = e.items[inst["item_id"]]
	if (
		_contains(EQUIP_FAMILIES, row["family"])
		and usable(e, m, inst)
	):
		m["in_use"][row["family"]] = row["id"]
	return [Events.state({"distributed": inst["item_id"]})]


## Port of trade(e, src_member, dst_member, item, **a): sell-flag or
## dst_member 7 absent from the expedition delegates to sell(src_member);
## otherwise move the first carried instance to dst (unbound, dst kit room)
## and delete any src in_use slot matching its item_id (Python exact).
func trade(e, args: Dictionary = {}) -> Variant:
	var missing: Array = []
	for name in ["src_member", "dst_member", "item"]:
		if not args.has(name):
			missing.append(name)
	if not missing.is_empty():
		return _missing_args(e, "trade", missing)
	var src_member: Variant = args.get("src_member", null)
	var dst_member: Variant = args.get("dst_member", null)
	var item: Variant = args.get("item", null)
	if (
		_py_truthy(args.get("sell", null))
		or (
			_safe_eq(dst_member, 7)
			and not _contains(e.s["expedition"]["members"], 7)
		)
	):
		return sell(e, {"item": item, "member": src_member})
	var src_v: Variant = _member(e, src_member, false)
	if _is_error(src_v):
		return src_v
	var src: Dictionary = src_v
	var dst_v: Variant = _member(e, dst_member, false)
	if _is_error(dst_v):
		return dst_v
	var dst: Dictionary = dst_v
	var inst_v: Variant = kit_item(src, item)
	if _is_error(inst_v):
		return inst_v
	var inst: Dictionary = inst_v
	var bound_err: Dictionary = Support.require(
		not _py_truthy(inst.get("bound", false)), e.text("bound")
	)
	if not bound_err.is_empty():
		return bound_err
	var cap_err: Dictionary = Support.require(
		(dst["items"] as Array).size() < int(e.rules["kit_cap"]), e.text("full")
	)
	if not cap_err.is_empty():
		return cap_err
	_remove_inst(src["items"], inst)
	(dst["items"] as Array).append(inst)
	var src_in_use: Dictionary = src["in_use"]
	var keys: Array = src_in_use.keys()
	for key in keys:
		if not src_in_use.has(key):
			continue
		if _safe_eq(src_in_use[key], inst["item_id"]):
			src_in_use.erase(key)
	return [Events.state({"traded": inst["item_id"]})]


## Internal helper (NOT a verb): Python def give(e, ident, unique=False).
## Later tasks call e.call_director("outfitter", "give", {"ident": ...}).
## Returns the event Array, or a DomainError record when a require fails.
func give(e, args: Dictionary = {}) -> Variant:
	if not args.has("ident"):
		return _missing_args(e, "give", ["ident"])
	var ident: Variant = args.get("ident", null)
	if typeof(ident) != TYPE_STRING or not (e.items as Dictionary).has(ident):
		return _bad_args(e, "'%s'" % _py_str(ident))
	var _unique: bool = _py_truthy(args.get("unique", false))
	var row: Dictionary = e.items[ident]
	var flags: Dictionary = e.s["flags"]
	if (
		_py_truthy(row.get("unique", false))
		and (
			_py_truthy(flags.get("collected." + ident, null))
			or Support.held(e, ident)
		)
	):
		return []
	var inst: Dictionary = Support.item_instance(e, ident, "bow")
	var exp: Dictionary = e.s["expedition"]
	if _py_truthy(inst.get("bound", false)):
		var receiver: Dictionary = {}
		var found_receiver := false
		for m_row in Support.party(e):
			var m: Dictionary = m_row
			if (m["items"] as Array).size() < int(e.rules["kit_cap"]):
				receiver = m
				found_receiver = true
				break
		if found_receiver:
			(receiver["items"] as Array).append(inst)
		else:
			var pool_err: Dictionary = Support.require(
				(exp["found_items"] as Array).size() < int(e.rules["found_cap"]),
				"runtime_found_items_pool_full",
			)
			if not pool_err.is_empty():
				return pool_err
			(exp["found_items"] as Array).append(inst)
	else:
		var pool_err2: Dictionary = Support.require(
			(exp["found_items"] as Array).size() < int(e.rules["found_cap"]),
			"runtime_found_items_pool_full",
		)
		if not pool_err2.is_empty():
			return pool_err2
		(exp["found_items"] as Array).append(inst)
	if _py_truthy(row.get("unique", false)):
		flags["collected." + ident] = true
	if KEY_VALUABLES.has(ident):
		flags[ident] = true
	if ident == "crystal_resonator":
		flags["resonator_held"] = true
	e.call_director("quests", "update_score", {})
	return [Events.state({"found": ident})]
