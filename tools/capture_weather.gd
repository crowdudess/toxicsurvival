extends SceneTree
## Screenshots: an ash-hound pack circling the player, a dust storm, fallout rain.
## Usage: godot --path . -s res://tools/capture_weather.gd
##   (writes docs/screenshots/32_hound_pack.png, 33_dust_storm.png, 34_fallout_rain.png)

var game
var main


func _initialize() -> void:
	_run()


func _hold(frames: int) -> void:
	for i in frames:
		game.health = 90.0
		game.mask_filter = 0.8
		game.stamina = 80.0
		await process_frame


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/screenshots/" + file))
	print("saved ", file)


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	for i in 20:
		await process_frame
	main = current_scene
	for g in main.ghouls:
		g.set_physics_process(false)
		g.global_position = Vector3(150, 0.1, 150)
	for r in main.raiders:
		r.set_physics_process(false)

	# ---------- a pack closing in on open ground, late afternoon
	game.game_minutes = 2.0 * 1440.0 + 16.0 * 60.0
	game.set_weather("overcast", 10.0)
	game.weather_left = 9.0
	var p := Vector3(-48, 0.1, 58)
	main._enter_zone("surface", p)
	main.player.rotation.y = PI * 0.75
	main.camera.global_position = main._cam_target()
	game.inventory.append(game.make_item("shotgun"))
	game.equip("shotgun")
	var pack: Array = main.hounds[0].pack
	var spots := [Vector3(-2.2, 0, 1.4), Vector3(1.8, 0, 2.6), Vector3(-0.4, 0, -3.2)]
	for i in pack.size():
		var h = pack[i]
		h.set_physics_process(false)
		h.global_position = p + spots[i]
		var to: Vector3 = p - h.global_position
		h.rotation.y = atan2(to.x, to.z)
	await _hold(40)
	await _shot("32_hound_pack.png")

	# ---------- a dust storm by the gas station
	for h in pack:
		h.global_position = Vector3(-150, 0.1, 150)
	game.game_minutes = 3.0 * 1440.0 + 13.0 * 60.0
	game.set_weather("dust_storm", 5.0)
	game.weather_left = 4.0
	game.wind_strength = 0.95
	main._enter_zone("surface", Vector3(78, 0.1, 2))
	main.camera.global_position = main._cam_target()
	await _hold(90)
	await _shot("33_dust_storm.png")

	# ---------- fallout rain in the residential street
	game.set_weather("rain", 5.0)
	game.weather_left = 4.0
	game.wind_strength = 0.3
	game.inventory.append(game.make_item("radio"))
	main._enter_zone("surface", Vector3(-30, 0.1, -4))
	main.camera.global_position = main._cam_target()
	await _hold(60)
	await _shot("34_fallout_rain.png")
	quit()
