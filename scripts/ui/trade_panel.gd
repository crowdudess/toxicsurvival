extends PanelContainer
## Barter with a trader. Selling adds credit (half value, less for contaminated goods);
## buying spends it (full value). Credit stays with that trader. Updates live.

const UI = preload("res://scripts/ui/ui_util.gd")
const DB = preload("res://scripts/item_db.gd")

var main
var trader = null

var _title: Label
var _credit: Label
var _mine: VBoxContainer
var _theirs: VBoxContainer
var _dirty := true


func _ready() -> void:
	UI.place(self, 0.5, 0.5, 0.5, 0.5, -480, -290, 480, 290)
	add_theme_stylebox_override("panel", UI.panel_style())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_title = UI.label("", 24, UI.AMBER)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title)
	_credit = UI.label("", 20, UI.GREEN, true)
	head.add_child(_credit)
	var hint := UI.label("He pays half value for what you sell, less for contaminated goods. Credit stays with him.", 13, UI.DIM)
	v.add_child(hint)
	v.add_child(HSeparator.new())
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	v.add_child(cols)
	_mine = _column(cols, "YOUR ITEMS — SELL")
	_theirs = _column(cols, "HIS STOCK — BUY")
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(foot)
	var close := UI.make_button("DONE  [Esc]", Callable(self, "close"))
	close.custom_minimum_size = Vector2(140, 40)
	foot.add_child(close)
	visible = false
	Game.inventory_changed.connect(func(): _dirty = true)


func _column(parent: Node, title: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	col.add_child(UI.caption(title))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	return list


func open(t) -> void:
	trader = t
	_dirty = true
	visible = true


func close() -> void:
	visible = false
	trader = null


func _process(_delta: float) -> void:
	if not visible:
		return
	if trader == null or not is_instance_valid(trader) or trader.hostile or trader.dead \
			or trader.global_position.distance_to(main.player.global_position) > 4.0:
		close()
		return
	if _dirty:
		_dirty = false
		_rebuild()


func sell_price(item: Dictionary) -> int:
	return maxi(1, int(Game.item_value(item) * trader.buy_rate()))


func buy_price(item: Dictionary) -> int:
	return Game.item_value(item)


func _rebuild() -> void:
	for l in [_mine, _theirs]:
		for ch in l.get_children():
			ch.queue_free()
	_title.text = "TRADER %s" % String(trader.display_name()).to_upper()
	_credit.text = "CREDIT  %d" % trader.credit
	var i := 0
	for it in Game.inventory:
		if Game.equipped == it["id"] and Game.count_in(Game.inventory, it["id"]) == 1:
			continue                                   # don't sell the weapon in your hand by accident
		_row(_mine, it, "SELL +%d" % sell_price(it), Callable(self, "_sell").bind(it), i % 2 == 0, true)
		i += 1
	if i == 0:
		_mine.add_child(UI.label("(nothing to sell)", 14, UI.DIM))
	i = 0
	for it in trader.stock:
		var price := buy_price(it)
		_row(_theirs, it, "BUY  %d" % price, Callable(self, "_buy").bind(it), i % 2 == 0, trader.credit >= price)
		i += 1
	if i == 0:
		_theirs.add_child(UI.label("(sold out until tomorrow)", 14, UI.DIM))


func _row(list: VBoxContainer, item: Dictionary, btn_text: String, cb: Callable, alt: bool, enabled: bool) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.row_style(alt))
	list.add_child(p)
	if main and main.hud and main.hud.tip:
		main.hud.tip.track(p, item)
	var hb := HBoxContainer.new()
	p.add_child(hb)
	var c := float(item["contam"])
	var name_text := Game.item_name(item)
	if c >= Game.CLEAN_THRESHOLD:
		name_text += "  (%s)" % Game.contam_label(c)
	var l := UI.label(name_text, 14, UI.TEXT if c < Game.CLEAN_THRESHOLD else UI.YELLOW)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	hb.add_child(l)
	var b := UI.small_button(btn_text, cb, 92)
	b.disabled = not enabled
	hb.add_child(b)


func _sell(item: Dictionary) -> void:
	var i := Game.index_of_same(Game.inventory, item)
	if i < 0:
		return
	trader.credit += sell_price(item)
	Game.inventory.remove_at(i)
	item["contam"] = 0.0                               # he cleans what he buys
	trader.stock.append(item)
	Sfx.play("pickup", null, -6.0)
	Game.inventory_changed.emit()


func _buy(item: Dictionary) -> void:
	var price := buy_price(item)
	var i := Game.index_of_same(trader.stock, item)
	if i < 0 or trader.credit < price:
		return
	trader.credit -= price
	trader.stock.remove_at(i)
	Game.inventory.append(item)
	Sfx.play("pickup", null, -6.0)
	Game.inventory_changed.emit()
