extends SceneTree
## Screenshot: an exhausted player with a sledgehammer, a ghoul knocked flat, another closing in.
## Usage: godot --path . -s res://tools/capture_stamina.gd   (writes docs/screenshots/28_exhausted.png)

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
	main.player.global_position = Vector3(-60, 0.1, 25)
	main.camera.global_position = main._cam_target()
	game.inventory.append(game.make_item("sledgehammer"))
	game.equip("sledgehammer")
	var g = main.ghouls[0]
	g.hp = 999.0
	g.global_position = Vector3(-59.2, 0.1, 26.6)
	var g2 = main.ghouls[1]
	g2.hp = 999.0
	g2.global_position = Vector3(-62.0, 0.1, 27.5)
	for i in 5:
		await process_frame
	g.knock_down(99.0)
	for i in 40:
		game.health = 88.0
		game.mask_filter = 0.9
		game.stamina = 24.0
		g2.stagger(1.0)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/screenshots/28_exhausted.png"))
	print("saved")
	quit()
