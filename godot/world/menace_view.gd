# Version: 0.3.0-dev | 2027-01-01
## Menace entity view: resolves entity["symbol_id"] with state variants from
## vital/flags (dead/sleeping/hollowed/mummified) and status. Falls back to a
## tinted placeholder diamond for unknown symbols or missing textures.
extends "res://world/entity_view.gd"

const STATE_FLAGS := ["dead", "sleeping", "hollowed", "mummified"]


## Bind a menace entity dictionary.
func bind(entity: Dictionary, registry, palette) -> void:
	_ensure_built()
	var sid := int(entity.get("symbol_id", -1))
	symbol_id = sid
	_apply(sid, _states_for(entity, STATE_FLAGS), registry, palette)
