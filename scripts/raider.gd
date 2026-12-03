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
var weapon := "rifle"               # "rifle": long range, steady · "shotgun": short range, brutal up close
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
var _stuck := 0.0
var _side_left := 0.0
var _side_dir := Vector3.ZERO
var foe = null                      # current enemy: the player or a ghoul
var _pick_t := 0.0
var stagger_left := 0.0             # shoved or butt-stroked: reeling, can't shoot
var _push := Vector3.ZERO


func _ready() -> void:
	add_to_group("hittable")
	collision_layer = 2                  # characters: don't block sight rays
	collision_mask = 3
	add_to_group("raider")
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
	if weapon == "shotgun":
		_add_mesh(_box(Vector3(0.08, 0.1, 0.7)), _solid(Color(0.30, 0.22, 0.15)), Vector3(0.26, 1.15, 0.25))
	else:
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


func hit(amount: float, attacker: Node3D = null) -> void:
	if dead:
		return
	if state != "flee":
		foe = attacker if attacker != null else target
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
		_last_seen = foe.global_position


func _die() -> void:
	dead = true
	state = "dead"
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	rotation.x = -PI / 2.0
	position.y = 0.3
	died.emit(self)


## Shoved or butt-stroked: reels back for `t` seconds (raiders keep their feet).
func stagger(t: float, push := Vector3.ZERO) -> void:
	if dead:
		return
	stagger_left = maxf(stagger_left, t)
	_push = push
	_fire_cd = maxf(_fire_cd, t + 0.3)


func knock_down(t: float, push := Vector3.ZERO) -> void:
	stagger(t * 0.5, push)


func is_down() -> bool:
	return false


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
	if stagger_left > 0.0:
		stagger_left -= delta
		_push = _push.move_toward(Vector3.ZERO, 8.0 * delta)
		velocity = Vector3(_push.x, 0.0, _push.z)
		move_and_slide()
		return

	var night := Game.is_night()

	# Perception: you first (a flashlight at night gives you away), otherwise any ghoul closing in
	if state != "flee":
		_pick_t -= delta
		if _pick_t <= 0.0:
			_pick_t = 0.4
			var seen = _spot(night)
			if seen != null:
				if seen == target and (state != "combat" or foe != target):
					Game.say("Shouting — raiders have spotted you!")
				foe = seen
				state = "combat"
				_lose_timer = 8.0
				_last_seen = foe.global_position
	if foe != null and not _valid(foe):
		foe = null
	var to_p := Vector3.ZERO
	var dist := INF
	if foe != null:
		to_p = foe.global_position - global_position
		to_p.y = 0.0
		dist = to_p.length()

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
			if foe == null:
				state = _default_state()
			else:
				var in_sight := dist < fire_range() and _can_see(foe)
				if in_sight:
					_last_seen = foe.global_position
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

	if _side_left > 0.0:
		_side_left -= delta
		dir = _side_dir
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	var before := global_position
	move_and_slide()
	_unstick(dir, speed, before, delta)
	var face := dir
	if state == "combat" and foe != null and dist > 0.1:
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
		state = "leave"                  # late arrivals don't wait around at a looted door
		return
	_bang_cd -= delta
	if _bang_cd <= 0.0:
		_bang_cd = 1.5
		main.batter_door(4.0)


func fire_range() -> float:
	return 9.0 if weapon == "shotgun" else FIRE_RANGE


func _shoot(dist: float) -> void:
	if _fire_cd > 0.0:
		return
	_fire_cd = FIRE_COOLDOWN * _rng.randf_range(0.8, 1.3)
	if foe != target:
		_shoot_ghoul(dist)
		return
	var chance := 0.85 - dist / 30.0
	if weapon == "shotgun":
		chance = 0.95 - dist / 12.0                    # a spread of pellets rarely misses up close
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
		var dmg := _rng.randf_range(9.0, 16.0)
		if weapon == "shotgun":
			dmg = _rng.randf_range(14.0, 30.0) * clampf(1.0 - (dist - 4.0) / 8.0, 0.35, 1.0)
		Game.damage(dmg, "Shot by a raider.")
		Game.gunshot_wound()
		Sfx.play("hit", null, -3.0, 0.2)
		if Game.mask_filter > 0.0 and _rng.randf() < 0.15:
			Game.mask_filter = maxf(Game.mask_filter - 0.25, 0.0)
			Game.say("A round clips your mask — the filter is leaking.")
	else:
		to += Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.6, 0.6), _rng.randf_range(-1.5, 1.5))
	main._tracer(from, to)


func _shoot_ghoul(dist: float) -> void:
	var from := global_position + Vector3(0, 1.3, 0)
	var to: Vector3 = foe.global_position + Vector3(0, 1.0, 0)
	Sfx.play("gunshot", from, -2.0, 0.1)
	main._noise(global_position, 35.0)
	var chance := clampf(0.9 - dist / 30.0 - (0.1 if Game.is_night() else 0.0), 0.2, 0.9)
	if _rng.randf() < chance:
		foe.hit(_rng.randf_range(16.0, 26.0), self)
	else:
		to += Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-1.2, 1.2))
	main._tracer(from, to)


## Who this raider notices right now: the player has priority, else the nearest ghoul in range.
func _spot(night: bool):
	if Game.zone == "surface" and not Game.dead:
		var sight := SIGHT_NIGHT if night and not Game.flashlight_lit() else SIGHT_DAY
		var d := global_position.distance_to(target.global_position)
		if d < 3.0 or (d < sight and _can_see(target)):
			return target
	var best = null
	var best_d := 14.0 if not night else 9.0
	for g in get_tree().get_nodes_in_group("ghoul"):
		if g.dead:
			continue
		var dg := global_position.distance_to(g.global_position)
		if dg < best_d and (dg < 3.0 or _can_see(g)):
			best = g
			best_d = dg
	return best


func _valid(n) -> bool:
	if not is_instance_valid(n):
		return false
	if n == target:
		return Game.zone == "surface" and not Game.dead
	return not n.dead


func _can_see(who: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), who.global_position + Vector3(0, 1.2, 0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == who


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


## If pushing but not moving (a wreck on the road, a crowd at a doorway), side-step for a moment.
func _unstick(dir: Vector3, speed: float, before: Vector3, delta: float) -> void:
	if speed <= 0.0 or dir == Vector3.ZERO or _side_left > 0.0:
		return
	if global_position.distance_to(before) < speed * delta * 0.25:
		_stuck += delta
		if _stuck > 0.4:
			_stuck = 0.0
			_side_dir = Vector3(-dir.z, 0, dir.x) * (1.0 if randf() < 0.5 else -1.0)
			_side_left = 0.8
	else:
		_stuck = 0.0
