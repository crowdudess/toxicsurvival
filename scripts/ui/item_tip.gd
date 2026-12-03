extends PanelContainer
## Hover tooltip for items (inventory, containers, trader). Lists the item's stats and compares
## them with what you use in the same slot: the weapon in hand (or the one you carry for that
## slot), or the mask/outfit you're wearing. Green = better, red = worse, yellow = the same.

const UI = preload("res://scripts/ui/ui_util.gd")
const DB = preload("res://scripts/item_db.gd")

const SAME := Color(0.97, 0.85, 0.35)
const BETTER := Color(0.50, 0.95, 0.55)
const WORSE := Color(1.0, 0.36, 0.30)
const PLAIN := Color(0.88, 0.87, 0.80)

var _entries: Array = []             # [Control, item dict]
var _cur = null
var _box: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UI.box(Color(0.07, 0.08, 0.07, 0.97), Color(0.98, 0.74, 0.25, 0.6), 1, 3, 10))
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	visible = false
	z_index = 100


## Rows register themselves when they're built; freed rows drop out automatically.
func track(c: Control, item: Dictionary) -> void:
	_entries.append([c, item])


func _process(_delta: float) -> void:
	var mp := get_viewport().get_mouse_position()
	var hit = null
	var keep: Array = []
	for e in _entries:
		if not is_instance_valid(e[0]) or e[0].is_queued_for_deletion():
			continue
		keep.append(e)
		if e[0].is_visible_in_tree() and e[0].get_global_rect().has_point(mp):
			hit = e
	_entries = keep
	if hit == null:
		visible = false
		_cur = null
		return
	if _cur == null or not is_same(_cur[1], hit[1]) or _cur[0] != hit[0]:
		_cur = hit
		_build(hit[1])
	visible = true
	reset_size()
	var vp := get_viewport().get_visible_rect().size
	var pos := mp + Vector2(18, 14)
	if pos.x + size.x > vp.x - 8:
		pos.x = mp.x - size.x - 18
	if pos.y + size.y > vp.y - 8:
		pos.y = vp.y - size.y - 8
	global_position = pos


func _build(item: Dictionary) -> void:
	for c in _box.get_children():
		c.queue_free()
	var info: Dictionary = DB.ITEMS[item["id"]]
	_box.add_child(UI.label(String(info["name"]), 16, UI.AMBER))
	var other := compare_target(item)
	var note := ""
	if not other.is_empty():
		note = "vs %s" % String(DB.ITEMS[other["id"]]["name"])
	elif _in_use(item):
		note = "in use"
	if note != "":
		_box.add_child(UI.label(note, 12, Color(0.65, 0.68, 0.62)))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	_box.add_child(grid)
	var theirs := {}
	if not other.is_empty():
		for s in stats(other):
			theirs[s[0]] = s
	for s in stats(item):
		var col := PLAIN
		var delta := ""
		if theirs.has(s[0]) and s[3] != 0:
			var a: float = s[1]
			var b: float = theirs[s[0]][1]
			if absf(a - b) < 0.0001:
				col = SAME
				delta = "="
			else:
				var better: bool = (a > b) == (s[3] > 0)
				col = BETTER if better else WORSE
				delta = ("▲ " if a > b else "▼ ") + _fmt(absf(a - b), s[2])
		grid.add_child(UI.label(s[0], 13, Color(0.72, 0.75, 0.70)))
		grid.add_child(UI.label(_fmt(s[1], s[2]), 13, col, true))
		grid.add_child(UI.label(delta, 12, col, true))
	var state := Game.contam_label(float(item.get("contam", 0.0)))
	if state != "clean":
		_box.add_child(UI.label("Contaminated (%s) — decon before use" % state, 12, WORSE))
	var hint := _hint(item)
	if hint != "":
		var h := UI.label(hint, 12, Color(0.65, 0.68, 0.62))
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size = Vector2(260, 0)
		_box.add_child(h)


static func _fmt(v: float, f: String) -> String:
	match f:
		"%":
			return "%d %%" % int(round(v * 100.0))
		"kg":
			return "%.1f kg" % v
		"s":
			return "%.2f s" % v
		"m":
			return "%.1f m" % v
		"deg":
			return "%.1f°" % v
		"x":
			return "×%.1f" % v
		"/s":
			return "%.1f /s" % v
	return str(int(round(v)))


## What `item` is compared against: the weapon in use for its slot, or the gear you're wearing.
static func compare_target(item: Dictionary) -> Dictionary:
	var id := String(item["id"])
	var info: Dictionary = DB.ITEMS[id]
	var kind := String(info["kind"])
	if kind == "wear":
		var w: Dictionary = Game.worn_item(String(info["slot"]))
		if w.is_empty() or is_same(w, item):
			return {}
		return w
	if kind == "melee" or kind == "gun":
		var slot := String(info.get("slot", ""))
		if Game.weapon_ready() and Game.equipped != id and String(DB.ITEMS[Game.equipped].get("slot", "")) == slot:
			return Game.make_item(Game.equipped)
		if Game.weapon_ready() and Game.equipped == id:
			return {}
		for it in Game.inventory:
			if it["id"] != id and String(DB.ITEMS[it["id"]].get("slot", "")) == slot:
				return it
	if kind == "mask_filter":
		for it in Game.inventory:
			if it["id"] != id and String(DB.ITEMS[it["id"]]["kind"]) == "mask_filter":
				return it
	return {}


static func _in_use(item: Dictionary) -> bool:
	var info: Dictionary = DB.ITEMS[item["id"]]
	if String(info["kind"]) == "wear":
		return is_same(Game.worn_item(String(info["slot"])), item)
	return Game.weapon_ready() and Game.equipped == item["id"]


## [label, value, format, direction]: direction +1 = higher is better, -1 = lower, 0 = no judgement.
static func stats(item: Dictionary) -> Array:
	var d: Dictionary = DB.ITEMS[item["id"]]
	var out: Array = []
	match String(d["kind"]):
		"melee":
			out.append(["Damage", float(d["damage"]), "", 1])
			out.append(["Swing time", float(d["cooldown"]), "s", -1])
			out.append(["Reach", float(d["range"]), "m", 1])
			out.append(["Knockdown", float(d.get("knock", 0.2)), "%", 1])
			out.append(["Targets per swing", float(d.get("hits", 1)), "", 1])
			out.append(["Stamina per swing", float(d.get("stamina", 7.0)), "", -1])
			out.append(["Noise", float(d["noise"]), "m", -1])
		"gun":
			var pellets := int(d.get("pellets", 1))
			out.append(["Damage per shot", float(d["damage"]) * pellets, "", 1])
			if pellets > 1:
				out.append(["Pellets", float(pellets), "", 0])
			out.append(["Range", float(d["range"]), "m", 1])
			out.append(["Spread (aimed)", float(d.get("spread", 1.0)), "deg", -1])
			out.append(["Fire rate", 1.0 / float(d["cooldown"]), "/s", 1])
			out.append(["Time to aim", float(d.get("aim", 0.6)), "s", -1])
			out.append(["Recoil", float(d.get("recoil", 0.3)), "%", -1])
			out.append(["Magazine", float(d["mag"]), "", 1])
			out.append(["Reload", float(d["reload"]), "s", -1])
			out.append(["Butt-stroke", float(d.get("bash", 0.0)), "", 1])
			out.append(["Noise", float(d["noise"]), "m", -1])
		"wear":
			out.append(["Condition", float(item.get("cond", 100.0)) / 100.0, "%", 1])
			out.append(["Toughness", float(d.get("tough", 1.0)), "x", 1])
			if String(d["slot"]) == "mask":
				out.append(["Leak", _mask_leak_of(item), "%", -1])
			else:
				var seal := clampf(float(d.get("seal", 0.0)) * float(item.get("cond", 100.0)) / 100.0 - int(item.get("holes", 0)) * 0.08, 0.0, 1.0)
				out.append(["Fallout seal", seal, "%", 1])
				out.append(["Stops claws", float(d.get("armor", 0.0)) * float(item.get("cond", 100.0)) / 100.0, "%", 1])
				out.append(["Holes", float(item.get("holes", 0)), "", -1])
		"mask_filter":
			out.append(["Filter life", float(d.get("life", 1.0)), "x", 1])
	out.append(["Weight", float(d["weight"]), "kg", -1])
	out.append(["Trade value", float(d.get("value", 0)), "", 0])
	return out


static func _mask_leak_of(item: Dictionary) -> float:
	var c := float(item.get("cond", 100.0))
	if c <= 0.0:
		return 1.0
	if c >= 70.0:
		return 0.0
	return clampf((70.0 - c) / 70.0 * 0.85, 0.0, 0.85)


static func _hint(item: Dictionary) -> String:
	var d: Dictionary = DB.ITEMS[item["id"]]
	match String(d["kind"]):
		"gun":
			return "Ammo: %s.%s" % [String(DB.ITEMS[d["ammo"]]["name"]), " Full auto." if d.get("auto", false) else ""]
		"ammo":
			for k in DB.ITEMS:
				if String(DB.ITEMS[k].get("ammo", "")) == item["id"]:
					return "Fits: %s." % String(DB.ITEMS[k]["name"])
		"wear":
			if String(d["slot"]) == "mask":
				return "Leaks below 70 % condition. Destroyed at 0 %."
			return "Holes and wear let fallout reach your skin."
	return ""
