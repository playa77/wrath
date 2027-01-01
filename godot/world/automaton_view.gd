# Version: 0.3.0-dev | 2027-01-01
## Automaton entity view: binds an explicit symbol id and state list to a
## sprite/tint/glyph resolution, falling back to a tinted placeholder diamond
## for unknown symbols or missing textures.
extends "res://world/entity_view.gd"


## Bind an automaton symbol id and state list.
func bind(p_symbol_id: int, states: Array, registry, palette) -> void:
	_ensure_built()
	symbol_id = p_symbol_id
	_apply(p_symbol_id, states, registry, palette)
