# Survive loop, phase 1: the new run — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the solo loop into the survive loop's first playable: no Core, five nights to a rescue, the player waking from a down by day or skipping to dawn by night, a start on floating wreckage, climbers that hunt only the player and rise from the water nearest them, the shove and the sprayer as the ways to fight, and no throwing or being pushed around.

**Architecture:** GDScript changes in `game/` only; no C++ in this phase. `RunClock` grows a night counter and per-night flood rise; `RunState` wins on the clock's rescue; `main.gd` wires downs to the clock. The swarm takes its centre from a player instead of the Core. Two small new nodes on the player (`Shove`) and in the world (`Start`) carry the new verbs.

**Tech Stack:** Godot 4.7, GDScript, Jolt, the project's `dk_voxel` and `tk_build` addons. Tests are headless scripts run by `tests/run.sh <name>`; a test passes when its output ends in `0 failed` with no `SCRIPT ERROR`.

**Spec:** `docs/superpowers/specs/2026-12-07-survive-loop-redesign-design.md` (sections: The run, Height rule 4, The night, What is kept/changed/removed, Phases → 1).

## Global Constraints

- Work on a new branch `survive-loop` off `solo-loop`.
- Godot 4.7, GDScript for the game; no edits to `addons/` in this phase.
- Code stays multi-player-ready: no singletons for player state; iterate the `player` group.
- No tutorial, hint or prompt text naming an interaction (control prompts like "Grab" stay).
- 5 nights; rescue at dawn 6. Clock per cycle: day 300 s, dusk 60 s, night 150 s.
- Flood rise per night: 16, 20, 24, 28, 32 m (nights 1–5).
- Two downs per run end it; `downs` never resets.
- Climbers crawl at 6.0 m/s. Night totals 40, 70, 100, 130, 160; at most 40 alive.
- Sprayer damage per piece by the piece material's `hardness`: ≤1 → 0, 2 → 5, 3 → 15, 4 → 30, ≥5 → 60; every hit pushes ≈4 m/s.
- Shove: reach 2.5 m, 45° half-angle cone, 6 m/s outward, cooldown 0.5 s, no damage.
- Deep water (≥0.5 m for climbers, existing `DEEP` 1.5 m for players) still breaks every fall.
- **Deviation from the spec, deliberate:** the generator's starter foundation pad stays (it is the stage of most headless tests and drowns on night 1, top +2 m under a 16 m rise); the run no longer starts on it. Removing it from the generator is deferred to the phase that next touches the generator.

## Review Focus

1. Going down at dusk, before the night's flood has started rising: the skip must still apply the whole night's rise, once (Task 3 test "down at dusk").
2. Going down twice in the same instant (e.g. drowning and fire): the run ends once, not twice (Task 2, `RunState` test "lost once").
3. A player in the water far from any ruin when going down by day: the wake must not hang or teleport across the map; waking where they fell is acceptable (Task 3 test "nothing to stand on").
4. Climbers spawned for a player standing on a ruin deep inland of its footprint must still come up in open water, never inside solid (Task 5 test "never inside a ruin").
5. Spraying a dead or dying climber must not crash or double-count (Task 7 test "a dead one").

---

### Task 1: Remove the Core

**Files:**
- Delete: `game/core/` (`tower_core.gd`, `tower_core.tscn` and `.uid`s), `tests/test_core.gd`
- Modify: `game/main.gd`, `game/run/run_state.gd` (drop `watch_core`), `game/run/end_screen.gd` (SAYS), `game/mutants/climber.gd` (`GNAW_CORE`, `_nearest`, `_bite`, `_away` comment), `game/mutants/swarm.gd` (centre; Task 5 finishes it), `game/player/game_hand.gd` (all Core clauses, `jump_grace`, `tk_unliftable`), `game/physics/support.gd` (doc; delete `anchored_footing` if nothing else calls it), `game/physics/buoyancy.gd` (`no_lift` from Core chains), `game/behaviours/freeze_weld.gd`, `game/behaviours/magnet.gd`, `game/player/inventory.gd` (`TowerCore` check), `game/player/player.gd` (wake by Core: replaced in Task 3; for now wake where fallen)
- Modify tests: `tests/test_hand.gd` (delete sections "the Core", "carrying the Core", and the Core in "flying"), `tests/test_water.gd` (delete "the Core"), `tests/test_device_states.gd` (delete "the Core"), `tests/test_swarm.gd`, `tests/test_climbers.gd`, `tests/test_down.gd` (delete "holding the Core"; wake check moves to Task 3), `tests/test_run.gd` (rewritten in Task 2; for now delete the "drowned" section and `raise_core`), `tests/test_balance.gd` (rewritten in Task 9; for now leave it, it is in the slow set)

**Interfaces:**
- Produces: no `core` group, no `TowerCore` class. Climbers' `target` is only ever a `Player` (or the `_away()` marker when fleeing).

- [ ] **Step 1: Create the branch and commit the spec and references**

```bash
git checkout -b survive-loop
git add docs/loop-references.md docs/superpowers/specs/2026-12-07-survive-loop-redesign-design.md docs/superpowers/plans/2026-12-07-survive-loop-1-new-run.md
git commit -m "docs: survive loop redesign spec, references and phase 1 plan"
```

- [ ] **Step 2: Replace the Core as a stand-still target in the climber and swarm tests**

In `tests/test_climbers.gd` and `tests/test_swarm.gd`, every place a `TowerCore` was set down as what climbers seek becomes a still player: `var bait := player(c, at); bait.active = false` (a player that does not move but is in the `player` group). Keep each check's wording, with "Core" read as "the player". In `tests/test_climbers.gd` "the hand" section, replace the grab-and-wriggle checks with one check, to be made true in Task 6:

```gdscript
check(not p.hand.grab(), "a climber cannot be taken hold of")
```

- [ ] **Step 3: Run the edited tests to see them fail on the missing class**

Run: `tests/run.sh climbers swarm hand water device_states down run`
Expected: FAIL (scripts still reference `TowerCore`, or "a climber cannot be taken hold of" fails).

- [ ] **Step 4: Remove the Core from the game**

Delete `game/core/` and `tests/test_core.gd`; remove every reference listed under Files. `GameHand` keeps the support rule for players (`_why_not` checks only the `player` group; `_pushed_body` merges only player chains); its doc comment loses the Core lines; `let_go` loses the `tk_unliftable` velocity reset. `Climber._nearest` iterates only the `player` group. `main.gd` no longer makes a Core. `end_screen.gd` SAYS becomes `{&"won": "Dawn. The rescue came.", &"downed": "Down twice."}`. The "a climber cannot be taken hold of" check stays failing until Task 6.

- [ ] **Step 5: Run the default test set**

Run: `tests/run.sh`
Expected: every test passes except `climbers` (the one hand check, fixed in Task 6). `grep -rn "TowerCore\|tk_unliftable\|&\"core\"" game tests` prints nothing.

- [ ] **Step 6: Commit**

```bash
git add -A game tests
git commit -m "refactor: remove the Core and its rules"
```

---

### Task 2: Five nights to a rescue

**Files:**
- Modify: `game/run/run_clock.gd`, `game/run/run_state.gd`, `game/main.gd` (durations)
- Modify: `game/main.tscn` only if it overrides `durations`
- Test: `tests/test_run.gd` (rewrite)

**Interfaces:**
- Produces in `RunClock`:
  - `const NIGHTS := 5`, `const RISES: Array[float] = [16.0, 20.0, 24.0, 28.0, 32.0]`
  - `var night := 1` — the cycle being played, 1..NIGHTS
  - `signal rescued` — once, at the dawn after night NIGHTS
  - `func rise() -> float` — this cycle's rise, `RISES[night - 1]`
  - default `durations := {DAY: 300.0, DUSK: 60.0, NIGHT: 150.0}`
  - Entering DAWN emits `phase_changed(DAWN)`; then, if `night < NIGHTS`, `night += 1` and the phase becomes DAY (emitting `phase_changed(DAY)`); else `rescued` is emitted and the clock stops.
  - `set_phase_progress` / `step_time` (creative scrubbing) keep working within the current cycle; their flood rise uses `rise()`.
- Produces in `RunState`: `won` when the clock emits `rescued` and the run is not lost; `downs` is never reset.

- [ ] **Step 1: Write the failing test** (`tests/test_run.gd`, with `SHORT := {DAY: 2.0, DUSK: 0.5, NIGHT: 2.0}`)

```gdscript
print("five nights")
# after the clock runs from the start to its end:
check(phases.count(RunClock.DAWN) == 5 and phases.count(RunClock.NIGHT) == 5, "five nights, five dawns (%s)" % [phases])
check(phases.slice(0, 4) == [RunClock.DUSK, RunClock.NIGHT, RunClock.DAWN, RunClock.DAY], "a dawn leads into the next day")
check(clock.night == 5, "the last cycle is night 5")
check(is_equal_approx(city.flood.level, start_level + 120.0), "the flood rose 120 m in all (%.1f)" % (city.flood.level - start_level))
check(ends == [&"won"], "won once, at the last dawn (%s)" % [ends])
print("one night's rise")
check(is_equal_approx(level_after_night_1 - start_level, 16.0), "night 1 rises 16 m")
print("lost once")
# two downs in the same frame, on night 1 and then again on night 3 in a fresh run:
check(ends == [&"downed"], "two downs end the run, once (%s)" % [ends])
check(state.downs == 2, "downs are not reset at dawn")
print("again")
# keep the existing restart-on-same/new-seed checks unchanged
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `tests/run.sh run`
Expected: FAIL ("five nights, five dawns").

- [ ] **Step 3: Implement the clock and state as in Interfaces**

The flood rises over `RISE_SHARE` of the night as now, by `rise()`. `RunState._on_phase` no longer wins or resets; it connects `clock.rescued` to winning.

- [ ] **Step 4: Run it to make sure it passes**

Run: `tests/run.sh run sky creative`
Expected: PASS (the sky and creative tests still pass with the new phase sequence).

- [ ] **Step 5: Commit**

```bash
git add game/run tests/test_run.gd game/main.gd game/main.tscn
git commit -m "feat(run): five nights with a rising flood, rescue at dawn 6"
```

---

### Task 3: Going down by day and by night

**Files:**
- Modify: `game/player/player.gd` (wake), `game/run/run_clock.gd` (skip), `game/main.gd` (wiring)
- Test: `tests/test_down.gd`, `tests/test_run.gd`

**Interfaces:**
- Consumes: `RunClock.rise()`, `RunClock.phase` (Task 2).
- Produces:
  - `Player.WAKE := 30.0` (seconds down by day)
  - `Player.wake() -> void` — public; if DOWN, stands up at `wake_spot(global_position)`; no-op otherwise.
  - `Player.wake_spot(from: Vector3) -> Vector3` — the nearest point within 60 m (rings 1.5 m apart, 16 directions; physics rays cast down from `from.y + 40` to the flood) whose surface faces up (`normal.y >= 0.7`), lies at least 0.5 m above the flood, and fits the body; `from` itself when there is none.
  - `RunClock.skip_to_dawn() -> void` — from DUSK or NIGHT: sets the flood to this night's full height at once (`level` before the night's rise + `rise()`, whether or not the rise has begun), then enters DAWN as usual. No-op in DAY.
  - `main.gd`: on `player.went_down`, if the clock is in DUSK or NIGHT, `clock.skip_to_dawn()`; on DAWN, `wake()` every player that is DOWN.

- [ ] **Step 1: Write the failing tests**

In `tests/test_down.gd` (city helper, pad top y = 2):

```gdscript
print("by day")
p.hurt(100.0)
check(p.state == Player.DOWN, "down")
await wait(5.0)
check(p.state == Player.DOWN, "still down after 5 s")
p.wake() # what the timer does at 30 s
check(p.state == Player.WALK and p.global_position.y > c.flood.level + 0.5, "up again above the flood")
print("nothing to stand on")
# a player swimming 200 m out from the pad goes down and wakes
check(p.global_position.distance_to(fell_at) < 1.0, "with nowhere to stand, it wakes where it fell")
```

In `tests/test_run.gd`:

```gdscript
print("down at night")
# day → dusk → night, 0.5 s into the night, the player goes down
check(clock.phase == RunClock.DAY and clock.night == 2, "skipped to the next day (%d, %d)" % [clock.phase, clock.night])
check(is_equal_approx(city.flood.level, start_level + 16.0), "with night 1's full rise (%.1f)" % (city.flood.level - start_level))
check(p.state != Player.DOWN, "and the player is up")
check(ends.is_empty() and state.downs == 1, "one down is not the end")
print("down at dusk")
check(is_equal_approx(city.flood.level, start_level + 16.0), "a down at dusk still applies the night's whole rise, once")
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `tests/run.sh down run`
Expected: FAIL ("still down after 5 s").

- [ ] **Step 3: Implement as in Interfaces**

`_go_down` awaits `WAKE` then calls `wake()`. `wake()` replaces `_wake()`; `wake_spot` replaces `_free_spot`.

- [ ] **Step 4: Run them to make sure they pass**

Run: `tests/run.sh down run`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/player/player.gd game/run/run_clock.gd game/main.gd tests/test_down.gd tests/test_run.gd
git commit -m "feat(run): down by day wakes after 30 s, down by night skips to dawn"
```

---

### Task 4: Start on floating wreckage

**Files:**
- Create: `game/world/start.gd`
- Modify: `game/main.gd`
- Test: `tests/test_start.gd`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_pois() -> Array` of `{aabb: AABB, kind: String, tier: int, center: Vector3}`; `generator.is_solid(Vector3) -> bool`; `city.world.build_box(xf, half, mat, sharp)`; `city.bridge.tear_box(xf, half, power) -> RigidBody3D`.
- Produces:
  - `class_name Start`, `static func find(g: CityTerrainGenerator) -> Vector3` — take the POI nearest the origin by its AABB centre's XZ distance, skipping `floating_island` and `spire`; from that POI's centre toward the origin, the point 120 m beyond its AABB's XZ half-extent; if `is_solid` at y = −0.5 or y = 0.5 there, step 10 m further toward the origin until open. `y` is 0.
  - `static func wreck(city: CityWorld, at: Vector3) -> RigidBody3D` — builds a timber box (half extents 1.5 × 0.25 × 1.0 m) at `at + (0, 0.4, 0)` and tears the same box out as a part (`tear_box`, power 5); returns the part (it floats).
  - `main.gd`: before the city is ready, `player.position = Start.find(g) + Vector3(0, 1.2, 0)`; in `_start()`, `Start.wreck(city, Start.find(g))` before `player.active = true`, so the player is set down on the wreck rather than into the water.

- [ ] **Step 1: Write the failing test** (`tests/test_start.gd`)

```gdscript
for s in [1, 2, 3, 4, 5]:
	var g := CityTerrainGenerator.new(); g.seed = s
	var at := Start.find(g)
	check(not g.is_solid(at + Vector3(0, -0.5, 0)) and not g.is_solid(at + Vector3(0, 0.5, 0)), "seed %d: open water" % s)
	check(_nearest_poi_gap(g, at) <= 200.0, "seed %d: within 200 m of a place (%.0f m)" % [s, _nearest_poi_gap(g, at)])
	check(Start.find(g) == at, "seed %d: the same every time" % s)
# in a real run (main.tscn, short clock):
check(await until(5.0, func() -> bool: return p.floor_collider() is RigidBody3D), "the player stands on the wreck")
check(await rest([wreck]) and wreck.global_position.y > -0.5, "the wreck floats")
```

`_nearest_poi_gap` is a test helper: the XZ distance from `at` to the nearest non-floating POI's AABB.

- [ ] **Step 2: Run it to make sure it fails**

Run: `tests/run.sh start`
Expected: FAIL ("Identifier 'Start' not declared").

- [ ] **Step 3: Implement `start.gd` and the two lines in `main.gd`**

- [ ] **Step 4: Run it to make sure it passes**

Run: `tests/run.sh start run`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/world/start.gd game/main.gd tests/test_start.gd
git commit -m "feat(run): start on floating wreckage near the nearest place"
```

---

### Task 5: Climbers hunt the player from the nearest water

**Files:**
- Modify: `game/mutants/swarm.gd`, `game/mutants/climber.gd` (`SPEED`), `game/main.gd` (`swarm.begin(clock.night)`)
- Test: `tests/test_swarm.gd`

**Interfaces:**
- Consumes: `RunClock.night` (Task 2); `city.world.raycast(from, dir, length) -> Dictionary` (voxel terrain only, not parts).
- Produces:
  - `Climber.SPEED := 6.0`
  - `Swarm.TOTALS: Array[int] = [40, 70, 100, 130, 160]`; `Swarm.schedule(length: float, run_seed: int, total: int) -> Array[float]` (three swells as now, `total` of them); `Swarm.begin(night: int = 1)`.
  - `Swarm.rise_point(p: Player) -> Vector3` — where a climber comes up for `p`: if `city.world.raycast` from the player straight down to the flood finds no terrain (the player is on a raft, a part, or in the water), a point within 3 m XZ of the player at `flood.level - 1.5`; otherwise, along 8 directions from the player, the first point (2 m steps, up to 400 m) where `generator.is_solid` is false at `flood.level ± 0.5`, picked at random among the directions that found one, at `flood.level - 0.5`.
  - Each spawn picks a random living (not DOWN) player and uses `rise_point`; with no living player, it waits.

- [ ] **Step 1: Write the failing tests** (`tests/test_swarm.gd`)

```gdscript
print("under a raft")
# a player standing on a timber part floating 60 m out from the pad
check(get_nodes_in_group(&"mutant").all(func(m: Node3D) -> bool: return Vector2(m.global_position.x - p.global_position.x, m.global_position.z - p.global_position.z).length() < 4.0), "climbers come up beneath the raft")
print("on a ruin")
# a player standing on the pad (top y = 2, half 8 m)
check(get_nodes_in_group(&"mutant").all(func(m: Node3D) -> bool: return m.global_position.y < c.flood.level + 0.5 and Vector2(m.global_position.x, m.global_position.z).length() < 8.0 + 6.0), "at the pad's waterline")
print("never inside a ruin")
check(get_nodes_in_group(&"mutant").all(func(m: Climber) -> bool: return not m.inside_geometry()), "none inside solid")
print("the plan of a night")
check(Swarm.schedule(150.0, 7, 70).size() == 70, "night 2 brings 70")
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `tests/run.sh swarm`
Expected: FAIL ("climbers come up beneath the raft").

- [ ] **Step 3: Implement as in Interfaces**

- [ ] **Step 4: Run them to make sure they pass**

Run: `tests/run.sh swarm climbers`
Expected: PASS except the hand check in `climbers` (Task 6).

- [ ] **Step 5: Commit**

```bash
git add game/mutants game/main.gd tests/test_swarm.gd
git commit -m "feat(night): climbers hunt the player and rise from the nearest water"
```

---

### Task 6: No throwing, no being pushed, and the shove

**Files:**
- Create: `game/player/shove.gd` (node `Shove` added to `game/player/player.tscn`)
- Modify: `game/player/game_hand.gd` (delete `throw`, `throw_speed`), `game/player/interaction.gd` (`secondary` while holding → `hand.release()`; route a new `shove` action), `game/mutants/climber.gd` (`tk_no_grab`; remove `HELD`, `STRUGGLE`, `_wriggle_free`; `game/player/player.tscn` (`collision_mask` 5 → 1: the player's body stops colliding with the climbers' layer, value 4; the climbers' own mask is already 1), `project.godot` (input action `shove` on V)
- Test: `tests/test_climbers.gd`, `tests/test_player.gd`

**Interfaces:**
- Produces:
  - `class_name Shove extends Node`; `const REACH := 2.5`, `const ANGLE := 45.0` (half-angle, degrees), `const SPEED := 6.0`, `const COOLDOWN := 0.5`; `func shove() -> int` — every living `Climber` within REACH of the camera and ANGLE of its forward is `knock()`ed and given `linear_velocity` = its horizontal direction away from the player × SPEED + 1 m/s up; returns how many; does nothing during cooldown.
  - `Climber` never held; `Player` and `Climber` never collide.

- [ ] **Step 1: Write the failing tests**

In `tests/test_climbers.gd`:

```gdscript
print("the shove")
# a climber clinging to the pad's side wall 1.5 m in front of a player on the pad's edge, looking at it
check(p.get_node(^"Shove").shove() == 1, "one climber shoved")
check(await until(0.5, func() -> bool: return k.mode == Climber.LOOSE), "knocked off its wall")
check(p.get_node(^"Shove").shove() == 0, "not again within 0.5 s")
print("from height")
# a climber shoved off a 30 m concrete pillar built on the pad, over the pad's top
check(await until(6.0, func() -> bool: return k.mode == Climber.DEAD), "a 30 m fall onto concrete kills it")
# the same off the pad's edge over water 4 m deep
check(k.mode != Climber.DEAD, "into deep water it lives")
print("no pushing")
# a player standing still on the pad; a climber driven at it at 6 m/s for 2 s
check(p.global_position.distance_to(stood) < 0.05, "a climber never moves the player (%.2f m)" % p.global_position.distance_to(stood))
```

In `tests/test_player.gd`: `check(not p.hand.has_method(&"throw"), "the hand does not throw")`.

- [ ] **Step 2: Run them to make sure they fail**

Run: `tests/run.sh climbers player`
Expected: FAIL ("Node not found: Shove").

- [ ] **Step 3: Implement as in Interfaces**

- [ ] **Step 4: Run them to make sure they pass**

Run: `tests/run.sh climbers player hand interaction`
Expected: PASS, including Task 1's "a climber cannot be taken hold of".

- [ ] **Step 5: Commit**

```bash
git add game/player game/mutants/climber.gd project.godot tests/test_climbers.gd tests/test_player.gd
git commit -m "feat(fight): shove; no throwing; climbers cannot be held or push the player"
```

---

### Task 7: The sprayer as a weapon

**Files:**
- Modify: `game/player/sprayer.gd`
- Test: `tests/test_dig_spray.gd`

**Interfaces:**
- Produces:
  - `static func Sprayer.damage(hardness: int) -> float` — 0 for ≤1, 5 for 2, 15 for 3, 30 for 4, 60 for ≥5.
  - `const PUSH := 4.0`
  - Projectile rays use `collision_mask = 1 | 4`. A ray hitting a `Climber` that is not DEAD: `hurt(damage(hardness of the piece's material), &"spray")`, `knock()`, `linear_velocity += flight direction × PUSH`; the piece is used up (no fuse, no refund). A DEAD climber is passed through.

- [ ] **Step 1: Write the failing tests** (`tests/test_dig_spray.gd`)

```gdscript
print("spraying climbers")
check(Sprayer.damage(0) == 0.0 and Sprayer.damage(2) == 5.0 and Sprayer.damage(5) == 60.0, "damage by hardness")
# a player on the pad with 1 rubble and 1 steel in the pouch; an idle climber 6 m ahead on the pad
check(k.health == Climber.HEALTH and k.linear_velocity.length() > 2.0, "rubble pushes it and does not hurt")
check(await until(1.0, func() -> bool: return k.mode == Climber.DEAD), "one steel piece kills it")
check(p.inventory.pouch_total() == 0, "both pieces used up")
print("a dead one")
# spray 3 steel pieces at a climber already DEAD: no error; pieces fly past or fuse on the terrain behind
check(true, "spraying a dead climber is harmless")
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `tests/run.sh dig_spray`
Expected: FAIL ("Invalid call. Nonexistent function 'damage'").

- [ ] **Step 3: Implement as in Interfaces**

- [ ] **Step 4: Run them to make sure they pass**

Run: `tests/run.sh dig_spray`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/player/sprayer.gd tests/test_dig_spray.gd
git commit -m "feat(fight): sprayed pieces push climbers and hurt them by hardness"
```

---

### Task 8: Builds kept while the player is away

**Files:**
- Modify: `game/world/keeper.gd`
- Test: `tests/test_world.gd` (or a new section where `Keeper` is already tested; grep `Keeper` in `tests/`)

**Interfaces:**
- Consumes: `BondServer.get_parts(part)`, `bonds.set_anchored(part, bool)`, `bonds.is_anchored(part)`.
- Produces: `Keeper` also keeps welded builds: for a build (any part in `kept` with bonds), when the ground under any of its parts has no collision and the build is not afloat, one part is anchored (`set_anchored(part, true)`, meta `kept_anchored`), freezing the whole build; when ground is ready again, that anchor is removed. A build anchored by the player (no `kept_anchored` meta) is never unanchored by the keeper. The `ponytail:` note is removed.

- [ ] **Step 1: Write the failing test**

```gdscript
print("a build left behind")
# two timber parts glued together, resting on the pad; the viewer moves 300 m away for 3 s, then back
check(build_part.global_position.y > 1.5, "the build is still on the pad (%.1f)" % build_part.global_position.y)
check(not c.bonds.is_anchored(build_part), "and loose again")
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `tests/run.sh world`
Expected: FAIL ("the build is still on the pad").

- [ ] **Step 3: Implement as in Interfaces**

- [ ] **Step 4: Run it to make sure it passes**

Run: `tests/run.sh world glue`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/world/keeper.gd tests/test_world.gd
git commit -m "fix(world): keep welded builds while no player is near"
```

---

### Task 9: Balance bots around a player's survival

**Files:**
- Modify: `tests/test_balance.gd` (rewrite; stays in the slow set)
- Modify: `docs/playtests/2026-solo-loop.md` → new file `docs/playtests/2026-survive-loop.md` with the bots' results and the phase-1 hand-play checklist

**Interfaces:**
- Consumes: `Swarm.begin(night)`, `Swarm.TOTALS`, `Shove`, `lib.skirt()`.

- [ ] **Step 1: Write the bots**

One night of 150 s with night 2's total (70), seeds 1–3, measured as seconds until the bot's player goes down (150 = lasted):
- **Bot A** stands on the pad and does nothing.
- **Bot B** stands on top of a 20 m concrete pillar with a 6 m glass skirt at its foot (`skirt()`), shoving every climber in reach (`Shove.shove()` each 0.5 s).

```gdscript
check(lasted["a"] < 150.0, "bot A (stands on the pad), seed %d: goes down (%.0f s)" % [s, lasted["a"]])
check(lasted["b"] >= minf(lasted["a"] * 2.0, 150.0), "bot B (skirted pillar, shoving), seed %d: lasts %.0f s, twice bot A's %.0f s or the night" % [s, lasted["b"], lasted["a"]])
check(physics_ms < 4.5, "40 climbers add no more than 4.5 ms of physics a frame (%.1f)" % physics_ms)
```

- [ ] **Step 2: Run it**

Run: `LIMIT=4000 tests/run.sh balance`
Expected: PASS. If bot A survives, raise nothing in the game: report the numbers in the playtest file; balance is the creator's call.

- [ ] **Step 3: Write `docs/playtests/2026-survive-loop.md`**

The bots' numbers, and what to try by hand in phase 1: start on the wreck and choose; go down by day and by night; shove climbers off a ruin over rock and over water; spray rubble and then concrete at climbers; leave a glued raft, swim 300 m away, come back. A table for runs (date, seed, night reached, what was dull, what was unfair, notes).

- [ ] **Step 4: Run the whole default set**

Run: `tests/run.sh`
Expected: every test passes.

- [ ] **Step 5: Commit**

```bash
git add tests/test_balance.gd docs/playtests/2026-survive-loop.md
git commit -m "test(balance): bots measure a player's survival; phase 1 playtest sheet"
```
