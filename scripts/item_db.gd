extends RefCounted
## Item definitions and loot tables. Pure data: adding an item never needs new code.
## weight in kg; porous items absorb contamination deeply (washing only partly cleans them).

const ITEMS := {
	"ration":        {"name": "Canned ration",        "weight": 0.5,  "porous": false, "kind": "food", "value": 6},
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
	# Weapons: damage per hit, range in m, cooldown in s, noise radius in m (wakes ghouls)
	"crowbar":       {"name": "Crowbar",              "weight": 1.8,  "porous": false, "kind": "melee", "value": 20,
		"damage": 34.0, "range": 1.8, "cooldown": 0.75, "noise": 6.0},
	"pistol":        {"name": "Pistol (9 mm)",        "weight": 1.0,  "porous": false, "kind": "gun", "value": 80,
		"damage": 55.0, "range": 18.0, "cooldown": 0.4, "noise": 40.0},
	"ammo_box":      {"name": "9 mm magazine (8 rds)", "weight": 0.25, "porous": false, "kind": "ammo", "value": 20},
	"flashlight":    {"name": "Flashlight",           "weight": 0.4,  "porous": false, "kind": "tool", "value": 15},
	"battery":       {"name": "Batteries (pair)",     "weight": 0.1,  "porous": false, "kind": "battery", "value": 8},
}

## [item_id, weight] pairs per building type.
const LOOT_TABLES := {
	"house":      [["ration", 4], ["water_bottle", 3], ["cloth", 3], ["book", 2], ["bandage", 2], ["mask_filter", 1], ["improvised_filter", 2], ["battery", 2], ["pump_seal", 1], ["charcoal", 2], ["manual_medicine", 1], ["disinfectant", 1]],
	"garage":     [["fuel_can", 3], ["scrap", 4], ["spark_plug", 2], ["water_jug", 1], ["mask_filter", 1], ["improvised_filter", 1], ["ammo_box", 1], ["battery", 2], ["fuel_filter", 2], ["fan_belt", 2], ["bearing", 1], ["rubber", 3], ["manual_mechanics", 1]],
	"clinic":     [["bandage", 4], ["mask_filter", 3], ["military_filter", 1], ["air_cartridge", 1], ["water_bottle", 2], ["battery", 1], ["membrane", 1], ["manual_medicine", 1], ["disinfectant", 3], ["suture_kit", 2], ["antibiotics", 1], ["forceps", 1], ["splint", 1]],
	"industrial": [["air_cartridge", 3], ["circuit_board", 2], ["scrap", 4], ["spark_plug", 2], ["fuel_can", 2], ["water_jug", 1], ["ammo_box", 1], ["military_filter", 1], ["battery", 1], ["bearing", 2], ["fan_motor", 1], ["pump_seal", 2], ["membrane", 1], ["battery_cell", 1], ["rubber", 2], ["manual_electrics", 1], ["manual_mechanics", 1]],
	"ranger":     [["mask_filter", 2], ["military_filter", 1], ["battery", 3], ["bandage", 3], ["ration", 3], ["water_bottle", 2], ["radio", 1], ["ammo_box", 1], ["charcoal", 3], ["manual_medicine", 1], ["disinfectant", 1], ["suture_kit", 1], ["antibiotics", 1]],
	"gas_station": [["fuel_can", 5], ["water_bottle", 3], ["ration", 2], ["battery", 2], ["fuel_filter", 2], ["spark_plug", 2], ["rubber", 3]],
	"barn":       [["scrap", 4], ["fan_belt", 2], ["bearing", 1], ["fuel_can", 2], ["cloth", 3], ["water_jug", 1], ["charcoal", 3], ["rubber", 2]],
	"raider_camp": [["ammo_box", 4], ["fuel_can", 2], ["mask_filter", 2], ["military_filter", 1], ["bandage", 2], ["ration", 3], ["spark_plug", 1], ["bearing", 1], ["battery", 2], ["gunpowder", 3], ["manual_reloading", 1]],
	"raider":     [["gunpowder", 1], ["ammo_box", 4], ["ration", 2], ["bandage", 2], ["mask_filter", 1], ["battery", 1], ["scrap", 1]],
	"trader":     [["mask_filter", 4], ["military_filter", 1], ["improvised_filter", 2], ["battery", 3], ["ammo_box", 3], ["bandage", 3], ["ration", 3], ["water_bottle", 2], ["spark_plug", 2], ["fuel_filter", 2], ["fan_belt", 2], ["bearing", 1], ["pump_seal", 1], ["membrane", 1], ["air_cartridge", 1], ["fuel_can", 1], ["radio", 1], ["disinfectant", 2], ["suture_kit", 1], ["antibiotics", 1]],
	"ghoul":      [["cloth", 3], ["ration", 1], ["improvised_filter", 1], ["ammo_box", 1], ["bandage", 1], ["battery", 1]],
}

const CONTAINER_NAMES := {
	"house":      ["Kitchen cupboard", "Wardrobe", "Desk", "Pantry shelf"],
	"garage":     ["Toolbox", "Workbench", "Metal shelf", "Jerrycan rack"],
	"clinic":     ["Medicine cabinet", "Supply shelf", "Filing cabinet"],
	"ranger":     ["Ranger's locker", "Gun cabinet", "Supply shelf"],
	"gas_station": ["Shop counter", "Storeroom shelf", "Fuel cabinet"],
	"barn":       ["Hay loft crate", "Tool rack", "Feed bin"],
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
