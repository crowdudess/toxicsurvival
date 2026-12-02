extends SceneTree
## Engine-level tests for the bigger world: wind, trader, raiders and a full raid.
## Run (fixed fps makes it run faster than real time):
##   godot --headless --path . --fixed-fps 60 -s res://tools/test_world_npcs.gd   (exit 0 = pass)

var game
var fails := 0
var main


func _initialize() -> void:
	_run()


func _check(cond: bool, what: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _keep_alive() -> void:
	game.health = 100.0
	game.hunger = 100.0
	game.thirst = 100.0
	game.mask_filter = 1.0


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	main = current_scene

	# ---------- world
	var names: Array = []
	for z in main.builder.map_zones:
		names.append(z["name"])
	_check(names.has("RED FOREST") and names.has("FARM") and names.has("GAS STATION") and names.has("RAIDER CAMP"), "new regions exist: %s" % ", ".join(PackedStringArray(names)))
	_check(main.ghouls.size() == 18 and main.raiders.size() == 5, "18 ghouls and 5 raiders spawned")

	# ---------- wind moves the plume and changes open-air dust
	game.wind_angle = 0.0                       # blowing toward +x
	game.wind_strength = 1.0
	var hz: Dictionary = game.hazard_zones[1]   # industrial hot zone
	var c: Vector3 = hz["pos"]
	var r: float = hz["r"]
	var down: float = game.surface_conditions(c + Vector3(r * 0.9, 0, 0)).x
	var up: float = game.surface_conditions(c - Vector3(r * 0.9, 0, 0)).x
	_check(down > up * 2.0, "radiation plume drifts downwind (%.1f vs %.1f mSv/h)" % [down, up])
	var calm_dust: float
	game.wind_strength = 0.05
	calm_dust = game.surface_conditions(Vector3(0, 0, 40)).y
	game.wind_strength = 1.0
	_check(game.surface_conditions(Vector3(0, 0, 40)).y > calm_dust * 1.8, "strong wind lifts more open-air dust")

	# ---------- trader walks his route and announces on the radio
	var t = main.trader
	game.zone = "surface"
	game.inventory.append(game.make_item("radio"))
	main.player.global_position = Vector3(0, 0.1, 20)
	var heard := [false]
	var cb := func(msg): heard[0] = heard[0] or msg.begins_with("[RADIO] Mirek")
	game.message.connect(cb)
	t.global_position = Vector3(30, 0.1, 9)
	t.stop = 1
	t.waiting = false
	for i in 60 * 30:
		_keep_alive()
		await physics_frame
		if t.waiting:
			break
	game.message.disconnect(cb)
	_check(t.waiting and t.stop == 1, "trader walks to his next stop")
	_check(heard[0] and game.trader_heard_at != "", "his arrival is announced on the radio")

	# ---------- barter
	main.player.global_position = t.global_position + Vector3(1.5, 0, 0)
	await _wait(3)
	main.open_trade(t)
	await _wait(2)
	var panel = main.hud.trade
	_check(panel.visible, "trade panel opens")
	var sold: Dictionary = game.make_item("bearing")
	game.inventory.append(sold)
	var credit0: int = t.credit
	panel._sell(sold)
	_check(t.credit == credit0 + 15 and game.index_of_same(game.inventory, sold) < 0, "selling a bearing (value 30) gives 15 credit")
	t.stock.append(game.make_item("ration"))
	var ration: Dictionary = t.stock[t.stock.size() - 1]
	panel._buy(ration)
	_check(t.credit == credit0 + 15 - 6 and game.index_of_same(game.inventory, ration) >= 0, "buying a ration costs 6 credit")
	var dirty: Dictionary = game.make_item("bearing", 0.6)
	_check(panel.sell_price(dirty) < panel.sell_price(sold), "contaminated goods sell for less")
	main.hud.close_all()

	# ---------- raider guards spot you and open fire
	var camp: Vector3 = main.WorldBuilder.RAIDER_CAMP
	main.player.global_position = camp + Vector3(0, 0.1, 11)    # just outside the open south wall gap
	game.game_minutes = 10.0 * 60.0
	var shot_at := false
	var h0 := 100.0
	for i in 60 * 12:
		game.hunger = 100.0
		game.thirst = 100.0
		await physics_frame
		if game.health < h0 - 1.0:
			shot_at = true
			break
	game.health = 100.0
	var engaged := false
	for g in main.raiders:
		if g.state == "combat":
			engaged = true
	_check(engaged, "camp guards spot you in daylight")
	_check(shot_at, "and shoot at you")
	_check(game.camp_found, "the camp is marked as found")
	var g0 = main.raiders[0]
	var piles0: int = main.get_tree().get_nodes_in_group("pile").size()
	g0.hit(999.0)
	await _wait(2)
	_check(g0.dead and main.get_tree().get_nodes_in_group("pile").size() == piles0 + 1, "a dead raider drops a gear pile")

	# ---------- ghouls and raiders are enemies (player safely underground)
	main._enter_zone("bunker", main.WorldBuilder.BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	var gh = main.ghouls[3]
	var rd = main.raiders[2]
	gh.global_position = Vector3(-60, 0.1, 30)           # open ground, away from other nests
	gh.home = gh.global_position
	rd.global_position = Vector3(-54, 0.1, 30)
	rd.home = rd.global_position
	game.game_minutes = 12.0 * 60.0
	var gh_hp0: float = gh.hp
	var rd_hp0: float = rd.hp
	for i in 60 * 15:
		_keep_alive()
		await physics_frame
		if gh.dead or rd.dead:
			break
	_check(gh.hp < gh_hp0 and rd.hp < rd_hp0, "ghoul and raider fight each other (ghoul %d HP, raider %d HP)" % [int(gh.hp), int(rd.hp)])
	_check(gh.dead or rd.dead, "the fight ends with a body")

	# ---------- a full raid: heat -> party -> door -> loot -> leave
	for g in main.ghouls:                               # keep this test about the raid itself
		if not g.dead:
			g.lie_dead()
	main._enter_zone("bunker", main.WorldBuilder.BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	game.game_minutes = 3.0 * 1440.0 + 11.0 * 60.0         # day 4, 11:00
	game.fuel = 30.0
	game.food_stock = 6
	game.gen_enabled = true
	game.raid_heat = game.RAID_THRESHOLD - 0.5
	game._simulate(0.5)
	_check(game.raid_pending, "signature heat triggers a raid")
	var fuel0: float = game.fuel
	var broke := false
	var over := false
	for i in 60 * 360:
		_keep_alive()
		await physics_frame
		if game.door_hp <= 0.0:
			broke = true
		if broke and not game.raid_pending:
			over = true
			break
	_check(broke, "the raid party batters the blast door down")
	_check(game.fuel < fuel0 * 0.6 and game.food_stock <= 3, "they loot fuel and food (%.0f -> %.0f L)" % [fuel0, game.fuel])
	_check(over, "then they leave and the raid ends")
	if not over:
		for rp in main.raid_party:
			print("  raider: state=%s dead=%s gone=%s pos=%s hp=%d foe=%s" % [rp.state, rp.dead, rp.gone, rp.global_position, rp.hp, str(rp.foe)])

	# ---------- door repair with scrap
	game.inventory.append(game.make_item("scrap"))
	main._repair_door()
	_check(game.door_hp >= 29.0, "scrap metal patches the door")

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
