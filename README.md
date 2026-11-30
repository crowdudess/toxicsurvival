# Toxic Survival (working title)

An isometric nuclear-apocalypse survival game about keeping an underground bunker alive.
Solo project, **Godot 4.3+**, PC / Steam.

- Design: [`docs/GDD.md`](docs/GDD.md)
- Phase 0 tuning numbers: [`docs/specs/expedition_loop.md`](docs/specs/expedition_loop.md)

## Phase 0 grey-box prototype

Everything is built from code with primitive shapes. There is no imported art yet. A post-process shader (`shaders/post.gdshader`) gives the grey-box its look and will unify free asset packs later.

**Run:** open the folder in Godot 4.3 or newer (Forward+ renderer) and press F5.

**Controls**

| Key | Action |
|---|---|
| WASD / arrows | Move (camera-relative) |
| Shift | Sprint (not when Heavy). Drains your filter 2× |
| E | Use / search |
| I or Tab | Inventory (the world keeps running) |
| Q | Grab everything the bunker needs from a container (★ items) |
| F | Swap mask filter (3 s, mask open) |
| Esc | Close panels |

**The loop to test**
1. Read the **status board**, then grab a spare filter and the fuel can from the **storage locker**.
2. Use the **stairs** in the airlock (E) to climb out through the blast door. Scavenge the houses, garages, clinic (contaminated) and industrial site (hot) before your filter runs out.
3. Back at the entrance, press E to open the **blast door** and E again to walk down the stairs. Then use the **decon station** (it costs water), then refuel the **generator**, fill the **water tank** and stock the **pantry**.
4. The generator runs dry around day 2 if you ignore it. Watch what fails after that.

## Project layout

```
scenes/main.tscn          entry scene (just runs scripts/main.gd)
scripts/game.gd           autoload: all state + simulation (bunker, needs, dose, decon)
scripts/item_db.gd        items and loot tables (data only)
scripts/main.gd           builds world/camera/UI, routes input, per-frame exposure
scripts/world_builder.gd  procedural grey-box bunker + surface
scripts/player.gd         movement, timed actions
scripts/interactable.gd   anything usable with E
scripts/geiger.gd         procedural Geiger-counter audio
scripts/ui/               HUD, inventory panel, decon panel
```
