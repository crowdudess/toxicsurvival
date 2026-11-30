extends Node3D
## Phase 0 grey-box: bunker <-> surface loop with filter clock, scavenging, weight and decon.
## Builds the world, camera, lighting and UI from code, then routes input and per-frame exposure.

const WorldBuilder = preload("res://scripts/world_builder.gd")
const Player = preload("res://scripts/player.gd")
const Interactable = preload("res://scripts/interactable.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Geiger = preload("res://scripts/geiger.gd")

const AIRLOCK_SPAWN := Vector3(-9.3, 0.1, 0)      # relative to the bunker origin
const DOOR_OPEN_ANGLE := 100.0                      # degrees each leaf swings outward
const DOOR_SWING_TIME := 1.6
const CLEAN_AREA_X := -4.0                          # bunker-local x beyond which is the living area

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
	_spawn_player()
	_setup_camera()
	add_child(Geiger.new())
	hud = Hud.new()
	hud.main = self
	add_child(hud)
	_enter_zone("bunker", WorldBuilder.BUNKER_ORIGIN + AIRLOCK_SPAWN)
	Game.say("Day 1. The radio is silent. Check the status board, then gear up.")
	Game.say("WASD move · Shift sprint · E use · I/Tab inventory · Q grab needed · F swap filter")


# ---------------------------------------------------------------- setup

func _setup_environment() -> void:
	_env_surface = Environment.new()
	_env_surface.background_mode = Environment.BG_COLOR
	_env_surface.background_color = Color(0.32, 0.34, 0.33)
	_env_surface.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_surface.ambient_light_color = Color(0.55, 0.62, 0.62)
	_env_surface.ambient_light_energy = 0.6
	_env_surface.fog_enabled = true
	_env_surface.fog_light_color = Color(0.50, 0.55, 0.52)
	_env_surface.fog_density = 0.012
	_env_surface.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	_env_bunker = Environment.new()
	_env_bunker.background_mode = Environment.BG_COLOR
	_env_bunker.background_color = Color(0.02, 0.02, 0.02)
	_env_bunker.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_bunker.ambient_light_color = Color(0.25, 0.20, 0.15)
	_env_bunker.ambient_light_energy = 0.35
	_env_bunker.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	_world_env = WorldEnvironment.new()
	_world_env.environment = _env_surface
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-28, -30, 0)
	_sun.light_color = Color(0.85, 0.82, 0.70)
	_sun.light_energy = 0.9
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
	add_child(player)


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
	_update_nearest()
	_ash.global_position = player.global_position + Vector3(0, 8, 0)


func _update_exposure(delta: float) -> void:
	if Game.dead:
		return
	if Game.zone == "surface":
		var c := Game.surface_conditions(player.global_position)
		Game.surface_tick(delta, c.x, c.y, player.exertion(), player.mask_open)
	else:
		var local_x := player.global_position.x - WorldBuilder.BUNKER_ORIGIN.x
		Game.bunker_tick(delta, local_x > CLEAN_AREA_X)


func _update_lights(delta: float) -> void:
	_flicker_t += delta
	var powered := Game.power_on
	for l in _bunker_lights:
		var light: OmniLight3D = l
		light.visible = powered
	# Red emergency light pulses on battery when power is out
	_emergency.light_energy = 0.0 if powered else 0.8 + 0.6 * sin(_flicker_t * 4.0)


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
	if event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("inventory"):
		hud.toggle_inventory()
	elif event.is_action_pressed("swap_filter"):
		player.try_swap_filter()
	elif event.is_action_pressed("quick_loot"):
		if nearest and nearest.is_container:
			take_needed(nearest)
	elif event.is_action_pressed("close_panel"):
		hud.close_all()


func _interact() -> void:
	if nearest == null or Game.dead or player.scripted:
		return
	if nearest.is_container:
		hud.open_container(nearest)
	elif nearest.action.is_valid():
		nearest.action.call()


# ---------------------------------------------------------------- actions (called by interactables / UI)

func go_surface() -> void:
	if Game.mask_filter <= 0.0 and Game.count_in(Game.inventory, "mask_filter") == 0:
		Game.say("WARNING: no usable mask filter. Going up without one is suicide.")
	player.start_action("Climbing the stairs", 2.0, Callable(self, "_climb_out"))


# ---------------------------------------------------------------- blast door & stairs

func label_blast_door() -> String:
	if _door_moving:
		return "Blast door — moving..."
	if _door_open:
		return "Stairs down to the bunker  [E descend]"
	return "Blast door  [E open]"


func use_blast_door() -> void:
	if _door_moving:
		return
	if _door_open:
		_descend()
	else:
		player.start_action("Unlocking the blast door", 1.2, Callable(self, "_swing_door").bind(true))


func _swing_door(open: bool, delay := 0.0) -> void:
	_door_moving = true
	var angle := deg_to_rad(DOOR_OPEN_ANGLE) if open else 0.0
	var tw := create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(_door_left, "rotation:y", -angle, DOOR_SWING_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(_door_right, "rotation:y", angle, DOOR_SWING_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(Callable(self, "_door_done").bind(open))
	if open:
		Game.say("Bolts retract. The blast door grinds open.")


func _door_done(open: bool) -> void:
	_door_open = open
	_door_moving = false
	if not open and Game.zone == "surface":
		Game.say("The blast door seals behind you.")


func _descend() -> void:
	hud.close_all()
	player.scripted = true
	player.rotation.y = PI                       # face down the stairs (-z)
	var tw := create_tween()
	tw.tween_property(player, "global_position", WorldBuilder.STAIRS_TOP, 0.5)
	tw.tween_property(player, "global_position", WorldBuilder.STAIRS_BOTTOM, 2.2)
	tw.tween_callback(Callable(self, "_arrive_below"))


func _arrive_below() -> void:
	# The door closes behind you on the way down.
	_door_left.rotation.y = 0.0
	_door_right.rotation.y = 0.0
	_door_open = false
	player.scripted = false
	_enter_zone("bunker", WorldBuilder.BUNKER_ORIGIN + AIRLOCK_SPAWN)


func _climb_out() -> void:
	_enter_zone("surface", WorldBuilder.STAIRS_BOTTOM)
	player.scripted = true
	player.rotation.y = 0.0                      # face up the stairs (+z)
	_door_left.rotation.y = -deg_to_rad(DOOR_OPEN_ANGLE)
	_door_right.rotation.y = deg_to_rad(DOOR_OPEN_ANGLE)
	_door_open = true
	var tw := create_tween()
	tw.tween_property(player, "global_position", WorldBuilder.STAIRS_TOP, 2.2)
	tw.tween_property(player, "global_position", WorldBuilder.DOOR_OUTSIDE, 0.6)
	tw.tween_callback(Callable(self, "_finish_climb"))


func _finish_climb() -> void:
	player.scripted = false
	_swing_door(false, 1.0)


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
	_post.set_shader_parameter("tint", Vector3(0.86, 0.96, 0.93) if surface else Vector3(1.08, 0.96, 0.82))
	_post.set_shader_parameter("desaturate", 0.55 if surface else 0.15)
	camera.global_position = _cam_target()
	hud.close_all()
	if surface:
		Game.say("Topside. The filter clock is running.")
	elif Game.player_dirty:
		Game.say("Airlock. Decontaminate before you step into the living area.")
