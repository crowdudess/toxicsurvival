extends Control
## Aiming laser while a gun is raised (right-click), Zomboid-style: a line from the muzzle toward
## the cursor (stopping at walls and at the gun's range), red -> yellow -> green as the aim
## steadies, with faint edge lines showing the spread cone while it's still unsteady.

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
	var w: Dictionary = main.DB.ITEMS[Game.equipped]
	var cam: Camera3D = main.camera
	var dir: Vector3 = main._aim_dir()
	var origin: Vector3 = main.player.global_position + Vector3(0, 1.2, 0) + dir * 0.45

	# How far the laser reaches: to the cursor, but never past the gun's range or through a wall
	var mp := get_viewport().get_mouse_position()
	var reach := float(w["range"])
	var hit = Plane(Vector3.UP, origin.y).intersects_ray(cam.project_ray_origin(mp), cam.project_ray_normal(mp))
	if hit != null:
		reach = minf(reach, origin.distance_to(hit))
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach)
	q.exclude = [main.player.get_rid()]
	var res := space.intersect_ray(q)
	var end := origin + dir * reach
	var blocked := not res.is_empty()
	if blocked:
		end = res["position"]

	var a2 := cam.unproject_position(origin)
	var b2 := cam.unproject_position(end)
	# Laser: a soft glow under a thin bright core, fading in from the muzzle
	var glow := Color(col.r, col.g, col.b, 0.18)
	draw_line(a2, b2, glow, 5.0, true)
	var steps := 12
	for k in steps:
		var t0 := float(k) / steps
		var t1 := float(k + 1) / steps
		var c := Color(col.r, col.g, col.b, lerpf(0.25, 0.95, t1))
		draw_line(a2.lerp(b2, t0), a2.lerp(b2, t1), c, 1.6, true)
	# Unsteady aim: the line's edges show the spread cone at the end point
	var spread := deg_to_rad(main.current_spread())
	if spread > deg_to_rad(1.0):
		var len := origin.distance_to(end)
		for sgn in [-1.0, 1.0]:
			var e2 := cam.unproject_position(origin + dir.rotated(Vector3.UP, spread * sgn) * len)
			draw_line(a2, e2, Color(col.r, col.g, col.b, 0.22), 1.0, true)
	draw_circle(b2, 3.0 if not blocked else 2.2, Color(col.r, col.g, col.b, 0.95))
	draw_circle(b2, 6.0, Color(col.r, col.g, col.b, 0.2))
	if Game.mag(Game.equipped) <= 0:
		draw_string(ThemeDB.fallback_font, b2 + Vector2(10.0, 4.0), "EMPTY", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.4, 0.3))


## Red -> yellow -> green as the aim steadies.
static func aim_color(a: float) -> Color:
	var red := Color(0.92, 0.25, 0.20)
	var yellow := Color(0.98, 0.85, 0.25)
	var green := Color(0.40, 0.95, 0.35)
	if a < 0.5:
		return red.lerp(yellow, a / 0.5)
	return yellow.lerp(green, (a - 0.5) / 0.5)
