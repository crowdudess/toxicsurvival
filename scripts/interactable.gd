extends Node3D
## Anything the player can use with E. Containers open the inventory panel;
## everything else calls `action`.

var label := ""
var label_func: Callable          # optional: dynamic label (e.g. live fuel level)
var action: Callable
var radius := 1.8

var is_container := false
var container_name := ""
var items: Array = []             # shared reference for containers (e.g. Game.locker)


func _ready() -> void:
	add_to_group("interactable")


func get_label() -> String:
	if is_container:
		return "%s — %d item(s)   [Q grab needed]" % [container_name, items.size()]
	if label_func.is_valid():
		return String(label_func.call())
	return label
