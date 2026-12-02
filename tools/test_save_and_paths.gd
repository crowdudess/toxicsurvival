extends SceneTree
## Engine-level tests: save/load round trip and ghoul pathfinding.
## Run: godot --headless --path . -s res://tools/test_save_and_paths.gd   (exit code 0 = pass)

var game
var fails := 0


func _initialize() -> void:
	_run()


func _check(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


## Empty piles (e.g. ghoul remains that rolled no loot) are cleaned up, not saved.
func _nonempty_piles(main) -> int:
	var n := 0
	for p in main.get_tree().get_nodes_in_group("pile"):
		if not p.items.is_empty():
			n += 1
	return n


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	var main = current_scene

	# ---------- change the world, then save
	game.game_minutes = 3000.0
	game.dose = 42.0
	game.mags["pistol"] = 3
	main._enter_zone("surface", Vector3(6, 0.1, 12))
	var c0 = main.builder.loot_containers[0]
	var c0_before: int = c0.items.size()
	var taken := 0
	if c0_before > 0:
		game.move_item(c0.items[0], c0.items, game.inventory)
		taken = 1
	main.drop_items([game.inventory[game.inventory.size() - 1]])
	main.ghouls[0].hit(999.0)
	main._door_left.rotation.y = -1.7
	main._door_open = true
	main.trader.credit = 77
	main.raiders[1].hit(999.0)
	game.camp_found = true
	game.door_hp = 40.0
	var seed: int = game.world_seed
	var inv_count: int = game.inventory.size()
	var pile_count := _nonempty_piles(main)
	main.save_game(true)
	_check(game.has_save(), "save file written")

	# ---------- load it back
	game.pending_load = game.read_save()
	reload_current_scene()
	await _wait(10)
	main = current_scene
	_check(game.world_seed == seed, "world seed restored")
	_check(absf(game.game_minutes - 3000.0) < 5.0, "clock restored")
	_check(absf(game.dose - 42.0) < 0.01 and game.mag("pistol") == 3, "player stats restored")
	_check(game.zone == "surface", "zone restored")
	_check(main.player.global_position.distance_to(Vector3(6, 0.1, 12)) < 0.5, "player position restored")
	_check(main.builder.loot_containers[0].items.size() == c0_before - taken, "container contents restored")
	_check(game.inventory.size() == inv_count, "inventory restored")
	_check(main.ghouls[0].dead, "dead ghoul stays dead")
	_check(_nonempty_piles(main) == pile_count, "ground piles restored (%d)" % pile_count)
	_check(main._door_open, "blast door state restored")
	_check(main.trader.credit == 77, "trader credit restored")
	_check(main.raiders[1].dead, "dead raider stays dead")
	_check(game.camp_found and absf(game.door_hp - 40.0) < 0.1, "map discovery and door damage restored")
	game.delete_save()

	# ---------- pathfinding: ghoul behind a house must walk around to the door
	main._enter_zone("surface", Vector3(18, 0.1, -12.5))     # inside the house at (18,-12), door south
	var g = main.ghouls[6]
	g.global_position = Vector3(18, 0.1, -17.5)                # behind the north wall
	g.home = g.global_position                                 # keep it well inside its leash
	g.state = "chase"
	g._lose_timer = 99.0
	var start_d: float = g.global_position.distance_to(main.player.global_position)
	var best := start_d
	for i in 60 * 20:
		game.health = 100.0
		g._lose_timer = 99.0
		await physics_frame
		best = minf(best, g.global_position.distance_to(main.player.global_position))
		if best < 1.6:
			break
	print("  ghoul path: start %.1f m, closest %.1f m, state %s" % [start_d, best, g.state])
	_check(best < 1.6, "ghoul navigates around the house to reach the player")

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
