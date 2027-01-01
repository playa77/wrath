# Version: 0.3.0-dev | 2027-01-01
## Member card panel: name, profession, HP/MP, level/vital/XP/credit and a
## six-area body diagram tinted by severity token. Children are built lazily
## so headless tests can instantiate the scene without _ready().
extends PanelContainer

const UiStyle := preload("res://ui/ui_style.gd")

const AREA_NAMES := ["head", "torso", "arm_l", "arm_r", "leg_l", "leg_r"]
const SEVERITY_TOKENS := {
	"ok": "ok",
	"injured": "warn",
	"broken": "bad",
	"gone": "gore",
}

var name_label: Label
var prof_label: Label
var hp_label: Label
var mp_label: Label
var level_label: Label
var body_head: ColorRect
var body_torso: ColorRect
var body_arm_l: ColorRect
var body_arm_r: ColorRect
var body_leg_l: ColorRect
var body_leg_r: ColorRect

var _built := false
var _body_states: Dictionary = {}
var _area_controls: Dictionary = {}


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var content := VBoxContainer.new()
	content.name = "content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(content)
	name_label = _make_label(content, "name_label")
	prof_label = _make_label(content, "prof_label")
	hp_label = _make_label(content, "hp_label")
	mp_label = _make_label(content, "mp_label")
	level_label = _make_label(content, "level_label")
	var body_box := VBoxContainer.new()
	body_box.name = "body_diagram"
	content.add_child(body_box)
	var head_row := HBoxContainer.new()
	head_row.name = "head_row"
	head_row.alignment = BoxContainer.ALIGNMENT_CENTER
	body_box.add_child(head_row)
	body_head = _make_area(head_row, "body_head")
	var torso_row := HBoxContainer.new()
	torso_row.name = "torso_row"
	torso_row.alignment = BoxContainer.ALIGNMENT_CENTER
	body_box.add_child(torso_row)
	body_arm_l = _make_area(torso_row, "body_arm_l")
	body_torso = _make_area(torso_row, "body_torso")
	body_arm_r = _make_area(torso_row, "body_arm_r")
	var legs_row := HBoxContainer.new()
	legs_row.name = "legs_row"
	legs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	body_box.add_child(legs_row)
	body_leg_l = _make_area(legs_row, "body_leg_l")
	body_leg_r = _make_area(legs_row, "body_leg_r")
	_area_controls = {
		"head": body_head,
		"torso": body_torso,
		"arm_l": body_arm_l,
		"arm_r": body_arm_r,
		"leg_l": body_leg_l,
		"leg_r": body_leg_r,
	}


## Bind a member dictionary and palette: refresh labels and body diagram.
func bind(member: Dictionary, palette) -> void:
	_ensure_built()
	if palette != null:
		UiStyle.apply(self, palette)
	var display_name := str(member.get("name", ""))
	if display_name == "":
		display_name = "Recruit"
	name_label.text = display_name
	prof_label.text = str(member.get("profession", "")).replace("_", " ")
	hp_label.text = "HP %d/%d" % [int(member.get("hp_cur", 0)), int(member.get("hp_max", 0))]
	mp_label.text = "MP %d/%d" % [int(member.get("mp_cur", 0)), int(member.get("mp_max", 0))]
	level_label.text = "L%d %s  XP %d  Credit $%d" % [
		int(member.get("level", 1)),
		str(member.get("vital", "okay")),
		int(member.get("xp", 0)),
		int(member.get("credit", 0)),
	]
	var body_v: Variant = member.get("body", {})
	var body: Dictionary = body_v if typeof(body_v) == TYPE_DICTIONARY else {}
	_body_states = {}
	for area in AREA_NAMES:
		var sev := "ok"
		var entry_v: Variant = body.get(area, {})
		if typeof(entry_v) == TYPE_DICTIONARY:
			sev = str((entry_v as Dictionary).get("sev", "ok"))
		_body_states[area] = sev
		var token := severity_token(sev)
		var ctrl: ColorRect = _area_controls[area]
		ctrl.set_meta("area_state", sev)
		ctrl.set_meta("tint_token", token)
		if palette != null:
			var colour = palette.rgb(token)
			if colour is Color:
				ctrl.color = colour


## Area name → severity string ("ok", "injured", "broken", "gone").
func body_states() -> Dictionary:
	_ensure_built()
	return _body_states.duplicate()


## Severity name → palette token used to tint a body area.
static func severity_token(severity: String) -> String:
	return str(SEVERITY_TOKENS.get(severity, "ok"))


func _make_label(parent: Control, node_name: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


func _make_area(parent: Control, node_name: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = node_name
	rect.custom_minimum_size = Vector2(18, 18)
	parent.add_child(rect)
	return rect
