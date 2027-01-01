# Elements, Reactions & Functional Materials

Detailed systems specification for **Flooded City Tower**'s five elements, 5×5 reaction matrix, traversal physics reactions, 25 functional materials, knowledge-lock transformations, and tank state lifecycle.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§3.2–3.3, §5)  
**Engine Reference:** `addons/dk_voxel/src/core/chemistry/` & `game/materials/city_materials.tres`

---

## 1. Design Principles & Decisions

Every chemical and material rule obeys *Breath of the Wild*'s three multiplicative laws—with zero tutorials, zero recipe UIs, and deterministic cause-and-effect:

1. **Elements transform materials:** Fire ignites timber and forges sand/rusted steel; Water turns rubble to mud and conducts charge; Frost freezes water into ice and cracks wet concrete; Oil waterproofs surfaces and slicks ramps; Charge magnetizes steel and energizes rubber.
2. **Elements transform other elements:** Every pair in the 5×5 matrix produces a clear, intuitive physical or chemical outcome—no dead combinations.
3. **Materials alone remain neutral:** Solid touching solid stays predictable until physics or an element intervenes.

### Key Settled Decisions (Including GDD Deltas)
* **Oil always explodes on Fire or Charge Spark:** Oil/Fuel has one unmistakable, zero-tutorial rule—any Oil coating, open oil pool, sea slick, or Fuel block detonates when lit by Fire (short sizzle telegraph) or Charge Spark (instant), scaled by oil concentration/volume. **Timber → Char** owns calm Cold Snap hearths, Fog beacons, and 900°C forging. *(Clarifies GDD §5.2's "hearth fuel / Fog beacon" phrasing; Smoldering Freighters hold unlit oil pools adjacent to burning boilers/timber so players can trigger chain reactions intentionally or accidentally.)*
* **Gravity is the killer on elemental launches:** Elemental traversal launches (**Steam Geyser**, **Charged Rubber**, **Oil Blast-Jump**) are joyful physical toybox tools—**0 damage** on Steam Geysers and Charged Rubber, and negligible **~5% chip/flinch** on Oil Blast-Jumps. The real danger is losing control and slamming into hard ground (concrete/steel) or falling into the harmful night flood.
* **Scarcity is the price of Rubber and Oil:** Rather than punishing players with heavy self-damage, **Rubber** and **Oil/Fuel** are deliberately **scarce, localized archipelago resources**. Spending them on bounce-pads, lightning roofs, waterproofing, blasting, or blast-jumps is an economic and expedition gamble—especially as the permanent flood claims low sites.
* **No state decay inside the tank:** Once siphoned, a material's live chemistry snapshot (burning, superheated, deeply frosted, charged, oiled, wet) persists **indefinitely** inside the tank until sprayed or displaced. *(Supersedes GDD §3.3 "Live State Decay". Hauling fire, frost, or charge home costs expedition time, daylight, and tank share rather than fighting a hidden decay timer.)*

---

## 2. The Five Elements (Chemistry Fields)

Elements exist in the voxel world as per-cell fields (`dk_voxel` 10 Hz chemistry tick) and enter a player's tank only attached to siphoned matter.

| Element | Engine Field(s) | Range & Rest | Propagation in World | Core Building & Traversal Identity |
|---|---|---|---|---|
| **Water (Wet)** | `wetness` (and `Mat.WATER`) | `0.0–1.0` (rest `0`, relax `0.05/s`) | Seeps to touching solids when `> 0.3` (`0.8×` share). Boiling (`> 100°C`) dries wetness and clamps non-oiled surfaces to `100°C`. | Infinite Day-1 recoil propellant, Heatwave cooling, dousing fires, priming concrete for frost-crack, conducting charge. |
| **Fire (Heat)** | `temperature`, `burn`, `fire_strength` | Temp `°C` (ambient `20°C`), `burn` s, `fire_strength` `0–1` (relax `0.5/s`) | Burning cells pull toward `burn_temperature`, radiate within 1.5 cells (biased upward), and offer `fire_strength`. Hot non-flammables (`>= 750°C`) offer ignition (`0.5`) to touching flammables. | Cold Snap hearths, Fog beacons, burning timber rigging to drop caches, forging (≥850°C), triggering Steam Geysers & Oil Explosions. |
| **Frost (Cold)** | `frost`, `temperature` | `0.0–1.0` (grows when `T < 0°C`, 2× faster if wet; thaws in `~40 s` at rest, faster `> 25°C`, releasing `0.8×` wetness) | Spreads across contacts while `frost > 0.5` and `T < 0°C`. Extinguish threshold: `frost > 0.3` puts out fire. | Heatwave cooling, Sea-Ice stepping-stones, forging wet rubble into hardness-3 Permafrost, cracking wet masonry into carvable Rubble, defusing oil, breaking wet shock circuits. |
| **Oil** | `oil` (and `Mat.FUEL`) | `0.0–1.0` (rest `0`, slow relax `0.003/s`) | Seeps across touching solids and contacts when `> 0.3` unless gelled by frost (`frost > 0.3`). Blocks incoming wetness & Downpour soak (`oil >= 0.2`). | Waterproofing coat (protects timber from Downpour & concrete from wet-frost crack), melt-proof slick speed ramps, explosive blasting & blast-jumping stock. |
| **Charge** | `charge` | `0.0–1.0` (rest `0`, fast relax `5.0/s`) | Sweeps `8 cells/tick` through conductors (`resistivity < 10.0`, attenuated by `exp(-0.1 * r)`). Joule-heats conductors up to `900°C`; `charge > 0.5` offers `fire_strength = 1.0`. | Magnetic steel pull & Cyclone raft-anchoring, super-charged Rubber catapults, rainproof remote Oil detonation, lethal Thunderstorm shock circuits. |

---

## 3. Complete 5×5 Element × Element Reaction Matrix

Every pair is symmetric and deterministic:

| | **Water (Wet)** | **Fire (Heat)** | **Frost (Cold)** | **Oil** | **Charge** |
|---|---|---|---|---|---|
| **Water (Wet)** | Soaks porous solids (`Rubble`/`Sand` → `Sludge` at `wet > 0.95`); wets surfaces. | **Steam Geyser:** Douses fire (`wet > 0.5`), clamps surface to `100°C`, erupts a **0-dmg vertical updraft** (~12–16 m lift) that wets players & nearby walls. | **Instant Ice / Permafrost / Frost-Crack:** Freezes open sea into temporary **Sea-Ice Crusts**; turns wet `Rubble`/`Sand` into `Permafrost` (H3); cracks wet `Concrete`/`Brick`/`Stone` into `Rubble` (H1). | **Waterproofing & Floating Slick:** Oil (`>= 0.2`) repels water/rain, keeping underlying timber dry & shielding concrete from wet-frost crack. On open sea, oil floats as an explosive slick. | **Conductive Circuit:** Wetness drops any surface's resistivity to `<= 5.0`, carrying lethal shock fronts across wet floors and rippling shock rings across open water. |
| **Fire (Heat)** | **Steam Geyser** *(see above).* | Sustained fire climbs upward and spreads across dry flammables (`Timber` `700°C`, `Char` `900°C`). | **Meltwater & Thermal Shock:** Rapidly melts frost/ice into wetness; cooling hot brittle materials (`Glass` `Δ250°C`, `Concrete`/`Stone` `Δ500°C`) in one tick shatters them. | **EXPLOSION (Sizzle Fuse):** Brief **~0.4 s** hissing/flaring telegraph, then detonates scaled by oil concentration/volume. Blasts ≤H4 masonry/ice/glass; launches players/rafts/debris (~5% chip dmg). | **Joule Ignition:** High charge (`> 0.5`) Joule-heats conductors up to `900°C` and emits live sparks (`fire_strength = 1.0`), igniting dry flammables. |
| **Frost (Cold)** | **Instant Ice / Permafrost / Frost-Crack** *(see above).* | **Meltwater & Thermal Shock** *(see above).* | Deepens chill; frozen brittle materials shatter at much lower impact impulses (`frozen_shatter_impulse`). | **Gelled Oil (Defusal):** Frost `> 0.3` gels oil—halting seepage and **preventing detonation** until thawed. Lets players safely handle or disarm oiled areas near fire/sparks. | **Insulating Freeze:** Frost `> 0.5` freezes moisture out of conductivity (`wet_of = 0`), **breaking wet electrical circuits** on soaked floors during Thunderstorms. |
| **Oil** | **Waterproofing & Floating Slick** *(see above).* | **EXPLOSION (Sizzle Fuse)** *(see above).* | **Gelled Oil (Defusal)** *(see above).* | Pools & coats accumulate concentration (`0.2–1.0`); slicks surfaces (near-ice slide that never melts in Heatwave). | **EXPLOSION (Instant Spark):** Instant detonation with **zero fuse delay**—works even in heavy **Downpour** where open flames struggle. Catastrophic on oil-waterproofed roofs during Thunderstorms. |
| **Charge** | **Conductive Circuit** *(see above).* | **Joule Ignition** *(see above).* | **Insulating Freeze** *(see above).* | **EXPLOSION (Instant Spark)** *(see above).* | Cascades across connected conductors and contacts (`4 contact passes/tick`), energizing touching Steel magnets & Rubber pads. |

---

## 4. Signature Physical & Traversal Reactions

These five emergent physical systems turn the 5×5 chemistry matrix into vertical traversal, rafting, and party chaos:

### 4.1 Steam Geyser (`Water + Fire`)
* **Trigger:** Sprayed Water hits a burning or superheated (`>= 200°C`) terrain/fragment surface; sprayed Fire/burning matter hits open sea water or soaked (`wet >= 0.5`) terrain; or a mixed tank fires alternating Burning Timber + Water shots onto the same spot. Terrain and open-sea contacts both call `Geyser.erupt`, with a **0.8 s per-spot cooldown within 2.5 m** (`Geyser.reset_cooldowns()` on city/run reset) so one spot cannot chain-spam.
* **Physical Behavior:** Spawns a localized rising updraft column (**radius 2.5 m**, **height 14 m**, **duration 2.5 s**, `LIFT = 25.9 m/s` ≈ 14 m player apex; capped upward impulse for rafts and loose fragments). The reaction contact also stamps a **1.2 m** sphere (`100°C` / wetness `1.0` / `fire_strength = 0`), while the plume wets voxels in its column and adds `+0.8` wetness to launched players.
* **Player Damage:** **0 damage.** *(Scalding steam is strictly reserved for the Surge weather front's night flood-steam, visually distinct by dark boiling water & red-orange embers.)*
* **Trade-off / Consequence:** Douses the source fire (consuming the fuel/heat) and **soaks the launched player and adjacent walls**—meaning wet footing and slick masonry at the top of the plume; you must land on a ledge, spray a shelf mid-air, or chain into another launch.

### 4.2 Charged Rubber Catapult (`Charge + Rubber`)
* **Trigger:** `Rubber` voxels directly touching a charged conductor (`charge >= 0.3`), hit by a charged sprayed shot, or struck by Thunderstorm lightning absorb a localized **static charge** (`static_charge` stored for **~20 s** without propagating or electrocuting).
* **Physical Behavior:** Walking and standing on Rubber is normal. Landing on Rubber deals **0 fall damage** and bounces the body back at **`0.8` of its landing speed** (`bounce = 0.8`). **Pressing jump while on Rubber** launches **6–8 m** up; on **Charged Rubber** that jump launches **14–18 m along the pad's surface normal** (angled pads act as long horizontal chasm launchers; vertical pads act as side-kick bumpers). Both rubber and charged-rubber jumps fire `on_bounce`. Steam Geysers still launch with no jump needed. Launches loose props and teammates identically.
* **Player Damage:** **0 damage** (Rubber fully insulates the builder from shock).
* **Trade-off / Consequence:** **Rubber is scarce**, and the boost lasts only while energized (unless anchored directly against a persistent live Charge source like the Beacon Spire's wet steel).

### 4.3 Oil Explosion & Blast-Jump (`Oil + Fire / Charge Spark`)
* **Trigger:** Any Oil-coated voxel (`oil >= 0.2`), open oil pool, floating sea oil slick, or `Mat.FUEL` drum/block meeting Fire (~0.4 s telegraph) or Charge Spark / Lightning (instant), unless gelled by Frost (`frost > 0.3`).
* **Scaling by Volume/Concentration:**
  * *Thin oil coat (`0.2–0.5`):* Small blast (**radius ~2.5 m**, cracks ≤H3 masonry/ice/glass, modest ~10 m pop).
  * *Concentrated oil / sea slick (`0.5–1.0`):* Standard blast (**radius ~4.0 m**, cracks ≤H4 masonry/rusted steel/ice/glass, **~18–22 m** omnidirectional launch).
  * *Solid `Mat.FUEL` drum / stacked pools:* Heavy chain blast (**radius ~5.5 m**, craters ≤H4 structures, **~22–25 m** launch, triggers adjacent oil/fuel in cascading chain reactions).
  * **Pure Steel (Hardness 5)** and **Foundation (255)** always withstand explosions intact.
* **Player Damage:** **~5% HP chip/flinch** (negligible direct damage; never cheaply one-shots a healthy solo runner). Players and loose bodies take strong omnidirectional impulse + brief tumble—so surviving a blast-jump depends on aiming into deep daytime water or onto a pre-built Foam/Rubber catch-pad.
* **Trade-off / Consequence:** **Oil is scarce**, blasts destroy surrounding shelter structure (and ignite nearby dry timber!), and oil-waterproofed roofs become ticking bombs near hearths or Thunderstorms.

### 4.4 Magnetic Steel (`Charge + Steel / Rusted Steel`)
* **Trigger:** Any `Steel` or `Rusted Steel` voxel/fragment holding `charge >= 0.5` (works on **both static terrain/ruins and loose fragments**).
* **Physical Behavior:** Projects an attraction field (**reach ~9 m**, inverse-square pull capped at `40 m/s²`) acting on:
  1. Loose `Steel` and `Rusted Steel` fragments/shards.
  2. **Steel-ballasted rafts** (any floating raft containing ≥15% steel/rusted-steel mass)—letting players physically **magnet-anchor** rafts against Cyclone gusts, or winch boats toward a charged pier.
  3. **Dropped / perched Relics** (metallic relic cores)—letting creative players yank distant relics across chasms or out of hazards from safe perches.
* **Trade-off / Consequence:** Charged steel conducts lethal shock to anyone touching it barefoot (must stand on dry non-conductors or insulate with Rubber) and Joule-heats adjacent timber toward ignition.

### 4.5 Open Sea Surface Reactions (Flat Flood Plane)
Because the ocean is a flat plane rather than solid voxel terrain, spraying matter or states onto open water spawns localized physical responses without freezing or solidifying the ocean:

| Sprayed Onto Open Sea | Result | Persistence & Rules |
|---|---|---|
| **Buoyant Solids** (`Foam`, `Timber`, `Rubber`, `Ice`) | Spawns a floating **Raft** (`VoxelFragment` + `RigidBody3D`); subsequent shots striking it fuse and grow the hull organically. | Permanent until destroyed/eroded (Harmful Night Water erodes `Foam` fast and `Timber` slowly). |
| **Dense Solids** (`Rubble`, `Concrete`, `Steel`, `Glass`, etc.) | Sinks immediately and is lost—*unless* sprayed onto an existing buoyant hull, where real density adds weight/ballast or capsizes it. | Sinks out of play on bare sea; stays fused on raft decks (always clearable by teammates' siphons). |
| **Frost (on any carrier)** | Spawns a temporary floating **Sea-Ice Crust** (`Ice` fragment, ~2.5 m wide per shot)—instant stepping-stones or frantic emergency sprint bridges. | Melts in **~25 s** by day, **~10 s** in harmful night water; shatters on blasts or heavy impacts. |
| **Oil / Fuel** | Spawns a floating **Oil Slick** surface zone (~3 m radius per shot). | Lingers **~90 s** (or until detonated). Explodes on Fire (0.4 s) or Charge Spark (instant), launching rafts and swimmers skyward. |
| **Fire / Burning Matter** | Erupts an immediate **Steam Geyser** on the water surface, dousing the burning carrier. | ~2.5 s updraft plume (~12–16 m launch, 0 dmg). |
| **Charge** | Emits an expanding **Shock Ripple** across the water surface (~8 m radius, ~1.5 s). | Zaps swimmers and touching wet/metal hulls, and instantly detonates any overlapping floating Oil Slicks. |

---

## 5. Complete Functional Material Specification (25 Engine IDs)

All 25 IDs in `game/materials/city_materials.tres` are preserved and mapped cleanly into the GDD's 9 functional archetypes.

* **Buoyancy threshold:** Sea water density = `1000 kg/m³`. Materials `< 1000` float; `>= 1000` sink.
* **Fall-Damage Tier:** Soft (`0.15×` fall dmg — cushion), Cushion-Bounce (`0×` + bounce), Medium (`0.6×`), Hard (`1.0×`), Lethal (`1.6×` — kills from moderate heights).
* **Scarcity Tier:** Abundant (everywhere), Common (ruins/shore), Localized (specific POIs/bands, drowns early-mid), **Scarce** (rare high-value pockets — Rubber & Oil/Fuel).

| ID | Material | GDD Group | Hard. | Density (Buoy.) | Scarcity | Fall Tier | Key Physics & Chemistry Rules |
|---:|---|---|---:|---|---|---|---|
| 6 | **Water** | Sea Water | 1 | `1000` (Liquid) | Abundant | `0×` (deep) | Infinite Day-1 recoil propellant; wets/douses/cools; `<= -5°C` → `Ice` (4); `>= 100°C` boils away (unless oiled); conductive (`r=0.5`). |
| 0 | **Rubble** | Rubble/Soft | 1 | `1800` (Sinks) | Abundant | Soft | Cheap emergency stairs & cushions. `wet > 0.95` → `Sludge` (12); full `frost` → `Permafrost` (13). |
| 7 | **Broken Concrete** | Rubble/Soft | 1 | `2200` (Sinks) | Common | Medium | Inner core of cracked concrete. Wet + full `frost` → `Rubble` (0); `shock_delta 500°C` cracks away. |
| 17 | **Sand** | Rubble/Soft | 1 | `1600` (Sinks) | Localized | Soft | Low-island beaches. `wet > 0.95` → `Sludge` (12); full `frost` → `Permafrost` (13); **Forge (`>= 850°C`, 4 s) → `Glass` (24)**. |
| 22 | **Snow** | Rubble/Soft | 1 | `500` (**Floats**) | Localized | Soft | Cryo-Vaults & Cold Snap drift. Rest `-5°C`; `>= 2°C` → `Water` (6). Softest landing cushion; cools Heatwave. |
| 12 | **Sludge** | Rubble/Soft | 1 | `1900` (Sinks) | Emergent | Soft | Formed by soaked Rubble/Sand (`friction 0.2`, slick drag). Dries (`wet <= 0.1`, unfrozen) back to `Rubble` (0). |
| 10 | **Char** | Rubble/Soft | 1 | `350` (**Floats**) | Emergent | Soft | Left by burnt Timber/Overgrowth. **Re-ignites at `350°C` and burns at `900°C` for `20 s`** (primary player-made forging fuel for Glass & Steel!). Crumbles easily (`frozen_shatter 5`). |
| 15 | **Overgrowth** | Rubble/Soft | 1 | `900` (**Floats**) | Common | Soft | Fast-burning tinder (`ignites 220°C`, `6 s`, `650°C` → `Char`). Good kindling; risky roof decor in Heatwave. |
| 21 | **Foliage** | Rubble/Soft | 1 | `700` (**Floats**) | Common | Soft | Light tinder (`ignites 220°C`, `6 s`, `650°C` → `Char`). Floats lightly; burns rapidly. |
| 9 | **Foam** | **Foam** | 1 | `60` (**High Float**) | Localized | Soft | Premier Day-1 raft hull & blast-jump catch-pad. Non-flammable, thermal insulator (`k=0.02`). **Eroded quickly by Harmful Night Water** & smashed by Storm Debris. |
| 2 | **Timber** | **Timber** | 2 | `650` (**Floats**)* | Localized | Medium | Sturdier raft hulls, walkable bridges, & primary **Cold Snap hearth fuel** (`ignites 250°C`, `12 s`, `700°C` → `Char`). Eroded slowly by Harmful Night Water. |
| 8 | **Rubber** | **Rubber** | 2 | `950` (**Floats**) | **Scarce** | **Cushion-Bounce** | High-bounce launch pad (`bounce 0.8`), safe catch-pad, **electrical insulator (`r=INF`)** against Thunderstorms. **+ Charge → 14–18 m Kinetic Catapult (0 dmg)**. Slow burn (`300°C`, `25 s`). |
| 4 | **Ice** | **Ice / Glass** | 2 | `900` (**Floats**) | Localized / Emergent | Hard | Near-zero friction (`0.02`) speed slides & temporary cracked-ice Sea-Ice floes (`ice_crack` PBR texture set). Rest `-10°C`; melts `>= 5°C` → `Water` (6); shatters under blasts/heavy impacts. |
| 24 | **Glass** | **Ice / Glass** | 2 | `2500` (**Sinks**)* | Localized / Forged | Hard | Slick sheer panels (`friction 0.25`); shatters violently on impact (`shatter_impulse 40`), blasts, or **thermal shock (`Δ250°C`)**. Forged from `Sand`. |
| 5 | **Fuel (Oil)** | **Fuel / Oil** | 1 (pool) / 2 (drum) | `800` (**Floats**) | **Scarce** | Medium | Waterproof coat, melt-proof speed ramp, & **explosive blasting/blast-jump stock**. Seeds `oil` field; **detonates on Fire (0.4 s) or Charge Spark (instant)** unless frost-gelled (`frost > 0.3`). |
| 1 | **Concrete** | **Concrete / Brick** | 3 | `2400` (Sinks) | Abundant | Lethal | Storm-debris roof armor & heavy raft ballast. **Wet + full `frost` → `Rubble` (0)**; cracked by Oil blasts & thermal shock (`Δ500°C`). |
| 14 | **Brick** | **Concrete / Brick** | 3 | `2000` (Sinks) | Abundant | Lethal | Rough skyscraper facades; storm-debris armor. Same chemistry weaknesses as Concrete (wet+frost → `Rubble`, Oil blasts, `Δ500°C`). |
| 13 | **Permafrost** | **Concrete / Brick** | 3 | `1900` (Sinks) | Emergent | Hard | Player-forged storm armor from wet `Rubble`/`Sand` + `Frost`! Rest `-5°C`; melts back to `Rubble` (0) at `>= 5°C` (fails in Heatwave or next to a hearth). |
| 19 | **Moss Stone** | **Concrete / Brick** | 3 | `2200` (Sinks) | Common | Lethal | Ruin/island masonry. Wet + full `frost` → `Rubble` (0); `shock_delta 500°C`. |
| 23 | **Weathered Stone** | **Concrete / Brick** | 3 | `2400` (Sinks) | Common | Lethal | Ruin/seawall stone. Wet + full `frost` → `Rubble` (0); `shock_delta 500°C`. |
| 16 | **Rock** | **Hard Stone** | 4 | `2600` (Sinks) | Common | Lethal | Heavy seawall/island bedrock. Wet + full `frost` → `Rubble` (0); blasts crack it; `shock_delta 500°C`. |
| 20 | **Cliff Rock** | **Hard Stone** | 4 | `2600` (Sinks) | Common | Lethal | Steep natural cliff walls. Same rules as `Rock`. |
| 18 | **Rusted Steel** | **Steel** | 4 | `7600` (Sinks) | Common | Lethal | Freighters & mid-ruins. Conductive (`r=0.6`), magnetic when charged, cracked by heavy Fuel blasts. **Forge (`>= 850°C`, 4 s) → `Steel` (3)**. |
| 3 | **Steel** | **Steel** | 5 | `7800` (Sinks) | Abundant (High) | Lethal | Skyscraper/Spire backbone. **Blast-proof & storm-debris-proof** armor, lightning rods, magnetic anchors (`r=0.1`). Sinks rafts if over-applied; ultra-slick when wet. |
| 11 | **Foundation** | Bedrock | 255 | `2400` (Static) | Deep Seafloor | Lethal | Uncarvable world floor & live landmark cores. Immune to all chemistry and blasts. |

*\*Shipped `city_materials.tres`: `Glass` density `2500` (sinks) and `Timber` density `650` (floats).*

---

## 6. Knowledge-Lock Transformations: Weakening vs. Forging

Players never need to wait for `Intake` hardness relics (1 → 5) to breach hard structures or build durable shelters. Chemistry moves materials cleanly in both directions:

### 6.1 Early Excavation & Demolition (Weakening Hard Materials)
| Target Material (Hardness) | Knowledge-Lock Bypass (Usable at Hardness 1) | Result |
|---|---|---|
| **Concrete / Brick / Stone / Rock** (H3–4) | **Wet + Frost** (`wet > 0.3`, chill to `frost = 1.0`) | Cracks directly into **`Rubble` (H1)** — carvable immediately. |
| **Concrete / Brick / Stone / Rusted Steel** (H3–4) | **Oil + Fire / Charge Spark** (Explosion) | Craters and blasts masonry/rusted steel outright (or cracks outer concrete into `Broken Concrete` H1). |
| **Glass (H2) / Concrete & Stone (H3–4)** | **Thermal Shock** (heat hot, then flash-cool with Water/Frost beyond `Δ250°C` / `Δ500°C`) | Shatters/cracks away cleanly in a single tick. |
| **Ice (H2) / Permafrost (H3)** | **Fire / Heat** (`>= 5°C`) | Melts into `Water` (6) or `Rubble` (0). |
| **High-perched Steel/Concrete Caches** | **Burn or Blast Soft Supports** (`Timber` / `Rubble` / `Overgrowth`) | 6-connected loosening drops the intact cache or relic pedestal under gravity. |

### 6.2 Field Construction & Upgrading (Forging Stronger Materials)
| Base Material (Hardness) | Forging Process | Result (Hardness) |
|---|---|---|
| **Rubble / Sand** (H1) | **Wet + Frost** | **`Permafrost` (H3)** — instant Storm-Debris-proof roof armor (melts if heated!). |
| **Sand** (H1) | **Intense Heat (`>= 850°C` for `4 s`)** | **`Glass` (H2)** — smooth slide ramps & brittle trap/window panes. |
| **Rusted Steel** (H4) | **Intense Heat (`>= 850°C` for `4 s`)** | **`Steel` (H5)** — blast-proof, storm-proof skyscraper armor & strong magnet/lightning rod. |

**Three Valid Forging Heat Sources (`>= 850°C`):**
1. **Smoldering Freighter Boilers** (`900°C` live landmark — early-game opportunity before it drowns).
2. **Stoked Char Hearths** (`Timber` burns at `700°C` → leaves `Char`; re-igniting `Char` burns at **`900°C` for `20 s`** — portable late-game forge anywhere!).
3. **Joule-Heated Charged Steel** (`40_charge.cpp` heats active charged steel up to **`900°C`** — Beacon Spire / Thunderstorm forging).

---

## 7. Tank Mix & State Lifecycle

* **Single LIFO Mixed Tank:** `Tank` is a run-length LIFO stack (`layers`, oldest bottom → active nozzle tip on top) of `{material, amount, state}` records, with base capacity **80 units** (`1 unit = 0.52 m³`) scaling through relics. No chambers, no material picker, no manual vent button. A legacy `held` summary mirror (`{material: {amount, state}}`) is rebuilt from `layers` for relic compatibility.
* **Bottom-First Full-Tank Displacement:** Every siphon pulse carves its full 1.50 m sphere volume out of the world. Siphoning the same material as the top layer tops up and blends that layer; a new material pushes a new top layer. When full, **oldest bottom layers lose units first**—so a player with a full tank can *always* siphon emergency Water, Frost, Burning Timber, or Oil on the fly without ever jamming.
* **State Blending per Layer:** Each layer keeps its own blended chemistry fields (`temperature`, `wetness`, `oil`, `burn`, `fire_strength`, `frost`, `charge`), weighted by amounts when refilled with the same material. The legacy `held` mirror blends repeated materials the same way.
* **Chemically Inert Inside Tank:** Distinct materials held together in the same tank **never react with each other while stored** (Sea Water will not extinguish Burning Timber in a separate layer).
* **Zero State Decay Inside Tank:** Live chemistry states stored in the tank **do not decay over time**. Carried fire, frost, charge, or heat stays live indefinitely until sprayed into the world or displaced by new siphoning.
* **LIFO Spray Draw (Newest First):** Each sprayed shot pops one unit from the **active top layer** first, so a mixed tank sprays in reverse siphon order and never rolls a random material from the mix.
  * *Emergent Combo Spraying:* Intentionally alternating Burning Timber and Sea Water layers fires hot then wet shots—**automatically erupting Steam Geysers** at the same spot. Alternating Wet Rubble + Frosted Snow stacks build **Permafrost**; Oil + Charged/Burning layers become an improvised **explosive mortar**.
* **Compact Elemental Splashes:** Water, Fuel, and reactive state-carrying carriers (low-tier solids with fire ≥ `0.3`, temperature ≥ `200°C`, frost ≥ `0.4`, charge ≥ `0.3`, or oil ≥ `0.3`) fire as compact chemistry splashes: **0.65 m** visual radius, **1.35 m** chemistry stamp radius, **1.4 s** lifetime, **2** units for Water / **3** for other elements, at `0.10 s` cadence. They stamp live chemistry onto terrain, fragments, and sea/raft surfaces but **never stamp solid building voxels**. Rubber and uncharged/untagged solids remain solid boulders (base **1.25 m** radius, volume-priced).
* **Never Misfires When Low:** If remaining tank units are below a shot's `cost`, the shot still fires at full size and consumes whatever remains. Only a `0`-unit tank cannot spray.

---

## 8. Implementation Notes & Shipped Tuning

Shipped behavior in the current `dk_voxel` / `game/` implementation:

1. **LIFO Tank (`game/player/tank.gd`):** Run-length `layers` stack with `BASE_CAPACITY = 80`, bottom-first overflow trim, `held` legacy mirror, `clear()`, `top_layer()`, and `stack_layers()`. `draw()` pops the active top layer first; `SiphonSprayer` syncs capacity from the `tank_capacity` stat.
2. **Chunky Blocks & Compact Splashes (`game/player/siphon_sprayer.gd`, `game/player/shot.gd`):** `BASE_SHOT_RADIUS = 1.25 m` solid boulders, `BASE_DIG_RADIUS = 1.50 m` dig bore, `Shot.cooldown = 0.18 s`. Elemental splashes use `SPLASH_VISUAL_RADIUS = 0.65`, `SPLASH_STAMP_RADIUS = 1.35`, `STAMP_LIFETIME = 1.4 s`, `SPLASH_COOLDOWN = 0.10 s`, cost `2` Water / `3` other elements, and never stamp solid voxels.
3. **Wet+Frost Cracking (`25_frost.cpp`):** `WET_GROW` raised `2.0 → 3.5`, so wet cells freeze into frost at 3.5× the dry rate and **1–2 quick Water+Frost splashes** reliably crack H3 Concrete/Brick into carvable H1 Rubble.
4. **Glass & Masonry Thermal Shock (`26_thermal_shock.cpp`):** Brittle materials crack in one tick when cooling exceeds `shock_delta`—Glass `Δ250°C`, Concrete/Stone `Δ500°C`; heating alone never cracks.
5. **Terrain/Sea Steam Geysers (`game/behaviours/geyser.gd`):** Both terrain and open-sea Water+Fire contacts call `Geyser.erupt`; 0-dmg 2.5 m × 14 m × 2.5 s column, `LIFT = 25.9`, **0.8 s per-spot cooldown within 2.5 m**, reset via `Geyser.reset_cooldowns()`.
6. **Other Chemistry & Traversal Rules:** Oil waterproofing/explosion rules, charged rubber storage, open-sea ice/oil/geyser reactions, oiled/charged/frozen fragment contacts, and Magnet's 9 m steel pull remain implemented as specified in §§3–6; `Magnet` now prioritizes player-built (`city.built`) or charged loose-fragment steel over ambient static steel.

### 8.1 Carryable Low-Poly Physics Toys (5 Scatter + 4 Landmark) & Weather Rules

All nine authored toys (`game/world/toys/`, `ToyProp extends RigidBody3D`) are clean, non-voxelized low-poly props on Layer 3 (`collision_layer = 4`, `collision_mask = 15`) with **zero downward ground chemistry leaking** on spawn (fire and electric toys cast local-space horizontal & upward bowl/terminal probes only—standing upright on grass, timber decks, or steel never leaks downward, while tipping or carrying them against walls/ice/steel triggers immediate reactions). Legacy voxel-stamping `Landmark` cores and voxel `Loot` drums are retired. Players can walk-push them, pick up and carry them with **`Ctrl`** (throw a held toy with `Spray`/`RMB`; automatic sprayer lock while carrying; auto-released on climb/swim/death/deplete), siphon Hardness-1 scoops (`16` units; unlimited `max_scoops = -1` on the 4 landmark toys) from their Layer-5 `SiphonArea`, or trigger them with sprayer shots (`receive_shot()`):

| Toy (Tier) | Mass / Scoops / Buoyancy | Direct Shot & Proximity Rules | Weather & Water Rules | Siphon Payload |
|---|---|---|---|---|
| **`BlazingBrazier`** *(Scatter)* | `18 kg` · `3` · sinks | Water/wet shot → `14 m` `Geyser.erupt()` (while `lit`). Fire/charge shot → relights (if sheltered). Warmth (`6 m`), ignites `FuelDrumToy` (`1.8 m`, `0.8 s` fuse), melts adjacent `Ice`/`Snow`/`Timber` via local side/top bowl probes (`r = 0.85 m`, no downward probe). | Unsheltered **Blizzard squall** snuffs flame (`2.0 s` grace) and blocks relighting until sheltered. Flood (`depth > 0.35 m`) erupts one geyser, sets `lit = false`, and sinks. | `Mat.CHAR` (`700°C`, `fire_strength: 0.95`) — requires `lit == true`. |
| **`CampfireToy`** *(Landmark · Sunken Islands)* | `22 kg` · **∞** · sinks | Extends `BlazingBrazier` (`warm_reach = 6.5 m`, `heat_origin_y = 0.42 m`, swappable `LitModel`/`UnlitModel` stone-ring visuals). Safe upright on grass/timber; ignites `FuelDrumToy` (`1.8 m`) and melts side/top targets. | Unsheltered **Blizzard squall** snuffs flame (`2.0 s` grace, swaps to `UnlitModel`); relights when sheltered. Flood (`depth > 0.35 m`) erupts one geyser, extinguishes, and sinks. | Unlimited `Mat.CHAR` (`700°C`, `fire_strength: 0.95`) — requires `lit == true`. |
| **`ShipBoilerToy`** *(Landmark · Freighters)* | `36 kg` · **∞** · sinks | Extends `BlazingBrazier` (`warm_reach = 8.0 m`, `fuel_ignite_reach = 2.2 m`, `heat_origin_y = 0.80 m`, `side_probe_len = 1.15 m`, `geyser_scale = 1.0`). Safe upright on listed ship timber decks. | **`windproof = true`** (enclosed furnace stays lit through Blizzard squalls). Flood (`depth > 0.55 m`) erupts full Steam Geyser, extinguishes, and sinks. | Unlimited `Mat.CHAR` (`700°C`, `fire_strength: 0.95`) — requires `lit == true`. |
| **`FuelDrumToy`** *(Scatter)* | `14 kg` · `3` · **buoyant** | Starts inert. Fire/hot shot → `0.6 s` fuse; charge shot → `0.25 s` fuse; burning floor/brazier → `0.8 s`; nearby blast → `0.15 s`. Explodes `r = 4.5 m, H4, 700°C` with pulsing spark telegraph. | Floats on water. **Thunderstorm lightning** and **Heatwave flares** never auto-ignite fuel drums. | `Mat.FUEL` (`oil: 1.0`). |
| **`RubberBumperToy`** *(Scatter)* | `16 kg` · `2` · **buoyant** | Charge shot or `SparkBoxToy`/`HeavyBatteryToy` or charged floor (`>= 0.3`) energizes for `20.0 s`. `Surface.read()` reports `Mat.RUBBER` (bounce, fall cushion, shock insulation; charged jump catapults along `global_basis.y`). | Floats upright on water. **Thunderstorm** strikes can energize nearby pads without destroying them. | `Mat.RUBBER` (`{}`). |
| **`CryoTankToy`** *(Scatter)* | `15 kg` · `3` · sinks → ice | Fire/hot shot → `2.8 m` Frost Burst (costs `1` scoop). Blast or impact `> 10 m/s` → `3.2 m` shatter burst and depletes. Cools player (`6 m`) & shields floor (`r = 3 m`) from flares. | Unsheltered sky-exposed **Heatwave flare** pauses cooling mist until brought into shade. Flood (`depth > 0.25 m`) spawns a `SeaIce` slab underneath, seats the tank on top, and consumes `1` scoop. | `Mat.SNOW` (`frost: 1.0`, `-40°C`). |
| **`IceCoreToy`** *(Landmark · Seawalls)* | `26 kg` · **∞** · **buoyant** | Extends `CryoTankToy` (`cooling_reach = 7.5 m`, `shatter_on_blast = false`, `shatter_on_impact = false`). Fire/hot shot or nearby blast → `3.0 m` Frost Burst (`1.5 s` cooldown, never depletes). | **`flare_shade_immune = true`** (shields players & floor outdoors during Heatwave flares). Floats indefinitely as a living iceberg; in open floodwater (`depth > 0.15 m`), freezes cracked-ice `Mat.ICE` `SeaIce` floes (`4.0 s` cooldown, `SeaIce.has_crust_near(..., 2.4)` guard). | Unlimited `Mat.SNOW` (`frost: 1.0`, `-40°C`). |
| **`SparkBoxToy`** *(Scatter)* | `14 kg` · `3` · sinks | Water/wet shot → `2.2 m` arc burst. Local side/top terminal probes only (`terminal_origin_y = 0.45 m`, no downward leak!). Charges `RubberBumperToy` (`2.2 m`), sparks `FuelDrumToy` (`1.5 m`, `0.25 s` fuse), magnetizes/charges contacted `Steel`/`Rusted Steel`. | Flood (`depth > 0.25 m`, `< 3.0 m`) emits `FloodHazards` charge pulse every `2.0 s`. | `Mat.RUBBLE` (`charge: 1.0`). |
| **`HeavyBatteryToy`** *(Landmark · Beacon Spire)* | `28 kg` · **∞** · sinks | Extends `SparkBoxToy` (`rubber_reach = 2.8 m`, `fuel_reach = 1.8 m`, `terminal_origin_y = 0.50 m`, `side_probe_len = 0.95 m`, `water_arc_radius = 2.8 m`). Safe upright on steel Spire collars; arcs on water shots and energizes side/top steel. | Flood (`depth > 0.25 m`, `< 3.0 m`) emits `FloodHazards` charge pulse every `2.0 s` until drowned. | Unlimited `Mat.RUBBLE` (`charge: 1.0`). |
