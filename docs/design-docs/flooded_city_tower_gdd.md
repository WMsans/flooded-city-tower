# Game Design Document: Flooded City Tower (Working Title)

## 1. Overview & Intent

**High Concept:** A 2–4 player co-op roguelike survival party game (with true-permadeath solo mode) set in a permanently flooding ruined metropolis. Armed with **one tool—the State-Carrying Voxel Siphon-Sprayer**—players sail a procedural skyscraper archipelago by day to siphon functional materials, live elemental sources, and relics that rewrite the sprayer's numbers, then sculpt defenses, traps, and high perches to survive five escalating nights of mutants and weather until rescue arrives at dawn 6.

**The Why (Core Fantasy):** A **purified, multiplicative** game experience. Modular contraption systems (like *Tears of the Kingdom*'s Zonai devices) are *additive*: ten bespoke parts doing ten isolated tricks dilute focus into widget management. Cutting all contraptions, gluing, and side-tools leaves **one core mechanic** whose combinations multiply across every system—**Material × Live Chemistry State × Relics × World Target × Teammates**. Every traversal problem, sea crossing, defense, rescue, and kill grows out of what you siphon and how you spray it.

**Target Experience:**

* **Players:** 2–4 players online co-op party survival; solo-playable with **strict permadeath** (one death ends the run). Implementation proves the pure-sprayer loop solo first while keeping all world/sprayer state multiplayer-ready *(Proposed Call)*.
* **Session Length:** ~40 minutes across **5 day–night cycles** (Day 5:00, Dusk 1:00, Night 2:30; rescue at dawn 6), with no on-screen countdown timer *(Proposed Call)*.
* **Tech Stack:** Godot 4.7, Jolt Physics, and `addons/dk_voxel` (C++17 GDExtension) only. `addons/tk_build`, `native/` (`BondServer`), `UltraHand`, `VoxelBridge`, and all `TkDevice` systems are removed completely.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals

* **One-mechanic multiplicative depth:** Every core verb—harvesting, ocean travel, climbing support, shelter sculpting, elemental chemistry, combat, and co-op rescue—flows through the Siphon-Sprayer.
* ***Wind Waker* archipelago pull:** Exploring distant landmarks rewards players with genuine multipliers for the sprayer (functional materials, live elemental sources, and relics that multiply tank, dig and shot), not just a linear mining-power ladder.
* **No dominant survival strategy:** Claiming a ruin, living on a sprayed floating raft, or migrating nightly between perches must all remain viable, with their worth shifting by seed, flood height, and tonight's weather.
* **Readable, untaught systemic world:** Every material and chemistry state is visibly legible in the world; same cause always yields the same result; players carry only knowledge between runs.
* **Slapstick co-op synergy:** Proximity-voice teamwork where even Day-1 teammates carrying different mixes naturally form combined chemical combos and improvised spray rescues.

### Non-Goals

* Any TotK-style building system: no `UltraHand`, no rigid-body gluing/welding, no `BondServer`, no Zonai/mechanical devices (fans, wheels, rockets, balloons, cannons, turrets, emitters, steering sticks), and no blueprint/autobuild pasting.
* Separate handheld side-tools (no pickaxes, tear tools, water buckets, or melee shove items—harvesting, water handling, and close push live inside the Siphon-Sprayer) *(Proposed Call)*.
* Voxel structural-stress, weight-sagging, or fluid-flow simulation (`dk_voxel` stays strictly edits and per-cell chemistry transforms; terrain flood-fill loosening is disabled/removed for performance) *(Proposed Call)*.
* Survival micromanagement meters (hunger, thirst, sleep) or meta-progression unlocks between runs.
* Flying mutants, enterable skyscraper interiors, crafting menus, or persistent multi-session saves.

### Anti-Goals (Failure Modes to Prevent)

* **Additive feature creep:** Adding bespoke gadgets or one-off tools that solve a single problem instead of multiplying with the sprayer.
* **One solved strategy:** A single build (e.g., an unkillable raft, a cheap rubble tower, or permanent high-perch camping) winning regardless of seed and weather.
* **Teaching clutter:** Tutorials, tip popups, interaction compendiums, or recipe UIs. Minimal control prompts only; the world and mutants demonstrate every rule in plain sight *(Proposed Call)*.
* **Surprise weather:** Tonight's weather front must always be readable on the horizon from midday before dusk locks in.
* **Free high-tier materials:** Base carving hardness must never trivially strip concrete or steel out of the starting ruins without either chemistry knowledge or exploration (the relics that raise it).
* **Physics/FPS collapse:** Unlimited fragments, shards, or raft sizes tanking below 60 fps at 1080p on target hardware.

---

## 3. Architectural Approaches Considered

Three ways to rebuild the project around the pure Siphon-Sprayer on Godot 4.7 and `addons/dk_voxel` were evaluated:

1. **Pure `dk_voxel` Stack + Dynamic Sprayed Rafts *(Selected)*:**
   Delete `addons/tk_build`, `native/` (`BondServer`), `game/devices/`, `game/behaviours/borrow/`, `GameHand`, `DigTool`, and `Bucket` completely. Build one GDScript `SiphonSprayer` system writing directly to `VoxelWorld` (`dig_sphere`, `build_sphere`, `add_element_sphere`, `get_chemistry`), and extend `addons/dk_voxel` in C++ with `VoxelFragment::build_sphere()` (dynamic local-grid growth + mass/COM/buoyancy recompute), bounded 6-connected loosening, and a lightweight `RaftRegistry` replacing `VoxelBridge`.
   *Trade-off:* Cleanest, fastest architecture with zero `tk_build` / `BondServer` debt and truly organic sprayed rafts; requires refactoring ~20 GDScript callers off `city.bonds`/`city.bridge` and writing C++ grid-growth in `dk_voxel`.

2. **Pure `dk_voxel` Stack + Fixed-Envelope Raft Grids *(Rejected)*:**
   Same complete `tk_build` removal and `SiphonSprayer`, except spraying onto water allocates a fixed-bounds `VoxelFragment` box (e.g. 8×4×8 m) instead of dynamically resizing C++ grids.
   *Trade-off:* Simpler C++ and an automatic cap on raft size, but hitting an invisible bounding-box wall while spraying a raft breaks the freeform sculpting feel.

3. **GDScript-First Sprayer Pivot with Dormant `tk_build` *(Rejected)*:**
   Disable `UltraHand` and devices in gameplay while prototyping the sprayer purely in GDScript on existing `dk_voxel` APIs, deferring `tk_build` removal and C++ raft growth.
   *Trade-off:* Faster initial prototype, but carries dead legacy dependencies and cannot validate true sprayed rafts until the C++ work is done anyway.

### Technical Constraints

* Godot 4.7 + Jolt Physics; game logic in GDScript; C++ extensions live strictly in the project's local `addons/dk_voxel` copy (tracked in `ENGINE_VERSIONS.md`, never editing upstream engine repos).
* Performance target: 60 fps at 1080p on Apple M1 (with dynamic resolution), within `dk_voxel`'s measured limits (10 Hz chemistry tick, bounded fragment/debris budgets, 32-material cap).
* No voxel structural physics, fluid simulation, or terrain flood-fill connectivity loosening (removed for performance; only per-fragment `split()` on dig/chemistry remains) *(Proposed Call)*.
* Raft persistence: sprayed `VoxelFragment` rafts must survive when all players move far away (replacing the old `keeper.gd` issue so rafts never fall through unloaded seabed/terrain) *(Proposed Call)*.

---

## 4. Core Mechanic: The State-Carrying Voxel Siphon-Sprayer

Every player carries one tool: the **Siphon-Sprayer**. There is no ability wheel and no mode switching—intake and output are always live on opposing triggers *(Proposed Call)*.

### 4.1 The Two Halves: Siphon ↔ Spray

* **Siphon (`LMB` hold):** Pulses along the aim, within **reach**, carving a ball of the **dig radius** from `VoxelWorld` terrain, or taking loose `VoxelFragment`s, debris shards, or open flood water, into the one **Tank**. Base: radius 1 m, 6 pulses/s, reach 4 m, hardness 1.
  * *Material only, and it mixes:* The tank holds a **mix** of materials, each with the live `dk_voxel` chemistry snapshot (`temperature`, `wetness`, `oil`, `fire_strength`, `frost`, `charge`) it was taken with. Element states arrive only on matter: siphon the burning timber, not the fire. There is no infusion and no landmark "refining"; a live source's core is simply too hard to carve, and the matter round it carries its state.
  * *A dig never needs room:* The ball's whole volume leaves the world; the units that fit go to the tank (volume ÷ 0.52 m³) and the rest are lost. Sea water adds the units of one dig ball per pulse (8 at base), with the sea's state, so it keeps pace with digging at every relic level.
  * *Carving hardness (1–5, a relic stat):* Base **1** draws sea water, loose debris shards of *any* material, and weak terrain (foam, rubble, sand, sludge, char, snow, overgrowth). Each **Intake**-style relic raises it by one: 2: timber/rubber/ice/glass/fuel; 3: concrete/brick/permafrost; 4: rusted steel/rock; 5: steel. Hardness 5 is reachable only through relics; the dealer guarantees at least four in every seed.
  * *Chemistry-First Bypass:* Players never *have* to wait for a relic to obtain strong materials. Using chemistry to weaken or transform matter lets base hardness harvest early (e.g., wetting + frosting concrete cracks it to rubble; heating sand produces glass).

* **Spray (`RMB` hold):** Fires one unit from the tank, drawn at random weighted by what it holds (a mixed tank sprays a mixed stream), as a **shot** that relics may reshape; with fewer units than a shot costs, it fires at full size and takes what is left. Only an empty tank cannot fire.
  * *On Static Terrain (`VoxelWorld`):* Fuses new voxels (`build_sphere`) and stamps the shot's carried chemistry state (`add_element_sphere`), growing pillars, stairs, walls, bridges, and roofs—or painting thin functional skins via the Wide Coat relic.
  * *On Open Water & Rafts:*
    * **Buoyant solids** (foam, timber, rubber, ice) spawn a new floating `VoxelFragment` raft at impact; subsequent shots hitting that fragment fuse into and expand its local voxel grid (`VoxelFragment::build_sphere`), immediately recalculating mass, center of mass, and buoyancy.
    * **Separate Bodies (No `BondServer` Merging) *(Proposed Call)*:** Sprayed shots only grow whichever body they strike—rafts never auto-fuse into static `VoxelWorld` terrain and never auto-merge with other rafts. Anchoring a raft against Wind is purely emergent physics: tucking into a leeward cove/ruin or spraying dense ballast (rubble/concrete/steel) onto the deck to weigh or ground it, then siphoning the ballast off to sail again.
    * **Dense solids** (rubble, concrete, steel) sink on open water unless sprayed onto an already-buoyant raft (where their real weight pushes the raft deeper or tips it).
    * **Open-Water Liquids & States *(Proposed Call)*:** Spraying non-solid liquids/states (fuel/oil, charged water, hot/chilled water) onto the flat flood plane creates lightweight timed GDScript flood-surface hazard zones (floating burning oil slicks, shock rings that zap Swimmers and touching hulls, chill splashes) without freezing the flat global ocean into static terrain.
  * *On Mutants & Teammates:* Every shot applies physical impulse and its carried chemistry state. Damage scales steeply with material hardness (weak materials push without killing; concrete/steel deal lethal kinetic impact), while water/oil/frost/fire/charge apply directly to the target's `ChemBody`.
  * *Close-Range Blast (No Separate Shove Tool) *(Proposed Call)*:* A short-range spray pulse (or tapping Spray with sea water / any material at melee distance) knocks clinging climbers off walls and shoves threats over edges without requiring a separate melee gadget.

### 4.2 The Tank & State Lifecycle *(Proposed Calls)*

* **One Tank:** Every player holds one tank of **300 units** at base (1 unit = 0.52 m³), a mix of whatever was siphoned, with no chambers, no picking and no venting. **Deep Tank** relics multiply it, and the HUD shows the total as a big number (K/M/B past a thousand) over a bar of what it is made of.
* **Mixing:** Siphoning a material already held tops it up and blends its live state (weighted by amounts); a different material joins the mix. Spray draws units weighted by amount, so the mix comes out as it went in.
* **Live State Decay:** Extreme captured states (burning, hot, frosted, charged) gradually cool/discharge inside the tank over time (a few minutes, tuned in playtesting) unless refreshed at a live source—giving expeditions to bring fire or frost home real urgency, and rewarding players who keep a burning timber hearth or ice-pit alive at camp.
* **Self-Guard:** Spraying solid terrain cannot entomb the player's own capsule (within self-guard radius, shots refund or push harmlessly).

### 4.3 Relics (`Relic × Material × State`)

Progression is **relics**, found as run-scoped pickups across the archipelago (about 30 a seed, dealt from the seed, more at riskier places) in the manner of *Risk of Rain 2* items: stack them and the numbers climb. A relic is a GDScript class on one interface, not data: stat modifiers (`tank_capacity`, `dig_radius`, `dig_rate`, `carve_hardness`, `reach`, `fire_rate`, `shot_radius`, `shot_speed`, `recoil`, folded in pickup order when used) and hooks (`on_gain`, `on_shot`, `on_impact`, `on_siphon`, `on_close_blast`, `on_kill`, `on_tick`) that may keep state of their own, so "each spray raises the dig radius by 0.1%" is a few lines. Taking the same relic again adds a stack. Everything starts as the **Stream**: a rapid pinpoint sphere on a light gravity arc, with baseline sea-water recoil for Day-1 raft propulsion.

The pool is **placeholder** until the creator's relic pass; what ships so every old capability survives:

| Relic | Effect | Multiplicative Uses |
|---|---|---|
| **Deep Tank**, **Wide Bore**, **Quick Pull**, **Long Reach** | Tank ×2, dig radius +15%, dig rate +25%, reach +25% per stack | Massive destruction and building: stacked, a dig is a crater and a tank is a number with a suffix. |
| **Intake** | Carving hardness +1 per stack (to 5) | Concrete, then steel, are yours to carve. |
| **Heavy Shot**, **Fast Trigger**, **Backdraft** | Shot radius +15%, fire rate +25%, recoil +30% | Bigger, faster shots; recoil propulsion for rafts and cliffs. |
| **Wide Coat** | Delivery becomes a short-range cone applying a thin surface veneer | Skin a ruin wall in slick ice/glass to shed climbers, paint a rubber bounce-wall, coat an approach in oil, or lay conductive steel paths. |
| **Mortar** | A slow, high-arc heavy mass costing 4 units | Instant boulder barricades, heavy knockback, lobbing burning fuel/oil bombs, seeding a wide foam raft hull in one shot. |
| **Jet** | High-velocity, high-recoil beam | Jet-skiing on heavy rafts, boosting up cliffs, blasting climber packs off ledges, steel slugs. |

When several delivery relics are held the last picked up sets the delivery; every other field multiplies or adds.

### 4.4 Cohesive Zero-Mode Controls *(Proposed Call)*

* `LMB` (hold): Siphon / Carve into the tank
* `RMB` (hold): Spray from the tank (tap: close-range blast)
* `WASD` / `Space` / `Shift` / `Ctrl`: Move, fluid auto-latch climbing (all-directional on non-slick voxels, wall-jump, auto-mantle), sprint, dive/let go
* `E`: Interact (pick up relics, revive downed teammate)

Siphoning and spraying both work while clinging to a wall so players can carve footholds, spray ledges, or coat walls mid-climb.

---

## 5. Core Gameplay Loop & Rules of Height

### 5.1 The 5-Night Run

* **Start:** Dawn of Day 1 on a small floating timber wreck surrounded by loose floating buoyant shards near ruins of varied heights and at least one visible Island/landmark. Hands hold only the base Siphon-Sprayer (an empty 300-unit tank, the Stream with baseline sea-water recoil, hardness 1, no relics).
* **Day (~5:00) — Sail, Siphon & Explore:** Propel your starting wreck (or spray fresh foam rafts) across flooded channels by spraying sea water backward, or hop ruins via climbing, ice slides, and rubber bounce-pads. Harvest functional materials, siphon matter that carries state from live elemental landmarks, and hunt POIs for relics. At **midday**, tonight's **Weather Front** appears clearly on the horizon.
* **Dusk (~1:00) — Read the Sky & Prepare:** Siren, darkening sky, and rising swell warn of nightfall. Players decide where to hold tonight—a fortified ruin perch, a sheltered/ballasted raft, or an improvised high ledge—sculpt defenses, coat slick aprons, light hearths, and rescue lagging teammates.
* **Night (~2:30) — Rising Flood, Weather & Mutants:** The flat flood plane rises permanently over the night (`16 / 20 / 24 / 28 / 32 m` across nights 1–5; `120 m` total, +50% on Surge nights *(Proposed Call)*). Submerged static voxels below `water_y - cull_depth` cull cleanly; as the waterline rises, already-loose buoyant fragments float upward and lightweight dawn `TerrainDebris` flotsam spawns near loaded waterlines within the piece budget *(Proposed Call)*. Weather hits hardest at altitude while mutants emerge from the nearest water to hunt players.
* **Dawn — Survive & Ascend:** Surviving mutants retreat into the sea. In co-op, any unrescued downed players wake near the squad (having lost their tank contents). Lower city floors are gone forever; upper towers, skybridges, and floating islands are now closer to the new waterline.
* **Victory:** Survive Night 5; rescue arrives at Dawn 6.
* **Defeat:**
  * **Solo Mode:** **True permadeath**—one death immediately ends the run.
  * **Co-op Mode:** Downed players ragdoll on land or bob in water and can be revived on the spot (teammates can spray foam rafts underneath drowning friends or bounce/push them clear of hazards). If all players are simultaneously down, the run ends immediately.

### 5.2 Five Rules of Height *(Carried from Survive-Loop)*

Height is the single universal currency of survival:

1. **The flood claims everything below it permanently.** Safe ground shrinks every night.
2. **Going down is free; going up costs.** Dropping and deep-water landings are cheap; climbing and sculpting upward cost time and ammo—and any rough ramp you spray for yourself is a ramp climbers can use too.
3. **Rich materials sit low (and drown) or ultra-high (and hurt).** Waterline wrecks and islands hold accessible foam, timber, rubber, and fuel that tonight's flood will swallow; floating islands and the Spire hold steel, glass, and top upgrades at lethal fall and weather stakes.
4. **Mutants rise from the nearest water and climb.** On a ruin, they emerge at its waterline; on a raft, they surface directly beneath you.
5. **Deep water breaks every fall; hard ground kills.** Fall damage scales with landing-surface hardness (soft rubble/foam cushions; concrete/steel kills) for players and mutants alike.

---

## 6. Materials, Chemistry & World Economy

### 6.1 Signature Functional Materials (within `dk_voxel`'s 32-Material Cap)

The city uses `city_materials.tres`'s full natural palette for visual richness, anchored around distinct **functional material archetypes** so every material changes how the sprayer plays:

| Material Group | Hardness | Buoyancy | Movement / Physical Role | Key Chemistry Rules |
|---|---|---|---|---|
| **Sea Water** | — | — | Infinite propellant (baseline recoil on Stream, high-thrust on Jet), knockback wash, dousing. | Wets surfaces (conducts charge, turns rubble/sand to slick sludge, primes concrete for frost-crack), freezes to Ice when frosted or in cold. |
| **Rubble / Sand / Snow / Char** | 1 (Weak) | Sinks | Free emergency stairs/patch stock; soft landing cushion; chewed very fast. | Rubble/sand + wet → slick **Sludge** (dries back); sand + intense heat → **Glass**; rubble/sand + frost → hard **Permafrost** (3); burnt char crumbles away. |
| **Foam** *(Proposed Call: Hardness 1)* | 1 | **Floats** | Immediate Day-1 **sprayed raft** stock and light sea stepping-stones; soft landing, chewed fast. | Resists water soak, maximizes buoyant lift, non-flammable. |
| **Timber** | 2 | **Floats** | Sturdier **sprayed raft** hulls, light bridges, and hearth fuel. | Burns cleanly into char (fueling camp hearths). |
| **Rubber** | 2 | **Floats** | **High-restitution bounce surface** (launch pads, mutant bumpers, cushioned rafts) *(Proposed Call)*. | Electrical insulator (protects against Thunderstorm lightning and charged floors); holds and discharges static charge on contact. |
| **Ice / Glass** | 2 | Ice floats / Glass sinks | **Slick surfaces** (sheds climbers; fast downhill slides for players). | Ice melts near heat and shatters on heavy impact; brittle glass shatters under thermal shock or blasts. |
| **Fuel / Oil** | 2 | **Floats** | Sticky flammable trails, floating sea firebombs, explosive traps. | Floats and burns hot even on wet surfaces and open water (`22_oil.cpp`); evaporates cleanly when spent. |
| **Concrete / Brick** | 3 | Sinks | Solid fortifications, lethal fall aprons, high-damage ammo; chewed slowly. | Wet concrete + frost → cracks into weak rubble; thermal shock cracks brittle masonry. |
| **Rusted Steel / Steel** | 4–5 | Sinks | Unchewable armor, lethal high-hardness slugs, lightning rods & shock grids; sinks rafts if over-applied. | Highly conductive (`charge` wavefronts); rusted steel + intense heat → refined **Steel** (5); wet steel becomes slick; steel-on-steel scraping throws sparks. |

### 6.2 Procedural Flooded Archipelago & Expedition Pull

A 4×-scale procedural flooded metropolis framed by organic *Breath of the Wild*-style dense ruined-skyscraper ridges (no forced sightline hacks, no enterable interiors) and *PEAK*-style chaotic exterior geometry. Every POI archetype yields a distinct combination of **functional materials**, **live elemental sources**, and **sprayer upgrades** so sailing farther always unlocks new multipliers:

| Landmark (POI) | Functional Materials | Live Elemental Source | Relics Found *(Proposed Call)* |
|---|---|---|---|
| **Islands** *(Early, Low Stake)* | Foam, timber, rubber, sand | Occasional driftwood embers | **A few early relics (tank, bore, Wide Coat)** |
| **Wrecked Ships** *(Mid, Mid Stake)* | Fuel/oil drums, rusted steel, steel beams, rubber fenders | **Smoldering boilers & burning oil slicks** (live Fire/Heat) | **Mid relics (Mortar, Jet, Intake)** |
| **Seawalls** *(Mid–Late, Mid–High Stake)* | Concrete slabs, ice blocks, glass panes | **Ruptured cryo-vaults / high frost shelves** (live Deep Frost) | **Mid–late relics (Wide Coat, Mortar, Deep Tank, Intake)** |
| **Ruin Clusters & Skyline Ridges** *(Everywhere)* | Rubble, concrete, brick, scattered timber | Ambient only (weather-driven) | **Occasional stray relics** |
| **Floating Islands** *(Late, High Stake)* | Pure steel, glass, foam/rubber remnants | Exposed to **high-altitude storm charge & frost** | **The most relics, and the rare ones** |
| **Beacon Spire** *(Anytime Magnet, Extreme Stake)* | Pure steel, glass, upper-altitude ice | **Crackling lightning mast** (live Charge) & peak frost | **The richest relic cache** |

Every seed deals about 30 relics, always including at least four **Intake** relics (so hardness 5 can be reached), and all three persistent live elemental sources exist in the archipelago. Relics are **individual pickups** (claimed by one player—encouraging early squad role-splitting and wider exploration, with POI spawn counts scaled for squad size); the same relic taken twice stacks.

---

## 7. Night Sieges, Mutants & Weather

With automated traps gone, surviving a night is a live test of **geometry, material chemistry, weather reading, and active spraying**.

### 7.1 Mutant Roster (3 Roles, No Flyers)

Mutants obey the exact same physics, fall-hardness, slickness, and chemistry rules as players, serving as live demonstrations of world rules:

* **Climbers (Every Night):** Fast surface-crawlers rising from the nearest waterline and scaling rough walls toward players. *Sprayer counters:* the Wide Coat relic's slick skins (ice, glass, wet steel), rubber bumper walls, close-range pressure/water knocks onto hard concrete aprons, burning oil trails, charged wet steel, or hard-material Stream or Jet slugs.
* **Chewers (Night 2+, ~10% of wave):** Slower climbers that aggressively chew through solid voxels blocking their path. Chew time scales sharply with hardness (fast through rubble/timber, slow through concrete, **never** steel)—breaking lazy single-material rubble boxes.
* **Swimmers (Night 2+, ~10% of wave):** Fast aquatic hunters that never climb; they grab swimming players or latch onto the hulls of sprayed rafts to drag them downward. *Sprayer counters:* Recoil-jetting away, shocking the surrounding water, floating oil fires, or coating raft undersides slick/spiked with hard shots.
* **Kills Pay:** Dead mutants burst into collectible floating **fuel/oil** shards (`TerrainDebris`), rewarding aggressive night defense with tomorrow's fire and blast stock.
* **Anti-Grief Rule:** Mutants never intentionally chew out the base of a ruin to collapse an entire skyscraper, and climbers do not physics-shove players off ledges (they bite within reach).

### 7.2 Height-Scaled Weather Fronts (Primary Night Escalation)

Night 1 is clear. Nights 2–5 roll weather from the run seed (Nights 4–5 can pair two fronts simultaneously). Each front appears on the horizon at midday with a distinct silhouette and sky tint, arrives at dusk, lasts all night, and **scales linearly with altitude above the flood** (gentle at waterline, brutal on floating islands and high ruins):

| Weather Front | Systemic Rule | Punishes | Rewards |
|---|---|---|---|
| **Rain** | Sky-facing surfaces gain wetness steadily. | Open fires, timber hearths, climbing rough rubble (turns to slick mud). | Charged steel grids, free wet-steel slickness, frost combos. |
| **Thunderstorm** | Rain + periodic lightning striking the highest conductive point near players (charge + heat). | Camping on high steel perches. | Insulated rubber canopies, lower perches, harvesting free live Charge. |
| **Wind** | Directional wind force pushing light bodies/rafts and fanning fire downwind. | Light, unsheltered/unballasted rafts, fire upwind, exposed high perches. | Downwind fire walls, sailing rafts with the wind, leeward coves & ballasted rafts. |
| **Cold Snap** | Ambient temperature drops; wet voxels freeze to ice/permafrost. | Wet climbs, icy raft handling, high-altitude exposure. | Free instant ice skirts (just spray sea water!), hardening rubble into permafrost. |
| **Heat** | Ambient temperature rises; rapid drying and low ignition thresholds. | Timber forts and rafts. | Igniting approaches effortlessly. |
| **Fog** | Short sightlines for players and mutants; fire glow cuts through. | Visual navigation and early threat spotting. | Sprayed burning beacons, close-range Wide Coat traps. |
| **Surge** | Tonight's flood rises 50% higher than baseline. | Low or barely-tall ruin perches. | Sprayed rafts, high ruins, proactive vertical migration. |

---

## 8. Co-op Party Dynamics & Replayability

* **Day-1 Mixed-Tank Teamwork:** Because every tank holds whatever its owner siphoned, squads organically specialize on the fly—one player siphons sea water, another carries live embers from a wreck, a third hauls foam or steel—turning two players' sprays into live multiplicative combos from minute one.
* **Shared Sprayed Rafts:** Multiple teammates can simultaneously sculpt onto the same floating raft and twin-jet backward to haul heavier armored hulls across wide channels at speed.
* **Physical Comedy & Rescues:** Chemistry, slick surfaces, rubber bounces, and jet splashes affect friends and foes alike. Catching a falling teammate on a sprayed rubber pad, floating a downed friend on sprayed foam, or accidentally dousing the squad's only campfire drives *PEAK*-style proximity-voice comedy.
* **Roguelike Replayability:** Seeded procedural cities, weather schedules, and landmark upgrade distributions allow friend groups to share and replay seeds (or race fresh seeds) with instant run restarts.

---

## 9. Left to the Builder (Prototyping & Tuning)

The following implementation details and tuning curves are explicitly left to the builder to iterate on during playtesting:

* Exact day/dusk/night durations, per-night flood rise meters, and `cull_depth` threshold.
* Exact tank and relic numbers (the pool itself is the creator's separate pass), Wide Coat veneer thickness/brush implementation, and recoil thrust curves per material.
* Exact live-state decay timers inside the tank and exact dig rates, radii and reaches.
* Exact rubber restitution bounce velocity, hardness-to-damage curve, chew times per hardness, and mutant wave counts/caps.
* Visual/audio presentation of Tank material + live chemistry states (diegetic tank glow, frost, sparks, steam, drips), weather front silhouettes, HUD minimalism, and online co-op networking layer architecture (Phase 2+ after solo validation).
* Phased migration plan from the current repo state (stripping `addons/tk_build` and `native/`, replacing `DigTool`/`GameHand`/`Bucket` with `SiphonSprayer`, adding `VoxelFragment::build_sphere` and loosening in `addons/dk_voxel`, and updating headless tests and balance bots).
