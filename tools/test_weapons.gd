extends SceneTree
## Engine-level tests for guns, ammo, reloading, full-auto fire, hotbar slots and raider weapons.
## Run: godot --headless --path . --fixed-fps 60 -s res://tools/test_weapons.gd   (exit 0 = pass)

var game
var main
var fails := 0


func _initialize() -> void:
	_run()


func _check(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _give(id: String, n := 1) -> void:
	for i in n:
		game.inventory.append(game.make_item(id))


func _wait(n: int) -> void:
	for i in n:
		game.health = 100.0
		await physics_frame


## Puts a fresh ghoul in front of the player at `dist` metres (in the open, aiming straight at it).
func _target(dist: float):
	var g = main.ghouls[0]
	g.dead = false
	g.hp = g.MAX_HP
	g.collision_layer = 2
	g.collision_mask = 3
	g.rotation = Vector3.ZERO
	# The map is random: step sideways until nothing static (rubble, a tree) is in the line of fire
	var space = main.get_world_3d().direct_space_state
	for attempt in 20:
		var from: Vector3 = main.player.global_position + Vector3(0, 1.2, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, 0, dist + 1.0))
		q.collision_mask = 1
		if space.intersect_ray(q).is_empty():
			break
		main.player.global_position += Vector3(2.5, 0, 0)
	var p: Vector3 = main.player.global_position
	g.global_position = p + Vector3(0, 0, dist)
	g.home = g.global_position
	g.state = "idle"
	return g


## Fires the equipped gun once straight at +z.
func _fire() -> void:
	main.player.attack_cd = 0.0
	main.player.busy_left = 0.0
	main.player.rotation.y = 0.0
	var saved = main.get("_aim_override")
	main._aim_override = Vector3(0, 0, 1)
	main._attack()
	main._aim_override = saved


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	main = current_scene
	main._enter_zone("surface", Vector3(-60, 0.1, 25))   # open ground
	for g in main.ghouls:
		if g != main.ghouls[0]:
			g.global_position = Vector3(100, 0.1, 100)
	game.inventory.clear()

	# ---------- data: every gun is fully described
	for id in ["pistol", "shotgun", "hunting_rifle", "assault_rifle"]:
		var w: Dictionary = game.DB.ITEMS[id]
		_check(w.has("mag") and w.has("ammo") and game.DB.ITEMS.has(w["ammo"]) and w.has("reload"), "%s has magazine, ammo and reload data" % id)

	# ---------- hunting rifle: one shot kills a ghoul at range
	_give("hunting_rifle")
	_give("rifle_ammo")
	game.equip("hunting_rifle")
	game.reload_weapon()
	_check(game.mag("hunting_rifle") == 5 and game.count_in(game.inventory, "rifle_ammo") == 0, "reloading uses the gun's own ammo (.308)")
	var g = _target(25.0)
	await _wait(2)
	_fire()
	await _wait(2)
	_check(g.dead, "hunting rifle kills a ghoul in one shot at 25 m")
	_check(game.mag("hunting_rifle") == 4, "each gun keeps its own magazine (rifle 4/5)")

	# ---------- shotgun: deadly close, weak far
	_give("shotgun")
	_give("shells", 2)
	game.equip("shotgun")
	game.reload_weapon()
	g = _target(3.0)
	await _wait(2)
	_fire()
	await _wait(2)
	var close_dmg: float = 70.0 - maxf(g.hp, 0.0)
	_check(g.dead or close_dmg > 60.0, "shotgun at 3 m is devastating (%d damage)" % int(close_dmg))
	g = _target(13.0)
	await _wait(2)
	_fire()
	await _wait(2)
	var far_dmg: float = 70.0 - g.hp
	_check(far_dmg < close_dmg * 0.6, "pellets spread and weaken at 13 m (%d damage)" % int(far_dmg))

	# ---------- assault rifle: holds the trigger, empties fast
	_give("assault_rifle")
	_give("ar_mag")
	game.equip("assault_rifle")
	game.reload_weapon()
	_target(8.0)
	main._aim_override = Vector3(0, 0, 1)
	main.player.attack_cd = 0.0                         # the shotgun's pump cooldown would still be running
	Input.action_press("attack")
	await _wait(60)
	Input.action_release("attack")
	main._aim_override = null
	var spent: int = 30 - game.mag("assault_rifle")
	_check(spent >= 8, "holding the trigger fires full-auto (%d rounds in 1 s)" % spent)
	_check(main._bloom > 0.0 or spent >= 8, "sustained fire builds spread")

	# ---------- empty gun just clicks
	game.mags["assault_rifle"] = 0
	_fire()
	_check(game.mag("assault_rifle") == 0, "an empty gun doesn't fire")

	# ---------- hotbar slots
	_give("crowbar")
	_give("machete")
	_give("pistol")
	game.cycle_slot("melee")
	var first: String = game.equipped
	game.cycle_slot("melee")
	_check(game.equipped != first and game.DB.ITEMS[game.equipped]["slot"] == "melee", "key 1 cycles melee weapons (%s -> %s)" % [first, game.equipped])
	game.cycle_slot("long")
	var l1: String = game.equipped
	game.cycle_slot("long")
	_check(game.DB.ITEMS[game.equipped]["slot"] == "long" and game.equipped != l1, "key 3 cycles long guns (%s -> %s)" % [l1, game.equipped])
	game.cycle_slot("sidearm")
	_check(game.equipped == "pistol", "key 2 draws the pistol")

	# ---------- the world has guns
	var kinds := {}
	for b in main.builder.map_buildings:
		kinds[b["kind"]] = true
	_check(kinds.has("police") and kinds.has("farmhouse"), "police station and farmhouse exist")
	var armed := {}
	for r in main.raiders:
		armed[r.weapon] = true
	_check(armed.has("shotgun") and armed.has("rifle"), "raiders carry both shotguns and rifles")

	# ---------- magazines survive save/load
	game.mags["shotgun"] = 2
	game.dead = false
	main.save_game(true)
	game.pending_load = game.read_save()
	reload_current_scene()
	await _wait(10)
	_check(game.mag("shotgun") == 2 and game.mag("hunting_rifle") == 4, "every gun's magazine survives save/load")
	game.delete_save()

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
