class_name UITheme
extends RefCounted
## Shared dark-wood / brushed-metal UI styling.

const GOLD := Color(0.82, 0.64, 0.34)
const CREAM := Color(0.94, 0.88, 0.76)
const DIM := Color(0.63, 0.58, 0.50)
const DARK := Color(0.055, 0.045, 0.036, 0.94)
const WOOD := Color(0.20, 0.115, 0.065, 0.95)
const GREEN := Color(0.18, 0.72, 0.55)

static func style(bg: Color, border: Color = GOLD, radius: int = 10, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	return sb

static func button(text: String, size: Vector2 = Vector2(280, 58)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_stylebox_override("normal", style(WOOD, GOLD.darkened(0.25), 8, 2))
	b.add_theme_stylebox_override("hover", style(Color(0.30, 0.17, 0.09, 0.98), GOLD, 8, 2))
	b.add_theme_stylebox_override("pressed", style(Color(0.09, 0.07, 0.05, 1.0), GOLD.lightened(0.15), 8, 2))
	b.add_theme_stylebox_override("focus", style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0))
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_font_size_override("font_size", 21)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b

static func small_button(text: String, size: Vector2 = Vector2(120, 46)) -> Button:
	var b := button(text, size)
	b.add_theme_font_size_override("font_size", 17)
	return b

static func label(text: String, size: int = 22, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func panel(bg: Color = DARK) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, GOLD.darkened(0.35), 14, 2))
	return p

## Uniform scale that keeps UI fitted on short landscape phones while leaving
## 720p-and-larger displays at native size.
static func responsive_scale(viewport: Vector2) -> float:
	var ratio := minf(viewport.x / 1280.0, viewport.y / 720.0)
	return clampf(ratio, 0.68, 1.0)

static func backdrop(parent: Control) -> Control:
	var back := preload("res://scenes/ui/backdrop.tscn").instantiate()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(back)
	parent.move_child(back, 0)
	return back

static func title(parent: Control, text: String, subtitle: String = "") -> VBoxContainer:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	var logo := label(text, 54, GOLD)
	logo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logo.add_theme_font_size_override("font_size", 54)
	box.add_child(logo)
	if subtitle != "":
		var sub := label(subtitle, 18, DIM)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(sub)
	parent.add_child(box)
	return box
