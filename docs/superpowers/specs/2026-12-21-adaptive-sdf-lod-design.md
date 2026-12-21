# Adaptive SDF far-field LOD — design

Replaces the far-field half of `addons/dk_voxel`'s LOD system (the coarse `Volume` copies in `voxel_far.cpp` and the
generator's cell-size branches in `city_terrain.cpp`). **(user)** marks the creator's decisions, **(my call)** the
author's, each open to correction.

## Intent and why

Past the near field's 128 m view radius, every building is a blank box: `CityTerrain` generates far chunks by being asked
for voxels at 2, 4, 8 and 16 m cells, and `add_solid_building` returns a simplified shell instead of carving the window
grid whenever `cell > 1.5f`. The creator wants the real window geometry to show at distance without the LOD being a
hand-written coarse version of the generator.

The chosen approach is **adaptive octree Dual Contouring (DC) over the analytic SDF**. The generator defines the city once,
at full fidelity, as a signed distance function. The far mesher samples that SDF through an octree, subdividing only where
the QEF error needs it and collapsing flat or empty cells; no generator code knows about any LOD level. This follows the
error-driven DC family (Ju et al., Manifold DC, `isomesh`) rather than Voxy's mip chain: Voxy halves spatial resolution per
level and stays readable because every coarse Minecraft voxel keeps its block texture and model; our windows are carved
geometry, so only an error-bounded octree keeps them as geometry.

## Decisions

| | Decision | |
|---|---|---|
| LOD mechanism | Adaptive octree Dual Contouring sampling the analytic SDF directly, for far chunks | user |
| Detail at distance | Real window geometry is preserved as geometry wherever the far leaf can resolve it; window size/pitch is never enlarged or hand-scaled to survive coarse cells. The octree leaf shrinks toward a pixel footprint with distance (L1 1 m, L2 2 m, L3 4 m, L4 8 m) | user + my call |
| Generator | Reduced to one cell-independent SDF (distance + material); every runtime `cell`-driven geometry gate and `far_visible` filter is deleted | my call |
| Near field | Unchanged: uniform 0.5 m `Volume`, existing mesher, collision, edits and chemistry | my call |
| Far levels | Keep the existing 4 levels, 16-cell chunk grids (32/64/128/256 m), reach doubling, and split/hide hand-over; each level's old cell size (2/4/8/16 m) becomes its **largest** leaf cell, not its sampling cell | my call |
| Per-level detail | Leaf/budget table L1 1 m / 0.02 m², L2 2 m / 0.02 m², L3 4 m / 0.05 m², L4 8 m / 0.05 m²: windows stay real out to ~512 m; beyond that the adaptive octree simplifies sub-pixel detail automatically | my call |
| Far chunk jobs | One worker job builds the adaptive mesh straight from the SDF; far chunks no longer keep a `Volume` | my call |
| Far edits | None: the game never edits terrain in the far field, so `do_edit`/paint no longer mirror into far levels and the adaptive sampler reads the pure city SDF | user |
| Other generators | A generator that does not provide an SDF keeps the existing coarse far path; `CityTerrain` is the first SDF generator | my call |
| Seams | Adjacent far chunks derive the same boundary-cell subdivision from the SDF on their shared face; skirts stay for near/far and level boundaries | my call |

## Goals

1. Buildings beyond 128 m show the carved window grid as real geometry wherever the geometry is resolvable on screen
   (the detailed L1/L2 range, 128–512 m); outer levels coarsen sub-pixel detail automatically by their leaf/pixel
   footprint instead of hand-authoring coarse geometry.
2. The generator has one definition of the city: no runtime `cell > 1.5f`, `cell <= 1.5f`, `far_visible` or equivalent
   LOD branches in geometry or material.
3. The near field's meshes, collision, chemistry, dig/spray edits and save behaviour are unchanged.
4. Far chunk streaming keeps working: async generation, distance priority, split/hide without holes, no cracks between
   same-level chunks.
5. The game still holds its 60 fps / 1080p frame gate with far data present, or the benchmark states the real cost.

## Non-goals

Rewriting the near mesher or volume; rendering far terrain by raymarching an SDF; changing materials, the shader or the cel
look; far-chunk collision, chemistry or saves; persisting far edits after a chunk unloads (already untrue today); LOD for
`DemoTerrain`/`LevelTerrain` beyond leaving their existing path standing; water meshing in far chunks.

## Anti-goals

- **Any LOD branch in the generator.** A far-specific window pitch, scale, simplified shell or feature cull is the problem
  being removed, not an acceptable implementation detail.
- **Window geometry enlarged to survive sampling.** The grid must keep its physical size and proportions.
- **A fake far look.** No window textures, normal maps, impostors or screen-space pattern standing in for geometry.
- **Cracks or holes at chunk or level boundaries** hidden by making chunks overlap or by culling near chunks early.
- **Silent detail loss for speed.** The per-level leaf/budget table is the documented trade-off; any further coarsening
  to meet the frame gate must be reported, not hidden.

## Constraints

Godot 4.8; GDScript for game logic, C++ inside the project's `addons/dk_voxel` copy only, with local changes recorded in
`ENGINE_VERSIONS.md`; core meshing code stays Godot-free and is covered by `src/selftest.cpp`; `CityTerrain` is a pure,
thread-safe function of seed and position; worker jobs must not touch Godot objects; 60 fps at 1080p on an Apple M1 with
the existing benchmark gate; near cell size is 0.5 m; the city's `WORLD_SCALE` and current building window dimensions
(4.0 m bay pitch, 4.4 m floor pitch, 2.76 × 3.0 m openings, 2 m deep pockets, 1.24 m mullions) stay as they are.

## Approaches

1. **Adaptive octree DC from the analytic SDF (chosen).** The generator becomes one SDF; far chunks build an error-bounded
   octree and Dual Contouring mesh from it. Real geometry survives because QEF error forces subdivision wherever the
   window grid breaks a plane, while flat facades, rock and air collapse to large cells. Reuses the existing DC
   materials, normals, AO, mesh upload, and far streaming/handover machinery. Price: a new adaptive sampler and mesher in
   the C++ core and real cost for retained geometry.
2. **Coarse waffle geometry scaled to the cell (rejected).** Carve cell-sized windows in the generator's far branch. Small
   and safe, but it changes window size and pitch per level — exactly the compromise the creator rejected — and still
   leaves a hand-written LOD in the generator.
3. **Voxy-style mip hierarchy with appearance retention (rejected).** Mip the voxel data automatically and keep facade
   material/texture through levels. Works well for Minecraft's block models, but ours are carved pockets; without geometry
   it would need a material/detail-texture stand-in, which is a fake far look, and mips still halve resolution each level.
4. **Sparse SDF bricks with raymarching, Claybook/Dreams style (deferred).** A generic, SDF-native continuous LOD, but it
   replaces the Godot rendering path and is a much larger project; revisit only if the DC path cannot meet the budget.

## The design

### 1. The city as one SDF (`city_terrain.{h,cpp}`, `terrain_resources.{h,cpp}`)

`CityTerrain` gains a sampling entry point used by both the near voxelizer and the far adaptive mesher:

- `SdfSample { float distance; uint8_t material; }` — `distance` is signed in metres (negative solid), the zero level set
  is the real surface, and `material` is the nearest solid's material when within the detail band. The **existing field
  stays the definition of the city and the near reference**: near voxels are quantized from the same values as today, so
  no near polygon changes.
- The existing field is a min / smooth-union of primitives (scaled ellipse radii, noise, smooth blends), not a
  guaranteed metric distance: its slope can exceed 1 and it can overestimate distance to the zero set. So the SDF query
  also returns a **conservative lower bound** on the distance from the sample point to the zero set (derived from the
  field's construction or a conservative Lipschitz/error margin — builder's call), and only that bound is used to prune.
  Inside the detail band the bound is the field's distance divided by the safety factor and minus the band's error
  margin — not a blanket 2 m penalty; outside the detail band the cheap enclosing shape gives a coarse bound that is
  still a lower bound on distance to the true zero set. The test for skipping a cell is `min corner bound >
  cell diagonal` (and the solid-inside counterpart), with no additional constant added.
- The generator is evaluated through a chunk-scoped sampler that caches the POI/prop lists overlapping the chunk (the same
  AABB culling `generate_block` already does) so a worker does not rescan every POI per sample. Each POI's ~500 scatter
  props are indexed by a reach-box grid + BVH: `sample()` full-evaluates only props whose reach box contains the point,
  keeps the original macro→carves→adds merge order, and substitutes a conservative lower bound for skipped props
  (measured ~8.6→2.7 µs/sample, field/material unchanged). The sampler is per chunk, const, and deterministic.
- Prop scatter layout keeps its construction-time legacy probe (`PROBE_CELL = 2.0`, `PROBE_NEAR_CELL = 0.5`) so prop
  positions on fixed seeds stay byte-identical; that probe is not part of the runtime SDF and is used only while the
  `CityTerrain` layout is built.
- **Delete every cell-dependent geometry gate.** The `if (cell > 1.5f)` shell branch in `add_solid_building`, all
  `cell <= 1.5f` detail gates (buildings, walls, ships, spires, floating islands, islands, docks, cranes, glass panes,
  carved holds, merlons, overgrowth, crag noise), the `cell > 2.0f`/`cell <= 2.5f` variants, `far_visible` prop filtering
  and the cell-based early-out thresholds all go. Early-outs become fixed constants matching today's 0.5 m detail band
  (or the conservative SDF band); when an early-out skips fine detail it must still leave the coarse surface distance in
  the result so pruning cannot miss a feature. The near 0.5 m output is the reference: where a fixed constant replaces
  `cell * k` from the 0.5 m path, the result should match today's near geometry.
- `voxel_at`/`generate_block` for the near volume call this SDF and quantize the distance to the existing `Voxel` density
  at 0.5 m. `solid()` and `material()` use the SDF sign and material. `is_solid_lod(pos, cell)` and `material(pos, cell)`
  stay callable for the game/tests but ignore `cell`; the far-LOD parity check in `selftest.cpp` is replaced by
  cell-independence and SDF-sign checks.
- Core interface: `Generator` gains an optional SDF query (a virtual returning support + sample, or a separate
  SDF-capable interface — builder's call). `CityTerrain` implements it; `CityTerrainGenerator` forwards it. Generators
  without it keep the existing coarse far path.

### 2. Adaptive octree Dual Contouring (`adaptive_mesher.{h,cpp}` in core)

A Godot-free mesher next to `voxel_mesher.cpp`, sharing its math (QEF vertex, material accumulation, sharp-normal split,
AO, `MeshData` layout):

- **Input**: a chunk AABB, the level's largest cell size `C` (2/4/8/16 m), minimum leaf 0.5 m, a QEF error budget, and
  the SDF callback. Output: a `MeshData` in the same chunk-relative format as the existing mesher, so `upload_chunk` and
  the material shader need no changes.
- **Octree build**: start from the level's regular `C`-sized root cells; evaluate corner SDF samples and their
  conservative bounds; prune a cell as empty or fully solid when the bound proves no surface can cross it (`min corner
  bound > cell diagonal` and the inside/outside counterpart); subdivide surface cells while the cell is above the minimum
  leaf and either the summed QEF error exceeds the budget, a sheet/weld ambiguity exists, or the sign pattern is
  ambiguous. A leaf that satisfies the error budget becomes one DC vertex. Window pockets, mullions and floor slabs keep
  producing error and therefore refine down until they are represented; flat walls, rock faces, sea bed and empty air
  collapse to large cells. The existing near mesher's octree collapse is the uniform-grid cousin of this step.
- **Leaf geometry**: edge crossings and normals come from the SDF samples and corner gradients, as `mesh_chunk` does;
  QEF solve clamped to the cell; the two heaviest materials with blend weight; AO from nearby sampled occupancy;
  sharp-face normal splitting and the "two facing surfaces must not weld" check. Vertices are snapped as today so any
  border samples match bit-exactly.
- **Cracks and seams**:
  - within a chunk, standard adaptive DC: quads are emitted on minimal sign-changing octree edges, with hanging faces
    joined to the coarser neighbour cell's vertex.
  - between same-level chunks, each chunk face's subdivision is derived only from SDF samples on that face (a
    deterministic 2D quadtree under the same error rule) and interior octree cells are balanced 2:1 to it. Two
    neighbouring chunks evaluate the same SDF on the same face and therefore produce identical border cells without
    communicating.
  - between near/far and between far levels, keep the existing split/hide hand-over and `add_skirts` behaviour.
- **Budget**: each far level picks its finest leaf and QEF error from its typical distance, so leaves track a pixel
  footprint while still resolving the window grid at L1/L2: L1 (128–256 m) 1 m / 0.02 m²; L2 (256–512 m) 2 m / 0.02 m²;
  L3 (512–1024 m) 4 m / 0.05 m²; L4 (1024–2048 m) 8 m / 0.05 m². These live in `voxel_stream.cpp`'s far SDF worker;
  the mesher itself takes them as options. Measured on seed 7 with all four levels: ~5.4 M total scene triangles
  (near ~0.5 M), ~7.5 s to quiet in a rendered window, 720p p99 8.7 ms on the RTX 4070 laptop. Raising L3 to 2 m leaves
  window pockets slightly crisper at ~600 m but costs ~9.3 M triangles and ~17.5 s to quiet; that trade-off is measured,
  not guessed.

### 3. Far field and streaming (`voxel_far.cpp`, `voxel_stream.cpp`, `voxel_world.{h,cpp}`, `voxel_world_state.h`)

- `WorldState::FarLevel` loses its `Volume`; it keeps the level's cell/root size, chunk map and `streamed_at`. Level `k`
  chunk extents and reach (`view_distance * 2^k`, chunk = 16 root cells) do not change, so all existing streaming,
  priority, split/hide, visibility-error checks and near-field hand-over logic stay.
- A far chunk is queued directly for one mesher job (adaptive octree build + DC from the chunk's SDF sampler). The
  separate far generate stage, `neighbors_generated` gate and far-volume storage go; the job returns emptiness or a
  `MeshData`, applied through the existing `upload_chunk` path. `Chunk.lod` keeps marking "meshed" for the split logic.
- Every far level samples the same SDF; the level's root size/chunk extent/reach and its leaf/error entry in the table
  above are what differ. Levels 1–2 keep the window grid as geometry; levels 3–4 automatically simplify sub-pixel detail.
  Empty/solid chunks are classified cheaply before sampling (`Generator::uniform_region` / `SdfSampler::uniform_region`),
  cutting ~18 k streamed far chunks to ~2.6 k content chunks around spawn, and SDF far jobs carry a priority bias so
  near-field chunks always stream first.
- **Far edits**: none. The game's edits (dig, spray, explosions, chemistry, erosion) happen within the near field and
  never matter to visible far chunks, so `do_edit`, `paint_sphere` and chemistry stop mirroring into far levels. Far
  chunks always mesh the pure city SDF; chemistry/erosion stay near-only as they already do.
- Non-SDF generators keep the old far-volume path unchanged.
- Near field code paths (`Volume`, `mesh_chunk`, `scan_chunk`, collision, chemistry) are untouched.

## Risks to check by hand

- **Triangle and memory cost.** Keeping every window as geometry out to the last far level is far more triangles than
  the current coarse boxes. Measure far chunk triangle counts, worker job times and the 1080p frame gate on the M1.
  Tune the error budget and job scheduling by measurement; if the target cannot be met without hiding windows, report
  the numbers instead of raising the budget silently.
- **Generator sample cost.** Adaptive meshing evaluates the analytic city at many more points than the near lattice in
  dense areas. Cache active POI/prop lists per chunk/column, keep the evaluator allocation-free on worker threads, and
  profile skyline-heavy chunks.
- **Pruning correctness.** A cell skipped by a wrong distance bound punches a hole in a building. The SDF's conservative
  band contract and `E` padding must be enforced by tests on thin walls, mullions and floating islands.
- **Seam cracks.** Same-level chunk borders and near/far boundaries must be crack-free; test adjacent chunks and inspect
  a far viewpoint. A skirt hiding a large hole is a failure.
- **Near-field regression.** Removing cell gates must not change the near 0.5 m city. Diff block outputs against the
  current generator on fixed seeds as part of the selftest before deleting the old branches.
- **Far-edit regression check.** Removing far edit mirroring means a crater made near the player is not shown by a far
  chunk that later comes into view from a distance. The user has accepted this; keep it out of the adaptive sampler.

## Done means

- Buildings at 128–512 m (far levels 1–2) draw the carved window grid; a 150 m screenshot shows windows on skyline
  buildings instead of blank shells, and the 600 m view is checked too.
- `CityTerrain` has one cell-independent runtime SDF; no `cell`-driven geometry/material LOD branch and no `far_visible`
  remains in the field functions (the construction-time scatter probe is documented above).
- Core selftest covers: cell-independence and conservative SDF bounds; adaptive mesher collapsing a flat plane; a window
  facade refined from a coarse root with real recessed pocket geometry; adjacent-chunk boundary agreement; determinism
  and thread parity. The headless Godot suite and `tests/run.sh` pass, with `test_city` updated for the cell-independent
  `is_solid_lod`.
- Near meshes are unchanged on fixed seeds; near collision, dig/spray and chemistry behave as before.
- `benchmarks/bench_city.gd` runs and its numbers are reported; `ENGINE_VERSIONS.md` lists the dk_voxel changes
  (`city_terrain`, `adaptive_mesher`, `terrain_resources`, `voxel_far`, `voxel_stream`, `voxel_world`, `voxel_world_state`,
  `selftest`).

## Left to the builder

The exact C++ SDF interface and chunk-sampler caching; how the conservative distance bound is derived from the field's
primitives and blends; octree node memory layout and corner-sample deduplication; the 2:1 balance and boundary-quadtree
details; worker job sizing or splitting if one chunk's adaptive mesh job stalls the queue; and the numeric starting
values for the error budget and conservative bound, tuned against the selftest facade and the benchmark.
