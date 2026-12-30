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

**Shipped systemic set-pieces (`CityTerrain::place_challenges()`):** Each archetype seeds deterministic C++ SDF challenge geometry and `CityChallengeAnchor` markers—`CRANE`/`SEA_CAVE` on Islands (Anchor Island gets both plus shoreline `SHOWCASE_BAY`), `VAULT`/`CHASM` on Ruin Clusters, `STEAM_SHAFT`/`CARGO_HOLD` on Ships, `ICE_LOCK`/`WALL_TUNNEL` on Seawalls, `SKYLIGHT_VAULT`/`CHASM` on Floating Islands, and `ELECTRIC_CAGE` on the Beacon Spire. Five authored `ToyProp` scenes/subclasses (`BlazingBrazier`, `FuelDrumToy`, `RubberBumperToy`, `CryoTankToy`, `SparkBoxToy`; imported CC0 models with provenance in `game/world/toys/assets/LICENSE.txt`) are staged by `ToyProps` in fixed per-set-piece sets (see each archetype's Shipped Set-Piece & Local Props below—for example `SKYLIGHT_VAULT` gets a fuel drum + brazier + spark box, with no coolant), not a uniform combo at every anchor. Challenge chests carry `lock_mode`: `0` OPEN_AIR, `1` BURIED_MOUND, `2` ENCASED_VISIBLE (visible distant proxy + lid-clearance unlock).

### 4.1 Sunken Islands & Wrecked Piers *(Low Stake · Drowns Nights 1–2)*
* **Silhouette & Tell:** Terraced coastal rubble/sand mounds ringed by broken timber piers, floating foam wreckage, and warm **Driftwood Embers** (on 1 in 3 islands).
* **Materials & Loot:** Abundant `Foam`, `Timber`, `Sand`, `Rubble`; **scarce `Rubber` pier fenders** (waterline); live Fire (`embers` on 1/3); `crate_low` (`2` guaranteed relics/POI: 1 on apex crest + 1 pedestal/secondary spot).
* **Geometry & Situation:** Piers are shattered by `8–12 m` water gaps; the dry backside steps up in `~1–1.5 m` rubble/sand terraces, while crumbling `Rubble` pillars (`9–11 m` tall—far beyond a jump!) hold relics atop wooden crates/sills. The primary relic is apex-first—the highest clear dry crest in the island's central footprint—so the anchor island directly behind the Starter Pier always shows a visible goal.
* **Competing Approaches:**
  * *Terrain (Jump Route):* Circle to the dry backside and hop the stepped `~1–1.5 m` rubble/sand terraces up to the sills (zero tank spent).
  * *Build:* Spray a `Foam` stepping-bridge across pier gaps or place a single `Rubber` fender pad to bounce straight onto the pillar.
  * *Chemistry / Physics:* Siphon base `Rubble` (H1) or burn `Timber` props underneath the relic pillar so 6-connected loosening drops the relic pedestal cleanly down to you!
* **Shipped Set-Piece & Local Props:** Islands alternate by POI id (unless Anchor Island): `CRANE` = four-post `Timber` platform braced with `Overgrowth` and a chest on top (burn/undermine it or bounce up), paired with `BlazingBrazier` + tilted `RubberBumperToy` (30°); `SEA_CAVE` = carved cliffside `Rubble` hollow plugged by a soft `Sand`/`Rubble` vein with an `ENCASED_VISIBLE` chest, paired with `FuelDrumToy` + `SparkBoxToy`. Anchor Island gets both plus `SHOWCASE_BAY`: a waterline brazier, an angled rubber pad, and a fuel drum beside a concrete block.

### 4.2 Smoldering Freighters *(Mid Stake · Drowns Nights 1–3)*
* **Silhouette & Tell:** Heavily listed (`15–22°` roll), colossal rusted-steel cargo hulls jutting from the sea with natural dark non-emissive `~550 m` smoke plumes and orange boiler glow.
* **Materials & Loot:** **Scarce unlit open `Oil` pools & sealed `Fuel` drums**, **scarce `Rubber` hull fenders**, `Rusted Steel` (H4), `Timber` cranes/crates, `Steel` beams; persistent **Smoldering Boiler** (`900°C` live Fire + forging source); `crate_mid` (`3` guaranteed relics/POI: 2 on apex/upper deck + 1 secondary/pedestal spot).
* **Geometry & Situation:** Wet, tilted `Rusted Steel` hull sides are steep and slick with no walkable approach. Apex-first relics sit on the highest clear upper deck / wheelhouse roof / crane deck (`>= 4.0 m` horizontal clearance from the center boiler column so the primary relic is approachable without unavoidable burn damage), with secondary relics on overhanging `Timber` cranes (`12–16 m` above deck) and inside deckhouse bays. Unlit Oil pools sit dangerously close to burning boiler vents.
* **Competing Approaches:**
  * *Chemistry (Steam Launch):* Spray Sea Water onto the blazing boiler deck to ride a **0-dmg Steam Geyser** (`12–16 m`) straight up onto the crane!
  * *Chemistry (Demolition / Blast):* Ignite an Oil pool/Fuel drum near the deckhouse (or push burning timber into it) to blast open H3–H4 hatches without Intake relics—or drop the crane's perched relic cache by burning its `Timber` support truss!
  * *Build:* Spray a stepped `Foam`/`Rubble` switchback ramp up the canted hull or launch from a ballasted raft using a `Rubber` bounce pad.
* **Shipped Set-Piece & Local Props:** `STEAM_SHAFT` anchors the ship's boiler on the open deck below the foremast cross-yard chest (the boiler landmark re-anchors to it), paired with a `RubberBumperToy`; `CARGO_HOLD` is a recessed midship hold capped by a blastable/burnable `Broken Concrete` + `Timber` hatch with an `ENCASED_VISIBLE` chest, paired with `FuelDrumToy` + `SparkBoxToy`.

### 4.3 Skyline Ruin Clusters & Broken Skybridges *(Early–Mid Backbone · Submerged by ~Day 3)*
* **Silhouette & Tell:** Jagged tilted monoliths of `Steel`, `Concrete`, and rough `Brick` linked by snapped elevated walkways and littered with rooftop rubble/overgrowth.
* **Materials & Loot:** Abundant `Brick` (H3, rough), `Concrete` (H3, smooth), `Rubble`/`Broken Concrete` (H1), `Steel` structural ribs (H5), scattered `Timber` & rare rooftop `Fuel` drums; `crate_low` / `crate_mid` (`2` guaranteed relics/POI: 1 on highest roof + 1 pedestal/secondary spot).
* **Geometry & Situation:** Facades alternate between **rough `Brick` ribs** and **smooth `Concrete`/`Steel` horizontal bands** (`4–6 m` tall collars) with balconies spaced `9–12 m` apart—far beyond a jump. Broken skybridges leave `10–18 m` open-air drops over rubble or water; eroded setbacks and tilted slabs afford occasional `~1–1.5 m` jump steps. The primary relic is apex-first on the highest flat rooftop or broken skybridge deck.
* **Competing Approaches:**
  * *Terrain (Jump Route):* Read the facade for stepped broken balconies, tilted slabs, and rubble terraces within jump height (`~1.5 m` hops) around smooth bands (zero tank cost, vulnerable to slick weather).
  * *Build:* Spray resting foam shelves mid-wall, extrude direct stairs, or bridge broken skybridges with `Spanning Ribbon` / `Foam` spans.
  * *Chemistry / Physics:* Wet + Frost smooth `Concrete` bands to crack out carvable `Rubble` handholds/tunnels, or undercut hanging concrete slabs (`loot.gd` slabs) and brittle overhangs to open shortcuts.
* **Shipped Set-Piece & Local Props:** Even-id Ruin Clusters get `VAULT` = carved hollow `Rubble` chamber behind a `Concrete`/`Brick` wall with a `Glass` slit and an `ENCASED_VISIBLE` chest, paired with `FuelDrumToy` + `SparkBoxToy` + `CryoTankToy`; odd-id Ruin Clusters get `CHASM` = two tower roofs with a 12–16 m launch lip and an `OPEN_AIR` chest on the far roof, paired with tilted `RubberBumperToy` + `SparkBoxToy`.

### 4.4 Fractured Seawalls & Cryo-Vaults *(Mid–High Stake · Mostly Drowned Nights 3–4)*
* **Silhouette & Tell:** Colossal breached concrete-and-stone barrier walls (`80–125 m` tall) crowned with crenellated bastions and spilling shimmering pale frost mist down slick icy facades.
* **Materials & Loot:** Abundant `Concrete` (H3), `Rock`/`Weathered Stone` (H3–4), `Ice` (H2), `Snow` (H1), `Glass` panes (H2); persistent **Ruptured Cryo-Vault** (live Deep Frost source); `crate_mid` (`3` guaranteed relics/POI: 2 on bastion crown + 1 secondary/pedestal spot).
* **Geometry & Situation:** Sheer smooth `Concrete` faces sheeted in freezing runoff and slick `Ice` overhangs (`0.02` friction) leave no jump route. Apex-first relics sit atop the upper bastion parapet crown (`>= 70%` of top height), with secondary relics inside recessed icy alcoves and across breached wall chasms.
* **Competing Approaches:**
  * *Build (Switchback):* Spray `Foam` stairs and resting ledges up the sheer facade, staying clear of ice overhangs.
  * *Chemistry (Frost / Fire):* Spray **Frost** on the water to sprint across instant **Sea-Ice** stepping-stones; bring live Fire from a Freighter to melt `Ice` barriers or flash-crack hot `Glass`/`Concrete` via thermal shock; or wet + frost `Concrete` to carve a switchback tunnel straight up through the wall!
  * *Launch:* Spray a spiral exterior ramp, or catapult up from a ballasted raft with `Rubber` / `Backdraft` recoil.
* **Shipped Set-Piece & Local Props:** `WALL_TUNNEL` = recessed `Glass` bay opening into a rising carved `Snow`/`Rubble` vein (carved first so the soft vein owns the full depth), paired with `BlazingBrazier` + `FuelDrumToy` + `CryoTankToy`; `ICE_LOCK` = `ENCASED_VISIBLE` chest frozen inside a solid `Ice` monolith on the adjacent walkway bay, paired with `BlazingBrazier` + `FuelDrumToy`.

### 4.5 Storm-Suspended Floating Islands *(High Stake · Survives All 5 Nights)*
* **Silhouette & Tell:** Craggy inverted sky-slabs suspended at `135–195 m` with smooth steel/glass underside collars, drifting cloud rings, and lethal hard-ground/open-sky drops below.
* **Materials & Loot:** Pure `Steel` (H5), `Glass` (H2), `Cliff Rock` (H4), small late-game pockets of `Foam`, `Timber`, and **sparse `Rubber` caches**; exposed to high-altitude storm charge/frost; **`crate_high` (`3` guaranteed relics/POI on summit/crown spots — 30% Rare / 15% Chaotic!)**.
* **Geometry & Situation:** Zero ground ramp—separated horizontally by `30–60 m` and vertically by `40–80 m` from surviving Night 3–4 rooftops/seawalls, with overhanging inverted cones, no ground approach, and no ledge within jump height. All 3 relics are apex-first at the summit crest (`>= 70%` of top height).
* **Competing Approaches:**
  * *Build (Multi-Player Cantilever):* Extrude an audacious cantilevered skyscraper tower or spiral staircase upward from a surviving Seawall or player tower (using `Mortar`, `Spanning Ribbon`, or `Heavy Shot`).
  * *Elemental Launch:* Chain a **Charged Rubber** angled catapult, **Steam Geyser**, or controlled **Oil Blast-Jump** across the chasm—spraying a `Foam` catch-pad on the target lip or below before jumping!
  * *High-Relic Traversal:* Rocket-boost upward with `Jet` + `Backdraft` or `Skyhook Recoil`, or bank `Ricochet Glob` stepping-pads up the underside overhang.
* **Shipped Set-Piece & Local Props:** `SKYLIGHT_VAULT` = hollow sub-deck belly under a `Glass` skylight floor with an `ENCASED_VISIBLE` chest, paired with `FuelDrumToy` + `BlazingBrazier` + `SparkBoxToy`; `CHASM` = outer deck launch lip aimed across the sky gap, paired with tilted `RubberBumperToy` + `SparkBoxToy`.

### 4.6 The Beacon Spire *(Centerpiece Magnet · Extreme Stake · Upper Crown Survives All 5 Nights)*
* **Silhouette & Tell:** Towering `215–290 m` skyscraper monolith visible from Dawn 1 across the entire archipelago, wreathed in crackling blue arcs around its upper crown.
* **Materials & Loot:** Pure `Steel` (H5), `Glass` (H2), high-altitude `Ice`, sparse high-tier `Rubber` panels; persistent **Crackling Lightning Mast** (live Charge source); **`crate_high` (`4` guaranteed relics/POI: 3 on primary crown + 1 secondary upper spot — richest Rare/Chaotic density on the map!)**.
* **Geometry & Situation:** Upper tiers wrap sheer smooth `Steel` and brittle `Glass` spires in pulsing live electrical circuits (`wet steel + live Charge`) with overhanging sky-decks and zero safe barefoot metal footholds. Apex-first placement fills the upper crown band (`roof_y - 24*S` to `roof_y - 12*S`).
* **Competing Approaches:**
  * *Chemistry (Rubber Harvest):* Coat conductive wet steel decks with scarce insulating **Rubber** (especially stretched via `Wide Coat`!)—simultaneously neutralizing lethal shock AND turning the Spire's own live Charge into **super-charged 14–18 m catapult pads** straight to the summit!
  * *Chemistry (Magnet / Frost):* Freeze wet conductive floors with **Frost** (`frost > 0.5` breaks wet circuits!) or magnetize steel beams (`Charge + Steel`) to yank distant perched relics straight across overhanging gaps!
  * *Build + Launch:* Spray anchor ledges and stair switchbacks between broken masonry ribs, shatter brittle `Glass` partitions with blasts/thermal shock, or rocket straight up the exterior with stacked `Jet` / `Backdraft` / `Spanning Ribbon` relics.
* **Shipped Set-Piece & Local Props:** `ELECTRIC_CAGE` = barred enclosure on the upper collar deck with `1.8 m` bar spacing (~1.3 m clear gap > 0.76 m chest slide width), wet non-magnetic stone/concrete bars, a `Glass` back panel, and an `ENCASED_VISIBLE` chest. `ToyProps`'s `CageCharge` emitter stamps live `charge 1.0` + `wetness 0.8` over the cage, adds `RubberBumperToy` + `CryoTankToy` outside, and spawns 2 persistent loose `Mat.STEEL` fragments outside the cage for siphon (H1 bypass) or in-place charging. `Magnet` prefers player-built (`city.built`) or charged loose-fragment steel over ambient static steel.

---

## 5. Seed Guarantees & Structural Validation

Every generated seed (`CityTerrain::lay_out` + `Landmarks::deal` + `Pickups::deal`) must pass these hard invariants:

1. **All 6 POI Archetypes Present:** Every seed spawns at least 5 Islands, 4 Freighters, 4 Ruin Clusters, 3 Seawalls, 5 Floating Islands, and 1 primary Beacon Spire (+ 1 Deep Frontier Spire).
2. **All 3 Live Elemental Sources Guaranteed:** At least 1 Smoldering Boiler (Fire), 1 Ruptured Cryo-Vault (Frost), and 1 Beacon Lightning Mast (Charge), plus Driftwood Embers on ~1/3 of Islands. Once the permanent flood rises above a source's core, it dies permanently for the run.
3. **Scarce Resource Floor:** Every seed places explicit **Rubber fender pockets** on ≥3 Sunken Islands and ≥3 Smoldering Freighters, and **unlit Oil pools + Fuel drums** on ≥3 Smoldering Freighters (plus ≥2 small high-altitude Rubber caches on Floating Islands/Spire).
4. **Per-POI Relic Guarantee:** Every non-skyline POI receives its guaranteed quota (`2` Island/Ruin, `3` Freighter/Seawall/Floating Island, `4` Spire; `~60–72` relics total per seed) plus the single Starter Pier `Bloody Burn`, with `4` guaranteed `Intake` relics (`>= 2` below `45 m`, including `1` on the anchor Sunken Island). Primary relics spawn apex-first (true visual apex spots), preserving the ~1/3 pedestal invariant.
5. **Clear Start Sightline:** `35 m` clear-water central bay around `(0, 0, 0)` with the **Starter Pier** at the center (pier head `[-4, 4]`, arm to `r = 12 m`, plinth `r = 10.5 m`) and the Dawn 1 wreck `~20 m` off the pier facing across the pier and `Bloody Burn` toward the anchor Island, with at least 1 Ruin Cluster within `250 m`.
6. **Distinct Challenge Anchors, Lock Modes & Toy Combos:** Every non-skyline POI emits its archetype's challenge anchor(s) above; challenge chests carry `lock_mode` `0`/`1`/`2`; and `ToyProps` stages each anchor's authored prop set (see §4) plus `2` approach toys (`BlazingBrazier` + tilted `RubberBumperToy`) per Island/Ruin Cluster/Ship/Seawall. Per-POI chest quotas and all 4 guaranteed `Intake` relics remain intact.

---

## 6. Implementation Notes & Shipped Deltas

1. **`city_terrain.cpp` Scale Adjustment:** `WORLD_SCALE` is **`1.5f`**; `FLOATING_ISLAND` `by_lo/hi` is lifted so tops land cleanly in `135–195 m` above `y = 0` (surviving Night 5 flood).
2. **Scarce Material Stamping (`city_terrain.cpp` & `loot.gd`):** Deterministic `Mat.RUBBER` pier/hull fenders on Islands and Ships, unlit `oil`-field pools adjacent to Freighter boilers, and sparse high `Rubber` caches on Floating Islands/Spire; Dawn flotsam stays strictly `Foam`/`Timber`.
3. **Relic Pedestal Rigging (`pickups.gd` / `city_terrain.cpp`):** Select relic spawn points sit atop thin `Timber` rigging or `Rubble` pillars so 6-connected loosening drops them cleanly when undermined, burned, or blasted.
4. **Glass Placement (`city_terrain.cpp`):** `CITY_GLASS` panes are placed on Seawalls, Floating Islands, and the Beacon Spire.
5. **Live Source Flood Death (`landmark.gd`):** Each landmark permanently extinguishes (`alive = false`) when `city.flood.level >= global_position.y`; `boiler`/`embers` keep a permanent `Mat.FOUNDATION` core with an `8.0 s` replenishing `Mat.CHAR` collar and tight `1.0 m` flame stamp.
6. **Six POI SDF Challenges (`city_terrain.{h,cpp}`):** `place_challenges()` emits `CityChallengeAnchor` records (`CRANE`, `SEA_CAVE`, `VAULT`, `CHASM`, `STEAM_SHAFT`, `CARGO_HOLD`, `ICE_LOCK`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `ELECTRIC_CAGE`, `SHOWCASE_BAY`), expands carved chamber bounds into `poi.bmin`/`poi.bmax` before `feature_ceiling`, preserves safe Lipschitz bounds, and writes `lock_mode` chest plans (`0` OPEN_AIR, `1` BURIED_MOUND, `2` ENCASED_VISIBLE). `TerrainGenerator.get_challenge_anchors()` exposes `{pos, approach, kind, poi_index, chest_index}` and `get_chest_spots()` includes `lock_mode`.
7. **Authored Toy Props (`game/world/toys/`, `game/world/toy_props.gd`):** Five `.tscn` scenes + `ToyProp` subclasses stamp real voxels/chemistry and expose Layer-5 `SiphonArea` (`collision_layer = 16`, `collision_mask = 0`); cel-safe material overrides clamp `roughness <= 0.80`, `metallic = 0.0`, `SPECULAR_DISABLED`. `ToyProps` keeps proxies to ~85 m, live spawns within ~40 m, and clears `CageCharge`/loose steel on `lay()`.
8. **Steam Geysers & Chemistry Tuning:** `Geyser.erupt` fires from both terrain and sea contacts with a `0.8 s` per-spot cooldown (`Geyser.reset_cooldowns()` on city setup/reset); `25_frost.cpp` `WET_GROW = 3.5` makes 1–2 Water+Frost splashes crack H3 Concrete/Brick into H1 Rubble; `26_thermal_shock.cpp` cracks Glass at `Δ250°C` and Concrete/Stone at `Δ500°C` in one tick.
