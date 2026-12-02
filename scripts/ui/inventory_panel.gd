extends PanelContainer
## Real-time inventory (the world keeps running — GDD §14.5).
## Identical items stack into one row (split by contamination state), grouped by category.
## Each row has context actions (Equip / Use / Eat / Drink / Fit / Reload) and transfer buttons.
## Every action takes time, and moving cancels it.

const UI = preload("res://scripts/ui/ui_util.gd")
const DB = preload("res://scripts/item_db.gd")

const CATEGORY_ORDER := ["Weapons", "Tools", "Ammo", "Medical", "Food & water", "Filters & parts", "Materials", "Books", "Other"]
const KIND_CATEGORY := {
	"melee": "Weapons", "gun": "Weapons", "tool": "Tools", "battery": "Tools", "ammo": "Ammo", "med": "Medical", "medsupply": "Medical",
	"food": "Food & water", "water": "Food & water",
	"mask_filter": "Filters & parts", "air_cartridge": "Filters & parts", "part": "Filters & parts", "fuel": "Filters & parts",
	"material": "Materials", "comfort": "Other", "manual": "Books", "gear": "Tools",
}

var main
var container = null              # Interactable or null

var _weight_label: Label
var _weight_bar: ProgressBar
var _status_label: Label
var _player_list: VBoxContainer
var _cont_col: VBoxContainer
var _cont_title: Label
var _cont_list: VBoxContainer
var _dirty := true


func _ready() -> void:
	UI.place(self, 1, 0, 1, 1, -760, 150, -14, -96)
	add_theme_stylebox_override("panel", UI.panel_style())
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	add_child(cols)

	# --- You
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	left.add_child(UI.label("YOU", 17, UI.AMBER))
	_weight_label = UI.label("", 14)
	left.add_child(_weight_label)
	_weight_bar = UI.bar(UI.GREEN, 10)
	_weight_bar.max_value = 130.0
	left.add_child(_weight_bar)
	_status_label = UI.label("", 13, Color(0.75, 0.78, 0.72))
	left.add_child(_status_label)
	left.add_child(HSeparator.new())
	_player_list = _scroll_list(left)

	# --- Container
	_cont_col = VBoxContainer.new()
	_cont_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cont_col.add_theme_constant_override("separation", 6)
	cols.add_child(_cont_col)
	_cont_title = UI.label("", 17, UI.AMBER)
	_cont_col.add_child(_cont_title)
	_cont_col.add_child(UI.small_button("Take everything the bunker needs  [Q]", Callable(self, "_take_needed"), 0))
	_cont_col.add_child(HSeparator.new())
	_cont_list = _scroll_list(_cont_col)

	visible = false
	Game.inventory_changed.connect(_mark_dirty)


func _scroll_list(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	return list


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
		if not is_instance_valid(container) or container.global_position.distance_to(main.player.global_position) > container.radius + 1.0:
			container = null
			_dirty = true
	# Live header (weight changes as filters drain etc. are cheap to redraw)
	var w := Game.carried_weight()
	var pct := w / Game.carry_capacity() * 100.0
	_weight_label.text = "%.1f / %.0f kg   ·   %s" % [w, Game.carry_capacity(), Game.encumbrance()]
	_weight_bar.value = pct
	var enc := Game.encumbrance()
	var bar_col := UI.GREEN
	if enc == "Loaded":
		bar_col = UI.YELLOW
	elif enc == "Heavy" or enc == "Overloaded":
		bar_col = UI.RED
	UI.set_bar_color(_weight_bar, bar_col)
	_status_label.text = "In hand: %s     Mask filter: %d%%" % [
		String(DB.ITEMS[Game.equipped]["name"]) if Game.weapon_ready() else "nothing", int(Game.mask_filter * 100.0)]
	if _dirty:
		_dirty = false
		_rebuild()


# ---------------------------------------------------------------- building rows

func _group(items: Array) -> Array:
	## -> Array of {id, state, cat, items}
	var by_key := {}
	var groups: Array = []
	for it in items:
		var state := Game.contam_label(float(it["contam"]))
		var key := "%s|%s" % [it["id"], state]
		if not by_key.has(key):
			var kind := String(Game.info(it)["kind"])
			var g := {"id": String(it["id"]), "state": state, "cat": String(KIND_CATEGORY.get(kind, "Other")), "items": []}
			by_key[key] = g
			groups.append(g)
		by_key[key]["items"].append(it)
	groups.sort_custom(Callable(self, "_group_before"))
	return groups


func _group_before(a: Dictionary, b: Dictionary) -> bool:
	var ca := CATEGORY_ORDER.find(a["cat"])
	var cb := CATEGORY_ORDER.find(b["cat"])
	if ca != cb:
		return ca < cb
	return String(a["id"]) < String(b["id"])


func _rebuild() -> void:
	for l in [_player_list, _cont_list]:
		for ch in l.get_children():
			ch.queue_free()
	var need := Game.needed_ids()

	_fill(_player_list, Game.inventory, need, true)
	if Game.inventory.is_empty():
		_player_list.add_child(UI.label("(carrying nothing)", 14, Color(0.6, 0.6, 0.6)))

	_cont_col.visible = container != null
	if container != null:
		_cont_title.text = String(container.container_name).to_upper()
		_fill(_cont_list, container.items, need, false)
		if container.items.is_empty():
			_cont_list.add_child(UI.label("(empty)", 14, Color(0.6, 0.6, 0.6)))


func _fill(list: VBoxContainer, items: Array, need: Array, mine: bool) -> void:
	var last_cat := ""
	var alt := false
	for g in _group(items):
		if g["cat"] != last_cat:
			last_cat = g["cat"]
			list.add_child(UI.label(last_cat.to_upper(), 12, Color(0.6, 0.65, 0.55)))
		alt = not alt
		_row(list, g, need, mine, alt)


func _row(list: VBoxContainer, g: Dictionary, need: Array, mine: bool, alt: bool) -> void:
	var id: String = g["id"]
	var items: Array = g["items"]
	var first: Dictionary = items[0]
	var count := items.size()
	var info: Dictionary = DB.ITEMS[id]
	var in_hand := mine and Game.equipped == id and Game.weapon_ready()

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.row_style(alt, in_hand))
	list.add_child(panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	panel.add_child(hb)

	# Name
	var name_text := String(info["name"])
	if count > 1:
		name_text += "  ×%d" % count
	if in_hand:
		name_text = "► " + name_text
	if need.has(id):
		name_text = "★ " + name_text
	var name_col := Color(0.6, 1.0, 0.6) if need.has(id) else Color(0.9, 0.9, 0.86)
	var name_l := UI.label(name_text, 14, name_col)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	hb.add_child(name_l)

	# Contamination tag + weight
	var state: String = g["state"]
	if state != "clean":
		var tag_col := Color(1.0, 0.35, 0.3) if state == "HOT" else Color(0.95, 0.82, 0.35)
		hb.add_child(UI.label("HOT" if state == "HOT" else "dirty", 12, tag_col))
	var wl := UI.label("%.1f kg" % (float(info["weight"]) * count), 12, Color(0.65, 0.65, 0.62))
	wl.custom_minimum_size = Vector2(52, 0)
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(wl)

	# Context action (only for things you carry)
	if mine:
		var ctx := _context_button(id, first, in_hand)
		if ctx != null:
			hb.add_child(ctx)

	# Transfers
	if mine:
		var dest = container.items if container != null else null
		var verb := "Put" if container != null else "Drop"
		hb.add_child(UI.small_button(verb, Callable(self, "_move").bind([first], Game.inventory, dest)))
		if count > 1:
			hb.add_child(UI.small_button("All", Callable(self, "_move").bind(items.duplicate(), Game.inventory, dest), 40))
	else:
		hb.add_child(UI.small_button("Take", Callable(self, "_move").bind([first], container.items, Game.inventory)))
		if count > 1:
			hb.add_child(UI.small_button("All", Callable(self, "_move").bind(items.duplicate(), container.items, Game.inventory), 40))


func _context_button(id: String, item: Dictionary, in_hand: bool) -> Button:
	var kind := String(DB.ITEMS[id]["kind"])
	match kind:
		"melee", "gun":
			return UI.small_button("Holster" if in_hand else "Equip", Callable(Game, "toggle_equip").bind(id), 66)
		"food":
			return UI.small_button("Eat", Callable(self, "_timed").bind("Eating", 2.0, Callable(Game, "consume_item").bind(item)))
		"water":
			if id == "water_bottle":
				return UI.small_button("Drink", Callable(self, "_timed").bind("Drinking", 1.5, Callable(Game, "consume_item").bind(item)))
		"med":
			return UI.small_button("Use", Callable(self, "_timed").bind("Dressing the wound", 3.0, Callable(Game, "consume_item").bind(item)))
		"mask_filter":
			return UI.small_button("Fit", Callable(main.player, "try_swap_filter").bind(item))
		"medsupply":
			if id == "antibiotics":
				return UI.small_button("Take", Callable(self, "_timed").bind("Taking antibiotics", 1.0, Callable(Game, "treat").bind("antibiotics", -1)))
		"manual":
			if not Game.manuals_read.has(id):
				return UI.small_button("Read", Callable(self, "_timed").bind("Reading", 6.0, Callable(Game, "read_manual").bind(item)))
		"tool":
			if id == "flashlight":
				return UI.small_button("Off" if Game.flashlight_lit() else "On", Callable(self, "_toggle_torch"))
		"battery":
			if Game.has_flashlight():
				return UI.small_button("Load", Callable(self, "_timed").bind("Swapping batteries", 2.0, Callable(Game, "replace_battery").bind(item)))
		"ammo":
			if Game.weapon_ready() and Game.is_gun(Game.equipped) and DB.ITEMS[Game.equipped]["ammo"] == id:
				return UI.small_button("Reload", Callable(self, "_timed").bind("Reloading", float(DB.ITEMS[Game.equipped]["reload"]), Callable(Game, "reload_weapon")), 66)
	return null


# ---------------------------------------------------------------- actions

func _toggle_torch() -> void:
	Game.toggle_flashlight()
	_dirty = true


func _timed(label: String, seconds: float, done: Callable) -> void:
	main.player.start_action(label, seconds, done)


## Moves items between arrays after a delay. `to == null` means drop on the ground.
func _move(items: Array, from: Array, to) -> void:
	var t := 0.0
	for it in items:
		t += 0.4 + Game.item_weight(it) * 0.08
	var what := Game.item_name(items[0]) if items.size() == 1 else "%d items" % items.size()
	var verb := "Taking"
	if to == null:
		verb = "Dropping"
	elif is_same(from, Game.inventory):
		verb = "Stowing"
	main.player.start_action("%s %s" % [verb, what], t, Callable(self, "_do_move").bind(items, from, to))


func _do_move(items: Array, from: Array, to) -> void:
	if to == null:
		main.drop_items(items)
		return
	for it in items:
		Game.move_item(it, from, to)


func _take_needed() -> void:
	if container != null:
		main.take_needed(container)
