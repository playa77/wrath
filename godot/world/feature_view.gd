# Version: 0.3.0-dev | 2027-01-01
## World feature entity view (spec §6.1): renders a post/rest-house/site/
## return or site door/panel/trap by resolving its explicit symbol id through
## SpriteRegistry and Palette. Unknown symbols or missing textures fall back
## to a tinted placeholder diamond like the other entity views.
extends "res://world/entity_view.gd"


## Bind a feature symbol id and optional state list.
func bind(p_symbol_id: int, states: Array, registry, palette) -> void:
	_ensure_built()
	symbol_id = p_symbol_id
	_apply(p_symbol_id, states, registry, palette)
