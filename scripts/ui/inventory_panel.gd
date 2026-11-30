extends PanelContainer
## Real-time side panel (≤ 40% of the screen): you ↔ container. Every transfer takes time,
## and moving cancels it. The world keeps running — your filter drains while you rummage.

const UI = preload("res://scripts/ui/ui_util.gd")

var main
var container = null              # Interactable or null

var _player_title: Label
var _player_list: VBoxContainer
var _cont_title: Label
var _cont_list: VBoxContainer
var _cont_col: VBoxContainer
var _dirty := true


func _ready() -> void:
	UI.place(self, 1, 0, 1, 1, -620, 70, -12, -130)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	add_child(hb)

	var left := _column(hb)
	_player_title = left[0]
	_player_list = left[1]

	var right := _column(hb)
	_cont_title = right[0]
	_cont_list = right[1]
	_cont_col = right[2]

	visible = false
	Game.inventory_changed.connect(_mark_dirty)


func _column(parent: Node) -> Array:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 16)
	col.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return [title, list, col]


func _mark_dirty() -> void:
	_dirty = true


func open_with(c) -> void:
	container = c
	visible = true
	_dirty = true


func toggle() -> void:
	visible = not visible
	container = null
	_dirty = true


func close() -> void:
	visible = false
	container = null


func _process(_delta: float) -> void:
	if not visible:
		return
	if container != null:
		var d: float = container.global_position.distance_to(main.player.global_position)
		if d > container.radius + 1.0:
			container = null
			_dirty = true
	if _dirty:
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for l in [_player_list, _cont_list]:
		for ch in l.get_children():
			ch.queue_free()

	var need := Game.needed_ids()
	_player_title.text = "CARRIED  %.1f / %.0f kg  (%s)" % [Game.carried_weight(), Game.CARRY_CAPACITY, Game.encumbrance()]
	for it in Game.inventory:
		if container != null:
			_row(_player_list, it, need, "Put", Game.inventory, container.items)
		else:
			_row(_player_list, it, need, "Drop", Game.inventory, [])

	_cont_col.visible = container != null
	if container != null:
		_cont_title.text = String(container.container_name).to_upper()
		if container.items.is_empty():
			var empty := Label.new()
			empty.text = "(empty)"
			_cont_list.add_child(empty)
		else:
			_cont_list.add_child(UI.make_button("Grab everything needed  [Q]", Callable(main, "take_needed").bind(container)))
		for it in container.items:
			_row(_cont_list, it, need, "Take", container.items, Game.inventory)


func _row(list: VBoxContainer, item: Dictionary, need: Array, verb: String, from: Array, to: Array) -> void:
	var hb := HBoxContainer.new()
	list.add_child(hb)
	var l := Label.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	var c := float(item["contam"])
	var star := "★ " if need.has(item["id"]) else ""
	l.text = "%s%s  %.1f kg  [%s]" % [star, Game.item_name(item), Game.item_weight(item), Game.contam_label(c)]
	if c >= Game.HOT_THRESHOLD:
		l.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	elif c >= Game.CLEAN_THRESHOLD:
		l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.35))
	elif star != "":
		l.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	hb.add_child(l)
	hb.add_child(UI.make_button(verb, Callable(self, "_transfer").bind(item, from, to, verb)))


func _transfer(item: Dictionary, from: Array, to: Array, verb: String) -> void:
	var t := 0.4 + Game.item_weight(item) * 0.08
	var label := "%s %s" % ["Taking" if verb == "Take" else ("Stowing" if verb == "Put" else "Dropping"), Game.item_name(item)]
	main.player.start_action(label, t, Callable(Game, "move_item").bind(item, from, to))
