# Oil Chemistry and Sweep Target Removal Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a voxel chemistry `oil` field (seeping, frost-gelling, burning on wet surfaces and voxel water, bucket scooping/splashing, drum splatter, `ChemBody.oiled` grip loss, and wind vapour flashback) and remove the 70% alive pass/fail gate from the behaviour sweep.

**Architecture:** `oil` (`0..1`) lives as a C++ chemistry field in the project-local `addons/dk_voxel` copy (`22_oil.cpp`, plus hooks in `20_wetness.cpp`, `30_fire.cpp`, and `50_phase.cpp`), driven by a `chem_oily` material property on `VoxelMaterialDef` rather than hardcoded material IDs. Game-side GDScript wires fuel drum blast splatter, an oil-capable `Bucket`, `ChemBody.oiled` / `Surface.is_slick` / climber & player grip loss, and `WindCone` vapour flashback. `tests/test_sweep.gd` drops its 70% threshold while keeping its report and safety checks.

**Tech Stack:** C++17 (`addons/dk_voxel` GDExtension), GDScript, Godot 4.7.2.

**Spec:** `docs/superpowers/specs/2026-12-05-oil-chemistry-and-sweep-design.md`

## Global Constraints

- Never edit upstream engine repos; all C++ changes stay in `addons/dk_voxel` and are logged in `ENGINE_VERSIONS.md`.
- No hardcoded `Mat.FUEL` IDs in `dk_voxel` C++ chemistry rules; use `MaterialProps::oily` (`chem_oily` on `VoxelMaterialDef`).
- `chem_tex` remains RGBA8; pack `max(wetness, oil)` into the `G` channel (no 5th texture channel).
- No pair-specific special cases in GDScript or C++; rules belong to properties, fields, or devices.
- Existing `dk_voxel` selftest `DEMO_WORLD_HASH` and tick cost must remain unchanged when no oil is present.
- `ChemBody` stays within its 10 Hz / 1 ms per frame budget; drum splatter uses `Budget.ask`.

## Review Focus

1. Oiled ice/snow/permafrost still melts when heated (`50_phase.cpp` suppresses melt removal only for `sim.water_id`) — pinned in Task 1 selftest.
2. Oiled wet timber dries out while oil burns and continues burning as timber once the oil is spent — pinned in Task 1 selftest.
3. Burning oiled concrete and oiled voxel water extinguish cleanly when `oil` reaches `0` without removing the concrete or water voxel — pinned in Task 1 selftest.
4. A non-fuel explosion (e.g., `TimeBomb` on concrete) does not splatter oil; a `Mat.FUEL` explosion does, through `Budget` — pinned in Task 2 `tests/test_oil.gd`.
5. `WindCone` blowing over fuel/oil with no downwind flame, or over frozen fuel with a downwind flame, does not ignite — pinned in Task 3 `tests/test_oil.gd`.

---

### Task 1: `oil` chemistry field, seeping, frost gelling, and surface burning in `dk_voxel`

**Files:**
- Create: `addons/dk_voxel/src/core/chemistry/rules/22_oil.cpp`
- Modify: `addons/dk_voxel/src/core/chemistry/chem.h`
- Modify: `addons/dk_voxel/src/core/chemistry/rules/20_wetness.cpp`
- Modify: `addons/dk_voxel/src/core/chemistry/rules/30_fire.cpp`
- Modify: `addons/dk_voxel/src/core/chemistry/rules/50_phase.cpp`
- Modify: `addons/dk_voxel/src/core/voxel_materials.h`
- Modify: `addons/dk_voxel/src/core/voxel_materials.cpp`
- Modify: `addons/dk_voxel/src/core/voxel_world.cpp`
- Modify: `addons/dk_voxel/src/core/voxel_fragment.cpp`
- Modify: `addons/dk_voxel/src/core/voxel_chemistry.cpp`
- Modify: `addons/dk_voxel/src/selftest.cpp`
- Modify: `game/materials/city_materials.tres`
- Modify: `ENGINE_VERSIONS.md`

**Interfaces:**
- Produces in C++ (`dkv::chem`):
  - Field `F_oil` (`"oil"`, relax `0.003f`, epsilon `0.001f`).
  - Constants in `chem.h`: `OIL_IGNITION = 0.2f`, `OIL_IGNITION_TEMP = 120.0f`, `OIL_BURN_TEMP = 850.0f`, `OIL_BURN_RATE = 0.15f`, `OIL_FROST_GEL = 0.3f`.
  - `MaterialProps::oily` (`bool`, default `false`).
- Produces in GDScript API:
  - `VoxelMaterialDef.chem_oily: bool` (set `true` on `Mat.FUEL` in `game/materials/city_materials.tres`).
  - `VoxelWorld.get_chemistry(at)["oil"]: float` and `VoxelFragment.get_chemistry(at)["oil"]: float`.
  - `VoxelWorld.add_element_sphere(..., {"oil": 1.0}, ...)` (automatic via `DKV_CHEM_FIELD(oil, ...)`).

- [ ] **Step 1: Add failing `"chemistry oil"` checks in `addons/dk_voxel/src/selftest.cpp`**

Add a `"chemistry oil"` test block (following `"chemistry frost"`) asserting:
1. Oil seeps from an oiled cell into touching solid and water cells, and across a touching fragment contact; a frosted cell (`frost > 0.3`) does not seep oil and does not ignite.
2. Oiled concrete and oiled voxel water ignite from a `600°C / fire_strength 1.0` offer, reach `> 400°C`, and once `oil` burns down to `0`, `burn == 0` while both the concrete and water voxels remain present (not removed).
3. Oiled ice heated above its melt temperature still melts (confirming `50_phase.cpp` only suppresses `water_id` boil removal).
4. Oiled wet timber (`wetness = 1.0`, `oil = 1.0`) ignites, dries out while oil burns, and remains burning as timber after `oil` is spent.
5. Frost (`> 0.3`) puts out an active oil fire.
6. Existing `"chemistry compact"` and `DEMO_WORLD_HASH` checks remain untouched and passing.

- [ ] **Step 2: Run selftest to verify it fails to compile/pass**

Run: `addons/dk_voxel/build.sh --release --test`
Expected: FAIL (`F_oil` / `oily` undefined).

- [ ] **Step 3: Implement `oil` field, material property, rule interactions, API exposure, and RGBA8 packing**

- `addons/dk_voxel/src/core/chemistry/chem.h`: add `bool oily = false;` to `MaterialProps`, and constants `OIL_IGNITION = 0.2f`, `OIL_IGNITION_TEMP = 120.0f`, `OIL_BURN_TEMP = 850.0f`, `OIL_BURN_RATE = 0.15f`, `OIL_FROST_GEL = 0.3f`.
- `addons/dk_voxel/src/core/voxel_materials.{h,cpp}`: add `bool oily = false;`, `set_oily`/`get_oily`, bind `CHEM_PROP(Variant::BOOL, oily)`, copy `d->get_oily()` into `MaterialProps::oily`.
- `addons/dk_voxel/src/core/chemistry/rules/22_oil.cpp`:
  - `DKV_CHEM_FIELD(oil, 0.003f, 0.001f, nullptr, nullptr);`
  - `DKV_CHEM_RULE(oil)`:
    - Stirred `oily` seeding: for each active cell with `c.p.oily` and any non-oil field stirred (`>= epsilon`), set `c.v[F_oil] = 1.0f` (when `frost <= OIL_FROST_GEL`).
    - Seep pass (two-phase vector write like `20_wetness.cpp`'s `seep`): an unfrozen (`frost <= OIL_FROST_GEL`) cell with `oil > 0.3f` raises each 6-neighbour (`in_zone`) toward `oil * 0.8f` at `1.0f/s`, activating neighbours as needed.
  - `DKV_CHEM_CONTACT(oil, 1, oil_pair, nullptr, oil_source)`: when `from.v[F_oil] > 0.3f` and `from.v[F_frost] <= OIL_FROST_GEL`, raise `to` `F_oil` toward `from.v[F_oil] * 0.8f` at `1.0f/s`.
- `addons/dk_voxel/src/core/chemistry/rules/20_wetness.cpp` (`drying`): when `c.v[F_oil] >= OIL_IGNITION`, still compute and subtract `dry` when `temp > BOIL_TEMPERATURE`, but skip `sim.set_absolute(c, F_temperature, BOIL_TEMPERATURE)`.
- `addons/dk_voxel/src/core/chemistry/rules/50_phase.cpp`: skip the `melt_temperature` transition when `c.material == sim.water_id && c.v[F_oil] >= OIL_IGNITION`.
- `addons/dk_voxel/src/core/chemistry/rules/30_fire.cpp`:
  - Ignition pass: if `c.v[F_frost] <= OIL_FROST_GEL` and `c.v[F_oil] >= OIL_IGNITION`, allow ignition when `offer >= MIN_OFFER && sim.absolute(c, F_temperature) >= OIL_IGNITION_TEMP` (bypassing `sim.touches_water` and `wetness >= WET_IGNITION`). Set `c.v[F_burn]` to `p.burn_duration > 0 ? p.burn_duration : 1.0f` and `c.v[F_fire_strength] = offer * (p.fire_spread > 0 ? p.fire_spread : 1.0f)`.
  - Active burning pass:
    - Only douse on `c.v[F_wetness] > WET_OUT` when `c.v[F_oil] < OIL_IGNITION`.
    - Target burn temperature is `c.v[F_oil] > 0 ? std::max(p.burn_temperature, OIL_BURN_TEMP) : p.burn_temperature`.
    - When `c.v[F_oil] > 0`: drain `c.v[F_oil] = std::max(0.0f, c.v[F_oil] - OIL_BURN_RATE * dt)`.
    - For non-flammable materials (`std::isnan(p.ignition_temperature)`): do **not** decrement `burn` to trigger `sim.transition(...)`; instead, once `c.v[F_oil] <= 0`, set `burn = 0`, `c.v[F_fire_strength] = 0`, and push `c.v` to `spent`.
    - For flammable materials: normal `burn -= dt` still runs (so `Mat.FUEL` explodes on `burn <= 0` and timber chars); if `c.v[F_oil]` hits `0` while `c.v[F_wetness] > WET_OUT`, douse normally on the next tick.
- `addons/dk_voxel/src/core/voxel_world.cpp` & `voxel_fragment.cpp`: expose `d["oil"] = ...` in `get_chemistry()`.
- `addons/dk_voxel/src/core/voxel_chemistry.cpp` & `voxel_fragment.cpp`: pack `chem_tex::unit(std::max(wetness, oil))` into the `G` byte.
- `game/materials/city_materials.tres`: add `chem_oily = true` on `SubResource("6")` (`Fuel`).
- `ENGINE_VERSIONS.md`: document the `oil` local changes under `dk_voxel`.

- [ ] **Step 4: Build and run `dk_voxel` selftest**

Run: `addons/dk_voxel/build.sh --release --test`
Expected: All tests pass, `0 FAIL`, `DEMO_WORLD_HASH` unchanged.

- [ ] **Step 5: Commit**

```bash
git add addons/dk_voxel game/materials/city_materials.tres ENGINE_VERSIONS.md
git commit -m "feat: oil chemistry field and surface burning in dk_voxel"
```

---

### Task 2: Drum oil splatter and Oil `Bucket`

**Files:**
- Create: `game/behaviours/oil_splatter.gd`
- Modify: `game/world/city_world.gd:33-37`
- Modify: `game/items/bucket.gd`
- Modify: `game/player/interaction.gd:309-322, 620-626, 656-664`
- Modify: `game/ui/inventory_ui.gd:285-286`
- Create: `tests/test_oil.gd`

**Interfaces:**
- Consumes from Task 1: `VoxelWorld.get_chemistry(at)["oil"]`, `VoxelWorld.add_element_sphere(at, r, {"oil": 1.0}, life, rate)`, `VoxelMaterialDef.chem_oily`.
- Produces:
  - `class_name OilSplatter extends Node` (child of `CityWorld`, wired in `city_world.gd`): connects to `city.world.exploded` and, when the explosion originated from an `oily` material (checked via the blast's `info` dict or nearby `Mat.FUEL` / `oil` state), requests `Budget.ask(&"blasts", ...)` to stamp `add_element_sphere(at, 2.5, {"oil": 1.0}, 0.5, 20.0)`.
  - `Bucket.contents: StringName` (`&""`, `&"water"`, `&"oil"`), `Bucket.full: bool` (property getter returning `contents != &""`), `Bucket.fill(city: CityWorld, at: Variant = null) -> bool`, `Bucket.splash(city: CityWorld, at: Vector3) -> void`.

- [ ] **Step 1: Write failing tests in `tests/test_oil.gd` for drum splatter and oil bucket**

In `tests/test_oil.gd` (extending `TestLib`, using `small_world()` / `city()`):
1. Place a `Mat.FUEL` drum on concrete and ignite it; after explosion, check `world.get_chemistry(nearby_concrete).oil > 0.3`.
2. Detonate a `TimeBomb` on plain concrete (no fuel); check `world.get_chemistry(nearby_concrete).oil < 0.05`.
3. Create a `Bucket`, call `bucket.fill(c, fuel_drum_pos)` → check `bucket.full == true` and `bucket.contents == &"oil"`; call `bucket.splash(c, concrete_pos)` → check `bucket.full == false`, `world.get_chemistry(concrete_pos).oil > 0.3`, and igniting that oiled concrete causes it to burn without removing the concrete.
4. Check `bucket.fill(c, flood_pos)` still sets `bucket.contents == &"water"`.

- [ ] **Step 2: Run `tests/run.sh oil` to verify it fails**

Run: `tests/run.sh oil`
Expected: FAIL (`OilSplatter` / `bucket.contents` not implemented).

- [ ] **Step 3: Implement `OilSplatter`, `Bucket` oil support, `interaction.gd` fill check, and `inventory_ui.gd` label**

- `game/behaviours/oil_splatter.gd`: connect `city.world.exploded` to `_on_exploded(at: Vector3, radius: float, info: Dictionary)`. Verify whether `info` includes source material or check `city.world.get_chemistry(at).get("oil", 0.0) > 0.2` (since an exploding `Mat.FUEL` cell has `oily = true` and `oil = 1.0` before removal, whereas a `TimeBomb` on concrete has `oil == 0.0`!). When oiled, call `Budget.ask(&"blasts", func() -> void: city.world.add_element_sphere(at, 2.5, {"oil": 1.0}, 0.5, 20.0))`.
- `game/world/city_world.gd`: add `OilSplatter` to the behaviour rules array `[ContactRules, Magnet, FreezeWeld, Sight, OilSplatter]`.
- `game/items/bucket.gd`:
  - `var contents: StringName = &""`
  - `var full: bool: get: return contents != &""` (and setter for backward compatibility if any test sets `bucket.full = false` → `contents = &""`).
  - `fill(city, at)`: if `city.flood.depth_at(p) > 0.0` or `city.world.is_in_liquid(p)` → `contents = &"water"`; else if `_oil_at(city, p)` (raycast hit material has `chem_oily` or `get_chemistry(p).get("oil", 0.0) > 0.3`) → `contents = &"oil"`. Return `full`.
  - `splash(city, at)`: capture `what := contents`, clear `contents = &""`. For `&"water"`, keep existing behaviour. For `&"oil"`, call `city.world.add_element_sphere(at, SPLASH, {"oil": 1.0}, 0.5, SOAK)` and coat any `ChemBody` within `SPLASH` (`cb.add(&"oiled", 1.0)`).
- `game/player/interaction.gd`: update `_can_fill_bucket` and `_interact_holding` so aiming at a `Mat.FUEL` drum or oiled surface within `Inventory.REACH` enables `"Fill"` and fills `&"oil"`.
- `game/ui/inventory_ui.gd`: return `"bucket (%s)" % s.contents if s.full else "bucket"`.

- [ ] **Step 4: Run `tests/run.sh oil items`**

Run: `tests/run.sh oil items`
Expected: `0 failed` on both.

- [ ] **Step 5: Commit**

```bash
git add game/behaviours/oil_splatter.gd game/world/city_world.gd game/items/bucket.gd game/player/interaction.gd game/ui/inventory_ui.gd tests/test_oil.gd
git commit -m "feat: drum oil splatter and oil-capable bucket"
```

---

### Task 3: `ChemBody.oiled`, `Surface.is_slick`, climbing grip loss, and `WindCone` vapour flashback

**Files:**
- Modify: `game/world/surface.gd:10-67`
- Modify: `game/behaviours/chem_body.gd`
- Modify: `game/mutants/climber.gd:369-370`
- Modify: `game/player/player.gd:337, 378`
- Modify: `game/behaviours/wind.gd:99-117`
- Modify: `tests/test_oil.gd`

**Interfaces:**
- Consumes from Tasks 1–2: `get_chemistry()["oil"]`, `Bucket.splash` calling `cb.add(&"oiled", 1.0)`.
- Produces:
  - `Surface.read` / `Surface.read_hit` dicts include `"oil": float`; `Surface.is_slick(s)` returns true when `s.get("oil", 0.0) > 0.3`.
  - `ChemBody.oiled: float` (`0..1`), `ChemBody.add(&"oiled", amount)`, `ChemBody.add(&"burning", amount)` bypassing `wet` dousing when `oiled > 0.2` (while `frozen > 0.3` still cancels burning).
  - `WindCone._blow_voxels` vapour flashback: detects unfrozen `Mat.FUEL` / `oil > 0.3` in the cone and flashes ignition back to it if a burning point or hot source (`>= 250°C`) exists further downwind in the same cone.

- [ ] **Step 1: Add failing tests to `tests/test_oil.gd` for `Surface`, `ChemBody.oiled`, grip loss, and wind vapour**

Append checks to `tests/test_oil.gd`:
1. `Surface.is_slick({"material": Mat.CONCRETE, "wetness": 0.0, "frost": 0.0, "oil": 0.5})` is `true`.
2. A `Climber` with `wet = 1.0` and `oiled = 1.0` receives `add(&"burning", 0.5)` → `burning > 0.3` (not doused by wet); applying `add(&"frozen", 0.6)` puts `burning` out (`burning == 0.0`).
3. A `Climber` clinging to a dry concrete wall loses grip (`_is_slick` returns `true` and it detaches/falls) when `chem.add(&"oiled", 1.0)` is applied, and smears `oil >= 0.3` onto touched dry voxels.
4. `WindCone` blowing from a `Mat.FUEL` block (unfrozen) toward a downwind flame 4 m away flashes back and ignites/blasts the fuel; the same setup with **no** downwind flame does not ignite; the same setup with **frozen** fuel (`frost > 0.5`) and a downwind flame does not ignite.

- [ ] **Step 2: Run `tests/run.sh oil` to verify the new checks fail**

Run: `tests/run.sh oil`
Expected: FAIL on the new oil body / grip / vapour checks.

- [ ] **Step 3: Implement `Surface`, `ChemBody.oiled`, `climber.gd`/`player.gd` grip checks, and `WindCone` vapour**

- `game/world/surface.gd`: add `"oil": 0.0` to `out` in `read()` and `read_hit()`, read `chem.get("oil", 0.0)`, and add `or s.get("oil", 0.0) > 0.3` to `is_slick(s)`.
- `game/behaviours/chem_body.gd`:
  - Add `var oiled := 0.0`, `const OIL_DECAY := 0.005`, `const OIL_BURN := 0.15`, `const OIL_SMEAR := 0.4`.
  - In `add(state, amount)`:
    - `&"oiled"`: `oiled = clampf(oiled + amount, 0.0, 1.0)`.
    - `&"burning"`: if `oiled > 0.2`, skip the `wet` dousing block (still melt `frozen`, and if `frozen > 0.3` do not ignite).
    - `&"wet"`: if `oiled > 0.2`, do **not** douse `burning` (water still wets the body, oil keeps burning).
  - In `_physics_process`: decay `oiled` by `(OIL_BURN if burning > WRITE else OIL_DECAY) * span`.
  - In `_look_round`: pick up `oiled` if `s.get("oil", 0.0) > 0.3`; include `oiled > WRITE` in `_to_neighbours()` trigger; pass `oiled` to touching `ChemBody` neighbours (with `PASS_DOWN`); in `_give()`, if `oiled > WRITE and s.get("oil", 0.0) < OIL_SMEAR - 0.05`, add element sphere `{"oil": OIL_SMEAR}` (radius `0.4`, life `0.15`); allow burning oiled body to write fire even when `wet >= WRITE`.
- `game/mutants/climber.gd`: in `_is_slick(hit)`, return `(chem != null and chem.oiled > 0.3) or Surface.is_slick(_read(hit))`.
- `game/player/player.gd`: at both `Surface.is_slick(...)` climb checks (lines 337, 378), also treat `chem != null and chem.oiled > 0.3` as slick.
- `game/behaviours/wind.gd`: in `_blow_voxels(city)`:
  - While stepping `i` along the cone, track the first unfrozen fuel/oil source `oil_src` (`ground.material == Mat.FUEL` or `world.get_chemistry(ground.position - ground.normal * 0.25).get("oil", 0.0) > 0.3`, with `frost <= 0.3`) and its distance `oil_dist`.
  - If `oil_src` was found, check whether any burning point from `world.get_burning_points(box, 32)` inside `_in_cone(p, reach)` lies further downwind than `oil_dist` (i.e. `(p - global_position).dot(dir) > oil_dist`). If so, flash ignition back to `oil_src` via `world.add_element_sphere(oil_src, 0.6, {"temperature": 500.0, "fire_strength": 1.0}, EVERY * 1.5, 12.0)`.

- [ ] **Step 4: Run `tests/run.sh oil chem_body wind`**

Run: `tests/run.sh oil chem_body wind`
Expected: `0 failed` on all three.

- [ ] **Step 5: Commit**

```bash
git add game/world/surface.gd game/behaviours/chem_body.gd game/mutants/climber.gd game/player/player.gd game/behaviours/wind.gd tests/test_oil.gd
git commit -m "feat: oiled bodies, grip loss, and wind vapour flashback"
```

---

### Task 4: Remove 70% alive target from behaviour sweep

**Files:**
- Modify: `tests/test_sweep.gd:1-9, 57-64`
- Modify: `docs/superpowers/specs/2026-12-01-solo-loop-design.md:316-322`

**Interfaces:**
- Consumes: none.
- Produces: `tests/test_sweep.gd` still writes `docs/sweep-report.md` and fails on errors, runaway energy, or `Budget.waiting() >= 200`, with no minimum alive-percentage assertion.

- [ ] **Step 1: Update `tests/test_sweep.gd` and `docs/superpowers/specs/2026-12-01-solo-loop-design.md`**

- `tests/test_sweep.gd`:
  - Update header comment (line 5–6): remove "or on fewer than TARGET of the cells alive."
  - Remove `const TARGET := 0.7` (line 9).
  - Change line 58 report summary from `"**%d of %d cells alive (%.0f%%)**; target %.0f%%.\n"` to `"**%d of %d cells alive (%.0f%%)**.\n"`.
  - Remove line 63 `check(share >= TARGET, ...)`.
- `docs/superpowers/specs/2026-12-01-solo-loop-design.md`:
  - Update lines 318–321 to remove `Target: at least 70% of cells do something (my call).` and note that the sweep reports alive/dead cells as a diagnostic and fails only on crashes, runaway energy, or missed budgets.

- [ ] **Step 2: Verify `tests/test_sweep.gd` passes with a fast slice and run the default test suite**

Run: `tests/run.sh sweep -- --table=devices --device=fan`
Expected: `0 failed` (even though `fan` alone has `< 70%` alive cells) and `docs/sweep-report.md` written without `target 70%`.
Restore `docs/sweep-report.md` if overwritten by the partial slice (`git checkout -- docs/sweep-report.md`) so the full report stays intact, or remove the stale `; target 70%` line from it.

Run: `tests/run.sh`
Expected: All default tests pass (`0 failed`).

- [ ] **Step 3: Commit**

```bash
git add tests/test_sweep.gd docs/superpowers/specs/2026-12-01-solo-loop-design.md docs/sweep-report.md
git commit -m "chore: remove 70% alive target from behaviour sweep"
```
