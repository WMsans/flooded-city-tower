# Oil chemistry and sweep target removal — design

Source: conversation on 2026-12-05, extending [2026-12-01-solo-loop-design.md](2026-12-01-solo-loop-design.md).
**(user)** marks what the creator decided in that conversation. **(my call)** marks what the author filled in; every one is open to correction.

## Intent and why

Fuel in the solo loop today is a solid voxel material (`Mat.FUEL`) that explodes on fire or charge, gels when frozen, extends rocket burn time, and spawns as drums in `loot.gd` — but it cannot coat surfaces, spread, burn on wet ground or standing water, coat mutants, or carry a spark on the wind. Meanwhile, `dk_voxel` supports only one `liquid` material per set (already used by `Mat.WATER`), and full Noita/Minecraft-style liquid simulation is explicitly out of scope **(user)**.

Adding a voxel chemistry field **`oil`** (`0..1`) — the flammable counterpart to `wetness` — makes fuel participate in the game's multiplicative element × material × body × device loop without liquid simulation **(user)**.

Separately, the behaviour sweep ([tests/test_sweep.gd](../../../tests/test_sweep.gd)) currently fails whenever fewer than 70% of cells are alive (it sits at 62%). Most dead cells are intentional "nothing much" combinations, so the 70% pass/fail gate is a design choice rather than a standard to enforce and should be removed **(user)**.

## Goals

1. Add a first-class **`oil`** chemistry field (`0..1`) in `dk_voxel` that seeps across touching voxels (including voxel water) and fragment contacts, gels under frost, and burns hot on any surface — including wet surfaces and voxel water pools — without destroying non-flammable underlying voxels.
2. Give players concrete ways to spread and use oil in a run: fuel drums (`Mat.FUEL`) seep oil into what they touch and splatter oil when broken/blasted, and the `Bucket` can scoop oil from fuel drums or oiled ground and splash it.
3. Integrate `oil` with `ChemBody` (oiled climbers/bodies catch fire even when wet and are slick), `Surface.is_slick`, and `WindCone` (wind carries flammable vapour downwind from fuel/oil so a spark or flame further downwind flashes back to ignite it).
4. Remove the 70% alive pass/fail gate from `tests/test_sweep.gd` (and its spec requirement), keeping the sweep report and safety checks (crashes, runaway kinetic energy, budget cap).

## Non-goals

- True flowing/standing liquid simulation for fuel (Noita/Minecraft-style cellular fluids or a second `LIQUID_BIT` in `dk_voxel`) **(user)**.
- Oil slick simulation on the open flood plane (`flood_y`, which is a flat shader plane with no voxels) **(user)**.
- Adding a 5th GPU texture channel to `chem_tex` (stays RGBA8) **(my call)**.
- Changing `CityTerrainGenerator` to add new fuel pool geometry; `loot.gd` fuel drums remain the city's fuel placement **(my call)**.

## Anti-goals

- Hardcoding `Mat.FUEL` inside `dk_voxel` C++ chemistry rules. Fuel's passive oil seeping is driven by a material property (`oily` on `VoxelMaterialDef`), just like `soak` and `frosted_material`.
- Pair-specific code (`if material == X and ...`) or inventing artificial rules to pad the sweep percentage.
- Breaking `dk_voxel`'s existing selftest hashes (`DEMO_WORLD_HASH`) or tick cost when no `oil` is present in a world.
- Infinite fire loops: burning oil must consume its `oil` field and go out cleanly once spent, and wind vapour must not self-sustain fire with no source.

## Constraints

- `dk_voxel` local copy only (`addons/dk_voxel`); never edit the upstream engine repo. Record every C++ change in `ENGINE_VERSIONS.md`.
- `chem_tex` is RGBA8 (`R` = temperature, `G` = wetness, `B` = fire, `A` = charge). Oil visuals must fit within this encoding.
- Chemistry runs at 10 Hz; `ChemBody` stays within its 1 ms/frame budget at 10 Hz.
- Existing tests (`addons/dk_voxel/build.sh --release --test`, `tests/run.sh`) must remain green.

## Approaches considered

| Approach | Summary | Trade-offs |
|---|---|---|
| **1. Full `oil` chemistry field + bodies & wind vapour (picked, user)** | New `22_oil.cpp` field/rule/contact in `dk_voxel`, surface-burn support in `30_fire.cpp`, `Bucket` + drum splatter + `ChemBody.oiled` + `WindCone` vapour in `game/`. | Touches both C++ (`dk_voxel` rebuild) and 4–5 GDScript files; `30_fire.cpp` burnout path must carefully distinguish surface oil burning from underlying material burning. Keeps all rules in one unified system so oil multiplies with every material, water, frost, wind, climbers, and devices. |
| 2. Full `oil` in `dk_voxel` + drums & bucket, skip `ChemBody` & wind vapour | Same C++ field and bucket/drum splatter, no `ChemBody.oiled` or wind vapour. | Smaller and faster to ship, but leaves out oiled wet mutants and the spec's vapour-carries-a-spark wind interaction. |
| 3. Minimal C++ `oil` (wetness override only) + game-side slick fires | `dk_voxel` only lets `oil` bypass wetness on flammable materials; burning oil on concrete/steel/water is faked with GDScript flame elements. | Avoids changing `30_fire.cpp` burnout, but splits fire into two systems — oiled fragments and water pools would not carry or spread fire through contacts naturally. |

## Design

### 1. `oil` chemistry field in `dk_voxel`

- **Field (`22_oil.cpp`):** `DKV_CHEM_FIELD(oil, 0.003f, 0.001f, nullptr, nullptr)` — `0..1`, very slow relax (`0.003/s`, ~5 min) **(my call)** so spilled oil lingers long enough for a full night defense while still eventually compacting out of the active chemistry set.
- **Material property (`VoxelMaterialDef` / `MaterialProps`):** `bool chem_oily = false` (default `false`, set `true` on `Mat.FUEL` in `city_materials.tres`). An active/stirred cell with `oily` seeds `oil = 1.0` on itself and its immediate touching neighbours (same pattern as `20_wetness.cpp`'s `soak` rule). Undisturbed drums placed by `loot.gd` stay sealed (no spawn-time activation) until broken, blasted, scooped, or stirred by heat/charge/contact **(my call)**.
- **Seeping (`22_oil.cpp`):** An unfrozen (`frost <= 0.3`) cell with `oil > 0.3` raises each touching cell (solids and voxel water alike, within `in_zone`) toward `oil * 0.8` at `1.0/s` (mirroring `20_wetness.cpp`'s `seep`). Contact rule `DKV_CHEM_CONTACT(oil, 1, ...)` transfers `oil` across touching fragments/terrain when `oil > 0.3` and `frost <= 0.3`.
- **Frost gelling:** When `frost > 0.3`, `oil` stops seeping and cannot ignite (handled in `22_oil.cpp` and `30_fire.cpp`). When frost thaws below `0.3`, the `oil` remains and can seep and ignite again.
- **Interaction with `20_wetness.cpp` and `50_phase.cpp` (my call):**
  - In `20_wetness.cpp` (`drying`): when `oil >= OIL_IGNITION`, still boil/dry `wetness` whenever `temp > BOIL_TEMPERATURE` (so burning oil dries out wet timber and can light it), but **skip the `100°C` temperature clamp** so the oiled surface can reach `OIL_IGNITION_TEMP` (`120°C`) and burn at `OIL_BURN_TEMP` (`850°C`).
  - In `50_phase.cpp`: suppress `melt_temperature` transitions **only for `sim.water_id`** while `oil >= OIL_IGNITION`, so oiled voxel water burns on top without vanishing, while oiled ice, snow, and permafrost still melt normally when heated.
- **Burning (`30_fire.cpp`):**
  - **Ignition:** An oiled cell (`oil >= OIL_IGNITION`, e.g. `0.2`) with `frost <= 0.3` ignores both `sim.touches_water(...)` and `wetness >= WET_IGNITION`, and ignites at a low threshold (`OIL_IGNITION_TEMP = 120°C`, `offer >= MIN_OFFER`) even when the underlying material has `std::isnan(p.ignition_temperature)` (concrete, steel, glass, water, etc.).
  - **While burning:** If `oil > 0`, the cell stays lit even if `wetness > WET_OUT` (water does not douse an oil fire; frost `> 0.3` still puts it out). Each tick while burning with `oil > 0`:
    - Pull temperature toward `max(p.burn_temperature, OIL_BURN_TEMP)` (e.g. `850°C`) and radiate with `fire_strength` as normal (spreading fire to adjacent oiled or flammable cells).
    - Consume `oil` at `OIL_BURN_RATE` (e.g. `0.15/s`, so a full `1.0` slick burns ~6–7 s).
    - While `oil > 0`, do **not** decrement `burn` to trigger underlying voxel removal/transition on non-flammable materials (concrete, steel, water). For flammable/explosive materials (`Mat.FUEL`, timber, etc.), normal `burn` countdown still runs so fuel drums still blast and timber still chars.
    - When `oil` reaches `0`: if the underlying material is non-flammable (`isnan(p.ignition_temperature)`) or wet (`wetness > WET_OUT`), set `burn = 0` and `fire_strength = 0` without transitioning/removing the voxel. Otherwise, the underlying flammable material continues burning normally.
  - **Fragment/world API:** Expose `d["oil"]` in `VoxelWorld::get_chemistry()` and `VoxelFragment::get_chemistry()`. Allow `add_element_sphere` / `Element` to target `"oil"` automatically via the `DKV_CHEM_FIELD` registry.
- **Visuals (`voxel_chemistry.cpp`, `voxel_fragment.cpp`, `voxel_terrain.gdshaderinc`) (my call):** Pack `max(wetness, oil)` into the RGBA8 `G` channel so oiled surfaces visibly darken and turn glossy, without adding a 5th texture channel or breaking shader compatibility.

### 2. Game-side oil sources, bodies, and wind vapour

- **Drum splatter (`game/`):** Connect to `city.world.exploded` (and fuel impact/dig if appropriate) so when a `Mat.FUEL` voxel explodes or breaks, it stamps an `{"oil": 1.0}` element sphere (radius ~2.5 m, brief duration) via `Budget` so surrounding floors, walls, and water pools are coated in oil. **(my call:** wire this in a small rule node or `city_world.gd` alongside `ContactRules`/`Magnet`/`FreezeWeld` so it's decoupled from `loot.gd`.)
- **Bucket (`game/items/bucket.gd`, `game/player/interaction.gd`, `game/ui/inventory_ui.gd`):**
  - Replace `full: bool` with `contents: StringName` (`&""`, `&"water"`, `&"oil"`), keeping a `full` getter (`contents != &""`) so existing callers stay compatible.
  - `fill(city, at)`: fills `&"water"` from the flood or voxel water (as today), or `&"oil"` when aimed at / dipped into a `Mat.FUEL` voxel or an oiled surface (`chem.oil > 0.3`).
  - `splash(city, at)`: for `&"water"`, behaves as today; for `&"oil"`, applies `add_element_sphere(at, SPLASH, {"oil": 1.0}, 0.5, SOAK)` and coats nearby `ChemBody` nodes within `SPLASH` (`body.add(&"oiled", 1.0)`).
  - UI/prompts: `inventory_ui.gd` shows `"bucket (water)"` / `"bucket (oil)"` / `"bucket"`, and `interaction.gd`'s `_can_fill_bucket` checks for fuel/oil in reach as well as flood water.
- **`ChemBody` (`game/behaviours/chem_body.gd`), `Surface` (`game/world/surface.gd`), & climbing grip:**
  - `Surface.read` and `Surface.read_hit` include `"oil": chem.get("oil", 0.0)`. `Surface.is_slick` returns true when `oil > 0.3` as well.
  - `ChemBody` adds `oiled := 0.0` (0..1, decays slowly at rest, consumed while burning).
  - In `ChemBody.add(&"burning", amount)`: if `oiled > 0.2`, fire does **not** get doused by `wet` (oil burns on a wet mutant/body), and burns hotter/faster while draining `oiled`. Frost (`frozen > 0.3`) still cancels burning and prevents oiled ignition.
  - Two-way exchange: `ChemBody` picks up `oiled` from oiled surfaces (`s.oil > 0.3`) and oil bucket splashes, and smears `oil` (`0.4`, above the `0.3` slick threshold) onto touched voxels (`_give`) and touching bodies (`_to_neighbours`) **(my call)**.
  - Direct grip loss **(my call)**: `climber.gd` and `player.gd` treat `chem.oiled > 0.3` as slick even on dry walls, so splashing a climbing mutant with oil knocks it off immediately and leaves a slick, flammable trail.
- **Wind vapour (`game/behaviours/wind.gd`):**
  - When `WindCone` blows over a cell with `Mat.FUEL` or `oil > 0.3` (unfrozen), it carries flammable vapour along the cone downwind.
  - If any burning point or spark (`temperature >= 250°C` / `burning`) exists inside the downwind cone, the vapour flashes back up the cone to ignite the upwind fuel/oil source (e.g. placing a brief ignition element at the fuel/oil spot). **(my call:** implement this directly in `WindCone._blow_voxels` using the existing cone scan — no separate gas simulation.)

### 3. Behaviour sweep gate removal

- In `tests/test_sweep.gd`: remove `const TARGET := 0.7`, the `; target 70%` text in the report header, and the `check(share >= TARGET, ...)` assertion on line 63. Keep the report generation (`docs/sweep-report.md`), the budget check (`Budget.waiting() < 200`), and the runaway kinetic energy checks (`settles()`).
- In `docs/superpowers/specs/2026-12-01-solo-loop-design.md`: update the "How we know it multiplies" paragraph to note that the sweep reports alive/dead cells as a diagnostic and fails only on crashes, runaway energy, or budget breaches (no fixed percentage target).

## Testing

- **`dk_voxel` selftest (`addons/dk_voxel/src/selftest.cpp`):**
  - Oil seeps to touching cells and across a fragment contact; frozen oil does not seep and does not ignite.
  - Oiled concrete and oiled voxel water ignite and burn hot, then go out cleanly once oil is spent without removing the concrete or water voxel.
  - Oiled wet timber ignites despite wetness; frost puts an oil fire out.
  - A world with no oil has unchanged `DEMO_WORLD_HASH` and tick cost.
- **Godot headless tests (`tests/`):**
  - `tests/test_oil.gd` (new, in default `tests/run.sh`): fuel drum seeps oil and splatters oil on blast; bucket scoops oil from a drum and splashes it onto concrete/water/climber; oiled wet climber catches fire; oiled surface is slick; wind blowing from fuel/oil toward a downwind flame flashes back and ignites the fuel.
  - `tests/test_sweep.gd`: runs cleanly without failing on alive percentage (or unit-verified by inspecting the removed check).

## Left to the builder

- Exact tuning numbers: `oil` relax rate (if non-zero for compaction), `OIL_IGNITION`, `OIL_IGNITION_TEMP`, `OIL_BURN_TEMP`, `OIL_BURN_RATE`, drum splatter radius, `ChemBody.oiled` decay/burn rates, and vapour flashback reach/delay.
- Exact `Bucket` visual tint or label polish if desired.
- Whether drum splatter hooks into `city_world.gd` or a dedicated `game/behaviours/oil_splatter.gd` node.
