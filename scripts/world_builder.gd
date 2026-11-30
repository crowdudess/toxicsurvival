extends RefCounted
## Builds the Phase 0 grey-box world entirely from code — no imported art yet.
## Low walls (1.4–1.6 m) act as a permanent "cutaway" so the iso camera never loses the player.

const Interactable = preload("res://scripts/interactable.gd")
const DB = preload("res://scripts/item_db.gd")

const BUNKER_ORIGIN := Vector3(-300, 0, 0)
const WORLD_HALF := 60.0

const C_CONCRETE := Color(0.42, 0.40, 0.36)
const C_BUNKER_FLOOR := Color(0.24, 0.23, 0.21)
const C_GROUND := Color(0.30, 0.29, 0.26)
const C_ROAD := Color(0.17, 0.17, 0.17)
const C_BRICK := Color(0.40, 0.30, 0.26)
const C_HAZARD_YELLOW := Color(0.85, 0.70, 0.15)
const C_WOOD := Color(0.36, 0.27, 0.18)
const C_METAL := Color(0.33, 0.36, 0.35)

var root: Node3D
var rng := RandomNumberGenerator.new()
var _mats := {}
var _blocked: Array = []          # Rect2 areas kept free of random scatter


func _init(r: Node3D) -> void:
	root = r
	rng.randomize()


# ---------------------------------------------------------------- primitives

func mat(color: Color, emission := 0.0, alpha := 1.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), emission, alpha]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = 0.95
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func mesh_node(mesh: Mesh, material: Material, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	(parent if parent else root).add_child(mi)
	return mi


## A box resting on `pos` (pos is the centre of its bottom face).
func box(pos: Vector3, size: Vector3, color: Color, collide := true, parent: Node = null, emission := 0.0) -> Node3D:
	var p: Node = parent if parent else root
	var bm := BoxMesh.new()
	bm.size = size
	var centre := pos + Vector3(0, size.y / 2.0, 0)
	if not collide:
		return mesh_node(bm, mat(color, emission), centre, p)
	var body := StaticBody3D.new()
	body.position = centre
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	mesh_node(bm, mat(color, emission), Vector3.ZERO, body)
	p.add_child(body)
	return body


func cylinder(pos: Vector3, radius: float, height: float, color: Color, collide := true, parent: Node = null) -> Node3D:
	var p: Node = parent if parent else root
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	var centre := pos + Vector3(0, height / 2.0, 0)
	if not collide:
		return mesh_node(cm, mat(color), centre, p)
	var body := StaticBody3D.new()
	body.position = centre
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	body.add_child(cs)
	mesh_node(cm, mat(color), Vector3.ZERO, body)
	p.add_child(body)
	return body


func invisible_wall(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	root.add_child(body)


## Four walls around `centre` with door gaps on the listed sides ("north" = -z, "south" = +z, "west" = -x, "east" = +x).
func walls(centre: Vector3, w: float, d: float, h: float, color: Color, doors: Array, door_w := 1.8, t := 0.3) -> void:
	for side in ["north", "south", "west", "east"]:
		var along_x: bool = side == "north" or side == "south"
		var length := w if along_x else d
		var fixed := 0.0
		if along_x:
			fixed = -d / 2.0 if side == "north" else d / 2.0
		else:
			fixed = -w / 2.0 if side == "west" else w / 2.0
		var segs: Array = []
		if side in doors:
			var half := (length - door_w) / 2.0
			segs = [[-length / 2.0 + half / 2.0, half], [length / 2.0 - half / 2.0, half]]
		else:
			segs = [[0.0, length]]
		for s in segs:
			var off: float = s[0]
			var seg_len: float = s[1]
			var pos := centre + (Vector3(off, 0, fixed) if along_x else Vector3(fixed, 0, off))
			var size := Vector3(seg_len, h, t) if along_x else Vector3(t, h, seg_len)
			box(pos, size, color)


func omni(pos: Vector3, color: Color, energy: float, light_range: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	root.add_child(l)
	return l


func interactable(pos: Vector3, label: String, action: Callable, size: Vector3, color: Color, label_func := Callable(), emission := 0.0) -> Interactable:
	box(pos, size, color, true, null, emission)
	var it := Interactable.new()
	it.position = pos + Vector3(0, 0.5, 0)
	it.label = label
	it.action = action
	it.label_func = label_func
	it.radius = maxf(size.x, size.z) / 2.0 + 1.3
	root.add_child(it)
	return it


func container(pos: Vector3, cname: String, items: Array, size: Vector3, color: Color) -> Interactable:
	var it := interactable(pos, cname, Callable(), size, color)
	it.is_container = true
	it.container_name = cname
	it.items = items
	return it


# ---------------------------------------------------------------- bunker

## Returns {"lights": Array[OmniLight3D], "emergency": OmniLight3D}.
func build_bunker(main: Node) -> Dictionary:
	var o := BUNKER_ORIGIN
	# Floor (top at y = 0) and room tints
	box(o + Vector3(0, -0.2, 0), Vector3(26, 0.2, 12), C_BUNKER_FLOOR)
	box(o + Vector3(-8, -0.19, 0), Vector3(7.7, 0.2, 9.7), Color(0.30, 0.29, 0.20), false)   # airlock
	box(o + Vector3(8, -0.19, 0), Vector3(7.7, 0.2, 9.7), Color(0.22, 0.24, 0.24), false)    # machine room
	walls(o, 24, 10, 1.4, C_CONCRETE, [])
	# Internal walls with doorways at z in [-1, 1]
	for x in [-4.0, 4.0]:
		box(o + Vector3(x, 0, -3), Vector3(0.3, 1.4, 4), C_CONCRETE)
		box(o + Vector3(x, 0, 3), Vector3(0.3, 1.4, 4), C_CONCRETE)
	# Hazard stripes on the airlock threshold
	box(o + Vector3(-4.0, 0.0, 0), Vector3(0.6, 0.03, 2.0), C_HAZARD_YELLOW, false)

	# --- Airlock / decon (dirty side)
	# Stairs up toward the blast door (climbing is a timed action, E)
	for i in 4:
		box(o + Vector3(-10.2 - i * 0.4, 0, 0), Vector3(0.4, 0.3 * (i + 1), 1.8), C_CONCRETE.darkened(0.05 * i))
	box(o + Vector3(-10.0, 0.01, 0), Vector3(0.15, 0.02, 1.8), C_HAZARD_YELLOW, false)
	var up := Interactable.new()
	up.position = o + Vector3(-10.6, 0.5, 0)
	up.label = "Stairs up to the blast door"
	up.action = Callable(main, "go_surface")
	up.radius = 1.9
	root.add_child(up)
	interactable(o + Vector3(-8, 0, -4.2), "Decontamination station", Callable(main, "open_decon"), Vector3(2.0, 2.0, 0.9), Color(0.55, 0.70, 0.78))
	container(o + Vector3(-8, 0, 4.2), "Quarantine locker (lead-lined)", Game.quarantine, Vector3(1.6, 1.8, 0.8), Color(0.30, 0.32, 0.38))
	box(o + Vector3(-10.5, 0, -4.3), Vector3(1.0, 1.7, 0.4), Color(0.45, 0.42, 0.30))         # dirty-suit rack

	# --- Living area (clean side)
	interactable(o + Vector3(-2.2, 0, -4.2), "Pantry", Callable(Game, "use_pantry"), Vector3(2.2, 1.8, 0.8), C_WOOD, Callable(Game, "label_pantry"))
	interactable(o + Vector3(2.4, 0, -3.4), "Bed  [sleep 8 h]", Callable(main, "sleep_in_bed"), Vector3(1.1, 0.5, 2.1), Color(0.35, 0.38, 0.30))
	interactable(o + Vector3(0, 0, 4.5), "Status board", Callable(main, "open_board"), Vector3(2.2, 1.6, 0.2), Color(0.20, 0.55, 0.30), Callable(), 0.6)
	container(o + Vector3(2.8, 0, 4.2), "Storage locker", Game.locker, Vector3(1.4, 1.8, 0.8), C_METAL)
	box(o + Vector3(-0.5, 0, -0.8), Vector3(1.4, 0.8, 0.9), C_WOOD)                            # table
	box(o + Vector3(-1.6, 0, -0.8), Vector3(0.5, 0.5, 0.5), C_WOOD)                            # stool
	box(o + Vector3(-3.0, 0, 3.6), Vector3(0.6, 0.9, 0.6), Color(0.25, 0.22, 0.20))            # radio set

	# --- Machine room
	interactable(o + Vector3(8, 0, -3.8), "Generator", Callable(Game, "refuel_or_service"), Vector3(2.2, 1.4, 1.2), Color(0.25, 0.33, 0.24), Callable(Game, "label_generator"))
	interactable(o + Vector3(8, 0, 3.9), "Air filtration", Callable(Game, "replace_air_cartridge"), Vector3(1.6, 1.9, 0.9), Color(0.50, 0.52, 0.50), Callable(Game, "label_air"))
	interactable(o + Vector3(11, 0, 0), "Water tank", Callable(Game, "use_water_tank"), Vector3(1.4, 2.2, 2.4), Color(0.30, 0.40, 0.50), Callable(Game, "label_water"))
	box(o + Vector3(5.2, 0, -4.4), Vector3(1.0, 1.0, 0.6), Color(0.55, 0.18, 0.12))            # fuel drum
	box(o + Vector3(10.5, 0, -4.3), Vector3(1.6, 1.2, 0.5), C_METAL)                            # breaker panel

	var lights: Array = []
	var amber := Color(1.0, 0.70, 0.40)
	lights.append(omni(o + Vector3(-8, 2.6, 0), Color(0.85, 0.95, 1.0), 1.2, 8.0))
	lights.append(omni(o + Vector3(0, 2.6, 0), amber, 1.6, 9.0))
	lights.append(omni(o + Vector3(8, 2.6, 0), amber, 1.3, 9.0))
	var emergency := omni(o + Vector3(0, 2.4, 0), Color(1.0, 0.1, 0.05), 0.0, 14.0)
	return {"lights": lights, "emergency": emergency}


# ---------------------------------------------------------------- surface

## Returns {"door_left": Node3D, "door_right": Node3D} — the blast door hinge pivots.
func build_surface(main: Node) -> Dictionary:
	_ground_with_hole(STAIRWELL)
	for s in [-1.0, 1.0]:
		invisible_wall(Vector3(s * (WORLD_HALF + 1), 2, 0), Vector3(1, 6, WORLD_HALF * 2 + 4))
		invisible_wall(Vector3(0, 2, s * (WORLD_HALF + 1)), Vector3(WORLD_HALF * 2 + 4, 6, 1))
	# Roads
	box(Vector3(0, -0.19, 5), Vector3(WORLD_HALF * 2, 0.2, 6), C_ROAD, false)
	box(Vector3(-6, -0.19, 0), Vector3(6, 0.2, WORLD_HALF * 2), C_ROAD, false)

	# Bunker entrance: blast door + stairwell + exhaust vent (the bunker's surface signature)
	var door := _bunker_entrance(main)
	cylinder(Vector3(2.6, 0, -4.0), 0.18, 1.8, C_METAL)
	_blocked.append(Rect2(-8, -8, 16, 16))

	# Hazard zones: (centre, radius, extra mSv/h at the core, extra dust)
	hazard_zone(Vector3(35, 0, -25), 14.0, 12.0, 1.5)     # around the clinic
	hazard_zone(Vector3(-38, 0, 35), 16.0, 40.0, 2.5)     # industrial hot zone
	hazard_zone(Vector3(12, 0, 22), 5.0, 25.0, 1.0)       # a single hot spot in the open

	# Buildings
	building(Vector3(16, 0, -10), 8, 6, "house", "south")
	building(Vector3(24, 0, 14), 7, 6, "house", "north")
	building(Vector3(-20, 0, 16), 8, 7, "house", "north")
	building(Vector3(-22, 0, -16), 10, 7, "garage", "south")
	building(Vector3(35, 0, -25), 10, 8, "clinic", "south")
	building(Vector3(-38, 0, 35), 14, 10, "industrial", "north")
	building(Vector3(40, 0, 35), 9, 7, "garage", "north")

	_scatter()
	return door


## Stairwell cut into the ground: x in [-1.25, 1.25], z in [-6, -1.5]. Stairs descend toward -z.
const STAIRWELL := Rect2(-1.25, -6.0, 2.5, 4.5)
const STAIR_STEPS := 9
const STAIR_RISE := 0.33
const STAIR_RUN := 0.5
const STAIRS_TOP := Vector3(0, 0.1, -1.0)       # just inside the door
const STAIRS_BOTTOM := Vector3(0, -2.85, -5.6)  # landing in front of the tunnel
const DOOR_OUTSIDE := Vector3(0, 0.1, 0.8)      # where you stand after climbing out


func _ground_with_hole(hole: Rect2) -> void:
	var h := WORLD_HALF + 5.0
	var x0 := hole.position.x
	var x1 := hole.end.x
	var z0 := hole.position.y
	var z1 := hole.end.y
	# north, south, west, east pieces around the hole (top surface at y = 0)
	box(Vector3(0, -0.2, (-h + z0) / 2.0), Vector3(h * 2.0, 0.2, z0 + h), C_GROUND)
	box(Vector3(0, -0.2, (z1 + h) / 2.0), Vector3(h * 2.0, 0.2, h - z1), C_GROUND)
	box(Vector3((-h + x0) / 2.0, -0.2, (z0 + z1) / 2.0), Vector3(x0 + h, 0.2, z1 - z0), C_GROUND)
	box(Vector3((x1 + h) / 2.0, -0.2, (z0 + z1) / 2.0), Vector3(h - x1, 0.2, z1 - z0), C_GROUND)


func _bunker_entrance(main: Node) -> Dictionary:
	var floor_y := -STAIR_STEPS * STAIR_RISE          # ≈ -3.0
	var base_y := floor_y - 0.3
	var wall_h := 1.0 - base_y                        # walls rise 1 m above ground as a parapet
	var zc := STAIRWELL.get_center().y
	var depth := STAIRWELL.size.y
	# Stairwell walls (sides + back) and landing
	box(Vector3(-1.4, base_y, zc), Vector3(0.3, wall_h, depth + 0.3), C_CONCRETE)
	box(Vector3(1.4, base_y, zc), Vector3(0.3, wall_h, depth + 0.3), C_CONCRETE)
	box(Vector3(0, base_y, STAIRWELL.position.y - 0.15), Vector3(3.1, wall_h, 0.3), C_CONCRETE)
	box(Vector3(0, base_y, zc), Vector3(2.5, 0.3, depth), C_BUNKER_FLOOR)
	# Steps
	for i in STAIR_STEPS:
		var top := -(i + 1) * STAIR_RISE
		var z := STAIRWELL.end.y - (i + 0.5) * STAIR_RUN
		box(Vector3(0, base_y, z), Vector3(2.5, top - base_y, STAIR_RUN), C_CONCRETE.darkened(0.1 + i * 0.04))
	# Tunnel mouth at the bottom + a dim glow leaking up the stairs
	box(Vector3(0, floor_y, STAIRWELL.position.y + 0.02), Vector3(1.4, 2.2, 0.05), Color(0.02, 0.02, 0.02), false)
	omni(Vector3(0, floor_y + 1.4, STAIRWELL.position.y + 0.8), Color(1.0, 0.65, 0.35), 1.2, 4.5)

	# Portal frame around the door
	var door_z := STAIRWELL.end.y + 0.15
	box(Vector3(-1.6, 0, door_z), Vector3(0.5, 3.0, 0.7), C_CONCRETE)
	box(Vector3(1.6, 0, door_z), Vector3(0.5, 3.0, 0.7), C_CONCRETE)
	box(Vector3(0, 2.6, door_z), Vector3(3.7, 0.5, 0.7), C_CONCRETE, false)
	box(Vector3(0, 2.75, door_z + 0.36), Vector3(3.0, 0.2, 0.02), C_HAZARD_YELLOW, false)
	# The doorway is always blocked physically: going down is a scripted walk (E), never a fall.
	invisible_wall(Vector3(0, 1.5, STAIRWELL.end.y - 0.15), Vector3(2.5, 3.0, 0.2))

	# Two door leaves on hinge pivots; main.gd swings them open with a tween
	var steel := Color(0.24, 0.29, 0.22)
	var left := Node3D.new()
	left.position = Vector3(-1.25, 0, door_z)
	root.add_child(left)
	box(Vector3(0.625, 0, 0), Vector3(1.25, 2.6, 0.2), steel, true, left)
	box(Vector3(0.625, 1.1, 0.11), Vector3(1.25, 0.18, 0.02), C_HAZARD_YELLOW, false, left)
	var right := Node3D.new()
	right.position = Vector3(1.25, 0, door_z)
	root.add_child(right)
	box(Vector3(-0.625, 0, 0), Vector3(1.25, 2.6, 0.2), steel, true, right)
	box(Vector3(-0.625, 1.1, 0.11), Vector3(1.25, 0.18, 0.02), C_HAZARD_YELLOW, false, right)

	var it := Interactable.new()
	it.position = Vector3(0, 0.5, door_z + 0.9)
	it.action = Callable(main, "use_blast_door")
	it.label_func = Callable(main, "label_blast_door")
	it.radius = 2.0
	root.add_child(it)
	return {"door_left": left, "door_right": right}


func hazard_zone(centre: Vector3, r: float, rad: float, dust: float) -> void:
	Game.hazard_zones.append({"pos": centre, "r": r, "rad": rad, "dust": dust})
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = 0.02
	disc.radial_segments = 48
	mesh_node(disc, mat(Color(0.45, 0.85, 0.30), 0.0, 0.10), centre + Vector3(0, 0.03, 0))

	var p := CPUParticles3D.new()
	p.amount = int(r * 14.0)
	p.lifetime = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(r * 0.7, 1.0, r * 0.7)
	p.direction = Vector3(1, 0.2, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.gravity = Vector3(0, 0.05, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	var qm := StandardMaterial3D.new()
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = Color(0.6, 0.95, 0.4, 0.6)
	q.material = qm
	p.mesh = q
	p.position = centre + Vector3(0, 1.2, 0)
	root.add_child(p)


func building(centre: Vector3, w: float, d: float, kind: String, door: String) -> void:
	_blocked.append(Rect2(centre.x - w / 2.0 - 2.0, centre.z - d / 2.0 - 2.0, w + 4.0, d + 4.0))
	box(centre + Vector3(0, -0.17, 0), Vector3(w, 0.2, d), Color(0.36, 0.33, 0.30), false)
	var wall_color := C_BRICK
	if kind == "industrial":
		wall_color = Color(0.38, 0.40, 0.42)
	elif kind == "clinic":
		wall_color = Color(0.62, 0.62, 0.58)
	walls(centre, w, d, 1.6, wall_color, [door])

	# Containers along the wall opposite the door
	var back_z := -d / 2.0 + 0.7 if door == "south" else d / 2.0 - 0.7
	var names: Array = DB.CONTAINER_NAMES[kind]
	var n := rng.randi_range(2, 4)
	for i in n:
		var t := (float(i) + 0.5) / float(n)
		var pos := centre + Vector3(-w / 2.0 + t * w, 0, back_z)
		var rad := Game.surface_conditions(pos).x
		var base_contam := clampf((rad - Game.BACKGROUND_RAD) / 40.0, 0.0, 1.0)
		var items: Array = []
		for id in DB.roll(kind, rng.randi_range(1, 4), rng):
			var c := base_contam * rng.randf_range(0.7, 1.3) + rng.randf() * 0.03
			items.append(Game.make_item(id, c))
		container(pos, String(names[i % names.size()]), items, Vector3(1.2, 1.2, 0.7), C_WOOD)


func _free_spot() -> Vector3:
	for attempt in 40:
		var p := Vector3(rng.randf_range(-WORLD_HALF + 2, WORLD_HALF - 2), 0, rng.randf_range(-WORLD_HALF + 2, WORLD_HALF - 2))
		var ok := true
		for r in _blocked:
			var rect: Rect2 = r
			if rect.has_point(Vector2(p.x, p.z)):
				ok = false
				break
		if ok:
			return p
	return Vector3(WORLD_HALF - 3, 0, WORLD_HALF - 3)


func _scatter() -> void:
	# Dead trees
	for i in 45:
		var p := _free_spot()
		var h := rng.randf_range(2.2, 3.6)
		cylinder(p, 0.16, h, Color(0.20, 0.18, 0.16))
		var branch := box(p + Vector3(0.3, h * 0.6, 0), Vector3(0.9, 0.08, 0.08), Color(0.20, 0.18, 0.16), false)
		branch.rotation.z = 0.6
	# Car wrecks
	for i in 10:
		var p := _free_spot()
		var car := Node3D.new()
		car.position = p
		car.rotation.y = rng.randf() * TAU
		root.add_child(car)
		var rust := Color(rng.randf_range(0.35, 0.5), rng.randf_range(0.22, 0.3), 0.18)
		box(Vector3.ZERO, Vector3(4.0, 0.9, 1.8), rust, true, car)
		box(Vector3(-0.3, 0.9, 0), Vector3(2.0, 0.6, 1.6), rust.darkened(0.25), false, car)
	# Rubble
	for i in 30:
		var p := _free_spot()
		var s := rng.randf_range(0.4, 1.2)
		var r := box(p, Vector3(s, s * 0.5, s * 0.8), C_CONCRETE.darkened(rng.randf() * 0.3), true)
		r.rotation.y = rng.randf() * TAU
