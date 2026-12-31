# Version: 0.2.0 | 2026-12-31
## Outfitter director tests (Task 19): ported from tests/traces/
## test_post_domain.py trace04_05 (shop list/buy/use_item/trade/sell/equip
## flow), tests/test_presentation.py shop.list page usage,
## tests/properties/test_economy.py invalid shop.buy item_no, plus BR-8/9
## kit, in-use slots, prereq/elder usable flags and trade/distribute rules.
##
## Reachability: non-empty post.distribute pool is runtime-locked until
## found_items gain a production source (combat T21/scripts T24/give) and is
## excluded here because PyJson int-key serialization lands with T18; the
## site04 phial branch is runtime-locked until sites (T23); the sell
## treasury-overflow cap needs wealth > 65000 (unreachable pre-campaign); the
## give helper has no verb and is exercised through the documented
## call_director internal-helper convention. All game setup uses production
## commands; no direct e.s writes.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const Outfitter := preload("res://sim/directors/outfitter.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t19-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


func _fresh(tag: String) -> Array:
	var home := _home(tag)
	var j = Journey.new(home, 7)
	return [j, home]


## Dispatch through Journey with allow_error so failures record through t
## (no script-error assertion abort).
func _do(j, verb: String, args: Dictionary = {}, note: String = "") -> Array:
	var res: Array = j.do(verb, args, null, true)
	var errors: Array = []
	for ev in res:
		if ev["kind"] == "ERROR":
			errors.append(ev)
	t.eq(errors, [], note + ": no ERROR on " + verb)
	return res


func _muster(j, note: String = "muster") -> void:
	_do(j, "session.new", {}, note + " session.new")
	for mid in range(1, 7):
		_do(j, "chr.add", {"member": mid}, note + " add " + str(mid))


func _fund(j, note: String = "fund") -> void:
	for m in j.e.s["roster"]:
		if int(m["credit"]) > 0:
			_do(
				j, "credit.withdraw",
				{"member": m["id"], "amount": m["credit"]},
				note + " withdraw member " + str(m["id"]),
			)


func _recruit_ratling(j, name: String, note: String = "recruit") -> void:
	_do(j, "chr.begin_recruit", {}, note + " begin")
	_do(j, "chr.pick_strain", {"strain": "ratling"}, note + " strain")
	_do(
		j, "chr.pick_profession", {"prof": "cat_burglar"},
		note + " profession",
	)
	_do(j, "chr.accept", {"name": name}, note + " accept")


func _expect_error(
	j, verb: String, args: Dictionary, expected_reason: String, note: String
) -> void:
	var before_state := _snapshot(j.e.s)
	var before_rng := PyJson.dumps(j.e.rng.state())
	var res: Array = j.do(verb, args, null, true)
	t.eq(res.size(), 1, note + ": one ERROR event")
	if res.size() > 0:
		t.eq(res[0]["kind"], "ERROR", note + ": ERROR kind")
		t.eq(res[0]["data"]["verb"], verb, note + ": dispatch verb stamped")
		t.eq(res[0]["data"]["reason"], expected_reason, note + ": reason")
		t.eq(res[0]["tick"], j.e.s["tick"], note + ": pre-failure tick")
	t.eq(_snapshot(j.e.s), before_state, note + ": state rolled back")
	t.eq(PyJson.dumps(j.e.rng.state()), before_rng, note + ": rng rolled back")


## Canonical snapshot: PyJson refuses non-string dict keys and
## expedition.ranks is int-keyed once mustered, so stringify keys.
func _snapshot(v) -> String:
	return PyJson.dumps(_string_keys(v))


func _string_keys(v):
	match typeof(v):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in v:
				out[str(k)] = _string_keys(v[k])
			return out
		TYPE_ARRAY:
			var out: Array = []
			for item in v:
				out.append(_string_keys(item))
			return out
		_:
			return v


func _ev(res: Array, index: int = 0) -> Dictionary:
	if res.size() > index and typeof(res[index]) == TYPE_DICTIONARY:
		return res[index]
	return {}


func _is_err(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _err_reason(v) -> String:
	if not _is_err(v):
		return ""
	return str((v as Dictionary).get("reason", ""))


func _find_row(rows: Array, item_id: String) -> Dictionary:
	for row in rows:
		if row["item_id"] == item_id:
			return row
	return {}


func _kit_ids(e, member_id: int) -> Array:
	for m in e.s["roster"]:
		if m["id"] == member_id:
			var out: Array = []
			for item in m["items"]:
				out.append(item["item_id"])
			return out
	return []


# --- trace04_05 shop/use/trade/sell/equip flow ------------------------------


func test_trace04_05_shop_credit_and_kit() -> void:
	# TRACE-04/05; FR-TWN-001/002/006; BR-7/8/9/10/35.
	var pair := _fresh("trace0405")
	var j = pair[0]
	var home: String = pair[1]
	t.eq(Outfitter.DIRECTOR_NAME, "outfitter", "director name")
	_muster(j)
	var e = j.e
	_fund(j, "trace")
	t.eq(e.s["expedition"]["treasury"], 9000, "total withdrawn treasury 9000")
	_do(j, "credit.deposit", {"amount": 6000}, "trace deposit 6000")
	t.eq(e.s["expedition"]["treasury"], 3000, "deposit leaves 3000")
	var rng_before := PyJson.dumps(e.rng.log)
	var list_res := _do(j, "shop.list", {"member": 1, "page": 0}, "shop.list 0")
	t.eq(list_res.size(), 2, "shop.list state + menu")
	t.eq(_ev(list_res, 0).get("kind", ""), "STATE", "stock STATE first")
	t.eq(_ev(list_res, 1).get("kind", ""), "MENU", "outfitter MENU second")
	var stock_rows: Array = _ev(list_res, 0).get("data", {}).get("stock", [])
	t.eq(stock_rows.size(), 12, "page 0 twelve rows")
	t.eq(
		stock_rows[0],
		{
			"no": 1,
			"item_id": "melee_2",
			"family": "weapon",
			"name": "Pocket Knife",
			"cost": 50,
			"value": 1,
			"unusable": false,
		},
		"seed 7 stock row 1 oracle",
	)
	var menu: Dictionary = _ev(list_res, 1).get("data", {})
	t.eq(menu.get("menu_id", ""), "outfitter", "outfitter menu id")
	t.eq(menu.get("ctx", {}), {"page": 0}, "page 0 ctx")
	t.eq(menu.get("slots", []), stock_rows, "menu slots mirror stock rows")

	var buy_res := _do(
		j, "shop.buy", {"member": 1, "item_id": "folio_IV"},
		"buy folio_IV",
	)
	t.eq(_ev(buy_res).get("kind", ""), "STATE", "buy folio STATE")
	t.eq(_ev(buy_res).get("data", {}), {"bought": "folio_IV"}, "bought delta")
	t.eq(_ev(buy_res).get("data", {}).keys(), ["bought"], "bought key order")
	t.eq(e.s["expedition"]["treasury"], 2950, "treasury minus folio 50")
	t.eq(
		e.s["roster"][0]["items"][-1],
		{"item_id": "folio_IV", "skin": null, "bound": false},
		"folio instance appended",
	)

	var use_res := _do(
		j, "post.use_item", {"member": 1, "item": "folio_IV"},
		"use folio_IV",
	)
	t.eq(use_res.size(), 1, "folio read one MSG")
	var use_ev := _ev(use_res)
	t.eq(use_ev.get("kind", ""), "MSG", "folio read MSG")
	t.eq(use_ev.get("data", {}).keys(), ["txt_id", "fmt"], "MSG key order")
	t.eq(
		use_ev.get("data", {}).get("txt_id", ""),
		e.lookup("folios", "IV")["text"],
		"folio IV text from folios table",
	)
	t.eq(use_ev.get("data", {}).get("fmt", null), {}, "MSG fmt empty")
	t.eq(
		_kit_ids(e, 1).has("folio_IV"), true,
		"reading a folio keeps it in the kit",
	)

	var trade_res := _do(
		j, "post.trade",
		{"src_member": 1, "dst_member": 2, "item": "folio_IV"},
		"trade folio",
	)
	t.eq(_ev(trade_res).get("kind", ""), "STATE", "trade STATE")
	t.eq(_ev(trade_res).get("data", {}), {"traded": "folio_IV"}, "traded delta")
	t.eq(_ev(trade_res).get("data", {}).keys(), ["traded"], "traded key order")
	t.eq(_kit_ids(e, 1).has("folio_IV"), false, "src lost folio")
	t.eq(_kit_ids(e, 2).has("folio_IV"), true, "dst gained folio")

	var sell_res := _do(
		j, "shop.sell", {"member": 2, "item": "folio_IV"}, "sell folio",
	)
	t.eq(_ev(sell_res).get("kind", ""), "STATE", "sell STATE")
	t.eq(_ev(sell_res).get("data", {}), {"sold": "folio_IV"}, "sold delta")
	t.eq(_ev(sell_res).get("data", {}).keys(), ["sold"], "sold key order")
	t.eq(e.s["expedition"]["treasury"], 2975, "treasury plus folio sell 25")
	t.eq(_kit_ids(e, 2).has("folio_IV"), false, "dst lost sold folio")

	var tonic_res := _do(
		j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"},
		"buy nerve tonic",
	)
	t.eq(
		_ev(tonic_res).get("data", {}), {"bought": "nerve_tonic_1"},
		"bought nerve tonic",
	)
	t.eq(e.s["expedition"]["treasury"], 2945, "treasury minus nerve 30")

	var use_tonic := _do(
		j, "post.use_item", {"member": 1, "item": "nerve_tonic_1"},
		"use nerve tonic",
	)
	t.eq(use_tonic.size(), 1, "tonic use one event")
	var tonic_ev := _ev(use_tonic)
	t.eq(tonic_ev.get("kind", ""), "STATE", "tonic use STATE")
	t.eq(
		tonic_ev.get("data", {}),
		{"used": "nerve_tonic_1", "target": 1},
		"tonic used/target delta",
	)
	t.eq(
		tonic_ev.get("data", {}).keys(), ["used", "target"],
		"used/target key order",
	)
	t.eq(
		_kit_ids(e, 1).has("nerve_tonic_1"), false,
		"tonic consumed from kit",
	)

	var armor_res := _do(
		j, "shop.buy", {"member": 1, "item_id": "armor_1"},
		"buy armor_1",
	)
	t.eq(_ev(armor_res).get("data", {}), {"bought": "armor_1"}, "bought armor")
	t.eq(e.s["expedition"]["treasury"], 2895, "treasury minus armor 50")
	t.eq(
		e.s["roster"][0]["in_use"]["armor"], "armor_1",
		"armor_1 in use after buy",
	)
	t.eq(PyJson.dumps(e.rng.log), rng_before, "shop flow consumes no rng draws")
	_expect_error(
		j, "credit.withdraw", {"member": 1, "amount": 65001},
		"Insufficient credit.", "trace invalid withdraw 65001",
	)
	Paths.remove_tree(home)


# --- list_page paging, coercion, unusable flags -----------------------------


func test_list_page_paging_next_coercion_and_unusable() -> void:
	var pair := _fresh("list_page")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var row_keys := [
		"no", "item_id", "family", "name", "cost", "value", "unusable",
	]
	var res := _do(
		j, "shop.list", {"member": 1, "page": 0}, "list page 0",
	)
	var state_ev := _ev(res, 0)
	var menu_ev := _ev(res, 1)
	var rows: Array = state_ev.get("data", {}).get("stock", [])
	t.eq(rows.size(), 12, "page 0 has 12 rows")
	for i in rows.size():
		var row: Dictionary = rows[i]
		t.eq(row.keys(), row_keys, "row %d key order" % i)
		t.eq(row["no"], i + 1, "row %d number" % i)
		t.eq(typeof(row["cost"]), TYPE_INT, "row %d cost int" % i)
		t.eq(typeof(row["value"]), TYPE_INT, "row %d value int" % i)
		t.eq(typeof(row["unusable"]), TYPE_BOOL, "row %d unusable bool" % i)
		var source: Dictionary = e.items[row["item_id"]]
		t.eq(row["family"], source["family"], "row %d family" % i)
		t.eq(row["name"], source["name"], "row %d name" % i)
		t.eq(row["cost"], source["cost"], "row %d cost" % i)
		t.eq(row["value"], source["value"], "row %d value" % i)
	t.eq(e.s["shop_page"], 0, "shop_page 0 recorded")
	t.eq(menu_ev.get("data", {}).get("ctx", {}), {"page": 0}, "ctx page 0")
	t.eq(menu_ev.get("data", {}).get("slots", []), rows, "slots equal rows")

	# next advances from the stored page.
	res = _do(j, "shop.list", {"member": 1, "next": true}, "list next from 0")
	rows = _ev(res, 0).get("data", {}).get("stock", [])
	t.eq(e.s["shop_page"], 1, "next stored page 1")
	t.eq(rows.size(), 12, "page 1 12 rows")
	t.eq(rows[0]["no"], 13, "page 1 starts at no 13")
	t.eq(rows[0]["item_id"], "nerve_tonic_2", "page 1 first item")
	t.eq(_ev(res, 1).get("data", {}).get("ctx", {}), {"page": 1}, "ctx 1")

	# Partial final page (47 stock = pages 0..3, page 3 has 11 rows).
	res = _do(j, "shop.list", {"member": 1, "page": 3}, "list page 3")
	rows = _ev(res, 0).get("data", {}).get("stock", [])
	t.eq(rows.size(), 11, "page 3 partial 11 rows")
	t.eq(rows[0]["no"], 37, "page 3 starts at no 37")
	t.eq(rows[0]["item_id"], "fire_3", "page 3 first item")
	t.eq(rows[10]["no"], 47, "page 3 last no 47")
	t.eq(rows[10]["item_id"], "club_gazette_1932", "page 3 last item")

	res = _do(j, "shop.list", {"member": 1, "next": true}, "list next from 3")
	rows = _ev(res, 0).get("data", {}).get("stock", [])
	t.eq(e.s["shop_page"], 4, "next past end page 4")
	t.eq(rows, [], "beyond-end page empty rows")
	t.eq(
		_ev(res, 1).get("data", {}).get("slots", []), [],
		"beyond-end menu slots empty",
	)

	# Absent page defaults to 0; falsy next leaves explicit page alone.
	res = _do(j, "shop.list", {"member": 1}, "list default page")
	t.eq(e.s["shop_page"], 0, "absent page defaults 0")
	t.eq(_ev(res, 0).get("data", {}).get("stock", []).size(), 12, "default 12")
	res = _do(
		j, "shop.list", {"member": 1, "page": 2, "next": false},
		"next false keeps page",
	)
	t.eq(e.s["shop_page"], 2, "next false page 2")
	rows = _ev(res, 0).get("data", {}).get("stock", [])
	t.eq(rows[0]["no"], 25, "page 2 starts at no 25")
	t.eq(rows[0]["item_id"], "armor_1", "page 2 first item")
	res = _do(
		j, "shop.list", {"member": 1, "page": 2, "next": null},
		"next null keeps page",
	)
	t.eq(e.s["shop_page"], 2, "next null page 2")

	# Python int(page) coercion: strings (strip/sign), floats truncate, bool.
	for case in [["1", 1], [1.9, 1], [true, 1], [" 2 ", 2], ["+2", 2], [2.0, 2]]:
		res = _do(
			j, "shop.list", {"member": 1, "page": case[0]},
			"page coercion " + var_to_str(case[0]),
		)
		t.eq(e.s["shop_page"], case[1], "page coerced " + var_to_str(case[0]))

	# Invalid pages reject and roll back.
	_expect_error(
		j, "shop.list", {"member": 1, "page": -1},
		"Invalid page.", "negative page",
	)
	_expect_error(
		j, "shop.list", {"member": 1, "page": -5},
		"Invalid page.", "more negative page",
	)
	_expect_error(
		j, "shop.list", {"member": 1, "page": "abc"},
		"Invalid command arguments. invalid literal for int() with base 10: 'abc'",
		"non-numeric page",
	)
	_expect_error(
		j, "shop.list", {"member": 1, "page": null},
		"Invalid command arguments. int() argument must be a string, a bytes-like object or a real number, not 'NoneType'",
		"null page",
	)
	_expect_error(
		j, "shop.list", {"member": 1, "page": []},
		"Invalid command arguments. int() argument must be a string, a bytes-like object or a real number, not 'list'",
		"list page",
	)
	_expect_error(
		j, "shop.list", {"member": 1, "page": {}},
		"Invalid command arguments. int() argument must be a string, a bytes-like object or a real number, not 'dict'",
		"dict page",
	)
	_expect_error(
		j, "shop.list", {"member": 999, "page": 0},
		"Unknown member.", "unknown shopper",
	)
	_expect_error(
		j, "shop.list", {"member": "1", "page": 0},
		"Unknown member.", "string shopper",
	)
	_expect_error(
		j, "shop.list", {"member": [], "page": 0},
		"Unknown member.", "array shopper",
	)

	# BR-9 unusable flags: member 2 has str 4; shield_5 needs str 5.
	res = _do(j, "shop.list", {"member": 2, "page": 1}, "member 2 page 1")
	rows = _ev(res, 0).get("data", {}).get("stock", [])
	var shield5 := _find_row(rows, "shield_5")
	t.eq(shield5.get("no", -1), 24, "shield_5 row no 24")
	t.eq(shield5.get("unusable", false), true, "member 2 cannot use shield_5")
	t.eq(
		_find_row(rows, "shield_4").get("unusable", true), false,
		"member 2 can use shield_4",
	)
	t.eq(
		_find_row(rows, "nerve_tonic_2").get("unusable", true), false,
		"empty-prereq tonic usable",
	)
	res = _do(j, "shop.list", {"member": 1, "page": 1}, "member 1 page 1")
	rows = _ev(res, 0).get("data", {}).get("stock", [])
	t.eq(
		_find_row(rows, "shield_5").get("unusable", true), false,
		"member 1 can use shield_5",
	)
	Paths.remove_tree(home)


# --- buy success paths, skin, fee multiplier, auto-equip --------------------


func test_buy_number_skin_fee_and_auto_equip() -> void:
	var pair := _fresh("buy_success")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_fund(j)
	var e = j.e

	# item_no resolves stock[item_no - 1]; member 1 auto-equips usable weapon.
	var res := _do(
		j, "shop.buy", {"member": 1, "item_no": 1}, "buy item_no 1",
	)
	t.eq(_ev(res).get("data", {}), {"bought": "melee_2"}, "item_no 1 bought")
	t.eq(e.s["expedition"]["treasury"], 8950, "melee_2 costs 50")
	t.eq(e.s["roster"][0]["in_use"]["weapon"], "melee_2", "weapon auto-equipped")

	res = _do(
		j, "shop.buy", {"member": 1, "item_no": 11}, "buy tonic item_no 11",
	)
	t.eq(_ev(res).get("data", {}), {"bought": "nerve_tonic_1"}, "item_no 11")
	t.eq(e.s["expedition"]["treasury"], 8920, "nerve_tonic_1 costs 30")
	t.eq(e.s["roster"][0]["in_use"]["weapon"], "melee_2", "tonic leaves weapon")

	# Unusable fire_5 does not overwrite member 2's fire slot.
	res = _do(
		j, "shop.buy", {"member": 2, "item_id": "fire_5"}, "buy unusable fire",
	)
	t.eq(_ev(res).get("data", {}), {"bought": "fire_5"}, "fire_5 bought")
	t.eq(e.s["expedition"]["treasury"], 8170, "fire_5 costs 750")
	t.eq(e.s["roster"][1]["in_use"]["fire"], "fire_1", "unusable keeps fire_1")
	t.eq(
		e.s["roster"][1]["items"][-1],
		{"item_id": "fire_5", "skin": "bow", "bound": false},
		"fire_5 default bow skin",
	)

	# Fire skin rifle stored; non-fire skin ignored in instance.
	res = _do(
		j, "shop.buy",
		{"member": 1, "item_id": "fire_2", "skin": "rifle"},
		"buy fire_2 rifle",
	)
	t.eq(_ev(res).get("data", {}), {"bought": "fire_2"}, "fire_2 bought")
	t.eq(e.s["expedition"]["treasury"], 8020, "fire_2 costs 150")
	t.eq(
		e.s["roster"][0]["items"][-1],
		{"item_id": "fire_2", "skin": "rifle", "bound": false},
		"rifle skin stored",
	)
	t.eq(e.s["roster"][0]["in_use"]["fire"], "fire_2", "fire_2 auto-equipped")
	res = _do(
		j, "shop.buy",
		{"member": 1, "item_id": "melee_3", "skin": "rifle"},
		"buy melee with skin arg",
	)
	t.eq(_ev(res).get("data", {}), {"bought": "melee_3"}, "melee_3 bought")
	t.eq(e.s["expedition"]["treasury"], 7870, "melee_3 costs 150")
	t.eq(
		e.s["roster"][0]["items"][-1],
		{"item_id": "melee_3", "skin": null, "bound": false},
		"non-fire instance skin is null",
	)

	# Strain fee_multiplier 1.5: ratling recruit pays 75 for cost 50.
	_recruit_ratling(j, "Ratty")
	_do(j, "credit.withdraw", {"member": 7, "amount": 1000}, "withdraw ratling")
	# Treasury was 7870 + 1000 = 8870.
	t.eq(e.s["expedition"]["treasury"], 8870, "ratling funds treasury")
	res = _do(
		j, "shop.buy", {"member": 7, "item_id": "melee_2"}, "ratling buy",
	)
	t.eq(_ev(res).get("data", {}), {"bought": "melee_2"}, "ratling bought")
	t.eq(e.s["expedition"]["treasury"], 8795, "ratling pays 50 * 1.5 = 75")
	t.eq(e.s["roster"][-1]["in_use"]["weapon"], "melee_2", "ratling equips")
	t.eq(
		e.s["roster"][-1]["items"][-1],
		{"item_id": "melee_2", "skin": null, "bound": false},
		"ratling instance appended",
	)
	Paths.remove_tree(home)


# --- buy error gates: stock number, stocked, skin, afford, kit cap ----------


func test_buy_errors_afford_kit_full_and_type_gates() -> void:
	var pair := _fresh("buy_errors")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	# Fund exactly 30 so one nerve tonic then a 50-cost item fails afford.
	_do(j, "credit.withdraw", {"member": 1, "amount": 30}, "withdraw 30")
	_do(j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"}, "buy nerve")
	t.eq(e.s["expedition"]["treasury"], 0, "treasury emptied")
	_expect_error(
		j, "shop.buy", {"member": 1, "item_id": "radium_tonic_1"},
		"You can't afford that", "afford gate by item_id",
	)
	_expect_error(
		j, "shop.buy", {"member": 1, "item_no": 10},
		"You can't afford that", "afford gate by item_no",
	)
	for bad_no in [0, -1, 99999, true, false, 1.0, "1", null, []]:
		_expect_error(
			j, "shop.buy", {"member": 1, "item_no": bad_no},
			"Invalid stock number.",
			"bad item_no " + var_to_str(bad_no),
		)
	_expect_error(
		j, "shop.buy", {"member": 1, "item_id": null, "item_no": null},
		"Invalid stock number.", "null item_id falls back to item_no gate",
	)
	for bad_id in ["nope", "armor_20", 1, [], {}]:
		_expect_error(
			j, "shop.buy", {"member": 1, "item_id": bad_id},
			"Item is not stocked.",
			"bad item_id " + var_to_str(bad_id),
		)
	_expect_error(
		j, "shop.buy", {"member": 1, "item_id": "nope", "skin": "sling"},
		"Item is not stocked.", "stocked gate precedes skin gate",
	)
	for bad_skin in ["sling", null, 1, [], {}]:
		_expect_error(
			j, "shop.buy", {"member": 1, "item_id": "melee_2", "skin": bad_skin},
			"Invalid fire skin.",
			"bad skin " + var_to_str(bad_skin),
		)
	_expect_error(
		j, "shop.buy", {"member": 999, "item_id": "melee_2"},
		"Unknown member.", "buy unknown member",
	)
	_expect_error(
		j, "shop.buy", {"member": "1", "item_id": "melee_2"},
		"Unknown member.", "buy string member",
	)
	Paths.remove_tree(home)

	# Kit full: starter 4 items + 5 purchases = 9; sixth purchase rejected.
	var pair2 := _fresh("kit_full")
	var j2 = pair2[0]
	var home2: String = pair2[1]
	_muster(j2, "kit")
	_fund(j2, "kit")
	var e2 = j2.e
	for item_id in [
		"melee_2", "melee_3", "nerve_tonic_1", "radium_tonic_1", "folio_IV",
	]:
		_do(
			j2, "shop.buy", {"member": 1, "item_id": item_id},
			"kit fill buy " + item_id,
		)
	t.eq(e2.s["roster"][0]["items"].size(), 9, "kit filled to cap 9")
	t.eq(e2.s["expedition"]["treasury"], 9000 - 330, "kit fill treasury")
	_expect_error(
		j2, "shop.buy", {"member": 1, "item_id": "folio_VIII"},
		"Kit full.", "kit cap rejects sixth purchase",
	)
	Paths.remove_tree(home2)


# --- sell value, kit numbers, in-use cleanup, bound, errors -----------------


func test_sell_value_kit_numbers_in_use_cleanup_and_errors() -> void:
	var pair := _fresh("sell")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_fund(j)
	var e = j.e
	t.eq(_kit_ids(e, 1), ["melee_1", "shield_1", "armor_1", "fire_1"], "starter kit")

	# Sell by kit number removes the item and clears its in-use slot.
	var res := _do(j, "shop.sell", {"member": 1, "item": 1}, "sell kit #1")
	t.eq(_ev(res).get("data", {}), {"sold": "melee_1"}, "sold melee_1")
	t.eq(_ev(res).get("data", {}).keys(), ["sold"], "sold key order")
	t.eq(e.s["expedition"]["treasury"], 9025, "melee_1 sells for 25")
	t.eq(_kit_ids(e, 1), ["shield_1", "armor_1", "fire_1"], "kit #1 removed")
	t.eq(e.s["roster"][0]["in_use"].has("weapon"), false, "weapon slot cleared")
	t.eq(
		e.s["roster"][0]["in_use"].keys(), ["shield", "armor", "fire"],
		"remaining in_use key order",
	)

	res = _do(j, "shop.sell", {"member": 1, "item": "armor_1"}, "sell armor_1")
	t.eq(_ev(res).get("data", {}), {"sold": "armor_1"}, "sold armor_1")
	t.eq(e.s["expedition"]["treasury"], 9050, "armor_1 sells for 25")
	t.eq(e.s["roster"][0]["in_use"].has("armor"), false, "armor slot cleared")

	# Value truncation: club_gazette costs 25 -> int(25 * 0.5) == 12.
	_do(
		j, "shop.buy", {"member": 1, "item_id": "club_gazette_1929"},
		"buy gazette",
	)
	t.eq(e.s["expedition"]["treasury"], 9025, "gazette costs 25")
	res = _do(
		j, "shop.sell", {"member": 1, "item": "club_gazette_1929"},
		"sell gazette",
	)
	t.eq(_ev(res).get("data", {}), {"sold": "club_gazette_1929"}, "sold gazette")
	t.eq(e.s["expedition"]["treasury"], 9037, "gazette sells for int(12.5)=12")
	t.eq(typeof(e.s["expedition"]["treasury"]), TYPE_INT, "treasury stays int")

	# Duplicate copies: in_use slot stays until the last copy is gone.
	_do(j, "shop.buy", {"member": 1, "item_id": "melee_2"}, "buy melee_2 a")
	_do(j, "shop.buy", {"member": 1, "item_id": "melee_2"}, "buy melee_2 b")
	t.eq(e.s["roster"][0]["in_use"]["weapon"], "melee_2", "melee_2 equipped")
	t.eq(
		_kit_ids(e, 1),
		["shield_1", "fire_1", "melee_2", "melee_2"],
		"two copies carried",
	)
	res = _do(j, "shop.sell", {"member": 1, "item": "melee_2"}, "sell copy a")
	t.eq(_ev(res).get("data", {}), {"sold": "melee_2"}, "sold first copy")
	t.eq(e.s["roster"][0]["in_use"].has("weapon"), true, "slot kept with copy")
	t.eq(
		_kit_ids(e, 1), ["shield_1", "fire_1", "melee_2"], "one copy remains",
	)
	res = _do(j, "shop.sell", {"member": 1, "item": "melee_2"}, "sell copy b")
	t.eq(_ev(res).get("data", {}), {"sold": "melee_2"}, "sold second copy")
	t.eq(e.s["roster"][0]["in_use"].has("weapon"), false, "slot cleared last copy")
	t.eq(_kit_ids(e, 1), ["shield_1", "fire_1"], "no copies remain")

	# Errors and defaults.
	_expect_error(
		j, "shop.sell", {"member": 1},
		"Invalid command arguments. sell() missing 1 required positional argument: 'item'",
		"missing item",
	)
	for bad_num in [0, -1, 99]:
		_expect_error(
			j, "shop.sell", {"member": 1, "item": bad_num},
			"Invalid kit number.", "bad kit number " + str(bad_num),
		)
	for bad_item in [1.0, true, false, "nope", null, []]:
		_expect_error(
			j, "shop.sell", {"member": 1, "item": bad_item},
			"Item is not carried.", "bad sell item " + var_to_str(bad_item),
		)
	_expect_error(
		j, "shop.sell", {"member": 999, "item": 1},
		"Unknown member.", "sell unknown member",
	)
	_expect_error(
		j, "shop.sell", {"member": "1", "item": 1},
		"Unknown member.", "sell string member",
	)
	# Absent member defaults to the first expedition member (id 1).
	res = _do(j, "shop.sell", {"item": "shield_1"}, "sell default member")
	t.eq(_ev(res).get("data", {}), {"sold": "shield_1"}, "default member sold")
	t.eq(e.s["roster"][0]["in_use"].has("shield"), false, "default slot cleared")
	t.eq(_kit_ids(e, 1), ["fire_1"], "default member kit reduced")
	Paths.remove_tree(home)


# --- use_item folios, sealed/gazette, tonics, target rules ------------------


func test_use_item_folios_tonics_targets_and_phase_gate() -> void:
	var pair := _fresh("use_folio")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_fund(j)
	var e = j.e

	# Readable folio emits folio table text and is retained.
	_do(j, "shop.buy", {"member": 1, "item_id": "folio_IV"}, "buy folio_IV")
	var res := _do(
		j, "post.use_item", {"member": 1, "item": "folio_IV"},
		"use folio_IV",
	)
	t.eq(
		_ev(res).get("data", {}).get("txt_id", ""),
		e.lookup("folios", "IV")["text"],
		"folio payload text",
	)
	t.eq(_kit_ids(e, 1).has("folio_IV"), true, "readable folio retained")

	# Sealed folio emits the "sealed" text id; no text lookup.
	_do(j, "shop.buy", {"member": 1, "item_id": "folio_XVI"}, "buy sealed")
	res = _do(
		j, "post.use_item", {"member": 1, "item": "folio_XVI"},
		"use sealed folio",
	)
	t.eq(_ev(res).get("kind", ""), "MSG", "sealed MSG")
	t.eq(_ev(res).get("data", {}).get("txt_id", ""), "sealed", "sealed txt_id")
	t.eq(_ev(res).get("data", {}).get("fmt", null), {}, "sealed fmt")
	t.eq(_kit_ids(e, 1).has("folio_XVI"), true, "sealed folio retained")

	# Payload-less folio (club gazette) emits row["text"].
	_do(
		j, "shop.buy", {"member": 1, "item_id": "club_gazette_1929"},
		"buy gazette",
	)
	res = _do(
		j, "post.use_item", {"member": 1, "item": "club_gazette_1929"},
		"use gazette",
	)
	t.eq(
		_ev(res).get("data", {}).get("txt_id", ""),
		e.items["club_gazette_1929"]["text"],
		"gazette row text",
	)

	# Nerve tonic: default target self, item consumed, full MP capped.
	_do(j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"}, "buy nerve 1")
	res = _do(
		j, "post.use_item", {"member": 1, "item": "nerve_tonic_1"},
		"use nerve self",
	)
	t.eq(
		_ev(res).get("data", {}),
		{"used": "nerve_tonic_1", "target": 1},
		"nerve self state",
	)
	t.eq(_kit_ids(e, 1).has("nerve_tonic_1"), false, "nerve consumed")

	# Explicit target_member heals target, consumes from user.
	_do(j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"}, "buy nerve 2")
	var m2_mp: int = int(e.s["roster"][1]["mp_cur"])
	res = _do(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": 2},
		"use nerve target 2",
	)
	t.eq(
		_ev(res).get("data", {}),
		{"used": "nerve_tonic_1", "target": 2},
		"nerve target 2 state",
	)
	t.eq(_kit_ids(e, 1).has("nerve_tonic_1"), false, "nerve consumed target 2")
	t.eq(int(e.s["roster"][1]["mp_cur"]), m2_mp, "full mp capped at max")
	t.eq(_kit_ids(e, 2).has("nerve_tonic_1"), false, "target kit untouched")

	# Falsy target_member (0/null) falls back to user id (Python or).
	_do(j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"}, "buy nerve 3")
	res = _do(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": 0},
		"use nerve falsy target",
	)
	t.eq(
		_ev(res).get("data", {}),
		{"used": "nerve_tonic_1", "target": 1},
		"falsy target falls back",
	)

	# Radium tonic heals via Body.heal (full hp capped), item consumed.
	_do(
		j, "shop.buy", {"member": 1, "item_id": "radium_tonic_1"},
		"buy radium",
	)
	res = _do(
		j, "post.use_item", {"member": 1, "item": "radium_tonic_1"},
		"use radium",
	)
	t.eq(
		_ev(res).get("data", {}),
		{"used": "radium_tonic_1", "target": 1},
		"radium state",
	)
	t.eq(
		e.s["roster"][0]["hp_cur"], e.s["roster"][0]["hp_max"],
		"full hp capped at max",
	)
	t.eq(_kit_ids(e, 1).has("radium_tonic_1"), false, "radium consumed")

	# Target must be in the expedition; unknown target errors first.
	_do(j, "chr.drop", {"member": 2}, "drop member 2")
	_do(j, "shop.buy", {"member": 1, "item_id": "nerve_tonic_1"}, "buy nerve 4")
	_expect_error(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": 2},
		"Target is not in expedition.",
		"target dropped from expedition",
	)
	_expect_error(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": 999},
		"Unknown member.",
		"unknown target",
	)
	_expect_error(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": "1"},
		"Unknown member.",
		"string target",
	)
	_expect_error(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": [2]},
		"Unknown member.",
		"non-empty array target",
	)
	# Empty containers are falsy in Python's `target_member or m["id"]`.
	res = _do(
		j,
		"post.use_item",
		{"member": 1, "item": "nerve_tonic_1", "target_member": []},
		"empty array target falls back",
	)
	t.eq(
		_ev(res).get("data", {}),
		{"used": "nerve_tonic_1", "target": 1},
		"empty array target uses self",
	)

	# Folio branch requires phase == post; reachable through direct handler
	# after production post.leave (trail.use_tonic lands with T20).
	_do(j, "post.leave", {}, "leave post")
	t.eq(e.s["phase"], "trail", "phase trail")
	var direct: Variant = e.call_director(
		"outfitter", "use_item", {"member": 1, "item": "folio_IV"},
	)
	t.is_true(_is_err(direct), "folio read outside post returns error record")
	t.eq(
		_err_reason(direct), "runtime_read_folios_at_a_post",
		"folio post phase reason id",
	)
	Paths.remove_tree(home)


# --- use_item equips weapon/armor/shield/fire + unusable/errors -------------


func test_use_item_equips_families_unusable_and_errors() -> void:
	var pair := _fresh("use_equip")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_fund(j)
	var e = j.e
	var purchases := [
		["melee_2", "bow", "Pocket Knife", "weapon", "melee_2"],
		["armor_2", "bow", "Hide Jerkin", "armor", "armor_2"],
		["shield_2", "bow", "Wicker Shield", "shield", "shield_2"],
		["fire_2", "rifle", "Short Bow", "fire", "fire_2"],
	]
	for p in purchases:
		_do(
			j, "shop.buy",
			{"member": 1, "item_id": p[0], "skin": p[1]},
			"buy " + p[0],
		)
		var res := _do(
			j, "post.use_item", {"member": 1, "item": p[0]},
			"equip " + p[0],
		)
		var ev := _ev(res)
		t.eq(ev.get("kind", ""), "STATE", p[0] + " equip STATE")
		t.eq(ev.get("data", {}), {"equipped": p[2]}, p[0] + " equipped name")
		t.eq(ev.get("data", {}).keys(), ["equipped"], p[0] + " key order")
		t.eq(
			e.s["roster"][0]["in_use"][p[3]], p[4],
			p[0] + " in_use updated",
		)
		t.eq(
			_kit_ids(e, 1).has(p[0]), true,
			p[0] + " equip keeps item in kit",
		)
	t.eq(e.s["roster"][0]["items"].size(), 8, "four equips keep all items")

	# Unusable equip is rejected and rolls back.
	_do(
		j, "shop.buy", {"member": 2, "item_id": "fire_5"},
		"buy unusable fire_5",
	)
	t.eq(e.s["roster"][1]["in_use"]["fire"], "fire_1", "buy keeps usable fire")
	_expect_error(
		j, "post.use_item", {"member": 2, "item": "fire_5"},
		"Unusable", "equip unusable fire_5",
	)

	_expect_error(
		j, "post.use_item", {"member": 1},
		"Invalid command arguments. use_item() missing 1 required positional argument: 'item'",
		"use_item missing item",
	)
	for bad_num in [0, -1, 99]:
		_expect_error(
			j, "post.use_item", {"member": 1, "item": bad_num},
			"Invalid kit number.", "use bad kit number " + str(bad_num),
		)
	for bad_item in [1.0, true, "nope", null, []]:
		_expect_error(
			j, "post.use_item", {"member": 1, "item": bad_item},
			"Item is not carried.",
			"use bad item " + var_to_str(bad_item),
		)
	_expect_error(
		j, "post.use_item", {"member": 999, "item": 1},
		"Unknown member.", "use unknown member",
	)
	_expect_error(
		j, "post.use_item", {"member": "1", "item": 1},
		"Unknown member.", "use string member",
	)
	Paths.remove_tree(home)


# --- trade success, sell redirect, bound, kit full, errors ------------------


func test_trade_success_sell_redirect_bound_and_errors() -> void:
	var pair := _fresh("trade")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_fund(j)
	var e = j.e

	# Trade by item id transfers item; in_use cleanup on src.
	_do(j, "shop.buy", {"member": 1, "item_id": "folio_IV"}, "buy folio")
	var res := _do(
		j, "post.trade",
		{"src_member": 1, "dst_member": 2, "item": "folio_IV"},
		"trade folio",
	)
	t.eq(_ev(res).get("data", {}), {"traded": "folio_IV"}, "traded folio")
	t.eq(_ev(res).get("data", {}).keys(), ["traded"], "traded key order")
	t.eq(_kit_ids(e, 2).has("folio_IV"), true, "dst has folio")

	# Trade by kit number (item 1) moves melee_1 and clears src weapon slot.
	res = _do(
		j, "post.trade", {"src_member": 1, "dst_member": 2, "item": 1},
		"trade kit #1",
	)
	t.eq(_ev(res).get("data", {}), {"traded": "melee_1"}, "traded melee_1")
	t.eq(_kit_ids(e, 1), ["shield_1", "armor_1", "fire_1"], "src kit reduced")
	t.eq(e.s["roster"][0]["in_use"].has("weapon"), false, "src weapon cleared")
	t.eq(
		e.s["roster"][1]["in_use"]["weapon"], "melee_1",
		"dst in_use untouched",
	)
	t.eq(_kit_ids(e, 2).has("melee_1"), true, "dst gained melee_1")

	# Duplicate copies: trade deletes any src in_use slot matching item_id
	# without checking remaining copies (Python exact).
	_do(j, "shop.buy", {"member": 1, "item_id": "melee_2"}, "buy melee_2 a")
	_do(j, "shop.buy", {"member": 1, "item_id": "melee_2"}, "buy melee_2 b")
	t.eq(e.s["roster"][0]["in_use"]["weapon"], "melee_2", "melee_2 equipped")
	res = _do(
		j, "post.trade", {"src_member": 1, "dst_member": 2, "item": "melee_2"},
		"trade one melee_2",
	)
	t.eq(_ev(res).get("data", {}), {"traded": "melee_2"}, "traded melee_2")
	t.eq(_kit_ids(e, 1).has("melee_2"), true, "one melee_2 remains in src")
	t.eq(
		e.s["roster"][0]["in_use"].has("weapon"), false,
		"src weapon slot deleted despite remaining copy",
	)

	# Trade sell flag redirects to sell(src_member).
	var treasury_before: int = int(e.s["expedition"]["treasury"])
	res = _do(
		j, "post.trade",
		{"src_member": 1, "dst_member": 2, "item": "shield_1", "sell": true},
		"trade sell redirect",
	)
	t.eq(_ev(res).get("data", {}), {"sold": "shield_1"}, "sell flag sold")
	t.eq(
		e.s["expedition"]["treasury"], treasury_before + 25,
		"sell redirect adds 25",
	)
	t.eq(_kit_ids(e, 1).has("shield_1"), false, "src lost shield_1")
	t.eq(e.s["roster"][0]["in_use"].has("shield"), false, "shield slot cleared")

	# dst_member 7 not in the expedition also redirects to sell.
	t.eq(_kit_ids(e, 1).has("fire_1"), true, "src has fire_1")
	var treasury_mid: int = int(e.s["expedition"]["treasury"])
	res = _do(
		j, "post.trade",
		{"src_member": 1, "dst_member": 7, "item": "fire_1"},
		"trade dst 7 redirect",
	)
	t.eq(_ev(res).get("data", {}), {"sold": "fire_1"}, "dst 7 redirect sold")
	t.eq(
		e.s["expedition"]["treasury"], treasury_mid + 25,
		"dst 7 redirect adds 25",
	)
	t.eq(_kit_ids(e, 1).has("fire_1"), false, "src lost fire_1")

	# Bound item cannot be traded or sold.
	var gv: Variant = e.call_director(
		"outfitter", "give", {"ident": "crystal_resonator"},
	)
	t.is_true(not _is_err(gv), "give bound resonator to member 1")
	t.eq(_kit_ids(e, 1).has("crystal_resonator"), true, "bound gift carried")
	_expect_error(
		j, "post.trade",
		{"src_member": 1, "dst_member": 2, "item": "crystal_resonator"},
		"It will not leave your hand.", "trade bound item",
	)
	_expect_error(
		j, "shop.sell", {"member": 1, "item": "crystal_resonator"},
		"It will not leave your hand.", "sell bound item",
	)

	# Kit full on destination rejects trade.
	for item_id in ["melee_3", "radium_tonic_1"]:
		_do(
			j, "shop.buy", {"member": 2, "item_id": item_id},
			"fill member 2 " + item_id,
		)
	t.eq(e.s["roster"][1]["items"].size(), 9, "member 2 kit full")
	_expect_error(
		j, "post.trade",
		{"src_member": 1, "dst_member": 2, "item": "armor_1"},
		"Kit full.", "trade into full kit",
	)

	# Errors and missing args.
	_expect_error(
		j, "post.trade", {},
		"Invalid command arguments. trade() missing 3 required positional arguments: 'src_member', 'dst_member' and 'item'",
		"trade missing all args",
	)
	_expect_error(
		j, "post.trade", {"src_member": 1},
		"Invalid command arguments. trade() missing 2 required positional arguments: 'dst_member' and 'item'",
		"trade missing two args",
	)
	_expect_error(
		j, "post.trade", {"src_member": 1, "dst_member": 2},
		"Invalid command arguments. trade() missing 1 required positional argument: 'item'",
		"trade missing item",
	)
	_expect_error(
		j, "post.trade", {"src_member": 999, "dst_member": 2, "item": 1},
		"Unknown member.", "trade unknown src",
	)
	_expect_error(
		j, "post.trade", {"src_member": 1, "dst_member": 999, "item": 1},
		"Unknown member.", "trade unknown dst",
	)
	_expect_error(
		j, "post.trade", {"src_member": "1", "dst_member": 2, "item": 1},
		"Unknown member.", "trade string src",
	)
	_expect_error(
		j, "post.trade", {"src_member": 1, "dst_member": "2", "item": 1},
		"Unknown member.", "trade string dst",
	)
	for bad_num in [0, -1, 99]:
		_expect_error(
			j, "post.trade",
			{"src_member": 1, "dst_member": 2, "item": bad_num},
			"Invalid kit number.", "trade bad kit number " + str(bad_num),
		)
	for bad_item in [1.0, true, false, "nope", null, []]:
		_expect_error(
			j, "post.trade",
			{"src_member": 1, "dst_member": 2, "item": bad_item},
			"Item is not carried.",
			"trade bad item " + var_to_str(bad_item),
		)
	Paths.remove_tree(home)


func test_trade_to_member_7_when_in_expedition() -> void:
	var pair := _fresh("trade7")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_recruit_ratling(j, "Ratty")
	_do(j, "chr.drop", {"member": 6}, "drop member 6")
	_do(j, "chr.add", {"member": 7}, "add member 7")
	t.eq(e.s["expedition"]["members"], [1, 2, 3, 4, 5, 7], "member 7 mustered")
	var treasury_before: int = int(e.s["expedition"]["treasury"])
	var res := _do(
		j, "post.trade",
		{"src_member": 1, "dst_member": 7, "item": "shield_1"},
		"trade to mustered member 7",
	)
	t.eq(_ev(res).get("data", {}), {"traded": "shield_1"}, "normal trade to 7")
	t.eq(e.s["expedition"]["treasury"], treasury_before, "trade pays nothing")
	t.eq(_kit_ids(e, 1).has("shield_1"), false, "src lost shield_1")
	t.eq(_kit_ids(e, 7).has("shield_1"), true, "member 7 gained shield_1")
	Paths.remove_tree(home)


# --- distribute empty pool and malformed args --------------------------------


func test_distribute_empty_pool_and_malformed_args() -> void:
	var pair := _fresh("distribute")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var rng_before := PyJson.dumps(e.rng.log)
	var res := _do(j, "post.distribute", {}, "distribute empty")
	t.eq(res.size(), 2, "distribute emits STATE + MENU")
	var state_ev := _ev(res, 0)
	t.eq(state_ev.get("kind", ""), "STATE", "pool STATE first")
	t.eq(state_ev.get("data", {}), {"pool": []}, "empty pool state")
	t.eq(state_ev.get("data", {}).keys(), ["pool"], "pool key order")
	var menu := _ev(res, 1)
	t.eq(menu.get("kind", ""), "MENU", "distribute MENU second")
	t.eq(menu.get("data", {}).keys(), ["menu_id", "ctx", "slots"], "menu keys")
	t.eq(menu.get("data", {}).get("menu_id", ""), "distribute", "menu id")
	t.eq(menu.get("data", {}).get("ctx", null), {}, "menu ctx empty")
	t.eq(menu.get("data", {}).get("slots", null), [], "menu slots empty")
	t.eq(e.s["menu_id"], "distribute", "state menu_id tracked")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "distribute consumes no rng")

	# Explicit null item behaves as omitted (Python item is None).
	res = _do(
		j, "post.distribute", {"item": null}, "distribute item null",
	)
	t.eq(
		_ev(res, 0).get("data", {}), {"pool": []}, "null item empty pool",
	)
	t.eq(_ev(res, 1).get("data", {}).get("slots", null), [], "null slots")

	for bad_item in [1, 0, -1, 1.0, true, false, "1", [], {}]:
		_expect_error(
			j, "post.distribute", {"item": bad_item},
			"Invalid pool number.",
			"bad pool number " + var_to_str(bad_item),
		)
	_expect_error(
		j, "post.distribute", {"item": 1, "member": "x"},
		"Invalid pool number.",
		"pool number gate precedes member lookup",
	)
	Paths.remove_tree(home)


# --- pure static usable: prereqs, elder discount, twostr_plus_dex -----------


func test_static_usable_prereqs_elder_rounding_and_twostr_plus_dex() -> void:
	var pair := _fresh("usable")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	var before := _snapshot(e.s)
	var rng_before := PyJson.dumps(e.rng.log)

	# Full prereq from string ident / plain instance.
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 4, "dex": 10}}, "shield_4"),
		true, "shield_4 str 4 meets prereq 4",
	)
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 3, "dex": 10}}, "shield_4"),
		false, "shield_4 str 3 fails prereq 4",
	)
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 0, "dex": 0}}, "shield_1"),
		false, "missing/zero str fails shield_1 prereq 1",
	)
	t.eq(
		Outfitter.usable(
			e,
			{"attrs": {"str": 11, "dex": 10}},
			{"item_id": "fire_1", "skin": "bow", "bound": false},
		),
		true, "fire_1 instance prereq str/dex met",
	)
	t.eq(
		Outfitter.usable(
			e,
			{"attrs": {"str": 4, "dex": 8}},
			{"item_id": "fire_1", "skin": "bow", "bound": false},
		),
		false, "fire_1 instance fails str/dex prereq",
	)

	# twostr_plus_dex: 2*str + dex >= need (melee_1 need 11, melee_9 need 15).
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 5, "dex": 1}}, "melee_1"),
		true, "2*5+1 == 11 meets melee_1",
	)
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 5, "dex": 0}}, "melee_1"),
		false, "2*5+0 == 10 fails melee_1",
	)
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 7, "dex": 1}}, "melee_9"),
		true, "2*7+1 == 15 meets melee_9",
	)
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 7, "dex": 0}}, "melee_9"),
		false, "2*7+0 == 14 fails melee_9",
	)

	# Elder discount: ceil(v * 2 / 3) integer rounding on prereq values.
	# shield_1..7 need str 1..7 -> elder needs 1,2,2,3,4,4,5.
	var elder_cases := [
		["shield_1", 1],
		["shield_2", 2],
		["shield_3", 2],
		["shield_4", 3],
		["shield_5", 4],
		["shield_6", 4],
		["shield_7", 5],
	]
	for case in elder_cases:
		var ident: String = case[0]
		var need: int = case[1]
		var elder_item := {"item_id": ident, "elder": true}
		t.eq(
			Outfitter.usable(
				e, {"attrs": {"str": need, "dex": 0}}, elder_item,
			),
			true, "elder %s str %d meets ceil(v*2/3)" % [ident, need],
		)
		t.eq(
			Outfitter.usable(
				e, {"attrs": {"str": need - 1, "dex": 0}}, elder_item,
			),
			false, "elder %s str %d fails ceil(v*2/3)" % [ident, need - 1],
		)

	# Rows already flagged elder are NOT discounted (melee_40 need 23).
	var row_elder := {"item_id": "melee_40", "elder": true}
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 10, "dex": 3}}, row_elder),
		true, "melee_40 2*10+3 == 23 meets undiscounted prereq",
	)
	t.eq(
		Outfitter.usable(e, {"attrs": {"str": 10, "dex": 2}}, row_elder),
		false, "melee_40 2*10+2 == 22 fails (no discount when row has elder flag)",
	)
	# Non-elder item / falsy elder uses full prereq.
	t.eq(
		Outfitter.usable(
			e, {"attrs": {"str": 2, "dex": 0}},
			{"item_id": "shield_4", "elder": false},
		),
		false, "elder false keeps full prereq",
	)

	t.eq(_snapshot(e.s), before, "usable never mutates engine state")
	t.eq(PyJson.dumps(e.rng.log), rng_before, "usable consumes no rng")
	Paths.remove_tree(home)


# --- internal give helper + minimal quests.update_score smoke ---------------


func test_give_helper_and_quests_update_score() -> void:
	var pair := _fresh("give")
	var j = pair[0]
	var home: String = pair[1]
	var e = j.e
	# Fresh-engine quests.update_score smoke: empty flags keep score 0.
	var upd: Variant = e.call_director("quests", "update_score", {})
	t.eq(upd, [], "fresh quests.update_score returns []")
	t.eq(e.s["quest_score"], 0, "fresh quest_score stays 0")

	_muster(j)
	# Unique non-bound gift -> found_items pool + flags + score update.
	var res: Variant = e.call_director(
		"outfitter", "give", {"ident": "sun_key"},
	)
	t.is_true(typeof(res) == TYPE_ARRAY, "give returns event array")
	t.eq((res as Array).size(), 1, "give sun_key one event")
	var ev := _ev(res as Array)
	t.eq(ev.get("kind", ""), "STATE", "give STATE")
	t.eq(ev.get("data", {}), {"found": "sun_key"}, "give found delta")
	t.eq(ev.get("data", {}).keys(), ["found"], "give key order")
	t.eq(ev.get("tick", -1), 0, "direct helper call not tick-stamped")
	t.eq(
		e.s["flags"],
		{"collected.sun_key": true, "sun_key": true},
		"sun_key flags",
	)
	t.eq(
		e.s["expedition"]["found_items"],
		[{"item_id": "sun_key", "skin": null, "bound": false}],
		"sun_key added to found_items",
	)
	t.eq(e.s["quest_score"], 3, "quest_score 4*100//112 == 3")

	# Unique already collected -> [] and no duplicate.
	res = e.call_director("outfitter", "give", {"ident": "sun_key"})
	t.eq(res, [], "second sun_key give returns []")
	t.eq(e.s["expedition"]["found_items"].size(), 1, "no duplicate sun_key")
	res = e.call_director(
		"outfitter", "give", {"ident": "sun_key", "unique": true},
	)
	t.eq(res, [], "give accepts unique arg and still dedupes")

	# Non-unique item can be given repeatedly.
	res = e.call_director("outfitter", "give", {"ident": "smoky_gem"})
	t.eq(_ev(res as Array).get("data", {}), {"found": "smoky_gem"}, "smoky gift")
	res = e.call_director("outfitter", "give", {"ident": "smoky_gem"})
	t.eq(_ev(res as Array).get("data", {}), {"found": "smoky_gem"}, "smoky repeat")
	t.eq(e.s["expedition"]["found_items"].size(), 3, "two smoky gems pooled")
	t.eq(e.s["quest_score"], 3, "smoky_gem has no score weight")

	# Bound gift goes to first party member with kit space (member 1).
	res = e.call_director(
		"outfitter", "give", {"ident": "crystal_resonator"},
	)
	t.eq(
		_ev(res as Array).get("data", {}),
		{"found": "crystal_resonator"},
		"resonator gift state",
	)
	t.eq(
		e.s["roster"][0]["items"][-1],
		{"item_id": "crystal_resonator", "skin": null, "bound": true},
		"bound gift carried by member 1",
	)
	t.eq(e.s["expedition"]["found_items"].size(), 3, "bound gift not pooled")
	t.eq(e.s["flags"]["collected.crystal_resonator"], true, "resonator collected")
	t.eq(e.s["flags"]["resonator_held"], true, "resonator_held flag")
	t.eq(e.s["quest_score"], 7, "quest_score 8*100//112 == 7")

	# Fallback use_item path emits the item name (valuable).
	var use_res := _do(
		j, "post.use_item", {"member": 1, "item": "crystal_resonator"},
		"use bound valuable",
	)
	t.eq(_ev(use_res).get("kind", ""), "MSG", "valuable fallback MSG")
	t.eq(
		_ev(use_res).get("data", {}).get("txt_id", ""),
		"Crystal Resonator",
		"valuable fallback emits row name",
	)
	t.eq(
		_kit_ids(e, 1).has("crystal_resonator"), true,
		"fallback use keeps item",
	)

	# Unknown or missing ident returns the error-record convention.
	var bad: Variant = e.call_director(
		"outfitter", "give", {"ident": "nope"},
	)
	t.is_true(_is_err(bad), "give unknown ident error record")
	t.eq(
		_err_reason(bad),
		"Invalid command arguments. 'nope'",
		"give unknown ident bad_args reason",
	)
	var missing: Variant = e.call_director("outfitter", "give", {})
	t.is_true(_is_err(missing), "give missing ident error record")
	t.is_true(
		_err_reason(missing).contains(
			"give() missing 1 required positional argument: 'ident'"
		),
		"give missing ident message",
	)
	Paths.remove_tree(home)
