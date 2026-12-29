# Tactile Relic Chests, Native-Dig Burial & PEAK Chest Locator

**Date:** 2026-12-28
**Status:** Approved
**Parent GDD:** [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md)
**Related Docs:** [world-readability.md](../../design-docs/world-readability.md), [relics.md](../../design-docs/relics.md), [2026-12-27-diegetic-progression-guidance-design.md](2026-12-27-diegetic-progression-guidance-design.md), [2026-12-27-peak-field-guide-ui-restyle-design.md](2026-12-27-peak-field-guide-ui-restyle-design.md)

---

## 1. Intent & The Why

Relics currently appear as a tiny 4-segment floating glowing diamond, a dark torus ring on the ground, and a 9 m tall additive-blended neon cylinder (`Pickup.make_visual` in `game/world/pickup.gd`). The glowing pillar and ground circle clash badly with the game's cel-shaded stylized world—and `Pickups.PER_SPOT` also clumps 2–3 relics into a tight `0.9 m` ring on mid/high spots.

The goal is to replace that artificial look with tangible, handcrafted-feeling **treasure chests** inspired by *Breath of the Wild* and *A Short Hike*—using the ready-made low-poly chest models in `/home/jeremy/Pictures/slops/low poly chest`—while leaning into what makes *Flooded City Tower* unique: **digging is native voxel carving**, not a canned shovel animation. Because removing the 9 m sky pillars removes the old long-range visibility crutch, this design pairs physical chests with two interlocking systems:
1. **Redesigned POI chest placement & native SDF burial:** Most chests (~2/3) sit visibly in intentional spots with a hard guarantee that **no two visible chests spawn close together**, while ~1/3 are physically buried inside real diggable POI terrain mounds/encasements so siphoning away voxels literally reveals the chest.
2. **A *BotW*-style directional locator built in authentic PEAK Field-Guide UI:** Replaces sky pillars with a contextual, zero-clutter cream chest glyph + chunky signal waves driven by our `UiJuice` / `UiFeedback` / `UiSpring` system, guiding players to both tucked-away visible chests and buried mounds without compasses, HUD waypoints, or sound.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Eliminate the glowing pillar and ground circle completely:** Replace `Pickup.make_visual` with opaque cel-shaded low-poly chest meshes imported from `/home/jeremy/Pictures/slops/low poly chest` (`ChestV1.fbx`, `ChestV2.fbx`, `ChestV3.fbx`, `PolyPack_Main1.png`, `LICENSE`), inheriting the city's existing `CelEffect` lighting and color bands natively.
- **Tactile two-step chest interaction:** Press `E` on an uncovered closed chest to spring its hinged lid (`_Top`) open and pop out the floating relic emblem + Title & Blurb; press `E` again to claim it (or walk away and leave a Chaotic bargain untouched). Opened chests remain visibly open in the world.
- **Native voxel-carving excavation:** Buried chests sit physically inside real SDF terrain mounds/encasements made of POI-appropriate diggable voxels (sand, rubble, snow, timber, ice). They stay locked while covered and unlock as soon as the player siphons away the voxels blocking their lid.
- **Spaced visible chests + full per-POI quotas:** Replace `0.9 m` multi-relic clusters (`PER_SPOT = 1`) with individual well-spaced spots per POI so **no two visible chests are close to each other** (`>= 14.0 m` separation), while keeping ~2/3 of chests visible and ~1/3 buried and preserving guaranteed per-POI relic counts and 4 guaranteed `Intake` relics.
- **Authentic PEAK *BotW* Chest Locator:** A contextual borderless cream chest glyph + 1–3 chunky signal arcs in the bottom-right HUD (hidden when quiet), driven by `UiJuice`, `UiFeedback`, and `UiSpring` (visual only—no sound). Pings stronger/faster when moving/aiming toward any unopened chest within `65 m`, shifts to a warm gold pinpoint pulse within `8 m`, and stops pinging a chest as soon as it is opened.

### Non-Goals
- No handcrafted interior micro-dungeons or hollow alcove/cave rewrites across POI generators (explicitly rejected from Approach 3).
- No minimap, compass bar, directional arrows, or floating world-space waypoint markers.
- No audio or sound effects (visual-only locator and chest interaction; no `AudioStreamPlayer` or procedural chimes).
- No changes to the `40 m` chunk collision boundary (`Loot.NEAR`) or `128 m` `VoxelViewer` distance.
- No tests or `tests/` directory (strictly forbidden by repository rules in `AGENTS.md`).

### Anti-Goals (Failure Modes to Prevent)
- **Two visible chests sitting near each other:** Any visible chest pair within `14 m` on a POI (including legacy `0.9 m` clusters).
- **Buried chests leaking visually from afar:** Buried chests showing through far LOD terrain via distant proxies, or buried mounds popping in abruptly at `40 m`.
- **Unreachable or un-diggable early buried chests:** Burying an Island's chest inside H3–H5 stone/steel where a player without `Intake` cannot dig it up.
- **AI-slop / sci-fi HUD locator:** Dark circles, thin black outlines, neon cyan scanner rings, gradients, or permanent static HUD clutter.
- **Accidental Chaotic pickups or endless nagging:** Forcing one-click blind Chaotic claims, or letting an already-opened skipped Chaotic chest keep pinging the locator forever.

---

## 3. Constraints

- **Asset Source & License:** `/home/jeremy/Pictures/slops/low poly chest` contains `ChestV1.fbx`, `ChestV2.fbx`, `ChestV3.fbx` (each containing base body, hinged lid `ChestV*_Top`, lock `ChestV*_Lock`, and loot `ChestV*_Loot` sub-nodes), plus `PolyPack_Main1.png` and `LICENSE` (`https://alstrainfinite.com/fal/`). These files must be copied into the project (e.g. `game/world/chest/`) and imported by Godot so exports are self-contained.
- **Cel Pipeline (`game/look/cel/cel_effect.gd`, `leaf_seed.glsl`):** `CelEffect` runs `PRE_TRANSPARENT` on opaque geometry using Lambert lighting (`specular = 0`) and banded shading (`city_world.tscn` sets `thickness = 0.0`, so world geometry has cel bands without ink outlines). Critically, `leaf_seed.glsl` treats `roughness > 0.91` as the leaf-scallop mask—every opaque chest material must keep `roughness <= 0.85` to stay out of the foliage band. Avoid transparent additive aura cylinders.
- **Collision Layers (`player.tscn`, `siphon_sprayer.gd`, `climb.gd`, `pickup.gd`):** Layer `1` is terrain/fragments (queried by siphoning, sprayed shots, climbing, and pickup sliding), layer `2` is the player, and layer `3` (bit `4`) is loose terrain debris. Solid chest collision must use a dedicated layer (`4`, bit `8`) added only to `Player.collision_mask` so half-exposed chests never block siphon rays, shots, or wall-climbing.
- **Streaming Boundary (`Loot.NEAR = 40.0 m`):** Live `Pickup` physics nodes spawn only inside `40 m` once `is_area_ready(box, true)` holds. Because the locator operates out to `65 m` and visible chests should read across bays out to `~110 m`, `Pickups` must drive both distant visible-chest proxies and locator queries from `plan`, independent of live `Pickup` spawning.
- **Magnets & Physics (`game/behaviours/magnet.gd`, `game/relics/magnetic_bore_relic.gd`):** Both scan group `&"pickup"` and add to `pickup.pull`. Covered/buried chests must ignore magnetic pull and gravity while locked inside voxels so they cannot clip out through solid rock before being dug free; `EMPTY` chests must leave `&"pickup"` so magnets and `Player.interact()` ignore them.
- **White Room (`game/debug/relic_pedestal.gd`):** `RelicPedestal` subclasses `Pickup` for unlimited stack testing. It must stay immediately open/claimable on one `E` press without transitioning to `EMPTY`.
- **Starter Pier (`game/world/start.gd`, `game/main.gd`):** `Start.aim_target` frames Dawn 1 straight down the Starter Pier toward `starter_relic` (`Bloody Burn`). `Bloody Burn` must remain a visible open-air chest on the Starter Pier plinth, and `CityTerrain::spawn_points("starter_relic")` / `spawn_points("crate_*")` must stay functional for existing callers.
- **UI System (`game/ui/system/*`):** Zero autoloads, zero external addons; all HUD chrome is scene-authored in `hud.tscn` and styled exclusively with `UiTheme` tokens, `UiSpring`, `UiJuice`, and `UiFeedback`.
- **No Tests (`AGENTS.md`):** Do not add, restore, or run tests, and do not create a `tests/` directory. Keep `addons/dk_voxel/src/selftest.cpp` compiling with `tools/build.sh` if it touches changed C++ signatures.

---

## 4. Approaches Considered

1. **Approach 1 — GDScript-Only Placement & Runtime Burial:** Leave `city_terrain.cpp` unchanged, filter existing spots to `>= 14 m` in `pickups.gd`, and stamp buried mounds at runtime with `world.build_sphere` inside `40 m`.
   - *Trade-off:* Zero C++ rebuild, but existing `city_terrain.cpp` only emits 2–4 spots per POI at `3 m` spacing (so filtering to `14 m` starves POIs of their quota), and runtime mounds pop in abruptly at `40 m`.
2. **Approach 2 — Targeted C++ Spot/Burial Generation + GDScript Chests & PEAK Locator *(Selected)*:** Update `city_terrain.cpp` to emit well-spaced visible spots (`>= 14 m`) plus dedicated SDF-buried spots with natural terrain mounds baked straight into the world SDF; expose structured spot data to `pickups.gd`; implement imported FBX chests, voxel-clearance unlocking, two-step open/inspect, visible-only distant proxies, and the `UiJuice`-driven PEAK `ChestLocator` in GDScript.
   - *Trade-off:* Requires rebuilding `dk_voxel` via `tools/build.sh`, but guarantees every POI meets its relic quota with zero crowded visible chests and zero `40 m` mound pop-in.
3. **Approach 3 — Approach 2 + Handcrafted POI Chest Alcoves/Micro-Dungeons:** Carve custom architectural caves/holds/grottos into all 6 POI SDF generators.
   - *Trade-off:* Richest environmental set-pieces, but multiplies C++ SDF complexity across every POI archetype and risks terrain/climbing regressions before validating the core chest + digging + locator loop.

**Why Approach 2:** Cleanly solves the spacing guarantee and native voxel burial at the SDF source with bounded C++ scope, while letting GDScript own chest presentation, two-step interaction, and the PEAK locator.

---

## 5. Detailed Design

### 5.1 Chest Asset Import, Materials & Tier Readability

- **Asset Location:** Copy `ChestV1.fbx`, `ChestV2.fbx`, `ChestV3.fbx`, `PolyPack_Main1.png`, and `LICENSE` from `/home/jeremy/Pictures/slops/low poly chest` into `game/world/chest/`. *(My call: omit the redundant standalone `ChestV*_Lock.fbx` and `ChestV*_Loot.fbx` files since each `ChestV*.fbx` already bundles its `_Top`, `_Lock`, and `_Loot` sub-nodes; the builder should verify on Godot import and keep them only if any main FBX is missing a sub-part.)*
- **Normalization:** Wrap or build a lightweight chest visual helper (e.g. `game/world/chest_visual.gd` or `Pickup.make_visual`) that instantiates the tier's FBX scene, normalizes scale/offset so the chest rests cleanly on `y = 0` (`~0.95–1.15 m` wide, `~0.75–0.85 m` tall), locates the `_Top` (lid), `_Lock`, and `_Loot` child nodes, and sets every `MeshInstance3D` to an opaque cel-compatible `StandardMaterial3D` (`roughness = 0.85`, `metallic = 0.0`, `specular_mode = SPECULAR_DISABLED`) *(my call: inherit `city_world.tscn`'s `CelEffect` bands as configured with no chest-only outline shader, and keep `roughness = 0.85` safely below `leaf_seed.glsl`'s `0.91` leaf-scallop threshold)*.
- **Tier Mapping (`Relics.tier()` + Starter Override):** *(My call on exact V1/V2/V3 tier assignment; the builder should inspect the imported V1/V2/V3 silhouettes in-engine and swap if another order reads more clearly from simple → ornate.)*
  - **`&"common"`:** `ChestV1` with warm natural palette (`PolyPack_Main1.png`, neutral/warm tint).
  - **`&"uncommon"`:** `ChestV2` with subtle cool-emerald tint or secondary accent material matching Uncommon green.
  - **`&"rare"`:** `ChestV3` with rich gilded/warm-gold material tint + subtle close-range metallic glint/sparkle particles within `18 m` (no sky beam).
  - **`&"chaotic"`:** `ChestV3` (or `ChestV2`) with dark obsidian-violet albedo tint + subtle pulsing violet-crimson emissive accent on `_Lock` / interior seam (readable up close and at night without throwing a glowing pillar into the sky).
  - **Starter (`&"bloody_burn"`):** `ChestV2` (or `ChestV1`) with a distinct warm ember-crimson lacquer tint resting openly on the Starter Pier tip plinth.
- **Popped Relic Emblem:** Hide `_Loot` while closed (or reveal `_Loot` inside the box when opened!) and spawn a compact cel-shaded faceted emblem mesh (`~0.32 m` diameter, opaque tier color with gentle emission so it reads at night) that springs smoothly from `y = 0.45 m` up to `y = 1.15 m` when the chest opens, bobbing gently above the open box.

### 5.2 Physical Burial, Native Dig Unlock & Two-Step Interaction

**States on `Pickup` (`game/world/pickup.gd`):**
- `enum State { CLOSED, OPEN, EMPTY }`
- Metadata properties set by `Pickups._spawn()`: `buried: bool`, `plan_idx: int`, `yaw: float`, `tilt: Vector2`, `city: CityWorld`.

**Voxel Lid-Clearance Check (Native Digging):**
- While `state == CLOSED` and `buried == true`, `Pickup` checks terrain density around the chest's lid/upper half at a low cadence (every `0.15 s`, or immediately when a siphon pulse happens nearby):
  - Sample 5 points in the chest's local upper/lid volume (center at `y + 0.55 m` plus 4 horizontal points at `±0.42 m` around `y + 0.45 m`, rotated by chest transform) via `city.world.get_density(pt) >= 0.5` (plus `y + 0.90 m` directly above lid center).
  - `_covered` is `true` while **2 or more** of the upper samples (or the top-center sample directly over the lid) are solid terrain (`density >= 0.5`).
  - **While `_covered` is `true`:**
    - Chest stays **anchored** in place (no gravity fall, no magnetic pull from `Magnet` or `MagneticBoreRelic`, so it never clips through solid rock).
    - Cannot be opened (`can_interact()` returns `false`); no `[E]` prompt is shown.
    - Solid body collider (see below) is disabled so invisible buried chests never snag a player walking over a mound.
  - **Once the player siphons away the covering voxels (`_covered` becomes `false`):**
    - The chest is now physically uncovered inside the player's carved hole!
    - It immediately unlocks for `[E] Open`, enables its solid body collider, participates in gravity (`_supported()` drops it if undermined—preserving the pedestal-undermine mechanic too!), and can be pulled by `Magnet` / `MagneticBoreRelic` (*BotW* Magnesis feel!).
    - To prevent accidental re-locking if the player steps near an edge, once a buried chest transitions from covered → uncovered, latch `_uncovered = true` (unless the player literally sprays solid voxels back over its top).

**Solid Player Collision (Dedicated Layer 4 / Bit `8`) *(my call)*:**
- Each `Pickup` carries a lightweight child `StaticBody3D` + `BoxShape3D` sized to the chest base (`~0.95 × 0.70 × 0.65 m`) on **collision layer 4 (`collision_layer = 8`, `collision_mask = 0`)**, and `Player` (`game/player/player.tscn`) sets `collision_mask = 1 | 8` (`9`).
- Because `SiphonSprayer`, `ClimbController`, sprayed shots, and `Pickup`'s own slide raycasts all query layer `1` (or `1 | 4`), players can physically bump into and stand on uncovered/opened chests without chests ever blocking voxel digging, catching shots, or triggering wall-climbs.
- The collider shape stays disabled while `_covered == true` (buried inside terrain) and remains enabled when `CLOSED` (uncovered), `OPEN`, and `EMPTY`.

**Two-Step Open & Claim (`game/world/pickup.gd`, `game/player/player.gd`):**
- Update `Player.interact()` to pick the nearest `&"pickup"` node within `PICKUP_REACH` (`2.2 m` from chest center, matching slightly larger chest footprint) where `p.can_interact()` is `true`, and call `p.interact(self)`.
- **Step 1 — `CLOSED` (uncovered):**
  - Looking near the chest within `LOOK_RANGE = 6.0 m` (`LOOK_ANGLE = 18°`) and within `PROMPT_RANGE = 2.6 m` displays a crisp minimal prompt (`"[E] Open"`) above the chest—**without revealing the relic's title or blurb while closed**.
  - Calling `interact(player)` transitions `CLOSED -> OPEN`:
    - Animates `_Top` lid rotation around its local hinge axis from `0°` to `~110°` using a bouncy spring curve (`~0.35 s` with slight overshoot), hides `_Lock`, and pops the relic emblem upward (`y = 0.45 -> 1.15 m`).
    - Calls `city.pickups.mark_opened(plan_idx)` immediately so the **BotW locator stops tracking this chest** right when you open it (even if you decide to leave a Chaotic relic behind).
- **Step 2 — `OPEN`:**
  - Looking near the open chest within `LOOK_RANGE = 6.0 m` shows the floating `Label3D` (`Title` in tier color + one-line `Blurb`, plus `"  [E]"` within `PROMPT_RANGE = 2.6 m`), preserving 100% opt-in inspection for Chaotic bargains.
  - Calling `interact(player)` grants the relic (`player.sprayer.relics.add(value)`), pops/hides the floating emblem and label, removes the chest from group `&"pickup"`, and transitions `OPEN -> EMPTY`.
  - **`EMPTY`:** The chest stays in the world with its lid open (clear visual sign that the spot has already been looted) and stops running `_physics_process` once resting on ground.
- **`RelicPedestal` (`game/debug/relic_pedestal.gd`):** Starts directly in `OPEN` state (lid already open, emblem + label visible) and overrides `interact(player)` to grant a stack without transitioning to `EMPTY`.

### 5.3 C++ World Generation: Spaced Visible Spots & Native SDF Burial

**Changes in `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}` and `terrain_resources.{h,cpp}`:**

1. **Structured Chest Spot Record (`CityChestSpot`):**
   ```cpp
   struct CityChestSpot {
       Vec3 pos{0, 0, 0};     // world standing/base position (y = ground surface for visible, recessed center-bottom for buried)
       uint8_t tier = 0;      // 0 = starter, 1 = crate_low, 2 = crate_mid, 3 = crate_high
       bool buried = false;   // true = encased inside an SDF mound/terrain cap
       float yaw = 0.0f;      // natural facing (e.g. facing POI center/approach or pier forward)
       float tilt_x = 0.0f;   // subtle settled pitch (radians)
       float tilt_z = 0.0f;   // subtle settled roll (radians)
       int poi_index = -1;    // index into CityTerrain::pois (-1 for starter pier)
   };
   ```
   Store `std::vector<CityChestSpot> chest_spots;` on `CityTerrain`, populated deterministically during `lay_out()` (right after `place_pedestals()`).

2. **Hard Spacing Rule & ~2/3 Visible / ~1/3 Buried Mix:**
   - **Constants:**
     - `VISIBLE_MIN_SPACING = 14.0f` m (3D Euclidean distance between any two visible chests on the map).
     - `BURIED_MIN_SPACING = 5.0f` m (minimum distance from any other chest—visible or buried—so a buried chest never collides with a visible chest or pedestal).
   - **Per-POI Target Quotas & Visibility Split** (1 chest = 1 relic, matching existing total relic economy):
     | POI Archetype | Tier | Total Chests | Target Visible | Target Buried |
     |---|---|---:|---:|---:|
     | **Starter Pier** | `starter` | 1 | 1 (tip plinth) | 0 |
     | **Sunken Island** | `crate_low` | 2 | 1–2 (2/3 of islands get 2 visible; 1/3 get 1 visible + 1 buried) | 0–1 |
     | **Ruin Cluster** | `crate_low` | 2 | 1–2 (same ~2/3 vs 1/3 split) | 0–1 |
     | **Smoldering Freighter (Ship)** | `crate_mid` | 3 | 2 | 1 |
     | **Fractured Seawall (Wall)** | `crate_mid` | 3 | 2 | 1 |
     | **Floating Island** | `crate_high` | 3 | 2 | 1 |
     | **Beacon Spire** | `crate_high` | 4 | 3 | 1 |
   - **Strict Enforcement of "No Two Visible Chests Close Together":**
     - Place each POI's **visible** spots first:
       1. Primary apex spot (`place_apex_on_poi`, facing outward/approachable).
       2. Pedestal top(s) from `poi.pedestal_tops` **only if** `>= 14.0 m` from already-placed visible spots (otherwise skip that pedestal for visible placement or ensure `place_pedestals()` also keeps pedestals `>= 14.0 m` from the POI apex when possible!).
       3. Additional visible spots scanned across the POI footprint, rejecting any candidate within `VISIBLE_MIN_SPACING = 14.0 m` of any existing visible spot.
     - **Automatic Burial Fallback:** If a POI's geometry physically cannot fit all target visible spots at `>= 14.0 m` apart (e.g. a narrow Floating Island), convert the remaining unplaced visible slot into a **buried** spot instead—guaranteeing both full POI relic quota AND zero nearby visible chest pairs on 100% of seeds!
     - Give ~25% of non-pedestal, non-starter visible ground chests a subtle settled half-sunk look (`pos.y -= 0.14 m`, `tilt_x/z` in `±0.12 rad`) so they sit naturally in sand/rubble while keeping their lid fully clear.

3. **Native SDF Buried Mounds / Encasements (`place_buried_caches` inside `lay_out()`):**
   - For each buried slot on a POI:
     - Find a clear ground surface `(px, py, pz)` with `>= 5.0 m` separation from all existing chest spots (and `>= 4.5 m` from Ship center boiler), with at least `1.8 m` horizontal clearance from sheer drops/edges so the mound sits solidly on the POI.
     - Set chest base `pos = Vec3(px, py - 0.15f, pz)` (slightly recessed into the floor) with random yaw and slight natural tilt (`±0.10 rad`).
     - Append a natural **diggable SDF cap** (`CityProp::ROCK_BLOB` low dome, `pos = Vec3(px, py + 0.35f, pz)`, `half_extents = Vec3(1.55f, 0.95f, 1.55f)`, `noise_amp = 0.22f`, `blend_k = 0.35f`) directly onto `poi.props` (expanding `poi.bmin`/`poi.bmax` as needed) so the mound covers the chest (`~0.5 m` of real solid voxels over the lid) and is **baked into the analytic world SDF** at every LOD (zero `40 m` pop-in!).
     - **POI-Matched Diggable Mound Materials:**
       - `ISLAND`: `CITY_SAND` or `CITY_RUBBLE` (H1 — always diggable with base sprayer!)
       - `RUIN_CLUSTER`: `CITY_RUBBLE` (H1) or `CITY_TIMBER` (H2)
       - `SHIP`: `CITY_TIMBER` (H2) or `CITY_RUBBLE` (H1)
       - `WALL`: `CITY_SNOW` (H1) or `CITY_ICE` (H2 — also meltable!)
       - `FLOATING_ISLAND`: `CITY_SNOW` (H1) or `CITY_RUBBLE` (H1)
       - `SPIRE`: `CITY_RUBBLE` (H1) or `CITY_ICE` (H2)
       - *(My call: guarantee every anchor Sunken Island buried chest—if any—uses H1 `CITY_SAND`/`CITY_RUBBLE`, and bias early Islands/Ruins heavily to H1 so players immediately experience native digging before finding `Intake`.)*
   - Note on `place_pedestals()`: Update pedestal placement so pedestals stay `>= 14.0 m` from the POI's likely apex/center when the POI footprint allows, preventing pedestal spots from being rejected by `VISIBLE_MIN_SPACING`.

4. **GDExtension Binding (`terrain_resources.{h,cpp}`):**
   - Bind `Array CityTerrainGenerator::get_chest_spots() const`, returning an `Array` of `Dictionary` entries `{ "at": Vector3, "tier": StringName, "buried": bool, "yaw": float, "tilt": Vector2, "poi_index": int }`.
   - Keep `get_spawn_points("starter_relic")` and `get_spawn_points("crate_low"|"crate_mid"|"crate_high")` working by deriving them from `chest_spots` (or preserving their behavior) so `Start.gd` and `selftest.cpp` remain clean and consistent.

5. **Dealing & Proxies (`game/world/pickups.gd`):**
   - Update `Pickups.deal(g)` to consume `g.get_chest_spots()` directly (with `PER_SPOT = 1`—removing `SPOT_OFFSET = 0.9` multi-relic rings completely!).
   - Preserve exact tier rolling (`TIER_WEIGHTS` per `crate_low`/`crate_mid`/`crate_high`), fixed `bloody_burn` on `starter_relic`, and the 4 guaranteed `Intake` relics (with `>= 2` below `45 m` and `1` on the anchor Sunken Island, preferring a visible spot on the anchor island).
   - **Distant Proxies:**
     - Only spawn distant proxies for entries where `buried == false`! Buried entries get **zero** distant proxy so they never peek through far LOD terrain.
     - Use the actual closed static chest mesh (`Pickup.make_proxy_visual(relic, yaw, tilt)`) with `visibility_range_end = 110.0`, `visibility_range_end_margin = 20.0`, `VISIBILITY_RANGE_FADE_SELF`.
     - Continue hiding/freeing proxies and skipping drowned spots when `city.flood.level > at.y + 2.0`.
   - **Opened State Registry for Locator:**
     - Add `_opened: Dictionary = {}` (`plan_idx -> true`) and `func mark_opened(idx: int) -> void`.
     - Add `func unopened_within(from: Vector3, max_range: float) -> Array[Dictionary]`: scans `plan` (only ~60–72 entries, negligible CPU cost per frame), skips drowned (`city.flood.level > at.y + 1.5`) and opened (`_opened.has(idx)`) entries, uses the live `Pickup`'s current `global_position` if spawned (handles fallen/pulled chests!), and returns all entries `{ "idx": idx, "at": pos, "buried": buried, "dist": d }` within `max_range` so `ChestLocator` can score every nearby candidate rather than getting masked by a closer chest behind the player *(my call)*.

### 5.4 BotW-Style PEAK Chest Locator (Visual Only)

**Files:** `game/ui/chest_locator.tscn`, `game/ui/chest_locator.gd`, `game/ui/system/profiles/locator_ping.tres`, plus wiring in `game/ui/hud.tscn`, `game/ui/hud.gd`, and `game/ui/system/ui_feedback.gd`.

**BotW Sensing Rules *(3D multi-candidate scoring — my call)*:**
- **Range:** `DETECT_RANGE := 65.0 m`, `PINPOINT_RANGE := 8.0 m`.
- **Multi-Candidate 3D Evaluation:** Each frame, query `city.pickups.unopened_within(player.global_position + Vector3.UP * Player.CHEST, DETECT_RANGE)` and evaluate every candidate in range, taking the **strongest resulting signal** (so walking straight toward a buried chest `20 m` ahead still pings cleanly even if another unopened chest sits `16 m` behind you!).
- **3D Heading & Climb Support:**
  - Compute 3D unit vector `to_dir = (chest_pos - eye_or_chest_pos).normalized()`.
  - When moving (`player.velocity.length() > 0.6`, including vertical climbing in `Player.CLIMB`!), let `heading = player.velocity.normalized()` (true *BotW* movement homing in 3D, so climbing straight up a Spire or Seawall toward an upper chest pings cleanly!).
  - When standing nearly still (`<= 0.6 m/s`), let `heading = -player.camera.global_basis.z.normalized()` (3D camera forward, so looking up at a roof/crown or down at a buried mound responds smoothly).
  - Compute `align = heading.dot(to_dir)` (`-1..1`).
  - **Per-Candidate Signal & Winning State:**
    - If any candidate has `dist <= PINPOINT_RANGE` (`8.0 m`, regardless of heading/movement): **Pinpoint** wins immediately (`strength = 1.0`, `pinpoint = true`, all `3` arcs active, tight beat period `0.28 s`, warm `UiTheme.GOLD` + `UiTheme.ORANGE` palette shift) so the player knows to look around or siphon right underneath/beside them!
    - Otherwise, across all candidates with `8.0 < dist <= 65.0` and `align >= 0.25`, compute `strength = clampf(((align - 0.25) / 0.75) * 0.65 + (1.0 - dist / 65.0) * 0.35, 0.0, 1.0)` and pick the highest `strength`:
      - Active signal arcs: `1` (`strength < 0.35`), `2` (`< 0.72`), `3` (`>= 0.72`).
      - Beat period: `lerpf(1.15, 0.38, strength)` seconds.
    - If no candidate qualifies (**Quiet**, `active = false`): locator smoothly scales/fades out to completely invisible (`0` HUD clutter!).

**PEAK Visual Style & `UiJuice` Integration:**
- **Scene Placement:** Authored directly in `game/ui/hud.tscn` anchored **bottom-right** (`offset_right = -28`, `offset_bottom = -28`, `custom_minimum_size = Vector2(68, 64)`, `mouse_filter = IGNORE`), mirroring `BarStack`'s `28 px` margin.
- **Borderless Cream Glyph (Option 3):**
  - Drawn via `_draw()` using strictly `UiTheme` tokens—**zero dark backing circles, zero borders, zero gradients, zero neon glow**:
    - Bottom half: chunky flat rounded chest silhouette (domed lid + base + `UiTheme.TEAL` clasp cutout) in `UiTheme.CREAM` (shifting to `UiTheme.GOLD` in pinpoint mode), backed by a soft `Color(0, 0, 0, 0.35)` offset shadow `(0, 2)`.
    - Upper half: 1–3 chunky rounded upward signal arcs (`width = 5.0`, round caps, soft `(0, 2)` drop shadow) in `UiTheme.CREAM` / `UiTheme.LIME` / `UiTheme.LIME_ACCENT` during directional sensing, and `UiTheme.GOLD` / `UiTheme.ORANGE` in pinpoint mode, pulsing smoothly outward with the beat phase.
- **Native `UiJuice` / `UiFeedback` / `UiSpring`:**
  - Attach `UiJuice.attach(self)` in `_ready()`, keeping `pivot_offset = size * 0.5`.
  - Drive visibility show/hide scale (`0.0 <-> 1.0`) via a dedicated `UiSpring` (`stiffness = 420.0`, `damping = 28.0`) so the icon pops in with a tactile spring bounce when picking up a signal and tucks cleanly away when quiet (respecting `UiTransitions.is_enabled(self)`).
  - Register `&"locator_ping"` in `UiFeedback.KINDS` and create `game/ui/system/profiles/locator_ping.tres` (`scale_kick = 0.14`, `rotation_kick_deg = 4.0`, `flash_duration = 0.0`). On each sensor beat, fire `UiFeedback.play(&"locator_ping", self, {"scale_kick": lerpf(0.08, 0.18, strength), "rotation_kick_deg": lerpf(2.0, 5.5, strength)})` so every ping feels genuinely juicy and cohesive with the rest of the PEAK HUD!

---

## 6. What's Left to the Builder

- **Exact FBX Scale, Pivot & Hinge Axis:** Verify imported dimensions and `_Top` local rotation axis of `ChestV1.fbx`, `ChestV2.fbx`, `ChestV3.fbx` in Godot; adjust uniform scale and lid hinge pivot/angle so every chest rests flush at `y = 0` and opens cleanly backward (~`105–115°`) without clipping its base.
- **Exact Tier Palette Tuning on `PolyPack_Main1.png`:** Choose clean material albedo modulation / secondary trim accents (or subtle UV offset/palette recolor) so Common, Uncommon, Rare, Chaotic, and Starter (`Bloody Burn`) read distinctly under `CelEffect` in both bright daylight and dark nights.
- **Mound Size & Voxel Density Threshold Tuning:** Tune the buried `ROCK_BLOB` radius/height (`~1.4–1.8 m`) and lid-clearance sample offsets against `dk_voxel`'s `0.5 m` cell grid so buried chests are completely hidden before digging, visibly peek out after 1–2 siphon pulses, and reliably unlock once their top is cleared.
- **Docs Sync:** Update `docs/design-docs/world-readability.md` (§1.1, §5.2), `docs/design-docs/relics.md` (§5.1), and `ENGINE_VERSIONS.md` to match the shipped chest, burial, and locator behavior.
