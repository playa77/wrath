# Version: 0.3.0-dev | 2027-01-01
## Combat view (Plan 2 T9): three rank columns, tactic labels, foe lines
## with the Python K/S/U/D vital markers, and COMBAT outcome lines. Inherits
## the HUD-root theme; no ui_style dependency.
extends PanelContainer

const RANKS := ["front", "middle", "back"]
const STATUS_MARKERS := {
	"dead": "K",
	"sleeping": "S",
	"unconscious": "U",
	"down": "D",
}

var outcomes: Array = []
var _columns: Dictionary = {"front": [], "middle": [], "back": []}
var _foe_texts: Array = []
var _built := false
var _column_labels: Dictionary = {}
var _foe_label: Label
var _outcomes_box: VBoxContainer


## Exact Python composer markup map for foe/member vitals.
static func status_marker(vital: String) -> String:
	if STATUS_MARKERS.has(vital):
		return str(STATUS_MARKERS[vital])
	return ""


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var layout := VBoxContainer.new()
	layout.name = "Layout"
	add_child(layout)
	var columns_row := HBoxContainer.new()
	columns_row.name = "RankColumns"
	layout.add_child(columns_row)
	for rank in RANKS:
		var column := VBoxContainer.new()
		column.name = "%sColumn" % str(rank).capitalize()
		columns_row.add_child(column)
		var header := Label.new()
		header.text = str(rank).capitalize()
		column.add_child(header)
		var content := Label.new()
		content.name = "%sList" % str(rank).capitalize()
		column.add_child(content)
		_column_labels[rank] = content
	_foe_label = Label.new()
	_foe_label.name = "Foes"
	layout.add_child(_foe_label)
	_outcomes_box = VBoxContainer.new()
	_outcomes_box.name = "Outcomes"
	layout.add_child(_outcomes_box)


func bind(projection: Dictionary) -> void:
	_ensure_built()
	var columns: Dictionary = {}
	for rank in RANKS:
		columns[rank] = []
	var exp_v: Variant = projection.get("expedition", {})
	var exp: Dictionary = exp_v if typeof(exp_v) == TYPE_DICTIONARY else {}
	var ranks_v: Variant = exp.get("ranks", {})
	var ranks: Dictionary = ranks_v if typeof(ranks_v) == TYPE_DICTIONARY else {}
	var combat_v: Variant = projection.get("combat", null)
	var combat: Dictionary = (
		combat_v if typeof(combat_v) == TYPE_DICTIONARY else {}
	)
	var assign_v: Variant = combat.get("assign", {})
	var assign: Dictionary = (
		assign_v if typeof(assign_v) == TYPE_DICTIONARY else {}
	)
	var roster_by_id: Dictionary = {}
	var roster_v: Variant = projection.get("roster", [])
	if typeof(roster_v) == TYPE_ARRAY:
		for member_v in (roster_v as Array):
			if typeof(member_v) == TYPE_DICTIONARY and (member_v as Dictionary).has("id"):
				var row: Dictionary = member_v
				roster_by_id[row["id"]] = row
				roster_by_id[str(row["id"])] = row
	var members_v: Variant = exp.get("members", [])
	var member_ids: Array = (
		members_v if typeof(members_v) == TYPE_ARRAY else []
	)
	for mid in member_ids:
		var rank := "middle"
		if ranks.has(mid):
			rank = str(ranks[mid])
		elif ranks.has(str(mid)):
			rank = str(ranks[str(mid)])
		if not columns.has(rank):
			rank = "middle"
		var member_v: Variant = roster_by_id.get(mid, roster_by_id.get(str(mid), null))
		var member: Dictionary = (
			member_v if typeof(member_v) == TYPE_DICTIONARY else {}
		)
		var member_name := str(member.get("name", str(mid)))
		var label := member_name
		var entry_v: Variant = assign.get(mid, assign.get(str(mid), null))
		if typeof(entry_v) == TYPE_DICTIONARY and (entry_v as Dictionary).has("tactic"):
			label = "%s [%s]" % [
				member_name, str((entry_v as Dictionary)["tactic"])
			]
		(columns[rank] as Array).append(label)
	_columns = columns
	var foe_lines: Array = []
	var foes_v: Variant = combat.get("foes", [])
	if typeof(foes_v) == TYPE_ARRAY:
		for foe_v in (foes_v as Array):
			if typeof(foe_v) != TYPE_DICTIONARY:
				continue
			var foe: Dictionary = foe_v
			var status := status_marker(str(foe.get("vital", "")))
			foe_lines.append(
				"%s: %s %s HP %d" % [
					_display_num(foe.get("rank", 0)),
					str(foe.get("name", "")),
					status,
					int(foe.get("hp_cur", 0)),
				]
			)
	_foe_texts = foe_lines
	_rebuild_display()


func rank_columns() -> Dictionary:
	return {
		"front": (_columns["front"] as Array).duplicate(),
		"middle": (_columns["middle"] as Array).duplicate(),
		"back": (_columns["back"] as Array).duplicate(),
	}


func foe_texts() -> Array:
	return _foe_texts.duplicate()


## Append capitalized COMBAT outcome events ("Victory", "Fled", ...) for display.
func apply_combat_events(events: Array) -> void:
	_ensure_built()
	for event_v in events:
		if typeof(event_v) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = event_v
		if str(event.get("kind", "")) != "COMBAT":
			continue
		var data_v: Variant = event.get("data", {})
		if typeof(data_v) != TYPE_DICTIONARY:
			continue
		var data: Dictionary = data_v
		if data.has("outcome"):
			outcomes.append(str(data["outcome"]).capitalize())
	_rebuild_display()


func outcome_texts() -> Array:
	return outcomes.duplicate()


static func _display_num(value: Variant) -> String:
	if typeof(value) in [TYPE_INT, TYPE_FLOAT] and float(value) == floor(float(value)):
		return str(int(value))
	return str(value)


func _rebuild_display() -> void:
	for rank in RANKS:
		var label_v: Variant = _column_labels.get(rank, null)
		if label_v is Label:
			(label_v as Label).text = _join_lines(_columns.get(rank, []))
	_foe_label.text = _join_lines(_foe_texts)
	for child in _outcomes_box.get_children():
		_outcomes_box.remove_child(child)
		child.free()
	for outcome in outcomes:
		var label := Label.new()
		label.text = str(outcome)
		_outcomes_box.add_child(label)


static func _join_lines(values: Variant) -> String:
	if typeof(values) != TYPE_ARRAY:
		return ""
	var lines := PackedStringArray()
	for value in (values as Array):
		lines.append(str(value))
	return "\n".join(lines)
