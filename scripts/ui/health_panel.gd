extends PanelContainer
## Health panel (H, or E at the medical-bay cot). Left: a body diagram coloured by the worst
## injury on each part. Right: every wound with its state and treatment buttons.
## In the medical bay, surgery (stitches, bullet removal) needs no skill and you can rest.

const UI = preload("res://scripts/ui/ui_util.gd")

var main
var _body: Control
var _summary: Label
var _list: VBoxContainer
var _bay_label: Label
var _rest_btn: Button
var _abx_btn: Button
var _dirty := true
var _last_sig := ""


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -480, -330, 480, 265)
	add_theme_stylebox_override("panel", UI.panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UI.label("HEALTH", 24, UI.AMBER)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_bay_label = UI.label("", 14, UI.GREEN)
	head.add_child(_bay_label)
	v.add_child(HSeparator.new())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	v.add_child(body)
	var left := VBoxContainer.new()
	body.add_child(left)
	_body = Control.new()
	_body.custom_minimum_size = Vector2(190, 330)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.draw.connect(_draw_body)
	left.add_child(_body)
	_summary = UI.label("", 13, UI.TEXT)
	_summary.custom_minimum_size = Vector2(190, 0)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_summary)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	right.add_child(UI.caption("Wounds"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	_abx_btn = UI.make_button("", Callable(self, "_do").bind("antibiotics", -1))
	_abx_btn.custom_minimum_size = Vector2(190, 38)
	foot.add_child(_abx_btn)
	_rest_btn = UI.make_button("REST ON THE COT (4 h)", Callable(main, "rest_on_cot"))
	_rest_btn.custom_minimum_size = Vector2(220, 38)
	foot.add_child(_rest_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	var close := UI.make_button("CLOSE  [H]", Callable(self, "hide"))
	close.custom_minimum_size = Vector2(120, 38)
	foot.add_child(close)
	visible = false
	Game.inventory_changed.connect(func(): _dirty = true)


func toggle() -> void:
	visible = not visible
	_dirty = true


func open() -> void:
	visible = true
	_dirty = true


func _process(_delta: float) -> void:
	if not visible:
		return
	# Rebuild when wounds change state (bleeding/infection tiers), otherwise just redraw numbers
	var sig := ""
	for w in Game.injuries:
		sig += "%d%s%s%s%s%s%d|" % [w["id"], w["bandaged"], w["sutured"], w["bullet"], w["splinted"], w["disinfected"], int(float(w["infection"]) * 10.0)]
	if sig != _last_sig:
		_last_sig = sig
		_dirty = true
	if _dirty:
		_dirty = false
		_rebuild()
	_body.queue_redraw()
	var bay: bool = Game.in_med_bay()
	_bay_label.text = "MEDICAL BAY — surgery needs no skill, rest heals ×2" if bay else "field treatment"
	_bay_label.add_theme_color_override("font_color", UI.GREEN if bay else UI.DIM)
	_rest_btn.visible = bay
	var abx := Game.count_in(Game.inventory, "antibiotics")
	_abx_btn.text = ("ANTIBIOTICS: %d h left" % int(Game.antibiotics_left)) if Game.antibiotics_left > 0.0 else "TAKE ANTIBIOTICS (%d)" % abx
	_abx_btn.disabled = abx == 0 or Game.antibiotics_left > 0.0
	_summary.text = "Health %d / %d\n%s%s%s" % [int(Game.health), int(Game.max_health()),
		"BLEEDING\n" if Game.bleeding() else "",
		("Infection %d %%%s\n" % [int(Game.worst_infection() * 100.0), " — fever" if Game.worst_infection() > 0.5 else ""]) if Game.worst_infection() > 0.0 else "",
		"Medicine skill %d" % Game.skill_level("medicine")]


## Colour for one body part from its worst wound.
func _part_color(part: String) -> Color:
	var col := Color(0.35, 0.55, 0.35)
	var rank := 0
	for w in Game.injuries:
		if w["part"] != part:
			continue
		var r := 1
		var c := UI.YELLOW
		if float(w["infection"]) > 0.3:
			r = 4
			c = Color(0.75, 0.40, 0.90)
		elif Game.wound_bleed(w) >= 1.0:
			r = 3
			c = UI.RED
		elif w["type"] == "fracture" or bool(w["bullet"]):
			r = 2
			c = Color(0.95, 0.55, 0.20)
		if r > rank:
			rank = r
			col = c
	return col


func _draw_body() -> void:
	var cx := _body.size.x / 2.0
	var shapes := {
		"head": Rect2(cx - 22, 6, 44, 46),
		"torso": Rect2(cx - 38, 58, 76, 110),
		"left_arm": Rect2(cx - 66, 60, 24, 110),
		"right_arm": Rect2(cx + 42, 60, 24, 110),
		"left_leg": Rect2(cx - 36, 172, 32, 150),
		"right_leg": Rect2(cx + 4, 172, 32, 150),
	}
	# "left" is the character's left, shown on the viewer's right like a mirror
	for part in shapes:
		var r: Rect2 = shapes[part]
		if part == "left_arm":
			r.position.x = cx + 42
		elif part == "right_arm":
			r.position.x = cx - 66
		elif part == "left_leg":
			r.position.x = cx + 4
		elif part == "right_leg":
			r.position.x = cx - 36
		var c := _part_color(part)
		_body.draw_rect(r, Color(c.r, c.g, c.b, 0.55))
		_body.draw_rect(r, c, false, 2.0)


func _rebuild() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	if Game.injuries.is_empty():
		_list.add_child(UI.label("No injuries.", 15, UI.GREEN))
		return
	var i := 0
	for w in Game.injuries:
		_row(w, i % 2 == 0)
		i += 1


func _row(w: Dictionary, alt: bool) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.row_style(alt))
	_list.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var type_name := String(Game.WOUNDS[w["type"]]["name"])
	v.add_child(UI.label("%s — %s" % [Game.PART_NAMES[w["part"]], type_name], 15, UI.TEXT))
	var bits: Array[String] = []
	var bl: float = Game.wound_bleed(w)
	if bl >= 1.0:
		bits.append("bleeding %.0f HP/h" % bl)
	if bool(w["bullet"]):
		bits.append("bullet still in")
	if w["type"] == "fracture":
		bits.append("splinted" if bool(w["splinted"]) else "NOT splinted")
	if bool(w["sutured"]):
		bits.append("stitched")
	elif bool(w["bandaged"]):
		bits.append("bandage dirty" if float(w["bandage_age"]) > Game.BANDAGE_DIRTY_HOURS else "bandaged")
	if bool(w["disinfected"]):
		bits.append("disinfected")
	if float(w["infection"]) > 0.0:
		bits.append("infection %d %%" % int(float(w["infection"]) * 100.0))
	bits.append("healed %d %%" % int(float(w["heal"]) * 100.0))
	var col := UI.RED if bl >= 1.0 else (Color(0.75, 0.40, 0.90) if float(w["infection"]) > 0.3 else UI.DIM)
	v.add_child(UI.label(" · ".join(PackedStringArray(bits)), 12, col))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	v.add_child(hb)
	var id := int(w["id"])
	if w["type"] != "fracture" and not bool(w["sutured"]):
		_btn(hb, "Change bandage" if bool(w["bandaged"]) else "Bandage", "bandage", id)
	if w["type"] != "fracture" and not bool(w["disinfected"]):
		_btn(hb, "Disinfect", "disinfect", id)
	if Game.WOUNDS[w["type"]].get("suture", false) and not bool(w["sutured"]):
		_btn(hb, "Stitch", "suture", id)
	if bool(w["bullet"]):
		_btn(hb, "Remove bullet", "bullet", id)
	if w["type"] == "fracture" and not bool(w["splinted"]):
		_btn(hb, "Splint", "splint", id)


func _btn(parent: Node, text: String, kind: String, id: int) -> void:
	var why: String = Game.treat_blocker(kind, Game.wound(id))
	var b := UI.small_button(text, Callable(self, "_do").bind(kind, id), 92)
	b.disabled = why != ""
	b.tooltip_text = why
	if why != "":
		b.text = "%s (%s)" % [text, why.replace("needs ", "")] if why.begins_with("needs") else text
	parent.add_child(b)


func _do(kind: String, id: int) -> void:
	var label: String = {"bandage": "Bandaging", "disinfect": "Disinfecting", "suture": "Stitching the wound", "bullet": "Digging out the bullet", "splint": "Setting a splint", "antibiotics": "Taking antibiotics"}[kind]
	main.player.start_action(label, Game.treat_time(kind), Callable(Game, "treat").bind(kind, id))
