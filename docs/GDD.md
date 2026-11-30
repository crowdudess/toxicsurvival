# HALF-LIFE OF A HOME — Game Design Document (v0.1, Vision Draft)

> Working title only. Alternatives: *Dosimeter*, *Below the Ash*, *Seal & Return*.
> Status: **Vision draft.** This document sets the direction, the pillars, the critical design calls and the roadmap. Systems are specified to the depth needed to prototype, not to ship. Numbers are starting values to be tuned, not commitments.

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
- Not a colony sim. One survivor (possibly a companion later). You don't manage 20 NPCs.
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
Light, discoverable, optional. Main thread: *what happened in the region, and is anyone coming?* — via radio broadcasts, notes, and a few late-game locations. An "ending" (e.g., reaching a functioning evacuation point or establishing contact with an outside authority) gives players a goal without forcing it; sandbox continues.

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
- **Controller support** planned from the start (radial menus, smart targeting) — Steam Deck is a huge market for this genre; design inventory for gamepad from day one, it's very expensive to retrofit.

### 14.5 Problems
- *Iso occlusion* → wall cutaways, roof fade, interior reveal on entry.
- *Context-menu overload* (Zomboid's known weakness) → context menus sorted by relevance, frequent actions on hotkeys.

---

## 15. Multiplayer — Evaluation

**Recommendation: single-player at launch. Design for future co-op. Do not promise it.**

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

**Store page hook:** *"Keep the bunker breathing. Every trip outside costs you something you can't get back."*

---

## 17. Development Roadmap (indie team: 2–5 people)

Assumptions: 1–2 programmers, 1–2 artists, 1 designer/producer (often overlapping). Engine: **Godot 4** (free, good 3D, small team friendly) or **Unity** (larger asset/tooling ecosystem). Pick whichever your programmer is fastest in — this matters more than any feature difference.

### Phase 0 — Paper & Greybox Prototype (4–6 weeks)
**Goal: prove the loop is fun with cubes.**
- Iso camera, movement, one bunker (3 rooms), one generator + air filter + water tank with consumption.
- One small surface area with 5 lootable buildings, fallout zones, filter timer.
- Weight-based inventory.
- Return + a simple decon screen.
- **Kill test:** does a 20-minute session make the tester want to do "one more trip"? If not, fix before anything else.

### Phase 1 — Core Systems Prototype (3–4 months)
- Machine part/wear model, status board, power network, cascading failure.
- Contamination on items, Dose system, Geiger audio.
- Basic stealth/perception, one ghoul type, one fauna type.
- Simple crafting/repair, salvage.
- Save/load (build early — it's always harder later).
- **Milestone:** 3-hour playable greybox loop with internal playtests.

### Phase 2 — Vertical Slice (4–6 months)
- Final art direction for bunker + one zone (Outskirts), lighting, haze, audio.
- Excavation/construction, three networks, decon upgrades.
- Signature system + one faction with a raid event.
- First pass UI (incl. controller).
- **Milestone:** a 60–90 minute slice that's trailer-ready. Use it for: Steam page, wishlists, publisher pitches, festival demos (Steam Next Fest).

### Phase 3 — Content Production to Early Access (8–12 months)
- Zones 2–4 (Town, Industrial, Wood), underground dungeon set.
- 3 ghoul variants, fauna roster, 2 factions, reputation, trading.
- Half-life world progression, seasons, weather.
- Skills, manuals, ~60 recipes.
- Difficulty presets + sandbox options.
- **Early Access launch.** This genre's audience expects and supports EA; it funds the rest.

### Phase 4 — Early Access to 1.0 (12–18 months)
- Crater/Military zone, endgame, story ending.
- 3rd faction, apex creatures, succession mode.
- Mod support (data-driven items/recipes/loot tables — design for this from Phase 1).
- Polish, optimisation, accessibility, localisation.

### Post-1.0 candidates (only if justified by sales/players)
Vehicles, co-op, new regions, companions, workshop modding tools.

**Total realistic timeline to Early Access: ~18–24 months. To 1.0: ~3–4 years.**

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

---

## 19. Open Questions (decisions needed from you)

1. **Setting flavour:** fictional Central-European Cold-War region (recommended for identity) vs American setting (more familiar to the core market, but closer to Fallout/Zomboid)?
2. **Engine & team:** what is your team size and which engine do you know?
3. **Real-time vs pausable:** real-time with pause for inventory (Zomboid) or fully real-time? (Recommendation: real-time, time slows during inventory management outside, full pause in bunker menus.)
4. **Companion NPC:** a single companion (e.g., a dog or a wounded survivor who stays in the bunker) could add huge emotional weight cheaply. Worth it?
5. **Narrative weight:** pure sandbox, or a light main thread with an ending?

---

## Appendix A — Next design documents to write (in order)
1. **Expedition loop spec** — filter math, hazard density values, encumbrance numbers (needed for Phase 0).
2. **Bunker machine spec** — every machine, parts, wear rates, consumption tables.
3. **Contamination & Dose spec** — values, thresholds, effects, decon costs.
4. **Perception/AI spec** — noise/light/heat/sight model shared by all agents and the signature system.
5. **Zone briefs** — one page per zone: layout sketch, POIs, loot bias, hazards, threats.
