# Flagship Night Weather Overhaul Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the 8 weak, altitude-scaled night fronts with 4 unmistakable, flat-strength flagship fronts (`Blizzard`, `Thunderstorm`, `Heatwave`, `Tempest`) that introduce night pressure mildly on Night 1 (`0.45×`) and decisively punish daytime play and static AFK shelters from Night 2 onward (`1.0×`).

**Architecture:** All simulation changes live cleanly in GDScript atop existing `dk_voxel` chemistry fields, `city.built` tracking, `Landmark` cores, and `WindCone` shelter raycasts—zero C++ changes required. `Weather` (`game/run/weather.gd`) owns the 4-front roster, 5-night schedule, flat `intensity()`, rotating `Tempest` heading, Blizzard squall fire-quenching, Heatwave flare superheating, and per-player local Thunderstorm targeting/degradation; `StormDebris`, `WindCone`, `Exposure`, `ChemBody`, `SiphonSprayer`, `AtmosphereDirector`, `WeatherProfile`, and `HUD` consume `Weather`'s updated interface directly.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Jolt Physics, `dk_voxel`, `CameraFeel`.

**Spec:** [docs/superpowers/specs/2026-12-30-flagship-weather-overhaul-design.md](../specs/2026-12-30-flagship-weather-overhaul-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify every task with Godot's headless parse/class-cache check (`godot --headless --path . --editor --quit`) producing zero `SCRIPT ERROR` or `ERROR:` lines, plus targeted code/grep verification.
- **Zero altitude scaling:** Remove `Weather.ALTITUDE_FULL`, `Weather.strength_at(y)`, and `Weather.body_strength_at(y)` completely; every weather force, chemistry rate, and body hazard uses flat `Weather.intensity()` (`NIGHT1_SCALE = 0.45` on Night 1, `1.0` on Nights 2–5, ramped `0 → 1` across `DUSK`).
- **Inert tank preserved:** Never read `Tank` contents inside `Exposure` or `Weather`; all counterplay happens in the world via sprayed builds, footing/cover materials, `ChemBody`, and landmarks.
- **Four flagship fronts only:** `Weather.FRONTS = [&"cold", &"thunder", &"heat", &"tempest"]`; `Weather.CLASHES = [[&"cold", &"heat"], [&"thunder", &"heat"]]`. No standalone `&"wind"`, `&"debris"`, `&"rain"`, `&"fog"`, or `&"surge"`.
- **Clean restart state:** `Weather.clear()` and night refresh must reset `_strike_hits`, `_active_telegraphs`, `_target_heading`, `_squall_index`, `_prev_squall`, `Sight.reach = INF`, and clear any active `CameraFeel` telegraph shudder so `R` restarts leave zero bleed-over.
- **No `dk_voxel` C++ edits:** Use existing `add_element_box`, `add_element_sphere`, `dig_sphere`, `build_sphere`, `get_chemistry`, `get_burning_points`, `raycast`, and `city.built.has(at)`.

## Review Focus

1. **Oil-waterproofed roofs bypassing Thunderstorm targeting:** Because `dk_voxel` blocks `wetness` accumulation when `oil >= 0.2`, Priority 2's overhead roof check must match `oil >= 0.2` and `Mat.FUEL` alongside `Mat.RUBBER`, `Mat.STEEL`, `Mat.RUSTED_STEEL`, and `wetness >= 0.3` (owned by Task 4).
2. **Heatwave flare superheating destroying live Cryo-Vault sanctuaries:** The `5.0 m` `160°C` flare sphere must be skipped whenever a live `&"cryo"` `Landmark` sits within `6.0 m` of the player, while still melting player-sprayed `Ice`/`Snow` elsewhere (owned by Task 3).
3. **Lightning craters bypassing `Mat.RUBBER` insulation via `Blast`:** `_resolve_strike` must use structural `city.world.dig_sphere` instead of `city.world.explode` so `Blast.CHIP` / `21.9 m/s` launch / `Blast-Core` never hit Rubber-insulated players, while `add_element_sphere(..., {"charge": 1.0})` still detonates `Oil` via voxel chemistry (owned by Task 4).
4. **Thick skyscrapers shielding players passively in Thunderstorm:** When a bolt hits a conducting sky-top (`Steel`/`Rusted Steel`/wet) above a roofed player (`horizontal_dist <= 5.0 m`, `spot.y > player.y + CRATER`), it must conduct a `PULSE` (`22 * intensity()` HP + `charged`) down into a conducting alcove floor unless insulated by `Mat.RUBBER`, dry non-conductors, or `Frost` (owned by Task 4).
5. **Stale references to removed fronts (`&"wind"`, `&"debris"`, `&"surge"`, `&"fog"`, `&"rain"`) or removed `strength_at` / `body_strength_at` / `ALTITUDE_FULL`:** Every consumer (`storm_debris.gd`, `exposure.gd`, `siphon_sprayer.gd`, `sea_ice.gd`, `atmosphere_director.gd`, `weather_profile.gd`, `creative.gd`) must be updated and verified by repo-wide grep with zero dangling references (owned by Tasks 1, 2, 3, and 5).

---

### Task 1: Core Weather Roster, 5-Night Schedule, Flat Intensity & Rotating Heading

**Files:**
- Modify: `game/run/weather.gd:1-340`
- Modify: `game/world/sea_ice.gd:60-78`
- Modify: `game/player/siphon_sprayer.gd:36-42, 370-385`

**Interfaces:**
- Consumes:
  - `RunClock` (`night`, `phase`, `phase_progress()`, `durations`, `NIGHTS`).
  - `CityWorld` (`run_seed`, `world`, `flood`, `built`, `landmarks`).
  - `WindCone` (`blowing`, `force_scale`, `gust`, `length`, `strength`, `global_basis`).
- Produces (consumed by Tasks 2, 3, 4, 5):
  - `Weather.FRONTS: Array[StringName] = [&"cold", &"thunder", &"heat", &"tempest"]`
  - `Weather.CLASHES: Array = [[&"cold", &"heat"], [&"thunder", &"heat"]]`
  - `Weather.NIGHT1_SCALE := 0.45`
  - `Weather.GUST := 2800.0`
  - `Weather.LULL_GUST := 0.25`
  - `Weather.HEADING_SLEW_RAD := deg_to_rad(25.0)`
  - `Weather.night_scale() -> float` (`NIGHT1_SCALE` when `clock != null and clock.night == 1`, else `1.0`)
  - `Weather.intensity() -> float` (`night_scale() * ramp()` when `active()`, else `0.0`)
  - `Weather.heading: Vector3` (horizontal unit vector, smoothly slewed toward `_target_heading` during `Tempest` lulls after each squall)

- [ ] **Step 1: Replace roster constants, remove altitude/Surge/Fog APIs, and add flat `intensity()` in `game/run/weather.gd`**

Update constants and properties in `game/run/weather.gd`:
- Replace `SHELTER`, `RELOCATE`, `MODIFIERS`, `FRONTS`, `CLASHES` with:
  - `const FRONTS: Array[StringName] = [&"cold", &"thunder", &"heat", &"tempest"]`
  - `const CLASHES: Array = [[&"cold", &"heat"], [&"thunder", &"heat"]]`
- Remove `FOG`, `FOG_SIGHT`, `SURGE`, `SURGE_STEAM`, `SURGE_BAND`, `SURGE_ROOF`, `strength_at()`, `is_surge_scalding()`, `_surge_steam()`, and `_world_wide()`. Keep two temporary 1-line compatibility shims (`const ALTITUDE_FULL := 80.0` and `func body_strength_at(_y: float) -> float: return intensity()`) so Tasks 1–4 pass `godot --headless --path . --editor --quit` cleanly; Task 5 deletes both shims once all callers (`storm_debris.gd`, `exposure.gd`, `atmosphere_director.gd`) are migrated.
- Set `const NIGHT1_SCALE := 0.45`, `const GUST := 2800.0`, `const LULL_GUST := 0.25`, `const LULL_MIN := 10.0`, `const LULL_MAX := 14.0`, `const HEADING_SLEW_RAD := deg_to_rad(25.0)`.
- In `tonight` setter: remove `clock.rise_scale` toggling; keep `_sync_debris()`.
- In `_sync_debris()`: check `tonight.has(&"tempest")`.
- In `_ready()`: set `_cone.gust = func(_y: float) -> float: return 1.0` so `WindCone` stays in city-wide box mode at flat `1.0×` strength everywhere.
- Add `night_scale() -> float` and `intensity() -> float`:
  - `night_scale()`: `return NIGHT1_SCALE if clock != null and clock.night == 1 else 1.0`
  - `intensity()`: `return night_scale() * ramp() if active() else 0.0`

- [ ] **Step 2: Rewrite `Weather.schedule(run_seed: int) -> Array` for the 4-front 5-night curve in `game/run/weather.gd`**

Implement deterministic seeded schedule in `Weather.schedule(run_seed)`:
- **Night 1:** pick `1` front uniformly from `FRONTS`.
- **Night 2:** pick `1` front from `FRONTS` excluding Night 1's front.
- **Night 3:** pick `1` front from `FRONTS` excluding Night 2's front.
- **Night 4:** build all compatible unordered pairs `[a, b]` (`a != b`, `_compatible(a, b)`) where at least one of `a`, `b` is not in Night 3; pick one pair.
- **Night 5:** build all compatible unordered pairs `[a, b]` different from Night 4's unordered pair; pick one pair.
- Remove unused `_mods_for()`.

- [ ] **Step 3: Implement deterministic rotating `heading` between Tempest squalls in `game/run/weather.gd`**

Add state fields `_target_heading := Vector3.FORWARD`, `_prev_squall := &"lull"`, `_squall_index := 0`.
- In `clear()` and `_refresh()`: reset `_prev_squall = &"lull"`, `_squall_index = 0`, and set `_target_heading = heading` (in `clear()`, also keep `Sight.reach = INF`).
- In `_physics_process(dt)`:
  - Compute `var sq := squall()`.
  - If `on and tonight.has(&"tempest")`:
    - When `_prev_squall == &"squall"` and `sq != &"squall"`, increment `_squall_index += 1`, create a deterministic `RandomNumberGenerator` seeded with `hash(["wind_rot", city.run_seed, _night, _squall_index])`, pick `sign := -1.0 if rng.randf() < 0.5 else 1.0` and `angle := sign * deg_to_rad(rng.randf_range(90.0, 135.0))`, and set `_target_heading = _target_heading.rotated(Vector3.UP, angle).normalized()`.
    - When `sq == &"lull"` (not during squall/telegraph), slew horizontal `heading` toward `_target_heading` by up to `HEADING_SLEW_RAD * dt` (`signed_angle_to` around `Vector3.UP`, clamped to `HEADING_SLEW_RAD * dt`, then normalized).
  - Update `_prev_squall = sq`.
  - Set `_cone.blowing = on and tonight.has(&"tempest")` and `_cone.force_scale = gust() * intensity()`.
  - In `_physics_process(dt)`, replace `var power := gust() * ramp()` with `var power := intensity()` for chemistry patching (keeping `_cone.force_scale = gust() * intensity()`), and change `var rain := tonight.has(&"rain") or tonight.has(&"thunder")` to `var rain := tonight.has(&"thunder")`.

- [ ] **Step 4: Update `game/world/sea_ice.gd` and `game/player/siphon_sprayer.gd`**

- In `game/world/sea_ice.gd`: simplify `_melt_time()` to `return MELT_NIGHT if city.flood.harmful else MELT_DAY` (removing the `&"surge"` check and unused `_weather()` helper if unreferenced).
- In `game/player/siphon_sprayer.gd`:
  - Update `WIND_DEFLECT := 0.012`.
  - Replace the projectile wind block (`line 377`) with:
    `var wind := weather.heading * Weather.GUST * weather.gust() * weather.intensity() * WIND_DEFLECT * stat(Stats.WIND_PUSH, 1.0) if weather != null and weather.active() and weather.tonight.has(&"tempest") else Vector3.ZERO`

- [ ] **Step 5: Verify parse & commit**

Run: `godot --headless --path . --editor --quit`
Expected: exits 0 with zero `SCRIPT ERROR` or `ERROR:` lines across the entire project.

Commit:
```bash
git add game/run/weather.gd game/world/sea_ice.gd game/player/siphon_sprayer.gd
git commit -m "feat(weather): trim to 4 flagship fronts with flat intensity and rotating tempest heading"
```

---

### Task 2: Tempest Gale Physics & Wind-Driven Angled Storm Debris

**Files:**
- Modify: `game/behaviours/wind.gd:95-120`
- Modify: `game/run/storm_debris.gd:1-235`

**Interfaces:**
- Consumes:
  - `Weather.intensity() -> float`, `Weather.squall() -> StringName`, `Weather.active() -> bool`, `Weather.heading: Vector3` (from Task 1).
  - `ClimbController.WIND_STRIP_ACCEL` (`18.0 m/s²`, already in `game/player/climb.gd`).
  - `DebrisVfx.make_telegraph_ring`, `update_telegraph_ring`, `orient_to_normal`, `make_debris_chunk`, `spawn_impact_burst`.
- Produces:
  - `WindCone` city-wide Tempest gust pushing unsheltered players at `24.5 m/s²` (`~12.25 m/s` drift) in Night 2+ squalls, stripping windward climbers (`>= 18.0 m/s²`), and fanning fire proportionally to `force_scale`.
  - `StormDebris` player-biased, wind-angled wreckage hitting roofs, windward walls, and open windward overhangs, with directional `-fall_dir` shielding and downwind knockback.

- [ ] **Step 1: Scale `WindCone._fan()` by `force_scale` in `game/behaviours/wind.gd`**

In `game/behaviours/wind.gd`:
- In `_fan(city)`: pass `maxf(force_scale, 0.2)` as the `reach` multiplier to `_leap(city.world, at, ...)` instead of `gust.call(at.y)` so fire leaps aggressively downwind in squalls and moderately in lulls, matching the flat intensity model.
- Verify `_physics_process` applies `dir * strength * force_scale * e[1] * _falloff(b.global_position)` with `SHELTER = 12.0` and `SHELTER_KEEP = 0.05` (with `Weather.GUST = 2800.0`, `force_scale = 1.0`, player `face = 0.7`, mass `80.0`: unsheltered accel = `24.5 m/s²`, sheltered accel = `1.225 m/s²`).

- [ ] **Step 2: Upgrade `game/run/storm_debris.gd` to player-biased, wind-driven angled wreckage**

Update constants in `game/run/storm_debris.gd`:
- `HIT := 30.0`
- `PER_SQUALL_SECOND := 2.2`
- `PER_LULL_SECOND := 0.15`
- `NEAR_SPREAD := 6.0` (50% of squall spawns target `0..6 m` around player)
- `FAR_SPREAD := 18.0` (50% target `6..18 m`; lull spawns use `0..FAR_SPREAD`)
- `KNOCKBACK := 12.0`
- `IMPACT_REACH := 1.5`
- `BALL := 1.15`
- `FALL_HEIGHT := 45.0` (distance back along `-fall_dir` for raycast and falling chunk)
- `FALL_SPEED := 55.0`

Add helper `_fall_dir() -> Vector3`:
- Horizontal wind vector `w := Vector3(weather.heading.x, 0.0, weather.heading.z)` when `weather != null`, else `Vector3.ZERO`.
- Normalize `w` if non-zero, then return `(Vector3.DOWN * 1.4 + w).normalized()` (~35° slant along the wind).

Update spawn, fall, shield, and hit logic:
- In `_spawn_tick(dt)`: replace `rate * weather.ramp() * dt` with `rate * weather.intensity() * dt`.
- In `_spawn_round(p)`:
  - Compute `dir := _fall_dir()`.
  - Choose horizontal offset around `p.global_position`: if `weather.squall() == &"squall"` and `_rng.randf() < 0.5`, sample `reach = sqrt(_rng.randf()) * NEAR_SPREAD`; else sample `reach = lerpf(NEAR_SPREAD, FAR_SPREAD, _rng.randf())` (or `sqrt(_rng.randf()) * FAR_SPREAD` in lull).
  - Compute target reference point `ref := Vector3(p.global_position.x + cos(angle) * reach, p.global_position.y, p.global_position.z + sin(angle) * reach)`.
  - Cast along `dir` from `start := ref - dir * FALL_HEIGHT` to `end := ref + dir * 25.0` via `_surface_along(start, end)` (combining physics raycast and `city.world.raycast(start, dir, start.distance_to(end))`, taking the hit closest to `start`).
  - Reject only if `hit.is_empty()` or `hit.position.y < city.flood.level` or `hit.normal.dot(-dir) < 0.15` (allowing both sky-facing roofs AND windward vertical walls/overhangs!).
  - Call `drop(hit.position, hit.normal, dir)`.
- Store `"dir": dir` on each piece dictionary in `drop(at: Vector3, normal := Vector3.UP, dir := Vector3.DOWN)`:
  - In `_begin_fall`: place chunk at `piece.at - piece.dir * FALL_HEIGHT`.
  - In `_physics_process`: move chunk along `piece.at - piece.dir * maxf(piece.dist, 0.0)`; on arrival call `_impact(piece.at, piece.normal, piece.dir)`.
- In `_impact(at, normal, dir)`:
  - Keep H1–H2 one-hit smash (`dig_sphere(core, BALL, DIG_POWER)`), H3–H4 2nd-hit crack to `BROKEN_CONCRETE` and 3rd-hit breach (`HARD_POWER`), H5 intact.
  - Pass `dir` into `_hit_players(at, dir)`.
- In `_hit_players(at, dir)`:
  - Replace `weather.body_strength_at(p.global_position.y)` with `weather.intensity() if weather != null else 1.0`.
  - Update `_shielded(p, at, dir)` to test whether solid terrain blocks the ray from `p.global_position + Vector3.UP * 1.2` toward `at` (up to `diff.length() - 0.05`) OR within `1.5 m` upwind along `-dir` when `at` is further along `dir` than the player.
  - Blend horizontal knockback direction: `var away := Vector3(p.global_position.x - at.x, 0.0, p.global_position.z - at.z)` normalized (fallback `dir`), blended `0.5` with horizontal `dir`, normalized × `KNOCKBACK`.

- [ ] **Step 3: Verify & commit**

Run: `grep -rn "body_strength_at" game/run/storm_debris.gd`
Expected: zero matches.

Commit:
```bash
git add game/behaviours/wind.gd game/run/storm_debris.gd
git commit -m "feat(tempest): add stripping gale push and player-biased wind-angled debris"
```

---

### Task 3: Blizzard & Heatwave Chemistry, Anti-AFK Rules & Exposure Rewrite

**Files:**
- Modify: `game/run/weather.gd:260-380`
- Modify: `game/player/exposure.gd:1-152`
- Modify: `game/behaviours/chem_body.gd:145-185`

**Interfaces:**
- Consumes:
  - `Weather.active()`, `Weather.tonight`, `Weather.squall()`, `Weather.intensity()`, `Weather.heading` (from Task 1).
  - `CityWorld.landmarks.source_at(point: Vector3, reach: float) -> Landmark` (`game/world/landmarks.gd`).
  - `WindCone.sheltered(city: CityWorld, at: Vector3, dir: Vector3) -> bool`.
  - `Surface.read(city, collider, shape_idx, pos)` returning `{material, wetness, frost, temperature, oil, burning, charge}`.
- Produces:
  - `Weather.heat_flare_active() -> bool` (`active() and tonight.has(&"heat") and squall() == &"squall"`), consumed by `ChemBody`.
  - `Exposure` with rewritten Blizzard & Heatwave exposure curves (no altitude scaling, no 2 m linger exploit, footing-material multipliers, shade + radiant-oven ground temperature check, and `_cold_near` Cryo-Vault/Ice/Snow proximity check).

- [ ] **Step 1: Add Blizzard squall fire-quenching and Heatwave flare voxel superheating in `game/run/weather.gd`**

Update constants in `game/run/weather.gd`:
- `DRY_RATE := 14.0`
- `HEAT_RATE := 8.0`
- `COLD_RATE := 14.0`
- Add `QUENCH_EVERY := 0.5`, `QUENCH_BOX := 16.0`, `QUENCH_MAX := 24`, `QUENCH_ROOF_RAY := 28.0`.
- Add `FLARE_EVERY := 0.4`, `FLARE_RADIUS := 5.0`, `FLARE_TEMP := 160.0`, `FLARE_RATE := 18.0`, `CRYO_EXEMPT_REACH := 6.0`.
- Add `FLARE_IGNITE_EVERY := 3.0`, `FLARE_IGNITE_RADIUS := 10.0`, `FLARE_IGNITE_TEMP := 260.0`.
- Add `FLAMMABLE_MATS: Array[int] = [Mat.TIMBER, Mat.OVERGROWTH, Mat.FOLIAGE, Mat.FUEL]`.

Add helper method `heat_flare_active() -> bool`:
- Return `active() and tonight.has(&"heat") and squall() == &"squall"`.

In `_patch(at, rain, power)`:
- Remove `var s := strength_at(hit.position.y)` and use `power` (`intensity()`) directly for `rain`, `heat`, and `cold` boxes.
- In `_chill(hit, power)`: chill damp/frosted quarters using `COLD_RATE * power` (and also chill open `Mat.WATER` hits).

Add timers `_quench_cd := 0.0`, `_flare_cd := 0.0`, `_ignite_cd := 0.0` (reset in `clear()` and `_refresh()`), driven from `_physics_process(dt)` when `on`:
1. **`_quench_exposed_fires(players, dt)`** when `tonight.has(&"cold") and squall() == &"squall"`:
   - Every `QUENCH_EVERY`: for each player, query `city.world.get_burning_points(AABB(p.global_position - Vector3.ONE * QUENCH_BOX, Vector3.ONE * QUENCH_BOX * 2.0), QUENCH_MAX)`.
   - Skip any burning point `bp` within `Landmark.LIVE + 1.0` of a live `Landmark` (`city.landmarks != null and city.landmarks.source_at(bp, Landmark.LIVE + 1.0) != null`).
   - If `bp` is both unroofed (`city.world.raycast(bp + Vector3.UP * 0.3, Vector3.UP, QUENCH_ROOF_RAY).is_empty()`) AND unsheltered (`not WindCone.sheltered(city, bp + Vector3.UP * 0.3, heading)`), stamp `city.world.add_element_sphere(bp, 0.75, {"temperature": -25.0, "frost": 0.45}, 0.3, 12.0 * intensity())`.
2. **`_heat_flare_superheat(players, dt)`** when `heat_flare_active()`:
   - Every `FLARE_EVERY`: for each player, check Cryo-Vault exemption: `var cryo := city.landmarks.source_at(p.global_position, CRYO_EXEMPT_REACH) if city.landmarks != null else null`. If `cryo != null and cryo.kind == &"cryo"`, skip superheating for this player!
   - Otherwise stamp `city.world.add_element_sphere(p.global_position, FLARE_RADIUS, {"temperature": FLARE_TEMP}, FLARE_EVERY, FLARE_RATE * intensity(), 1)` (direction `+1` warm-only, superheating floor/walls around the player even under roofs!).
   - Every `FLARE_IGNITE_EVERY`: for each player (outside Cryo-Vault exemption), try up to `8` random sky-exposed points within `FLARE_IGNITE_RADIUS` via `_down(...)`; on the first hit whose `Surface.read_hit` has `FLAMMABLE_MATS.has(material)` and `wetness < 0.2`, pulse `city.world.add_element_sphere(hit.position, 0.8, {"temperature": FLARE_IGNITE_TEMP, "fire_strength": 0.45}, 0.3, 12.0 * intensity())`.

- [ ] **Step 2: Accelerate body drying during Heatwave flares in `game/behaviours/chem_body.gd`**

In `game/behaviours/chem_body.gd`:
- Cache `_weather: Weather` (found lazily from `city.get_parent()`'s children, matching `SeaIce`).
- In `_physics_process(dt)`: when computing dry rate for `wet`, if `burning <= WRITE` and `_weather != null and _weather.heat_flare_active()`, multiply `DRY` by `2.5` (`DRY * 2.5`).

- [ ] **Step 3: Rewrite `game/player/exposure.gd` for material-aware Blizzard & shade/radiant-oven Heatwave**

Update constants and state in `game/player/exposure.gd`:
- Remove `LINGER`, `LINGER_MOVE`, `_anchor`, `_anchor_set`, `_linger`, `_flat()`, `_dry_footing()`.
- Blizzard constants:
  - `COLD_LULL_FILL := 20.0`
  - `COLD_SQUALL_MULT := 2.0`
  - `COLD_WET_MULT := 2.0`
  - `COLD_CONDUCTIVE_MULT := 1.5` (`Mat.STEEL`, `Mat.RUSTED_STEEL`, `Mat.ICE`, `Mat.SNOW`, `Mat.PERMAFROST`)
  - `COLD_INSULATE_MULT := 0.65` (`Mat.FOAM`, `Mat.RUBBER`, `Mat.TIMBER`)
  - `COLD_MAX_RATE := 1.0 / 5.0` (cap at `5.0 s` minimum freeze time)
  - `DRAIN_COLD := 3.0`
- Heatwave constants:
  - `HEAT_OPEN_LULL_FILL := 20.0`
  - `HEAT_OPEN_FLARE_FILL := 11.0`
  - `HEAT_SHADE_FLARE_FILL := 28.0`
  - `HEAT_OVEN_FILL := 12.0`
  - `HEAT_OVEN_TEMP := 65.0`
  - `HEAT_ROOF_RAY := 20.0`
  - `HEAT_RETAIN_MULT := 1.35` (`Mat.STEEL`, `Mat.RUSTED_STEEL`, `Mat.CONCRETE`, `Mat.BRICK`, `Mat.ROCK`, `Mat.CLIFF_ROCK`, `Mat.MOSS_STONE`, `Mat.WEATHERED_STONE`)
  - `HEAT_FOAM_MULT := 0.7` (`Mat.FOAM`)
  - `DRAIN_HEAT := 3.5`
  - `DRAIN_SHADE := 8.0`
  - `COLD_REACH := 6.0` (same `FIRE_DIRS` / `FIRE_RADII` probe cadence `0.25 s`, checking `temperature <= 0.0 or frost >= 0.4` into `_by_cold`)

In `_physics_process(dt)`:
- Compute `var power := w.intensity()` (no `body_strength_at`).
- Read current footing once via helper `_footing(p) -> Dictionary` (`Surface.read(...)` on `p.floor_contact()`, or `{}` when airborne/swimming).
- **Blizzard (`w.active() and w.tonight.has(&"cold")`):**
  - Refresh `_by_fire` every `FIRE_CHECK` (`0.25 s`).
  - If `_by_fire`: `cold = move_toward(cold, 0.0, dt / DRAIN_COLD)`.
  - Else compute `rate := (power / COLD_LULL_FILL)`:
    - If `w.squall() == &"squall" and not _sheltered()`: `rate *= COLD_SQUALL_MULT`
    - If `p.chem != null and p.chem.wet > 0.3`: `rate *= COLD_WET_MULT`
    - Multiply by footing material factor (`COLD_CONDUCTIVE_MULT` / `COLD_INSULATE_MULT` / `1.0`).
    - Clamp `rate = minf(rate, COLD_MAX_RATE)` and advance `cold = minf(cold + rate * dt, 1.0)`.
- **Heatwave (`w.active() and w.tonight.has(&"heat")`):**
  - Refresh `_by_cold` every `FIRE_CHECK` (`0.25 s`) via `_cold_near(at, p.city)`.
  - Check cooling relief: `var cooled := (p.chem != null and p.chem.wet > 0.3) or _by_cold or mat == Mat.ICE or mat == Mat.SNOW or float(foot.get("wetness", 0.0)) >= 0.3`.
  - If `cooled`: `heat = move_toward(heat, 0.0, dt / DRAIN_HEAT)`.
  - Else:
    - `var roofed := not p.city.world.raycast(at + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, HEAT_ROOF_RAY).is_empty()`
    - `var floor_temp := float(foot.get("temperature", 20.0))`
    - `var flare := w.squall() == &"squall"`
    - If `floor_temp >= HEAT_OVEN_TEMP`:
      `heat = minf(heat + (power / HEAT_OVEN_FILL) * dt, 1.0)`
    - Else if `roofed`:
      - If `flare`: `heat = minf(heat + (power / HEAT_SHADE_FLARE_FILL) * dt, 1.0)`
      - Else: `heat = move_toward(heat, 0.0, dt / DRAIN_SHADE)`
    - Else (open sky):
      - `var base := HEAT_OPEN_FLARE_FILL if flare else HEAT_OPEN_LULL_FILL`
      - `var mat_mult := HEAT_RETAIN_MULT if HEAT_RETAIN_MATS.has(mat) else (HEAT_FOAM_MULT if mat == Mat.FOAM else 1.0)`
      - `heat = minf(heat + (power / base) * mat_mult * dt, 1.0)`
- Keep `clear()` resetting `_by_fire`, `_by_cold`, `_fire_clock`, `_cold_clock`, `cold`, `heat`.

- [ ] **Step 4: Verify & commit**

Run: `grep -rn "body_strength_at\|LINGER" game/player/exposure.gd`
Expected: zero matches.

Commit:
```bash
git add game/run/weather.gd game/player/exposure.gd game/behaviours/chem_body.gd
git commit -m "feat(weather): rewrite Blizzard and Heatwave exposure, fire-quenching, and flare superheating"
```

---

### Task 4: Thunderstorm Downpour, Local Player Targeting, Material Degradation & Thick-Building Conduction

**Files:**
- Modify: `game/run/weather.gd:20-85, 290-510`

**Interfaces:**
- Consumes:
  - `Weather.intensity() -> float`, `Weather.night_scale() -> float`, `Weather.squall() -> StringName` (Task 1).
  - `CityWorld.built.has(at: Vector3) -> bool` (`game/world/built.gd`).
  - `CityWorld.charged_rubber.charge(at: Vector3, radius: float)` (`game/behaviours/charged_rubber.gd`).
  - `CameraFeel.set_shudder(&"lightning_telegraph", ...)` / `clear_shudder(&"lightning_telegraph")` (`game/player/camera_feel.gd`).
- Produces:
  - Updated `strike_warned(at: Vector3)` and `strike_resolved(at: Vector3)` signals (unchanged signatures—consumed seamlessly by `AtmosphereDirector`).
  - Per-player local Thunderstorm targeting with built Steel rod priority, overhead roof matching (including `oil >= 0.2` / `Mat.FUEL`), `Rubber` and built `H5 Steel` strike-count degradation, structural `dig_sphere` cratering, and thick-building vertical conduction.

- [ ] **Step 1: Add direct rain-wetting of unroofed players and local strike cadence in `game/run/weather.gd`**

Update Thunderstorm constants in `game/run/weather.gd`:
- `RAIN_RATE := 4.5`
- `PLAYER_RAIN_WET := 0.28`
- `STRIKE_EVERY := 9.0`
- `STRIKE_SQUALL := 5.5`
- `STRIKE_NIGHT1_EVERY := 15.0`
- `STRIKE_NIGHT1_SQUALL := 10.0`
- `BOLT := 55.0`
- `PULSE := 22.0`
- `CRATER := 2.0`
- `BOLT_REACH := 2.0`
- `PULSE_REACH := 9.0`
- `ROD_MIN_DIST := 4.0`
- `ROD_MAX_DIST := 15.0`
- `ROD_MIN_ABOVE := 2.0`
- `ROD_STEP := 2.0`
- `ROOF_CHECK_RAY := 28.0`
- `THICK_CONDUCTION_XZ := 5.0`
- `OIL_CONDUCT := 0.2`
- `FROST_INSULATE := 0.5`
- `STRIKE_CELL := 2.0`

Add state fields:
- `_strike_hits := {}` (`Vector3i` `2 m` cell -> strike count; cleared in `clear()` and `_refresh()`).
- `_active_telegraphs: Array[Dictionary] = []` (`[{"at": Vector3, "left": float}]`; cleared in `clear()` and `_refresh()`, clearing `&"lightning_telegraph"` shudder on local players).

In `_physics_process(dt)` when `on and tonight.has(&"thunder")`:
- Directly wet unroofed players: for each alive `Player p`, if `(p.chem.oiled <= OIL_CONDUCT)` and `city.world.raycast(p.global_position + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, ROOF_CHECK_RAY).is_empty()`, call `p.chem.add(&"wet", PLAYER_RAIN_WET * intensity() * dt)`.
- Tick `_active_telegraphs` countdowns and drive `CameraFeel` static micro-shudder (`set_shudder(&"lightning_telegraph", 0.35, 0.25)`) on any local player within `PULSE_REACH` of an active telegraph (otherwise `clear_shudder(&"lightning_telegraph")`).
- Remove old global 30 m `_spots` / `_scan()` / `_best` / `_scanned` machinery; keep `_strike_in` timer calling `strike()`.

- [ ] **Step 2: Implement per-player Priority 1 / 2 / 3 targeting in `Weather.strike()`**

Replace `strike()` in `game/run/weather.gd`:
- Reset `_strike_in`: if `clock != null and clock.night == 1`, use `STRIKE_NIGHT1_SQUALL if squall() == &"squall" else STRIKE_NIGHT1_EVERY`; else use `STRIKE_SQUALL if squall() == &"squall" else STRIKE_EVERY`.
- For each alive `Player p` in `get_tree().get_nodes_in_group(&"player")`:
  - Find strike target `{at: Vector3, hit: Dictionary}` via helper `_pick_strike_target(p)`:
    1. **Priority 1 — Built Sacrificial Steel Rod (`ROD_MIN_DIST..ROD_MAX_DIST`):** Sample a `ROD_STEP` ring grid (`4..15 m` radius) around `p.global_position` using `_down(x, z, p.global_position.y + 30.0)`. Track highest hit where `hit.position.y >= p.global_position.y + ROD_MIN_ABOVE`, `city.built.has(hit.position)`, and `Surface.read_hit(city, hit).material` is `Mat.STEEL` or `Mat.RUSTED_STEEL`. If found, return `{"at": best.position, "hit": best}`.
    2. **Priority 2 — Player's Own Roof / Perch / Body:**
       - Check overhead roof: `var roof_hit := city.world.raycast(p.global_position + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, ROOF_CHECK_RAY)`.
       - If **roofed**: find sky-top of that column `var sky_top := _down(p.global_position.x, p.global_position.z, roof_hit.position.y + 60.0)`. Read `s := Surface.read_hit(city, sky_top)`. If `s.material` is `Mat.RUBBER`, `Mat.STEEL`, `Mat.RUSTED_STEEL`, or `Mat.FUEL`, OR `float(s.wetness) >= WET_CONDUCT`, OR `float(s.get("oil", 0.0)) >= OIL_CONDUCT`, return `{"at": sky_top.position, "hit": sky_top}`.
       - If **unroofed**: read floor `fs := _floor_surface(p)`. If `(p.chem != null and (p.chem.wet >= WET_CONDUCT or p.chem.oiled >= OIL_CONDUCT))` OR `_conducts(fs)` OR `float(fs.get("oil", 0.0)) >= OIL_CONDUCT`, return `{"at": p.global_position, "hit": {}}`.
    3. **Priority 3 — Fallback (`5.0..14.0 m`):** Sample up to `16` points around `p` in `5..14 m` via `_down(...)` and pick the nearest hit whose surface conducts (`Steel`, `Rusted Steel`, `wetness >= WET_CONDUCT`, `oil >= OIL_CONDUCT`, or `Mat.FUEL`).
  - If a target was picked: append `{"at": at, "left": STRIKE_TELEGRAPH}` to `_active_telegraphs`, emit `strike_warned.emit(at)`, and schedule `get_tree().create_timer(STRIKE_TELEGRAPH).timeout.connect(_resolve_strike.bind(at, hit))`.

- [ ] **Step 3: Implement `_resolve_strike()` with material degradation, `dig_sphere` cratering & thick-building conduction**

Update `_resolve_strike(at: Vector3, hit: Dictionary)` in `game/run/weather.gd`:
- Guard `if not is_inside_tree() or not active() or not tonight.has(&"thunder"): return`.
- Resolve `surface` (`hit` if non-empty, else `_floor_under(at)`), `surf_info := Surface.read_hit(city, surface)` if non-empty, `material := int(surf_info.get("material", -1))`, `spot := at if (not hit.is_empty() or surface.is_empty()) else surface.position`.
- Track strike cell: `var cell := Vector3i(floori(spot.x / STRIKE_CELL), floori(spot.y / STRIKE_CELL), floori(spot.z / STRIKE_CELL))`, `var strikes := int(_strike_hits.get(cell, 0)) + 1`, `_strike_hits[cell] = strikes`.
- Apply world impact:
  - `material == Mat.RUBBER`:
    - `city.charged_rubber.charge(spot, 2.5)`
    - If `strikes == 3`: `city.world.add_element_sphere(spot, 1.5, {"temperature": 400.0, "fire_strength": 1.0}, 0.5, 20.0)`
    - Else if `strikes >= 4`: `city.world.dig_sphere(spot, 1.5, 2)`
  - `material == Mat.STEEL` or `material == Mat.RUSTED_STEEL`:
    - `city.world.add_element_sphere(spot, 2.0, {"charge": 1.0}, 0.6, 25.0)`
    - If `material == Mat.RUSTED_STEEL`: `city.world.dig_sphere(spot, 1.2, 4)`
    - Else if `city.built.has(spot) and strikes >= 3`: `city.world.dig_sphere(spot, 1.5, 5)`
  - Any other solid surface (`H1–H4`):
    - `city.world.add_element_sphere(spot, 2.0, {"charge": 1.0}, 0.6, 25.0)` (sparks & detonates `Oil`/`Fuel` via `dk_voxel`!)
    - `city.world.dig_sphere(spot, CRATER, 4)` (replaces `city.world.explode`—zero unintended `Blast.CHIP` or blast launch!).
- Emit `strike_resolved.emit(at)` and trigger `CameraFeel.shake_at(...)`.
- Update `_conducts(s)`: return `true` when `m == Mat.STEEL or m == Mat.RUSTED_STEEL or (float(s.get("wetness", 0.0)) >= WET_CONDUCT and float(s.get("frost", 0.0)) <= FROST_INSULATE)` (and `false` for `Mat.RUBBER`).
- Apply player damage for each alive `Player p` (`var power := intensity()`):
  - Read `floor_s := _floor_surface(p)`; if `int(floor_s.get("material", -1)) == Mat.RUBBER`, skip completely (`0` damage).
  - `var d := _body_distance(p, at)`
  - If `d <= BOLT_REACH`: `p.hurt(BOLT * power)` + bolt camera trauma/kick.
  - Else if `d <= PULSE_REACH and _conducts(floor_s)`:
    - `p.hurt(PULSE * power)` + `p.chem.add(&"charged", 0.6)` + pulse camera trauma/kick.
  - Else (Thick-Building Vertical Conduction): if `not surface.is_empty()` and `_conducts(surf_info)` and `_conducts(floor_s)` and `Vector2(p.global_position.x - spot.x, p.global_position.z - spot.z).length() <= THICK_CONDUCTION_XZ` and `spot.y > p.global_position.y + CRATER` and `not city.world.raycast(p.global_position + Vector3.UP * Player.EYE_HEIGHT, Vector3.UP, ROOF_CHECK_RAY).is_empty()`:
    - Stamp `city.world.add_element_sphere(p.global_position, 1.5, {"charge": 1.0}, 0.4, 20.0)`.
    - `p.hurt(PULSE * power)` + `p.chem.add(&"charged", 0.6)` + pulse camera trauma/kick.

- [ ] **Step 4: Verify & commit**

Run: `grep -rn "world\.explode" game/run/weather.gd`
Expected: zero matches.

Commit:
```bash
git add game/run/weather.gd
git commit -m "feat(thunder): add local player targeting, rod/rubber degradation, and thick-building conduction"
```

---

### Task 5: Atmosphere Profiles, Uniform Visual Ramp & HUD Vignette Readability

**Files:**
- Modify: `game/look/atmosphere/weather_profile.gd:26-415, 470-605`
- Modify: `game/look/atmosphere/atmosphere_director.gd:325-360`
- Modify: `game/ui/hud.gd:255-275`
- Modify: `game/run/weather.gd` (remove temporary `ALTITUDE_FULL` / `body_strength_at` shims)

**Interfaces:**
- Consumes:
  - `Weather.FRONTS` (`&"cold"`, `&"thunder"`, `&"heat"`, `&"tempest"`), `Weather.night_scale()`, `Weather.heading` (Task 1).
  - `sky_backdrop.gdshader` forecast codes (`2` = thunder, `3` = cold, `4` = wind/tempest, `5` = heat).
- Produces:
  - `WeatherProfile.PROFILES` & `FORECAST_CODES` trimmed cleanly to the 4 flagship fronts (with `&"tempest"` combining dark sheared clouds, `wind_motes: 1.0`, and `debris_ash: 0.9`).
  - Uniform (non-altitude-scaled) visual atmosphere scaled by `weather.night_scale()` on Night 1.
  - Ease-out (`pow(..., 0.7)`) cold/heat vignettes in `game/ui/hud.gd`.

- [ ] **Step 1: Trim `WeatherProfile` to the 4 flagship fronts and remove altitude scaling in `game/look/atmosphere/weather_profile.gd`**

- Update `FORECAST_CODES`:
  - `&"thunder": 2`, `&"cold": 3`, `&"tempest": 4`, `&"heat": 5`.
- Update `PROFILES`:
  - Keep `&"thunder"`, `&"cold"`, `&"heat"`.
  - Replace `&"wind"` and `&"debris"` with `&"tempest"` (dark wind-sheared storm clouds `cloud_shear: 0.85`, `wind_speed: 26.0`, `water_wave_mul: 1.85`, `layers: {&"wind_motes": 1.0, &"debris_ash": 0.9}`).
  - Remove `&"rain"`, `&"fog"`, and `&"surge"` entries from `PROFILES`.
- In `blend_profiles(fronts, approach, ramp, squall, altitude = 1.0)`:
  - Remove `wind_alt_mul` altitude attenuation (`var wind_alt_mul := 1.0`, keeping the optional `altitude := 1.0` parameter so callers never break).

- [ ] **Step 2: Remove `Weather.ALTITUDE_FULL` and apply `night_scale()` in `game/look/atmosphere/atmosphere_director.gd`**

In `game/look/atmosphere/atmosphere_director.gd` (lines `325-350`):
- Replace `altitude_f = clampf((cam_pos.y - flood_y) / Weather.ALTITUDE_FULL, 0.0, 1.0)` with `altitude_f = 1.0`.
- Scale `ramp` by `weather.night_scale()`: `ramp = _compute_ramp(phase, p) * weather.night_scale()`.

In `game/run/weather.gd`:
- Delete the temporary `ALTITUDE_FULL` constant and `body_strength_at()` shim introduced in Task 1.

- [ ] **Step 3: Boost early Cold/Heat vignette legibility in `game/ui/hud.gd`**

In `game/ui/hud.gd` (`_update_vignettes`, around lines `261-268`):
- Replace `vignette.set_tint(&"cold", clampf(cold, 0.0, 1.0))` with `vignette.set_tint(&"cold", pow(clampf(cold, 0.0, 1.0), 0.7))`.
- Replace `vignette.set_tint(&"heat", clampf(player.exposure.heat, 0.0, 1.0))` with `vignette.set_tint(&"heat", pow(clampf(player.exposure.heat, 0.0, 1.0), 0.7))`.

- [ ] **Step 4: Run full Godot headless parse verification + dangling-symbol grep & commit**

Run:
1. `grep -rnE '(&"wind"|&"debris"|&"rain"|&"fog"|&"surge"|ALTITUDE_FULL|strength_at|body_strength_at|is_surge_scalding)' game/`
   Expected: only local FX layer names (`&"rain"` in `atmosphere_state.gd`/`local_weather_fx.gd`/`weather_profile.gd` thunder layer) and zero stale front-ID or altitude-scaling references!
2. `godot --headless --path . --editor --quit`
   Expected: exits 0 with zero `SCRIPT ERROR` or `ERROR:` lines across the entire project.

Commit:
```bash
git add game/look/atmosphere/weather_profile.gd game/look/atmosphere/atmosphere_director.gd game/ui/hud.gd game/run/weather.gd
git commit -m "feat(atmosphere): map 4 flagship fronts, remove altitude attenuation, and boost exposure vignettes"
```

---

### Task 6: Sync Design Documentation

**Files:**
- Modify: `docs/design-docs/weather-and-nights.md`
- Modify: `docs/design-docs/balancing-and-pacing.md`
- Modify: `docs/design-docs/flooded_city_tower_gdd.md` (§7)

**Interfaces:**
- Consumes: Final implemented constants and mechanics from Tasks 1–5 and [2026-12-30-flagship-weather-overhaul-design.md](../specs/2026-12-30-flagship-weather-overhaul-design.md).
- Produces: Up-to-date living design docs matching the 4 flagship fronts, flat intensity model, Night 1 `0.45×` opener, and anti-AFK rules.

- [ ] **Step 1: Update `docs/design-docs/weather-and-nights.md`**

Rewrite sections covering the front roster, altitude scaling (removed), 5-night schedule (`Night 1` at `0.45×`, `Nights 2–3` single flagship, `Nights 4–5` compatible pairs), compatibility matrix (4×4), and the detailed systemic rules for `Blizzard`, `Thunderstorm`, `Heatwave`, and `Tempest`.

- [ ] **Step 2: Update `docs/design-docs/balancing-and-pacing.md` & `docs/design-docs/flooded_city_tower_gdd.md`**

- In `balancing-and-pacing.md`: remove the `With Surge` column and the altitude-scaling table; update §4 weather lethality table to the new Night 2+ flat numbers (`Blizzard`, `Thunderstorm`, `Heatwave`, `Tempest`) and Night 1 `0.45×` scaling note.
- In `flooded_city_tower_gdd.md` §7: replace the 3+3+2 front tables with the 4 flagship fronts (`Blizzard`, `Thunderstorm`, `Heatwave`, `Tempest`), Night 1 mild opener, flat strength, and self-invalidating static shelter philosophy.

- [ ] **Step 3: Verify & commit**

Run: `git diff --stat docs/design-docs/`
Expected: clean updates across the 3 design docs only.

Commit:
```bash
git add docs/design-docs/weather-and-nights.md docs/design-docs/balancing-and-pacing.md docs/design-docs/flooded_city_tower_gdd.md
git commit -m "docs: sync weather, pacing, and GDD docs with 4-front flagship weather overhaul"
```
