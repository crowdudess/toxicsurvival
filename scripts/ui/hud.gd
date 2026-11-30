extends CanvasLayer
## HUD + panels, built in code. The world never pauses behind these panels (GDD §14.5).

const InventoryPanel = preload("res://scripts/ui/inventory_panel.gd")
const DeconPanel = preload("res://scripts/ui/decon_panel.gd")
const UI = preload("res://scripts/ui/ui_util.gd")

var main                           # main.gd (untyped to avoid a preload cycle)
var inventory: InventoryPanel
var decon: DeconPanel

var _clock: Label
var _dosimeter: Label
var _needs: Label
var _filter_box: VBoxContainer
var _filter_bar: ProgressBar
var _filter_label: Label
var _prompt: Label
var _busy_bar: ProgressBar
var _log_label: Label
var _board: PanelContainer
var _board_label: Label
var _death: PanelContainer
var _death_label: Label
var _log: Array[String] = []
var _slot_melee: Button
var _slot_gun: Button


func _ready() -> void:
	layer = 2
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_clock = _label(root, 16)
	UI.place(_clock, 0, 0, 0, 0, 16, 12, 700, 40)

	_dosimeter = _label(root, 16)
	_dosimeter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UI.place(_dosimeter, 1, 0, 1, 0, -360, 12, -16, 90)

	_filter_box = VBoxContainer.new()
	root.add_child(_filter_box)
	UI.place(_filter_box, 0.5, 0, 0.5, 0, -200, 10, 200, 60)
	_filter_label = _label(_filter_box, 15)
	_filter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_filter_bar = ProgressBar.new()
	_filter_bar.show_percentage = false
	_filter_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_filter_bar.custom_minimum_size = Vector2(400, 14)
	_filter_box.add_child(_filter_bar)

	_needs = _label(root, 16)
	UI.place(_needs, 0, 1, 0, 1, 16, -96, 760, -12)

	_prompt = _label(root, 17)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(_prompt, 0.5, 1, 0.5, 1, -450, -110, 450, -80)
	_busy_bar = ProgressBar.new()
	_busy_bar.show_percentage = false
	_busy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_busy_bar)
	UI.place(_busy_bar, 0.5, 1, 0.5, 1, -150, -74, 150, -60)

	_log_label = _label(root, 15)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.place(_log_label, 0, 0, 0, 0, 16, 60, 620, 260)

	# Weapon hotbar (bottom right): click or press 1 / 2
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	root.add_child(bar)
	UI.place(bar, 1, 1, 1, 1, -470, -58, -16, -14)
	bar.alignment = BoxContainer.ALIGNMENT_END
	_slot_melee = UI.make_button("", Callable(Game, "toggle_equip").bind("crowbar"))
	_slot_gun = UI.make_button("", Callable(Game, "toggle_equip").bind("pistol"))
	for b in [_slot_melee, _slot_gun]:
		b.custom_minimum_size = Vector2(200, 40)
		b.add_theme_font_size_override("font_size", 15)
		bar.add_child(b)

	inventory = InventoryPanel.new()
	inventory.main = main
	root.add_child(inventory)

	decon = DeconPanel.new()
	root.add_child(decon)

	_board = PanelContainer.new()
	root.add_child(_board)
	UI.place(_board, 0.5, 0.5, 0.5, 0.5, -330, -220, 330, 220)
	var bv := VBoxContainer.new()
	_board.add_child(bv)
	_board_label = _label(bv, 16)
	_board_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bv.add_child(UI.make_button("Close", Callable(_board, "hide")))
	_board.visible = false

	_death = PanelContainer.new()
	root.add_child(_death)
	UI.place(_death, 0.5, 0.5, 0.5, 0.5, -260, -90, 260, 90)
	var dv := VBoxContainer.new()
	_death.add_child(dv)
	_death_label = _label(dv, 20)
	_death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(UI.make_button("Start over", Callable(self, "_restart")))
	_death.visible = false

	Game.message.connect(_on_message)
	Game.died.connect(_on_died)


# ---------------------------------------------------------------- helpers

func _label(parent: Node, font_size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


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

func close_all() -> void:
	inventory.close()
	decon.visible = false
	_board.visible = false


# ---------------------------------------------------------------- per frame

func _process(_delta: float) -> void:
	_clock.text = "%s    %s    Power: %s" % [Game.clock_text(), Game.zone.to_upper(), "ON" if Game.power_on else "OFF"]
	_dosimeter.text = "DOSIMETER\n%.1f mSv/h\nlifetime %.0f mSv" % [Game.dose_rate, Game.dose]
	_needs.text = "Health %d/%d   Food %d   Water %d   %s\nLoad %.1f / %.0f kg  (%s)\n%s" % [
		int(Game.health), int(Game.max_health()), int(Game.hunger), int(Game.thirst),
		"[dirty — needs decon]" if Game.player_dirty else "",
		Game.carried_weight(), Game.CARRY_CAPACITY, Game.encumbrance(), Game.weapon_text()]

	var surface: bool = Game.zone == "surface"
	_filter_box.visible = surface
	if surface:
		_filter_bar.value = Game.mask_filter * 100.0
		var drain: float = Game.filter_drain_per_sec
		var secs := Game.mask_filter / drain if drain > 0.0 else 0.0
		if Game.mask_filter <= 0.0:
			_filter_label.text = "MASK FILTER SPENT — [F] swap"
		elif main.player.mask_open:
			_filter_label.text = "MASK OPEN — swapping filter"
		else:
			_filter_label.text = "MASK FILTER %d%%   ~%d:%02d at this pace   (spares: %d)" % [
				int(Game.mask_filter * 100.0), int(secs) / 60, int(secs) % 60, Game.count_in(Game.inventory, "mask_filter")]

	_update_slot(_slot_melee, "crowbar", "1  Crowbar")
	_update_slot(_slot_gun, "pistol", "2  Pistol  %d/8" % Game.pistol_mag)

	var p = main.player
	if p.busy_left > 0.0:
		_busy_bar.visible = true
		_busy_bar.value = (1.0 - p.busy_left / p.busy_total) * 100.0
		_prompt.text = p.busy_label + "..."
	else:
		_busy_bar.visible = false
		_prompt.text = ("[E] " + main.nearest.get_label()) if main.nearest else ""

	if _board.visible:
		_board_label.text = Game.status_report()


func _update_slot(b: Button, id: String, text: String) -> void:
	var carried := Game.count_in(Game.inventory, id) > 0
	b.text = text if carried else text.get_slice("  ", 0) + "  —"
	b.disabled = not carried
	var active := carried and Game.equipped == id
	b.modulate = Color(1.0, 0.9, 0.45) if active else Color(0.8, 0.8, 0.8)


func _on_message(text: String) -> void:
	_log.append("• " + text)
	while _log.size() > 6:
		_log.remove_at(0)
	_log_label.text = "\n".join(PackedStringArray(_log))


func _on_died(reason: String) -> void:
	close_all()
	_death_label.text = "YOU DIED\n%s\n%s · lifetime dose %.0f mSv" % [reason, Game.clock_text(), Game.dose]
	_death.visible = true


func _restart() -> void:
	Game.reset()
	get_tree().reload_current_scene()
