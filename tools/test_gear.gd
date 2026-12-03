extends SceneTree
## Engine tests for worn gear: masks crack and shatter, outfits tear and get holed, leaks let
## fallout in, armour stops claws, repairs and swaps, saving.
## Run: godot --headless --path . --fixed-fps 60 -s res://tools/test_gear.gd   (exit 0 = pass)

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
		await physics_frame


func _fresh(slot: String, id: String) -> void:
	game.worn[slot] = game.make_item(id)


## Surface dose rate (mSv/h) for a moment in a 10 mSv/h, dusty spot.
func _dose_now() -> float:
	game.mask_filter = 1.0
	game.health = 100.0
	game.surface_tick(0.01, 10.0, 1.0, 1.0, false)
	return game.dose_rate


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	main = current_scene

	# ---------- you start dressed
	_check(game.worn_item("mask")["id"] == "gas_mask" and game.worn_item("outfit")["id"] == "nbc_suit", "you start in a gas mask and NBC suit")
	_check(game.mask_state() == "intact" and not game.outfit_breached(), "both intact")

	# ---------- a cracked mask leaks
	var sealed := _dose_now()
	game.worn["mask"]["cond"] = 40.0
	var cracked := _dose_now()
	_check(game.mask_leak() > 0.2 and cracked > sealed * 1.3, "a cracked mask leaks (%.1f -> %.1f mSv/h, %d%% leak)" % [sealed, cracked, int(game.mask_leak() * 100)])
	game.health = 100.0
	for i in 60:
		game.surface_tick(1.0 / 60.0, 10.0, 1.0, 1.0, false)
	_check(game.health < 100.0, "and you choke on the dust that gets through (%.1f HP)" % game.health)
	game.worn["mask"]["cond"] = 0.0
	var broken := _dose_now()
	_check(game.mask_state() == "broken" and broken >= 10.0, "a destroyed mask doesn't protect at all (%.1f mSv/h)" % broken)
	game.inventory.append(game.make_item("mask_filter"))
	var f0: float = game.mask_filter
	main.player.try_swap_filter()
	_check(main.player.busy_left <= 0.0, "you can't fit a filter to a broken mask")

	# ---------- bullets smash masks, claws scrape them
	_fresh("mask", "gas_mask")
	var shots := 0
	while game.has_mask() and shots < 5:
		game._damage_mask("bullet")
		shots += 1
	_check(shots <= 2, "a civil mask shatters after %d bullet(s)" % shots)
	var mil_total := 0.0
	var civ_total := 0.0
	for i in 40:
		_fresh("mask", "military_mask")
		game._damage_mask("claw")
		mil_total += 100.0 - game.gear_cond("mask")
		_fresh("mask", "gas_mask")
		game._damage_mask("claw")
		civ_total += 100.0 - game.gear_cond("mask")
	_check(mil_total < civ_total * 0.75, "a military mask is tougher (%.0f vs %.0f avg damage per claw)" % [mil_total / 40.0, civ_total / 40.0])

	# ---------- outfits tear and get pierced
	_fresh("outfit", "nbc_suit")
	var seal0: float = game.suit_seal()
	for i in 3:
		game._damage_outfit("bullet")
	_check(int(game.worn_item("outfit")["holes"]) == 3, "each bullet punches a hole")
	for i in 6:
		game._damage_outfit("claw")
	_check(game.suit_seal() < seal0 * 0.6 and game.outfit_breached(), "claws tear it; the suit seals less (%.2f -> %.2f)" % [seal0, game.suit_seal()])
	var torn_dose := _dose_now()
	_fresh("outfit", "nbc_suit")
	_fresh("mask", "gas_mask")
	var whole_dose := _dose_now()
	_fresh("outfit", "nbc_suit")
	for i in 3:
		game._damage_outfit("bullet")
	for i in 6:
		game._damage_outfit("claw")
	_check(_dose_now() > whole_dose + 0.5 and torn_dose > 0.0, "fallout gets through a torn suit (%.1f vs %.1f mSv/h)" % [_dose_now(), whole_dose])

	# ---------- armour: a leather coat often stops claws, a rubber suit rarely does
	var stopped_leather := 0
	var stopped_nbc := 0
	for i in 300:
		_fresh("outfit", "leather_coat")
		if game.take_hit("claw") == "":
			stopped_leather += 1
		_fresh("outfit", "nbc_suit")
		if game.take_hit("claw") == "":
			stopped_nbc += 1
	_check(stopped_leather > stopped_nbc * 2 and stopped_leather > 60, "leather stops claws far more often (%d vs %d of 300)" % [stopped_leather, stopped_nbc])

	# ---------- repairs
	_fresh("mask", "gas_mask")
	game.worn["mask"]["cond"] = 35.0
	game.inventory.append(game.make_item("duct_tape"))
	game.craft("tape_patch", false)
	_check(game.gear_cond("mask") > 35.0 and game.gear_cond("mask") <= 65.0, "duct tape seals a crack, never like new (%d%%)" % int(game.gear_cond("mask")))
	_fresh("outfit", "nbc_suit")
	game.worn["outfit"]["cond"] = 40.0
	game.worn["outfit"]["holes"] = 3
	game.inventory.append(game.make_item("cloth"))
	game.inventory.append(game.make_item("rubber"))
	game.craft("patch_outfit", true)
	_check(int(game.worn_item("outfit")["holes"]) == 0 and game.gear_cond("outfit") >= 75.0, "patching at the bench closes the holes (%d%%)" % int(game.gear_cond("outfit")))
	game.worn["mask"]["cond"] = 0.0
	game.inventory.append(game.make_item("rubber"))
	game.inventory.append(game.make_item("scrap"))
	game.skills["mechanics"] = 100.0
	_check(game.craft_blocker(game.recipe("repair_mask"), true).contains("destroyed"), "a destroyed mask can't be repaired")

	# ---------- swapping
	var spare: Dictionary = game.make_item("military_mask")
	game.inventory.append(spare)
	game.wear(spare)
	_check(game.worn_item("mask")["id"] == "military_mask" and game.count_in(game.inventory, "gas_mask") == 1, "putting on a found mask, the broken one goes in the bag")
	game.take_off("outfit")
	_check(game.worn_item("outfit").is_empty() and game.suit_seal() == 0.0, "taking off the suit leaves you bare")
	var coat: Dictionary = game.make_item("leather_coat")
	game.inventory.append(coat)
	game.wear(coat)

	# ---------- in the world: a ghoul's claws wear your gear down
	main._enter_zone("surface", Vector3(-60, 0.1, 25))
	for gg in main.ghouls:
		gg.global_position = Vector3(100, 0.1, 100)
		gg.home = gg.global_position
	for h in main.hounds:                               # and the hound packs
		h.set_physics_process(false)
		h.global_position = Vector3(-150, 0.1, 150)
	var g = main.ghouls[0]
	g.hp = 9999.0
	g.global_position = main.player.global_position + Vector3(0, 0, 1.0)
	g.home = g.global_position
	_fresh("mask", "gas_mask")
	_fresh("outfit", "work_overalls")
	for i in 60 * 12:
		game.health = 100.0
		game.stamina = 100.0
		game.mask_filter = 1.0
		await physics_frame
	_check(game.gear_cond("outfit") < 100.0 or game.gear_cond("mask") < 100.0, "a ghoul attack wears your gear (outfit %d%%, mask %d%%)" % [int(game.gear_cond("outfit")), int(game.gear_cond("mask"))])
	g.global_position = Vector3(100, 0.1, 100)

	# ---------- hover tooltip compares with what's worn / in hand
	var Tip = load("res://scripts/ui/item_tip.gd")
	_fresh("outfit", "nbc_suit")
	var cmp: Dictionary = Tip.compare_target(game.make_item("leather_coat"))
	_check(not cmp.is_empty() and cmp["id"] == "nbc_suit", "tooltip compares a found outfit with the one you wear")
	var rows := {}
	for st in Tip.stats(game.make_item("leather_coat")):
		rows[st[0]] = st
	var mine := {}
	for st in Tip.stats(cmp):
		mine[st[0]] = st
	_check(rows["Stops claws"][1] > mine["Stops claws"][1] and rows["Stops claws"][3] > 0, "leather shows as better at stopping claws")
	_check(rows["Fallout seal"][1] < mine["Fallout seal"][1], "and worse at keeping fallout out")
	game.inventory.append(game.make_item("shotgun"))
	game.equip("shotgun")
	var cg: Dictionary = Tip.compare_target(game.make_item("hunting_rifle"))
	_check(not cg.is_empty() and cg["id"] == "shotgun", "a found long gun is compared with the one in hand")
	_fresh("outfit", "work_overalls")

	# ---------- saved
	game.worn["outfit"]["holes"] = 2
	game.worn["outfit"]["cond"] = 47.0
	main._enter_zone("bunker", main.WorldBuilder.BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	game.injuries.clear()
	game.dead = false
	main.save_game(true)
	game.pending_load = game.read_save()
	reload_current_scene()
	await _wait(10)
	_check(game.worn_item("outfit")["id"] == "work_overalls" and int(game.worn_item("outfit")["holes"]) == 2 and int(game.gear_cond("outfit")) == 47, "worn gear and its damage survive save/load")
	game.delete_save()

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
