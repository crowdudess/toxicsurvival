extends RefCounted
## Bunker machines and their wear parts (GDD §4.3). Pure data — tuning lives here.
##
## Each part: condition 0–100 %, worn while the machine works. A part at 0 % stops the machine.
## "wear" is % per game hour of operation, or % per litre for the water system ("per": "litre").
## "item" is what you replace it with (salvage only — the never-closed-loop rule, GDD §4.4).

const MACHINES := {
	"generator": {
		"name": "Diesel generator",
		"desc": "Charges the battery bank and powers every circuit while it runs.",
		"parts": {
			"spark_plug":  {"name": "Spark plug",  "item": "spark_plug",  "wear": 1.0, "start": 55.0},
			"fuel_filter": {"name": "Fuel filter", "item": "fuel_filter", "wear": 0.6, "start": 70.0},
			"bearing":     {"name": "Main bearing", "item": "bearing",    "wear": 0.3, "start": 80.0},
		},
	},
	"air": {
		"name": "Air filtration",
		"desc": "Scrubs CO2 and fallout from the bunker air. Needs the AIR circuit.",
		"parts": {
			"hepa":      {"name": "HEPA cartridge", "item": "air_cartridge", "wear": 1.39, "start": 42.0},
			"fan_motor": {"name": "Fan motor",      "item": "fan_motor",     "wear": 0.25, "start": 85.0},
			"fan_belt":  {"name": "Fan belt",       "item": "fan_belt",      "wear": 0.7,  "start": 60.0},
		},
	},
	"water": {
		"name": "Water system",
		"desc": "Pump and purifier for the tank. Needs the WATER circuit. Wears with every litre drawn.",
		"parts": {
			"pump_seal": {"name": "Pump seal",       "item": "pump_seal", "wear": 0.15, "per": "litre", "start": 65.0},
			"membrane":  {"name": "Filter membrane", "item": "membrane",  "wear": 0.25, "per": "litre", "start": 70.0},
		},
	},
	"battery": {
		"name": "Battery bank",
		"desc": "Keeps the circuits alive when the generator is off. Worn cells hold less charge.",
		"parts": {
			"cells": {"name": "Battery cells", "item": "battery_cell", "wear": 0.08, "start": 90.0},
		},
	},
}

## Breaker circuits: load in battery-% per game hour when running on battery.
const CIRCUITS := {
	"lights": {"name": "Lights", "load": 1.0},
	"air":    {"name": "Air filtration", "load": 2.0},
	"water":  {"name": "Water pump", "load": 1.0},
}
const CIRCUIT_ORDER := ["lights", "air", "water"]
