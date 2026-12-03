extends SceneTree
## Screenshot: inventory with a cracked mask and a holed suit, a spare mask to swap in.
## Usage: godot --path . -s res://tools/capture_gear.gd   (writes docs/screenshots/29_damaged_gear.png)

func _initialize() -> void:
	_run()


func _run() -> void:
	var game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	for i in 20:
		await process_frame
	var main = current_scene
	game.game_minutes = 11.0 * 60.0
	main._enter_zone("surface", Vector3(-60, 0.1, 25))
	main.camera.global_position = main._cam_target()
	game.worn["mask"]["cond"] = 38.0
	game.worn["outfit"]["cond"] = 52.0
	game.worn["outfit"]["holes"] = 3
	game.inventory.append(game.make_item("military_mask"))
	game.inventory.append(game.make_item("duct_tape"))
	var coat = game.make_item("leather_coat")
	coat["cond"] = 81.0
	game.inventory.append(coat)
	game.say("A round cracks your mask — it's leaking.")
	game.say("The round punches a hole through your rubberized nbc suit.")
	main.hud.toggle_inventory()
	for i in 40:
		game.health = 84.0
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/screenshots/29_damaged_gear.png"))
	print("saved")
	quit()
