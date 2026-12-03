extends Control
## Zomboid-style aiming crosshair while a gun is raised (right-click): four ticks at the cursor
## whose gap is the real spread at that distance (closing as you steady), red -> yellow -> green,
## a drop line to the ground below the aim point, and the rounds left in the magazine.

var main


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if main == null or not main.aiming or not Game.weapon_ready() or not Game.is_gun(Game.equipped):
		return
	var a: float = main.aim_level
	var col := aim_color(a)
	var cam: Camera3D = main.camera
	var mp := get_viewport().get_mouse_position()
	var muzzle: Vector3 = main.player.global_position + Vector3(0, 1.2, 0)

	# The point you're aiming at, at chest height, and the ground straight below it
	var aim_pt = Plane(Vector3.UP, muzzle.y).intersects_ray(cam.project_ray_origin(mp), cam.project_ray_normal(mp))
	if aim_pt != null:
		var ground: Vector3 = aim_pt
		ground.y = main.player.global_position.y
		var g2 := cam.unproject_position(ground)
		draw_line(mp + Vector2(0, 9), g2, Color(0.92, 0.88, 0.78, 0.55), 2.0)

	# Crosshair: four ticks with a gap that is the real spread at that distance
	var pp := cam.unproject_position(muzzle)
	var gap := clampf(mp.distance_to(pp) * tan(deg_to_rad(main.current_spread())), 4.0, 60.0)
	var outline := Color(0, 0, 0, 0.6)
	for k in 4:
		var d := Vector2.RIGHT.rotated(k * PI / 2.0)
		draw_line(mp + d * gap, mp + d * (gap + 9.0), outline, 5.0)
		draw_line(mp + d * gap, mp + d * (gap + 9.0), col, 3.0)

	# Rounds left in the magazine
	var n := Game.mag(Game.equipped)
	var txt := str(n) if n > 0 else "EMPTY"
	var tc := Color(0.95, 0.95, 0.92) if n > 0 else Color(1.0, 0.35, 0.3)
	var font := ThemeDB.fallback_font
	var at := mp + Vector2(gap + 18.0, 32.0)
	draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, tc)


## Red -> yellow -> green as the aim steadies.
static func aim_color(a: float) -> Color:
	var red := Color(0.92, 0.25, 0.20)
	var yellow := Color(0.98, 0.85, 0.25)
	var green := Color(0.40, 0.95, 0.35)
	if a < 0.5:
		return red.lerp(yellow, a / 0.5)
	return yellow.lerp(green, (a - 0.5) / 0.5)
