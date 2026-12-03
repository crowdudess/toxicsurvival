extends CharacterBody3D
## Ghoul (GDD §9.2): few, territorial, reacts to noise and sight, faster and sharper-eyed at night.
## Radioactive up close (main.gd adds dose near living ghouls), and its hits can crack your mask seal.
## Steering is direct (no navmesh yet) with a simple side-step when stuck.

signal died(ghoul: Node3D)

const MAX_HP := 70.0
const WANDER_SPEED := 0.9
const ALERT_SPEED := 2.2
const CHASE_SPEED_DAY := 3.2
const CHASE_SPEED_NIGHT := 3.9
const SIGHT_DAY := 8.0
const SIGHT_NIGHT := 13.0
const ATTACK_RANGE := 1.3
const ATTACK_COOLDOWN := 1.2
const LEASH := 30.0                 # gives up and goes home beyond this distance from its nest

var target: Node3D                  # the player
var home: Vector3
var hp := MAX_HP
var dead := false
var state := "idle"                 # idle | alert | chase | return

var _goal := Vector3.ZERO
var _timer := 0.0
var _lose_timer := 0.0
var _attack_cd := 0.0
var _stuck := 0.0
var _side_left := 0.0
var _side_dir := Vector3.ZERO
var _flash := 0.0
var _mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _agent: NavigationAgent3D
var _shriek_cd := 0.0
var foe = null                      # what it's hunting right now: the player or a raider
var _pick_t := 0.0
var _nav_target := Vector3(INF, INF, INF)
var down_left := 0.0                # knocked flat: helpless until it gets up (stomp it!)
var stagger_left := 0.0             # shoved: reeling back, can't attack
var _push := Vector3.ZERO
var _stand_y := 0.0


func _ready() -> void:
	add_to_group("hittable")
	collision_layer = 2                  # characters: don't block sight rays
	collision_mask = 3
	add_to_group("ghoul")
	_rng.randomize()
	home = global_position
	_goal = home
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.6
	_agent.target_desired_distance = 0.8
	_agent.avoidance_enabled = false
	add_child(_agent)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.6
	cs.shape = cap
	cs.position.y = 0.8
	add_child(cs)

	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.58, 0.66, 0.50)
	_mat.emission_enabled = true
	_mat.emission = Color(0.35, 0.9, 0.3)
	_mat.emission_energy_multiplier = 0.15
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.6
	body.mesh = cm
	body.material_override = _mat
	body.position = Vector3(0, 0.8, 0.08)
	body.rotation.x = 0.25                  # hunched forward
	add_child(body)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.2, 0.1)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.2, 0.1)
	eye_mat.emission_energy_multiplier = 3.0
	for x in [-0.09, 0.09]:
		var eye := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.04
		sm.height = 0.08
		eye.mesh = sm
		eye.material_override = eye_mat
		eye.position = Vector3(x, 1.5, 0.38)
		add_child(eye)


func hear(pos: Vector3) -> void:
	if dead or state == "chase":
		return
	state = "alert"
	_goal = pos
	_timer = 4.0


func hit(amount: float, attacker: Node3D = null) -> void:
	if dead:
		return
	foe = attacker if attacker != null else target
	hp -= amount
	_flash = 0.15
	Sfx.play("hit", global_position + Vector3(0, 1.0, 0), 0.0, 0.15)
	state = "chase"
	_lose_timer = 5.0
	if hp <= 0.0:
		_die()


func is_down() -> bool:
	return down_left > 0.0 and not dead


## Shoved or hit hard: reels back for `t` seconds, sliding along `push` (m/s).
func stagger(t: float, push := Vector3.ZERO) -> void:
	if dead or is_down():
		return
	stagger_left = maxf(stagger_left, t)
	_push = push
	_attack_cd = maxf(_attack_cd, t)


## Knocked flat on its back for `t` seconds.
func knock_down(t: float, push := Vector3.ZERO) -> void:
	if dead:
		return
	if not is_down():
		_stand_y = position.y
		rotation.x = -PI / 2.0
		position.y += 0.3
	down_left = maxf(down_left, t)
	stagger_left = 0.0
	_push = push
	state = "chase"
	_lose_timer = 5.0


func _get_up() -> void:
	down_left = 0.0
	rotation.x = 0.0
	position.y = _stand_y
	_attack_cd = 0.6


## Restores a ghoul that was already dead in a save (no loot, no message).
func lie_dead() -> void:
	hp = 0.0
	dead = true
	state = "dead"
	collision_layer = 0
	collision_mask = 0
	rotation.x = -PI / 2.0
	position.y = 0.3
	if _mat:
		_mat.emission_energy_multiplier = 0.0


func _die() -> void:
	down_left = 0.0
	stagger_left = 0.0
	dead = true
	state = "dead"
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	rotation.x = -PI / 2.0
	position.y = 0.3
	_mat.emission_energy_multiplier = 0.0
	died.emit(self)


func _physics_process(delta: float) -> void:
	if dead or target == null:
		return
	if _flash > 0.0:
		_flash -= delta
		_mat.emission = Color(1, 1, 1) if _flash > 0.0 else Color(0.35, 0.9, 0.3)
		_mat.emission_energy_multiplier = 1.5 if _flash > 0.0 else 0.15
	if Game.dead:
		velocity = Vector3.ZERO
		return
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	if down_left > 0.0 or stagger_left > 0.0:
		_push = _push.move_toward(Vector3.ZERO, 8.0 * delta)
		velocity = Vector3(_push.x, 0.0, _push.z)
		if down_left > 0.0:
			global_position += velocity * delta             # sliding on its back
			down_left -= delta
			if down_left <= 0.0:
				_get_up()
		else:
			move_and_slide()
			stagger_left -= delta
		return
	_shriek_cd = maxf(_shriek_cd - delta, 0.0)
	var night := Game.is_night()
	var sight := SIGHT_NIGHT if night else SIGHT_DAY
	var past_leash := global_position.distance_to(home) > LEASH

	# Pick what to hunt: the player or a raider, whichever is closest and noticed.
	_pick_t -= delta
	if _pick_t <= 0.0:
		_pick_t = 0.4
		var best: Node3D = null
		var best_d := INF
		for cand in _candidates():
			var d := global_position.distance_to(cand.global_position)
			if d < best_d and (d < 2.5 or (d < sight and not past_leash and _can_see(cand))):
				best = cand
				best_d = d
		if best != null:
			if state != "chase" and _shriek_cd <= 0.0:
				_shriek_cd = 10.0
				if best == target:
					Game.say("Something shrieks nearby.")
				Sfx.play("ghoul_shriek", global_position + Vector3(0, 1.4, 0), 0.0, 0.15)
			foe = best
			state = "chase"
			_lose_timer = 4.0
	if foe != null and not _valid(foe):
		foe = null

	var to_foe := Vector3.ZERO
	var dist := INF
	if foe != null:
		to_foe = foe.global_position - global_position
		to_foe.y = 0.0
		dist = to_foe.length()

	if state == "chase":
		if foe == null:
			state = "idle"
		elif dist >= 2.5 and not (dist < sight and _can_see(foe)):
			_lose_timer -= delta
			if _lose_timer <= 0.0:
				state = "alert"
				_goal = foe.global_position
				_timer = 4.0
				foe = null
	if state != "return" and state != "chase" and past_leash:
		state = "return"
	elif state == "chase" and past_leash and dist >= 2.5:
		state = "return"
		foe = null

	var speed := 0.0
	var dir := Vector3.ZERO
	match state:
		"idle":
			_timer -= delta
			if _timer <= 0.0:
				_goal = home + Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4))
				_timer = _rng.randf_range(3.0, 6.0)
			speed = WANDER_SPEED
			dir = _dir_to(_goal)
		"alert":
			speed = ALERT_SPEED
			dir = _dir_to(_goal)
			if dir == Vector3.ZERO:
				_timer -= delta
				if _timer <= 0.0:
					state = "idle"
		"chase":
			speed = CHASE_SPEED_NIGHT if night else CHASE_SPEED_DAY
			if dist <= ATTACK_RANGE:
				speed = 0.0
				_try_attack()
			elif dist < 3.0 and _can_see(foe):
				dir = to_foe / dist              # close and in sight: lunge straight at it
			else:
				dir = _nav_dir(foe.global_position)
		"return":
			speed = ALERT_SPEED
			dir = _dir_to(home)
			if dir == Vector3.ZERO:
				state = "idle"

	# Simple unstick: if pushing but not moving, side-step for a moment
	if _side_left > 0.0:
		_side_left -= delta
		dir = _side_dir
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	var before := global_position
	move_and_slide()
	if speed > 0.0 and dir != Vector3.ZERO and _side_left <= 0.0:
		if global_position.distance_to(before) < speed * delta * 0.25:
			_stuck += delta
			if _stuck > 0.4:
				_stuck = 0.0
				_side_dir = Vector3(-dir.z, 0, dir.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
				_side_left = 0.8
		else:
			_stuck = 0.0
	var face := dir if dir != Vector3.ZERO else (to_foe / maxf(dist, 0.01) if state == "chase" and foe != null else Vector3.ZERO)
	if face != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(face.x, face.z), clampf(8.0 * delta, 0.0, 1.0))


## Living things a ghoul will hunt: the player (when on the surface) and raiders.
func _candidates() -> Array:
	var out: Array = []
	if Game.zone == "surface":
		out.append(target)
	for r in get_tree().get_nodes_in_group("raider"):
		if _valid(r):
			out.append(r)
	return out


func _valid(n) -> bool:
	if not is_instance_valid(n):
		return false
	if n == target:
		return Game.zone == "surface" and not Game.dead
	return not n.dead and not n.gone


## Direction toward `p` along the navmesh; arrived (< 0.6 m) returns ZERO.
func _dir_to(p: Vector3) -> Vector3:
	var v := p - global_position
	v.y = 0.0
	if v.length() < 0.6:
		return Vector3.ZERO
	return _nav_dir(p)


func _nav_dir(p: Vector3) -> Vector3:
	if _nav_target.distance_to(p) > 0.5:
		_nav_target = p
		_agent.target_position = p
	var v := _agent.get_next_path_position() - global_position
	v.y = 0.0
	if v.length() < 0.05:                       # no path yet (or unreachable): steer straight
		v = p - global_position
		v.y = 0.0
	if v.length() < 0.05:
		return Vector3.ZERO
	return v.normalized()


func _can_see(who: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.4, 0), who.global_position + Vector3(0, 1.2, 0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == who


func _try_attack() -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = ATTACK_COOLDOWN
	if foe != target:
		foe.hit(_rng.randf_range(8.0, 14.0), self)       # raiders get torn up too
		return
	Sfx.play("hit", null, -3.0, 0.2)
	Game.damage(_rng.randf_range(8.0, 14.0), "Torn apart by a ghoul.")
	if _rng.randf() < 0.55:
		Game.ghoul_wound()
	if target.down_left <= 0.0 and _rng.randf() < Game.knockdown_risk():
		target.knock_down(1.5)
		Game.say("Too tired to hold it off — it drags you to the ground!")
		return
	if Game.mask_filter > 0.0 and _rng.randf() < 0.3:
		Game.mask_filter = maxf(Game.mask_filter - 0.2, 0.0)
		Game.say("Claws catch your mask — the seal is damaged and the filter takes a hit.")
	else:
		Game.say("The ghoul rakes you.")
