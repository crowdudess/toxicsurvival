extends PanelContainer
## Area map (M). Zones, roads, buildings, radiation zones (with the wind's plume), your bunker,
## the raider camp once found, the trader where the radio last placed him, and you.

const UI = preload("res://scripts/ui/ui_util.gd")
const WB = preload("res://scripts/world_builder.gd")

var main
var _view: Control
var _legend: Label


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -400, -425, 400, 425)
	add_theme_stylebox_override("panel", UI.panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UI.label("AREA MAP", 22, UI.AMBER)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(UI.make_button("CLOSE  [M]", Callable(self, "hide")))
	_view = Control.new()
	_view.custom_minimum_size = Vector2(760, 700)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_map)
	v.add_child(_view)
	_legend = UI.label("", 12, UI.DIM)
	v.add_child(_legend)
	visible = false


func toggle() -> void:
	visible = not visible


func _process(_delta: float) -> void:
	if visible:
		_view.queue_redraw()
		_legend.text = "▲ you   ■ bunker   ◯ radiation (drifts with the wind)   %s" % ("✕ raider camp" if Game.camp_found else "raider camp: not found yet")


func _to_map(x: float, z: float) -> Vector2:
	var s := minf(_view.size.x, _view.size.y)
	var off := Vector2((_view.size.x - s) / 2.0, 0)
	return off + Vector2((x + WB.WORLD_HALF) / (WB.WORLD_HALF * 2.0) * s, (z + WB.WORLD_HALF) / (WB.WORLD_HALF * 2.0) * s)


func _rect(r: Rect2) -> Rect2:
	var a := _to_map(r.position.x, r.position.y)
	var b := _to_map(r.end.x, r.end.y)
	return Rect2(a, b - a)


func _draw_map() -> void:
	var font := _view.get_theme_default_font()
	var b: Variant = main.builder
	var full := _rect(Rect2(-WB.WORLD_HALF, -WB.WORLD_HALF, WB.WORLD_HALF * 2.0, WB.WORLD_HALF * 2.0))
	_view.draw_rect(full, Color(0.16, 0.16, 0.13))
	# Zones
	for z in b.map_zones:
		if z.get("hidden", false) and not Game.camp_found:
			continue
		var r := _rect(z["rect"])
		var c: Color = z["color"]
		_view.draw_rect(r, Color(c.r, c.g, c.b, 0.14))
		_view.draw_rect(r, Color(c.r, c.g, c.b, 0.6), false, 1.5)
		_view.draw_string(font, r.position + Vector2(4, 14), String(z["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c.lightened(0.3))
	# Roads
	for rd in b.map_roads:
		_view.draw_rect(_rect(rd), Color(0.34, 0.34, 0.32))
	# Radiation zones, displaced and stretched by the wind like the real plume
	var wv := Game.wind_vec()
	var px_per_m := _rect(Rect2(0, 0, 1, 1)).size.x
	for hz in Game.hazard_zones:
		var r0: float = hz["r"]
		var p: Vector3 = hz["pos"] + Vector3(wv.x, 0, wv.y) * Game.wind_strength * r0 * 0.6
		var rr := r0 * (1.0 + 0.4 * Game.wind_strength) * px_per_m
		var hot: bool = float(hz["rad"]) >= 25.0
		var col := Color(0.95, 0.35, 0.2) if hot else Color(0.75, 0.85, 0.25)
		_view.draw_circle(_to_map(p.x, p.z), rr, Color(col.r, col.g, col.b, 0.18))
		_view.draw_arc(_to_map(p.x, p.z), rr, 0, TAU, 32, Color(col.r, col.g, col.b, 0.6), 1.0)
	# Buildings
	for bd in b.map_buildings:
		_view.draw_rect(_rect(bd["rect"]), Color(0.55, 0.52, 0.46))
	# Bunker blockhouse
	var bh := Rect2(WB.BLOCKHOUSE_CENTRE.x - WB.BLOCKHOUSE_W / 2.0, WB.BLOCKHOUSE_CENTRE.z - WB.BLOCKHOUSE_D / 2.0, WB.BLOCKHOUSE_W, WB.BLOCKHOUSE_D)
	_view.draw_rect(_rect(bh), UI.AMBER)
	_view.draw_string(font, _rect(bh).position + Vector2(-6, -4), "BUNKER", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.AMBER)
	# Raider camp
	if Game.camp_found:
		var cp := _to_map(WB.RAIDER_CAMP.x, WB.RAIDER_CAMP.z)
		_view.draw_line(cp + Vector2(-7, -7), cp + Vector2(7, 7), UI.RED, 3.0)
		_view.draw_line(cp + Vector2(-7, 7), cp + Vector2(7, -7), UI.RED, 3.0)
	# Trader, where the radio last placed him
	if Game.trader_heard_at != "":
		for st in WB.TRADER_STOPS:
			if st["name"] == Game.trader_heard_at:
				var tp: Vector3 = st["pos"]
				var mp := _to_map(tp.x, tp.z)
				_view.draw_circle(mp, 6, UI.GREEN)
				_view.draw_string(font, mp + Vector2(9, 4), "trader (radio)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.GREEN)
	# You
	var pp: Vector3 = main.player.global_position if Game.zone == "surface" else WB.BLOCKHOUSE_CENTRE
	var c := _to_map(pp.x, pp.z)
	var fwd := Vector2(sin(main.player.rotation.y), cos(main.player.rotation.y))
	var side := Vector2(-fwd.y, fwd.x)
	_view.draw_colored_polygon(PackedVector2Array([c + fwd * 11, c - fwd * 7 + side * 7, c - fwd * 7 - side * 7]), Color(1, 1, 1))
	# Wind arrow (top right)
	var wc := full.position + Vector2(full.size.x - 46, 46)
	_view.draw_circle(wc, 30, Color(0, 0, 0, 0.4))
	_view.draw_line(wc - wv * 22, wc + wv * 22, UI.TEXT, 2.0)
	_view.draw_colored_polygon(PackedVector2Array([wc + wv * 26, wc + wv * 14 + Vector2(-wv.y, wv.x) * 7, wc + wv * 14 - Vector2(-wv.y, wv.x) * 7]), UI.TEXT)
	_view.draw_string(font, wc + Vector2(-34, 46), "WIND " + Game.wind_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.TEXT)
	_view.draw_string(font, full.position + Vector2(6, full.size.y - 8), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UI.DIM)
