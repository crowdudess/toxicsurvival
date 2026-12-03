extends RefCounted
## Recipes, skills and manuals (GDD §11: repair > craft). Pure data.
##
## A recipe: inputs {item: count}; output item (or an "action" applied directly);
## "bench" = needs the workbench; "skill"/"level" = minimum skill; "manual" = must have read it.
## Improvised parts go into machines at reduced condition (see machine_db "alt").

const SKILLS := {
	"mechanics": {"name": "Mechanics"},
	"electrics": {"name": "Electrics"},
	"medicine":  {"name": "Medicine"},
}
## XP needed for levels 1..5
const LEVEL_XP := [30, 80, 160, 280, 450]

const MANUALS := {
	"manual_mechanics": {"skill": "mechanics", "xp": 40},
	"manual_electrics": {"skill": "electrics", "xp": 40},
	"manual_medicine":  {"skill": "medicine", "xp": 40},
	"manual_reloading": {"skill": "mechanics", "xp": 25},
}

const CATEGORY_ORDER := ["Medical", "Filters", "Machine parts", "Ammo", "Gear", "Bunker"]

const RECIPES := [
	{"id": "bandage", "name": "Bandages ×2", "cat": "Medical", "inputs": {"cloth": 1},
		"output": "bandage", "count": 2, "time": 4.0, "bench": false, "skill": "medicine", "level": 0, "xp": 6},
	{"id": "splint", "name": "Splint", "cat": "Medical", "inputs": {"cloth": 1, "scrap": 1},
		"output": "splint", "count": 1, "time": 5.0, "bench": false, "skill": "medicine", "level": 0, "xp": 5},
	{"id": "improvised_filter", "name": "Improvised mask filter", "cat": "Filters", "inputs": {"cloth": 2, "charcoal": 1},
		"output": "improvised_filter", "count": 1, "time": 6.0, "bench": false, "skill": "mechanics", "level": 0, "xp": 6},
	{"id": "hepa_improvised", "name": "Improvised air filter (HEPA, ~40 %)", "cat": "Filters", "inputs": {"cloth": 3, "charcoal": 2},
		"output": "hepa_improvised", "count": 1, "time": 10.0, "bench": true, "skill": "mechanics", "level": 0, "xp": 10},
	{"id": "fan_belt_improvised", "name": "Improvised fan belt (~55 %)", "cat": "Machine parts", "inputs": {"rubber": 2},
		"output": "fan_belt_improvised", "count": 1, "time": 8.0, "bench": true, "skill": "mechanics", "level": 0, "xp": 10},
	{"id": "seal_improvised", "name": "Improvised pump seal (~50 %)", "cat": "Machine parts", "inputs": {"rubber": 1, "scrap": 1},
		"output": "seal_improvised", "count": 1, "time": 8.0, "bench": true, "skill": "mechanics", "level": 1, "xp": 12},
	{"id": "fuel_filter_improvised", "name": "Improvised fuel filter (~45 %)", "cat": "Machine parts", "inputs": {"cloth": 2, "scrap": 1},
		"output": "fuel_filter_improvised", "count": 1, "time": 8.0, "bench": true, "skill": "mechanics", "level": 1, "xp": 12},
	{"id": "motor_rewound", "name": "Rewound fan motor (~60 %)", "cat": "Machine parts", "inputs": {"scrap": 2, "circuit_board": 1},
		"output": "motor_rewound", "count": 1, "time": 14.0, "bench": true, "skill": "electrics", "level": 1, "manual": "manual_electrics", "xp": 20},
	{"id": "ammo_reload", "name": "9 mm magazine (reloaded)", "cat": "Ammo", "inputs": {"scrap": 1, "gunpowder": 1},
		"output": "ammo_box", "count": 1, "time": 10.0, "bench": true, "skill": "mechanics", "level": 1, "manual": "manual_reloading", "xp": 12},
	{"id": "shells_reload", "name": "12-gauge shells (hand-loaded)", "cat": "Ammo", "inputs": {"scrap": 1, "gunpowder": 1, "cloth": 1},
		"output": "shells", "count": 1, "time": 10.0, "bench": true, "skill": "mechanics", "level": 1, "manual": "manual_reloading", "xp": 12},
	{"id": "rifle_reload", "name": ".308 rounds (hand-loaded)", "cat": "Ammo", "inputs": {"scrap": 1, "gunpowder": 2},
		"output": "rifle_ammo", "count": 1, "time": 12.0, "bench": true, "skill": "mechanics", "level": 2, "manual": "manual_reloading", "xp": 15},
	{"id": "lead_case", "name": "Lead-lined case", "cat": "Gear", "inputs": {"scrap": 4},
		"output": "lead_case", "count": 1, "time": 12.0, "bench": true, "skill": "mechanics", "level": 1, "xp": 18},
	{"id": "large_backpack", "name": "Large backpack (+8 kg)", "cat": "Gear", "inputs": {"cloth": 4, "scrap": 1},
		"output": "large_backpack", "count": 1, "time": 12.0, "bench": true, "skill": "mechanics", "level": 0, "xp": 15},
	{"id": "tape_patch", "name": "Tape up mask crack / suit rips", "cat": "Gear", "inputs": {"duct_tape": 1},
		"action": "tape", "time": 4.0, "bench": false, "skill": "mechanics", "level": 0, "xp": 4},
	{"id": "patch_outfit", "name": "Patch outfit (glue + patches)", "cat": "Gear", "inputs": {"cloth": 1, "rubber": 1},
		"action": "patch_outfit", "time": 10.0, "bench": true, "skill": "mechanics", "level": 0, "xp": 10},
	{"id": "repair_mask", "name": "Repair gas mask (gasket + visor)", "cat": "Gear", "inputs": {"rubber": 1, "scrap": 1},
		"action": "repair_mask", "time": 12.0, "bench": true, "skill": "mechanics", "level": 1, "xp": 14},
	{"id": "door_plating", "name": "Blast door plating (+50 door)", "cat": "Bunker", "inputs": {"scrap": 4},
		"action": "reinforce_door", "time": 15.0, "bench": true, "skill": "mechanics", "level": 2, "manual": "manual_mechanics", "xp": 30},
]


static func level_for(xp: float) -> int:
	var lvl := 0
	for t in LEVEL_XP:
		if xp >= t:
			lvl += 1
	return lvl


static func next_level_xp(xp: float) -> int:
	for t in LEVEL_XP:
		if xp < t:
			return t
	return -1
