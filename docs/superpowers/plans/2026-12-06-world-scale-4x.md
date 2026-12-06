# World Scale 4× & Anchored Chests Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make every overall size and distance in the city 4× larger while windows and other details keep their size, and anchor reward crates where they spawn.

**Architecture:** One `WORLD_SCALE = 4.0f` constant in `city_terrain.cpp` multiplies every macro size, distance and altitude. Detail constants (repeating patterns, relief depths, player-scale waterline pieces, prop sizes) are left untouched. Prop counts grow by `WORLD_SCALE²` so density per m² is unchanged. The far field's vertical reach grows by `2^k` per level, so 600–800 m spires draw from spawn. Crates are anchored through the bond server, the game's existing "frozen = anchored" path, so Ultra Hand + F (Detach) frees one.

**Tech Stack:** Godot 4.7.2, GDScript, C++ GDExtension (`addons/dk_voxel`, built by `addons/dk_voxel/build.sh`).

**Spec:** `docs/superpowers/specs/2026-12-06-world-scale-4x-design.md`

## Global Constraints

- `WORLD_SCALE = 4.0f` in `addons/dk_voxel/src/terrain/city_terrain.cpp`; tests mirror it as `const S := 4.0` in `tests/test_city.gd`.
- Details keep their size: the whole of `add_solid_building` (window grid 4.4 m / 4.0 m, 2.0 m pockets, 1.8 m setback inset, 1.45 m piers, 7.5 m roof crumble), wall ribs (15 m period) / bays / merlons / walkway, spire collars (14 m) / truss bays, ship strakes (2.6 m) / gunwale rims, all `CityProp` half-extents, all crag/noise frequencies on surfaces.
- Player-scale things unchanged: `BED` (-14), `FOUNDATION_*`, `FOUNDATION_CLEAR`, the ±19 m / ±18 m foundation clear boxes, ship `base_y` (-4), island dock + pilings, skyline waterline footing, floating-island road deck width (±3.6) and barriers, crates/drums/slabs, flood, day length, player movement.
- Build: `addons/dk_voxel/build.sh` (and `--test` for the C++ self-test). Tests: `tests/run.sh <name>`; a test passes when output ends `0 failed`.
- Performance gate (benchmarks/README.md): p99 ≤ 16.7 ms, render scale ≥ 0.7.

## Review Focus

1. **Spawn-point search cost:** `get_spawn_points` scans columns top-down through ~16× more props and ~4× taller POIs. `Loot.deal()` runs at run start and must not stall. Test: `get_spawn_points(&"crate")` under 3 s for one seed (Task 4).
2. **An anchored crate still bursts on a hard blow.** Today the break check reads the crate's own velocity, which is always 0 when frozen. Test: a fast body hitting an anchored crate opens it (Task 1).
3. **Spire tops visible from spawn:** today's far field stops ~350 m up. Check: spawn screenshot shows both spire crowns (Task 5).
4. **Far-LOD parity:** the C++ self-test's `generate_block == voxel` checks at cell 2.0 must still hold with scaled shapes (Tasks 3–4 run `build.sh --test`).
5. **Backpack on the spire crown:** the crown y band moves to `roof_y - 18·S`. The existing test "backpack spawns high on beacon spire" is rescaled, not loosened (Task 4).

---

### Task 1: Anchored crates

**Files:**
- Modify: `game/world/loot.gd` (`_spawn`, crate branch)
- Modify: `game/world/crate.gd` (`body_entered` break check)
- Test: `tests/test_items.gd`

**Interfaces:**
- Consumes: `city.bonds.set_anchored(part: RigidBody3D, on: bool)` (pins a part; it is the part's own `freeze`), `city.bonds.is_anchored(part) -> bool`.
- Produces: crates in `city.parts` that are anchored on spawn.

- [ ] **Step 1: Write failing tests** in `tests/test_items.gd`, after the existing `loot` section (reuse its city `c`):

```gdscript
	print("anchored crates")
	var e := {"what": &"fan", "at": Vector3(0, 6, 0)}
	loot._spawn(e)
	var cr: RigidBody3D = get_nodes_in_group(&"loot").filter(func(n: Node3D) -> bool: return n.global_position.distance_to(e.at) < 0.1)[0]
	await step(30)
	check(c.bonds.is_anchored(cr) and cr.global_position.distance_to(e.at) < 0.05, "a spawned crate is anchored where it was put")
	var ram: RigidBody3D = load("res://game/world/crate.tscn").instantiate()
	ram.set_meta(&"contents", &"fan")
	c.parts.add_child(ram)
	ram.global_position = e.at + Vector3(0, 0, 3)
	ram.linear_velocity = Vector3(0, 0, -15)
	check(await until(2.0, func() -> bool: return not is_instance_valid(cr) or cr.is_queued_for_deletion()), "a hard blow still bursts an anchored crate")
```

(Helpers `step(n)` / `until(s, f)` are in `tests/lib.gd`.)

- [ ] **Step 2: Run, expect FAIL**: `tests/run.sh items`. "a spawned crate is anchored" fails (the crate falls).

- [ ] **Step 3: Implement.**
  - `loot.gd _spawn`: after positioning the crate, `city.bonds.set_anchored(crate, true)`.
  - `crate.gd`: burst when the *relative* speed exceeds `BREAK`: `(linear_velocity - (b.linear_velocity if b is RigidBody3D else Vector3.ZERO)).length() > BREAK`.
  - If a frozen crate reports no `body_entered`, set `freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC` in `crate.tscn`.

- [ ] **Step 4: Run, expect PASS**: `tests/run.sh items interaction` (interaction already opens frozen crates and must stay green).

- [ ] **Step 5: Commit**: `git commit -am "feat: anchor reward crates where they spawn"`

---

### Task 2: Far field reaches up as far as it reaches across

**Files:**
- Modify: `addons/dk_voxel/src/core/voxel_far.cpp` (`in_reach` ~line 50; the keep/scan loop ~line 258)

**Interfaces:**
- Produces: level-k far chunks exist up to `vertical_view_distance · 2^k` above and below the viewer (level 3: 768 m, level 4: 1536 m). Level 0 is unchanged.

- [ ] **Step 1: Change both vertical extents.** In `in_reach`: `h = v.vertical_view_distance * (float)(1 << k) + (k ? 2.0f * s : 0.0f) + margin`. In the scan loop: `h = v.vertical_view_distance * (float)(1 << k) + 3.0f * s`. Update the comment above `in_reach` to say it reaches `* 2^k` up as well as across.
- [ ] **Step 2: Build and self-test**: `addons/dk_voxel/build.sh --test`. Expected: build OK, self-test prints no `FAIL`.
- [ ] **Step 3: Run world tests**: `tests/run.sh world city items`. Expected: `0 failed` each.
- [ ] **Step 4: Commit**: `git commit -am "feat(dk_voxel): far levels reach up 2^k like they reach across"`

---

### Task 3: Scale the layout and the POI shapes

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp` (constants, `triangle_ridge_field`, `compute_poi_bounds`, `add_island`, `add_ruin_cluster`, `add_ship`, `add_wall`, `add_floating_island`, `add_spire`, `lay_out`/`try_place`, `skyline`)
- Test: `tests/test_city.gd`

**Interfaces:**
- Produces: `constexpr float WORLD_SCALE = 4.0f;` (file scope, next to `BED`), used by Task 4. `get_pois()` shape unchanged; values are 4× larger.

**Rule for every number:** a silhouette **part** (one-off pieces that shape the outline: shafts, platforms, bastions, superstructure, flanking towers, plaza heights, altitude bands) scales by `WORLD_SCALE`. A **detail** (repeating pattern, relief depth or lip ≤ ~2.5 m, waterline/player-scale piece) keeps its size; if it repeats, it repeats more. Where this plan names a number, it decides; elsewhere apply the rule.

- [ ] **Step 1: Rescale the tests** in `tests/test_city.gd`. Add `const S := 4.0 ## mirrors WORLD_SCALE in city_terrain.cpp`, then multiply by `S`: the gap thresholds (`27.5`, `19.5`), `_check_world_progression` distances (`280.0`, `380.0`, `+ 60.0`, ring radii `110/170/220` and `320/440/560`), sample height `12.0` → `12.0 * S` for the building-field rings, spire checks `y=20`/`y=60` → `20*S`/`60*S`, wall sample `y=30` → `30*S` and `best_span >= 40` → `>= 40*S`, ship hull `y=4` → `4*S`, backpack `sb.end.y - 30.0` → `- 30.0*S`. Leave the foundation clear box, the 12/16 m foundation ring, "open air 12 m below" and spawn-floor checks as they are. Add one detail check: for each ruin cluster, `is_solid` at the window-pocket depth pattern still alternates within 4.4 m vertically on its main facade. Concretely, sample `x = c.x + face_offset` at `y` from `10*S` stepping 0.5 m over 8.8 m: expect at least one solid and one empty sample ("windows keep their size").
- [ ] **Step 2: Run, expect FAIL**: `tests/run.sh city` fails on progression/gap/geometry checks.
- [ ] **Step 3: Implement layout scaling.**
  - `SEA_GAP`, `FLOAT_GAP`, `BLDG_FROM`, `BLDG_PITCH` × `WORLD_SCALE`; `triangle_ridge_field` periods `145`, `68` × `WORLD_SCALE`.
  - `try_place`: multiply `rad`, `size.x`, `size.z` and `height` by `WORLD_SCALE` before `snap`; multiply `base_y` too only for `FLOATING_ISLAND`. Call sites stay as written (they keep reading as today's numbers).
  - `skyline`: jitter `4.5`, spawn-ramp `90`, `poi_margin 16`, width/depth formula, and the whole `roof_y` expression (incl. the `12`/`14` floors) × `WORLD_SCALE`; `base_y` stays `BED - 4`.
  - `compute_poi_bounds`: every pad (`4`, `10`, `3`, `2.5`, `+3` in the skyline term, `y_pad_lo 4`, `y_pad_hi 3.5/8/2.5`) × `WORLD_SCALE`.
- [ ] **Step 4: Implement shape parts** (all else in these functions is detail and stays):
  - **Island:** `plaza_y = (4.5 + id%4) * S`; the plaza-terrace step `1.8` → `1.8*S`; quay blocks' `±2.8/5.2/5.0` z-extents × S; buildings `bw, bd = (7.5 + …) * S`, secondary `broof = min(roof - 2.5*S, plaza_y + (8.5 + …)*S)`, base `plaza_y - 2.5*S`.
  - **Ruin cluster:** flanking towers' `0.5` / `10.5` offsets × S.
  - **Ship:** `deck_y = (9.5 + id%3) * S`; roll/pitch pivot `6.0` → `6*S`; forecastle `+2.2` → `2.2*S`; hold wells' `deck_y - 2.0` → `- 2.0*S`; bridge wing `1.4`, tier insets `1.2/2.4/0.6`, stack radius `1.7` and its `+3.2/+2.0` heights, foremast (`±1.1`, `+10`, yard `6.5/7.9/±4.2/±0.8`) × S. Window band (`3.2/1.2/0.5`) and gunwale/coaming rims stay.
  - **Wall:** bastions (`7.0` reach, `±4.8`, `+2.4` depth, `crown - 8`, `roof + 6`) and breach (`±5.5`, `crown - 10.5`, `roof + 3`, `±4`, noise amplitude `3.0`) × S, breach noise frequency `0.16 / S`. Material band `crown_y - 12` → `- 12*S`.
  - **Floating island:** already proportional; no change beyond `try_place`.
  - **Spire:** `crown_y = roof_y - 18*S`; `core_r = (6.8 - 2.2t) * S`; fins `core_r + 2.4*S` and half-width `1.2*S`; ice/snow bands `55/72/75` × S; crown platform `8.2/6.5/2.6/4.2/2.2` × S with its lip kept `1.4` thick inside the scaled edge; antenna group (`±5.5`, `3.3`, `±1.1`, brace offsets `5/3.2/10.5/9/15.2/13.8`) × S. Truss bays repeat across each face: replace `|x| - 2.6` with `|x mod 8 − 4| − 2.6` (same for z), keeping depth `1.2` and the 14 m collar period. Observation decks keep their size (11 m wide, reaching 6 m past the shaft surface at their height: `core_r(dy) - 1` to `core_r(dy) + 6`) and become `5 * S` decks at `dy = 16*S + k * (crown_y - 24*S) / (n - 0.5)`; snow when `dy > 68*S`.
- [ ] **Step 5: Build, self-test, run**: `addons/dk_voxel/build.sh --test && tests/run.sh city`. Expected: self-test no `FAIL`; `city` ends `0 failed` except scatter/spawn checks owned by Task 4. If those fail now, note it in the commit message.
- [ ] **Step 6: Commit**: `git commit -am "feat(city): WORLD_SCALE 4x for layout and POI silhouettes, details unchanged"`

---

### Task 4: Props and spawn points at the new scale

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp` (`scatter_poi_props`, `spawn_points`)
- Test: `tests/test_city.gd` (`_check_scatter`, `_check_spawns`)

**Interfaces:**
- Consumes: `WORLD_SCALE` (Task 3).
- Produces: `get_pois()[i].prop_count` ≈ 16× today; spawn points on the scaled tops.

- [ ] **Step 1: Write failing tests.** In `_check_scatter`, change the threshold to `int(40 * S * S * 0.5)` ("every POI has PEAK-density props"). In `_run`, after the first seed, add a timing check:

```gdscript
	var t0 := Time.get_ticks_msec()
	var fresh := CityTerrainGenerator.new()
	fresh.seed = 7
	fresh.get_spawn_points(&"crate")
	check(Time.get_ticks_msec() - t0 < 3000, "crate spawn points found in under 3 s (%d ms)" % (Time.get_ticks_msec() - t0))
```

- [ ] **Step 2: Run, expect FAIL**: `tests/run.sh city`. The prop-count check fails.
- [ ] **Step 3: Implement scatter.** Every cluster/piece/carve loop count × `S*S` (`int(n * WORLD_SCALE * WORLD_SCALE)`). Prop sizes, spreads and `emit_cluster` arguments are unchanged. Anchor *positions* scale with what they sit on: absolute heights (`plaza_y` per Task 3, ship `deck_y` per Task 3, ruin skirt `0.2–6.5`, wall `0.5–8`, `12`, `10`, carve `4/8/12/5`, `-3/-4/-5` from roof, floating `2.5–5` below/`2–5.5` under top, spire `0.5–8`, `12–58`, `56`, `-3`) × S. Spire ring radii use the shaft: `core_r(ly) + 0.4` for skirt/climb clusters instead of `7.2`, `5.2–7.6` and `4.4–6.6`. Wall climb-crust `round(x/15)*15` stays (rib period is detail). Carve half-extents stay.
- [ ] **Step 4: Implement spawn points.** In `spawn_points`: the `min_y` arguments `4/20/12/40` and the backpack band (`crown_y = roof_y - 18*S`, `-6/+4` → `×S`) scale. Raise tries from `112` to `112 * S`. Keep the scan cheap: per try, build the column's candidate list once, i.e. the POIs plus props whose AABB contains `(px, pz)`, the way `generate_block` builds `ActivePOI`. Evaluate the top-down 0.5 m scan with `add_poi_active` instead of `voxel_at` over every prop.
- [ ] **Step 5: Build, self-test, run**: `addons/dk_voxel/build.sh --test && tests/run.sh city items`. Expected: `0 failed` both, timing check passes.
- [ ] **Step 6: Commit**: `git commit -am "feat(city): PEAK prop density and spawn points at 4x scale"`

---

### Task 5: View settings and the benchmark gate

**Files:**
- Modify: `game/world/city_world.tscn` (`World.far_levels`), `game/player/player.tscn` (camera `far` if needed), `benchmarks/bench_city.gd` (orbit distances `32`, `36`, `95`, heights `14`, `10`, `40` × 4), `benchmarks/README.md` (new results row)

- [ ] **Step 1: Baseline**: on the commit before Task 1, `godot --path . --script benchmarks/bench_city.gd` and save the results path.
- [ ] **Step 2: Set `far_levels = 4`** (horizontal 2048 m, vertical 1536 m at level 4). Set camera `far` to ≥ 4000 if spires 2 km out clip. Scale the bench orbit distances/heights by 4.
- [ ] **Step 3: Spawn screenshot**: run the game at seed 7, look toward each spire from the foundation, screenshot. Expected: both spire crowns and antenna masts fully drawn; skyline ridges on the horizon. If a crown is cut, try `far_levels = 5` and repeat.
- [ ] **Step 4: Benchmark**: `godot --path . --script benchmarks/bench_city.gd`. Expected: worst p99 ≤ 16.7 ms, median scale ≥ 0.7. If it misses, record the numbers and stop for the creator. Don't silently cut detail.
- [ ] **Step 5: Full test run**: `tests/run.sh`. Expected: every test `0 failed`.
- [ ] **Step 6: Record and commit**: add a dated row to `benchmarks/README.md` with before/after p99 and scale. `git commit -am "feat: draw the 4x city to the horizon; benchmark at new scale"`
