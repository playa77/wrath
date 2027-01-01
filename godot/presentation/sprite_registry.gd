# Version: 0.3.0-dev | 2027-01-01
## Presentation-only symbol resolution (spec §6.1): extends symbols.json rows
## with sprite/tint columns and state variants with tint swaps. The sim never
## reads this file. Mirrors src/cradle/ui/symbolmap.py state ordering.
extends RefCounted

const Errors := preload("res://sim/errors.gd")

var rows: Dictionary = {}


func _init(regs: Dictionary) -> void:
	for row in regs["presentation/symbols.json"]["rows"]:
		rows[int(row["id"])] = row


func row(symbol_id: int) -> Variant:
	if not rows.has(symbol_id):
		return Errors.content("symbols.json", symbol_id, "unknown symbol")
	return rows[symbol_id]


func resolve(symbol_id: int, states: Array = []) -> Dictionary:
	if symbol_id < 256:
		return {
			"id": symbol_id, "name": "", "sprite": "", "tint": "parchment",
			"fg": "parchment", "bg": "ink", "glyph": symbol_id, "placeholder": true,
		}
	var found: Variant = row(symbol_id)
	if typeof(found) == TYPE_DICTIONARY and (found as Dictionary).has("__err__"):
		return found
	var source: Dictionary = found
	var glyph: Variant = source["glyph"]
	var fg: String = str(source["fg"])
	var bg: String = str(source.get("bg", "ink"))
	var sprite: String = str(source.get("sprite", ""))
	var tint: String = str(source.get("tint", fg))
	var sorted_states: Array = states.duplicate()
	sorted_states.sort()
	for state in sorted_states:
		var variant: Variant = (source.get("states", {}) as Dictionary).get(str(state), {})
		if typeof(variant) != TYPE_DICTIONARY:
			continue
		glyph = variant.get("glyph", glyph)
		fg = str(variant.get("fg", fg))
		bg = str(variant.get("bg", bg))
		sprite = str(variant.get("sprite", sprite))
		tint = str(variant.get("tint", tint))
	return {
		"id": symbol_id, "name": str(source.get("name", "")),
		"sprite": sprite, "tint": tint, "fg": fg, "bg": bg,
		"glyph": glyph, "placeholder": sprite == "",
	}


const ITEM_FAMILY_ICONS := {
	"shield": "res://assets/kenney/items/genericItem_color_010.png",
	"armor": "res://assets/kenney/items/genericItem_color_011.png",
	"weapon": "res://assets/kenney/items/genericItem_color_012.png",
	"fire": "res://assets/kenney/items/genericItem_color_013.png",
	"tonic": "res://assets/kenney/items/genericItem_color_014.png",
	"folio": "res://assets/kenney/items/genericItem_color_015.png",
	"valuable": "res://assets/kenney/items/genericItem_color_016.png",
}
const ITEM_OTHER_ICON := "res://assets/kenney/items/genericItem_color_017.png"
const TIER_TINTS := ["hide", "trail", "ok", "brass", "sun_gold", "rare"]
const PROFESSION_SYMBOL_IDS := {
	"white_hunter": 256, "pugilist": 257, "expedition_doctor": 258,
	"scout": 259, "cat_burglar": 260, "antiquarian_mesmerist": 261,
}


func item_sprite(_registry_name: String, family: String, tier: int) -> Dictionary:
	var t: int = tier % TIER_TINTS.size()
	if t < 0:
		t += TIER_TINTS.size()
	return {
		"sprite": str(ITEM_FAMILY_ICONS.get(family, ITEM_OTHER_ICON)),
		"tint": TIER_TINTS[t],
	}


func profession_sprite(profession: String, strain_kind: String) -> Dictionary:
	var sid: int = int(PROFESSION_SYMBOL_IDS.get(profession, 256))
	var base: Dictionary = resolve(sid, [])
	var sprite: String = str(base["sprite"]) if typeof(base) == TYPE_DICTIONARY else ""
	var tint: String = str(base.get("tint", "parchment")) if typeof(base) == TYPE_DICTIONARY else "parchment"
	if strain_kind == "strange":
		return {"sprite": sprite, "tint": "rare", "scale": 1.1}
	return {"sprite": sprite, "tint": tint, "scale": 1.0}
