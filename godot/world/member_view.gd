# Version: 0.3.0-dev | 2027-01-01
## Member entity view: binds a member entity to a sprite/tint/glyph resolved
## through SpriteRegistry and Palette. Unknown professions, error results,
## placeholders and unloadable textures draw a tinted placeholder diamond.
## Children are built lazily so headless tests can bind without a scene tree.
extends Node2D

const WorldModel := preload("res://presentation/world_model.gd")

const STATE_NAMES := ["sleeping", "down", "unconscious", "dead", "hollowed", "mummified"]

var symbol_id: int = -1

var _built := false
var _sprite_node: Sprite2D
var _placeholder_node: Polygon2D
var _rank_label: Label
var _sprite_path: String = ""
var _tint_token: String = "parchment"
var _glyph: Variant = ""
var _placeholder: bool = true
var _texture_loaded: bool = false
var _modulate: Color = Color.WHITE


func _ready() -> void:
	_ensure_built()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_sprite_node = Sprite2D.new()
	_sprite_node.name = "Sprite"
	_sprite_node.centered = true
	add_child(_sprite_node)
	_placeholder_node = Polygon2D.new()
	_placeholder_node.name = "Placeholder"
	_placeholder_node.polygon = PackedVector2Array([
		Vector2(0, -16), Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0),
	])
	_placeholder_node.color = Color.WHITE
	_placeholder_node.visible = false
	add_child(_placeholder_node)


## Bind an entity dictionary: resolves profession or explicit symbol id and
## derives state variants from vital/status.
func bind(entity: Dictionary, registry, palette) -> void:
	_ensure_built()
	var sid := int(entity.get("symbol_id", -1))
	if sid < 0:
		sid = WorldModel.profession_symbol_id(str(entity.get("profession", "")))
	symbol_id = sid
	_apply(sid, _states_for(entity), registry, palette)


func visual() -> Dictionary:
	_ensure_built()
	return {
		"sprite": _sprite_path,
		"tint": _tint_token,
		"glyph": _glyph,
		"placeholder": _placeholder,
		"texture_loaded": _texture_loaded,
		"modulate": _modulate,
	}


## Adds a rank badge label under the view; an empty rank hides it.
func set_rank(rank: String) -> void:
	_ensure_built()
	if _rank_label == null:
		_rank_label = Label.new()
		_rank_label.name = "RankLabel"
		add_child(_rank_label)
	_rank_label.text = rank
	_rank_label.visible = rank != ""


func _states_for(entity: Dictionary) -> Array:
	var states: Array = []
	var vital := str(entity.get("vital", ""))
	if vital != "" and vital != "okay" and not states.has(vital):
		states.append(vital)
	for flag in STATE_NAMES:
		if bool(entity.get(flag, false)) and not states.has(flag):
			states.append(flag)
	var status_v: Variant = entity.get("status", null)
	if status_v is Array:
		for entry in (status_v as Array):
			var name := str(entry)
			if name != "" and not states.has(name):
				states.append(name)
	elif status_v is String and str(status_v) != "":
		var status := str(status_v)
		if not states.has(status):
			states.append(status)
	return states


func _apply(sid: int, states: Array, registry, palette) -> void:
	var is_placeholder := true
	var tint_token := "parchment"
	var glyph: Variant = sid
	var sprite_path := ""
	if registry != null:
		var result_v: Variant = registry.resolve(sid, states)
		if result_v is Dictionary and not (result_v as Dictionary).has("__err__"):
			var resolved: Dictionary = result_v
			tint_token = str(resolved.get("tint", "parchment"))
			glyph = resolved.get("glyph", sid)
			sprite_path = str(resolved.get("sprite", ""))
			is_placeholder = bool(resolved.get("placeholder", sprite_path == ""))
	var texture: Texture2D = null
	if not is_placeholder and sprite_path != "" and ResourceLoader.exists(sprite_path):
		var loaded: Variant = load(sprite_path)
		if loaded is Texture2D:
			texture = loaded
	_texture_loaded = texture != null
	_placeholder = is_placeholder or not _texture_loaded
	_sprite_path = "" if _placeholder else sprite_path
	_tint_token = tint_token
	_glyph = glyph
	var colour: Variant = palette.rgb(tint_token) if palette != null else Color.WHITE
	_modulate = colour if colour is Color else Color.WHITE
	if _sprite_node != null:
		_sprite_node.texture = texture if not _placeholder else null
		_sprite_node.visible = not _placeholder
	if _placeholder_node != null:
		_placeholder_node.visible = _placeholder
	modulate = _modulate
