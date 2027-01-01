# Version: 0.3.0-dev | 2027-01-01
## Shared UI theme builder: palette tokens mapped to a Godot Theme using the
## vendored Kenney Future font when imported, ink panels, ui_frame borders
## and sun_gold focus frames. Pure Resources; no scene tree side effects.
extends RefCounted

const FONT_PATH := "res://assets/kenney/fonts/Kenney Future.ttf"


## Build a Theme from palette color tokens. Unknown/missing tokens fall back
## to the shipped token colors so a partial palette never crashes a panel.
static func build_theme(palette) -> Theme:
	var theme := Theme.new()
	if ResourceLoader.exists(FONT_PATH):
		var font = load(FONT_PATH)
		if font is Font:
			theme.default_font = font
	theme.default_font_size = 14
	var parchment := _color(palette, "parchment", Color(200.0 / 255.0, 184.0 / 255.0, 138.0 / 255.0))
	var ink := _color(palette, "ink", Color(43.0 / 255.0, 33.0 / 255.0, 24.0 / 255.0))
	var ui_frame := _color(palette, "ui_frame", Color(138.0 / 255.0, 141.0 / 255.0, 143.0 / 255.0))
	var sun_gold := _color(palette, "sun_gold", Color(212.0 / 255.0, 160.0 / 255.0, 23.0 / 255.0))
	var ash := _color(palette, "ash", Color(156.0 / 255.0, 156.0 / 255.0, 156.0 / 255.0))
	var stone_dark := _color(palette, "stone_dark", Color(85.0 / 255.0, 90.0 / 255.0, 92.0 / 255.0))

	# PanelContainer: ink background, ui_frame border.
	var panel := _flat(ink, ui_frame, 1, 6)
	theme.set_stylebox("panel", "PanelContainer", panel)

	# Label: transparent flat frame, parchment font.
	theme.set_stylebox("normal", "Label", _flat(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, 2))
	theme.set_color("font_color", "Label", parchment)

	# Button: ink fill, ui_frame border; hover/pressed pick up sun_gold, and
	# the separate focus frame (drawn by Godot over the button) is sun_gold.
	var button_normal := _flat(ink, ui_frame, 1, 4)
	button_normal.content_margin_left = 8
	button_normal.content_margin_right = 8
	var button_hover := _flat(ink, sun_gold, 1, 4)
	button_hover.content_margin_left = 8
	button_hover.content_margin_right = 8
	var button_pressed := _flat(stone_dark, sun_gold, 1, 4)
	button_pressed.content_margin_left = 8
	button_pressed.content_margin_right = 8
	var button_focus := _flat(Color(0.0, 0.0, 0.0, 0.0), sun_gold, 2, 4)
	var button_disabled := _flat(ink, stone_dark, 1, 4)
	theme.set_stylebox("normal", "Button", button_normal)
	theme.set_stylebox("hover", "Button", button_hover)
	theme.set_stylebox("pressed", "Button", button_pressed)
	theme.set_stylebox("focus", "Button", button_focus)
	theme.set_stylebox("disabled", "Button", button_disabled)
	theme.set_color("font_color", "Button", parchment)
	theme.set_color("font_hover_color", "Button", parchment)
	theme.set_color("font_focus_color", "Button", parchment)
	theme.set_color("font_pressed_color", "Button", parchment)
	theme.set_color("font_hover_pressed_color", "Button", parchment)
	theme.set_color("font_disabled_color", "Button", ash)
	return theme


## Assign a freshly built theme to a control root.
static func apply(root: Control, palette) -> void:
	if root == null:
		return
	root.theme = build_theme(palette)


static func _flat(bg: Color, border: Color, border_width: int, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.border_width_left = border_width
	box.border_width_right = border_width
	box.border_width_top = border_width
	box.border_width_bottom = border_width
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin
	box.content_margin_bottom = margin
	box.corner_radius_top_left = 2
	box.corner_radius_top_right = 2
	box.corner_radius_bottom_left = 2
	box.corner_radius_bottom_right = 2
	return box


static func _color(palette, token: String, fallback: Color) -> Color:
	if palette != null and palette.has(token):
		var colour = palette.rgb(token)
		if colour is Color:
			return colour
	return fallback
