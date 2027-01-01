# Engine copies

This project carries its own copy of `dk_voxel`, so the engine repo is not touched and the version is pinned here.

| Here | From | Commit |
|---|---|---|
| `addons/dk_voxel` | dk-voxel-engine `main` | 45e7d83 |

## Local changes

To update the copy, re-export it and re-apply what is listed here.

dk_voxel:

- `src/terrain/city_terrain.{h,cpp}`: new, the city generator; one cell-independent analytic SDF with a chunk-scoped
  `Sampler` (cached POIs/props, conservative distance bounds) for adaptive far meshing.
- `src/core/adaptive_mesher.{h,cpp}`: new, error-bounded adaptive octree Dual Contouring over a `SdfSampler` (QEF
  error budget, conservative-bound pruning, matching border cells across same-level chunk faces).
- `src/core/voxel_generator.h`: `SdfSample`/`SdfSampler` and the optional `Generator::make_sdf_sampler` interface;
  generators without it keep the coarse far path.
- `src/terrain/terrain_resources.{h,cpp}`: `CityTerrainGenerator`, and its registration.
- `SConscript`, `SConstruct`: one line each, compiling `city_terrain.cpp`; `adaptive_mesher.cpp` in `SConscript` and
  the core self-test.
- Far SDF LOD: `src/core/voxel_far.cpp` (`FarLevel::sdf`, no far `Volume`, far job priority bias), `voxel_stream.cpp`
  (one adaptive mesh job straight from the SDF with the per-level leaf/error table and uniform-region culling, skirts),
  `voxel_world_state.h` (`FarLevel::sdf`), `voxel_world.cpp` (removed far-edit mirroring in `do_edit`/`paint_sphere`,
  `far_sdf` stat), `voxel_materials.cpp`: far chunks mesh the generator SDF when it provides one; non-SDF generators keep
  the coarse path. `Generator`/`SdfSampler` also expose `uniform_region` empty/solid classification.
- `src/selftest.cpp`: the "city generator", cell-independence/SDF-sampler and adaptive mesher checks.
- `src/core/voxel_materials.{h,cpp}`: the `name` property's accessors are `set_material_name`/`get_material_name`, since Godot 4.8's `Resource` already owns `set_name`/`get_name`.
- `water/scene_color_effect.gd`: returns early with no RenderingDevice (headless), as the cel and underwater effects do.
- `src/terrain/city_terrain.h`: `CITY_GLASS` (24) appended, matching `game/materials`; the generator places none.
- Frost (plan 3): `src/core/chemistry/rules/25_frost.cpp` (new field and rule, and a contact pass), `chem.h` (`KEEP`,
  `frosted_material`, `frosted_needs_wet`, `soaked_material`, `shock_delta` on `MaterialProps`), `30_fire.cpp` (a frosted
  cell does not ignite), `40_charge.cpp` (frosted water does not conduct), `voxel_materials.{h,cpp}` (the properties:
  `frozen_shatter_impulse`, `soak`, `chem_frosted_material`, `chem_frosted_needs_wet`, `chem_soaked_material`,
  `chem_shock_delta`), `voxel_fragment.{h,cpp}` and `voxel_world.cpp` (`get_chemistry()["frost"]`, frozen shattering in
  `impact`), `voxel_terrain.gdshaderinc` (frost drawn from cold), `selftest.cpp` ("chemistry frost").
- Thermal shock (plan 3): `src/core/chemistry/rules/26_thermal_shock.cpp` (a `heat_last` field and rule), and the
  "compact" self-test exempts `heat_last` as it does temperature (it is last tick's temperature).
- dk_voxel `rules/25_frost.cpp` (plan 3 task 6): frost spreads across a contact only from a cell still below freezing; two frosted pieces in contact had kept each other frozen against any heat (0.3/s contact frost against 0.325/s melt).
- dk_voxel `rules/20_wetness.cpp` (plan 3 task 8, the sweep): a seep rule. A cell wetter than 0.3 raises each touching solid cell toward 0.8 of its wetness at 1/s; frozen water does not run.
- dk_voxel `rules/30_fire.cpp` (plan 3 task 8, the sweep): a cell of something that does not burn, at 750°C or hotter (above a timber fire, which would otherwise make steel a relay), offers its neighbours fire_strength 0.5; they light if they are hot enough themselves. Embers are left out, or a fire would never stop (the grass-fire self-test).
- dk_voxel `rules/40_charge.cpp` (plan 3 task 8, the sweep): Joule heating stops at 900°C; a held or pulsing charge had driven concrete past 10,000°.
- Oil chemistry: `src/core/chemistry/rules/22_oil.cpp` (new `oil` field, stirred `oily` seeding, seep rule, and fragment contact pass), `chem.h` (`oily` on `MaterialProps` and `OIL_*` constants), `20_wetness.cpp` (skip 100°C clamp while `oil >= OIL_IGNITION`, still drying wetness), `30_fire.cpp` (oiled cells ignite and burn hot on wet, water, and non-flammable surfaces, extinguishing cleanly when oil is spent without removing non-flammable voxels), `50_phase.cpp` (suppress `water_id` boil removal while `oil > 0`), `voxel_materials.{h,cpp}` (`chem_oily`), `voxel_world.{h,cpp}` (`get_chemistry()["oil"]`, `explode_from` passing source `material` in `exploded` info), `voxel_fragment.cpp` (`get_chemistry()["oil"]`), `voxel_chemistry.cpp` / `voxel_fragment.cpp` (RGBA8 `G` channel packs `max(wetness, oil)`), `selftest.cpp` ("chemistry oil").
- Fragment growth: `src/core/voxel_volume.{h,cpp}` (`bmin`/`bmax` made mutable for bounded replacement, `copy_shifted_from`, `take_bounded`), `src/core/fragment_core.{h,cpp}` (`MAX_FRAGMENT_CELLS` = `64^3` total cell cap, `FragmentCore::grow`, `grown`, `sphere_grow`, `edit_sphere`, `build_sphere`, `Bounds` carrying `origin`/`shift`, reader locks on `FragmentCore::mtx`), `src/core/chemistry/sim.{h,cpp}` (`Sim::rebase`), `src/core/chemistry/sim_set.{h,cpp}` (`SimSet::grow`, `ensure_voxels` resize, `Frag::origin`), `src/core/voxel_chemistry.{h,cpp}` (`ChemState::grow_fragment` / `Op::GROW_FRAGMENT`), `src/core/voxel_fragment.{h,cpp}` (`VoxelFragment::build_sphere`, `shift_chem_cells`, `chem_grows`), `src/core/voxel_world.{h,cpp}` (`on_fragment_grown` and snapshot shift for unlanded grows), `src/selftest.cpp` ("fragment grow").
- Bounded loosening: `src/core/voxel_types.h` (`EditResult::solid_removed`, `LoosenMask`), `src/core/voxel_volume.{h,cpp}` (`solid_removed` tracking in `edit` / `apply_cells` + optional removed cell list, `erase_cells`, `scan_loosen_slice`, `read_box`), `src/core/fragment_core.{h,cpp}` (`LOOSEN_REACH`, `LOOSEN_BUDGET`, `LoosenedPiece`, `LoosenJob`, `LoosenQueue`), `src/core/voxel_chemistry.{h,cpp}` (`drain_removed_cells`), `src/core/voxel_world_state.h` (`WorldState::loosen_queue`), `src/core/voxel_world.{h,cpp}` (`loosened` signal, `drain_loosen`, enqueueing in `do_edit` and `apply_chem_changes`, far-level mirror), `src/selftest.cpp` ("loosen").
- Paint veneer: `src/core/voxel_types.h` (`EditResult::painted`), `src/core/voxel_volume.{h,cpp}` (`Volume::paint_sphere`), `src/core/fragment_core.{h,cpp}` (`FragmentCore::paint_sphere`), `src/core/voxel_fragment.{h,cpp}` (`VoxelFragment::paint_sphere`), `src/core/voxel_world.{h,cpp}` (`VoxelWorld::paint_sphere`), `src/selftest.cpp` ("paint").
- Refining & dry-back: `src/core/chemistry/chem.h` (`REFINE_HEAT`, `REFINE_TIME`, `OIL_BURN_TEMP` raised to `900.0f`, `dried_material` and `refined_material` on `MaterialProps`), `src/core/chemistry/rules/20_wetness.cpp` (`dried` rule returning wet-formed materials to `dried_material` when dry and away from water), `src/core/chemistry/rules/55_refine.cpp` (new `refine` field and rule transitioning `refined_material` after `REFINE_TIME` at >= `REFINE_HEAT`), `src/core/voxel_materials.{h,cpp}` (`chem_dried_material`, `chem_refined_material`), `src/selftest.cpp` ("chemistry refine and transitions").
- Spawned fragments: `src/core/fragment_core.{h,cpp}` (`FragmentCore::ball`), `src/core/voxel_world.{h,cpp}` (`VoxelWorld::spawn_sphere`, a detached material sphere that never writes terrain), `src/selftest.cpp` ("fragment ball").
- One-way elements: `src/core/chemistry/chem.h` (`Element::only`), `src/core/chemistry/sim.cpp` (`write_element` leaves a field that is already past the target on the protected side), `src/core/voxel_world.{h,cpp}` (`add_element_box` takes `only`: 1 raises only, -1 lowers only, 0 both), `src/selftest.cpp` (element checks), `README.md` (one line showing `only`). Weather's heat and cold use it.
- Loosening dry run: `src/core/fragment_core.{h,cpp}` (`loosen_dry_run`: the scan and flood of `LoosenQueue` over the box a dig of a ball would enqueue, the ball taken out, returning the m3 it would cut free; changes nothing), `src/core/voxel_world.{h,cpp}` (`VoxelWorld::would_loosen(center, radius, max_m3)`), `src/selftest.cpp` (two dry-run checks in "loosen"). A chewer's refused bite uses it in place of a GDScript flood fill.
- Relic chest spots & native SDF burial: `src/terrain/city_terrain.{h,cpp}` (`CityChestSpot`, `CityTerrain::chest_spots`, `place_chests()` enforcing 14 m minimum spacing between visible chests and baking POI-matched diggable `ROCK_BLOB` SDF mounds over buried chests before `feature_ceiling`), `src/terrain/terrain_resources.{h,cpp}` (`CityTerrainGenerator::get_chest_spots()`).
- Modular voxel obstacle stamps & chest lock modes: `src/terrain/city_terrain.{h,cpp}` (`place_natural_obstacles()` placing `LOOKOUT_TOWER`, `HOLLOW_SHELL`, and `ICE_MONOLITH` stamps across POI archetypes, and `CityChestSpot::lock_mode` `0=OPEN_AIR`, `1=BURIED_MOUND`, `2=ENCASED_VISIBLE`), `src/terrain/terrain_resources.{h,cpp}` (`lock_mode` included in `get_chest_spots()`).
- Frost tuning: `src/core/chemistry/rules/25_frost.cpp` `WET_GROW` raised `2.0f -> 3.5f`, so wet cells freeze at 3.5x the dry rate and 1-2 quick Water+Frost splashes crack H3 Concrete/Brick into H1 Rubble.
- Perf (frame time): `src/terrain/city_terrain.{h,cpp}` (`query_point`): `solid()`/`material()` keep a per-thread 16 m cell cache of the near POIs and the props reaching the cell (`gather_active`/`add_poi_active`), instead of rebuilding the skyline POI list and walking every prop of every nearby POI on each probe. Toy scatter placement boot cost 1.05 s → 0.18 s; results are identical.
- Perf (frame time): `src/core/voxel_materials.cpp` (`apply_material_set`): the four 32-layer `Texture2DArray`s are prepared on a small worker pool (decompress, convert, Lanczos resize, mipmaps; images pulled on the main thread, arrays created on the main thread) and cached process-wide by texture fingerprint (`clear_array_cache()` releases them when a `VoxelWorld` dies, so no RID leaks at exit). `VoxelWorld::set_material` skips packing until a material set is present. Boot material pack ~0.9 s → ~0.25 s.
- Perf (textures): the 92 city material textures are imported VRAM-compressed (`compress/mode=2`, normal maps `compress/normal_map=1`) so `city_materials.tres` loads in ~0.16 s instead of ~1.6 s.
- Perf (flying): `src/core/voxel_world_state.h` (`thread_count()`: half the hardware threads above 8, so streaming leaves the main and render threads their cores; `need_evict`, `chem_pushed_*`), `src/core/voxel_stream.cpp` (`stream_endless` unloads for at most 2 ms a frame), `src/core/voxel_materials.cpp` (`push_chemistry_params` sends only changed values: re-setting `chem_tex` re-registered every chunk instance at 10 Hz). Measure with `tools/perf/fly.sh <label>`.
