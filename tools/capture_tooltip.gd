extends SceneTree
## Screenshots of the item tooltip: a leather coat compared with the worn NBC suit, and a
## hunting rifle compared with the shotgun in hand.
## Usage: godot --path . -s res://tools/capture_tooltip.gd   (writes docs/screenshots/30_tooltip_*.png)

var main
var game


func _initialize() -> void:
	_run()


func _hover(id: String, shot: String) -> void:
	for e in main.hud.tip._entries:
		if is_instance_valid(e[0]) and e[0].is_visible_in_tree() and e[1]["id"] == id:
			var r: Rect2 = e[0].get_global_rect()
			Input.warp_mouse(r.position + Vector2(r.size.x * 0.3, r.size.y * 0.5))
			break
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://docs/screenshots/%s.png" % shot))
	print("saved ", shot)


func _run() -> void:
	game = root.get_node("Game")
	game.booted = true
	game.delete_save()
	change_scene_to_file("res://scenes/main.tscn")
	for i in 20:
		await process_frame
	main = current_scene
	game.worn["outfit"]["cond"] = 70.0
	game.worn["outfit"]["holes"] = 1
	var coat = game.make_item("leather_coat")
	coat["cond"] = 90.0
	game.inventory.append(coat)
	game.inventory.append(game.make_item("shotgun"))
	game.inventory.append(game.make_item("hunting_rifle"))
	game.equip("shotgun")
	main.hud.toggle_inventory()
	for i in 20:
		await process_frame
	await _hover("leather_coat", "30_tooltip_outfit")
	await _hover("hunting_rifle", "31_tooltip_gun")
	quit()
