extends RefCounted
## Item definitions and loot tables. Pure data: adding an item never needs new code.
## weight in kg; porous items absorb contamination deeply (washing only partly cleans them).

const ITEMS := {
	"ration":        {"name": "Canned ration",        "weight": 0.5,  "porous": false, "kind": "food", "value": 6},
	"hound_meat":    {"name": "Hound meat",           "weight": 0.8,  "porous": true,  "kind": "food", "value": 3},
	"water_bottle":  {"name": "Water bottle (1 L)",   "weight": 1.0,  "porous": false, "kind": "water", "value": 5, "litres": 1.0},
	"water_jug":     {"name": "Water jug (10 L)",     "weight": 10.5, "porous": false, "kind": "water", "value": 30, "litres": 10.0},
	"fuel_can":      {"name": "Fuel can (5 L)",       "weight": 5.0,  "porous": false, "kind": "fuel", "value": 30},
	# Mask filters: "life" multiplies FILTER_LIFE_SEC (standard = 1.0)
	"improvised_filter": {"name": "Improvised filter (cloth + charcoal)", "weight": 0.2, "porous": true, "kind": "mask_filter", "value": 8, "life": 0.4},
	"mask_filter":   {"name": "Mask filter",          "weight": 0.3,  "porous": true,  "kind": "mask_filter", "value": 25, "life": 1.0},
	"military_filter": {"name": "Military NBC filter", "weight": 0.35, "porous": true, "kind": "mask_filter", "value": 60, "life": 2.0},
	"air_cartridge": {"name": "HEPA cartridge",       "weight": 2.0,  "porous": true,  "kind": "air_cartridge", "value": 40},
	"spark_plug":    {"name": "Spark plug",           "weight": 0.1,  "porous": false, "kind": "part", "value": 15},
	"fuel_filter":   {"name": "Fuel filter",          "weight": 0.3,  "porous": true,  "kind": "part", "value": 18},
	"bearing":       {"name": "Bearing",              "weight": 0.6,  "porous": false, "kind": "part", "value": 30},
	"fan_motor":     {"name": "Fan motor",            "weight": 2.5,  "porous": false, "kind": "part", "value": 45},
	"fan_belt":      {"name": "Fan belt",             "weight": 0.2,  "porous": false, "kind": "part", "value": 15},
	"pump_seal":     {"name": "Pump seal kit",        "weight": 0.1,  "porous": false, "kind": "part", "value": 20},
	"membrane":      {"name": "Filter membrane",      "weight": 0.4,  "porous": true,  "kind": "part", "value": 35},
	"battery_cell":  {"name": "Battery cells (set)",  "weight": 6.0,  "porous": false, "kind": "part", "value": 70},
	# Crafting materials, manuals, improvised parts and crafted gear
	"charcoal":      {"name": "Charcoal",             "weight": 0.3,  "porous": true,  "kind": "material", "value": 3},
	"rubber":        {"name": "Rubber scraps",        "weight": 0.4,  "porous": false, "kind": "material", "value": 4},
	"gunpowder":     {"name": "Gunpowder tin",        "weight": 0.2,  "porous": false, "kind": "material", "value": 15},
	"manual_mechanics": {"name": "Machinist's handbook", "weight": 0.6, "porous": true, "kind": "manual", "value": 35},
	"manual_electrics": {"name": "Electrician's guide",  "weight": 0.5, "porous": true, "kind": "manual", "value": 35},
	"manual_medicine":  {"name": "Field medicine guide", "weight": 0.4, "porous": true, "kind": "manual", "value": 30},
	"manual_reloading": {"name": "Reloading manual",     "weight": 0.3, "porous": true, "kind": "manual", "value": 40},
	"hepa_improvised":  {"name": "Improvised air filter",  "weight": 1.2, "porous": true,  "kind": "part", "value": 12},
	"fan_belt_improvised": {"name": "Improvised fan belt", "weight": 0.2, "porous": false, "kind": "part", "value": 6},
	"seal_improvised":  {"name": "Improvised pump seal",   "weight": 0.2, "porous": false, "kind": "part", "value": 7},
	"fuel_filter_improvised": {"name": "Improvised fuel filter", "weight": 0.4, "porous": true, "kind": "part", "value": 6},
	"motor_rewound":    {"name": "Rewound fan motor",      "weight": 2.5, "porous": false, "kind": "part", "value": 25},
	"lead_case":        {"name": "Lead-lined case",        "weight": 3.0, "porous": false, "kind": "gear", "value": 25},
	"large_backpack":   {"name": "Large backpack",         "weight": 1.2, "porous": true,  "kind": "gear", "value": 30},
	"radio":         {"name": "Radio receiver",       "weight": 0.6,  "porous": false, "kind": "tool", "value": 30},
	"circuit_board": {"name": "Circuit board",        "weight": 0.3,  "porous": false, "kind": "part", "value": 25},
	"disinfectant":  {"name": "Disinfectant",         "weight": 0.3,  "porous": false, "kind": "medsupply", "value": 12},
	"suture_kit":    {"name": "Suture kit",           "weight": 0.1,  "porous": false, "kind": "medsupply", "value": 18},
	"forceps":       {"name": "Forceps",              "weight": 0.1,  "porous": false, "kind": "medsupply", "value": 20},
	"antibiotics":   {"name": "Antibiotics",          "weight": 0.05, "porous": false, "kind": "medsupply", "value": 55},
	"splint":        {"name": "Splint",               "weight": 0.5,  "porous": true,  "kind": "medsupply", "value": 8},
	"bandage":       {"name": "Bandage",              "weight": 0.1,  "porous": true,  "kind": "med", "value": 6},
	"scrap":         {"name": "Scrap metal",          "weight": 2.0,  "porous": false, "kind": "material", "value": 4},
	"cloth":         {"name": "Cloth",                "weight": 0.4,  "porous": true,  "kind": "material", "value": 2},
	"book":          {"name": "Paperback book",       "weight": 0.4,  "porous": true,  "kind": "comfort", "value": 3},
	# Weapons: damage per hit, range in m, cooldown in s, noise radius in m (wakes ghouls),
	# knock = chance to knock a ghoul down, hits = how many enemies one swing can connect with
	"crowbar":       {"name": "Crowbar",              "weight": 1.8,  "porous": false, "kind": "melee", "slot": "melee", "value": 20,
		"damage": 34.0, "range": 1.8, "cooldown": 0.75, "noise": 6.0, "knock": 0.3, "hits": 1, "stamina": 7.0},
	"machete":       {"name": "Machete",              "weight": 1.0,  "porous": false, "kind": "melee", "value": 25,
		"damage": 40.0, "range": 1.9, "cooldown": 0.6, "noise": 4.0, "slot": "melee", "knock": 0.1, "hits": 1, "stamina": 5.0},
	"sledgehammer":  {"name": "Sledgehammer",         "weight": 4.5,  "porous": false, "kind": "melee", "value": 30,
		"damage": 75.0, "range": 2.1, "cooldown": 1.4, "noise": 9.0, "slot": "melee", "knock": 0.7, "hits": 2, "stamina": 14.0},
	# Guns: damage per pellet/bullet, range m, spread degrees, cooldown s, noise radius m,
	# aim = seconds of holding right-click to steady fully, recoil = aim lost per shot, bash = butt-stroke damage,
	# mag = rounds per magazine, ammo = the item a reload consumes, falloff = metres before damage drops
	"pistol":        {"name": "Pistol (9 mm)",        "weight": 1.0,  "porous": false, "kind": "gun", "value": 80,
		"damage": 55.0, "range": 18.0, "spread": 2.0, "cooldown": 0.4, "noise": 40.0,
		"mag": 8, "ammo": "ammo_box", "reload": 1.8, "slot": "sidearm", "aim": 0.45, "recoil": 0.3, "bash": 8.0},
	"shotgun":       {"name": "Pump shotgun",         "weight": 3.4,  "porous": false, "kind": "gun", "value": 100,
		"damage": 16.0, "pellets": 7, "range": 14.0, "spread": 7.0, "falloff": 6.0, "cooldown": 0.9, "noise": 55.0,
		"mag": 6, "ammo": "shells", "reload": 2.6, "slot": "long", "aim": 0.7, "recoil": 0.55, "bash": 14.0},
	"hunting_rifle": {"name": "Hunting rifle (.308)", "weight": 3.8,  "porous": false, "kind": "gun", "value": 120,
		"damage": 110.0, "range": 34.0, "spread": 0.4, "cooldown": 1.4, "noise": 65.0,
		"mag": 5, "ammo": "rifle_ammo", "reload": 2.8, "slot": "long", "aim": 1.1, "recoil": 0.8, "bash": 14.0},
	"assault_rifle": {"name": "Assault rifle (7.62)", "weight": 3.6,  "porous": false, "kind": "gun", "value": 180,
		"damage": 28.0, "range": 24.0, "spread": 2.5, "cooldown": 0.11, "noise": 50.0, "auto": true,
		"mag": 30, "ammo": "ar_mag", "reload": 2.2, "slot": "long", "aim": 0.8, "recoil": 0.1, "bash": 12.0},
	"ammo_box":      {"name": "9 mm magazine (8 rds)", "weight": 0.25, "porous": false, "kind": "ammo", "value": 20},
	"shells":        {"name": "12-gauge shells (6)",   "weight": 0.3,  "porous": false, "kind": "ammo", "value": 20},
	"rifle_ammo":    {"name": ".308 rounds (5)",       "weight": 0.25, "porous": false, "kind": "ammo", "value": 25},
	"ar_mag":        {"name": "7.62 magazine (30 rds)", "weight": 0.5, "porous": false, "kind": "ammo", "value": 45},
	"flashlight":    {"name": "Flashlight",           "weight": 0.4,  "porous": false, "kind": "tool", "value": 15},
	"battery":       {"name": "Batteries (pair)",     "weight": 0.1,  "porous": false, "kind": "battery", "value": 8},
	"duct_tape":     {"name": "Duct tape",            "weight": 0.2,  "porous": false, "kind": "material", "value": 8},
	# Worn gear (Game.worn): one mask and one outfit. Each item carries its own "cond" (0-100) and
	# "holes". tough = how well it shrugs off damage; seal = share of fallout kept off your skin when
	# intact; armor = chance (intact) that a claw doesn't break the skin (bullets: a third of that).
	"gas_mask":      {"name": "Civil gas mask",       "weight": 0.8,  "porous": false, "kind": "wear", "slot": "mask", "value": 40, "tough": 1.0},
	"military_mask": {"name": "Military gas mask",    "weight": 0.9,  "porous": false, "kind": "wear", "slot": "mask", "value": 90, "tough": 1.6},
	"nbc_suit":      {"name": "Rubberized NBC suit",  "weight": 3.0,  "porous": false, "kind": "wear", "slot": "outfit", "value": 60,
		"seal": 0.9, "armor": 0.1, "tough": 0.8},
	"work_overalls": {"name": "Canvas work overalls", "weight": 1.6,  "porous": true,  "kind": "wear", "slot": "outfit", "value": 15,
		"seal": 0.4, "armor": 0.25, "tough": 1.2},
	"leather_coat":  {"name": "Leather coat and chaps", "weight": 2.6, "porous": false, "kind": "wear", "slot": "outfit", "value": 45,
		"seal": 0.3, "armor": 0.5, "tough": 1.6},
}

## [item_id, weight] pairs per building type.
const LOOT_TABLES := {
	"house":      [["ration", 4], ["water_bottle", 3], ["cloth", 3], ["book", 2], ["bandage", 2], ["mask_filter", 1], ["improvised_filter", 2], ["battery", 2], ["pump_seal", 1], ["charcoal", 2], ["manual_medicine", 1], ["disinfectant", 1], ["duct_tape", 1], ["work_overalls", 1], ["gas_mask", 1]],
	"garage":     [["fuel_can", 3], ["scrap", 4], ["spark_plug", 2], ["water_jug", 1], ["mask_filter", 1], ["improvised_filter", 1], ["ammo_box", 1], ["battery", 2], ["fuel_filter", 2], ["fan_belt", 2], ["bearing", 1], ["rubber", 3], ["manual_mechanics", 1], ["sledgehammer", 1], ["machete", 1], ["duct_tape", 2], ["work_overalls", 2]],
	"clinic":     [["bandage", 4], ["mask_filter", 3], ["military_filter", 1], ["air_cartridge", 1], ["water_bottle", 2], ["battery", 1], ["membrane", 1], ["manual_medicine", 1], ["disinfectant", 3], ["suture_kit", 2], ["antibiotics", 1], ["forceps", 1], ["splint", 1], ["gas_mask", 2], ["nbc_suit", 1]],
	"industrial": [["air_cartridge", 3], ["circuit_board", 2], ["scrap", 4], ["spark_plug", 2], ["fuel_can", 2], ["water_jug", 1], ["ammo_box", 1], ["military_filter", 1], ["battery", 1], ["bearing", 2], ["fan_motor", 1], ["pump_seal", 2], ["membrane", 1], ["battery_cell", 1], ["rubber", 2], ["manual_electrics", 1], ["manual_mechanics", 1], ["duct_tape", 1], ["work_overalls", 1], ["gas_mask", 1]],
	"police":     [["ammo_box", 4], ["shells", 4], ["shotgun", 2], ["pistol", 1], ["rifle_ammo", 1], ["ar_mag", 1], ["assault_rifle", 1], ["bandage", 2], ["flashlight", 1], ["battery", 2], ["gas_mask", 1], ["military_mask", 1], ["duct_tape", 1]],
	"farmhouse":  [["ration", 4], ["water_bottle", 3], ["cloth", 3], ["shells", 3], ["shotgun", 2], ["rifle_ammo", 1], ["machete", 1], ["charcoal", 1], ["work_overalls", 1], ["leather_coat", 1], ["duct_tape", 1]],
	"ranger":     [["mask_filter", 2], ["military_filter", 1], ["battery", 3], ["bandage", 3], ["ration", 3], ["water_bottle", 2], ["radio", 1], ["ammo_box", 1], ["charcoal", 3], ["manual_medicine", 1], ["disinfectant", 1], ["suture_kit", 1], ["antibiotics", 1], ["hunting_rifle", 1], ["rifle_ammo", 3], ["machete", 1], ["military_mask", 1], ["nbc_suit", 1]],
	"gas_station": [["fuel_can", 5], ["water_bottle", 3], ["ration", 2], ["battery", 2], ["fuel_filter", 2], ["spark_plug", 2], ["rubber", 3], ["shells", 1], ["duct_tape", 2]],
	"barn":       [["scrap", 4], ["fan_belt", 2], ["bearing", 1], ["fuel_can", 2], ["cloth", 3], ["water_jug", 1], ["charcoal", 3], ["rubber", 2], ["hunting_rifle", 1], ["rifle_ammo", 2], ["sledgehammer", 1], ["work_overalls", 1], ["duct_tape", 1]],
	"raider_camp": [["ammo_box", 4], ["fuel_can", 2], ["mask_filter", 2], ["military_filter", 1], ["bandage", 2], ["ration", 3], ["spark_plug", 1], ["bearing", 1], ["battery", 2], ["gunpowder", 3], ["manual_reloading", 1], ["assault_rifle", 1], ["ar_mag", 2], ["shells", 2], ["rifle_ammo", 2], ["leather_coat", 2], ["military_mask", 1], ["duct_tape", 2]],
	"raider":     [["gunpowder", 1], ["shells", 1], ["rifle_ammo", 1], ["ammo_box", 3], ["ration", 2], ["bandage", 2], ["mask_filter", 1], ["battery", 1], ["scrap", 1], ["leather_coat", 1], ["duct_tape", 1]],
	"trader":     [["mask_filter", 4], ["military_filter", 1], ["improvised_filter", 2], ["battery", 3], ["ammo_box", 3], ["bandage", 3], ["ration", 3], ["water_bottle", 2], ["spark_plug", 2], ["fuel_filter", 2], ["fan_belt", 2], ["bearing", 1], ["pump_seal", 1], ["membrane", 1], ["air_cartridge", 1], ["fuel_can", 1], ["radio", 1], ["disinfectant", 2], ["suture_kit", 1], ["antibiotics", 1], ["shells", 2], ["rifle_ammo", 2], ["ar_mag", 1], ["gas_mask", 1], ["duct_tape", 2], ["nbc_suit", 1]],
	"hound":      [["hound_meat", 6], ["cloth", 1]],
	"ghoul":      [["cloth", 3], ["ration", 1], ["improvised_filter", 1], ["ammo_box", 1], ["bandage", 1], ["battery", 1]],
}

const CONTAINER_NAMES := {
	"house":      ["Kitchen cupboard", "Wardrobe", "Desk", "Pantry shelf"],
	"garage":     ["Toolbox", "Workbench", "Metal shelf", "Jerrycan rack"],
	"clinic":     ["Medicine cabinet", "Supply shelf", "Filing cabinet"],
	"ranger":     ["Ranger's locker", "Gun cabinet", "Supply shelf"],
	"gas_station": ["Shop counter", "Storeroom shelf", "Fuel cabinet"],
	"barn":       ["Hay loft crate", "Tool rack", "Feed bin"],
	"police":     ["Gun locker", "Evidence locker", "Duty desk", "Armory cage"],
	"farmhouse":  ["Gun cabinet", "Kitchen cupboard", "Wardrobe", "Cellar shelf"],
	"industrial": ["Parts bin", "Staff locker", "Shipping crate", "Maintenance cage"],
}


static func roll(table: String, count: int, rng: RandomNumberGenerator) -> Array:
	var entries: Array = LOOT_TABLES[table]
	var total := 0
	for e in entries:
		total += int(e[1])
	var out: Array = []
	for i in count:
		var r := rng.randi_range(1, total)
		for e in entries:
			r -= int(e[1])
			if r <= 0:
				out.append(String(e[0]))
				break
	return out
