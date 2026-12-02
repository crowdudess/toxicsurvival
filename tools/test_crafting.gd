extends SceneTree
## Engine-level tests for crafting, skills, manuals and improvised repairs.
## Run: godot --headless --path . --fixed-fps 60 -s res://tools/test_crafting.gd   (exit 0 = pass)

var game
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


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	for i in 10:
		await physics_frame
	var main = current_scene
	game.inventory.clear()

	# ---------- field crafting
	_give("cloth")
	game.craft("bandage", false)
	_check(game.count_in(game.inventory, "bandage") == 2 and game.count_in(game.inventory, "cloth") == 0, "1 cloth -> 2 bandages anywhere")
	game.craft("bandage", false)
	_check(game.count_in(game.inventory, "bandage") == 2, "can't craft without materials")

	# ---------- workbench requirement
	_give("rubber", 2)
	game.craft("fan_belt_improvised", false)
	_check(game.count_in(game.inventory, "fan_belt_improvised") == 0, "bench recipe refused away from the workbench")
	main._enter_zone("bunker", main.WorldBuilder.BUNKER_ORIGIN + Vector3(6.2, 0.1, 1.0))
	await physics_frame
	_check(main.near_workbench(), "standing at the workbench is detected")
	game.craft("fan_belt_improvised", main.near_workbench())
	_check(game.count_in(game.inventory, "fan_belt_improvised") == 1, "improvised fan belt made at the bench")

	# ---------- improvised part goes in at reduced condition
	game.parts["air"]["fan_belt"] = 5.0
	game.replace_part("air", "fan_belt")
	var c: float = game.part("air", "fan_belt")
	_check(c >= 54.0 and c <= 70.0, "improvised belt fitted at reduced condition (%d %%)" % int(c))
	_give("fan_belt")
	game.parts["air"]["fan_belt"] = 5.0
	game.replace_part("air", "fan_belt")
	_check(game.part("air", "fan_belt") >= 99.0, "a salvaged belt still goes in at 100 %")

	# ---------- manuals lock recipes
	_give("scrap")
	_give("gunpowder")
	var r: Dictionary = game.recipe("ammo_reload")
	_check(game.craft_blocker(r, true).begins_with("needs the reloading"), "reloading ammo is locked without the manual")
	_give("manual_reloading")
	game.read_manual(game.inventory[game.inventory.size() - 1])
	game.skills["mechanics"] = 40.0
	_check(game.craft_blocker(r, true) == "", "reading the manual (and Mechanics 1) unlocks it")
	game.craft("ammo_reload", true)
	_check(game.count_in(game.inventory, "ammo_box") == 1, "reloaded a magazine from scrap + gunpowder")

	# ---------- skills
	var lvl0: int = game.skill_level("medicine")
	game.add_xp("medicine", 90.0)
	_check(game.skill_level("medicine") == lvl0 + 2, "xp raises skill levels (medicine %d)" % game.skill_level("medicine"))
	var hp_before := 50.0
	game.health = hp_before
	game.consume_item(game.inventory[game.index_of_same(game.inventory, _first("bandage"))])
	_check(game.health >= hp_before + 18.0, "higher Medicine makes first aid heal more (+%d)" % int(game.health - hp_before))
	_check(game.craft_time(game.recipe("lead_case")) < 12.0, "skill makes crafting faster")

	# ---------- gear effects
	_give("scrap", 4)
	game.craft("lead_case", true)
	_check(game.count_in(game.inventory, "lead_case") == 1, "lead-lined case crafted")
	_give("pistol")
	_give("cloth", 6)
	var pistol := _first("pistol")
	var cloth := _first("cloth")
	game.zone = "surface"
	for i in 120:
		game.surface_tick(0.5, 40.0, 1.0, 1.0, false)
	_check(float(pistol["contam"]) < 0.001 and float(cloth["contam"]) > 0.05, "the case shields valuable items, cheap cloth still gets dirty")
	game.zone = "bunker"
	var cap0: float = game.carry_capacity()
	_give("scrap")
	game.craft("large_backpack", true)
	_check(game.carry_capacity() == cap0 + 8.0, "large backpack adds 8 kg capacity")

	# ---------- door plating
	game.skills["mechanics"] = 100.0
	_give("manual_mechanics")
	game.read_manual(game.inventory[game.inventory.size() - 1])
	_give("scrap", 4)
	game.craft("door_plating", true)
	_check(game.door_max_hp == 150.0, "door plating raises the blast door to 150")

	# ---------- save / load
	main.save_game(true)
	game.pending_load = game.read_save()
	reload_current_scene()
	for i in 10:
		await physics_frame
	_check(game.skill_level("medicine") >= 2 and game.manuals_read.has("manual_reloading") and game.door_max_hp == 150.0, "skills, manuals and door plating survive save/load")
	game.delete_save()

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _first(id: String) -> Dictionary:
	for it in game.inventory:
		if it["id"] == id:
			return it
	return {}
