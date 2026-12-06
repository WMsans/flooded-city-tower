# Engine copies

This project carries its own copies, so neither engine repo is touched and both versions are pinned together.

| Here | From | Commit |
|---|---|---|
| `addons/dk_voxel` | dk-voxel-engine `main` | 45e7d83 |
| `addons/tk_build`, `native` | tk-building-engine `flooded-city-addon-gaps` | e9c88a5 |

## Local changes

To update a copy, re-export it and re-apply what is listed here.

tk_build:

- `devices/device.gd`: `TkDevice.rigid_hits()`, used by `bodies_within()`; `voxel/voxel_bridge.gd`: blasts use it too; `devices/trigger.gd`: so does the plate. A shape
  query returns 64 hits at most and a dense voxel city's terrain fills them, so blasts and every device that acts on
  bodies near it found nothing; non-rigid hits are now excluded and the query asked again. A bug upstream as well.

dk_voxel:

- `src/terrain/city_terrain.{h,cpp}`: new, the city generator.
- `src/terrain/terrain_resources.{h,cpp}`: `CityTerrainGenerator`, and its registration.
- `SConscript`, `SConstruct`: one line each, compiling `city_terrain.cpp`.
- `src/selftest.cpp`: the "city generator" checks.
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
- tk_build `native/src/bond_server.cpp` `sync()` (plan 3 task 8, found by the sweep): a part freed out of an island that was not moving went unnoticed (the check ran only for islands that moved), so the island kept its shapes, colliding, and `part_from_hit()` named the freed part. Every island's parts are checked each frame now. Test: tests/test_bond_freed.gd.
