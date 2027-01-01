# Version: 0.3.0-dev | 2027-01-01
## Figures panel: expedition treasury, quest score, day, world position and
## the party roster with each member's in-use kit humanized for display.
extends PanelContainer

var _content: VBoxContainer
var _texts: Array = []
var _built := false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_content = VBoxContainer.new()
	_content.name = "content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_content)


func bind(projection: Dictionary) -> void:
	_ensure_built()
	for child in _content.get_children():
		_content.remove_child(child)
		child.free()
	_texts = []
	var exp_v: Variant = projection.get("expedition", {})
	var exp: Dictionary = exp_v if typeof(exp_v) == TYPE_DICTIONARY else {}
	var world_v: Variant = projection.get("world", {})
	var world: Dictionary = world_v if typeof(world_v) == TYPE_DICTIONARY else {}
	_add_text("$%d" % int(exp.get("treasury", 0)), "treasury_label")
	_add_text("Score %d/100" % int(projection.get("quest_score", 0)), "score_label")
	_add_text("Day %d" % int(projection.get("clock_days", 0)), "day_label")
	var pos_text := "0,0"
	var pos_v: Variant = world.get("pos", [])
	if typeof(pos_v) == TYPE_ARRAY and (pos_v as Array).size() >= 2:
		var pos: Array = pos_v
		pos_text = "%d,%d" % [int(pos[0]), int(pos[1])]
	_add_text(pos_text, "coords_label")
	var roster_by_id: Dictionary = {}
	var roster_v: Variant = projection.get("roster", [])
	if typeof(roster_v) == TYPE_ARRAY:
		for member_v in roster_v:
			if typeof(member_v) == TYPE_DICTIONARY:
				roster_by_id[(member_v as Dictionary).get("id", null)] = member_v
	var members_v: Variant = exp.get("members", [])
	if typeof(members_v) == TYPE_ARRAY:
		for mid in members_v:
			var member_v: Variant = roster_by_id.get(mid, null)
			if typeof(member_v) != TYPE_DICTIONARY:
				continue
			var member: Dictionary = member_v
			var display_name := str(member.get("name", ""))
			if display_name == "":
				display_name = "Recruit"
			_add_text(display_name, "member_name_%s" % str(mid))
			var kit_parts: Array = []
			var in_use_v: Variant = member.get("in_use", {})
			if typeof(in_use_v) == TYPE_DICTIONARY:
				for slot in in_use_v:
					kit_parts.append(str((in_use_v as Dictionary)[slot]).replace("_", " "))
			_add_text("Kit: " + ", ".join(kit_parts), "member_kit_%s" % str(mid))


## All visible strings, in display order (for tests and accessibility).
func texts() -> Array:
	_ensure_built()
	return _texts.duplicate()


func _add_text(value: String, node_name: String) -> void:
	var label := Label.new()
	label.name = node_name
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(label)
	_texts.append(value)
