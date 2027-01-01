# Version: 0.2.0 | 2026-12-31
## Parity gate: command-only golden campaign replays (Task 27), porting
## tests/test_campaigns.py and adding the advanced_training oracle run.
##
## Each hashes.json campaign (good, evil, tribunal, site_reset) replays three
## times from a fresh isolated home at seed 7 through SimCli.parse_script and
## the CradleEngine facade. The two hashes are e.rng.replay_hash() and
## PyJson.event_stream_hash(stream) over the returned events with SAVE_WRITTEN
## data blanked to {} — exactly Python simcli.run_script's stream. Any ERROR
## event fails the run (Python run_script raises on ERROR).
##
## golden/advanced_training.txt has NO hashes.json entry (hashes.json is a
## fixed anchor and is never edited). It replays once against Python-oracle
## constants measured on this repo with CPython 3.12:
##   .venv/bin/python -m cradle.simcli golden/advanced_training.txt --seed 7
##   .venv/bin/python -c "from cradle.simcli import run_script; s, d =
##   run_script('golden/advanced_training.txt', 7); print(d, s['event_hash'])"
## -> rng 62fc29c2...f7da415, events 0a4f4093...162fad, moves 2538.
extends "res://tests/harness/base_test.gd"

const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")
const SimCli := preload("res://tools/sim_cli.gd")
const State := preload("res://sim/state.gd")

const SEED := 7

## tests/test_campaigns.py flag list, verbatim order.
const GOOD_EVIL_FLAGS := [
	"kilmor_found",
	"funeral_done",
	"shrine_boon",
	"rite57_held",
	"sun_key",
	"drowned_key",
	"met_priestess",
	"drowned_gate_entered",
	"wood_met",
	"hermit_done",
	"drake_apex",
	"wrestled",
	"deeps_open",
]

## Python oracle constants for golden/advanced_training.txt at seed 7 (no
## hashes.json entry by design).
const ADVANCED_RNG := "62fc29c2f4bceeee56360773ff89b4798a619a4347fc3eecfad374effb7da415"
const ADVANCED_EVENTS := "0a4f4093e29bf88a3dc1c09e09fed078bcd6a699236ed71582f34f13df162fad"
const ADVANCED_MOVES := 2538


func _repo_root() -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


## Fresh absolute isolated home (user://tmp-t27-<tag>-<pid>-<usec>).
func _home(tag: String) -> String:
	var rel := "user://tmp-t27-%s-%d-%d" % [
		tag, OS.get_process_id(), Time.get_ticks_usec()
	]
	Paths.remove_tree(rel)
	DirAccess.make_dir_recursive_absolute(rel)
	var abs := ProjectSettings.globalize_path(rel)
	while abs.ends_with("/"):
		abs = abs.substr(0, abs.length() - 1)
	return abs


## e.rng.replay_hash() with sim_cli's empty-log guard (Godot 4.8's
## HashingContext.update rejects zero-length buffers).
func _rng_hash(e) -> String:
	if (e.rng.log as Array).is_empty():
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		return ctx.finish().hex_encode()
	return e.rng.replay_hash()


## Python truthiness for flag checks (null/false/0/""/empty are falsy).
func _truthy(v: Variant) -> bool:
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
			return str(v) != ""
		TYPE_ARRAY:
			return not (v as Array).is_empty()
		TYPE_DICTIONARY:
			return not (v as Dictionary).is_empty()
		_:
			return true


## Replay one script from a fresh isolated home at seed 7 and return
## {error, rng, events, summary}. An ERROR event aborts the replay like
## Python simcli.run_script's raise.
func _replay(script_path: String, tag: String) -> Dictionary:
	var parsed: Dictionary = SimCli.parse_script(script_path)
	if not bool(parsed["ok"]):
		return {
			"error": str(parsed["error"]),
			"rng": "",
			"events": "",
			"summary": {},
		}
	var home := _home(tag)
	var j = Journey.new(home, SEED)
	var stream: Array = []
	var error := ""
	for entry in parsed["commands"]:
		var result: Array = j.e.dispatch(entry["cmd"])
		for ev in result:
			if ev["kind"] == "ERROR":
				error = "%s:%d: %s" % [
					script_path, int(entry["lineno"]), PyJson.dumps(result)
				]
				break
		if error != "":
			break
		for ev in result:
			var masked: Dictionary = ev.duplicate(false)
			masked["data"] = {} if ev["kind"] == "SAVE_WRITTEN" else ev["data"]
			stream.append(masked)
	var out := {
		"error": error,
		"rng": "",
		"events": "",
		"summary": {},
	}
	if error == "":
		out["rng"] = _rng_hash(j.e)
		out["events"] = PyJson.event_stream_hash(stream)
		out["summary"] = State.project(j.e.s)
	Paths.remove_tree(home)
	return out


## Port of tests/test_campaigns.py summary invariants for one replay.
func _assert_summary(kind: String, summary: Dictionary, note: String) -> void:
	var exp: Dictionary = summary["expedition"]
	var treasury: int = int(exp["treasury"])
	t.is_true(0 <= treasury and treasury <= 65000, note + ": treasury in 0..65000")
	t.is_true((exp["found_items"] as Array).size() <= 90, note + ": found_items <= 90")
	if kind == "good" or kind == "evil":
		var flags: Dictionary = summary["flags"]
		t.is_true(_truthy(flags.get("ending_" + kind, false)), note + ": ending_" + kind)
		t.eq(summary["quest_score"], 100, note + ": quest_score 100")
		t.eq(summary["phase"], "site", note + ": phase site")
		t.eq(summary["world"]["map_id"], "site09", note + ": map site09")
		for flag in GOOD_EVIL_FLAGS:
			t.is_true(_truthy(flags.get(flag, false)), note + ": flag " + flag)
		var any_xp := false
		for m in summary["roster"]:
			if int(m["xp"]) >= 50000:
				any_xp = true
				break
		t.is_true(any_xp, note + ": some member xp >= 50000")
	elif kind == "tribunal":
		t.eq(summary["phase"], "post", note + ": phase post")
		var first: Dictionary = summary["roster"][0]
		t.is_true(_truthy(first["frozen"]), note + ": roster[0] frozen")
		t.eq(int(first["level"]), 20, note + ": roster[0] level 20")
	else:
		var flags: Dictionary = summary["flags"]
		t.is_true(_truthy(flags.get("shrine_boon", false)), note + ": shrine_boon")
		var first: Dictionary = summary["roster"][0]
		var rites: Array = first["rites"]
		t.eq(rites.count(58), 1, note + ": roster[0] rites.count(58) == 1")
		t.is_true(
			_truthy(flags.get("site01.resonator", false)),
			note + ": site01.resonator"
		)


## Port of test_golden_campaign_replays_three_times(kind): three fresh-home
## runs share one rng and one event hash, both equal hashes.json[kind], and
## every run satisfies the summary invariants.
func _assert_campaign(kind: String) -> void:
	var hashes_path := _repo_root().path_join("golden").path_join("hashes.json")
	var parsed_hashes: Variant = JSON.parse_string(
		FileAccess.get_file_as_string(hashes_path)
	)
	t.is_true(
		typeof(parsed_hashes) == TYPE_DICTIONARY,
		"hashes.json parses as a JSON object"
	)
	if typeof(parsed_hashes) != TYPE_DICTIONARY:
		return
	var hashes: Dictionary = parsed_hashes
	t.is_true(hashes.has(kind), "hashes.json has entry " + kind)
	if not hashes.has(kind):
		return
	var expected: Dictionary = hashes[kind]
	var script_path := (
		_repo_root().path_join("golden").path_join("golden_%s.txt" % kind)
	)
	var runs: Array = []
	for i in 3:
		runs.append(_replay(script_path, "campaign_%s_%d" % [kind, i]))
	var rng_set: Dictionary = {}
	var event_set: Dictionary = {}
	for i in runs.size():
		var run: Dictionary = runs[i]
		var note := "%s run %d" % [kind, i + 1]
		t.eq(str(run["error"]), "", note + ": no ERROR events")
		t.eq(str(run["rng"]), str(expected["rng"]), note + ": rng matches hashes.json")
		t.eq(
			str(run["events"]),
			str(expected["events"]),
			note + ": event-stream hash matches hashes.json"
		)
		rng_set[str(run["rng"])] = true
		event_set[str(run["events"])] = true
		if str(run["error"]) == "":
			_assert_summary(kind, run["summary"], note)
	t.eq(rng_set.size(), 1, kind + ": three runs share one rng hash")
	t.eq(event_set.size(), 1, kind + ": three runs share one event hash")


func test_golden_good_replays_three_times() -> void:
	_assert_campaign("good")


func test_golden_evil_replays_three_times() -> void:
	_assert_campaign("evil")


func test_golden_tribunal_replays_three_times() -> void:
	_assert_campaign("tribunal")


func test_golden_site_reset_replays_three_times() -> void:
	_assert_campaign("site_reset")


func test_advanced_training_matches_python_oracle() -> void:
	# golden/advanced_training.txt has no hashes.json entry; the Python
	# oracle constants are documented in the header. One isolated seed-7 run
	# must match both hashes and the end-state invariants.
	var script_path := (
		_repo_root().path_join("golden").path_join("advanced_training.txt")
	)
	var run: Dictionary = _replay(script_path, "advanced_training")
	t.eq(str(run["error"]), "", "advanced_training: no ERROR events, reaches completion")
	if str(run["error"]) != "":
		return
	t.eq(
		str(run["rng"]),
		ADVANCED_RNG,
		"advanced_training: rng replay hash equals Python oracle"
	)
	t.eq(
		str(run["events"]),
		ADVANCED_EVENTS,
		"advanced_training: event-stream hash equals Python oracle"
	)
	var summary: Dictionary = run["summary"]
	t.eq(int(summary["moves"]), ADVANCED_MOVES, "advanced_training: moves 2538")
	t.eq(str(summary["phase"]), "post", "advanced_training: phase post")
	t.eq(str(summary["menu_id"]), "post", "advanced_training: menu_id post")
	var exp: Dictionary = summary["expedition"]
	var treasury: int = int(exp["treasury"])
	t.is_true(
		0 <= treasury and treasury <= 65000,
		"advanced_training: treasury in 0..65000"
	)
	t.is_true(
		(exp["found_items"] as Array).size() <= 90,
		"advanced_training: found_items <= 90"
	)
