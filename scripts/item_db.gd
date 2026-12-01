extends RefCounted
## Item definitions and loot tables. Pure data: adding an item never needs new code.
## weight in kg; porous items absorb contamination deeply (washing only partly cleans them).

const ITEMS := {
	"ration":        {"name": "Canned ration",        "weight": 0.5,  "porous": false, "kind": "food"},
	"water_bottle":  {"name": "Water bottle (1 L)",   "weight": 1.0,  "porous": false, "kind": "water", "litres": 1.0},
	"water_jug":     {"name": "Water jug (10 L)",     "weight": 10.5, "porous": false, "kind": "water", "litres": 10.0},
	"fuel_can":      {"name": "Fuel can (5 L)",       "weight": 5.0,  "porous": false, "kind": "fuel"},
	# Mask filters: "life" multiplies FILTER_LIFE_SEC (standard = 1.0)
	"improvised_filter": {"name": "Improvised filter (cloth + charcoal)", "weight": 0.2, "porous": true, "kind": "mask_filter", "life": 0.4},
	"mask_filter":   {"name": "Mask filter",          "weight": 0.3,  "porous": true,  "kind": "mask_filter", "life": 1.0},
	"military_filter": {"name": "Military NBC filter", "weight": 0.35, "porous": true, "kind": "mask_filter", "life": 2.0},
	"air_cartridge": {"name": "HEPA cartridge",       "weight": 2.0,  "porous": true,  "kind": "air_cartridge"},
	"spark_plug":    {"name": "Spark plug",           "weight": 0.1,  "porous": false, "kind": "part"},
	"fuel_filter":   {"name": "Fuel filter",          "weight": 0.3,  "porous": true,  "kind": "part"},
	"bearing":       {"name": "Bearing",              "weight": 0.6,  "porous": false, "kind": "part"},
	"fan_motor":     {"name": "Fan motor",            "weight": 2.5,  "porous": false, "kind": "part"},
	"fan_belt":      {"name": "Fan belt",             "weight": 0.2,  "porous": false, "kind": "part"},
	"pump_seal":     {"name": "Pump seal kit",        "weight": 0.1,  "porous": false, "kind": "part"},
	"membrane":      {"name": "Filter membrane",      "weight": 0.4,  "porous": true,  "kind": "part"},
	"battery_cell":  {"name": "Battery cells (set)",  "weight": 6.0,  "porous": false, "kind": "part"},
	"radio":         {"name": "Radio receiver",       "weight": 0.6,  "porous": false, "kind": "tool"},
	"circuit_board": {"name": "Circuit board",        "weight": 0.3,  "porous": false, "kind": "part"},
	"bandage":       {"name": "Bandage",              "weight": 0.1,  "porous": true,  "kind": "med"},
	"scrap":         {"name": "Scrap metal",          "weight": 2.0,  "porous": false, "kind": "material"},
	"cloth":         {"name": "Cloth",                "weight": 0.4,  "porous": true,  "kind": "material"},
	"book":          {"name": "Paperback book",       "weight": 0.4,  "porous": true,  "kind": "comfort"},
	# Weapons: damage per hit, range in m, cooldown in s, noise radius in m (wakes ghouls)
	"crowbar":       {"name": "Crowbar",              "weight": 1.8,  "porous": false, "kind": "melee",
		"damage": 34.0, "range": 1.8, "cooldown": 0.75, "noise": 6.0},
	"pistol":        {"name": "Pistol (9 mm)",        "weight": 1.0,  "porous": false, "kind": "gun",
		"damage": 55.0, "range": 18.0, "cooldown": 0.4, "noise": 40.0},
	"ammo_box":      {"name": "9 mm magazine (8 rds)", "weight": 0.25, "porous": false, "kind": "ammo"},
	"flashlight":    {"name": "Flashlight",           "weight": 0.4,  "porous": false, "kind": "tool"},
	"battery":       {"name": "Batteries (pair)",     "weight": 0.1,  "porous": false, "kind": "battery"},
}

## [item_id, weight] pairs per building type.
const LOOT_TABLES := {
	"house":      [["ration", 4], ["water_bottle", 3], ["cloth", 3], ["book", 2], ["bandage", 2], ["mask_filter", 1], ["improvised_filter", 2], ["battery", 2], ["pump_seal", 1]],
	"garage":     [["fuel_can", 3], ["scrap", 4], ["spark_plug", 2], ["water_jug", 1], ["mask_filter", 1], ["improvised_filter", 1], ["ammo_box", 1], ["battery", 2], ["fuel_filter", 2], ["fan_belt", 2], ["bearing", 1]],
	"clinic":     [["bandage", 4], ["mask_filter", 3], ["military_filter", 1], ["air_cartridge", 1], ["water_bottle", 2], ["battery", 1], ["membrane", 1]],
	"industrial": [["air_cartridge", 3], ["circuit_board", 2], ["scrap", 4], ["spark_plug", 2], ["fuel_can", 2], ["water_jug", 1], ["ammo_box", 1], ["military_filter", 1], ["battery", 1], ["bearing", 2], ["fan_motor", 1], ["pump_seal", 2], ["membrane", 1], ["battery_cell", 1]],
	"ghoul":      [["cloth", 3], ["ration", 1], ["improvised_filter", 1], ["ammo_box", 1], ["bandage", 1], ["battery", 1]],
}

const CONTAINER_NAMES := {
	"house":      ["Kitchen cupboard", "Wardrobe", "Desk", "Pantry shelf"],
	"garage":     ["Toolbox", "Workbench", "Metal shelf", "Jerrycan rack"],
	"clinic":     ["Medicine cabinet", "Supply shelf", "Filing cabinet"],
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
