extends PanelContainer
## Machine inspection panel (E on a bunker machine).
## Left: vertical tank gauges (fuel / water / charge / CO2). Right: every wear part with a
## green→red condition bar, % and time left, the spare it needs and a Replace button.
## Bottom: the machine's own actions. Updates live — the world keeps running.

const UI = preload("res://scripts/ui/ui_util.gd")
const MDB = preload("res://scripts/machine_db.gd")
const DB = preload("res://scripts/item_db.gd")
const TankGauge = preload("res://scripts/ui/tank_gauge.gd")

var main
var machine := ""                  # generator | air | water | battery | breakers
var anchor: Node3D = null          # the interactable; the panel closes if you walk away

var _title: Label
var _chip: PanelContainer
var _desc: Label
var _gauges: HBoxContainer
var _info: Label
var _parts_box: VBoxContainer
var _parts_caption: Label
var _actions: HBoxContainer
var _gauge_nodes := {}
var _rows := {}                    # part id -> {bar, pct, eta, need, btn}
var _action_buttons := {}


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -470, -270, 470, 270)
	add_theme_stylebox_override("panel", UI.panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	_title = UI.label("", 24, UI.AMBER)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_chip = UI.chip("", UI.GREEN)
	_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_chip)
	_desc = UI.label("", 13, UI.DIM)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_desc)
	v.add_child(HSeparator.new())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	v.add_child(body)
	var left := VBoxContainer.new()
	body.add_child(left)
	_gauges = HBoxContainer.new()
	_gauges.add_theme_constant_override("separation", 8)
	left.add_child(_gauges)
	_info = UI.label("", 13, UI.TEXT)
	_info.custom_minimum_size = Vector2(210, 0)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_info)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	body.add_child(right)
	_parts_caption = UI.caption("Parts")
	right.add_child(_parts_caption)
	_parts_box = VBoxContainer.new()
	_parts_box.add_theme_constant_override("separation", 4)
	right.add_child(_parts_box)

	v.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 10)
	_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_actions)
	var close := UI.make_button("CLOSE  [Esc]", Callable(self, "close"))
	close.custom_minimum_size = Vector2(130, 40)
	foot.add_child(close)
	visible = false


func open(m: String, node: Node3D) -> void:
	machine = m
	anchor = node
	_build()
	_refresh()
	visible = true


func close() -> void:
	visible = false
	machine = ""


# ---------------------------------------------------------------- build

func _clear(c: Node) -> void:
	for ch in c.get_children():
		ch.queue_free()


func _gauge(key: String, title: String, unit: String, color: Color) -> void:
	var g := TankGauge.new()
	g.title = title
	g.unit = unit
	g.fill_color = color
	_gauges.add_child(g)
	_gauge_nodes[key] = g


func _action(key: String, text: String, cb: Callable) -> void:
	var b := UI.make_button(text, cb)
	b.custom_minimum_size = Vector2(150, 40)
	_actions.add_child(b)
	_action_buttons[key] = b


func _build() -> void:
	_clear(_gauges)
	_clear(_parts_box)
	_clear(_actions)
	_gauge_nodes.clear()
	_rows.clear()
	_action_buttons.clear()

	if machine == "breakers":
		_title.text = "BREAKER PANEL"
		_desc.text = "Choose which circuits stay powered. On battery, every circuit you leave on drains the charge."
		_gauge("battery", "Battery", "%", UI.GREEN)
		_parts_caption.text = "CIRCUITS"
		for c in MDB.CIRCUIT_ORDER:
			_circuit_row(c)
		return

	_parts_caption.text = "PARTS"
	var def: Dictionary = MDB.MACHINES[machine]
	_title.text = String(def["name"]).to_upper()
	_desc.text = def["desc"]
	match machine:
		"generator":
			_gauge("fuel", "Fuel", "L", Color(0.85, 0.62, 0.22))
			_gauge("battery", "Battery", "%", UI.GREEN)
			_action("toggle", "", Callable(Game, "toggle_generator"))
			_action("refuel", "", Callable(self, "_timed").bind("Pouring fuel", 2.5, Callable(Game, "refuel")))
		"water":
			_gauge("water", "Water", "L", Color(0.35, 0.65, 0.95))
			_action("fill", "", Callable(self, "_timed").bind("Filling the tank", 2.0, Callable(Game, "fill_water_tank")))
			_action("drink", "DRINK", Callable(self, "_timed").bind("Drinking", 1.5, Callable(Game, "drink_from_tank")))
			_action("breaker", "", Callable(Game, "toggle_breaker").bind("water"))
		"air":
			_gauge("co2", "CO2", "%", Color(0.55, 0.60, 0.55))
			_action("breaker", "", Callable(Game, "toggle_breaker").bind("air"))
		"battery":
			_gauge("battery", "Charge", "%", UI.GREEN)
	for pid in def["parts"]:
		_part_row(pid)


func _part_row(pid: String) -> void:
	var pdef: Dictionary = MDB.MACHINES[machine]["parts"][pid]
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UI.row_style(_rows.size() % 2 == 0))
	_parts_box.add_child(row)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	row.add_child(hb)

	var names := VBoxContainer.new()
	names.custom_minimum_size = Vector2(150, 0)
	names.add_theme_constant_override("separation", 0)
	hb.add_child(names)
	names.add_child(UI.label(String(pdef["name"]), 15))
	var need := UI.label("", 12, UI.DIM)
	names.add_child(need)

	var bars := VBoxContainer.new()
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(bars)
	var bar := UI.bar(UI.GREEN, 14)
	bars.add_child(bar)
	var eta := UI.label("", 12, UI.DIM)
	bars.add_child(eta)

	var pct := UI.label("", 18, UI.TEXT, true)
	pct.custom_minimum_size = Vector2(62, 0)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hb.add_child(pct)

	var btn := UI.small_button("REPLACE", Callable(self, "_replace").bind(pid), 96)
	btn.custom_minimum_size.y = 34
	hb.add_child(btn)
	_rows[pid] = {"bar": bar, "pct": pct, "eta": eta, "need": need, "btn": btn}


func _circuit_row(c: String) -> void:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UI.row_style(_rows.size() % 2 == 0))
	_parts_box.add_child(row)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	row.add_child(hb)
	var name_l := UI.label(String(MDB.CIRCUITS[c]["name"]), 16)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_l)
	var load_l := UI.label("draws %d %%/h on battery" % int(float(MDB.CIRCUITS[c]["load"]) * 3.0), 12, UI.DIM)
	hb.add_child(load_l)
	var btn := UI.small_button("", Callable(Game, "toggle_breaker").bind(c), 90)
	btn.custom_minimum_size.y = 34
	hb.add_child(btn)
	_rows[c] = {"btn": btn}


# ---------------------------------------------------------------- live refresh

func _process(_delta: float) -> void:
	if not visible:
		return
	if anchor != null and is_instance_valid(anchor) and anchor.global_position.distance_to(main.player.global_position) > 4.0:
		close()
		return
	_refresh()


static func _cond_color(c: float) -> Color:
	# Continuous green -> yellow -> red
	if c >= 50.0:
		return UI.YELLOW.lerp(UI.GREEN, (c - 50.0) / 50.0)
	return UI.RED.lerp(UI.YELLOW, c / 50.0)


func _set_gauge(key: String, v: float, max_v: float) -> void:
	if _gauge_nodes.has(key):
		_gauge_nodes[key].set_level(v, max_v)


func _refresh() -> void:
	if machine == "":
		return
	var cap_on := Game.battery_capacity()
	_set_gauge("battery", Game.battery, 100.0)
	if machine == "breakers":
		var st := "GENERATOR" if Game.gen_running else ("BATTERY" if Game.power_on else "NO POWER")
		UI.set_chip(_chip, "ON " + st if Game.power_on else st, UI.GREEN if Game.gen_running else (UI.YELLOW if Game.power_on else UI.RED))
		var drain := Game.circuit_load()
		_info.text = "Load on battery: %d %%/h\n%s" % [int(drain), ("~%.0f h of charge left" % (Game.battery / drain)) if drain > 0.0 and not Game.gen_running else ("Generator is carrying the load." if Game.gen_running else "Nothing switched on.")]
		for c in MDB.CIRCUIT_ORDER:
			var on: bool = Game.breakers[c]
			var b: Button = _rows[c]["btn"]
			b.text = "ON" if on else "OFF"
			b.add_theme_color_override("font_color", UI.GREEN if on else UI.RED)
		return

	var status := Game.machine_status(machine)
	var good := status == "RUNNING" or status == "CHARGING"
	UI.set_chip(_chip, status, UI.GREEN if good else (UI.YELLOW if status in ["STOPPED", "DISCHARGING", "BREAKER OFF"] else UI.RED))

	match machine:
		"generator":
			_set_gauge("fuel", Game.fuel, Game.FUEL_TANK_MAX)
			_info.text = "Burns %.2f L/h%s\n~%.0f h of fuel" % [Game.fuel_use_per_hour(),
				"  (clogged filter!)" if Game.part("generator", "fuel_filter") < 50.0 else "", Game.fuel / Game.fuel_use_per_hour()]
			if Game.part("generator", "bearing") < 25.0:
				_info.text += "\nBearing is screaming: loud, and wears the other parts faster."
			_action_buttons["toggle"].text = "STOP ENGINE" if Game.gen_enabled else "START ENGINE"
			var cans := Game.count_in(Game.inventory, "fuel_can")
			_action_buttons["refuel"].text = "REFUEL  (%d can%s)" % [cans, "" if cans == 1 else "s"]
			_action_buttons["refuel"].disabled = cans == 0 or Game.fuel + 5.0 > Game.FUEL_TANK_MAX + 0.01
		"water":
			_set_gauge("water", Game.water, Game.WATER_TANK_MAX)
			_info.text = "%s\nPump: %s" % ["PURIFIED" if Game.water_safe() else "UNPURIFIED — membrane dead", "powered" if Game.circuit_on("water") else "no power"]
			var litres := 0.0
			for it in Game.inventory:
				if Game.info(it).has("litres"):
					litres += float(Game.info(it)["litres"])
			_action_buttons["fill"].text = "FILL TANK  (+%.0f L)" % litres
			_action_buttons["fill"].disabled = litres <= 0.0
			_action_buttons["drink"].disabled = not Game.machine_working("water") or Game.water < 0.5
			_action_buttons["breaker"].text = "BREAKER: " + ("ON" if Game.breakers["water"] else "OFF")
		"air":
			_set_gauge("co2", Game.co2, 100.0)
			var g = _gauge_nodes["co2"]
			g.warn_below = -1.0
			g.fill_color = UI.RED if Game.co2 > 40.0 else Color(0.55, 0.60, 0.55)
			_info.text = "CO2 %d %%%s" % [int(Game.co2), "\nAbove 60 % you can't sleep and start to suffocate." if Game.co2 > 40.0 else "\nAir is clean."]
			_action_buttons["breaker"].text = "BREAKER: " + ("ON" if Game.breakers["air"] else "OFF")
		"battery":
			var drain := Game.circuit_load()
			_info.text = "Cells hold at most %d %%.\n%s" % [int(cap_on),
				"Charging from the generator." if Game.gen_running else ("Draining %d %%/h → ~%.0f h left" % [int(drain), Game.battery / drain] if drain > 0.0 else "No load.")]

	var def: Dictionary = MDB.MACHINES[machine]
	for pid in _rows:
		var pdef: Dictionary = def["parts"][pid]
		var c := Game.part(machine, pid)
		var r: Dictionary = _rows[pid]
		var bar: ProgressBar = r["bar"]
		bar.value = c
		UI.set_bar_color(bar, _cond_color(c))
		(r["pct"] as Label).text = "%d%%" % int(round(c))
		(r["pct"] as Label).add_theme_color_override("font_color", _cond_color(c))
		var wear := float(pdef["wear"])
		if c <= 0.0:
			(r["eta"] as Label).text = "FAILED — machine stopped"
		elif pdef.get("per", "hour") == "litre":
			(r["eta"] as Label).text = "~%.0f L of water left" % (c / wear)
		else:
			(r["eta"] as Label).text = "~%.0f h of running left" % (c / wear)
		var item_id: String = pdef["item"]
		var sp: Array = Game.spares_for(machine, pid)
		var have: int = sp[0] + sp[1]
		var txt := "spare: %s  ×%d" % [String(DB.ITEMS[item_id]["name"]).to_lower(), sp[0]]
		if pdef.has("alt"):
			txt += "  ·  improvised ×%d" % sp[1]
		(r["need"] as Label).text = txt
		(r["need"] as Label).add_theme_color_override("font_color", UI.GREEN if sp[0] > 0 else (UI.YELLOW if sp[1] > 0 else UI.DIM))
		var btn: Button = r["btn"]
		btn.disabled = have == 0 or c >= 99.5
		btn.text = "REPLACE" if sp[0] > 0 or sp[1] == 0 else "FIT IMPROV."


func _replace(pid: String) -> void:
	var pname := String(MDB.MACHINES[machine]["parts"][pid]["name"]).to_lower()
	main.player.start_action("Replacing the %s" % pname, Game.repair_time(machine), Callable(Game, "replace_part").bind(machine, pid))


func _timed(label: String, seconds: float, done: Callable) -> void:
	main.player.start_action(label, seconds, done)
