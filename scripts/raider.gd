extends CharacterBody3D
## Scrapper raider (GDD §9.4). Human, armed, organised, and not suicidal.
## role "guard":  holds the camp, wanders near the fire
## role "patrol": walks the road waypoints by day, goes back to camp at night
## role "raid":   marches on the blast door, batters it, loots the bunker, leaves
## Sees you (better by day, or at night if your flashlight is on), hears noise, shoots from
## range with accuracy falling off with distance/movement/darkness, flees when badly hurt.

signal died(raider: Node3D)

const WB = preload("res://scripts/world_builder.gd")

const MAX_HP := 90.0
const WALK := 1.7
const RUN := 3.5
const SIGHT_DAY := 20.0
const SIGHT_NIGHT := 9.0
const FIRE_RANGE := 16.0
const FIRE_COOLDOWN := 1.8
const FLEE_HP := 32.0

var main                            # main.gd: tracers, noise, door
var target: Node3D                  # the player
var role := "guard"
var home: Vector3
var waypoints: Array = []
var hp := MAX_HP
var dead := false
var state := "idle"                 # idle | patrol | alert | combat | flee | raid | leave | dead
var gone := false                   # a raider who left the map

var _goal := Vector3.ZERO
var _wp := 0
var _timer := 0.0
var _fire_cd := 1.0
var _lose_timer := 0.0
var _bang_cd := 0.0
var _strafe := 0.0
var _strafe_dir := Vector3.ZERO
var _last_seen := Vector3.ZERO
var _agent: NavigationAgent3D
var _nav_target := Vector3(INF, INF, INF)
var _mat: StandardMaterial3D
var _flash := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("hittable")
	_rng.randomize()
	if home == Vector3.ZERO:
		home = global_position
	_goal = home
	state = "raid" if role == "raid" else ("patrol" if role == "patrol" else "idle")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.6
	_agent.target_desired_distance = 0.8
	add_child(_agent)

	# Look: patched brown coat, red armband, dark head wrap, rifle
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.40, 0.32, 0.24)
	_add_mesh(_capsule(0.3, 1.75), _mat, Vector3(0, 0.875, 0))
	_add_mesh(_sphere(0.17), _solid(Color(0.14, 0.12, 0.11)), Vector3(0, 1.62, 0.03))
	_add_mesh(_box(Vector3(0.62, 0.12, 0.62)), _solid(Color(0.75, 0.12, 0.10)), Vector3(0, 1.2, 0))
	_add_mesh(_box(Vector3(0.06, 0.08, 0.9)), _solid(Color(0.12, 0.12, 0.12)), Vector3(0.26, 1.15, 0.3))


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _solid(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


# ---------------------------------------------------------------- reactions

func hear(pos: Vector3) -> void:
	if dead or state == "combat" or state == "flee" or role == "raid":
		return
	state = "alert"
	_goal = pos
	_timer = 6.0


func hit(amount: float) -> void:
	if dead:
		return
	hp -= amount
	_flash = 0.15
	Sfx.play("hit", global_position + Vector3(0, 1.0, 0), 0.0, 0.15)
	if hp <= 0.0:
		_die()
		return
	if hp < FLEE_HP and state != "flee":
		state = "flee"
		Game.say("A raider breaks and runs.")
	elif state != "flee":
		state = "combat"
		_lose_timer = 8.0
		_last_seen = target.global_position


func _die() -> void:
	dead = true
	state = "dead"
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	rotation.x = -PI / 2.0
	position.y = 0.3
	died.emit(self)


## Restores a raider that was already dead in a save.
func lie_dead() -> void:
	hp = 0.0
	dead = true
	state = "dead"
	collision_layer = 0
	collision_mask = 0
	rotation.x = -PI / 2.0
	position.y = 0.3


# ---------------------------------------------------------------- brain

func _physics_process(delta: float) -> void:
	if dead or gone or target == null:
		return
	if _flash > 0.0:
		_flash -= delta
		_mat.albedo_color = Color(1, 1, 1) if _flash > 0.0 else Color(0.40, 0.32, 0.24)
	if Game.dead:
		velocity = Vector3.ZERO
		return
	_fire_cd = maxf(_fire_cd - delta, 0.0)

	var night := Game.is_night()
	var player_here: bool = Game.zone == "surface"
	var to_p := target.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()

	# Perception: flashlight at night makes you visible from far away
	if player_here and state != "flee":
		var sight := SIGHT_NIGHT if night and not Game.flashlight_lit() else SIGHT_DAY
		if dist < 3.0 or (dist < sight and _can_see()):
			if state != "combat":
				Game.say("Shouting — raiders have spotted you!")
			state = "combat"
			_lose_timer = 8.0
			_last_seen = target.global_position

	var speed := 0.0
	var dir := Vector3.ZERO
	match state:
		"idle":
			_timer -= delta
			if _timer <= 0.0:
				_goal = home + Vector3(_rng.randf_range(-5, 5), 0, _rng.randf_range(-4, 4))
				_timer = _rng.randf_range(4.0, 9.0)
			speed = WALK * 0.6
			dir = _dir_to(_goal)
		"patrol":
			if night:
				_goal = home
				speed = WALK
				dir = _dir_to(home)
			else:
				var wp: Vector3 = waypoints[_wp]
				dir = _dir_to(wp)
				speed = WALK
				if dir == Vector3.ZERO:
					_wp = (_wp + 1) % waypoints.size()
		"alert":
			speed = WALK * 1.4
			dir = _dir_to(_goal)
			if dir == Vector3.ZERO:
				_timer -= delta
				if _timer <= 0.0:
					state = _default_state()
		"combat":
			if not player_here:
				state = _default_state()
			else:
				var in_sight := dist < FIRE_RANGE and _can_see()
				if in_sight:
					_last_seen = target.global_position
					_lose_timer = 8.0
					_shoot(dist)
					# step sideways now and then instead of standing still
					_strafe -= delta
					if _strafe <= -1.5:
						_strafe = 0.8
						_strafe_dir = Vector3(-to_p.z, 0, to_p.x).normalized() * (1.0 if _rng.randf() < 0.5 else -1.0)
					if _strafe > 0.0:
						dir = _strafe_dir
						speed = WALK
				else:
					_lose_timer -= delta
					dir = _dir_to(_last_seen)
					speed = RUN
					if _lose_timer <= 0.0:
						state = _default_state()
		"flee":
			speed = RUN
			dir = _dir_to(home if role != "raid" else WB.RAID_ENTRY)
			if dir == Vector3.ZERO:
				if role == "raid":
					gone = true
					visible = false
					collision_layer = 0
				else:
					state = "idle"
		"raid":
			var door: Vector3 = WB.BLOCKHOUSE_CENTRE + Vector3(0, 0, WB.BLOCKHOUSE_D / 2.0 + 1.6)
			dir = _dir_to(door)
			speed = WALK * 1.2
			if dir == Vector3.ZERO:
				speed = 0.0
				_at_door(delta)
		"leave":
			speed = WALK * 1.2
			dir = _dir_to(WB.RAID_ENTRY)
			if dir == Vector3.ZERO:
				gone = true
				visible = false
				collision_layer = 0

	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	move_and_slide()
	var face := dir
	if state == "combat" and dist > 0.1:
		face = to_p / dist
	if face != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(face.x, face.z), clampf(8.0 * delta, 0.0, 1.0))


func _default_state() -> String:
	match role:
		"patrol":
			return "patrol"
		"raid":
			return "raid"
	return "idle"


## Raid party at the blast door: batter it while it holds, loot once it gives.
func _at_door(delta: float) -> void:
	if main._door_open or Game.door_hp <= 0.0:
		main.raid_breach()
		return
	_bang_cd -= delta
	if _bang_cd <= 0.0:
		_bang_cd = 1.5
		main.batter_door(4.0)


func _shoot(dist: float) -> void:
	if _fire_cd > 0.0:
		return
	_fire_cd = FIRE_COOLDOWN * _rng.randf_range(0.8, 1.3)
	var chance := 0.85 - dist / 30.0
	if main.player.is_moving:
		chance -= 0.2
	if Game.is_night():
		chance -= 0.2
	chance = clampf(chance, 0.12, 0.85)
	var from := global_position + Vector3(0, 1.3, 0)
	var to := target.global_position + Vector3(0, 1.2, 0)
	Sfx.play("gunshot", from, -2.0, 0.1)
	main._noise(global_position, 35.0)
	if _rng.randf() < chance:
		Game.damage(_rng.randf_range(9.0, 16.0), "Shot by a raider.")
		Sfx.play("hit", null, -3.0, 0.2)
		if Game.mask_filter > 0.0 and _rng.randf() < 0.15:
			Game.mask_filter = maxf(Game.mask_filter - 0.25, 0.0)
			Game.say("A round clips your mask — the filter is leaking.")
	else:
		to += Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1.5, 1.5))
	main._tracer(from, to)


func _can_see() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), target.global_position + Vector3(0, 1.2, 0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == target


func _dir_to(p: Vector3) -> Vector3:
	var v := p - global_position
	v.y = 0.0
	if v.length() < 0.8:
		return Vector3.ZERO
	if _nav_target.distance_to(p) > 0.5:
		_nav_target = p
		_agent.target_position = p
	var n := _agent.get_next_path_position() - global_position
	n.y = 0.0
	if n.length() < 0.05:
		n = v
	return n.normalized()
