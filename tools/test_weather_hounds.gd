extends SceneTree
## Engine tests for weather (GDD §8.4) and ash hounds (GDD §9.3).
## Run: godot --headless --path . --fixed-fps 60 -s res://tools/test_weather_hounds.gd   (exit 0 = pass)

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
		game.stamina = 100.0
		await physics_frame


## Moves every creature far out of the way, freezes hounds that aren't part of the test.
func _clear_area() -> void:
	for g in main.ghouls:
		g.global_position = Vector3(150, 0.1, 150)
		g.home = g.global_position
	for h in main.hounds:
		h.global_position = Vector3(-150, 0.1, 150)
		h.home = h.global_position
		h.state = "idle"
		h.set_physics_process(false)
	for r in main.raiders:
		r.set_physics_process(false)


## One pack, placed `offset` from the player (on open ground), all idle at a den right there.
func _pack_at(pos: Vector3) -> Array:
	var pack: Array = main.hounds[0].pack
	var i := 0
	for h in pack:
		h.dead = false
		h.hp = h.MAX_HP
		h.nerve = 100.0
		h.state = "idle"
		h.collision_layer = 4
		h.collision_mask = 1
		h.rotation = Vector3.ZERO
		h.global_position = pos + Vector3(i * 0.9, 0, 0)
		h.home = pos
		h._goal = h.home
		h._timer = 99.0
		h._attack_cd = 0.0
		h.set_physics_process(true)
		i += 1
	return pack


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	main = current_scene

	# ================================================================ weather
	game.set_weather("overcast", 10.0)
	var pos := Vector3(-60, 0.1, 25)
	main._enter_zone("surface", pos)
	_clear_area()
	game.wind_strength = 0.4
	await _wait(2)

	game.set_weather("clear", 10.0)
	game.weather_left = 9.0                     # past the fade-in
	var dust_clear: float = game.surface_conditions(pos).y
	game.set_weather("dust_storm", 10.0)
	game.weather_left = 9.0
	var dust_storm: float = game.surface_conditions(pos).y
	_check(dust_storm > dust_clear * 2.5, "a dust storm clogs filters far faster (dust %.2f vs %.2f clear)" % [dust_storm, dust_clear])
	game.set_weather("rain", 10.0)
	game.weather_left = 9.0
	var dust_rain: float = game.surface_conditions(pos).y
	_check(dust_rain < dust_clear, "rain washes the dust out of the air (%.2f)" % dust_rain)

	# Weather fades in: a storm that just started is still mild
	game.set_weather("dust_storm", 4.0)
	_check(game.weather_strength() < 0.05 and is_equal_approx(game.weather_factor("dust"), 1.0), "a fresh storm starts mild and builds up")
	game.weather_left = 3.0
	_check(is_equal_approx(game.weather_strength(), 1.0), "and is at full strength half an hour in")

	# Sight, view and noise
	_check(game.weather_factor("sight") < 0.5, "in a storm creatures see less than half as far (×%.2f)" % game.weather_factor("sight"))
	await _wait(3)
	var storm_view: float = main._view_dist
	game.set_weather("clear", 10.0)
	game.weather_left = 9.0
	await _wait(3)
	_check(storm_view < main._view_dist * 0.4, "and so do you (%.0f m vs %.0f m on a clear day)" % [storm_view, main._view_dist])
	game.set_weather("rain", 10.0)
	game.weather_left = 9.0
	_check(game.weather_factor("noise") < 0.7, "rain covers the sound of your footsteps (×%.2f)" % game.weather_factor("noise"))
	await _wait(2)
	_check(main._rain.emitting, "rain falls around you outside")
	main._enter_zone("bunker", WB().BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	await _wait(2)
	_check(not main._rain.emitting, "but not in the bunker")
	main._enter_zone("surface", pos)

	# Rain soaks fallout into you and your porous kit
	game.inventory = [game.make_item("cloth"), game.make_item("ration")]
	game.worn["outfit"] = game.make_item("work_overalls")
	game.indoors = false
	game.set_weather("overcast", 10.0)
	game.weather_left = 9.0
	game.surface_tick(1.0, 5.0, 0.5, 1.0, false)
	var dry_rate: float = game.dose_rate
	game.inventory[0]["contam"] = 0.0
	game.surface_tick(10.0, 5.0, 0.5, 1.0, false)
	var dry_cloth: float = game.inventory[0]["contam"]
	game.set_weather("rain", 10.0)
	game.weather_left = 9.0
	game.inventory[0]["contam"] = 0.0
	game.surface_tick(10.0, 5.0, 0.5, 1.0, false)
	_check(game.dose_rate > dry_rate * 1.1, "rain in work overalls raises your dose rate (%.2f vs %.2f mSv/h)" % [game.dose_rate, dry_rate])
	_check(game.inventory[0]["contam"] > dry_cloth * 1.5, "and soaks fallout into cloth (%.4f vs %.4f)" % [game.inventory[0]["contam"], dry_cloth])
	game.worn["outfit"] = game.make_item("nbc_suit")

	# Rain fills the tank; storms hide the bunker's exhaust
	game.water = 50.0
	game._simulate_weather(2.0)
	_check(game.water > 55.0, "rain runs into the collector (tank %.0f L)" % game.water)
	game.gen_enabled = true
	game.gen_running = true
	game.raid_pending = false
	game.game_minutes = 2.0 * 1440.0 + 12.0 * 60.0        # noon, day 3
	game.raid_heat = 0.0
	game.set_weather("clear", 10.0)
	game.weather_left = 9.0
	game._simulate_raid_heat(1.0)
	var heat_clear: float = game.raid_heat
	game.raid_heat = 0.0
	game.set_weather("dust_storm", 10.0)
	game.weather_left = 9.0
	game._simulate_raid_heat(1.0)
	_check(game.raid_heat < heat_clear * 0.3, "a storm hides your exhaust plume (heat +%.2f vs +%.2f on a calm clear day)" % [game.raid_heat, heat_clear])

	# Weather rolls over to the forecast, and the radio tells you
	game.inventory.append(game.make_item("radio"))
	game.set_weather("overcast", 1.5)
	game.forecast = "dust_storm"
	game._warned.erase("weather_soon")
	game.zone = "surface"
	var heard := []
	var cb := func(t): heard.append(t)
	game.message.connect(cb)
	game._simulate_weather(0.7)
	_check(heard.any(func(t): return "dust storm is coming" in t), "the radio warns of a storm an hour ahead")
	game._simulate_weather(1.0)
	_check(game.weather == "dust_storm", "and then it arrives")
	_check(heard.any(func(t): return "DUST STORM" in t), "with a report over the radio")
	_check(game.forecast != "dust_storm" and game.weather_left > 1.0, "and a new forecast (%s next, in %.0f h)" % [game.forecast, game.weather_left])
	_check("Weather" in game.status_report(), "the status board shows the weather and forecast")
	game.message.disconnect(cb)

	# Save round trip
	game.set_weather("rain", 3.25)
	game.forecast = "clear"
	main.save_game(true)
	var data: Dictionary = game.read_save()
	game.set_weather("clear", 9.0)
	game.apply_state(data)
	_check(game.weather == "rain" and is_equal_approx(game.weather_left, 3.25) and game.forecast == "clear", "weather and forecast survive save/load")

	# ================================================================ hounds
	game.set_weather("overcast", 10.0)
	game.weather_left = 9.0
	game.game_minutes = 2.0 * 1440.0 + 12.0 * 60.0
	_check(main.hounds.size() == 10, "three packs, ten hounds roam the map")

	# Dens are on open, walkable ground
	var nav_map: RID = main.get_world_3d().navigation_map
	var space = main.get_world_3d().direct_space_state
	for pk in main.HOUND_PACKS:
		var den: Vector3 = pk["den"]
		var on_nav: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, den)
		var q := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 1.5
		q.shape = sph
		q.transform = Transform3D(Basis(), den + Vector3(0, 1.8, 0))      # clear of the ground
		q.collision_mask = 1
		var blocked: Array = space.intersect_shape(q, 4)
		_check(Vector2(on_nav.x - den.x, on_nav.z - den.z).length() < 1.0 and blocked.is_empty(), "den at %s is open ground on the navmesh (nav %.1f m off, %d obstacles)" % [den, Vector2(on_nav.x - den.x, on_nav.z - den.z).length(), blocked.size()])

	# Scent rides the wind: downwind they smell you from far, upwind only close
	_clear_area()
	game.zone = "surface"
	main._enter_zone("surface", pos)
	game.wind_angle = 0.0                    # blowing toward +x
	game.wind_strength = 0.8
	var h0 = main.hounds[0]
	h0.global_position = pos + Vector3(20, 0, 0)
	var down: float = h0.scent_range(main.player.global_position)
	_check(h0.smells(main.player), "20 m downwind, a hound smells you (range %.0f m)" % down)
	h0.global_position = pos + Vector3(-20, 0, 0)
	_check(not h0.smells(main.player) and h0.scent_range(main.player.global_position) < 10.0, "20 m upwind, it doesn't (range %.0f m)" % h0.scent_range(main.player.global_position))
	game.set_weather("rain", 10.0)
	game.weather_left = 9.0
	h0.global_position = pos + Vector3(20, 0, 0)
	_check(h0.scent_range(main.player.global_position) < down * 0.6, "rain washes your scent out (%.0f m)" % h0.scent_range(main.player.global_position))
	game.set_weather("overcast", 10.0)
	game.weather_left = 9.0

	# One nose finds you, the whole pack comes — faster than you can sprint
	var pack := _pack_at(pos + Vector3(16, 0, 0))
	await _wait(30)
	var chasing := pack.filter(func(h): return h.state == "chase" or h.state == "circle")
	_check(chasing.size() == pack.size(), "downwind, the whole pack picks up your scent and runs you down (%d/%d)" % [chasing.size(), pack.size()])
	_check(pack[0].RUN_SPEED > main.player.SPRINT_SPEED, "hounds run faster than you sprint (%.1f vs %.1f m/s)" % [pack[0].RUN_SPEED, main.player.SPRINT_SPEED])
	var hp0: float = game.health
	var bitten := false
	for i in 60 * 6:
		await physics_frame
		game.stamina = 100.0
		game.mask_filter = 1.0
		if game.health < hp0 - 0.1:
			bitten = true
			break
	_check(bitten, "they reach you and bite (health %.0f)" % game.health)
	var circled := false
	for i in 30:
		await physics_frame
		if pack.any(func(h): return h.state == "circle"):
			circled = true
			break
	_check(circled, "after a bite a hound breaks off and circles")

	# Hound bites go for the legs
	var legs := 0
	for i in 200:
		var part: String = game.take_hit("bite")
		if part.ends_with("_leg"):
			legs += 1
	_check(legs > 100, "most bites land on the legs (%d/200)" % legs)
	game.worn["outfit"] = game.make_item("nbc_suit")
	game.worn["mask"] = game.make_item("gas_mask")
	game.injuries.clear()

	# A gunshot close by sends them running
	game.health = 100.0
	pack = _pack_at(pos + Vector3(6, 0, 0))
	for h in pack:
		h.state = "chase"
		h._lose_timer = 6.0
	main._noise(main.player.global_position, 40.0)       # a pistol shot
	var fled := pack.filter(func(h): return h.state == "flee")
	_check(fled.size() == pack.size(), "a pistol shot 6 m away scatters the pack (%d/%d)" % [fled.size(), pack.size()])
	var d0: float = pack[0].global_position.distance_to(main.player.global_position)
	await _wait(60)
	_check(pack[0].global_position.distance_to(main.player.global_position) > d0 + 3.0, "they run away from you")
	await _wait(60 * 9)
	_check(pack.all(func(h): return h.state != "flee"), "and come back once their nerve returns (%s)" % pack[0].state)

	# Footsteps are only a whisper to the brave: walking doesn't scare them
	pack = _pack_at(pos + Vector3(6, 0, 0))
	main._noise(main.player.global_position, 9.0)
	_check(pack.all(func(h): return h.state != "flee"), "your footsteps don't scare hounds")

	# Killing one rattles the rest; a badly hurt hound bolts
	pack = _pack_at(pos + Vector3(10, 0, 0))
	for h in pack:
		h.state = "chase"
		h.nerve = 60.0
	pack[0].hit(999.0)
	_check(pack[0].dead, "a hound can be killed")
	_check(pack.slice(1).all(func(h): return h.state == "flee"), "killing one sends the shaken rest running")
	await _wait(2)
	var carcass = null
	for p in root.get_tree().get_nodes_in_group("pile"):
		if p.container_name == "Hound carcass":
			carcass = p
	_check(carcass != null and not carcass.items.is_empty(), "it leaves a carcass to butcher")
	if carcass != null:
		_check(carcass.items.any(func(it): return it["id"] == "hound_meat" and float(it["contam"]) >= game.CLEAN_THRESHOLD), "hound meat is contaminated (wash it before eating)")
	pack = _pack_at(pos + Vector3(10, 0, 0))
	pack[1].state = "chase"
	pack[1].hit(pack[1].MAX_HP * 0.7)
	_check(pack[1].state == "flee", "a badly wounded hound bolts")

	# Melee works on them (the hit box is tall enough for the usual swing)
	pack = _pack_at(pos + Vector3(0, 0, 1.2))
	for h in pack.slice(1):
		h.global_position = pos + Vector3(30, 0, 30)
	main.player.global_position = pos
	main.player.attack_cd = 0.0
	game.inventory.append(game.make_item("crowbar"))
	game.equip("crowbar")
	var before: float = pack[0].hp
	main._aim_override = Vector3(0, 0, 1)
	main._attack()
	main._aim_override = null
	_check(pack[0].hp < before or pack[0].dead, "a crowbar swing hits a hound (%.0f -> %.0f)" % [before, pack[0].hp])

	# Guns hit them too
	pack = _pack_at(pos + Vector3(0, 0, 6))
	for h in pack.slice(1):
		h.global_position = pos + Vector3(30, 0, 30)
	for h in pack:
		h.set_physics_process(false)
	game.inventory.append(game.make_item("pistol"))
	game.equip("pistol")
	game.mags["pistol"] = 8
	main.aim_level = 1.0
	main.test_aim = true
	await _wait(2)
	main.aim_level = 1.0
	main.player.attack_cd = 0.0
	before = pack[0].hp
	main._aim_override = Vector3(0, 0, 1)
	main._attack()
	main._aim_override = null
	main.test_aim = false
	_check(pack[0].hp < before or pack[0].dead, "a pistol round hits a hound (%.0f -> %.0f)" % [before, pack[0].hp])

	# Hounds leave you alone in the bunker
	pack = _pack_at(pos + Vector3(4, 0, 0))
	for h in pack:
		h.state = "chase"
	main._enter_zone("bunker", WB().BUNKER_ORIGIN + Vector3(0, 0.1, 1.5))
	await _wait(10)
	_check(pack.all(func(h): return h.state == "return" or h.state == "idle"), "below ground, they give up the chase")

	# Dead hounds stay dead through save/load
	main._enter_zone("surface", pos)
	pack[0].hit(999.0)
	main.save_game(true)
	data = game.read_save()
	var hs: Array = data["world"]["hounds"]
	var idx: int = main.hounds.find(pack[0])
	_check(hs.size() == 10 and bool(hs[idx]["dead"]), "hound states are saved")
	game.pending_load = data
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	main = current_scene
	_check(main.hounds[idx].dead and not main.hounds[(idx + 1) % 10].dead, "and restored on load")

	game.delete_save()
	print("\n%s (%d failed)" % ["ALL PASSED" if fails == 0 else "FAILURES", fails])
	quit(1 if fails > 0 else 0)


func WB():
	return load("res://scripts/world_builder.gd")
