extends RefCounted
## Small shared UI helpers (kept separate so panels don't preload each other).


static func place(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, o_r: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = o_r
	c.offset_bottom = ob


static func make_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


static func panel_style(alpha := 0.92) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.10, 0.09, alpha)
	sb.border_color = Color(0.55, 0.50, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(12)
	return sb


static func row_style(alt: bool, highlight := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if highlight:
		sb.bg_color = Color(0.30, 0.27, 0.12, 0.9)
	else:
		sb.bg_color = Color(1, 1, 1, 0.06) if alt else Color(1, 1, 1, 0.02)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 4
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


static func label(text: String, size := 14, color := Color(0.88, 0.88, 0.84)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func small_button(text: String, cb: Callable, min_w := 56) -> Button:
	var b := make_button(text, cb)
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(min_w, 26)
	return b
