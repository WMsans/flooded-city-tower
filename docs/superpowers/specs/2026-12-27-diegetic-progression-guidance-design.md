# Diegetic Progression Guidance, Starter Pier & Per-POI Relic Economy

**Date:** 2026-12-27
**Status:** Approved
**Parent GDD:** [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md)
**Related Docs:** [archipelago-and-pois.md](../../design-docs/archipelago-and-pois.md), [world-readability.md](../../design-docs/world-readability.md), [relics.md](../../design-docs/relics.md), [balancing-and-pacing.md](../../design-docs/balancing-and-pacing.md)

---

## 1. Intent & The Why

New playtesters currently start a run completely lost: they do not know what a relic looks like, where relics live, or which POIs hold which materials and elements. Worse, when a playtester *does* take a risk—such as exploring a burning Smoldering Freighter and losing half their health—they can find **zero relics**, breaking risk-vs-reward trust and discouraging further exploration.

Codebase investigation uncovered four concrete root causes:
1. **Relics are invisible past 40 m:** `Pickups` extends `Loot` (`Loot.NEAR = 40.0`), so no `Pickup` node even spawns until the player is within 40 m with chunk collision loaded—defeating `Pickup.WISP_RANGE = 90.0`. Even inside 40 m, a pickup is an 8 cm-wide vertical stick with no shrine/artifact silhouette.
2. **Over half of all POIs spawn empty:** A seed generates ~23–28 POIs with ~115–170 candidate crate slots, but `Pickups.deal()` shuffles all spots globally and truncates to `SOLO_TOTAL = 32`. Because mid/high spots consume 2–3 slots each, entire Freighters, Islands, and Ruins end up with zero relics. In addition, `CityTerrain::spawn_points()` samples random `(x, z)` positions across a POI's AABB rather than its visual apex.
3. **Zero long-range natural cues:** `Landmarks` also inherits `Loot.NEAR = 40.0`, and `Sight` only produces smoke within 30 m of a player, so burning Freighters show no smoke column from across the bay.
4. **Unframed Dawn 1 start & unused central base:** `city_terrain.cpp` still generates the legacy 16×16 m `CITY_FOUNDATION` slab at `(0, 0, 0)`, while `Start.find()` spawns the player's floating wreck 120 m out in open water facing arbitrary `-Z` with no visible first relic or framed sightline.

This design solves all four using *Breath of the Wild*'s **Gravity by Size (サイズによる引力)**, **Triangle Rule (visual apex placement & gradual reveal)**, and **Invisible Guidance Lines (consistent positive-reward habits)**—so the world itself teaches progression with zero tutorials or HUD waypoints.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Strictly diegetic guidance:** Zero HUD waypoints, compasses, minimaps, objective banners, or tutorial popups.
- **Gravity by Size without artificial POI shine:** Pull flows from macro scale and silhouette (skyline ridges, Floating Islands, colossal Seawalls, towering Beacon Spire) → natural rising **dark smoke columns** from Smoldering Freighters (`~550 m`, matching 狼煙) → recognizable POI shapes → mid-range **Relic** artifact/wisp readability (`~160 m`) → close-up material tells (Rubber fenders, crimson Fuel drums, Foam/Timber flotsam).
- **Every POI rewards exploration:** Guarantee relics on **every non-skyline POI** scaled to risk/tier, placing primary relics at each POI's **visual apex** where a player's eye naturally travels.
- **Instant Dawn 1 "aha!" loop:** Replace the barren `(0, 0, 0)` foundation pad with a weathered **Starter Pier** holding one fixed starter relic (**Bloody Burn**). Spawn the floating timber wreck ~20 m off the pier, framing the opening camera straight across `Bloody Burn` → Starter Pier → nearest Sunken Island (and its visible apex relic) → taller skyline/Ship/Spire beyond.
- **Forgiving early exploration bruises:** `Bloody Burn` gently restores `10 HP` every `60 s` so a daytime burn on a Ship recovers over exploration without breaking Night lethality.

### Non-Goals
- No glowing/shining VFX beacons on POIs (no frost-glow pillars, no neon island beacons, no Spire VFX overhaul in this pass).
- No multi-choice starter relic pool yet (only one fixed starter relic: `Bloody Burn`).
- No full art/material/audio readability pass across all 6 POI archetypes (explicitly deferred from Approach C).
- No changes to the `40 m` chunk collision / physics activation distance (`Loot.NEAR`).

### Anti-Goals (Failure Modes to Prevent)
- **Empty effortful POIs:** Any Ship, Island, Ruin Cluster, Seawall, Floating Island, or Spire with zero relics.
- **Laser-show skyline:** Making all ~60+ relics pierce the far horizon like debug beams (`creative.gd`).
- **Performance regression:** Raising `VoxelViewer.view_distance` or `Loot.NEAR` to render distant pickups/landmarks.
- **Trivialized Night survival:** Letting `Bloody Burn` out-heal Night Water (`14 HP/s`), Storm Debris (`30 HP`), Lightning (`55 HP`), or active Cold/Heat exposure.

---

## 3. Constraints

- **Engine Streaming Boundary:** `dk_voxel` loads full collision chunks within `Loot.NEAR = 40.0 m` (`VoxelViewer.view_distance = 128.0 m`, `far_levels = 4` renders terrain silhouettes to `camera.far = 3000 m`). Physics `Pickup` bodies (which raycast support and drop when pedestals are undermined) and `Landmark` voxel stamps must stay gated at `40 m` + `is_area_ready()`. Distant visibility must come from lightweight, non-physics visual proxies driven from `plan`.
- **Existing Seed & Test Invariants:**
  - `test_seed_invariants.gd` requires ~1/3 (`[1/4, 1/2]`) of `crate_low` and `crate_mid` spots to sit on thin 1 m Timber/Rubble pedestals, `>= 4` guaranteed `Intake` relics (`>= 2` below `45 m`), and sea-level POIs outside the `35 m` clear bay around `(0, 0, 0)`.
  - Six existing tests (`test_world.gd`, `test_player.gd`, `test_rafts.gd`, `test_landmarks.gd`, `test_chem_body.gd`, `tests/play/freed_mid_verb.gd`) currently assume the legacy unrotated `[-8, 8]` `CITY_FOUNDATION` slab at `(0, 0, 0)`. Replacing that slab with a narrower rotated Starter Pier requires updating `city.foundation_aabb()` and relocating those test fixture coordinates onto the pier's guaranteed inner stone core (and aiming `test_rafts.gd` perpendicular to `starter_pier_yaw` into open water).
- **Intentional GDD Override (Passive Regen):** `balancing-and-pacing.md` §3.1 previously specified "Zero Passive Regen." `Bloody Burn` introduces an explicit **relic-granted** slow recovery (`+10 HP` every `60 s`, Injury only—never clearing active Frost/Scorch exposure). Update `balancing-and-pacing.md` and `relics.md` to record this exception.

---

## 4. Approaches Considered

### Approach A: GDScript-Only Layer
Keep `city_terrain.cpp` untouched; dress the existing `(0, 0, 0)` foundation pad in GDScript, pick highest existing random spawn points per POI in `pickups.gd`, decouple visual proxies from `40 m`, and add `Bloody Burn`.
- *Trade-off:* Zero C++ rebuild, fastest iteration—but the Starter Pier sits awkwardly over an uncarvable 16×16 grey slab, and "apex" selection can only pick from random existing samples that often miss a Ship's actual crane/wheelhouse or an Island's true crest.

### Approach B: Targeted C++ Terrain + GDScript Presentation *(Selected)*
Make two surgical updates in `city_terrain.cpp` (replace the `(0, 0, 0)` foundation pad with a real **Starter Pier** SDF aimed at the nearest Island, and emit **true visual apex spots first** on every POI), paired with GDScript per-POI guaranteed dealing, decoupled visual proxies (mid-range Relic silhouettes + far natural Freighter smoke), Dawn 1 camera/wreck framing, and `Bloody Burn`.
- *Trade-off:* Authentic *BotW* Triangle-Rule geometry and a real Starter Pier while keeping `Loot.NEAR = 40 m` FPS intact and avoiding scope creep before the next playtest. Requires a GDExtension rebuild (`tools/build.sh`) and targeted test updates.

### Approach C: Full World-Readability Pass
Approach B plus an archipelago-wide art/material/audio pass (exaggerated Rubber fenders, Fuel drum clusters, Seawall frost plumes, proximity relic chimes).
- *Trade-off:* Maximizes close-up material signaling in one pass, but doubles scope and delays validating the core progression loop with playtesters.

**Why Approach B:** It directly fixes every cause of playtester confusion (opening hook, empty POIs, hidden relics, invisible ship smoke, buried deck spawns) in the smallest cohesive C++ + GDScript slice ready for immediate hand playtesting.

---

## 5. Detailed Design

### 5.1 Starter Pier (Replacing the Initial Base) & Dawn 1 Framing

#### Starter Pier Geometry (`addons/dk_voxel/src/terrain/city_terrain.cpp`)
- Leave `CityTerrain::lay_out()` POI placement bands and `CityTerrain::skyline()` untouched (preserving existing POI coordinates across all seeds; the midground anchor Island reveal behind the Starter Pier is best-effort).
- After POIs are placed in `CityTerrain::lay_out()`, identify the **anchor Island** (the existing `CityPOI::ISLAND` closest to `(0, 0, 0)`; fallback to nearest non-floating, non-spire POI) and compute `starter_pier_yaw = atan2(anchor.center.z, anchor.center.x)` so local `+X` points directly toward the anchor Island. Expose `starter_pier_yaw` (or a `starter_pier_dir` / `starter_relic` query) on `CityTerrainGenerator`.
- Replace the bare 16×16 m `CITY_FOUNDATION` slab in `add_ground()` with a **Starter Pier** composite SDF centered at `(0, 0, 0)` and rotated by `starter_pier_yaw` *(my call: truly replace the 16×16 slab with a narrower jetty silhouette rather than keeping an unrotated 16×16 cube, updating `foundation_aabb()` and the 5 test fixtures accordingly)*:
  - **Stone Jetty Head:** Solid `CITY_FOUNDATION` pier head covering `local [-4, 4] × [-4, 4]` from `BED - 8` up to `y = 2.0` (guaranteeing flat `CITY_FOUNDATION` footing inside `r <= 4.0 m`, i.e., `[-2.8, 2.8] × [-2.8, 2.8]` axis-aligned for any `starter_pier_yaw`, matching updated `city.foundation_aabb()`).
  - **Pier Walkway & Pilings:** A narrower weathered `CITY_TIMBER` pier arm (`width ~4.5 m`, top `y = 2.0`) extending along local `+X` (toward the anchor Island) from `x = 4` to `x = 12`, supported by timber/stone pilings down to `BED`.
  - **Starter Relic Plinth:** At the pier tip (`local x = 10.5, z = 0`), a stepped `CITY_WEATHERED_STONE` plinth rising to `y = 3.0` (`~2.0 × 2.0 m` footprint) that frames the single starter relic cleanly above the waterline.
- Expose the plinth top via `CityTerrain::spawn_points("starter_relic")` (returning a single deterministic `Vec3` at `local (10.5, 4.0, 0)` transformed into world space by `starter_pier_yaw`) so GDScript never hardcodes pier geometry offsets.
- Ensure `CityTerrain` bounds/SDF queries (`top_at` / `make_sdf_sampler` / `foundation` occlusion) account for the rotated pier arm out to `r = 14 m` (well inside `FOUNDATION_CLEAR = 35 m`).

#### Dawn 1 Wreck Placement & Opening Sightline (`game/world/start.gd`, `game/main.gd`, `game/world/city_world.gd`)
- Replace `Start.find(g)`'s old `120 m` inward walk with **Starter Pier-anchored placement**:
  - Find the `starter_relic` point `P` (at `r = 10.5 m` along `dir = normalize(Vector2(P.x, P.z))`).
  - Place the starting wreck in open water **`~20 m` behind the rear of the Starter Pier** along `-dir` (i.e., `r = ~24 m` from `(0, 0, 0)` in the `-dir` direction, stepping outward slightly if needed so `is_solid` is false at `y = ±0.5` within `±3 m`). Because `FOUNDATION_CLEAR = 35 m`, this sits cleanly inside the central clear bay.
  - Keep `Start.wreck(city, at)` spawning the floating timber wreck (`3.0 × 0.5 × 2.0 m`) plus the 6 buoyant Foam/Timber shards within `6 m`.
- **Two-Tier Startup Readiness (avoiding the 40 m collision deadlock)** *(my call)*: Because `VoxelViewer.collision_distance = 40.0 m`, waiting for `need_collision = true` across both `_start_at` (`r ≈ 24 m` in `-dir`) and `starter_relic` (`r = 10.5 m` in `+dir`) plus padding would reach `> 40 m` and hang `ready_to_play` forever. Instead:
  - Keep `city.ready_box` focused around `_start_at` (`±8 m`, `need_collision = true`) so the starting wreck's water/seabed area is immediately ready.
  - Add an optional `city.visible_ready_box: AABB` in `city_world.gd` checked with `world.is_area_ready(visible_ready_box, false)` (mesh-only) spanning the Starter Pier (`(0,0,0)` through `starter_relic`, padded by `4 m`).
  - On frame 1, the Starter Pier mesh is fully drawn and `Bloody Burn` shines on its tip plinth via its identical mid-range visual proxy; as the player sails a few meters toward the pier, collision and the live physics `Pickup` stream in seamlessly within `40 m`.
- In `main.gd`, before `player.active = true`, call `player.look_at_point(starter_relic_pos + Vector3.UP * 1.0)`. Because `wreck (-dir) → Starter Pier (0) → Bloody Burn (+dir) → anchor Sunken Island (+dir)` are collinear, the player's **very first frame** naturally composes:
  1. Foreground: floating Foam/Timber shards around the wreck.
  2. Near (`~20–35 m`): Starter Pier jutting forward with the glowing `Bloody Burn` crystal at its tip.
  3. Midground: the anchor Sunken Island sitting downrange behind the pier (with its apex relic visible whenever within `160 m` and unoccluded).
  4. Background: leaning skyline ridges, a smoking Freighter or towering Beacon Spire peeking past the Island's flank.

---

### 5.2 Special Initial Relic: `Bloody Burn`

- **Script:** `game/relics/bloody_burn_relic.gd`, registered in `Relics.ALL` (`game/relics/relics.gd`).
- **Metadata:**
  - `id() -> &"bloody_burn"`
  - `title() -> "Bloody Burn"`
  - `blurb() -> "Restores 10 HP every minute."`
  - `tier() -> &"common"` *(My call: keep `tier()` within the 4 standard tiers or override `color()` to a distinct warm ember-crimson `Color(0.95, 0.32, 0.22)` so it visually pops on the Starter Pier without needing to change `Pickups.TIER_ORDER` or tier-weight tables.)*
  - `weight() -> 0.0` (never dealt by random POI rolls; spawned exclusively on the Starter Pier).
- **Behavior (`on_tick(dt)`):**
  - Constants: `HEAL_AMOUNT := 10.0`, `INTERVAL := 60.0`.
  - If `sprayer == null` or `sprayer.player == null`, return.
  - Let `p := sprayer.player`. If `p.state == Player.DEAD` or `p.health >= Player.MAX_HEALTH`: reset `_clock = 0.0` and return.
  - Otherwise `_clock += dt`; when `_clock >= INTERVAL`: subtract `INTERVAL` and call `p.heal(HEAL_AMOUNT * stacks)`.
  - *Why tick only while injured:* Every time a player gets bruised (e.g., burned on a Ship), recovery cadence is predictable (`60 s` → `+10 HP`) rather than randomly proccing 1 s after a hit.
- **Health API (`game/player/player.gd`):**
  - Add `func heal(amount: float) -> void`: if `state == DEAD` or `amount <= 0.0` or `health >= MAX_HEALTH`, return; `health = minf(health + amount, MAX_HEALTH)`; emit `health_changed.emit(health)`.
  - Does **not** clear `exposure.cold` or `exposure.heat` (only restores permanent Injury), preserving active Cold Snap / Heatwave counterplay.
- **HUD Feedback (`game/ui/hud.gd`):**
  - Currently `_on_health_changed()` plays `dawn_heal` whenever `h >= MAX_HEALTH and not was_full`. Update so `dawn_heal` only plays on Dawn reset (or when exposure also cleared), while incremental `Bloody Burn` heals (`h > prev_h`) trigger a subtle non-intrusive pulse on `_health_bar` (or `UiJuice` gentle bump) without playing the full Dawn fanfare.

---

### 5.3 Per-POI Guaranteed Relic Dealing & True Visual Apex Placement

#### True Visual Apex Anchors (`addons/dk_voxel/src/terrain/city_terrain.cpp`)
Update `CityTerrain::spawn_points()` so every non-skyline POI emits **at least one explicit visual-apex spot first**, followed by pedestals and secondary spots (maintaining `>= 3 m` spacing between spots):
- **Apex Search Helper (`place_apex_on_poi`):** Samples the POI's upper geometric core/ridge first (scanning a deterministic small grid or radial rings within the POI's central footprint from `poi.bmax.y + 1.5` downward, preferring the **highest clear standing surface** `stand` with unobstructed sky/headroom above it):
  - `ISLAND`: Highest dry crest within central `55%` of island footprint (`y >= 0.55 * top`).
  - `SHIP`: Highest upper deck / wheelhouse roof / crane deck (`y >= 0.55 * top`), rejecting spots within `4.0 m` of the ship's center boiler column so the primary relic is approachable without unavoidable passive burn damage.
  - `RUIN_CLUSTER`: Highest flat rooftop or broken skybridge deck (`y >= 0.65 * top`).
  - `WALL`: Upper bastion parapet crown (`y >= 0.70 * top`).
  - `FLOATING_ISLAND`: Summit crest (`y >= 0.70 * top`).
  - `SPIRE`: Upper crown deck (`roof_y - 24*S` to `roof_y - 12*S`, matching the existing crown band).
- **Pedestal Invariant Preserved:** Keep `place_pedestals()` running for `crate_low` and `crate_mid` so roughly 1 in 3 spots on Islands, Ruin Clusters, Ships, and Walls remain on thin 1 m Timber/Rubble pedestals (`test_seed_invariants.gd` passes cleanly). Emit each POI's spots in priority order: **[apex spot(s) first → pedestal spots → remaining secondary spots]**.

#### Per-POI Guaranteed Dealing (`game/world/pickups.gd`)
Replace the global shuffle-and-truncate (`SOLO_TOTAL = 32`) with deterministic **per-POI guaranteed dealing**:
- **Starter Pier Entry:** Always prepend `{"what": &"relic", "value": &"bloody_burn", "at": starter_pt, "poi_kind": &"starter"}` from `g.get_spawn_points(&"starter_relic")` (when present).
- **Group Spots by POI:** Map every spawn point from `crate_low`, `crate_mid`, `crate_high` to its owning POI via `g.get_pois()` AABB containment (growing AABB by `2.0 m` for tie-breaking, choosing closest POI center if overlapping), preserving the C++ emission order within each POI so index `0` is the **apex spot**.
- **Per-POI Relic Quotas (Solo Baseline):**

| POI Archetype | Crate Tier | Guaranteed Relics / POI | Spot Allocation (Apex-First) |
|---|---|---:|---|
| **Starter Pier** | Fixed | **1** | `Bloody Burn` on tip plinth |
| **Sunken Island** | `crate_low` | **2** | 1 on apex crest + 1 on pedestal/secondary spot |
| **Ruin Cluster** | `crate_low` | **2** | 1 on highest roof + 1 on pedestal/secondary spot |
| **Smoldering Freighter (Ship)** | `crate_mid` | **3** | 2 on apex/upper deck + 1 on secondary/pedestal spot |
| **Fractured Seawall** | `crate_mid` | **3** | 2 on bastion crown + 1 on secondary/pedestal spot |
| **Floating Island** | `crate_high` | **3** | 3 on summit/crown spot(s) |
| **Beacon Spire** | `crate_high` | **4** | 3 on primary crown + 1 on secondary upper spot |

- Across a typical seed (`5–6` Islands, `4–5` Ruins, `4–5` Ships, `3–4` Walls, `5–6` Floating Islands, `2` Spires + Starter Pier), this deals **~60–72 relics** total—guaranteeing **100% of POIs** contain meaningful relic rewards (never an empty Ship or Island).
- **Tier Rolling & Spot Coherence:** Keep existing `TIER_WEIGHTS` (`crate_low: [72,20,5,3]`, `crate_mid: [50,30,14,6]`, `crate_high: [25,30,30,15]`). All relics sharing the same multi-relic spot share that spot's rolled tier (matching `test_pickups.gd`), offset horizontally around the spot center (`0.9 m` ring for 2–3 relics on one spot) so they don't overlap visually.
- **Guaranteed `Intake` Placement:** Keep `GUARANTEED_COUNT = 4` `Intake` relics across the seed, with **at least 2 below `45 m`**—and explicitly guarantee **1 `Intake`** sits on the **anchor Sunken Island** (the island directly behind the Starter Pier) so every new player discovers carving-hardness progression on their very first island raid! *(My call: putting 1 guaranteed `Intake` on the anchor Island directly answers the "Minecraft wood → stone pickaxe" early progression clarity.)*

---

### 5.4 BotW "Gravity by Size" Visual Layer (Decoupled from 40 m Collision)

Both `Pickups` and `Landmarks` keep `Loot.NEAR = 40.0` for full physics/voxel spawning, while managing lightweight **visual-only proxy nodes** directly from `plan`:

#### Mid-Range Relic Artifact & Soft Wisp (`game/world/pickups.gd`, `game/world/pickup.gd`)
- **Shared Visual Builder:** Extract a small helper (e.g. `Pickup.make_visual(color: Color) -> Node3D`) used by both the distant visual proxy and the live `Pickup` node so the handoff at `40 m` is visually seamless (zero pop):
  - **Hovering Relic Core:** Faceted octahedron/diamond mesh (`~0.45 m` diameter) hovering at `y = 1.1 m` with gentle slow bob and rotation, emissive in its tier color.
  - **Base Plinth Ring:** Small dark metallic/stone ring (`~0.55 m` radius) at `y = 0.08 m` grounding the artifact visually.
  - **Soft Tapered Wisp:** Vertical emissive column (`bottom_radius = 0.24 m`, `top_radius = 0.06 m`, `height = 9.0 m`, soft alpha/additive fade, `cast_shadow = OFF`) readable cleanly across bays at `~120–160 m` without looking like an artificial 600 m sky-laser.
- **Visibility Range:** `WISP_RANGE = 160.0 m` (`visibility_range_end = 160.0`, with smooth fade margin `visibility_range_end_margin = 25.0`, `visibility_range_fade_mode = VISIBILITY_RANGE_FADE_SELF` so relics materialize smoothly as you sail toward a POI!).
- **Lifecycle & Handoff:**
  - When `Pickups.lay()` computes `plan`, it spawns one lightweight visual proxy per `plan` entry (hidden/culled beyond `160 m` by Godot's built-in `visibility_range_end`, zero physics or raycasts!).
  - When the player enters `40 m` and chunk collision is ready, `Pickups._spawn(e)` frees the proxy for index `i` and spawns the real `Pickup` node (which carries the identical visual + gravity/magnet physics + look-at `Label3D` + `[E]` pickup).
  - If the flood permanently rises above an uncollected proxy (`city.flood.level > at.y + 2.0`), fade/hide the proxy so submerged drowned sites don't glow underwater. *(My call: hiding drowned proxies prevents players from chasing relics under murky water they can't dive to.)*

#### Long-Range Natural Freighter Smoke (`game/world/landmarks.gd`, `game/world/landmark.gd`)
- Following Fujibayashi's Gravity by Size hierarchy (**狼煙 / Smoke Column**), every `&"boiler"` entry in `landmarks.plan` spawns a lightweight **Natural Boiler Smoke Plume** immediately upon `Landmarks.lay()`—independent of `Loot.NEAR = 40.0`:
  - **Look:** Natural dark-charcoal/sooty-grey rising smoke column (`~35–45 m` tall, softly expanding and drifting slightly downwind with gentle animation), **zero emissive glow**—reads purely as real burning ship smoke against the sky from **`~550 m`** away.
  - **Flood Death:** Checks `city.flood.level > at.y + Landmark.CORE` (on a light `0.5 s` timer, not every frame); once the flood drowns the boiler, the smoke plume permanently stops emitting and frees itself—providing a natural diegetic cue that the Freighter has been claimed by the rising sea!
  - **No Fake Beacons Elsewhere:** Islands, Ruin Clusters, Seawalls, Floating Islands, and the Beacon Spire get **no** glowing sky beacons—they pull strictly via scale, silhouette, and mid-range apex relic reveals.

---

## 6. What's Left to the Builder

- **Visual implementation details:** Choosing the cleanest, lowest-draw-call Godot implementation for the hovering Relic Core + tapered wisp (e.g., `PrismMesh`/`SphereMesh(radial=4, rings=2)` octahedron + soft shader or `StandardMaterial3D` alpha cylinder) and the natural Freighter Smoke Plume (e.g., lightweight `GPUParticles3D` or animated stacked billowing soft-alpha quads/billboards) that stays well within M1 60 fps and cooperates cleanly with `CelEffect` + atmospheric fog.
- **Starter Pier dressing details:** Exact plank widths, piling radii, and stone plinth step heights inside the Starter Pier SDF while respecting the `[-4, 4]` local `CITY_FOUNDATION` head at `y = 2.0` (`r <= 4.0 m`) and `r <= 14 m` footprint inside `FOUNDATION_CLEAR = 35 m`.
- **Test & Doc Updates:**
  - Update `city.foundation_aabb()` to the guaranteed inner footing (`[-2.8, 2.8] × [-2.8, 2.8]`, `y ∈ [-14, 2]`) and relocate legacy `[-8, 8]` pad coordinates in `tests/test_world.gd`, `tests/test_player.gd`, `tests/test_rafts.gd` (aiming perpendicular to `starter_pier_yaw` into open water), `tests/test_landmarks.gd`, `tests/test_chem_body.gd`, and `tests/play/freed_mid_verb.gd` onto the inner `CITY_FOUNDATION` core.
  - Update `tests/test_pickups.gd` (new per-POI guaranteed relic counts, `Bloody Burn` on Starter Pier, mid-range visual proxy active beyond `40 m` while physics pickup waits for collision, updated wisp range `160 m`).
  - Update `tests/test_start.gd` (new ~20 m pier-anchored start, camera facing Starter Pier → anchor Island, adjust sailing test direction away from the Starter Pier).
  - Update `tests/test_landmarks.gd` (verify Freighter smoke plume exists at long range before `40 m` chunk load and extinguishes when flood covers boiler).
  - Update `tests/test_seed_invariants.gd` (assert every non-skyline POI has `>= 1` dealt relic, and `starter_relic` spawns cleanly on the Starter Pier plinth).
  - Add unit test coverage for `Bloody Burn` (`+10 HP` per `60 s` while injured, ignores full HP/dead, doesn't clear exposure, `weight() == 0.0`).
  - Verify `addons/dk_voxel/src/selftest.cpp` passes cleanly after GDExtension rebuild (`tools/build.sh`).
  - Update `docs/design-docs/balancing-and-pacing.md`, `docs/design-docs/relics.md`, `docs/design-docs/archipelago-and-pois.md`, and `docs/design-docs/world-readability.md` to reflect `Bloody Burn`, the Starter Pier, per-POI relic counts, and the BotW Gravity-by-Size shift (no artificial glowing POI beacons).
