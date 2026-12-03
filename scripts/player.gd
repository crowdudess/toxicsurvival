extends CharacterBody3D
## Player movement and timed actions. Game state lives in the Game autoload.

const WALK_SPEED := 3.0
const SPRINT_SPEED := 5.2
const GRAVITY := 20.0

var camera: Camera3D
var is_moving := false
var is_sprinting := false
var mask_open := false            # true while swapping filters: you breathe raw air
var scripted := false             # true during cutscene-style moves (walking the stairs)
var attack_cd := 0.0
var down_left := 0.0              # knocked to the ground
var aiming := false               # right-click held: slow walk, facing set by main.gd

# Timed action (searching, transferring, swapping filters...). Moving cancels it.
var busy_left := 0.0
var busy_total := 0.0
var busy_label := ""
var _busy_done: Callable


func start_action(label: String, seconds: float, done: Callable) -> bool:
	if busy_left > 0.0 or Game.dead or scripted:
		return false
	busy_label = label
	busy_total = seconds
	busy_left = seconds
	_busy_done = done
	return true


func cancel_action(reason := "") -> void:
	if busy_left <= 0.0:
		return
	busy_left = 0.0
	mask_open = false
	if reason != "":
		Game.say(reason)


func try_swap_filter(item: Dictionary = {}) -> void:
	if not Game.has_mask():
		Game.say("No working gas mask to fit a filter to.")
		return
	if Game.spare_filters(Game.inventory) == 0:
		Game.say("No spare mask filter.")
		return
	if start_action("Swapping mask filter", 3.0, Callable(Game, "swap_filter").bind(item)):
		mask_open = true
		if Game.zone == "surface":
			Game.say("Unscrewing the filter... hold your breath.")


func exertion() -> float:
	var e := 0.7
	if is_moving:
		e = 1.0
	if is_sprinting:
		e = 2.0
	var enc := Game.encumbrance()
	if enc == "Heavy" or enc == "Overloaded":
		e += 0.5
	return e


func _physics_process(delta: float) -> void:
	if Game.dead or scripted:
		velocity = Vector3.ZERO
		return
	attack_cd = maxf(attack_cd - delta, 0.0)
	if down_left > 0.0:
		velocity = Vector3.ZERO
		down_left -= delta
		Game.stamina_tick(delta, false, false, false, Game.zone == "surface" and not mask_open)
		if down_left <= 0.0:
			_get_up()
		return

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3.ZERO
	if camera and input != Vector2.ZERO:
		var b := camera.global_transform.basis
		var fwd := -b.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := b.x
		right.y = 0.0
		right = right.normalized()
		dir = (right * input.x - fwd * input.y).normalized()

	if dir != Vector3.ZERO and busy_left > 0.0:
		cancel_action("Interrupted.")

	var enc := Game.encumbrance()
	is_moving = dir != Vector3.ZERO
	is_sprinting = is_moving and not aiming and Game.can_sprint() and Input.is_action_pressed("sprint") and (enc == "Light" or enc == "Loaded")
	var speed := SPRINT_SPEED if is_sprinting else WALK_SPEED
	if Game.stamina_level() == 3 and not is_sprinting:
		speed *= 0.85                                # stumbling
	if aiming:
		speed = WALK_SPEED * 0.5                     # creeping with the weapon up
	speed *= Game.move_factor()                      # broken or wounded legs
	match enc:
		"Loaded":
			speed *= 0.92
		"Heavy":
			speed *= 0.75
		"Overloaded":
			speed *= 0.45

	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	if is_moving and not aiming:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(12.0 * delta, 0.0, 1.0))

	Game.stamina_tick(delta, is_moving, is_sprinting, aiming, Game.zone == "surface" and not mask_open)
	if busy_left > 0.0:
		busy_left -= delta
		if busy_left <= 0.0:
			busy_left = 0.0
			mask_open = false
			if _busy_done.is_valid():
				_busy_done.call()


## Dragged down (by a ghoul while you're worn out): helpless for `t` seconds.
func knock_down(t: float) -> void:
	if down_left > 0.0 or Game.dead:
		return
	cancel_action()
	down_left = t
	rotation.x = -1.2
	position.y += 0.25


func _get_up() -> void:
	down_left = 0.0
	rotation.x = 0.0
	position.y -= 0.25
	Game.say("You scramble back to your feet.")
