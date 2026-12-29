# Relic Chests, Native-Dig Burial & PEAK Chest Locator Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the glowing relic pillar/ring/crystal with imported cel-shaded low-poly treasure chests (`ChestV1/V2/V3.fbx`), redesign POI chest generation in `dk_voxel` for well-spaced visible chests (`>= 14 m`) plus native SDF buried mounds unlockable by siphoning voxels, and add a visual-only *BotW*-style directional locator built in authentic PEAK Field-Guide UI with `UiJuice`.

**Architecture:** `CityTerrain` (`city_terrain.{h,cpp}`) computes deterministic `CityChestSpot` records right after `place_pedestals()`—baking diggable `ROCK_BLOB` SDF mounds directly into POI props for ~1/3 buried chests while keeping visible chests `>= 14 m` apart—and exposes them via `CityTerrainGenerator.get_chest_spots()`. GDScript imports the FBX chests through a cel-safe `ChestVisual` builder (`roughness = 0.85`), upgrades `Pickup` to a 3-state (`CLOSED`/`OPEN`/`EMPTY`) physical chest with voxel lid-clearance unlocking and dedicated layer-4 player collision, and adds a borderless contextual `ChestLocator` HUD widget driven by `UiJuice`/`UiFeedback`/`UiSpring` over `Pickups.unopened_within()`.

**Tech Stack:** Godot 4.8 (Forward Plus, GDScript), C++ GDExtension (`addons/dk_voxel`), SCons (`./tools/build.sh`), FBX/PNG low-poly chest assets.

**Spec:** [docs/superpowers/specs/2026-12-28-relic-chests-and-locator-design.md](../specs/2026-12-28-relic-chests-and-locator-design.md)

## Global Constraints

- **No tests (`AGENTS.md`):** Do NOT create, restore, or run any tests, and do NOT add a `tests/` directory. Build GDExtension with `./tools/build.sh` (never `--test`). Verify via compilation, headless Godot import/parse checks, and in-game inspection.
- **No sound:** Visual-only locator and chest interaction; zero `AudioStreamPlayer` nodes or procedural chimes.
- **Cel pipeline safety (`game/look/cel/leaf_seed.glsl`):** `city_world.tscn` sets `CelEffect.thickness = 0.0` (cel bands only, no ink outlines). Every opaque chest `StandardMaterial3D` MUST set `roughness = 0.85` (strictly `< 0.91` so chests do not enter the leaf-scallop mask), `metallic = 0.0`, `specular_mode = SPECULAR_DISABLED`.
- **Collision layer isolation:** Layer `1` (bit `1`) is terrain/fragments; layer `2` (bit `2`) is player; layer `3` (bit `4`) is terrain debris; **layer `4` (bit `8`)** is reserved for uncovered/opened chest solid bodies (`Player.collision_mask = 9`, `StaticBody3D.collision_layer = 8`, `collision_mask = 0`) so chests never block siphon rays, sprayed shots, climbing probes, or pickup slide casts.
- **Streaming boundary (`Loot.NEAR = 40.0 m`):** Keep live `Pickup` spawning gated at `40 m` + `is_area_ready()`. Distant visible-chest proxies (`110 m`, `20 m` fade margin, zero proxies for buried chests) and `ChestLocator` (`65 m`) read from `Pickups.plan`.
- **PEAK UI rules (`game/ui/system/ui_theme.gd`):** Scene-authored in `hud.tscn`, zero autoloads, zero external addons, strictly flat `UiTheme` tokens (`CREAM #dedbc2`, `TEAL #1a444d`, `LIME #59c700`, `LIME_ACCENT #bded1c`, `GOLD #ffbd14`, `ORANGE #ff5400`), soft downward drop shadows, zero borders/dark rings/neon/gradients.
- **Legacy compatibility:** Preserve `CityTerrain::spawn_points("starter_relic")`, `spawn_points("crate_low"|"crate_mid"|"crate_high")`, `Start.aim_target` on the Starter Pier (`Bloody Burn` visible), 4 guaranteed `Intake` relics (`>= 2` below `45 m`, `1` on anchor Sunken Island), and instant reusable `RelicPedestal` in White Room.

## Review Focus

1. **Buried mound coverage vs. lid-clearance unlock on the `0.5 m` voxel grid:** A mound too shallow lets the chest clip out unburied, while clearance probes placed too low intersect the floor and permanently lock the chest even after clearing the top. Check both initial `_covered == true` and reliable unlock after 1–2 siphon pulses over the mound.
2. **Imported FBX scale, ground offset, and `_Top` hinge pivot:** FBX assets frequently import at `100×` or `0.01×` scale or with `_Top`'s origin at the box center instead of the back hinge edge. Measure imported AABBs/origins on load and normalize bottom to `y = 0` (`~1.0 m` wide) and wrap `_Top` in a rear-edge hinge `Node3D` if needed so lid rotation opens cleanly backward (`~110°`).
3. **Proxy lifecycle & zero buried proxy leaks:** Buried chests must never instantiate a distant proxy, and `Pickups._spawn()` + flood drowning cleanup must always free the matching visible proxy so live and proxy chests never double-render.
4. **Chest solid collider isolation & buried disablement:** Chest `StaticBody3D` must live strictly on layer `4` (bit `8`) and keep its `CollisionShape3D.disabled = true` while `_covered == true`, preventing invisible snagging on buried mounds or blocked siphon/climb rays.
5. **Locator edge cases (multi-chest masking, vertical climbing, opened/drowned filtering):** `ChestLocator` must score *all* candidates from `unopened_within(origin, 65.0)` in 3D (guarding zero-length `to_dir`), immediately stop tracking chests upon `mark_opened(plan_idx)` (including skipped Chaotic chests), and filter out drowned chests (`flood.level > at.y + 1.5`).

---

### File Map

| File | Action | Responsibility |
|---|---|---|
| `addons/dk_voxel/src/terrain/city_terrain.h` | Modify | Declare `CityChestSpot`, `CityTerrain::chest_spots`, and `place_chests()`. |
| `addons/dk_voxel/src/terrain/city_terrain.cpp` | Modify | Implement `place_chests()` (spaced visible + SDF buried mounds), update `place_pedestals()` apex spacing, derive `spawn_points("crate_*")` from `chest_spots`. |
| `addons/dk_voxel/src/terrain/terrain_resources.h` | Modify | Declare `Array CityTerrainGenerator::get_chest_spots() const`. |
| `addons/dk_voxel/src/terrain/terrain_resources.cpp` | Modify | Implement and bind `get_chest_spots()`. |
| `ENGINE_VERSIONS.md` | Modify | Document `city_terrain` chest-spot / buried-mound additions. |
| `game/world/chest/{ChestV1,V2,V3}.fbx`, `PolyPack_Main1.png`, `LICENSE` | Create | Imported low-poly chest assets copied from `/home/jeremy/Pictures/slops/low poly chest`. |
| `game/world/chest_visual.gd` | Create | `ChestVisual`: normalizes FBX scale/pivot/hinge, applies cel-safe `roughness = 0.85` tier materials, creates popped relic emblem and distant static proxy meshes. |
| `game/world/pickup.gd` | Modify | 3-state (`CLOSED`/`OPEN`/`EMPTY`) chest pickup with `ChestVisual`, voxel lid-clearance check, layer-4 solid collider, spring lid flip, two-step `interact(player)`. |
| `game/world/pickups.gd` | Modify | Deal `1` chest per spot from `get_chest_spots()`, visible-only `110 m` chest proxies, `_opened` tracking, `mark_opened(idx)`, `unopened_within(from, max_range)`. |
| `game/player/player.gd` | Modify | Update `PICKUP_REACH = 2.2` and `interact()` to filter `p.can_interact()` and call `p.interact(self)`. |
| `game/player/player.tscn` | Modify | Set `collision_mask = 9` (`1 | 8`) so player collides with uncovered chest bodies on layer `4`. |
| `game/debug/relic_pedestal.gd` | Modify | Keep White Room pedestal starting in `OPEN` state and infinitely reusable on `interact(player)`. |
| `game/ui/system/profiles/locator_ping.tres` | Create | `UiFeedbackProfile` for chest locator beat bounce/tilt. |
| `game/ui/system/ui_feedback.gd` | Modify | Register `&"locator_ping"` in `KINDS`. |
| `game/ui/chest_locator.gd` | Create | `ChestLocator`: 3D multi-candidate BotW sensing, PEAK borderless cream glyph + 1–3 signal arcs, `UiSpring` show/hide + `UiFeedback` beat kicks (visual only). |
| `game/ui/chest_locator.tscn` | Create | Scene-authored bottom-right `ChestLocator` control (`68×64`, `mouse_filter = IGNORE`). |
| `game/ui/hud.tscn` | Modify | Instantiate `ChestLocator` anchored bottom-right (`-28, -28`). |
| `game/ui/hud.gd` | Modify | Bind `@onready var _locator: ChestLocator = $ChestLocator` and step it each frame with `player`. |
| `docs/design-docs/world-readability.md` | Modify | Sync §1.1 (contextual locator) and §5.2 (physical chests, burial, `110 m` visible proxies). |
| `docs/design-docs/relics.md` | Modify | Sync §5.1 (`1` chest per spot, `>= 14 m` visible spacing, ~2/3 visible / ~1/3 buried mix). |

---

### Task 1: C++ Chest Spot Generation, Native SDF Burial & GDExtension Binding

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:45-107`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:2245-2265`, `2903-3180`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.h:60-82`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.cpp:75-155`
- Modify: `ENGINE_VERSIONS.md`

**Interfaces:**
- Consumes: `CityTerrain::pois`, `CityPOI::pedestal_tops`, `CityProp::ROCK_BLOB`, `finalize_prop_bounds(CityProp &)`.
- Produces:
  - C++ struct `dkv::CityChestSpot { Vec3 pos; uint8_t tier; bool buried; float yaw; float tilt_x; float tilt_z; int poi_index; }` (`tier`: `0=starter`, `1=crate_low`, `2=crate_mid`, `3=crate_high`)
  - `std::vector<CityChestSpot> CityTerrain::chest_spots`
  - GDScript method `CityTerrainGenerator.get_chest_spots() -> Array` returning `Array[Dictionary]` where each entry has `{"at": Vector3, "tier": StringName, "buried": bool, "yaw": float, "tilt": Vector2, "poi_index": int}` (`tier` in `&"starter_relic"`, `&"crate_low"`, `&"crate_mid"`, `&"crate_high"`)
  - Backward-compatible `CityTerrain::spawn_points("crate_low"|"crate_mid"|"crate_high"|"crate"|"starter_relic")`

- [ ] **Step 1: Declare `CityChestSpot`, `chest_spots`, and `place_chests()` in `city_terrain.h`**

Add `struct CityChestSpot` above `CityTerrain`, add `std::vector<CityChestSpot> chest_spots;` as a public member of `CityTerrain`, and declare `void place_chests();` right after `void place_pedestals();`.

- [ ] **Step 2: Update `place_pedestals()` and implement `place_chests()` in `city_terrain.cpp`**

In `CityTerrain::CityTerrain(uint32_t p_seed)`, call `place_chests();` immediately after `place_pedestals();` and **before** the `feature_ceiling` loop so every appended buried mound expands `poi.bmin`/`poi.bmax` and is included in `feature_ceiling` and far SDF LODs.

In `place_pedestals()`, reject candidate pedestal `(px, pz)` positions within `10.0f` m horizontally of the POI center on wide POIs (`SHIP`, `WALL`, `ISLAND`, `RUIN_CLUSTER`) when `t < 64` (falling back to any valid spot if needed) so pedestals stay clear of the apex spot and satisfy `VISIBLE_MIN_SPACING`.

Implement `void CityTerrain::place_chests()` with these exact spec rules:
- Constants: `VISIBLE_MIN_SPACING = 14.0f`, `BURIED_MIN_SPACING = 5.0f`.
- First push the Starter Pier entry: `{starter_relic_point, 0, false, starter_pier_yaw, 0.0f, 0.0f, -1}`. Note: `starter_relic_point.y` is currently `4.0f` (1 m above the `y = 3.0f` plinth top); keep `starter_relic_point` as-is for `spawn_points("starter_relic")`, and set the starter `CityChestSpot.pos` to resting surface height `Vec3(starter_relic_point.x, 3.0f, starter_relic_point.z)` so the chest sits flush on the plinth!
- Maintain a global `visible_positions` list to enforce `dist >= VISIBLE_MIN_SPACING` between **any** two visible chests (and check `dist >= BURIED_MIN_SPACING` against all existing `chest_spots` for buried spots).
- For each POI `i` in `pois`:
  - Determine `(tier, total, target_visible, target_buried)`:
    - `ISLAND` / `RUIN_CLUSTER` (`tier = 1`, `total = 2`): deterministic hash `(hash3(i, 911, (int)poi.id, seed) % 3 == 0)` → `(1 visible, 1 buried)` for ~1/3 of POIs, else `(2 visible, 0 buried)`.
    - `SHIP` / `WALL` (`tier = 2`, `total = 3`): `(2 visible, 1 buried)`.
    - `FLOATING_ISLAND` (`tier = 3`, `total = 3`): `(2 visible, 1 buried)`.
    - `SPIRE` (`tier = 3`, `total = 4`): `(3 visible, 1 buried)`.
  - **Visible placement pass (surface `py` where `is_sol(px, py, pz)` and air at `py + 0.6` and `py + 1.4`):**
    1. Highest apex surface in POI upper band (same band rules as existing `place_apex_on_poi`, keeping `>= 4.0 m` from Ship center boiler).
    2. Each `pedestal_top` (converted from standing `top + 1.0f` to surface `top` = `pedestal_top.y - 1.0f`) if `>= VISIBLE_MIN_SPACING` from all `visible_positions`.
    3. Grid/hashed candidate scan across the POI footprint to fill remaining `target_visible`, rejecting any candidate within `VISIBLE_MIN_SPACING` of `visible_positions` (or `< 4.0 m` from Ship center).
    4. For non-pedestal visible spots (~25% via deterministic hash), apply a subtle half-settled pose: `pos.y -= 0.14f`, `tilt_x/z` in `[-0.12f, 0.12f]`. Compute natural `yaw` facing outward from POI center (or deterministic hash on pedestals/flats).
    5. **Automatic burial fallback:** Add any unplaced visible slots (`target_visible - placed_visible`) to `target_buried` so full POI quota is preserved with zero crowded visible pairs.
  - **Buried placement pass (`target_buried`):**
    - Scan candidate walkable surfaces `(px, py, pz)` on the POI with `>= BURIED_MIN_SPACING` from all existing `chest_spots`, `>= 4.5 m` from Ship center, and solid ground at `(px ± 1.5f, py - 0.6f, pz)` / `(px, py - 0.6f, pz ± 1.5f)` so the mound does not hang off a sheer cliff.
    - Choose POI-matched diggable mound material (anchor Sunken Island — closest `ISLAND` to `(0,0,0)` — always uses H1 `CITY_SAND` or `CITY_RUBBLE`):
      - `ISLAND`: `CITY_SAND` or `CITY_RUBBLE` (H1)
      - `RUIN_CLUSTER`: `CITY_RUBBLE` (70% H1) or `CITY_TIMBER` (30% H2)
      - `SHIP`: `CITY_RUBBLE` (H1) or `CITY_TIMBER` (H2)
      - `WALL`: `CITY_SNOW` (H1) or `CITY_ICE` (H2)
      - `FLOATING_ISLAND`: `CITY_SNOW` (H1) or `CITY_RUBBLE` (H1)
      - `SPIRE`: `CITY_RUBBLE` (H1) or `CITY_ICE` (H2)
    - Append `CityProp` mound directly onto `poi.props`: `shape = CityProp::ROCK_BLOB`, `pos = Vec3(px, py + 0.35f, pz)`, `half_extents = Vec3(1.55f, 0.95f, 1.55f)`, `noise_amp = 0.22f`, `blend_k = 0.35f`, `material = mound_mat`, call `finalize_prop_bounds(mound)`, and expand `poi.bmin`/`poi.bmax` to enclose `mound.bmin`/`mound.bmax`.
    - Push buried `CityChestSpot` with `pos = Vec3(px, py - 0.15f, pz)`, `buried = true`, deterministic `yaw`, `tilt_x/z` in `[-0.10f, 0.10f]`.

- [ ] **Step 3: Derive `spawn_points("crate_*")` from `chest_spots` in `city_terrain.cpp`**

In `CityTerrain::spawn_points(const std::string &kind)`:
- For `"crate_low"`, `"crate_mid"`, `"crate_high"`, and `"crate"`, emit matching positions from `chest_spots` (at `spot.pos + Vec3(0, 1.0f, 0)` for visible spots so legacy callers expecting standing height `+1.0` stay consistent, keeping `"starter_relic"` returning `{starter_relic_point}`).
- Keep `drum`, `tank`, `slab`, `backpack`, `player`, `core` branches unchanged.

- [ ] **Step 4: Bind `CityTerrainGenerator::get_chest_spots()` in `terrain_resources.{h,cpp}`**

Declare `Array get_chest_spots() const;` in `terrain_resources.h`, implement it in `terrain_resources.cpp` mapping `tier` (`0 -> &"starter_relic"`, `1 -> &"crate_low"`, `2 -> &"crate_mid"`, `3 -> &"crate_high"`) and `Vector2(spot.tilt_x, spot.tilt_z)`, and register `ClassDB::bind_method(D_METHOD("get_chest_spots"), &CityTerrainGenerator::get_chest_spots);`.

- [ ] **Step 5: Update `ENGINE_VERSIONS.md` and compile `dk_voxel` (no `--test`)**

Add a concise bullet under `dk_voxel:` in `ENGINE_VERSIONS.md` noting `CityChestSpot`, `place_chests()` buried SDF mounds, and `CityTerrainGenerator::get_chest_spots()`.

Run: `./tools/build.sh`
Expected: Clean C++ compilation with exit code 0 and updated shared library in `addons/dk_voxel/bin/`. (Do NOT pass `--test`.)

- [ ] **Step 6: Commit Task 1**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/terrain/terrain_resources.h addons/dk_voxel/src/terrain/terrain_resources.cpp ENGINE_VERSIONS.md
git commit -m "feat(terrain): add spaced chest spots and native SDF buried mounds"
```

---

### Task 2: Import Low-Poly Chest Assets & Cel-Compatible `ChestVisual` Builder

**Files:**
- Create: `game/world/chest/ChestV1.fbx`
- Create: `game/world/chest/ChestV2.fbx`
- Create: `game/world/chest/ChestV3.fbx`
- Create: `game/world/chest/PolyPack_Main1.png`
- Create: `game/world/chest/LICENSE`
- Create: `game/world/chest_visual.gd`

**Interfaces:**
- Consumes: `Relic` (`id()`, `tier()`, `color()`).
- Produces: `class_name ChestVisual` with:
  - `static func build(relic: Relic, proxy_only := false) -> Dictionary` returning:
    `{"root": Node3D, "lid_hinge": Node3D, "lock": Node3D, "loot": Node3D, "emblem": Node3D, "glint": GPUParticles3D, "closed_angle": float, "open_angle": float}` (where `proxy_only = true` omits emblem/glint and applies `visibility_range_end = 110.0`, `visibility_range_end_margin = 20.0`, `VISIBILITY_RANGE_FADE_SELF` on all meshes).

- [ ] **Step 1: Copy chest assets into `game/world/chest/` and run Godot headless import**

Copy `ChestV1.fbx`, `ChestV2.fbx`, `ChestV3.fbx`, `PolyPack_Main1.png`, and `LICENSE` from `/home/jeremy/Pictures/slops/low poly chest` into `game/world/chest/`.

Run: `godot --headless --path . --import` (or verify Godot binary path via `which godot` / `which godot4`)
Expected: Godot generates `.import` sidecars for the FBXs and `PolyPack_Main1.png` cleanly with exit code 0.

- [ ] **Step 2: Inspect imported FBX node trees, mesh AABBs, and `_Top` pivot positions**

Run a one-shot headless Godot expression (`--headless --script` from scratch dir or `--eval`) that instantiates `ChestV1.fbx`, `ChestV2.fbx`, and `ChestV3.fbx` and prints each child's name, local position/scale, and merged `AABB` (min/max in meters) plus `_Top`'s local position relative to the body's rear-top edge. Record the exact scale factor and hinge-wrap need so `ChestVisual` normalizes every model to `~1.0 m` wide with bottom resting flush at `y = 0.0` and `_Top` hinging cleanly backward (`0° -> ~110°`).

- [ ] **Step 3: Implement `game/world/chest_visual.gd`**

Implement `class_name ChestVisual` with:
- Preloaded `CHEST_SCENES` (`ChestV1.fbx`, `ChestV2.fbx`, `ChestV3.fbx`) and `PALETTE_TEX := preload("res://game/world/chest/PolyPack_Main1.png")`.
- Tier model & palette mapping:
  - `&"bloody_burn"` (starter override): `ChestV2`, warm ember-crimson albedo tint (`Color(1.0, 0.58, 0.50)`).
  - `&"common"`: `ChestV1`, neutral warm albedo (`Color(1.0, 0.98, 0.94)`).
  - `&"uncommon"`: `ChestV2`, subtle cool-emerald tint (`Color(0.76, 1.0, 0.84)`).
  - `&"rare"`: `ChestV3`, warm gilded tint (`Color(1.0, 0.93, 0.72)`) + subtle close-range sparkle `GPUParticles3D` (`visibility_range_end = 18.0`, few tiny cream-gold motes, zero pillar).
  - `&"chaotic"`: `ChestV3`, dark obsidian-violet tint (`Color(0.54, 0.42, 0.66)`) + subtle pulsing violet-crimson emission (`Color(0.62, 0.16, 0.78)`, `emission_energy_multiplier = 0.85`) strictly on `_Lock` and interior accent (zero sky pillar).
- Cel-safe opaque `StandardMaterial3D` applied to every chest `MeshInstance3D`:
  - `albedo_texture = PALETTE_TEX`
  - `albedo_color = tier_tint`
  - `roughness = 0.85` (strictly `< 0.91` for `leaf_seed.glsl`)
  - `metallic = 0.0`
  - `specular_mode = BaseMaterial3D.SPECULAR_DISABLED`
- Normalization: compute base bounding box, scale uniformly to target width `1.0 m`, translate so `aabb.position.y == 0.0` and centered in XZ. Locate `*_Top`, `*_Lock`, `*_Loot` recursively. If `*_Top`'s origin is not at the rear-top hinge line, reparent it under a `Node3D` named `LidHinge` placed at the rear-top seam (`z = rear_edge, y = seam_y`) so rotating `LidHinge.rotation.x` opens the lid backward cleanly (`~110°`) without clipping the base.
- When `not proxy_only`: hide `_Loot` initially, build a compact opaque cel-shaded faceted relic emblem (`SphereMesh`, `radial_segments = 6`, `rings = 3`, `radius = 0.16`, `height = 0.32`, `roughness = 0.85`, tier color albedo + gentle `0.45` emission so it reads at night) starting hidden at `y = 0.45` inside the box.
- When `proxy_only`: hide `_Loot`, omit emblem/glint, apply `visibility_range_end = 110.0`, `visibility_range_end_margin = 20.0`, `VISIBILITY_RANGE_FADE_SELF` on every `MeshInstance3D`.

- [ ] **Step 4: Verify `ChestVisual` loads and parses cleanly in Godot headless**

Run: `godot --headless --path . --quit`
Expected: Exit code 0 with zero script parse errors or missing resource errors.

- [ ] **Step 5: Commit Task 2**

```bash
git add game/world/chest/ game/world/chest_visual.gd
git commit -m "feat(world): import low-poly chest models and cel-safe ChestVisual builder"
```

---

### Task 3: Physical Chest `Pickup`, Native Dig Unlock, Two-Step Interaction & Spaced `Pickups`

**Files:**
- Modify: `game/world/pickup.gd`
- Modify: `game/world/pickups.gd`
- Modify: `game/player/player.gd:36-38`, `385-401`
- Modify: `game/player/player.tscn`
- Modify: `game/debug/relic_pedestal.gd`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_chest_spots()`, `ChestVisual.build()`.
- Produces:
  - `Pickup`: `enum State { CLOSED, OPEN, EMPTY }`, `var state: State`, `var buried: bool`, `var plan_idx: int`, `var chest_yaw: float`, `var chest_tilt: Vector2`, `var city: CityWorld`, `func can_interact() -> bool`, `func interact(p: Player) -> void`, `func is_covered() -> bool`.
  - `Pickups`: `func mark_opened(idx: int) -> void`, `func unopened_within(from: Vector3, max_range: float) -> Array[Dictionary]` returning `[{"idx": int, "at": Vector3, "buried": bool, "dist": float}]`.

- [ ] **Step 1: Upgrade `game/world/pickup.gd` to a 3-state physical chest**

Replace `Pickup.make_visual` (removing the old `Core` diamond, `PlinthRing` torus, and 9 m `Wisp` cylinder completely) and wire `ChestVisual.build(relic, false)`:
- Apply `chest_yaw` (`rotation.y = chest_yaw`) and `chest_tilt` (`rotation.x = chest_tilt.x; rotation.z = chest_tilt.y`) on `_visual_root` (or `self`).
- Add a child `StaticBody3D` named `SolidBody` with `collision_layer = 8` (layer 4), `collision_mask = 0`, and a `CollisionShape3D` (`BoxShape3D(Vector3(0.95, 0.70, 0.65))` centered at `Vector3(0, 0.35, 0)`).
- **Voxel Lid-Clearance Check (`_update_covered()`):**
  - If `buried` and `state == CLOSED` and `city != null and city.world != null`:
    - Sample 5 points in local chest lid space transformed to world: `(0, 0.55, 0)`, `(±0.42, 0.45, 0)`, `(0, 0.45, ±0.42)` plus `(0, 0.90, 0)` directly above lid center.
    - Check `city.world.get_density(pt) >= 0.5`.
    - `_covered = (top_center_solid or upper_solid_count >= 2)`.
  - Else `_covered = false`.
  - Sync `_solid_shape.disabled = _covered`.
  - Run `_update_covered()` in `_ready()` and every `0.15 s` in `_physics_process()` while `state == CLOSED and buried`.
- **Gravity & Magnet Gating:**
  - While `_covered == true`: zero out `pull`, keep `_velocity = Vector3.ZERO`, skip `_supported()` gravity and slide movement so buried chests stay anchored inside voxels and never clip out.
  - Once uncovered (`_covered == false`): existing gravity (`_supported()` raycast on layer `1`) and magnetic pull (`pull`) run normally (so undermining pedestals drops chests and `Magnet`/`MagneticBoreRelic` yanks uncovered chests).
  - Once `state == EMPTY` and resting (`_supported()` and `_velocity == Vector3.ZERO` and `pull == Vector3.ZERO`): skip unnecessary movement work.
- **Two-Step `can_interact()` / `interact(p: Player)`:**
  - `can_interact() -> bool`: returns `state == OPEN or (state == CLOSED and not _covered)`.
  - `interact(p: Player) -> void`:
    - If `state == CLOSED and not _covered`: transition to `OPEN`, start spring lid animation (`_lid_target = _open_angle`, bouncy spring with stiffness `260`, damping `16`), hide `_Lock`, show `_Loot` (if present) and pop `_emblem` from `y = 0.45` to `y = 1.15`, and call `city.pickups.mark_opened(plan_idx)` if `city != null and city.pickups != null and plan_idx >= 0`.
    - Else if `state == OPEN`: call `take(p)` — `p.sprayer.relics.add(value)`, hide `_emblem` and `_label`, remove from group `&"pickup"`, transition to `EMPTY` (leaving the open chest permanently in the world).
- **Contextual Look-At Label (`_update_label()`):**
  - Aim cone toward chest center `global_position + Vector3.UP * 0.75` (`LOOK_RANGE = 6.0`, `LOOK_ANGLE = deg_to_rad(18.0)`, `PROMPT_RANGE = 2.6`).
  - If `state == CLOSED`: hidden if `_covered` or `distance > PROMPT_RANGE`; within `PROMPT_RANGE` and uncovered, show `"[E] Open"` in `UiTheme.CREAM` (`LABEL_HEIGHT = 1.35`).
  - If `state == OPEN`: within `LOOK_RANGE`, show `"%s\n%s"` (`_title`, `_blurb`) in tier color (appending `"  [E]"` within `PROMPT_RANGE`), positioned above the popped emblem (`LABEL_HEIGHT = 1.95`).
  - If `state == EMPTY`: always hidden.

- [ ] **Step 2: Update `game/world/pickups.gd` for 1-per-spot dealing, visible-only proxies, and `unopened_within()`**

Update `Pickups`:
- Remove `PER_SPOT` multi-relic clusters and `SPOT_OFFSET = 0.9`.
- Update `deal(g: CityTerrainGenerator) -> Array[Dictionary]` to read `g.get_chest_spots()`:
  - `starter_relic` entry always receives `value = &"bloody_burn"`.
  - Every other entry carries `at`, `tier` (`crate_low`/`crate_mid`/`crate_high`), `buried`, `yaw`, `tilt`, `poi_index`.
  - Preserve 4 guaranteed `Intake` relics (`GUARANTEED_COUNT = 4`, `>= 2` below `GUARANTEE_CEILING = 45.0`, `1` on the anchor Sunken Island preferring a `buried == false` spot first!).
  - Roll remaining relics via existing `roll_tier(spot.tier, rng)` + `_roll_relic(by_tier, rolled_tier, rng)`.
  - Return entries `{"what": &"relic", "value": id, "at": at, "buried": buried, "yaw": yaw, "tilt": tilt}`.
- In `lay()`:
  - Clear `_opened`, `_live` (`idx -> Pickup`), and `_proxies`.
  - Only create a distant proxy via `ChestVisual.build(relic, true).root` when `not bool(e.buried)`! Position at `e.at`, apply `e.yaw` and `e.tilt`, and store in `_proxies[i]`. Buried spots get **zero** distant proxy.
- In `_spawn(e)`:
  - Free any proxy for `idx`, instantiate `Pickup`, set `what`, `value`, `position = e.at`, `buried = bool(e.buried)`, `plan_idx = idx`, `chest_yaw = float(e.yaw)`, `chest_tilt = e.tilt`, `city = city`, store `_live[idx] = p`, and add child.
- Implement `func mark_opened(idx: int) -> void` (`_opened[idx] = true`) and `func unopened_within(from: Vector3, max_range: float) -> Array[Dictionary]`:
  - Iterate `plan`, skip if `_opened.has(idx)`, resolve live position (`_live[idx].global_position` if valid else `e.at`), skip if drowned (`city != null and city.flood != null and city.flood.level > pos.y + 1.5`), check `dist <= max_range`, and append `{"idx": idx, "at": pos, "buried": bool(e.buried), "dist": dist}`.

- [ ] **Step 3: Update `Player.interact()`, `player.tscn` collision mask, and `RelicPedestal`**

- In `game/player/player.gd`: bump `PICKUP_REACH := 2.2`, and in `interact()` check `p.can_interact()` before selecting `best` and call `best.interact(self)`.
- In `game/player/player.tscn`: set `collision_mask = 9` on the root `Player` `CharacterBody3D` (`layer 1 | layer 4`).
- In `game/debug/relic_pedestal.gd`: set `buried = false`, start directly in `State.OPEN` (snap lid to `_open_angle`, hide `_Lock`, show `_emblem` at `y = 1.15`, disable `SolidBody` collider if sitting atop white-room cylinder plinth or size cleanly), and override `interact(p: Player)` to call `p.sprayer.relics.add(value)` while staying `OPEN` and in `&"pickup"`.

- [ ] **Step 4: Verify headless load of `main.tscn` and `white_room.tscn`**

Run: `godot --headless --path . --quit`
Expected: Exit code 0 with zero GDScript errors.

- [ ] **Step 5: Commit Task 3**

```bash
git add game/world/pickup.gd game/world/pickups.gd game/player/player.gd game/player/player.tscn game/debug/relic_pedestal.gd
git commit -m "feat(relics): physical two-step chests, native voxel dig unlock and spaced dealing"
```

---

### Task 4: Contextual PEAK `ChestLocator` Widget (`UiJuice` / `UiFeedback` / `UiSpring`, Visual Only)

**Files:**
- Create: `game/ui/system/profiles/locator_ping.tres`
- Modify: `game/ui/system/ui_feedback.gd:6-8`
- Create: `game/ui/chest_locator.gd`
- Create: `game/ui/chest_locator.tscn`
- Modify: `game/ui/hud.tscn`
- Modify: `game/ui/hud.gd`

**Interfaces:**
- Consumes: `Pickups.unopened_within(from: Vector3, max_range: float) -> Array[Dictionary]`, `UiTheme` tokens, `UiSpring`, `UiJuice`, `UiFeedback`, `UiTransitions`.
- Produces:
  - `UiFeedback.KINDS` includes `&"locator_ping"`
  - `class_name ChestLocator` with `func step(dt: float, player: Player) -> void` (strictly visual, zero audio)

- [ ] **Step 1: Add `locator_ping.tres` and register `&"locator_ping"` in `ui_feedback.gd`**

Create `game/ui/system/profiles/locator_ping.tres` (matching `siphon.tres` format):
- `scale_kick = 0.14`
- `rotation_kick_deg = 4.0`
- `flash_color = Color(1, 1, 1, 0)`
- `flash_duration = 0.0`

Add `&"locator_ping"` to `UiFeedback.KINDS` in `game/ui/system/ui_feedback.gd`.

- [ ] **Step 2: Implement `game/ui/chest_locator.gd` (3D multi-candidate BotW sensing + PEAK Option 3 drawing + `UiJuice`)**

Implement `class_name ChestLocator extends Control` with **no audio**:
- Constants: `DETECT_RANGE := 65.0`, `PINPOINT_RANGE := 8.0`, `MOVE_SPEED_MIN := 0.6`, `ALIGN_THRESHOLD := 0.25`, `MIN_PERIOD := 0.38`, `MAX_PERIOD := 1.15`, `PINPOINT_PERIOD := 0.28`.
- State: `_show_spring := UiSpring.new(0.0)` (`stiffness = 420.0`, `damping = 28.0`), `_active := false`, `_pinpoint := false`, `_strength := 0.0`, `_arcs := 0`, `_beat_cd := 0.0`, `_beat_phase := 0.0`.
- `_ready()`: `mouse_filter = MOUSE_FILTER_IGNORE`, `custom_minimum_size = Vector2(68, 64)`, `UiJuice.attach(self)`, `visible = false`.
- `step(dt: float, player: Player) -> void`:
  - If `player == null or not player.active or player.state == Player.DEAD or player.city == null or player.city.pickups == null`: set `_active = false`.
  - Else query `var origin := player.global_position + Vector3.UP * Player.CHEST` and `var candidates := player.city.pickups.unopened_within(origin, DETECT_RANGE)`.
  - Compute 3D heading: `player.velocity.normalized()` when `player.velocity.length() > MOVE_SPEED_MIN` (covering walking, sprinting, swimming, and vertical `Player.CLIMB`), else `-player.camera.global_basis.z.normalized()` when `player.camera != null` else `-player.global_basis.z.normalized()`.
  - Score every candidate:
    - Any candidate with `dist <= PINPOINT_RANGE` sets `pinpoint = true`, `best_strength = 1.0`.
    - Otherwise compute `to_dir = (at - origin)` (guard `length_squared() > 1e-6`), `align = heading.dot(to_dir.normalized())`; if `align >= ALIGN_THRESHOLD`, `s = clampf(((align - ALIGN_THRESHOLD) / (1.0 - ALIGN_THRESHOLD)) * 0.65 + (1.0 - dist / DETECT_RANGE) * 0.35, 0.0, 1.0)`, keep max `best_strength`.
  - Update `_active`, `_pinpoint`, `_strength`, `_arcs` (`3` if pinpoint or `>= 0.72`, `2` if `>= 0.35`, `1` if `> 0.0`).
  - Drive `_show_spring.rest = 1.0 if _active else 0.0` (step spring or snap when `not UiTransitions.is_enabled(self)`). Apply show/hide cleanly via `modulate.a = clampf(_show_spring.value, 0.0, 1.0)`, `visible = _show_spring.value > 0.01`, and a subtle `0.65..1.0` glyph draw-scale inside `_draw()`, keeping `UiJuice` in full control of `control.scale` (squash-and-stretch) and `control.rotation` so the two never fight! (When transitioning from inactive → active, immediately trigger an initial beat!)
  - Advance beat timer while `_active`: `period = PINPOINT_PERIOD if _pinpoint else lerpf(MAX_PERIOD, MIN_PERIOD, _strength)`. When `_beat_cd <= 0.0`, reset `_beat_cd = period`, `_beat_phase = 1.0`, and fire `UiFeedback.play(&"locator_ping", self, {"scale_kick": lerpf(0.08, 0.18, _strength), "rotation_kick_deg": lerpf(2.0, 5.5, _strength)})`. Decay `_beat_phase = maxf(_beat_phase - dt * 3.2, 0.0)`.
  - Call `queue_redraw()` whenever `visible`.
- `_draw()` — strict PEAK Option 3 Borderless Cream Glyph (zero dark rings, zero borders, zero gradients):
  - Soft downward offset shadow `Color(0, 0, 0, 0.35)` at `(0, 2.0)` behind both chest glyph and signal arcs.
  - Lower half (`center_x = size.x * 0.5`): flat chunky rounded lid (`Rect2` drawn via `StyleBoxFlat` or rounded polygon) + flat base in `UiTheme.GOLD` (`_pinpoint`) or `UiTheme.CREAM` (sensing), with a centered `UiTheme.TEAL` latch cutout.
  - Upper half: draw `1.._arcs` chunky upward curved signal arcs (`draw_arc` spanning `-PI * 0.78` to `-PI * 0.22`, width `5.0`, antialiased, concentric radii `14`, `22`, `30` px above the chest top, nudged slightly outward by `_beat_phase * 2.5`). Colors:
    - Sensing: arc 1 `UiTheme.CREAM`, arc 2 `UiTheme.LIME`, arc 3 `UiTheme.LIME_ACCENT`.
    - Pinpoint: arcs 1–2 `UiTheme.GOLD`, arc 3 `UiTheme.ORANGE`.

- [ ] **Step 3: Author `game/ui/chest_locator.tscn` and wire into `hud.tscn` and `hud.gd`**

- Create `game/ui/chest_locator.tscn` (`Control` root with `chest_locator.gd`, `custom_minimum_size = Vector2(68, 64)`, `mouse_filter = 2`).
- In `game/ui/hud.tscn`, add `ChestLocator` anchored bottom-right (`anchors_preset = 3`, `anchor_left = 1.0`, `anchor_top = 1.0`, `anchor_right = 1.0`, `anchor_bottom = 1.0`, `offset_left = -96.0`, `offset_top = -92.0`, `offset_right = -28.0`, `offset_bottom = -28.0`).
- In `game/ui/hud.gd`, bind `@onready var _locator: ChestLocator = $ChestLocator` and call `_locator.step(dt, player)` inside `_process(dt)`.

- [ ] **Step 4: Verify headless load of `hud.tscn` and `main.tscn`**

Run: `godot --headless --path . --quit`
Expected: Exit code 0 with zero GDScript errors.

- [ ] **Step 5: Commit Task 4**

```bash
git add game/ui/system/profiles/locator_ping.tres game/ui/system/ui_feedback.gd game/ui/chest_locator.gd game/ui/chest_locator.tscn game/ui/hud.tscn game/ui/hud.gd
git commit -m "feat(ui): add contextual PEAK ChestLocator driven by UiJuice"
```

---

### Task 5: Sync Design Docs & End-to-End Verification

**Files:**
- Modify: `docs/design-docs/world-readability.md` (§1.1, §5.2)
- Modify: `docs/design-docs/relics.md` (§5.1)

**Interfaces:**
- Consumes: Final behavior implemented in Tasks 1–4.
- Produces: Up-to-date design docs matching shipped code.

- [ ] **Step 1: Update `docs/design-docs/world-readability.md` (§1.1 & §5.2)**

- In §1.1 Minimal HUD table, add a row for **Chest Locator** (bottom-right, contextual borderless PEAK cream chest glyph + 1–3 chunky signal arcs, completely hidden when quiet, `UiJuice` bounce on BotW-style directional pings within `65 m` and warm gold pinpoint within `8 m`, visual only).
- In §5.2 Relic World Pickups, replace the hovering crystal / plinth ring / 9 m wisp description with the physical low-poly chests (`ChestV1/V2/V3` cel-shaded opaque models, tier palette distinction, `110 m` visible-only proxies, zero proxies for buried chests, native voxel-carving lid unlock, and two-step `[E] Open` → floating relic inspect → `[E]` claim).

- [ ] **Step 2: Update `docs/design-docs/relics.md` (§5.1)**

- Update §5.1 Spot Density to state `1` chest per spot (replacing `0.9 m` multi-relic clusters), minimum `14 m` spacing between any two visible chests, ~2/3 visible / ~1/3 SDF-buried mix with POI-matched diggable mounds, and the same per-POI quotas and 4 guaranteed `Intake` relics.

- [ ] **Step 3: Final build & headless verification**

Run: `./tools/build.sh && godot --headless --path . --quit`
Expected: Clean C++ build + exit code 0 from Godot with zero parse/import errors, and `git status` shows no untracked scratch files or `tests/` directory.

- [ ] **Step 4: Commit Task 5**

```bash
git add docs/design-docs/world-readability.md docs/design-docs/relics.md
git commit -m "docs: sync world-readability and relics docs with physical chests and locator"
```
