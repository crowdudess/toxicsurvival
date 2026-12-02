extends PanelContainer
## Crafting (C anywhere, or E at the workbench). Recipes grouped by category, each showing its
## ingredients (have / need), requirements and a Craft button. Skills shown in the header.
## The world keeps running; crafting is a timed action that moving cancels.

const UI = preload("res://scripts/ui/ui_util.gd")
const DB = preload("res://scripts/item_db.gd")
const CDB = preload("res://scripts/crafting_db.gd")

var main
var at_bench := false

var _title: Label
var _skills: Label
var _list: VBoxContainer
var _dirty := true


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -470, -320, 470, 320)
	add_theme_stylebox_override("panel", UI.panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = UI.label("", 24, UI.AMBER)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_skills = UI.label("", 14, UI.TEXT, true)
	head.add_child(_skills)
	v.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)
	var foot := HBoxContainer.new()
	v.add_child(foot)
	var hint := UI.label("Field recipes work anywhere; the rest need the workbench in the machine room. Manuals unlock recipes.", 12, UI.DIM)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(hint)
	var close := UI.make_button("CLOSE  [Esc]", Callable(self, "close"))
	close.custom_minimum_size = Vector2(130, 38)
	foot.add_child(close)
	visible = false
	Game.inventory_changed.connect(func(): _dirty = true)


func open(bench: bool) -> void:
	at_bench = bench
	_dirty = true
	visible = true


func toggle() -> void:
	if visible:
		close()
	else:
		open(main.near_workbench())


func close() -> void:
	visible = false


func _process(_delta: float) -> void:
	if not visible:
		return
	var bench_now: bool = main.near_workbench()
	if bench_now != at_bench:
		at_bench = bench_now
		_dirty = true
	if _dirty:
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	for ch in _list.get_children():
		ch.queue_free()
	_title.text = "WORKBENCH" if at_bench else "CRAFTING  (field)"
	var parts: Array[String] = []
	for s in CDB.SKILLS:
		parts.append("%s %d" % [String(CDB.SKILLS[s]["name"]).to_upper().substr(0, 4), Game.skill_level(s)])
	_skills.text = "   ".join(PackedStringArray(parts))
	for cat in CDB.CATEGORY_ORDER:
		var any := false
		for r in CDB.RECIPES:
			if r["cat"] != cat:
				continue
			if not any:
				_list.add_child(UI.label(String(cat).to_upper(), 12, UI.DIM))
				any = true
			_row(r)


func _row(r: Dictionary) -> void:
	var why: String = Game.craft_blocker(r, at_bench)
	var locked: bool = r.has("manual") and not Game.manuals_read.has(r["manual"])
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.row_style(_list.get_child_count() % 2 == 0))
	_list.add_child(p)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	p.add_child(hb)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	hb.add_child(left)
	left.add_child(UI.label(("🔒 " if locked else "") + String(r["name"]), 15, UI.DIM if locked else UI.TEXT))
	# Ingredients, coloured by whether you have enough
	var ing := HBoxContainer.new()
	ing.add_theme_constant_override("separation", 12)
	left.add_child(ing)
	for id in r["inputs"]:
		var need := int(r["inputs"][id])
		var have := Game.count_in(Game.inventory, String(id))
		ing.add_child(UI.label("%s %d/%d" % [String(DB.ITEMS[id]["name"]).to_lower(), mini(have, need), need], 12, UI.GREEN if have >= need else UI.RED))
	var req := "%s · %s %d · %.0f s" % ["workbench" if r["bench"] else "anywhere", String(CDB.SKILLS[r["skill"]]["name"]), int(r["level"]), Game.craft_time(r)]
	left.add_child(UI.label(req + ("" if why == "" else "  —  " + why), 12, UI.DIM if why == "" else UI.YELLOW))

	var b := UI.small_button("CRAFT", Callable(self, "_craft").bind(String(r["id"])), 96)
	b.custom_minimum_size.y = 36
	b.disabled = why != ""
	hb.add_child(b)


func _craft(id: String) -> void:
	var r: Dictionary = Game.recipe(id)
	main.player.start_action("Making %s" % String(r["name"]).to_lower(), Game.craft_time(r), Callable(Game, "craft").bind(id, at_bench))
