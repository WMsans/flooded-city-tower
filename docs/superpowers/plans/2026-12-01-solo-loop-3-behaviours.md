# Solo Loop 3: Behaviours Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Elements × voxel materials, carried by devices and bodies, so that any two pieces that meet are likely to do something.

**Architecture:** Voxel-level reactions are dk_voxel rule files and material properties in the local copy; game-side `ChemBody` gives devices, players and mutants the same states; devices get four shared state rules and one borrowing rule each. A sweep measures how much of the matrix is alive.

**Tech Stack:** C++17 (dk_voxel chemistry rules), GDScript, Godot 4.7.2.

**Spec:** `docs/superpowers/specs/2026-12-01-solo-loop-design.md`, section Behaviours (part 3 of 3)

## Global Constraints

Plan 1's Global Constraints apply unchanged. Also:

- A reaction belongs to a material property, a state or a device, never to a pair. No `if material == X and device == Y`.
- A piece passes a given state on at most once per tick; new bodies, blasts and welds come from a per-second budget that delays rather than drops.
- Body and device states: 10 Hz, ≤ 1 ms a frame in total, nearest first. Same cause, same result; no randomness.
- Frost: 0..1, twice as fast on wet cells, thaws in about 40 s, cancels burning, stops wet conduction.

## Review Focus

1. Feedback loops: charged steel lighting char lighting fuel beside a shock emitter — the world settles, nothing runs away (Task 8 sweep).
2. A frozen weld joining the Core, a player's raft and the tower: the Core rules still hold and thawing lets go cleanly (Task 6).
3. A device borrowing from a piece that burns, shatters or splits in the same tick (Task 5).
4. Frost and fire applied to the same cells at once, and cells at chunk and fragment borders (Task 1).
5. Everything at once: 60 climbers, 300 parts burning or frozen, the frame target still met (Task 8).

---

### Task 1: Frost in the voxels

**Files:**
- Create: `addons/dk_voxel/src/core/chemistry/rules/25_frost.cpp`
- Modify: `addons/dk_voxel/src/core/chemistry/chem.h`, `rules/30_fire.cpp`, `rules/40_charge.cpp`, `core/voxel_materials.{h,cpp}`, `core/voxel_world.cpp` and `core/voxel_fragment.cpp` (`get_chemistry` gains `frost`; `impact`), `voxel_terrain.gdshaderinc`, `src/selftest.cpp`, `ENGINE_VERSIONS.md`
- Test: `selftest.cpp`, `tests/test_frost.gd`

**Interfaces:**
- Produces: field `frost`; element key `frost`; `get_chemistry()["frost"]`; `VoxelMaterialDef.frozen_shatter_impulse: float` (0 = `shatter_impulse` applies), `frosted_material: int` (−1 none), `frosted_needs_wet: bool`, `soak: float` (kg of water per kg at wetness 1, default 0), `soaked_material: int` (−1 none), `shock_delta: float` (0 = never).

Rule: frost relaxes 0.025/s; heat above 5° melts it at 0.2/s per 50°, adding what melts to wetness; a `frost` element's pull is doubled on cells with wetness > 0.3; reaching 1 consumes wetness; frost > 0.3 blocks ignition and puts out burning; conduction in `40_charge` uses `wetness * (1 - frost)`; at frost ≥ 1 a material with `frosted_material` transitions (only if it was wet when `frosted_needs_wet`); wetness > 0.95 for a material with `soaked_material` transitions. `impact` on a cell with frost > 0.5 compares against `frozen_shatter_impulse` when set. Frost crosses contacts (`DKV_CHEM_CONTACT`, pulled at 0.3/s when the source is > 0.5). Frost tint in the shader for terrain and fragments.

- [ ] **Step 1:** Failing selftest checks: a frosted dry cell reaches 1 in t, a wet one in ≤ 0.6 t, consuming its wetness; thaw in 35–45 s leaves wetness; a burning frosted cell goes out; a wet steel–puddle–steel path conducts, and does not when the puddle is frosted; simultaneous frost and fire elements settle to the same result whatever the thread count; frost crosses a fragment contact and a chunk border; a world with no frost has an unchanged `DEMO_WORLD_HASH` and unchanged tick cost (± noise).
- [ ] **Step 2:** Implement; `addons/dk_voxel/build.sh --release --test` → no FAIL. `tests/test_frost.gd`: frozen steel breaks at an impulse that leaves warm steel whole; `Surface.is_slick` on frosted timber; frozen fuel survives a fire that blasts thawed fuel; wet frozen concrete becomes rubble and dry does not; permafrost thaws to rubble. → `0 failed`.
- [ ] **Step 3:** Commit `feat: frost`.

### Task 2: Thermal shock, soaking, and the material row values

**Files:**
- Create: `addons/dk_voxel/src/core/chemistry/rules/26_thermal_shock.cpp`, `tests/test_elements.gd`
- Modify: `game/materials/city_materials.tres`, `game/physics/buoyancy.gd`

**Interfaces:**
- Produces: thermal shock (a cell whose temperature falls by more than its `shock_delta` in one tick is removed, as a break); material values filling every cell of the spec's elements × materials table; `Buoyancy` adds `soak × wetness × dry mass` of weight.

Values: `shock_delta` glass 250, concrete 500; `frozen_shatter_impulse` steel 4000, timber 2500, rubber 400, glass 10, foam 60, char 5; `soak` foam 20, timber 0.4, concrete 0.05; rubble `soaked_material` sludge, `frosted_material` permafrost; concrete and broken concrete `frosted_material` rubble, `frosted_needs_wet`; water boils away above 100.

- [ ] **Step 1:** Failing `tests/test_elements.gd`: one check for each non-"nothing much" cell of the spec's elements × materials table for fire, water, electricity and frost (wind is Task 4), each measured as a change of material, state, mass, friction or break against an untouched control.
- [ ] **Step 2:** Implement. → `0 failed`. Commit `feat: element reactions of every material`.

### Task 3: States on bodies, and elements meeting

**Files:**
- Create: `game/behaviours/chem_body.gd`, `game/behaviours/budget.gd`, `game/behaviours/steam.gd`, `tests/test_chem_body.gd`
- Modify: `game/mutants/climber.gd`, `game/player/player.gd`, every `game/devices/*.tscn`

**Interfaces:**
- Produces: `class_name ChemBody extends Node` (child of a body): `burning`, `wet`, `charged`, `frozen` (0..1), `func add(state: StringName, amount: float) -> void` (applies the cancel/double/melt rules), `func touch_sources() -> Array`, `signal changed(state: StringName, value: float)`.
- Produces: `Budget.ask(kind: StringName, do: Callable) -> void` with per-second caps: blasts 20, new bodies 30, welds 20, steam 20.

Both ways: each 0.1 s it reads voxels at up to 4 contact points (`Surface.read`) and body states of bodies it touches, then writes small elements (radius 0.4, 0.15 s) where its own state is > 0.3. Flesh: burning 8 damage/s once dry, wet 1 at spawn, charge > 0.3 stuns 3 s and passes to the next wet body in contact, frozen ≥ 1 becomes a rigid statue (`STUNNED`, shatters on a blow ≥ 200 N·s).

- [ ] **Step 1:** Failing tests: wet 1 + burning 1 → both 0 and one steam burst that pushes a crate up and scalds; burning + frozen → wet; wet + frozen doubles; a burning climber lights dry timber, not wet; charge runs through 5 touching wet climbers and not through dry ones or rubber; a frozen climber thrown at a wall shatters; a thrown burning climber lights where it lands; 100 bodies cost ≤ 1 ms a frame.
- [ ] **Step 2:** Implement. → `0 failed`. Commit `feat: states on bodies`.

### Task 4: Wind

**Files:**
- Create: `game/behaviours/wind.gd`, `tests/test_wind.gd`
- Modify: `game/devices/fan.tscn`

**Interfaces:**
- Produces: `class_name WindCone extends Node3D`: `strength`, `length` 8, `angle` 20°, `carry: Dictionary` (element values blown, filled by plan Task 5's fan), applied at 10 Hz.

Each tick: pushes bodies by area ÷ mass (foam flies, timber drifts, steel stays); dries wetness it blows over (0.2/s) and, near a wet source, wets what is downwind; a burning cell in the cone offers fire at 2 cells downwind; frost reaches 50% further; smoke and dust particles move; rubble raises dust.

- [ ] **Step 1:** Failing tests: foam blown 5 m, steel < 0.1 m; a timber fire spreads downwind faster than upwind; wet timber dries in the cone; water spray wets 3 m downwind; frost element reaches 1.5× as far; each wind cell of the spec's table has a check.
- [ ] **Step 2:** Implement. → `0 failed`. Commit `feat: wind`.

### Task 5: Devices: shared states and borrowing

**Files:**
- Create: `game/behaviours/device_states.gd`, `game/behaviours/borrow.gd`, `game/behaviours/borrow/*.gd` (one per device row), `tests/test_device_states.gd`, `tests/test_borrow.gd`
- Modify: `game/devices/*.tscn`

**Interfaces:**
- Produces: `class_name DeviceStates` on every device (charged → forced on; hot (> 250°) → ×1.5 output, ×3 wear, heats its glued piece; frozen → ×0.5 output, stored half released on thaw; wet → leaks charge), through `TkDevice` properties only.
- Produces: `class_name Borrow extends Node`: `func source() -> Dictionary` (`{part, material: int, state: Dictionary}` of the piece it is glued to or that touches its mouth, the larger contact winning), and one subclass per row of the spec's borrowing table.

Stored frozen output is capped at 5 s worth. `Borrow.source()` is resolved at use time and tolerates a freed or split part (then: no source).

- [ ] **Step 1:** Failing tests: a fan charged through a steel beam runs while its switch is off; two state rows per device for all 14; fan blows fire, frost and wet at its back out of its front; cannon fires a ball of its glued piece's material and state and digs it out of that piece; a time bomb throws pieces of its glued part; spring on rubber throws ≥ 1.5× as far as on steel and shatters off glass; balloon rises over a hot steel plate, sinks over frost; rocket lights what is behind and burns longer glued to fuel; wheel of steel sparks, of ice slips; emitter pressed to steel fills the whole piece; trigger fires on its piece becoming wet, frozen, charged, burning or loaded; hover plate holds only while its steel piece is charged; a frozen stabilizer locks its angle; the stick's button pulses every device; the glued piece burning away mid-use raises no error; charging any of these near the Core still cannot move it.
- [ ] **Step 2:** Implement. → `0 failed`. Commit `feat: device states and borrowing`.

### Task 6: Physics that joins pieces

**Files:**
- Create: `game/behaviours/contact_rules.gd`, `game/behaviours/magnet.gd`, `game/behaviours/freeze_weld.gd`, `game/behaviours/sight.gd`, `tests/test_contacts.gd`

**Interfaces:**
- Consumes: `BondServer.part_contact`, `Surface`, `Budget`.
- Produces: `ContactRules` (sparks from fast steel scraping: ≥ 3 m/s tangential, an element of temperature 400 and fire_strength 1 for 0.1 s; rubber static), `Magnet` (charged steel ≥ 0.5 pulls loose steel within 4 m, releases below), `FreezeWeld` (two wet, frosting surfaces in contact → `bonds.bond`, marked; unbonded when the frost melts; never with the Core unless the other build is anchored), `Sight.blocked(from, to) -> bool` (smoke and dust, for climbers).

- [ ] **Step 1:** Failing tests: a steel slab dragged along concrete at 4 m/s lights fuel, timber does not; a charged steel plate lifts a loose steel bar and drops it when discharged; rubber blocks a charge and gives a held charge on touch; two wet slabs pressed together under a chiller weld and let go after thaw; frozen to the tower, a raft's Core still cannot be moved; climbers behind smoke lose the player; 500 blasts asked for in one tick are all delivered, at most 20 a second.
- [ ] **Step 2:** Implement. → `0 failed`. Commit `feat: sparks, magnets, ice welds, smoke`.

### Task 7: Swarm rebalance

**Files:** Modify `tests/test_swarm.gd`, `game/mutants/swarm.gd`

- [ ] **Step 1:** Re-run bot A and bot B; add **bot C** (bot B's tower plus a steel floor with a charged beam and a chiller) which must win with ≥ 30% fewer climbers reaching the Core than bot B. Retune numbers until A loses and B and C win on 3 seeds. Commit `balance: swarm with elements`.

### Task 8: The sweep

**Files:**
- Create: `tests/sweep.gd`, `docs/sweep-report.md`
- Modify: `benchmarks/bench_city.gd`

**Interfaces:**
- Produces: `tests/sweep.gd`: every element × material × (dry, wet, frozen); every device × material × state × (touch, glue, reach); every material × material by touch. Each cell compares with the pieces apart (material, state, velocity, bond, mass, wear, break); writes `docs/sweep-report.md` (alive/dead per table, dead cells listed). Fails on an error, kinetic energy growing for 5 s after inputs stop, or a budget breach.

- [ ] **Step 1:** Write it, run it, and read the dead cells. Where a dead cell is dull, strengthen the general rule or a material value; never add a pair. Repeat until ≥ 70% of cells are alive.
- [ ] **Step 2:** Extend the benchmark with 60 climbers, 300 parts (100 burning, 100 frozen, 100 charged): p99 ≤ 16.7 ms. Fix what misses.
- [ ] **Step 3:** Play three runs. Add findings to `docs/playtests/2026-solo-loop.md`. Commit `feat: behaviour sweep`. Report to the creator.
