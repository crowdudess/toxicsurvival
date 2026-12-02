extends RefCounted
## Builds the Phase 0 grey-box world entirely from code — no imported art yet.
##
## Readability rules for the fixed isometric camera (it looks from +x/+z toward -x/-z):
## - Surface buildings have full-height walls and a roof. Their "near" parts (roof + south/east
##   upper walls) hide while the player is inside; everything above 1.2 m hides while the player
##   stands behind the building. See `roofed` and main.gd `_update_roofs()`.
## - The underground bunker is always shown cut away: tall north/west walls, low south/east walls,
##   low interior walls.

const Interactable = preload("res://scripts/interactable.gd")
const DB = preload("res://scripts/item_db.gd")

const BUNKER_ORIGIN := Vector3(-300, 0, 0)
const WORLD_HALF := 110.0                           # 220 x 220 m surface

# Regions of the bigger map (x, z, width, depth)
const FOREST := Rect2(55, -105, 50, 55)             # contaminated forest, north-east
const FARM := Rect2(-100, 52, 42, 34)                # farmstead, south-west
const GAS_STATION := Vector3(82, 0, -6)              # on the east road
const RAIDER_CAMP := Vector3(-80, 0, -65)            # Scrappers' camp, north-west
const RAIDER_PATROL := [Vector3(-60, 0.1, -42), Vector3(-12, 0.1, -30), Vector3(-12, 0.1, 40), Vector3(-60, 0.1, 64)]
const RAID_ENTRY := Vector3(-106, 0.1, 5)            # raid parties arrive along the west road
const TRADER_STOPS := [
	{"pos": Vector3(78, 0.1, 10), "name": "the gas station"},
	{"pos": Vector3(9, 0.1, 10), "name": "the road outside your blockhouse"},
	{"pos": Vector3(-66, 0.1, 69), "name": "the farm"},
	{"pos": Vector3(30, 0.1, -36), "name": "the clinic"},
]
const LOW_WALL := 1.2

# Bunker layout (x relative to BUNKER_ORIGIN): entry -14..-9 | decon -9..-4 | living -4..4 | machines 4..12
const BUNKER_MIN_X := -14.0
const BUNKER_MAX_X := 18.0                          # ... | machines 4..12 | medical bay 12..18
const MED_COT := Vector3(15.0, 0, -3.2)
const DECON_DOOR_X := -4.0
const ENTRY_SPAWN := Vector3(-11.3, 0.1, 0)

# Surface blockhouse (the bunker's above-ground entrance) and its stairwell
const BLOCKHOUSE_CENTRE := Vector3(0, 0, -6)
const BLOCKHOUSE_W := 14.0
const BLOCKHOUSE_D := 12.0
const BLOCKHOUSE_H := 3.4
const BLAST_DOOR_W := 3.0
const BLAST_DOOR_H := 2.8
const STAIRWELL := Rect2(-1.25, -10.5, 2.5, 4.5)     # x, z, width, depth — stairs descend toward -z
const STAIR_STEPS := 9
const STAIR_RISE := 0.33
const STAIR_RUN := 0.5
const STAIRS_TOP := Vector3(0, 0.1, -5.4)
const STAIRS_BOTTOM := Vector3(0, -2.85, -10.1)

const C_CONCRETE := Color(0.55, 0.53, 0.49)
const C_BUNKER_FLOOR := Color(0.34, 0.33, 0.30)
const C_GROUND := Color(0.36, 0.34, 0.29)
const C_ROAD := Color(0.24, 0.24, 0.24)
const C_BRICK := Color(0.52, 0.38, 0.32)
const C_HAZARD_YELLOW := Color(0.92, 0.76, 0.18)
const C_WOOD := Color(0.48, 0.36, 0.24)
const C_METAL := Color(0.45, 0.48, 0.47)

var root: Node3D
var rng := RandomNumberGenerator.new()
var roofed: Array = []            # {rect: Rect2, near: Node3D, far: Node3D}
var loot_containers: Array = []   # surface containers in creation order (saved by index)
var map_buildings: Array = []     # {rect: Rect2, kind: String} for the map panel
var map_zones: Array = []         # {name, rect, color} for the map panel
var map_roads: Array = []         # Rect2 (x/z) for the map panel
var camp_fire: OmniLight3D
var crown_mat: StandardMaterial3D
var workbench: Node3D
var med_cot: Node3D   # shared by all red-forest crowns; main.gd fades it when you're inside
var _mats := {}
var _blocked: Array = []          # Rect2 areas kept free of random scatter


func _init(r: Node3D) -> void:
	root = r
	rng.seed = Game.world_seed           # same seed = same world, so a save only stores what changed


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


## Walls around `centre` with full-height door gaps on the listed sides
## ("north" = -z, "south" = +z, "west" = -x, "east" = +x). `y0` raises the wall band.
func walls(centre: Vector3, w: float, d: float, h: float, color: Color, doors: Array, door_w := 1.8,
		t := 0.3, y0 := 0.0, collide := true, parent: Node = null,
		sides: Array = ["north", "south", "west", "east"]) -> void:
	for side in sides:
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
			var pos := centre + (Vector3(off, y0, fixed) if along_x else Vector3(fixed, y0, off))
			var size := Vector3(seg_len, h, t) if along_x else Vector3(t, h, seg_len)
			box(pos, size, color, collide, parent)


## Full-height building with a roof. Lower 1.2 m always visible (and solid); the rest hides
## depending on where the player is (main.gd `_update_roofs`).
func roofed_building(centre: Vector3, w: float, d: float, h: float, color: Color, door_side: String,
		door_w := 1.8, door_h := 2.3) -> void:
	var near := Node3D.new()
	var far := Node3D.new()
	root.add_child(near)
	root.add_child(far)
	var near_sides := ["south", "east"]
	var far_sides := ["north", "west"]
	walls(centre, w, d, LOW_WALL, color, [door_side], door_w)
	walls(centre, w, d, h - LOW_WALL, color, [door_side], door_w, 0.3, LOW_WALL, false, near, near_sides)
	walls(centre, w, d, h - LOW_WALL, color, [door_side], door_w, 0.3, LOW_WALL, false, far, far_sides)
	# Lintel above the door
	var lp := centre
	var ls := Vector3.ZERO
	match door_side:
		"south":
			lp += Vector3(0, door_h, d / 2.0)
			ls = Vector3(door_w, h - door_h, 0.3)
		"north":
			lp += Vector3(0, door_h, -d / 2.0)
			ls = Vector3(door_w, h - door_h, 0.3)
		"east":
			lp += Vector3(w / 2.0, door_h, 0)
			ls = Vector3(0.3, h - door_h, door_w)
		"west":
			lp += Vector3(-w / 2.0, door_h, 0)
			ls = Vector3(0.3, h - door_h, door_w)
	if ls != Vector3.ZERO:
		box(lp, ls, color, false, near if door_side in near_sides else far)
	# Roof slab
	box(centre + Vector3(0, h, 0), Vector3(w + 0.4, 0.3, d + 0.4), color.darkened(0.35), false, near)
	roofed.append({"rect": Rect2(centre.x - w / 2.0, centre.z - d / 2.0, w, d), "near": near, "far": far})


func omni(pos: Vector3, color: Color, energy: float, light_range: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 0.7
	root.add_child(l)
	return l


func trigger(pos: Vector3, label: String, action: Callable, radius: float, label_func := Callable()) -> Interactable:
	var it := Interactable.new()
	it.position = pos
	it.label = label
	it.action = action
	it.label_func = label_func
	it.radius = radius
	root.add_child(it)
	return it


func interactable(pos: Vector3, label: String, action: Callable, size: Vector3, color: Color, label_func := Callable(), emission := 0.0) -> Interactable:
	box(pos, size, color, true, null, emission)
	return trigger(pos + Vector3(0, 0.5, 0), label, action, maxf(size.x, size.z) / 2.0 + 1.3, label_func)


func container(pos: Vector3, cname: String, items: Array, size: Vector3, color: Color) -> Interactable:
	var it := interactable(pos, cname, Callable(), size, color)
	it.is_container = true
	it.container_name = cname
	it.items = items
	return it


# ---------------------------------------------------------------- bunker (underground)

## Returns {"lights": Array, "emergency": OmniLight3D, "decon_door": Node3D, "decon_light": OmniLight3D,
##          "shower": CPUParticles3D}.
func build_bunker(main: Node) -> Dictionary:
	var o := BUNKER_ORIGIN
	var cx := (BUNKER_MIN_X + BUNKER_MAX_X) / 2.0
	var w := BUNKER_MAX_X - BUNKER_MIN_X
	# Floor (top at y = 0) and room tints
	box(o + Vector3(cx, -0.2, 0), Vector3(w + 2, 0.2, 12), C_BUNKER_FLOOR)
	box(o + Vector3(-11.5, -0.19, 0), Vector3(4.7, 0.2, 9.7), Color(0.42, 0.40, 0.28), false)   # entry
	box(o + Vector3(-6.5, -0.19, 0), Vector3(4.7, 0.2, 9.7), Color(0.62, 0.68, 0.70), false)    # decon tiles
	box(o + Vector3(8, -0.19, 0), Vector3(7.7, 0.2, 9.7), Color(0.32, 0.35, 0.35), false)       # machine room
	box(o + Vector3(15, -0.19, 0), Vector3(5.7, 0.2, 9.7), Color(0.58, 0.64, 0.62), false)      # medical bay tiles
	# Outer walls: tall at the back (north/west), low at the front (south/east) — permanent cutaway
	walls(o + Vector3(cx, 0, 0), w, 10, 2.6, C_CONCRETE, [], 1.8, 0.3, 0.0, true, null, ["north", "west"])
	walls(o + Vector3(cx, 0, 0), w, 10, LOW_WALL, C_CONCRETE, [], 1.8, 0.3, 0.0, true, null, ["south", "east"])
	# Interior walls (low) with doorways at z in [-1, 1]
	for x in [-9.0, DECON_DOOR_X, 4.0, 12.0]:
		box(o + Vector3(x, 0, -3), Vector3(0.3, 1.4, 4), C_CONCRETE)
		box(o + Vector3(x, 0, 3), Vector3(0.3, 1.4, 4), C_CONCRETE)
	box(o + Vector3(-9.0, 0.0, 0), Vector3(0.6, 0.03, 2.0), C_HAZARD_YELLOW, false)

	# --- Entry room (dirty): stairs up, quarantine locker, suit rack
	for i in 4:
		box(o + Vector3(-12.2 - i * 0.4, 0, 0), Vector3(0.4, 0.3 * (i + 1), 1.8), C_CONCRETE.darkened(0.05 * i))
	box(o + Vector3(-12.0, 0.01, 0), Vector3(0.15, 0.02, 1.8), C_HAZARD_YELLOW, false)
	trigger(o + Vector3(-12.6, 0.5, 0), "Stairs up to the blockhouse", Callable(main, "go_surface"), 1.9)
	container(o + Vector3(-11.5, 0, 4.2), "Quarantine locker (lead-lined)", Game.quarantine, Vector3(1.6, 1.8, 0.8), Color(0.36, 0.38, 0.45))
	box(o + Vector3(-12.6, 0, -4.3), Vector3(1.2, 1.7, 0.4), Color(0.55, 0.50, 0.32))          # dirty-suit rack

	# --- Decontamination chamber: shower station, drain, automatic door to the living area
	interactable(o + Vector3(-6.5, 0, -4.2), "Decontamination shower", Callable(main, "open_decon"), Vector3(2.4, 2.2, 0.8), Color(0.60, 0.78, 0.86))
	box(o + Vector3(-6.5, 0.01, 0), Vector3(1.2, 0.02, 1.2), Color(0.25, 0.27, 0.28), false)   # drain grate
	for z in [-2.5, 2.5]:
		box(o + Vector3(-6.5, 2.2, z), Vector3(0.3, 0.1, 0.3), C_METAL, false)                  # shower heads
	var door := box(o + Vector3(DECON_DOOR_X, 0, 0), Vector3(0.16, 1.4, 2.0), C_HAZARD_YELLOW)
	for dz in [-0.6, 0.0, 0.6]:
		box(Vector3(0, -0.7, dz), Vector3(0.18, 1.4, 0.18), Color(0.12, 0.12, 0.12), false, door)
	var shower := CPUParticles3D.new()
	shower.amount = 160
	shower.lifetime = 0.8
	shower.emitting = false
	shower.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	shower.emission_box_extents = Vector3(1.2, 0.1, 2.5)
	shower.direction = Vector3(0, -1, 0)
	shower.spread = 8.0
	shower.initial_velocity_min = 2.0
	shower.initial_velocity_max = 3.0
	var drop := QuadMesh.new()
	drop.size = Vector2(0.04, 0.12)
	var dm := StandardMaterial3D.new()
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(0.7, 0.9, 1.0, 0.7)
	drop.material = dm
	shower.mesh = drop
	shower.position = o + Vector3(-6.5, 2.3, 0)
	root.add_child(shower)

	# --- Living area (clean)
	interactable(o + Vector3(-2.2, 0, -4.2), "Pantry", Callable(Game, "use_pantry"), Vector3(2.2, 1.8, 0.8), C_WOOD, Callable(Game, "label_pantry"))
	interactable(o + Vector3(2.4, 0, -3.4), "Bed  [sleep 8 h]", Callable(main, "sleep_in_bed"), Vector3(1.1, 0.5, 2.1), Color(0.45, 0.50, 0.38))
	interactable(o + Vector3(0, 0, 4.5), "Status board", Callable(main, "open_board"), Vector3(2.2, 1.2, 0.2), Color(0.25, 0.70, 0.40), Callable(), 0.8)
	container(o + Vector3(2.8, 0, 4.2), "Storage locker", Game.locker, Vector3(1.4, 1.2, 0.8), C_METAL)
	container(o + Vector3(-3.0, 0, -2.4), "Equipment chest", Game.chest, Vector3(1.3, 0.7, 0.7), Color(0.30, 0.38, 0.26))
	box(o + Vector3(-0.5, 0, -0.8), Vector3(1.4, 0.8, 0.9), C_WOOD)                            # table
	box(o + Vector3(-1.6, 0, -0.8), Vector3(0.5, 0.5, 0.5), C_WOOD)                            # stool
	box(o + Vector3(-3.0, 0, 3.6), Vector3(0.6, 0.9, 0.6), Color(0.32, 0.28, 0.25))            # radio set

	# --- Machine room
	# Every machine opens the inspection panel (main.open_machine -> ui/machine_panel.gd)
	interactable(o + Vector3(8, 0, -3.8), "Generator", Callable(main, "open_machine").bind("generator"), Vector3(2.2, 1.4, 1.2), Color(0.32, 0.42, 0.30), Callable(Game, "machine_label").bind("generator"))
	interactable(o + Vector3(8, 0, 3.9), "Air filtration", Callable(main, "open_machine").bind("air"), Vector3(1.6, 1.2, 0.9), Color(0.60, 0.62, 0.60), Callable(Game, "machine_label").bind("air"))
	interactable(o + Vector3(10.6, 0, -2.3), "Water system", Callable(main, "open_machine").bind("water"), Vector3(1.4, 1.2, 2.0), Color(0.36, 0.50, 0.62), Callable(Game, "machine_label").bind("water"))

	# --- Medical bay: cot (treat / rest), cabinet with supplies, sink, IV stand
	med_cot = interactable(o + MED_COT, "Medical cot  [treat · rest]", Callable(main, "open_med_cot"), Vector3(1.1, 0.6, 2.2), Color(0.80, 0.82, 0.78))
	box(o + MED_COT + Vector3(0, 0.6, -0.8), Vector3(1.0, 0.12, 0.5), Color(0.92, 0.92, 0.88), false)   # pillow
	container(o + Vector3(17.3, 0, 2.6), "Medical cabinet", Game.med_cabinet, Vector3(0.6, 1.8, 1.4), Color(0.85, 0.86, 0.82))
	box(o + Vector3(17.4, 1.85, 2.6), Vector3(0.05, 0.3, 0.3), Color(0.8, 0.15, 0.12), false)          # red cross
	box(o + Vector3(13.4, 0, 4.4), Vector3(1.2, 0.9, 0.5), C_METAL)                                     # sink
	cylinder(o + MED_COT + Vector3(0.9, 0, 0.6), 0.04, 1.8, C_METAL, false)                             # IV stand
	interactable(o + Vector3(5.4, 0, 4.2), "Battery bank", Callable(main, "open_machine").bind("battery"), Vector3(1.8, 1.0, 0.8), Color(0.22, 0.24, 0.22), Callable(Game, "machine_label").bind("battery"))
	interactable(o + Vector3(10.6, 0, -4.4), "Breaker panel", Callable(main, "open_machine").bind("breakers"), Vector3(1.4, 1.2, 0.4), C_METAL, Callable(Game, "label_breakers"))
	box(o + Vector3(5.2, 0, -4.4), Vector3(1.0, 1.0, 0.6), Color(0.62, 0.22, 0.15))            # fuel drum
	# Workbench: crafting and improvised parts (ui/craft_panel.gd)
	workbench = interactable(o + Vector3(6.2, 0, 2.2), "Workbench  [craft]", Callable(main, "open_workbench"), Vector3(2.2, 0.9, 0.9), Color(0.44, 0.34, 0.22))
	box(o + Vector3(5.6, 0.9, 2.3), Vector3(0.5, 0.25, 0.35), Color(0.55, 0.15, 0.12), false)   # vice
	box(o + Vector3(6.9, 0.9, 2.1), Vector3(0.6, 0.12, 0.4), C_METAL, false)                     # tools

	var lights: Array = []
	var amber := Color(1.0, 0.78, 0.52)
	lights.append(omni(o + Vector3(-11.5, 2.8, 0), Color(0.95, 0.92, 0.85), 1.3, 8.0))
	lights.append(omni(o + Vector3(-6.5, 2.8, 0), Color(0.85, 0.95, 1.0), 1.2, 8.0))
	lights.append(omni(o + Vector3(-1.5, 2.8, -1), amber, 1.6, 10.0))
	lights.append(omni(o + Vector3(2.0, 2.8, 1.5), amber, 1.2, 9.0))
	lights.append(omni(o + Vector3(8, 2.8, 0), amber, 1.5, 10.0))
	lights.append(omni(o + Vector3(15, 2.8, 0), Color(0.88, 0.95, 1.0), 1.4, 8.0))
	var emergency := omni(o + Vector3(0, 2.4, 0), Color(1.0, 0.1, 0.05), 0.0, 16.0)
	var decon_light := omni(o + Vector3(DECON_DOOR_X - 0.6, 1.9, 0), Color(1, 0.2, 0.1), 1.5, 3.0)
	return {"lights": lights, "emergency": emergency, "decon_door": door, "decon_light": decon_light, "shower": shower}


# ---------------------------------------------------------------- surface

## Returns {"door_left", "door_right" (hinge pivots), "smoke" (exhaust), "glow" (stairwell light)}.
func build_surface(main: Node) -> Dictionary:
	_ground_with_hole(STAIRWELL)
	for s in [-1.0, 1.0]:
		invisible_wall(Vector3(s * (WORLD_HALF + 1), 2, 0), Vector3(1, 6, WORLD_HALF * 2 + 4))
		invisible_wall(Vector3(0, 2, s * (WORLD_HALF + 1)), Vector3(WORLD_HALF * 2 + 4, 6, 1))
	# Roads: the main east-west road, the north-south road, and tracks to the outlying places
	box(Vector3(0, -0.19, 5), Vector3(WORLD_HALF * 2, 0.2, 6), C_ROAD, false)
	box(Vector3(-12, -0.19, 0), Vector3(6, 0.2, WORLD_HALF * 2), C_ROAD, false)
	box(Vector3(-56, -0.18, 70), Vector3(88, 0.2, 5), C_ROAD.lightened(0.08), false)       # farm road
	box(Vector3(-80, -0.18, -25), Vector3(5, 0.2, 60), C_ROAD.lightened(0.08), false)      # camp road
	box(Vector3(62, -0.18, -22), Vector3(4, 0.2, 54), Color(0.33, 0.29, 0.24), false)      # forest track
	map_roads = [Rect2(-WORLD_HALF, 2, WORLD_HALF * 2, 6), Rect2(-15, -WORLD_HALF, 6, WORLD_HALF * 2),
		Rect2(-100, 67.5, 88, 5), Rect2(-82.5, -55, 5, 60), Rect2(60, -49, 4, 54)]
	map_zones.append({"name": "TOWN", "rect": Rect2(-50, -45, 100, 95), "color": Color(0.55, 0.50, 0.40)})

	var door := _blockhouse(main)
	_blocked.append(Rect2(-10, -15, 20, 24))

	# Hazard zones: (centre, radius, extra mSv/h at the core, extra dust)
	hazard_zone(Vector3(35, 0, -25), 14.0, 12.0, 1.5)     # around the clinic
	hazard_zone(Vector3(-38, 0, 35), 16.0, 40.0, 2.5)     # industrial hot zone
	hazard_zone(Vector3(12, 0, 22), 5.0, 25.0, 1.0)       # a single hot spot in the open

	# Buildings
	building(Vector3(18, 0, -12), 8, 6, "house", "south")
	building(Vector3(24, 0, 16), 7, 6, "house", "north")
	building(Vector3(-24, 0, 16), 8, 7, "house", "north")
	building(Vector3(-26, 0, -18), 10, 7, "garage", "south")
	building(Vector3(35, 0, -25), 10, 8, "clinic", "south")
	building(Vector3(-38, 0, 35), 14, 10, "industrial", "north")
	building(Vector3(40, 0, 35), 9, 7, "garage", "north")
	building(Vector3(0, 0, 29), 10, 8, "police", "north")         # gun locker: the best place for weapons

	_forest()
	_farm()
	_gas_station()
	_raider_camp()
	_scatter()
	return door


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


## The bunker's above-ground entrance: a brutalist concrete blockhouse with a two-leaf blast door,
## an entry hall and a stairwell going down.
func _blockhouse(main: Node) -> Dictionary:
	var c := BLOCKHOUSE_CENTRE
	var front_z := c.z + BLOCKHOUSE_D / 2.0
	roofed_building(c, BLOCKHOUSE_W, BLOCKHOUSE_D, BLOCKHOUSE_H, C_CONCRETE, "south", BLAST_DOOR_W, BLAST_DOOR_H)
	# Hazard stripe over the door
	box(Vector3(0, BLAST_DOOR_H + 0.15, front_z + 0.17), Vector3(BLAST_DOOR_W + 0.6, 0.25, 0.04), C_HAZARD_YELLOW, false, roofed[-1]["near"])

	# Stairwell
	var floor_y := -STAIR_STEPS * STAIR_RISE
	var base_y := floor_y - 0.3
	var rail_h := 1.0 - base_y                       # railings rise 1 m above the hall floor
	var zc := STAIRWELL.get_center().y
	var depth := STAIRWELL.size.y
	box(Vector3(-1.4, base_y, zc), Vector3(0.3, rail_h, depth + 0.3), C_CONCRETE.darkened(0.1))
	box(Vector3(1.4, base_y, zc), Vector3(0.3, rail_h, depth + 0.3), C_CONCRETE.darkened(0.1))
	box(Vector3(0, base_y, STAIRWELL.position.y - 0.15), Vector3(3.1, rail_h, 0.3), C_CONCRETE.darkened(0.1))
	box(Vector3(0, base_y, zc), Vector3(2.5, 0.3, depth), C_BUNKER_FLOOR)
	for i in STAIR_STEPS:
		var top := -(i + 1) * STAIR_RISE
		var z := STAIRWELL.end.y - (i + 0.5) * STAIR_RUN
		box(Vector3(0, base_y, z), Vector3(2.5, top - base_y, STAIR_RUN), C_CONCRETE.darkened(0.05 + i * 0.04))
	box(Vector3(0, floor_y, STAIRWELL.position.y + 0.02), Vector3(1.4, 2.2, 0.05), Color(0.02, 0.02, 0.02), false)
	omni(Vector3(0, floor_y + 1.4, STAIRWELL.position.y + 0.8), Color(1.0, 0.72, 0.45), 1.8, 5.0)
	box(Vector3(0, 0.01, STAIRWELL.end.y + 0.35), Vector3(2.5, 0.02, 0.5), C_HAZARD_YELLOW, false)
	# You never fall in: the top of the stairs is blocked, going down is a scripted walk (E).
	invisible_wall(Vector3(0, 1.5, STAIRWELL.end.y - 0.15), Vector3(2.5, 3.0, 0.2))
	trigger(STAIRS_TOP + Vector3(0, 0.4, 0), "Stairs down to the bunker  [E descend]", Callable(main, "descend"), 1.5)

	# Hall interior: lockers, bench, work lamp
	box(Vector3(-5.6, 0, c.z - BLOCKHOUSE_D / 2.0 + 0.6), Vector3(2.2, 2.0, 0.6), C_METAL)
	box(Vector3(-5.8, 0, c.z + 1.5), Vector3(0.6, 0.45, 2.4), C_WOOD)
	box(Vector3(5.2, 0, c.z - BLOCKHOUSE_D / 2.0 + 0.6), Vector3(2.6, 1.0, 0.6), Color(0.40, 0.42, 0.36))
	omni(Vector3(0, 2.8, c.z + 1.0), Color(1.0, 0.85, 0.65), 1.6, 9.0)

	# Exterior: sandbags, exhaust stack, radio mast
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 3.2, 0, front_z + 1.0), Vector3(1.6, 0.5, 0.8), Color(0.50, 0.46, 0.34))
		box(Vector3(sx * 3.2, 0.5, front_z + 1.0), Vector3(1.4, 0.4, 0.7), Color(0.46, 0.42, 0.31), false)
	cylinder(Vector3(5.6, 0, c.z - 3.5), 0.3, BLOCKHOUSE_H + 1.8, C_METAL)
	# Signature: exhaust smoke from the stack while the generator runs, light up the stairwell
	var smoke := CPUParticles3D.new()
	smoke.amount = 60
	smoke.lifetime = 5.0
	smoke.position = Vector3(5.6, BLOCKHOUSE_H + 1.9, c.z - 3.5)
	smoke.direction = Vector3(0.4, 1, 0.2)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.4
	smoke.gravity = Vector3(0.35, 0.15, 0.1)
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.6
	var puff := QuadMesh.new()
	puff.size = Vector2(0.7, 0.7)
	var pm := StandardMaterial3D.new()
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.albedo_color = Color(0.42, 0.42, 0.40, 0.5)
	puff.material = pm
	smoke.mesh = puff
	root.add_child(smoke)
	var glow := omni(Vector3(0, 1.2, STAIRWELL.end.y - 1.2), Color(1.0, 0.72, 0.42), 2.2, 7.0)
	cylinder(Vector3(-8.5, 0, c.z - 4.5), 0.08, 7.0, C_METAL)

	# Two blast door leaves on hinge pivots; main.gd swings them open with a tween
	var steel := Color(0.32, 0.38, 0.30)
	var half := BLAST_DOOR_W / 2.0
	var left := Node3D.new()
	left.position = Vector3(-half, 0, front_z)
	root.add_child(left)
	box(Vector3(half / 2.0, 0, 0), Vector3(half, BLAST_DOOR_H, 0.25), steel, true, left)
	box(Vector3(half / 2.0, 1.2, 0.13), Vector3(half, 0.2, 0.02), C_HAZARD_YELLOW, false, left)
	var right := Node3D.new()
	right.position = Vector3(half, 0, front_z)
	root.add_child(right)
	box(Vector3(-half / 2.0, 0, 0), Vector3(half, BLAST_DOOR_H, 0.25), steel, true, right)
	box(Vector3(-half / 2.0, 1.2, 0.13), Vector3(half, 0.2, 0.02), C_HAZARD_YELLOW, false, right)
	trigger(Vector3(0, 0.5, front_z), "", Callable(main, "use_blast_door"), 2.4, Callable(main, "label_blast_door"))
	return {"door_left": left, "door_right": right, "smoke": smoke, "glow": glow}


func hazard_zone(centre: Vector3, r: float, rad: float, dust: float) -> void:
	Game.hazard_zones.append({"pos": centre, "r": r, "rad": rad, "dust": dust})
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = 0.02
	disc.radial_segments = 48
	# Two faint layers: a wide sickly stain and a stronger core, instead of one flat disc
	mesh_node(disc, mat(Color(0.55, 0.70, 0.25), 0.0, 0.05), centre + Vector3(0, 0.03, 0))
	var core := CylinderMesh.new()
	core.top_radius = r * 0.5
	core.bottom_radius = r * 0.5
	core.height = 0.02
	core.radial_segments = 40
	mesh_node(core, mat(Color(0.60, 0.80, 0.25), 0.0, 0.07), centre + Vector3(0, 0.04, 0))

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
	map_buildings.append({"rect": Rect2(centre.x - w / 2.0, centre.z - d / 2.0, w, d), "kind": kind})
	box(centre + Vector3(0, -0.17, 0), Vector3(w, 0.2, d), Color(0.46, 0.42, 0.38), false)
	var wall_color := C_BRICK
	var h := 2.8
	match kind:
		"industrial":
			wall_color = Color(0.48, 0.50, 0.52)
			h = 3.6
		"clinic":
			wall_color = Color(0.72, 0.72, 0.68)
		"garage":
			h = 3.2
		"ranger":
			wall_color = Color(0.42, 0.33, 0.24)
		"gas_station":
			wall_color = Color(0.70, 0.68, 0.62)
			h = 3.0
		"barn":
			wall_color = Color(0.48, 0.20, 0.16)
			h = 4.4
		"police":
			wall_color = Color(0.40, 0.45, 0.55)
			h = 3.2
	roofed_building(centre, w, d, h, wall_color, door)
	omni(centre + Vector3(0, h - 0.4, 0), Color(0.85, 0.88, 0.85), 0.6, maxf(w, d))   # daylight through windows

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
			var cv := base_contam * rng.randf_range(0.7, 1.3) + rng.randf() * 0.03
			items.append(Game.make_item(id, cv))
		loot_containers.append(container(pos, String(names[i % names.size()]), items, Vector3(1.2, 1.2, 0.7), C_WOOD))


func dead_tree(p: Vector3, red: bool) -> void:
	var h := rng.randf_range(2.2, 3.6) if not red else rng.randf_range(3.2, 5.0)
	var bark := Color(0.30, 0.27, 0.24) if not red else Color(0.36, 0.19, 0.13)
	cylinder(p, 0.16 if not red else 0.2, h, bark)
	var branch := box(p + Vector3(0.3, h * 0.6, 0), Vector3(0.9, 0.08, 0.08), bark, false)
	branch.rotation.z = 0.6
	if red:
		# Dead needles still hanging on: the rust-red crowns of the "red forest"
		if crown_mat == null:
			crown_mat = StandardMaterial3D.new()
			crown_mat.albedo_color = Color(0.56, 0.25, 0.14)
			crown_mat.roughness = 0.95
			crown_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		var bm := BoxMesh.new()
		bm.size = Vector3(1.6, 1.6, 1.6) * rng.randf_range(0.8, 1.15)
		var crown := mesh_node(bm, crown_mat, p + Vector3(0, h - 1.4 + 0.8, 0))
		crown.rotation.y = rng.randf() * TAU


## North-east: red dead pines, radiation trapped in the canopy, a ranger station.
func _forest() -> void:
	map_zones.append({"name": "RED FOREST", "rect": FOREST, "color": Color(0.62, 0.28, 0.16)})
	box(Vector3(FOREST.get_center().x, -0.185, FOREST.get_center().y), Vector3(FOREST.size.x, 0.2, FOREST.size.y), Color(0.33, 0.24, 0.18), false)
	var station := Vector3(82, 0, -80)
	building(station, 8, 6, "ranger", "south")
	for i in 5:
		var c := Vector3(rng.randf_range(FOREST.position.x + 8, FOREST.end.x - 8), 0, rng.randf_range(FOREST.position.y + 8, FOREST.end.y - 8))
		hazard_zone(c, rng.randf_range(5.0, 8.0), rng.randf_range(18.0, 32.0), 1.0)
	_blocked.append(FOREST)
	var placed := 0
	var tries := 0
	while placed < 150 and tries < 1500:
		tries += 1
		var p := Vector3(rng.randf_range(FOREST.position.x + 1, FOREST.end.x - 1), 0, rng.randf_range(FOREST.position.y + 1, FOREST.end.y - 1))
		if absf(p.x - station.x) < 7 and absf(p.z - station.z) < 6:
			continue
		if absf(p.x - 62) < 3:                        # keep the track clear
			continue
		dead_tree(p, true)
		placed += 1


## South-west: farmhouse, barn, silo, fences.
func _farm() -> void:
	map_zones.append({"name": "FARM", "rect": FARM, "color": Color(0.55, 0.50, 0.30)})
	_blocked.append(FARM)
	building(Vector3(-68, 0, 60), 9, 7, "farmhouse", "south")
	building(Vector3(-88, 0, 61), 12, 9, "barn", "south")
	cylinder(Vector3(-95, 0, 76), 2.0, 7.5, Color(0.55, 0.55, 0.52))
	for i in 9:                                       # broken fence along the road
		if i == 4:
			continue
		box(Vector3(-98 + i * 4.6, 0, 66.6), Vector3(3.8, 0.9, 0.15), C_WOOD.darkened(0.2))


## East road: a small station shop and its pumps.
func _gas_station() -> void:
	map_zones.append({"name": "GAS STATION", "rect": Rect2(GAS_STATION.x - 9, GAS_STATION.z - 6, 18, 16), "color": Color(0.70, 0.62, 0.35)})
	building(GAS_STATION, 8, 6, "gas_station", "south")
	_blocked.append(Rect2(GAS_STATION.x - 10, GAS_STATION.z - 6, 20, 16))
	for x in [-3.0, 3.0]:
		box(GAS_STATION + Vector3(x, 0, 6.5), Vector3(0.8, 1.6, 0.6), Color(0.75, 0.20, 0.15))
	cylinder(GAS_STATION + Vector3(6.5, 0, 6.5), 0.1, 5.0, C_METAL)
	box(GAS_STATION + Vector3(6.5, 4.4, 6.5), Vector3(1.8, 1.0, 0.15), Color(0.85, 0.70, 0.20), false)


## North-west: the Scrappers' camp. Rusted sheet walls, tents, barrels, a fire, good loot.
func _raider_camp() -> void:
	var c := RAIDER_CAMP
	map_zones.append({"name": "RAIDER CAMP", "rect": Rect2(c.x - 12, c.z - 10, 24, 20), "color": Color(0.80, 0.25, 0.20), "hidden": true})
	_blocked.append(Rect2(c.x - 14, c.z - 12, 28, 24))
	var rust := Color(0.45, 0.28, 0.18)
	walls(c, 22, 18, 1.6, rust, ["south", "east"], 4.0)
	for t in [Vector3(-6, 0, -4), Vector3(0, 0, -5), Vector3(6, 0, -3)]:
		box(c + t, Vector3(3.0, 1.5, 2.4), Color(0.38, 0.36, 0.26))
	for b in [Vector3(-9, 0, 6), Vector3(-8, 0, 7), Vector3(9, 0, -7), Vector3(8.6, 0, 5)]:
		cylinder(c + b, 0.4, 1.0, Color(0.30, 0.34, 0.30))
	box(c + Vector3(0, 0, 2), Vector3(1.2, 0.3, 1.2), Color(0.20, 0.18, 0.16))       # fire pit
	camp_fire = omni(c + Vector3(0, 1.0, 2), Color(1.0, 0.55, 0.25), 2.5, 11.0)
	var names := ["Ammo crate", "Stolen supplies", "Scrap pile"]
	for i in 3:
		var pos := c + Vector3(-7 + i * 7, 0, -7.6)
		var items: Array = []
		for id in DB.roll("raider_camp", rng.randi_range(3, 5), rng):
			items.append(Game.make_item(id, rng.randf() * 0.04))
		loot_containers.append(container(pos, names[i], items, Vector3(1.4, 1.0, 0.8), Color(0.35, 0.30, 0.20)))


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
	for i in 120:
		dead_tree(_free_spot(), false)
	# Car wrecks
	for i in 28:
		var p := _free_spot()
		var car := Node3D.new()
		car.position = p
		car.rotation.y = rng.randf() * TAU
		root.add_child(car)
		var rust := Color(rng.randf_range(0.45, 0.6), rng.randf_range(0.30, 0.38), 0.24)
		box(Vector3.ZERO, Vector3(4.0, 0.9, 1.8), rust, true, car)
		box(Vector3(-0.3, 0.9, 0), Vector3(2.0, 0.6, 1.6), rust.darkened(0.25), false, car)
	# Rubble
	for i in 80:
		var p := _free_spot()
		var s := rng.randf_range(0.4, 1.2)
		var r := box(p, Vector3(s, s * 0.5, s * 0.8), C_CONCRETE.darkened(rng.randf() * 0.3), true)
		r.rotation.y = rng.randf() * TAU
