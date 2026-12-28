# Diegetic Progression Guidance, Starter Pier & Per-POI Relic Economy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give new playtesters immediate, strictly diegetic progression clarity from Dawn 1 via a Starter Pier holding `Bloody Burn`, guaranteed apex-placed relics on every POI, mid-range relic artifact/wisp readability (`160 m`), and long-range natural Freighter smoke columns (`550 m`).

**Architecture:** Make two surgical C++ updates in `addons/dk_voxel/src/terrain/city_terrain.cpp` (replace the legacy `16×16` `CITY_FOUNDATION` slab at `(0, 0, 0)` with a rotated Starter Pier SDF aimed at the closest Sunken Island, and emit true visual-apex spawn spots first on every non-skyline POI without shifting POI layout coordinates). Layer GDScript systems on top: `BloodyBurnRelic` + `Player.heal()`, two-tier startup readiness in `CityWorld` + pier-anchored wreck/camera framing in `Start`/`main.gd`, per-POI guaranteed relic dealing with lightweight `160 m` visual proxies in `Pickups`, and `550 m` non-emissive Freighter boiler smoke plumes in `Landmarks`—leaving `Loot.NEAR = 40.0 m` and `VoxelViewer.collision_distance = 40.0 m` untouched.

**Tech Stack:** Godot 4 (GDScript), C++17 GDExtension (`dk_voxel`, built via `./tools/build.sh`), headless test harness (`./tests/run.sh`).

**Spec:** [docs/superpowers/specs/2026-12-27-diegetic-progression-guidance-design.md](../specs/2026-12-27-diegetic-progression-guidance-design.md)

## Global Constraints

- Strictly diegetic guidance: zero HUD waypoints, compasses, minimaps, objective banners, or tutorial popups.
- No artificial glowing/shining VFX beacons on POIs (only natural dark non-emissive smoke columns on Freighter boilers).
- Keep `Loot.NEAR = 40.0 m`, `VoxelViewer.view_distance = 128.0 m`, and `VoxelViewer.collision_distance = 40.0 m` unchanged (M1 60 fps budget).
- Leave `CityTerrain::lay_out()` POI placement bands and `CityTerrain::skyline()` untouched (preserve existing POI coordinates across seeds; anchor Island sightline behind Starter Pier is best-effort).
- Preserve existing seed invariants: ~1/3 (`[1/4, 1/2]`) of `crate_low` and `crate_mid` spots on thin 1 m Timber/Rubble pedestals, `>= 4` guaranteed `Intake` relics (`>= 2` below `45 m`, `>= 1` on anchor Sunken Island), clear `35 m` bay around `(0, 0, 0)`.
- Only one starter relic: `Bloody Burn` (`+10 HP` every `60 s` while injured, `weight() = 0.0`, Injury only—never clears active Frost/Scorch exposure).
- Note on git cleanliness: the workspace currently has unrelated in-progress changes (`flotsam.gd`, `run_clock.gd`, `terrain_debris.gd`, etc.); stage **only** the exact files modified by each task when committing.

## Review Focus

1. **`Bloody Burn` edge states:** Must not revive a `DEAD` player, must reset its `60 s` timer while at `MAX_HEALTH` (so it never pops 1 s after a fresh hit), and must never clear `exposure.cold` or `exposure.heat`. *(Pinned in Task 1.)*
2. **Ship apex relic vs. live boiler fire:** A Ship's apex relic must not sit inside the `900°C` boiler burn radius (`>= 4.0 m` horizontal clearance from the ship's center boiler stand point). *(Pinned in Task 2.)*
3. **Proxy-to-Pickup handoff & zero-double-visual on pickup:** When chunks load at `40 m`, the distant visual proxy for that plan index must be freed as the live `Pickup` spawns so visuals never double up, and taking the `Pickup` leaves zero relic visuals at that spot. *(Pinned in Task 5.)*
4. **Drowned relics & drowned Freighter smoke:** Once the permanent flood rises past an uncollected relic proxy (`flood.level > at.y + 2.0`) or a Freighter boiler (`flood.level > at.y + Landmark.CORE`), the relic proxy must hide/free and the smoke plume must permanently extinguish (staying extinguished even if flood level is lowered in tests). *(Pinned in Tasks 5 and 6.)*
5. **Run restart / `lay()` idempotency:** Proxies and smoke plumes must be owned inside `Pickups` and `Landmarks` so freeing `CityWorld` on restart frees all of them, and calling `lay()` a second time clears prior proxies/plumes without leaking nodes. *(Pinned in Tasks 5 and 6.)*

---

## File Structure Map

| File | Responsibility |
|---|---|
| `game/relics/bloody_burn_relic.gd` *(new)* | Starter-only `Bloody Burn` relic (`+10 HP / 60 s` while injured, ember-crimson color, `weight() = 0.0`). |
| `game/relics/relics.gd` | Register `BloodyBurnRelic` in `Relics.ALL`. |
| `game/player/player.gd` | Add `heal(amount: float) -> void` for Injury-only partial healing; tag `heal_full()` clearly for Dawn. |
| `game/ui/hud.gd` | Play subtle bar pulse on partial heal (`Bloody Burn`) vs. `dawn_heal` fanfare on Dawn full reset. |
| `addons/dk_voxel/src/terrain/city_terrain.h`, `city_terrain.cpp` | Replace `16×16` foundation slab with rotated Starter Pier SDF (`[-4, 4]` stone head + timber pier arm + plinth at `10.5 m`), expose `starter_relic` spawn point and `starter_pier_yaw`, emit true visual-apex spots first per POI. |
| `addons/dk_voxel/src/terrain/terrain_resources.h`, `terrain_resources.cpp` | Bind `get_starter_pier_yaw() -> float` on `CityTerrainGenerator`. |
| `game/world/city_world.gd` | Update `foundation_aabb()` to guaranteed `[-2.8, 2.8]` stone core; add mesh-only `visible_ready_box` in `_wait_ready()`. |
| `game/world/start.gd`, `game/main.gd` | Anchor `Start.find()` `~20 m` behind Starter Pier opposite `starter_relic`; add `Start.aim_target()`; set `visible_ready_box` across Starter Pier and orient camera on frame 1. |
| `game/world/pickup.gd`, `game/world/pickups.gd` | Shared `Pickup.make_visual()` (hovering core + plinth ring + `0.24→0.06 m × 9 m` wisp, `160 m` fade range); per-POI guaranteed relic quotas + `Bloody Burn` on Starter Pier + anchor-Island `Intake`; `160 m` visual proxies decoupled from `40 m` collision spawn + flood cleanup. |
| `game/world/landmarks.gd` | `550 m` non-emissive dark Freighter boiler smoke plumes spawned on `lay()` decoupled from `40 m`, permanently extinguished on flood submersion. |
| `tests/*`, `addons/dk_voxel/src/selftest.cpp` | Unit/integration coverage for every task + fixture alignment for the replaced central foundation. |
| `docs/design-docs/*.md` | Sync GDD subsystem docs (`balancing-and-pacing`, `relics`, `archipelago-and-pois`, `world-readability`). |

---

### Task 1: `Bloody Burn` Starter Relic, `Player.heal()` & HUD Heal Pulse

**Files:**
- Create: `game/relics/bloody_burn_relic.gd`
- Modify: `game/relics/relics.gd:10-50`
- Modify: `game/player/player.gd:170-190`
- Modify: `game/ui/hud.gd:215-245`
- Test: `tests/test_relics.gd`, `tests/test_hud.gd`

**Interfaces:**
- Consumes: `Relic` base hooks (`on_tick(dt)`), `Player.health`, `Player.MAX_HEALTH`, `Player.health_changed`, `Player.exposure`.
- Produces:
  - `BloodyBurnRelic` (`class_name BloodyBurnRelic`, `id() == &"bloody_burn"`, `weight() == 0.0`, `color() == Color(0.95, 0.32, 0.22)`) registered in `Relics.ALL`.
  - `Player.heal(amount: float) -> void` (heals Injury only, clamps to `MAX_HEALTH`, emits `health_changed` if changed).
  - `Player.dawn_healed` signal (or `health_changed` + `heal_full()` distinction) so `hud.gd` separates Dawn full-reset audio from `Bloody Burn`'s subtle pulse.

- [ ] **Step 1: Write failing tests for `Bloody Burn`, `Player.heal()`, and HUD partial heal**

Add a `print("bloody burn")` section in `tests/test_relics.gd` asserting:
```gdscript
var bb := Relics.make(&"bloody_burn")
check(bb != null and bb.title() == "Bloody Burn" and bb.blurb() == "Restores 10 HP every minute.", "bloody_burn metadata")
check(is_zero_approx(bb.weight()), "bloody_burn never rolls at random (weight 0)")
check(bb.color().is_equal_approx(Color(0.95, 0.32, 0.22)), "bloody_burn uses ember-crimson color")
p.sprayer.relics.add(&"bloody_burn")
# Review Focus 1a: timer stays reset while at full HP (must not bank a heal before injury)
p.sprayer.relics.emit(&"on_tick", [59.0])
p.hurt(35.0)
p.sprayer.relics.emit(&"on_tick", [5.0])
check(is_equal_approx(p.health, 65.0), "bloody_burn does not bank time at full HP")
# Review Focus 1b: heals 10 HP after 60 s injured, without clearing exposure
p.exposure.cold = 0.4
p.sprayer.relics.emit(&"on_tick", [55.0])
check(is_equal_approx(p.health, 75.0), "bloody_burn restores 10 HP at 60 s")
check(is_equal_approx(p.exposure.cold, 0.4), "bloody_burn leaves active cold exposure intact")
# Stacking scales linearly (2 stacks -> +20 HP)
p.sprayer.relics.add(&"bloody_burn")
p.sprayer.relics.emit(&"on_tick", [60.0])
check(is_equal_approx(p.health, 95.0), "2 stacks restore 20 HP")
p.sprayer.relics.emit(&"on_tick", [60.0])
check(is_equal_approx(p.health, Player.MAX_HEALTH), "heal clamps at MAX_HEALTH")
# Review Focus 1c: never revives a dead player
p.state = Player.DEAD
p.health = 0.0
p.sprayer.relics.emit(&"on_tick", [60.0])
check(p.state == Player.DEAD and is_zero_approx(p.health), "bloody_burn never heals a dead player")
```
Add a check in `tests/test_hud.gd` asserting that `p.hurt(30.0)` followed by `p.heal(10.0)` updates `_health_bar` without crashing and `p.heal(20.0)` reaching `MAX_HEALTH` via `heal()` does not clear exposure.

- [ ] **Step 2: Run tests to verify they fail**

Run: `./tests/run.sh relics hud`
Expected: FAIL (`Relics.make(&"bloody_burn")` is `null`, `Player.heal()` does not exist).

- [ ] **Step 3: Implement `BloodyBurnRelic`, `Player.heal()`, and HUD partial-heal pulse**

- Create `game/relics/bloody_burn_relic.gd` extending `Relic`:
  - `const HEAL_AMOUNT := 10.0`, `const INTERVAL := 60.0`, `const COLOR := Color(0.95, 0.32, 0.22)`
  - `id() -> &"bloody_burn"`, `title() -> "Bloody Burn"`, `blurb() -> "Restores 10 HP every minute."`, `tier() -> &"common"`, `color() -> COLOR`, `weight() -> 0.0`
  - `var _clock := 0.0`; in `on_tick(dt: float)`: return early & reset `_clock = 0.0` if `sprayer == null`, `sprayer.player == null`, `p.state == Player.DEAD`, or `p.health >= Player.MAX_HEALTH`; otherwise advance `_clock += dt` and while `_clock >= INTERVAL`, subtract `INTERVAL` and call `p.heal(HEAL_AMOUNT * stacks)`.
- Register `preload("res://game/relics/bloody_burn_relic.gd")` in `Relics.ALL` (`game/relics/relics.gd`).
- Add `signal dawn_healed` and `func heal(amount: float) -> void` to `game/player/player.gd` (returns if `state == DEAD`, `amount <= 0.0`, or `health >= MAX_HEALTH`; clamps `health = minf(health + amount, MAX_HEALTH)`; emits `health_changed`). Emit `dawn_healed` inside `heal_full()` when waking/healing from injury or exposure.
- Update `game/ui/hud.gd`: connect `player.dawn_healed` to play `UiFeedback.play(&"dawn_heal", _health_bar)`, and in `_on_health_changed(h)` when `h > prev_h`, call `UiJuice.of(_health_bar).juice_up(0.08, 0.0)` (if `UiJuice.of(_health_bar) != null`) for a subtle bar pulse instead of `dawn_heal`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `./tests/run.sh relics hud`
Expected: `0 failed` on both `relics` and `hud`.

- [ ] **Step 5: Commit**

```bash
git add game/relics/bloody_burn_relic.gd game/relics/relics.gd game/player/player.gd game/ui/hud.gd tests/test_relics.gd tests/test_hud.gd
git commit -m "feat: add Bloody Burn starter relic and Player.heal"
```

---

### Task 2: C++ Starter Pier SDF & True Visual Apex POI Spawn Points (`dk_voxel`)

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:55-100`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp` (`add_ground`, `lay_out`, `top_at`/bounds, `spawn_points`)
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.h:55-76`, `addons/dk_voxel/src/terrain/terrain_resources.cpp:100-150`
- Test: `addons/dk_voxel/src/selftest.cpp`

**Interfaces:**
- Consumes: Existing `CityTerrain::pois` populated by `lay_out()` (unchanged coordinates and unchanged `skyline()`).
- Produces:
  - `CityTerrain::starter_pier_yaw` (radians; local `+X` aims from `(0, 0, 0)` toward closest `CityPOI::ISLAND`, fallback nearest non-floating/non-spire POI), bound as `CityTerrainGenerator.get_starter_pier_yaw() -> float`.
  - `CityTerrain::spawn_points("starter_relic")` returning 1 world-space standing point at rotated local `(10.5, 4.0, 0.0)` atop the `y = 3.0` stone plinth (`CityTerrainGenerator.get_spawn_points(&"starter_relic")`).
  - `CityTerrain::spawn_points("crate_low" | "crate_mid" | "crate_high")` emitting each POI's **true visual apex spot first**, followed by `pedestal_tops` and remaining secondary spots, with every `SHIP` apex spot `>= 4.0 m` horizontally clear of its center boiler stand point.
  - Starter Pier SDF at `(0, 0, 0)`: rotated local `[-4, 4] × [-4, 4]` `CITY_FOUNDATION` stone head (`y ∈ [BED - 8, 2.0]`), `4.5 m`-wide `CITY_TIMBER` walkway (`x ∈ [4, 12], z ∈ [-2.25, 2.25], y ∈ [1.2, 2.0]`) + submerged pilings down to `BED`, and `CITY_WEATHERED_STONE` plinth (`x ∈ [9.5, 11.5], z ∈ [-1.0, 1.0], y ∈ [2.0, 3.0]`).

- [ ] **Step 1: Write failing C++ self-tests in `addons/dk_voxel/src/selftest.cpp`**

Add a test block over seeds `1..10` asserting:
- `t.spawn_points("starter_relic")` returns size `1`, at `y ≈ 4.0`, radius `≈ 10.5 m`, with solid `CITY_WEATHERED_STONE` `1.2 m` directly underneath and air at the standing point.
- Starter Pier core is solid `CITY_FOUNDATION` across `[-2.5, 2.5] × [-2.5, 2.5]` at `y = 1.8` and air at `y = 2.4`; water is open `20 m` behind the pier along `-starter_pier_yaw` (`r = 24 m`).
- Every non-skyline POI (`ISLAND`, `SHIP`, `RUIN_CLUSTER`, `WALL`, `FLOATING_ISLAND`, `SPIRE`) owns at least one point in its tier's `spawn_points(...)`, and its first emitted point lies in the upper visual apex band (`>= 50%` of POI height above water for Islands/Ships/Ruins, `>= 65%` for Walls/Floating Islands, crown band for Spires).
- **Review Focus 2:** For every `SHIP` POI, its first emitted `crate_mid` spot has 2D horizontal distance `>= 4.0 m` from the ship's center `(poi.center.x, poi.center.z)` (where `Landmarks._stand` places the boiler).

- [ ] **Step 2: Run C++ self-test to verify it fails**

Run: `./tools/build.sh --test`
Expected: FAIL (`starter_relic` returns empty; `starter_pier_yaw` missing; apex/boiler clearance assertions fail).

- [ ] **Step 3: Implement Starter Pier SDF, `starter_pier_yaw`, and `place_apex_on_poi()`**

- In `city_terrain.h`: add `float starter_pier_yaw = 0.0f;` and `Vec3 starter_relic_point{10.5f, 4.0f, 0.0f};` to `CityTerrain`.
- In `city_terrain.cpp`:
  - At the end of `CityTerrain::lay_out()`, pick the closest `CityPOI::ISLAND` to `(0, 0, 0)` (fallback: closest non-`FLOATING_ISLAND`, non-`SPIRE` POI), compute `starter_pier_yaw = std::atan2(anchor->center.z, anchor->center.x)`, and set `starter_relic_point = Vec3(std::cos(starter_pier_yaw) * 10.5f, 4.0f, std::sin(starter_pier_yaw) * 10.5f)`.
  - Update `add_ground(Nearest &n, const Vec3 &p, uint32_t seed, float pier_yaw)` to replace the `[-FOUNDATION_HALF, FOUNDATION_HALF]` box with the rotated Starter Pier composite SDF (stone head `[-4, 4] × [BED - 8, 2.0]`, timber deck `[4, 12] × [-2.25, 2.25] × [1.2, 2.0]`, 4 timber/stone pilings down to `BED`, weathered-stone plinth `[9.5, 11.5] × [-1.0, 1.0] × [2.0, 3.0]`). Pass `starter_pier_yaw` from every caller (`voxel_at`, `Sampler`, `place_pedestals`, `spawn_points`).
  - Update central ground height/bounds checks (`top_at` / `foundation` occlusion box) to cover `r <= 14.0f`, `y <= 3.5f` so chunks around the pier tip mesh cleanly.
  - In `spawn_points()`:
    - Handle `kind == "starter_relic"` returning `{starter_relic_point}`.
    - Add `place_apex_on_poi()` that searches a deterministic grid across each POI's upper geometric footprint from `poi.bmax.y + 1.5f` downward and picks the **highest clear standing point** (with unobstructed air `+0.8 m` and `+2.0 m` above it; for `SHIP`, requiring horizontal distance `>= 4.0 m` from `poi.center` so it stays clear of the boiler; fallback to `place_on_poi` if the strict band finds none).
    - In `add_tier()`, emit for each POI: `[1 apex point -> poi.pedestal_tops -> remaining secondary spots]` so `poi.pedestal_tops` (~1/3 ratio) are strictly preserved while index 0 of each POI is always its true visual apex.
- In `terrain_resources.h` / `terrain_resources.cpp`: add and bind `float get_starter_pier_yaw() const` returning `get_city().starter_pier_yaw`.

- [ ] **Step 4: Build GDExtension and run C++ self-test**

Run: `./tools/build.sh --test`
Expected: Compiles cleanly and all `selftest` checks PASS.

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/terrain/terrain_resources.h addons/dk_voxel/src/terrain/terrain_resources.cpp addons/dk_voxel/src/selftest.cpp
git commit -m "feat(terrain): replace central pad with Starter Pier SDF and POI apex spawn points"
```

---

### Task 3: Foundation AABB, Two-Tier Startup Readiness & Existing Central-Pad Tests

**Files:**
- Modify: `game/world/city_world.gd:10-70`
- Modify: `tests/test_world.gd`, `tests/test_player.gd`, `tests/test_rafts.gd`, `tests/test_landmarks.gd`, `tests/test_chem_body.gd`, `tests/test_nozzles.gd`, `tests/play/freed_mid_verb.gd`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_starter_pier_yaw() -> float` (from Task 2).
- Produces:
  - `CityWorld.foundation_aabb() -> AABB` returning `AABB(Vector3(-2.8, -14, -2.8), Vector3(5.6, 16, 5.6))` (the guaranteed axis-aligned `CITY_FOUNDATION` footing inside the rotated `[-4, 4]` stone head).
  - `CityWorld.visible_ready_box: AABB = AABB()` checked with `world.is_area_ready(visible_ready_box, false)` (mesh-only) in `_wait_ready()` whenever `visible_ready_box.has_volume()`.

- [ ] **Step 1: Run existing central-pad tests to observe failures from the new Starter Pier shape**

Run: `./tests/run.sh world player rafts landmarks chem_body nozzles`
Expected: Failures where legacy tests stand outside the `[-2.8, 2.8]` stone core or spray into the rotated pier arm.

- [ ] **Step 2: Update `CityWorld.foundation_aabb()` and add `visible_ready_box` to `game/world/city_world.gd`**

- Change `foundation_aabb()` to return `AABB(Vector3(-2.8, -14, -2.8), Vector3(5.6, 16, 5.6))` and update `ready_box` default to match `foundation_aabb()`.
- Add `var visible_ready_box := AABB()` on `CityWorld`.
- In `_wait_ready()`, wait until both `world.is_area_ready(ready_box.grow(8.0), true)` AND `(not visible_ready_box.has_volume() or world.is_area_ready(visible_ready_box, false))` are true before emitting `ready_to_play`.

- [ ] **Step 3: Align the 7 legacy central-pad tests with the Starter Pier**

- `tests/test_world.gd`: assert `foundation_aabb()` contains `(0, 1, 0)` and excludes `(4, 1, 0)`; move pad test positions `(-5, 3, 0)` → `(-1.8, 3, 0)` and `(-3, 2.3, -3)` → `(-1.5, 2.3, -1.5)` (inside the stone core). Also verify `visible_ready_box` mesh-only readiness works without hanging when set `30 m` away from `ready_box`.
- `tests/test_player.gd`: relocate fall-damage drop from `(-6, y, 6)` onto `(-1.5, y, 1.5)` (solid `CITY_FOUNDATION` core).
- `tests/test_rafts.gd`: compute perpendicular open-water direction `side := Vector3(-sin(yaw), 0.0, cos(yaw))` from `c.generator.get_starter_pier_yaw()`, stand on the pier head edge (`side * 3.0 + Vector3(0, 2.1, 0)`) and aim outward (`side * 10.0`) so open-water raft tests never collide with the pier arm.
- `tests/test_landmarks.gd`: relocate the 3 test landmark spots from `(±6, 2.7, -4)` to `(-2.0, 2.7, -1.5)`, `(0.0, 2.7, -1.5)`, `(2.0, 2.7, -1.5)` (or stamp a small local `build_box` shelf if separation > 4 m is needed for `source_at` reach checks) and `slab_at` to `(1.5, 2.6, 1.5)`.
- `tests/test_chem_body.gd` & `tests/test_nozzles.gd`: these tests use a `14×14 m` lab bench (100-body grid / test walls); stamp a flat `build_box(Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(8, 1, 8), Mat.FOUNDATION, true)` + `await settle(c.world)` at the top of `_run()` so they remain isolated from Starter Pier geometry.
- `tests/play/freed_mid_verb.gd`: move block offsets from `(±6, 0.6, ∓6)` to `(±2, 0.6, ∓2)`.

- [ ] **Step 4: Run all affected test suites to verify they pass**

Run: `./tests/run.sh world player rafts landmarks chem_body nozzles`
Expected: `0 failed` across all 6 suites.

- [ ] **Step 5: Commit**

```bash
git add game/world/city_world.gd tests/test_world.gd tests/test_player.gd tests/test_rafts.gd tests/test_landmarks.gd tests/test_chem_body.gd tests/test_nozzles.gd tests/play/freed_mid_verb.gd
git commit -m "feat(world): shrink foundation_aabb to Starter Pier core and add mesh-only visible_ready_box"
```

---

### Task 4: Dawn 1 Pier-Anchored Wreck Spawn & Opening Sightline Framing

**Files:**
- Modify: `game/world/start.gd:1-46`
- Modify: `game/main.gd:12-45`
- Test: `tests/test_start.gd`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_spawn_points(&"starter_relic")`, `CityTerrainGenerator.get_starter_pier_yaw()`, `CityWorld.visible_ready_box` (from Tasks 2–3), `Player.look_at_point(Vector3)`.
- Produces:
  - `Start.find(g: CityTerrainGenerator) -> Vector3` returning open water `~20 m` behind the Starter Pier's rear edge (`r ≈ 24 m` along `-dir` opposite `starter_relic`), deterministic per seed.
  - `Start.aim_target(g: CityTerrainGenerator) -> Vector3` returning `starter_relic + Vector3.UP * 1.0` (the Dawn 1 camera focus point across `Bloody Burn` toward the anchor Sunken Island).

- [ ] **Step 1: Write failing tests in `tests/test_start.gd`**

Update/add checks in `tests/test_start.gd`:
- Across seeds `1..5`: `Start.find(g)` is open water (`±0.5 m` vertical, `±2.5 m` horizontal), sits `20..30 m` from `(0, 0, 0)` on the exact opposite side of `(0, 0, 0)` from `starter_relic` (`dot(start_xz.normalized(), relic_xz.normalized()) < -0.95`), and is deterministic.
- On `main.tscn` (seed 7):
  - `ready_to_play` completes within `30 s` (no `40 m` collision deadlock) with the Starter Pier meshed (`main_city.world.is_area_ready(main_city.visible_ready_box, false)`).
  - After `_start()`, the player's forward look vector aligns with `Start.aim_target(main_city.generator)` within `5°` (facing straight across the Starter Pier & `Bloody Burn`).
  - For the sea-water recoil sailing test (`6.5..8.0 m/s`), rotate `p.rotation.y` perpendicular to `starter_pier_yaw` so the wreck sails freely into open bay water instead of colliding with the Starter Pier.

- [ ] **Step 2: Run `start` test to verify it fails**

Run: `./tests/run.sh start`
Expected: FAIL (`Start.find` is still `~120 m` out; `Start.aim_target` undefined; camera not oriented toward Starter Pier).

- [ ] **Step 3: Implement pier-anchored `Start.find()`, `Start.aim_target()`, and `main.gd` framing**

- In `game/world/start.gd`:
  - Set `const PIER_BACK_DIST := 24.0` (`~20 m` of open water behind the pier head's rear edge at `x = -4.0`), `const STEP := 2.0`.
  - In `Start.find(g)`: read `starter_relic` from `g.get_spawn_points(&"starter_relic")` (fallback: `Vector3(cos(g.get_starter_pier_yaw()), 0, sin(g.get_starter_pier_yaw())) * 10.5`). Let `dir := Vector2(p.x, p.z).normalized()`. Start at `at := -dir * PIER_BACK_DIST` and step outward along `-dir` while `is_solid` is true at `(at.x, ±0.5, at.y)`. Return `Vector3(at.x, 0.0, at.y)`.
  - Add `static func aim_target(g: CityTerrainGenerator) -> Vector3` returning the `starter_relic` point `+ Vector3.UP * 1.0`.
  - Keep `Start.wreck(city, at)` unchanged (preserving `spawn_floating` / 6 buoyant shards).
- In `game/main.gd`:
  - Keep `city.ready_box = AABB(_start_at + Vector3(-8, -14, -8), Vector3(16, 16, 16))`.
  - Compute `var relic_at := Start.aim_target(city.generator)` and set `city.visible_ready_box = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8)).expand(relic_at).grow(4.0)`.
  - In `_start()`, call `player.look_at_point(Start.aim_target(city.generator))` before `player.active = true`.

- [ ] **Step 4: Run `start` and `world` tests to verify they pass**

Run: `./tests/run.sh start world`
Expected: `0 failed` on both suites.

- [ ] **Step 5: Commit**

```bash
git add game/world/start.gd game/main.gd tests/test_start.gd
git commit -m "feat(start): anchor Dawn 1 wreck 20 m off Starter Pier facing Bloody Burn"
```

---

### Task 5: Per-POI Guaranteed Relic Dealing & Mid-Range Relic Artifact/Wisp Proxies

**Files:**
- Modify: `game/world/pickup.gd:1-157`
- Modify: `game/world/pickups.gd:1-135`
- Test: `tests/test_pickups.gd`, `tests/test_seed_invariants.gd`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_spawn_points(&"starter_relic" | &"crate_low" | &"crate_mid" | &"crate_high")`, `CityTerrainGenerator.get_pois()`, `BloodyBurnRelic` (`&"bloody_burn"`), `Relic.color()`.
- Produces:
  - `Pickup.WISP_RANGE := 160.0`, `Pickup.WISP_HEIGHT := 9.0`, `Pickup.WISP_BOTTOM_RADIUS := 0.24`, `Pickup.WISP_TOP_RADIUS := 0.06`.
  - `Pickup.make_visual(color: Color) -> Node3D` (shared hovering octahedron core + dark plinth ring + soft tapered wisp with `visibility_range_end = 160.0`, `visibility_range_end_margin = 25.0`, `VISIBILITY_RANGE_FADE_SELF`).
  - `Pickups.POI_QUOTAS := {&"island": 2, &"ruin_cluster": 2, &"ship": 3, &"wall": 3, &"floating_island": 3, &"spire": 4}`.
  - `Pickups.deal(g: CityTerrainGenerator) -> Array[Dictionary]` guaranteeing 1 `bloody_burn` at `starter_relic`, every non-skyline POI receives its quota (apex spot first), `>= 4` guaranteed `Intake` (`>= 2` below `45 m`, `>= 1` on anchor Sunken Island).
  - `Pickups` distant visual proxies (`_proxies: Dictionary` index → `Node3D`, parented under `Pickups`) created in `lay()`, freed on `_spawn()` handoff at `40 m`, and hidden/freed when `city.flood.level > at.y + 2.0`.

- [ ] **Step 1: Write failing tests in `tests/test_pickups.gd` and `tests/test_seed_invariants.gd`**

Update/add checks in `tests/test_pickups.gd`:
- Across seeds `1..20`:
  - Entry `0` is `&"bloody_burn"` at `g.get_spawn_points(&"starter_relic")[0]`.
  - Every non-skyline POI in `g.get_pois()` contains `>= Pickups.POI_QUOTAS[poi.kind]` dealt relics (within `poi.aabb.grow(2.5)`), with zero empty Ships or Islands.
  - At least `4` `&"intake"` relics per seed, `>= 2` below `45 m`, and `>= 1` on the anchor Sunken Island (closest `island` to `(0, 0, 0)`).
  - All relics sharing a multi-relic spot share the spot's rolled tier (`TIER_WEIGHTS` unchanged).
- Visuals & two-stage handoff:
  - `Pickup` builds the hovering core + plinth ring + tapered wisp (`bottom_radius = 0.24`, `top_radius = 0.06`, `height = 9.0`, `visibility_range_end = 160.0`), glowing in `relic.color()` (verifying `bloody_burn`'s ember-crimson color too).
  - **Review Focus 3 & 5:** After `c.pickups.lay()`, distant visual proxies exist as children of `c.pickups` for pending plan entries (`> 40 m` away, before ground loads) while live `Pickup` count in group `&"pickup"` is `0`; calling `lay()` again does not leak/duplicate proxies; once a viewer loads chunks for a far plan entry, its proxy is freed and exactly `1` live `Pickup` exists at that spot (zero double visuals); calling `take(p)` removes it with zero remaining visuals.
  - **Review Focus 4:** Raising `c.flood.level` above `proxy_pos.y + 2.0` hides/frees that drowned proxy within `1.0 s`.
- Update `tests/test_seed_invariants.gd` to assert `starter_relic` exists and every non-skyline POI gets `>= 1` dealt relic from `Pickups.deal(g)`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `./tests/run.sh pickups seed_invariants`
Expected: FAIL (`SOLO_TOTAL == 32` fails per-POI guarantee; `bloody_burn` missing; no proxies before `40 m`; old `0.08 × 6.0` wisp fails).

- [ ] **Step 3: Implement `Pickup.make_visual()`, per-POI `Pickups.deal()`, and visual proxy lifecycle**

- In `game/world/pickup.gd`:
  - Replace `WISP_RADIUS / WISP_HEIGHT / WISP_RANGE` with `WISP_BOTTOM_RADIUS := 0.24`, `WISP_TOP_RADIUS := 0.06`, `WISP_HEIGHT := 9.0`, `WISP_RANGE := 160.0`, `WISP_FADE_MARGIN := 25.0`.
  - Add `static func make_visual(color: Color) -> Node3D` creating a container with:
    1. `Core`: `SphereMesh` (`radial_segments = 4, rings = 2`, radius `0.24 m` — clean low-poly faceted octahedron) at `y = 1.1 m`, emissive `color`.
    2. `PlinthRing`: `TorusMesh` (`inner_radius = 0.38, outer_radius = 0.55`, low segments) at `y = 0.08 m`, dark metallic/stone `StandardMaterial3D`.
    3. `Wisp`: `CylinderMesh` (`bottom_radius = 0.24, top_radius = 0.06, height = 9.0, radial_segments = 8`) at `y = 4.5 m`, additive/alpha emissive `color`, `cast_shadow = OFF`.
    - Set `visibility_range_end = WISP_RANGE`, `visibility_range_end_margin = WISP_FADE_MARGIN`, and `visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF` on all three meshes.
  - In `_ready()`, resolve `color := relic.color() if relic != null else Color.WHITE`, attach `make_visual(color)`, and animate the `Core` child with a subtle bob + spin in `_process(dt)`.
- In `game/world/pickups.gd`:
  - Replace `SOLO_TOTAL := 32` truncation with `POI_QUOTAS := {&"island": 2, &"ruin_cluster": 2, &"ship": 3, &"wall": 3, &"floating_island": 3, &"spire": 4}`:
    - Prepend `{"what": &"relic", "value": &"bloody_burn", "at": starter_pt}` when `g.get_spawn_points(&"starter_relic")` is non-empty.
    - Group `crate_low`, `crate_mid`, `crate_high` points into each POI from `g.get_pois()` (matching by `poi.aabb.grow(2.5)` containment, tie-breaking by nearest `poi.center`), preserving C++ emission order so index `0` is each POI's apex spot.
    - For each POI, allocate `POI_QUOTAS[poi.kind]` slots across its spots starting with the apex spot (1 slot/spot on `crate_low`, up to 2/spot on `crate_mid`, up to 3/spot on `crate_high`, offsetting multi-relic slots on a `0.9 m` horizontal ring and assigning one rolled tier per spot via `roll_tier()`).
    - Assign the 4 guaranteed `Intake` slots deterministically: slot 0 on the anchor Sunken Island (closest `island` to `(0, 0, 0)`), at least 1 more below `45 m`, and remaining up to `GUARANTEED_COUNT = 4` across non-starter slots. Roll all other slots via `_roll_relic()`.
  - Manage visual proxies in `Pickups`:
    - Add `var _proxies := {}` (`int plan_index -> Node3D`) and `var _proxy_root: Node3D` (child of `Pickups`).
    - In `lay()`, clear `_proxy_root` children and `_proxies` first (idempotent), compute `plan`, stamp `e["idx"] = i` on each entry, and spawn `Pickup.make_visual(color)` at `e.at` into `_proxies[i]`.
    - Override `_process(dt)` (calling `super._process(dt)`): on a `0.5 s` timer, check `_proxies` against `city.flood.level > at.y + 2.0` and free any drowned proxy (also removing its index from `_waiting` so submerged relics never pop up later); in `_spawn(e)`, look up `var idx := int(e.get("idx", -1))`, free and erase `_proxies[idx]` if present, then add the live `Pickup` node.

- [ ] **Step 4: Run tests to verify they pass**

Run: `./tests/run.sh pickups seed_invariants`
Expected: `0 failed` on both suites.

- [ ] **Step 5: Commit**

```bash
git add game/world/pickup.gd game/world/pickups.gd tests/test_pickups.gd tests/test_seed_invariants.gd
git commit -m "feat(pickups): guarantee per-POI apex relics and add 160 m visual proxies"
```

---

### Task 6: Long-Range Natural Freighter Boiler Smoke Plumes

**Files:**
- Modify: `game/world/landmarks.gd:1-91`
- Test: `tests/test_landmarks.gd`

**Interfaces:**
- Consumes: `Landmarks.plan` (`[{kind, at}]`), `Landmark.CORE`, `CityWorld.flood.level`.
- Produces:
  - `Landmarks.SMOKE_RANGE := 550.0`, `Landmarks.SMOKE_HEIGHT := 40.0`.
  - One non-emissive dark-charcoal natural **Smoke Plume** node per `&"boiler"` in `plan` (owned under a `_plume_root` child of `Landmarks`, visible out to `550 m` regardless of `Loot.NEAR = 40 m`), permanently extinguished and freed once `city.flood.level > at.y + Landmark.CORE`.

- [ ] **Step 1: Write failing tests in `tests/test_landmarks.gd`**

Add a `print("freighter boiler smoke plumes")` section in `tests/test_landmarks.gd` asserting:
- Immediately after `c.landmarks.lay()` (before any viewer approaches a ship within `40 m`), `c.landmarks` has one smoke plume per `&"boiler"` entry in `c.landmarks.plan` (and zero plumes for `&"cryo"`, `&"mast"`, or `&"embers"`).
- Each smoke plume's rendered mesh/particles uses a **non-emissive** dark-charcoal material (`not mat.emission_enabled`) with `visibility_range_end >= 500.0`.
- **Review Focus 5:** Calling `c.landmarks.lay()` a second time replaces plumes cleanly without doubling their count.
- **Review Focus 4:** Raising `c.flood.level` above a boiler's `at.y + Landmark.CORE` permanently extinguishes/frees that boiler's smoke plume within `1.0 s`, and lowering `c.flood.level` back to `0.0` does **not** bring it back.

- [ ] **Step 2: Run `landmarks` test to verify it fails**

Run: `./tests/run.sh landmarks`
Expected: FAIL (no smoke plumes spawned on `lay()`).

- [ ] **Step 3: Implement natural Freighter boiler smoke plumes in `game/world/landmarks.gd`**

- Add `const SMOKE_RANGE := 550.0`, `const SMOKE_HEIGHT := 40.0`, `const PLUME_CHECK := 0.5`.
- Add `_plume_root: Node3D` and `_plumes: Array[Dictionary] = []` (`[{node, at}]`) inside `Landmarks`.
- In `lay()`, clear any prior `_plume_root` children and `_plumes`, compute `plan`, and for every entry with `e.kind == &"boiler"`, spawn a lightweight animated natural smoke column at `e.at + Vector3.UP * 1.5`:
  - Build a clean, low-draw-call rising column of stacked soft dark-charcoal billboarded/low-poly puffs (`Color(0.14, 0.14, 0.16, 0.55)` tapering in alpha from base to `~40 m`, `emission_enabled = false`, `cast_shadow = OFF`, `visibility_range_end = SMOKE_RANGE`, `visibility_range_end_margin = 50.0`, `VISIBILITY_RANGE_FADE_SELF`) with gentle upward drift + slight wind sway in `_process(dt)` so it reads unmistakably as natural ship fire smoke (狼煙) without any neon glow and runs cleanly headless and on M1.
- On a `0.5 s` timer in `_process(dt)` (calling `super._process(dt)` so `Loot` still spawns voxel `Landmark` cores at `40 m`), check each active plume: if `city.flood != null and city.flood.level > at.y + Landmark.CORE`, `queue_free()` the plume node and remove it permanently from `_plumes`.

- [ ] **Step 4: Run `landmarks` test to verify it passes**

Run: `./tests/run.sh landmarks`
Expected: `0 failed`.

- [ ] **Step 5: Commit**

```bash
git add game/world/landmarks.gd tests/test_landmarks.gd
git commit -m "feat(landmarks): add 550 m natural Freighter boiler smoke plumes"
```

---

### Task 7: Sync Design Docs & Run Full Verification Suite

**Files:**
- Modify: `docs/design-docs/balancing-and-pacing.md` (§3.1 health recovery note for `Bloody Burn`)
- Modify: `docs/design-docs/relics.md` (add `Bloody Burn` starter relic + per-POI guaranteed dealing counts)
- Modify: `docs/design-docs/archipelago-and-pois.md` (Starter Pier at `(0, 0, 0)`, apex-first relic placement, per-POI relic counts)
- Modify: `docs/design-docs/world-readability.md` (§5.2–5.3 updated to BotW Gravity by Size: `160 m` relic artifact/wisp proxies, `550 m` natural Freighter smoke, no artificial glowing POI beacons)

- [ ] **Step 1: Update the four GDD subsystem docs to match the implemented spec**

Keep edits concise and strictly aligned with `docs/superpowers/specs/2026-12-27-diegetic-progression-guidance-design.md`:
- `balancing-and-pacing.md`: note under §3.1 that passive recovery remains zero by default, with `Bloody Burn` (Starter Pier relic) granting `+10 HP` every `60 s` toward Injury only (never clearing Frost/Scorch).
- `relics.md`: add `Bloody Burn` (`#0` Starter Relic, `weight() = 0.0`, `+10 HP / 60 s`) and update §5.1 from `32` truncated relics to per-POI guaranteed counts (~60–72 solo).
- `archipelago-and-pois.md`: update Start Bay (`Starter Pier` replacing `(0,0,0)` pad, wreck `~20 m` off pier facing pier → anchor Island), apex-first relic placement, and per-POI relic counts.
- `world-readability.md`: update §5.2 (`160 m` hovering crystal + plinth ring + tapered `0.24→0.06 m × 9 m` wisp) and §5.3 (BotW Gravity by Size: natural `550 m` dark Freighter smoke plumes, no artificial glowing POI beacons).

- [ ] **Step 2: Run full C++ self-test and full headless Godot test suite**

Run: `./tools/build.sh --test && ./tests/run.sh`
Expected: All C++ checks PASS and every headless GDScript suite reports `0 failed`.

- [ ] **Step 3: Commit**

```bash
git add docs/design-docs/balancing-and-pacing.md docs/design-docs/relics.md docs/design-docs/archipelago-and-pois.md docs/design-docs/world-readability.md docs/superpowers/specs/2026-12-27-diegetic-progression-guidance-design.md docs/superpowers/plans/2026-12-27-diegetic-progression-guidance.md
git commit -m "docs: sync GDD design docs with diegetic progression guidance and Starter Pier"
```
