# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/types.py: the closed domain vocabularies as const
## string arrays (names, spellings and order byte-exact — contract, not
## inspiration), plus the MemberDTO validator ported from
## src/cradle/engine/persistence.py validate_member.
##
## Python drives that validator with runtime reflection — get_type_hints and
## MemberDTO.__required_keys__ — which GDScript cannot express; the explicit
## const field lists below replace it. MEMBER_FIELDS is the __required_keys__
## set; MEMBER_SCALARS is the int/bool/str-hinted subset in declaration
## order, because Python reports the first offending field in
## get_type_hints order (probed: declaration order, sleep_rounds last).
##
## Validator convention: Python raises SaveError; the port returns the
## Errors.save record (identical strings) and {} when valid. The function
## is total — GDScript has no exceptions to catch downstream, so where a
## malformed shape would make Python's checks raise (len() of an int,
## subscripting a non-dict, a missing body-area key), the port returns the
## message Python's only caller, persistence.validate()'s wrapper,
## substitutes for those crashes: "Invalid save snapshot". Key-set checks
## (attrs/skills/body) never raise on odd-but-iterable Python values — a
## non-Dictionary there simply fails the comparison and keeps its own
## message. Every malformed member therefore still yields a SaveError
## record: a load never partially applies.
class_name SimTypes
extends RefCounted

const Errors := preload("res://sim/errors.gd")

## types.py schema_version Literal[1] (GameState / SaveDoc / MemberBackup).
const SCHEMA_VERSION := 1

## types.py Phase
const PHASES := ["boot", "post", "trail", "site", "encounter", "combat", "tribunal", "demo"]
## types.py Strain — 15 members
const STRAINS := [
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
]
## types.py Profession
const PROFESSIONS := [
	"white_hunter",
	"pugilist",
	"expedition_doctor",
	"scout",
	"cat_burglar",
	"antiquarian_mesmerist",
]
## types.py Standing
const STANDINGS := ["urchin", "stoker", "artisan", "patrician"]
## types.py BodyArea
const BODY_AREAS := ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]
## types.py Severity
const SEVERITIES := ["ok", "injured", "broken", "gone"]
## types.py Vital
const VITALS := ["okay", "sleeping", "down", "unconscious", "dead", "hollowed"]
## types.py Skill
const SKILLS := [
	"attack",
	"parry",
	"swim",
	"listen",
	"spot_trap",
	"disarm_trap",
	"find_item",
	"pick_lock",
	"marksman",
]
## types.py Domain (feat domains)
const DOMAINS := ["everywhere", "post", "field", "site", "combat"]
## types.py FeatClass
const FEAT_CLASSES := ["passive", "active"]
## types.py Terrain
const TERRAINS := ["trail", "badlands", "swamp", "escarpment", "river", "water", "floor", "lava", "solid"]
## types.py MapId
const MAP_IDS := [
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
]
## types.py Rank
const RANKS := ["front", "middle", "back"]
## types.py Dir
const DIRS := ["N", "S", "E", "W"]
## events.py EventKind
const EVENT_KINDS := [
	"MSG",
	"MENU",
	"STATE",
	"MAP",
	"COMBAT",
	"SFX_FLAG",
	"SAVE_WRITTEN",
	"ENDING",
	"ERROR",
]
## types.py ItemInst skin Literal
const SKINS := ["bow", "rifle"]
## types.py Combatant ref Literal
const COMBATANT_REFS := ["member", "automaton", "foe"]

## MemberDTO.__required_keys__ (probed from Python: 29 names, declaration
## order kept for readability; the check itself is order-free, as in Python).
const MEMBER_FIELDS := [
	"id",
	"name",
	"strain",
	"profession",
	"standing",
	"attrs",
	"luck",
	"age_days",
	"level",
	"xp",
	"hp_cur",
	"hp_max",
	"mp_cur",
	"mp_max",
	"spent_mp",
	"skills",
	"feats",
	"slots_left",
	"items",
	"in_use",
	"credit",
	"trainings_taken",
	"resident_post",
	"body",
	"vital",
	"frozen",
	"rites",
	"creation_attr_sum",
	"decline_applied",
]
## NotRequired MemberDTO keys (skipped when absent, type-checked when present).
const MEMBER_FIELDS_OPTIONAL := ["sleep_rounds"]

## MemberDTO fields whose hint is int/bool/str, in get_type_hints order;
## pairs are [field, typeof]. Python's `type(x) is hint` is exact, so bool
## fails an int hint and vice versa (typeof keeps them distinct too).
const MEMBER_SCALARS := [
	["id", TYPE_INT],
	["name", TYPE_STRING],
	["luck", TYPE_INT],
	["age_days", TYPE_INT],
	["level", TYPE_INT],
	["xp", TYPE_INT],
	["hp_cur", TYPE_INT],
	["hp_max", TYPE_INT],
	["mp_cur", TYPE_INT],
	["mp_max", TYPE_INT],
	["spent_mp", TYPE_BOOL],
	["slots_left", TYPE_INT],
	["credit", TYPE_INT],
	["trainings_taken", TYPE_INT],
	["resident_post", TYPE_INT],
	["frozen", TYPE_BOOL],
	["creation_attr_sum", TYPE_INT],
	["decline_applied", TYPE_INT],
	["sleep_rounds", TYPE_INT],
]


## Port of persistence.validate_member: returns {} when valid, else the
## SaveError record Python raises. Check order mirrors the Python source
## exactly (missing -> scalar types -> ranges -> identity -> attrs ->
## skills -> body -> HP/MP -> counters -> items).
static func validate_member(m) -> Dictionary:
	if typeof(m) != TYPE_DICTIONARY:
		return Errors.save("Missing member fields")
	for f in MEMBER_FIELDS:
		if not m.has(f):
			return Errors.save("Missing member fields")
	for pair in MEMBER_SCALARS:
		if not m.has(pair[0]):
			continue
		if typeof(m[pair[0]]) != pair[1]:
			return Errors.save("Invalid member field " + pair[0])
	# len(m["items"]) raises on a non-list in Python; validate()'s wrapper
	# converts that crash to "Invalid save snapshot".
	if typeof(m["items"]) != TYPE_ARRAY:
		return Errors.save("Invalid save snapshot")
	if (
		m["id"] < 1
		or m["id"] > 27
		or m["level"] < 1
		or m["level"] > 20
		or m["credit"] < 0
		or m["credit"] > 65000
		or m["items"].size() > 9
	):
		return Errors.save("Member range violation")
	if not PROFESSIONS.has(m["profession"]) or not STRAINS.has(m["strain"]):
		return Errors.save("Unknown member identity")
	if not _keys_are_exactly(m["attrs"], ["str", "int", "dex", "con", "cha"]):
		return Errors.save("Invalid attributes")
	for v in m["attrs"].values():
		if typeof(v) != TYPE_INT or v < 1 or v > 22:
			return Errors.save("Invalid attributes")
	if not _keys_are_exactly(m["skills"], SKILLS):
		return Errors.save("Invalid skills")
	for v in m["skills"].values():
		if typeof(v) != TYPE_INT or v < 0 or v > 250:
			return Errors.save("Invalid skills")
	if not _keys_are_exactly(m["body"], BODY_AREAS):
		return Errors.save("Invalid body")
	for a in m["body"].values():
		# Python reads a["sev"] first (KeyError/TypeError here and on a
		# missing dmg_taken -> wrapper message), then the verdict check.
		if typeof(a) != TYPE_DICTIONARY or not a.has("sev"):
			return Errors.save("Invalid save snapshot")
		if not SEVERITIES.has(a["sev"]):
			return Errors.save("Invalid body severity")
		if not a.has("dmg_taken"):
			return Errors.save("Invalid save snapshot")
		if typeof(a["dmg_taken"]) != TYPE_INT or a["dmg_taken"] < 0:
			return Errors.save("Invalid body severity")
	if (
		m["hp_max"] < 1
		or m["hp_cur"] < 0
		or m["hp_cur"] > m["hp_max"]
		or m["mp_cur"] < 0
		or m["mp_cur"] > m["mp_max"]
	):
		return Errors.save("Invalid HP/MP")
	if m["xp"] < 0 or m["age_days"] < 0:
		return Errors.save("Invalid member counters")
	for item in m["items"]:
		# isinstance(item, dict) fails first in Python; .get() never runs on
		# a non-dict. isinstance(item_id, (int, str)) also accepts bool in
		# Python (bool subclasses int) — TYPE_BOOL passes for parity.
		if typeof(item) != TYPE_DICTIONARY:
			return Errors.save("Invalid item")
		var item_id = item.get("item_id", null)
		var id_ok := (
			typeof(item_id) == TYPE_INT
			or typeof(item_id) == TYPE_BOOL
			or typeof(item_id) == TYPE_STRING
		)
		var bound = item.get("bound", null)
		var skin = item.get("skin", null)
		if (
			not id_ok
			or typeof(bound) != TYPE_BOOL
			or not (skin == null or SKINS.has(skin))
		):
			return Errors.save("Invalid item")
	return {}


## set(d) == set(names) for JSON shapes: same count, every name present.
static func _keys_are_exactly(d, names: Array) -> bool:
	if typeof(d) != TYPE_DICTIONARY or d.size() != names.size():
		return false
	for n in names:
		if not d.has(n):
			return false
	return true
