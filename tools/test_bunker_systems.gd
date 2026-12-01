extends SceneTree
## Engine-level tests for the bunker machines: wear, fuel, battery, breakers, water, radio,
## signature and saving. Run:
##   godot --headless --path . -s res://tools/test_bunker_systems.gd   (exit code 0 = pass)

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


## Advance the bunker simulation `hours` game hours, keeping the player fed.
func _sim(hours: float) -> void:
	var steps := int(hours * 4.0)
	for i in steps:
		game.hunger = 100.0
		game.thirst = 100.0
		game.health = 100.0
		game._simulate(0.25)


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(10)
	var main = current_scene

	# ---------- generator wears and burns fuel
	var plug0: float = game.part("generator", "spark_plug")
	var fuel0: float = game.fuel
	_sim(10.0)
	_check(game.gen_running, "generator runs at the start")
	_check(absf(game.part("generator", "spark_plug") - (plug0 - 10.0)) < 0.6, "spark plug wears ~1 %/h while running")
	_check(game.fuel < fuel0 - 3.0, "fuel is burned (%.1f -> %.1f L)" % [fuel0, game.fuel])

	# ---------- out of fuel -> battery carries the bunker
	_sim(40.0)
	_check(not game.gen_running and game.fuel <= 0.0, "generator stops when the tank is dry")
	_check(game.power_on or game.battery <= 0.0, "battery takes over when the generator stops")

	# ---------- breakers stretch the battery
	game.fuel = 0.0
	game.battery = 80.0
	game.breakers = {"lights": false, "air": true, "water": false}
	_sim(1.0)
	_check(absf(game.battery - 74.0) < 0.6, "only the air circuit drains the battery (6 %/h)")
	_check(not game.circuit_on("lights") and game.circuit_on("air"), "breakers switch circuits independently")

	# ---------- flat battery -> no air -> CO2 rises
	_sim(20.0)
	_check(not game.power_on, "power is lost when the battery is flat")
	_check(not game.machine_working("air") and game.co2 > 30.0, "air filtration stops and CO2 builds up (%d %%)" % int(game.co2))

	# ---------- refuel restarts it
	game.inventory.append(game.make_item("fuel_can"))
	game.inventory.append(game.make_item("fuel_can"))
	game.refuel()
	_check(game.fuel >= 9.9 and game.gen_running and game.power_on, "refuelling restarts the generator")

	# ---------- a failed part stops it; replacing fixes it
	game.parts["generator"]["spark_plug"] = 0.0
	_sim(0.25)
	_check(not game.gen_running and game.machine_status("generator") == "BROKEN", "a failed spark plug stops the generator")
	game.inventory.append(game.make_item("spark_plug"))
	game.replace_part("generator", "spark_plug")
	_check(game.part("generator", "spark_plug") >= 99.0 and game.gen_running, "replacing the plug brings it back")
	game.replace_part("generator", "bearing")
	_check(game.part("generator", "bearing") < 99.0, "cannot replace a part without the spare")

	# ---------- water: drinking draws litres and wears the pump
	game.breakers = {"lights": true, "air": true, "water": true}
	_sim(0.25)
	var seal0: float = game.part("water", "pump_seal")
	var water0: float = game.water
	game.thirst = 10.0
	game.drink_from_tank()
	_check(game.water < water0 and game.part("water", "pump_seal") < seal0, "drinking uses tank water and wears the pump seal")
	game.breakers["water"] = false
	_sim(0.25)
	var w_before: float = game.water
	game.apply_decon([])
	_check(absf(game.water - w_before) < 0.01, "decon refuses to run without power to the water pump")
	game.breakers["water"] = true

	# ---------- radio
	game.zone = "surface"
	var inv_backup: Array = game.inventory.duplicate()
	game.inventory = []
	game.missed_alerts = []
	game.bunker_say("test alert")
	_check(game.missed_alerts.size() == 1, "outside without a radio, bunker alerts are missed")
	game.inventory = [game.make_item("radio")]
	var heard := [false]
	var cb := func(t): heard[0] = heard[0] or t.begins_with("[RADIO]")
	game.message.connect(cb)
	game.bunker_say("test alert 2")
	game.message.disconnect(cb)
	_check(heard[0], "with the radio, alerts arrive over the air")
	game.inventory = inv_backup
	game.zone = "bunker"

	# ---------- signature
	game._update_signature()
	var sig_on: float = game.signature
	game.gen_enabled = false
	game.breakers["lights"] = false
	_sim(0.25)
	_check(sig_on >= 0.7 and game.signature == 0.0, "signature: %.2f running+lit, 0 when dark and quiet" % sig_on)

	# ---------- save / load of machine state
	game.gen_enabled = true
	game.breakers["lights"] = true
	_sim(0.25)
	game.parts["air"]["fan_belt"] = 12.5
	game.battery = 33.0
	game.breakers["water"] = false
	main.save_game(true)
	game.pending_load = game.read_save()
	reload_current_scene()
	await _wait(10)
	_check(absf(game.part("air", "fan_belt") - 12.5) < 0.6, "part condition survives save/load")
	_check(absf(game.battery - 33.0) < 1.0, "battery charge survives save/load")
	_check(game.breakers["water"] == false and game.breakers["lights"] == true, "breaker positions survive save/load")
	_check(game.needed_ids().has("fan_belt"), "a worn part lands on the shopping list")
	game.delete_save()

	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
