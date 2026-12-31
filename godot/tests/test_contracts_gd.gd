# Version: 0.2.0 | 2026-12-31
## Contract + purity audits for the engine-core port (Task 10), ported from
## tests/test_contracts.py: the closed verb vocabulary, the per-verb phase
## sets and handler paths enumerated from commands.py, bad-envelope
## rejections at both the validate and dispatch levels (byte-exact reasons,
## zero draws consumed, state byte-identical), rollback atomicity on a
## not-yet-ported verb, event-log bounding, and the sim purity scan.
##
## ERROR event reasons: dispatch maps the record reason through
## Engine.text() exactly like core.py, so with the shipped pack the
## runtime_* codes surface as their text/runtime.json rows ("unknown verb"
## etc.); codes without a row ("not legal during ...",
## runtime_module_not_ported) surface verbatim.
extends "res://tests/harness/base_test.gd"

const Commands := preload("res://sim/commands.gd")
const CradleEngine := preload("res://sim/engine.gd")
const Errors := preload("res://sim/errors.gd")
const PyJson := preload("res://sim/py_json.gd")
const SimTypes := preload("res://sim/types.gd")
const State := preload("res://sim/state.gd")

## tests/test_contracts.py EXPECTED, verbatim: prefix -> space-separated verbs.
const EXPECTED := {
	"session": "new continue demo save quit_to_menu",
	"util": "backup restore new_game_erase",
	"chr": "begin_recruit pick_strain pick_profession accept reject list purge add drop rename designate_auto",
	"adv": "train train_skill learn_feat",
	"credit": "withdraw deposit",
	"shop": "list buy sell",
	"post": "debrief infirmary use_feat use_item distribute trade inspect leave",
	"trail": "move perform use_tonic inspect camp_rest",
	"site": "move look listen_continue pick_lock spot_trap disarm leave_trap choose exit",
	"enc": "fight accept_surrender parley beg_mercy flee",
	"cmb": "thrust attack slash lunge aim feat parry fire rank redo config",
	"menu": "choose return",
}

## Enumerated from src/cradle/engine/commands.py: verb -> [phases, handler].
## Python stores frozensets (membership is contract; order is a port
## convention in types.py PHASES order — comparisons sort both sides). The
## two phase-set amendments are baked in: trail.perform/use_tonic ->
## trail+site (FR-MAG-001), shop.* -> post+site (FR-QST-019).
const SOURCE_TABLE := {
	"session.new": [["boot", "demo"], "core.session_new"],
	"session.continue": [["boot", "demo"], "core.session_continue"],
	"session.demo": [["boot", "demo"], "core.session_demo"],
	"session.save": [["post"], "core.session_save"],
	"session.quit_to_menu": [
		["boot", "post", "trail", "site", "encounter", "combat", "tribunal", "demo"],
		"core.quit_to_menu",
	],
	"util.backup": [["boot"], "core.backup_member"],
	"util.restore": [["boot"], "core.restore_member"],
	"util.new_game_erase": [["boot"], "core.new_game_erase"],
	"chr.begin_recruit": [["post"], "creation.begin_recruit"],
	"chr.pick_strain": [["post"], "creation.pick_strain"],
	"chr.pick_profession": [["post"], "creation.pick_profession"],
	"chr.accept": [["post"], "creation.accept"],
	"chr.reject": [["post"], "creation.reject"],
	"chr.list": [["post"], "roster.list_members"],
	"chr.purge": [["post"], "roster.purge"],
	"chr.add": [["post"], "roster.add_to_expedition"],
	"chr.drop": [["post"], "roster.drop"],
	"chr.rename": [["post"], "roster.rename"],
	"chr.designate_auto": [["post"], "roster.designate_automaton"],
	"adv.train": [["post"], "training.train"],
	"adv.train_skill": [["post"], "training.train_skill"],
	"adv.learn_feat": [["post"], "training.learn_feat"],
	"credit.withdraw": [["post"], "credit.withdraw"],
	"credit.deposit": [["post"], "credit.deposit"],
	"shop.list": [["post", "site"], "outfitter.list_page"],
	"shop.buy": [["post", "site"], "outfitter.buy"],
	"shop.sell": [["post", "site"], "outfitter.sell"],
	"post.debrief": [["post"], "quests.debrief"],
	"post.infirmary": [["post"], "infirmary.stay"],
	"post.use_feat": [["post"], "feats.perform"],
	"post.use_item": [["post"], "outfitter.use_item"],
	"post.distribute": [["post"], "outfitter.distribute"],
	"post.trade": [["post"], "outfitter.trade"],
	"post.inspect": [["post"], "roster.inspect"],
	"post.leave": [["post"], "core.leave_post"],
	"trail.move": [["trail"], "trail.step"],
	"trail.perform": [["trail", "site"], "trail.perform"],
	"trail.use_tonic": [["trail", "site"], "trail.use_tonic"],
	"trail.inspect": [["trail"], "trail.inspect"],
	"trail.camp_rest": [["trail"], "trail.camp_rest"],
	"site.move": [["site"], "sites.move"],
	"site.look": [["site"], "sites.look"],
	"site.listen_continue": [["site"], "sites.listen_continue"],
	"site.pick_lock": [["site"], "sites.pick_lock"],
	"site.spot_trap": [["site"], "sites.spot_trap"],
	"site.disarm": [["site"], "sites.disarm"],
	"site.leave_trap": [["site"], "sites.leave_trap"],
	"site.choose": [["site"], "scripts.choose"],
	"site.exit": [["site"], "sites.exit"],
	"enc.fight": [["encounter"], "encounters.fight"],
	"enc.accept_surrender": [["encounter"], "encounters.accept_surrender"],
	"enc.parley": [["encounter"], "encounters.parley"],
	"enc.beg_mercy": [["encounter"], "encounters.beg_mercy"],
	"enc.flee": [["encounter"], "encounters.flee"],
	"cmb.thrust": [["combat"], "combat.assign"],
	"cmb.attack": [["combat"], "combat.assign"],
	"cmb.slash": [["combat"], "combat.assign"],
	"cmb.lunge": [["combat"], "combat.assign"],
	"cmb.aim": [["combat"], "combat.assign"],
	"cmb.feat": [["combat"], "combat.assign"],
	"cmb.parry": [["combat"], "combat.assign"],
	"cmb.fire": [["combat"], "combat.assign"],
	"cmb.rank": [["combat"], "combat.assign"],
	"cmb.redo": [["combat"], "combat.redo"],
	"cmb.config": [["combat"], "core.configure"],
	"menu.choose": [
		["boot", "post", "trail", "site", "encounter", "combat", "tribunal", "demo"],
		"core.menu_choose",
	],
	"menu.return": [
		["boot", "post", "trail", "site", "encounter", "combat", "tribunal", "demo"],
		"core.menu_return",
	],
}

## Python's six bad-envelope cases (test_bad_command_envelope), as dispatch
## commands: [cmd, expected dispatch-level reason after text() mapping].
const BAD_ENVELOPES := [
	[{"verb": "transfer", "actor": null, "args": {}}, "unknown verb"],
	[{"verb": "session.new", "actor": null, "args": {}}, "not legal during post"],
	[{"verb": "chr.list", "actor": 0, "args": {}}, "actor must be a column index in 1..6"],
	[{"verb": "chr.list", "actor": 7, "args": {}}, "actor must be a column index in 1..6"],
	[{"verb": "chr.list", "actor": "x", "args": {}}, "actor must be a column index in 1..6"],
	[{"verb": "chr.list", "actor": null, "args": []}, "args must be an object"],
]


## Test engine: the full build_engine chain with the placeholder sinks, in
## the post phase the envelope commands talk in.
func _engine() -> CradleEngine:
	var e: CradleEngine = CradleEngine.build_engine(7, "")
	e.s["phase"] = "post"
	return e


## Shared envelope-failure contract: exactly one ERROR event with the exact
## verb/reason, zero draws consumed, state byte-identical.
func _assert_rejected(e: CradleEngine, cmd: Dictionary, want_reason: String, note: String) -> void:
	var s_before := PyJson.dumps(e.s)
	var rng_before := PyJson.dumps(e.rng.state())
	var evs: Array = e.dispatch(cmd)
	t.eq(evs.size(), 1, note + ": exactly one event")
	t.eq(evs[0]["kind"], "ERROR", note + ": it is an ERROR")
	t.eq(
		evs[0]["data"],
		{"verb": cmd["verb"], "reason": want_reason},
		note + ": byte-exact verb and reason"
	)
	t.eq(PyJson.dumps(e.rng.state()), rng_before, note + ": no draws consumed (rng byte-identical)")
	t.eq(PyJson.dumps(e.s), s_before, note + ": state untouched")

# --- verb registry (ported from test_contracts.py) --------------------------


func test_closed_command_vocabulary() -> void:
	# Spec §6.1: independent closed vocabulary; D-1 forbids legacy additions.
	var want: Array = []
	for prefix in EXPECTED:
		for verb in str(EXPECTED[prefix]).split(" "):
			want.append(str(prefix) + "." + verb)
	want.sort()
	var got: Array = Commands.VERBS.keys()
	got.sort()
	t.eq(got, want, "every verb in the Python table, no more, no fewer")
	t.eq(got.size(), 67, "67 verbs")


func test_verb_table_matches_python_source() -> void:
	t.eq(SOURCE_TABLE.size(), 67, "the enumerated table is complete")
	for verb in SOURCE_TABLE:
		t.is_true(Commands.VERBS.has(verb), "registered: " + verb)
		var entry: Dictionary = Commands.VERBS[verb]
		var got_phases: Array = (entry["phases"] as Array).duplicate()
		got_phases.sort()
		var want_phases: Array = (SOURCE_TABLE[verb][0] as Array).duplicate()
		want_phases.sort()
		t.eq(got_phases, want_phases, verb + ": phase set matches commands.py")
		t.eq(entry["handler"], SOURCE_TABLE[verb][1], verb + ": handler path matches commands.py")


func test_command_phase_matrix() -> void:
	# WP-1.4 / C-10: phase validation must not mutate the supplied command.
	for verb in Commands.VERBS:
		for phase in SimTypes.PHASES:
			var cmd := {"verb": verb, "actor": null, "args": {}}
			var rec: Dictionary = Commands.validate(cmd, phase)
			var legal: bool = (Commands.VERBS[verb]["phases"] as Array).has(phase)
			if legal:
				t.eq(rec, {}, verb + " legal in " + phase)
			else:
				t.is_true(
					rec.has("__err__") and rec["reason"] == "not legal during " + phase,
					verb + " rejected in " + phase
				)
			t.eq(cmd, {"verb": verb, "actor": null, "args": {}}, "validate never mutates cmd")


func test_core_handlers_exist() -> void:
	# Every core.* handler path in the table resolves to a method on the
	# engine: dispatch's has_method guard mirrors Python's getattr, but no
	# shipped verb may depend on it.
	var e: CradleEngine = CradleEngine.build_engine(7, "")
	for verb in Commands.VERBS:
		var handler: String = Commands.VERBS[verb]["handler"]
		if handler.begins_with("core."):
			t.is_true(e.has_method(handler.substr(5)), verb + " -> " + handler)

# --- envelope validation (validate records carry the raw codes) -------------


func test_validate_bad_envelope() -> void:
	# Spec §11: malformed inputs are domain rejections, message for message
	# with commands.py (str(None) == "None" exactly as Python formats it).
	t.eq(
		Commands.validate(null, "post"),
		{"__err__": "DomainError", "verb": "", "reason": "runtime_command_must_be_an_object"},
		"not an object"
	)
	t.eq(
		Commands.validate({}, "post"),
		{"__err__": "DomainError", "verb": "None", "reason": "runtime_unknown_verb"},
		"no verb"
	)
	t.eq(
		Commands.validate({"verb": "transfer"}, "post"),
		{"__err__": "DomainError", "verb": "transfer", "reason": "runtime_unknown_verb"},
		"unknown verb"
	)
	t.eq(
		Commands.validate({"verb": "session.new", "actor": null, "args": {}}, "post"),
		{"__err__": "DomainError", "verb": "session.new", "reason": "not legal during post"},
		"wrong phase"
	)
	for actor in [true, 0, 7, "x"]:
		t.eq(
			Commands.validate({"verb": "chr.list", "actor": actor, "args": {}}, "post"),
			{"__err__": "DomainError", "verb": "chr.list", "reason": "runtime_actor_must_be_a_column_index_in_1_6"},
			"actor " + str(actor) + " rejected (bools are not ints)"
		)
	t.eq(
		Commands.validate({"verb": "chr.list", "actor": null, "args": []}, "post"),
		{"__err__": "DomainError", "verb": "chr.list", "reason": "runtime_args_must_be_an_object"},
		"args must be an object"
	)
	t.eq(
		Commands.validate({"verb": "chr.list", "actor": null, "args": {}}, "post"),
		{},
		"a well-formed envelope passes clean"
	)

# --- dispatch envelope rejections (reasons mapped through text()) ----------


func test_dispatch_bad_envelope() -> void:
	var e := _engine()
	for case in BAD_ENVELOPES:
		_assert_rejected(e, case[0], case[1], "envelope " + str(case[0]["verb"]))


func test_dispatch_not_ported_verb_rolls_back() -> void:
	# With the directors directory still empty (their tasks land later), a
	# non-core verb fails AFTER envelope validation and AFTER the rng
	# tick/caller stamping — the failure point that proves transactional
	# rollback: byte-identity requires the checkpoint restore, not just a
	# silent no-op.
	var e := _engine()
	# The roster director exists now; erase it from the scanned instances so
	# this contract test keeps probing the unported-module path deterministically
	# no matter which directors later tasks land.
	e._directors.erase("roster")
	var s_before := PyJson.dumps(e.s)
	var rng_before := PyJson.dumps(e.rng.state())
	var evs: Array = e.dispatch({"verb": "chr.list", "actor": null, "args": {}})
	t.eq(evs.size(), 1, "one event")
	t.eq(evs[0]["kind"], "ERROR", "ERROR event")
	t.eq(
		evs[0]["data"],
		{"verb": "chr.list", "reason": "runtime_module_not_ported"},
		"not-ported reason (no runtime.json row: identity)"
	)
	t.eq(evs[0]["tick"], 0, "error events carry the pre-failure tick")
	t.eq(PyJson.dumps(e.rng.state()), rng_before, "rng byte-identical after rollback")
	t.eq(PyJson.dumps(e.s), s_before, "state byte-identical after restore")

# --- successful dispatch semantics ------------------------------------------


func test_dispatch_ticks_and_tracks_menu() -> void:
	var e := _engine()
	t.eq(e.s["menu_id"], "boot", "the placeholder starts at the boot menu")
	var evs: Array = e.dispatch({"verb": "menu.return", "actor": null, "args": {}})
	t.eq(evs.size(), 1, "one event")
	t.eq(evs[0]["kind"], "MENU", "menu.return serves the phase's menu")
	t.eq(evs[0]["data"]["menu_id"], "post", "the post phase serves the post menu")
	t.eq(evs[0]["tick"], 1, "stamped with the post-increment tick")
	t.eq(e.s["tick"], 1, "a successful dispatch ticks the state")
	t.eq(e.s["menu_id"], "post", "dispatch tracks the menu event's id")
	t.eq(e.rng.tick, 1, "the draw log carries the dispatch tick")
	t.eq(e.rng.caller, "menu.return", "the draw log carries the verb")


func test_event_log_bounded_at_512() -> void:
	var e := _engine()
	for _i in range(520):
		e.dispatch({"verb": "menu.return", "actor": null, "args": {}})
	t.eq(e.s["tick"], 520, "520 successful dispatches")
	t.eq(e.event_log.size(), 512, "the interactive log is bounded at 512")
	t.eq(e.event_log[0]["tick"], 9, "oldest events dropped")
	t.eq(e.event_log[511]["tick"], 520, "newest events kept")

# --- state factory / invariants / clone --------------------------------------


func test_new_game_factory_defaults() -> void:
	# Every key and default exactly as state.py's new_game (the rules=None
	# path: automata empty). The seed parameter is signature parity; the
	# factory body never reads it.
	var s: Dictionary = State.new_game(0, {})
	t.eq(
		s,
		{
			"schema_version": 1,
			"tick": 0,
			"clock_days": 0,
			"phase": "post",
			"roster": [],
			"automata": [],
			"expedition": {
				"members": [],
				"treasury": 0,
				"found_items": [],
				"infamy": 0,
				"leg_xp": 0,
				"leg_dollars": 0,
				"leg_items": 0,
				"time_out_days": 0,
				"automaton": null,
				"sentry": 1,
				"ranks": {},
			},
			"world": {
				"map_id": "province",
				"pos": [37, 24],
				"plane_return": null,
				"sites": {},
				"funicular": null,
				"visited_posts": [],
			},
			"quest_score": 0,
			"milestone": 0,
			"flags": {},
			"post_context": 1,
			"combat": null,
			"script_ctx": null,
			"config_echo": {"window_scale": 1, "time_lag": 4, "sound": true, "debug": false},
			"stock": [],
			"menu_id": "boot",
			"moves": 0,
			"pending_training": null,
		},
		"the GameState factory, key for key and default for default"
	)


func test_new_game_with_rules_thaws_automata() -> void:
	var rules := {"automata": [{"id": 7, "kind": "brute"}], "roster_cap": 27}
	var s: Dictionary = State.new_game(3, rules)
	t.eq(s["automata"], [{"id": 7, "kind": "brute"}], "automata come from the rules row")
	s["automata"][0]["kind"] = "mutant"
	t.eq(rules["automata"][0]["kind"], "brute", "thawed: the rules row is not aliased")


func test_state_clone_project_invariants() -> void:
	var s: Dictionary = State.new_game(0, {})
	s["expedition"]["ranks"][3] = "front"
	s["roster"].append(
		{"id": 1, "items": [], "credit": 0, "level": 1, "hp_cur": 1, "hp_max": 1, "mp_cur": 0, "mp_max": 0}
	)
	t.eq(State.check_invariants(s), {}, "the mustered state satisfies the invariants")
	var c: Dictionary = State.clone(s)
	t.eq(c, s, "clone is value-equal")
	t.eq(c["expedition"]["ranks"].keys(), [3], "int runtime map keys survive (Python's json fixup)")
	c["roster"][0]["credit"] = 500
	t.eq(s["roster"][0]["credit"], 0, "clone is detached: no aliasing")
	var p: Dictionary = State.project(s)
	p["tick"] = 99
	t.eq(s["tick"], 0, "project is detached from the engine aggregate")
	var too_big: Dictionary = State.new_game(0, {})
	for i in range(28):
		too_big["roster"].append(
			{"id": i, "items": [], "credit": 0, "level": 1, "hp_cur": 1, "hp_max": 1, "mp_cur": 0, "mp_max": 0}
		)
	t.eq(
		State.check_invariants(too_big),
		Errors.invariant("Game aggregate invariant failed"),
		"roster above 27 breaches"
	)
	var hurt: Dictionary = State.new_game(0, {})
	hurt["roster"].append(
		{"id": 1, "items": [], "credit": 0, "level": 1, "hp_cur": 5, "hp_max": 4, "mp_cur": 0, "mp_max": 0}
	)
	t.eq(
		State.check_invariants(hurt),
		Errors.invariant("Game aggregate invariant failed"),
		"hp above max breaches"
	)

# --- purity scan -------------------------------------------------------------


## Recursive res://sim walk for .gd sources (the purity domain).
func _collect_gd(path: String, out: Array) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := path + "/" + entry
		if dir.current_is_dir():
			if entry != "." and entry != "..":
				_collect_gd(full, out)
		elif entry.ends_with(".gd"):
			out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


func test_sim_purity() -> void:
	# ADR-1 / D-2 / C-6: the sim layer is a pure RefCounted library — no
	# scene tree, no engine singletons, no wall clock, no scene preloads,
	# and no raw int division outside the py_div helpers. Best-effort by
	# design: manual review remains the real gate. The "Engine." check is
	# boundary-aware so the port's CradleEngine class name does not
	# false-positive.
	var files: Array = []
	_collect_gd("res://sim", files)
	t.is_true(files.size() >= 11, "the scan sees every sim source (found " + str(files.size()) + ")")
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		t.is_true(text != "", f + " is readable")
		for token in [
			"extends Node",
			"extends Control",
			"get_tree(",
			"get_node(",
			"Input.",
			"Time.",
			"SceneTree",
			'preload("res://scenes',
			"OS.",
		]:
			if text.contains(token):
				t.fail(f + " contains forbidden token '" + token + "'")
		var at := text.find("Engine.")
		while at != -1:
			# Boundary exception: the preceding characters complete the
			# match into the port's own CradleEngine class name ("Engine."
			# is that name's tail, its prefix "Cradle" sits right before it).
			var cradle := at >= 6 and text.substr(at - 6, 6) == "Cradle"
			if not cradle:
				t.fail(f + " contains forbidden token 'Engine.' (the engine singleton)")
			at = text.find("Engine.", at + 1)
		_check_division(f, text)


## The raw-int-division audit: the plan's regex flags any unannotated `/`
## between value-like neighbours. Comment lines are whitelisted, and so is
## the line directly after @warning_ignore("integer_division") — the
## annotation py_compat.py_div carries for its deliberate raw division.
func _check_division(f: String, text: String) -> void:
	var re := RegEx.create_from_string("[^_a-zA-Z\"][a-zA-Z_0-9)\\]]\\s*\\/\\s*[a-zA-Z_0-9(]")
	var lines := text.split("\n")
	var annotated := false
	for i in lines.size():
		var stripped := lines[i].strip_edges()
		if stripped.begins_with('@warning_ignore("integer_division")'):
			annotated = true
			continue
		if stripped.begins_with("#"):
			continue
		if annotated:
			annotated = false
			continue
		if re.search(lines[i]) != null:
			t.fail(f + ":" + str(i + 1) + " raw int division outside py_div/py_floor_div: " + stripped)

# --- malformed-argument type safety (review round 1) ------------------------


func test_new_game_erase_non_bool_confirm() -> void:
	# Python `confirm is not True`: only the bool true confirms — ints,
	# strings, zero and null all fall back to the boot menu (core.py:233).
	# GDScript's Variant != across types is a runtime error, so the check
	# must be type-gated to reach the same verdict without a crash.
	var e: CradleEngine = CradleEngine.build_engine(7, "")
	for confirm in [1, "true", 0, null]:
		var evs: Array = e.dispatch(
			{"verb": "util.new_game_erase", "actor": null, "args": {"confirm": confirm}}
		)
		t.eq(evs.size(), 1, "confirm=" + str(confirm) + ": one event")
		t.eq(evs[0]["kind"], "MENU", "confirm=" + str(confirm) + ": the boot menu, no crash")
		t.eq(evs[0]["data"]["menu_id"], "boot", "confirm=" + str(confirm) + ": boot menu served")
	t.eq(e.rng.log.size(), 0, "no draws consumed")


func test_menu_choose_non_string_configure() -> void:
	# Python: a non-string configure equals neither "sound" nor "time_lag",
	# so the dispatch falls through to the menu-descriptor path and
	# rejects the missing option key (Unknown option. via runtime.json).
	_assert_rejected(
		_engine(),
		{"verb": "menu.choose", "actor": null, "args": {"configure": 1}},
		"Unknown option.",
		"non-string configure falls through to the option gate"
	)


func test_menu_choose_non_string_menu_id() -> void:
	# Python: lookup("menus", 5) finds no row (ids are strings) and raises
	# through require -> ERROR event "Unknown menus identity: 5"; the port
	# must produce the same record instead of comparing a String row id
	# against an int (a GDScript runtime error). Python str(True) is
	# "True", not GDScript's "true".
	_assert_rejected(
		_engine(),
		{"verb": "menu.choose", "actor": null, "args": {"menu_id": 5}},
		"Unknown menus identity: 5",
		"int menu_id is an unknown-menu rejection"
	)
	_assert_rejected(
		_engine(),
		{"verb": "menu.choose", "actor": null, "args": {"menu_id": true}},
		"Unknown menus identity: True",
		"bool menu_id is an unknown-menu rejection (str(True) is True)"
	)
