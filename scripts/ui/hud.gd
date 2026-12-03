extends CanvasLayer
## HUD + panels, built in code on one shared theme (ui_util.gd). The world never pauses behind
## these panels (GDD §14.5).
##
## Layout:  status card + message log (top left) · filter gauge (top centre) · dosimeter (top right)
##          vitals (bottom left) · interaction prompt (bottom centre) · weapon slots (bottom right)

const InventoryPanel = preload("res://scripts/ui/inventory_panel.gd")
const DeconPanel = preload("res://scripts/ui/decon_panel.gd")
const MachinePanel = preload("res://scripts/ui/machine_panel.gd")
const TradePanel = preload("res://scripts/ui/trade_panel.gd")
const MapPanel = preload("res://scripts/ui/map_panel.gd")
const CraftPanel = preload("res://scripts/ui/craft_panel.gd")
const HealthPanel = preload("res://scripts/ui/health_panel.gd")
const UI = preload("res://scripts/ui/ui_util.gd")
const LOG_LINES := 6

const ItemTip = preload("res://scripts/ui/item_tip.gd")
var tip
var main                           # main.gd (untyped to avoid a preload cycle)
var inventory: InventoryPanel
var decon: DeconPanel
var machine: MachinePanel
var trade: TradePanel
var map: MapPanel
var craft: CraftPanel
var health: HealthPanel
var _bleed_chip: PanelContainer
var _infect_chip: PanelContainer
var _fracture_chip: PanelContainer
var _wind_chip: PanelContainer
var _weather_chip: PanelContainer

# Status card
var _clock: Label
var _zone_chip: PanelContainer
var _power_chip: PanelContainer
# Log
var _log_box: VBoxContainer
var _log: Array[String] = []
# Dosimeter
var _rate: Label
var _lifetime: Label
# Filter gauge
var _filter_panel: PanelContainer
var _filter_bar: ProgressBar
var _filter_time: Label
var _filter_note: Label
# Vitals
var _health_bar: ProgressBar
var _health_val: Label
var _food_bar: ProgressBar
var _food_val: Label
var _water_bar: ProgressBar
var _water_val: Label
var _load_bar: ProgressBar
var _stam_bar: ProgressBar
var _stam_val: Label
var _stam_chip: PanelContainer
var _mask_chip: PanelContainer
var _suit_chip: PanelContainer
var _load_val: Label
var _torch_row: Control
var _torch_bar: ProgressBar
var _torch_val: Label
var _title: Control
var _continue_btn: Button
var _dirty_chip: PanelContainer
var _enc_chip: PanelContainer
# Prompt
var _prompt_panel: PanelContainer
var _prompt_key: PanelContainer
var _prompt_text: Label
var _busy_bar: ProgressBar
# Weapon slots
var _slot_melee: Button
var _slot_gun: Button
var _slot_long: Button
# Overlays
var _board: PanelContainer
var _board_label: Label
var _death: Control
var _death_label: Label


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS       # the title screen works while the game is paused
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.build_theme()
	add_child(root)

	_build_status(root)
	_build_log(root)
	_build_dosimeter(root)
	_build_filter(root)
	_build_vitals(root)
	_build_prompt(root)
	_build_slots(root)

	inventory = InventoryPanel.new()
	inventory.main = main
	root.add_child(inventory)
	decon = DeconPanel.new()
	root.add_child(decon)
	machine = MachinePanel.new()
	machine.main = main
	root.add_child(machine)
	trade = TradePanel.new()
	trade.main = main
	root.add_child(trade)
	map = MapPanel.new()
	map.main = main
	root.add_child(map)
	craft = CraftPanel.new()
	craft.main = main
	root.add_child(craft)
	health = HealthPanel.new()
	health.main = main
	root.add_child(health)
	_build_board(root)
	_build_death(root)
	_build_title(root)
	tip = ItemTip.new()
	root.add_child(tip)

	Game.message.connect(_on_message)
	Game.died.connect(_on_died)


# ---------------------------------------------------------------- building

func _card(parent: Control) -> VBoxContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	return v


func _build_status(root: Control) -> void:
	var v := _card(root)
	UI.place(v.get_parent() as Control, 0, 0, 0, 0, 14, 14, 330, 14)
	_clock = UI.label("", 22, UI.AMBER, true)
	v.add_child(_clock)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	v.add_child(chips)
	_zone_chip = UI.chip("BUNKER", UI.TEXT)
	_power_chip = UI.chip("POWER ON", UI.GREEN)
	chips.add_child(_zone_chip)
	chips.add_child(_power_chip)
	_wind_chip = UI.chip("WIND", UI.TEXT)
	chips.add_child(_wind_chip)
	_weather_chip = UI.chip("WEATHER", UI.TEXT)
	chips.add_child(_weather_chip)


func _build_log(root: Control) -> void:
	_log_box = VBoxContainer.new()
	_log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_box.add_theme_constant_override("separation", 2)
	root.add_child(_log_box)
	UI.place(_log_box, 0, 0, 0, 0, 16, 104, 660, 300)
	for i in LOG_LINES:
		var l := UI.label("", 14)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_log_box.add_child(l)


func _build_dosimeter(root: Control) -> void:
	var v := _card(root)
	UI.place(v.get_parent() as Control, 1, 0, 1, 0, -244, 14, -14, 14)
	v.add_child(UI.caption("Dosimeter"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	_rate = UI.label("0.0", 32, UI.GREEN, true)
	row.add_child(_rate)
	var unit := UI.label(" mSv/h", 14, UI.DIM)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(unit)
	_lifetime = UI.label("", 13, UI.DIM, true)
	_lifetime.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_lifetime)


func _build_filter(root: Control) -> void:
	var v := _card(root)
	_filter_panel = v.get_parent() as PanelContainer
	UI.place(_filter_panel, 0.5, 0, 0.5, 0, -230, 14, 230, 14)
	var head := HBoxContainer.new()
	v.add_child(head)
	var cap := UI.caption("Mask filter")
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(cap)
	_filter_time = UI.label("", 18, UI.GREEN, true)
	head.add_child(_filter_time)
	_filter_bar = UI.bar(UI.GREEN, 12)
	v.add_child(_filter_bar)
	_filter_note = UI.label("", 12, UI.DIM)
	_filter_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_filter_note)


func _vital_row(v: VBoxContainer, title: String, color: Color) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var cap := UI.caption(title)
	cap.custom_minimum_size = Vector2(58, 0)
	row.add_child(cap)
	var b := UI.bar(color, 10)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)
	var val := UI.label("", 13, UI.TEXT, true)
	val.custom_minimum_size = Vector2(74, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	return [b, val, row]


func _build_vitals(root: Control) -> void:
	var v := _card(root)
	UI.place(v.get_parent() as Control, 0, 1, 0, 1, 14, -14, 380, -14)
	(v.get_parent() as Control).grow_vertical = Control.GROW_DIRECTION_BEGIN
	var r := _vital_row(v, "Health", UI.GREEN)
	_health_bar = r[0]
	_health_val = r[1]
	r = _vital_row(v, "Food", Color(0.85, 0.65, 0.35))
	_food_bar = r[0]
	_food_val = r[1]
	r = _vital_row(v, "Water", Color(0.40, 0.70, 0.95))
	_water_bar = r[0]
	_water_val = r[1]
	r = _vital_row(v, "Stamina", Color(0.95, 0.80, 0.30))
	_stam_bar = r[0]
	_stam_val = r[1]
	r = _vital_row(v, "Load", UI.GREEN)
	_load_bar = r[0]
	_load_val = r[1]
	_load_bar.max_value = 130.0
	r = _vital_row(v, "Torch", Color(0.95, 0.90, 0.60))
	_torch_bar = r[0]
	_torch_val = r[1]
	_torch_row = r[2]
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	v.add_child(chips)
	_enc_chip = UI.chip("LIGHT", UI.GREEN)
	_dirty_chip = UI.chip("CONTAMINATED — DECON", UI.YELLOW)
	chips.add_child(_enc_chip)
	chips.add_child(_dirty_chip)
	var inj := HBoxContainer.new()
	inj.add_theme_constant_override("separation", 6)
	v.add_child(inj)
	_bleed_chip = UI.chip("BLEEDING", UI.RED)
	_infect_chip = UI.chip("INFECTED", Color(0.75, 0.40, 0.90))
	_fracture_chip = UI.chip("FRACTURE", Color(0.95, 0.55, 0.20))
	_stam_chip = UI.chip("WINDED", UI.YELLOW)
	_mask_chip = UI.chip("MASK CRACKED", UI.YELLOW)
	_suit_chip = UI.chip("SUIT TORN", Color(0.95, 0.55, 0.20))
	for c in [_stam_chip, _mask_chip, _suit_chip, _bleed_chip, _infect_chip, _fracture_chip]:
		inj.add_child(c)


func _build_prompt(root: Control) -> void:
	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_prompt_panel)
	UI.place(_prompt_panel, 0.5, 1, 0.5, 1, -330, -96, 330, -96)
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_prompt_panel.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	_prompt_key = UI.chip("E", UI.AMBER)
	row.add_child(_prompt_key)
	_prompt_text = UI.label("", 16)
	row.add_child(_prompt_text)
	_busy_bar = UI.bar(UI.AMBER, 6)
	v.add_child(_busy_bar)


func _build_slots(root: Control) -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	root.add_child(bar)
	UI.place(bar, 1, 1, 1, 1, -620, -70, -14, -14)
	bar.alignment = BoxContainer.ALIGNMENT_END
	_slot_melee = UI.make_button("", Callable(Game, "cycle_slot").bind("melee"))
	_slot_gun = UI.make_button("", Callable(Game, "cycle_slot").bind("sidearm"))
	_slot_long = UI.make_button("", Callable(Game, "cycle_slot").bind("long"))
	for b in [_slot_melee, _slot_gun, _slot_long]:
		b.custom_minimum_size = Vector2(196, 56)
		b.add_theme_font_size_override("font_size", 15)
		bar.add_child(b)


func _build_board(root: Control) -> void:
	_board = PanelContainer.new()
	root.add_child(_board)
	UI.place(_board, 0.5, 0.5, 0.5, 0.5, -360, -250, 360, 250)
	var screen := UI.box(Color(0.03, 0.07, 0.04, 0.97), Color(0.25, 0.55, 0.30), 2, 6, 20)
	_board.add_theme_stylebox_override("panel", screen)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_board.add_child(v)
	_board_label = UI.label("", 16, UI.GREEN, true)
	_board_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_board_label)
	var close := UI.make_button("CLOSE  [Esc]", Callable(_board, "hide"))
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(close)
	_board.visible = false


func _build_title(root: Control) -> void:
	_title = ColorRect.new()
	(_title as ColorRect).color = Color(0.03, 0.035, 0.03, 0.88)
	root.add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	_title.add_child(card)
	UI.place(card, 0.5, 0.5, 0.5, 0.5, -260, -170, 260, 170)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var t := UI.label("TOXIC SURVIVAL", 36, UI.AMBER)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UI.label("prototype · keep the bunker breathing", 14, UI.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(HSeparator.new())
	_continue_btn = UI.make_button("CONTINUE", Callable(main, "load_game"))
	var new_btn := UI.make_button("NEW GAME", Callable(self, "_new_game"))
	var quit_btn := UI.make_button("QUIT", Callable(get_tree(), "quit"))
	for b in [_continue_btn, new_btn, quit_btn]:
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 17)
		v.add_child(b)
	var note := UI.label("Saves: F5 · autosave on returning to the bunker and on sleep.\nDeath is permanent and erases the save.", 12, UI.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	_title.visible = false


func show_title() -> void:
	_continue_btn.disabled = not Game.has_save()
	_continue_btn.text = "CONTINUE" if Game.has_save() else "CONTINUE  (no save)"
	_title.visible = true
	get_tree().paused = true


func _new_game() -> void:
	Game.booted = true
	_title.visible = false
	get_tree().paused = false


func _build_death(root: Control) -> void:
	_death = ColorRect.new()
	(_death as ColorRect).color = Color(0.05, 0.0, 0.0, 0.75)
	root.add_child(_death)
	_death.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	_death.add_child(card)
	UI.place(card, 0.5, 0.5, 0.5, 0.5, -280, -120, 280, 120)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var title := UI.label("YOU DIED", 34, UI.RED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_death_label = UI.label("", 15)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_death_label)
	var again := UI.make_button("START OVER", Callable(self, "_restart"))
	again.custom_minimum_size = Vector2(200, 40)
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(again)
	_death.visible = false


# ---------------------------------------------------------------- panels

func toggle_inventory() -> void:
	inventory.toggle()

func open_container(c) -> void:
	inventory.open_with(c)

func open_decon() -> void:
	_board.visible = false
	inventory.close()
	decon.open()

func show_board() -> void:
	_board.visible = true

func open_machine(m: String, node: Node3D) -> void:
	inventory.close()
	_board.visible = false
	machine.open(m, node)

func open_trade(t) -> void:
	inventory.close()
	machine.close()
	trade.open(t)

func toggle_map() -> void:
	map.toggle()

func toggle_health() -> void:
	inventory.close()
	machine.close()
	craft.close()
	health.toggle()

func open_health() -> void:
	inventory.close()
	machine.close()
	craft.close()
	health.open()

func toggle_craft() -> void:
	inventory.close()
	machine.close()
	craft.toggle()

func open_workbench() -> void:
	inventory.close()
	machine.close()
	craft.open(true)

## True while any big panel is open (used to stop full-auto fire while clicking in menus).
func panel_open() -> bool:
	return inventory.visible or decon.visible or _board.visible or machine.visible or trade.visible \
		or map.visible or craft.visible or health.visible or _title.visible or _death.visible

func close_all() -> void:
	inventory.close()
	machine.close()
	trade.close()
	craft.close()
	health.visible = false
	map.visible = false
	decon.visible = false
	_board.visible = false


# ---------------------------------------------------------------- per frame

func _process(_delta: float) -> void:
	var surface: bool = Game.zone == "surface"

	# Status card
	_clock.text = Game.clock_text().to_upper()
	UI.set_chip(_zone_chip, "SURFACE" if surface else "BUNKER", UI.YELLOW if surface else UI.TEXT)
	UI.set_chip(_power_chip, "POWER ON" if Game.power_on else "POWER OFF", UI.GREEN if Game.power_on else UI.RED)
	UI.set_chip(_wind_chip, "WIND " + Game.wind_text(), UI.YELLOW if Game.wind_strength > 0.65 else UI.TEXT)
	_wind_chip.visible = surface
	var wcol: Color = {"dust_storm": UI.RED, "rain": UI.YELLOW}.get(Game.weather, UI.TEXT)
	var wtext: String = Game.weather_name().to_upper()
	if Game.has_radio() or not surface:
		wtext += "  →  " + Game.weather_name(Game.forecast).to_upper() + " IN %dh" % int(ceil(Game.weather_left))
	UI.set_chip(_weather_chip, wtext, wcol)

	# Dosimeter
	var rate: float = Game.dose_rate
	_rate.text = "%.1f" % rate
	_rate.add_theme_color_override("font_color", UI.GREEN if rate < 5.0 else (UI.YELLOW if rate < 20.0 else UI.RED))
	_lifetime.text = "LIFETIME %d mSv" % int(Game.dose)

	# Filter gauge
	_filter_panel.visible = surface
	if surface:
		var f: float = Game.mask_filter
		_filter_bar.value = f * 100.0
		UI.set_bar_color(_filter_bar, UI.level_color(f))
		var drain: float = Game.filter_drain_per_sec
		var secs := f / drain if drain > 0.0 else 0.0
		var spares := Game.spare_filters(Game.inventory)
		if f <= 0.0:
			_filter_time.text = "SPENT"
			_filter_note.text = "Breathing raw fallout — press F to fit a spare (%d)" % spares
		elif main.player.mask_open:
			_filter_time.text = "OPEN"
			_filter_note.text = "Mask open while swapping filter"
		else:
			_filter_time.text = "%d:%02d" % [int(secs) / 60, int(secs) % 60]
			_filter_note.text = "%s %d%% · %s · %d spare%s" % [Game.filter_name, int(f * 100.0),
				"indoors, calmer air" if Game.indoors else "at this pace", spares, "" if spares == 1 else "s"]
		_filter_time.add_theme_color_override("font_color", UI.level_color(f))

	# Vitals
	var mh: float = Game.max_health()
	_health_bar.max_value = 100.0
	_health_bar.value = Game.health
	UI.set_bar_color(_health_bar, UI.level_color(Game.health / 100.0))
	_health_val.text = "%d/%d" % [int(Game.health), int(mh)]
	_food_bar.value = Game.hunger
	_food_val.text = "%d%%" % int(Game.hunger)
	_water_bar.value = Game.thirst
	_water_val.text = "%d%%" % int(Game.thirst)
	var sl := Game.stamina_level()
	var scol: Color = [Color(0.95, 0.80, 0.30), UI.YELLOW, Color(0.95, 0.55, 0.20), UI.RED][sl]
	_stam_bar.value = Game.stamina
	UI.set_bar_color(_stam_bar, scol)
	_stam_val.text = Game.STAMINA_NAMES[sl].to_lower() if sl > 0 else "%d%%" % int(Game.stamina)
	_stam_chip.visible = sl > 0
	if sl > 0:
		UI.set_chip(_stam_chip, Game.STAMINA_NAMES[sl].to_upper(), scol)
	var ms := Game.mask_state()
	_mask_chip.visible = ms != "intact"
	if ms != "intact":
		UI.set_chip(_mask_chip, {"cracked": "MASK CRACKED", "leaking": "MASK LEAKING", "broken": "MASK BROKEN", "none": "NO MASK"}[ms],
			UI.YELLOW if ms == "cracked" else UI.RED)
	_suit_chip.visible = Game.outfit_breached()
	if _suit_chip.visible:
		UI.set_chip(_suit_chip, "SUIT IN RAGS" if Game.gear_cond("outfit") <= 0.0 else "SUIT TORN", Color(0.95, 0.55, 0.20))
	var w := Game.carried_weight()
	_load_bar.value = w / Game.carry_capacity() * 100.0
	_load_val.text = "%.1f kg" % w
	var enc := Game.encumbrance()
	var enc_col := UI.GREEN
	if enc == "Loaded":
		enc_col = UI.YELLOW
	elif enc == "Heavy" or enc == "Overloaded":
		enc_col = UI.RED
	UI.set_bar_color(_load_bar, enc_col)
	UI.set_chip(_enc_chip, enc.to_upper(), enc_col)
	_dirty_chip.visible = Game.player_dirty
	_bleed_chip.visible = Game.bleeding()
	var inf := Game.worst_infection()
	_infect_chip.visible = inf > 0.1
	UI.set_chip(_infect_chip, "FEVER" if inf > 0.5 else "INFECTED", Color(0.75, 0.40, 0.90))
	_fracture_chip.visible = Game.has_fracture("_leg") or Game.has_fracture("_arm")
	_torch_row.visible = Game.has_flashlight()
	_torch_bar.value = Game.flashlight_charge * 100.0
	UI.set_bar_color(_torch_bar, Color(0.95, 0.90, 0.60) if Game.flashlight_lit() else Color(0.45, 0.44, 0.35))
	_torch_val.text = ("ON %d%%" if Game.flashlight_lit() else "off %d%%") % int(Game.flashlight_charge * 100.0)

	# Weapon slots
	_update_slot(_slot_melee, "melee", "1", "MELEE")
	_update_slot(_slot_gun, "sidearm", "2", "PISTOL")
	_update_slot(_slot_long, "long", "3", "LONG GUN")

	# Prompt / timed action
	var p = main.player
	if p.busy_left > 0.0:
		_prompt_panel.visible = true
		_prompt_key.visible = false
		_busy_bar.visible = true
		_busy_bar.value = (1.0 - p.busy_left / p.busy_total) * 100.0
		_prompt_text.text = p.busy_label + "..."
	elif inventory.visible or decon.visible or _board.visible or machine.visible or trade.visible or map.visible or craft.visible or health.visible:
		_prompt_panel.visible = false
	elif main.nearest and not p.scripted:
		_prompt_panel.visible = true
		_prompt_key.visible = true
		_busy_bar.visible = false
		_prompt_text.text = String(main.nearest.get_label()).replace("[E ", "[")
	else:
		_prompt_panel.visible = false

	if _board.visible:
		_board_label.text = Game.status_report()


## One hotbar slot: the weapon it holds (cycles if you carry several) and its ammo.
func _update_slot(b: Button, slot: String, key: String, title: String) -> void:
	var id: String = Game.slot_display(slot)
	var carried := id != ""
	var active := carried and Game.equipped == id
	if not carried:
		b.text = "%s   %s\nnot carried" % [key, title]
	else:
		var w: Dictionary = Game.DB.ITEMS[id]
		var wname := String(w["name"]).get_slice(" (", 0).to_upper()
		var many := "  ⟳" if Game.slot_weapons(slot).size() > 1 else ""
		if w["kind"] == "gun":
			b.text = "%s   %s%s\n%d / %d  ·  +%d" % [key, wname, many, Game.mag(id), int(w["mag"]), Game.count_in(Game.inventory, String(w["ammo"]))]
		else:
			b.text = "%s   %s%s" % [key, wname, many]
	b.disabled = not carried
	if active:
		b.add_theme_stylebox_override("normal", UI.box(Color(0.32, 0.27, 0.10), UI.AMBER, 2, 3, 6))
		b.add_theme_color_override("font_color", UI.AMBER)
	else:
		b.remove_theme_stylebox_override("normal")
		b.remove_theme_color_override("font_color")


var _last_msg := ""
var _repeat := 1


func _on_message(text: String) -> void:
	# Collapse repeats ("The ghoul rakes you.  ×3") instead of flooding the log
	if text == _last_msg and not _log.is_empty():
		_repeat += 1
		_log[_log.size() - 1] = "%s  ×%d" % [text, _repeat]
	else:
		_last_msg = text
		_repeat = 1
		_log.append(text)
	while _log.size() > LOG_LINES:
		_log.remove_at(0)
	# Newest line at the bottom, brightest; older lines fade out.
	var labels := _log_box.get_children()
	for i in labels.size():
		var l := labels[i] as Label
		var idx := _log.size() - labels.size() + i
		if idx < 0:
			l.text = ""
			continue
		l.text = "› " + _log[idx]
		var age := labels.size() - 1 - i
		l.modulate = Color(1, 1, 1, clampf(1.0 - age * 0.15, 0.3, 1.0))


func _on_died(reason: String) -> void:
	close_all()
	_death_label.text = "%s\n\n%s  ·  lifetime dose %d mSv\nThe save has been erased." % [reason, Game.clock_text(), int(Game.dose)]
	_death.visible = true


func _restart() -> void:
	Game.reset()
	get_tree().reload_current_scene()
