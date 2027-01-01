# Version: 0.3.0-dev | 2027-01-01
## Member entity view: binds a member entity to a sprite/tint/glyph resolved
## through SpriteRegistry and Palette. Unknown professions, error results,
## placeholders and unloadable textures draw a tinted placeholder diamond.
## Children are built lazily so headless tests can bind without a scene tree.
extends "res://world/entity_view.gd"

const WorldModel := preload("res://presentation/world_model.gd")

const STATE_NAMES := ["sleeping", "down", "unconscious", "dead", "hollowed", "mummified"]


## Bind an entity dictionary: resolves profession or explicit symbol id and
## derives state variants from vital/status.
func bind(entity: Dictionary, registry, palette) -> void:
	_ensure_built()
	var sid := int(entity.get("symbol_id", -1))
	if sid < 0:
		sid = WorldModel.profession_symbol_id(str(entity.get("profession", "")))
	symbol_id = sid
	_apply(sid, _states_for(entity, STATE_NAMES), registry, palette)
