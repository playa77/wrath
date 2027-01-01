# Version: 0.3.0-dev | 2027-01-01
## Field notes log panel: renders pending simulation events with composer
## §6.2 information parity (MSG templates + fmt suffix, ERROR reasons,
## COMBAT outcomes, STATE member/summary lines) and keeps the last 12 lines.
extends PanelContainer

const MAX_LINES := 12
const STATE_KEYS := ["stock", "roster", "automata", "pool", "member", "candidate", "assessment"]

var log_lines: VBoxContainer

var _scroll: ScrollContainer
var _lines: Array = []
var _built := false


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_scroll = ScrollContainer.new()
	_scroll.name = "log_scroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(140, 120)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	log_lines = VBoxContainer.new()
	log_lines.name = "log_lines"
	log_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(log_lines)


## Append rendered pending events to the log, trimming to the last 12 lines.
func append_events(events: Array, text_lookup: Callable) -> void:
	_ensure_built()
	for event_v in events:
		if typeof(event_v) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = event_v
		var kind := str(event.get("kind", ""))
		var data_v: Variant = event.get("data", {})
		var data: Dictionary = data_v if typeof(data_v) == TYPE_DICTIONARY else {}
		match kind:
			"MSG":
				_append_msg(data, text_lookup)
			"ERROR":
				_lines.append(_py_str(data.get("reason", "error")))
			"COMBAT":
				if data.has("outcome"):
					_lines.append(str(data["outcome"]).capitalize())
			"STATE":
				_append_state(data)
	_trim()
	_sync_visual()


## Current rendered lines (copy).
func lines() -> Array:
	_ensure_built()
	return _lines.duplicate()


func clear() -> void:
	_ensure_built()
	_lines.clear()
	_sync_visual()


func _append_msg(data: Dictionary, text_lookup: Callable) -> void:
	var txt_id := str(data.get("txt_id", ""))
	var value := txt_id
	if text_lookup.is_valid():
		var resolved: Variant = text_lookup.call(txt_id)
		if resolved != null:
			value = _py_str(resolved)
	var fmt_v: Variant = data.get("fmt", {})
	var fmt: Dictionary = fmt_v if typeof(fmt_v) == TYPE_DICTIONARY else {}
	if not fmt.is_empty():
		var parts: Array = []
		for key in fmt:
			parts.append("%s: %s" % [str(key), _py_str(fmt[key])])
		value += "  " + ", ".join(parts)
	_lines.append(value)


func _append_state(data: Dictionary) -> void:
	for key in STATE_KEYS:
		if not data.has(key):
			continue
		var value: Variant = data[key]
		match key:
			"stock":
				_lines.append("Stock: %d items" % _count(value))
			"roster":
				_append_roster(value)
			"automata":
				_append_automata(value)
			"pool":
				_lines.append("Found items: %d" % _count(value))
			"member":
				if typeof(value) == TYPE_DICTIONARY:
					_append_member_lines(value)
			"candidate", "assessment":
				_append_compact(str(key), value)


## Roster detail parity with Python composer.py: one "<id>: <name> /
## <profession humanized> / Post <resident_post>" row per member, so
## chr.list keeps member numbers, names, professions and posts visible.
func _append_roster(value: Variant) -> void:
	if typeof(value) != TYPE_ARRAY:
		return
	for row_v in (value as Array):
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		_lines.append("%s: %s / %s / Post %s" % [
			_py_str(row.get("id", "")),
			str(row.get("name", "")),
			str(row.get("profession", "")).replace("_", " "),
			_py_str(row.get("resident_post", "")),
		])


## STATE roster events also carry the expedition automata roster; render one
## compact row per automaton so ids and names stay visible.
func _append_automata(value: Variant) -> void:
	if typeof(value) != TYPE_ARRAY:
		return
	for row_v in (value as Array):
		if typeof(row_v) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = row_v
		_lines.append("%s: %s / automaton" % [
			_py_str(row.get("id", "")),
			str(row.get("name", "")),
		])


func _append_member_lines(member: Dictionary) -> void:
	var display_name := str(member.get("name", ""))
	if display_name == "":
		display_name = "Recruit"
	_lines.append(display_name)
	_lines.append(str(member.get("profession", "")).replace("_", " "))
	_lines.append("HP %d/%d MP %d/%d" % [
		int(member.get("hp_cur", 0)),
		int(member.get("hp_max", 0)),
		int(member.get("mp_cur", 0)),
		int(member.get("mp_max", 0)),
	])
	_lines.append("Level %d %s  XP %d  Credit $%d" % [
		int(member.get("level", 1)),
		str(member.get("vital", "okay")),
		int(member.get("xp", 0)),
		int(member.get("credit", 0)),
	])
	var attrs_v: Variant = member.get("attrs", {})
	var attr_parts: Array = []
	if typeof(attrs_v) == TYPE_DICTIONARY:
		for k in attrs_v:
			attr_parts.append("%s:%s" % [str(k), _py_str((attrs_v as Dictionary)[k])])
	_lines.append(", ".join(attr_parts))
	var skills_v: Variant = member.get("skills", {})
	var skill_parts: Array = []
	if typeof(skills_v) == TYPE_DICTIONARY:
		for k in skills_v:
			skill_parts.append("%s %s%%" % [
				str(k).replace("_", " "),
				_py_str((skills_v as Dictionary)[k]),
			])
	_lines.append("Skills: " + ", ".join(skill_parts))
	var items_v: Variant = member.get("items", [])
	var kit_parts: Array = []
	if typeof(items_v) == TYPE_ARRAY:
		for item_v in items_v:
			if typeof(item_v) == TYPE_DICTIONARY:
				kit_parts.append(str((item_v as Dictionary).get("item_id", "")).replace("_", " "))
			else:
				kit_parts.append(str(item_v).replace("_", " "))
	_lines.append("Kit: " + ", ".join(kit_parts))
	var feat_parts: Array = []
	var feats_v: Variant = member.get("feats", [])
	if typeof(feats_v) == TYPE_ARRAY:
		for f in feats_v:
			feat_parts.append(_py_str(f))
	var rites_v: Variant = member.get("rites", [])
	if typeof(rites_v) == TYPE_ARRAY:
		for r in rites_v:
			feat_parts.append(_py_str(r))
	_lines.append("Feats: " + ", ".join(feat_parts))


func _append_compact(kind: String, value: Variant) -> void:
	var label := "Candidate" if kind == "candidate" else "Assessment"
	if typeof(value) == TYPE_DICTIONARY:
		var d: Dictionary = value
		var display_name := str(d.get("name", ""))
		var prof := str(d.get("profession", "")).replace("_", " ")
		if display_name == "" and prof != "":
			# Production recruit candidates are member dicts with a blank name
			# until the name form is accepted; mirror the member fallback.
			display_name = "Recruit"
		if display_name != "":
			if prof != "":
				_lines.append("%s: %s / %s" % [label, display_name, prof])
			else:
				_lines.append("%s: %s" % [label, display_name])
		elif _is_assessment_row(d):
			_lines.append("%s: %s" % [label, _compact_row(d)])
		else:
			_lines.append("%s: %s" % [label, "Recruit"])
	elif typeof(value) == TYPE_ARRAY:
		var parts: Array = []
		for row_v in value:
			var part := ""
			if typeof(row_v) == TYPE_DICTIONARY:
				part = _compact_row(row_v)
			else:
				part = _compact_scalar(row_v)
			if part != "":
				parts.append(part)
		_lines.append("%s: %s" % [label, ", ".join(parts)])
	else:
		_lines.append("%s: %s" % [label, _compact_scalar(value)])


func _is_assessment_row(row: Dictionary) -> bool:
	return row.has("tier") or row.has("hp_band")


## One compact row: name (or "name / profession"), assessment fields, id, or
## scalar-only key/value pairs. Never dumps nested containers into the log.
func _compact_row(row: Dictionary) -> String:
	var row_name := str(row.get("name", ""))
	if row_name != "":
		var prof := str(row.get("profession", "")).replace("_", " ")
		if prof != "":
			return "%s / %s" % [row_name, prof]
		return row_name
	if _is_assessment_row(row):
		var bits: Array = []
		if row.has("id"):
			bits.append(_compact_scalar(row["id"]))
		if row.has("tier"):
			bits.append(_compact_scalar(row["tier"]))
		if row.has("hp_band"):
			bits.append("(%s)" % _compact_scalar(row["hp_band"]))
		if not bits.is_empty():
			return " ".join(bits)
	if row.has("id"):
		return _compact_scalar(row["id"])
	var inner: Array = []
	for k in row:
		var v: Variant = row[k]
		if typeof(v) == TYPE_DICTIONARY or typeof(v) == TYPE_ARRAY:
			continue
		inner.append("%s %s" % [str(k), _compact_scalar(v)])
	return " ".join(inner)


## Scalar rendering for compact lines; containers render empty rather than a
## raw Godot dict/array dump.
static func _compact_scalar(value: Variant) -> String:
	if typeof(value) == TYPE_DICTIONARY or typeof(value) == TYPE_ARRAY:
		return ""
	return _py_str(value)


func _trim() -> void:
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)


func _sync_visual() -> void:
	for child in log_lines.get_children():
		log_lines.remove_child(child)
		child.free()
	for i in _lines.size():
		var label := Label.new()
		label.name = "line_%d" % i
		label.text = str(_lines[i])
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		log_lines.add_child(label)


static func _count(value: Variant) -> int:
	if typeof(value) == TYPE_ARRAY:
		return (value as Array).size()
	if typeof(value) == TYPE_DICTIONARY:
		return (value as Dictionary).size()
	return 0


## CPython str() for scalars used in event fmt entries and summaries.
static func _py_str(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "None"
		TYPE_BOOL:
			return "True" if value else "False"
		_:
			return str(value)
