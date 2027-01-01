# Archipelago World, POIs & Multiplicative Situations

Detailed level-design and procedural-generation specification for **Flooded City Tower**'s archipelago scale, elevation bands aligned with Day-3 city submergence, *Wind Waker* layered horizon gravity, front-loaded scarce resource economy, and concrete `Build × Chemistry/Launch` Situation blueprints for all 6 POI archetypes.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§3.1, §4.3, §6)  
**System Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md), [relics.md](relics.md)  
**Engine Reference:** `addons/dk_voxel/src/terrain/city_terrain.h`, `addons/dk_voxel/src/terrain/city_terrain.cpp`, `game/world/landmarks.gd`, `game/world/loot.gd`, `game/world/pickups.gd`

---

## 1. World Scale & Elevation Bands

To align macro city geometry with our `14–22 m` elemental launches, jump-height stepped terrain routes, 5:00 daylight sailing loops, and **conventional city submergence by ~Day 3**, `city_terrain.cpp` sets `WORLD_SCALE` to **`1.5f`** (with a targeted altitude lift on Floating Islands so they clear Night 5's flood cleanly).

### 1.1 Elevation & Flood-Fate Map (Aligned with ~100 m Day-3 / ~180 m Night-5 Flood)

| POI Archetype | Count / Seed | Radial Band (from Center) | Top Elevation Band | Relic Tier Slot | Permanent Flood Fate |
|---|---|---|---|---|---|
| **Start Bay & Starter Pier** | 1 | `0–35 m` clear water | Pier head `y = 2 m`, plinth `y = 3 m` at `(0, 0, 0)` | Fixed starter relic (`Bloody Burn`) | `Starter Pier` replaces the old `(0, 0, 0)` foundation pad; Dawn 1 wreck sits `~20 m` off the pier; immediately left behind. |
| **Sunken Islands & Wrecked Piers** | 5–6 (3–4 near, 2 mid) | `85–440 m` | **`18–45 m`** | `crate_low` (2/POI) | **Drowns Nights 1–2.** Urgent Day 1–2 raid targets. |
| **Smoldering Freighters** | 4–5 (3 mid, 1–2 far) | `210–660 m` | **`25–45 m`** | `crate_mid` (3/POI) | **Drowns Nights 1–3.** Primary early Oil, Rubber, & Fire hubs. |
| **Skyline Ruin Clusters & Skybridges** | 4–5 clusters + ridge field | `130–570 m` | **`45–95 m`** | `crate_low` / `crate_mid` (2/POI) | **Submerged by ~Day 3.** Backbone of Days 1–3 traversal & shelter. |
| **Fractured Seawalls & Cryo-Vaults** | 3–4 | `390–690 m` | **`80–125 m`** | `crate_mid` (3/POI) | **Mostly drowned Nights 3–4.** Mid-game Frost & Concrete bastions. |
| **Storm-Suspended Floating Islands** | 5–6 (2 mid, 3–4 far) | `225–705 m` | **`135–195 m`** | `crate_high` (3/POI) | **Survives all 5 nights.** Late-run sky sanctuaries & Rare/Chaotic hubs. |
| **The Beacon Spire** *(+ Deep Frontier Spire)* | 1 primary (+ 1 far) | `350–735 m` | **`215–290 m`** | `crate_high` (4/POI) | **Upper crown survives all 5 nights.** Centerpiece Charge & Rare/Chaotic magnet. |

*Sailing Pace Check:* At Day-1 sea-water recoil raft speeds (~6–8 m/s), near Sunken Islands (`85–240 m`) take **~15–35 s** to reach, and mid Smoldering Freighters (`210–450 m`) take **~35–70 s**—allowing 2–3 meaningful POI raids and a return/fortification plan inside every 5:00 day.

---

## 2. Layered Horizon Gravity & Triangle Occlusion (*Wind Waker* × *BotW*)

Sailing across flooded channels is never crossing flat empty water toward icons:

* **Triangle Occlusion (`triangle_ridge_field`):** Dense leaning skyscraper ridges form giant triangular mountain chains separated by navigable flooded bays and channels. POIs sit inside bays and coves so sailing around a skyscraper ridge **gradually reveals** new landmarks mid-voyage—constantly pulling player attention onto a fresh silhouette.
* **Three Tiers of Pull:**
  1. **Macro Anchors (Always Readable Compass):** The colossal **Beacon Spire** (blue lightning corona at `215–290 m`), storm-haloed **Floating Islands** (`135–195 m`), and colossal breached **Seawalls** (`80–125 m`) orient the player across the whole archipelago without a minimap or compass HUD.
  2. **Mid-Tier Landmarks (Unmistakable Sea-Level Tells):** Every mid-tier POI broadcasts its material/elemental identity and hazard from hundreds of meters away—natural dark non-emissive Freighter boiler smoke plumes (`~550 m`), shimmering pale frost mist (Cryo-Vaults), jagged brick/steel teeth (Ruin Clusters), floating timber piers & driftwood embers (Sunken Islands). No POI carries artificial glowing/shining VFX beacons.
  3. **Micro Pulls (Active Sea Lanes):** Between POIs, players spot drifting Dawn flotsam (`Foam`/`Timber`), half-submerged piers with exposed **Rubber fenders**, smoldering driftwood, and apex-perched relics whose artifact/wisp visuals read out to `160 m`—creating constant micro-decisions (*"quick detour for that relic, or race dusk?"*).
* **Dawn 1 Opening Sightline:** Players spawn on a buoyant timber wreck `~20 m` behind the **Starter Pier** at `(0, 0, 0)`, surrounded by loose `Foam`/`Timber` shards and facing straight across the pier's tip **`Bloody Burn`** plinth toward the **anchor Sunken Island** (its apex relic visible within `160 m`), with at least one **Ruin Cluster** and the **Beacon Spire** rising beyond the skyline.

---

## 3. Front-Loaded Scarce Resource Economy

Because **Rubber** and **Oil/Fuel** power the game's highest-impact traversal jumps, lightning insulation, waterproofing, and demolition (without heavy self-damage penalties), their distribution drives the archipelago's **flood-economy urgency**:

* **Heavy Low/Mid Concentration (Drowns by Day 3):**
  * **Scarce Rubber:** Placed primarily as **dock bumper fenders** along Sunken Island piers and **hull tire-fenders / shock bumpers** along Smoldering Freighters, plus small sparse maintenance caches on Floating Islands/Spire.
  * **Scarce Oil / Fuel:** Placed primarily as **unlit open oil pools** and **sealed `Mat.FUEL` drums** on Smoldering Freighter decks/holds (adjacent to burning boilers/timber—never pre-exploded, waiting for player interaction!), plus rare isolated drums on mid-ruin rooftops.
* **No Free Scarce Flotsam:** Dawn flotsam (`RunClock._wash_up`) spawns **only `Foam` and `Timber`**—never Rubber or Oil.
* **Why This Works:** Days 1–2 pose an urgent *Wind Waker* gamble: raid low piers and freighters to bank precious Rubber and Oil in your mixed tank (where states never decay!) before Nights 2–3 swallow them forever—or face Nights 4–5 Thunderstorms and Floating Island chasms relying purely on building, Steam Geysers, or finding the Rare `Alchemist's Press` relic.

---

## 4. Concrete POI Situation Blueprints (`Action × Field × Object → Goal`)

Zero enemies. Zero bespoke trap-only gadgets. Every POI places relics, scarce materials, and live elemental sources inside readable **physical & chemical Situations** built around sprayed construction, `14–22 m` elemental launches, 6-connected loosening (dropping unsupported caches under gravity), and 5×5 chemistry—always supporting **at least three distinct creative approaches**.

**Modular voxel obstacles (`CityTerrain::place_natural_obstacles()`):** Contrived POI-hardcoded puzzle rooms (`ELECTRIC_CAGE`, `CARGO_HOLD`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `SEA_CAVE`, `SHOWCASE_BAY`, `CHASM`, `CityChallengeAnchor`, `CageCharge`) are replaced by three self-contained, POI-agnostic modular voxel stamps—**`LOOKOUT_TOWER`** (four-post `Timber` stilts + `Overgrowth` braces + platform, `lock_mode = 0`), **`HOLLOW_SHELL`** (hollow `Concrete`/`Brick` "skull bunker" with two open `~1.6 × 1.6 m` roof skylights and a wide `Glass` front opening facing open air, `lock_mode = 0`), and **`ICE_MONOLITH`** (solid craggy `Ice` glacier block encasing a chest, `lock_mode = 2` `ENCASED_VISIBLE`). Each non-skyline POI deterministically rolls `0` or `1` modular obstacle (`~70%` chance, guaranteed `1` on the Anchor Island and Seawalls) with soft regional weights, using a unified `3×3` footing/headroom validator and downward foundation skirt (`-0.8 m`, or `-0.6 m` for ice) so any stamp sits cleanly on any POI where it fits (falling back to smaller stamps before skipping). Chest spots keep `lock_mode`: `0` `OPEN_AIR`, `1` `BURIED_MOUND`, `2` `ENCASED_VISIBLE`.

**Uniform carryable low-poly physics toys (`game/world/toys/`, `game/world/toy_props.gd`, `game/world/landmarks.gd`):** All nine authored toys—the five finite-scoop scatter toys (`BlazingBrazier`, `FuelDrumToy`, `RubberBumperToy`, `CryoTankToy`, `SparkBoxToy`) plus the four unlimited-scoop (`max_scoops = -1`) landmark toys (`CampfireToy`, `ShipBoilerToy`, `IceCoreToy`, `HeavyBatteryToy`)—are pure, non-voxelized low-poly **`RigidBody3D`** `ToyProp`s with directional bowl/terminal probes (zero downward ground leaking). Legacy voxel-stamping `Landmark` cores (`landmark.gd`) and voxel `Loot` `&"drum"` spawns are retired (leaving only structural `&"slab"` overhangs in `loot.gd`). Players can push, carry (`Ctrl`), drop onto rafts or obstacles, siphon Hardness-1 scoops via Layer-5 `SiphonArea`, or shoot any of the nine toys. `Landmarks.deal(g)` and `ToyProps.deal(g)` enforce flat dry footing (`FLAT_MAX_DELTA = 0.28 m` non-ship, `0.40 m` ship), bowl/terminal side-wall clearance, `MIN_SPACING = 4.0 m` across all scatter toys and landmarks, `REACTIVE_SAFE_DIST = 10.0 m` between `fuel_drum` and any fire/electric toy or landmark, and `TIMBER_CHEST_SPACING = 5.0 m` from timber-pedestal chests. `IceCoreToy` floats indefinitely as a living iceberg (even unvisited proxies float up with `city.flood.level`) and freezes cracked-ice `Mat.ICE` `SeaIce` floes in open floodwater.

### 4.1 Sunken Islands & Wrecked Piers *(Low Stake · Drowns Nights 1–2)*
* **Silhouette & Tell:** Terraced coastal rubble/sand mounds ringed by broken timber piers, floating foam wreckage, and warm **Driftwood Embers** (on 1 in 3 islands).
* **Materials & Loot:** Abundant `Foam`, `Timber`, `Sand`, `Rubble`; **scarce `Rubber` pier fenders** (waterline); live Fire (`embers` on 1/3); `crate_low` (`2` guaranteed relics/POI: 1 on apex crest + 1 pedestal/secondary spot).
* **Geometry & Situation:** Piers are shattered by `8–12 m` water gaps; the dry backside steps up in `~1–1.5 m` rubble/sand terraces, while crumbling `Rubble` pillars (`9–11 m` tall—far beyond a jump!) hold relics atop wooden crates/sills. The primary relic is apex-first—the highest clear dry crest in the island's central footprint—so the anchor island directly behind the Starter Pier always shows a visible goal.
* **Competing Approaches:**
  * *Terrain (Jump Route):* Circle to the dry backside and hop the stepped `~1–1.5 m` rubble/sand terraces up to the sills (zero tank spent).
  * *Build:* Spray a `Foam` stepping-bridge across pier gaps or place a single `Rubber` fender pad to bounce straight onto the pillar.
  * *Chemistry / Physics:* Siphon base `Rubble` (H1) or burn `Timber` props underneath the relic pillar so 6-connected loosening drops the relic pedestal cleanly down to you!
* **Modular Obstacles & Local Toy Pool:** Weighted roll (`LOOKOUT_TOWER` 45%, `HOLLOW_SHELL` 35%, `ICE_MONOLITH` 20%; guaranteed `1` on Anchor Island). **Anchor Island** gets the safe 3-toy sandbox (`brazier` facing Starter Pier, `rubber_pad`, `fuel_drum` strictly `>= 10.0 m` apart); other Islands roll `2–3` toys (`brazier` 30%, `fuel_drum` 30%, `rubber_pad` 25%, `cryo_tank` 8%, `spark_box` 7%).

### 4.2 Smoldering Freighters *(Mid Stake · Drowns Nights 1–3)*
* **Silhouette & Tell:** Heavily listed (`15–22°` roll), colossal rusted-steel cargo hulls jutting from the sea with natural dark non-emissive `~550 m` smoke plumes and orange boiler glow.
* **Materials & Loot:** **Scarce unlit open `Oil` pools & sealed `Fuel` drums**, **scarce `Rubber` hull fenders**, `Rusted Steel` (H4), `Timber` cranes/crates, `Steel` beams; persistent **Smoldering Boiler** (`900°C` live Fire + forging source); `crate_mid` (`3` guaranteed relics/POI: 2 on apex/upper deck + 1 secondary/pedestal spot).
* **Geometry & Situation:** Wet, tilted `Rusted Steel` hull sides are steep and slick with no walkable approach. Apex-first relics sit on the highest clear upper deck / wheelhouse roof / crane deck (`>= 4.0 m` horizontal clearance from the center boiler column so the primary relic is approachable without unavoidable burn damage), with secondary relics on overhanging `Timber` cranes (`12–16 m` above deck) and inside deckhouse bays. Unlit Oil pools sit dangerously close to burning boiler vents.
* **Competing Approaches:**
  * *Chemistry (Steam Launch):* Spray Sea Water onto the blazing boiler deck to ride a **0-dmg Steam Geyser** (`12–16 m`) straight up onto the crane!
  * *Chemistry (Demolition / Blast):* Ignite an Oil pool/Fuel drum near the deckhouse (or push burning timber into it) to blast open H3–H4 hatches without Intake relics—or drop the crane's perched relic cache by burning its `Timber` support truss!
  * *Build:* Spray a stepped `Foam`/`Rubble` switchback ramp up the canted hull or launch from a ballasted raft using a `Rubber` bounce pad.
* **Modular Obstacles & Local Toy Pool:** Weighted roll (`LOOKOUT_TOWER` 40%, `ICE_MONOLITH` 35%, `HOLLOW_SHELL` 25%; falls back to a smaller stamp if deck width is tight). Every ship's windproof `ShipBoilerToy` (`&"boiler"`) anchors cleanly on flat deck footing clear of timber/ice walls via `Landmarks._stand()`. Rolls `3–4` toys (`fuel_drum` 40%, `rubber_pad` 30%, `spark_box` 20%, `cryo_tank` 10%)—`fuel_drum` strictly `>= 10.0 m` from the boiler and spark boxes, and `spark_box` clear of vertical steel walls at terminal height.

### 4.3 Skyline Ruin Clusters & Broken Skybridges *(Early–Mid Backbone · Submerged by ~Day 3)*
* **Silhouette & Tell:** Jagged tilted monoliths of `Steel`, `Concrete`, and rough `Brick` linked by snapped elevated walkways and littered with rooftop rubble/overgrowth.
* **Materials & Loot:** Abundant `Brick` (H3, rough), `Concrete` (H3, smooth), `Rubble`/`Broken Concrete` (H1), `Steel` structural ribs (H5), scattered `Timber` & rare rooftop `Fuel` drums; `crate_low` / `crate_mid` (`2` guaranteed relics/POI: 1 on highest roof + 1 pedestal/secondary spot).
* **Geometry & Situation:** Facades alternate between **rough `Brick` ribs** and **smooth `Concrete`/`Steel` horizontal bands** (`4–6 m` tall collars) with balconies spaced `9–12 m` apart—far beyond a jump. Broken skybridges leave `10–18 m` open-air drops over rubble or water; eroded setbacks and tilted slabs afford occasional `~1–1.5 m` jump steps. The primary relic is apex-first on the highest flat rooftop or broken skybridge deck.
* **Competing Approaches:**
  * *Terrain (Jump Route):* Read the facade for stepped broken balconies, tilted slabs, and rubble terraces within jump height (`~1.5 m` hops) around smooth bands (zero tank cost, vulnerable to slick weather).
  * *Build:* Spray resting foam shelves mid-wall, extrude direct stairs, or bridge broken skybridges with `Spanning Ribbon` / `Foam` spans.
  * *Chemistry / Physics:* Wet + Frost smooth `Concrete` bands to crack out carvable `Rubble` handholds/tunnels, or undercut hanging concrete slabs (`loot.gd` slabs) and brittle overhangs to open shortcuts.
* **Modular Obstacles & Local Toy Pool:** Weighted roll (`HOLLOW_SHELL` 50%, `LOOKOUT_TOWER` 30%, `ICE_MONOLITH` 20%). Rolls `2–3` toys split across base plaza and mid/upper roofs (`fuel_drum` 25%, `rubber_pad` 25%, `spark_box` 20%, `brazier` 15%, `cryo_tank` 15%).

### 4.4 Fractured Seawalls & Cryo-Vaults *(Mid–High Stake · Mostly Drowned Nights 3–4)*
* **Silhouette & Tell:** Colossal breached concrete-and-stone barrier walls (`80–125 m` tall) crowned with crenellated bastions and spilling shimmering pale frost mist down slick icy facades.
* **Materials & Loot:** Abundant `Concrete` (H3), `Rock`/`Weathered Stone` (H3–4), `Ice` (H2), `Snow` (H1), `Glass` panes (H2); persistent **Ruptured Cryo-Vault** (live Deep Frost source); `crate_mid` (`3` guaranteed relics/POI: 2 on bastion crown + 1 secondary/pedestal spot).
* **Geometry & Situation:** Sheer smooth `Concrete` faces sheeted in freezing runoff and slick `Ice` overhangs (`0.02` friction) leave no jump route. Apex-first relics sit atop the upper bastion parapet crown (`>= 70%` of top height), with secondary relics inside recessed icy alcoves and across breached wall chasms.
* **Competing Approaches:**
  * *Build (Switchback):* Spray `Foam` stairs and resting ledges up the sheer facade, staying clear of ice overhangs.
  * *Chemistry (Frost / Fire):* Spray **Frost** on the water to sprint across instant **Sea-Ice** stepping-stones; bring live Fire from a Freighter to melt `Ice` barriers or flash-crack hot `Glass`/`Concrete` via thermal shock; or wet + frost `Concrete` to carve a switchback tunnel straight up through the wall!
  * *Launch:* Spray a spiral exterior ramp, or catapult up from a ballasted raft with `Rubber` / `Backdraft` recoil.
* **Modular Obstacles & Local Toy Pool:** Guaranteed `1` obstacle with weighted roll (`ICE_MONOLITH` 50%, `HOLLOW_SHELL` 30%, `LOOKOUT_TOWER` 20%). Rolls `2–3` toys split across base landings and upper crown (`cryo_tank` 30%, `brazier` 25%, `fuel_drum` 25%, `rubber_pad` 20%); `brazier` strictly avoids `Ice`/`Snow`/`Permafrost` footing.

### 4.5 Storm-Suspended Floating Islands *(High Stake · Survives All 5 Nights)*
* **Silhouette & Tell:** Craggy inverted sky-slabs suspended at `135–195 m` with smooth steel/glass underside collars, drifting cloud rings, and lethal hard-ground/open-sky drops below.
* **Materials & Loot:** Pure `Steel` (H5), `Glass` (H2), `Cliff Rock` (H4), small late-game pockets of `Foam`, `Timber`, and **sparse `Rubber` caches**; exposed to high-altitude storm charge/frost; **`crate_high` (`3` guaranteed relics/POI on summit/crown spots — 30% Rare / 15% Chaotic!)**.
* **Geometry & Situation:** Zero ground ramp—separated horizontally by `30–60 m` and vertically by `40–80 m` from surviving Night 3–4 rooftops/seawalls, with overhanging inverted cones, no ground approach, and no ledge within jump height. All 3 relics are apex-first at the summit crest (`>= 70%` of top height).
* **Competing Approaches:**
  * *Build (Multi-Player Cantilever):* Extrude an audacious cantilevered skyscraper tower or spiral staircase upward from a surviving Seawall or player tower (using `Mortar`, `Spanning Ribbon`, or `Heavy Shot`).
  * *Elemental Launch:* Chain a **Charged Rubber** angled catapult, **Steam Geyser**, or controlled **Oil Blast-Jump** across the chasm—spraying a `Foam` catch-pad on the target lip or below before jumping!
  * *High-Relic Traversal:* Rocket-boost upward with `Jet` + `Backdraft` or `Skyhook Recoil`, or bank `Ricochet Glob` stepping-pads up the underside overhang.
* **Modular Obstacles & Local Toy Pool:** Weighted roll (`HOLLOW_SHELL` 40%, `LOOKOUT_TOWER` 35%, `ICE_MONOLITH` 25%). Rolls `2–3` toys across flat deck surfaces (`rubber_pad` 35%, `spark_box` 25%, `fuel_drum` 20%, `cryo_tank` 20%).

### 4.6 The Beacon Spire *(Centerpiece Magnet · Extreme Stake · Upper Crown Survives All 5 Nights)*
* **Silhouette & Tell:** Towering `215–290 m` skyscraper monolith visible from Dawn 1 across the entire archipelago, wreathed in crackling blue arcs around its upper crown.
* **Materials & Loot:** Pure `Steel` (H5), `Glass` (H2), high-altitude `Ice`, sparse high-tier `Rubber` panels; persistent **Crackling Lightning Mast** (live Charge source); **`crate_high` (`4` guaranteed relics/POI: 3 on primary crown + 1 secondary upper spot — richest Rare/Chaotic density on the map!)**.
* **Geometry & Situation:** Upper tiers wrap sheer smooth `Steel` and brittle `Glass` spires in pulsing live electrical circuits (`wet steel + live Charge`) with overhanging sky-decks and zero safe barefoot metal footholds. Apex-first placement fills the upper crown band (`roof_y - 24*S` to `roof_y - 12*S`).
* **Competing Approaches:**
  * *Chemistry (Rubber Harvest):* Coat conductive wet steel decks with scarce insulating **Rubber** (especially stretched via `Wide Coat`!)—simultaneously neutralizing lethal shock AND turning the Spire's own live Charge into **super-charged 14–18 m catapult pads** straight to the summit!
  * *Chemistry (Magnet / Frost):* Freeze wet conductive floors with **Frost** (`frost > 0.5` breaks wet circuits!) or magnetize steel beams (`Charge + Steel`) to yank distant perched relics straight across overhanging gaps!
  * *Build + Launch:* Spray anchor ledges and stair switchbacks between broken masonry ribs, shatter brittle `Glass` partitions with blasts/thermal shock, or rocket straight up the exterior with stacked `Jet` / `Backdraft` / `Spanning Ribbon` relics.
* **Modular Obstacles & Local Toy Pool:** Weighted roll (`ICE_MONOLITH` 45%, `HOLLOW_SHELL` 35%, `LOOKOUT_TOWER` 20%). Rolls `3–4` toys across collar decks and lower ledges (`rubber_pad` 40%, `cryo_tank` 30%, `spark_box` 20%, `fuel_drum` 10%), strictly enforcing `spark_box` steel-footing exclusion and `10.0 m` reactive separation from the Lightning Mast and fuel drums. `Magnet` prefers player-built (`city.built`) or charged loose-fragment steel over ambient static steel.

---

## 5. Seed Guarantees & Structural Validation

Every generated seed (`CityTerrain::lay_out` + `Landmarks::deal` + `Pickups::deal`) must pass these hard invariants:

1. **All 6 POI Archetypes Present:** Every seed spawns at least 5 Islands, 4 Freighters, 4 Ruin Clusters, 3 Seawalls, 5 Floating Islands, and 1 primary Beacon Spire (+ 1 Deep Frontier Spire).
2. **All 3 Live Elemental Sources Guaranteed:** At least 1 `ShipBoilerToy` (Fire), 1 `IceCoreToy` (Frost), and 1 `HeavyBatteryToy` (Charge), plus `CampfireToy` on ~1/3 of Islands—all carryable `ToyProp`s with unlimited siphon scoops (`max_scoops = -1`). `CampfireToy`, `ShipBoilerToy`, and `HeavyBatteryToy` drown once submerged by the rising flood; `IceCoreToy` is buoyant and floats indefinitely on the water surface, freezing cracked-ice `SeaIce` floes.
3. **Scarce Resource Floor:** Every seed places explicit **Rubber fender pockets** on ≥3 Sunken Islands and ≥3 Smoldering Freighters, and **unlit Oil pools + Fuel drums** on ≥3 Smoldering Freighters (plus ≥2 small high-altitude Rubber caches on Floating Islands/Spire).
4. **Per-POI Relic Guarantee:** Every non-skyline POI receives its guaranteed quota (`2` Island/Ruin, `3` Freighter/Seawall/Floating Island, `4` Spire; `~60–72` relics total per seed) plus the single Starter Pier `Bloody Burn`, with `4` guaranteed `Intake` relics (`>= 2` below `45 m`, including `1` on the anchor Sunken Island). Primary relics spawn apex-first (true visual apex spots), preserving the ~1/3 pedestal invariant.
5. **Clear Start Sightline:** `35 m` clear-water central bay around `(0, 0, 0)` with the **Starter Pier** at the center (pier head `[-4, 4]`, arm to `r = 12 m`, plinth `r = 10.5 m`) and the Dawn 1 wreck `~20 m` off the pier facing across the pier and `Bloody Burn` toward the anchor Island, with at least 1 Ruin Cluster within `250 m`.
6. **Modular Obstacles, Lock Modes & Safe Organic Toy Scatter:** Non-skyline POIs roll `0` or `1` POI-agnostic modular voxel obstacle (`LOOKOUT_TOWER`, `HOLLOW_SHELL`, `ICE_MONOLITH`; guaranteed `1` on Anchor Island and Seawalls), with `ICE_MONOLITH` chests carrying `lock_mode = 2` (`ENCASED_VISIBLE`). `CityTerrainGenerator` no longer exposes `get_challenge_anchors()`. `ToyProps.deal(g)` scatters `2–4` non-voxelized `RigidBody3D` toys per POI (Anchor Island always gets its safe `brazier` + `rubber_pad` + `fuel_drum` trio `>= 10.0 m` apart) with zero `MIN_SPACING` (`4.0 m`), `REACTIVE_SAFE_DIST` (`10.0 m`), or footing-material violations. Per-POI chest quotas (`VISIBLE_MIN_SPACING = 14.0 m`) and all 4 guaranteed `Intake` relics remain intact.

---

## 6. Implementation Notes & Shipped Deltas

1. **`city_terrain.cpp` Scale Adjustment:** `WORLD_SCALE` is **`1.5f`**; `FLOATING_ISLAND` `by_lo/hi` is lifted so tops land cleanly in `135–195 m` above `y = 0` (surviving Night 5 flood).
2. **Scarce Material Stamping (`city_terrain.cpp` & `loot.gd`):** Deterministic `Mat.RUBBER` pier/hull fenders on Islands and Ships, unlit `oil`-field pools adjacent to Freighter boilers, and sparse high `Rubber` caches on Floating Islands/Spire; Dawn flotsam stays strictly `Foam`/`Timber`.
3. **Relic Pedestal Rigging (`pickups.gd` / `city_terrain.cpp`):** Select relic spawn points sit atop thin `Timber` rigging or `Rubble` pillars so 6-connected loosening drops them cleanly when undermined, burned, or blasted.
4. **Glass Placement (`city_terrain.cpp`):** `CITY_GLASS` panes are placed on Seawalls, Floating Islands, and the Beacon Spire.
5. **Carryable Landmark ToyProps (`landmarks.gd`):** Legacy voxel-stamping `landmark.gd` and voxel `Loot` `&"drum"` spawns are deleted (`loot.gd` retains only concrete `&"slab"` overhangs). `Landmarks` spawns `CampfireToy` (`&"embers"`), `ShipBoilerToy` (`&"boiler"`), `IceCoreToy` (`&"cryo"`), and `HeavyBatteryToy` (`&"mast"`) with `85 m` distant proxies, flat/clear footing validation, and live tracking in `PoiAtmosphere` (smoke/mist/storm follows carried toys, pauses when extinguished, and keeps `cryo` mist floating on floodwater).
6. **POI-Agnostic Modular Voxel Obstacles (`city_terrain.{h,cpp}`):** `place_natural_obstacles()` replaces `place_challenges()` and stamps `LOOKOUT_TOWER`, `HOLLOW_SHELL`, and `ICE_MONOLITH` using a unified `3×3` footing/headroom validator, downward self-rooting skirts, front-opening probe (`HOLLOW_SHELL`), and `poi.bmin`/`poi.bmax` expansion before `feature_ceiling`. `CityChallengeAnchor` and `get_challenge_anchors()` are removed; `get_chest_spots()` retains `lock_mode` (`0` `OPEN_AIR`, `1` `BURIED_MOUND`, `2` `ENCASED_VISIBLE`). `place_pedestals()` restores `CityPOI::ISLAND` alongside `RUIN_CLUSTER`, `SHIP`, and `WALL`, spaced away from placed obstacle footprints.
7. **Carryable Low-Poly Physics Toys (`game/world/toys/`, `game/world/toy_props.gd`, `game/world/landmarks.gd`):** All nine `.tscn` scenes are `RigidBody3D` `ToyProp` subclasses on Layer 3 (`collision_layer = 4`, `collision_mask = 15`) with fitted root `CollisionShape3D`, Layer-5 `SiphonArea` (`collision_layer = 16`, `collision_mask = 0`), `Visual`, and `Vfx`. Zero voxelization and zero downward fire/charge probing; cel-safe material overrides clamp `roughness <= 0.80`, `metallic = 0.0`, `SPECULAR_DISABLED` on `Visual` only. `ToyProps` and `Landmarks` render distant proxies (`proxy_mode = true`, `freeze = true`, `collision_layer = 0`) to `85 m` and swap in live physics props within `Loot.NEAR` (`40 m`), guarded by `is_area_ready()` terrain-collision freezing (with buoyant water-surface exemption for floating `IceCoreToy`). `player.tscn` uses `collision_mask = 13` (`1 | 4 | 8`) for walking/pushing toys and `Ctrl` spring-follow carry/drop (`CARRY_REACH = 2.6 m`, priority-90 `toy_hold` prompt) plus `Spray` (`RMB`) to throw a held toy (`THROW_SPEED = 14.0 m/s` along camera aim, priority-95 `toy_throw` prompt).
8. **Steam Geysers & Chemistry Tuning:** `Geyser.erupt` fires from both terrain and sea contacts with a `0.8 s` per-spot cooldown (`Geyser.reset_cooldowns()` on city setup/reset); `25_frost.cpp` `WET_GROW = 3.5` makes 1–2 Water+Frost splashes crack H3 Concrete/Brick into H1 Rubble; `26_thermal_shock.cpp` cracks Glass at `Δ250°C` and Concrete/Stone at `Δ500°C` in one tick.
