extends SceneTree
## Screenshot of Zomboid-style combat: a gun raised (reticle) over a knocked-down ghoul.
## Usage: godot --path . -s res://tools/capture_combat.gd   (writes docs/screenshots/27_aiming_knockdown.png)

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
	game.inventory.append(game.make_item("shotgun"))
	game.equip("shotgun")
	game.mags["shotgun"] = 5
	var g = main.ghouls[0]
	g.hp = 999.0
	g.global_position = Vector3(-60, 0.1, 27.2)
	var g2 = main.ghouls[1]
	g2.hp = 999.0
	g2.global_position = Vector3(-57.5, 0.1, 30.5)
	for i in 5:
		await process_frame
	g.knock_down(99.0)
	main.test_aim = true
	var screen: Vector2 = main.camera.unproject_position(g2.global_position + Vector3(0, 1.0, 0))
	Input.warp_mouse(screen)
	for i in 50:
		game.health = 100.0
		game.mask_filter = 1.0
		g2.stagger(1.0)
		await process_frame
	main.aim_level = 0.6
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/screenshots/27_aiming_knockdown.png"))
	print("saved")
	quit()
