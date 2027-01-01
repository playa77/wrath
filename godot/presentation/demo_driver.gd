# Version: 0.3.0-dev | 2027-01-01
## Port of the GameApp demo methods (src/cradle/platform/app.py): replays
## presentation/demo_script.json rows through the normal engine dispatch
## path with in-memory save sinks, so demo playback can never overwrite
## player save slots. Adaptive choices use the same legal public commands a
## player would issue.
class_name DemoDriver
extends RefCounted

const Errors := preload("res://sim/errors.gd")

var engine
var regs: Dictionary
var demo: Array = []
var demo_active: bool = false
var demo_sinks: Variant = null


func _init(p_engine, p_regs: Dictionary) -> void:
	engine = p_engine
	regs = p_regs


## Begin playback: stop any prior demo, install in-memory sinks, then build
## the row list from the thawed engine data (ints, not raw JSON floats).
func start_demo() -> void:
	stop_demo()
	demo_sinks = [engine.save_sink, engine.read_sink]
	var slots: Dictionary = {}
	engine.save_sink = func(slot, doc):
		slots[slot] = doc.duplicate(true)
		return "demo-slot-%s" % str(slot)
	engine.read_sink = func(slot):
		if not slots.has(slot):
			return Errors.save("demo slot %s has not been saved" % str(slot))
		var doc: Dictionary = slots[slot]
		return doc.duplicate(true)
	demo = []
	for row in engine.data["demo_script"]:
		demo.append({
			"verb": row["verb"],
			"actor": null,
			"args": (row["args"] as Dictionary).duplicate(true),
		})
	if not demo.is_empty():
		demo[0]["args"]["seed"] = int(regs["presentation/demo_script.json"]["seed"])
	demo_active = true


func stop_demo() -> void:
	if demo_sinks != null:
		engine.save_sink = demo_sinks[0]
		engine.read_sink = demo_sinks[1]
		demo_sinks = null
	demo_active = false
	demo = []


## Next adaptive or scripted command. Combat with no eligible unassigned
## living member returns menu.return instead of crashing (Python's
## StopIteration path is unreachable in shipped content).
func demo_next() -> Dictionary:
	var phase: String = str(engine.s["phase"])
	if phase == "encounter":
		return {"verb": "enc.fight", "actor": null, "args": {}}
	if phase == "combat":
		var c: Dictionary = engine.s["combat"]
		if bool(c["redo_open"]):
			return {"verb": "menu.return", "actor": null, "args": {}}
		var ids: Array = engine.s["expedition"]["members"]
		var assign: Dictionary = c["assign"]
		var mid: Variant = null
		for m in engine.s["roster"]:
			var member: Dictionary = m
			var id: Variant = member["id"]
			if ids.has(id) and member["vital"] != "dead" and not assign.has(id):
				mid = id
				break
		if mid == null:
			return {"verb": "menu.return", "actor": null, "args": {}}
		return {"verb": "cmb.thrust", "actor": ids.find(mid) + 1, "args": {}}
	if engine.s["script_ctx"] != null:
		demo = []
		return {"verb": "session.quit_to_menu", "actor": null, "args": {}}
	if not demo.is_empty():
		return demo.pop_front()
	return {"verb": "session.quit_to_menu", "actor": null, "args": {}}


## Dispatch one demo command; stops playback once the script is exhausted
## and the session has returned to boot.
func step() -> Array:
	var result: Array = engine.dispatch(demo_next())
	if demo_active and demo.is_empty() and engine.s["phase"] == "boot":
		stop_demo()
	return result


func is_active() -> bool:
	return demo_active
