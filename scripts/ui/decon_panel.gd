extends PanelContainer
## Decontamination as one decision screen (GDD §5): the plan is pre-filled with sensible
## defaults; the player only changes what matters, then confirms once.

const UI = preload("res://scripts/ui/ui_util.gd")
const ACTIONS := ["keep", "wash", "quarantine", "discard"]
const ACTION_COLORS := {
	"keep": Color(0.75, 0.75, 0.70), "wash": Color(0.45, 0.75, 0.95),
	"quarantine": Color(0.97, 0.85, 0.35), "discard": Color(1.0, 0.40, 0.33),
}

var _plan: Array = []              # [item, action]
var _rows: VBoxContainer
var _cost: Label
var _tank_bar: ProgressBar


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -430, -300, 430, 300)
	add_theme_stylebox_override("panel", UI.panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(UI.label("DECONTAMINATION", 22, UI.AMBER))
	var hint := UI.label("Pick what happens to each item, then run the cycle.  WASH: metal and plastic come out clean, porous items only partly.  QUARANTINE: lead locker, decays over a few days.  DISCARD: gone for good.", 13, UI.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	v.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(_rows)
	v.add_child(HSeparator.new())

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	v.add_child(foot)
	var water := VBoxContainer.new()
	water.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(water)
	_cost = UI.label("", 14)
	water.add_child(_cost)
	_tank_bar = UI.bar(Color(0.40, 0.70, 0.95), 8)
	water.add_child(_tank_bar)
	var cancel := UI.make_button("CANCEL", Callable(self, "hide"))
	cancel.custom_minimum_size = Vector2(110, 40)
	foot.add_child(cancel)
	var run := UI.make_button("RUN DECON CYCLE", Callable(self, "_confirm"))
	run.custom_minimum_size = Vector2(190, 40)
	run.add_theme_stylebox_override("normal", UI.box(Color(0.20, 0.30, 0.20), UI.GREEN, 1, 3, 6))
	foot.add_child(run)
	visible = false


func open() -> void:
	_plan.clear()
	for it in Game.inventory:
		_plan.append([it, Game.default_decon_action(it)])
	_rebuild()
	visible = true


func _rebuild() -> void:
	for ch in _rows.get_children():
		ch.queue_free()
	if _plan.is_empty():
		_rows.add_child(UI.label("Nothing carried — the cycle will just shower you.", 14, UI.DIM))
	for i in _plan.size():
		var it: Dictionary = _plan[i][0]
		var current: String = _plan[i][1]
		var c := float(it["contam"])
		var state := Game.contam_label(c)

		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UI.row_style(i % 2 == 0))
		_rows.add_child(panel)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		panel.add_child(hb)

		var name_box := VBoxContainer.new()
		name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_box.add_theme_constant_override("separation", 1)
		hb.add_child(name_box)
		name_box.add_child(UI.label(Game.item_name(it), 14))
		var tag_col := UI.GREEN if state == "clean" else (UI.RED if state == "HOT" else UI.YELLOW)
		name_box.add_child(UI.label("%s · %d%%%s" % [state.to_upper(), int(c * 100.0), " · porous" if Game.is_porous(it) else ""], 12, tag_col))

		for a in ACTIONS:
			var b := UI.small_button(String(a).to_upper(), Callable(self, "_set_action").bind(i, a), 84 if a != "quarantine" else 104)
			if a == current:
				var col: Color = ACTION_COLORS[a]
				b.add_theme_stylebox_override("normal", UI.box(Color(col.r, col.g, col.b, 0.25), col, 1, 3, 4))
				b.add_theme_color_override("font_color", col)
			hb.add_child(b)

	var cost := Game.decon_water_cost(_plan)
	var enough: bool = Game.water >= cost
	_cost.text = "Water: %.0f L needed (shower %.0f + %.0f per wash)   ·   tank %.0f L" % [cost, Game.SHOWER_WATER, Game.WASH_WATER_PER_ITEM, Game.water]
	_cost.add_theme_color_override("font_color", UI.TEXT if enough else UI.RED)
	_tank_bar.max_value = 100.0
	_tank_bar.value = Game.water


func _set_action(i: int, a: String) -> void:
	_plan[i][1] = a
	_rebuild()


func _confirm() -> void:
	Game.apply_decon(_plan)
	visible = false
