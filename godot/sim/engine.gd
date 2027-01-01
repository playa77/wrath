# Version: 0.2.0 | 2026-12-31
## Port of src/cradle/engine/core.py: the transactional command facade —
## every production mutation passes through dispatch. GDScript has no
## exceptions, so Python's two except clauses become record returns: a
## handler (or any helper it calls) returns either its events (Array) or
## an error record (any Dictionary carrying __err__, the errors.gd
## convention), every caller bubbles records up unchanged, and dispatch
## converts the record into a single ERROR event and rolls the transaction
## back.
##
## Rollback restores by REASSIGNMENT — s = pre, exactly like core.py's
## `self.s = before` — never in place. The post-failure s is therefore a
## different Dictionary object; directors and callers must read state
## through e.s and never capture a Dictionary reference.
##
## Python's second except (TypeError/KeyError/...) converts malformed
## handler arguments into bad_args rejections. Those conditions are
## uncatchable script errors in GDScript; the port keeps the explicit
## require checks the Python handlers already had, and a required Python
## parameter becomes an args.get read whose downstream type checks reject
## the same input (verdict identical, message-level divergence only).
##
## Save flows (Task 11): build_engine wires SaveIO-backed sinks bound to the
## resolved Paths with Persistence validators, exactly like Python
## main.build_engine; snapshots come from Persistence.snapshot and restores
## from Persistence.restore.
class_name CradleEngine
extends RefCounted

const Commands := preload("res://sim/commands.gd")
const ContentLoad := preload("res://platform/contentload.gd")
const Errors := preload("res://sim/errors.gd")
const Events := preload("res://sim/events.gd")
const Paths := preload("res://platform/paths.gd")
const Persistence := preload("res://sim/persistence.gd")
const Rng := preload("res://sim/rng.gd")
const SaveIO := preload("res://platform/saveio.gd")
const SimTypes := preload("res://sim/types.gd")
const State := preload("res://sim/state.gd")
const Support := preload("res://sim/support.gd")

## Release version echoed into save config (spec §9 phase 6: version 0.3.0
## after the Python package metadata is removed).
const PACKAGE_VERSION := "0.3.0"

## Self-reference for fresh trees: class_name is never load-bearing there
## (the Task 1 ruling — no global class cache exists in headless CI runs),
## so the factory instantiates and types through this const instead, the
## same pattern cross-file callers use for their own preloads.
const EngineScript := preload("res://sim/engine.gd")

## The Python attribute surface: s is the live aggregate, data the content
## tables keyed by registry name (+ "_scripts" for world/scripts/**), rules
## the first rules row, items the id-indexed union of the four item tables.
var s: Dictionary
var rng: Rng
var data: Dictionary
var rules: Dictionary
var items: Dictionary
## Raw loaded content documents keyed by relative path, mirroring Python
## regs.files (combat.treasure reads world/encounters_tables.json).
## Populated by build_engine; low-level _init callers keep {}.
var regs: Dictionary = {}
var seed := 0
var event_log: Array = []
## The verb being dispatched (Python's self.current_verb); interim
## not-ported/bad_args records carry it until dispatch's abort path stamps
## the dispatch verb onto the event.
var current_verb := ""
## User-data root chosen by build_engine. Python's composition root returns
## (engine, paths, cfg); the port's factory returns the engine alone, so it
## carries the resolved home the sinks target.
var home := ""
var save_sink: Callable
var read_sink: Callable
var backup_sink: Callable
var restore_sink: Callable
var erase_sink: Callable

## Director instances keyed by DIRECTOR_NAME, scanned once at construction
## from res://sim/directors/*.gd. Python imports the engine package
## dynamically; an unported module here resolves to the not-ported record.
var _directors: Dictionary = {}


## Mirrors the Python constructor (state, rng, regs, save_sink, ...) with
## the five sinks folded into one Dictionary and the regs -> data
## derivation moved to data_from_regs (build_engine calls it).
@warning_ignore("shadowed_variable")
func _init(state: Dictionary, rng: Rng, data: Dictionary, sinks: Dictionary) -> void:
	self.s = state
	self.rng = rng
	self.data = data
	self.rules = data["rules"][0]
	self.items = {}
	for name in ["items", "tonics", "folio_items", "valuables"]:
		for r in data[name]:
			self.items[r["id"]] = r
	self.seed = 0
	self.event_log = []
	self.save_sink = sinks.get("save_sink", Callable())
	self.read_sink = sinks.get("read_sink", Callable())
	self.backup_sink = sinks.get("backup_sink", Callable())
	self.restore_sink = sinks.get("restore_sink", Callable())
	self.erase_sink = sinks.get("erase_sink", Callable())
	self._directors = _scan_directors()


## The data derivation from the Python constructor body: registry tables
## keyed by the document's registry name, with world/scripts/** documents
## keyed as "<registry>_scripts" (Journey's script-square lookup depends on
## it). Rows are copied through _thaw_json: the engine may mutate its
## copies, loader documents never.
static func data_from_regs(regs: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for path in regs:
		var doc: Dictionary = regs[path]
		var key: String = doc["registry"]
		if str(path).begins_with("world/scripts/"):
			key += "_scripts"
		out[key] = _thaw_json(doc["rows"])
	return out


## The engine-side thaw (Python: thaw(doc["rows"]) in the constructor).
## Two jobs, one walk: a deep copy detached from the loader's documents,
## and the int restoration for Godot's parser typing every JSON number as
## float where CPython's json.loads yields ints — the shipped pack writes
## every number as an integer literal (Task 3 verified zero non-integral
## literals), so snapping integral floats back to int reproduces the
## Python-side data exactly. This is the freeze/thaw boundary
## contentload.gd's header defers to the engine.
static func _thaw_json(value: Variant) -> Variant:
	match typeof(value):
		TYPE_DICTIONARY:
			var out: Dictionary = {}
			for k in value:
				out[k] = _thaw_json(value[k])
			return out
		TYPE_ARRAY:
			var list: Array = []
			for v in value:
				list.append(_thaw_json(v))
			return list
		TYPE_FLOAT:
			return int(value) if value == floor(value) else value
		_:
			return value


## The factory every harness and CLI uses (mirrors main.build_engine):
## resolve paths (explicit home > CRADLE_HOME > user://), load config, load
## and lint the shipped pack, seed the generator, build the boot placeholder,
## wire the SaveIO-backed sinks, and stamp the config_echo (+ version).
@warning_ignore("shadowed_variable")
static func build_engine(seed: int, home: String = "") -> EngineScript:
	var paths: Paths = Paths.resolve_paths()
	if home != "":
		paths = Paths.new(home, paths.content)
	var cfg: Dictionary = Paths.load_config(paths.config)
	var regs: Dictionary = ContentLoad.load_all(paths.content)
	if regs.is_empty():
		push_error("build_engine: content load failed: " + ContentLoad.last_error)
		return null
	if not ContentLoad.lint_strings(regs):
		push_error("build_engine: content lint failed: " + ContentLoad.last_error)
		return null
	var data: Dictionary = data_from_regs(regs)
	var rng_engine: Rng = Rng.new(seed)
	var placeholder: Dictionary = State.new_game(seed, data["rules"][0])
	placeholder["phase"] = "boot"
	var engine: EngineScript = EngineScript.new(
		placeholder, rng_engine, data, _make_sinks(paths, regs)
	)
	engine.seed = seed
	engine.regs = regs
	engine.home = paths.home
	# Python: {k: v for k, v in asdict(cfg).items() if k != "path"} then
	# ["version"] = version("cradle-wrath") — key order is save-format contract.
	engine.s["config_echo"] = {
		"window_scale": cfg["window_scale"],
		"time_lag": cfg["time_lag"],
		"sound": cfg["sound"],
		"debug": cfg["debug"],
		"version": PACKAGE_VERSION,
	}
	return engine


## Real file-backed sinks (Python main.build_engine partials): SaveIO
## operations bound to Paths, with Persistence validators for save slots and
## Persistence.validate_member (SimTypes) for member exports.
static func _make_sinks(paths, regs: Dictionary) -> Dictionary:
	var save_validator := func(doc): return Persistence.validate(doc, regs)
	var save_sink := func(slot, doc):
		return SaveIO.write_slot(slot, doc, paths, save_validator)
	var read_sink := func(slot):
		return SaveIO.read_slot(slot, paths, save_validator)
	var backup_sink := func(member):
		return SaveIO.backup_member(member, paths, Persistence.validate_member)
	var restore_sink := func(filename):
		return SaveIO.restore_member(filename, paths, Persistence.validate_member)
	var erase_sink := func(confirm):
		return SaveIO.erase_all(confirm, paths)
	return {
		"save_sink": save_sink,
		"read_sink": read_sink,
		"backup_sink": backup_sink,
		"restore_sink": restore_sink,
		"erase_sink": erase_sink,
	}


## Map a directory entry to the loadable script name. Exported packs list
## compiled scripts as `*.gd.remap` + `*.gdc`; both normalize to `*.gd` so
## load() resolves the remap. Sidecars and anything else return "".
static func director_script_name(entry: String) -> String:
	if entry.ends_with(".gd.remap"):
		return entry.trim_suffix(".remap")
	if entry.ends_with(".gdc"):
		return entry.trim_suffix(".gdc") + ".gd"
	if entry.ends_with(".gd"):
		return entry
	return ""


## Scan res://sim/directors once per construction, under source trees
## (*.gd) and exported packs (*.gd.remap / *.gdc) alike. Each director
## script declares `const DIRECTOR_NAME := "<module>"` and its handler
## methods take (engine, args) — the port's stand-in for Python's
## module-level functions over the engine.
func _scan_directors() -> Dictionary:
	var out: Dictionary = {}
	var dir := DirAccess.open("res://sim/directors")
	if dir == null:
		return out
	var seen: Dictionary = {}
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			var script_name := director_script_name(entry)
			if script_name != "" and not seen.has(script_name):
				seen[script_name] = true
				var script: GDScript = load("res://sim/directors/" + script_name)
				if script != null:
					var inst = script.new()
					var dname = inst.get("DIRECTOR_NAME")
					if typeof(dname) == TYPE_STRING:
						out[dname] = inst
		entry = dir.get_next()
	dir.list_dir_end()
	return out


## Python text(): look the id up in the strings/dialogue/runtime tables in
## that order; a row without "text" (or a missing row) falls back to the
## id itself.
func text(ident: String) -> String:
	for name in ["strings", "dialogue", "runtime"]:
		for r in data[name]:
			if _safe_eq(r["id"], ident):
				return r.get("text", ident)
	return ident


## Python lookup(): the row with id == ident in table `name`, or the
## DomainError record Python raises via require. Callers branch on __err__.
## The id comparison is type-gated (_safe_eq): argument-derived idents can
## be any Variant, and a cross-type == is a GDScript runtime error where
## Python's == is simply False.
func lookup(name: String, ident: Variant) -> Variant:
	for r in data.get(name, []):
		if _safe_eq(r.get("id", null), ident):
			return r
	return Errors.domain("", "Unknown %s identity: %s" % [name, _py_str(ident)])


## Is v an error record (the errors.gd convention)?
static func is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


## Type-safe equality: GDScript's Variant == raises a runtime script error
## across incompatible types where Python's == evaluates to False. Same-type
## pairs and the numeric int/float pair compare exactly like Python; every
## other cross-type pair is False (Python's 1 == True quirk is not
## reproduced — bools never appear as content ids).
static func _safe_eq(a: Variant, b: Variant) -> bool:
	if typeof(a) == typeof(b):
		return a == b
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return a == b
	return false


## Python truthiness for argument values: None, false, 0, "" and empty
## containers are falsy. GDScript's bool() constructor errors on null and
## treats containers as always truthy, so the rules are spelled out.
static func _truthy(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_STRING:
			return str(v) != ""
		TYPE_ARRAY:
			return not (v as Array).is_empty()
		TYPE_DICTIONARY:
			return not (v as Dictionary).is_empty()
		_:
			return true


## CPython str() for record messages (duplicated from commands.gd — three
## lines beat a shared dependency the plan never assigned an owner):
## str(None) == "None", str(True) == "True".
static func _py_str(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if v else "False"
		_:
			return str(v)


## The transactional command dispatch (core.py). Every failure path
## restores the pre-dispatch snapshot and the RNG checkpoint: a rejected
## command consumes no draws and mutates nothing observable.
## Parameter is Variant like Python's untyped `cmd`: malformed envelopes
## (None, lists, scalars) must reach Commands.validate and become
## runtime_command_must_be_an_object ERROR events, not a GDScript parameter
## type error (test_economy malformed-envelope contract).
func dispatch(cmd: Variant) -> Array:
	var pre: Dictionary = s.duplicate(true)
	# GDScript containers are always truthy, so Python's bool(script_ctx)
	# is spelled != null here; script contexts are never empty Dictionaries,
	# so the empty-dict edge of Python's bool() is outside the domain.
	var was_script: bool = s.get("script_ctx", null) != null
	var verb: Variant = cmd.get("verb", "") if typeof(cmd) == TYPE_DICTIONARY else ""
	var cp: Dictionary = rng.checkpoint()
	var rec: Dictionary = Commands.validate(cmd, s["phase"])
	if not rec.is_empty():
		return _abort(rec, verb, cp, pre)
	var verb_str: String = cmd["verb"]
	rng.tick = int(s["tick"]) + 1
	rng.caller = verb_str
	current_verb = verb_str
	var args: Dictionary = (cmd["args"] as Dictionary).duplicate(true)
	if cmd.get("actor", null) != null:
		# Column index -> member id (Python: args.setdefault after a require).
		var ids: Array = s["expedition"]["members"]
		rec = Support.require(int(cmd["actor"]) <= ids.size(), "runtime_invalid_column_member")
		if not rec.is_empty():
			return _abort(rec, verb, cp, pre)
		if not args.has("member"):
			args["member"] = ids[int(cmd["actor"]) - 1]
	var path: String = Commands.VERBS[verb_str]["handler"]
	var module: String = path.get_slice(".", 0)
	var handler: String = path.get_slice(".", 1)
	var result: Variant
	if module == "core":
		# has_method mirrors Python's getattr resolution: a VERBS entry
		# naming a missing core method is a bad_args rejection, not a crash.
		if not has_method(handler):
			return _abort(_bad_args("'Engine' object has no attribute '%s'" % handler), verb, cp, pre)
		result = call(handler, args)
	else:
		result = call_director(module, handler, args)
	if is_error(result):
		return _abort(result, verb, cp, pre)
	var events_out: Array = result if typeof(result) == TYPE_ARRAY else []
	var has_menu := false
	for ev in events_out:
		if ev["kind"] == "MENU":
			has_menu = true
			break
	if (
		was_script
		and s["script_ctx"] == null
		and ["site", "trail"].has(s["phase"])
		and not has_menu
	):
		# A script closed without serving a menu: re-serve the phase menu
		# exactly like core.py's post-handler injection.
		events_out = events_out + [Events.menu(s["phase"], {}, [])]
	s["tick"] = int(s["tick"]) + 1
	if bool(s["config_echo"].get("debug", false)):
		rec = State.check_invariants(s)
		if not rec.is_empty():
			return _abort(rec, verb, cp, pre)
	var stamped: Array = Events.stamp(Support.thaw(events_out), int(s["tick"]))
	for event in stamped:
		if event["kind"] == "MENU":
			s["menu_id"] = event["data"]["menu_id"]
	event_log.append_array(Support.thaw(stamped))
	# Keep interactive diagnostics bounded; simcli retains the returned
	# stream (the Python comment's words).
	if event_log.size() > 512:
		event_log = event_log.slice(event_log.size() - 512)
	return stamped


## The except clauses of core.py's dispatch: restore the snapshot and the
## RNG checkpoint, then convert the record into one ERROR event carrying
## the pre-failure tick. Python catches only DomainError and SaveError —
## ContentError and InvariantBreach escape as crashes; GDScript cannot
## crash, so the port routes every record kind through here (documented
## divergence: unreachable in shipped content and with debug off).
func _abort(rec: Dictionary, verb: Variant, cp: Dictionary, pre: Dictionary) -> Array:
	s = pre
	rng.rollback(cp)
	var domain_rec: Dictionary
	match str(rec.get("__err__", "")):
		"DomainError":
			domain_rec = rec
		"SaveError":
			# Python: DomainError(verb, str(exc)) — the SaveError's message.
			domain_rec = Errors.domain(verb, str(rec.get("msg", "")))
		"ContentError":
			domain_rec = Errors.domain(
				verb, "%s: row %s: %s" % [rec.get("file", ""), str(rec.get("row", "")), rec.get("why", "")]
			)
		_:
			# InvariantBreach: str(exc) is the breach message.
			domain_rec = Errors.domain(verb, str(rec.get("msg", "")))
	domain_rec["reason"] = text(str(domain_rec["reason"]))
	domain_rec["verb"] = verb
	return [Events.error(domain_rec, int(s["tick"]))]


## Python's second except renders a bad-args rejection as
## text("bad_args") + " " + str(exc). Only table bugs (a shipped verb whose
## handler is missing) can reach this; the str(exc) suffix is best-effort.
func _bad_args(exc_text: String) -> Dictionary:
	return Errors.domain(current_verb, text("bad_args") + " " + exc_text)


## Resolve and call a director handler (Python: getattr on the imported
## cradle.engine module). An unported module or handler returns the
## not-ported record / bad_args record Python would crash on — the plan's
## interim contract until each director's task lands.
func call_director(module: String, handler: String, call_args: Dictionary) -> Variant:
	if not _directors.has(module):
		return Errors.domain(current_verb, "runtime_module_not_ported")
	var director = _directors[module]
	if not director.has_method(handler):
		return _bad_args("'%s' object has no attribute '%s'" % [module, handler])
	return director.call(handler, self, call_args)


# --- core verb handlers (core.py, ported one for one) -----------------------


func session_new(args: Dictionary) -> Variant:
	var seed_arg: Variant = args.get("seed", null)
	if seed_arg != null:
		var seed_err: Dictionary = Support.require(
			typeof(seed_arg) == TYPE_INT, "runtime_seed_must_be_an_integer"
		)
		if not seed_err.is_empty():
			return seed_err
		seed = seed_arg
	rng.reseed(seed)
	rng.caller = "session.new"
	rng.tick = 1
	var config: Dictionary = s["config_echo"]
	s = State.new_game(seed, rules)
	s["config_echo"] = config
	s["phase"] = "post"
	var post_rec: Variant = lookup("posts", rules["initial_post"])
	if is_error(post_rec):
		return post_rec
	var post: Dictionary = post_rec
	s["post_context"] = post["id"]
	# Python's world.update(...): the three keys are replaced wholesale.
	s["world"]["map_id"] = post["map_id"]
	s["world"]["pos"] = (post["pos"] as Array).duplicate()
	s["world"]["visited_posts"] = [post["id"]]
	s["automata"] = Support.thaw(rules["automata"])
	var starter: Variant = call_director("creation", "starter_six", {})
	if is_error(starter):
		return starter
	var stock: Variant = call_director("outfitter", "open_stock", {})
	if is_error(stock):
		return stock
	var saved: Variant = autosave()
	if is_error(saved):
		return saved
	return (saved as Array) + [Events.menu("post", {}, [])]


func session_continue(args: Dictionary) -> Variant:
	var err: Dictionary = Support.require(read_sink.is_valid(), "runtime_read_sink_unavailable")
	if not err.is_empty():
		return err
	var slot: Variant = args.get("slot", 0)
	var doc: Variant = read_sink.call(slot)
	if is_error(doc):
		return doc
	var restored: Variant = Persistence.restore(doc)
	if is_error(restored):
		return restored
	rng.restore(restored["rng_state"])
	s = restored["state"]
	return [Events.menu("post", {}, []), Events.state({"continued": slot})]


func session_save(args: Dictionary) -> Variant:
	var slot: Variant = args.get("slot", 1)
	var err: Dictionary = Support.require(
		typeof(slot) == TYPE_INT and 1 <= int(slot) and int(slot) <= 4,
		"runtime_manual_slots_are_1_4"
	)
	if not err.is_empty():
		return err
	var written: Variant = save_sink.call(slot, Persistence.snapshot(s, rng))
	if is_error(written):
		return written
	return [Events.save_written(str(written))]


## Internal (no verb dispatches here): the post-phase snapshot to slot 0.
func autosave() -> Variant:
	var err: Dictionary = Support.require(
		s["phase"] == "post", "runtime_autosaves_require_a_post_snapshot"
	)
	if not err.is_empty():
		return err
	var written: Variant = save_sink.call(0, Persistence.snapshot(s, rng))
	if is_error(written):
		return written
	return [Events.save_written(str(written))]


func session_demo(args: Dictionary) -> Array:
	s["phase"] = "demo"
	return [Events.state({"demo": true})]


func quit_to_menu(args: Dictionary) -> Array:
	s["phase"] = "boot"
	s["script_ctx"] = null
	return [Events.menu("boot", {}, [])]


func leave_post(args: Dictionary) -> Variant:
	var err: Dictionary = Support.require(not Support.party(self).is_empty(), text("no_party"))
	if not err.is_empty():
		return err
	err = Support.require(s["pending_training"] == null, "runtime_finish_skill_training_first")
	if not err.is_empty():
		return err
	var result: Variant = autosave()
	if is_error(result):
		return result
	s["phase"] = "trail"
	s["menu_id"] = "trail"
	return (result as Array) + [Events.menu("trail", {}, [])]


## Not a verb handler: the trail and feat directors call this when the
## expedition reaches a post (Python trail.py / feats.py call e.arrive with
## the post row positionally — the port keeps that shape).
func arrive(post: Dictionary) -> Variant:
	s["post_context"] = post["id"]
	s["phase"] = "post"
	s["world"]["map_id"] = post["map_id"]
	s["world"]["pos"] = (post["pos"] as Array).duplicate()
	s["script_ctx"] = null
	s["combat"] = null
	s["world"]["plane_return"] = null
	for m in Support.party(self):
		m["resident_post"] = post["id"]
	if not (s["world"]["visited_posts"] as Array).has(post["id"]):
		s["world"]["visited_posts"].append(post["id"])
	var divided: Variant = call_director("training", "divide_xp", {})
	if is_error(divided):
		return divided
	var stock: Variant = call_director("outfitter", "open_stock", {})
	if is_error(stock):
		return stock
	var saved: Variant = autosave()
	if is_error(saved):
		return saved
	var result: Array = divided if typeof(divided) == TYPE_ARRAY else []
	return result + (saved as Array) + [Events.menu("post", {}, [])]


func backup_member(args: Dictionary) -> Variant:
	var err: Dictionary = Support.require(
		backup_sink.is_valid() and read_sink.is_valid(), "runtime_backup_unavailable"
	)
	if not err.is_empty():
		return err
	var doc: Variant = read_sink.call(args.get("slot", 0))
	if is_error(doc):
		return doc
	var verdict: Dictionary = Persistence.validate(doc)
	if not verdict.is_empty():
		return verdict
	var member_id: Variant = args.get("member", null)
	var found: Variant = null
	for row in doc["roster"]:
		if _safe_eq(row["id"], member_id):
			found = row
			break
	err = Support.require(found != null, "runtime_unknown_member")
	if not err.is_empty():
		return err
	var written: Variant = backup_sink.call(found)
	if is_error(written):
		return written
	return [Events.save_written(str(written))]


func restore_member(args: Dictionary) -> Variant:
	var err: Dictionary = Support.require(restore_sink.is_valid(), "runtime_restore_unavailable")
	if not err.is_empty():
		return err
	err = Support.require(s["roster"].size() < int(rules["roster_cap"]), "runtime_roster_full")
	if not err.is_empty():
		return err
	var m: Variant = restore_sink.call(args.get("filename", null))
	if is_error(m):
		return m
	# validate_member is already ported (SimTypes, from persistence.py).
	var verdict: Dictionary = SimTypes.validate_member(m)
	if not verdict.is_empty():
		return verdict
	var member: Dictionary = (m as Dictionary).duplicate(true)
	var ids: Dictionary = {}
	for row in s["roster"]:
		ids[row["id"]] = true
	# Python: the first free id in 1..roster_cap (StopIteration cannot
	# fire — the roster-full require above guarantees a free slot).
	var new_id := 1
	while ids.has(new_id):
		new_id += 1
	member["id"] = new_id
	member["resident_post"] = s["post_context"]
	s["roster"].append(member)
	return [Events.state({"restored": member["id"]})]


func new_game_erase(args: Dictionary) -> Variant:
	# Python: `confirm is not True` — only the bool true confirms; ints,
	# strings, zero and null all fall back to the boot menu (core.py:233).
	# The check is type-gated because GDScript's Variant != across types is
	# a runtime error, not False.
	var confirm: Variant = args.get("confirm", false)
	if typeof(confirm) != TYPE_BOOL or not confirm:
		return [Events.menu("boot", {}, [])]
	var err: Dictionary = Support.require(erase_sink.is_valid(), "runtime_erase_sink_unavailable")
	if not err.is_empty():
		return err
	var erased: Variant = erase_sink.call(true)
	if is_error(erased):
		return erased
	return session_new({})


func configure(args: Dictionary) -> Variant:
	var time_lag: Variant = args.get("time_lag", null)
	if time_lag != null:
		var lag_err: Dictionary = Support.require(
			typeof(time_lag) == TYPE_INT and 0 <= int(time_lag) and int(time_lag) <= 9,
			"runtime_invalid_time_lag"
		)
		if not lag_err.is_empty():
			return lag_err
		s["config_echo"]["time_lag"] = time_lag
	var sound: Variant = args.get("sound", null)
	if sound != null:
		var snd_err: Dictionary = Support.require(
			bool(typeof(sound) == TYPE_BOOL), "runtime_invalid_sound_flag"
		)
		if not snd_err.is_empty():
			return snd_err
		s["config_echo"]["sound"] = sound
	return [Events.state({"config": s["config_echo"]}), Events.sfx_flag("config")]


func menu_choose(args: Dictionary) -> Variant:
	var option_key: Variant = args.get("option_key", null)
	if _truthy(args.get("site_exit_prompt", false)):
		var prompt_err: Dictionary = Support.require(
			s["phase"] == "site", "runtime_leave_site_prompt_requires_a_site"
		)
		if not prompt_err.is_empty():
			return prompt_err
		return [
			Events.menu(
				"leave_site",
				{},
				[
					{
						"key": "S",
						"label": text("runtime_save_site_state_and_leave"),
						"verb": "site.exit",
						"args": {"save_state": true},
					},
					{
						"key": "R",
						"label": text("runtime_leave_without_saving"),
						"verb": "site.exit",
						"args": {"save_state": false},
					},
					{
						"key": "N",
						"label": text("runtime_stay_here"),
						"verb": "menu.return",
						"args": {},
					},
				]
			)
		]
	if _truthy(args.get("resthouse", false)):
		# Python clears script_ctx, then delegates to infirmary.stay.
		s["script_ctx"] = null
		return call_director("infirmary", "stay", {"resthouse": true})
	var menu_id: Variant = args.get("menu_id", null)
	if _truthy(menu_id):
		var looked: Variant = lookup("menus", menu_id)
		if is_error(looked):
			return looked
		return [Events.menu(str(menu_id), {}, [])]
	var slot: Variant = args.get("slot", null)
	if slot != null:
		var slot_err: Dictionary = Support.require(
			["post", "boot"].has(s["phase"]),
			"runtime_save_load_selection_requires_a_post_or_boot_menu"
		)
		if not slot_err.is_empty():
			return slot_err
		if s["phase"] == "post":
			return session_save({"slot": slot})
		return session_continue({"slot": slot})
	var configure_arg: Variant = args.get("configure", null)
	# Type-gated: a non-string configure equals neither keyword in Python,
	# and a cross-type == is a GDScript runtime error.
	if typeof(configure_arg) == TYPE_STRING and configure_arg == "sound":
		return configure({"sound": not bool(s["config_echo"]["sound"])})
	if typeof(configure_arg) == TYPE_STRING and configure_arg == "time_lag":
		return configure({"time_lag": (int(s["config_echo"]["time_lag"]) + 1) % 10})
	var ctx: Variant = s["script_ctx"]
	if ctx != null and (ctx as Dictionary).get("kind", null) == "script":
		# Python converts option_key via int() at this call site (its errors
		# become bad_args); the scripts director owns that conversion here.
		return call_director("scripts", "choose", {"option_key": option_key})
	if ctx != null and (ctx as Dictionary).get("kind", null) == "site_approach":
		var record: Dictionary = ctx
		s["script_ctx"] = null
		if str(option_key).to_upper() in ["1", "Y"]:
			return call_director(
				"sites", "enter", {"site": record["site"], "mode": args.get("mode", "saved")}
			)
		return [Events.menu("trail", {}, [])]
	var descriptor: Variant = lookup("menus", s["menu_id"])
	if is_error(descriptor):
		return descriptor
	var option: Dictionary = {}
	var found := false
	for x in (descriptor as Dictionary)["options"]:
		if str(x["key"]).to_upper() == str(option_key).to_upper():
			option = x
			found = true
			break
	var opt_err: Dictionary = Support.require(found, "runtime_unknown_option")
	if not opt_err.is_empty():
		return opt_err
	var nested: Dictionary = {"verb": option["verb"], "actor": null, "args": option["args"]}
	var rec: Dictionary = Commands.validate(nested, s["phase"])
	if not rec.is_empty():
		return rec
	var path: String = Commands.VERBS[nested["verb"]]["handler"]
	var module: String = path.get_slice(".", 0)
	var handler: String = path.get_slice(".", 1)
	if module == "core":
		if not has_method(handler):
			return _bad_args("'Engine' object has no attribute '%s'" % handler)
		# duplicate(false) mirrors Python's call-boundary copy of the
		# kwargs: the callee cannot reach the content-owned args Dictionary.
		return call(handler, (nested["args"] as Dictionary).duplicate(false))
	# Same copy on the director side (Python: fn(self, **nested["args"]) —
	# **-unpacking always builds a fresh dict, so a director mutating its
	# args can never reach e.data's menu rows).
	return call_director(module, handler, (nested["args"] as Dictionary).duplicate(false))


func menu_return(args: Dictionary) -> Variant:
	var ctx: Variant = s["script_ctx"]
	if ctx != null and (ctx as Dictionary).get("kind", null) == "script":
		var record: Dictionary = ctx
		if record.get("id", null) == "resthouse":
			s["script_ctx"] = null
		else:
			return call_director(
				"scripts",
				"prompt",
				{
					"id": record["id"],
					"options": record["options"],
					"tail": record["tail"],
					"special": record.get("special", null),
				}
			)
	if s["phase"] == "combat" and s["combat"]["redo_open"]:
		return call_director("combat", "run_round", {})
	var menu_map := {"post": "post", "trail": "trail", "site": "site", "combat": "tactic", "encounter": "encounter"}
	return [Events.menu(str(menu_map.get(s["phase"], "boot")), {}, [])]
