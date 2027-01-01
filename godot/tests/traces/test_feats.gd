# Version: 0.2.0 | 2026-12-31
## Feats director tests (Task 22): port of src/cradle/engine/feats.py
## router and effect table, plus live T20/T21 integration contracts.
## Covers: director metadata/options menus (post/trail/combat), Suture
## healing/MP/spent_mp/infirmary reset, trail.perform forwarding, can_perform
## rejections through dispatch with rollback, MP exhaustion, combat feat tactic
## options/can_perform, Thermal Lancet damage/body-area oracle, learned
## Incendiary Loads + Nerve-Hardening fields, Field Assessment approximation,
## Mesmeric Charm avoiding combat, and counter_passive/put_field(slow) through
## a caster round.
##
## Reachability / runtime-locked branches (implemented line-for-line, not
## reachable through shipped level-1 production verbs today):
## - Higher-level learned feats cannot be reached in the current journey:
##   level-1 xp_needed is 594-1021 and no site/funicular/training loop exists
##   until T23/T25/T27 (test_all_feats advanced_training replay locks T27).
##   Thus feats 2-4, 6-12, 14-21, 23-25, 27-51, 56 and the 44/54/58 branches
##   stay runtime-locked; feats 44/54/58/57 are also gated by feat_matrix
##   levels 8-15 or site rites (57/58 appear only in sites/scripts).
## - feat 57 site09 + scripts.climax (T24 lock) and DLG-084; feat 54 recall
##   menu/arrive; feat 58 boon; feat 43 fled; feat 48 automaton; feat 49
##   counter-talisman; feat 51 awaken; feat 27 sleep; feat 28/29-32/41-50
##   Mesmeric fields: all runtime-locked until advanced journey T27/T23/T24.
## - No starter knows a combat-domain feat with a target-rank branch other
##   than Thermal Lancet 1 (5); Thermal Sweep/Vitriol/Assault branches are
##   locked with the higher levels. Field merge edges (dread stacking, surge
##   cancelling slow) are locked with their feats; put_field append/loads/
##   hardening/pugilist/slow forms are covered through dispatched rounds.
## - Body.can_act arm_r broken/gone rejection inside can_perform is not
##   reachable through the current seed-7 routes (a living member with a
##   disabled right arm; the Body library tests cover the gate); dead members
##   are rejected earlier by Support.member(living=True) in get_member.
## - The caster round fixture uses the documented internal handler convention
##   e.call_director("encounters", "begin_set", {"foes": [34]}) from production
##   post.leave state (T20/T21 precedent) because the seed-7 province pool has
##   no caster set; all subsequent mutations flow through dispatched verbs.
## - Python's bool == int quirk is not reproduced by the engine lookup/member
##   gates (engine equality convention); malformed args never raise GDScript
##   runtime errors and roll back like Python's bad_args catches.
extends "res://tests/harness/base_test.gd"

const Feats := preload("res://sim/directors/feats.gd")
const Journey := preload("res://tests/harness/journey.gd")
const Paths := preload("res://platform/paths.gd")
const PyJson := preload("res://sim/py_json.gd")


func _home(tag: String) -> String:
	var rel := "user://tmp-t22-%s-%d-%d" % [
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
func _do(
	j, verb: String, args: Dictionary = {}, note: String = "", actor = null
) -> Array:
	var res: Array = j.do(verb, args, actor, true)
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


## Seed-7 encounter route: post.leave, then alternating S/N with leave after
## each post arrival (13th move triggers the trail encounter; T21 precedent).
func _trigger_encounter(j, note: String = "encounter") -> void:
	var e = j.e
	_do(j, "post.leave", {}, note + " leave")
	for _i in range(100):
		if e.s["phase"] == "post":
			_do(j, "post.leave", {}, note + " leave again")
		var d := "N" if int(e.s["world"]["pos"][1]) > 24 else "S"
		_do(j, "trail.move", {"dir": d}, note + " move " + d)
		if e.s["phase"] == "encounter":
			return


func _expect_error(
	j, verb: String, args: Dictionary, expected_reason: String,
	note: String, actor = null
) -> void:
	var before_state := _snapshot(j.e.s)
	var before_rng := PyJson.dumps(j.e.rng.log)
	var res: Array = j.do(verb, args, actor, true)
	t.eq(res.size(), 1, note + ": one ERROR event")
	if res.size() > 0:
		t.eq(res[0]["kind"], "ERROR", note + ": ERROR kind")
		if res[0]["kind"] == "ERROR":
			t.eq(res[0]["data"]["verb"], verb, note + ": dispatch verb stamped")
			t.eq(res[0]["data"]["reason"], expected_reason, note + ": reason")
			t.eq(res[0]["tick"], j.e.s["tick"], note + ": pre-failure tick")
	t.eq(_snapshot(j.e.s), before_state, note + ": state rolled back")
	t.eq(PyJson.dumps(j.e.rng.log), before_rng, note + ": rng rolled back")


func _snapshot(v) -> String:
	return PyJson.dumps(v)


func _is_err(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("__err__")


func _err_reason(v) -> String:
	if not _is_err(v):
		return ""
	return str((v as Dictionary).get("reason", ""))


func _ev(res: Array, index: int = 0) -> Dictionary:
	if res.size() > index and typeof(res[index]) == TYPE_DICTIONARY:
		return res[index]
	return {}


func _pairs(res: Array) -> Array:
	var out: Array = []
	for ev in res:
		out.append([ev["kind"], ev["data"]])
	return out


func _rng_draws_since(e, start: int) -> Array:
	var out: Array = []
	for i in range(start, e.rng.log.size()):
		var row: Dictionary = e.rng.log[i]
		out.append([row["dist"], row["result"]])
	return out


func _member(e, mid: int) -> Dictionary:
	for row in e.s["roster"]:
		if row["id"] == mid:
			return row
	return {}


# --- metadata, options menus, default member ---------------------------------


func test_director_metadata_and_options_menus() -> void:
	var pair := _fresh("options")
	var j = pair[0]
	var home: String = pair[1]
	t.eq(Feats.DIRECTOR_NAME, "feats", "director name")
	_muster(j)
	var e = j.e
	var log0: int = e.rng.log.size()
	var res := _do(j, "post.use_feat", {"member": 2}, "post options member 2")
	t.eq(
		_pairs(res),
		[["MENU", {
			"menu_id": "perform_feats",
			"ctx": {"member": 2},
			"slots": [{
				"key": "1",
				"label": "Suture 1 (1 MP)",
				"verb": "post.use_feat",
				"args": {"member": 2, "feat": 1},
			}],
		}]],
		"post options menu oracle",
	)
	if res.size() > 0:
		var slots: Array = ((res[0]["data"] as Dictionary).get("slots", []) as Array)
		if slots.size() > 0:
			var slot: Dictionary = slots[0]
			t.eq(slot.keys(), ["key", "label", "verb", "args"], "slot key order")
			t.eq(
				(slot["args"] as Dictionary).keys(), ["member", "feat"],
				"post args key order",
			)
	t.eq(_rng_draws_since(e, log0), [], "options draws nothing")
	# Missing member defaults to the first expedition member (1), who knows
	# only combat feat 5: no post/everywhere offering -> no_feats error.
	_expect_error(
		j, "post.use_feat", {}, "can learn no new feats at this time",
		"default member no_feats",
	)
	Paths.remove_tree(home)


# --- post suture, MP bookkeeping, infirmary reset ----------------------------


func test_post_use_feat_suture_and_infirmary() -> void:
	var pair := _fresh("suture")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var m2: Dictionary = e.s["roster"][1]
	t.eq(m2["mp_cur"], 10, "starter member 2 mp")
	t.eq(m2["mp_max"], 10, "starter member 2 mp_max")
	t.eq(m2["spent_mp"], false, "starter spent_mp false")
	var log0: int = e.rng.log.size()
	var res := _do(
		j, "post.use_feat", {"member": 2, "feat": 1, "target": 1},
		"suture member 2 target 1",
	)
	t.eq(_pairs(res), [["STATE", {"healed": 1}]], "suture event oracle")
	if res.size() > 0:
		t.eq(
			(res[0]["data"] as Dictionary).keys(), ["healed"],
			"healed STATE key order",
		)
	t.eq(m2["mp_cur"], 9, "feat 1 costs 1 MP")
	t.eq(m2["spent_mp"], true, "spent_mp set true")
	t.eq(e.rng.log.size(), log0 + 1, "suture draws 1d9 once")
	var last: Dictionary = e.rng.log[e.rng.log.size() - 1]
	t.eq(last["dist"], "1d9", "suture dice sides")
	t.eq(last["result"], 6, "seed-7 suture 1d9 result 6")
	t.eq(last["caller"], "post.use_feat", "suture draw caller")
	t.eq(last["tick"], e.s["tick"], "suture draw tick")
	t.eq(_member(e, 1)["hp_cur"], 10, "target 1 full hp stays capped")
	var log1: int = e.rng.log.size()
	res = _do(j, "post.infirmary", {}, "infirmary after suture")
	t.eq(_pairs(res), [["STATE", {"rested": true}]], "infirmary event")
	t.eq(m2["spent_mp"], false, "infirmary clears spent_mp")
	t.eq(m2["mp_cur"], 10, "infirmary restores MP")
	t.eq(e.s["clock_days"], 7, "infirmary advances 7 days")
	t.eq(
		e.rng.log.size(), log1,
		"level-1 mp_max is already the ceiling: no mp_growth draw",
	)
	Paths.remove_tree(home)


# --- trail.perform forwarding and trail/domain rejections --------------------


func test_trail_perform_forwarding_and_rejections() -> void:
	var pair := _fresh("trailfeat")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "leave to trail")
	var e = j.e
	t.eq(e.s["phase"], "trail", "phase trail")
	var log0: int = e.rng.log.size()
	var res := _do(
		j, "trail.perform", {"member": 2}, "trail perform options",
	)
	t.eq(
		_pairs(res),
		[["MENU", {
			"menu_id": "perform_feats",
			"ctx": {"member": 2},
			"slots": [{
				"key": "1",
				"label": "Suture 1 (1 MP)",
				"verb": "trail.perform",
				"args": {"member": 2, "feat": 1},
			}],
		}]],
		"trail options menu oracle",
	)
	t.eq(_rng_draws_since(e, log0), [], "trail options draws nothing")
	res = _do(
		j, "trail.perform", {"member": 2, "feat": 1},
		"trail perform suture default target",
	)
	t.eq(_pairs(res), [["STATE", {"healed": 2}]], "trail suture heals self")
	t.eq(_member(e, 2)["mp_cur"], 9, "trail suture costs 1 MP")
	t.eq(_member(e, 2)["spent_mp"], true, "trail suture sets spent_mp")
	var last: Dictionary = e.rng.log[e.rng.log.size() - 1]
	t.eq([last["dist"], last["result"]], ["1d9", 6], "trail suture draw")
	t.eq(last["caller"], "trail.perform", "trail suture caller")
	var before_state := _snapshot(e.s)
	_expect_error(
		j, "trail.perform", {"member": 1, "feat": 5}, "Wrong feat domain.",
		"trail combat feat wrong domain",
	)
	t.eq(_snapshot(e.s), before_state, "wrong domain rollback snapshot")
	_expect_error(
		j, "trail.perform", {"member": 2, "feat": 999},
		"Unknown feats identity: 999", "trail unknown feat",
	)
	Paths.remove_tree(home)


# --- can_perform rejections, type safety, MP exhaustion ----------------------


func test_can_perform_rejections_and_mp_exhaustion() -> void:
	var pair := _fresh("reject")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": 999},
		"Unknown feats identity: 999", "unknown feat",
	)
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": 5},
		"Feat is not known.", "known lookup but not known by member",
	)
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": 53},
		"Feat is not known.", "vacant feat row",
	)
	_expect_error(
		j, "post.use_feat", {"member": 1, "feat": 5},
		"Wrong feat domain.", "combat feat in post",
	)
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": []},
		"Unknown feats identity: []", "list feat type-safe lookup",
	)
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": "1"},
		"Unknown feats identity: 1", "string feat type-safe lookup",
	)
	_expect_error(
		j, "post.use_feat", {"member": "2", "feat": 1},
		"Unknown member.", "string member rejected",
	)
	_expect_error(
		j, "post.use_feat", {"member": true, "feat": 1},
		"Unknown member.", "bool member rejected (engine equality convention)",
	)
	# Target resolution happens after MP deduction; dispatch rolls everything
	# back (state + RNG) on the error record.
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": 1, "target": 999},
		"Unknown member.", "unknown target after mp deduction",
	)
	t.eq(_member(e, 2)["mp_cur"], 10, "failed cast restored mp_cur")
	t.eq(_member(e, 2)["spent_mp"], false, "failed cast restored spent_mp")
	# Drain member 2's 10 MP one Suture at a time, then reject insufficient MP.
	for i in 10:
		_do(
			j, "post.use_feat", {"member": 2, "feat": 1, "target": 2},
			"suture drain %d" % (i + 1),
		)
	t.eq(_member(e, 2)["mp_cur"], 0, "ten casts drain mp_cur to 0")
	t.eq(_member(e, 2)["spent_mp"], true, "spent_mp remains true")
	t.eq(e.rng.log.size(), 43 + 10, "ten casts draw ten 1d9")
	_expect_error(
		j, "post.use_feat", {"member": 2, "feat": 1, "target": 2},
		"Insufficient MP.", "mp exhausted",
	)
	Paths.remove_tree(home)


# --- combat feat tactic options/can_perform ---------------------------------


func test_combat_feat_tactic_options_and_validation() -> void:
	var pair := _fresh("tactic")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j, "tactic encounter")
	var e = j.e
	_do(j, "enc.fight", {}, "tactic fight")
	var log0: int = e.rng.log.size()
	var res := _do(j, "cmb.feat", {}, "cmb.feat options", 1)
	t.eq(
		_pairs(res),
		[["MENU", {
			"menu_id": "perform_feats",
			"ctx": {"member": 1},
			"slots": [{
				"key": "1",
				"label": "Thermal Lancet 1 (1 MP)",
				"verb": "cmb.feat",
				"args": {"feat_id": 5},
			}],
		}]],
		"combat options menu oracle",
	)
	if res.size() > 0:
		var slots: Array = ((res[0]["data"] as Dictionary).get("slots", []) as Array)
		if slots.size() > 0:
			var slot: Dictionary = slots[0]
			t.eq(slot.keys(), ["key", "label", "verb", "args"], "cmb slot keys")
			t.eq(
				(slot["args"] as Dictionary).keys(), ["feat_id"],
				"cmb args key order",
			)
	t.eq(e.s["combat"]["assign"], {}, "options does not assign")
	t.eq(e.s["combat"]["redo_open"], false, "options leaves redo closed")
	t.eq(_rng_draws_since(e, log0), [], "combat options draws nothing")
	_expect_error(
		j, "cmb.feat", {"feat_id": 999}, "Unknown feats identity: 999",
		"combat unknown feat", 1,
	)
	_expect_error(
		j, "cmb.feat", {"feat_id": 5}, "Feat is not known.",
		"combat feat not known by member 2", 2,
	)
	# Member 2 knows Suture 1 (everywhere), legal in combat; assignment stores
	# tactic, feat_id and feat (assigned in that key order) and opens tactic
	# menu for the next unassigned member (1).
	res = _do(j, "cmb.feat", {"feat_id": 1}, "rowan combat feat assign", 2)
	t.eq(
		_pairs(res),
		[
			["STATE", {"assigned": 2, "tactic": "feat"}],
			["MENU", {"menu_id": "tactic", "ctx": {"member": 1}, "slots": []}],
		],
		"combat feat assign events oracle",
	)
	t.eq(
		e.s["combat"]["assign"][2],
		{"tactic": "feat", "feat_id": 1, "feat": 1},
		"assign entry oracle",
	)
	t.eq(
		e.s["combat"]["assign"][2].keys(), ["tactic", "feat_id", "feat"],
		"assign entry key order",
	)
	Paths.remove_tree(home)


# --- Thermal Lancet round oracle --------------------------------------------


func test_combat_thermal_lancet_round_oracle() -> void:
	var pair := _fresh("lancet")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j, "lancet encounter")
	var e = j.e
	_do(j, "enc.fight", {}, "lancet fight")
	_do(j, "cmb.feat", {"feat_id": 5, "target_rank": 1}, "lancet cast", 1)
	for actor in range(2, 7):
		_do(j, "cmb.parry", {}, "parry %d" % actor, actor)
	t.eq(e.s["combat"]["redo_open"], true, "lancet column ready")
	var log0: int = e.rng.log.size()
	var res := _do(j, "menu.return", {}, "lancet round execute")
	t.eq(
		_pairs(res),
		[
			["STATE", {"performed": 5}],
			["COMBAT", {"foe": 5, "target": 3, "damage": 1}],
			["COMBAT", {"foe": 6, "target": 1, "damage": 4}],
			["MSG", {"txt_id": "menace", "fmt": {}}],
			["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
		],
		"lancet round events oracle",
	)
	t.eq(
		_rng_draws_since(e, log0),
		[
			["1d10", 10], ["d100", 88], ["pick(6)", 3], ["d100", 37],
			["pick(6)", 5], ["d100", 50], ["pick(6)", 5], ["d100", 45],
			["pick(6)", 0], ["d100", 60], ["pick(6)", 2], ["d100", 22],
			["1d8", 2], ["d100", 64], ["pick(6)", 0], ["d100", 28],
			["1d8", 5], ["d100", 17],
		],
		"lancet round draw order oracle",
	)
	t.eq(_member(e, 1)["mp_cur"], 6, "member 1 paid 1 MP (7 -> 6)")
	t.eq(_member(e, 1)["spent_mp"], true, "member 1 spent_mp true")
	t.eq(_member(e, 2)["mp_cur"], 10, "member 2 untouched")
	t.eq(_member(e, 2)["spent_mp"], false, "member 2 spent_mp false")
	var foe1: Dictionary = e.s["combat"]["foes"][0]
	t.eq(foe1["hp_cur"], 10, "lancet 1d10=10 damage foe 1 hp 10")
	t.eq(foe1["vital"], "okay", "foe 1 vital okay")
	t.eq(
		foe1["body"]["leg_r"],
		{"sev": "gone", "dmg_taken": 10},
		"lancet area d100=88 -> leg_r gone",
	)
	t.eq(foe1["body"]["leg_r"].keys(), ["sev", "dmg_taken"], "area key order")
	t.eq(e.s["combat"]["foes"][1]["hp_cur"], 20, "foe 2 untouched")
	t.eq(_member(e, 1)["hp_cur"], 6, "member 1 took 4 from foe 6")
	t.eq(_member(e, 3)["hp_cur"], 5, "member 3 took 1 from foe 5")
	t.eq(e.s["combat"]["round"], 2, "round incremented")
	t.eq(e.s["combat"]["assign"], {}, "assign cleared")
	t.eq(e.s["combat"]["redo_open"], false, "redo closed")
	t.eq(e.s["phase"], "encounter", "phase encounter")
	Paths.remove_tree(home)


# --- learned level-1 fields + Field Assessment round ------------------------


func test_combat_learned_fields_and_assessment_round() -> void:
	var pair := _fresh("fields")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var res := _do(
		j, "credit.withdraw", {"member": 2, "amount": 1000},
		"withdraw member 2",
	)
	t.eq(_pairs(res), [["STATE", {"treasury": 1000}]], "withdraw event")
	res = _do(
		j, "credit.withdraw", {"member": 3, "amount": 1000},
		"withdraw member 3",
	)
	t.eq(_pairs(res), [["STATE", {"treasury": 2000}]], "second withdraw")
	res = _do(
		j, "adv.learn_feat", {"member": 2, "feat_id": 22},
		"learn nerve hardening 1",
	)
	t.eq(_pairs(res), [["STATE", {"learned": 22}]], "learn 22 event")
	res = _do(
		j, "adv.learn_feat", {"member": 3, "feat_id": 13},
		"learn incendiary loads",
	)
	t.eq(_pairs(res), [["STATE", {"learned": 13}]], "learn 13 event")
	t.eq(_member(e, 2)["feats"], [1, 22], "member 2 feats updated")
	t.eq(_member(e, 3)["feats"], [5, 13], "member 3 feats updated")
	t.eq(_member(e, 2)["slots_left"], 2, "member 2 slots 2")
	t.eq(_member(e, 3)["slots_left"], 2, "member 3 slots 2")
	t.eq(e.s["expedition"]["treasury"], 1685, "learning costs 315 total")
	_trigger_encounter(j, "fields encounter")
	_do(j, "enc.fight", {}, "fields fight")
	# Combat options list both known legal feats in m.feats order.
	res = _do(j, "cmb.feat", {}, "combat options learned member 2", 2)
	t.eq(
		_pairs(res),
		[["MENU", {
			"menu_id": "perform_feats",
			"ctx": {"member": 2},
			"slots": [
				{
					"key": "1",
					"label": "Suture 1 (1 MP)",
					"verb": "cmb.feat",
					"args": {"feat_id": 1},
				},
				{
					"key": "2",
					"label": "Nerve-Hardening 1 (1 MP)",
					"verb": "cmb.feat",
					"args": {"feat_id": 22},
				},
			],
		}]],
		"combat options learned feats oracle",
	)
	_do(j, "cmb.parry", {}, "parry 1", 1)
	_do(j, "cmb.feat", {"feat_id": 22}, "hardening 1", 2)
	_do(j, "cmb.feat", {"feat_id": 13}, "incendiary loads", 3)
	_do(j, "cmb.feat", {"feat_id": 52}, "field assessment", 4)
	_do(j, "cmb.parry", {}, "parry 5", 5)
	_do(j, "cmb.feat", {"feat_id": 55}, "pugilist trance 1", 6)
	t.eq(e.s["combat"]["redo_open"], true, "fields column ready")
	var log0: int = e.rng.log.size()
	res = _do(j, "menu.return", {}, "fields round execute")
	t.eq(
		_pairs(res),
		[
			["STATE", {"performed": 22}],
			["STATE", {"performed": 13}],
			["STATE", {"assessment": [
				{"id": 1, "tier": "L", "hp_band": 20},
				{"id": 2, "tier": "L", "hp_band": 20},
				{"id": 3, "tier": "L", "hp_band": 20},
				{"id": 4, "tier": "L", "hp_band": 20},
				{"id": 5, "tier": "L", "hp_band": 20},
				{"id": 6, "tier": "L", "hp_band": 20},
			]}],
			["STATE", {"performed": 55}],
			["COMBAT", {"foe": 3, "target": 3, "damage": 1}],
			["COMBAT", {"foe": 4, "target": 1, "damage": 2}],
			["MSG", {"txt_id": "menace", "fmt": {}}],
			["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
		],
		"fields + assessment round events oracle",
	)
	t.eq(
		_rng_draws_since(e, log0),
		[
			["chance(15)", 0], ["chance(15)", 0], ["chance(15)", 0],
			["chance(15)", 0], ["chance(15)", 0], ["chance(15)", 0],
			["pick(6)", 5], ["d100", 45], ["pick(6)", 0], ["d100", 60],
			["pick(6)", 2], ["d100", 22], ["1d8", 2], ["d100", 64],
			["pick(6)", 0], ["d100", 28], ["1d8", 5], ["d100", 17],
			["pick(6)", 5], ["d100", 32], ["pick(6)", 3], ["d100", 51],
		],
		"fields + assessment draw order oracle",
	)
	t.eq(
		e.s["combat"]["fields"],
		[
			{
				"feat": 22, "family": "hardening", "value": 1,
				"side": "allies", "member": null,
			},
			{
				"feat": 13, "family": "loads_acc", "value": 50,
				"side": "allies", "member": 3,
			},
			{
				"feat": 13, "family": "loads_value", "value": 15,
				"side": "allies", "member": 3,
			},
			{
				"feat": 55, "family": "pugilist_acc", "value": 80,
				"side": "allies", "member": 6,
			},
			{
				"feat": 55, "family": "pugilist_damage", "value": 8,
				"side": "allies", "member": 6,
			},
			{
				"feat": 55, "family": "pugilist_defense", "value": 30,
				"side": "allies", "member": 6,
			},
		],
		"field append order and values oracle",
	)
	var fields: Array = e.s["combat"]["fields"]
	if fields.size() > 0:
		t.eq(
			(fields[0] as Dictionary).keys(),
			["feat", "family", "value", "side", "member"],
			"field row key order",
		)
	var expected_mp := [
		[1, 7, false], [2, 9, true], [3, 9, true],
		[4, 7, true], [5, 6, false], [6, 7, true],
	]
	for i in 6:
		var m: Dictionary = e.s["roster"][i]
		t.eq(
			[m["id"], m["mp_cur"], m["spent_mp"]], expected_mp[i],
			"round mp/spent member %d" % (i + 1),
		)
	# Second round: repeating feat 13 hits the existing-field update branch
	# (feat replaced, value kept at max) without duplicating field rows.
	_do(j, "enc.fight", {}, "fields round 2 fight")
	_do(j, "cmb.parry", {}, "round2 parry 1", 1)
	_do(j, "cmb.parry", {}, "round2 parry 2", 2)
	_do(j, "cmb.feat", {"feat_id": 13}, "round2 incendiary loads", 3)
	_do(j, "cmb.parry", {}, "round2 parry 4", 4)
	_do(j, "cmb.parry", {}, "round2 parry 5", 5)
	_do(j, "cmb.parry", {}, "round2 parry 6", 6)
	_do(j, "menu.return", {}, "fields round 2 execute")
	var fields2: Array = e.s["combat"]["fields"]
	t.eq(fields2.size(), 6, "put_field update keeps six fields")
	if fields2.size() > 2:
		t.eq(
			fields2[1],
			{
				"feat": 13, "family": "loads_acc", "value": 50,
				"side": "allies", "member": 3,
			},
			"put_field update keeps loads_acc row",
		)
		t.eq(
			fields2[2],
			{
				"feat": 13, "family": "loads_value", "value": 15,
				"side": "allies", "member": 3,
			},
			"put_field update keeps loads_value row",
		)
	t.eq(_member(e, 3)["mp_cur"], 8, "second cast costs another MP")
	Paths.remove_tree(home)


# --- can_perform optional phase override (pure read-only handler) -----------


func test_can_perform_optional_phase_override_read_only() -> void:
	var pair := _fresh("phase")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	var e = j.e
	var before_state := _snapshot(e.s)
	var before_rng := PyJson.dumps(e.rng.log)
	var feats = Feats.new()
	var ok: Variant = feats.can_perform(
		e, {"member": 1, "feat": 5, "phase": "combat"}
	)
	t.is_true(
		typeof(ok) == TYPE_DICTIONARY and not (ok as Dictionary).has("__err__"),
		"phase combat override allows member 1 feat 5",
	)
	if typeof(ok) == TYPE_DICTIONARY:
		t.eq((ok as Dictionary).get("id", -1), 5, "returns feat row")
	var enc: Variant = feats.can_perform(
		e, {"member": 1, "feat": 5, "phase": "encounter"}
	)
	t.is_true(
		typeof(enc) == TYPE_DICTIONARY and not (enc as Dictionary).has("__err__"),
		"encounter maps to combat domain",
	)
	var bad: Variant = feats.can_perform(
		e, {"member": 1, "feat": 5, "phase": "post"}
	)
	t.eq(
		_err_reason(bad), "runtime_wrong_feat_domain",
		"phase post override rejects domain",
	)
	var bad_trail: Variant = feats.can_perform(
		e, {"member": 1, "feat": 5, "phase": "trail"}
	)
	t.eq(
		_err_reason(bad_trail), "runtime_wrong_feat_domain",
		"trail maps to field domain",
	)
	t.eq(_snapshot(e.s), before_state, "phase override test mutates nothing")
	t.eq(PyJson.dumps(e.rng.log), before_rng, "phase override test draws nothing")
	Paths.remove_tree(home)


# --- Mesmeric Charm avoids combat (cross-director aftermath) ----------------


func test_combat_mesmeric_charm_avoids_combat_round() -> void:
	var pair := _fresh("charm")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_trigger_encounter(j, "charm encounter")
	var e = j.e
	_do(j, "enc.fight", {}, "charm fight")
	_do(j, "cmb.parry", {}, "parry 1", 1)
	_do(j, "cmb.parry", {}, "parry 2", 2)
	_do(j, "cmb.parry", {}, "parry 3", 3)
	_do(j, "cmb.parry", {}, "parry 4", 4)
	_do(j, "cmb.feat", {"feat_id": 26}, "mesmeric charm", 5)
	_do(j, "cmb.parry", {}, "parry 6", 6)
	t.eq(e.s["combat"]["redo_open"], true, "charm column ready")
	var log0: int = e.rng.log.size()
	var res := _do(j, "menu.return", {}, "charm round execute")
	t.eq(
		_pairs(res),
		[
			["COMBAT", {"outcome": "avoided"}],
			["MENU", {"menu_id": "trail", "ctx": {}, "slots": []}],
		],
		"charm avoids combat event oracle",
	)
	t.eq(_rng_draws_since(e, log0), [], "charm round draws nothing")
	t.eq(e.s["phase"], "trail", "phase trail after avoided")
	t.eq(e.s["menu_id"], "trail", "menu_id trail")
	t.is_null(e.s["combat"], "combat cleared")
	t.eq(_member(e, 5)["mp_cur"], 4, "member 5 paid 2 MP (6 -> 4)")
	t.eq(_member(e, 5)["spent_mp"], true, "member 5 spent_mp true")
	for i in [1, 2, 3, 4, 6]:
		t.eq(_member(e, i)["mp_cur"], _member(e, i)["mp_max"], "mp untouched %d" % i)
		t.eq(_member(e, i)["spent_mp"], false, "spent false %d" % i)
	t.eq(_member(e, 1)["hp_cur"], 10, "no foe attacks: member 1 hp 10")
	Paths.remove_tree(home)


# --- counter_passive + put_field(slow) via live caster round ----------------


func test_counter_passive_and_slow_field_via_caster_round() -> void:
	var pair := _fresh("caster")
	var j = pair[0]
	var home: String = pair[1]
	_muster(j)
	_do(j, "post.leave", {}, "caster leave")
	var e = j.e
	# Documented internal fixture (T20/T21 precedent): seed-7 province pool has
	# no caster set; the encounter is installed from production post.leave state
	# and every subsequent mutation runs through dispatched verbs.
	var begin: Variant = e.call_director(
		"encounters", "begin_set", {"foes": [34]},
	)
	t.is_true(typeof(begin) == TYPE_ARRAY, "caster begin_set events")
	_do(j, "enc.fight", {}, "caster fight")
	_do(j, "cmb.parry", {}, "caster parry 1", 1)
	_do(j, "cmb.parry", {}, "caster parry 2", 2)
	_do(j, "cmb.parry", {}, "caster parry 3", 3)
	_do(j, "cmb.parry", {}, "caster parry 4", 4)
	_do(j, "cmb.parry", {}, "caster parry 5", 5)
	_do(j, "cmb.feat", {"feat_id": 55}, "pugilist trance 1", 6)
	t.eq(e.s["combat"]["redo_open"], true, "caster column ready")
	t.eq(e.s["combat"]["fields"], [], "no fields before the round")
	var log0: int = e.rng.log.size()
	var res := _do(j, "menu.return", {}, "caster round execute")
	t.eq(
		_pairs(res),
		[
			["STATE", {"performed": 55}],
			["COMBAT", {"cast": 28, "foe": 1, "target": 6}],
			["MSG", {"txt_id": "menace", "fmt": {}}],
			["MENU", {"menu_id": "encounter", "ctx": {}, "slots": []}],
		],
		"caster round events oracle",
	)
	t.eq(
		_rng_draws_since(e, log0),
		[
			["pick(6)", 5], ["chance(50)", 1],
			["chance(0)", 0], ["pick(2)", 1],
		],
		"caster round draw order oracle",
	)
	# counter_passive removed the first passive allies field (pugilist_acc);
	# put_field appended the slow field for target 6 (family slow, 15).
	t.eq(
		e.s["combat"]["fields"],
		[
			{
				"feat": 55, "family": "pugilist_damage", "value": 8,
				"side": "allies", "member": 6,
			},
			{
				"feat": 55, "family": "pugilist_defense", "value": 30,
				"side": "allies", "member": 6,
			},
			{
				"feat": 28, "family": "slow", "value": 15,
				"side": "allies", "member": 6,
			},
		],
		"counter_passive + slow field oracle",
	)
	var fields: Array = e.s["combat"]["fields"]
	if fields.size() > 2:
		t.eq(
			(fields[2] as Dictionary).keys(),
			["feat", "family", "value", "side", "member"],
			"slow field key order",
		)
	t.eq(_member(e, 6)["mp_cur"], 7, "member 6 paid 3 MP (10 -> 7)")
	t.eq(_member(e, 6)["spent_mp"], true, "member 6 spent_mp true")
	t.eq(e.s["combat"]["round"], 2, "round incremented")
	t.eq(e.s["phase"], "encounter", "phase encounter")
	t.eq(e.s["combat"]["foes"][0]["hp_cur"], 40, "enclave mesmerist unhurt")
	Paths.remove_tree(home)
