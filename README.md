# Toxic Survival (working title)

An isometric nuclear-apocalypse survival game about keeping an underground bunker alive.
Solo project, **Godot 4.3+**, PC / Steam.

- Design: [`docs/GDD.md`](docs/GDD.md)
- Phase 0 tuning numbers: [`docs/specs/expedition_loop.md`](docs/specs/expedition_loop.md)

## Screenshots

| | |
|---|---|
| ![Bunker](docs/screenshots/01_bunker_living_area.png) | ![Blockhouse](docs/screenshots/05_surface_blockhouse.png) |
| ![Inventory](docs/screenshots/02_inventory_equipment_chest.png) | ![Decon](docs/screenshots/10_decontamination.png) |

Regenerate them with `tools/capture_screenshots.gd` (see the comment at the top of the file).

## Phase 0 grey-box prototype

Everything is built from code with primitive shapes. There is no imported art yet. A post-process shader (`shaders/post.gdshader`) gives the grey-box its look and will unify free asset packs later.

**Run:** open the folder in Godot 4.3 or newer (Forward+ renderer) and press F5.

**Tests** (exit code 0 = pass):
- `godot --headless --path . -s res://tools/test_save_and_paths.gd`: save/load round trip and ghoul pathfinding
- `godot --headless --path . -s res://tools/test_bunker_systems.gd`: machine wear, fuel, battery, breakers, water, radio, signature
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_weapons.gd`: every gun, ammo and reloads, full-auto, aiming, shove/knockdown/stomp, broken-arm aim, hotbar, raider weapons
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_stamina.gd`: sprint drain and lockout, swing costs, tired = slower/weaker, dragged down when spent, sleep, save
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_gear.gd`: masks crack/shatter and leak, suits tear and get holed, armour, tape/patch/repair, swapping, save
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_injuries.gd`: wounds, bleeding, infection, bullets, fractures, medical bay
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_crafting.gd`: recipes, workbench, manuals, skills, improvised parts, gear
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_world_npcs.gd`: wind, trader route and barter, raider combat, a full raid
- `godot --headless --path . --fixed-fps 60 -s res://tools/test_weather_hounds.gd`: weather effects, forecasts and radio, rain collector, save; hound scent on the wind, pack chase, bites, fear of gunshots, carcasses, save

**Controls**

| Key | Action |
|---|---|
| WASD / arrows | Move (camera-relative) |
| Shift | Sprint (not when Heavy). Drains your filter 2× |
| E | Use / search |
| I or Tab | Inventory (the world keeps running) |
| Q | Grab everything the bunker needs from a container (★ items) |
| F | Swap mask filter (3 s, mask open) |
| Right click / Ctrl (hold) | Aim: raise the weapon, creep at half speed, face the cursor; a gun shows a crosshair that closes in and goes red → yellow → green as it steadies, with the rounds left beside it |
| Left click / Space | While aiming a gun: shoot (hold for full auto). Melee weapon: swing. Not aiming with a gun or empty hands: shove / butt-stroke; on a ghoul lying at your feet: stomp |
| 1 / 2 / 3 | Melee / pistol / long gun (press again to cycle if you carry several) |
| R | Reload the gun in hand (each gun uses its own ammo) |
| H | Health panel: wounds and treatment (E at the medical cot in the bunker) |
| L | Flashlight on/off (loads new batteries if the old ones are dead) |
| C | Crafting (also E at the workbench in the machine room) |
| M | Area map |
| F3 | Toggle line-of-sight fog |
| F5 / F9 | Save / load (also autosaves when you return to the bunker and when you sleep) |
| Esc | Close panels |
| [ / ] | Darker / brighter |
| F2 | Toggle the retro filter (pixelation, posterize) |

**The loop to test**
1. You start with a **crowbar** (in hand) and a **pistol** (8 rounds). Read the **status board**, then grab spare ammo and bandages from the **equipment chest** by the decon door, and the fuel can and spare filter from the **storage locker**.
2. Walk west through the decon chamber to the entry room and take the **stairs** (E). You come up inside the **blockhouse**; its roof hides while you're inside. Open the **blast door** (E) and go out.
3. Avoid or fight the **ghouls**. They wander near their nests, hear footsteps (sprinting is loud, gunshots very loud), see further at night, and are radioactive up close. Their hits can crack your mask. Scavenge the houses, garages, clinic (contaminated) and industrial site (hot) before your filter runs out. Building roofs hide when you walk in.
4. Come back into the blockhouse and take the stairs down (E). The living-area door is **locked while you're dirty**: use the **decontamination shower** (it costs water). The door unlocks automatically when the cycle ends.
5. Press E on any machine to inspect it: tank gauges, every part's condition (green → red) and hours left, and Replace buttons for spares you carry. Keep the **generator** fuelled (stop it to change parts), watch the **battery bank**, use the **breaker panel** to stretch the battery, fill the **water system** and stock the **pantry**. Take the **radio** from the locker so you hear bunker alerts outside.
6. The generator runs dry around day 2 if you ignore it. Watch what fails after that.

**Weather** (HUD chip; the forecast shows in the bunker, on the status board, and over the radio if you carry one)
- **Clear and calm**: the cleanest air, but the generator's exhaust plume is easy to see (raid heat ×1.35).
- **Overcast**: neutral. Visibility is a little lower.
- **Fallout rain**: the air is cleaner (dust ×0.45), but fallout soaks through anything that doesn't seal: more skin dose, and cloth and filters pick up contamination twice as fast. It muffles footsteps, washes out your scent and fills the water tank through the rain collector.
- **Dust storm**: filters clog 2.6× faster and you see about 7 m. Ghouls, raiders and hounds see less than half as far, and the storm hides the bunker's plume. It's the time to slip past the raider camp, if your filters can take it.
- Weather builds up and dies down over half an hour. The radio warns an hour before rain or a storm.

**Ash hounds** (three packs on the open ground at the map's edges)
- They hunt by **scent carried on the wind**: downwind of you they smell you from up to ~35 m, upwind only from 8 m. Walls don't block a smell, and rain washes your scent out.
- One hound that finds you brings the pack. They run faster than you sprint, bite (mostly the legs), break off, circle and come again. Two at your feet can drag a tired body down.
- They're cowards: a **gunshot** close by scatters the pack, and killing one or badly hurting it sends the rest running. They come back when their nerve returns. Footsteps and swings don't scare them.
- A carcass gives **hound meat**: food, but contaminated. Wash it in the decon station first.

## Project layout

```
scenes/main.tscn          entry scene (just runs scripts/main.gd)
scripts/game.gd           autoload: all state + simulation (bunker, needs, dose, decon)
scripts/item_db.gd        items and loot tables (data only)
scripts/machine_db.gd     bunker machines, wear parts and circuits (data only)
scripts/crafting_db.gd    recipes, skills, manuals (data only)
scripts/main.gd           builds world/camera/UI, routes input, per-frame exposure
scripts/world_builder.gd  procedural grey-box bunker + surface
scripts/player.gd         movement, timed actions
scripts/interactable.gd   anything usable with E
scripts/ghoul.gd          ghoul AI: wander / investigate noise / chase / attack, navmesh pathing
scripts/hound.gd          ash-hound pack AI: scent on the wind, pack alert, hit-and-run bites, fear and flight
scripts/raider.gd         raider AI: guard / patrol / raid, ranged combat, flee
scripts/trader.gd         wandering trader: route, radio announcements, stock
scripts/sfx.gd            autoload: sound effects (placeholders from tools/synth_sounds.py)
tools/                    screenshot capture, engine tests, sound synthesizer
scripts/geiger.gd         procedural Geiger-counter audio
scripts/ui/               HUD, inventory panel, decon panel
```
