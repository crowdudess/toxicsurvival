# Expedition Loop Spec (Phase 0)

> Implements GDD §3, §5, §6.3, §7 at prototype depth. **Every number here is mirrored in `scripts/game.gd` constants** — change both together. All values are first-pass guesses meant to be tuned in playtests.

## 1. Time

| Value | Setting | Why |
|---|---|---|
| Time scale | 1 game day = 1 real hour (`TIME_SCALE = 24`) | Close to the genre norm; a 15-minute trip ≈ 6 game hours, long enough for bunker systems to move noticeably |
| Day starts | 08:00 on day 1 | — |
| Pause | Only the system menu pauses. Inventory, containers, decon and the status board don't | GDD §14.5 |
| Sleep | 8 game hours, simulated in 15-minute steps (machines can fail while you sleep) | Cascades must be possible overnight |

## 2. The filter clock

`filter drain per real second = dust × exertion ÷ (600 × filter life)`

| Factor | Values |
|---|---|
| Dust | **0.5 open air** (baseline); hazard zones add up to +1.5 (clinic), +2.5 (industrial), +1.0 (open hot spot), smooth falloff to the edge |
| Indoors (any roofed building) | dust × 0.4, radiation × 0.6 |
| Exertion | 0.7 idle · 1.0 walking · 2.0 sprinting · +0.5 if Heavy/Overloaded |
| Filter types | improvised ×0.4 (common: houses, garages, ghouls) · standard ×1.0 · **military ×2.0** (rare: clinic, industrial) |
| Swap a filter | `F` fits the best spare (or press "Fit" on a specific one), 3 s, mask open during the swap; moving cancels it; the old filter is discarded |
| No filter / mask open | Full dose rate **and** 0.03 health/s per dust point |

Resulting filter life, walking:

| Where | Improvised | Standard | Military |
|---|---|---|---|
| Open air | 8 min | **20 min** | 40 min |
| Indoors | 20 min | 50 min | 100 min |
| Clinic zone core | 2 min | 5 min | 10 min |
| Industrial core | 1.3 min | 3.3 min | 6.7 min |

**Why this scales to a bigger map:** open travel is cheap enough to cross distance, buildings are breathing stops, and the cost is concentrated in the dangerous zones, which is where the good loot is. Going further means better filters (progression), not a bigger number on every filter. Planned for later: wind direction and weather changing the open-air dust (GDD §8.4), sealed safehouses where you can take the mask off, and vehicles.

## 3. Radiation (Dose)

| Value | Setting |
|---|---|
| Background, open surface | 1.5 mSv per game hour |
| Zone cores | +12 (clinic), +25 (hot spot), +40 (industrial) mSv/h |
| Mask protection | Blocks the inhaled 65% — external 35% always gets through |
| Carried contamination | +0.5 mSv/h per contamination point carried |
| Bunker | `bunker_contamination × 3` mSv/h + carried items |
| Thresholds | 100 warn · **250: max health −1 per 20 mSv above** (capped at −50) · 1000: ongoing damage |

Reference trip: 6 game hours in open air with a mask ≈ 3 mSv. A careful 1-hour dip into the industrial core ≈ 15–20 mSv. Lifetime budget lasts dozens of expeditions if you respect zones and a handful if you don't.

## 4. Contamination

| Rule | Value |
|---|---|
| Item states | clean < 0.05 ≤ contaminated < 0.5 ≤ **HOT** |
| Loot in zones | container contamination = (local rad − background) ÷ 40, ±30% |
| Pick-up while carrying | `rad ÷ 40 × 0.01` per second; porous items ×3 |
| Tracking it inside | Entering the living area dirty: +0.01 bunker contamination/s, plus 0.004/s per contamination point carried |
| Bunker clean-up | −0.05/h with power (filtration), −0.01/h without |
| Quarantine decay | ×e^(−0.03/h) — a HOT item (0.6) is clean again in ~3–4 game days |

## 5. Decon

| Action | Cost | Effect |
|---|---|---|
| Shower (always) | 5 L | Clears the "dirty" flag on the player |
| Wash | 2 L per item | Hard items → clean. Porous items → 40% of their contamination |
| Quarantine | free | To the lead locker; decays over time; retrieve later |
| Discard | free | Gone |
| Defaults | clean → keep · hard → wash · porous < 0.3 → wash · porous ≥ 0.3 → quarantine |

A typical return with 8 dirty items costs ~21 L of water. **Water is the hidden expedition cost**, which makes the water tank a shopping-list item.

## 6. Inventory & weight

| Load (of 20 kg capacity) | State | Effect |
|---|---|---|
| ≤ 50% | Light | Normal, sprint 5.2 m/s |
| ≤ 100% | Loaded | Speed ×0.92 |
| ≤ 130% | Heavy | ×0.75, no sprint, exertion +0.5 (filters drain faster) |
| > 130% | Overloaded | ×0.45, no sprint, exertion +0.5 |

Transfer time per item: `0.4 s + 0.08 s/kg` (a 5 kg fuel can ≈ 0.8 s, a 10.5 kg water jug ≈ 1.2 s). Quick-loot (`Q`) takes 0.6 s per item the bunker currently needs.

## 7. Bunker consumption (what sends you outside)

| System | Rate | Starting stock | Fix |
|---|---|---|---|
| Generator fuel | 0.4 L/game hour | 14 L (~35 h) + 1 can in the locker | Fuel can = 5 L (~12.5 h) |
| Generator wear | 0.5%/h | 80% | Spark plug: +40% (when below 70%) |
| Air cartridge | 1 h/h while powered | 30 h | HEPA cartridge = 72 h |
| CO2 | +5/h with no power or no cartridge, −25/h when filtered | 0 | Above 60%: health loss in the bunker, can't sleep |
| Food | hunger −2.5/h; ration +35 | 4 rations | ~1.7 rations per game day |
| Water | thirst −4/h; a drink is 0.5 L for +35 | 50 L | Bottle +1 L, jug +10 L |

**First failure lands on day 2** (fuel runs out around hour 35 without refuelling). That teaches the loop without any tutorial text.

## 8. Combat (first pass)

| Value | Setting |
|---|---|
| Crowbar | 34 dmg (±15%), 1.8 m reach in a 110° arc, 0.75 s, noise radius 6 m |
| Pistol | 55 dmg, 18 m hitscan (walls and trees block), 0.4 s, **noise radius 40 m**, 8-round magazine, R reload 1.8 s |
| Ghoul | 70 HP (3 crowbar hits or 2 shots), hits 8–14, 30% chance to damage the mask (−20% filter) |
| Ghoul speed | wander 0.9 · investigate 2.2 · chase 3.2 day / 3.9 night (you walk 3.0, sprint 5.2) |
| Ghoul senses | sight 8 m day / 13 m night with line of sight; always notices you within 2.5 m; hears your footsteps (walk 3.5 m, sprint 9 m, +2.5 m when Heavy) |
| Ghoul radiation | up to +10 mSv/h within 4 m |
| Remains | 0–2 items, always HOT (0.55–0.9) — must be quarantined or washed |
| Start | crowbar + pistol (8 rds) carried; chest: 1 magazine, 2 bandages, filter, cloth |

Intent: sprinting away is possible but loud and burns filter; the pistol solves a problem but wakes everything within 40 m.

## 9. Day, night and the flashlight

| Value | Setting |
|---|---|
| Daylight | sunrise ~05:00, noon peak, sunset ~20:30; night is dark blue with a weak moon (surface only; the bunker has its own lights) |
| Ghouls at night (20:00–06:00) | sight 13 m instead of 8 m, chase 3.9 m/s instead of 3.2 |
| Flashlight | starting item; 18 m beam; one battery pair lasts **15 real minutes** lit; flickers below 15% |
| Batteries | starting chest has 2; loot: houses, garages (common), clinic, industrial, ghouls |
| Light at night | a lit flashlight wakes ghouls within 16 m every second (they're drawn to light) |

Intent: night trips are possible but you choose between seeing and being seen.

## 10. Saving

Autosave on returning to the bunker and after sleeping; F5 quicksave, F9 load. One save slot. **Death erases the save** (permadeath, GDD §13.3). The world is rebuilt from the run's seed and only what changed is stored: container contents, ghouls (position, health, dead), ground piles, the blast door, plus all player and bunker state.

## 11. Bunker machines (GDD §4)

Every machine has wear parts (0–100 %). A part at 0 % stops its machine. Parts can only be replaced with salvaged spares, never repaired to new (never-closed-loop rule, GDD §4.4). Below 30 % a part's spare goes on the shopping list. Numbers live in `scripts/machine_db.gd`.

| Machine | Parts (wear while working) | Notes |
|---|---|---|
| Generator | spark plug 1.0 %/h · fuel filter 0.6 %/h · main bearing 0.3 %/h | Fuel tank 40 L; burns 0.4 L/h, up to +50 % with a clogged filter. Bearing < 25 %: louder (signature) and other parts wear 30 % faster. Must be **stopped** to replace parts. Charges the battery 25 %/h. |
| Air filtration | HEPA cartridge 1.39 %/h (72 h) · fan motor 0.25 %/h · fan belt 0.7 %/h | Needs the AIR circuit. Not working → CO2 +5 %/h. |
| Water system | pump seal 0.15 %/litre · membrane 0.25 %/litre | Tank 200 L. Needs the WATER circuit to drink or run decon. Dead membrane = unpurified water (+3 mSv per drink). |
| Battery bank | cells 0.08 %/h while discharging | Max charge = cell condition. Carries the circuits when the generator is off. |

**Breakers** (draw on battery): lights 3 %/h, air 6 %/h, water 3 %/h. All on = 12 %/h ≈ 7.5 h from full.

**Starting state:** spark plug 55 %, fuel filter 70 %, bearing 80 %, HEPA 42 %, fan belt 60 %, membrane 70 %, seal 65 %; 14 L fuel; spare spark plug and fuel can in the locker. The first fuel crisis comes ~day 2, the first worn part ~day 3.

**Radio receiver** (starts in the locker): carried outside, bunker alerts arrive as `[RADIO]` messages. Without it they're logged and read out when you get back ("While you were out…").

**Signature** (0–1): generator running 0.45, +0.25 with a dying bearing, lights on 0.3. At night it draws ghouls within 25 m × signature to prowl around the blockhouse every 6 s. Visible as exhaust smoke from the stack and light up the stairwell. Stop the generator and kill the lights to go dark (and live on battery).

## 12. The bigger world, wind, raiders and the trader

**Map:** 220 × 220 m (was 120). Town around the bunker; **red forest** (NE): 150 dead red pines, 5 hot spots trapped under the canopy, a ranger station; **farm** (SW): farmhouse, barn, silo; **gas station** on the east road (fuel-heavy loot); **raider camp** (NW). 17 ghoul nests. **M** opens the area map; the camp appears on it once you've been within 40 m.

**Wind** (random walk every game hour): open-air dust = 0.5 × (0.6 + 0.8 × strength) → 0.3–0.7. Each radiation zone's plume shifts downwind by 0.6 × radius × strength and grows up to +40 %. Shown as a HUD chip ("WIND NW 29 km/h") and on the map.

**Raiders (Scrappers):** 3 camp guards + a 2-man road patrol (by day; back to camp at night). 90 HP (3 crowbar hits, 2 pistol shots). Sight 20 m by day, 9 m at night (20 m if your flashlight is on). Rifle: 16 m range, every ~1.8 s, 9–16 damage, hit chance 85 % − distance/30 − 20 % if you're moving − 20 % at night (min 12 %); 15 % chance a hit damages your mask. Every shot is a 35 m noise. They flee below 32 HP. Dead raiders drop a gear pile (ammo-heavy). The camp holds 3 well-stocked crates.

**Ghouls vs raiders:** they're enemies. Ghouls hunt whichever living target is closest and noticed (you or a raider) and claw raiders for the same 8–14 damage. Raiders target you first, otherwise any ghoul within 14 m (9 m at night) in sight, and shoot ghouls for 16–26 (hit chance 90 % − distance/30, −10 % at night). Their gunfire is noise, so a firefight draws more ghouls. This keeps running while you're in the bunker, so a raid party can get mauled at your door. One-on-one in the open, an armed raider usually wins; two ghouls usually kill a raider.

**Raids:** raid heat per game hour: generator running +2 by day / +0.8 at night (×1.4 with a dying bearing), lights on at night +1.5, otherwise −1. At 100 (not before day 3) a radio warning goes out and 3 raiders march from the west road to the blast door. They batter it (door 100 HP, ~8 HP/s with three), then take half your fuel, up to 3 rations and 3 random locker items, and leave. An open door skips the battering. Patch the door with scrap metal (+30 each). Sleeping is interrupted when a raid is sent.

**Trader (Mirek):** walks 4 stops (gas station, outside your blockhouse, farm, clinic) at 2 m/s and waits 3 game hours at each; announces himself on the radio. Barter only: he pays 50 % of value (less for contaminated goods: value × (1 − 0.8 × contamination)), sells at 100 %. Credit stays with him. Restocks 8–12 items each morning. Hit him once and he flees for good; kill him and his pack drops.

## 13. Line of sight (fog of war)

Project Zomboid–style vision, everywhere (surface and bunker):
- **View cone** of ~190° in the direction you face with a soft edge (only what's behind you is hidden); a **3.5 m awareness radius** around you ignores the cone (but not walls).
- **Walls, cars, trees and closed doors block sight**: 180 rays around you each frame at chest height (1 m) against static geometry; anything behind the first hit is darkened. Creatures don't block sight.
- **View range:** 34 m by day falling to 8 m at night; your flashlight beam extends it to 18 m within its 18° half-angle. In the bunker: 34 m with the lights circuit on, 6 m in the dark.
- **Unseen creatures aren't drawn** (ghouls, raiders, the trader, bodies). You still hear them. That's what the Geiger counter, footsteps, shrieks and gunshots are for.
- Fogged areas are darkened, not erased (remembered terrain). **F3** toggles it.
- Tech note: `shaders/vision.gdshader` rebuilds each pixel's world position from the depth buffer, which is why 3D MSAA is off in `project.godot`. Godot's Forward+ depth texture isn't readable with MSAA on, and the pixel/posterize filter hides the aliasing anyway.

## 14. Workshop, crafting and skills (GDD §11: repair > craft)

**Where:** field recipes anywhere (**C**); everything else at the **workbench** in the machine room (E). Crafting is a timed action; moving cancels it.

| Recipe | Inputs | Where / requirement |
|---|---|---|
| Bandages ×2 | cloth | anywhere |
| Improvised mask filter (×0.4 life) | 2 cloth, charcoal | anywhere |
| Improvised air filter (HEPA at 40 %) | 3 cloth, 2 charcoal | bench |
| Improvised fan belt (55 %) | 2 rubber | bench |
| Improvised pump seal (50 %) | rubber, scrap | bench, Mechanics 1 |
| Improvised fuel filter (45 %) | 2 cloth, scrap | bench, Mechanics 1 |
| Rewound fan motor (60 %) | 2 scrap, circuit board | bench, Electrics 1, *Electrician's guide* |
| 9 mm magazine | scrap, gunpowder | bench, Mechanics 1, *Reloading manual* |
| Lead-lined case | 4 scrap | bench, Mechanics 1. The 4 most valuable items you carry stop picking up contamination |
| Large backpack (+8 kg) | 4 cloth, scrap | bench |
| Blast door plating (+50, max 200) | 4 scrap | bench, Mechanics 2, *Machinist's handbook* |

**Never closed loop:** spark plugs, bearings, membranes and battery cells can't be made, and improvised stand-ins go into machines at 40–60 % (+5 % per skill level, max 95 %) while a salvaged spare goes in at 100 %.

**Skills** (levels 0–5 at 30 / 80 / 160 / 280 / 450 XP): **Mechanics** (crafting, generator and water repairs), **Electrics** (air filtration and battery repairs), **Medicine** (bandaging). Each level: crafting and repairs 10 % faster, improvised parts +5 %, bandages +4 HP. XP: crafting 6–30, a repair 10, a bandage 5.

**Manuals** (loot): reading one (6 s) unlocks its recipes and gives skill XP. Machinist's handbook (garages, industrial), Electrician's guide (industrial), Field medicine guide (houses, clinic, ranger station), Reloading manual (raider camp). Charcoal: houses, ranger station, barn. Rubber: garages, gas station, barn, industrial. Gunpowder: raider camp and raiders.

## 15. Injuries and the medical bay (GDD §6.1 "Body")

Wounds sit on a body part (head 8 %, torso 25 %, each limb ~17 %) and are listed in the **health panel (H)**.

| Wound | Bleed (HP / game h, untreated) | Infection risk / h | Heals in (treated) | Notes |
|---|---|---|---|---|
| Scratch | 2 | 0.4 % | 12 h | most ghoul hits |
| Laceration | 10 | 1.2 % | 36 h | can be stitched |
| Deep wound | 28 | 2 % | 72 h | can be stitched; slows you on a leg |
| Bite | 12 | 6 % | 60 h | ghouls; +5 mSv |
| Gunshot | 24 | 3 % (+3 % with the bullet in) | 72 h | 60 % keep the bullet; won't heal until it's out |
| Fracture | — | — | 168 h | needs a splint to heal; leg ×0.5 speed (×0.75 splinted), arm ×0.6 melee |

**Sources:** a ghoul hit wounds you 55 % of the time (45 % scratch, 30 % laceration, 15 % bite, 10 % deep). A raider hit is a graze (30 %) or a gunshot wound, sometimes with a fracture.

**Treatment** (timed; Medicine level −10 % each): bandage cuts bleeding to 15 % (dirty after 24 h → change it); stitches (suture kit) cut it to 5 % and double healing speed; disinfectant −25 % infection and ×0.3 future risk; forceps (kept) remove a bullet (−4 HP); splint for fractures; antibiotics: 24 h course, −8 % infection per hour. Stitching in the field needs Medicine 1, bullet removal Medicine 2. **In the medical bay neither needs skill.** A splint can be crafted anywhere (cloth + scrap).

**Infection:** unclean wounds (no or dirty bandage, fallout grime ×1.5) catch it and it grows; a clean wound fights off a mild infection below 30 %. Above 50 %: fever (−2 HP/h). At 100 %: sepsis (−8 HP/h). Wounds don't heal above 40 % infection.

**Healing:** treated wounds heal over the times above, +15 % per Medicine level; **resting on the medical-bay cot (4 h) doubles healing and triples natural health regeneration.** Bleeding, infection and fracture show as HUD tags.

**Medical bay:** a new room east of the machine room. It has the cot (E: health panel + rest), a medical cabinet (2 bandages, 2 disinfectant, a suture kit, forceps, a splint), a sink and an IV stand. Supplies: the clinic (disinfectant, sutures, antibiotics, forceps, splints), ranger station, houses, the trader.

## 16. Weapons

All stats are data in `scripts/item_db.gd`. Each gun keeps its own magazine; **R** reloads the gun in hand with its own ammo (one ammo item = one full magazine). Hotbar: **1** melee · **2** pistol · **3** long gun (press again to cycle).

| Weapon | Damage | Range | Fire rate | Noise | Magazine / ammo | Where |
|---|---|---|---|---|---|---|
| Crowbar | 34 | 1.8 m | 0.75 s | 6 m | — | start |
| Machete | 40 | 1.9 m | 0.6 s | 4 m | — | farmhouse, ranger station, garages |
| Sledgehammer | 75 | 2.1 m | 1.4 s | 9 m | — (4.5 kg) | barn, garages |
| Pistol | 55 | 18 m, 2° spread | 0.4 s | 40 m | 8 · 9 mm magazine | start, police, garages, raiders |
| Pump shotgun | 7 × 16 (falls off past 6 m, down to 25 %) | 14 m, 7° spread | 0.9 s | 55 m | 6 · 12-gauge shells | police, farmhouse, raider drops |
| Hunting rifle | 110 (one-shots a ghoul) | 34 m, 0.4° | 1.4 s | 65 m | 5 · .308 rounds | barn, ranger station, raider drops |
| Assault rifle | 28, **full auto** (spread grows +0.7° per shot, up to +8°) | 24 m, 2.5° | 0.11 s | 50 m | 30 · 7.62 magazine | police armory, raider camp (rare) |

Guns don't degrade yet.

### Combat (Zomboid-style)

- **Aim = hold right-click (or Ctrl).** You raise the weapon, walk at half speed, can't sprint, and turn to face the cursor. **Guns only fire while aimed.**
- **Aiming takes time.** A gun starts unsteady (+9° of spread, +5° for the shotgun) and steadies over its *aim* time: pistol 0.45 s, shotgun 0.7, assault rifle 0.8, hunting rifle 1.1. Walking caps it at 55 % steady and adds 1.5°. Each shot throws the aim back (*recoil*: rifle 0.8, shotgun 0.55, pistol 0.3, AR 0.1). The **crosshair** at the cursor is four ticks whose gap is the true spread at that distance: they close in as you steady and go red → yellow → green. A drop line marks the ground below the aim point, and the rounds left in the magazine show beside it (EMPTY in red).
- **Not aiming = close combat.** A melee weapon swings (crowbar 30 % knockdown, machete 10 %, sledgehammer 70 % and hits 2 enemies). A gun becomes a club: butt-stroke for 8–14 damage, 55 % knockdown, otherwise a stagger back. Empty hands shove (45 % knockdown). Shoves and bashes hit up to two enemies.
- **Knockdown and stomp.** A ghoul knocked flat lies for 1.6–3 s, can't attack, and bullets fly over it. Melee blows on it do double damage; with a gun or empty hands you **stomp** it (26–34). If you don't finish it, it gets up. Raiders don't fall; they only stagger and can't shoot while staggered.
- **Broken arm.** Aim time ×2.2 (×1.6 splinted), multiplied per broken arm; deep or gunshot arm wounds ×1.25. +3° of permanent shake (1.5° splinted). Recoil ×1.5. Melee and shoves do ×0.6 damage and knock down less; melee swings are 25 % slower. A broken leg weakens your stomp.

**Raiders** carry a rifle (16 m, 9–16 damage) or a shotgun (9 m, 14–30 damage up close, very accurate inside 5 m): guards rifle/shotgun/rifle, the patrol one of each, raid parties lead with a shotgun. A dead raider drops his gun 18 % of the time and its ammo 50 %.

**Police station** (town, north of the road): gun locker, evidence locker, desk, armory cage: pistol and shotgun ammo, shotguns, rarely an assault rifle. A ghoul nests at its door.

**Ammo:** loot, raiders and Mirek (shells, .308, 7.62). With the *Reloading manual* at the workbench: 9 mm (scrap + gunpowder), shells (scrap + gunpowder + cloth), .308 (scrap + 2 gunpowder, Mechanics 2).

### Stamina (endurance)

A 0–100 bar under Health. **Sprinting** burns 7/s (×1.4 when Heavy or Overloaded). **Swings** cost: machete 5, crowbar 7, sledgehammer 14; shove 5, butt-stroke 6, stomp 6 (×1.3 when Heavy). Guns cost nothing to fire. **Recovery:** 6/s standing, 3.5 walking, 3 aiming. Halved when starving or parched (<15), ×0.8 breathing through the gas mask on the surface, ×0.7 when Heavy, ×0.75 below 40 health. Sleep refills it.

| Level | Stamina | Melee/shove speed | Damage | Knockdown power | Aim time / shake | Ghoul drags you down |
|---|---|---|---|---|---|---|
| Fresh | 60+ | ×1 | ×1 | ×1 | ×1 / — | never |
| Winded | 35–60 | ×1.15 slower | ×0.95 | ×0.85 | ×1 / — | 8 % per hit |
| Exhausted | 15–35 | ×1.4 slower | ×0.8 | ×0.6 | ×1.3 / +1° | 20 % per hit |
| Spent | <15 | ×1.8 slower, 25 % of swings miss | ×0.6 | ×0.3 | ×1.6 / +2.5° | 35 % per hit |

Below 15 you **can't sprint** until you're back above 30, and you walk at 85 %. **Dragged down:** you lie helpless for 1.5 s (can't move, attack or aim), then get up. The mask breathing gets heavier as you tire. HUD: the bar changes colour (amber → yellow → orange → red), with a WINDED / EXHAUSTED / SPENT chip.

## 17. Worn gear: masks crack, suits tear

You wear one **mask** and one **outfit**. Each has a condition (0–100 %); outfits also count **holes**. Both appear under WORN in the inventory (condition bar, state, Take off). On the HUD, chips show MASK CRACKED / LEAKING / BROKEN / NO MASK and SUIT TORN. You start in a civil gas mask and a rubberized NBC suit.

| Gear | Tough | Seal (fallout kept off skin) | Armour (claws stopped, intact) | Where |
|---|---|---|---|---|
| Civil gas mask | 1.0 | — | — | start, clinic, police, houses, Mirek |
| Military gas mask | 1.6 | — | — | police, ranger station, raider camp |
| Rubberized NBC suit | 0.8 | 90 % | 10 % | start, clinic, ranger station, Mirek |
| Canvas work overalls | 1.2 | 40 % | 25 % | garages, barn, farm, houses |
| Leather coat and chaps | 1.6 | 30 % | 50 % | raiders, raider camp, farmhouse |

**Hits.** Every ghoul claw and raider bullet that lands picks a spot. Claws hit the head 20 % of the time, bullets 10 %.
- **Head → mask.** A bullet takes 50–110 ÷ tough off, so a civil mask usually shatters in one shot. A claw takes 12–25 ÷ tough.
- **Body → outfit.** A bullet takes 4–9 and always punches a hole (pierced). A claw takes 6–14 and tears a hole 60 % ÷ tough of the time. Armour × condition is the chance a claw doesn't break the skin (a third of that for bullets). If it holds, you take 40 % of the damage (50 % for a bullet) and no wound.

**Mask leaks.** At 70 %+ condition it's sealed. Below that, a share of each breath (up to 85 %) bypasses the filter: more inhaled dose, and you choke on the dust. At 0 % it's destroyed: no protection, and you can't fit filters to it.

**Suit breaches.** Seal = base × condition − 8 % per hole. Whatever isn't sealed adds 20 % of the area's dose rate as skin dose.

**Repairs.**
- **Duct tape** (field, 4 s, Tape button): a mask crack +20 % (up to 65 %), or 2 holes closed and +10 % (up to 80 %).
- **Patch outfit** at the bench (cloth + rubber): +35 % (up to 95 %), all holes closed.
- **Repair gas mask** at the bench (rubber + scrap, Mechanics 1): +45 % (up to 90 %). A destroyed mask can't be repaired.

**Swapping.** Wear a found mask (4 s; on the surface you breathe raw air while it's off) or outfit (8 s). The old one goes into your bag. Worn gear counts half its weight.

**Item tooltips.** Hovering any item (inventory, containers, the WORN rows, the trader) shows its stats compared with what you use in that slot: the weapon in hand (or the one you carry for that slot), the worn mask or outfit, or another filter. **Green** = better, **red** = worse, **yellow** = the same, with the difference (▲/▼). Lower is better for swing time, spread, aim time, recoil, reload, stamina cost, noise, leak, holes and weight.

## 18. Phase 0 kill test

Playtest question: *after the first 20 minutes, does the tester voluntarily go on a second trip?* Track per session: number of trips, deaths and causes, filter left on return, decon water spent, items discarded. If testers return with > 50% filter every time, filters are too generous; if most deaths are "choked on dust", the HUD warning is too weak.
