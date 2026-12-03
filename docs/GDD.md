# HALF-LIFE OF A HOME — Game Design Document (v0.3, Vision Draft)

> Working title only. Alternatives: *Dosimeter*, *Below the Ash*, *Seal & Return*.
> Status: **Vision draft.** This document sets the direction, the pillars, the critical design calls and the roadmap. Systems are specified to the depth needed to prototype, not to ship. Numbers are starting values to be tuned, not commitments.

### Decisions Log
| Date | Decision | Impact |
|---|---|---|
| v0.2 | **Engine: Godot 4** | Tech architecture in §17.1 |
| v0.2 | **Team: solo developer** | Roadmap fully rescoped (§17); multiplayer cut |
| v0.2 | **Single-player only** | §15 closed |
| v0.2 | **No pause in inventory** — the world keeps running | Real-time inventory rules (§14.5) |
| v0.2 | **Companions: yes** — a dog (field) + one survivor (bunker) | New §20 |
| v0.2 | **Story with an ending** | New §21; replaces the old "light narrative" stance |
| v0.3 | **Setting: fictional Cold-War Central-European region** | §2.4 confirmed |
| v0.3 | **Art: grey-box from code now, free CC0 packs + custom later** | §17.3 |
| v0.3 | **Companions can die** (store-visible toggle) | §20.2 |
| v0.3 | **Platform: PC / Steam** | Controller and Steam Deck become post-launch nice-to-haves (§14.4) |
| v0.3 | **Phase 0 prototype started** | `README.md`, `docs/specs/expedition_loop.md` |
| v0.3 | **Weather + ash hounds in the prototype** | `scripts/game.gd` (weather), `scripts/hound.gd`; README |

---

## 0. Executive Summary

An isometric, systems-driven survival game set after a nuclear war. You live in an underground bunker that keeps you alive and slowly fails. Every machine in it eats consumables you can only find on the surface. You go up, scavenge against a clock set by your mask filter, carry back what you can, decontaminate, and use what you found to keep the bunker running and push further out.

**One-line pitch:** *Project Zomboid's depth, but your house is a life-support machine and the air outside is the enemy.*

**The design thesis in one sentence:** the world slowly gets *safer* (radiation decays) while it gets *poorer* (nearby loot runs out), so the player is always pushed outward into new, unknown, partially-healed territory.

---

## 1. Critical Review of the Original Concept

You asked me to challenge the concept. These are the problems I see in the brief as written, and the decision I'm proposing for each. The rest of the document is built on these decisions.

| # | Problem in the brief | Why it's a problem | Proposed fix |
|---|---|---|---|
| 1 | **Too many overlapping meters** (radiation, contamination, infection, temperature, hunger, thirst, fatigue, sleep, health, injuries) | Players can't reason about 10 bars. Radiation, contamination and infection overlap heavily and will feel like the same punishment three times. | Collapse into **3 player-facing layers**: *Needs* (food, water, rest), *Body* (wounds + illness, Zomboid-style per-body-part), *Dose* (radiation as a unique, long-term resource). Contamination is a property of **items and clothing**, not a player meter. "Fatigue" and "sleep" merge into **Rest**. |
| 2 | **Decontamination risks becoming busywork** | A ritual you perform 200 times must be fast or it becomes the thing reviews complain about. | Decon is **one decision screen, not a minigame**. The interesting choice is *what to keep, what to clean, what to burn* — not clicking each item. Upgrades automate it. See §5. |
| 3 | **"The bunker can't sustain itself forever" isn't enforced by anything** | Every base-builder hits the moment where the player is self-sufficient and the game dies. Hydroponics + solar + water recycler = no reason to leave. | **Nothing in the bunker is fully closed-loop.** Every machine has a *wear part* that can only be salvaged, not crafted from scratch (filter media, bearings, seals, circuit boards). Late game, you can make these more efficient, never infinite. See §4.4. |
| 4 | **Ghouls + mutants risk making it "a zombie game with a Geiger counter"** | A horde of shambling humanoids is exactly Zomboid. It would kill your identity on the store page. | **No hordes.** Ghouls are *territorial, light- and heat-seeking, ecology-bound* creatures, few in number, each encounter dangerous. The pressure comes from the *environment* first, creatures second, humans third. See §9. |
| 5 | **Raiders as "random hostile spawns"** | Contradicts your own "enemies part of the world" goal. | Raiders are **factions with territory, needs and memory**, and the key mechanic is that they can **find your bunker** through your **Signature** (exhaust, heat, noise, light, tracks, radio). See §9.4 — this is one of the game's strongest hooks. |
| 6 | **Procedural world with many biomes** | Procedural iso worlds with hand-feel are extremely expensive; Zomboid's map is hand-built over a decade. | **One hand-authored region** (~ a county), with procedural *loot, damage states, hazard placement, and faction placement* on top. Biomes are *zones* of that one map. See §8. |
| 7 | **Feature list is a decade of work** | Zomboid has been in development since 2011. A small team trying to match its breadth will ship nothing. | Ruthless scope: one bunker, one region, ~5 zones, 3 creature types, 2–3 factions at 1.0. The roadmap (§17) is built around a 4–6 week greybox prototype → playable loop → vertical slice → Early Access. |
| 8 | **Multiplayer listed as a possibility** | It doubles netcode/QA cost and fights the core fantasy (solitude, one bunker, one life). | **Not at launch.** Architect the simulation to be deterministic and server-authoritative-friendly so 2–4 player co-op is possible post-1.0 if sales justify it. See §15. |

---

## 2. Vision & Design Pillars

### 2.1 Fantasy
*You are the last caretaker of a machine that keeps you alive. Every trip outside is a bet you make with your lungs.*

### 2.2 The Four Pillars
Every feature must serve at least one pillar. If it serves none, it's cut.

1. **The Bunker Breathes** — The bunker is a living system of interdependent machines. Its hum, its failures, its upgrades are the emotional core. You don't *own* a base; you *keep it alive*.
2. **Every Breath Has a Cost** — The surface is hostile even when empty. Air, fallout and weather are the primary antagonists. Your filter is your clock.
3. **What You Carry Home** — Expeditions are judged by what you bring back, not what you kill. Weight, contamination and risk turn every pickup into a decision.
4. **The World Remembers** — Factions, creatures and the environment react to what you do: the noise you make, the tracks you leave, the exhaust plume over your vent.

### 2.3 Anti-pillars (what this game is NOT)
- Not a horde/zombie game. No wave defense.
- Not a power fantasy shooter. Combat is short, lethal and avoidable.
- Not a colony sim. One survivor, one dog, one bunker-mate (§20). No recruiting, no managing 20 NPCs.
- Not a crafting-tree grind. Few recipes, deep repair.

### 2.4 Tone & Original Visual Identity
Zomboid looks like suburban 1993 Kentucky, warm and mundane. We differentiate hard:

- **Setting:** a fictional Cold-War-era industrial region (late-1980s tech, alt-history). Brutalist concrete, civil-defence signage, analogue machinery, CRTs, Bakelite, paper manuals. Not American-suburban by default — a fictional Central-European/North-Atlantic blend gives an instantly different silhouette from Zomboid and Fallout.
- **Two palettes, one per world:**
  - *Bunker:* warm sodium/amber light, green phosphor screens, oily metal, red emergency strobes on failure. Cozy-claustrophobic.
  - *Surface:* desaturated ash-grey and sick teal, low sun through particulate haze, falling ash particles, long shadows. Colour only appears as danger (yellow hazard paint, red ghoul eyes, green glow of hot zones) and as *pre-war memory* (faded posters, a child's toy).
- **Signature visual device: the fallout haze.** Airborne contamination is visible as drifting volumetric dust. Players learn to *read the air*. This is our "fog" equivalent and the thing screenshots get recognised by.
- **Signature audio device: the Geiger counter.** It's the primary radiation UI. Clicks before numbers.
- **Rendering recommendation:** 3D low-poly models with a fixed isometric camera, pixel-snapped/posterized post-processing, hand-painted textures. Cheaper than 8-direction sprite animation (Zomboid's approach) for a small team, enables real lighting and the haze effect, and allows clothing/gear to be visibly layered on the character.

---

## 3. Core Gameplay Loop

### 3.1 The loops, nested

```
MOMENT (seconds)    : look → listen (geiger) → decide → act (loot / avoid / fight)
EXPEDITION (20–60m) : plan → gear up → surface → scavenge on the filter clock → return → decon
CYCLE (days)        : maintain bunker → spend loot on repair/upgrade → unlock farther/hotter zones
CAMPAIGN (weeks)    : radiation decays, nearby loot depletes, factions shift, seasons turn → push outward
```

### 3.2 The expedition loop in detail
1. **Assess** — Bunker status board shows which systems are short on what. This *generates the shopping list*. (A failing water pump = "I need a seal kit." That's your quest. No quest system needed.)
2. **Plan** — Map table: choose destination, check known hazards, weather forecast (radio), estimated filter time.
3. **Gear up** — Choose mask, filters, suit, weapon, containers. Weight vs protection vs carry capacity is the first big decision.
4. **Surface** — Airlock. Time starts burning.
5. **Scavenge** — Search buildings, read the air, avoid or deal with threats. Every pickup costs weight and may be contaminated.
6. **Turn-back point** — The key tension moment: filter at 40%, backpack nearly full, you hear something in the next building. Push or return?
7. **Return** — Carrying more makes you slower and louder. The return trip is where greed is punished.
8. **Decontaminate** — Decide what to keep, clean, store in the cold room, or discard.
9. **Invest** — Repair, craft, upgrade. See the bunker visibly improve.
10. **Rest** — Sleep, eat, heal, listen to the radio (story/lore/faction hooks, weather).

### 3.3 Why this loop works
- It's the extraction-shooter tension (*Tarkov*, *Hunt*) without PvP: you risk what you carry.
- The bunker's needs generate goals organically, so we don't need a quest system.
- The filter clock gives expeditions a natural length and a self-imposed difficulty dial.

### 3.4 Risk
- **Repetition.** If every expedition feels the same, the loop dies by hour 15. Countered by: world changes over time (§8.3), faction events, weather, deeper zones, and dynamic signature-driven raids that bring the danger *to* the bunker.

---

## 4. Bunker Construction & Management

### 4.1 How it works
The bunker is a grid of **excavated cells** underground. You start with a small pre-war shelter (airlock, decon, one living room, a generator nook, a water tank). You expand by **excavating** (time + tools + shoring materials) and **fitting out** rooms.

- **Rooms are defined by what's in them**, not by a room-type label (like RimWorld). A room with a workbench + tool rack + lighting is a Workshop and gets workshop bonuses.
- **Utilities are physical networks** you route: power cables, water pipes, air ducts. Three overlay views (power / water / air) like a simplified *Oxygen Not Included*, but in iso and much smaller in scale.
- **Machines are objects with internal parts** (see 4.3).

### 4.2 Core systems (launch scope)

| System | Consumes | Produces | Wear part (salvage-only) | Failure consequence |
|---|---|---|---|---|
| **Generator** (diesel → later multi-fuel) | Fuel, oil | Power, heat, noise, exhaust | Spark plugs, injectors, bearings | Power out → cascade |
| **Battery bank** | Power | Stored power | Cells degrade | Shorter outage buffer |
| **Air filtration + ventilation** | Power, filter cartridges | Clean air, positive pressure | HEPA/carbon cartridges, fan motor | CO₂ buildup, contamination seepage |
| **Water** (well pump / rain collector → filter → tank) | Power, filter media | Potable water | Membranes, seals | Dirty water → illness |
| **Heating** (generator waste-heat, then stove) | Fuel / power | Heat | Heat exchanger | Cold → rest penalty, freezing pipes |
| **Food storage** (pantry → cold room → freezer) | Power (freezer) | Slows spoilage | Compressor | Spoilage |
| **Hydroponics** (mid-game) | Power, water, nutrients, seeds | Partial food | Grow lights, pump | Crop loss |
| **Medical bay** | Medical supplies | Healing, surgery, rad treatment | — | — |
| **Workshop** | Materials | Repairs, crafting | Tool wear | — |
| **Security** (periscope camera, motion sensors, hatch locks, later turrets-no; traps-yes) | Power | Warning, delay | Sensors | Surprise raid |
| **Radio room** | Power | Weather, faction chatter, trade | Valves/tubes | Lose info |

### 4.3 Machine model — depth without micromanagement
Each machine has **Condition (0–100%)** and **2–4 named parts**. Condition degrades with use; each part has its own wear. When a part fails, the machine degrades or stops.

- **Inspect** a machine to see parts and estimated life ("Fan bearing: ~6 days").
- **Maintenance** (cheap: oil, cleaning) slows wear. **Repair** (needs the part) restores.
- The **Status Board** in the bunker summarises everything in one screen. The player never has to walk to each machine to know its state — they walk there to *fix* it.

### 4.4 The "never closed-loop" rule
This is the single most important economy rule in the game.

- Every machine eventually needs a part that **can only be salvaged** (or traded).
- Upgrades improve **efficiency** (a better filter lasts 3× longer; a better generator burns 40% less fuel) but never reach zero.
- Result: the late-game player still goes out — but for rarer parts, farther away, in more dangerous zones. The loop scales instead of dying.

### 4.5 Cascading failure (designed, not random)
Failures chain along the networks, and the chains are **readable**:
`Fuel runs out → generator stops → battery drains (warning at 25%) → ventilation off → CO₂ rises (headache, then rest penalty) → freezer off → food clock starts.`

Rules that keep cascades fun, not cruel:
- **Always a warning window** proportional to severity. Nothing critical fails instantly while you're away without an earlier signal.
- **Away-from-bunker alerts** via a wrist/handheld radio receiver item (upgradable range).
- **Triage, not doom:** you can manually prioritise circuits (breaker panel) — cut the freezer to keep air running. That's a meaningful decision.

### 4.6 Bunker Signature — the bunker's tie to the outside world
Everything the bunker does leaks to the surface:
- Generator → **noise + exhaust plume** (visible at distance, worse in calm weather).
- Heating → **thermal bloom** (snow melts over your bunker in winter — visible).
- Lights at the hatch → **light**.
- Your footprints in ash/snow → **tracks** that lead home.
- Radio transmitting → **radio signature**.

Signature raises the chance factions/creatures discover the bunker. Players can invest in **mufflers, exhaust scrubbers, insulation, decoy vents, hidden hatches**. This creates the core tension *comfort vs stealth* and makes the bunker part of the world map, not a safe menu screen.

### 4.7 Visual evolution
The starting shelter is cramped, dark, damp — dripping water, flickering light. Upgrades are visible: tiled floors, painted walls, warm lamps, plants under grow lights, posters, a record player. **The player should feel the bunker becoming a home.** This is a big retention driver; budget art for it.

### 4.8 Problems & mitigations
- *Optimisers will design a "perfect" bunker and get bored.* → Signature + raids + wear keep it dynamic; late-game structural events (flooding, cave-ins after quakes) force adaptation.
- *Network routing can become fiddly.* → Snap-to-grid conduits, auto-route suggestions, overlay view. Keep networks to three (power/water/air).
- *Base-building UI in iso is hard (occlusion).* → Cutaway levels, wall-fade, a dedicated build camera.

---

## 5. Decontamination

### 5.1 Design goal
Make it the **ritual that marks the end of an expedition** — like unloading the car after a shopping trip — with one real decision inside it, and get faster as you progress.

### 5.2 How it works
**Contamination is a value on items and clothing**, from *Clean* → *Dusted* → *Contaminated* → *Hot*.
- Items pick it up from the environment (fallout zones, rain, contact with hot surfaces/creatures).
- **Porous items** (cloth, food, paper, filters) absorb it deeply. **Hard items** (metal, plastic, glass, sealed cans) can be wiped/washed.
- Contaminated items carried into clean areas **shed contamination** onto the room, slowly raising its level, which raises your Dose while you live there. Dirty bunker = slow poison.

**The Decon Screen** (on entering the decon room):
Your inventory is auto-sorted into four columns:
1. **Clean** → passes through.
2. **Washable** → goes to the shower/wash station queue (costs water + time + detergent).
3. **Deep contaminated** → choose: *Quarantine locker* (lead-lined storage — contamination decays over in-game days), *Strip & salvage* (break down into clean components, losing some), or *Discard* (outside dump).
4. **Clothing/suit** → hang in the dirty rack (decays), wash, or discard.

Player confirms with one button. A short animation plays (shower, scrub, hissing air) — **2–5 seconds, skippable after the first few times.**

**Layout (prototype):** entry room (stairs, quarantine locker) → **decon chamber** (its own room with the shower) → an **automatic door** to the living area. The door stays locked while you're dirty and unlocks on its own when the cycle finishes. A red or green light above it shows its state. From the clean side it always opens.

### 5.3 Why it's interesting rather than tedious
- **The decision is economic:** that rare circuit board is *Hot*. Wash costs 10 L of your scarce water. Quarantine takes 4 days. Do you need it now?
- **Water budget ties decon to the bunker** — big hauls cost water to clean, so water infrastructure matters.
- **Lead-lined containers** (backpack inserts, cases) let you carry valuable items without contaminating them — a meaningful gear choice.
- **Food found outside** is mostly sealed cans (safe once wiped) or fresh (risky). Eating contaminated food is an informed gamble when starving.

### 5.4 Progression of decon
- Start: bucket + hand pump. Slow, water-hungry.
- Mid: pressurised shower, ultrasonic tool cleaner, Geiger scan arch (auto-sorts).
- Late: automated decon cycle — confirm once, everything is handled per your rules ("always wash metal tools; always quarantine electronics; always discard Hot cloth").
- Decon equipment itself has wear (sump filter, pump) and its *waste water* must be stored/disposed — creating a minor but real maintenance thread.

### 5.5 Skipping decon
Possible, never blocked — you can walk straight in. Consequence is **slow and systemic** (room contamination rises, dose ticks up, eventually illness), not an instant penalty. Players learn *why* the ritual exists by feeling the cost once.

### 5.6 Problems
- *Players will forget which room is dirty.* → Contamination overlay (fourth overlay view) + Geiger audio in-bunker.
- *Too much water drain early.* → Tuning lever; early game starts with a full tank.

---

## 6. Survival Systems

### 6.1 Player-facing model (simplified from the brief)

| Layer | Contents | Timescale | Primary interaction |
|---|---|---|---|
| **Needs** | Hunger, Thirst, Rest | Hours | Bunker supplies |
| **Body** | Per-body-part wounds (cut, bite, burn, fracture), bleeding, infection *of wounds*, illness (from bad water/food/rad sickness), temperature (as a status, not a bar) | Hours–days | Medicine, medical bay |
| **Dose** | Accumulated radiation (lifetime) + current exposure rate | Days–campaign | Protection, avoidance, rad meds |
| **Exposure kit** | Mask, filter, suit condition | Minutes | Gear + spares |

Temperature is a *status* ("Cold", "Freezing", "Overheating") driven by clothing insulation vs environment, not a constantly visible bar. It matters mainly in suits (hot) and winter (cold).

### 6.2 Radiation — make it unique, not just "poison damage"
- **Exposure rate** (from environment, hot items, ingestion) adds to **Dose**.
- **Dose is long-term and mostly permanent.** Thresholds trigger *rad sickness episodes* (nausea, weakness — short-term) and *permanent effects* (lowered max health, slower healing, vulnerability to illness).
- Some treatment exists (iodine prevents thyroid uptake when taken *before* exposure; chelation meds reduce recent intake; rest + food aid recovery from sickness), but **lifetime Dose never fully resets.**
- This turns Dose into a **campaign-length budget**: "I have maybe 3 more trips into the Crater zone in this body." It creates long-arc decisions without a timer.
- **Detection progression:** no detector → cheap clicker (audio only) → dosimeter (numbers) → survey meter (direction finding) → personal alarm. Information is progression.

### 6.3 Gas mask & filtration — the expedition clock
- **Mask models:** fit, field of view (actual vision cone reduction in-game), breathing noise (stealth), weight, compatible filter threads.
- **Filters:** types per hazard — *particulate* (fallout dust), *chemical* (industrial gas), *combined*. Wrong filter = partial protection.
- **Filter life** drains by **hazard density × exertion**. Sprinting through a hot zone burns filters 3× faster. This creates moment-to-moment decisions (walk calmly vs run from a threat).
- **Changing filters** takes a few seconds and must be done in clean-ish air or you take a gulp of contamination. Doing it in a sealed car or building interior is safer — rewards spatial planning.
- **Suits:** protect against contamination on clothing (prevents contaminating inner layers) and some exposure. Heat buildup and noise are their cost. Suits tear — patching is a field repair.
- **Mask damage:** a cracked visor or bad seal = leak. Combat can damage your mask. *Melee near a ghoul is dangerous not only for wounds but because a hit can crack your seal.* That one rule makes combat about the core pillar.

### 6.4 Hunger/thirst tuning philosophy
Zomboid-like players accept slow needs; casual players hate needing to eat every 5 minutes. Needs should matter **as logistics, not as interruptions**: a day of food ≈ 0.6–1 kg, a day of water ≈ 2–3 L. The difficulty is *having* them in the bunker, not remembering to click "eat".

### 6.5 Problems
- *Permanent dose may feel unfair.* → Clear threshold UI, warnings before crossing, difficulty options for dose recovery rate.
- *Information overload in the HUD.* → Moodle-style status icons only when relevant; full detail in the health panel.

---

## 7. Inventory & Weight

### 7.1 Model: weight + bulk, no grid Tetris
- **Weight (kg)** drives encumbrance and exertion (and therefore filter drain and noise).
- **Bulk (litres)** is container capacity. A pillow is light but bulky; a car battery is small but heavy.
- **No grid/Tetris.** It's slow, and it doesn't add decisions that weight+bulk don't already create. List-based dual-pane like Zomboid, with better sorting and filtering.

### 7.2 Slots & containers
- **Body slots:** head, face (mask), torso layers (under/mid/outer/suit), hands, legs, feet, belt, back.
- **Containers:** pockets (tiny, instant access), belt pouches/rig (small, fast), backpack (large, slower access — opening it costs a moment and is noisy), hand-carried items (bags, jerrycans — occupy hands, block weapon use).
- **Access time matters:** grabbing a filter from a chest rig takes 1s; from the bottom of a backpack, 4s. This makes *loadout organisation* a pre-expedition skill.

### 7.3 Encumbrance consequences (real, not just slower)
| Load | Effects |
|---|---|
| Light | Normal |
| Loaded | Slower sprint recovery, louder footsteps |
| Heavy | No sprint, filter drain +50%, louder, fall risk on rubble |
| Overloaded | Crawl speed, rapid fatigue, injury risk (back strain) |

### 7.4 Loot prioritisation tools
- **Value tags** surface what the bunker needs: items that fix a currently-broken system are highlighted (a "shopping list" marker). This replaces tedious manual cross-checking.
- **Weight/bulk/contamination** visible on pickup.
- **Field stripping:** break bulky items down on site (a radio into components) — trade time-on-clock for weight.
- **Caches:** you can leave a stash on the surface (risk: factions/scavengers find it). Limited number; no fast travel.
- **Carts / sledges / later a vehicle** (late-game, fuel-hungry, loud, high signature). Vehicles are a huge commercial draw but scope-expensive — post-launch candidate unless the prototype proves cheap.

### 7.5 Problems
- *Inventory sorting tedium* → Auto-stack, "transfer all of type", saved loadout presets in the bunker.
- *Container nesting confusion* → Max nesting depth 2.

---

## 8. World Design & Biomes

### 8.1 Structure
**One hand-authored region**, built from reusable tile-sets and building prefabs, with **procedural overlays**: loot, damage state (collapsed sections, burnt), hazard hotspots, creature nests, faction camps. Each new game reshuffles overlays, so the map is learnable but runs differ.

Rough size target for 1.0: ~4×4 km playable — roughly 2–3 real-time hours to cross on foot carefully. The bunker sits off-centre so different directions offer different zones at different distances.

### 8.2 Zones (launch: 5, post-launch: more)

| Zone | Identity | Hazard | Key loot | Threat | Visual hook |
|---|---|---|---|---|---|
| **Outskirts / Farmland** (start ring) | Pre-war rural life, barns, a petrol station | Low fallout, wind-dependent | Fuel, food, tools, seeds | Scavengers, feral dogs | Dead crops under ash, abandoned cars |
| **Town** | Residential + shops + clinic + school | Medium, pockets of hot dust | Medicine, clothing, electronics | Raider patrols, ghouls in basements | Flash shadows on walls, collapsed upper floors |
| **Industrial Belt** | Factories, rail yard, chemical plant | **Chemical gas** (needs chemical filter) | Machine parts, chemicals, bearings, tools | Mutated wildlife, a faction's stronghold | Toxic pools, broken pipes venting |
| **The Wood** | Contaminated forest, river | Hot spots under trees (fallout trapped in foliage), radioactive water | Game, herbs, clean-ish spring water | Mutant predators, territorial | Red-dead pines ("red forest") |
| **The Crater / Military district** (late) | Ground-zero periphery, a military base, an underground facility | Extreme radiation | Military gear, advanced filters, rare components | Most dangerous ghouls, a heavily armed faction | Glassed earth, twisted steel, permanent dust storm |

**Underground facilities** (metro tunnels, other bunkers, the military complex) are special dungeons: no fallout but bad air (CO₂, gas), darkness, flooding. They reuse the bunker tile-set (cheap content) and are where the best loot lives.

### 8.3 The world changes over time ("half-life")
- **Radiation decays** on a campaign clock (fast at first, then slower). Zones that were lethal at day 1 become reachable by day 30. This is a **natural difficulty gate** that requires no level-locks.
- **Loot depletes** where you and factions scavenge. Nearby zones dry up.
- **Seasons** — fallout winter at start (cold, darkness), later seasons bring rain (contaminated runoff, flooding), then summer (heat in suits).
- **Factions expand, fight, collapse** — a raider camp you avoided may be gone in 20 days, or moved closer to you.
- Net effect: the world pushes you outward and the map you knew changes under you.

### 8.4 Weather (as a hazard system, not decoration)
- **Wind** carries fallout — the radio weather report tells you which direction is safe today.
- **Rain** washes contamination down — clean air, dirty puddles and soaked (contaminated) clothing.
- **Dust storms** — visibility drops, filter drain spikes, also *cover* from raiders.
- **Clear calm days** — safest air, but your exhaust plume is most visible.

### 8.5 Problems
- *Hand-authored maps are expensive.* → Modular prefabs, one region, reuse via damage states.
- *Players will memorise the map.* → Procedural overlays + world change over time + optional "new region seed" for map variants post-launch.

---

## 9. Enemies & Factions

### 9.1 Threat philosophy
Priority of danger: **Environment > Creatures > Humans** in frequency; **Humans > Creatures > Environment** in lethality per encounter. Encounters should be rare enough to be memorable and lethal enough to be avoided.

All enemies run on a **perception model** reacting to the same signals the player produces: **noise, light, heat, scent/contamination, sight**. One unified system serves stealth, creatures, and bunker signature.

### 9.2 Ghouls — not zombies
Radiation-transformed humans. Original identity:
- **Heat- and light-seeking, photophobic in daylight**: they shelter in basements, tunnels, dark interiors during the day and roam at dusk/night. Day = surface is safer from ghouls but brighter for raiders to see you. Night = the reverse.
- **Territorial, not hordes**: groups of 1–4 that hold a "nest". Clear a nest and the area stays clear for a while.
- **They're hot**: being near them raises exposure; melee hits contaminate gear. Fighting them is costly beyond HP.
- **Variants (launch 3):**
  - *Shambler-Ghoul* — slow, sensitive to sound, the baseline.
  - *Glower* — glowing, irradiated; makes the area around it a hot zone. You detect it on the Geiger before seeing it.
  - *Burrower/Lurker* — ambush in tight interiors; teaches "check corners, use light carefully".
- Not all ghouls are hostile at all times — some are dormant/"sleeping" and can be bypassed with stealth.

### 9.3 Mutant fauna
Small roster, ecology-driven:
- **Ash Hounds** — feral dog packs, hunt by scent, flee from fire/loud noise. Early-game threat.
- **Carrion birds** — harmless, but their circling tells you where something died (a corpse = loot, or the thing that killed it).
- **Bloated insects / swarms** in the Wood — area denial, damage suits.
- **Apex creature per late zone** — rare, telegraphed, avoidable. A "you heard it before you saw it" event.

### 9.4 Raider & survivor factions
2–3 factions at launch, each with **territory, needs, a personality, and memory of the player**:

| Faction | Identity | What they want | How they treat you |
|---|---|---|---|
| **The Scrappers** | Loose scavenger bands | Same loot as you | Opportunistic: avoid strength, prey on weakness; may trade |
| **The Garrison** | Ex-military remnant in the Crater district | Order, control, your bunker as an asset | Lawful-hostile: demand tribute, raid if refused; best gear |
| **The Tunnel Folk** (optional 3rd) | Underground community | Clean water, medicine | Mostly neutral, trade partners, can become allies |

**Faction mechanics:**
- **Reputation** per faction, changed by actions (killing, trading, helping, stealing from caches).
- **Territory** displayed on your map as you learn it; patrol routes; camps you can scout.
- **Bunker discovery**: driven by your **Signature** (§4.6). Discovery leads to escalation: *scouting → demand/trade offer → raid*. Raids are rare, telegraphed events (radio chatter, tracks found near hatch) — the biggest set-piece moments in the game.
- **Raid defence** is about the bunker layout: blast door strength, a choke point airlock, traps, lights, periscope warning, and the option to *negotiate/pay tribute*. Not a tower-defence wave.

### 9.5 Combat stance
- Melee: short, weighty, stamina-based. Risk: mask damage, contamination.
- Firearms: rare, loud (huge signature spike), ammo scarce. A gunshot changes the whole area's state.
- Stealth is the default best option. Distraction tools (thrown objects, noisemakers) are core.
- Human enemies can **surrender, flee, call for help, drop loot**. Not bullet sponges.

### 9.6 Problems
- *Faction AI is expensive.* → Factions are mostly a **strategic layer** (a simple simulation on the map: camps, patrol routes, resource pressure, reputation) + simple tactical AI (patrol, investigate, engage, flee). Don't build squad tactics.
- *Raid frustration (losing everything while away).* → Raids only begin when you are present (or give you return-time warning), and the bunker is never fully looted in one raid.

---

## 10. Loot & Resource Economy

### 10.1 Resource categories (deliberately few)
| Category | Examples | Primary sink |
|---|---|---|
| **Consumables** | Food, water, meds, filters, fuel, ammo, batteries | Survival, expeditions, generator |
| **Materials** | Scrap metal, wood, cloth, plastic, concrete, wire | Building, crafting, basic repair |
| **Components** (generic, tiered) | Mechanical parts, electrical parts, seals, fasteners, filter media, electronics | Repairs, upgrades |
| **Critical parts** (rare, named) | Circuit boards, bearings, HEPA cartridges, injectors, membranes | Machine wear parts (the never-closed-loop rule) |
| **Gear** | Masks, suits, clothing, tools, weapons, containers | Loadout |
| **Information** | Maps, manuals, radio codes, notes | Unlocks (recipes, map knowledge, faction intel) |

**Why generic components:** 400 unique parts = crafting-wiki hell. Tiered generic components (Mechanical I/II/III) keep recipes legible while named critical parts provide the "hunt for that one thing" stories.

### 10.2 Economy flow
- **Faucets:** zone loot tables (each zone over-indexes on 1–2 categories — that's why you go to different zones), faction trade, salvage (stripping objects).
- **Sinks:** machine wear, filter consumption, food/water, decon (water, detergent), repairs, ammo, Dose (a "resource" spent on hot zones).
- **Tuning target:** a well-run bunker should hover around **"2–4 days of buffer"** for consumables. Enough to recover from a bad trip, never enough to stop exploring.

### 10.3 Item value is contextual
The same item's value depends on the bunker's state — a seal kit is junk until your pump fails. The "shopping list" highlight (§7.4) makes this legible.

### 10.4 Trading
- Radio contact with factions/caravans → arranged meeting points (dead-drops or face to face — risky).
- Barter only, no currency (or at most a faction scrip). Barter prices vary with faction need.
- Trading is a **supplement**, not a replacement for scavenging; caravans are infrequent.

### 10.5 Problems
- *Hoarding behaviour* — players will hoard and feel never-poor. → Spoilage, wear in storage (batteries self-discharge, filters degrade slowly when unsealed), contamination of storage rooms, storage space cost.
- *Bad luck spirals* — RNG leaves a player without a critical part. → Pity-timer style weighting: missing critical parts get a gentle loot-table boost; plus always at least 2 ways to get any critical part (zone + trade, or salvage path).

---

## 11. Crafting & Repair

### 11.1 Philosophy: **repair > craft**
The fantasy is maintenance in a dead world, not industrial production. Most "crafting" is:
1. **Repair** — machines, tools, weapons, clothing, masks, suits.
2. **Salvage** — strip objects into components.
3. **Improvise** — a short list of field-craftable items (bandages, filter refills from charcoal + cloth with worse performance, noisemakers, torches, shoring).
4. **Fabricate** — workshop recipes for upgrades and bunker modules.

### 11.2 Skills
Learn-by-doing, Zomboid-style, but fewer: **Mechanics, Electrics, Medicine, Scavenging, Stealth, Fitness, Fabrication**. Skills improve success chance, speed and how much you salvage, not raw numbers on weapons.
- **Manuals** (loot) unlock advanced recipes and boost a skill's learning rate. Manuals are a key exploration reward and lore delivery tool.

### 11.3 Improvised filters — a key design valve
Players *can* make crude filters (charcoal, cloth, sand). They work worse and last shorter. This guarantees a soft-lock never occurs (you can always go outside), while preserving the value of real filters.

### 11.4 Problems
- *Recipe bloat.* → Hard cap ~60 recipes at launch. Each must unlock a decision, not a stat bump.
- *Repair as tedium.* → Batch repair on workbench; "repair all with available parts" button.

---

## 12. Exploration & Map Design

### 12.1 The map is knowledge
- **No full map at start.** You get a pre-war civil defence map (roads, towns, no hazards).
- You **annotate** it as you explore — hazards found, buildings looted, faction sightings, caches. Auto-annotate in a hand-drawn style; player can add notes/icons.
- **Paper maps** found in the world reveal areas. Radio intel marks events.
- Information is a reward in itself — this makes scouting trips (fast, light, cheap) a valid playstyle.

### 12.2 Points of interest — authored stories
Each zone has authored POIs with **environmental storytelling** (Zomboid does mundane life; we do *the last hours before and after the bombs*):
- A family who never made it to their shelter.
- A school converted into a triage centre.
- A rival bunker whose owner went mad — logs tell you how their systems failed (a tutorial disguised as a story).
- The military facility hinting at what happened.

### 12.3 Exploration rewards ladder
`Loot → Manuals → Map knowledge → Faction intel → Lore → Unique gear → Access to new zones`.

### 12.4 Movement & traversal
- Blocked roads, collapsed buildings, flooded underpasses force routing.
- **Shortcut creation**: clearing a collapsed corridor, rigging a ladder — permanent world changes that make return trips faster. (Persistent player-made shortcuts are a cheap source of satisfaction.)

### 12.5 Narrative
Superseded in v0.2 — the game now has a main story with endings. See §21.

---

## 13. Difficulty & Balancing

### 13.1 Principles
- **Difficulty from decisions, not stats.** Never make enemies tankier; make resources scarcer, information worse, decisions harder.
- **Fail forward where possible.** A bad trip should cost you resources and Dose, not always your life.
- **Lethal moments must be telegraphed.** Geiger spike, sound cues, faction warnings.

### 13.2 Difficulty levers (presets + full sandbox)
| Lever | Effect |
|---|---|
| Loot abundance | Overall scarcity |
| Machine wear rate | Bunker pressure |
| Filter lifespan | Expedition length |
| Radiation decay speed | How fast the world opens |
| Dose recovery | Long-term punishment |
| Faction aggression / signature sensitivity | Raid pressure |
| Creature density | Combat frequency |
| Permadeath / succession | Death stakes |

Presets: **Shelter** (story/relaxed), **Survivor** (intended), **Fallout** (hardcore), **Custom** (full sandbox, a must for this audience).

### 13.3 Death & succession (recommended)
Permadeath by default. But consider **Succession mode**: on death, you start as a new survivor who discovers *your* bunker — partially looted, systems failing, your notes on the wall. The world persists. This turns death into a story ("my old character's bunker") instead of a full reset and solves long-campaign burnout. Cheap to implement if the save system separates world state from character state.

### 13.4 Early-game curve
The first 2 hours decide refunds and reviews. Rules:
- Day 1: bunker is functional, systems full-ish, one system starts failing on day 2 (teaches the loop).
- First expedition target is close, safe-ish, and the radio guides you there.
- First decon is guided.
- First lethal threat is **avoidable and telegraphed**.

### 13.5 Problems
- *Hardcore audience vs accessibility.* → Presets; never compromise the intended mode for accessibility, add accessibility via options.

---

## 14. UI & Controls

### 14.1 Principles
- **Diegetic where it's cheap and clear:** Geiger audio, dosimeter as wrist item, filter gauge on mask, bunker status board as a physical panel, map on a table.
- **Information is gear-gated:** no dosimeter = no rad number, only clicks. This makes gear upgrades feel like gaining senses.
- **Readability over realism** for core info: filter time, health warnings, encumbrance always legible.

### 14.2 HUD (minimal)
- Bottom-left: status icons (moodle-style), only when non-normal.
- Bottom-right: equipped weapon/light, quick slots (4–6).
- Top: filter remaining (if mask on), dose rate (if detector), clock (if watch).
- Contextual: interaction prompts, search progress bars.

### 14.3 Key screens
- **Inventory** — dual-pane (you ↔ container), filters, sort by weight/value/needed, contamination colour-coding.
- **Health** — body diagram, wounds, Dose history graph.
- **Bunker Status Board** — every system, consumable days remaining, warnings, the "shopping list".
- **Build mode** — cutaway grid, overlays (power/water/air/contamination).
- **Map table** — annotated map, plan route, estimated filter time.
- **Decon screen** — four-column sort, one confirm.

### 14.4 Controls
- **Mouse + keyboard primary** (WASD movement, mouse aim/facing, right-click context menus, radial menu for quick actions).
- **Controller support:** not a launch target (PC / Steam, mouse + keyboard). Keep every input behind named `InputMap` actions and avoid hover-only UI so a gamepad/Steam Deck pass stays cheap later.

### 14.5 Real-time inventory (no pause)
**Decision:** the world never pauses for inventory, containers, the map or the health panel outside the bunker. Only the system menu (Esc) pauses. This directly serves *Every Breath Has a Cost*: your filter drains while you rummage.

Rules that keep it fair rather than frustrating:
- **The inventory is a side panel covering ≤ 40% of the screen.** The character and surroundings stay visible; the camera shifts so the player stays in view.
- **Audio never ducks.** Geiger clicks, footsteps and growls continue at full volume. The dog growls when something approaches (§20.2) — a built-in warning while you're in menus.
- **Threat edge flash:** when the perception system flags something hostile noticing you, the panel's edge pulses. No more than that: the player still has to look.
- **Actions take time, by container:** pocket 0.5 s, chest rig 1 s, belt 1.5 s, backpack 3–4 s (taking the pack off for faster access is an option, but it is then on the ground). Transfers queue with progress bars and cancel if you move.
- **Quick-loot:** hold the interact key on a container to grab everything tagged *needed* (the shopping list, §7.4) or matching a saved filter. Most loot runs never need the full panel.
- **Hotkeys for the life-or-death actions:** swap filter, bandage, light, ready weapon. These never need the panel.
- **Loadout presets** only apply inside the bunker (setting out your gear is prep time, not field time).
- **In the bunker** time keeps running too, but threats there are rare and *Wait/Sleep* fast-forwards, so it never feels hurried.
- **Accessibility:** a sandbox option "slow time while in menus" exists but is off in every preset.

### 14.6 Problems
- *Iso occlusion* → wall cutaways, roof fade, interior reveal on entry.
- *Context-menu overload* (Zomboid's known weakness) → context menus sorted by relevance, frequent actions on hotkeys.

---

## 15. Multiplayer — Evaluation

**Decision (v0.2): single-player only.** As a solo developer, networking would cost more than any other feature in this document. The analysis below is kept for the record. The only "insurance" still worth doing is separating simulation data from presentation (§17.1), because it also makes saving, debugging and modding easier.

| For | Against |
|---|---|
| Co-op survival sells; streamers love it | Doubles QA, netcode is a major time sink for small teams |
| Zomboid's MP drove much of its later success | Core fantasy is solitude and one bunker |
| Natural roles (one maintains bunker, one scavenges) | Signature/raid/faction AI must be authoritative and synced |
| | Desync on a heavily simulated world (machines, contamination, decay) is hard |

**What to do now (cheap insurance):**
- Keep simulation **data-driven and separated from presentation**.
- All state changes go through a command/event layer (useful for save system and replay/debugging anyway).
- Avoid singletons for "the player".

**If added post-1.0:** 2–4 player co-op, one shared bunker. One new mechanic that makes it worth it: **radio coordination** — one player at the bunker watching periscopes and the status board, guiding the scavenger. That's a unique co-op fantasy.

---

## 16. Unique Selling Points

1. **The bunker is a life-support machine, not a base.** Interconnected machines with wear parts, cascading failures, and visible evolution from damp hole to home.
2. **Your filter is the clock.** Every expedition is a timed extraction against your own lungs.
3. **Signature system.** Your comfort is visible from the surface. Exhaust, heat, light and tracks lead enemies home.
4. **Half-life world.** Radiation decays and opens the map while loot near home runs out — the world pushes you outward.
5. **Dose as a lifetime budget.** Radiation is a long-term resource you spend, not a health bar.
6. **Decontamination as economic decision.** What you bring home and how you clean it matters.
7. **Not a zombie game.** Ghouls are rare, territorial, photophobic and radioactive; fear comes from the air first.
8. **A dog with no gas mask.** Your best sensor and only friend outside is the one creature who can't protect its lungs — until you build it a respirator. (This is the trailer shot.)
9. **A story the systems write the ending of.** Your lifetime Dose, your companions' survival and your faction standing decide which ending you can reach (§21).

**Store page hook:** *"Keep the bunker breathing. Every trip outside costs you something you can't get back."*

---

## 17. Development Roadmap (solo developer, Godot 4)

**Reality check.** Project Zomboid took a team more than a decade. A solo developer can ship this game only with: a style that hides mixed assets, systems built from data rather than hand-written content, a story told cheaply, and an Early Access release that pays for the second half. Everything below assumes ~40 hours/week. Scale the timeline linearly if part-time.

### 17.1 Godot technical architecture (decide these in Phase 0)
- **Godot 4.x, pinned to one minor version** for the whole project; upgrade only between phases.
- **GDScript** for gameplay. Move only profiled hot loops (machine and world sim, contamination spread) to C# or GDExtension if needed.
- **3D with an orthographic `Camera3D` at a fixed isometric angle.** Posterize/pixel-snap post-process shader for the look. Roof/wall cutaway via a shader that fades geometry between the camera and the player.
- **`GridMap` + `MeshLibrary`** for bunker cells and building modules. Buildings are reusable prefab scenes; the region is streamed in **chunk scenes**.
- **Simulation separate from nodes.** Machines, items, contamination, factions and world clocks are plain data (`Resource` / `RefCounted` classes) ticking at low fixed rates (machines ~1 Hz, world sim per in-game hour). Nodes only *display* the sim. Benefits: trivial saving (serialize the sim), cheap off-screen simulation (machines keep running while you're outside), easier debugging, future modding.
- **Content as data:** items, recipes, loot tables, machines and zones as `.tres` resources or JSON. Adding an item never requires code.
- **Save files carry a version number from day one**, with migration functions.
- **AI:** `NavigationServer3D` for paths; one shared **stimulus system** (noise/light/heat/scent events with radius and strength) used by enemies, the dog and the bunker signature.
- **Atmosphere:** volumetric `FogVolume` + GPU particles for the fallout haze; the Geiger counter as a procedural audio player driven by the dose rate.
- **Animation:** one humanoid rig with a retargeted, commercially licensed animation library (shared by player, survivor and humans), one quadruped rig (dog, hounds).
- **Story/events:** a small flag + event system (custom JSON or a dialogue plugin such as Dialogic) for radio messages, notes and companion vignettes.

### 17.2 Phases

**Phase 0 — Grey-box loop (6–8 weeks).** Same goal as before: iso camera, 3-room bunker with generator/air/water consumption, one small surface area, filter clock, weight inventory with real-time panel, decon screen, save/load stub. *Kill test:* does a 20-minute session make a tester want "one more trip"?

**Phase 1 — Core systems (5–6 months).** Machine parts & wear, status board, power network, cascading failure; contamination & Dose; Geiger; stimulus/perception; one ghoul type, ash hounds; repair & salvage; full save/load. **Start a public devlog** (wishlists build slowly; start early). Playtest with 5–10 people monthly.

**Phase 2 — Vertical slice (6–8 months).** Final look for the bunker + Outskirts; haze, lighting, audio; excavation and the three networks; the signature system; **the dog** (it is the marketing hook); the Act 1 opening. Launch the **Steam page**, release a demo for **Steam Next Fest**.

**Phase 3 — Early Access (10–14 months).** Town + Industrial zones; underground dungeon set; the bunker survivor (§20.3); 2 ghoul variants; 2 factions with reputation, raids and trading; the half-life world clock; skills, manuals, ~40 recipes; difficulty presets & sandbox. **Story playable through Act 2**, clearly labelled. Ship Early Access.

**Phase 4 — Early Access → 1.0 (12–18 months).** The Wood + Crater/Military zones; Act 3 and all endings; apex creatures; succession mode; third faction (if time); ~60 recipes; mod support; localisation; (optional) controller / Steam Deck pass.

**Realistic totals (solo, full-time): Early Access ≈ 2–2.5 years, 1.0 ≈ 3.5–4.5 years.**

### 17.3 Art pipeline (decided v0.3)
1. **Phase 0–1: grey-box from code.** Every object is a primitive built in `scripts/world_builder.gd`. The look comes from lighting, the zone palettes and the post-process shader (`shaders/post.gdshader`: pixel snap, desaturation, zone tint, posterize, vignette). This is the playable prototype in the repo now.
2. **Phase 2: free CC0 low-poly packs**, e.g. Kenney and Quaternius, plus CC0-filtered models from Poly Pizza. Swap meshes in place of the primitives. The posterize shader and a shared, limited palette hide mismatched sources. Recolour textures to the two palettes in §2.4. Track every asset's licence in `ASSETS.md`.
3. **Signature pieces made custom** (in Blender, or commissioned): the player with mask and filter canister, the dog and its respirator, the ghouls, the generator and the bunker hatch. Players remember these, so they shouldn't come from a public pack.
4. **What to pay for:** music and sound design (half the atmosphere is audio), the Steam capsule/key art (it decides click-through), then the signature characters.

### 17.4 Cut list (decide now, cut without guilt when behind)
In order: third faction → hydroponics → the Wood zone (merge its hazards into Outskirts edge) → dust storms → succession mode → apex creatures. **Never cut:** filter clock, decon, machine wear, signature, the dog, the ending.

### Post-1.0 candidates
Vehicles, new regions, more companions, modding tools.

---

## 18. Top Risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Scope creep (the Zomboid comparison invites it) | Very high | Fatal | Pillars filter, hard feature caps, phase gates |
| Loop gets repetitive after 10–15h | High | High | Half-life world, factions, raids, deeper zones, succession |
| Decon/maintenance feels like chores | Medium | High | One-screen decon, automation upgrades, status board |
| Iso readability / occlusion | Medium | Medium | Early camera + cutaway tech in Phase 0 |
| Being seen as "Zomboid clone" | Medium | High | Distinct art direction, no hordes, lead marketing with bunker + filter clock + signature |
| Self-sufficient late game | Medium | High | Never-closed-loop rule (§4.4) |
| Save system complexity (huge simulated world state) | High | High | Build save/load in Phase 1, keep sim data-driven |
| **Solo developer burnout** | High | Fatal | Fixed weekly hours, public devlog for accountability, cut list (§17.4) decided in advance, Early Access revenue before Act 3 |
| **Art throughput for one person** | High | High | Low-poly + posterize shader hides mixed asset sources; buy modular kits; freelance key art, music and SFX |
| **Story scope (writing + content for 3 acts)** | Medium | High | Story delivered through radio, notes and short text vignettes — no cutscenes, no voice at launch, no dialogue trees |

---

## 19. Open Questions

None blocking. The next decisions come out of Phase 0 playtests: filter length, time scale and decon water cost (see `docs/specs/expedition_loop.md` §8).

---

## 20. Companions

### 20.1 Decision
Two companions with **different, non-overlapping roles**. Neither needs combat AI from a humanoid — that is the single most expensive thing to build, and we avoid it. No recruitment system: these two are characters, not colonists.

### 20.2 The Dog — field companion
**How you meet:** early Act 1, in the Outskirts, guarding its dead owner. It won't come with you until you've left food twice. (Teaches patience and uses the food economy.)

**What it does:**
- **Scent:** sniffs out containers holding food or medicine (marked with a subtle icon) and detects ghouls/hounds *before* you hear them — growling at distance, barking up close.
- **Early warning vs stealth:** barking is noise. The *Quiet* command suppresses barking but also its warnings. A meaningful trade-off, not a toggle with a right answer.
- **Carries saddlebags** (~6 kg, small bulk) — a real but modest inventory boost.
- **Commands (radial menu):** Follow, Stay, Quiet, Search, Go Home (returns to the bunker on its own — risky across dangerous ground).

**Why it fits the identity:**
- **No mask.** The dog takes Dose much faster than you in hot zones. Early on, you leave it at home for dangerous trips (losing its sensor) or risk it. A mid-game manual lets you build a **dog respirator** — a major emotional milestone and the trailer shot.
- **Fur is porous.** It comes home contaminated. Washing it at decon costs water; skipping it raises bunker contamination. The dog joins the decon screen as its own row.
- **It eats and drinks**, adding real pressure to the food and water economy.
- **It can be injured** (treat in the medical bay) and **can die** (decided v0.3). A clearly labelled "Companions can die" toggle (on by default, shown on the store page) lets players who can't bear it switch it off.

**Build cost:** one quadruped rig, ~15 animations, follow/search/alert behaviour on top of the shared stimulus system. If the dog falls far behind off-screen, it catches up out of sight (no visible teleport).

### 20.3 The Survivor — bunker companion
**How you meet:** end of Act 1. A weak distress call on the radio leads to a wounded survivor (placeholder name: **Ilse**, a former radio technician). Bringing her home is the first big story beat. If you fail or refuse, the story continues — she's found dead later and her notebook gives the same plot information, but you lose everything below.

**What she does:**
- **Never leaves the bunker** (her injury explains it). No humanoid combat or field AI is needed.
- **Maintenance jobs you assign** on a simple daily task board: refuel the generator, swap a filter, tend hydroponics, wash decon gear. Limited by her skills, a few tasks per day and her own needs. This eases "my bunker died while I was away" frustration without removing bunker pressure.
- **She is the bunker's voice.** With a handheld radio you get her warnings in the field ("Battery's at twenty percent." "Something's at the hatch."). Radio range is gear progression.
- **She brings a skill set** (Electrics + Radio) that unlocks recipes you can't make alone, and is central to decoding the Signal (§21).
- **She doubles life-support load:** food, water, air, heat. A second person makes every system matter more.
- **Morale (3 states: Steady / Worn / Breaking)** driven by food, light, comfort and *comfort items* you bring back: books, records, photographs, a deck of cards. This gives non-practical loot a purpose and makes exploration more personal. A breaking survivor works slower and may make mistakes.
- **She can get sick, irradiated or killed** (raids, air failure). Her survival affects the endings.

**Story delivery:** short text vignettes in the bunker, triggered by events (first dog meeting, a raid survived, a found photograph, Act changes). No dialogue trees — at most a choice of two replies at key moments.

**Build cost:** humanoid in-bunker behaviours only (work, eat, sleep, sit, react) using the shared rig. Moderate, and focused where players spend a lot of time.

### 20.4 Problems & mitigations
| Problem | Mitigation |
|---|---|
| Feeding companions becomes a chore | They eat from the pantry automatically; you only manage *supply*, not feeding actions |
| Survivor automation removes bunker tension | Job limit per day, skill limits, her own needs, and she can't fix what she lacks parts for |
| Dog pathing breaks in iso clutter | Off-screen catch-up, stay command, simple navmesh agent |
| Dog death causes refunds/outrage | Store-page-visible toggle, strong warnings before lethal exposure |
| Companions make the game feel less lonely | Intentional: loneliness is strongest in Act 1 (no one), then contrast. Losing them later hurts *because* of that |

---

## 21. Story & Ending

### 21.1 Premise
The game starts about two weeks after the strikes. You sealed yourself in during the first days; the bunker's pre-war supplies are running low and the first machine is about to fail. The radio has been silent. **The central question: is anyone coming?**

### 21.2 The Signal
On day ~3 an automated broadcast begins: a call sign, tones and fragments of numbers. It is the spine of the story and is decoded progressively through play, not cutscenes.

### 21.3 Structure — three acts tied to the half-life world
Story beats are gated by **progress** (items found, places reached), not by days — with one exception, the deadline in Act 2.

**Act 1 — Seal (Outskirts, ~days 1–15).** Learn the bunker and the loop. Meet the dog. The Signal starts. The distress call leads to Ilse. *Ends* when you bring her home (or find her notebook).

**Act 2 — Signal (Town, Industrial, Wood).** Ilse identifies the Signal as a military evacuation beacon but can't read it. Building a direction-finding radio needs:
- a **codebook** (Town — police station / post office),
- **antenna components** (Industrial Belt — the rail yard's signal mast),
- a **triangulation reading** from high ground (the Wood's fire tower).

Factions want the Signal too: the **Garrison** claims it as theirs; the **Scrappers** want to sell what it leads to. Your reputation choices here shape Act 3. Decoding reveals an **evacuation date** — the game's only soft deadline (≈ day 90 on Survivor; scaled by difficulty). Meanwhile, radiation decay is opening the Crater.

**Act 3 — Source (Crater / Military facility).** Deep in the underground facility you find the truth: a sealed rail tunnel to the uncontaminated coast, one last automated train, **limited places**, and **medical screening at the gate that refuses anyone above a Dose threshold.** Everything you've been spending all game comes due here.

### 21.4 Endings (driven by systems, not dialogue choices)
| Ending | Conditions | Tone |
|---|---|---|
| **Leave Together** | Reach the train before the date, your Dose below the threshold, companions alive | Hopeful, earned |
| **Send Them On** | Your Dose is too high — you can put Ilse and the dog on the train, but not yourself. You walk back to the bunker alone | Bittersweet; the "true" emotional ending for many players |
| **Their Train** | The Garrison holds the facility (high Garrison reputation, or you sided with them) — you can leave as one of theirs, leaving others behind | Grim, morally compromised |
| **Keeper** | Miss the date, or choose to stay. You rebroadcast the Signal from your bunker and become the region's shelter. Unlocks endless sandbox with incoming survivors as a light late-game layer | Open, defiant |
| **Succession** | You die before the end. A new survivor finds your bunker, your notes and the story progress you made | Continuation, not failure |

Every ending is a short in-engine sequence + 4–6 illustrated epilogue slides reflecting factions, companions and the region's state. Cheap to produce, high emotional return. After any non-final ending, players may continue in sandbox.

### 21.5 How it's told (solo-dev scale)
- **Radio:** broadcasts, faction chatter, weather, Ilse's field warnings. Text first; voice is a post-launch upgrade.
- **Notes, logs and manuals** found in the world, including the rival bunker whose logs double as a tutorial.
- **Environmental storytelling** in authored POIs.
- **Companion vignettes** in the bunker.
- **No cutscenes, no dialogue trees, no voice at launch.** Target: main story 20–30 hours on Survivor.

### 21.6 Why it works with the systems
- The **Dose budget** (§6.2) becomes the emotional climax instead of just a stat.
- The **half-life world** paces the acts naturally: the Crater opens when the story needs it.
- **Companions** give the ending stakes; the **evacuation date** gives the campaign pacing without fail states.
- **Factions** feed both the sandbox and the ending.

### 21.7 Problems
- *Sandbox players resent a deadline.* → The deadline only removes the train endings; "Keeper" is always available, and sandbox presets can disable the deadline entirely.
- *Story gated behind items the RNG won't give.* → Story-critical items are authored placements, never random loot.
- *Replayability once the story is known.* → Procedural overlays, a different Signal day each run, multiple endings, and harder presets.

---

## Appendix A — Next design documents to write (in order)
1. **Expedition loop spec** — filter math, hazard density values, encumbrance numbers (needed for Phase 0).
2. **Bunker machine spec** — every machine, parts, wear rates, consumption tables.
3. **Contamination & Dose spec** — values, thresholds, effects, decon costs.
4. **Perception/AI spec** — noise/light/heat/sight model shared by all agents and the signature system.
5. **Zone briefs** — one page per zone: layout sketch, POIs, loot bias, hazards, threats.
