# No-Enemies Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the mutant-survival build into the no-enemies game of `docs/design-docs/`: constrained climbing, harmful
night flood, eight weather fronts with squalls, 38 relics, a 1.5× world, all playable solo from Dawn 1 to Dawn 6.

**Architecture:** Seven stages on branch `redesign`, each leaving the game launchable and `tests/run.sh` green:
remove enemies → body rules → tank & sprayer → chemistry → weather → world → relics. GDScript carries every rule it
can; the `dk_voxel` C++ addon changes only for oil chemistry and terrain scale. Placeholder visuals only, no audio.

**Tech Stack:** Godot 4.7 GDScript, `dk_voxel` GDExtension (C++, SCons via `tools/build.sh`), headless tests run by
`tests/run.sh <name>` (each `tests/test_<name>.gd` extends `TestLib`, prints `ok`/`FAIL` per `check()`, ends `<n> failed`).

**Spec:** `docs/superpowers/specs/2026-12-19-no-enemies-redesign-design.md`. It points at the design docs in
`docs/design-docs/`; every number below comes from them unless the spec overrides it. Read the spec first, and the
companion doc named in each task.

## Global Constraints

- Number precedence: the spec's "Decisions the creator made" > `balancing-and-pacing.md` > the system's companion doc > the GDD.
- Solo only, strict permadeath: one `Player.died` ends the run. Health, exposure, grip, tank and relics stay per-`Player`.
- No audio. No new shader files. Placeholder visuals: `GPUParticles3D`/`CPUParticles3D`, `StandardMaterial3D` tints, simple meshes, `Label3D`, `ColorRect` vignettes.
- Gravity stays `24.0 m/s²`; a launch to apex `h` metres is `v = sqrt(2 * 24 * h)` (7 m → 18.3, 14 m → 25.9, 16 m → 27.7, 18 m → 29.4, 25 m → 34.6 m/s).
- Two altitude curves on `Weather`: `strength_at(y) = clamp((y - flood) / 80, 0.1, 1.0)` for forces and fields; `body_strength_at(y) = 0.5 + 0.5 * strength_at(y)` for body damage and exposure.
- Every run-scoped registry (static vars, autoload-like nodes) is reset when a run is freed: `main.restart()` must start clean.
- Follow the codebase's comment style: `##` doc comments in plain sentences, `ponytail:` comments on deliberate shortcuts.
- Delete tests for removed behaviour; never skip them. Every stage's last task runs the whole suite.
- Commit after every task with a message naming the stage, e.g. `redesign 2: climb grip burst`.

## Review Focus

1. **Restart mid-run** (R key or end screen, any phase): the new run has no charged rubber, built cells, exposure, squall state, erosion clocks or `Sight.reach`/`rise_scale` left from the old one. Test in Task 33.
2. **Extreme relic stacks** (15× Deep Tank, 10× Scatter + 10× Echo, 20× Wide Bore): capacity never wraps, at most 18 projectiles per pull, radii respect the soft caps, nothing errors. Test in Task 32.
3. **Full tank displacement edge cases** (tank full of one material, siphon a pulse bigger than capacity, siphon the same material): total never exceeds capacity, no zero-amount entries remain, the new material is held. Test in Task 9.
4. **Several hazards kill in one frame** (night water + burning + lightning): `died` fires once, one end screen. Test in Task 6.
5. **Launched then landing in water** (steam, explosion, rubber, charged rubber): fall damage is measured from the peak, deep daytime water still takes no damage, night water deals its DPS but no fall damage. Test in Task 3 (rule) and Task 15 (launch path).

---

## File map

| File | Responsibility | Tasks |
|---|---|---|
| `game/materials/mat_rules.gd` (new, `class_name MatRules`) | per-material climbable / fall tier / scarcity table | 2 |
| `game/physics/fall.gd` | fall damage by drop height and tier | 3 |
| `game/player/player.gd` | grip, hands busy, shedding, bounce, night water, heal, hook signals | 3–6, 15 |
| `game/player/exposure.gd` (new, `class_name Exposure`) | Cold Snap / Heatwave meters on one player | 20 |
| `game/world/erosion.gd` (new, `class_name Erosion`) | night hull erosion and storm chop of rafts | 7 |
| `game/world/built.gd` (new, `class_name Built`) | which 1 m cells a player sprayed | 3 |
| `game/behaviours/charged_rubber.gd` (new, `class_name ChargedRubber`) | rubber spots holding a 20 s static charge | 15 |
| `game/behaviours/geyser.gd` (new, `class_name Geyser`) | steam updraft plume, replaces `Steam` scald | 14 |
| `game/behaviours/blast.gd` (new, `class_name Blast`) | what an explosion does to players | 13 |
| `game/world/sea_ice.gd` (new, `class_name SeaIce`) | frost-on-sea ice crusts and their melt | 17 |
| `game/run/weather.gd` | schedule, squalls, curves, strike telegraph, surge steam | 18, 19, 21, 24 |
| `game/run/storm_debris.gd` (new, `class_name StormDebris`) | falling wreckage barrage | 22 |
| `game/behaviours/wind.gd` | leeward occlusion | 23 |
| `game/player/tank.gd`, `shot.gd`, `siphon_sprayer.gd`, `nozzles.gd` | displacement, composable shots, caps | 9–11 |
| `addons/dk_voxel/src/core/chemistry/rules/20_wetness.cpp`, `30_fire.cpp`, `chem.h`, `voxel_world.{h,cpp}` | oil blocks wet, oil coat explodes | 12 |
| `addons/dk_voxel/src/terrain/city_terrain.cpp` | scale 1.5, island/spire heights, rubber, oil, glass, pedestals | 25–27 |
| `game/relics/*.gd`, `relics.gd`, `relic.gd`, `stats.gd` | 38 relics, tiers, hooks | 28–32 |
| `game/world/pickups.gd`, `pickup.gd` | dealing by tier, wisp, look-at label | 28 |
| `game/ui/hud.gd` | health bar, grip arc, vignettes, tier colours | 8, 20, 28 |

---

## Stage 1: Remove the enemies

### Task 1: Baseline, then delete mutants

**Files:**
- Delete: `game/mutants/` (all), `tests/test_swarm.gd`, `tests/test_climbers.gd`, `tests/test_swimmers.gd`, `tests/test_down.gd` (+ `.uid` files)
- Modify: `game/main.gd`, `game/main.tscn`, `game/relics/relic.gd`, `game/player/siphon_sprayer.gd`, `game/behaviours/{wind,steam,sight,chem_body}.gd`, `game/physics/fall.gd`, `game/player/nozzles.gd`, `game/run/weather.gd`, `game/look/cel/cel_outline.glsl` (mutant references only)
- Modify tests: mutant parts of `test_contacts`, `test_wind`, `test_chem_body`, `test_flood_hazards`, `test_oil`, `test_nozzles`, `test_siphon_spray`, `test_weather`

**Interfaces:**
- Produces: no `Mutant`, `Swarm`, `Relic.on_kill`, `SiphonSprayer.damage`, `KILL_RANGE`, `_watch`, `_on_died`. A shot hitting a `Player` pushes (`PUSH`) and applies chemistry, no damage. `close_blast()` shoves rigid bodies and players only.

- [ ] **Step 1:** Run `tests/run.sh > /tmp/claude-1000/baseline.txt 2>&1` on `redesign` before any change; note every test already failing in the commit message of this task, so later stages are not blamed for them.
- [ ] **Step 2:** Delete the files above; remove the `Swarm` node from `main.tscn` and its uses in `main.gd` (`_on_phase` keeps only what the clock needs, or goes).
- [ ] **Step 3:** Remove every `Mutant` branch (`grep -rn "Mutant\|mutant\|swarm\|on_kill" game tests` returns nothing except comments you then fix). In `cel_outline.glsl` drop only the mutant mention.
- [ ] **Step 4:** Remove `SiphonSprayer.damage()` and the `p.hurt(dmg)` / `col.hurt(dmg, &"spray")` calls in `_impact`; keep push and chemistry.
- [ ] **Step 5:** Run `godot --headless --path . --editor --quit` then `tests/run.sh`. Expected: every test passes except those in the baseline list.
- [ ] **Step 6:** Launch check: `godot --headless --path . --quit-after 600 res://game/main.tscn 2>&1 | grep -E "SCRIPT ERROR|Parse Error"` prints nothing.
- [ ] **Step 7:** Commit `redesign 1: no enemies`.

---

## Stage 2: Body rules (`balancing-and-pacing.md` §2.1, §3, §4)

### Task 2: Material rule table and density fixes

**Files:** Create `game/materials/mat_rules.gd`; Modify `game/materials/city_materials.tres`, `game/world/surface.gd`; Test `tests/test_materials.gd`

**Interfaces:**
- Produces: `class_name MatRules` with `const BOUNCE := 0.0, SOFT := 0.15, MEDIUM := 0.6, HARD := 1.0, LETHAL := 1.6`; `static func climbable(m: int) -> bool`; `static func fall_tier(m: int) -> float` (unknown/-1 → `HARD`); `static func scarcity(m: int) -> StringName` (`&"abundant"|&"common"|&"localized"|&"scarce"|&"emergent"`). Values: the table in `elements-and-materials.md` §5 (Climb (Dry), Fall Tier, Scarcity columns), with Rubber `climbable = false`, fall tier `BOUNCE`.
- Produces: `Surface.is_slick(s)` returns true when `wetness >= 0.3`, `oil >= 0.2`, `frost >= 0.3`, or `not MatRules.climbable(s.material)`.

- [ ] **Step 1: Failing test** — add to `test_materials.gd`:
```gdscript
	check(MatRules.climbable(Mat.BRICK) and not MatRules.climbable(Mat.CONCRETE) and not MatRules.climbable(Mat.STEEL), "brick climbs, concrete and steel do not")
	check(MatRules.fall_tier(Mat.RUBBER) == 0.0 and MatRules.fall_tier(Mat.FOAM) == 0.15 and MatRules.fall_tier(Mat.TIMBER) == 0.6 and MatRules.fall_tier(Mat.ICE) == 1.0 and MatRules.fall_tier(Mat.STEEL) == 1.6, "fall tiers")
	check(MatRules.scarcity(Mat.RUBBER) == &"scarce" and MatRules.scarcity(Mat.FUEL) == &"scarce", "rubber and oil are scarce")
	var defs := Mat.set_().materials
	check(defs[Mat.GLASS].density >= 2500.0 and defs[Mat.TIMBER].density == 650.0, "glass sinks, timber floats")
	check(Surface.is_slick({"material": Mat.BRICK, "wetness": 0.3, "oil": 0.0, "frost": 0.0}) and Surface.is_slick({"material": Mat.BRICK, "wetness": 0.0, "oil": 0.2, "frost": 0.0}) and not Surface.is_slick({"material": Mat.BRICK, "wetness": 0.0, "oil": 0.0, "frost": 0.0}), "shedding thresholds")
```
- [ ] **Step 2:** `tests/run.sh materials` → FAIL (`MatRules` unknown).
- [ ] **Step 3:** Implement `MatRules` (a `const` dictionary per column keyed by `Mat` ids), set Glass `density = 2500` and Timber `density = 650` in the `.tres`, and rewrite `Surface.is_slick` as above.
- [ ] **Step 4:** `tests/run.sh materials player rafts` → PASS (glass/timber density changes can move raft tests; fix expectations, not the rule).
- [ ] **Step 5:** Commit `redesign 2: material rules`.

### Task 3: Fall damage by drop height, built-cell registry, plain Rubber bounce

**Files:** Modify `game/physics/fall.gd`, `game/player/player.gd`, `game/player/siphon_sprayer.gd`, `game/world/city_world.{gd,tscn}`; Create `game/world/built.gd`; Test `tests/test_player.gd`

**Interfaces:**
- Produces: `Fall.SAFE_DROP := 5.0`, `Fall.PER_METRE := 5.0`; `static func hurt(drop_m: float, tier: float, in_deep_water: bool) -> float` = `0 if deep else max(0, drop_m - 5) * 5 * tier`; `static func landing(city, collider, point, drop_m) -> Dictionary` → `{"damage": float, "material": int, "built": bool}`.
- Produces: `class_name Built extends Node` at `city.built`: `func mark(at: Vector3, radius: float) -> void` (1 m cell hash of the sphere's cells), `func has(at: Vector3) -> bool`, `func clear() -> void`. The sprayer calls `mark` on every terrain `build_sphere`.
- Produces on `Player`: `signal landed(material: int, drop_m: float, built: bool)`; `signal bounced(source: StringName)` (`&"rubber"`, `&"charged_rubber"`, `&"steam"`, `&"blast"`); `var peak_y: float` (highest y since last on floor/wall/water); `const RUBBER_JUMP := 18.3`, `const RUBBER_RESTITUTION := 0.8`; `var land_scale: Callable` (returns a multiplier from relics, default `1.0`; Task 28 wires it).
- Rule: drop = `peak_y - landing y`. Landing on Rubber: no damage, `velocity.y = falling_speed * 0.8` if that exceeds 2 m/s. Jump pressed while standing on Rubber: `velocity.y = RUBBER_JUMP`, emit `bounced(&"rubber")`. Water entry resets `peak_y`.

- [ ] **Step 1: Failing tests** in `test_player.gd`:
```gdscript
	check(Fall.hurt(5.0, 1.6, false) == 0.0 and Fall.hurt(10.0, 1.6, false) == 40.0 and Fall.hurt(25.0, 1.0, false) == 100.0 and Fall.hurt(15.0, 0.15, false) == 7.5, "fall formula (balancing §3.2)")
	check(Fall.hurt(60.0, 1.6, true) == 0.0, "deep water breaks any fall")
	# in the seed-7 city: drop a player 12 m onto the foundation (lethal tier) -> 56 HP lost
	# drop 12 m onto a built 2 m rubber pad -> 0 HP lost, and velocity.y > 0 the frame after landing
	# stand on rubber, press jump -> peak 6..8 m above the pad, bounced(&"rubber") emitted once
	# spray a foam ball on the foundation -> city.built.has(that point) is true; an unbuilt foundation point is false
```
- [ ] **Step 2:** `tests/run.sh player` → FAIL.
- [ ] **Step 3:** Implement `Fall`, `Built`, the `Player` landing/bounce rules and `peak_y` tracking (in `_walk` and on mantle/climb/swim reset). Remove the old speed table `SAFE`/`FALL_HURT`.
- [ ] **Step 4:** `tests/run.sh player` → PASS.
- [ ] **Step 5:** Commit `redesign 2: fall by height, rubber bounce`.

### Task 4: Climb grip burst, hands busy, shedding, overhangs

**Files:** Modify `game/player/player.gd`; Test `tests/test_player.gd`

**Interfaces:**
- Produces on `Player`: `const GRIP := 7.0` (vertical metres), `CLIMB_SPEED := 4.5`, `CLIMB_SPRINT_SPEED := 6.5`, `SPRINT_DRAIN := 1.5`, `GRIP_DELAY := 0.25`, `GRIP_REFILL := 1.5`, `OVERHANG_Y := -0.1` (wall normal y below this is an overhang); `var grip := GRIP`; `func hands_free() -> bool` (`state != CLIMB`).
- Rules: grip drains by vertical metres climbed (×1.5 when sprinting); at 0 the player drops (`state = WALK`, relatch cooldown). Refill starts after 0.25 s on steady flat floor (`is_on_floor()` and floor normal y > 0.7), full in 1.5 s. Latching needs `grip > 0`, a non-slick surface, normal y in `[OVERHANG_Y, CLIMB_NORMAL_MAX_Y]`. `sprayer.step` gets `siphon=false, spray=false` while climbing.

- [ ] **Step 1: Failing tests**:
```gdscript
	# brick wall 20 m tall: hold forward from its foot -> player drops after climbing 6.5..7.5 m (record max y gain)
	# same with sprint -> drops after 4.2..5.2 m
	# after dropping, stand on the floor 0.2 s -> grip unchanged; 1.8 s -> grip == Player.GRIP
	# concrete wall -> never latches; brick wall with wetness 0.3 stamped -> never latches
	# while climbing with siphon+spray intent and stock in the tank -> tank total unchanged after 1 s
```
- [ ] **Step 2:** `tests/run.sh player` → FAIL.
- [ ] **Step 3:** Implement in `_climb`, `_try_climb`, `_physics_process`; drop the old `CLIMB_SPEED 5.5`/`7.5`.
- [ ] **Step 4:** `tests/run.sh player climb` (whatever climbing tests exist) → PASS.
- [ ] **Step 5:** Commit `redesign 2: climb grip burst`.

### Task 5: Surface swimming only, 100 HP with no regen, Dawn heal, flood curve, flotsam

**Files:** Modify `game/player/player.gd`, `game/run/run_clock.gd`, `game/main.gd`; Test `tests/test_run.gd`, `tests/test_water.gd`

**Interfaces:**
- Produces: `Player.MAX_HEALTH := 100.0`, `func heal_full() -> void` (emits `health_changed`); no `BREATH`, `DROWN`, `_breathe`, dive-swimming (the `dive` intent only lets go of a wall). The player always floats with its head above water.
- Produces: `RunClock.RISES = [22.0, 32.0, 42.0, 42.0, 42.0]`; `RunClock.FLOTSAM_MATS: Array[int] = [Mat.FOAM, Mat.TIMBER]`; at Dawn every living player gets `heal_full()`.

- [ ] **Step 1: Failing tests** in `test_run.gd`:
```gdscript
	check(RunClock.RISES == [22.0, 32.0, 42.0, 42.0, 42.0], "flood curve")
	# hurt the player 40, advance the clock through night 1 -> health 100 at the new day; no change during the day
	# every dawn flotsam piece's material is FOAM or TIMBER (read piece meta material_id)
```
and in `test_water.gd`: holding `dive` in deep water for 3 s keeps the head above `flood.level`.
- [ ] **Step 2:** `tests/run.sh run water` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `tests/run.sh run water player` → PASS.
- [ ] **Step 5:** Commit `redesign 2: surface swimming, dawn heal, flood curve`.

### Task 6: Harmful night water

**Files:** Modify `game/world/flood.gd`, `game/run/run_clock.gd`, `game/player/player.gd`; Test `tests/test_water.gd`

**Interfaces:**
- Produces: `Flood.harmful: bool` (true from `NIGHT` start to `DAWN`, set by `RunClock`); `Player.NIGHT_WATER := 14.0` HP/s while `state == SWIM` and `harmful`. A fall into night water takes no fall damage (deep water rule) but the DPS starts at once.

- [ ] **Step 1: Failing tests**:
```gdscript
	# harmful = false, swim 5 s -> health 100
	# harmful = true, swim 1 s -> health 86 +- 1.5
	# harmful = true, also set chem burning and call hurt(200) in the same frame -> died emitted exactly once (count with a lambda)
```
- [ ] **Step 2:** `tests/run.sh water` → FAIL. **Step 3:** Implement; flood material albedo shifts toward dark indigo `Color(0.08, 0.07, 0.2)` while harmful (placeholder tell). **Step 4:** PASS. **Step 5:** Commit `redesign 2: harmful night water`.

### Task 7: Night-water hull erosion and storm chop

**Files:** Create `game/world/erosion.gd`; Modify `game/world/city_world.{gd,tscn}`; Test `tests/test_rafts.gd` (new section) or new `tests/test_erosion.gd`

**Interfaces:**
- Consumes: `city.bodies.all()`, `Bodies.fragment_of`, `VoxelFragment.dig_sphere`/`get_materials`/`get_volume`, `Flood.harmful`, `RunClock.phase_progress()`.
- Produces: `class_name Erosion extends Node` at `city.erosion`; `const RATE := {Mat.FOAM: …, Mat.TIMBER: …, Mat.RUBBER: TIMBER/4}` (m³ of a material's submerged surface removed per second per m² wetted — the builder derives values to hit the targets below); `const RAMP_END := 0.75`; `static func ramp(night_progress: float) -> float` = `1 + 3 * clamp(night_progress / 0.75, 0, 1)`; `const CHOP := …` (rolling impulse on floating rafts while harmful). Only floating `VoxelFragment` bodies erode; static terrain never does. Sea-Ice is `SeaIce`'s (Task 17), not erosion's.

- [ ] **Step 1: Failing tests** (`tests/test_erosion.gd`, real city, `flood.harmful = true`, clock held at night progress 0 unless stated):
```gdscript
	check(Erosion.ramp(0.0) == 1.0 and Erosion.ramp(0.375) == 2.5 and Erosion.ramp(0.75) == 4.0 and Erosion.ramp(1.0) == 4.0, "ramp")
	# 3x3x1 m foam slab afloat -> gone (freed or volume < 0.5 m3) within 18..32 s
	# 3x3x1 m timber slab -> gone within 60..90 s
	# 120 m3 foam slab (8x5x3) and 120 m3 foam cube (~4.93 m), clock driven through a whole night (step_time) -> both gone before dawn
	# 120 m3 timber slab and cube -> gone before dawn; 120 m3 rubber cube -> gone before dawn
	# harmful = false: the 3x3x1 foam slab is intact after 30 s
	# a static foam wall built into the terrain under the flood -> same volume after 30 s
```
Mark the full-night cases slow (add `erosion` to `SLOW` in `tests/run.sh`).
- [ ] **Step 2:** `tests/run.sh erosion` → FAIL. **Step 3:** Implement; tune `RATE` until the windows hold. **Step 4:** PASS. **Step 5:** Commit `redesign 2: night hull erosion`.

### Task 8: HUD health bar, grip arc, night-water vignette; stage 2 check

**Files:** Modify `game/ui/hud.gd`, `game/player/player.gd` (move `_add_vignette` into HUD); Test `tests/test_hud.gd`

**Interfaces:**
- Produces HUD nodes by name: `HealthBar` (`ProgressBar`, 0..100, bottom-left under `MixBar`, red tint below 25), `GripArc` (a `Control` drawing an arc of `grip / GRIP`; `visible` only while climbing or `grip < GRIP`), `Vignette` (`ColorRect` with a `ShaderMaterial` built in code like the current one, `func set_tint(kind: StringName, amount: float)` for `&"hurt"|&"night_water"|&"cold"|&"heat"|&"fire"|&"shock"`; colours from `world-readability.md` §1.1).

- [ ] **Step 1: Failing tests**: health 60 → `HealthBar.value == 60`; grounded full grip → `GripArc.visible == false`; climbing → `true`; swimming in harmful water → vignette `night_water` amount > 0.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** `tests/run.sh hud` PASS.
- [ ] **Step 5: Stage check:** `tests/run.sh` (all) green except the baseline list; launch check from Task 1 Step 6 clean.
- [ ] **Step 6:** Commit `redesign 2: hud health and grip`.

---

## Stage 3: Tank and sprayer (`elements-and-materials.md` §7, `relics.md` §2–3)

### Task 9: Tank without decay, with proportional displacement

**Files:** Modify `game/player/tank.gd`, `game/player/siphon_sprayer.gd`; Test `tests/test_tank.gd`

**Interfaces:**
- Produces: no `DECAY_HALF_LIFE`, no `decay()`. `fill(m, s, n) -> int` always takes `min(n, capacity)` units: when room is short, other materials lose units in proportion to their amounts first (largest-remainder rounding, never below 0, entries at 0 erased). `store()` returns `{"gained": int, "displaced": int}`.

- [ ] **Step 1: Failing tests** (replace the decay and "full tank takes nothing" checks):
```gdscript
	var t := Tank.new(); t.capacity = 100
	t.fill(Mat.CONCRETE, {}, 60); t.fill(Mat.STEEL, {}, 40)
	check(t.fill(Mat.WATER, {}, 20) == 20 and t.total() == 100 and t.amount_of(Mat.WATER) == 20 and t.amount_of(Mat.CONCRETE) == 48 and t.amount_of(Mat.STEEL) == 32, "a full tank displaces in proportion")
	check(t.fill(Mat.FOAM, {}, 500) == 100 and t.total() == 100 and t.held.size() == 1, "a pulse bigger than the tank leaves only it")
	check(t.fill(Mat.FOAM, {}, 10) == 10 and t.total() == 100 and t.amount_of(Mat.FOAM) == 100, "the same material tops itself up")
	check(t.held.values().all(func(e): return int(e.amount) > 0), "no empty entries")
	# a burning timber unit held 300 s of _physics_process keeps temperature and fire_strength exactly
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement; remove the `tank.decay` call in `SiphonSprayer._physics_process`; `_finish_pulse` passes `displaced` instead of `lost` (rename the `on_siphon` pulse key to `displaced`). **Step 4:** `tests/run.sh tank siphon_spray` PASS. **Step 5:** Commit `redesign 3: tank displacement, no decay`.

### Task 10: Composable shots; port Mortar, Jet, Wide Coat

**Files:** Modify `game/player/shot.gd`, `game/player/siphon_sprayer.gd`, `game/player/nozzles.gd`, `game/relics/{mortar,jet,wide_coat}_relic.gd`; Test `tests/test_siphon_spray.gd`, `tests/test_nozzles.gd`

**Interfaces:**
- Produces on `Shot`: `trajectory: StringName = &"stream"` (`&"mortar"|&"jet"|&"cannonball"`), `veneer := false`, `veneer_scale := 3.0`, `ribbon_len := 0.0`, `pellets := 1`, `bounces := 0`, `echoes := 0`; no `delivery`. `const MAX_PROJECTILES := 18`.
- Rules (`relics.md` §2): `mortar` and `jet` both set → `cannonball` (radius × 2.0, speed 30, gravity 6, recoil × 4 — builder's call within "huge radius + high flat velocity + massive recoil"). `veneer` paints instead of building a ball: reuse `Nozzles.deliver_cone` area logic with surface area × `veneer_scale`, thin shell. `pellets` fan in a 12° cone, each 0.7× radius. `bounces` reflect off terrain N times, leaving a 0.6× radius build at each bounce. `echoes` re-fire `0.15 s` apart, `0` cost, 0.7× radius, along the live aim. `ribbon_len` builds a chain of spheres every `radius` metres along the path up to `ribbon_len`, paying 1 unit per sphere. `pellets * (1 + echoes)` is capped at 18; excess pellets add to per-pellet radius instead.
- Mortar relic sets `trajectory = &"mortar"` with `relics.md` #25 values; Jet #26; Wide Coat #27 sets `veneer = true`, `veneer_scale = 3.0 + 0.8 * (n - 1)`.

- [ ] **Step 1: Failing tests**:
```gdscript
	# mortar only -> one projectile, radius 1.0 (0.5 * 2.0), cost 4; jet only -> speed 46.8 (26 * 1.8), gravity 3.5
	# mortar + jet -> shot.trajectory == &"cannonball"
	# wide_coat -> hitting a wall paints its surface and builds no ball deeper than 0.5 m
	# shot.pellets = 5 -> 5 projectiles in flight after one pull; pellets 10 + echoes 2 -> at most 18 ever in flight from one pull
	# bounces 1 at a wall at 45 deg -> two builds (one at the wall, one where it lands)
	# ribbon_len 8 over a gap -> solid at the midpoint of the gap after the shot lands
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement the firing pipeline in `spray_once` / `_physics_process` (projectile dicts gain `bounces_left`, `ribbon_from`); `Nozzles.aim_dir` takes `trajectory`. **Step 4:** `tests/run.sh siphon_spray nozzles paint relics` PASS. **Step 5:** Commit `redesign 3: composable shots`.

### Task 11: Soft caps with overflow

**Files:** Modify `game/player/siphon_sprayer.gd`; Test `tests/test_siphon_spray.gd`

**Interfaces:**
- Produces: `const DIG_CAP := 5.5`, `SHOT_CAP := 3.5`, `REACH_CAP := 28.0`; `func dig_yield() -> float` (= `max(1, raw_dig_radius / 5.5)³`, multiplies units stored per pulse); `func shot_efficiency() -> float` (= `max(1, raw_shot_radius / 3.5)`, divides shot cost, min 1 unit). `dig_radius()` and shot radius clamp to the caps; `reach()` clamps to 28. Remove `MAX_DIG_RADIUS := 30.0`.

- [ ] **Step 1: Failing tests**: 20 Wide Bore stacks → `dig_radius() == 5.5` and `dig_yield() > 1.0`; 20 Heavy Shot → fired radius 3.5; 20 Long Reach → `reach() == 28.0`.
- [ ] **Step 2–4:** FAIL → implement → `tests/run.sh siphon_spray` PASS.
- [ ] **Step 5: Stage check:** full suite + launch check. **Step 6:** Commit `redesign 3: soft caps`.

---

## Stage 4: Chemistry (`elements-and-materials.md` §4, §8)

### Task 12: C++ oil blocks wetness; every oil coat explodes

**Files:** Modify `addons/dk_voxel/src/core/chemistry/chem.h`, `rules/20_wetness.cpp`, `rules/30_fire.cpp`, `sim.{h,cpp}`, `voxel_world.{h,cpp}`, `addons/dk_voxel/src/selftest.cpp`, `game/materials/city_materials.tres`; Test `selftest.cpp`, `tests/test_oil.gd`

**Interfaces:**
- Produces in `chem.h`: `constexpr float OIL_FUSE = 0.4f;` `constexpr float OIL_THICK = 0.5f;` `constexpr float OIL_BLAST_THIN = 2.5f, OIL_BLAST_THICK = 4.0f;` power 3 thin, 4 thick. `CellChange` gains `float oil = 0.0f` (concentration at fuse end).
- Rules: in `20_wetness`, a cell with `F_oil >= OIL_IGNITION` gains no wetness (seepage, soak, and `add_element_*` wetness sources). In `30_fire`, an oiled cell (`>= OIL_IGNITION`, not gelled `frost > OIL_FROST_GEL`) that ignites gets `burn = OIL_FUSE`, or one tick when `F_charge > 0.5` (spark); when that fuse ends it is a `transition(c, c.material, exploded=true)` carrying `oil` (the voxel stays; the blast decides what goes). `VoxelWorld::Blast` gains `float oil`; `drain_explosions` groups oil blasts within 4 m and calls `explode_from(centre, oil >= 0.5 ? 4.0 : 2.5, oil >= 0.5 ? 4 : 3, 800, material)`. Fuel (`Mat.FUEL`) drums keep their own path with `explosion_radius = 5.5` in the `.tres`. Steel (5) and Foundation never break (power ≤ 4 already guarantees it).

- [ ] **Step 1: Failing selftest cases** in `selftest.cpp`: an oiled (0.3) brick cell lit by fire → no change for 0.3 s, `exploded` change with `oil ≈ 0.3` by 0.5 s; same cell with `charge 1.0` → exploded on the first tick; `frost 0.5` → never; an oiled cell offered wetness stays dry.
- [ ] **Step 2:** `tools/build.sh --test` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `tools/build.sh --test` → PASS. Then in `tests/test_oil.gd`: oil-coated concrete wall lit with a burning timber shot → `world.exploded` fires once with radius 2.5..4.0 and the wall has a hole; frosted oil coat lit → no signal in 3 s.
- [ ] **Step 5:** `tests/run.sh oil elements spread frost` PASS. Commit `redesign 4: oil always explodes`.

### Task 13: Explosions launch players

**Files:** Create `game/behaviours/blast.gd`; Modify `game/world/city_world.{gd,tscn}`, `game/world/flood_hazards.gd`; Test `tests/test_oil.gd`

**Interfaces:**
- Consumes: `VoxelWorld.exploded(center, radius, result)`.
- Produces: `class_name Blast extends Node` at `city.blast`; `const CHIP := 5.0` HP; `static func launch_speed(radius: float) -> float` (2.5 m → `sqrt(2*24*10)` ≈ 21.9 (10 m apex), 4.0 → 30.5 (18–22 m), 5.5 → 34.6 (22–25 m); linear between); players within `radius * 1.5` get `hurt(CHIP)` and `velocity += away * launch_speed * falloff` (falloff `clamp(1 - d / (1.5 r), 0.3, 1)`), then `bounced(&"blast")`. Oil slicks on the sea (`FloodHazards`, `&"slick"`) explode via `city.world.explode(at, 4.0, 4, 800)` when lit instead of burning; `SLICK_LIFE := 90.0`.

- [ ] **Step 1: Failing tests**: player 1 m from a 4.0 blast → health 95 and peak ≥ 16 m; player 8 m away → untouched; a lit oil slick zone → one `exploded`.
- [ ] **Step 2–4:** FAIL → implement → PASS (`tests/run.sh oil flood_hazards`). **Step 5:** Commit `redesign 4: blasts launch players`.

### Task 14: Steam geysers

**Files:** Create `game/behaviours/geyser.gd`; Delete `game/behaviours/steam.gd` (move `rigid_hits` to `geyser.gd` and update callers); Modify every `Steam.burst` caller (`grep -rn "Steam\." game`); Test `tests/test_elements.gd`

**Interfaces:**
- Produces: `class_name Geyser extends Node3D`; `static func erupt(city: CityWorld, at: Vector3, strength := 1.0) -> void`; `const RADIUS := 2.5, HEIGHT := 14.0, LIFE := 2.5, LIFT := 25.9` (m/s up for a player, once per geyser per player); rigid bodies get the old impulse scaled; players and walls in the column get `wetness`; 0 damage; emits `bounced(&"steam")`. White particle column placeholder.

- [ ] **Step 1: Failing tests**: player at the base of an erupting geyser → health unchanged, apex 12–16 m above the base, `chem.wet > 0.3`; a player 4 m to the side → not lifted.
- [ ] **Step 2–4:** FAIL → implement → `tests/run.sh elements chem_body` PASS. **Step 5:** Commit `redesign 4: steam geysers launch`.

### Task 15: Charged Rubber catapult

**Files:** Create `game/behaviours/charged_rubber.gd`; Modify `game/player/player.gd`, `game/player/siphon_sprayer.gd`, `game/behaviours/contact_rules.gd`; Test `tests/test_player.gd`

**Interfaces:**
- Produces: `class_name ChargedRubber extends Node` at `city.charged_rubber`; `const LIFE := 20.0`; `func charge(at: Vector3, radius: float) -> void` (marks 1 m cells), `func is_charged(at: Vector3) -> bool`, `func clear() -> void`; scans every 0.5 s for Rubber surfaces near players whose voxels read `charge >= 0.3` and charges them. A charged shot (`state.charge >= 0.5`) hitting Rubber charges it. Placeholder: cyan particles on charged spots.
- Produces on `Player`: jump on charged Rubber → `velocity = surface_normal * 27.7` (14–18 m along the normal), `bounced(&"charged_rubber")`; never shocks.

- [ ] **Step 1: Failing tests**: flat rubber pad, `charge(pad, 1.5)`, jump → apex 14–18 m, `bounced("charged_rubber")`; a 45° pad → horizontal travel > 10 m before landing; after 21 s `is_charged` is false; launched off a charged pad over deep day water → lands with 0 damage (Review Focus 5).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 4: charged rubber`.

### Task 16: Magnets read static steel, pull rafts and relics

**Files:** Modify `game/behaviours/magnet.gd`, `game/world/pickup.gd`; Test `tests/test_elements.gd`

**Interfaces:**
- Produces: `Magnet.REACH := 9.0`, `MOST := 40.0`; sources are charged (`>= 0.5`) Steel/Rusted Steel fragments **and** static terrain cells near players (sampled every `EVERY`); targets are loose steel fragments, rafts whose steel + rusted steel mass is `>= 15%`, and `Pickup`s (pickups become movable: `Pickup` gets `var pull := Vector3.ZERO` applied in `_physics_process`).

- [ ] **Step 1: Failing tests**: charged static steel wall, a steel-ballasted raft 7 m away → moves toward it within 3 s; a plain foam raft → does not; a pickup 6 m away → moves toward it.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 4: magnets`.

### Task 17: Sea-ice crusts; shock ripples detonate slicks; stage 4 check

**Files:** Create `game/world/sea_ice.gd`; Modify `game/player/siphon_sprayer.gd` (`_flood_impact`), `game/world/flood_hazards.gd`; Test `tests/test_flood_hazards.gd`

**Interfaces:**
- Produces: `class_name SeaIce extends Node` at `city.sea_ice`; `func crust(at: Vector3) -> RigidBody3D` spawns a 2.5 m wide, 0.5 m thick `Mat.ICE` fragment on the water; `const MELT_DAY := 25.0, MELT_NIGHT := 10.0`, halved when `Weather.tonight` has `&"surge"` (Task 24 reads it); melts by freeing the body. A shot whose state has `frost >= 0.3` landing on open sea calls `crust`. A `&"shock"` zone overlapping a `&"slick"` zone detonates it (Task 13 path).

- [ ] **Step 1: Failing tests**: frosted rubble shot on the sea → an ice body floats there; it is gone after 25–27 s by day and 10–12 s with `flood.harmful`; a shock zone added over a slick → one `exploded`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Stage check:** `tools/build.sh --test`, full suite, launch check. **Step 6:** Commit `redesign 4: sea ice`.

---

## Stage 5: Weather (`weather-and-nights.md`, `balancing-and-pacing.md` §4, spec altitude table)

### Task 18: Front roster, schedule, compatibility; Storm Debris horizon outline

**Files:** Modify `game/run/weather.gd`, `game/look/front_sky.gd`; Test `tests/test_weather.gd`, `tests/test_sky.gd`

**Interfaces:**
- Produces: front ids stay `&"cold", &"wind", &"surge", &"thunder", &"heat", &"rain", &"fog"` plus new `&"debris"`; `const SHELTER: Array[StringName] = [&"cold", &"debris", &"wind"]`, `RELOCATE = [&"surge", &"thunder", &"heat"]`, `MODIFIERS = [&"rain", &"fog"]`; `const CLASHES` = the ✗ cells of §7.2 (`cold-heat`, `thunder-heat`, `thunder-rain`, `heat-rain`, `rain-fog`); `static func schedule(run_seed: int) -> Array` follows §7.1 exactly (N1 `[]`; N2 one primary; N3 one primary + 50% one compatible modifier; N4 50/50 primary+modifier or two compatible primaries; N5 two fronts, 70% one shelter + one relocate, else primary + modifier), no primary on consecutive nights. `FrontSky.TINT[&"debris"] = Color(0.48, 0.42, 0.36)` with a jagged shard-bank `outline`.

- [ ] **Step 1: Failing tests** over seeds 1..500: night 1 empty; night 2 exactly one front, a primary; night 3 one primary and at most one modifier; nights 4–5 two fronts; no schedule contains a clash pair; no primary repeats on consecutive nights; across the 500 seeds every one of the 8 fronts appears; night 5 shelter+relocate share is 0.6..0.8. `FrontSky.outline(&"debris").size() > 3`.
- [ ] **Step 2–4:** FAIL → implement → `tests/run.sh weather sky` PASS. **Step 5:** Commit `redesign 5: front schedule`.

### Task 19: Squalls and lulls; the two altitude curves

**Files:** Modify `game/run/weather.gd`, `game/behaviours/wind.gd`; Test `tests/test_weather.gd`

**Interfaces:**
- Produces: `func body_strength_at(y: float) -> float` (`0.5 + 0.5 * strength_at(y)`); `func squall() -> StringName` (`&"lull"`, `&"telegraph"`, `&"squall"`), `func gust() -> float` (lull `0.3`, telegraph `0.3`, squall `1.0`; `0.0` when not `active()`); seeded per night: squall `15–20 s`, lull `10–15 s`, the last `2.0 s` of each lull is `&"telegraph"`. Dusk ramps everything `0 → 1` over the dusk (`func ramp() -> float`). The wind cone's force, rain, heat and cold patch rates multiply by `gust() * ramp()`. Placeholder tells: white streak particles round players during wind telegraph/squall.

- [ ] **Step 1: Failing tests**: `body_strength_at(flood) == 0.55`, `body_strength_at(flood + 80) == 1.0`; over one simulated night the squall durations all lie in 15..20 s, lulls in 10..15 s, each squall preceded by 2 s of telegraph; same seed → same sequence; `gust()` is 0 by day.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 5: squalls`.

### Task 20: Cold Snap and Heatwave exposure

**Files:** Create `game/player/exposure.gd`; Modify `game/player/player.tscn` or `player.gd` (add as child `Exposure`), `game/ui/hud.gd`; Test new `tests/test_exposure.gd`

**Interfaces:**
- Consumes: `Weather.tonight`, `squall()`, `body_strength_at`, `WindCone.sheltered` (Task 23 — until then treat as not sheltered), `Surface.read`, `city.world.get_chemistry(at)`.
- Produces: `class_name Exposure extends Node`; `var cold := 0.0`, `var heat := 0.0` (0..1, full = harmed); `const COLD_FILL := 20.0, COLD_SQUALL_FILL := 8.0, HEAT_FILL := 18.0, HEAT_FLARE_FILL := 8.0, DPS := 5.0, FIRE_REACH := 6.0, LINGER := 3.0, LINGER_MOVE := 2.0`. Fill rate = `body_strength / fill_seconds` (×2 cold when `chem.wet > 0.3`; squall fill used when `squall() == &"squall"`, the cold one only if not sheltered). Cold drains fast (to 0 in 3 s) within 6 m of a voxel with `temperature >= 250` or `burn > 0` (sample 12 points on a 6 m sphere shell + the floor every 0.25 s). Heat builds only on dry footing after `LINGER` s within `LINGER_MOVE` m of the same spot; drops (to 0 in 4 s) on wet/Ice/Snow footing, when wet, or once moved. At 1.0: `hurt(DPS * body_strength * dt)`. HUD vignette `cold`/`heat` follows the meters.

- [ ] **Step 1: Failing tests** (real city, forced `tonight`): Cold Snap lull at waterline, no fire → `cold == 1.0` at 36 ± 2 s; at +80 m → 20 ± 1 s; next to a burning timber block → stays below 0.2 for 60 s; Heatwave standing still on dry concrete at +80 m → `heat == 1.0` within 21 ± 2 s; walking a 10 m loop → stays below 0.3; health drops 2.75 ± 0.3 HP/s once frozen at the waterline.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 5: exposure`.

### Task 21: Thunderstorm telegraph, craters, wavefront, rubber harvest

**Files:** Modify `game/run/weather.gd`; Test `tests/test_weather.gd`

**Interfaces:**
- Produces: `const STRIKE_TELEGRAPH := 2.0`, `STRIKE_EVERY := 12.0` (8 during squalls), `BOLT := 55.0`, `PULSE := 20.0`, `CRATER := 2.0`; `func strike()` now picks the target, shows a blue crackle at it for 2 s (`signal strike_warned(at: Vector3)`), then resolves: `city.world.explode(at, CRATER, 4, 600)` unless the target is Steel (then charge `1.0` stamped through the connected steel by the existing charge rule); players within 1.5 m take `BOLT * body_strength`; players standing on wet or steel floor within 8 m take `PULSE * body_strength` unless standing on Rubber; Rubber at the target is charged via `city.charged_rubber.charge(at, 2.0)` instead of cratered. Oil detonation comes from Task 12 (charge offer).

- [ ] **Step 1: Failing tests**: forced thunder, steel post highest → `strike_warned` fires, nothing changes for 1.9 s, then the post holds charge; a concrete roof target → hole of ~2 m; player on the struck spot at +80 m → health 45 ± 1; on a rubber pad there → health 100 and the pad `is_charged`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 5: thunderstorm`.

### Task 22: Storm Debris barrage

**Files:** Create `game/run/storm_debris.gd`; Modify `game/run/weather.gd` (add as child when `&"debris"` is tonight); Test new `tests/test_debris_storm.gd`

**Interfaces:**
- Produces: `class_name StormDebris extends Node`; `const TELEGRAPH := 1.2, HIT := 30.0, PER_SQUALL_SECOND := 1.5` (pieces per second per player during squalls, 0.1 in lulls), `SPREAD := 20.0` m round each player; each piece shows a dark shadow disc at its landing spot for 1.2 s, then falls (kinematic, fast) and on impact: players within 1.2 m take `HIT * body_strength` + 8 m/s knockback; voxels of hardness ≤ 2 in a 1.0 m ball are removed (`dig_sphere(at, 1.0, 2)`); hardness 3–4 count hits per 1 m cell — 2nd hit turns Concrete/Brick/Stone/Permafrost/Rock there into Broken Concrete (`build_sphere` over a dig), 3rd removes it; Steel (5) untouched.

- [ ] **Step 1: Failing tests**: one piece forced onto a foam roof → hole; onto a concrete roof → intact after 1 hit, broken concrete after 2, hole after 3; onto steel → intact after 5; a player in the open under a piece at +80 m → health 70 ± 1; under a concrete roof → 100.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 5: storm debris`.

### Task 23: Cyclone leeward shelter and shot deflection

**Files:** Modify `game/behaviours/wind.gd`, `game/player/siphon_sprayer.gd`; Test `tests/test_wind.gd`

**Interfaces:**
- Produces: `static func sheltered(city: CityWorld, at: Vector3, dir: Vector3) -> bool` — a `city.world.raycast(at, -dir, 12.0)` hits solid terrain; sheltered bodies get `0.05×` the push. Projectiles in flight while the front blows gain `dir * strength * gust() * 0.02` m/s² (builder may tune the factor; deflection must be visible on a 20 m shot).

- [ ] **Step 1: Failing tests**: forced wind, player behind a 4 m wall (wall upwind) → push magnitude ≤ 0.05× of an exposed player's; a shot fired across the wind lands > 1 m downwind of where it lands in calm.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 5: leeward shelter`.

### Task 24: Surge steam; stage 5 check

**Files:** Modify `game/run/weather.gd`, `game/world/sea_ice.gd`; Test `tests/test_weather.gd`

**Interfaces:**
- Produces: `const SURGE_STEAM := 18.0` HP/s base, `SURGE_BAND := 12.0` m, `SURGE_ROOF := 6.0` m; during Surge squalls a player whose feet are within 12 m above the flood and who has solid terrain within 6 m straight up takes `SURGE_STEAM * body_strength_at(y)` per second; dark red-orange particle placeholder around them. Surge halves sea-ice melt (`SeaIce` reads `weather.tonight`).

- [ ] **Step 1: Failing tests**: forced surge squall, player 3 m above the flood under a roof → 10 ± 1 HP lost in 1 s; same with no roof → 0; 20 m above the flood under a roof → 0.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Stage check:** full suite + launch check + `tests/run.sh sweep` (slow) green. **Step 6:** Commit `redesign 5: surge steam`.

---

## Stage 6: World (`archipelago-and-pois.md` §1, §3, §5, §6)

### Task 25: World scale 1.5; island and spire heights; seed invariants

**Files:** Modify `addons/dk_voxel/src/terrain/city_terrain.cpp`; Create `tests/test_seed_invariants.gd`; Modify `tests/test_city.gd`, `tests/test_start.gd`, `tests/test_world.gd`, `tests/test_landmarks.gd` expectations

**Interfaces:**
- Produces: `WORLD_SCALE = 1.5f`; Floating Island tops in 135–195 m and Beacon Spire tops in 215–290 m regardless of `S` (rework the `by_lo/by_hi * S` placement so these bands hold); POI counts per §5.1 (≥5 islands, ≥4 ships, ≥4 ruin clusters, ≥3 walls, ≥5 floating islands, 1 spire + 1 far spire); a 35 m clear bay at the origin with an island and a ruin cluster within 250 m. Read POIs through the existing generator API used by `Landmarks.deal` / `get_spawn_points`.

- [ ] **Step 1: Failing test** `test_seed_invariants.gd` for seeds 1..20: counts per archetype; every floating island top in [135, 195]; spire top in [215, 290]; a boiler, a cryo and a mast landmark exist; `get_spawn_points` capacity `crate_low + 2*crate_mid + 3*crate_high >= 32`.
- [ ] **Step 2:** FAIL. **Step 3:** Implement; `tools/build.sh`. **Step 4:** `tests/run.sh seed_invariants city start world landmarks` PASS (update scale-dependent expectations; note in the commit which ones changed and why).
- [ ] **Step 5:** Commit `redesign 6: world scale 1.5`.

### Task 26: Scarce Rubber and Oil, Glass panes

**Files:** Modify `addons/dk_voxel/src/terrain/city_terrain.cpp`, `game/world/landmarks.gd` (oil pools unlit next to boilers); Test `tests/test_seed_invariants.gd`

**Interfaces:**
- Produces: Rubber fender pockets at the waterline of ≥3 islands and ≥3 ships; unlit oil (`F_oil` stamped, never lit) pools + `Mat.FUEL` drums on ≥3 ships next to the boiler; ≥2 small Rubber caches on floating islands / spire; Glass panes on walls, floating islands, spire (`CITY_GLASS`); fix the `Mat.GLASS` comment in `material_ids.gd`. Generator exposes counts through `get_spawn_points("rubber")`, `("fuel")` or an equivalent query the test can read (builder's choice; name it in the test).

- [ ] **Step 1: Failing test** additions for seeds 1..20: rubber pockets on islands ≥3 and ships ≥3; fuel drums on ships ≥3; high rubber caches ≥2; voxel sampling of a spire facade finds Glass.
- [ ] **Step 2–4:** FAIL → implement + rebuild → PASS. **Step 5:** Commit `redesign 6: scarce rubber and oil, glass`.

### Task 27: Relic pedestals on supports; landmarks die under the flood; stage 6 check

**Files:** Modify `addons/dk_voxel/src/terrain/city_terrain.cpp`, `game/world/landmark.gd`; Test `tests/test_seed_invariants.gd`, `tests/test_landmarks.gd`

**Interfaces:**
- Produces: about one in three `crate_low`/`crate_mid` spots sits on a thin Timber or Rubble support column (1 m wide) so that digging or burning it drops the pickup (pickups already fall when unsupported? — if not, `Pickup` becomes a `RigidBody3D`-backed body or raycasts down each second and falls; builder's choice, tested). `Landmark.alive` turns false once `flood.level > global_position.y + CORE` (verify; add a test).

- [ ] **Step 1: Failing tests**: on seed 7, dig out a pedestal's support → its pickup ends up lower within 3 s; a boiler landmark with the flood raised over it → `alive == false` and stops stamping heat.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Stage check:** full suite + launch check. **Step 6:** Commit `redesign 6: pedestals, landmark death`.

---

## Stage 7: Relics (`relics.md`)

### Task 28: Relic base, tiers, hooks, dealing, pickup look

**Files:** Modify `game/relics/relic.gd`, `game/relics/relics.gd`, `game/player/relic_set.gd`, `game/player/player.gd`, `game/world/pickups.gd`, `game/world/pickup.gd`, `game/ui/hud.gd`; Test `tests/test_relics.gd`, `tests/test_pickups.gd`

**Interfaces:**
- Produces on `Relic`: `func tier() -> StringName` (`&"common"|&"uncommon"|&"rare"|&"chaotic"`, default common); `color()` returns the tier colour by default (`Relics.TIER_COLOR = {common: Color.WHITE, uncommon: Color(0.2, 0.85, 0.4), rare: Color(1.0, 0.8, 0.2), chaotic: Color(0.7, 0.2, 0.8)}`); hooks `on_bounce(source: StringName)`, `on_air_tick(dt: float)`, `on_land(material: int, impact_speed: float, built: bool) -> float` (multiplier on fall damage, default 1.0).
- Produces on `RelicSet`: `func land_scale(material: int, speed: float, built: bool) -> float` (product of every relic's `on_land`). `Player` wires `land_scale`, emits `on_bounce` from `bounced` and `on_air_tick` every airborne physics frame.
- Produces on `Pickups`: `const SOLO_TOTAL := 32`, `GUARANTEED_COUNT := 4`; `const TIER_WEIGHTS := {&"crate_low": [72, 20, 5, 3], &"crate_mid": [50, 30, 14, 6], &"crate_high": [25, 30, 30, 15]}` (common, uncommon, rare, chaotic); a spot's tier is rolled first, then a relic within the tier by `weight()`; Intake has `weight() = 0.5` and the first 4 slots on spots below 45 m are Intake (≥2 of them).
- Produces on `Pickup`: a tall thin emissive cylinder (0.08 m × 6 m) in tier colour as the wisp, visible to 90 m (`visibility_range_end`); a `Label3D` (title in tier colour + blurb) shown when the local camera is within 6 m and aiming within 15°; `[E]` appended within 2.5 m.

- [ ] **Step 1: Failing tests**: every relic in `Relics.ALL` has a non-empty `tier()`, `title()`, `blurb()`; `Pickups.deal` for seeds 1..20 returns 32 relics with ≥4 Intake and ≥2 Intake below 45 m; over 2000 rolls of `crate_high` the chaotic share is 0.12..0.18; a pickup's label is hidden at 10 m and shown at 4 m looking at it; `RelicSet.land_scale` with no relics is 1.0.
- [ ] **Step 2–4:** FAIL → implement → `tests/run.sh relics pickups hud` PASS. **Step 5:** Commit `redesign 7: relic tiers and dealing`.

For Tasks 29–32: each relic is one file `game/relics/<id>_relic.gd`, `class_name <Id>Relic extends Relic`, registered in `Relics.ALL`, with `id`, `title`, `blurb` (verbatim from the One-Line Blurb column), `tier`, and the effect, curve and hooks from its `relics.md` §4 row. New stats go into `Stats` as needed (`SHOT_COST`, `DIG_YIELD`). Each relic gets one test in `tests/test_relics.gd` that checks its effect at 1 and 2 stacks (or its trigger firing on the right count) — the test lines below name what to assert.

### Task 29: Common tier (12)

**Files:** Modify existing `intake, deep_tank, wide_bore, quick_pull, long_reach, heavy_shot, fast_trigger, backdraft` relics (drop the PLACEHOLDER comments, match §4.1 numbers); Create `featherweight, salvo_pump, footing_spray, soft_touch`.

- [ ] **Step 1: Failing tests**: Intake 1/2 stacks → hardness 2/3, 6 stacks → hardness 5 and dig radius ×1.2; Deep Tank 2 → capacity 1200; Wide Bore 1 → 1.2 m; Quick Pull 2 → 9.0/s; Long Reach 1 → 5.0 m; Heavy Shot 1 → 0.59 m; Fast Trigger 1 → fire rate 1.25; Backdraft 2 → recoil ×1.7; Featherweight 1 → over 2000 shots 12–18% free; Salvo Pump 1 → every 6th pulse doubles; Footing Spray 1 → spraying a wall 3 m away while grip is 0 → grip 2.8 (40% of 7); Soft Touch 1 → `on_land(_, _, true)` ≈ 0.645, `false` → 1.0.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 7: common relics`.

### Task 30: Uncommon tier (12)

**Files:** Create `mix_catalyst, altitude_amp, magnetic_bore, ember_cadence, rime_cadence, arc_cadence, flash_set, siphon_momentum, thermal_siphon, draft_stabilizer, airbrake_siphon, rebound_charge`.

- [ ] **Step 1: Failing tests**: Mix Catalyst 1 with 3 materials → shot radius ×1.3, fire rate ×1.36; Altitude Amp 1 at +80 m → reach ×1.5, at waterline ×1.0; Magnetic Bore 1 → a shard 5 m away moves toward the nozzle on a pulse; Ember Cadence 1 → shot 8 carries 750 °C, 2 stacks → every 6th; Rime 1 → 8th frost 1.0; Arc 1 → 10th charge 1.0, 2 stacks → every 7th; Flash-Set 1 → a wet rubble shot leaves Permafrost; Siphon Momentum 1 → after 10 s continuous siphoning dig radius ×1.5, back to base 3 s after stopping; Thermal Siphon 1 → siphoning a 300 °C block gives fire rate ×1.3 for 6 s; Draft Stabilizer 1 → wind push while spraying ×0.556; Airbrake Siphon 1 → airborne siphon fall speed ×0.645 of normal after 1 s; Rebound Charge 1 → after `on_bounce` the next 3 shots are radius ×1.8 and cost 0.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 7: uncommon relics`.

### Task 31: Rare tier (8)

**Files:** `mortar, jet, wide_coat` already ported (Task 10; add `tier() = &"rare"` and the stacking terms); Create `spanning_ribbon, scatter_cluster, ricochet_glob, echo_nozzle, alchemist_press`.

- [ ] **Step 1: Failing tests**: Mortar 2 → radius ×2.35; Jet 2 → speed ×2.1, recoil ×3.1; Wide Coat 2 → `veneer_scale` 3.8; Ribbon 1/2 → `ribbon_len` 8/12; Scatter 1/2 → pellets 3/5, cost ×1.5; Ricochet 2 → `bounces` 2; Echo 1 → one free phantom 0.15 s later at 0.7× radius; Alchemist's Press 1 → siphoning rubble stores 15% as foam, every 12th pulse adds Rubber when the dug matter is wet/cold or Oil (Fuel) when hot/charred.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `redesign 7: rare relics`.

### Task 32: Chaotic tier (6); extreme stacks; stage 7 check

**Files:** Create `overpressure, volatile_sparks, slick_surge, skyhook_recoil, compactor_core, blast_core`; Modify `game/behaviours/blast.gd` (Blast-Core radius/impulse multiplier read from the triggering player's relics within 10 m — builder's call how the blast finds them).

- [ ] **Step 1: Failing tests**: Overpressure 1 → radius ×1.6, fire rate ×1.4, recoil ×2.8; Volatile Sparks 1 → capacity ×1.8, impacts stamp 500 °C / fire 0.8; Slick Surge 1 → fire rate ×1.7, sprayed solid reads wetness ≥ 0.6 for ~6 s; Skyhook 1 → spraying at pitch −60° airborne gives upward velocity, landing on concrete scales damage ×1.3; Compactor Core 1 → a foam shot builds timber, a timber shot concrete, a shot on bare sea spawns no raft; Blast-Core 1 → blast launch ×2.0, every 6th shot stamps oil 0.5 on impact.
- [ ] **Step 2: Extreme stacks test** (Review Focus 2): 15× Deep Tank → `tank.capacity` positive and ≤ `MAX_CAPACITY`; 10× Scatter + 10× Echo → at most 18 projectiles in flight from one pull; 20× Wide Bore → dig radius 5.5; 100 sprays with all 38 relics held once → no script errors.
- [ ] **Step 3–5:** FAIL → implement → PASS.
- [ ] **Step 6: Stage check:** full suite + launch check. **Step 7:** Commit `redesign 7: chaotic relics`.

---

## Finish

### Task 33: Clean restarts, a full-run smoke play, docs in step

**Files:** Modify `game/main.gd` (reset registries), `tests/test_run.gd`; Create `tests/play/full_night.gd` (a `tools/play/play.sh` script); Modify `docs/design-docs/{weather-and-nights,balancing-and-pacing,elements-and-materials}.md`; Create `docs/playtests/2026-redesign.md`

**Interfaces:**
- Consumes: every registry above (`Built`, `ChargedRubber`, `Erosion`, `SeaIce`, squall state, `Sight.reach`, `RunClock.rise_scale`).

- [ ] **Step 1: Failing test** (Review Focus 1) in `test_run.gd`: start a run, charge a rubber spot, spray a build, force night with fog and surge, call `restart(true)` → the new run's `city.charged_rubber`, `city.built` are empty, `Sight.reach == INF`, `clock.rise_scale == 1.0`, `weather.squall()` is `&"lull"` with `gust() == 0`.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5:** Smoke play: `tests/play/full_night.gd` stands the player on the start wreck, fast-forwards the clock (`step_time`) through Day 1, Night 1 and into Day 2 while spraying and siphoning; `tools/play/play.sh tests/play/full_night.gd` ends `PLAY DONE … 0 failed` with no script errors.
- [ ] **Step 6:** Write the spec's decisions into the design docs (two altitude curves and the spec table, Surge steam 18 HP/s base, Rubber erodes at a quarter of Timber, erosion ramp, Rubber jump bounce, no deep diving) and add a playtest sheet `docs/playtests/2026-redesign.md` in the style of `2026-survive-loop.md`: what to try by hand per stage, an empty runs table.
- [ ] **Step 7:** Full suite including `SLOW` tests, `tools/build.sh --test`, launch check. All green.
- [ ] **Step 8:** Commit `redesign: clean restarts, smoke play, docs`.
