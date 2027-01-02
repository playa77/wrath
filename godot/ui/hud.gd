# Version: 0.3.0-dev | 2027-01-01
## HUD scene (Plan 2 T13): full-rect Control composing the isometric world,
## member cards, field notes, figures, combat view, menu panel and the
## special panels (outfitter, save slots, utilities, config, debrief).
## Children are built lazily so headless tests do not rely on _ready().
## Services (Config/Saves) are injected; no autoload identifiers are used.
extends Control

signal command_emitted(cmd: Dictionary)
signal window_scale_changed(scale: int)

const UiStyle := preload("res://ui/ui_style.gd")
const SpriteRegistry := preload("res://presentation/sprite_registry.gd")
const IsometricWorldScene := preload("res://world/isometric_world.tscn")
const MemberCardScene := preload("res://ui/member_card.tscn")
const FieldNotesScene := preload("res://ui/field_notes.tscn")
const FiguresPanelScene := preload("res://ui/figures_panel.tscn")
const MenuPanelScene := preload("res://ui/menu_panel.tscn")
const OutfitterPanelScene := preload("res://ui/outfitter_panel.tscn")
const DebriefViewScene := preload("res://ui/debrief_view.tscn")
const CombatViewScene := preload("res://ui/combat_view.tscn")
const SaveSlotsPanelScene := preload("res://ui/save_slots_panel.tscn")
const UtilitiesPanelScene := preload("res://ui/utilities_panel.tscn")
const ConfigPanelScene := preload("res://ui/config_panel.tscn")

const TEXT_FILES := ["text/strings.json", "text/dialogue.json", "text/runtime.json"]

var regs: Dictionary = {}
var palette = null
var sprite_registry = null
var config_service = null
var saves_service = null

var _built := false
var _world: Node2D
var _ui_root: Control
var _member_panel: PanelContainer
var _member_cards: VBoxContainer
var _field_notes
var _figures_panel
var _menu_panel
var _outfitter_panel
var _debrief_view
var _combat_view
var _save_slots_panel
var _utilities_panel
var _config_panel
var _special_panels: Dictionary = {}
var _texts: Dictionary = {}
var _texts_built := false
var _active_panel := "menu"
var _ending_kind := ""


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	# Camera2D drives the viewport's default canvas transform, so the world
	# stays directly under Hud to follow the camera. The HUD panels live in a
	# separate CanvasLayer (which ignores the viewport canvas transform) above
	# the world and its Overlay SectorLabel layer (1), otherwise the camera
	# shifts/zooms the panels off-screen during play.
	_world = IsometricWorldScene.instantiate()
	_world.name = "World"
	add_child(_world)

	var ui_layer := CanvasLayer.new()
	ui_layer.name = "UiLayer"
	ui_layer.layer = 2
	add_child(ui_layer)
	_ui_root = Control.new()
	_ui_root.name = "UiRoot"
	_ui_root.anchor_left = 0.0
	_ui_root.anchor_top = 0.0
	_ui_root.anchor_right = 1.0
	_ui_root.anchor_bottom = 1.0
	_ui_root.offset_left = 0.0
	_ui_root.offset_top = 0.0
	_ui_root.offset_right = 0.0
	_ui_root.offset_bottom = 0.0
	ui_layer.add_child(_ui_root)

	_member_panel = PanelContainer.new()
	_member_panel.name = "MemberPanel"
	_place(_member_panel, 0.0, 0.0, 0.0, 0.0, 8.0, 8.0, 268.0, 520.0)
	_ui_root.add_child(_member_panel)
	var member_scroll := ScrollContainer.new()
	member_scroll.name = "MemberScroll"
	member_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	member_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	member_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_member_panel.add_child(member_scroll)
	_member_cards = VBoxContainer.new()
	_member_cards.name = "MemberCards"
	_member_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	member_scroll.add_child(_member_cards)

	_field_notes = FieldNotesScene.instantiate()
	_field_notes.name = "FieldNotes"
	_place(_field_notes, 0.0, 1.0, 0.0, 1.0, 8.0, -224.0, 420.0, -8.0)
	_ui_root.add_child(_field_notes)

	_figures_panel = FiguresPanelScene.instantiate()
	_figures_panel.name = "FiguresPanel"
	_place(_figures_panel, 1.0, 0.0, 1.0, 0.0, -300.0, 8.0, -8.0, 230.0)
	_ui_root.add_child(_figures_panel)

	_combat_view = CombatViewScene.instantiate()
	_combat_view.name = "CombatView"
	_place(_combat_view, 1.0, 0.0, 1.0, 0.0, -320.0, 238.0, -8.0, 470.0)
	_ui_root.add_child(_combat_view)

	_menu_panel = MenuPanelScene.instantiate()
	_menu_panel.name = "MenuPanel"
	_place(_menu_panel, 1.0, 1.0, 1.0, 1.0, -380.0, -300.0, -8.0, -8.0)
	_ui_root.add_child(_menu_panel)

	_outfitter_panel = OutfitterPanelScene.instantiate()
	_outfitter_panel.name = "OutfitterPanel"
	_place(_outfitter_panel, 1.0, 0.0, 1.0, 0.0, -420.0, 160.0, -8.0, 470.0)
	_ui_root.add_child(_outfitter_panel)

	_debrief_view = DebriefViewScene.instantiate()
	_debrief_view.name = "DebriefView"
	_place(_debrief_view, 0.25, 0.12, 0.75, 0.88, 0.0, 0.0, 0.0, 0.0)
	_ui_root.add_child(_debrief_view)

	_save_slots_panel = SaveSlotsPanelScene.instantiate()
	_save_slots_panel.name = "SaveSlotsPanel"
	_place(_save_slots_panel, 0.3, 0.2, 0.95, 0.8, 0.0, 0.0, 0.0, 0.0)
	_ui_root.add_child(_save_slots_panel)

	_utilities_panel = UtilitiesPanelScene.instantiate()
	_utilities_panel.name = "UtilitiesPanel"
	_place(_utilities_panel, 0.35, 0.25, 0.9, 0.75, 0.0, 0.0, 0.0, 0.0)
	_ui_root.add_child(_utilities_panel)

	_config_panel = ConfigPanelScene.instantiate()
	_config_panel.name = "ConfigPanel"
	_place(_config_panel, 0.3, 0.15, 0.85, 0.85, 0.0, 0.0, 0.0, 0.0)
	_ui_root.add_child(_config_panel)

	_special_panels = {
		"combat": _combat_view,
		"outfitter": _outfitter_panel,
		"save_slots": _save_slots_panel,
		"utilities": _utilities_panel,
		"config": _config_panel,
		"debrief": _debrief_view,
	}
	for key in _special_panels:
		(_special_panels[key] as CanvasItem).visible = false

	_menu_panel.command_emitted.connect(_on_child_command)
	_save_slots_panel.command_emitted.connect(_on_child_command)
	_utilities_panel.command_emitted.connect(_on_child_command)
	_config_panel.command_emitted.connect(_on_child_command)
	_config_panel.window_scale_changed.connect(_on_child_window_scale)


## Inject registries, palette and optional Config/Saves services, then build
## the outfitter name table and apply the shared UI theme to the HUD root.
@warning_ignore("shadowed_variable")
func setup(regs: Dictionary, palette, config_service = null, saves_service = null) -> void:
	_ensure_built()
	self.regs = regs
	self.palette = palette
	self.config_service = config_service
	self.saves_service = saves_service
	sprite_registry = SpriteRegistry.new(self.regs)
	_build_texts()
	_outfitter_panel.configure(self.regs)
	UiStyle.apply(self, self.palette)
	# Panels are now under UiRoot instead of directly under Hud, so share the
	# built theme with the container for inheritance to reach the panels.
	if _ui_root != null:
		_ui_root.theme = self.theme


## Render one frame: world, member cards, notes, figures, combat events,
## menu panel, active special panel bind and active panel precedence.
func apply(
	projection: Dictionary,
	events: Array,
	menu_controller,
	model: Dictionary,
	stock_rows: Dictionary = {}
) -> void:
	_ensure_built()
	if sprite_registry == null and regs.has("presentation/symbols.json"):
		sprite_registry = SpriteRegistry.new(regs)
	if not _texts_built:
		_build_texts()
	_world.apply(model, sprite_registry, palette)
	_render_member_cards(projection)
	_field_notes.append_events(events, _text_lookup())
	_figures_panel.bind(projection)
	_combat_view.bind(projection)
	_combat_view.apply_combat_events(events)
	_menu_panel.bind(menu_controller, palette)
	_track_ending(projection, events)
	var active := _resolve_active_panel(projection, menu_controller)
	if active == "outfitter":
		_outfitter_panel.bind(projection, stock_rows, _outfitter_page(menu_controller))
	elif active == "save_slots":
		if saves_service != null:
			_save_slots_panel.bind(saves_service.slot_summaries(), menu_controller)
	elif active == "config":
		if config_service != null:
			_config_panel.bind(config_service, menu_controller)
	elif active == "utilities":
		_utilities_panel.bind(menu_controller)
	elif active == "debrief":
		_debrief_view.bind(projection)
		_debrief_view.show_ending(_ending_kind)
	_set_active_panel(active)


## Forward a semantic input token to the menu controller; returns the
## resulting command dict or null without dispatching or rendering.
func handle_token(token: Variant, menu_controller) -> Variant:
	if menu_controller == null:
		return null
	return menu_controller.handle_token(token)


## Forward a semantic input token to the menu panel's explicit selection
## navigation. Returns true when the panel consumed it (direction/enter on a
## menu option); false leaves the token to the menu controller.
func handle_navigation(token: Variant) -> bool:
	_ensure_built()
	if _menu_panel == null:
		return false
	return bool(_menu_panel.handle_navigation(token))


func world_view() -> Node2D:
	_ensure_built()
	return _world


func member_card_count() -> int:
	_ensure_built()
	return _member_cards.get_child_count()


func menu_panel():
	_ensure_built()
	return _menu_panel


func active_panel_name() -> String:
	_ensure_built()
	return _active_panel


func field_notes_lines() -> Array:
	_ensure_built()
	return _field_notes.lines()


func _build_texts() -> void:
	_texts = {}
	_texts_built = true
	for path in TEXT_FILES:
		var doc_v: Variant = regs.get(path, null)
		if typeof(doc_v) != TYPE_DICTIONARY:
			continue
		var rows_v: Variant = (doc_v as Dictionary).get("rows", [])
		if typeof(rows_v) != TYPE_ARRAY:
			continue
		for row_v in (rows_v as Array):
			if typeof(row_v) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = row_v
			if row.has("id"):
				var ident := str(row["id"])
				_texts[ident] = str(row.get("text", ident))


func _text_lookup() -> Callable:
	return func(ident: String) -> String:
		return str(_texts.get(ident, ident))


func _render_member_cards(projection: Dictionary) -> void:
	for child in _member_cards.get_children():
		_member_cards.remove_child(child)
		child.free()
	var exp_v: Variant = projection.get("expedition", {})
	var exp: Dictionary = exp_v if typeof(exp_v) == TYPE_DICTIONARY else {}
	var members_v: Variant = exp.get("members", [])
	var member_ids: Array = members_v if typeof(members_v) == TYPE_ARRAY else []
	var roster_by_id: Dictionary = {}
	var roster_v: Variant = projection.get("roster", [])
	if typeof(roster_v) == TYPE_ARRAY:
		for member_v in (roster_v as Array):
			if typeof(member_v) != TYPE_DICTIONARY:
				continue
			var member_row: Dictionary = member_v
			if member_row.has("id"):
				roster_by_id[member_row["id"]] = member_row
				roster_by_id[str(member_row["id"])] = member_row
	for mid in member_ids:
		var found: Variant = roster_by_id.get(mid, roster_by_id.get(str(mid), null))
		var member: Dictionary = found if typeof(found) == TYPE_DICTIONARY else {"id": mid}
		var card = MemberCardScene.instantiate()
		_member_cards.add_child(card)
		card.bind(member, palette)


func _track_ending(projection: Dictionary, events: Array) -> void:
	var phase := str(projection.get("phase", ""))
	if phase == "boot" or int(projection.get("tick", 0)) == 0:
		_ending_kind = ""
	for event_v in events:
		if typeof(event_v) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = event_v
		if str(event.get("kind", "")) != "ENDING":
			continue
		var data_v: Variant = event.get("data", {})
		var kind := ""
		if typeof(data_v) == TYPE_DICTIONARY:
			kind = str((data_v as Dictionary).get("kind", ""))
		_ending_kind = kind if kind != "" else "ending"


func _resolve_active_panel(projection: Dictionary, menu_controller) -> String:
	var phase := str(projection.get("phase", ""))
	if phase == "encounter" or phase == "combat":
		return "combat"
	var ident := _menu_ident(menu_controller)
	if ident == "outfitter":
		return "outfitter"
	if ident == "save_slots":
		return "save_slots"
	if ident == "utilities" or ident == "erase_confirm":
		return "utilities"
	if ident == "config":
		return "config"
	if _ending_kind != "":
		return "debrief"
	return "menu"


func _set_active_panel(active: String) -> void:
	_active_panel = active
	for key in _special_panels:
		var panel: CanvasItem = _special_panels[key]
		if panel != null:
			panel.visible = key == active


func _menu_ident(menu_controller) -> String:
	if menu_controller == null:
		return ""
	var ident_v: Variant = menu_controller.ident
	return str(ident_v) if ident_v != null else ""


func _outfitter_page(menu_controller) -> int:
	if menu_controller == null:
		return 0
	var ctx_v: Variant = menu_controller.ctx
	if typeof(ctx_v) != TYPE_DICTIONARY:
		return 0
	return int((ctx_v as Dictionary).get("page", 0))


func _place(
	control: Control,
	left_anchor: float,
	top_anchor: float,
	right_anchor: float,
	bottom_anchor: float,
	left: float,
	top: float,
	right: float,
	bottom: float
) -> void:
	control.anchor_left = left_anchor
	control.anchor_top = top_anchor
	control.anchor_right = right_anchor
	control.anchor_bottom = bottom_anchor
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


func _on_child_command(cmd: Dictionary) -> void:
	command_emitted.emit(cmd)


func _on_child_window_scale(scale: int) -> void:
	window_scale_changed.emit(scale)
