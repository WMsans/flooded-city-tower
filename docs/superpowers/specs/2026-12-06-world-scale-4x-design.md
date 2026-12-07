# World Scale 4× & Anchored Chests — Design (short)

Source: design conversation on 2026-12-06. **(user)** = decided by the creator; **(my call)** = filled in, open to correction.
Builds on [archipelago-poi-city](2026-12-02-archipelago-poi-city-design.md) and [poi-detail-and-dense-scatter](2026-12-02-poi-detail-and-dense-scatter-design.md).

## Intent

The world reads as a toy next to how fast the player moves (sprint 8 m/s, climb 5.5 m/s, jump 9). Buildings and
landmarks should feel gigantic, distant masses on the horizon the way PEAK's islands do. Reward chests also fall
off the curved rock and foliage tops they spawn on.

## Goals

- **Everything 4× (user):** every overall size and distance in the city: POI footprints and heights, the ring radii
  POIs are placed at, gaps between POIs, floating-island altitudes, the skyline filler buildings (size, height,
  pitch, spawn-basin radius), and the ridge-field noise scale. Spires land at ~620–820 m tall; the map reaches ~2 km.
- **Details keep their size (user):** window pockets, floor bands, hull ribs, merlons/battlements, truss bays, collar
  ring spacing, crag noise, setback steps, thrown-on prop sizes. They repeat 4× more often instead of growing.
- **Chests are anchored when spawned (user):** a crate is frozen on spawn, so it cannot drop or roll. It still opens
  by hand and still bursts on a hard blow.

## Non-goals / anti-goals

- Not scaling the player-scale things: spawn foundation and its clear zone, sea bed depth, ship waterline, flood rise,
  crates, drums, slabs, the Core (my call).
- No change to day/night length or player movement.
- Failure even if it "works": windows or details visibly bigger; giants cut off at the top or popping in; the near
  islands out of reach in one day; big faces left bare.

## Approaches

1. **One `WORLD_SCALE = 4.0` constant** multiplied into every macro size/distance in `city_terrain.cpp`, detail
   constants untouched. One pass to sort each number into "size" or "detail", then a single knob for retuning. **Picked (user).**
2. Hand-edit every macro number ×4. Slightly smaller diff, no knob: retuning to 3× or 5× redoes the work.
3. Evaluate the generator at `p / 4`. Tiny diff, but scales windows and details too: ruled out by the user.

## Design

- **Generator (`addons/dk_voxel/src/terrain/city_terrain.cpp`):** `WORLD_SCALE` applies to the `try_place` radius,
  size, base-y (floating islands) and height ranges; `SEA_GAP`, `FLOAT_GAP`, `BLDG_FROM`, `BLDG_PITCH` and its
  jitter, the skyline width/height formula and `poi_margin`; the ridge-field noise periods (145, 68) and the
  spawn-ramp distance (90); ruin-cluster sub-building footprints; macro bounds padding where it covers macro lean
  and cantilever (the skyline lean pad already scales with height). Ship base stays at the waterline (-4 m), and
  `FOUNDATION_*` and the foundation clear zone are unchanged.
- **Thrown-on props (my call):** sizes unchanged; cluster *counts* scale with the surface they cover (≈ `WORLD_SCALE²`
  for faces, `WORLD_SCALE` for edge chains like rubble skirts), so density per square metre stays at today's level.
  Per-block prop culling already limits per-voxel cost to local density.
- **Spawn points:** the y bands in `spawn_points` (`min_y` 20/40/12, spire `crown_y - 18`) scale with the POIs they
  sit on; the 3 m spacing between points does not. The 112 candidate tries may need raising for 16× larger tops.
- **View (my call):** raise `far_levels` and the viewer's `vertical_view_distance` until spire tops and the far
  giants draw from spawn. Expected `far_levels` 5 (reaches ~4 km horizontally). Measure with `benchmarks/bench_city.gd`.
- **Chests (`game/world/loot.gd` `_spawn`):** set `freeze = true` on the crate. The Keeper only unfreezes bodies it
  froze itself (`kept_frozen` meta), so the anchor holds.

## Left to the builder

- Which existing tests assert old sizes or distances (`tests/test_city.gd`, `test_world.gd`, `test_sweep.gd`), and
  updating them to the new scale.
- Exact far-level and view settings, against a benchmark run before and after.
- Whether the Ultra Hand can lift an anchored crate. If not, decide whether grabbing should unfreeze it.
