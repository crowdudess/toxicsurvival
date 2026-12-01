extends Node
## Autoload "Game": all game state and the slow simulation (bunker machines, needs, dose).
## Scene nodes only read this state and call its functions — they never own game data.
## That keeps saving, debugging and balancing in one place (GDD §17.1).
## Tuning values here mirror docs/specs/expedition_loop.md — change both together.

signal message(text: String)
signal inventory_changed
signal died(reason: String)
signal decon_done

const DB = preload("res://scripts/item_db.gd")

# --- Time
const TIME_SCALE := 24.0            # game seconds per real second: 1 game day = 1 real hour

# --- Expedition / exposure
const CARRY_CAPACITY := 20.0        # kg (body + starter backpack)
const FILTER_LIFE_SEC := 600.0      # real seconds a standard filter lasts at dust 1.0 while walking
const OUTDOOR_DUST := 0.5           # open-air baseline (≈ 20 min per standard filter walking)
const INDOOR_DUST_FACTOR := 0.4     # inside a building the air is calmer...
const INDOOR_RAD_FACTOR := 0.6      # ...and the walls shield some radiation
const INHALED_FRACTION := 0.65      # share of surface dose that a working mask blocks
const BACKGROUND_RAD := 1.5         # mSv per game hour on the open surface
const RAW_AIR_DAMAGE := 0.03        # health per real second per dust point without a working mask

# --- Contamination
const CLEAN_THRESHOLD := 0.05
const HOT_THRESHOLD := 0.5
const WASH_WATER_PER_ITEM := 2.0    # litres
const SHOWER_WATER := 5.0           # litres

# --- Bunker
const FUEL_PER_HOUR := 0.4          # litres per game hour
const GEN_WEAR_PER_HOUR := 0.5      # condition % per game hour
const CARTRIDGE_HOURS := 72.0

# --- Flashlight
const BATTERY_LIFE_SEC := 900.0     # real seconds of light per battery pair (15 min)

# --- Saving
const SAVE_PATH := "user://savegame.json"
const SAVE_VERSION := 1
## Plain values written to / read from the save file as-is.
const SAVED_VARS := [
	"game_minutes", "zone", "health", "hunger", "thirst", "dose", "mask_filter", "filter_life",
	"filter_name", "player_dirty", "equipped", "pistol_mag", "flashlight_on", "flashlight_charge",
	"fuel", "gen_condition", "power_on", "air_cartridge_hours", "co2", "water", "food_stock",
	"bunker_contam", "world_seed",
]
const SAVED_ARRAYS := ["inventory", "locker", "chest", "quarantine"]

var game_minutes: float
var zone: String
var dead: bool

# Player
var health: float
var hunger: float                   # 100 = full
var thirst: float
var dose: float                     # lifetime mSv
var dose_rate: float                # current mSv per game hour
var mask_filter: float              # 0..1 of the filter currently in the mask
var filter_life: float              # life multiplier of the fitted filter type
var filter_name: String
var indoors: bool                   # set by main.gd every frame on the surface
var filter_drain_per_sec: float
var player_dirty: bool              # body/clothes carry fallout until showered
var inventory: Array
var equipped: String                # item id of the weapon in hand ("" = none)
var pistol_mag: int                 # rounds in the pistol
var flashlight_on: bool
var flashlight_charge: float        # 0..1 of the current batteries

# Bunker
var fuel: float
var gen_condition: float
var power_on: bool
var air_cartridge_hours: float
var co2: float
var water: float
var food_stock: int
var bunker_contam: float
var locker: Array
var chest: Array
var quarantine: Array

# World
var hazard_zones: Array             # {pos: Vector3, r: float, rad: float, dust: float}
var world_seed: int                 # same seed = same map, loot and scatter (used by saves)

# Session (not saved)
var booted := false                 # title screen shown once per launch
var pending_load: Dictionary = {}   # save data for main.gd to apply after the scene reloads

var _warned := {}
var _hurt_reason := ""


func _ready() -> void:
	_setup_input()
	reset()


func reset() -> void:
	game_minutes = 8.0 * 60.0
	zone = "bunker"
	dead = false
	health = 100.0
	hunger = 80.0
	thirst = 75.0
	dose = 0.0
	dose_rate = 0.0
	mask_filter = 1.0
	filter_life = 1.0
	filter_name = "Mask filter"
	indoors = false
	filter_drain_per_sec = 0.0
	player_dirty = false
	inventory = [make_item("crowbar"), make_item("pistol"), make_item("flashlight"), make_item("mask_filter"),
		make_item("ration"), make_item("water_bottle")]
	equipped = "crowbar"
	pistol_mag = 8
	flashlight_on = false
	flashlight_charge = 1.0
	world_seed = randi()
	fuel = 14.0
	gen_condition = 80.0
	power_on = true
	air_cartridge_hours = 30.0
	co2 = 0.0
	water = 50.0
	food_stock = 4
	bunker_contam = 0.0
	locker = [make_item("fuel_can"), make_item("mask_filter"), make_item("bandage")]
	chest = [make_item("ammo_box"), make_item("bandage"), make_item("bandage"), make_item("mask_filter"),
		make_item("battery"), make_item("battery"), make_item("cloth")]
	quarantine = []
	hazard_zones = []
	_warned = {}
	_hurt_reason = ""


func _setup_input() -> void:
	var keys := {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
		"interact": [KEY_E],
		"inventory": [KEY_I, KEY_TAB],
		"swap_filter": [KEY_F],
		"reload": [KEY_R],
		"equip_melee": [KEY_1],
		"equip_gun": [KEY_2],
		"use_bandage": [KEY_H],
		"flashlight": [KEY_L],
		"quicksave": [KEY_F5],
		"quickload": [KEY_F9],
		"quick_loot": [KEY_Q],
		"close_panel": [KEY_ESCAPE],
		"brightness_up": [KEY_BRACKETRIGHT],
		"brightness_down": [KEY_BRACKETLEFT],
		"toggle_filter": [KEY_F2],
	}
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mb)
		var sp := InputEventKey.new()
		sp.physical_keycode = KEY_SPACE
		InputMap.action_add_event("attack", sp)
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


# ---------------------------------------------------------------- items

func make_item(id: String, contam := 0.0) -> Dictionary:
	return {"id": id, "contam": clampf(contam, 0.0, 1.0)}

func info(item: Dictionary) -> Dictionary:
	return DB.ITEMS[item["id"]]

func item_name(item: Dictionary) -> String:
	return String(info(item)["name"])

func item_weight(item: Dictionary) -> float:
	return float(info(item)["weight"])

func is_porous(item: Dictionary) -> bool:
	return bool(info(item)["porous"])

func count_in(arr: Array, id: String) -> int:
	var n := 0
	for it in arr:
		if it["id"] == id:
			n += 1
	return n

func take_from(arr: Array, id: String) -> Dictionary:
	for i in arr.size():
		if arr[i]["id"] == id:
			var it: Dictionary = arr[i]
			arr.remove_at(i)
			return it
	return {}

func index_of_same(arr: Array, item: Dictionary) -> int:
	for i in arr.size():
		if is_same(arr[i], item):
			return i
	return -1

func move_item(item: Dictionary, from: Array, to: Array) -> void:
	var i := index_of_same(from, item)
	if i < 0:
		return
	from.remove_at(i)
	to.append(item)
	if is_same(to, inventory):
		Sfx.play("pickup", null, -6.0)
	inventory_changed.emit()

func carried_weight() -> float:
	var w := 0.0
	for it in inventory:
		w += item_weight(it)
	return w

func carried_contamination() -> float:
	var c := 0.0
	for it in inventory:
		c += float(it["contam"])
	return c

func encumbrance() -> String:
	var r := carried_weight() / CARRY_CAPACITY
	if r <= 0.5:
		return "Light"
	if r <= 1.0:
		return "Loaded"
	if r <= 1.3:
		return "Heavy"
	return "Overloaded"

func contam_label(c: float) -> String:
	if c < CLEAN_THRESHOLD:
		return "clean"
	if c < HOT_THRESHOLD:
		return "contaminated"
	return "HOT"

## The bunker's "shopping list": item ids that fix something currently running low.
func needed_ids() -> Array:
	var need: Array = []
	if fuel < 12.0:
		need.append("fuel_can")
	if air_cartridge_hours < 24.0:
		need.append("air_cartridge")
	if gen_condition < 50.0:
		need.append("spark_plug")
	if food_stock < 4:
		need.append("ration")
	if water < 30.0:
		need.append("water_bottle")
		need.append("water_jug")
	if spare_filters(inventory) + spare_filters(locker) < 2:
		need.append("mask_filter")
	return need


# ---------------------------------------------------------------- time & simulation

func say(text: String) -> void:
	message.emit(text)

func day() -> int:
	return int(game_minutes / 1440.0) + 1

func clock_text() -> String:
	var m := int(game_minutes) % 1440
	return "Day %d  %02d:%02d" % [day(), m / 60, m % 60]

func max_health() -> float:
	# Permanent radiation damage: lifetime dose above 250 mSv lowers max health (GDD §6.2).
	return 100.0 - clampf((dose - 250.0) / 20.0, 0.0, 50.0)

func advance(delta: float) -> void:
	if dead:
		return
	var hours := delta * TIME_SCALE / 3600.0
	game_minutes += hours * 60.0
	_simulate(hours)

func sleep(hours: float) -> void:
	if co2 > 60.0:
		say("The air is too stale to sleep. Fix the air filtration first.")
		return
	var steps := int(hours * 4.0)
	for i in steps:
		game_minutes += 15.0
		_simulate(0.25)
		if dead:
			return
	health = minf(health + 10.0, max_health())
	say("You slept %d hours." % int(hours))

func _simulate(h: float) -> void:
	# Generator
	if power_on:
		fuel = maxf(fuel - FUEL_PER_HOUR * h, 0.0)
		gen_condition = maxf(gen_condition - GEN_WEAR_PER_HOUR * h, 0.0)
		if fuel <= 0.0:
			power_on = false
			say("POWER LOST: the generator ran dry. Ventilation is down.")
		elif gen_condition <= 0.0:
			power_on = false
			say("POWER LOST: the generator seized. It needs a service (spark plug).")
	_warn("fuel_low", power_on and fuel < 4.0, "Generator fuel below 4 L.")
	_warn("gen_worn", gen_condition < 30.0, "The generator is running rough (condition below 30%).")

	# Air filtration -> CO2 (cascade: no power or no cartridge = stale air)
	if power_on and air_cartridge_hours > 0.0:
		air_cartridge_hours = maxf(air_cartridge_hours - h, 0.0)
		co2 = maxf(co2 - 25.0 * h, 0.0)
	else:
		co2 = minf(co2 + 5.0 * h, 100.0)
	_warn("cart_low", air_cartridge_hours < 12.0, "Air filter cartridge below 12 hours.")
	_warn("co2_high", co2 > 40.0, "CO2 is building up in the bunker. Headache.")

	# Contamination slowly settles / is filtered out; quarantined items decay
	bunker_contam = maxf(bunker_contam - (0.05 if power_on else 0.01) * h, 0.0)
	for it in quarantine:
		it["contam"] = float(it["contam"]) * exp(-0.03 * h)

	# Needs
	hunger = maxf(hunger - 2.5 * h, 0.0)
	thirst = maxf(thirst - 4.0 * h, 0.0)
	_warn("hungry", hunger < 20.0, "You're starving.")
	_warn("thirsty", thirst < 20.0, "You're badly dehydrated.")

	# Dose
	dose += dose_rate * h
	_warn("dose100", dose > 100.0, "Lifetime dose passed 100 mSv.")
	_warn("dose250", dose > 250.0, "Lifetime dose passed 250 mSv. Your body won't fully recover from this.")
	_warn("dose1000", dose > 1000.0, "Lifetime dose passed 1000 mSv. Radiation sickness.")

	# Health
	var dmg := 0.0
	if hunger <= 0.0:
		dmg += 3.0 * h
		_hurt_reason = "Starved."
	if thirst <= 0.0:
		dmg += 5.0 * h
		_hurt_reason = "Died of thirst."
	if zone == "bunker" and co2 > 60.0:
		dmg += (co2 - 60.0) * 0.1 * h
		_hurt_reason = "Suffocated in a bunker with dead air."
	if dose > 1000.0:
		dmg += (dose - 1000.0) / 250.0 * h
		_hurt_reason = "Acute radiation sickness."
	if dmg > 0.0:
		health -= dmg
	elif hunger > 30.0 and thirst > 30.0:
		health = minf(health + 1.0 * h, max_health())
	health = minf(health, max_health())
	_check_death()

func _warn(key: String, cond: bool, text: String) -> void:
	if cond and not _warned.get(key, false):
		say(text)
	_warned[key] = cond

func is_night() -> bool:
	var h := int(game_minutes / 60.0) % 24
	return h >= 20 or h < 6

func damage(amount: float, reason: String) -> void:
	if dead:
		return
	health -= amount
	_hurt_reason = reason
	_check_death()


# ---------------------------------------------------------------- weapons & first aid

func equip(id: String) -> void:
	if count_in(inventory, id) == 0:
		say("You aren't carrying a %s." % String(DB.ITEMS[id]["name"]).to_lower())
		return
	equipped = id
	say("%s in hand." % String(DB.ITEMS[id]["name"]))
	inventory_changed.emit()

## Inventory "Equip" button: equips, or holsters if already in hand.
func toggle_equip(id: String) -> void:
	if equipped == id:
		equipped = ""
		say("Weapon put away.")
		inventory_changed.emit()
	else:
		equip(id)

## Eat / drink / use a specific carried item in the field. Contaminated food and water cost dose.
func consume_item(item: Dictionary) -> void:
	var i := index_of_same(inventory, item)
	if i < 0:
		return
	var kind := String(info(item)["kind"])
	var c := float(item["contam"])
	match kind:
		"food":
			hunger = minf(hunger + 35.0, 100.0)
			say("You eat the %s." % item_name(item).to_lower())
		"water":
			thirst = minf(thirst + 35.0, 100.0)
			say("You drink.")
		"med":
			health = minf(health + 20.0, max_health())
			say("Wound dressed. +20 health.")
		_:
			return
	if c >= CLEAN_THRESHOLD and (kind == "food" or kind == "water"):
		var extra := c * 40.0
		dose += extra
		say("It tastes of metal. +%.0f mSv swallowed." % extra)
	inventory.remove_at(i)
	inventory_changed.emit()

func weapon_ready() -> bool:
	if equipped != "" and count_in(inventory, equipped) == 0:
		equipped = ""
	return equipped != ""

func weapon_text() -> String:
	if not weapon_ready():
		return "Weapon: none  [1 crowbar · 2 pistol]"
	if equipped == "pistol":
		return "Weapon: Pistol %d/8  (+%d mag)  [R reload]" % [pistol_mag, count_in(inventory, "ammo_box")]
	return "Weapon: %s" % String(DB.ITEMS[equipped]["name"])

func reload_pistol() -> void:
	if take_from(inventory, "ammo_box").is_empty():
		say("No magazines left.")
		return
	pistol_mag = 8
	Sfx.play("reload")
	say("Reloaded. 8 rounds.")
	inventory_changed.emit()

func use_bandage() -> void:
	if take_from(inventory, "bandage").is_empty():
		say("No bandages.")
		return
	health = minf(health + 20.0, max_health())
	say("Wound dressed. +20 health.")
	inventory_changed.emit()

# ---------------------------------------------------------------- flashlight

func has_flashlight() -> bool:
	return count_in(inventory, "flashlight") > 0

func flashlight_lit() -> bool:
	return flashlight_on and flashlight_charge > 0.0 and has_flashlight()

func toggle_flashlight() -> void:
	if not has_flashlight():
		say("You aren't carrying a flashlight.")
		return
	if flashlight_charge <= 0.0:
		say("The flashlight is dead. Load batteries (inventory, or L again with spares).")
		return
	flashlight_on = not flashlight_on
	Sfx.play("click")
	say("Flashlight on." if flashlight_on else "Flashlight off.")

func drain_flashlight(delta: float) -> void:
	if not flashlight_lit():
		return
	var before := flashlight_charge
	flashlight_charge = maxf(flashlight_charge - delta / BATTERY_LIFE_SEC, 0.0)
	_warn("torch_low", flashlight_charge < 0.15, "Flashlight is dimming. Batteries almost flat.")
	if before > 0.0 and flashlight_charge <= 0.0:
		flashlight_on = false
		say("The flashlight dies.")

func replace_battery(item: Dictionary = {}) -> void:
	if item.is_empty() or index_of_same(inventory, item) < 0:
		item = take_from(inventory, "battery")
	else:
		inventory.remove_at(index_of_same(inventory, item))
	if item.is_empty():
		say("No batteries.")
		return
	flashlight_charge = 1.0
	Sfx.play("reload", null, -4.0)
	say("Fresh batteries in the flashlight.")
	inventory_changed.emit()


# ---------------------------------------------------------------- saving

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

## `world` comes from main.gd (player position, containers, ghouls, piles, door).
func save_game(world: Dictionary) -> bool:
	if dead:
		return false
	var data := {"version": SAVE_VERSION, "state": {}, "world": world}
	for v in SAVED_VARS:
		data["state"][v] = get(v)
	for a in SAVED_ARRAYS:
		data["state"][a] = get(a)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		say("Could not save the game.")
		return false
	f.store_string(JSON.stringify(data))
	return true

func read_save() -> Dictionary:
	if not has_save():
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or int(parsed.get("version", 0)) != SAVE_VERSION:
		return {}
	return parsed

## Applies saved player/bunker state. Called by main.gd BEFORE the world is built,
## so containers bind to the restored arrays and the world uses the saved seed.
func apply_state(data: Dictionary) -> void:
	var st: Dictionary = data["state"]
	for v in SAVED_VARS:
		if st.has(v):
			set(v, st[v])
	pistol_mag = int(pistol_mag)
	food_stock = int(food_stock)
	world_seed = int(world_seed)
	for a in SAVED_ARRAYS:
		var arr: Array = []
		for it in st.get(a, []):
			arr.append(make_item(String(it["id"]), float(it["contam"])))
		set(a, arr)

func _check_death() -> void:
	if health <= 0.0 and not dead:
		health = 0.0
		dead = true
		delete_save()                      # permadeath: a death ends the run
		died.emit(_hurt_reason if _hurt_reason != "" else "You died.")


# ---------------------------------------------------------------- exposure (called every frame by main)

func surface_conditions(pos: Vector3) -> Vector2:
	## Returns Vector2(rad mSv/h, dust multiplier) at a surface position.
	var rad := BACKGROUND_RAD
	var dust := OUTDOOR_DUST
	for z in hazard_zones:
		var zp: Vector3 = z["pos"]
		var r: float = z["r"]
		var d := Vector2(pos.x - zp.x, pos.z - zp.z).length()
		if d < r:
			var f := 1.0 - d / r
			f = f * f * (3.0 - 2.0 * f)
			rad += float(z["rad"]) * f
			dust += float(z["dust"]) * f
	return Vector2(rad, dust)

func surface_tick(delta: float, rad: float, dust: float, exertion: float, mask_open: bool) -> void:
	player_dirty = true
	var protected := mask_filter > 0.0 and not mask_open
	filter_drain_per_sec = 0.0
	if protected:
		filter_drain_per_sec = dust * exertion / (FILTER_LIFE_SEC * filter_life)
		mask_filter = maxf(mask_filter - filter_drain_per_sec * delta, 0.0)
	_warn("filter25", mask_filter <= 0.25, "Mask filter at 25%. Think about turning back.")
	_warn("filter0", mask_filter <= 0.0, "FILTER SPENT. You're breathing raw fallout. Swap filters (F) or get below.")

	dose_rate = rad * ((1.0 - INHALED_FRACTION) if protected else 1.0) + carried_contamination() * 0.5

	# Carried items pick up fallout; porous ones three times faster.
	var pick := rad / 40.0 * delta * 0.01
	for it in inventory:
		var m := 3.0 if is_porous(it) else 1.0
		it["contam"] = minf(float(it["contam"]) + pick * m, 1.0)

	if not protected:
		health -= dust * RAW_AIR_DAMAGE * delta
		_hurt_reason = "Choked on fallout dust."
		_check_death()

func bunker_tick(delta: float, in_clean_area: bool) -> void:
	filter_drain_per_sec = 0.0
	var carried := carried_contamination()
	if in_clean_area:
		var leak := carried * 0.004 + (0.01 if player_dirty else 0.0)
		bunker_contam = minf(bunker_contam + leak * delta, 5.0)
		_warn("dirty_inside", leak > 0.0005, "You're tracking fallout into the living area. Use the decon station in the airlock.")
	dose_rate = bunker_contam * 3.0 + carried * 0.5


# ---------------------------------------------------------------- bunker actions

func spare_filters(arr: Array) -> int:
	var n := 0
	for it in arr:
		if String(info(it)["kind"]) == "mask_filter":
			n += 1
	return n

## Best (longest-lasting) spare filter carried, or {}.
func best_spare_filter() -> Dictionary:
	var best: Dictionary = {}
	for it in inventory:
		if String(info(it)["kind"]) == "mask_filter":
			if best.is_empty() or float(info(it)["life"]) > float(info(best)["life"]):
				best = it
	return best

## Fits `item` (or the best spare if empty). The old filter is thrown away.
func swap_filter(item: Dictionary = {}) -> void:
	if item.is_empty() or index_of_same(inventory, item) < 0:
		item = best_spare_filter()
	if item.is_empty():
		say("No spare mask filter.")
		return
	inventory.remove_at(index_of_same(inventory, item))
	mask_filter = 1.0
	Sfx.play("click")
	filter_life = float(info(item)["life"])
	filter_name = item_name(item)
	say("%s seated. Breathing easier." % filter_name)
	inventory_changed.emit()

func refuel_or_service() -> void:
	var cans := 0
	while true:
		var c := take_from(inventory, "fuel_can")
		if c.is_empty():
			break
		fuel += 5.0
		cans += 1
	if cans > 0:
		say("Poured %d can(s) into the generator. Fuel: %.1f L." % [cans, fuel])
	elif gen_condition < 70.0 and not take_from(inventory, "spark_plug").is_empty():
		gen_condition = minf(gen_condition + 40.0, 100.0)
		say("Serviced the generator. Condition %d%%." % int(gen_condition))
	else:
		say("Nothing to do here: bring fuel cans, or a spark plug once condition is below 70%.")
		return
	if not power_on and fuel > 0.0 and gen_condition > 0.0:
		power_on = true
		say("The generator coughs back to life. Power restored.")
	inventory_changed.emit()

func replace_air_cartridge() -> void:
	if take_from(inventory, "air_cartridge").is_empty():
		say("You need a HEPA cartridge. %.0f hours left on the current one." % air_cartridge_hours)
		return
	air_cartridge_hours = CARTRIDGE_HOURS
	say("Fresh cartridge installed: %d hours of clean air." % int(CARTRIDGE_HOURS))
	inventory_changed.emit()

func use_pantry() -> void:
	var stored := 0
	while true:
		var r := take_from(inventory, "ration")
		if r.is_empty():
			break
		bunker_contam += float(r["contam"]) * 0.5
		food_stock += 1
		stored += 1
	if stored > 0:
		say("Stored %d ration(s). Pantry: %d." % [stored, food_stock])
		inventory_changed.emit()
	if hunger < 85.0 and food_stock > 0:
		food_stock -= 1
		hunger = minf(hunger + 35.0, 100.0)
		say("You eat a ration. Pantry: %d left." % food_stock)
	elif stored == 0:
		say("Not hungry. Pantry: %d rations." % food_stock)

func use_water_tank() -> void:
	var added := 0.0
	for id in ["water_bottle", "water_jug"]:
		while true:
			var w := take_from(inventory, id)
			if w.is_empty():
				break
			bunker_contam += float(w["contam"]) * 0.5
			added += float(info(w)["litres"])
	if added > 0.0:
		water += added
		say("Poured %.0f L into the tank. Tank: %.0f L." % [added, water])
		inventory_changed.emit()
	if thirst < 85.0 and water >= 0.5:
		water -= 0.5
		thirst = minf(thirst + 35.0, 100.0)
		say("You drink. Tank: %.1f L." % water)
	elif added == 0.0:
		say("Not thirsty. Tank: %.0f L." % water)


# ---------------------------------------------------------------- decontamination (GDD §5)

func default_decon_action(item: Dictionary) -> String:
	var c := float(item["contam"])
	if c < CLEAN_THRESHOLD:
		return "keep"
	if not is_porous(item):
		return "wash"
	if c < 0.3:
		return "wash"
	return "quarantine"

func decon_water_cost(plan: Array) -> float:
	var cost := SHOWER_WATER
	for entry in plan:
		if entry[1] == "wash":
			cost += WASH_WATER_PER_ITEM
	return cost

func apply_decon(plan: Array) -> void:
	var cost := decon_water_cost(plan)
	if water < cost:
		say("Not enough water for this cycle (%.0f L needed, %.0f L in the tank)." % [cost, water])
		return
	water -= cost
	var kept: Array = []
	var washed := 0
	var quarantined := 0
	var discarded := 0
	for entry in plan:
		var it: Dictionary = entry[0]
		var act: String = entry[1]
		if index_of_same(inventory, it) < 0:
			continue
		match act:
			"wash":
				it["contam"] = 0.0 if not is_porous(it) else float(it["contam"]) * 0.4
				kept.append(it)
				washed += 1
			"quarantine":
				quarantine.append(it)
				quarantined += 1
			"discard":
				discarded += 1
			_:
				kept.append(it)
	# Anything picked up after the plan was made is kept untouched.
	for it in inventory:
		var planned := false
		for entry in plan:
			if is_same(entry[0], it):
				planned = true
				break
		if not planned:
			kept.append(it)
	inventory.clear()
	inventory.append_array(kept)
	player_dirty = false
	say("Decon plan: washed %d, quarantined %d, discarded %d. Used %.0f L of water." % [washed, quarantined, discarded, cost])
	inventory_changed.emit()
	decon_done.emit()


# ---------------------------------------------------------------- labels & reports

func label_generator() -> String:
	return "Generator — %s, fuel %.1f L, condition %d%%  [refuel / service]" % ["running" if power_on else "OFF", fuel, int(gen_condition)]

func label_air() -> String:
	return "Air filtration — cartridge %.0f h, CO2 %d%%  [replace cartridge]" % [air_cartridge_hours, int(co2)]

func label_pantry() -> String:
	return "Pantry — %d rations  [store food / eat]" % food_stock

func label_water() -> String:
	return "Water tank — %.0f L  [fill / drink]" % water

func status_report() -> String:
	var lines: Array[String] = []
	lines.append("BUNKER STATUS — %s" % clock_text())
	lines.append("")
	lines.append("Generator   %s | fuel %.1f L (~%.0f h) | condition %d%%" % ["ON " if power_on else "OFF", fuel, fuel / FUEL_PER_HOUR, int(gen_condition)])
	lines.append("Air         cartridge %.0f h | CO2 %d%%" % [air_cartridge_hours, int(co2)])
	lines.append("Water tank  %.0f L" % water)
	lines.append("Pantry      %d rations" % food_stock)
	lines.append("Living area contamination  %.2f" % bunker_contam)
	lines.append("Storage locker %d items | Quarantine %d items" % [locker.size(), quarantine.size()])
	lines.append("")
	lines.append("You: dose %.0f mSv lifetime | max health %d" % [dose, int(max_health())])
	lines.append("")
	var need := needed_ids()
	if need.is_empty():
		lines.append("SHOPPING LIST: nothing urgent.")
	else:
		var names: Array[String] = []
		for id in need:
			names.append(String(DB.ITEMS[id]["name"]))
		lines.append("SHOPPING LIST: " + ", ".join(PackedStringArray(names)))
	return "\n".join(PackedStringArray(lines))
