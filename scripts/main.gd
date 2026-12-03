extends Node3D
## Phase 0 grey-box: bunker <-> surface loop with filter clock, scavenging, weight and decon.
## Builds the world, camera, lighting and UI from code, then routes input and per-frame exposure.

const WorldBuilder = preload("res://scripts/world_builder.gd")
const Player = preload("res://scripts/player.gd")
const Interactable = preload("res://scripts/interactable.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Reticle = preload("res://scripts/ui/reticle.gd")
const Geiger = preload("res://scripts/geiger.gd")
const Ghoul = preload("res://scripts/ghoul.gd")
const Hound = preload("res://scripts/hound.gd")
const Raider = preload("res://scripts/raider.gd")
const Trader = preload("res://scripts/trader.gd")
const DB = preload("res://scripts/item_db.gd")

## Ghoul nests: industrial hot zone, clinic, the open hot spot, outside some houses/garages.
const GHOUL_SPOTS := [
	Vector3(-34, 0.1, 28), Vector3(-42, 0.1, 30), Vector3(-36, 0.1, 43),
	Vector3(30, 0.1, -18), Vector3(41, 0.1, -19), Vector3(14, 0.1, 25),
	Vector3(24, 0.1, 10), Vector3(-26, 0.1, -12), Vector3(40, 0.1, 29), Vector3(-24, 0.1, 9),
	# red forest, farm, gas station
	Vector3(70, 0.1, -62), Vector3(92, 0.1, -70), Vector3(76, 0.1, -96), Vector3(98, 0.1, -56),
	Vector3(-74, 0.1, 54), Vector3(-93, 0.1, 72), Vector3(88, 0.1, -14),
	# police station
	Vector3(4, 0.1, 21),
]
## Ash-hound dens (GDD §9.3): open ground at the edges of the map, where packs roam.
const HOUND_PACKS := [
	{"den": Vector3(-52, 0.1, 62), "size": 3},     # fields east of the farm
	{"den": Vector3(48, 0.1, -42), "size": 4},     # scrub south-west of the red forest
	{"den": Vector3(62, 0.1, 40), "size": 3},      # waste ground south-east of town
]
## Camp guards stand around the fire; the patrol starts on the camp road.
const GUARD_OFFSETS := [Vector3(-4, 0.1, 1), Vector3(4, 0.1, 3), Vector3(1, 0.1, -2)]

# Line-of-sight fog of war
const VIS_RAYS := 180                               # one sight ray every 2 degrees
const VIS_MAX := 36.0                               # metres; matches max_dist in vision.gdshader
const VIS_HALF_FOV := 1.66                          # ~190 degree view cone (Project Zomboid-like)
const VIS_NEAR := 3.5                               # always aware of what's right around you
const VIS_TORCH_HALF := 0.32
const VIS_TORCH_DIST := 18.0
const LAYER_WORLD := 1                              # static geometry (walls, cars, trees): blocks sight
const LAYER_CHARACTERS := 2                         # player, ghouls, raiders, trader: don't block sight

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
var _brightness := 1.0
var ghouls: Array = []
var hounds: Array = []
var raiders: Array = []                              # fixed raiders (guards + patrol), saved by index
var raid_party: Array = []                           # spawned for a raid, not saved
var trader
var _raid_spawned := false
var _raid_breached := false
var _door_warned := false
var _moon: DirectionalLight3D
var _torch: SpotLight3D
var _light_noise_t := 0.0
var _daylight := 1.0                                 # 0 = night, 1 = noon (surface)
var _step_dist := 0.0
var _last_pos := Vector3.ZERO
var _decon_was_open := false
var _smoke: CPUParticles3D
var _glow: OmniLight3D
var _signature_t := 0.0
var _vision_mat: ShaderMaterial
var _vis_img: Image
var _vis_tex: ImageTexture
var _vis_dist := PackedFloat32Array()
var _vis_query: PhysicsRayQueryParameters3D
var _view_dist := 34.0
var _fog_on := true
var _noise_t := 0.0
var _hand: MeshInstance3D
var _hand_kind := "?"
var _hand_raised := true
var _bloom := 0.0                                    # extra spread (deg) built up by sustained fire
var _filter_on := true
var _rain: CPUParticles3D


func _ready() -> void:
	Game.reset()
	var save: Dictionary = Game.pending_load
	Game.pending_load = {}
	if not save.is_empty():
		Game.apply_state(save)               # before building: the world uses the saved seed
	builder = WorldBuilder.new(self)
	_setup_environment()
	var door := builder.build_surface(self)
	_door_left = door["door_left"]
	_door_right = door["door_right"]
	_smoke = door["smoke"]
	_glow = door["glow"]
	var b := builder.build_bunker(self)
	_bunker_lights = b["lights"]
	_emergency = b["emergency"]
	_decon_door = b["decon_door"]
	_decon_door_closed_z = _decon_door.position.z
	_decon_light = b["decon_light"]
	_shower = b["shower"]
	_spawn_player()
	_spawn_ghouls()
	_spawn_hounds()
	_spawn_raiders()
	_spawn_trader()
	_setup_camera()
	Sfx.stop_all_loops()
	Sfx.follow = player
	Sfx.orient = camera
	add_child(Geiger.new())
	hud = Hud.new()
	hud.main = self
	add_child(hud)
	var ret := Reticle.new()
	ret.main = self
	hud.add_child(ret)
	Game.decon_done.connect(_on_decon_done)
	Game.med_bay_check = Callable(self, "near_med_cot")
	_bake_navmesh()
	_apply_post()
	if save.is_empty():
		_enter_zone("bunker", WorldBuilder.BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
		Game.say("Day 1. The radio is silent. Check the status board, then gear up.")
		Game.say("WASD move · Shift sprint · Right-click aim, click attack · E use · I inventory · F swap filter · L flashlight")
		Game.say("Hold right-click to aim a gun, click to shoot · click unaimed to shove/bash · 1 melee · 2 pistol · 3 long gun · R reload · H health · C craft")
		Game.say("F5 save · F9 load · [ ] brightness · F2 retro filter")
	else:
		_apply_world(save["world"])
		Game.say("Game loaded. %s." % Game.clock_text())
	if not Game.booted:
		hud.show_title()


# ---------------------------------------------------------------- setup

func _setup_environment() -> void:
	_env_surface = Environment.new()
	_env_surface.background_mode = Environment.BG_COLOR
	_env_surface.background_color = Color(0.30, 0.31, 0.29)
	_env_surface.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_surface.ambient_light_color = Color(0.62, 0.68, 0.70)
	_env_surface.ambient_light_energy = 0.55
	_env_surface.fog_enabled = false            # an ortho camera turns depth fog into a flat grey wash
	_env_surface.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env_surface.tonemap_exposure = 1.0

	_env_bunker = Environment.new()
	_env_bunker.background_mode = Environment.BG_COLOR
	_env_bunker.background_color = Color(0.04, 0.04, 0.04)
	_env_bunker.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env_bunker.ambient_light_color = Color(0.55, 0.50, 0.44)
	_env_bunker.ambient_light_energy = 0.55
	_env_bunker.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env_bunker.tonemap_exposure = 1.0

	_world_env = WorldEnvironment.new()
	_world_env.environment = _env_surface
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-28, -30, 0)
	_sun.light_color = Color(1.0, 0.92, 0.80)
	_sun.light_energy = 1.25
	_sun.shadow_enabled = true
	add_child(_sun)
	_moon = DirectionalLight3D.new()
	_moon.rotation_degrees = Vector3(-50, 140, 0)
	_moon.light_color = Color(0.55, 0.65, 0.95)
	_moon.light_energy = 0.0
	add_child(_moon)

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

	# Fallout rain: thin grey streaks around the player (only while it rains and you're outside)
	_rain = CPUParticles3D.new()
	_rain.amount = 900
	_rain.lifetime = 0.9
	_rain.emitting = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(20, 0.1, 20)
	_rain.direction = Vector3(0, -1, 0)
	_rain.spread = 3.0
	_rain.initial_velocity_min = 13.0
	_rain.initial_velocity_max = 16.0
	_rain.gravity = Vector3.ZERO
	var rq := BoxMesh.new()
	rq.size = Vector3(0.025, 0.55, 0.025)
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(0.70, 0.74, 0.72, 0.45)
	rq.material = rm
	_rain.mesh = rq
	add_child(_rain)
	_env_surface.fog_light_color = Color(0.48, 0.40, 0.30)
	_env_surface.fog_sun_scatter = 0.0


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
	_torch = SpotLight3D.new()
	_torch.position = Vector3(0.15, 1.35, 0.3)
	_torch.rotation = Vector3(-0.32, PI, 0.0)          # forward (+z of the player), tilted down
	_torch.spot_range = 18.0
	_torch.spot_angle = 32.0
	_torch.spot_attenuation = 0.8
	_torch.light_energy = 8.0
	_torch.light_color = Color(1.0, 0.95, 0.82)
	_torch.shadow_enabled = true
	_torch.visible = false
	player.add_child(_torch)
	_hand = MeshInstance3D.new()
	_hand.position = Vector3(0.32, 1.0, 0.25)
	player.add_child(_hand)
	player.collision_layer = LAYER_CHARACTERS
	player.collision_mask = LAYER_WORLD | LAYER_CHARACTERS
	add_child(player)


func _spawn_raiders() -> void:
	var camp := WorldBuilder.RAIDER_CAMP
	var guard_guns := ["rifle", "shotgun", "rifle"]
	for i in GUARD_OFFSETS.size():
		raiders.append(_make_raider("guard", camp + GUARD_OFFSETS[i], camp, guard_guns[i]))
	for i in 2:
		var r = _make_raider("patrol", WorldBuilder.RAIDER_PATROL[0] + Vector3(i * 1.5, 0, i * 1.0), camp + Vector3(0, 0.1, 4), "shotgun" if i == 0 else "rifle")
		r.waypoints = WorldBuilder.RAIDER_PATROL
		raiders.append(r)


func _make_raider(role: String, pos: Vector3, home: Vector3, weapon := "rifle"):
	var r := Raider.new()
	r.weapon = weapon
	r.main = self
	r.target = player
	r.role = role
	r.position = pos
	r.home = home
	r.died.connect(_on_raider_died)
	add_child(r)
	return r


func _spawn_trader() -> void:
	trader = Trader.new()
	trader.main = self
	trader.position = WorldBuilder.TRADER_STOPS[0]["pos"]
	add_child(trader)
	trader.restock()


func _spawn_ghouls() -> void:
	for p in GHOUL_SPOTS:
		var g := Ghoul.new()
		g.target = player
		g.position = p
		g.died.connect(_on_ghoul_died)
		add_child(g)
		ghouls.append(g)


func _spawn_hounds() -> void:
	for pk in HOUND_PACKS:
		var pack: Array = []
		for i in int(pk["size"]):
			var h := Hound.new()
			h.target = player
			h.home = pk["den"]
			h.pack = pack
			var a := TAU * i / float(pk["size"])
			h.position = pk["den"] + Vector3(cos(a), 0, sin(a)) * 1.5
			h.died.connect(_on_hound_died)
			add_child(h)
			pack.append(h)
			hounds.append(h)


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
	_setup_vision()


## Full-screen quad running shaders/vision.gdshader, fed with a ring of sight-ray distances.
func _setup_vision() -> void:
	_vis_dist.resize(VIS_RAYS)
	_vis_dist.fill(VIS_MAX)
	_vis_img = Image.create(VIS_RAYS, 1, false, Image.FORMAT_RF)
	_vis_img.fill(Color(1, 0, 0))
	_vis_tex = ImageTexture.create_from_image(_vis_img)
	_vision_mat = ShaderMaterial.new()
	_vision_mat.shader = load("res://shaders/vision.gdshader")
	_vision_mat.set_shader_parameter("vis_tex", _vis_tex)
	_vision_mat.set_shader_parameter("max_dist", VIS_MAX)
	_vision_mat.set_shader_parameter("half_fov", VIS_HALF_FOV)
	_vision_mat.set_shader_parameter("near_radius", VIS_NEAR)
	_vision_mat.set_shader_parameter("torch_half", VIS_TORCH_HALF)
	_vision_mat.set_shader_parameter("torch_dist", VIS_TORCH_DIST)
	# The Compatibility (OpenGL) renderer has no RenderingDevice and stores depth as -1..1
	_vision_mat.set_shader_parameter("compat", 1.0 if RenderingServer.get_rendering_device() == null else 0.0)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	quad.material_override = _vision_mat
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position = Vector3(0, 0, -1)
	camera.add_child(quad)
	_vis_query = PhysicsRayQueryParameters3D.new()
	_vis_query.collision_mask = LAYER_WORLD


func _update_vision() -> void:
	var p := player.global_position
	var from := p + Vector3(0, 1.0, 0)
	var space := get_world_3d().direct_space_state
	for i in VIS_RAYS:
		var a := (float(i) + 0.5) / VIS_RAYS * TAU
		_vis_query.from = from
		_vis_query.to = from + Vector3(sin(a), 0, cos(a)) * VIS_MAX
		var hit := space.intersect_ray(_vis_query)
		var d := VIS_MAX if hit.is_empty() else from.distance_to(hit["position"])
		_vis_dist[i] = d
		_vis_img.set_pixel(i, 0, Color(d / VIS_MAX, 0, 0))
	_vis_tex.update(_vis_img)

	if Game.zone == "surface":
		_view_dist = lerpf(8.0, 34.0, _daylight) * Game.weather_factor("view")
		_view_dist = maxf(_view_dist, 5.0)
	else:
		_view_dist = 34.0 if Game.circuit_on("lights") else 6.0
	_vision_mat.set_shader_parameter("player_pos", p)
	_vision_mat.set_shader_parameter("facing", player.rotation.y)
	_vision_mat.set_shader_parameter("view_dist", _view_dist)
	_vision_mat.set_shader_parameter("torch_on", 1.0 if Game.flashlight_lit() else 0.0)
	_vision_mat.set_shader_parameter("strength", 0.72 if _fog_on else 0.0)

	# Creatures you can't see aren't drawn (you still hear them)
	for n in ghouls + hounds + raiders + raid_party + [trader]:
		if is_instance_valid(n) and not n.get("gone"):
			n.visible = sees(n.global_position)


## Same test as the shader: is this world point in your line of sight right now?
func sees(pos: Vector3) -> bool:
	if not _fog_on:
		return true
	var p := player.global_position
	var d := Vector2(pos.x - p.x, pos.z - p.z)
	var dist := d.length()
	var ang := atan2(d.x, d.y)
	var i := int(fposmod(ang, TAU) / TAU * VIS_RAYS) % VIS_RAYS
	if dist > _vis_dist[i] + 0.6:
		return false
	if dist < VIS_NEAR:
		return true
	var da := absf(angle_difference(player.rotation.y, ang))
	var reach := _view_dist
	if Game.flashlight_lit() and da < VIS_TORCH_HALF:
		reach = maxf(reach, VIS_TORCH_DIST)
	return da <= VIS_HALF_FOV and dist <= reach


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
	_update_daylight()
	_update_weather()
	_update_flashlight(delta)
	_update_sound(delta)
	_update_noise(delta)
	_update_signature(delta)
	_update_raids()
	_update_world_bits(delta)
	_update_vision()
	_update_hand()
	_update_aim(delta)
	_update_autofire(delta)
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
	var powered := Game.circuit_on("lights")
	for l in _bunker_lights:
		var light: OmniLight3D = l
		light.visible = powered
	_env_bunker.ambient_light_energy = 0.55 if powered else 0.2
	# The bunker seen from outside: exhaust while the generator runs, lights glowing up the stairs
	_smoke.emitting = Game.gen_running
	_glow.visible = powered
	_glow.light_energy = 2.2 * (1.0 - _daylight * 0.8)
	# Red emergency light pulses on battery when power is out
	_emergency.light_energy = 0.0 if Game.power_on else 0.8 + 0.6 * sin(_flicker_t * 4.0)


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

	if want_open != _decon_was_open:
		_decon_was_open = want_open
		Sfx.play("decon_door", door_pos + Vector3(0, 1.0, 0))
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

var _aim_override = null                              # tests can aim without a mouse


func _aim_dir() -> Vector3:
	if _aim_override != null:
		return _aim_override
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


## Zomboid-style: hold right-click (or Ctrl) to raise the weapon. A gun only fires while aimed,
## and needs a moment to steady (longer with a broken arm). Click without aiming and you fight
## up close: a melee weapon swings, a gun is used as a club (butt-stroke), empty hands shove.
## Shoves and heavy blows knock ghouls flat; attack one lying at your feet and you stomp it.
func _attack() -> void:
	if Game.dead or player.scripted or player.busy_left > 0.0 or player.attack_cd > 0.0 or player.down_left > 0.0:
		return
	var dir := _aim_dir()
	player.rotation.y = atan2(dir.x, dir.z)
	var w: Dictionary = DB.ITEMS[Game.equipped] if Game.weapon_ready() else {}
	if w.get("kind", "") == "melee":
		_melee(w, dir)
	elif w.get("kind", "") == "gun" and aiming:
		_shoot(w, dir)
	else:
		_shove(w, dir)


## Enemies in front of the player within `reach`, nearest first.
func _in_arc(dir: Vector3, reach: float, half_angle_deg: float) -> Array:
	var out: Array = []
	for g in get_tree().get_nodes_in_group("hittable"):
		if g.dead or g.get("gone"):
			continue
		var to: Vector3 = g.global_position - player.global_position
		to.y = 0.0
		if to.length() <= reach and (to.length() < 0.35 or dir.angle_to(to.normalized()) < deg_to_rad(half_angle_deg)):
			out.append(g)
	out.sort_custom(func(a, b): return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	return out


func _is_down(g) -> bool:
	return g.has_method("is_down") and g.is_down()


func _melee(w: Dictionary, dir: Vector3) -> void:
	player.attack_cd = float(w["cooldown"]) * (1.25 if Game.has_fracture("_arm") else 1.0) * Game.combat_slow()
	_swing_hand()
	Sfx.play("swing", null, -4.0, 0.15)
	_noise(player.global_position, float(w["noise"]))
	Game.tire(float(w.get("stamina", 7.0)))
	if Game.stamina_level() == 3 and randf() < 0.25:
		Game.say("You swing wild and miss.")
		return
	var left := int(w.get("hits", 1))
	for g in _in_arc(dir, float(w["range"]) + 0.3, 55.0):
		if left <= 0:
			break
		left -= 1
		var dmg := float(w["damage"]) * randf_range(0.85, 1.15) * Game.arm_factor() * Game.combat_power()
		if _is_down(g):
			dmg *= 2.0                                   # a ghoul on the floor can't protect its head
		g.hit(dmg)
		if not g.dead:
			var push: Vector3 = (g.global_position - player.global_position).normalized() * 2.0
			if randf() < float(w.get("knock", 0.2)) * Game.arm_factor() * Game.knock_power():
				g.knock_down(randf_range(2.0, 3.2), push)
			else:
				g.stagger(0.35, push * 0.5)


func _shove(w: Dictionary, dir: Vector3) -> void:
	var targets := _in_arc(dir, 1.5, 65.0)
	# Something lying at your feet and nothing standing in the way: stomp it
	if not targets.is_empty() and _is_down(targets[0]):
		var g = targets[0]
		player.attack_cd = 0.75 * Game.combat_slow()
		Game.tire(6.0)
		_swing_hand()
		Sfx.play("hit", g.global_position, -2.0, 0.2)
		_noise(player.global_position, 4.0)
		g.hit(randf_range(26.0, 34.0) * (0.7 if Game.has_fracture("_leg") else 1.0))
		if g.dead:
			Game.say("You stomp on it.")
		return
	var bash := float(w.get("bash", 0.0))
	player.attack_cd = (0.75 if bash > 0.0 else 0.6) * Game.combat_slow()
	Game.tire(6.0 if bash > 0.0 else 5.0)
	_swing_hand()
	Sfx.play("swing", null, -6.0, 0.2)
	_noise(player.global_position, 3.5)
	var n := 0
	for g in targets:
		if n >= 2:
			break
		n += 1
		var push: Vector3 = (g.global_position - player.global_position).normalized() * 3.0
		g.hit(maxf(bash, 3.0) * randf_range(0.8, 1.2) * Game.arm_factor() * Game.combat_power())
		if g.dead:
			continue
		var knock := (0.55 if bash > 0.0 else 0.45) * Game.arm_factor() * Game.knock_power()
		if randf() < knock:
			g.knock_down(randf_range(1.6, 2.8), push)
		else:
			g.stagger(0.7, push)


func _shoot(w: Dictionary, dir: Vector3) -> void:
	player.attack_cd = float(w["cooldown"])
	var origin := player.global_position + Vector3(0, 1.2, 0)
	var gun := Game.equipped
	if Game.mag(gun) <= 0:
		Game.say("Click. Empty — press R to reload.")
		Sfx.play("click")
		player.attack_cd = 0.3
		return
	Game.mags[gun] = Game.mag(gun) - 1
	# Each gun sounds a little different: a deep boom for the shotgun, a sharp crack for the rifle
	Sfx.play_pitched("gunshot", {"shotgun": 0.75, "hunting_rifle": 0.85, "assault_rifle": 1.15}.get(gun, 1.0), 2.0 if gun != "pistol" else 0.0)
	_noise(player.global_position, float(w["noise"]))
	var spread := deg_to_rad(current_spread())
	aim_level = maxf(aim_level - float(w.get("recoil", 0.3)) * (1.5 if Game.has_fracture("_arm") else 1.0), 0.0)
	if w.get("auto", false):
		_bloom = minf(_bloom + 0.7, 8.0)               # sustained fire walks the muzzle off target
	var space := get_world_3d().direct_space_state
	for i in int(w.get("pellets", 1)):
		var d := dir.rotated(Vector3.UP, randf_range(-spread, spread))
		var end := origin + d * float(w["range"])
		var q := PhysicsRayQueryParameters3D.create(origin, end)
		q.exclude = [player.get_rid()]
		var res := space.intersect_ray(q)
		if not res.is_empty():
			end = res["position"]
			var col = res["collider"]
			if col != null and col.has_method("hit"):
				var dmg := float(w["damage"])
				if w.has("falloff"):                    # shotgun pellets lose punch with distance
					dmg *= clampf(1.0 - (origin.distance_to(end) - float(w["falloff"])) / 8.0, 0.25, 1.0)
				col.hit(dmg)
		_tracer(origin, end)


# ---------------------------------------------------------------- aiming

var aiming := false
var aim_level := 0.0                                   # 0 = just raised, 1 = steady
var test_aim := false                                  # tests can hold "aim" without a mouse


## Current cone half-angle in degrees for the gun in hand.
func current_spread() -> float:
	if not Game.weapon_ready() or not Game.is_gun(Game.equipped):
		return 0.0
	var w: Dictionary = DB.ITEMS[Game.equipped]
	var unsteady := 9.0 if int(w.get("pellets", 1)) == 1 else 5.0
	var s := float(w.get("spread", 1.0)) + (1.0 - aim_level) * unsteady + _bloom + Game.arm_sway()
	if player.is_moving:
		s += 1.5
	return s


func _update_aim(delta: float) -> void:
	aiming = (test_aim or (Input.is_action_pressed("aim") and not hud.panel_open())) \
		and not Game.dead and not player.scripted and player.busy_left <= 0.0 and player.down_left <= 0.0
	player.aiming = aiming
	var gun := Game.weapon_ready() and Game.is_gun(Game.equipped)
	if aiming:
		var dir := _aim_dir()
		player.rotation.y = lerp_angle(player.rotation.y, atan2(dir.x, dir.z), clampf(18.0 * delta, 0.0, 1.0))
		if gun:
			var t := float(DB.ITEMS[Game.equipped].get("aim", 0.6)) * Game.aim_time_factor()
			var cap := 0.55 if player.is_moving else 1.0
			aim_level = move_toward(aim_level, cap, delta / t) if aim_level < cap else move_toward(aim_level, cap, delta)
	else:
		aim_level = maxf(aim_level - delta * 3.0, 0.0)
	var raised := aiming and gun
	if raised != _hand_raised:
		_hand_raised = raised
		_hand.position = Vector3(0.18, 1.3, 0.45) if raised else Vector3(0.32, 1.0, 0.25)
		_hand.rotation.x = 0.0 if raised else 0.6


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
	var rest := 0.0 if _hand_raised else 0.6
	_hand.rotation.x = -1.2
	var tw := create_tween()
	tw.tween_property(_hand, "rotation:x", 1.0, 0.12)
	tw.tween_property(_hand, "rotation:x", rest, 0.2)


## Full-auto weapons keep firing while the attack button is held; spread recovers when you stop.
func _update_autofire(delta: float) -> void:
	_bloom = maxf(_bloom - delta * 10.0, 0.0)
	if not Game.weapon_ready() or not DB.ITEMS[Game.equipped].get("auto", false):
		return
	if aiming and Input.is_action_pressed("attack") and not hud.panel_open():
		_attack()


func _update_hand() -> void:
	var k := Game.equipped if Game.weapon_ready() else ""
	if k == _hand_kind:
		return
	_hand_kind = k
	_hand.visible = k != ""
	# Rough silhouettes until there's real art: length, thickness, colour
	var looks := {
		"crowbar": [Vector3(0.05, 0.05, 0.8), Color(0.62, 0.16, 0.12)],
		"machete": [Vector3(0.03, 0.09, 0.7), Color(0.70, 0.72, 0.72)],
		"sledgehammer": [Vector3(0.14, 0.14, 0.95), Color(0.35, 0.30, 0.25)],
		"pistol": [Vector3(0.06, 0.12, 0.26), Color(0.12, 0.12, 0.12)],
		"shotgun": [Vector3(0.07, 0.10, 0.95), Color(0.30, 0.22, 0.15)],
		"hunting_rifle": [Vector3(0.06, 0.09, 1.15), Color(0.40, 0.28, 0.16)],
		"assault_rifle": [Vector3(0.08, 0.13, 0.9), Color(0.16, 0.17, 0.15)],
	}
	var look: Array = looks.get(k, [Vector3(0.06, 0.12, 0.26), Color(0.12, 0.12, 0.12)])
	var bm := BoxMesh.new()
	bm.size = look[0]
	_hand.material_override = builder.mat(look[1])
	_hand.mesh = bm


## Wakes ghouls and raiders within `radius` of `pos` (footsteps, swings, gunshots).
func _noise(pos: Vector3, radius: float) -> void:
	if Game.zone != "surface":
		return
	for g in ghouls + raiders + hounds:
		if not g.dead and g.global_position.distance_to(pos) < radius:
			g.hear(pos)
	# Gunshots (and other very loud noises) send nearby hounds running
	if radius >= 20.0:
		var scare_r := radius * 0.5
		for h in hounds:
			var d: float = h.global_position.distance_to(pos)
			if not h.dead and d < scare_r:
				h.scare(pos, 30.0 + 70.0 * (1.0 - d / scare_r))


## At night the bunker's signature (exhaust, engine noise, light up the stairwell) draws ghouls
## from up to 25 m to prowl around the blockhouse. Stop the generator / kill the lights to hide.
func _update_signature(delta: float) -> void:
	_signature_t -= delta
	if _signature_t > 0.0 or _daylight > 0.15 or Game.signature <= 0.0:
		return
	_signature_t = 6.0
	var entrance := Vector3(0, 0, 2.5)
	var reach := 25.0 * Game.signature
	for g in ghouls:
		if not g.dead and g.state != "chase" and g.global_position.distance_to(entrance) < reach:
			g.hear(entrance + Vector3(randf_range(-6, 6), 0, randf_range(0, 6)))


func _update_noise(delta: float) -> void:
	_noise_t -= delta
	if _noise_t > 0.0 or Game.zone != "surface" or not player.is_moving or player.scripted:
		return
	_noise_t = 0.5
	var r := 9.0 if player.is_sprinting else 3.5
	var enc := Game.encumbrance()
	if enc == "Heavy" or enc == "Overloaded":
		r += 2.5
	r *= Game.weather_factor("noise")                 # rain and wind drown out your footsteps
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
	if _near_player(g, 40.0):
		Game.say("The ghoul goes still. Its remains are hot.")
	var items: Array = []
	for id in DB.roll("ghoul", randi_range(0, 2), builder.rng):
		items.append(Game.make_item(id, randf_range(0.55, 0.9)))
	_make_pile("Ghoul remains", g.global_position + Vector3(0, 0.3, 0), items, false)


func _on_hound_died(h: Node3D) -> void:
	if _near_player(h, 40.0):
		Game.say("The hound yelps and goes still.")
	var items: Array = []
	for id in DB.roll("hound", randi_range(1, 2), builder.rng):
		items.append(Game.make_item(id, randf_range(0.2, 0.5)))
	_make_pile("Hound carcass", h.global_position + Vector3(0, 0.3, 0), items, false)


## A lootable pile on the ground (dropped items, ghoul remains). Saved and removed when empty.
func _make_pile(pname: String, pos: Vector3, items: Array, with_bag := true) -> Interactable:
	var pile := Interactable.new()
	pile.is_container = true
	pile.container_name = pname
	pile.items = items
	pile.radius = 1.6
	pile.add_to_group("pile")
	if with_bag:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 0.3, 0.5)
		builder.mesh_node(bm, builder.mat(Color(0.50, 0.42, 0.28)), Vector3(0, -0.35, 0), pile)
	add_child(pile)
	pile.global_position = pos
	return pile


# ---------------------------------------------------------------- day / night & flashlight

## Surface lighting follows the clock: sunrise ~05:30, noon, sunset ~19:30, dark night with a
## weak blue moon. The bunker has its own lights and is unaffected.
func _update_daylight() -> void:
	var h := fmod(Game.game_minutes / 60.0, 24.0)
	var d := clampf(sin(PI * (h - 5.0) / 15.5), 0.0, 1.0)            # sunrise ~05:00, sunset ~20:30
	_daylight = d
	var dusk := clampf(1.0 - absf(d - 0.2) * 5.0, 0.0, 1.0)         # warm light near sunrise/sunset
	_sun.light_energy = 1.25 * smoothstep(0.0, 0.25, d)
	_sun.light_color = Color(1.0, 0.92, 0.80).lerp(Color(1.0, 0.58, 0.32), dusk)
	_sun.rotation_degrees = Vector3(-12.0 - 48.0 * d, lerpf(-110.0, 50.0, clampf((h - 5.0) / 15.5, 0.0, 1.0)), 0.0)
	_sun.shadow_enabled = d > 0.05
	_moon.light_energy = 0.25 * (1.0 - smoothstep(0.0, 0.2, d))
	_env_surface.ambient_light_energy = lerpf(0.10, 0.55, d)
	_env_surface.ambient_light_color = Color(0.28, 0.34, 0.55).lerp(Color(0.62, 0.68, 0.70), d)
	_env_surface.background_color = Color(0.02, 0.03, 0.06).lerp(Color(0.30, 0.31, 0.29), d)
	if Game.zone == "surface":
		_post.set_shader_parameter("tint", Vector3(0.85, 0.92, 1.08).lerp(Vector3(0.97, 1.0, 0.98), d))


## Weather on screen (GDD §8.4): dims the sun, tints the image, rain streaks, a brown storm haze.
## Runs after _update_daylight, which resets the values it scales each frame.
func _update_weather() -> void:
	var surface := Game.zone == "surface"
	var k := Game.weather_strength()
	var storm := k if Game.weather == "dust_storm" else 0.0
	var rain := k if Game.weather == "rain" else 0.0
	var cloud := k if Game.weather == "overcast" else 0.0
	var dim := 1.0 - 0.65 * storm - 0.45 * rain - 0.2 * cloud
	_sun.light_energy *= dim
	_env_surface.ambient_light_energy *= 1.0 - 0.25 * rain
	_env_surface.background_color = _env_surface.background_color.lerp(Color(0.42, 0.34, 0.24) * maxf(_daylight, 0.25), storm * 0.8)
	_env_surface.fog_enabled = storm > 0.02 or rain > 0.02
	_env_surface.fog_light_color = Color(0.48, 0.40, 0.30).lerp(Color(0.32, 0.35, 0.36), rain / maxf(storm + rain, 0.001)) * maxf(_daylight, 0.2)
	_env_surface.fog_density = 0.03 * storm + 0.008 * rain
	if surface:
		var tint: Vector3 = _post.get_shader_parameter("tint")
		tint = tint.lerp(Vector3(1.12, 0.96, 0.74), storm * 0.7).lerp(Vector3(0.90, 0.96, 1.04), rain * 0.6)
		_post.set_shader_parameter("tint", tint)
	_rain.emitting = surface and rain > 0.1 and not Game.indoors
	_rain.global_position = player.global_position + Vector3(0, 9, 0)
	# Storm: the ash is driven sideways, hard
	_ash.initial_velocity_min = 0.6 + 7.0 * storm
	_ash.initial_velocity_max = 1.2 + 10.0 * storm


func _update_flashlight(delta: float) -> void:
	Game.drain_flashlight(delta)
	var lit := Game.flashlight_lit()
	_torch.visible = lit
	if lit:
		var e := 8.0
		if Game.flashlight_charge < 0.15:                              # dying batteries flicker
			e = 8.0 * Game.flashlight_charge / 0.15 * randf_range(0.5, 1.0)
		_torch.light_energy = e
	# At night ghouls are drawn to light: a lit torch is seen from far away.
	_light_noise_t -= delta
	if lit and Game.zone == "surface" and _daylight < 0.15 and _light_noise_t <= 0.0:
		_light_noise_t = 1.0
		_noise(player.global_position, 16.0)


# ---------------------------------------------------------------- sound

func _update_sound(_delta: float) -> void:
	var p := player.global_position
	var moved := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length()
	_last_pos = p
	var surface := Game.zone == "surface"
	if Game.dead:
		Sfx.stop_all_loops()
		return
	# Footsteps: ash outdoors, concrete in the bunker and inside buildings
	if player.is_moving and not player.scripted and moved < 1.0:
		_step_dist += moved
		var stride := 1.6 if player.is_sprinting else 1.15
		if _step_dist >= stride:
			_step_dist = 0.0
			Sfx.play("step_ash" if surface and not Game.indoors else "step_concrete", null, -8.0 if not player.is_sprinting else -4.0, 0.12)
	# Gas-mask breathing: faster when sprinting, ragged when the filter is spent
	var masked := surface and not player.mask_open and Game.has_mask()
	var pitch := 1.0
	var vol := -15.0
	pitch += [0.0, 0.15, 0.3, 0.45][Game.stamina_level()]      # heavier breathing as you tire
	vol += [0.0, 1.5, 3.0, 5.0][Game.stamina_level()]
	if player.is_sprinting:
		pitch = maxf(pitch, 1.4)
		vol = maxf(vol, -11.0)
	if Game.mask_filter <= 0.0:
		pitch = 1.6
		vol = -8.0
	Sfx.set_loop("breath_loop", masked, null, vol, pitch)
	# Generator hum in the bunker while it runs; shower during a decon cycle
	var gen_pos := WorldBuilder.BUNKER_ORIGIN + Vector3(8, 0.8, -3.8)
	Sfx.set_loop("generator_loop", not surface and Game.gen_running, gen_pos, -2.0,
		1.0 if Game.part("generator", "bearing") >= 25.0 else 1.12)
	Sfx.set_loop("shower_loop", _shower_left > 0.0, null, -6.0)
	# Weather: rain drumming (muffled under a roof), wind howling in a storm or a strong gale
	var k := Game.weather_strength()
	var muffle := -8.0 if Game.indoors else 0.0
	Sfx.set_loop("rain_loop", surface and Game.weather == "rain" and k > 0.05, null, -14.0 + 8.0 * k + muffle)
	var gale := maxf(k if Game.weather == "dust_storm" else 0.0, clampf((Game.wind_strength - 0.6) * 2.0, 0.0, 0.6))
	Sfx.set_loop("wind_loop", surface and gale > 0.05, null, -18.0 + 14.0 * gale + muffle, 0.85 + 0.3 * gale)


# ---------------------------------------------------------------- navigation

## Bakes a navmesh for the surface from every static collider (walls, cars, trees, the closed
## blast door), so ghouls path around buildings and through doorways. The blockhouse is baked
## with its door shut: ghouls can't follow you inside.
func _bake_navmesh() -> void:
	var t0 := Time.get_ticks_msec()
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	var h := WorldBuilder.WORLD_HALF + 2.0
	nm.filter_baking_aabb = AABB(Vector3(-h, -1.0, -h), Vector3(h * 2.0, 5.0, h * 2.0))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, self)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = nm
	add_child(region)
	print("Navmesh baked in %d ms (%d polygons)" % [Time.get_ticks_msec() - t0, nm.get_polygon_count()])


# ---------------------------------------------------------------- save / load

static func _v3(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _to_v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _world_snapshot() -> Dictionary:
	var containers: Array = []
	for c in builder.loot_containers:
		containers.append(c.items)
	var ghoul_states: Array = []
	for g in ghouls:
		ghoul_states.append({"dead": g.dead, "pos": _v3(g.global_position), "hp": g.hp})
	var hound_states: Array = []
	for h in hounds:
		hound_states.append({"dead": h.dead, "pos": _v3(h.global_position), "hp": h.hp})
	var piles: Array = []
	for p in get_tree().get_nodes_in_group("pile"):
		if not p.items.is_empty():
			piles.append({"name": p.container_name, "pos": _v3(p.global_position), "items": p.items})
	var raider_states: Array = []
	for r in raiders:
		raider_states.append({"dead": r.dead, "pos": _v3(r.global_position), "hp": r.hp})
	return {
		"player": _v3(player.global_position),
		"door_open": _door_open,
		"containers": containers,
		"ghouls": ghoul_states,
		"hounds": hound_states,
		"piles": piles,
		"raiders": raider_states,
		"trader": {
			"pos": _v3(trader.global_position), "stop": trader.stop, "waiting": trader.waiting,
			"wait_left": trader.wait_left, "stock": trader.stock, "credit": trader.credit,
			"stock_day": trader.stock_day, "hostile": trader.hostile, "dead": trader.dead, "gone": trader.gone,
		},
	}


func _apply_world(w: Dictionary) -> void:
	var containers: Array = w.get("containers", [])
	for i in mini(containers.size(), builder.loot_containers.size()):
		var arr: Array = builder.loot_containers[i].items
		arr.clear()
		for it in containers[i]:
			arr.append(Game.make_item(String(it["id"]), float(it["contam"])))
	var gs: Array = w.get("ghouls", [])
	for i in mini(gs.size(), ghouls.size()):
		var g = ghouls[i]
		g.global_position = _to_v3(gs[i]["pos"])
		g.hp = float(gs[i]["hp"])
		if bool(gs[i]["dead"]):
			g.lie_dead()
	var hs: Array = w.get("hounds", [])
	for i in mini(hs.size(), hounds.size()):
		var h = hounds[i]
		h.global_position = _to_v3(hs[i]["pos"])
		h.hp = float(hs[i]["hp"])
		if bool(hs[i]["dead"]):
			h.lie_dead()
	for p in w.get("piles", []):
		var items: Array = []
		for it in p["items"]:
			items.append(Game.make_item(String(it["id"]), float(it["contam"])))
		_make_pile(String(p["name"]), _to_v3(p["pos"]), items, not String(p["name"]) in ["Ghoul remains", "Hound carcass"])
	var rs: Array = w.get("raiders", [])
	for i in mini(rs.size(), raiders.size()):
		raiders[i].global_position = _to_v3(rs[i]["pos"])
		raiders[i].hp = float(rs[i]["hp"])
		if bool(rs[i]["dead"]):
			raiders[i].lie_dead()
	var t: Dictionary = w.get("trader", {})
	if not t.is_empty():
		trader.global_position = _to_v3(t["pos"])
		trader.stop = int(t["stop"])
		trader.waiting = bool(t["waiting"])
		trader.wait_left = float(t["wait_left"])
		trader.credit = int(t["credit"])
		trader.stock_day = int(t["stock_day"])
		trader.hostile = bool(t["hostile"])
		trader.stock.clear()
		for it in t["stock"]:
			trader.stock.append(Game.make_item(String(it["id"]), float(it["contam"])))
		if bool(t["dead"]):
			trader.dead = true
			trader.collision_layer = 0
			trader.rotation.x = -PI / 2.0
			trader.position.y = 0.3
		if bool(t["gone"]):
			trader.gone = true
			trader.visible = false
			trader.collision_layer = 0
	if bool(w.get("door_open", false)):
		_door_left.rotation.y = -deg_to_rad(DOOR_OPEN_ANGLE)
		_door_right.rotation.y = deg_to_rad(DOOR_OPEN_ANGLE)
		_door_open = true
	_enter_zone(Game.zone, _to_v3(w["player"]))


func save_game(quiet := false) -> void:
	if Game.dead or player.scripted:
		return
	if Game.save_game(_world_snapshot()) and not quiet:
		Game.say("Game saved.")


func load_game() -> void:
	var data := Game.read_save()
	if data.is_empty():
		Game.say("No saved game.")
		return
	Game.pending_load = data
	Game.booted = true
	get_tree().paused = false
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- raiders, raids, trader

func _on_raider_died(r: Node3D) -> void:
	if _near_player(r, 40.0):
		Game.say("The raider drops.")
	var items: Array = []
	for id in DB.roll("raider", randi_range(2, 4), builder.rng):
		items.append(Game.make_item(id, randf_range(0.0, 0.08)))
	# Sometimes the gun survives, and there's usually some of its ammo
	var gun: String = "shotgun" if r.weapon == "shotgun" else "hunting_rifle"
	if randf() < 0.18:
		items.append(Game.make_item(gun, 0.02))
	if randf() < 0.5:
		items.append(Game.make_item("shells" if gun == "shotgun" else "rifle_ammo", 0.02))
	_make_pile("Raider's gear", r.global_position + Vector3(0, 0.3, 0), items, true)


## Spawns a raid party when Game says one is coming; ends the raid when they're gone.
func _update_raids() -> void:
	if Game.raid_pending and not _raid_spawned:
		_raid_spawned = true
		_raid_breached = false
		_door_warned = false
		for i in 3:
			var r = _make_raider("raid", WorldBuilder.RAID_ENTRY + Vector3(0, 0, i * 1.5 - 1.5), WorldBuilder.RAID_ENTRY, "shotgun" if i == 0 else "rifle")
			raid_party.append(r)
	if _raid_spawned:
		var active := 0
		for r in raid_party:
			if is_instance_valid(r) and not r.dead and not r.gone:
				active += 1
		if active == 0:
			_raid_spawned = false
			Game.raid_pending = false
			for r in raid_party:
				if is_instance_valid(r) and r.gone:
					r.queue_free()
			raid_party.clear()
			Game.bunker_say("The raid is over. The Scrappers are gone — for now.")


## A raider hits the closed blast door.
func batter_door(amount: float) -> void:
	if Game.door_hp <= 0.0:
		return
	Game.door_hp = maxf(Game.door_hp - amount, 0.0)
	Sfx.play("door_clunk", Vector3(0, 1.4, 0), 4.0, 0.2)
	if not _door_warned:
		_door_warned = true
		Game.bunker_say("Something is battering the blast door!")
	if Game.door_hp <= 0.0:
		Game.bunker_say("The blast door gives way!")
		_door_left.rotation.y = -deg_to_rad(DOOR_OPEN_ANGLE * 0.7)
		_door_right.rotation.y = deg_to_rad(DOOR_OPEN_ANGLE * 0.5)
		_door_open = true


## Raiders reached an open (or broken) door: loot once, then the party leaves.
func raid_breach() -> void:
	if _raid_breached:
		return
	_raid_breached = true
	Game.raid_loot()
	for r in raid_party:
		if not r.dead and r.state != "flee":
			r.state = "leave"


func _repair_door() -> void:
	if Game.take_from(Game.inventory, "scrap").is_empty():
		Game.say("You need scrap metal to patch the door.")
		return
	Game.door_hp = minf(Game.door_hp + 30.0, Game.door_max_hp)
	Sfx.play("door_clunk", Vector3(0, 1.4, 0))
	Game.say("Door patched: %d %%." % int(Game.door_hp))
	if Game.door_hp > 0.0 and _door_open and not _door_moving:
		Game.say("The door can be closed again.")
	Game.inventory_changed.emit()


func open_trade(t) -> void:
	if t.hostile or t.dead:
		return
	hud.open_trade(t)


func trader_died(t) -> void:
	Game.say("The trader is dead. His pack spills open.")
	_make_pile("Trader's pack", t.global_position + Vector3(0, 0.3, 0), t.stock.duplicate(), true)
	t.stock.clear()


func _update_world_bits(delta: float) -> void:
	if builder.camp_fire:
		builder.camp_fire.light_energy = 2.2 + randf() * 0.8
	if Game.zone == "surface" and not Game.camp_found and player.global_position.distance_to(WorldBuilder.RAIDER_CAMP) < 40.0:
		Game.camp_found = true
		Game.say("Rusted walls, a fire, voices: the Scrappers' camp. (Marked on your map — M.)")
	# The red-forest canopy turns see-through while you're under it
	if builder.crown_mat:
		var in_forest := Game.zone == "surface" and WorldBuilder.FOREST.grow(3.0).has_point(Vector2(player.global_position.x, player.global_position.z))
		var a := builder.crown_mat.albedo_color.a
		builder.crown_mat.albedo_color.a = move_toward(a, 0.22 if in_forest else 1.0, delta * 2.0)
	# Ash drifts with the wind
	var wv := Game.wind_vec()
	_ash.direction = Vector3(wv.x * (0.3 + Game.wind_strength), -1.0, wv.y * (0.3 + Game.wind_strength))
	_ash.gravity = Vector3(wv.x, -0.3, wv.y) * (0.2 + Game.wind_strength * 1.5)


func _near_player(n: Node3D, r: float) -> bool:
	return Game.zone == "surface" and n.global_position.distance_to(player.global_position) < r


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
		if not Game.weapon_ready() or not Game.is_gun(Game.equipped):
			Game.say("Draw a gun first (2 or 3).")
		elif Game.needs_reload():
			player.start_action("Reloading", float(DB.ITEMS[Game.equipped]["reload"]), Callable(Game, "reload_weapon"))
	elif event.is_action_pressed("equip_melee"):
		Game.cycle_slot("melee")
	elif event.is_action_pressed("equip_gun"):
		Game.cycle_slot("sidearm")
	elif event.is_action_pressed("equip_long"):
		Game.cycle_slot("long")
	elif event.is_action_pressed("use_bandage"):
		hud.toggle_health()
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
	elif event.is_action_pressed("flashlight"):
		if Game.has_flashlight() and Game.flashlight_charge <= 0.0 and Game.count_in(Game.inventory, "battery") > 0:
			player.start_action("Swapping batteries", 2.0, Callable(Game, "replace_battery"))
		else:
			Game.toggle_flashlight()
	elif event.is_action_pressed("toggle_fog"):
		_fog_on = not _fog_on
		Game.say("Line-of-sight fog %s" % ("on" if _fog_on else "off"))
	elif event.is_action_pressed("craft"):
		hud.toggle_craft()
	elif event.is_action_pressed("map"):
		hud.toggle_map()
	elif event.is_action_pressed("quicksave"):
		save_game()
	elif event.is_action_pressed("quickload"):
		load_game()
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
	var hp := int(Game.door_hp)
	if hp <= 0:
		return "Blast door — WRECKED  [E patch with scrap metal]"
	if hp < int(Game.door_max_hp) and Game.count_in(Game.inventory, "scrap") > 0 and not _door_open:
		return "Blast door — %d %%  [E patch with scrap]" % hp
	var cond := "" if hp >= int(Game.door_max_hp) else " — %d %%" % hp
	return ("Blast door%s  [E close]" if _door_open else "Blast door%s  [E open]") % cond


func use_blast_door() -> void:
	if _door_moving:
		return
	var needs_patch := Game.door_hp <= 0.0 or (Game.door_hp < Game.door_max_hp and not _door_open)
	if needs_patch and Game.count_in(Game.inventory, "scrap") > 0:
		player.start_action("Patching the blast door", 4.0, Callable(self, "_repair_door"))
		return
	if Game.door_hp <= 0.0:
		Game.say("The door is wrecked. Bring scrap metal to patch it.")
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
	Sfx.play("door_grind", Vector3(0, 1.4, 0), 2.0)
	Game.say("Bolts retract. The blast door grinds open." if open else "The blast door grinds shut.")


func _door_done(open: bool) -> void:
	_door_open = open
	_door_moving = false
	Sfx.play("door_clunk", Vector3(0, 1.4, 0), 2.0)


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
	save_game(true)
	Game.say("Autosaved.")
	Game.report_missed_alerts()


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


func open_med_cot() -> void:
	hud.open_health()


func near_med_cot() -> bool:
	return Game.zone == "bunker" and builder.med_cot != null \
		and builder.med_cot.global_position.distance_to(player.global_position) < 3.0


func rest_on_cot() -> void:
	player.start_action("Lying down on the cot", 1.5, Callable(self, "_do_rest"))


func _do_rest() -> void:
	Game.bunker_tick(0.0, true)
	Game.sleep(4.0, true)
	save_game(true)


func open_workbench() -> void:
	hud.open_workbench()


func near_workbench() -> bool:
	return Game.zone == "bunker" and builder.workbench != null \
		and builder.workbench.global_position.distance_to(player.global_position) < 3.0


func open_machine(m: String) -> void:
	hud.open_machine(m, nearest)


func open_board() -> void:
	hud.show_board()


func sleep_in_bed() -> void:
	player.start_action("Lying down", 1.5, Callable(self, "_do_sleep"))


func _do_sleep() -> void:
	Game.bunker_tick(0.0, true)
	Game.sleep(8.0)
	save_game(true)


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
		pile = _make_pile("Dropped items", player.global_position + Vector3(0, 0.5, 0) + player.global_transform.basis.z * 0.7, [])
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
	_moon.visible = surface
	_ash.visible = surface
	_ash.emitting = surface
	_rain.visible = surface
	_post.set_shader_parameter("tint", Vector3(0.97, 1.0, 0.98) if surface else Vector3(1.03, 0.99, 0.94))
	_post.set_shader_parameter("desaturate", 0.25 if surface else 0.05)
	camera.global_position = _cam_target()
	hud.close_all()
	if surface:
		Game.say("Topside. The filter clock is running.")
	elif Game.player_dirty:
		Game.say("Entry room. Go through the decon chamber — the living-area door stays locked until you're clean.")
