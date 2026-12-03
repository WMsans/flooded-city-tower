# Game Design Document: Flooded Skyscraper Tower (Working Title)

## 1. Overview & Intent

**High Concept:** A 2–4 player co-op roguelike party game set in a flooded post-apocalyptic metropolis. By day, you and your friends sail, glide, and engineer sketchy contraptions between clusters of sunken skyscrapers to scavenge voxel materials and Zonai-style devices. By night, the flood rises permanently and mutant hordes swarm your anchored tower—forcing you to build higher, defend your Core, and survive until you reach the rescue altitude.

**The Why (Core Fantasy):** The heart of the game is **emergent, "toxic" engineering**—the *Tears of the Kingdom* / *Breath of the Wild* thrill of rigging an absurd contraption or chemistry combo that makes your friends yell *"Oh, I bet the game designer didn't think about this."* Paired with the scrappy, proximity-voice slapstick teamwork of *PEAK*, every run is a generator of shareable clips, chaotic rescues, and improvised physics comedy.

**Target Experience:**

* **Players:** 2–4 players online co-op; solo-playable as a secondary mode *(Proposed Call)*.

* **Session Length:** 30–45 minutes per run across 5–7 nights to reach the Rescue Altitude, with an optional Endless Mode after winning *(Proposed Call)*.

* **Tech Stack:** Godot 4.7, Jolt Physics, `dk-voxel-engine` (C++17 GDExtension), `tk-building-engine` (GDScript + C++ `BondServer` GDExtension).

## 2. Goals, Non-Goals, and Anti-Goals

### Goals

* **Multiplicative systemic play everywhere:** Physics (`tk-building-engine`) and BotW-style chemistry (`dk-voxel-engine`) interact seamlessly across skyscrapers, player-built towers, moving vehicles, dumped bucket water, and mutant hordes.

* **Freedom to build "toxic" contraptions:** Freeform welding, rotating, and combining voxel chunks with mechanical/elemental devices—everything is built by hand.

* **Readable sightline exploration:** Procedural skyscraper clusters designed around *Breath of the Wild*'s triangle rule so players navigate by landmarks and curiosity rather than HUD clutter.

* **High-stakes co-op comedy:** Physical downed-player rescues, friendly-fire physics/chemistry mishaps, limited *PEAK*-style inventory tension, and frantic dusk races back to the tower.

### Non-Goals

* Automated building or blueprint pasting (no Autobuild—everything is built by hand).

* Realistic structural engineering or load-bearing stress simulation (`BondServer` welds are intentionally rigid and non-sagging).

* Survival micromanagement meters (no hunger, thirst, or sleep bars).

* Competitive PvP or persistent multi-day MMO base-building.

* Volumetric flowing flood simulation (the rising flood is a flat global water plane).

### Anti-Goals (Failure Modes to Prevent)

* **Solved altitude cheese:** Floating the Tower Core straight to the rescue altitude on Day 1 using balloons/rockets and bypassing tower building.

* **Unfair grief-collapses:** Mutant AI intentionally chewing out the bottom foundation to delete 20 minutes of building.

* **Long spectator downtime:** Dead players forced to sit out half a run watching teammates build.

* **Addon-first compromises:** Letting current engine defaults dictate or cripple fun gameplay—addons always sit behind gameplay in priority.

## 3. Architectural Approaches Considered

Three ways of combining `dk-voxel-engine`, `tk-building-engine`, and multiplayer were evaluated:

1. **Fragment-built `BondServer` tower + lightweight part chemistry (host-authoritative):**
   Each welded `VoxelFragment` carries a simplified chemistry proxy (dominant material + temp/wet/burn/charge) propagating across `BondServer`'s bond graph, while `VoxelWorld` terrain runs full voxel chemistry.
   *Trade-off:* Faster path to systemic combos with lighter netcode, but welded parts burn/break as whole fragments rather than per-voxel carving.

2. **Voxel-merged tower (`merge_fragment`) + `tk_build` contraptions only:**
   Fragments attached to the anchored tower fuse back into `dk_voxel`'s `VoxelWorld`, gaining native C++ voxel chemistry and chunk culling for free, while `BondServer` handles bolted traps and vehicles.
   *Trade-off:* True voxel destruction on the tower with less custom code, but merged tower pieces lose `UltraHand` re-welding freedom and dynamic vehicles still need a separate chemistry bridge.

3. **Full local voxel grids inside every welded `VoxelFragment` (Selected):**
   Extend `dk-voxel-engine` in C++ so every `VoxelFragment` retains its own live local SDF grid and runs full `dk_voxel` chemistry and per-voxel carving even while welded inside a moving `BondServer` assembly.
   *Trade-off:* Highest C++ and networking complexity, **chosen** because voxels are meant to be destroyed everywhere—letting players and mutants carve, burn, freeze, or blast holes directly through welded tower walls and moving contraptions alike. The creator will implement and benchmark this extension in `dk-voxel-engine` first to validate performance and playability before full game production.

## 4. Core Gameplay Loop

A run plays out over escalating **Day / Dusk / Night / Dawn** cycles against a permanently rising flood:

1. **Day — Scavenge, Sail & Engineer:**

   * The flat flood plane rests at its current height. Yesterday's lower city floors are gone; higher skyscraper floors, rooftops, skybridges, and cranes are now reachable.

   * Players leave the anchored tower via swimming, gliders, or custom `tk_build` craft (rafts, fan-boats, rocket-skiffs, grappling rigs) in a *Wind Waker*-style island-hopping loop between skyscraper clusters.

   * Players tear `VoxelFragment`s out of skyscrapers (`tear_sphere()` / cutting tools) and scavenge `TkDevice`s, managing limited *PEAK*-style inventory slots (or physically hauling/welding extra loot onto cargo craft).

2. **Dusk — Race Home & Fortify:**

   * Visual and audio cues (siren, darkening sky, rising swell) warn that night is imminent.

   * Stranded or downed teammates trigger emergency rescue builds before nightfall.

   * Players extend the tower above the next flood line, move/secure the **Tower Core**, and bolt on hand-built traps.

3. **Night — Mutant Siege & Rising Flood:**

   * The flat water plane rises permanently to the new height.

   * Tower parts submerged below `water_y - cull_depth` are disabled/culled so performance stays flat and the tower can climb practically forever.

   * Material-driven climbing, leaping, and flying mutant hordes assault the tower. Mutants emerging from the flood arrive **wet**, immediately priming them for electrical and freeze combos.

4. **Dawn — Survive, Revive & Ascend:**

   * Surviving mutants retreat or burn off.

   * Any downed or left-behind teammates respawn at the Tower Core (having dropped their carried loot where they fell).

   * The squad surveys the newly accessible upper-city skyline and plans the next expedition.

### Win & Loss Conditions

* **Victory:** Build the anchored tower and raise/defend the Tower Core until reaching the **Rescue Altitude** (e.g., Night 5–7 rooftop evac / sky-beacon / rescue airship), with an optional Endless Mode continuation *(Proposed Call)*.

* **Defeat (Wipe):** The **Tower Core** drowns under the flood or is destroyed by mutants, OR all players are simultaneously downed.

## 5. World & Procedural City Design

* **Flooded Archipelago (*Wind Waker* Pacing):** A procedurally generated flooded metropolis arranged across an expanded ~280 m open-water archipelago—distinct points of interest and ruined-building clusters separated by wide flooded channels (≥ 28 m of water) and carved into hidden bays by broad multi-building mountain ridges so custom daytime transport rigs (fan-rafts, rocket-skiffs, flyers, bridge-layers) genuinely matter for crossing and hauling voxel loads.

* **Ruined Buildings as BotW "Triangles" (No Enterable Interiors):** Players do **not** enter city buildings. Ruined skyscrapers are solid, unenterable, tearable monoliths operating at two scales in *Breath of the Wild*'s triangle rule:
  * **Building-Triangle Massifs (`RUIN_MASSIF`):** 3–4 broad mountain-like ridges (60–86 m wide, 48–68 m tall) formed by 5–7 closely clustered leaning waffle-grid towers stepping down from a tall central apex over a shared craggy rubble skirt—actively occluding outer POIs from the starter foundation and revealing hidden bays as you sail around or climb over them.
  * **Standalone Ruined Clusters (`RUIN_CLUSTER`):** 2–3 medium-scale 3-tower leaning clusters acting as secondary local hills, sightline framers, and climbable urban cliffs.

* **PEAK-Style Random Exterior Generation:** Rather than authoring guaranteed climbable stairways or designer-verified routes, the generator follows *PEAK*'s philosophy—throwing bold exterior voxel shapes (tilted concrete slabs, protruding steel girders, askew shipping containers, rubble mounds, broken skybridge stubs, breach craters, and upper-altitude slick ice/sludge patches) randomly onto and around every POI. Exploring feels like scaling an unpredictable ruined mountain where players improvise with climbing and sketchy contraptions.

* **Five Risk/Reward POI Archetypes (All Visible from Day 1):**
  Runs begin on a fixed central starter foundation pad surrounded by open water, ringed by five distinct POI tiers layered by distance and altitude:

  * **Islands (*Wind Waker* — Early Game, Low Stake / Low Reward):** Low-lying sandy/overgrown rubble outcrops and sunken plazas topped with short ruined building stubs and timber docks near the waterline—forgiving early scavenging before the flood swallows them.

  * **Huge Static Voxel Ships (Mid Game, Mid Stake / Mid Reward):** Massive wrecked freighters and barges wedged and tilted in the flooded channels—steep rusted-steel hulls, timber decks, cargo containers, and broken masts rich in fuel drums, steel, and mid-tier devices.

  * **Huge Walls (*Attack on Titan* — Late Game, Mid Stake / Mid Reward):** Colossal concrete-and-steel seawall/dam monoliths towering 45–65 m above the water with deep buttresses, battle breaches, and wide walkable battlement crowns stocked with supply caches.

  * **Floating Islands (*Skyward Sword* — Late Game, High Stake / High Reward):** Torn-off city blocks with jagged tapered rock undersides and overgrown ruined tops suspended 45–85 m in the sky—requiring flight/launch contraptions and carrying severe fall stakes for high-tier loot.

  * **Beacon Spire ("Sheikah Tower" — Anytime Magnet, Extra High Stake / Extra High Reward):** One unmistakable 100–120 m salvaged broadcast/beacon monolith visible from anywhere in the archipelago, ringed by irregular cantilevered decks, slick upper-altitude ice hazards, and twin antenna masts—holding the Backpack and top-tier rewards.

* **BotW Triangle Rule Hide-and-Reveal Sightlines:** Layout validation enforces strict hide-and-reveal pacing without minimap clutter—from the starter foundation, players see the towering Beacon Spire peeking above the skyline plus 1–2 immediate early targets and inviting open-water channels (at most 5 non-massif POIs total), while at least half the archipelago (Ships, Huge Walls, outer Islands, Floating Islands) stays hidden behind the `RUIN_MASSIF` building-triangles until you sail around or climb a ridge. A distant ruined skyline continues beyond 360 m to the horizon.

## 6. Building, Voxel Materials & Multiplicative Chemistry

### Anchored Tower Core vs. Free Contraptions

* **Anchored Tower Core (Anti-Cheese Rule):** The Tower Core is **infinitely heavy** with respect to lifting/propulsion `TkDevice`s (`Balloon`, `Rocket`, `HoverStone`, `Fan`, etc.). Contraption devices physically cannot lift or fly the Core to the rescue altitude—players must build the anchored tower upward floor-by-floor and relocate/secure the Core onto higher anchored floors *(Proposed Call: if night falls while the Core is unlocked/unplaced, it remains vulnerable where it sits)*.

* **Free Contraptions:** Outside the Core's anti-lift rule, building is completely freeform. Players can bolt spinning traps, catapults, grinders, and elemental turrets onto the tower walls, or build detached vehicles and rescue rigs.

* **Submerged Part Culling & Partial Collapse *(Proposed Call)*:**

  * Any anchored tower part crossing below `water_y` pins to the world waterline anchor; parts below `water_y - cull_depth` are disabled/removed cleanly.

  * If an explosion, fire, or reckless cut severs connectivity between an upper section of the tower and the anchored base, the detached section transitions into a dynamic Jolt rigid body so partial collapses feel physical and slapstick without submerged culling ever unpinning a healthy tower.

### Scavenging & Inventory

* **Limited *PEAK*-Style Backpack:** Players start with **2 inventory slots** by default, expandable to **5 slots** by finding/equipping a backpack. Slots hold compact `TkDevice`s, tools (like the Water Bucket), or pocketable fragments—creating *PEAK*-style trade-offs between carrying tools, devices, or loot, while still letting squads physically carry or weld oversized `VoxelFragment`s onto cargo rafts.

* **Hand-Built Only:** There is no Autobuild or blueprint pasting—every tower floor, trap, and vehicle is assembled by hand, keeping improvised jank and dusk time pressure central to the comedy.

### Full Local Voxel Grids & Material Chemistry

* Every `VoxelFragment` retains its own local SDF grid and runs `dk-voxel-engine`'s BotW-style chemistry (`temperature`, `wetness`, `burn` / `fire_strength`, `charge`, `phase`) and per-voxel carving/destruction.

* **Voxel Water (Tool-Only):** Voxel water is *not* used for the rising flood; it exists strictly for player tools such as a **Water Bucket** (and ruptured rooftop water tanks) to douse fires, wet metal floors to conduct `ShockEmitter` arcs, or freeze into improvised ramps/shields.

* **Material Budget (within `dk_voxel`'s 32-material cap; proposed core set):**

  * *Wood / Office Timber:* Light, buoyant, flammable, low hardness.

  * *Concrete / Masonry:* Heavy, fireproof, medium-high hardness.

  * *Structural Steel / Metal:* Heavy, fireproof, highly conductive (`charge` wavefronts travel across welded structures).

  * *Glass / Facade:* Light, fragile, shatters cleanly on impact.

  * *Ice / Frozen Water:* Low friction (slippery trap floors), melts near heat.

  * *Volatile / Oil / Fuel Drums:* Ignites rapidly, triggers explosive chain reactions.

### Zonai-Style Devices (`tk-building-engine`) & Durability

* **Device Roster:** Built on `TkDevice` primitives (`Wheel`, `Fan`, `Rocket`, `Balloon`, `HoverStone`, `Stabilizer`, `SteeringStick`, `HomingCart`, `FlameEmitter`, `ShockEmitter`, `Cannon`, `TimeBomb`, `Spring`, `BreakOnImpact`).

* **BotW-Style Durability:** Devices degrade and burn out with use rather than running infinitely on a rechargeable battery—limiting player power, preventing permanent solved trap setups, and forcing continuous daytime scavenging and nighttime improvisation.

* **Trap Activation *(Proposed Call)*:** Devices toggle on/off via *TotK*-style physical hit-to-toggle or a `SteeringStick` seat, with optional simple pressure/proximity triggers for unattended tower traps.

## 7. Mutant Hordes & Destructible Siege

* **Material-Driven Siege:** Nighttime hordes combine climbing, leaping, and flying mutants that obey the same physics and chemistry rules as players.

* **Destruction Rules:** Voxels are meant to be destroyed—both mutants and players (misfired bombs, runaway fires, reckless cutting) will chip, burn, or blast holes in the tower during a siege. Partial collapses can happen from reckless building or friendly fire, **but** mutant AI will not intentionally target the bottom foundation to grief-collapse the whole tower.

* **AI Targeting & Anti-Cheese Fallback *(Proposed Call)*:** Mutants use surface-crawling/climbing navigation targeting players, the Tower Core, and physical obstacles directly blocking their path. If completely blocked by an overhang or unclimbable skirt (e.g., glass/ice), mutants chew through the blocking obstacle, stack/leap, or switch to ranged attacks rather than getting trivially stuck.

* **Proposed Mutant Archetypes *(Proposed Call)*:**

  * *Climbers / Swarmers:* Agile horde units scaling walls; countered by grinders, spring-yeeters, slippery ice, and fire.

  * *Blazers:* Ignite flammable voxels on contact or death; countered by water buckets, concrete/steel cladding, or explosive baits.

  * *Brutes:* Heavy hitters that chip high-hardness voxels and knock players off ledges; countered by catapults, shock-water combos, and cannons.

  * *Spitters / Flyers (Mid–Late Nights):* Punish pure vertical camping and threaten exposed Cores from above; countered by roofs, homing turrets, and anti-air rigs.

## 8. Co-op Party Dynamics & Roguelike Variety

* **Proximity Voice & Slapstick Comedy:** Built around *PEAK*-style voice-chat chaos—yelling across flooded avenues, accidentally launching teammates with a `Spring`, or watching a friend's raft catch fire mid-crossing.

* **Downed Rescue + Dawn Revive:**

  * Players who drown, fall, or get mauled enter a **downed** state (ragdoll / bobbing life-preserver).

  * Teammates can physically fish them out or haul them back using `UltraHand`, cranes, boats, or grappling rigs to revive them on the spot.

  * If a downed player is left behind at dusk, they automatically revive at the Tower Core at dawn (dropping their backpack loot where they fell).

  * **Solo Mode Downed Rule *(Proposed Call)*:** In solo play, going down triggers one emergency self-revive/Core-teleport per night (dropping backpack loot); a second down before dawn ends the run.

* **Roguelike Replayability *(Proposed Call)*:**

  * Daily/seeded procedural city layouts so friend groups can retry or compare runs.

  * Nightly weather/event modifiers (e.g., Thunderstorm amplifying electrical arcs, High Wind affecting gliders/balloons, Acid Rain eroding weak materials) and randomized skyscraper device caches.

## 9. Left to the Builder / Prototyping & Tuning

The following details are intentionally left open for iteration during prototyping:

* Exact day/dusk/night durations, flood rise height per night, and `cull_depth` threshold.

* Exact `TkDevice` durability curves, repair/replacement rates, and spawn frequencies.

* Exact voxel material hardness, ignition temperature, burn duration, and conductivity curves.

* UI/HUD minimalism, audio/SFX design, and cosmetic character customization.