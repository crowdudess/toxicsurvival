extends SceneTree
## Engine tests for stamina (endurance): sprinting and fighting tire you, a tired fighter is slower
## and weaker, a spent one can be dragged down by a ghoul.
## Run: godot --headless --path . --fixed-fps 60 -s res://tools/test_stamina.gd   (exit 0 = pass)

var game
var main
var fails := 0


func _initialize() -> void:
	_run()


func _check(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _wait(n: int) -> void:
	for i in n:
		game.health = 100.0
		game.hunger = 100.0
		game.thirst = 100.0
		game.mask_filter = 1.0
		await physics_frame


func _swing() -> void:
	main.player.attack_cd = 0.0
	main._aim_override = Vector3(0, 0, 1)
	main._attack()
	main._aim_override = null


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	main = current_scene
	main._enter_zone("surface", Vector3(-60, 0.1, 25))
	for g in main.ghouls:
		g.global_position = Vector3(100, 0.1, 100)
		g.home = g.global_position
	for h in main.hounds:                               # and the hound packs
		h.set_physics_process(false)
		h.global_position = Vector3(-150, 0.1, 150)
	game.inventory.clear()

	# ---------- sprinting drains, resting recovers
	_check(is_equal_approx(game.stamina, 100.0), "you start fresh")
	Input.action_press("sprint")
	Input.action_press("move_right")
	await _wait(60 * 3)
	_check(main.player.is_sprinting and game.stamina < 85.0, "sprinting drains stamina (%.0f after 3 s)" % game.stamina)
	await _wait(60 * 12)
	_check(not main.player.is_sprinting and not game.can_sprint(), "once spent you can't keep sprinting (%.0f)" % game.stamina)
	Input.action_release("sprint")
	Input.action_release("move_right")
	var low: float = game.stamina
	await _wait(60 * 4)
	_check(game.stamina > low + 15.0, "standing still you catch your breath (%.0f -> %.0f)" % [low, game.stamina])
	await _wait(60 * 4)
	_check(game.can_sprint(), "and can sprint again after a rest")

	# ---------- fighting tires you, and tired swings are slower and weaker
	game.inventory.append(game.make_item("sledgehammer"))
	game.equip("sledgehammer")
	game.stamina = 100.0
	_swing()
	var fresh_cd: float = main.player.attack_cd
	_check(game.stamina < 90.0, "a sledgehammer swing costs stamina (%.0f left)" % game.stamina)
	for i in 5:
		_swing()
	_check(game.stamina_level() >= 2, "six heavy swings leave you exhausted (%s)" % game.STAMINA_NAMES[game.stamina_level()])
	game.stamina = 20.0
	_swing()
	var tired_cd: float = main.player.attack_cd
	_check(tired_cd > fresh_cd * 1.3, "exhausted swings are slower (%.2f s vs %.2f s)" % [tired_cd, fresh_cd])
	_check(game.combat_power() < 1.0 and game.knock_power() < 0.7, "and hit softer, knocking down less")
	game.stamina = 50.0
	var t_fresh := 1.0
	game.stamina = 5.0
	_check(game.aim_time_factor() > t_fresh * 1.4 and game.arm_sway() > 2.0, "heavy breathing slows and shakes your aim")

	# ---------- spent: a ghoul can drag you to the ground
	var g = main.ghouls[0]
	g.dead = false
	g.hp = 9999.0
	g.collision_layer = 2
	g.collision_mask = 3
	g.global_position = main.player.global_position + Vector3(0, 0, 1.0)
	g.home = g.global_position
	var was_down := false
	var tried_attack_while_down := false
	for i in 60 * 20:
		game.health = 100.0
		game.stamina = 3.0
		await physics_frame
		if main.player.down_left > 0.0:
			was_down = true
			main.player.attack_cd = 0.0
			var hp0: float = g.hp
			_swing()
			tried_attack_while_down = g.hp == hp0
			break
	_check(was_down, "a ghoul drags a spent player to the ground")
	_check(tried_attack_while_down, "you can't fight back while you're down")
	g.global_position = Vector3(100, 0.1, 100)
	g.home = g.global_position
	await _wait(60 * 2)
	_check(main.player.down_left <= 0.0 and main.player.rotation.x == 0.0, "you get back up")

	# ---------- fresh players can't be knocked down
	_check(is_equal_approx(_risk_at(100.0), 0.0), "a fresh player is never dragged down")

	# ---------- sleep restores, and it's saved
	game.stamina = 22.0
	main._enter_zone("bunker", main.WorldBuilder.BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	main.save_game(true)
	var st: Dictionary = game.read_save()
	_check(is_equal_approx(float(st["state"]["stamina"]), 22.0), "stamina is saved")
	game.co2 = 0.0
	game.sleep(2.0)
	_check(game.stamina >= 99.0, "sleeping restores stamina")
	game.delete_save()

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _risk_at(s: float) -> float:
	var old: float = game.stamina
	game.stamina = s
	var r: float = game.knockdown_risk()
	game.stamina = old
	return r
