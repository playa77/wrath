# Version: 0.3.0-dev | 2027-01-01
## Semantic color-token lookup (port of src/cradle/ui/colors.py): tokens from
## text/color_tokens.json; unknown tokens return the ContentError record.
extends RefCounted

const Errors := preload("res://sim/errors.gd")

var tokens: Dictionary = {}


func _init(regs: Dictionary) -> void:
	for row in regs["text/color_tokens.json"]["rows"]:
		tokens[str(row["id"])] = row["rgb"]


func has(token: String) -> bool:
	return tokens.has(token)


func bytes(token: String) -> Variant:
	if not tokens.has(token):
		return Errors.content("color_tokens.json", token, "unknown token")
	var rgb: Array = tokens[token]
	return [int(rgb[0]), int(rgb[1]), int(rgb[2])]


func rgb(token: String) -> Variant:
	var got: Variant = bytes(token)
	if typeof(got) == TYPE_DICTIONARY and (got as Dictionary).has("__err__"):
		return got
	var rgb_bytes: Array = got
	return Color(float(rgb_bytes[0]) / 255.0, float(rgb_bytes[1]) / 255.0, float(rgb_bytes[2]) / 255.0)
