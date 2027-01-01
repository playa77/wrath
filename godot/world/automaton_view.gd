# Version: 0.3.0-dev | 2027-01-01
## Automaton entity view: binds an explicit symbol id and state list to a
## sprite/tint/glyph resolution, falling back to a tinted placeholder diamond
## for unknown symbols or missing textures.
extends Node2D

var symbol_id: int = -1

var _built := false
var _sprite_node: Sprite2D
var _placeholder_node: Polygon2D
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


## Bind an automaton symbol id and state list.
func bind(p_symbol_id: int, states: Array, registry, palette) -> void:
	_ensure_built()
	symbol_id = p_symbol_id
	_apply(p_symbol_id, states, registry, palette)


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
