extends PanelContainer
## Decontamination as one decision screen (GDD §5): the plan is pre-filled with sensible
## defaults; the player only changes what matters, then confirms once.

const UI = preload("res://scripts/ui/ui_util.gd")
const ACTIONS := ["keep", "wash", "quarantine", "discard"]

var _plan: Array = []              # [item, action]
var _rows: VBoxContainer
var _cost: Label


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -380, -280, 380, 280)
	var v := VBoxContainer.new()
	add_child(v)
	var title := Label.new()
	title.text = "DECONTAMINATION — click an action to change it"
	title.add_theme_font_size_override("font_size", 18)
	v.add_child(title)
	var hint := Label.new()
	hint.text = "Wash: metal/plastic come out clean, porous items only partly. Quarantine: lead locker, decays over days. Discard: gone."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_cost = Label.new()
	v.add_child(_cost)
	var buttons := HBoxContainer.new()
	v.add_child(buttons)
	buttons.add_child(UI.make_button("Run decon cycle", Callable(self, "_confirm")))
	buttons.add_child(UI.make_button("Cancel", Callable(self, "hide")))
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
		var l := Label.new()
		l.text = "Nothing carried. The cycle will just shower you."
		_rows.add_child(l)
	for i in _plan.size():
		var it: Dictionary = _plan[i][0]
		var hb := HBoxContainer.new()
		_rows.add_child(hb)
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var c := float(it["contam"])
		l.text = "%s  — %s (%d%%)%s" % [Game.item_name(it), Game.contam_label(c), int(c * 100.0), "  porous" if Game.is_porous(it) else ""]
		hb.add_child(l)
		var b := UI.make_button(String(_plan[i][1]).to_upper(), Callable(self, "_cycle").bind(i))
		b.custom_minimum_size = Vector2(130, 0)
		hb.add_child(b)
	_cost.text = "Water needed: %.0f L (shower %.0f + %.0f per wash)   ·   Tank: %.0f L" % [
		Game.decon_water_cost(_plan), Game.SHOWER_WATER, Game.WASH_WATER_PER_ITEM, Game.water]


func _cycle(i: int) -> void:
	var idx := ACTIONS.find(_plan[i][1])
	_plan[i][1] = ACTIONS[(idx + 1) % ACTIONS.size()]
	_rebuild()


func _confirm() -> void:
	Game.apply_decon(_plan)
	visible = false
