extends Control
## Vertical tank level meter: a framed column filled from the bottom, with tick marks,
## a caption above and the amount below. Used for fuel, water and battery charge.

const UI = preload("res://scripts/ui/ui_util.gd")

var title := ""
var value := 0.0
var max_value := 100.0
var unit := "L"
var fill_color := Color(0.85, 0.65, 0.25)
var warn_below := 0.2               # fraction under which the fill turns red

var _title_label: Label
var _value_label: Label


func _init() -> void:
	custom_minimum_size = Vector2(100, 300)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_title_label = UI.caption(title)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title_label)
	_value_label = UI.label("", 14, UI.TEXT, true)
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_value_label)


func set_level(v: float, max_v: float) -> void:
	value = v
	max_value = maxf(max_v, 0.001)
	if _value_label:
		_value_label.text = ("%.0f %s" if max_value >= 50.0 else "%.1f %s") % [value, unit] + "\n/ %.0f" % max_value
	_layout()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


## Caption above the tank, amount below it.
func _layout() -> void:
	if _title_label == null:
		return
	_title_label.position = Vector2(0, 0)
	_title_label.size = Vector2(size.x, 16)
	_value_label.position = Vector2(0, size.y - 38)
	_value_label.size = Vector2(size.x, 38)


func _draw() -> void:
	var top := 22.0
	var bottom := size.y - 42.0
	var w := 44.0
	var x := (size.x - w) / 2.0
	var tank := Rect2(x, top, w, bottom - top)
	# Tank body
	draw_rect(tank, Color(0, 0, 0, 0.55))
	var frac := clampf(value / max_value, 0.0, 1.0)
	var col := fill_color if frac >= warn_below else UI.RED
	var fill_h := tank.size.y * frac
	if fill_h > 0.0:
		var fill := Rect2(tank.position.x + 3, tank.end.y - fill_h + 3, tank.size.x - 6, maxf(fill_h - 6.0, 0.0))
		draw_rect(fill, col)
		# liquid surface highlight
		draw_rect(Rect2(fill.position.x, fill.position.y, fill.size.x, 2), col.lightened(0.35))
	# Ticks every 25 % on both sides
	for i in 5:
		var y := tank.end.y - tank.size.y * i / 4.0
		var tick := 8.0 if i % 2 == 0 else 5.0
		draw_line(Vector2(tank.position.x - tick, y), Vector2(tank.position.x, y), UI.DIM, 1.0)
		draw_line(Vector2(tank.end.x, y), Vector2(tank.end.x + tick, y), UI.DIM, 1.0)
	draw_rect(tank, UI.BORDER.lightened(0.2), false, 2.0)
