extends RefCounted
class_name UIStyle

# Playful candy-bubbly StyleBox builders for crisp rounded friendslop UI!

static func make_panel(bg: Color, border_col: Color = Color(1, 1, 1, 0.92), radius: int = 22, border_w: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0.08, 0.16, 0.28, 0.22)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 5)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


static func style_button(btn: Button, bg: Color, text_col: Color = Color.WHITE, radius: int = 18) -> void:
	var normal := make_panel(bg, Color(1, 1, 1, 0.9), radius, 3)
	normal.content_margin_top = 11
	normal.content_margin_bottom = 11
	normal.shadow_size = 6
	normal.shadow_offset = Vector2(0, 4)

	var hover := make_panel(bg.lightened(0.11), Color.WHITE, radius, 3)
	hover.content_margin_top = 11
	hover.content_margin_bottom = 11
	hover.shadow_size = 8
	hover.shadow_offset = Vector2(0, 5)

	var pressed := make_panel(bg.darkened(0.12), Color(1, 1, 1, 0.85), radius, 3)
	pressed.content_margin_top = 12
	pressed.content_margin_bottom = 10
	pressed.shadow_size = 2
	pressed.shadow_offset = Vector2(0, 2)

	var focus_sb := make_panel(bg.lightened(0.13), Color(1.0, 0.9, 0.28), radius, 4)
	focus_sb.content_margin_top = 11
	focus_sb.content_margin_bottom = 11
	focus_sb.shadow_size = 9
	focus_sb.shadow_offset = Vector2(0, 5)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", focus_sb)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_font_size_override("font_size", 19)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func style_input(le: LineEdit) -> void:
	var sb := make_panel(Color(0.95, 0.99, 1.0), Color(0.22, 0.72, 1.0), 14, 3)
	sb.shadow_size = 0
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_stylebox_override("focus", make_panel(Color.WHITE, Color(1.0, 0.44, 0.58), 14, 3))
	le.add_theme_color_override("font_color", Color(0.12, 0.2, 0.34))
	le.add_theme_color_override("font_placeholder_color", Color(0.45, 0.56, 0.7))
	le.add_theme_font_size_override("font_size", 18)


static func make_heading(text: String, size: int = 34, color: Color = Color(0.11, 0.2, 0.36)) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color.WHITE)
	lbl.add_theme_constant_override("outline_size", 6)
	return lbl
