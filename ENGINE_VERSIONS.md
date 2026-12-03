# Engine copies

This project carries its own copies, so neither engine repo is touched and both versions are pinned together.

| Here | From | Commit |
|---|---|---|
| `addons/dk_voxel` | dk-voxel-engine `main` | 45e7d83 |
| `addons/tk_build`, `native` | tk-building-engine `flooded-city-addon-gaps` | e9c88a5 |

## Local changes

None to `addons/tk_build` or `native`. To update a copy, re-export it and re-apply what is listed here for dk_voxel:

- `src/terrain/city_terrain.{h,cpp}`: new, the city generator.
- `src/terrain/terrain_resources.{h,cpp}`: `CityTerrainGenerator`, and its registration.
- `SConscript`, `SConstruct`: one line each, compiling `city_terrain.cpp`.
- `src/selftest.cpp`: the "city generator" checks.
- `water/scene_color_effect.gd`: returns early with no RenderingDevice (headless), as the cel and underwater effects do.
- `src/terrain/city_terrain.h`: `CITY_GLASS` (24) appended, matching `game/materials`; the generator places none.
