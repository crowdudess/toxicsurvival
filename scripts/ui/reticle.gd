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
	var col := Color(0.95, 0.35, 0.25).lerp(Color(0.95, 0.9, 0.7), clampf(a * 1.4, 0.0, 1.0))
	if a >= 0.98:
		col = Color(0.5, 1.0, 0.45)
	col.a = 0.85
	draw_arc(mp, r, 0.0, TAU, 40, col, 1.5, true)
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI / 2.0)
		draw_line(mp + d * (r + 2.0), mp + d * (r + 7.0), col, 1.5)
	draw_circle(mp, 1.5, col)
	if Game.mag(Game.equipped) <= 0:
		draw_string(ThemeDB.fallback_font, mp + Vector2(r + 8.0, 4.0), "EMPTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.4, 0.3))
