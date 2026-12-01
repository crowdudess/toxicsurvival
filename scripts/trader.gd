extends CharacterBody3D
## Wandering trader (GDD §10.4): walks between stops, waits a few hours at each, announces
## himself on the radio. Barter only: he buys at half value, sells at full value, and pays
## less for contaminated goods. Restocks every morning. Attack him and he never trades again.

const Interactable = preload("res://scripts/interactable.gd")
const DB = preload("res://scripts/item_db.gd")
const WB = preload("res://scripts/world_builder.gd")

const SPEED := 2.0
const WAIT_HOURS := 3.0
const NAME := "Mirek"
const BUY_RATE := 0.5               # what he pays for your goods, as a share of value

var main
var stop := 0
var waiting := true
var wait_left := WAIT_HOURS         # game hours
var stock: Array = []
var credit := 0                     # value you've sold him and not yet spent
var stock_day := 0
var hostile := false
var hp := 60.0
var dead := false
var gone := false

var _stuck := 0.0
var _side_left := 0.0
var _side_dir := Vector3.ZERO
var _agent: NavigationAgent3D
var _nav_target := Vector3(INF, INF, INF)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("hittable")
	collision_layer = 2                  # characters: don't block sight rays
	collision_mask = 3
	_rng.randomize()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 0.6
	_agent.target_desired_distance = 0.8
	add_child(_agent)

	# Long grey coat, wide hat, a huge frame pack and a lantern you can see at night
	_mesh(_capsule(0.32, 1.75), Color(0.46, 0.46, 0.42), Vector3(0, 0.875, 0))
	_mesh(_cyl(0.32, 0.06), Color(0.22, 0.20, 0.17), Vector3(0, 1.78, 0))
	_mesh(_box(Vector3(0.7, 1.1, 0.5)), Color(0.40, 0.30, 0.18), Vector3(0, 1.3, -0.42))
	_mesh(_box(Vector3(0.9, 0.25, 0.6)), Color(0.30, 0.36, 0.28), Vector3(0, 1.95, -0.42))
	var lantern := OmniLight3D.new()
	lantern.position = Vector3(0.35, 1.1, 0.25)
	lantern.light_color = Color(1.0, 0.75, 0.40)
	lantern.light_energy = 1.4
	lantern.omni_range = 6.0
	add_child(lantern)

	var it := Interactable.new()
	it.position = Vector3(0, 0.6, 0)
	it.radius = 2.2
	it.action = Callable(main, "open_trade").bind(self)
	it.label_func = Callable(self, "trade_label")
	add_child(it)


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	return m


func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r * 1.4
	m.height = h
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _mesh(mesh: Mesh, c: Color, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func display_name() -> String:
	return NAME


func buy_rate() -> float:
	return BUY_RATE


func trade_label() -> String:
	if hostile:
		return "%s — keeps his distance" % NAME
	return "Trader %s — %d items  [barter]" % [NAME, stock.size()]


func stop_name() -> String:
	return String(WB.TRADER_STOPS[stop]["name"])


func restock() -> void:
	stock.clear()
	for id in DB.roll("trader", _rng.randi_range(8, 12), _rng):
		stock.append(Game.make_item(id, 0.0))
	stock_day = Game.day()


func hit(amount: float) -> void:
	if dead or gone:
		return
	hp -= amount
	Sfx.play("hit", global_position + Vector3(0, 1.0, 0), 0.0, 0.15)
	if not hostile:
		hostile = true
		waiting = false
		Game.say("%s: \"Madman!\" He runs. He won't trade with you again." % NAME)
	if hp <= 0.0:
		dead = true
		velocity = Vector3.ZERO
		collision_layer = 0
		rotation.x = -PI / 2.0
		position.y = 0.3
		main.trader_died(self)


func _physics_process(delta: float) -> void:
	if dead or gone:
		return
	if Game.day() != stock_day and not hostile:
		restock()
	var dir := Vector3.ZERO
	if hostile:
		dir = _dir_to(WB.RAID_ENTRY * Vector3(-1, 1, 1))   # flees off the east edge
		if dir == Vector3.ZERO:
			gone = true
			visible = false
			collision_layer = 0
	elif waiting:
		wait_left -= delta * Game.TIME_SCALE / 3600.0
		if wait_left <= 0.0 and not _player_trading():
			waiting = false
			stop = (stop + 1) % WB.TRADER_STOPS.size()
	else:
		var p: Vector3 = WB.TRADER_STOPS[stop]["pos"]
		dir = _dir_to(p)
		if dir == Vector3.ZERO:
			waiting = true
			wait_left = WAIT_HOURS
			Game.trader_arrived(NAME, stop_name())
	var speed := SPEED * (2.0 if hostile else 1.0)
	if _side_left > 0.0 and dir != Vector3.ZERO:
		_side_left -= delta
		dir = _side_dir
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 20.0 * delta
	var before := global_position
	move_and_slide()
	_unstick(dir, speed, before, delta)
	if dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(6.0 * delta, 0.0, 1.0))


func _player_trading() -> bool:
	return main.hud.trade.visible and main.hud.trade.trader == self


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
