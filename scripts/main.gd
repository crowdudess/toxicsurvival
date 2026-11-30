extends Node3D
## Phase 0 grey-box: bunker <-> surface loop with filter clock, scavenging, weight and decon.
## Builds the world, camera, lighting and UI from code, then routes input and per-frame exposure.

const WorldBuilder = preload("res://scripts/world_builder.gd")
const Player = preload("res://scripts/player.gd")
const Interactable = preload("res://scripts/interactable.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Geiger = preload("res://scripts/geiger.gd")
const Ghoul = preload("res://scripts/ghoul.gd")
const DB = preload("res://scripts/item_db.gd")

## Ghoul nests: industrial hot zone, clinic, the open hot spot, outside some houses/garages.
const GHOUL_SPOTS := [
	Vector3(-34, 0.1, 28), Vector3(-42, 0.1, 30), Vector3(-36, 0.1, 43),
	Vector3(30, 0.1, -18), Vector3(41, 0.1, -19), Vector3(14, 0.1, 25),
	Vector3(24, 0.1, 10), Vector3(-26, 0.1, -12), Vector3(40, 0.1, 29), Vector3(-24, 0.1, 9),
]

const DOOR_OPEN_ANGLE := 100.0                      # degrees each blast-door leaf swings outward
const DOOR_SWING_TIME := 1.6
const SHOWER_TIME := 3.0
const DECON_DOOR_SLIDE := 1.9                       # how far the automatic door slides into the wall

var builder: WorldBuilder
var player: Player
var camera: Camera3D
var hud: Hud
var nearest: Interactable = null

var _world_env: WorldEnvironment
var _env_surface: Environment
var _env_bunker: Environment
var _sun: DirectionalLight3D
var _post: ShaderMaterial
var _ash: CPUParticles3D
var _bunker_lights: Array = []
var _emergency: OmniLight3D
var _flicker_t := 0.0
var _door_left: Node3D
var _door_right: Node3D
var _door_open := false
var _door_moving := false
var _decon_door: Node3D
var _decon_door_closed_z := 0.0
var _decon_light: OmniLight3D
var _shower: CPUParticles3D
var _shower_left := 0.0
var _decon_hold := 0.0                              # keeps the automatic door open after a cycle
var _locked_warned := false
var _brightness := 1.15
var ghouls: Array = []
var _noise_t := 0.0
var _hand: MeshInstance3D
var _hand_kind := "?"
var _filter_on := true


func _ready() -> void:
	Game.reset()
	builder = WorldBuilder.new(self)
	_setup_environment()
	var door := builder.build_surface(self)
	_door_left = door["door_left"]
	_door_right = door["door_right"]
	var b := builder.build_bunker(self)
	_bunker_lights = b["lights"]
	_emergency = b["emergency"]
	_decon_door = b["decon_door"]
	_decon_door_closed_z = _decon_door.position.z
	_decon_light = b["decon_light"]
	_shower = b["shower"]
	_spawn_player()
	_spawn_ghouls()
	_setup_camera()
	add_child(Geiger.new())
	hud = Hud.new()
	hud.main = self
	add_child(hud)
	Game.decon_done.connect(_on_decon_done)
	_enter_zone("bunker", WorldBuilder.BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	_apply_post()
	Game.say("Day 1. The radio is silent. Check the status board, then gear up.")
	Game.say("WASD move · Shift sprint · E use · I/Tab inventory · Q grab needed · F swap filter")
	Game.say("Combat: click/Space attack (aims at mouse) · 1 crowbar · 2 pistol · R reload · H bandage")
	Game.say("Display: [ / ] brightness · F2 toggle the retro filter")


# ---------------------------------------------------------------- setup

func _setup_environment() -> void:
	_env_surface = Environment.new()
	_env_surface.background_mode = Environment.BG_COLOR
	_env_surface.background_color = Color(0.55, 0.57, 0.55)
	_env_surface.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_surface.ambient_light_color = Color(0.72, 0.76, 0.76)
	_env_surface.ambient_light_energy = 1.1
	_env_surface.fog_enabled = true
	_env_surface.fog_light_color = Color(0.66, 0.70, 0.66)
	_env_surface.fog_density = 0.004
	_env_surface.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env_surface.tonemap_exposure = 1.15

	_env_bunker = Environment.new()
	_env_bunker.background_mode = Environment.BG_COLOR
	_env_bunker.background_color = Color(0.04, 0.04, 0.04)
	_env_bunker.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_bunker.ambient_light_color = Color(0.60, 0.55, 0.48)
	_env_bunker.ambient_light_energy = 0.9
	_env_bunker.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env_bunker.tonemap_exposure = 1.15

	_world_env = WorldEnvironment.new()
	_world_env.environment = _env_surface
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-28, -30, 0)
	_sun.light_color = Color(1.0, 0.95, 0.85)
	_sun.light_energy = 1.6
	_sun.shadow_enabled = true
	add_child(_sun)

	# Post-process layer (under the HUD, which lives on layer 2)
	var layer := CanvasLayer.new()
	layer.layer = 0
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post = ShaderMaterial.new()
	_post.shader = load("res://shaders/post.gdshader")
	rect.material = _post
	layer.add_child(rect)
	add_child(layer)

	# Falling ash that follows the player on the surface
	_ash = CPUParticles3D.new()
	_ash.amount = 400
	_ash.lifetime = 7.0
	_ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ash.emission_box_extents = Vector3(18, 0.1, 18)
	_ash.direction = Vector3(0.3, -1, 0.2)
	_ash.spread = 15.0
	_ash.initial_velocity_min = 0.6
	_ash.initial_velocity_max = 1.2
	_ash.gravity = Vector3(0.2, -0.3, 0.1)
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var qm := StandardMaterial3D.new()
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.albedo_color = Color(0.75, 0.75, 0.72)
	q.material = qm
	_ash.mesh = q
	add_child(_ash)


func _spawn_player() -> void:
	player = Player.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	player.add_child(cs)

	var body := CapsuleMesh.new()
	body.radius = 0.3
	body.height = 1.7
	builder.mesh_node(body, builder.mat(Color(0.38, 0.40, 0.28)), Vector3(0, 0.85, 0), player)
	var head := SphereMesh.new()
	head.radius = 0.18
	head.height = 0.36
	builder.mesh_node(head, builder.mat(Color(0.16, 0.16, 0.16)), Vector3(0, 1.55, 0.08), player)
	var canister := CylinderMesh.new()
	canister.top_radius = 0.07
	canister.bottom_radius = 0.07
	canister.height = 0.16
	var c := builder.mesh_node(canister, builder.mat(Color(0.75, 0.62, 0.15)), Vector3(0, 1.45, 0.28), player)
	c.rotation.x = PI / 2.0
	var pack := BoxMesh.new()
	pack.size = Vector3(0.45, 0.5, 0.25)
	builder.mesh_node(pack, builder.mat(Color(0.32, 0.25, 0.18)), Vector3(0, 1.15, -0.28), player)
	_hand = MeshInstance3D.new()
	_hand.position = Vector3(0.32, 1.0, 0.25)
	player.add_child(_hand)
	add_child(player)


func _spawn_ghouls() -> void:
	for p in GHOUL_SPOTS:
		var g := Ghoul.new()
		g.target = player
		g.position = p
		g.died.connect(_on_ghoul_died)
		add_child(g)
		ghouls.append(g)


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18.0
	camera.near = 0.1
	camera.far = 200.0
	camera.rotation_degrees = Vector3(-35.264, 45.0, 0.0)
	add_child(camera)
	camera.current = true
	player.camera = camera


func _cam_target() -> Vector3:
	return player.global_position + Vector3(0, 0.8, 0) + camera.global_transform.basis.z * 40.0


# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	Game.advance(delta)
	camera.global_position = camera.global_position.lerp(_cam_target(), clampf(delta * 8.0, 0.0, 1.0))
	_update_exposure(delta)
	_update_lights(delta)
	_update_decon(delta)
	_update_roofs()
	_update_noise(delta)
	_update_hand()
	_cleanup_piles()
	_update_nearest()
	_ash.global_position = player.global_position + Vector3(0, 8, 0)


func _update_exposure(delta: float) -> void:
	if Game.dead:
		return
	if Game.zone == "surface":
		var c := Game.surface_conditions(player.global_position)
		Game.indoors = _is_indoors()
		var rad := c.x * (Game.INDOOR_RAD_FACTOR if Game.indoors else 1.0) + _ghoul_rad(player.global_position)
		var dust := c.y * (Game.INDOOR_DUST_FACTOR if Game.indoors else 1.0)
		Game.surface_tick(delta, rad, dust, player.exertion(), player.mask_open)
	else:
		Game.bunker_tick(delta, _bunker_local_x() > WorldBuilder.DECON_DOOR_X)


func _update_lights(delta: float) -> void:
	_flicker_t += delta
	var powered := Game.power_on
	for l in _bunker_lights:
		var light: OmniLight3D = l
		light.visible = powered
	_env_bunker.ambient_light_energy = 0.9 if powered else 0.3
	# Red emergency light pulses on battery when power is out
	_emergency.light_energy = 0.0 if powered else 0.8 + 0.6 * sin(_flicker_t * 4.0)


func _bunker_local_x() -> float:
	return player.global_position.x - WorldBuilder.BUNKER_ORIGIN.x


## Automatic door between the decon chamber and the living area.
## From the dirty side it only opens once you're clean; from the clean side it always opens.
func _update_decon(delta: float) -> void:
	if _shower_left > 0.0:
		_shower_left -= delta
		if _shower_left <= 0.0:
			_shower.emitting = false
			player.scripted = false
			_decon_hold = 4.0
			Game.say("Decontamination complete. Door unlocked.")
	_decon_hold = maxf(_decon_hold - delta, 0.0)

	var door_pos := WorldBuilder.BUNKER_ORIGIN + Vector3(WorldBuilder.DECON_DOOR_X, 0, 0)
	var p := player.global_position
	var near := Game.zone == "bunker" and Vector2(p.x - door_pos.x, p.z - door_pos.z).length() < 2.4
	var clean_side := _bunker_local_x() > WorldBuilder.DECON_DOOR_X
	var allowed := (not Game.player_dirty or clean_side) and _shower_left <= 0.0
	var want_open := (near and allowed) or _decon_hold > 0.0

	if near and not allowed and _shower_left <= 0.0 and not _locked_warned:
		Game.say("DOOR LOCKED — decontamination required. Use the shower.")
	_locked_warned = near and not allowed

	var target := _decon_door_closed_z + (DECON_DOOR_SLIDE if want_open else 0.0)
	_decon_door.position.z = move_toward(_decon_door.position.z, target, delta * 2.5)
	_decon_light.light_color = Color(0.2, 1.0, 0.3) if allowed else Color(1.0, 0.15, 0.1)


func _on_decon_done() -> void:
	hud.close_all()
	player.cancel_action()
	player.scripted = true
	player.global_position = WorldBuilder.BUNKER_ORIGIN + Vector3(-6.5, 0.1, 0)
	_shower.emitting = true
	_shower_left = SHOWER_TIME
	Game.say("Showering... scrubbing the fallout off.")


## Hide roofs / upper walls so the camera can always see the player.
func _update_roofs() -> void:
	var surface := Game.zone == "surface"
	var p := Vector2(player.global_position.x, player.global_position.z)
	for b in builder.roofed:
		var rect: Rect2 = b["rect"]
		var inside := surface and rect.has_point(p)
		# "Behind" = north or west of the building, where it would hide the player from the camera
		var behind_zone := Rect2(rect.position - Vector2(6, 6), rect.size + Vector2(6, 6))
		var behind := surface and not inside and behind_zone.has_point(p)
		var near_node: Node3D = b["near"]
		var far_node: Node3D = b["far"]
		near_node.visible = not (inside or behind)
		far_node.visible = not behind


# ---------------------------------------------------------------- combat & noise

func _aim_dir() -> Vector3:
	var mp := get_viewport().get_mouse_position()
	var plane := Plane(Vector3.UP, player.global_position.y + 1.0)
	var hit = plane.intersects_ray(camera.project_ray_origin(mp), camera.project_ray_normal(mp))
	var dir := Vector3.ZERO
	if hit != null:
		var p: Vector3 = hit
		dir = p - player.global_position
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = player.global_transform.basis.z
		dir.y = 0.0
	return dir.normalized()


func _attack() -> void:
	if Game.dead or player.scripted or player.busy_left > 0.0 or player.attack_cd > 0.0:
		return
	if not Game.weapon_ready():
		Game.say("Nothing in hand. Press 1 (crowbar) or 2 (pistol).")
		return
	var w: Dictionary = DB.ITEMS[Game.equipped]
	var dir := _aim_dir()
	player.rotation.y = atan2(dir.x, dir.z)
	player.attack_cd = float(w["cooldown"])
	var origin := player.global_position + Vector3(0, 1.2, 0)

	if w["kind"] == "melee":
		_swing_hand()
		_noise(player.global_position, float(w["noise"]))
		for g in ghouls:
			if g.dead:
				continue
			var to: Vector3 = g.global_position - player.global_position
			to.y = 0.0
			if to.length() <= float(w["range"]) + 0.3 and dir.angle_to(to.normalized()) < deg_to_rad(55.0):
				g.hit(float(w["damage"]) * randf_range(0.85, 1.15))
		return

	if Game.pistol_mag <= 0:
		Game.say("Click. Empty — press R to reload.")
		return
	Game.pistol_mag -= 1
	_noise(player.global_position, float(w["noise"]))
	var end := origin + dir * float(w["range"])
	var q := PhysicsRayQueryParameters3D.create(origin, end)
	q.exclude = [player.get_rid()]
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	if not res.is_empty():
		end = res["position"]
		var col = res["collider"]
		if col != null and col.has_method("hit"):
			col.hit(float(w["damage"]))
	_tracer(origin, end)


func _tracer(a: Vector3, b: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, maxf(a.distance_to(b), 0.05))
	mi.mesh = bm
	mi.material_override = builder.mat(Color(1.0, 0.9, 0.5), 3.0)
	add_child(mi)
	mi.global_position = (a + b) / 2.0
	if a.distance_to(b) > 0.05:
		mi.look_at(b, Vector3.UP)
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.8, 0.4)
	flash.light_energy = 4.0
	flash.omni_range = 6.0
	add_child(flash)
	flash.global_position = a
	var tw := create_tween()
	tw.tween_interval(0.06)
	tw.tween_callback(mi.queue_free)
	tw.tween_callback(flash.queue_free)


func _swing_hand() -> void:
	_hand.rotation.x = -1.2
	var tw := create_tween()
	tw.tween_property(_hand, "rotation:x", 0.7, 0.12)
	tw.tween_property(_hand, "rotation:x", 0.0, 0.2)


func _update_hand() -> void:
	var k := Game.equipped if Game.weapon_ready() else ""
	if k == _hand_kind:
		return
	_hand_kind = k
	_hand.visible = k != ""
	var bm := BoxMesh.new()
	if k == "crowbar":
		bm.size = Vector3(0.05, 0.05, 0.8)
		_hand.material_override = builder.mat(Color(0.62, 0.16, 0.12))
	else:
		bm.size = Vector3(0.06, 0.12, 0.26)
		_hand.material_override = builder.mat(Color(0.12, 0.12, 0.12))
	_hand.mesh = bm


## Wakes ghouls within `radius` of `pos` (footsteps, swings, gunshots).
func _noise(pos: Vector3, radius: float) -> void:
	if Game.zone != "surface":
		return
	for g in ghouls:
		if not g.dead and g.global_position.distance_to(pos) < radius:
			g.hear(pos)


func _update_noise(delta: float) -> void:
	_noise_t -= delta
	if _noise_t > 0.0 or Game.zone != "surface" or not player.is_moving or player.scripted:
		return
	_noise_t = 0.5
	var r := 9.0 if player.is_sprinting else 3.5
	var enc := Game.encumbrance()
	if enc == "Heavy" or enc == "Overloaded":
		r += 2.5
	_noise(player.global_position, r)


## Living ghouls are radioactive: up to +10 mSv/h right next to one.
func _ghoul_rad(pos: Vector3) -> float:
	var r := 0.0
	for g in ghouls:
		if g.dead:
			continue
		var d: float = g.global_position.distance_to(pos)
		if d < 4.0:
			r += 10.0 * (1.0 - d / 4.0)
	return r


func _on_ghoul_died(g: Node3D) -> void:
	Game.say("The ghoul goes still. Its remains are hot.")
	var items: Array = []
	for id in DB.roll("ghoul", randi_range(0, 2), builder.rng):
		items.append(Game.make_item(id, randf_range(0.55, 0.9)))
	var it := Interactable.new()
	it.is_container = true
	it.container_name = "Ghoul remains"
	it.items = items
	it.radius = 1.6
	add_child(it)
	it.global_position = g.global_position + Vector3(0, 0.3, 0)


func _is_indoors() -> bool:
	var p := Vector2(player.global_position.x, player.global_position.z)
	for b in builder.roofed:
		var rect: Rect2 = b["rect"]
		if rect.has_point(p):
			return true
	return false


func _apply_post() -> void:
	_post.set_shader_parameter("brightness", _brightness)
	_post.set_shader_parameter("strength", 1.0 if _filter_on else 0.0)


func _update_nearest() -> void:
	nearest = null
	var best := INF
	for n in get_tree().get_nodes_in_group("interactable"):
		var it := n as Interactable
		var d := it.global_position.distance_to(player.global_position)
		if d < it.radius and d < best:
			best = d
			nearest = it


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		_attack()
	elif event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("reload"):
		if not Game.weapon_ready() or Game.equipped != "pistol":
			Game.say("Draw the pistol first (2).")
		elif Game.pistol_mag < 8:
			player.start_action("Reloading", 1.8, Callable(Game, "reload_pistol"))
	elif event.is_action_pressed("equip_melee"):
		Game.equip("crowbar")
	elif event.is_action_pressed("equip_gun"):
		Game.equip("pistol")
	elif event.is_action_pressed("use_bandage"):
		if Game.count_in(Game.inventory, "bandage") == 0:
			Game.say("No bandages.")
		else:
			player.start_action("Dressing the wound", 3.0, Callable(Game, "use_bandage"))
	elif event.is_action_pressed("inventory"):
		hud.toggle_inventory()
	elif event.is_action_pressed("swap_filter"):
		player.try_swap_filter()
	elif event.is_action_pressed("quick_loot"):
		if nearest and nearest.is_container:
			take_needed(nearest)
	elif event.is_action_pressed("close_panel"):
		hud.close_all()
	elif event.is_action_pressed("brightness_up"):
		_brightness = minf(_brightness + 0.1, 2.5)
		_apply_post()
		Game.say("Brightness %.1f" % _brightness)
	elif event.is_action_pressed("brightness_down"):
		_brightness = maxf(_brightness - 0.1, 0.5)
		_apply_post()
		Game.say("Brightness %.1f" % _brightness)
	elif event.is_action_pressed("toggle_filter"):
		_filter_on = not _filter_on
		_apply_post()
		Game.say("Retro filter %s" % ("on" if _filter_on else "off"))


func _interact() -> void:
	if nearest == null or Game.dead or player.scripted:
		return
	if nearest.is_container:
		hud.open_container(nearest)
	elif nearest.action.is_valid():
		nearest.action.call()


# ---------------------------------------------------------------- actions (called by interactables / UI)

func go_surface() -> void:
	if Game.mask_filter <= 0.0 and Game.spare_filters(Game.inventory) == 0:
		Game.say("WARNING: no usable mask filter. Going up without one is suicide.")
	player.start_action("Climbing the stairs", 2.0, Callable(self, "_climb_out"))


# ---------------------------------------------------------------- blockhouse: blast door & stairs

func label_blast_door() -> String:
	if _door_moving:
		return "Blast door — moving..."
	return "Blast door  [E close]" if _door_open else "Blast door  [E open]"


func use_blast_door() -> void:
	if _door_moving:
		return
	if _door_open:
		_swing_door(false)
	else:
		player.start_action("Unlocking the blast door", 1.2, Callable(self, "_swing_door").bind(true))


func _swing_door(open: bool) -> void:
	_door_moving = true
	var angle := deg_to_rad(DOOR_OPEN_ANGLE) if open else 0.0
	var tw := create_tween()
	tw.tween_property(_door_left, "rotation:y", -angle, DOOR_SWING_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_door_right, "rotation:y", angle, DOOR_SWING_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(Callable(self, "_door_done").bind(open))
	Game.say("Bolts retract. The blast door grinds open." if open else "The blast door grinds shut.")


func _door_done(open: bool) -> void:
	_door_open = open
	_door_moving = false


func descend() -> void:
	hud.close_all()
	player.scripted = true
	player.rotation.y = PI                       # face down the stairs (-z)
	var tw := create_tween()
	tw.tween_property(player, "global_position", WorldBuilder.STAIRS_TOP, 0.4)
	tw.tween_property(player, "global_position", WorldBuilder.STAIRS_BOTTOM, 2.2)
	tw.tween_callback(Callable(self, "_arrive_below"))


func _arrive_below() -> void:
	player.scripted = false
	_enter_zone("bunker", WorldBuilder.BUNKER_ORIGIN + WorldBuilder.ENTRY_SPAWN)


func _climb_out() -> void:
	_enter_zone("surface", WorldBuilder.STAIRS_BOTTOM)
	player.scripted = true
	player.rotation.y = 0.0                      # face up the stairs (+z)
	var tw := create_tween()
	tw.tween_property(player, "global_position", WorldBuilder.STAIRS_TOP, 2.2)
	tw.tween_callback(Callable(self, "_finish_climb"))


func _finish_climb() -> void:
	player.scripted = false
	if not _door_open:
		Game.say("You're in the blockhouse. Open the blast door to go outside.")


func open_decon() -> void:
	hud.open_decon()


func open_board() -> void:
	hud.show_board()


func sleep_in_bed() -> void:
	player.start_action("Lying down", 1.5, Callable(self, "_do_sleep"))


func _do_sleep() -> void:
	Game.bunker_tick(0.0, true)
	Game.sleep(8.0)


func take_needed(c: Interactable) -> void:
	var need := Game.needed_ids()
	var picks: Array = []
	for it in c.items:
		if need.has(it["id"]):
			picks.append(it)
	if picks.is_empty():
		Game.say("Nothing in here the bunker needs right now.")
		return
	player.start_action("Grabbing needed items", 0.6 * picks.size(), Callable(self, "_do_take").bind(picks, c.items))


## Dropped items land in a lootable pile at your feet (reused if one is already there).
func drop_items(items: Array) -> void:
	var pile = null
	for p in get_tree().get_nodes_in_group("pile"):
		if p.global_position.distance_to(player.global_position) < 1.8:
			pile = p
			break
	if pile == null:
		pile = Interactable.new()
		pile.is_container = true
		pile.container_name = "Dropped items"
		pile.items = []
		pile.radius = 1.6
		pile.add_to_group("pile")
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.3, 0.5)
		builder.mesh_node(bm, builder.mat(Color(0.50, 0.42, 0.28)), Vector3(0, -0.35, 0), pile)
		add_child(pile)
		pile.global_position = player.global_position + Vector3(0, 0.5, 0) + player.global_transform.basis.z * 0.7
	for it in items:
		Game.move_item(it, Game.inventory, pile.items)
	Game.say("Dropped %s on the ground." % (Game.item_name(items[0]) if items.size() == 1 else "%d items" % items.size()))


func _cleanup_piles() -> void:
	for p in get_tree().get_nodes_in_group("pile"):
		if p.items.is_empty() and p != hud.inventory.container:
			p.queue_free()


func _do_take(picks: Array, from: Array) -> void:
	for it in picks:
		Game.move_item(it, from, Game.inventory)
	Game.say("Took %d needed item(s)." % picks.size())


func _enter_zone(zone: String, pos: Vector3) -> void:
	Game.zone = zone
	player.global_position = pos
	player.velocity = Vector3.ZERO
	var surface := zone == "surface"
	_world_env.environment = _env_surface if surface else _env_bunker
	_sun.visible = surface
	_ash.visible = surface
	_ash.emitting = surface
	_post.set_shader_parameter("tint", Vector3(0.95, 1.0, 0.97) if surface else Vector3(1.06, 0.98, 0.9))
	_post.set_shader_parameter("desaturate", 0.35 if surface else 0.1)
	camera.global_position = _cam_target()
	hud.close_all()
	if surface:
		Game.say("Topside. The filter clock is running.")
	elif Game.player_dirty:
		Game.say("Entry room. Go through the decon chamber — the living-area door stays locked until you're clean.")
