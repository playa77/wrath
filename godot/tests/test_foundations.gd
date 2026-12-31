# Version: 0.2.0 | 2026-12-31
## Engine foundation tests: Errors records, Events constructors, SimTypes
## vocabulary + member validator, Support helpers.
## Ported from tests/test_contracts.py: test_event_kinds_ticks_and_purity,
## test_types_are_field_complete (commands/frame/import-direction tests belong
## to their own modules' tasks). VALID_MEMBER is a real engine-produced member
## captured from a Python journey save (session.new -> chr.add member=1 ->
## session.save, seed 7) and pre-validated by cradle.engine.persistence.
## validate_member.
extends "res://tests/harness/base_test.gd"

const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const SimTypes := preload("res://sim/types.gd")
const Support := preload("res://sim/support.gd")

const VALID_MEMBER := {
	"id": 1,
	"name": "Arden",
	"strain": "club_stock",
	"profession": "white_hunter",
	"standing": "artisan",
	"attrs": {
		"str": 11,
		"int": 6,
		"dex": 10,
		"con": 11,
		"cha": 3,
	},
	"luck": 11,
	"age_days": 7200,
	"level": 1,
	"xp": 0,
	"hp_cur": 10,
	"hp_max": 10,
	"mp_cur": 7,
	"mp_max": 7,
	"spent_mp": false,
	"skills": {
		"attack": 50,
		"parry": 30,
		"swim": 25,
		"listen": 20,
		"spot_trap": 10,
		"disarm_trap": 5,
		"find_item": 15,
		"pick_lock": 5,
		"marksman": 25,
	},
	"feats": [
		5,
	],
	"rites": [],
	"slots_left": 0,
	"items": [
		{
			"item_id": "melee_1",
			"skin": null,
			"bound": false,
		},
		{
			"item_id": "shield_1",
			"skin": null,
			"bound": false,
		},
		{
			"item_id": "armor_1",
			"skin": null,
			"bound": false,
		},
		{
			"item_id": "fire_1",
			"skin": "bow",
			"bound": false,
		},
	],
	"in_use": {
		"weapon": "melee_1",
		"shield": "shield_1",
		"armor": "armor_1",
		"fire": "fire_1",
	},
	"credit": 1000,
	"trainings_taken": 0,
	"resident_post": 1,
	"body": {
		"head": {
			"sev": "ok",
			"dmg_taken": 0,
		},
		"torso": {
			"sev": "ok",
			"dmg_taken": 0,
		},
		"arm_l": {
			"sev": "ok",
			"dmg_taken": 0,
		},
		"arm_r": {
			"sev": "ok",
			"dmg_taken": 0,
		},
		"leg_l": {
			"sev": "ok",
			"dmg_taken": 0,
		},
		"leg_r": {
			"sev": "ok",
			"dmg_taken": 0,
		},
	},
	"vital": "okay",
	"frozen": false,
	"creation_attr_sum": 41,
	"decline_applied": 0,
}

## Minimal engine stand-in exposing exactly the surface support.py touches:
## .s, .data, .items, .rules and the .text() lookup.
class MockEngine extends RefCounted:
	var s: Dictionary
	var data: Dictionary
	var items: Dictionary
	var rules: Dictionary
	var texts := {"dead": "They are dead."}

	func text(id: String) -> String:
		return texts.get(id, id)


func _mock() -> MockEngine:
	var e := MockEngine.new()
	e.s = {
		"phase": "post",
		"roster": [
			{"id": 1, "vital": "okay", "items": [{"item_id": "torch"}]},
			{"id": 2, "vital": "dead", "items": []},
		],
		"expedition": {
			"members": [1],
			"found_items": [{"item_id": "wrench"}],
			"treasury": 100,
		},
	}
	e.data = {"items_rows": [{"id": "torch"}]}
	e.items = {
		"torch": {"family": "tool", "bound": true},
		"gun": {"family": "fire"},
	}
	e.rules = {"treasury_cap": 200}
	return e


func _mut(field: String, value) -> Dictionary:
	var m: Dictionary = VALID_MEMBER.duplicate(true)
	m[field] = value
	return m


func _drop(field: String) -> Dictionary:
	var m: Dictionary = VALID_MEMBER.duplicate(true)
	m.erase(field)
	return m


# --- Errors ---------------------------------------------------------------

func test_errors_records() -> void:
	t.eq(
		Errors.domain("session.save", "post only"),
		{"__err__": "DomainError", "verb": "session.save", "reason": "post only"},
		"DomainError carries verb/reason"
	)
	t.eq(
		Errors.content("registries/items.json", 3, "unknown family"),
		{
			"__err__": "ContentError",
			"file": "registries/items.json",
			"row": 3,
			"why": "unknown family",
		},
		"ContentError carries file/row/why"
	)
	t.eq(
		Errors.save("Missing member fields"),
		{"__err__": "SaveError", "msg": "Missing member fields"},
		"SaveError carries its message"
	)
	t.eq(
		Errors.invariant("Game aggregate invariant failed"),
		{"__err__": "InvariantBreach", "msg": "Game aggregate invariant failed"},
		"InvariantBreach carries its message (state.py's string)"
	)

# --- Events (ported from tests/test_contracts.py) --------------------------

func test_event_kinds_ticks_and_purity() -> void:
	# Spec §6.2 / D-2: SFX_FLAG is data only; ticks belong to dispatch.
	var batch := [
		Events.msg("SYS-1"),
		Events.menu("post", {}, []),
		Events.state({}),
		Events.map_update([]),
		Events.combat({}),
		Events.sfx_flag("sound"),
		Events.save_written("slot1.json"),
		Events.ending("good"),
		Events.error(Errors.domain("session.save", "post only")),
	]
	var kinds: Array = []
	for e in batch:
		kinds.append(e["kind"])
	kinds.sort()
	t.eq(
		kinds,
		["COMBAT", "ENDING", "ERROR", "MAP", "MENU", "MSG", "SAVE_WRITTEN", "SFX_FLAG", "STATE"],
		"all nine event kinds"
	)
	var stamped: Array = Events.stamp(batch, 12)
	stamped.append_array(Events.stamp(batch, 13))
	var ticks: Array = []
	for e in stamped:
		ticks.append(e["tick"])
	var sorted_ticks := ticks.duplicate()
	sorted_ticks.sort()
	t.eq(ticks, sorted_ticks, "stamped ticks are nondecreasing")
	t.eq(
		ticks,
		[12, 12, 12, 12, 12, 12, 12, 12, 12, 13, 13, 13, 13, 13, 13, 13, 13, 13],
		"stamp applies one tick per dispatch"
	)
	for e in batch:
		t.eq(e["tick"], 0, "constructors leave tick 0; stamp never mutates")
	t.eq(
		batch[batch.size() - 1]["data"],
		{"verb": "session.save", "reason": "post only"},
		"ERROR data mirrors the DomainError"
	)

func test_event_constructor_shapes() -> void:
	t.eq(
		Events.msg("SYS-1"),
		{"kind": "MSG", "tick": 0, "data": {"txt_id": "SYS-1", "fmt": {}}},
		"msg"
	)
	var fmt := {"n": 3}
	var msg_ev := Events.msg("A-1", fmt, 7)
	t.eq(
		msg_ev,
		{"kind": "MSG", "tick": 7, "data": {"txt_id": "A-1", "fmt": {"n": 3}}},
		"msg with fmt and tick"
	)
	fmt["n"] = 9
	t.eq(msg_ev["data"]["fmt"], {"n": 3}, "fmt is fresh (**-packing semantics)")

	var ctx := {"menu": "m1"}
	var slots := ["a", "b"]
	var menu_ev := Events.menu("post", ctx, slots, 3)
	t.eq(
		menu_ev,
		{
			"kind": "MENU",
			"tick": 3,
			"data": {"menu_id": "post", "ctx": {"menu": "m1"}, "slots": ["a", "b"]},
		},
		"menu"
	)
	ctx["menu"] = "changed"
	slots.append("c")
	t.eq(menu_ev["data"]["ctx"], {"menu": "m1"}, "menu ctx is shallow-copied (.copy())")
	t.eq(menu_ev["data"]["slots"], ["a", "b"], "menu slots are shallow-copied (.copy())")

	var delta := {"k": 1}
	var state_ev := Events.state(delta, 4)
	t.eq(state_ev, {"kind": "STATE", "tick": 4, "data": {"k": 1}}, "state data is the delta")
	delta["k"] = 2
	t.eq(state_ev["data"], {"k": 1}, "state delta is copied")

	var cells := [[0, 1]]
	var map_ev := Events.map_update(cells, 5)
	t.eq(map_ev, {"kind": "MAP", "tick": 5, "data": {"cells": [[0, 1]]}}, "map_update")
	cells.append([2, 2])
	t.eq(map_ev["data"]["cells"], [[0, 1]], "map cells are copied")

	var rec := {"round": 1}
	var combat_ev := Events.combat(rec, 6)
	t.eq(combat_ev, {"kind": "COMBAT", "tick": 6, "data": {"round": 1}}, "combat")
	rec["round"] = 9
	t.eq(combat_ev["data"], {"round": 1}, "combat rec is copied")

	t.eq(
		Events.sfx_flag("sound", 8),
		{"kind": "SFX_FLAG", "tick": 8, "data": {"name": "sound"}},
		"sfx_flag"
	)
	t.eq(
		Events.save_written("slot1.json", 9),
		{"kind": "SAVE_WRITTEN", "tick": 9, "data": {"path": "slot1.json"}},
		"save_written"
	)
	t.eq(
		Events.ending("good", 10),
		{"kind": "ENDING", "tick": 10, "data": {"kind": "good"}},
		"ending"
	)
	t.eq(
		Events.error(Errors.domain("v", "r"), 11),
		{"kind": "ERROR", "tick": 11, "data": {"verb": "v", "reason": "r"}},
		"error"
	)

# --- SimTypes (vocabularies + field completeness) --------------------------

func test_types_are_field_complete() -> void:
	# Spec §8.1 / P-R1 (port of the Python contract test): the strain
	# vocabulary is locked at 15 and the DTO's required keys cover the
	# fields the Python validator relies on.
	t.eq(SimTypes.STRAINS.size(), 15, "Strain Literal has 15 members")
	for f in ["body", "vital", "frozen", "spent_mp", "trainings_taken", "resident_post"]:
		t.is_true(SimTypes.MEMBER_FIELDS.has(f), "MemberDTO requires " + f)
	t.eq(SimTypes.MEMBER_FIELDS.size(), 29, "29 required member fields")
	t.eq(SimTypes.MEMBER_FIELDS_OPTIONAL, ["sleep_rounds"], "sleep_rounds stays optional")

func test_types_enum_vocabulary() -> void:
	# Locked spellings transcribed from src/cradle/engine/types.py Literals
	# (and events.py's EventKind); any drift here is a parity break.
	t.eq(
		SimTypes.PHASES,
		["boot", "post", "trail", "site", "encounter", "combat", "tribunal", "demo"],
		"phases"
	)
	t.eq(
		SimTypes.STRAINS,
		[
			"club_stock",
			"crag_folk",
			"lake_folk",
			"mesa_folk",
			"scrub_folk",
			"hyena_man",
			"albino_tunnel_folk",
			"ratling",
			"sauroid",
			"ape_man",
			"basalt_brute",
			"fen_man",
			"glider_folk",
			"wing_folk",
			"long_man",
		],
		"strains"
	)
	t.eq(
		SimTypes.PROFESSIONS,
		[
			"white_hunter",
			"pugilist",
			"expedition_doctor",
			"scout",
			"cat_burglar",
			"antiquarian_mesmerist",
		],
		"professions"
	)
	t.eq(SimTypes.STANDINGS, ["urchin", "stoker", "artisan", "patrician"], "standings")
	t.eq(
		SimTypes.BODY_AREAS,
		["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"],
		"body areas"
	)
	t.eq(SimTypes.SEVERITIES, ["ok", "injured", "broken", "gone"], "severities")
	t.eq(
		SimTypes.VITALS,
		["okay", "sleeping", "down", "unconscious", "dead", "hollowed"],
		"vitals"
	)
	t.eq(
		SimTypes.SKILLS,
		[
			"attack",
			"parry",
			"swim",
			"listen",
			"spot_trap",
			"disarm_trap",
			"find_item",
			"pick_lock",
			"marksman",
		],
		"skills"
	)
	t.eq(
		SimTypes.DOMAINS,
		["everywhere", "post", "field", "site", "combat"],
		"feat domains"
	)
	t.eq(SimTypes.FEAT_CLASSES, ["passive", "active"], "feat classes")
	t.eq(
		SimTypes.TERRAINS,
		["trail", "badlands", "swamp", "escarpment", "river", "water", "floor", "lava", "solid"],
		"terrains"
	)
	t.eq(
		SimTypes.MAP_IDS,
		[
			"province",
			"ziggurat_sun",
			"ziggurat_drowned",
			"deeps",
			"site01",
			"site02",
			"site03",
			"site04",
			"site05",
			"site06",
			"site07",
			"site08",
			"site09",
			"site10",
			"site11",
		],
		"map ids"
	)
	t.eq(SimTypes.RANKS, ["front", "middle", "back"], "ranks")
	t.eq(SimTypes.DIRS, ["N", "S", "E", "W"], "dirs")
	t.eq(
		SimTypes.EVENT_KINDS,
		[
			"MSG",
			"MENU",
			"STATE",
			"MAP",
			"COMBAT",
			"SFX_FLAG",
			"SAVE_WRITTEN",
			"ENDING",
			"ERROR",
		],
		"event kinds"
	)
	t.eq(SimTypes.SKINS, ["bow", "rifle"], "item skins")
	t.eq(
		SimTypes.COMBATANT_REFS,
		["member", "automaton", "foe"],
		"combatant refs"
	)

# --- Member validation (port of persistence.validate_member) ---------------

func test_member_validation_accepts_fixture() -> void:
	t.eq(
		SimTypes.validate_member(VALID_MEMBER),
		{},
		"engine-produced member (journey save fixture) validates"
	)
	var with_sleep: Dictionary = VALID_MEMBER.duplicate(true)
	with_sleep["sleep_rounds"] = 3
	t.eq(SimTypes.validate_member(with_sleep), {}, "optional sleep_rounds accepted")

func test_member_validation_rejections() -> void:
	# Every mutation class the Python validator rejects, message for message.
	t.eq(
		SimTypes.validate_member(_drop("body")),
		Errors.save("Missing member fields"),
		"missing required field"
	)
	t.eq(
		SimTypes.validate_member("not a dict"),
		Errors.save("Missing member fields"),
		"member must be an object"
	)
	t.eq(
		SimTypes.validate_member(_mut("luck", "11")),
		Errors.save("Invalid member field luck"),
		"scalar type must be exact"
	)
	t.eq(
		SimTypes.validate_member(_mut("spent_mp", 1)),
		Errors.save("Invalid member field spent_mp"),
		"int is not bool"
	)
	var sleep_bad: Dictionary = VALID_MEMBER.duplicate(true)
	sleep_bad["sleep_rounds"] = "x"
	t.eq(
		SimTypes.validate_member(sleep_bad),
		Errors.save("Invalid member field sleep_rounds"),
		"optional field still type-checked when present"
	)
	t.eq(
		SimTypes.validate_member(_mut("id", 0)),
		Errors.save("Member range violation"),
		"id below 1"
	)
	t.eq(
		SimTypes.validate_member(_mut("id", 28)),
		Errors.save("Member range violation"),
		"id above 27"
	)
	t.eq(
		SimTypes.validate_member(_mut("level", 21)),
		Errors.save("Member range violation"),
		"level above 20"
	)
	t.eq(
		SimTypes.validate_member(_mut("credit", 65001)),
		Errors.save("Member range violation"),
		"credit above 65000"
	)
	var ten_items: Array = []
	for i in range(10):
		ten_items.append({"item_id": "x", "skin": null, "bound": false})
	t.eq(
		SimTypes.validate_member(_mut("items", ten_items)),
		Errors.save("Member range violation"),
		"more than 9 items"
	)
	t.eq(
		SimTypes.validate_member(_mut("profession", "cook")),
		Errors.save("Unknown member identity"),
		"unknown profession"
	)
	t.eq(
		SimTypes.validate_member(_mut("strain", "elf")),
		Errors.save("Unknown member identity"),
		"unknown strain"
	)
	t.eq(
		SimTypes.validate_member(_mut("attrs", {"str": 11, "int": 6, "dex": 10, "con": 11, "lck": 3})),
		Errors.save("Invalid attributes"),
		"attr key set must be exact"
	)
	t.eq(
		SimTypes.validate_member(_mut("attrs", {"str": 23, "int": 6, "dex": 10, "con": 11, "cha": 3})),
		Errors.save("Invalid attributes"),
		"attr above 22"
	)
	t.eq(
		SimTypes.validate_member(_mut("skills", {})),
		Errors.save("Invalid skills"),
		"skill key set must be exact"
	)
	var skill_bad: Dictionary = VALID_MEMBER.duplicate(true)
	skill_bad["skills"]["marksman"] = 251
	t.eq(
		SimTypes.validate_member(skill_bad),
		Errors.save("Invalid skills"),
		"skill above 250"
	)
	t.eq(
		SimTypes.validate_member(_mut("body", {"head": {"sev": "ok", "dmg_taken": 0}})),
		Errors.save("Invalid body"),
		"body area key set must be exact"
	)
	var sev_bad: Dictionary = VALID_MEMBER.duplicate(true)
	sev_bad["body"]["head"]["sev"] = "wounded"
	t.eq(
		SimTypes.validate_member(sev_bad),
		Errors.save("Invalid body severity"),
		"unknown severity"
	)
	var dmg_bad: Dictionary = VALID_MEMBER.duplicate(true)
	dmg_bad["body"]["head"]["dmg_taken"] = -1
	t.eq(
		SimTypes.validate_member(dmg_bad),
		Errors.save("Invalid body severity"),
		"negative damage"
	)
	t.eq(
		SimTypes.validate_member(_mut("hp_cur", 11)),
		Errors.save("Invalid HP/MP"),
		"hp above max"
	)
	t.eq(
		SimTypes.validate_member(_mut("hp_max", 0)),
		Errors.save("Invalid HP/MP"),
		"hp_max below 1"
	)
	t.eq(
		SimTypes.validate_member(_mut("mp_cur", 8)),
		Errors.save("Invalid HP/MP"),
		"mp above max"
	)
	t.eq(
		SimTypes.validate_member(_mut("xp", -1)),
		Errors.save("Invalid member counters"),
		"negative xp"
	)
	t.eq(
		SimTypes.validate_member(_mut("age_days", -1)),
		Errors.save("Invalid member counters"),
		"negative age"
	)
	t.eq(
		SimTypes.validate_member(_mut("items", [{"item_id": 5, "skin": "sword", "bound": false}])),
		Errors.save("Invalid item"),
		"unknown skin"
	)
	t.eq(
		SimTypes.validate_member(_mut("items", [{"item_id": 5, "skin": null, "bound": 0}])),
		Errors.save("Invalid item"),
		"bound must be bool"
	)
	t.eq(
		SimTypes.validate_member(_mut("items", [{"skin": null, "bound": false}])),
		Errors.save("Invalid item"),
		"item_id missing"
	)
	t.eq(
		SimTypes.validate_member(_mut("items", ["torch"])),
		Errors.save("Invalid item"),
		"item must be an object"
	)
	# Shape guards keep the validator total: Python's checks raise on these
	# and persistence.validate() converts the crash to SaveError.
	t.eq(
		SimTypes.validate_member(_mut("items", 5)),
		Errors.save("Invalid save snapshot"),
		"items shape guard (len() TypeError)"
	)
	var area_bad: Dictionary = VALID_MEMBER.duplicate(true)
	area_bad["body"]["head"] = 5
	t.eq(
		SimTypes.validate_member(area_bad),
		Errors.save("Invalid save snapshot"),
		"body area shape guard (subscript TypeError; key set intact)"
	)
	t.eq(
		SimTypes.validate_member(_mut("body", {"head": 5})),
		Errors.save("Invalid body"),
		"a short-circuited body key set fails before any area is read"
	)
	t.eq(
		SimTypes.validate_member(_mut("attrs", 5)),
		Errors.save("Invalid attributes"),
		"non-dict attrs fail the key-set check"
	)

# --- Support ---------------------------------------------------------------

func test_support_lookup_guards() -> void:
	var e := _mock()
	t.eq(Support.rows(e, "items_rows"), [{"id": "torch"}], "rows")
	var first: Dictionary = Support.member(e)
	t.eq(first["id"], 1, "default mid is the first expedition member")
	var by_id: Dictionary = Support.member(e, 1)
	t.eq(by_id["id"], 1, "member by id")
	t.eq(
		Support.member(e, 99),
		Errors.domain("", "runtime_unknown_member"),
		"unknown member"
	)
	var noexp := _mock()
	noexp.s["expedition"]["members"] = []
	t.eq(
		Support.member(noexp),
		Errors.domain("", "runtime_unknown_member"),
		"empty expedition has no default member"
	)
	var dead: Dictionary = Support.member(e, 2, true)
	t.eq(
		dead,
		Errors.domain("", "They are dead."),
		"living lookup rejects the dead (reason is the looked-up text)"
	)
	t.eq(Support.member(e, 1, true)["id"], 1, "living lookup passes the living")
	var trail := _mock()
	trail.s["phase"] = "trail"
	t.eq(
		Support.member(trail, 2),
		Errors.domain("", "runtime_member_is_not_in_the_expedition"),
		"on the trail a roster member outside the expedition is rejected"
	)
	t.eq(Support.member(trail, 1)["id"], 1, "expedition member fine on the trail")

func test_support_party_and_inventory() -> void:
	var e := _mock()
	t.eq(Support.party(e).size(), 1, "party is roster intersect expedition")
	t.eq(Support.party(e)[0]["id"], 1, "party order follows the roster")
	t.eq(Support.party(e, true).size(), 1, "living party")
	var all := _mock()
	all.s["expedition"]["members"] = [1, 2]
	t.eq(all.s["expedition"]["members"].size(), 2)
	t.eq(Support.party(all).size(), 2, "both mustered")
	t.eq(Support.party(all, true).size(), 1, "living filter excludes the dead")
	t.is_true(Support.held(e, "torch"), "carried by a party member")
	t.is_true(Support.held(e, "wrench"), "in found_items")
	t.is_true(not Support.held(e, "gun"), "neither carried nor found")
	t.eq(
		Support.item_instance(e, "torch"),
		{"item_id": "torch", "skin": null, "bound": true},
		"bound default comes from the row"
	)
	t.eq(
		Support.item_instance(e, "gun", "rifle"),
		{"item_id": "gun", "skin": "rifle", "bound": false},
		"fire family keeps the skin"
	)
	var skinned: Dictionary = Support.item_instance(e, "torch", "rifle")
	t.is_true(skinned["skin"] == null, "non-fire family drops the skin")

func test_support_require_and_emit() -> void:
	t.eq(Support.require(true, "never"), {}, "a passing require is empty")
	t.eq(
		Support.require(false, "why"),
		Errors.domain("", "why"),
		"a failing require is the DomainError Python raises"
	)
	t.eq(
		Support.emit("forfeit", {"amount": 5}),
		[Events.msg("forfeit", {"amount": 5})],
		"emit wraps msg"
	)
	t.eq(Support.emit("SYS-1"), [Events.msg("SYS-1")], "emit without fmt")

func test_support_thaw() -> void:
	var src := {"a": [1, {"b": 2}], "c": "s"}
	var copy = Support.thaw(src)
	t.eq(copy, src, "thaw is value-equal")
	copy["a"][1]["b"] = 99
	t.eq(src["a"][1]["b"], 2, "nested containers are copied, not aliased")
	t.eq(Support.thaw(5), 5, "scalars pass through")
	var arr := [[1], [2]]
	var acopy = Support.thaw(arr)
	acopy[0].append(9)
	t.eq(arr[0], [1], "array elements thaw independently")

func test_support_credit_money() -> void:
	var capped := _mock()
	var evs := Support.credit_money(capped, 150)
	t.eq(capped.s["expedition"]["treasury"], 200, "treasury capped")
	t.eq(evs, [Events.msg("forfeit", {"amount": 50})], "overflow is forfeited")
	var plain := _mock()
	var plain_evs := Support.credit_money(plain, 50)
	t.eq(plain.s["expedition"]["treasury"], 150, "treasury credited")
	t.eq(plain_evs, [], "no overflow, no events")
	var debt := _mock()
	debt.s["expedition"]["treasury"] = 0
	var debt_evs := Support.credit_money(debt, -50)
	t.eq(debt.s["expedition"]["treasury"], -50, "Python min() has no floor")
	t.eq(debt_evs, [], "negative credit emits nothing")
