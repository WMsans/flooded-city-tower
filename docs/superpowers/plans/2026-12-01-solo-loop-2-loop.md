# Solo Loop 2: Day and Night Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A 9-minute run, morning to dawn: scavenge, build, carry the Core up, throw off the swarm, win or lose.

**Architecture:** Small GDScript nodes over plan 1's `CityWorld`. The hand is a game subclass of `UltraHand`; a shared support-chain query serves the hand, the Core and buoyancy. Mutants are rigid bodies so every engine effect acts on them.

**Tech Stack:** Godot 4.7.2, Jolt, GDScript, the local addon copies.

**Spec:** `docs/superpowers/specs/2026-12-01-solo-loop-design.md` (part 2 of 3)

## Global Constraints

Plan 1's Global Constraints apply unchanged. Also:

- The hand cannot lift an object when lifting it would move the player or the Core in any way, including indirectly.
- The Core is infinitely heavy to everything except the tower and terrain; it moves only by the Core rule or by falling.
- No weapons, no melee. The hand grabs and throws mutants, one at a time.
- Blueprints off (`UltraHand.blueprints_enabled = false`).
- Day 5:00, dusk 1:00, night 3:00; flood +6 m over the night; no on-screen timer.

## Review Focus

1. Dropping or quitting the hold mid-weld, or the held part being freed (burnt, culled, burned out) while in the hand: the hand lets go cleanly, no errors (Task 3).
2. Going down while holding the Core, riding a raft, or full of items: everything drops once, nothing duplicates (Task 8).
3. The flood overtaking a player, crate or Core mid-carry, and culling a part somebody stands on (Task 6).
4. Backpack picked up when slots are full, and lost again: five slots shrink to two without losing items silently (Task 5).
5. The tower severed while 60 climbers cling to it: no stuck, floating or tunnelling mutants, frame time holds (Task 9).

---

### Task 1: Surfaces and climbing

**Files:**
- Create: `game/world/surface.gd`, `tests/test_player.gd`
- Modify: `game/player/player.gd`

**Interfaces:**
- Consumes: `CityWorld`, `Player`.
- Produces: `class_name Surface`: `static func read(city: CityWorld, collider: Object, shape: int, point: Vector3) -> Dictionary` (`{material: int, wetness: float, frost: float, burning: bool, charge: float, part: RigidBody3D}`; uses the fragment when the collider is a part, else the terrain; `frost` is 0 until plan 3), `static func is_slick(s: Dictionary) -> bool` (glass, ice, wetness > 0.3, frost > 0.5).
- Produces on `Player`: `health: float` (0–100), `signal went_down(player)`, `state` (`WALK`, `SWIM`, `CLIMB`, `DOWN`, `SEATED`), `hands_free() -> bool`, `floor_collider() -> Object` (what it stands on, hangs from or sits on; null in air).

- [ ] **Step 1:** Failing tests: walking into a 1.5 m ledge mantles, 2 m does not; holding jump+forward at a concrete wall rises 3 m in 2 s; the same wall of glass, or wetted timber, gives < 0.5 m; a held object is released when climbing starts; a wall moving at 2 m/s carries a climber; in water ≥ 1 m deep state is `SWIM`, `dive` goes under, health starts falling after 10 s submerged; a 12 m/s landing is free, 18 m/s hurts, the same into 3 m of water is free; a player standing on a moving part is carried.
- [ ] **Step 2:** Implement `Surface`, then the states. Screen-edge vignette from `health`. `tests/run.sh player` → `0 failed`. Commit `feat: climbing, swimming and surfaces`.

### Task 2: Support chain

**Files:**
- Create: `game/physics/support.gd`, `tests/test_support.gd`

**Interfaces:**
- Produces: `class_name Support`:
  `static func below(body: PhysicsBody3D, bonds: BondServer) -> Array[RigidBody3D]` — dynamic bodies `body` rests on now;
  `static func chain(start: Node3D, bonds: BondServer) -> Dictionary` — set of every dynamic body holding `start` up, through contacts, welds and hinges, stopping at anchored bodies and static terrain, at most 64 bodies;
  `static func anchored_footing(player: Player, city: CityWorld) -> bool` — stands on the foundation or on a part with `bonds.is_anchored`.

Algorithm: `PhysicsServer3D.body_test_motion` 0.05 m down with `max_collisions` 32; colliders whose normal has y > 0.5 are below. A found body adds its whole build (`bonds.get_parts` → `body_of`), then recurses. For a player start from `floor_collider()`.

- [ ] **Step 1:** Failing tests: player on a plank → chain holds the plank; plank on a crate on a raft → holds all three; plank on an anchored slab → empty; plank on terrain → empty; two builds joined by a hub → both; a crate lying on the raft the player stands on is not in the chain; `anchored_footing` true on the foundation and on a pinned build, false on a city building's floor, on a raft, and in the air.
- [ ] **Step 2:** Implement. `tests/run.sh support` → `0 failed`. Commit `feat: support chain`.

### Task 3: The hand

**Files:**
- Create: `game/player/game_hand.gd`, `tests/test_hand.gd`
- Modify: `game/player/player.tscn`, `game/main.gd`

**Interfaces:**
- Consumes: `Support`, `Player`.
- Produces: `class_name GameHand extends UltraHand`: `player: Player`, `signal refused`, `func throw() -> void` (release at 14 m/s along the camera), `func let_go(why: StringName) -> void`, `@export var push_limit_time := 0.25`, `@export var push_limit_speed := 0.2`.

Rules, checked at `grab()` and every physics tick while holding:
1. Any body of the held build is in `Support.chain` of any player or the Core → refuse / let go.
2. Side push: `body_test_motion` of the held bodies along their velocity hits a body in such a chain, not from above or below, and that body's speed has changed by more than `push_limit_speed` for `push_limit_time` → let go.
3. Held part is the Core alone: exempt from 1 for the Core itself; let go when `anchored_footing` has been false for 0.5 s in a jump, at once otherwise. Dropped with zero velocity.

- [ ] **Step 1:** Failing tests: standing on a plank and grabbing it is refused; grabbing a crate under the plank is refused; a lever under the raft you stand on is let go; poling your raft along with a held beam lets go within 0.5 s; a crate lying on your raft can be lifted; a beam merely touching your raft for 2 s while gluing is kept; a plank under the Core is refused; a Core glued to a build is immovable and `unbond()` frees it; the Core is carried from the foundation across an anchored bridge, and drops on stepping onto a raft, onto a city floor, or when the bridge is severed; a jump keeps it for 0.4 s; carrying it up and flying on a fan craft is impossible; a held part that is freed mid-hold leaves `is_holding()` false with no errors; `throw()` gives 14 m/s; `save_blueprint` returns `{}`.
- [ ] **Step 2:** Implement. The refusal shows as the held/target glow turning red (`UltraHandFx` overlays). `tests/run.sh hand` → `0 failed`. Commit `feat: the hand's support and Core rules`.

### Task 4: The Core

**Files:**
- Create: `game/core/tower_core.gd`, `game/core/tower_core.tscn`, `tests/test_core.gd`

**Interfaces:**
- Produces: `class_name TowerCore extends RigidBody3D` in group `core`: `health: float` (100), `signal lost(reason: StringName)` (`&"drowned"`, `&"destroyed"`), `func is_secured() -> bool` (bonded to an anchored build), `func hurt(amount: float) -> void`.

Mass 1,000,000 kg, meta `tk_unliftable`, 1.2 m sphere-in-cube, starts at y = 3 on the foundation. Light: steady white secured, pulsing amber loose, red while hurt in the last second.

- [ ] **Step 1:** Failing tests: a raft, a balloon raft, a spring under it, a rocket build glued to it, a time bomb beside it, and 20 dynamic crates thrown at it move it < 0.05 m; set on a floating timber raft it reaches the bed within 10 s and the raft is not holding it; glued to a loose raft, raft and Core sink; on a severed tower section both fall; on anchored slabs it stays for 30 s (drift < 0.01 m); centre below `flood.level` emits `lost(&"drowned")` once; 100 damage emits `lost(&"destroyed")` once.
- [ ] **Step 2:** Implement. `tests/run.sh core` → `0 failed`. Commit `feat: the Core`.

### Task 5: Tear tool, devices and backpack

**Files:**
- Create: `game/player/backpack.gd`, `game/player/tear_tool.gd`, `game/player/bucket.gd`, `game/devices/*.tscn` (fan, steering stick, balloon, flame, shock, spring, time bomb, trigger, rocket, cannon, wheel, hover plate, stabilizer, chiller), `game/devices/chiller.gd`, `game/devices/device_table.gd`, `game/world/crate.tscn`, `game/world/loot.gd`, `game/ui/hud.tscn`, `tests/test_items.gd`, `tests/test_devices.gd`

**Interfaces:**
- Produces: `class_name Backpack`: `slots: Array` (2, or 5 with the pack), `func add(item: Node3D) -> bool`, `func take(i: int) -> Node3D`, `func drop_all(at: Vector3) -> Array[Node3D]`, `func set_pack(on: bool) -> Array[Node3D]` (items that no longer fit, dropped in the world). Pocketed nodes leave the tree and keep `wear`.
- Produces: `TearTool.pull(player, at: Vector3, normal: Vector3, slab: bool) -> RigidBody3D`; `const PULL_SECONDS := {1: 0.3, 3: 1.0, 5: 2.0}` by hardness (nearest lower), power 5; slab 2×2×0.5 m, ball radius 1 m; also cuts live parts through `fragment.dig_box`.
- Produces: `Bucket.fill()`, `Bucket.splash(at: Vector3)` (wetness 1 element, radius 1.5 m, 0.5 s; in a hollow of at least 4 air cells also `build_sphere` of water, radius 0.75).
- Produces: `Chiller extends TkDevice` (cone as `FlameEmitter`, temperature −60 elements); `DeviceTable.scene(name: StringName) -> PackedScene`, `DeviceTable.NAMES: Array[StringName]` (14).
- Produces: `Loot.stock(city: CityWorld)`: fills every seed's spawn points; each device ≥ 2, one backpack, fuel drums, hanging slabs.

Full-scale masses in kg (game scenes): fan 300, stick 100, balloon 600, flame 100, shock 100, spring 1000, bomb 300, trigger 80, rocket 300, cannon 100, wheel 200, hover plate 2500, stabilizer 100, chiller 100. `Spring.launch` 1200, `TimeBomb.strength` 12000, `Cannon.recoil` 800 with a 50 kg ball. Durability: 60 s running devices, 10 s rocket, 20 uses spring/cannon/trigger; all `consume_on_burnout`. `hit_toggle` 200. Looks: the tk_build demo models recoloured and re-dressed as salvaged machinery, rebuilt from `make_device_models.py` under `tools/`.

- [ ] **Step 1:** Failing tests: pulls time 0.3 s timber, 2 s steel; foundation refuses; a 0.2 m³ piece pockets and 0.3 m³ does not; `wear` survives pocketing; fifth item on two slots is refused; `set_pack(false)` with five items drops three, keeps two; `drop_all` empties every slot once; every `DeviceTable` scene loads, is grabbable, glues, runs, wears out and disappears; splash puts out a burning timber part; `Loot.stock` on seeds 1–5 places ≥ 2 of each device, one backpack, ≥ 20 m³ of each material in the cluster towers.
- [ ] **Step 2:** Implement. HUD: crosshair, slots and glue hint only. `tests/run.sh items devices` → `0 failed`. Commit `feat: scavenging and devices`.

### Task 6: Buoyancy and culling

**Files:**
- Create: `game/physics/buoyancy.gd`, `game/physics/cull.gd`, `tests/test_water.gd`

**Interfaces:**
- Consumes: `Flood`, `Support`, `VoxelBridge`.
- Produces: `class_name Buoyancy extends Node` (per awake body touching the flood: lift 1000 × g × submerged part volume at the part, linear drag, none for a build with `tk_unliftable` or in the Core's `Support.chain`); `class_name TowerCull extends Node`: `const CULL_DEPTH := 8.0`, `func sweep() -> int` (parts removed), run at dawn and every 10 s of night.

- [ ] **Step 1:** Failing tests: a one-slab timber raft floats with its top above water and carries the player; concrete and steel sink; one fan drives a one-slab raft to ≥ 3 m/s in 10 s; two heated balloons lift it clear; a raft under the Core gets no lift; an anchored 20 m tower with `level` raised to 10: every part crossing the waterline is pinned before anything is removed, parts wholly below 2 are gone, nothing above moved (< 0.01 m); cutting it above the waterline drops only the top; a part being stood on or held is not removed under the player; 300 floating parts cost ≤ 1.5 ms a physics frame.
- [ ] **Step 2:** Implement (submerged share from each part's AABB in world y; sleeping bodies skipped unless the level moved). `tests/run.sh water` → `0 failed`. Commit `feat: buoyancy and submerged culling`.

### Task 7: Run clock and sky

**Files:**
- Create: `game/run/run_clock.gd`, `game/run/run_state.gd`, `game/run/end_screen.tscn`, `game/look/sky.gd`, `tests/test_run.gd`

**Interfaces:**
- Produces: `class_name RunClock extends Node`: `phase` (`DAY`, `DUSK`, `NIGHT`, `DAWN`), `signal phase_changed(phase)`, `@export var durations := {DAY: 300.0, DUSK: 60.0, NIGHT: 180.0}`, `func start()`. At `NIGHT` it calls `flood.rise_to(level + 6, 150)`.
- Produces: `class_name RunState extends Node`: `signal won`, `signal lost(reason: StringName)`, `func restart(same_seed: bool) -> void`; loses on `TowerCore.lost` or a second down before dawn (`&"downed"`), wins at `DAWN` if the Core stands.

- [ ] **Step 1:** Failing tests with durations 3/1/3 s: phases in order; level +6 by night's end; Core alive at dawn → `won` once; Core drowned → `lost(&"drowned")`; two downs → `lost(&"downed")`, one down then dawn → no loss; a lost run cannot also win; `restart(true)` keeps `run_seed`, `restart(false)` changes it, and nothing from the old run survives (node count equal to a fresh start).
- [ ] **Step 2:** Implement: siren, darkening sky and rising swell at dusk; end screen shows the seed and both restarts. `tests/run.sh run` → `0 failed`. Commit `feat: run clock, win and loss`.

### Task 8: Going down

**Files:**
- Modify: `game/player/player.gd`, `game/run/run_state.gd`; Test: `tests/test_run.gd`

- [ ] **Step 1:** Failing tests: first down drops the backpack's items floating where the player fell and, 3 s later, wakes the player beside the Core with full health and empty slots; going down while carrying the Core drops the Core; while seated on a stick, the stick loses its pilot; the count resets at dawn; every dropped item exists exactly once and can be picked up again; if the Core's surroundings are solid, the player wakes at the nearest free standing point within 4 m.
- [ ] **Step 2:** Implement. `tests/run.sh run` → `0 failed`. Commit `feat: going down and waking at the Core`.

### Task 9: Climbers

**Files:**
- Create: `game/mutants/climber.gd`, `game/mutants/climber.tscn`, `tests/test_climbers.gd`

**Interfaces:**
- Produces: `class_name Climber extends RigidBody3D` in group `mutant`, on layer 3, masking layers 1 and 3, 80 kg, rotation locked, meta `tk_no_bond`: `mode` (`SWIM`, `CRAWL`, `LOOSE`, `STUNNED`, `HELD`, `DEAD`), `health` 30, `func hurt(amount: float, kind: StringName) -> void`, `signal died(climber)`.

Crawl: 6 rays (down to surface, forward, forward-up, forward-down, left, right); velocity along the surface toward the nearest of player, Core, or what blocks it; 3 m/s; `Surface.is_slick` → `LOOSE`. 4 s without 0.5 m of progress → chew: `dig_sphere` radius 0.5, power 3, every 1 s on the blocking part or terrain, never on a part that crosses or is below the waterline. Bite: 10 damage a second to players or Core in 1 m. Impact damage: `LOOSE` landing above 12 m/s on something solid, or struck by a body with ≥ 5 m/s and mass ≥ 80 kg. A thrown climber never dies from the throw alone on water.

- [ ] **Step 1:** Failing tests: reaches a Core on a 12 m tower from the water in ≤ 20 s; climbs overhangs; falls off a glass skirt, then chews through within 15 s; stacks on others under an overhang; never digs a part at or below the waterline in 60 s; a spring, an explosion and a 1 t falling slab all move it; a held climber struggles free after 1.5 s and no second can be held; thrown into water it is back in `SWIM` unhurt; severing a section with 30 clinging makes all `LOOSE` or crawling within 1 s, none inside geometry.
- [ ] **Step 2:** Implement. `tests/run.sh climbers` → `0 failed`. Commit `feat: climbers`.

### Task 10: The swarm and the balance tests

**Files:**
- Create: `game/mutants/swarm.gd`, `tests/test_swarm.gd`
- Modify: `game/main.gd`

**Interfaces:**
- Produces: `class_name Swarm extends Node`: `total` 200, `alive_cap` 60, `peak_per_minute` 90, three swells over the night; `func retreat()` at dawn.

- [ ] **Step 1:** Failing tests, run with `--fixed-fps 60`: 200 spawned over 180 s, never more than 60 alive, peak ≤ 90 a minute; `retreat()` clears all within 20 s; **bot A** (throws one climber every 2 s, nearest to the Core first, builds nothing beyond the Core on a 7 m anchored pillar) loses the Core before dawn on 3 seeds; **bot B** (pillar with glass skirt, two springs on trigger plates, two flame emitters on a timber ring, no throws) wins on 3 seeds; climbers cost ≤ 4 ms a physics frame at 60.
- [ ] **Step 2:** Implement; tune counts, health and chewing until both bots hold. `tests/run.sh swarm` → `0 failed`. Commit `feat: the swarm`.
- [ ] **Step 3:** Play a whole run by hand twice. Note what was dull or unfair in `docs/playtests/2026-solo-loop.md`. **Report to the creator before plan 3.** (Full-run tests: `tests/test_run.gd` gains one scripted run that wins and one that loses end to end.)
