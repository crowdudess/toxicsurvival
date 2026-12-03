extends CharacterBody3D
## Ash hound (GDD §9.3): feral dogs that hunt in packs, by scent more than sight.
## - Scent carries on the wind: downwind of you a hound smells you from far away, upwind only
##   close. Rain washes scent out. Walls don't stop a smell.
## - One hound that finds you calls the whole pack. They are faster than you can sprint.
## - Hit-and-run: dart in, bite (they go for the legs), break off, circle, come again.
## - Cowards in the end: a gunshot close by, a packmate dying or being badly hurt sends them
##   running. They come back once their nerve returns.

signal died(hound: Node3D)

const MAX_HP := 34.0
const ROAM_SPEED := 1.3
const TROT_SPEED := 3.2
const RUN_SPEED := 6.0              # the player sprints at 5.2: you can't outrun a pack
const FLEE_SPEED := 6.5
const SIGHT_DAY := 11.0
const SIGHT_NIGHT := 7.0
const SCENT_BASE := 8.0             # metres, in still air or upwind
const SCENT_DOWNWIND := 26.0        # extra metres directly downwind in a strong wind
const BITE_RANGE := 1.15
const BITE_COOLDOWN := 1.0
const LEASH := 45.0
const NERVE_REGEN := 9.0            # nerve points per second while not under fire

var target: Node3D                  # the player
var home: Vector3                   # the den
var pack: Array = []                # every hound of this pack (shared array, includes self)
var hp := MAX_HP
var dead := false
var state := "idle"                 # idle | sniff | chase | circle | flee | return
var nerve := 100.0                  # below 35 the hound bolts

var _goal := Vector3.ZERO
var _timer := 0.0
var _lose_timer := 0.0
var _attack_cd := 0.0
var _circle_left := 0.0
var _circle_sign := 1.0
var _flee_from := Vector3.ZERO
var _flee_left := 0.0
var _stuck := 0.0
var _side_left := 0.0
var _side_dir := Vector3.ZERO
var _flash := 0.0
var _mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _agent: NavigationAgent3D
var _nav_target := Vector3(INF, INF, INF)
var _bark_cd := 0.0
var _sense_t := 0.0
var down_left := 0.0
var stagger_left := 0.0
var _push := Vector3.ZERO
var _stand_y := 0.0


func _ready() -> void:
	add_to_group("hittable")
	add_to_group("hound")
	# Own layer: walls stop it and shots/swings find it, but it never body-blocks people on a road
	# (a dog slips between legs; a pack idling near a route must not wedge the trader or raiders)
	collision_layer = 4
	collision_mask = 1
	_rng.randomize()
	if home == Vector3.ZERO:
		home = global_position
	_goal = home
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.6
	_agent.target_desired_distance = 0.8
	_agent.avoidance_enabled = false
	add_child(_agent)
	# Hit box: taller than the dog so shots fired from the hip at chest height still connect
	# (the isometric view reads aim in 2D; the grey-box has no aim-down for low targets).
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.55, 1.4, 0.85)
	cs.shape = box
	cs.position.y = 0.7
	add_child(cs)

	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.30, 0.28, 0.26)
	_mat.emission_enabled = true
	_mat.emission = Color(0.6, 0.25, 0.15)
	_mat.emission_energy_multiplier = 0.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.18, 0.16, 0.15)
	_part(_box(Vector3(0.36, 0.34, 0.9)), _mat, Vector3(0, 0.55, 0))                 # body
	_part(_box(Vector3(0.28, 0.28, 0.36)), _mat, Vector3(0, 0.78, 0.55))             # head
	_part(_box(Vector3(0.16, 0.14, 0.24)), dark, Vector3(0, 0.72, 0.8))              # muzzle
	for x in [-0.09, 0.09]:
		var ear := _part(_box(Vector3(0.06, 0.14, 0.05)), dark, Vector3(x, 0.97, 0.5))
		ear.rotation.z = x * 3.0
	for p in [Vector3(-0.13, 0.2, 0.32), Vector3(0.13, 0.2, 0.32), Vector3(-0.13, 0.2, -0.32), Vector3(0.13, 0.2, -0.32)]:
		_part(_box(Vector3(0.09, 0.4, 0.09)), dark, p)                                 # legs
	var tail := _part(_box(Vector3(0.06, 0.06, 0.38)), dark, Vector3(0, 0.62, -0.58))
	tail.rotation.x = 0.5
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.6, 0.1)
	eye_mat.emission_enabled = true
	eye_mat.emission = Color(1.0, 0.55, 0.1)
	eye_mat.emission_energy_multiplier = 2.0
	for x in [-0.07, 0.07]:
		_part(_box(Vector3(0.04, 0.04, 0.02)), eye_mat, Vector3(x, 0.84, 0.74))


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _part(mesh: Mesh, m: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	add_child(mi)
	return mi


# ---------------------------------------------------------------- senses

## How far this hound can smell `pos` right now (wind direction, wind strength, rain).
func scent_range(pos: Vector3) -> float:
	var wv := Game.wind_vec()                      # the direction the wind blows toward
	var from_prey := Vector2(global_position.x - pos.x, global_position.z - pos.z)
	var along := 0.0
	if from_prey.length() > 0.01:
		along = maxf(from_prey.normalized().dot(wv), 0.0)   # 1 = straight downwind of the prey
	var r := SCENT_BASE + SCENT_DOWNWIND * Game.wind_strength * along * along
	return r * Game.weather_factor("scent")


func smells(who: Node3D) -> bool:
	return global_position.distance_to(who.global_position) < scent_range(who.global_position)


func sees(who: Node3D) -> bool:
	var sight := (SIGHT_NIGHT if Game.is_night() else SIGHT_DAY) * Game.weather_factor("sight")
	if global_position.distance_to(who.global_position) > sight:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.8, 0), who.global_position + Vector3(0, 1.0, 0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == who


func hear(pos: Vector3) -> void:
	if dead or state == "chase" or state == "circle" or state == "flee":
		return
	state = "sniff"
	_goal = pos
	_timer = 5.0


## Something frightening at `pos` (a gunshot, a dying packmate). `amount` comes off its nerve.
func scare(pos: Vector3, amount: float) -> void:
	if dead:
		return
	nerve -= amount
	if nerve < 35.0:
		_bolt(pos)


func _bolt(from: Vector3) -> void:
	if state == "flee":
		_flee_left = maxf(_flee_left, 3.0)
		return
	state = "flee"
	_flee_from = from
	_flee_left = _rng.randf_range(4.0, 7.0)
	Sfx.play("hound_bark", global_position + Vector3(0, 0.7, 0), -4.0, 0.08, 1.6)   # a yelp


## The whole pack turns on `who`.
func alert_pack(who: Node3D) -> void:
	for h in pack:
		if is_instance_valid(h) and not h.dead and h.state != "flee":
			h._start_chase(who)


func _start_chase(who: Node3D) -> void:
	if state != "chase" and state != "circle" and _bark_cd <= 0.0:
		_bark_cd = 8.0
		Sfx.play("hound_bark", global_position + Vector3(0, 0.7, 0), 0.0, 0.15)
	if state != "circle":
		state = "chase"
	_lose_timer = 6.0


# ---------------------------------------------------------------- damage (same contract as ghouls)

func hit(amount: float, _attacker: Node3D = null) -> void:
	if dead:
		return
	hp -= amount
	_flash = 0.15
	Sfx.play("hit", global_position + Vector3(0, 0.6, 0), 0.0, 0.15)
	if hp <= 0.0:
		_die()
		return
	nerve -= 20.0 + amount
	if hp < MAX_HP * 0.35 or nerve < 35.0:
		_bolt(target.global_position if target else global_position)
	elif state != "flee":
		alert_pack(target)


func is_down() -> bool:
	return down_left > 0.0 and not dead


func stagger(t: float, push := Vector3.ZERO) -> void:
	if dead or is_down():
		return
	stagger_left = maxf(stagger_left, t)
	_push = push * 1.3                       # light: a shove sends it flying further
	_attack_cd = maxf(_attack_cd, t)


func knock_down(t: float, push := Vector3.ZERO) -> void:
	if dead:
		return
	if not is_down():
		_stand_y = position.y
		rotation.z = PI / 2.0
	down_left = maxf(down_left, t * 0.6)     # it scrambles up quicker than a ghoul
	stagger_left = 0.0
	_push = push * 1.3
	nerve -= 15.0


func _get_up() -> void:
	down_left = 0.0
	rotation.z = 0.0
	position.y = _stand_y
	_attack_cd = 0.4
	if nerve < 35.0:
		_bolt(target.global_position)


func lie_dead() -> void:
	hp = 0.0
	dead = true
	state = "dead"
	collision_layer = 0
	collision_mask = 0
	rotation.z = PI / 2.0
	position.y = 0.15


func _die() -> void:
	down_left = 0.0
	stagger_left = 0.0
	dead = true
	state = "dead"
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	rotation.z = PI / 2.0
	position.y = 0.15
	_mat.emission_energy_multiplier = 0.0
	# The rest of the pack loses its nerve
	for h in pack:
		if is_instance_valid(h) and h != self and not h.dead:
			h.scare(global_position, 30.0)
	died.emit(self)


# ---------------------------------------------------------------- behaviour

func _physics_process(delta: float) -> void:
	if dead or target == null:
		return
	if _flash > 0.0:
		_flash -= delta
		_mat.emission_energy_multiplier = 1.5 if _flash > 0.0 else 0.0
	if Game.dead:
		velocity = Vector3.ZERO
		return
	_attack_cd = maxf(_attack_cd - delta, 0.0)
	_bark_cd = maxf(_bark_cd - delta, 0.0)
	if state != "flee":
		nerve = minf(nerve + NERVE_REGEN * delta, 100.0)
	if down_left > 0.0 or stagger_left > 0.0:
		_push = _push.move_toward(Vector3.ZERO, 8.0 * delta)
		velocity = Vector3(_push.x, 0.0, _push.z)
		if down_left > 0.0:
			global_position += velocity * delta
			down_left -= delta
			if down_left <= 0.0:
				_get_up()
		else:
			move_and_slide()
			stagger_left -= delta
		return

	var prey_ok := Game.zone == "surface" and not Game.dead
	var past_leash := global_position.distance_to(home) > LEASH

	# Senses, a few times a second: nose first, then eyes
	_sense_t -= delta
	if _sense_t <= 0.0 and prey_ok and state != "flee" and not past_leash:
		_sense_t = 0.3
		if state != "chase" and state != "circle" and (smells(target) or sees(target)):
			alert_pack(target)
		elif state == "chase" or state == "circle":
			if smells(target) or sees(target):
				_lose_timer = 6.0

	var to_prey := target.global_position - global_position
	to_prey.y = 0.0
	var dist := to_prey.length()
	if (state == "chase" or state == "circle") and not prey_ok:
		state = "return"
	if state == "chase" or state == "circle":
		_lose_timer -= delta
		if _lose_timer <= 0.0:
			state = "sniff"                 # lost the trail: nose around where it went cold
			_goal = target.global_position
			_timer = 5.0
		elif past_leash and dist > 4.0:
			state = "return"

	var speed := 0.0
	var dir := Vector3.ZERO
	match state:
		"idle":
			_timer -= delta
			if _timer <= 0.0:
				_goal = home + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
				_timer = _rng.randf_range(3.0, 7.0)
			speed = ROAM_SPEED
			dir = _dir_to(_goal)
		"sniff":
			speed = TROT_SPEED
			dir = _dir_to(_goal)
			if dir == Vector3.ZERO:
				_timer -= delta
				if _timer <= 0.0:
					state = "return"
		"chase":
			speed = RUN_SPEED
			if dist <= BITE_RANGE:
				speed = 0.0
				_try_bite()
			elif dist < 4.0 and sees(target):
				dir = to_prey / dist
			else:
				dir = _nav_dir(target.global_position)
		"circle":
			# Break off after a bite: lope sideways around the prey at 3-4 m, then dive in again
			_circle_left -= delta
			speed = TROT_SPEED * 1.2
			var away := -to_prey / maxf(dist, 0.01)
			var side := Vector3(-away.z, 0, away.x) * _circle_sign
			dir = (side + away * clampf(3.5 - dist, -1.0, 1.0)).normalized()
			if _circle_left <= 0.0:
				state = "chase"
		"flee":
			_flee_left -= delta
			speed = FLEE_SPEED
			var off := global_position - _flee_from
			off.y = 0.0
			dir = off.normalized() if off.length() > 0.1 else Vector3(1, 0, 0)
			if _flee_left <= 0.0:
				state = "return"
				nerve = maxf(nerve, 60.0)
		"return":
			speed = TROT_SPEED
			dir = _dir_to(home)
			if dir == Vector3.ZERO:
				state = "idle"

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
				_side_left = 0.6
		else:
			_stuck = 0.0
	var face := dir if dir != Vector3.ZERO else (to_prey / maxf(dist, 0.01) if state == "chase" else Vector3.ZERO)
	if face != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(face.x, face.z), clampf(10.0 * delta, 0.0, 1.0))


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
	if v.length() < 0.05:
		v = p - global_position
		v.y = 0.0
	if v.length() < 0.05:
		return Vector3.ZERO
	return v.normalized()


func _try_bite() -> void:
	if _attack_cd > 0.0:
		return
	_attack_cd = BITE_COOLDOWN
	Sfx.play("hit", null, -5.0, 0.25)
	var part := Game.take_hit("bite")
	Game.damage(_rng.randf_range(4.0, 8.0) * (1.0 if part != "" else 0.35), "Run down by ash hounds.")
	if part != "":
		Game.say("A hound sinks its teeth in.")
		if _rng.randf() < 0.45:
			Game.hound_wound(part)
	# Several dogs hanging off a tired body pull it down
	var close := 0
	for h in pack:
		if is_instance_valid(h) and not h.dead and h.global_position.distance_to(target.global_position) < 2.0:
			close += 1
	if close >= 2 and target.down_left <= 0.0 and _rng.randf() < Game.knockdown_risk() * 0.6:
		target.knock_down(1.2)
		Game.say("The pack drags you down!")
	# Hit and run: break off and circle before the next dive
	state = "circle"
	_circle_left = _rng.randf_range(0.8, 1.8)
	_circle_sign = 1.0 if _rng.randf() < 0.5 else -1.0
