# Siphon-Sprayer Rewrite Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the `survive-loop` codebase into the GDD's solo game: one Siphon-Sprayer tool, sprayed rafts, live landmarks, nozzles/chambers/pressure pickups, weather fronts and three mutant roles, with tk_build and BondServer gone.

**Architecture:** A single-fragment body layer (`Bodies`) replaces VoxelBridge + BondServer; dk_voxel gains fragment growth, bounded loosening, a paint pass and missing chemistry rules in C++; everything else is GDScript on `VoxelWorld`. Delete first, then build (no compatibility shims).

**Tech Stack:** Godot 4.8, Jolt, GDScript, `addons/dk_voxel` (C++17 GDExtension, scons). Build: `tools/build.sh` (`--test` runs dk_voxel's C++ self-test). Tests: `tests/run.sh <name>` (headless; passes on `0 failed`).

**Spec:** `docs/superpowers/specs/2026-12-16-siphon-sprayer-rewrite-design.md` (implements `docs/design-docs/flooded_city_tower_gdd.md`; read both).

## Global Constraints

- Work on branch `siphon-sprayer`, created off `survive-loop`.
- Godot 4.8; game logic in GDScript; C++ only in `addons/dk_voxel`, every change appended to `ENGINE_VERSIONS.md` "Local changes".
- No voxel stress, weight or flow simulation; loosening bounded to its box.
- 60 fps at 1080p on Apple M1 (dynamic resolution); respect dk_voxel's 10 Hz chemistry tick, `TerrainDebris.MAX_PIECES`, 32-material cap.
- No names or shims from the old layer: no `bonds`, `bridge`, `part_from_hit`, anchoring, welding, hubs.
- Never teach: no hints, tutorials, prompts beyond minimal control glyphs, recipe UI.
- Solo only; state stays per `Player` (no "the player" singletons) so co-op can be added.
- Test style: `extends TestLib`, `check(ok, what)`, real city via `await city()` or `await small_world()`; one `tests/test_<name>.gd` per task named below.
- Doc comments in the repo's voice: `##` plain sentences saying what a thing does.

## Review Focus

1. **A target freed mid-hold** (a fragment burns out, is culled or splits while being siphoned or sprayed): the tool keeps working, no error. Test in Task 7.
2. **Spraying the deck at your own feet while standing on a raft**: builds onto the deck beside the player, refunds only shots that would enclose the capsule. Test in Task 9.
3. **Raft at the size/fragment budget**: further shots are refunded, nothing crashes or vanishes. Test in Task 9.
4. **Siphoning into a full chamber, or a different material into a non-empty one with no empty chamber**: nothing is taken from the world and nothing is lost. Test in Task 7.
5. **The flood rising over a landmark while a player infuses at it**: infusion stops at once and that source is dead for the run. Test in Task 11.

---

### Task 1: Bodies — the fragment ↔ body layer

**Files:**
- Create: `game/world/bodies.gd`
- Test: `tests/test_bodies.gd`

**Interfaces:**
- Consumes: `VoxelWorld` signals `fragment_split(fragment, pieces)`, `fragment_changed(fragment, result)`, `fragment_burned_out(fragment)`; `VoxelWorld.tear_sphere/tear_box/track_fragment/untrack_fragment`; `VoxelFragment.update_body(body, true)`, `VoxelFragment.impact(pos, impulse)`.
- Produces (`class_name Bodies extends Node`):
  - `var world: VoxelWorld`, `var parent: Node` (where bodies are added)
  - `signal body_made(body: RigidBody3D, fragment: VoxelFragment)`
  - `signal body_gone(body: RigidBody3D)` (emitted before the body is freed)
  - `signal touched(body: RigidBody3D, other: Node, point: Vector3, impulse: float)` (N·s, per new contact)
  - `func make(f: VoxelFragment, at: Variant = null) -> RigidBody3D`
  - `func tear_sphere(center: Vector3, radius: float, power := 0) -> RigidBody3D`
  - `func tear_box(xf: Transform3D, half: Vector3, power := 0) -> RigidBody3D`
  - `func spawn(at: Vector3, radius: float, material: int) -> RigidBody3D` — `world.build_sphere` then `tear_sphere(at, radius, 255)`: a new loose body from nothing (used by rafts on open water).
  - `func fragment_of(body: Object) -> VoxelFragment` (null for anything that is not a fragment body)
  - `func body_of(f: VoxelFragment) -> RigidBody3D`
  - `func all() -> Array[RigidBody3D]`

- [ ] **Step 1: Write the failing test** `tests/test_bodies.gd`, on a bounded world made in the test itself (`VoxelWorld` + `VoxelViewer` exactly as `TestLib.small_world()` builds them, plus a `Bodies` with `world` and `parent = _root`):
  - `tear_box` of a 1 m timber block returns a `RigidBody3D`; `fragment_of(body) != null`; `body_of(fragment) == body`; `body` is in group `kept`; `body_made` fired once.
  - `fragment_of(StaticBody3D.new())` is null.
  - Digging the body's fragment in two (`f.dig_box` through its middle) leaves two bodies, each with its own fragment; `all().size() == 2`.
  - `spawn(Vector3(2, 6, 2), 0.8, Mat.FOAM)` returns a body whose fragment's materials contain `Mat.FOAM`; the terrain density at that point is back to 0.
  - Burning a fragment out (`fragment_burned_out` from a small timber piece set alight with `add_element_sphere(..., {temperature = 900.0, fire_strength = 1.0}, 30.0)`) emits `body_gone` and frees the body (`until(30, ...)`).
  - Dropping a 1 m glass piece 6 m onto concrete emits `touched` with `impulse > 0`, and the piece shatters (its volume drops).
- [ ] **Step 2: Run it to verify it fails**: `tests/run.sh bodies` → `Parse Error` (no `Bodies`).
- [ ] **Step 3: Implement `game/world/bodies.gd`.** Bodies take the collision layer/mask, contact monitoring and `kept` group VoxelBridge gives parts today (read `addons/tk_build/voxel/voxel_bridge.gd` `make_part`, `_on_split`, `_on_contact`, `_weight` before it is deleted in Task 2, and carry their behaviour over without bonds). Shatter on contact: `fragment.impact(point, impulse)` and `world.impact(point, impulse)` when the other side is terrain, with VoxelBridge's "resting weight is no blow" rule.
- [ ] **Step 4: Run `tests/run.sh bodies`** → `0 failed`.
- [ ] **Step 5: Commit** `feat(world): Bodies, one body per voxel fragment`.

### Task 2: Delete tk_build, BondServer, devices and side-tools; rewire survivors onto Bodies

**Files:**
- Delete: `addons/tk_build/`, `native/`, `game/devices/`, `game/behaviours/borrow.gd`, `game/behaviours/borrow/`, `game/behaviours/device_states.gd`, `game/behaviours/freeze_weld.gd`, `game/physics/support.gd`, `game/items/`, `game/player/{game_hand,dig_tool,tear_tool,shove,sprayer,inventory,interaction}.gd`, `game/ui/{tear_ring,inventory_ui}.gd`, `game/world/crate.{gd,tscn}`; tests `test_{bond_freed,borrow,devices,device_states,glue,hand,engines,items,dig_spray,interaction}.gd`, `tests/hub_joint.gd`; every `tools/play/scripts/*.gd` except `selfcheck.gd` and `smoke.gd`. (`player/refused.tres`, `selected.tres` go if nothing else loads them.)
- Modify: `game/world/city_world.{gd,tscn}` (`$Bonds`/`$Bridge` → one `$Bodies`; `var bodies: Bodies`; drop `FreezeWeld` from the rules list), `game/physics/{buoyancy,cull}.gd`, `game/world/{keeper,surface,start,loot,terrain_debris}.gd`, `game/behaviours/{contact_rules,magnet,wind,chem_body,steam}.gd`, `game/mutants/climber.gd`, `game/player/player.{gd,tscn}`, `game/ui/{hud,reticle_prompts}.gd`, `game/debug/creative*.{gd,tscn}`, `game/main.gd`, `tests/lib.gd`, every remaining test that names the old layer, `tools/play/{play_lib,watchdog}.gd`, `tools/build.sh` (dk_voxel only), `ENGINE_VERSIONS.md` (drop the tk_build/native rows and their local-changes list), `project.godot` (drop input actions `grab_rip detach drop_slot rotate_hold inventory_toggle slot_1 slot_2 shove`).

**Interfaces:**
- Consumes: Task 1's `Bodies`.
- Produces: `CityWorld.bodies: Bodies`; `TestLib.small_world() -> {"world", "bodies", "viewer"}`; `Player` with no hand/tool nodes (`hand`, `hands_free()` removed); `Loot.deal()` yielding only `&"drum"` and `&"slab"`.
- Rewiring map (apply everywhere; anything not in it belongs to a deleted feature and goes with it):
  - `bridge.fragment_of(p)` → `bodies.fragment_of(p)`; `bridge.part_of(f)` → `bodies.body_of(f)`
  - `bonds.part_from_hit(collider, shape)` → `collider`; `bonds.body_of(p)` → `p`; `bonds.get_parts(p)` → `[p]`
  - `bonds.get_part_transform(p)` → `p.global_transform`
  - `bonds.is_anchored(p)` → `p.freeze`; `bonds.set_anchored(p, v)` → `p.freeze = v`
  - `bonds.part_contact` → `bodies.touched`; `bridge.part_made` → `bodies.body_made`; `bridge.tear_box` → `bodies.tear_box`
- `TowerCull` becomes: every few seconds free each body wholly `CULL_DEPTH` under the flood unless a player stands on it; no pins.
- `Keeper` becomes single-body only (`_keep_build` goes).

- [ ] **Step 1: Delete** the files listed above; `git rm` them.
- [ ] **Step 2: Rewire** every survivor by the map; rewrite `TestLib.small_world()`; fix every remaining test.
- [ ] **Step 3: Verify nothing of the old layer is left**: `grep -rnE 'bonds|bridge|BondServer|VoxelBridge|TkDevice|UltraHand|GameHand|DigTool|TearTool|Inventory|Bucket|Shove|DeviceTable|Borrow' game tests tools project.godot` → no output.
- [ ] **Step 4: Run** `godot --headless --path . --editor --quit 2>&1 | grep -E 'SCRIPT ERROR|Parse Error'` → no output; `tests/run.sh` → every test `0 failed`.
- [ ] **Step 5: Run the game** (`tools/play/play.sh smoke`): a run starts on the wreck, the player walks, climbs and swims; no errors.
- [ ] **Step 6: Commit** `refactor: remove tk_build, BondServer, devices and side-tools`.

### Task 3: VoxelFragment.build_sphere with grid growth (C++)

**Files:**
- Modify: `addons/dk_voxel/src/core/fragment_core.{h,cpp}`, `addons/dk_voxel/src/core/voxel_fragment.{h,cpp}`, `addons/dk_voxel/src/selftest.cpp`, `ENGINE_VERSIONS.md`
- Test: `tests/test_raft_growth.gd`

**Interfaces:**
- Produces: `VoxelFragment.build_sphere(global_center: Vector3, radius: float, material: int) -> Dictionary` — `{changed: bool, volume: float}` (m³ added). Grows `FragmentCore::vol` (and shifts `origin`) when the sphere reaches past its bounds, keeping the existing voxels and chemistry cells at their global place; recomputes `refresh_state`, queues the remesh and emits the world's `fragment_changed`, so `Bodies` calls `update_body` and the new mass/COM/boxes reach the body. Refuses (`changed = false`) past `const int MAX_FRAGMENT_CELLS` (start at 64³).
- `FragmentCore::grow(int lo[3], int hi[3])` (cells to add on each side).

- [ ] **Step 1: Self-test** in `selftest.cpp` ("fragment grow"): a 4³-cell core grown by 3 cells on +x keeps every old cell's material and density at the same global place; a build past `MAX_FRAGMENT_CELLS` is refused.
- [ ] **Step 2: GDScript test** `tests/test_raft_growth.gd` on `small_world()`: tear a 1 m foam cube → body; `build_sphere` 1.2 m off its +x face with radius 0.6 → `changed`, `volume > 0.3`; after `settle`, `fragment.get_volume()` grew by that much, `body.mass` grew, the body's centre of mass moved toward +x, `get_collision_boxes()` reach past the old +x face; the old voxels still read `Mat.FOAM` via `fragment.get_material(old_point)`.
- [ ] **Step 3: Run both to fail**: `tools/build.sh --test` → "fragment grow" FAIL; `tests/run.sh raft_growth` → error (no method).
- [ ] **Step 4: Implement**, then `tools/build.sh --test` → all pass; `tests/run.sh raft_growth` → `0 failed`.
- [ ] **Step 5: Commit** `feat(dk_voxel): fragments grow when built onto`.

### Task 4: Bounded 6-connected loosening (C++)

**Files:**
- Modify: `addons/dk_voxel/src/core/voxel_world.{h,cpp}` (and the edit path every solid-removing change takes), `addons/dk_voxel/src/selftest.cpp`, `game/world/bodies.gd`, `ENGINE_VERSIONS.md`
- Test: `tests/test_loosen.gd`

**Interfaces:**
- Produces: after any edit that removes solid terrain (dig_*, explode, impact/shatter, chemistry removal such as burn-out or melting), `VoxelWorld` looks in the edit's AABB grown by `LOOSEN_REACH = 6.0` m on every side: solid cells there not 6-connected to a cell on that box's boundary, nor to an unbreakable (hardness 255) cell, are torn out as fragments. `signal loosened(fragments: Array)`. Work is capped per tick (`LOOSEN_BUDGET` cells; the rest waits for the next tick). `Bodies` makes a body for each `loosened` fragment.

- [ ] **Step 1: Self-test** "loosen": a 1×1×4 m steel beam hanging off a 1 m timber block on a pillar; removing the timber loosens the beam; a beam that also rests on the ground does not; a structure crossing the box boundary is never loosened.
- [ ] **Step 2: GDScript test** `tests/test_loosen.gd` on the city foundation: the same hanging beam; `world.dig_box` the timber → within 2 s a body appears (`bodies.all()` grew) whose fragment is mostly `Mat.STEEL`, and it falls (`y` drops 1 m). Burning the timber instead (`add_element_sphere` fire) does the same within 30 s. A pillar dug half through but still standing stays terrain.
- [ ] **Step 3: Run to fail**, **Step 4: implement**, **Step 5: run** `tools/build.sh --test` and `tests/run.sh loosen` → pass.
- [ ] **Step 6: Commit** `feat(dk_voxel): bounded loosening after solid-removing edits`.

### Task 5: paint_sphere — material veneer (C++)

**Files:**
- Modify: `addons/dk_voxel/src/core/voxel_world.{h,cpp}`, `voxel_fragment.{h,cpp}`, `selftest.cpp`, `ENGINE_VERSIONS.md`
- Test: `tests/test_paint.gd`

**Interfaces:**
- Produces: `VoxelWorld.paint_sphere(center: Vector3, radius: float, material: int, depth := 0.5) -> Dictionary` and `VoxelFragment.paint_sphere(global_center, radius, material, depth := 0.5) -> Dictionary`, each `{changed, volume}` (m³ repainted): solid cells within `radius` and within `depth` of the surface take `material`; density and shape are unchanged; unbreakable cells are skipped.

- [ ] **Step 1: Tests**: self-test "paint"; `tests/test_paint.gd`: paint glass (radius 1.5) on a concrete wall → `inside_material(world, surface_point - normal*0.2) == Mat.GLASS`, `inside_material` 1 m deep is still `Mat.CONCRETE`, `get_density` unchanged at the surface; painting the foundation changes nothing.
- [ ] **Step 2: Run to fail, implement, run to pass.**
- [ ] **Step 3: Commit** `feat(dk_voxel): paint a material veneer`.

### Task 6: Hardness tiers and the GDD's missing chemistry (C++ + materials)

**Files:**
- Modify: `game/materials/city_materials.tres`, `addons/dk_voxel/src/core/chemistry/rules/*.cpp` (new `55_refine.cpp` if a new rule), `chem.h`, `voxel_materials.{h,cpp}`, `selftest.cpp`, `ENGINE_VERSIONS.md`
- Test: `tests/test_materials.gd` (extend)

**Interfaces:**
- Produces: hardness = Intake Pressure tier needed:
  - 1: rubble, broken concrete, sand, snow, char, foam, sludge, overgrowth, foliage
  - 2: timber, rubber, ice, glass, fuel
  - 3: concrete, brick, permafrost, moss stone, weathered stone
  - 4: rusted steel, rock, cliff rock
  - 5: steel
  - 255: foundation
- Chemistry, each with a self-test; add only what `rules/` lacks (check each first):
  - sand at ≥ `REFINE_HEAT` for `REFINE_TIME` → glass; rusted steel the same → steel. `REFINE_HEAT` sits above what a plain timber fire holds a neighbour at (read `30_fire.cpp`), so it takes a boiler-hot carrier or an oil fire. Mirror the value in GDScript as `Mat.REFINE_HEAT` (and `Mat.REFINE_TIME`).
  - rubble/sand + wet → sludge (dries back); rubble/sand + frost → permafrost; wet concrete/brick + frost → rubble.
  - foam: non-flammable, does not soak; rubber: does not conduct charge; steel/rusted steel conduct; glass breaks on thermal shock.
  - ice and rubber read as slick / bouncy through their `friction`/`bounce` (rubber `bounce` ≥ 0.8).

- [ ] **Step 1: Extend `tests/test_materials.gd`**: a table check of every material's `hardness` against the tiers above; sand heated by `add_element_sphere({temperature = Mat.REFINE_HEAT + 50})` reads `Mat.GLASS` (`inside_material`) after `Mat.REFINE_TIME + 2` s; rusted steel → steel the same way; a timber fire beside sand leaves it sand after 20 s; foam in fire does not burn; a charged steel plate does not charge rubber laid on it.
- [ ] **Step 2: Run to fail, implement, run** `tools/build.sh --test` and `tests/run.sh materials frost oil` → pass.
- [ ] **Step 3: Commit** `feat(chem): hardness tiers and refining`.

### Task 7: Chambers and the Siphon-Sprayer core

**Files:**
- Create: `game/player/chamber.gd`, `game/player/siphon_sprayer.gd`
- Modify: `game/player/player.{gd,tscn}` (a `$Sprayer` node of `SiphonSprayer`; input routed to it), `project.godot` (input actions below)
- Test: `tests/test_siphon_spray.gd`

**Interfaces:**
- Produces `class_name Chamber extends RefCounted`:
  - `const CAPACITY := 60`; `const FIELDS: Array[StringName] = [&"temperature", &"wetness", &"oil", &"fire_strength", &"frost", &"charge"]`
  - `var material := -1`, `var state := {}` (FIELDS → float), `var amount := 0`
  - `func accepts(m: int) -> bool` (empty, or same material, and not full)
  - `func fill(m: int, s: Dictionary, n: int) -> int` (returns units taken; blends `state` weighted by amounts)
  - `func take(n: int) -> int`; `func empty() -> bool`
  - `func decay(dt: float, ambient: Dictionary) -> void` (fields toward ambient, half-life `DECAY_HALF_LIFE := 90.0` s)
- Produces `class_name SiphonSprayer extends Node` (child of `Player`):
  - `signal changed`
  - `var chambers: Array[Chamber]` (starts with 1), `var active := 0`, `var pressure := 1`, `var nozzles: Array[StringName] = [&"stream"]`, `var nozzle := &"stream"`
  - `func step(dt: float, siphon_held: bool, spray_held: bool) -> void`
  - `func siphon_once() -> int` (units gained), `func spray_once() -> bool`
  - `func vent() -> void`, `func select(i: int) -> void`, `func cycle_nozzle() -> void`
  - `func add_chamber() -> bool` (max 3), `func raise_pressure(tier: int) -> void` (`pressure = max(pressure, tier)`), `func add_nozzle(n: StringName) -> void`
  - `static func damage(hardness: int) -> float` (carry today's `Sprayer.damage` table)
  - `const REACH: Array[float] = [4.0, 5.0, 6.0, 7.0, 8.0]` (by pressure), `const SIPHON_RATE: Array[float] = [6.0, 8.0, 10.0, 12.0, 14.0]` (units/s), `const UNIT_RADIUS := 0.5` (m: one unit = one Stream shot's `build_sphere`), `const SELF_GUARD := 1.3`
- Input actions in `project.godot`: `siphon` (LMB), `spray` (RMB), `chamber_1..3` (1–3), `chamber_next`/`chamber_prev` (wheel), `nozzle_cycle` (R), `vent` (F), `interact` (E). Remove `primary`, `secondary`, `scroll_up`, `scroll_down` if nothing else uses them.
- Siphon, in order: aim ray from the camera, reach `REACH[pressure-1]`:
  1. a `TerrainDebris` piece → its material, state from `world.get_chemistry(point)`, +1 unit, piece freed;
  2. a fragment body → `fragment.dig_sphere(point, UNIT_RADIUS, 255)`, material = `fragment.get_material(point)`, state = `fragment.get_chemistry(point)`; units = `ceil(removed m³ / 0.52)`;
  3. terrain with `hardness <= pressure` → `world.dig_sphere(point, UNIT_RADIUS, pressure)` likewise;
  4. the flood (ray hits the water plane first) → `Mat.WATER`, state = water ambient, `SIPHON_RATE` units/s;
  5. anything else (too hard, or a landmark) → infusion (Task 11 adds it; until then: nothing).
  The target chamber is the active one if it `accepts`, else the first empty one; none → nothing is dug.
- Spray (Stream until Task 8): a projectile as the old sprayer flew (speed 26, gravity 14) carrying `(material, state)`. On impact:
  - terrain, not water → `build_sphere(hit + normal*0.25, UNIT_RADIUS, material)` then `add_element_sphere(hit, 0.6, state fields above ambient, 0.5)`; a `Mat.WATER` carrier instead only stamps `{wetness = 1.0}` plus its state and pushes bodies (builds nothing);
  - a fragment body → `fragment.build_sphere(...)` (Task 3) + state stamp;
  - a body with `hurt`/`ChemBody` (climber, player) → `hurt(damage(hardness))`, `knock()`, push `vel.normalized() * 4.0`, and `chem.add()` for the carried state (`fire_strength > 0.3` → `&"burning"`, water or `wetness > 0.3` → `&"wet"`, `charge > 0.3` → `&"charged"`, `frost > 0.3` → `&"frozen"`, `oil > 0.3` → `&"oiled"`);
  - within `SELF_GUARD` of the player's middle → refund the unit.
- Vent: drops up to 8 units as `TerrainDebris.spawn_piece` shards at the feet; the rest is lost; chamber emptied.

- [ ] **Step 1: Write `tests/test_siphon_spray.gd`** (city, player as in the old `test_dig_spray`):
  - siphoning foam (`build_box` of `Mat.FOAM`) with pressure 1 fills chamber 0 with `Mat.FOAM`, `amount > 0`, density at the hit drops;
  - siphoning concrete at pressure 1 takes nothing; at `raise_pressure(3)` it takes concrete;
  - siphoning burning timber (pressure 2) gives `state.fire_strength > 0.3`;
  - spraying that chamber at a rock wall builds `Mat.TIMBER` there (`inside_material`) and the chemistry there reads `fire_strength > 0`;
  - siphoning the flood fills `Mat.WATER`; spraying water at a wall wets it (`get_chemistry().wetness > 0.3`) and builds nothing (density unchanged);
  - a climber hit by a steel shot loses `damage(5)` health; one hit by a foam shot loses none but moves;
  - self-guard: spraying at the player's own feet refunds (`amount` unchanged);
  - **(Review Focus 4)** with the only chamber full of foam, siphoning timber leaves the timber's density unchanged and the chamber unchanged; same with a non-full foam chamber;
  - **(Review Focus 1)** siphoning a fragment body that is freed mid-hold (`body.queue_free()` between two `step` calls) raises no error and keeps working on the next target;
  - `vent()` empties the chamber and spawns ≤ 8 debris shards;
  - `Chamber.decay` halves `temperature - ambient` in 90 s (unit check, no world);
  - siphoning and spraying while `player.state == Player.CLIMB` both work.
- [ ] **Step 2: Run** `tests/run.sh siphon_spray` → fails (no `SiphonSprayer`).
- [ ] **Step 3: Implement** `chamber.gd`, `siphon_sprayer.gd`, Player wiring and input.
- [ ] **Step 4: Run** `tests/run.sh siphon_spray` → `0 failed`.
- [ ] **Step 5: Commit** `feat(player): the Siphon-Sprayer and its chambers`.

### Task 8: Nozzles, recoil and the close blast

**Files:**
- Create: `game/player/nozzles.gd`
- Modify: `game/player/siphon_sprayer.gd`
- Test: `tests/test_nozzles.gd`

**Interfaces:**
- Produces `class_name Nozzles` (static data + delivery):
  - `const ALL: Array[StringName] = [&"stream", &"wide_coat", &"mortar", &"jet"]`
  - `static func def(n: StringName) -> Dictionary` with keys `cost` (units per shot), `cooldown` (s), `speed`, `gravity`, `radius`, `recoil` (m/s of push on the shooter per shot with water; other carriers × `0.5`), `delivery` (`&"shot" | &"cone" | &"glob" | &"beam"`). Starting values: stream `{1, 0.08, 26, 14, 0.5, 0.6}`; wide_coat `{1, 0.12, -, -, 1.5 cone radius at 3 m, 0.2}` (impact = `paint_sphere`, Task 5, depth 0.3; on bodies, state only); mortar `{4, 0.6, 14, 18, 1.1, 1.5}`; jet `{1, 0.03, 45, 4, 0.35, 2.2}`.
- `SiphonSprayer`: recoil applies `-aim * recoil` to the player (`Player.push`-style velocity change), and when the player stands on a fragment body (`player.floor_collider()`), an equal-and-opposite `apply_central_impulse(-aim * recoil * player_mass)` to that body.
- Close blast: a spray press shorter than `TAP := 0.15` s with a target within `1.5` m knocks climbers loose (`knock()`, push `6` m/s) and shoves loose bodies, at the cost of 1 unit (any material).

- [ ] **Step 1: Tests** `tests/test_nozzles.gd`: each nozzle consumes `cost` units per shot; wide_coat on a concrete wall repaints glass without changing density; mortar builds a sphere of radius ≈ 1.1; jet with water pushes a swimming player ≥ 3× farther in 1 s than stream with water; `cycle_nozzle` only cycles through `nozzles` held; a close-blast tap knocks a clinging climber to `Climber.LOOSE`.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh nozzles siphon_spray` → pass.
- [ ] **Step 3: Commit** `feat(player): four nozzles, recoil and the close blast`.

### Task 9: Sprayed rafts and sailing

**Files:**
- Modify: `game/player/siphon_sprayer.gd`, `game/world/start.gd`, `game/world/keeper.gd`, `game/physics/buoyancy.gd`
- Test: `tests/test_rafts.gd`

**Interfaces:**
- Consumes: `Bodies.spawn`, `VoxelFragment.build_sphere`, nozzles' recoil.
- Behaviour on spray impact with the flood plane: buoyant solid (`Mat.FOAM, TIMBER, RUBBER, ICE, FUEL`) → `bodies.spawn(point + Vector3.UP*0.3, radius, material)` (a new raft); dense solid → lost (sinks); liquid/state carrier → `FloodHazards.add` (Task 10; until then nothing). Impact on a fragment body → grows it (Task 7 path). A raft never fuses into terrain or another raft.
- Budget: `const MAX_RAFT_VOLUME := 120.0` m³ and `MAX_FRAGMENT_CELLS` (Task 3); a refused build refunds the unit.
- Self-guard on a raft: a shot within `SELF_GUARD` refunds only when the built sphere would overlap the player's capsule; otherwise it builds.
- Persistence: `Keeper` freezes a fragment body only when it is out of the water and its ground has no collision; a floating raft far from every player keeps floating (Buoyancy needs no terrain).
- `Start.wreck(city, at) -> RigidBody3D` via `bodies.tear_box` (unchanged API), plus 6 floating buoyant shards (`TerrainDebris.spawn_piece` of foam/timber) within 6 m.

- [ ] **Step 1: Tests** `tests/test_rafts.gd` (city, flood at 0):
  - spraying foam onto open water makes a new body that floats (its `y` stays within 0.5 m of the flood after 3 s);
  - 10 more foam shots onto it grow the same body (`bodies.all().size()` unchanged, volume grew);
  - spraying steel onto open water makes nothing; spraying 6 steel shots onto a small foam raft lowers it (≥ 0.1 m deeper);
  - standing on a raft and holding Stream with water backward for 3 s moves the raft ≥ 3 m forward;
  - a raft and the terrain it touches stay separate (`fragment_of` still the raft's after a shot at the seam);
  - **(Review Focus 2)** standing on a raft, spraying the deck 1.0 m from the feet builds (volume grew), spraying straight down at the feet refunds;
  - **(Review Focus 3)** a raft at `MAX_RAFT_VOLUME`: the next shot refunds, the raft is unchanged, no error;
  - persistence: a raft 300 m from the player (no collision there) is still within 1 m of the flood after 20 s.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh rafts start` → pass.
- [ ] **Step 3: Commit** `feat(rafts): sprayed rafts that grow, float and sail by recoil`.

### Task 10: Flood-surface hazards

**Files:**
- Create: `game/world/flood_hazards.gd` (child of `CityWorld` as `$FloodHazards`)
- Modify: `game/player/siphon_sprayer.gd`, `game/behaviours/chem_body.gd` (read hazards while in water)
- Test: `tests/test_flood_hazards.gd`

**Interfaces:**
- Produces `class_name FloodHazards extends Node3D`:
  - `func add(at: Vector3, carrier: int, state: Dictionary, radius := 2.0) -> void` (merges into an existing zone of the same kind within `radius`)
  - `func at(p: Vector3) -> Dictionary` — `{oil, burning, charge, temperature}` felt at a point on/in the water
  - kinds: `&"slick"` (fuel/oil carrier; ignites from any fire within it and burns `SLICK_BURN := 30.0` s), `&"shock"` (charged water; a ring that pulses `charge` for `2.0` s), `&"hot"` / `&"chill"` (water carrier with temperature above 60 °C / frost > 0.3; `10.0` s). Each zone fades; at most `MAX_ZONES := 32` (oldest goes).
  - Zones follow the flood level.
- `ChemBody` adds the zone's states to a body in the water each look; touching fragment bodies get `add_element_sphere` of the zone's state at the contact.

- [ ] **Step 1: Tests**: spraying fuel on the water then a burning shot into it makes a `slick` that is burning; a climber swimming through it gains `burning`; charged water makes a `shock` zone that stuns a swimming climber; a swimmer in a `hot` zone takes 5 damage/s and in a `chill` zone gains `frozen` (`ChemBody` has no temperature); 40 zones leave 32; the zones' `y` follows `flood.level` after `rise_to`.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh flood_hazards` → pass.
- [ ] **Step 3: Commit** `feat(world): hazards on the flood's surface`.

### Task 11: Live elemental landmarks and infusion

**Files:**
- Create: `game/world/landmarks.gd`, `game/world/landmark.gd`
- Modify: `game/player/chamber.gd` (infusion rule), `game/player/siphon_sprayer.gd` (siphon step 5), `game/world/city_world.{gd,tscn}`
- Test: `tests/test_landmarks.gd`

**Interfaces:**
- Produces `class_name Landmark extends Node3D`: `var kind: StringName` (`&"boiler" | &"cryo" | &"mast" | &"embers"`), `var alive := true`, `func source() -> Dictionary` (the state it gives: boiler `{temperature = 900, fire_strength = 1}`, cryo `{frost = 1, temperature = -40}`, mast `{charge = 1}`, embers `{temperature = 500, fire_strength = 0.6}`). It keeps its own voxels live (re-stamps `add_element_sphere` every second around itself, radius 2) and its core is unbreakable (a foundation-material core built by `build_sphere`). `alive = false` for good once `flood.level` is above its top.
- Produces `class_name Landmarks extends Node` (`CityWorld.landmarks`): `static func deal(g: CityTerrainGenerator) -> Array[Dictionary]` (`{kind, at}`), placed from `g.get_pois()`: every `ship` a boiler, every `wall` a cryo-vault, the `spire` a mast at its top, one island in three driftwood embers; every seed has ≥ 1 boiler, cryo and mast (if a kind of POI is missing, put that kind on the nearest other POI). `func source_at(point: Vector3, reach: float) -> Landmark` (alive only). `static func refine_heat() -> float`. Landmarks appear when their ground is loaded, as `Loot` does.
- `static func Chamber.infuse(material: int, state: Dictionary, source: Dictionary) -> Array` → `[material, state]`: state fields take the source's where stronger; material changes: water + frost → ice; water + heat → water (hot); sand + heat ≥ `Landmarks.refine_heat()` → glass; rusted steel the same → steel (`refine_heat()` is `Mat.REFINE_HEAT`, less `200` while a Heat front is active, Task 13); timber/fuel/rubble + fire → same material burning; anything + charge → charged. Empty chamber → nothing.
- Siphon step 5: aim within reach of `source_at` → infuse the active chamber at `SIPHON_RATE` (no units added); also infuses from a terrain surface too hard to carve if its chemistry is live (e.g. burning concrete: `fire_strength > 0.3`).

- [ ] **Step 1: Tests**: `Landmarks.deal` for seeds 1..20 always has a boiler, a cryo and a mast; a water chamber siphoning at a cryo becomes `Mat.ICE` with `frost > 0.5`; a timber chamber at a boiler has `fire_strength > 0.5`; a steel chamber at the mast is `charge > 0.5`; an empty chamber at a boiler stays empty; the landmark's core cannot be dug at pressure 5; **(Review Focus 5)** `flood.rise_to(above its top, 0.1)` while infusing → infusion stops that frame, `alive == false`, and it never becomes alive again after the flood (or a test) lowers.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh landmarks siphon_spray` → pass.
- [ ] **Step 3: Commit** `feat(world): live elemental landmarks and infusion`.

### Task 12: Upgrade pickups

**Files:**
- Create: `game/world/pickups.gd`, `game/world/pickup.gd`
- Modify: `game/world/loot.gd` (drums and slabs only; pickups take the old `crate_*` spawn points), `game/player/player.gd` (`interact` takes the nearest pickup within 2 m), `game/world/city_world.{gd,tscn}`
- Test: `tests/test_pickups.gd`

**Interfaces:**
- Produces `class_name Pickup extends Area3D`: `var what: StringName` (`&"chamber" | &"pressure" | &"nozzle"`), `var value: Variant` (tier `int` for pressure, nozzle name for nozzle), `func take(p: Player) -> void` (applies `add_chamber` / `raise_pressure` / `add_nozzle`, then frees itself).
- Produces `class_name Pickups`: `static func deal(g: CityTerrainGenerator) -> Array[Dictionary]` (`{what, value, at}`), from `crate_low/mid/high` spawn points labelled by the nearest POI's kind (`g.get_pois()`), by the GDD §6.2 table:
  - island: chamber (one island only), pressure 2, wide_coat
  - ship: jet or mortar (seeded), pressure 3 or 4
  - wall: wide_coat or mortar, chamber (if the island one is taken, the 3rd chamber's other source), pressure 3 or 4
  - floating_island: chamber, pressure 5, jet (rare: 1 in 3 seeds)
  - spire: pressure 5, chamber, every nozzle not yet dealt
  - ruin_cluster: one stray of any kind on 1 cluster in 4
  Guarantee per seed: all 3 non-stream nozzles, 2 chambers, pressures 2, 3, 4, 5. Solo: one of each where the table puts it.

- [ ] **Step 1: Tests**: for seeds 1..20 the dealt list has `wide_coat`, `mortar`, `jet`, two `chamber`s and pressures 2–5; every pressure 5 is on a floating island or the spire; taking a pressure-5 pickup at pressure 1 gives 5 (absolute); taking a third chamber gives 3 and a fourth does nothing; a nozzle pickup adds to `nozzles`; pickups appear only when their ground has collision.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh pickups` → pass.
- [ ] **Step 3: Commit** `feat(world): nozzle, chamber and pressure pickups by place`.

### Task 13: Weather fronts

**Files:**
- Create: `game/run/weather.gd`, `game/look/front_sky.gd` (the horizon silhouette)
- Modify: `game/main.gd`, `game/run/run_clock.gd` (Surge rise), `game/behaviours/wind.gd` (a front can drive one city-wide `WindCone`), `game/look/sky.gd`
- Test: `tests/test_weather.gd`

**Interfaces:**
- Produces `class_name Weather extends Node`:
  - `const FRONTS: Array[StringName] = [&"rain", &"thunder", &"wind", &"cold", &"heat", &"fog", &"surge"]`
  - `static func schedule(run_seed: int) -> Array` — per night 1..5 an `Array[StringName]`: night 1 `[]`; nights 2–3 one front; nights 4–5 one or two (never two of rain/thunder; never cold with heat).
  - `var tonight: Array[StringName]`, `func visible() -> bool` (from midday of that day), `func active() -> bool` (dusk to dawn)
  - `func strength_at(y: float) -> float` = `clamp((y - flood.level) / ALTITUDE_FULL, 0.1, 1.0)`, `ALTITUDE_FULL := 80.0` m
  - Effects while active, applied every `TICK := 1.0` s in a `40` m box round each player, scaled by `strength_at`: rain → `add_element_box({wetness})` on sky-facing cells (ray down from above); thunder → rain + every `12` s a strike (`add_element_sphere({charge = 1, temperature = 600}, 1.5)`) at the highest conductive surface within 30 m of a player (steel or rusted steel or a wet body); wind → one `WindCone` across the area along a seeded direction; cold → ambient `{temperature = -15}` (wet cells freeze by Task 6 rules); heat → ambient `{temperature = 45}`, dries, and `func heat_active() -> bool` lets `Landmarks.refine_heat()` drop by 200; fog → `Environment` fog density up, climbers' `Sight` range down to `25` m; surge → `RunClock` rise × 1.5 that night.
- `front_sky.gd`: from midday, a distinct silhouette and tint per front on the horizon toward the front's direction.

- [ ] **Step 1: Tests**: `schedule(s)` for 50 seeds: night 1 empty, nights 2–3 size 1, nights 4–5 size 1–2, no forbidden pairs, deterministic per seed; `visible()` false before midday of the day, true after; `strength_at(flood+80) == 1.0`, `strength_at(flood) == 0.1`; rain for 20 s at strength 1 wets an open concrete roof (`wetness > 0.3`) and not a surface under a roof; a thunder strike hits a steel pole rather than the concrete beside it; surge night rises `1.5 ×` `RunClock.RISES[n-1]`; cold freezes a wet rubble roof to permafrost.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh weather run` → pass.
- [ ] **Step 3: Commit** `feat(night): seeded, horizon-readable weather fronts`.

### Task 14: Mutant roles — Climbers, Chewers, Swimmers

**Files:**
- Modify: `game/mutants/climber.gd` (role), `game/mutants/swarm.gd` (mix), `game/world/terrain_debris.gd` (kill drops)
- Create: `game/mutants/swimmer.gd`, `game/mutants/swimmer.tscn`
- Test: `tests/test_climbers.gd` (extend), `tests/test_swimmers.gd`

**Interfaces:**
- `Climber.role: StringName` (`&"climber" | &"chewer"`). Climbers no longer chew. Chewers chew (today's `CHEW_*` logic) with time per chew `CHEW_TIME: Array[float]` by hardness `[0.5, 1.0, 4.0, 10.0, INF]` (1..5): never steel, never at or under the waterline, never a cell whose loss would loosen (Task 4) more than `CHEW_LOOSEN_MAX := 8.0` m³ (the anti-grief rule; check with a dry-run query or by limiting chew to cells with solid on ≥ 3 sides).
- `class_name Swimmer extends RigidBody3D`: never climbs; hunts a player in the water (grab: drags them `2` m/s down for `3` s, `BITE` damage) or a fragment body with a player on it (latches under it, pulling down `SINK_PULL := 4000.0` N); `hurt`, `knock`, `chem: ChemBody`, dies like a climber.
- `Swarm`: night 1 all climbers; nights 2+ `10%` chewers, `10%` swimmers (rounded, seeded).
- Kills pay: a dying mutant spawns `3` floating `Mat.FUEL` shards (`TerrainDebris.spawn_piece`).
- Mutants take fall damage by landing hardness (Task 15's `Fall.hurt`).

- [ ] **Step 1: Tests**: a climber stalled at a rubble wall does not chew; a chewer chews rubble within 2 s and a steel wall never (30 s); a chewer never chews the one cell holding a 20 m³ build up; `Swarm` night 3 of 100 has 10 chewers and 10 swimmers; a swimmer grabs a swimming player and lowers them; a swimmer latches under a raft with a player on it and the raft sinks ≥ 0.2 m; a dead climber leaves 3 fuel shards that float.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh climbers swimmers swarm` → pass.
- [ ] **Step 3: Commit** `feat(mutants): chewers and swimmers; kills drop fuel`.

### Task 15: Run rules — permadeath, fall by hardness, dawn flotsam, HUD

**Files:**
- Create: `game/physics/fall.gd`
- Modify: `game/player/player.gd` (remove `WAKE*`, `wake`, `wake_spot`; dying ends the run), `game/run/run_state.gd`, `game/main.gd`, `game/run/run_clock.gd` (dawn flotsam), `game/ui/hud.{gd,tscn}` (chamber/nozzle/pressure readout), `game/ui/reticle_prompts.gd`, `game/run/end_screen.gd`
- Test: `tests/test_run.gd`, `tests/test_down.gd` (rewrite as permadeath), `tests/test_hud.gd`

**Interfaces:**
- `class_name Fall`: `static func hurt(speed: float, hardness: int, in_deep_water: bool) -> float` — 0 in deep water (≥ `Player.DEEP`); else `max(0, speed - SAFE[hardness]) * FALL_HURT` with `SAFE: Array[float] = [16, 15, 13, 11, 9, 8]` m/s by hardness 0..5 (soft lands safer). Player and mutants both use it, reading the landing surface's material via `Surface`.
- `RunState`: `lost(&"died")` on the first death; `won` at dawn 6; `downs` removed.
- Dawn flotsam: at each dawn, `6` `TerrainDebris` pieces of buoyant materials within `60` m of the player on the waterline, if under `MAX_PIECES`.
- HUD: one line per chamber (material name, amount, a coloured dot per state field above `0.3`), active one marked; nozzle name; `P1..P5`. No other text.

- [ ] **Step 1: Tests**: `Fall.hurt(20, 1, false) < Fall.hurt(20, 5, false)`; `Fall.hurt(40, 5, true) == 0`; a player dropped 20 m onto steel dies and `RunState` emits `lost(&"died")`; the same drop into deep water does not hurt; surviving night 5 emits `won`; at dawn the debris count rises by ≤ 6; HUD shows the active chamber's material and amount after a siphon.
- [ ] **Step 2: Run to fail, implement, run** `tests/run.sh run down hud` → pass.
- [ ] **Step 3: Commit** `feat(run): permadeath, falls by hardness, dawn flotsam, sprayer HUD`.

### Task 16: Creative sandbox, bots, benchmark, playtest sheet

**Files:**
- Modify: `game/debug/creative.{gd,tscn}`, `game/debug/creative_ui.{gd,tscn}`, `tests/test_creative.gd`, `tests/test_balance.gd` (bots siphon, spray, raft), `tests/test_sweep.gd`, `benchmarks/bench_city.gd`, `tools/play/scripts/smoke.gd`, `ENGINE_VERSIONS.md`
- Create: `docs/playtests/2026-siphon-sprayer.md`

**Interfaces:**
- Creative: grant any material+state into a chamber, set pressure, grant nozzles/chambers, pick tonight's weather, scrub time (existing).
- Balance bots: one bot per strategy (claim a ruin, live on a raft, migrate nightly) runs 5 nights headless with siphon/spray; report survival per night.

- [ ] **Step 1: Update** creative and its test; `tests/run.sh creative` → pass.
- [ ] **Step 2: Update** bots; `tests/run.sh balance` → bots finish runs; record survival in the playtest sheet.
- [ ] **Step 3: Benchmark**: `benchmarks/bench_city.gd` with a 120 m³ raft, 32 hazard zones and an active storm → result JSON in `benchmarks/results/`; note the M1 1080p figure (or the run to do on the M1) in the playtest sheet.
- [ ] **Step 4: Full suite**: `tests/run.sh` and `tests/run.sh balance sweep` → all `0 failed`; `tools/build.sh --test` → pass.
- [ ] **Step 5: Write** `docs/playtests/2026-siphon-sprayer.md` (what to try per GDD pillar, questions for the first human run).
- [ ] **Step 6: Commit** `test: creative sandbox, bots and benchmark for the sprayer game`.
