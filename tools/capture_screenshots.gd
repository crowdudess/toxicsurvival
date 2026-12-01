extends SceneTree
## Renders a set of screenshots of the running game.
## Usage (from the project folder):
##   godot --path . --rendering-method gl_compatibility -s res://tools/capture_screenshots.gd
## Output folder: env SHOT_DIR, default res://docs/screenshots

var out_dir := ""
var main
var game


func _initialize() -> void:
	out_dir = OS.get_environment("SHOT_DIR")
	if out_dir == "":
		out_dir = ProjectSettings.globalize_path("res://docs/screenshots")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run()


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true                 # skip the title screen
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	main = current_scene
	game.game_minutes = 9.0 * 60.0 + 40.0
	var o: Vector3 = main.WorldBuilder.BUNKER_ORIGIN

	# 1. Living area
	_teleport(o + Vector3(0.5, 0.1, 1.2))
	await _shot("01_bunker_living_area")

	# 2. Equipment chest open in the inventory
	main.hud.open_container(_find_container("Equipment chest"))
	_teleport(o + Vector3(-2.6, 0.1, -1.4))
	await _shot("02_inventory_equipment_chest")
	main.hud.close_all()

	# 3. Machine room
	_teleport(o + Vector3(8.0, 0.1, 0.5))
	await _shot("03_bunker_machine_room")

	# 3b. Machine panels: worn parts show the green -> red bars and the tank gauges
	game.parts["generator"]["spark_plug"] = 18.0
	game.parts["generator"]["fuel_filter"] = 47.0
	game.parts["generator"]["bearing"] = 83.0
	game.parts["water"]["membrane"] = 9.0
	game.inventory.append(game.make_item("spark_plug"))
	game.inventory.append(game.make_item("fuel_can"))
	game.fuel = 23.5
	game.water = 64.0
	main.hud.open_machine("generator", null)
	await _shot("13_machine_generator")
	main.hud.open_machine("water", null)
	await _shot("14_machine_water")
	game.breakers["water"] = false
	main.hud.open_machine("breakers", null)
	await _shot("15_breaker_panel")
	game.breakers["water"] = true
	main.hud.close_all()

	# 4. Status board
	main.hud.show_board()
	await _shot("04_status_board")
	main.hud.close_all()

	# 5. Blockhouse exterior with the blast door open
	main._enter_zone("surface", Vector3(2.0, 0.1, 5.0))
	main._door_left.rotation.y = -deg_to_rad(100.0)
	main._door_right.rotation.y = deg_to_rad(100.0)
	main._door_open = true
	await _shot("05_surface_blockhouse")

	# 6. Inside the blockhouse (roof hidden), at the top of the stairs
	_teleport(Vector3(0.8, 0.1, -3.6))
	await _shot("06_blockhouse_interior_stairs")

	# 7. Inside a house, roof hidden, with loot
	_teleport(Vector3(18.0, 0.1, -12.5))
	main.hud.open_container(_nearest_container())
	await _shot("07_house_interior_looting")
	main.hud.close_all()

	# 8. Clinic radiation zone, ghouls nearby, filter gauge running
	game.mask_filter = 0.62
	_teleport(Vector3(29.0, 0.1, -14.0))
	await _wait(30)
	await _shot("08_clinic_radiation_zone")

	# 9. Industrial hot zone
	_teleport(Vector3(-30.0, 0.1, 26.0))
	await _shot("09_industrial_hot_zone")

	# 10b. Dusk and night on the surface, flashlight on
	game.game_minutes = 19.0 * 60.0 + 10.0
	_teleport(Vector3(10.0, 0.1, 2.0))
	await _shot("11_surface_dusk")
	game.game_minutes = 23.0 * 60.0
	game.flashlight_on = true
	_teleport(Vector3(14.0, 0.1, -6.5))
	main.player.rotation.y = PI * 0.75
	await _shot("12_surface_night_flashlight")
	game.flashlight_on = false
	# Night: the bunker's signature — exhaust from the stack, light glowing up the stairwell
	_teleport(Vector3(9.5, 0.1, -3.0))
	await _wait(150)
	await _shot("16_blockhouse_night_signature")
	game.game_minutes = 9.0 * 60.0 + 50.0

	# 10. Back below: decon chamber with a dirty haul
	main._enter_zone("bunker", o + Vector3(-7.4, 0.1, 0.8))
	game.player_dirty = true
	for id in ["military_filter", "circuit_board", "cloth", "ration", "air_cartridge"]:
		game.inventory.append(game.make_item(id, randf_range(0.1, 0.7)))
	main.hud.open_decon()
	await _shot("10_decontamination")

	print("Screenshots written to ", out_dir)
	quit()


func _teleport(p: Vector3) -> void:
	main.player.global_position = p
	main.player.velocity = Vector3.ZERO
	main.camera.global_position = main._cam_target()


func _find_container(cname: String):
	for n in get_nodes_in_group("interactable"):
		if n.is_container and n.container_name == cname:
			return n
	return null


func _nearest_container():
	var best = null
	var bd := INF
	for n in get_nodes_in_group("interactable"):
		if not n.is_container:
			continue
		var d: float = n.global_position.distance_to(main.player.global_position)
		if d < bd:
			bd = d
			best = n
	return best


func _wait(frames: int) -> void:
	for i in frames:
		if game:
			game.health = 100.0      # the capture walks into ghoul nests; keep the player alive
		await process_frame


func _shot(shot_name: String) -> void:
	game.health = 100.0          # the capture walks into ghoul nests; keep the player alive
	game.mask_filter = maxf(game.mask_filter, 0.7)
	await _wait(25)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(shot_name + ".png"))
	print("saved ", shot_name)
