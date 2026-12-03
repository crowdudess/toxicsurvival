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
const MDB = preload("res://scripts/machine_db.gd")
const CDB = preload("res://scripts/crafting_db.gd")

# --- Time
const TIME_SCALE := 24.0            # game seconds per real second: 1 game day = 1 real hour

# --- Expedition / exposure
const CARRY_CAPACITY := 20.0        # kg (body + starter backpack); see carry_capacity()
const BACKPACK_BONUS := 8.0         # a crafted large backpack
const LEAD_CASE_SLOTS := 4          # the most valuable carried items it shields from fallout
const FILTER_LIFE_SEC := 600.0      # real seconds a standard filter lasts at dust 1.0 while walking
const OUTDOOR_DUST := 0.5           # open-air baseline (≈ 20 min per standard filter walking)
const INDOOR_DUST_FACTOR := 0.4     # inside a building the air is calmer...
const INDOOR_RAD_FACTOR := 0.6      # ...and the walls shield some radiation
const INHALED_FRACTION := 0.65      # share of surface dose that a working mask blocks
const BACKGROUND_RAD := 1.5         # mSv per game hour on the open surface
const RAW_AIR_DAMAGE := 0.03        # health per real second per dust point without a working mask
const SKIN_FRACTION := 0.2          # extra surface dose from fallout on skin when nothing seals it out

# --- Contamination
const CLEAN_THRESHOLD := 0.05
const HOT_THRESHOLD := 0.5
const WASH_WATER_PER_ITEM := 2.0    # litres
const SHOWER_WATER := 5.0           # litres

# --- Bunker
const FUEL_PER_HOUR := 0.4          # litres per game hour (clean fuel filter)
const FUEL_TANK_MAX := 40.0
const WATER_TANK_MAX := 200.0
const BATTERY_CHARGE_PER_HOUR := 25.0   # % per game hour while the generator runs
const LOW_PART := 30.0              # parts below this go on the shopping list

# --- Flashlight
const BATTERY_LIFE_SEC := 900.0     # real seconds of light per battery pair (15 min)

# --- Raids (GDD §9.4): the bunker's signature builds "heat" with the Scrappers
const RAID_THRESHOLD := 100.0
const RAID_FIRST_DAY := 3           # no raid before day 3
const DOOR_MAX_HP := 100.0

# Weather as a hazard system (GDD §8.4). Each factor multiplies a baseline and fades in/out
# over WEATHER_FADE game hours at the start and end of a spell.
#   dust: open-air filter load · view: how far you see · sight: how far ghouls/raiders/hounds see
#   noise: how far your footsteps carry · heat: how visible the bunker's exhaust is (raid heat)
#   scent: how far hounds smell you · skin: extra fallout on skin and porous kit (wet fallout)
const WEATHERS := {
	"clear":      {"name": "Clear and calm", "dust": 0.8, "view": 1.0, "sight": 1.1, "noise": 1.0, "heat": 1.35, "scent": 1.0, "skin": 0.0, "hours": [6.0, 14.0]},
	"overcast":   {"name": "Overcast", "dust": 1.0, "view": 0.85, "sight": 1.0, "noise": 1.0, "heat": 1.0, "scent": 1.0, "skin": 0.0, "hours": [5.0, 12.0]},
	"rain":       {"name": "Fallout rain", "dust": 0.45, "view": 0.6, "sight": 0.75, "noise": 0.65, "heat": 0.8, "scent": 0.5, "skin": 1.0, "hours": [2.0, 6.0]},
	"dust_storm": {"name": "Dust storm", "dust": 2.6, "view": 0.3, "sight": 0.45, "noise": 0.55, "heat": 0.25, "scent": 0.6, "skin": 0.0, "hours": [2.0, 5.0]},
}
## Chance weights for what comes after each weather (no weather follows itself).
const WEATHER_NEXT := {
	"clear":      {"overcast": 5, "rain": 1, "dust_storm": 2},
	"overcast":   {"clear": 3, "rain": 3, "dust_storm": 2},
	"rain":       {"clear": 2, "overcast": 4, "dust_storm": 1},
	"dust_storm": {"clear": 2, "overcast": 4, "rain": 2},
}
const WEATHER_FADE := 0.5
const RAIN_COLLECT := 4.0           # litres per game hour into the water tank during rain

# --- Saving
const SAVE_PATH := "user://savegame.json"
const SAVE_VERSION := 1
## Plain values written to / read from the save file as-is.
const SAVED_VARS := [
	"game_minutes", "zone", "health", "stamina", "hunger", "thirst", "dose", "mask_filter", "filter_life",
	"filter_name", "player_dirty", "equipped", "mags", "flashlight_on", "flashlight_charge",
	"fuel", "co2", "water", "food_stock", "bunker_contam", "world_seed",
	"parts", "battery", "breakers", "gen_enabled", "missed_alerts",
	"wind_angle", "wind_strength", "raid_heat", "raid_pending", "door_hp", "raids_seen",
	"camp_found", "trader_heard_at", "skills", "manuals_read", "door_max_hp", "worn",
	"injuries", "antibiotics_left", "next_wound_id",
	"weather", "weather_left", "weather_total", "forecast",
]
const SAVED_ARRAYS := ["inventory", "locker", "chest", "quarantine", "med_cabinet"]

# --- Injuries (Project Zomboid-style, per body part)
const BODY_PARTS := ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]
const PART_NAMES := {"head": "Head", "torso": "Torso", "left_arm": "Left arm", "right_arm": "Right arm", "left_leg": "Left leg", "right_leg": "Right leg"}
## bleed: HP per game hour untreated · infect: infection per hour when untreated and unclean
## heal: game hours to heal once treated · suture: can be stitched
const WOUNDS := {
	"scratch":    {"name": "Scratch",        "bleed": 2.0,  "infect": 0.004, "heal": 12.0},
	"laceration": {"name": "Laceration",     "bleed": 10.0, "infect": 0.012, "heal": 36.0, "suture": true},
	"deep":       {"name": "Deep wound",     "bleed": 28.0, "infect": 0.02,  "heal": 72.0, "suture": true},
	"bite":       {"name": "Bite",           "bleed": 12.0, "infect": 0.06,  "heal": 60.0, "suture": true},
	"gunshot":    {"name": "Gunshot wound",  "bleed": 24.0, "infect": 0.03,  "heal": 72.0, "suture": true},
	"fracture":   {"name": "Fracture",       "bleed": 0.0,  "infect": 0.0,   "heal": 168.0},
}
const BANDAGE_DIRTY_HOURS := 24.0

var game_minutes: float
var zone: String
var dead: bool

# Player
var health: float
var worn := {}                       # slot ("mask"/"outfit") -> item dict, {} when bare
var stamina := 100.0                 # endurance (Zomboid-style): sprinting and fighting burn it
var _stamina_lvl := 0
var _sprint_locked := false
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
var mags: Dictionary                # gun id -> rounds loaded (each gun keeps its own magazine)
var flashlight_on: bool
var flashlight_charge: float        # 0..1 of the current batteries

# Bunker
var fuel: float
var parts: Dictionary               # machine id -> {part id -> condition 0..100}
var battery: float                  # battery bank charge 0..100 %
var breakers: Dictionary            # circuit id -> bool
var gen_enabled: bool               # the player's start/stop switch
var gen_running: bool               # computed: enabled, fuelled and no broken part
var power_on: bool                  # computed: generator running or battery not flat
var signature: float                # computed 0..1: how visible the bunker is from outside
var missed_alerts: Array            # bunker alerts you didn't hear (no radio while outside)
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
var wind_angle: float               # direction the wind blows TOWARD (radians, x/z plane)
var wind_strength: float            # 0..1
var raid_heat: float                # 0..RAID_THRESHOLD
var raid_pending: bool              # a raid party has been sent; main.gd spawns it
var door_hp: float                  # blast door; 0 = forced open
var raids_seen: int
var injuries: Array                 # wounds: {id, part, type, bandaged, bandage_age, disinfected, sutured, bullet, splinted, infection, heal}
var antibiotics_left: float         # game hours of antibiotic cover remaining
var next_wound_id: int
var med_cabinet: Array
var resting_in_bay := false         # set while sleeping on the medical-bay cot
var skills: Dictionary              # skill id -> xp
var manuals_read: Array             # manual item ids you've read
var door_max_hp: float              # raised by crafted plating
var camp_found: bool                # the raider camp shows on the map once you've seen it
var trader_heard_at: String         # last stop the trader announced on the radio
var weather: String                 # see WEATHERS (GDD §8.4)
var weather_left: float             # game hours until the forecast weather rolls in
var weather_total: float            # game hours this weather lasts in all (for the fade in/out)
var forecast: String                # what the radio says comes next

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
	worn = {"mask": make_item("gas_mask"), "outfit": make_item("nbc_suit")}
	stamina = 100.0
	_stamina_lvl = 0
	_sprint_locked = false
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
	mags = {"pistol": 8}
	flashlight_on = false
	flashlight_charge = 1.0
	world_seed = randi()
	wind_angle = randf() * TAU
	wind_strength = 0.35
	raid_heat = 0.0
	raid_pending = false
	door_hp = DOOR_MAX_HP
	door_max_hp = DOOR_MAX_HP
	skills = {"mechanics": 0.0, "electrics": 0.0, "medicine": 0.0}
	injuries = []
	antibiotics_left = 0.0
	next_wound_id = 1
	med_cabinet = [make_item("bandage"), make_item("bandage"), make_item("disinfectant"), make_item("disinfectant"),
		make_item("suture_kit"), make_item("forceps"), make_item("splint")]
	manuals_read = []
	raids_seen = 0
	camp_found = false
	trader_heard_at = ""
	weather = "overcast"
	weather_total = 8.0
	weather_left = 8.0
	forecast = "clear"
	fuel = 14.0
	parts = {}
	for m in MDB.MACHINES:
		parts[m] = {}
		for pid in MDB.MACHINES[m]["parts"]:
			parts[m][pid] = float(MDB.MACHINES[m]["parts"][pid]["start"])
	battery = 100.0
	breakers = {"lights": true, "air": true, "water": true}
	gen_enabled = true
	gen_running = true
	power_on = true
	signature = 0.0
	missed_alerts = []
	co2 = 0.0
	water = 50.0
	food_stock = 4
	bunker_contam = 0.0
	locker = [make_item("fuel_can"), make_item("mask_filter"), make_item("bandage"), make_item("spark_plug"), make_item("radio")]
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
		"equip_long": [KEY_3],
		"use_bandage": [KEY_H],
		"flashlight": [KEY_L],
		"map": [KEY_M],
		"toggle_fog": [KEY_F3],
		"craft": [KEY_C],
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
	if not InputMap.has_action("aim"):
		InputMap.add_action("aim")
		var rb := InputEventMouseButton.new()
		rb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("aim", rb)
		var ck := InputEventKey.new()
		ck.physical_keycode = KEY_CTRL
		InputMap.action_add_event("aim", ck)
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
	var it := {"id": id, "contam": clampf(contam, 0.0, 1.0)}
	if String(DB.ITEMS[id]["kind"]) == "wear":
		it["cond"] = 100.0
		it["holes"] = 0
	return it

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
	for slot in worn:                       # worn gear counts at half: it sits on your body
		if not worn[slot].is_empty():
			w += item_weight(worn[slot]) * 0.5
	for it in inventory:
		w += item_weight(it)
	return w

func carried_contamination() -> float:
	var c := 0.0
	for it in inventory:
		c += float(it["contam"])
	return c

func encumbrance() -> String:
	var r := carried_weight() / carry_capacity()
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
	for m in parts:
		for pid in parts[m]:
			if float(parts[m][pid]) < LOW_PART:
				var item: String = MDB.MACHINES[m]["parts"][pid]["item"]
				if not need.has(item):
					need.append(item)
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

func sleep(hours: float, in_bay := false) -> void:
	resting_in_bay = in_bay
	_sleep(hours)
	resting_in_bay = false

func _sleep(hours: float) -> void:
	if co2 > 60.0:
		say("The air is too stale to sleep. Fix the air filtration first.")
		return
	var steps := int(hours * 4.0)
	for i in steps:
		game_minutes += 15.0
		_simulate(0.25)
		if dead:
			return
		if raid_pending:
			say("You wake with a start: voices on the radio.")
			return
	health = minf(health + 10.0, max_health())
	stamina = 100.0
	say("You slept %d hours." % int(hours))

func _simulate(h: float) -> void:
	_simulate_power(h)

	# Air filtration -> CO2 (cascade: no power / broken part = stale air)
	if machine_working("air"):
		_wear("air", h)
		co2 = maxf(co2 - 25.0 * h, 0.0)
	else:
		co2 = minf(co2 + 5.0 * h, 100.0)
	_warn_bunker("co2_high", co2 > 40.0, "CO2 is building up in the bunker.")

	# Contamination slowly settles / is filtered out; quarantined items decay
	bunker_contam = maxf(bunker_contam - (0.05 if machine_working("air") else 0.01) * h, 0.0)
	for it in quarantine:
		it["contam"] = float(it["contam"]) * exp(-0.03 * h)

	# Part warnings (each once, when it crosses 25 %)
	for m in parts:
		for pid in parts[m]:
			var pn: String = MDB.MACHINES[m]["parts"][pid]["name"]
			_warn_bunker("part_" + m + pid, float(parts[m][pid]) < 25.0, "%s: %s is badly worn." % [MDB.MACHINES[m]["name"], pn.to_lower()])

	_update_signature()
	_simulate_weather(h)
	_simulate_wind(h)
	_simulate_raid_heat(h)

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
	dmg += _simulate_injuries(h)
	if dmg > 0.0:
		health -= dmg
	elif hunger > 30.0 and thirst > 30.0:
		health = minf(health + 1.0 * h * (3.0 if resting_in_bay else 1.0), max_health())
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
			if id_of(item) == "bandage" and _worst_unbandaged() != null:
				treat("bandage", int(_worst_unbandaged()["id"]))
				return
			var heal := 10.0 + 4.0 * skill_level("medicine")
			health = minf(health + heal, max_health())
			say("First aid for the bruises. +%d health." % int(heal))
			add_xp("medicine", 5.0)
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
		return "Weapon: none  [1 melee · 2 pistol · 3 long gun]"
	var w: Dictionary = DB.ITEMS[equipped]
	if w["kind"] == "gun":
		return "Weapon: %s %d/%d  (+%d)  [R reload]" % [String(w["name"]), mag(equipped), int(w["mag"]), count_in(inventory, String(w["ammo"]))]
	return "Weapon: %s" % String(w["name"])

func mag(gun: String) -> int:
	return int(mags.get(gun, 0))

func is_gun(id: String) -> bool:
	return DB.ITEMS.has(id) and DB.ITEMS[id]["kind"] == "gun"

## Weapons you carry for a hotbar slot ("melee", "sidearm", "long"), in a stable order.
func slot_weapons(slot: String) -> Array:
	var out: Array = []
	for id in DB.ITEMS:
		if DB.ITEMS[id].get("slot", "") == slot and count_in(inventory, id) > 0:
			out.append(id)
	return out

## Hotbar key: equip the slot's weapon, or the next one if you carry several.
func cycle_slot(slot: String) -> void:
	var ws := slot_weapons(slot)
	if ws.is_empty():
		say("No %s weapon carried." % slot)
		return
	var i := ws.find(equipped)
	equip(String(ws[(i + 1) % ws.size()]) if i >= 0 else String(ws[0]))

## The weapon shown in a hotbar slot: the equipped one if it belongs there, else the first carried.
func slot_display(slot: String) -> String:
	var ws := slot_weapons(slot)
	if ws.has(equipped):
		return equipped
	return String(ws[0]) if not ws.is_empty() else ""

func needs_reload() -> bool:
	return weapon_ready() and is_gun(equipped) and mag(equipped) < int(DB.ITEMS[equipped]["mag"])

func reload_weapon() -> void:
	if not weapon_ready() or not is_gun(equipped):
		return
	var w: Dictionary = DB.ITEMS[equipped]
	if take_from(inventory, String(w["ammo"])).is_empty():
		say("No %s left." % String(DB.ITEMS[w["ammo"]]["name"]).to_lower())
		return
	mags[equipped] = int(w["mag"])
	Sfx.play("reload")
	say("Reloaded: %d rounds." % int(w["mag"]))
	inventory_changed.emit()

## Kept for older callers.
func reload_pistol() -> void:
	reload_weapon()

func id_of(item: Dictionary) -> String:
	return String(item["id"])


# ---------------------------------------------------------------- injuries (GDD §6.1 "Body")

func add_injury(type: String, part := "") -> void:
	if part == "":
		var roll := randf()
		part = "head" if roll < 0.08 else ("torso" if roll < 0.33 else ["left_arm", "right_arm", "left_leg", "right_leg"][randi() % 4])
	if type == "fracture":
		for w in injuries:
			if w["part"] == part and w["type"] == "fracture":
				return                                  # already broken
	injuries.append({"id": next_wound_id, "part": part, "type": type, "bandaged": false, "bandage_age": 0.0,
		"disinfected": false, "sutured": false, "bullet": false, "splinted": false, "infection": 0.0, "heal": 0.0})
	next_wound_id += 1
	say("%s: %s!" % [PART_NAMES[part], String(WOUNDS[type]["name"]).to_lower()])
	inventory_changed.emit()

## A ghoul's claws or teeth: mostly scratches, sometimes worse. Bites carry radiation.
func ghoul_wound(part := "") -> void:
	var r := randf()
	if r < 0.45:
		add_injury("scratch", part)
	elif r < 0.75:
		add_injury("laceration", part)
	elif r < 0.9:
		add_injury("bite", part)
		dose += 5.0
	else:
		add_injury("deep", part)

## An ash hound's teeth: torn, bitten, now and then a deep gash. They go for the legs.
func hound_wound(part := "") -> void:
	var r := randf()
	if r < 0.3:
		add_injury("scratch", part)
	elif r < 0.65:
		add_injury("laceration", part)
	elif r < 0.92:
		add_injury("bite", part)
	else:
		add_injury("deep", part)

## A raider's bullet: a graze or a real gunshot wound, often with the bullet still in.
func gunshot_wound(part := "") -> void:
	if randf() < 0.3:
		add_injury("laceration", part)
		return
	add_injury("gunshot", part)
	var w: Dictionary = injuries[injuries.size() - 1]
	w["bullet"] = randf() < 0.6
	var limb: bool = String(w["part"]).ends_with("_leg") or String(w["part"]).ends_with("_arm")
	if limb and randf() < 0.08:
		add_injury("fracture", w["part"])

# ---------------------------------------------------------------- worn gear

func worn_item(slot: String) -> Dictionary:
	return worn.get(slot, {})

func gear_cond(slot: String) -> float:
	var it := worn_item(slot)
	return float(it["cond"]) if not it.is_empty() else 0.0

func has_mask() -> bool:
	return gear_cond("mask") > 0.0

## Share of each breath that bypasses the filter: a cracked mask leaks a little, a broken one a lot.
func mask_leak() -> float:
	if not has_mask():
		return 1.0
	var c := gear_cond("mask")
	if c >= 70.0:
		return 0.0
	return clampf((70.0 - c) / 70.0 * 0.85, 0.0, 0.85)

## "none" · "intact" · "cracked" (small leak) · "leaking" · "broken" (destroyed)
func mask_state() -> String:
	if worn_item("mask").is_empty():
		return "none"
	if not has_mask():
		return "broken"
	var l := mask_leak()
	if l <= 0.0:
		return "intact"
	return "cracked" if l < 0.35 else "leaking"

## How much fallout the outfit keeps off your skin (0..1): worn thin and holed, it seals less.
func suit_seal() -> float:
	var o := worn_item("outfit")
	if o.is_empty():
		return 0.0
	var base := float(DB.ITEMS[o["id"]].get("seal", 0.0))
	return clampf(base * float(o["cond"]) / 100.0 - int(o["holes"]) * 0.08, 0.0, 1.0)

## Chance a claw doesn't break the skin.
func suit_armor() -> float:
	var o := worn_item("outfit")
	if o.is_empty():
		return 0.0
	return float(DB.ITEMS[o["id"]].get("armor", 0.0)) * float(o["cond"]) / 100.0

## The outfit has lost more than half of what it should seal.
func outfit_breached() -> bool:
	var o := worn_item("outfit")
	if o.is_empty():
		return false
	return suit_seal() < float(DB.ITEMS[o["id"]].get("seal", 0.0)) * 0.6

## A claw ("claw") or a bullet ("bullet") lands. Picks where it hits, damages the gear there, and
## decides whether it gets through to you. Returns the body part hit, or "" if the gear stopped it.
func take_hit(kind: String) -> String:
	var roll := randf()
	var head_share := 0.2 if kind == "claw" else 0.1        # ghouls go for the face
	var part := ""
	if kind == "bite":                                       # hounds go for the legs
		head_share = 0.03
		if roll > 0.25:
			roll = 0.99 if randf() < 0.75 else roll
	if kind == "bite" and roll >= 0.99:
		part = ["left_leg", "right_leg"][randi() % 2]
	elif roll < head_share:
		part = "head"
	elif roll < head_share + 0.3:
		part = "torso"
	else:
		part = ["left_arm", "right_arm", "left_leg", "right_leg"][randi() % 4]
	if part == "head":
		_damage_mask(kind)
	else:
		_damage_outfit(kind)
		var stop := suit_armor() * (0.35 if kind == "bullet" else 1.0)
		if randf() < stop:
			say("Your %s takes it — the skin underneath is unbroken." % item_name(worn_item("outfit")).to_lower())
			return ""
	return part

func _damage_mask(kind: String) -> void:
	var m := worn_item("mask")
	if m.is_empty() or float(m["cond"]) <= 0.0:
		return
	var tough := float(DB.ITEMS[m["id"]].get("tough", 1.0))
	var before := mask_state()
	if kind == "bullet":
		m["cond"] = maxf(float(m["cond"]) - randf_range(50.0, 110.0) / tough, 0.0)
	else:
		m["cond"] = maxf(float(m["cond"]) - randf_range(12.0, 25.0) / tough, 0.0)
	var now := mask_state()
	if now == "broken":
		say("Your gas mask is smashed — the visor is gone." if kind == "bullet" else "Claws rip your gas mask apart.")
	elif now != before:
		say("A round cracks your mask — it's %s." % now if kind == "bullet" else "Claws rake your mask — the visor is %s." % now)
	else:
		say("Something scrapes across your mask.")
	inventory_changed.emit()

func _damage_outfit(kind: String) -> void:
	var o := worn_item("outfit")
	if o.is_empty() or float(o["cond"]) <= 0.0:
		return
	var tough := float(DB.ITEMS[o["id"]].get("tough", 1.0))
	var nm := item_name(o).to_lower()
	if kind == "bullet":
		o["cond"] = maxf(float(o["cond"]) - randf_range(4.0, 9.0) / tough, 0.0)
		o["holes"] = int(o["holes"]) + 1
		say("The round punches a hole through your %s." % nm)
	else:
		o["cond"] = maxf(float(o["cond"]) - randf_range(6.0, 14.0) / tough, 0.0)
		if randf() < 0.6 / tough:
			o["holes"] = int(o["holes"]) + 1
			say("Claws tear your %s open." % nm)
	if float(o["cond"]) <= 0.0:
		say("Your %s is in rags." % nm)
	inventory_changed.emit()

## Puts on a mask or outfit from the inventory; whatever was in that slot goes back into the bag.
func wear(item: Dictionary) -> void:
	var i := index_of_same(inventory, item)
	if i < 0 or String(info(item)["kind"]) != "wear":
		return
	var slot := String(info(item)["slot"])
	inventory.remove_at(i)
	if not worn_item(slot).is_empty():
		inventory.append(worn[slot])
	worn[slot] = item
	say("You put on the %s." % item_name(item).to_lower())
	inventory_changed.emit()

func take_off(slot: String) -> void:
	if worn_item(slot).is_empty():
		return
	inventory.append(worn[slot])
	say("You take off the %s." % item_name(worn[slot]).to_lower())
	worn[slot] = {}
	inventory_changed.emit()

func gear_label(slot: String) -> String:
	var it := worn_item(slot)
	if it.is_empty():
		return "nothing"
	var c := float(it["cond"])
	if slot == "mask":
		return {"intact": "sealed", "cracked": "cracked, leaking %d%%" % int(mask_leak() * 100.0),
			"leaking": "leaking %d%%" % int(mask_leak() * 100.0), "broken": "destroyed"}.get(mask_state(), "")
	var h := int(it["holes"])
	var t := "intact" if c >= 90.0 and h == 0 else ("worn" if c >= 50.0 else ("torn" if c > 0.0 else "rags"))
	if h > 0:
		t += ", %d hole%s" % [h, "" if h == 1 else "s"]
	return t

## Repairs from the crafting menu.
func _repair_gear(action: String) -> void:
	match action:
		"patch_outfit":
			var o := worn_item("outfit")
			o["cond"] = minf(float(o["cond"]) + 35.0, 95.0)
			o["holes"] = 0
			say("Patched and glued: your %s is %s." % [item_name(o).to_lower(), gear_label("outfit")])
		"repair_mask":
			var m := worn_item("mask")
			m["cond"] = minf(float(m["cond"]) + 45.0, 90.0)
			say("New gasket and a cut-down visor: the mask is %s." % gear_label("mask"))
		"tape":
			if mask_leak() > 0.0 and has_mask():
				var m := worn_item("mask")
				m["cond"] = minf(float(m["cond"]) + 20.0, 65.0)
				say("You tape the crack. The mask is %s." % gear_label("mask"))
			else:
				var o := worn_item("outfit")
				o["holes"] = maxi(int(o["holes"]) - 2, 0)
				o["cond"] = minf(float(o["cond"]) + 10.0, 80.0)
				say("You tape over the rips. Your %s is %s." % [item_name(o).to_lower(), gear_label("outfit")])
	inventory_changed.emit()

func _gear_blocker(action: String) -> String:
	match action:
		"patch_outfit":
			var o := worn_item("outfit")
			if o.is_empty():
				return "not wearing an outfit"
			if float(o["cond"]) >= 95.0 and int(o["holes"]) == 0:
				return "your outfit is fine"
		"repair_mask":
			if worn_item("mask").is_empty():
				return "not wearing a mask"
			if not has_mask():
				return "the mask is destroyed — find another"
			if gear_cond("mask") >= 90.0:
				return "your mask is fine"
		"tape":
			var mask_needs := has_mask() and mask_leak() > 0.0 and gear_cond("mask") < 65.0
			var o := worn_item("outfit")
			var suit_needs := not o.is_empty() and int(o["holes"]) > 0
			if not mask_needs and not suit_needs:
				return "nothing to tape"
	return ""


func wound_bleed(w: Dictionary) -> float:
	var b := float(WOUNDS[w["type"]]["bleed"])
	if bool(w["sutured"]):
		b *= 0.05
	elif bool(w["bandaged"]):
		b *= 0.15
	return b

func bleeding() -> bool:
	for w in injuries:
		if wound_bleed(w) >= 1.0:
			return true
	return false

func worst_infection() -> float:
	var m := 0.0
	for w in injuries:
		m = maxf(m, float(w["infection"]))
	return m

func has_fracture(limb: String) -> bool:
	for w in injuries:
		if w["type"] == "fracture" and String(w["part"]).ends_with(limb):
			return true
	return false

## Movement multiplier from leg injuries.
func move_factor() -> float:
	var f := 1.0
	for w in injuries:
		if String(w["part"]).ends_with("_leg"):
			if w["type"] == "fracture":
				f = minf(f, 0.75 if bool(w["splinted"]) else 0.5)
			elif w["type"] == "deep" or w["type"] == "gunshot":
				f = minf(f, 0.85)
	return f

## Melee damage multiplier from arm injuries.
func arm_factor() -> float:
	return 0.6 if has_fracture("_arm") else 1.0

# ---------------------------------------------------------------- stamina (endurance)

const STAMINA_NAMES := ["Fresh", "Winded", "Exhausted", "Spent"]

## 0 fresh (60+) · 1 winded (35+) · 2 exhausted (15+) · 3 spent
func stamina_level() -> int:
	if stamina >= 60.0:
		return 0
	if stamina >= 35.0:
		return 1
	if stamina >= 15.0:
		return 2
	return 3

## Melee/shove cooldown multiplier: tired arms swing slower.
func combat_slow() -> float:
	return [1.0, 1.15, 1.4, 1.8][stamina_level()]

## Melee/shove damage multiplier.
func combat_power() -> float:
	return [1.0, 0.95, 0.8, 0.6][stamina_level()]

## Knockdown chance multiplier for your shoves and blows.
func knock_power() -> float:
	return [1.0, 0.85, 0.6, 0.3][stamina_level()]

## Chance that a ghoul's hit drags you to the ground.
func knockdown_risk() -> float:
	return [0.0, 0.08, 0.2, 0.35][stamina_level()]

## Once you're spent you can't sprint again until you've caught your breath (30).
func can_sprint() -> bool:
	return not _sprint_locked

## Spends stamina on an action (a swing, a shove). Heavy loads make everything cost more.
func tire(amount: float) -> void:
	var enc := encumbrance()
	if enc == "Heavy" or enc == "Overloaded":
		amount *= 1.3
	stamina = maxf(stamina - amount, 0.0)
	_stamina_changed()

## Real-time drain/recovery, called by the player every physics frame.
func stamina_tick(delta: float, moving: bool, sprinting: bool, aiming: bool, masked: bool) -> void:
	if dead:
		return
	var enc := encumbrance()
	var heavy := enc == "Heavy" or enc == "Overloaded"
	if sprinting:
		stamina -= 7.0 * delta * (1.4 if heavy else 1.0)
	else:
		var regen := 6.0
		if moving:
			regen = 3.5
		elif aiming:
			regen = 3.0
		if hunger < 15.0 or thirst < 15.0:
			regen *= 0.5
		if masked:
			regen *= 0.8                     # breathing through a filter
		if heavy:
			regen *= 0.7
		if health < 40.0:
			regen *= 0.75
		stamina += regen * delta
	stamina = clampf(stamina, 0.0, 100.0)
	_stamina_changed()

func _stamina_changed() -> void:
	if stamina < 15.0:
		_sprint_locked = true
	elif stamina >= 30.0:
		_sprint_locked = false
	var lvl := stamina_level()
	if lvl > _stamina_lvl:
		say(["", "You're winded.", "You're exhausted — your swings are getting heavy.", "You're spent. You can barely lift your arms."][lvl])
	_stamina_lvl = lvl


## How much longer it takes to steady a gun: a broken arm is slow and shaky, a splint helps a bit.
## Heavy breathing makes it worse too.
func aim_time_factor() -> float:
	var f: float = [1.0, 1.0, 1.3, 1.6][stamina_level()]
	for w in injuries:
		if not String(w["part"]).ends_with("_arm"):
			continue
		if w["type"] == "fracture":
			f *= 1.6 if bool(w["splinted"]) else 2.2
		elif w["type"] == "deep" or w["type"] == "gunshot":
			f *= 1.25
	return f

## Extra spread (degrees) that never goes away while an arm is broken: the muzzle shakes.
func arm_sway() -> float:
	var s: float = [0.0, 0.0, 1.0, 2.5][stamina_level()]     # heaving chest
	for w in injuries:
		if w["type"] == "fracture" and String(w["part"]).ends_with("_arm"):
			s += 1.5 if bool(w["splinted"]) else 3.0
	return s

func _worst_unbandaged() -> Variant:
	var best = null
	for w in injuries:
		if not bool(w["bandaged"]) and not bool(w["sutured"]) and w["type"] != "fracture":
			if best == null or wound_bleed(w) > wound_bleed(best):
				best = w
	return best

func wound(id: int) -> Variant:
	for w in injuries:
		if int(w["id"]) == id:
			return w
	return null

## Returns damage per game hour from all wounds; advances bleeding, infection and healing.
func _simulate_injuries(h: float) -> float:
	var dmg := 0.0
	var healed: Array = []
	var med := skill_level("medicine")
	if antibiotics_left > 0.0:
		antibiotics_left = maxf(antibiotics_left - h, 0.0)
	for w in injuries:
		var def: Dictionary = WOUNDS[w["type"]]
		var bl := wound_bleed(w)
		if bl > 0.0:
			dmg += bl * h
			_hurt_reason = "Bled out."
		# Bandages get dirty
		if bool(w["bandaged"]):
			w["bandage_age"] = float(w["bandage_age"]) + h
		# Stitched wounds are closed; otherwise a missing or day-old bandage counts as dirty
		var dirty: bool = not bool(w["sutured"]) and (not bool(w["bandaged"]) or float(w["bandage_age"]) > BANDAGE_DIRTY_HOURS)
		# Infection: unclean wounds catch it; once present it grows unless treated
		var risk := float(def["infect"]) * h
		if bool(w["disinfected"]):
			risk *= 0.3
		if dirty:
			risk *= 2.0
		if player_dirty:
			risk *= 1.5
		if bool(w["bullet"]):
			risk += 0.03 * h
		var inf := float(w["infection"])
		if inf > 0.0 or randf() < risk:
			inf = maxf(inf, 0.02)
			if dirty:
				inf += 0.03 * h
			elif inf < 0.3:
				inf -= 0.01 * h                 # a clean wound fights off a mild infection
			else:
				inf += 0.012 * h                # past 30 % it needs antibiotics
		if antibiotics_left > 0.0:
			inf -= 0.08 * h
		w["infection"] = clampf(inf, 0.0, 1.0)
		# Healing needs the wound treated, clean enough, the bullet out and a splint on fractures
		var treated: bool = bool(w["bandaged"]) or bool(w["sutured"]) or w["type"] == "fracture"
		if w["type"] == "fracture" and not bool(w["splinted"]):
			treated = false
		if treated and float(w["infection"]) < 0.4 and not bool(w["bullet"]):
			var rate := h / float(def["heal"]) * (1.0 + 0.15 * med)
			if bool(w["sutured"]):
				rate *= 2.0
			if resting_in_bay:
				rate *= 2.0
			w["heal"] = float(w["heal"]) + rate
			if float(w["heal"]) >= 1.0:
				healed.append(w)
	for w in healed:
		injuries.erase(w)
		say("Your %s has healed (%s)." % [String(PART_NAMES[w["part"]]).to_lower(), String(WOUNDS[w["type"]]["name"]).to_lower()])
	# Infection: fever, then sepsis
	var worst := worst_infection()
	if worst > 0.5:
		dmg += (2.0 if worst < 1.0 else 8.0) * h
		_hurt_reason = "Died of infection."
	_warn("fever", worst > 0.5, "You're running a fever. An infection is spreading — you need antibiotics.")
	_warn("sepsis", worst >= 1.0, "Sepsis. Without antibiotics this will kill you.")
	if not healed.is_empty():
		inventory_changed.emit()
	return dmg

func in_med_bay() -> bool:
	return med_bay_check.is_valid() and bool(med_bay_check.call())

var med_bay_check: Callable           # set by main.gd: are you at the medical-bay cot?

## What a treatment needs, or "" if you can do it now.
func treat_blocker(kind: String, w) -> String:
	var bay := in_med_bay()
	match kind:
		"bandage":
			if count_in(inventory, "bandage") == 0:
				return "no bandages"
		"disinfect":
			if count_in(inventory, "disinfectant") == 0:
				return "no disinfectant"
		"suture":
			if count_in(inventory, "suture_kit") == 0:
				return "no suture kit"
			if not bay and skill_level("medicine") < 1:
				return "needs Medicine 1 or the medical bay"
		"bullet":
			if count_in(inventory, "forceps") == 0:
				return "no forceps"
			if not bay and skill_level("medicine") < 2:
				return "needs Medicine 2 or the medical bay"
		"splint":
			if count_in(inventory, "splint") == 0:
				return "no splint"
		"antibiotics":
			if count_in(inventory, "antibiotics") == 0:
				return "no antibiotics"
	return ""

func treat_time(kind: String) -> float:
	var t: float = {"bandage": 3.0, "disinfect": 2.0, "suture": 8.0, "bullet": 10.0, "splint": 6.0, "antibiotics": 1.0}[kind]
	return t * (1.0 - 0.1 * skill_level("medicine"))

func treat(kind: String, wound_id: int) -> void:
	var w: Variant = wound(wound_id)
	if kind != "antibiotics" and w == null:
		return
	var why := treat_blocker(kind, w)
	if why != "":
		say("Can't: %s." % why)
		return
	match kind:
		"bandage":
			take_from(inventory, "bandage")
			w["bandaged"] = true
			w["bandage_age"] = 0.0
			say("%s bandaged." % PART_NAMES[w["part"]])
		"disinfect":
			take_from(inventory, "disinfectant")
			w["disinfected"] = true
			w["infection"] = maxf(float(w["infection"]) - 0.25, 0.0)
			say("Disinfected. It stings.")
		"suture":
			take_from(inventory, "suture_kit")
			w["sutured"] = true
			say("Stitched shut.")
		"bullet":
			w["bullet"] = false
			health -= 4.0
			say("You dig the bullet out. Painful, but it can heal now.")
		"splint":
			take_from(inventory, "splint")
			w["splinted"] = true
			say("%s splinted." % PART_NAMES[w["part"]])
		"antibiotics":
			take_from(inventory, "antibiotics")
			antibiotics_left = 24.0
			say("Antibiotics: a day's course started.")
	add_xp("medicine", 8.0 if kind in ["suture", "bullet"] else 4.0)
	inventory_changed.emit()

func use_bandage() -> void:
	var w: Variant = _worst_unbandaged()
	if w == null:
		say("No open wounds to dress.")
		return
	treat("bandage", int(w["id"]))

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
	for k in mags.keys():
		mags[k] = int(mags[k])
	if not st.has("worn"):
		worn = {"mask": make_item("gas_mask"), "outfit": make_item("nbc_suit")}
	for slot in worn:
		if not worn[slot].is_empty():
			worn[slot]["holes"] = int(worn[slot].get("holes", 0))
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
	# Wind: stronger wind lifts more ash, and blows each hot zone's plume downwind
	var dust := OUTDOOR_DUST * (0.6 + 0.8 * wind_strength) * weather_factor("dust")
	var wv := wind_vec()
	for z in hazard_zones:
		var r: float = float(z["r"]) * (1.0 + 0.4 * wind_strength)
		var zp: Vector3 = z["pos"] + Vector3(wv.x, 0, wv.y) * wind_strength * float(z["r"]) * 0.6
		var d := Vector2(pos.x - zp.x, pos.z - zp.z).length()
		if d < r:
			var f := 1.0 - d / r
			f = f * f * (3.0 - 2.0 * f)
			rad += float(z["rad"]) * f
			dust += float(z["dust"]) * f
	return Vector2(rad, dust)

func surface_tick(delta: float, rad: float, dust: float, exertion: float, mask_open: bool) -> void:
	player_dirty = true
	var protected := has_mask() and mask_filter > 0.0 and not mask_open
	var leak := mask_leak() if protected else 1.0      # share of each breath that skips the filter
	filter_drain_per_sec = 0.0
	if protected:
		filter_drain_per_sec = dust * exertion / (FILTER_LIFE_SEC * filter_life) * (1.0 - leak * 0.5)
		mask_filter = maxf(mask_filter - filter_drain_per_sec * delta, 0.0)
	_warn("mask_leak", protected and leak > 0.05, "Your mask is leaking — you taste grit. Tape it or swap it.")
	_warn("no_mask", not has_mask(), "No working gas mask. Every breath is raw fallout.")
	_warn("suit_torn", outfit_breached(), "Fallout is getting through the rips in your suit.")
	_warn("filter25", mask_filter <= 0.25, "Mask filter at 25%. Think about turning back.")
	_warn("filter0", mask_filter <= 0.0, "FILTER SPENT. You're breathing raw fallout. Swap filters (F) or get below.")

	# Fallout rain soaks through anything that doesn't seal (indoors you're out of it)
	var wet := 0.0 if indoors else weather_factor("skin")
	dose_rate = rad * (1.0 - INHALED_FRACTION * (1.0 - leak)) + rad * SKIN_FRACTION * (1.0 - suit_seal()) * (1.0 + wet * 2.0) \
		+ carried_contamination() * 0.5
	_warn("soaked", wet > 0.5 and suit_seal() < 0.9, "The rain is soaking fallout through your clothes.")

	# Carried items pick up fallout; porous ones three times faster (and soak it up in rain).
	var pick := rad / 40.0 * delta * 0.01
	var shielded := lead_shielded()
	for it in inventory:
		if shielded.has(it):
			continue
		var m := (3.0 + wet * 3.0) if is_porous(it) else 1.0 + wet
		it["contam"] = minf(float(it["contam"]) + pick * m, 1.0)

	if leak > 0.05:
		health -= dust * RAW_AIR_DAMAGE * delta * leak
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


# ---------------------------------------------------------------- machines & power (GDD §4)

func part(m: String, pid: String) -> float:
	return float(parts[m][pid])

func machine_broken(m: String) -> bool:
	for pid in parts[m]:
		if float(parts[m][pid]) <= 0.0:
			return true
	return false

func circuit_on(c: String) -> bool:
	return power_on and bool(breakers.get(c, false))

## Is the machine actually doing its job right now?
func machine_working(m: String) -> bool:
	match m:
		"generator":
			return gen_running
		"air":
			return circuit_on("air") and not machine_broken("air")
		"water":
			return circuit_on("water") and not machine_broken("water")
		"battery":
			return battery > 0.0 and not machine_broken("battery")
	return false

func machine_status(m: String) -> String:
	match m:
		"generator":
			if gen_running:
				return "RUNNING"
			if machine_broken("generator"):
				return "BROKEN"
			if fuel <= 0.0:
				return "NO FUEL"
			return "STOPPED"
		"battery":
			if machine_broken("battery"):
				return "DEAD CELLS"
			if gen_running:
				return "CHARGING"
			return "DISCHARGING" if battery > 0.0 else "FLAT"
		_:
			if machine_broken(m):
				return "BROKEN"
			if not power_on:
				return "NO POWER"
			if not breakers.get(m, true):
				return "BREAKER OFF"
			return "RUNNING"

func fuel_use_per_hour() -> float:
	# A clogged fuel filter burns up to 50 % more fuel
	return FUEL_PER_HOUR * (1.0 + (1.0 - part("generator", "fuel_filter") / 100.0) * 0.5)

func battery_capacity() -> float:
	return part("battery", "cells")             # worn cells hold less (max charge = cell condition)

## Battery-% per game hour drawn by the circuits that are switched on.
func circuit_load() -> float:
	var total := 0.0
	for c in MDB.CIRCUITS:
		if breakers.get(c, false):
			total += float(MDB.CIRCUITS[c]["load"])
	return total * 3.0

func _wear(m: String, amount: float) -> void:
	for pid in parts[m]:
		var pdef: Dictionary = MDB.MACHINES[m]["parts"][pid]
		var rate := float(pdef["wear"])
		if m == "generator" and pid != "bearing" and part("generator", "bearing") < 25.0:
			rate *= 1.3                          # a failing bearing shakes everything else apart
		parts[m][pid] = maxf(float(parts[m][pid]) - rate * amount, 0.0)

func _simulate_power(h: float) -> void:
	var was_running := gen_running
	var was_power := power_on
	gen_running = gen_enabled and fuel > 0.0 and not machine_broken("generator")
	if gen_running:
		fuel = maxf(fuel - fuel_use_per_hour() * h, 0.0)
		_wear("generator", h)
		battery = minf(battery + BATTERY_CHARGE_PER_HOUR * h, battery_capacity())
		if fuel <= 0.0 or machine_broken("generator"):
			gen_running = false
	elif not machine_broken("battery"):
		battery = maxf(battery - circuit_load() * h, 0.0)
		if circuit_load() > 0.0:
			_wear("battery", h)
	else:
		battery = 0.0
	power_on = gen_running or (battery > 0.0 and not machine_broken("battery"))

	if was_running and not gen_running and gen_enabled:
		if fuel <= 0.0:
			bunker_say("GENERATOR STOPPED: out of fuel. Running on battery.")
		else:
			bunker_say("GENERATOR STOPPED: a part has failed. Running on battery.")
	if was_power and not power_on:
		bunker_say("POWER LOST: the battery bank is flat. Air and water are down.")
	_warn_bunker("fuel_low", gen_enabled and fuel < 4.0, "Generator fuel below 4 L.")
	_warn_bunker("batt_low", not gen_running and battery < 25.0 and battery > 0.0, "Battery bank below 25 %.")

## Litres drawn from the tank wear the pump seal and membrane.
func _draw_water(litres: float) -> void:
	water = maxf(water - litres, 0.0)
	_wear("water", litres)

func water_safe() -> bool:
	return part("water", "membrane") > 0.0

func _update_signature() -> void:
	# Exhaust plume + engine noise, worse with a dying bearing; light leaking up the stairwell
	var s := 0.0
	if gen_running:
		s += 0.45
		if part("generator", "bearing") < 25.0:
			s += 0.25
	if circuit_on("lights"):
		s += 0.3
	signature = clampf(s, 0.0, 1.0)

func wind_vec() -> Vector2:
	return Vector2(cos(wind_angle), sin(wind_angle))

## Compass direction the wind comes FROM (-z is north) and its speed.
func wind_text() -> String:
	var from := -wind_vec()
	var ang := fposmod(atan2(from.x, -from.y), TAU)
	var dirs := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return "%s %d km/h" % [dirs[int(round(ang / (PI / 4.0))) % 8], int(5.0 + wind_strength * 35.0)]

func _simulate_wind(h: float) -> void:
	wind_angle += randf_range(-0.5, 0.5) * h
	wind_strength = clampf(wind_strength + randf_range(-0.25, 0.25) * h, 0.05, 1.0)
	if weather == "dust_storm":
		wind_strength = maxf(wind_strength, lerpf(wind_strength, 0.9, weather_strength()))
	elif weather == "clear":
		wind_strength = minf(wind_strength, 0.5)    # clear days are calm days

# ---------------------------------------------------------------- weather (GDD §8.4)

## 0..1: how far into the current weather we are (fades in and out at both ends).
func weather_strength() -> float:
	var elapsed := weather_total - weather_left
	return clampf(minf(elapsed, weather_left) / WEATHER_FADE, 0.0, 1.0)

## One of the WEATHERS factors, faded toward 1.0 (neutral) at the start and end of a spell.
func weather_factor(key: String) -> float:
	var f := float(WEATHERS[weather][key])
	if key == "skin":
		return f * weather_strength()
	return lerpf(1.0, f, weather_strength())

func weather_name(w := "") -> String:
	return String(WEATHERS[w if w != "" else weather]["name"])

## Starts `w` now for `hours` (tests, and the natural roll-over below).
func set_weather(w: String, hours := -1.0) -> void:
	weather = w
	if hours < 0.0:
		var span: Array = WEATHERS[w]["hours"]
		hours = randf_range(float(span[0]), float(span[1]))
	weather_total = hours
	weather_left = hours
	forecast = _roll_forecast(w)
	_warned.erase("weather_soon")

func _roll_forecast(after: String) -> String:
	var opts: Dictionary = WEATHER_NEXT[after]
	var total := 0
	for k in opts:
		total += int(opts[k])
	var r := randi_range(1, total)
	for k in opts:
		r -= int(opts[k])
		if r <= 0:
			return k
	return "overcast"

## What the radio weather report says right now.
func weather_report() -> String:
	return "%s, about %d h more. Then: %s." % [weather_name(), int(ceil(weather_left)), weather_name(forecast).to_lower()]

func _simulate_weather(h: float) -> void:
	weather_left -= h
	if weather_left <= 0.0:
		var was := weather
		set_weather(forecast)
		_weather_news(was)
	elif weather_left < 1.0 and (forecast == "dust_storm" or forecast == "rain"):
		_weather_say("weather_soon", true, {"dust_storm": "Weather: a dust storm is coming in within the hour. Get under a roof or get below.",
			"rain": "Weather: fallout rain within the hour. It soaks through cloth — seal up or stay in."}[forecast])
	# Rain runs off the blockhouse roof into the collector (the water system purifies it)
	if weather == "rain" and water < WATER_TANK_MAX:
		water = minf(water + RAIN_COLLECT * weather_strength() * h, WATER_TANK_MAX)
		_weather_say("rain_tank", true, "Rain is running into the collector. The water tank is filling.")

func _weather_news(was: String) -> void:
	var text: String = {
		"clear": "Weather: the sky clears and the wind drops. Safest air — but your exhaust shows for miles.",
		"overcast": "Weather: low grey cloud. Nothing much.",
		"rain": "Weather: fallout rain. The air is cleaner, but anything that soaks it up gets hot.",
		"dust_storm": "Weather: DUST STORM. Filters clog fast and you can't see ten metres. Nobody will see you either.",
	}[weather]
	if was == "dust_storm":
		text += " The storm has blown over."
	_warned.erase("rain_tank")
	_weather_say("weather_now_" + weather, true, text)
	_warned.erase("weather_now_" + weather)

## Weather news only reaches you in the bunker or over the radio (not saved as a missed alert).
func _weather_say(key: String, cond: bool, text: String) -> void:
	if not cond or _warned.get(key, false):
		return
	_warned[key] = true
	if zone == "bunker":
		say(text)
	elif has_radio():
		say("[RADIO] " + text)

## Daytime exhaust is visible for kilometres; lights at night leak out of the blockhouse.
func _simulate_raid_heat(h: float) -> void:
	if raid_pending:
		return
	var heat := 0.0
	if gen_running:
		heat += 2.0 if not is_night() else 0.8
		if part("generator", "bearing") < 25.0:
			heat *= 1.4
	if circuit_on("lights") and is_night():
		heat += 1.5
	heat *= weather_factor("heat")                  # a storm hides the plume, a calm clear day shows it off
	if heat == 0.0:
		raid_heat = maxf(raid_heat - 1.0 * h, 0.0)
	else:
		raid_heat = minf(raid_heat + heat * h, RAID_THRESHOLD)
	_warn_bunker("heat_half", raid_heat > RAID_THRESHOLD * 0.6, "Radio chatter mentions smoke in your direction. Someone is watching the area.")
	if raid_heat >= RAID_THRESHOLD and day() >= RAID_FIRST_DAY:
		raid_pending = true
		raid_heat = 0.0
		raids_seen += 1
		bunker_say("Scrappers on the open frequency: \"...smoke by the blockhouse. Going tonight.\" A raid is coming!")

## Raiders got past the blast door: they take fuel, food and a few locker items.
func raid_loot() -> void:
	var taken: Array[String] = []
	var f := fuel * 0.5
	if f > 0.5:
		fuel -= f
		taken.append("%.0f L of fuel" % f)
	var food := mini(food_stock, 3)
	if food > 0:
		food_stock -= food
		taken.append("%d rations" % food)
	for i in 3:
		if locker.is_empty():
			break
		var it: Dictionary = locker.pop_at(randi() % locker.size())
		taken.append(item_name(it).to_lower())
	bunker_say("The raiders broke in and took: %s." % (", ".join(PackedStringArray(taken)) if not taken.is_empty() else "nothing worth having"))

func item_value(item: Dictionary) -> int:
	var v := float(info(item).get("value", 1))
	return maxi(1, int(round(v * (1.0 - float(item["contam"]) * 0.8))))

## Called by the trader when he sets up at a stop. You only hear it with the radio.
func trader_arrived(trader_name: String, place: String) -> void:
	if has_radio():
		trader_heard_at = place
		say("[RADIO] %s: \"Trader on the road. Set up at %s for a few hours. Fair prices.\"" % [trader_name, place])

func has_radio() -> bool:
	return count_in(inventory, "radio") > 0

## Bunker alerts: heard directly in the bunker, over the radio outside, or missed.
func bunker_say(text: String) -> void:
	if zone == "bunker":
		say(text)
	elif has_radio():
		say("[RADIO] " + text)
	else:
		missed_alerts.append("%s  %s" % [clock_text(), text])

func _warn_bunker(key: String, cond: bool, text: String) -> void:
	if cond and not _warned.get(key, false):
		bunker_say(text)
	_warned[key] = cond

## Called when you come back down: anything that happened while you couldn't hear it.
func report_missed_alerts() -> void:
	if missed_alerts.is_empty():
		return
	say("While you were out (no radio):")
	for a in missed_alerts.slice(-4):
		say("  " + String(a))
	missed_alerts.clear()


# ---------------------------------------------------------------- machine actions

func toggle_generator() -> void:
	gen_enabled = not gen_enabled
	_simulate_power(0.0)
	if gen_enabled:
		if gen_running:
			say("The generator coughs and catches.")
		elif fuel <= 0.0:
			say("The starter turns over... no fuel.")
		else:
			say("The starter turns over... something is broken.")
	else:
		say("Generator stopped. The bunker runs on battery.")
	inventory_changed.emit()

func toggle_breaker(c: String) -> void:
	breakers[c] = not bool(breakers.get(c, false))
	Sfx.play("click")
	say("%s circuit %s." % [String(MDB.CIRCUITS[c]["name"]), "on" if breakers[c] else "off"])
	inventory_changed.emit()

func refuel() -> void:
	var cans := 0
	while fuel + 5.0 <= FUEL_TANK_MAX + 0.01:
		var c := take_from(inventory, "fuel_can")
		if c.is_empty():
			break
		fuel += 5.0
		cans += 1
	if cans == 0:
		say("No fuel cans to pour." if count_in(inventory, "fuel_can") == 0 else "The tank is full.")
		return
	say("Poured %d can(s) in. Fuel: %.1f L." % [cans, fuel])
	_simulate_power(0.0)
	inventory_changed.emit()

## Swap a worn part for a new one from your inventory.
## Swap a worn part. A salvaged spare goes in at 100 %; a workbench stand-in ("alt") goes in
## at its listed condition plus 5 % per level of the machine's skill.
func replace_part(m: String, pid: String) -> void:
	var pdef: Dictionary = MDB.MACHINES[m]["parts"][pid]
	if m == "generator" and gen_running:
		say("Stop the generator before working on it.")
		return
	var skill := String(MDB.MACHINES[m].get("skill", "mechanics"))
	var new_cond := 100.0
	var used := String(pdef["item"])
	if take_from(inventory, used).is_empty():
		used = ""
		var alts: Dictionary = pdef.get("alt", {})
		for alt_id in alts:
			if not take_from(inventory, String(alt_id)).is_empty():
				used = String(alt_id)
				new_cond = minf(float(alts[alt_id]) + 5.0 * skill_level(skill), 95.0)
				break
	if used == "":
		say("You need a %s." % String(DB.ITEMS[pdef["item"]]["name"]).to_lower())
		return
	parts[m][pid] = new_cond
	Sfx.play("reload", null, -2.0)
	if new_cond < 100.0:
		say("Fitted the %s — it'll do (%d %%)." % [String(DB.ITEMS[used]["name"]).to_lower(), int(new_cond)])
	else:
		say("Replaced the %s." % String(pdef["name"]).to_lower())
	add_xp(skill, 10.0)
	_simulate_power(0.0)
	inventory_changed.emit()

## Spares in your inventory for a part: [salvaged, improvised].
func spares_for(m: String, pid: String) -> Array:
	var pdef: Dictionary = MDB.MACHINES[m]["parts"][pid]
	var alt_n := 0
	for alt_id in pdef.get("alt", {}):
		alt_n += count_in(inventory, String(alt_id))
	return [count_in(inventory, String(pdef["item"])), alt_n]

func repair_time(m: String) -> float:
	return 4.0 * (1.0 - 0.1 * skill_level(String(MDB.MACHINES[m].get("skill", "mechanics"))))


# ---------------------------------------------------------------- skills, manuals, crafting (GDD §11)

func skill_level(s: String) -> int:
	return CDB.level_for(float(skills.get(s, 0.0)))

func add_xp(s: String, amount: float) -> void:
	var before := skill_level(s)
	skills[s] = float(skills.get(s, 0.0)) + amount
	var after := skill_level(s)
	if after > before:
		say("%s skill is now level %d." % [String(CDB.SKILLS[s]["name"]), after])

func carry_capacity() -> float:
	return CARRY_CAPACITY + (BACKPACK_BONUS if count_in(inventory, "large_backpack") > 0 else 0.0)

## The most valuable items in your pack, if you carry a lead-lined case.
func lead_shielded() -> Array:
	if count_in(inventory, "lead_case") == 0:
		return []
	var sorted := inventory.duplicate()
	sorted.sort_custom(func(a, b): return float(info(a).get("value", 0)) > float(info(b).get("value", 0)))
	var out: Array = []
	for it in sorted:
		if it["id"] == "lead_case":
			continue
		out.append(it)
		if out.size() >= LEAD_CASE_SLOTS:
			break
	return out

func read_manual(item: Dictionary) -> void:
	var id := String(item["id"])
	if not CDB.MANUALS.has(id):
		return
	if manuals_read.has(id):
		say("You already know this one.")
		return
	manuals_read.append(id)
	var mdef: Dictionary = CDB.MANUALS[id]
	say("You study the %s. New recipes unlocked." % item_name(item).to_lower())
	add_xp(String(mdef["skill"]), float(mdef["xp"]))
	inventory_changed.emit()

func recipe(id: String) -> Dictionary:
	for r in CDB.RECIPES:
		if r["id"] == id:
			return r
	return {}

func craft_time(r: Dictionary) -> float:
	return float(r["time"]) * (1.0 - 0.1 * skill_level(String(r["skill"])))

## "" if you can craft it right now, otherwise the reason you can't.
func craft_blocker(r: Dictionary, at_bench: bool) -> String:
	if r.has("manual") and not manuals_read.has(r["manual"]):
		return "needs the %s" % String(DB.ITEMS[r["manual"]]["name"]).to_lower()
	if skill_level(String(r["skill"])) < int(r["level"]):
		return "needs %s %d" % [String(CDB.SKILLS[r["skill"]]["name"]), int(r["level"])]
	if bool(r["bench"]) and not at_bench:
		return "needs the workbench"
	for id in r["inputs"]:
		if count_in(inventory, String(id)) < int(r["inputs"][id]):
			return "missing materials"
	if r.get("action", "") == "reinforce_door" and door_max_hp >= DOOR_MAX_HP * 2.0:
		return "door fully plated"
	if r.has("action") and r["action"] != "reinforce_door":
		return _gear_blocker(String(r["action"]))
	return ""

func craft(id: String, at_bench: bool) -> void:
	var r := recipe(id)
	if r.is_empty():
		return
	var why := craft_blocker(r, at_bench)
	if why != "":
		say("Can't make that: %s." % why)
		return
	for in_id in r["inputs"]:
		for i in int(r["inputs"][in_id]):
			take_from(inventory, String(in_id))
	match String(r.get("action", "")):
		"reinforce_door":
			door_max_hp += 50.0
			door_hp = minf(door_hp + 50.0, door_max_hp)
			say("Steel plates welded onto the blast door. Door strength %d." % int(door_max_hp))
		"patch_outfit", "repair_mask", "tape":
			_repair_gear(String(r["action"]))
		_:
			for i in int(r.get("count", 1)):
				inventory.append(make_item(String(r["output"])))
			say("Made: %s." % String(r["name"]))
	Sfx.play("reload", null, -4.0)
	add_xp(String(r["skill"]), float(r["xp"]))
	inventory_changed.emit()

func fill_water_tank() -> void:
	var added := 0.0
	for id in ["water_bottle", "water_jug"]:
		while true:
			var w := take_from(inventory, id)
			if w.is_empty():
				break
			bunker_contam += float(w["contam"]) * 0.5
			added += float(info(w)["litres"])
	if added == 0.0:
		say("No water bottles or jugs to pour.")
		return
	water = minf(water + added, WATER_TANK_MAX)
	say("Poured %.0f L into the tank. Tank: %.0f L." % [added, water])
	inventory_changed.emit()

func drink_from_tank() -> void:
	if not machine_working("water"):
		say("The pump won't run (%s)." % machine_status("water").to_lower())
		return
	if water < 0.5:
		say("The tank is empty.")
		return
	if thirst >= 90.0:
		say("You're not thirsty.")
		return
	_draw_water(0.5)
	thirst = minf(thirst + 35.0, 100.0)
	if water_safe():
		say("You drink. Tank: %.1f L." % water)
	else:
		dose += 3.0
		say("The water tastes of metal: the membrane is gone. +3 mSv.")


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
	if not machine_working("water"):
		say("The decon pump won't run: water system %s." % machine_status("water").to_lower())
		return
	if water < cost:
		say("Not enough water for this cycle (%.0f L needed, %.0f L in the tank)." % [cost, water])
		return
	_draw_water(cost)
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

func machine_label(m: String) -> String:
	return "%s — %s  [inspect]" % [String(MDB.MACHINES[m]["name"]), machine_status(m).to_lower()]

func label_breakers() -> String:
	var on: Array[String] = []
	for c in MDB.CIRCUIT_ORDER:
		if breakers[c]:
			on.append(String(MDB.CIRCUITS[c]["name"]).to_lower())
	return "Breaker panel — on: %s  [inspect]" % (", ".join(PackedStringArray(on)) if not on.is_empty() else "nothing")

func label_pantry() -> String:
	return "Pantry — %d rations  [store food / eat]" % food_stock

func status_report() -> String:
	var lines: Array[String] = []
	lines.append("BUNKER STATUS — %s" % clock_text())
	lines.append("")
	lines.append("Generator   %-12s fuel %.1f / %.0f L (~%.0f h)" % [machine_status("generator"), fuel, FUEL_TANK_MAX, fuel / fuel_use_per_hour()])
	lines.append("Battery     %-12s %d %% (cells %d %%)" % [machine_status("battery"), int(battery), int(part("battery", "cells"))])
	lines.append("Air         %-12s CO2 %d %%" % [machine_status("air"), int(co2)])
	lines.append("Water       %-12s %.0f / %.0f L%s" % [machine_status("water"), water, WATER_TANK_MAX, "" if water_safe() else "  UNPURIFIED"])
	var worst := 101.0
	var worst_name := ""
	for m in parts:
		for pid in parts[m]:
			if part(m, pid) < worst:
				worst = part(m, pid)
				worst_name = "%s (%s)" % [String(MDB.MACHINES[m]["parts"][pid]["name"]), String(MDB.MACHINES[m]["name"]).to_lower()]
	lines.append("Most worn   %s %d %%" % [worst_name, int(worst)])
	lines.append("Signature   %s" % ["LOW", "MEDIUM", "HIGH"][clampi(int(signature * 3.0), 0, 2)])
	lines.append("Weather     %s" % weather_report())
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
