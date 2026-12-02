extends SceneTree
## Engine-level tests for injuries and the medical bay.
## Run: godot --headless --path . --fixed-fps 60 -s res://tools/test_injuries.gd   (exit 0 = pass)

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


func _sim(hours: float) -> void:
	for i in int(hours * 4.0):
		game.hunger = 100.0
		game.thirst = 100.0
		game._simulate(0.25)


func _last() -> Dictionary:
	return game.injuries[game.injuries.size() - 1]


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	for i in 10:
		await physics_frame
	main = current_scene
	game.inventory.clear()
	game.player_dirty = false

	# ---------- bleeding and bandages
	game.add_injury("deep", "left_arm")
	var w := _last()
	game.health = 100.0
	_sim(1.0)
	var lost_open: float = 100.0 - game.health
	_check(lost_open > 20.0 and game.bleeding(), "an open deep wound bleeds hard (%.0f HP in an hour)" % lost_open)
	_give("bandage")
	game.treat("bandage", int(w["id"]))
	game.health = 100.0
	_sim(1.0)
	_check(100.0 - game.health < lost_open * 0.3, "a bandage cuts the bleeding (%.1f HP/h)" % (100.0 - game.health))

	# ---------- stitches need skill in the field, not in the medical bay
	_give("suture_kit")
	game.skills["medicine"] = 0.0
	game.zone = "surface"
	_check(game.treat_blocker("suture", w).begins_with("needs Medicine"), "stitching in the field needs Medicine 1")
	main._enter_zone("bunker", main.WorldBuilder.BUNKER_ORIGIN + main.WorldBuilder.MED_COT + Vector3(1.4, 0.1, 0))
	await physics_frame
	_check(game.in_med_bay() and game.treat_blocker("suture", w) == "", "in the medical bay anyone can stitch")
	game.treat("suture", int(w["id"]))
	_check(bool(w["sutured"]) and game.wound_bleed(w) < 2.0, "stitched wound barely bleeds")

	# ---------- healing; resting in the bay is faster
	var h0: float = w["heal"]
	_sim(6.0)
	var normal_rate: float = (float(w["heal"]) - h0) / 6.0
	h0 = w["heal"]
	game.sleep(4.0, true)
	var bay_rate: float = (float(w["heal"]) - h0) / 4.0
	_check(bay_rate > normal_rate * 1.8, "resting on the cot heals about twice as fast")
	_sim(80.0)
	_check(game.wound(int(w["id"])) == null, "the wound heals and disappears")

	# ---------- infection
	game.injuries.clear()
	game.add_injury("bite", "right_leg")
	var b := _last()
	game.player_dirty = true
	game.health = 100.0
	for i in 40:
		_sim(1.0)
		game.health = 100.0
		if float(b["infection"]) > 0.5:
			break
	_check(float(b["infection"]) > 0.5, "an untreated, dirty bite gets infected (%d %%)" % int(float(b["infection"]) * 100.0))
	_check(game.worst_infection() > 0.5, "infection shows as fever")
	_give("antibiotics")
	game.treat("antibiotics", -1)
	_sim(12.0)
	_check(float(b["infection"]) < 0.2, "antibiotics clear the infection (%d %%)" % int(float(b["infection"]) * 100.0))
	game.player_dirty = false

	# ---------- bullets block healing until removed
	game.injuries.clear()
	game.add_injury("gunshot", "torso")
	var g := _last()
	g["bullet"] = true
	_give("bandage")
	game.treat("bandage", int(g["id"]))
	_sim(10.0)
	_check(float(g["heal"]) == 0.0, "a wound with a bullet in it doesn't heal")
	_give("forceps")
	game.treat("bullet", int(g["id"]))
	_check(not bool(g["bullet"]) and game.count_in(game.inventory, "forceps") == 1, "forceps (kept) remove the bullet in the bay")
	_sim(5.0)
	_check(float(g["heal"]) > 0.0, "then it starts healing")

	# ---------- fractures
	game.injuries.clear()
	game.add_injury("fracture", "left_leg")
	var f := _last()
	_check(game.move_factor() <= 0.5, "a broken leg halves your speed")
	_sim(20.0)
	_check(float(f["heal"]) == 0.0, "an unsplinted fracture doesn't heal")
	_give("splint")
	game.treat("splint", int(f["id"]))
	_sim(20.0)
	_check(bool(f["splinted"]) and float(f["heal"]) > 0.05 and game.move_factor() > 0.5, "a splint lets it heal and you move a bit better")
	game.add_injury("fracture", "right_arm")
	_check(game.arm_factor() < 1.0, "a broken arm weakens melee")

	# ---------- ghouls and raiders cause wounds
	game.injuries.clear()
	for i in 20:
		game.ghoul_wound()
	var types := {}
	for x in game.injuries:
		types[x["type"]] = true
	_check(types.has("scratch") and types.size() >= 3, "ghoul attacks cause a mix of wounds: %s" % ", ".join(PackedStringArray(types.keys())))
	game.injuries.clear()
	for i in 20:
		game.gunshot_wound()
	var bullets := 0
	for x in game.injuries:
		if bool(x["bullet"]):
			bullets += 1
	_check(bullets > 0, "raider hits leave bullets in some wounds (%d of 20)" % bullets)

	# ---------- save / load
	print("  before save: dead=%s health=%d" % [game.dead, int(game.health)])
	game.injuries.clear()
	game.dead = false
	game.health = 100.0
	game.add_injury("laceration", "head")
	_last()["infection"] = 0.33
	main.save_game(true)
	_check(game.has_save(), "save written while wounded")
	game.pending_load = game.read_save()
	reload_current_scene()
	for i in 10:
		await physics_frame
	_check(game.injuries.size() == 1 and absf(float(game.injuries[0]["infection"]) - 0.33) < 0.01 and game.med_cabinet.size() > 0, "wounds and the medical cabinet survive save/load")
	game.delete_save()

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
