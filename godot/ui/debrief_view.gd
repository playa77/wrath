# Version: 0.3.0-dev | 2027-01-01
## Debrief view (Plan 2 T9): quest score, milestone, infamy, ending title
## and per-member level/XP summaries. Inherits the HUD-root theme; no
## ui_style dependency.
extends PanelContainer

var _projection: Dictionary = {}
var _ending_kind: String = ""
var _lines: Array = []
var _built := false
var _box: VBoxContainer


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_box = VBoxContainer.new()
	_box.name = "Content"
	add_child(_box)


func bind(projection: Dictionary) -> void:
	_ensure_built()
	_projection = projection
	_rebuild()


## Store the ending kind; its capitalized title is shown when set.
func show_ending(kind: String) -> void:
	_ending_kind = kind
	_ensure_built()
	_rebuild()


func texts() -> Array:
	return _lines.duplicate()


func _rebuild() -> void:
	_lines = []
	if not _projection.is_empty():
		_lines.append(
			"Score %d/100" % int(_projection.get("quest_score", 0))
		)
		_lines.append(
			"Milestone %d" % int(_projection.get("milestone", 0))
		)
		var exp_v: Variant = _projection.get("expedition", {})
		var infamy := 0
		if typeof(exp_v) == TYPE_DICTIONARY:
			infamy = int((exp_v as Dictionary).get("infamy", 0))
		_lines.append("Infamy %d" % infamy)
		if _ending_kind != "":
			_lines.append(_ending_kind.capitalize())
		var roster_v: Variant = _projection.get("roster", [])
		if typeof(roster_v) == TYPE_ARRAY:
			for member_v in (roster_v as Array):
				if typeof(member_v) != TYPE_DICTIONARY:
					continue
				var m: Dictionary = member_v
				_lines.append(
					"%s L%d XP %d" % [
						str(m.get("name", "")),
						int(m.get("level", 1)),
						int(m.get("xp", 0)),
					]
				)
	elif _ending_kind != "":
		_lines.append(_ending_kind.capitalize())
	for child in _box.get_children():
		_box.remove_child(child)
		child.free()
	for line in _lines:
		var label := Label.new()
		label.text = str(line)
		_box.add_child(label)
