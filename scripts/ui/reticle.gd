extends Control
## Aiming circle at the mouse while a gun is raised (right-click). Its size is the real spread at
## that distance; it closes as you steady your aim, goes green when steady, and jumps open with
## recoil. A broken arm makes it close slowly and never fully.

var main


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if main == null or not main.aiming or not Game.weapon_ready() or not Game.is_gun(Game.equipped):
		return
	var mp := get_viewport().get_mouse_position()
	var pp: Vector2 = main.camera.unproject_position(main.player.global_position + Vector3(0, 1.2, 0))
	var r := maxf(mp.distance_to(pp) * tan(deg_to_rad(main.current_spread())), 5.0) + 3.0
	var a: float = main.aim_level
	var col := aim_color(a)
	col.a = 0.85
	draw_arc(mp, r, 0.0, TAU, 40, col, 1.5, true)
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI / 2.0)
		draw_line(mp + d * (r + 2.0), mp + d * (r + 7.0), col, 1.5)
	draw_circle(mp, 1.5, col)
	_draw_aim_bar(mp + Vector2(0.0, r + 14.0), a)
	if Game.mag(Game.equipped) <= 0:
		draw_string(ThemeDB.fallback_font, mp + Vector2(r + 8.0, 4.0), "EMPTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.4, 0.3))


## Red -> yellow -> green as the aim steadies.
static func aim_color(a: float) -> Color:
	var red := Color(0.92, 0.25, 0.20)
	var yellow := Color(0.98, 0.85, 0.25)
	var green := Color(0.40, 0.95, 0.35)
	if a < 0.5:
		return red.lerp(yellow, a / 0.5)
	return yellow.lerp(green, (a - 0.5) / 0.5)


## Zomboid-style aim bar under the reticle: segments light up red, then yellow, then green.
func _draw_aim_bar(center: Vector2, a: float) -> void:
	const SEGS := 10
	const SEG_W := 5.0
	const GAP := 1.0
	const H := 5.0
	var w := SEGS * SEG_W + (SEGS - 1) * GAP
	var x0 := center.x - w / 2.0
	draw_rect(Rect2(x0 - 2.0, center.y - 2.0, w + 4.0, H + 4.0), Color(0, 0, 0, 0.55))
	var lit := int(round(a * SEGS))
	for i in SEGS:
		var rect := Rect2(x0 + i * (SEG_W + GAP), center.y, SEG_W, H)
		var c := aim_color((i + 0.5) / SEGS)
		if i < lit:
			draw_rect(rect, c)
		else:
			draw_rect(rect, Color(c.r, c.g, c.b, 0.18))
