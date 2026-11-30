extends RefCounted
## Shared UI look: a Cold-War civil-defence equipment theme (GDD §2.4).
## Dark olive panels, amber headings, phosphor-green readouts, condensed sans + monospace numerals.
## `build_theme()` is applied once to the HUD root; every panel inherits it.

const BG := Color(0.075, 0.085, 0.07, 0.93)
const BG_SOLID := Color(0.075, 0.085, 0.07, 1.0)
const BG_ROW := Color(1, 1, 1, 0.035)
const BG_ROW_ALT := Color(1, 1, 1, 0.075)
const BORDER := Color(0.36, 0.34, 0.22)
const AMBER := Color(0.98, 0.74, 0.25)
const GREEN := Color(0.50, 0.95, 0.55)
const RED := Color(1.0, 0.33, 0.28)
const YELLOW := Color(0.97, 0.85, 0.35)
const TEXT := Color(0.88, 0.87, 0.80)
const DIM := Color(0.58, 0.60, 0.52)

static var _sans: SystemFont
static var _mono: SystemFont


static func sans() -> SystemFont:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Arial Narrow", "DejaVu Sans Condensed", "Liberation Sans Narrow", "Arial", "sans-serif"])
		_sans.font_weight = 500
	return _sans


static func mono() -> SystemFont:
	if _mono == null:
		_mono = SystemFont.new()
		_mono.font_names = PackedStringArray(["Consolas", "JetBrains Mono", "DejaVu Sans Mono", "Liberation Mono", "Courier New", "monospace"])
	return _mono


static func box(bg: Color, border := Color(0, 0, 0, 0), border_w := 0, radius := 3, margin := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = sans()
	t.default_font_size = 15

	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.75))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)

	t.set_stylebox("panel", "PanelContainer", box(BG, BORDER, 1, 4, 12))
	t.set_stylebox("panel", "Panel", box(BG, BORDER, 1, 4, 12))

	# Buttons: flat olive plates with an amber edge on hover
	t.set_stylebox("normal", "Button", box(Color(0.17, 0.19, 0.14), Color(0.30, 0.31, 0.22), 1, 3, 6))
	t.set_stylebox("hover", "Button", box(Color(0.24, 0.26, 0.18), AMBER, 1, 3, 6))
	t.set_stylebox("pressed", "Button", box(Color(0.32, 0.28, 0.12), AMBER, 1, 3, 6))
	t.set_stylebox("disabled", "Button", box(Color(0.12, 0.13, 0.11), Color(0.2, 0.2, 0.18), 1, 3, 6))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", AMBER)
	t.set_color("font_pressed_color", "Button", AMBER)
	t.set_color("font_disabled_color", "Button", Color(0.45, 0.45, 0.42))
	t.set_font_size("font_size", "Button", 14)

	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.55), Color(0.25, 0.25, 0.2), 1, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(GREEN, Color(0, 0, 0, 0), 0, 2, 0))

	t.set_stylebox("separator", "HSeparator", box(BORDER, Color(0, 0, 0, 0), 0, 0, 0))
	t.set_constant("separation", "HSeparator", 6)

	var grab := box(Color(0.45, 0.43, 0.30), Color(0, 0, 0, 0), 0, 3, 0)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", box(AMBER, Color(0, 0, 0, 0), 0, 3, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(AMBER, Color(0, 0, 0, 0), 0, 3, 0))
	var track := box(Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), 0, 3, 0)
	track.content_margin_left = 4
	track.content_margin_right = 4
	t.set_stylebox("scroll", "VScrollBar", track)
	return t


# ---------------------------------------------------------------- layout helpers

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


static func small_button(text: String, cb: Callable, min_w := 58) -> Button:
	var b := make_button(text, cb)
	b.add_theme_font_size_override("font_size", 13)
	b.custom_minimum_size = Vector2(min_w, 26)
	return b


static func label(text: String, size := 15, color := TEXT, use_mono := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if use_mono:
		l.add_theme_font_override("font", mono())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Small uppercase caption, e.g. "DOSIMETER".
static func caption(text: String) -> Label:
	var l := label(text.to_upper(), 12, DIM)
	return l


## Coloured status chip ("POWER ON", "DIRTY", ...). Returns the PanelContainer; its Label is child 0.
static func chip(text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := box(Color(color.r, color.g, color.b, 0.16), color, 1, 3, 0)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(label(text, 12, color))
	return p


static func set_chip(p: PanelContainer, text: String, color: Color) -> void:
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	sb.bg_color = Color(color.r, color.g, color.b, 0.16)
	sb.border_color = color
	var l := p.get_child(0) as Label
	l.text = text
	l.add_theme_color_override("font_color", color)


## Slim gauge bar. Recolour later with `set_bar_color`.
static func bar(color: Color, height := 8) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, height)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("fill", box(color, Color(0, 0, 0, 0), 0, 2, 0))
	return b


static func set_bar_color(b: ProgressBar, color: Color) -> void:
	var sb := b.get_theme_stylebox("fill") as StyleBoxFlat
	sb.bg_color = color


static func panel_style(alpha := 0.95) -> StyleBoxFlat:
	return box(Color(BG.r, BG.g, BG.b, alpha), BORDER, 1, 4, 14)


static func row_style(alt: bool, highlight := false) -> StyleBoxFlat:
	var sb := box(BG_ROW_ALT if alt else BG_ROW, Color(0, 0, 0, 0), 0, 3, 0)
	if highlight:
		sb.bg_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.16)
		sb.border_color = AMBER
		sb.border_width_left = 3
	sb.content_margin_left = 8
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


## Green-to-red colour for a 0..1 "how good is this" value.
static func level_color(v: float) -> Color:
	if v > 0.5:
		return GREEN
	if v > 0.25:
		return YELLOW
	return RED
