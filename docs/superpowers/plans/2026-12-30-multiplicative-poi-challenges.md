# Multiplicative Toybox, Readable Local Ingredients & Distinct POI Challenges Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Transform treasure hunting into a readable *BotW* / *DK Bananza* multiplicative sandbox via a LIFO Siphon-Sprayer with larger building blocks (`> 1.69 m` jump height) and larger digging (`1.50 m`), compact elemental splashes, working terrain/sea Steam Geysers and 1–2 shot chemistry reactions, 5 separate editor-authored elemental toy scenes/classes staged in combo sightlines, and 6 distinct pure-systemic C++ SDF POI challenges.

**Architecture:** `Tank` becomes a run-length LIFO stack mirrored into `held` for legacy relic compatibility, driving `SiphonSprayer` (chunky `1.25 m` solid boulders, `1.50 m` dig bore, `80`-unit base tank, cheap `3–4`-unit chemistry splashes, Layer-5 prop siphoning, and terrain/sea `Geyser.erupt` triggers). Five standalone Godot scenes and `ToyProp` subclasses (`BlazingBrazier`, `FuelDrumToy`, `RubberBumperToy`, `CryoTankToy`, `SparkBoxToy`) stamp real voxels/chemistry while exposing editable cel-shaded meshes/particles, instantiated by `ToyProps` at deterministic `CityChallengeAnchor` locations emitted by `CityTerrain` alongside 6 distinct SDF POI challenges (`CRANE`, `SEA_CAVE`, `VAULT`, `CHASM`, `STEAM_SHAFT`, `CARGO_HOLD`, `ICE_LOCK`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `ELECTRIC_CAGE`, and Anchor Island `SHOWCASE_BAY`).

**Tech Stack:** Godot 4.8 (Forward Plus, Jolt Physics, GDScript, `.tscn` scenes), C++ GDExtension (`addons/dk_voxel`), SCons (`./tools/build.sh`).

**Spec:** [docs/superpowers/specs/2026-12-30-multiplicative-poi-challenges-design.md](../specs/2026-12-30-multiplicative-poi-challenges-design.md)

## Global Constraints

- **No tests (`AGENTS.md`):** Do NOT create, restore, or run any tests, and do NOT add a `tests/` directory. Build GDExtension with `./tools/build.sh` (never `--test`). Verify via C++ compilation, headless Godot scene/script load & parse checks, and manual in-engine verification.
- **No sound / no tutorials:** Visual and physical feedback only; zero `AudioStreamPlayer` nodes, zero tutorial popups, zero material-picker menus or scroll-wheel modes.
- **Cel pipeline safety (`game/look/cel/leaf_seed.glsl`):** Every opaque toy prop `StandardMaterial3D` MUST set `roughness <= 0.85` (recommend `0.80`), `metallic = 0.0`, `specular_mode = BaseMaterial3D.SPECULAR_DISABLED` so it inherits `CelEffect` bands and never enters the `roughness > 0.91` leaf-scallop mask.
- **Editor-authored toy scenes using real imported 3D models:** Each of the 5 elemental toys MUST be its own GDScript subclass of `ToyProp` AND its own `.tscn` scene under `game/world/toys/` instancing real imported `.glb`/`.fbx` models copied from `/home/jeremy/Pictures/slops/low poly/Dungeon_Kit` and `/home/jeremy/Pictures/slops/low poly/barel` into `game/world/toys/assets/` (zero primitive `BoxMesh`/`CylinderMesh`/`SphereMesh` `MeshInstance3D` models and zero runtime visual tree generation), with cel-safe material overrides/import settings (`roughness <= 0.85`, `metallic = 0.0`, `specular_mode = SPECULAR_DISABLED`), authored `GPUParticles3D`, and `SiphonArea` directly in the `.tscn`.
- **Collision layer isolation:** Layer `1` (bit `1`) = terrain/fragments; Layer `2` (bit `2`) = player; Layer `3` (bit `4`) = debris; Layer `4` (bit `8`) = uncovered chest solid body; **Layer `5` (bit `16`)** = `ToyProp` `SiphonArea` (`collision_layer = 16`, `collision_mask = 0`), queried only by `SiphonSprayer.siphon_once()` with `collide_with_areas = true`. Toy visual meshes have zero collision shapes.
- **Relic & sandbox compatibility:** `Tank` MUST keep `held`, `amount_of(m)`, `state_of(m)`, `take(m, n)`, `take_any(n, first, rng)`, `fill(m, s, n)`, `store(m, s, volume)`, `draw(rng)`, `dominant()`, `total()`, `empty()`, and `room()` compatible with `MixCatalyst`, `AlchemistPress`, `SalvoPump`, `ThermalSiphon`, `Featherweight`, and `Creative`.
- **World invariants:** Preserve `VISIBLE_MIN_SPACING = 14.0 m`, full per-POI chest quotas (`2` Island/Ruin, `3` Ship/Wall/Floating Island, `4` Spire), `4` guaranteed `Intake` relics (`>= 2` below `45 m`, `1` on Anchor Island), `starter_relic` (`Bloody Burn`) on Starter Pier, and `selftest.cpp` compiling cleanly with `./tools/build.sh`.

## Review Focus

1. **Underfoot jump-pillaring geometry vs. grounded building:** At `Player.JUMP = 9.0, GRAVITY = 24.0` (`1.6875 m` apex) and `BASE_SHOT_RADIUS = 1.25 m`, verify that looking straight down mid-jump hits `_overlaps_player_capsule` and refunds to the top of the LIFO stack without scrambling stack order, while grounded spraying (`> 2.0 m` away) builds solid boulders cleanly and compact elemental splashes never stamp solid voxels.
2. **LIFO stack mutation & relic sync:** Verify `fill()`, `draw()`, `take()`, `take_any()`, `_refund()`, and `clear()` keep `layers` and `held` 100% synchronized—including bottom-layer overflow displacement when full and multi-material `_store_dig` aim-priority ordering—so `MixCatalyst`, `AlchemistPress`, `SalvoPump`, and `Creative` never drift out of sync.
3. **Brazier / Boiler persistence vs. cleanup:** Verify `BlazingBrazier` and `boiler`/`embers` `Landmark` replenish `Mat.CHAR` every `8.0 s` so they never burn to air after `20 s`, yet `BlazingBrazier` still cleans up immediately when depleted (`scoops_left <= 0`), blasted (`exploded`), or drowned (`flood.level > y + 0.5`).
4. **Spire `ELECTRIC_CAGE` magnet & bar clearance:** Verify cage bars use `1.8 m` spacing (`~1.3 m` clear gap >> `0.76 m` chest slide width), wet conductive non-magnetic stone/concrete material, `Magnet` prefers player-built/fragment steel over ambient world steel, and `ToyProps` spawns 2 persistent loose `Mat.STEEL` `VoxelFragment` chunks (`city.bodies.spawn`) outside the cage so Day 1–3 players can siphon (H1 fragment bypass) or charge them in place to complete the Magnetic Heist.
5. **C++ SDF carving bounds & guaranteed complete prop combos:** Verify every carved chamber (`SEA_CAVE`, `VAULT`, `CARGO_HOLD`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`) expands `poi.bmin`/`poi.bmax` before `feature_ceiling`, maintains safe Lipschitz bounds without hollowing cliffs into voids, and every `VAULT`/`WALL_TUNNEL`/`SKYLIGHT_VAULT` receives a complete ignition + coolant combo pair in `ToyProps`.

---

### File Map

| File | Action | Responsibility |
|---|---|---|
| `game/player/tank.gd` | Modify | Run-length LIFO `layers` stack (`BASE_CAPACITY = 80`), bottom-first overflow displacement, `held` mirror, `clear()`, `top_layer()`, `stack_layers()`. |
| `game/debug/creative.gd` | Modify | Call `tank.clear()` instead of `tank.held.clear()`. |
| `game/player/shot.gd` | Modify | Update base `radius = 1.25`, `cooldown = 0.18`; add `splash: bool = false`, `splash_radius: float = 1.35`. |
| `game/player/siphon_sprayer.gd` | Modify | `BASE_DIG_RADIUS = 1.50`, `BASE_SHOT_RADIUS = 1.25`, `STAMP_LIFETIME = 1.4`, capped `water_units()`, aim-priority `_store_dig()`, compact elemental splash mode, always stamp `temperature` on `Mat.WATER`, terrain/sea `Geyser.erupt` triggers, Layer-5 `ToyProp` siphon path. |
| `game/ui/system/bar.gd` | Modify | Add `@export var highlight_tip := false` and draw a PEAK cream nozzle-tip bracket on the rightmost filled segment in `_draw_overlay()`. |
| `game/ui/hud.gd` | Modify | Render `StorageBar` from `tank.stack_layers()` (oldest left → active tip right) with `highlight_tip = true`; dim non-top `ChemRow` badges to `alpha = 0.40`. |
| `game/behaviours/geyser.gd` | Modify | Add per-spot eruption cooldown (`0.8 s` within `2.5 m`) and static `reset_cooldowns()` called on city/run reset. |
| `addons/dk_voxel/src/core/chemistry/rules/25_frost.cpp` | Modify | Raise `WET_GROW` (`2.0f -> 3.5f`) so 1–2 quick Water+Frost splashes reliably crack H3 Concrete/Brick into H1 Rubble. |
| `game/world/landmark.gd` | Modify | Keep permanent `Mat.FOUNDATION` core + `8.0 s` replenishing `Mat.CHAR` collar on `boiler`/`embers`; stamp tight `1.0 m` `fire_strength` alongside `2.0 m` heat; retire `_lay_fuel()`. |
| `game/world/landmarks.gd` | Modify | Re-anchor Ship `boiler` to its `STEAM_SHAFT` challenge anchor (falling back to `_stand()`). |
| `game/world/toys/assets/*` | Create | Imported 3D models & textures copied from `Dungeon_Kit` (`brazier_standing.glb`, `pressure_plate.glb`, `crystal_pillar.glb`, `dk_palette.png`, `dk_palette_emission.png`, `LICENSE.txt`) and `barel` (`barel.fbx`, `GasCan.fbx`, `6v_battery.glb`). |
| `game/world/toys/toy_prop.gd` | Create | Shared abstract `ToyProp` base class (`max_scoops`, `scoop_amount`, `proxy_mode`, `siphon_scoop()`, cel-safe material normalization on imported meshes, blast/flood/voxel-removal lifecycle). |
| `game/world/toys/blazing_brazier.{gd,tscn}` | Create | `BlazingBrazier` subclass & editable scene instancing `brazier_standing.glb` + ember `GPUParticles3D`, replenishing `Mat.CHAR`, `700°C/0.95` siphon payload. |
| `game/world/toys/fuel_drum_toy.{gd,tscn}` | Create | `FuelDrumToy` subclass & editable scene instancing `barel.fbx` + oil shimmer `GPUParticles3D`, `Mat.FUEL` cylinder + oil stamp, `Mat.FUEL` siphon payload. |
| `game/world/toys/rubber_bumper_toy.{gd,tscn}` | Create | `RubberBumperToy` subclass & editable scene instancing `pressure_plate.glb` + `ChargedSparks` `GPUParticles3D`, `max_scoops = 2`, optional `30°` tilt, `Mat.RUBBER` payload. |
| `game/world/toys/cryo_tank_toy.{gd,tscn}` | Create | `CryoTankToy` subclass & editable scene instancing `crystal_pillar.glb` + cold mist `GPUParticles3D`, `Mat.SNOW`/`Mat.ICE` stamp, `-40°C / frost 1.0` payload. |
| `game/world/toys/spark_box_toy.{gd,tscn}` | Create | `SparkBoxToy` subclass & editable scene instancing `6v_battery.glb` + blue-white arc `GPUParticles3D`, `Mat.STEEL` + periodic `charge = 1.0`, `Mat.RUBBLE` charged payload. |
| `addons/dk_voxel/src/terrain/city_terrain.h` | Modify | Declare `CityChallengeAnchor`, `CityChestSpot::lock_mode`, `CityTerrain::challenge_anchors`, and `place_challenges()`. |
| `addons/dk_voxel/src/terrain/city_terrain.cpp` | Modify | Implement 6 distinct POI SDF challenges, Tier-1 alternation (Anchor Island gets both + `SHOWCASE_BAY`), `lock_mode` chest spots, `challenge_anchors`, and bounds expansion. |
| `addons/dk_voxel/src/terrain/terrain_resources.{h,cpp}` | Modify | Expose `lock_mode` in `get_chest_spots()` and bind `get_challenge_anchors()`. |
| `game/world/toy_props.gd` | Create | `ToyProps extends Loot`: preloads the 5 `.tscn` scenes, plans guaranteed complete combo pairs for all anchors + POI approach toys + Spire cage charge emitter & loose `Mat.STEEL` debris, manages `~85 m` proxies and `40 m` live spawns. |
| `game/world/city_world.{tscn,gd}` | Modify | Add `ToyProps` node alongside `Landmarks`/`Pickups`, call `toy_props.lay()` and `Geyser.reset_cooldowns()` on run setup. |
| `game/world/pickup.gd` & `game/world/pickups.gd` | Modify | Support `lock_mode` (`0=OPEN_AIR`, `1=BURIED_MOUND`, `2=ENCASED_VISIBLE`: visible distant proxy + lid-clearance lock). |
| `game/behaviours/magnet.gd` | Modify | Prioritize charged loose fragments / player-built (`city.built`) steel over ambient world-generated static steel when pulling a `Pickup`. |
| `docs/design-docs/{flooded_city_tower_gdd,elements-and-materials,archipelago-and-pois}.md`, `ENGINE_VERSIONS.md` | Modify | Sync shipped LIFO sprayer, block/dig scale, 5 toy scenes, and 6 POI challenge designs. |

---

### Task 1: LIFO Tank, Larger Building/Dig Scale, Compact Elemental Splashes & HUD Active-Tip Bar

**Files:**
- Modify: `game/player/tank.gd:1-200`
- Modify: `game/debug/creative.gd:165-178`
- Modify: `game/player/shot.gd:1-54`
- Modify: `game/player/siphon_sprayer.gd:1-60`, `90-275`, `510-705`, `845-965`
- Modify: `game/ui/system/bar.gd:1-45`, `240-338`
- Modify: `game/ui/hud.gd:165-250`

**Interfaces:**
- Consumes: `Tank.FIELDS`, `Shot.stream()`, `UiTheme.CREAM`, `Bar._draw_overlay()`.
- Produces:
  - `Tank.BASE_CAPACITY := 80`
  - `Tank.layers: Array[Dictionary]` (`[{material: int, amount: int, state: Dictionary}]`, index `0` oldest, `-1` active nozzle tip)
  - `Tank.clear() -> void`, `Tank.top_layer() -> Dictionary`, `Tank.stack_layers() -> Array[Dictionary]`
  - `Shot.splash: bool`, `Shot.splash_radius: float`
  - `SiphonSprayer.BASE_SHOT_RADIUS := 1.25`, `SiphonSprayer.BASE_DIG_RADIUS := 1.50`, `SiphonSprayer.STAMP_LIFETIME := 1.4`
  - `Bar.highlight_tip: bool`

- [ ] **Step 1: Implement run-length LIFO `Tank` in `game/player/tank.gd` and update `game/debug/creative.gd`**

Update `Tank.BASE_CAPACITY := 80`. Add `var layers: Array[Dictionary] = []` (bottom `0` → top `-1`). Implement:
- `clear() -> void`: clears `layers`, `held`, `carry`.
- `top_layer() -> Dictionary`: returns `{}` if `layers.is_empty()` else `layers[-1]`.
- `stack_layers() -> Array[Dictionary]`: returns `layers`.
- `fill(m: int, s: Dictionary, n: int) -> int`: caps `taken = mini(n, capacity)`; if `total() + taken > capacity`, trims overflow from `layers[0]` upward (popping empty bottom layers); if `not layers.is_empty() and int(layers[-1].material) == m`, blends `layers[-1].state` weighted by `old` vs `taken` and adds `taken` to `layers[-1].amount`; else appends `{"material": m, "amount": taken, "state": copied_state}`. Calls `_sync_held()`.
- `draw(_rng: RandomNumberGenerator) -> Dictionary`: returns `{}` if `layers.is_empty()`; pops `1` unit from `layers[-1]` (returning `{"material": top.material, "state": top.state.duplicate()}`), erasing `layers[-1]` when its amount hits `0`, and calls `_sync_held()`.
- `take(m: int, n: int) -> int`: consumes up to `n` units of `m` scanning `layers` from `-1` down to `0`, erasing depleted layers, calling `_sync_held()`.
- `take_any(n: int, first: int, _rng: RandomNumberGenerator) -> int`: pays `take(first, n)`, then drains any remaining units from `layers[-1]` downward until paid or empty.
- `_sync_held() -> void`: rebuilds `held` (`{mat: {"amount": sum, "state": top_most_or_weighted_state}}`) from `layers` and erases `carry` entries for materials no longer present in `held` (preserving `held.size()`, `amount_of(m)`, `state_of(m)`, `dominant()` for all relics).
- In `game/debug/creative.gd:171`, replace `tank.held.clear()` with `tank.clear()`.

- [ ] **Step 2: Update `Shot` in `game/player/shot.gd` for chunky blocks & splash mode**

Set `var radius := 1.25`, `var cooldown := 0.18`, and add `var splash := false`, `var splash_radius := 1.35`. Copy both `splash` and `splash_radius` inside `Shot.copy()`.

- [ ] **Step 3: Update `SiphonSprayer` constants, water scoop cap, aim-priority dig order, splash mode, and water temperature stamping in `game/player/siphon_sprayer.gd`**

Apply these exact spec changes:
- Constants: `BASE_DIG_RADIUS := 1.50`, `BASE_SHOT_RADIUS := 1.25`, `STAMP_LIFETIME := 1.4`, `SPLASH_VISUAL_RADIUS := 0.65`, `SPLASH_STAMP_RADIUS := 1.35`, `WATER_SHOT_COST := 2`, `ELEMENT_SPLASH_COST := 3`, `SPLASH_COOLDOWN := 0.10`, `WATER_SCOOP_BASE := 12.0`.
- `water_units() -> int`: return `floori(minf(WATER_SCOOP_BASE * dig_yield(), MAX_CAPACITY))`.
- `_is_splash_carrier(mat: int, st: Dictionary) -> bool`:
  - `true` if `mat == Mat.WATER` or `mat == Mat.FUEL`.
  - `true` if `mat` is a soft carrier (`Mat.CHAR`, `Mat.SNOW`, `Mat.RUBBLE`, `Mat.SAND`, `Mat.SLUDGE`, `Mat.OVERGROWTH`, `Mat.FOLIAGE`) AND carries a live elemental state (`float(st.get(&"fire_strength", 0.0)) >= 0.3` or `float(st.get(&"temperature", 20.0)) >= 200.0` or `float(st.get(&"frost", 0.0)) >= 0.4` or `float(st.get(&"charge", 0.0)) >= 0.3` or `float(st.get(&"oil", 0.0)) >= 0.3`).
  - `false` for `Mat.RUBBER` (always fires as a real solid bounce boulder!) and plain/structural solids (`Foam`, `Timber`, `Concrete`, `Brick`, `Steel`, `Rusted Steel`, `Glass`, `Ice`, `Permafrost`, `Rock`, plain `Rubble`/`Sand`/`Snow`).
- In `make_shot()`:
  - If `_is_splash_carrier(shot.material, shot.state)`: set `shot.splash = true`, `shot.radius = SPLASH_VISUAL_RADIUS`, `shot.splash_radius = SPLASH_STAMP_RADIUS`, `shot.cooldown = SPLASH_COOLDOWN` (before `FIRE_RATE` scaling), and after `on_shot` relics, if `not free`, set `shot.cost = WATER_SHOT_COST if shot.material == Mat.WATER else ELEMENT_SPLASH_COST` (scaled by `shot.cost_scale`, `maxi(1, ...)`).
  - For non-splash solid shots, keep existing `SHOT_RADIUS` / `shot_cost_for` / `shot_efficiency` math (yielding `16` units at base `1.25 m`).
- In `_siphon_terrain()` / `_store_dig()`: pass `aim_mat: int = -1` into `_store_dig`; sort `removed.keys()` so `aim_mat` is stored **last** (landing on top of the LIFO tip!).
- In `_impact()` and `_flood_impact()`:
  - Pass `shot.splash` and `shot.splash_radius` into `_impact()` / `_flood_impact()`.
  - When `splash == true` on terrain or fragment: **never call `world.build_sphere()` or `_grow_fragment()`** (cannot pillar!); instead stamp chemistry at `hit.position` using `maxf(stamp_r, splash_radius)`, trigger `_maybe_charge_rubber()`, and apply `_push_rigid()` on rigid bodies.
  - When `splash == true` on open sea (`_flood_impact`): call `city.hazards.add(point, mat, st)`, trigger `city.sea_ice.crust(point)` when `frost >= 0.3`, and **never spawn a solid floating raft fragment** (preserving solid buoyant rafting for non-splash `Foam`/`Timber`/`Rubber`/`Ice`).
- In `_element_values(mat, st)`: always include `"temperature": temp` when `mat == Mat.WATER` (even if within `0.5°C` of ambient!) so ambient Sea Water triggers `Δ250°C` Glass Thermal Shock cleanly.

- [ ] **Step 4: Add active nozzle-tip highlight in `game/ui/system/bar.gd` and wire LIFO display in `game/ui/hud.gd`**

- In `game/ui/system/bar.gd`: add `@export var highlight_tip := false`; in `_draw_overlay()`, when `highlight_tip` is true and there is at least one positive left-side filled segment, draw a crisp `3 px` wide `UiTheme.CREAM` vertical nozzle-tip cap + subtle top/bottom `5 px` ticks at the rightmost filled x coordinate (`inset` inside the bar's inner rect, respecting `corner_radius`).
- In `game/ui/hud.gd`:
  - In `_ready()`, set `_storage_bar.highlight_tip = true`.
  - In `_update_storage()`, iterate `tank.stack_layers()` in index order (`0 .. n-1`, oldest left → newest active tip right) using segment id `StringName("layer_%d_%d" % [i, m])` and signature including layer order.
  - In `_update_chem_row()`, evaluate active elements from `tank.top_layer().get("state", {})` vs. all layers in `tank.stack_layers()`: hide badges absent from the whole tank; show top-layer badges at `modulate.a = 1.0`, and deeper-only carried badges at `modulate.a = 0.40`.

- [ ] **Step 5: Verify GDScript parse & commit**

Run: `godot --headless --path . --quit-after 1` (or the installed Godot binary in PATH) to verify zero script parse/load errors.
Commit:
```bash
git add game/player/tank.gd game/debug/creative.gd game/player/shot.gd game/player/siphon_sprayer.gd game/ui/system/bar.gd game/ui/hud.gd
git commit -m "feat: LIFO tank, chunky blocks/digging, elemental splashes, and HUD nozzle tip"
```

---

### Task 2: Terrain & Open-Sea Steam Geysers, 1–2 Shot Wet+Frost Chemistry & Persistent Landmark Flames

**Files:**
- Modify: `game/behaviours/geyser.gd:1-95`
- Modify: `game/player/siphon_sprayer.gd:590-740`
- Modify: `addons/dk_voxel/src/core/chemistry/rules/25_frost.cpp:10-45`
- Modify: `game/world/landmark.gd:1-75`
- Modify: `game/world/city_world.gd:30-95`

**Interfaces:**
- Consumes: `Geyser.erupt(city, at, strength)`, `VoxelWorld.get_chemistry(pos)`, `VoxelFragment.get_chemistry(pos)`, `FloodHazards.at(point)`.
- Produces:
  - `Geyser.reset_cooldowns() -> void`
  - Per-spot `0.8 s` (`2.5 m`) Steam Geyser cooldown inside `Geyser.erupt()`
  - Terrain, fragment, and open-sea `Water ↔ Fire/Heat (>= 200°C)` Steam Geyser triggers inside `SiphonSprayer`
  - Persistent `8.0 s` `Mat.CHAR` replenishment + `1.0 m` `fire_strength` stamp on `boiler`/`embers` `Landmark` (with `_lay_fuel()` removed)

- [ ] **Step 1: Add per-spot cooldown and reset hook to `game/behaviours/geyser.gd`**

Add static constants `SPOT_COOLDOWN := 0.8`, `SPOT_RADIUS := 2.5` and static `var _recent: Array[Dictionary] = []` (`{pos: Vector3, until: float}`).
- Add `static func reset_cooldowns() -> void: _recent.clear()`.
- In `Geyser.erupt(city, at, strength)`: prune expired entries using `Time.get_ticks_msec() * 0.001`; if any live entry is within `SPOT_RADIUS` of `at`, return immediately; otherwise record `{"pos": at, "until": now + SPOT_COOLDOWN}` and proceed to `Budget.ask(&"steam", ...)`.
- Call `Geyser.reset_cooldowns()` in `CityWorld._ready()` and `CityWorld._ready_flat_room()`.

- [ ] **Step 2: Wire terrain, fragment, and open-sea Steam Geyser triggers in `game/player/siphon_sprayer.gd`**

Add helper `_try_steam_geyser(city: CityWorld, pos: Vector3, mat: int, st: Dictionary, target_chem: Dictionary, target_mat: int) -> bool`:
- Compute `in_wet := mat == Mat.WATER or float(st.get(&"wetness", 0.0)) >= 0.5`.
- Compute `in_oiled := mat == Mat.FUEL or float(st.get(&"oil", 0.0)) >= 0.2`.
- Compute `in_hot := (not in_oiled) and (float(st.get(&"fire_strength", 0.0)) >= 0.3 or float(st.get(&"temperature", 20.0)) >= 200.0)`.
- Compute `t_hot := float(target_chem.get("fire_strength", 0.0)) >= 0.3 or float(target_chem.get("temperature", 20.0)) >= 200.0`.
- Compute `t_wet := target_mat == Mat.WATER or float(target_chem.get("wetness", 0.0)) >= 0.5`.
- If `(in_wet and t_hot) or (in_hot and t_wet)`:
  - Call `Geyser.erupt(city, pos, 1.0)`.
  - Stamp cooling/dousing at `pos` (`{"temperature": 100.0, "wetness": 1.0, "fire_strength": 0.0}`, radius `1.2`, lifetime `0.6`, rate `20.0`).
  - Return `true`.
- Call `_try_steam_geyser(...)` in `_impact()` on both `VoxelFragment` hits (sampling `frag.get_chemistry(inside)` before stamping) and static `city.world` hits (sampling `city.world.get_chemistry(inside)` before stamping).
- In `_flood_impact()`: before returning on `splash`/`veneer`, if `in_hot` and `city.hazards.at(point).oil < 0.2` (not detonating an oil slick), call `Geyser.erupt(city, point, 1.0)`.

- [ ] **Step 3: Tune wet-frost concrete cracking rate in `addons/dk_voxel/src/core/chemistry/rules/25_frost.cpp`**

Raise `WET_GROW` from `2.0f` to `3.5f` so `GROW * 1.0 * 3.5 = 1.75 /s` at `-30°C` or colder—ensuring a single Water splash followed by 1–2 Frost splashes (`STAMP_LIFETIME = 1.4 s`) reliably pushes wet `Concrete`/`Brick`/`Stone` to `frost = 1.0` and cracks it into H1 `Rubble` within `~0.6–1.0 s`. Inspect `addons/dk_voxel/src/selftest.cpp` to ensure any frost timing assertions remain valid.

- [ ] **Step 4: Restore persistent flames and retire `_lay_fuel()` in `game/world/landmark.gd`**

- Remove `_lay_fuel()` and `fuel_spot()` (owned by `ToyProps` in Task 5).
- Add `const REPLENISH_EVERY := 8.0`, `const FLAME_RADIUS := 1.0`, `const COLLAR_RADIUS := 0.95` and `var _replenish_clock := 0.0`.
- On `_ready()`: build the `Mat.FOUNDATION` core (`CORE = 0.7`), and if `kind == &"boiler" or kind == &"embers"`, call `_replenish_coals()` (stamps a `Mat.CHAR` ring around the core via `city.world.build_sphere(global_position + Vector3.UP * 0.35, COLLAR_RADIUS, Mat.CHAR)` plus re-stamping the `CORE` `Mat.FOUNDATION` center so the core itself remains uncarvable).
- In `_physics_process(dt)`:
  - Keep `LIVE = 2.0 m` heat/frost/charge stamp every `1.0 s` (without `fire_strength` on the wide `2.0 m` sphere so flames don't crawl across islands).
  - For `boiler` and `embers`: also stamp `{"temperature": source().temperature, "fire_strength": source().fire_strength}` inside `FLAME_RADIUS = 1.0 m` every `1.0 s`, and call `_replenish_coals()` every `REPLENISH_EVERY = 8.0 s` while `alive == true`.

- [ ] **Step 5: Build GDExtension, verify parse & commit**

Run: `./tools/build.sh`
Expected: clean C++ build with exit code 0.
Commit:
```bash
git add game/behaviours/geyser.gd game/player/siphon_sprayer.gd addons/dk_voxel/src/core/chemistry/rules/25_frost.cpp game/world/landmark.gd game/world/city_world.gd
git commit -m "feat: terrain/sea steam geysers, 1-2 shot wet-frost cracking, and persistent landmark flames"
```

---

### Task 3: Five Dedicated Toy Prop Classes & Authored Godot Scenes (Imported 3D Models) + Layer-5 Prop Siphoning

**Files:**
- Create: `game/world/toys/assets/` (`brazier_standing.glb`, `pressure_plate.glb`, `crystal_pillar.glb`, `dk_palette.png`, `dk_palette_emission.png`, `LICENSE.txt`, `barel.fbx`, `GasCan.fbx`, `6v_battery.glb`)
- Create: `game/world/toys/toy_prop.gd`
- Create: `game/world/toys/blazing_brazier.gd` & `game/world/toys/blazing_brazier.tscn`
- Create: `game/world/toys/fuel_drum_toy.gd` & `game/world/toys/fuel_drum_toy.tscn`
- Create: `game/world/toys/rubber_bumper_toy.gd` & `game/world/toys/rubber_bumper_toy.tscn`
- Create: `game/world/toys/cryo_tank_toy.gd` & `game/world/toys/cryo_tank_toy.tscn`
- Create: `game/world/toys/spark_box_toy.gd` & `game/world/toys/spark_box_toy.tscn`
- Modify: `game/player/siphon_sprayer.gd:15-40`, `160-210`

**Interfaces:**
- Consumes: `CityWorld`, `VoxelWorld`, `Mat`, `ChargedRubber.is_charged()`, `SiphonSprayer.tank`, `SiphonVfx`, `CameraFeel`.
- Produces:
  - `ToyProp.SIPHON_LAYER := 16` (Layer 5, bit `16`)
  - `ToyProp` methods: `setup(p_city: CityWorld, p_approach: Vector3, p_proxy := false) -> void`, `can_siphon() -> bool`, `siphon_scoop() -> Dictionary` (`{material: int, state: Dictionary, amount: int}`)
  - Five pre-loadable scenes: `res://game/world/toys/{blazing_brazier,fuel_drum_toy,rubber_bumper_toy,cryo_tank_toy,spark_box_toy}.tscn`

- [ ] **Step 1: Import 3D model assets into `game/world/toys/assets/` and verify scale/materials in Godot**

Copy into `game/world/toys/assets/`:
- From `/home/jeremy/Pictures/slops/low poly/Dungeon_Kit/`: `models/glb/brazier_standing.glb`, `models/glb/pressure_plate.glb`, `models/glb/crystal_pillar.glb`, `textures/dk_palette.png`, `textures/dk_palette_emission.png`, `LICENSE.txt`.
- From `/home/jeremy/Pictures/slops/low poly/barel/`: `barel.fbx`, `GasCan.fbx`, and `6v Batteries by Jarlan Perez - 6lL1xaadlw0.glb` (copied as `6v_battery.glb`).

Run a quick headless Godot import pass (`godot --headless --path . --import` or `--quit-after 1`) so Godot generates `.import` files and measure each imported scene's AABB/bottom offset so every toy scene scales cleanly (`~1.0–1.4 m`) and sits flush at `y = 0`.

- [ ] **Step 2: Create abstract base `game/world/toys/toy_prop.gd`**

Implement `class_name ToyProp extends Node3D` with:
- Constants: `const SIPHON_LAYER := 16`, `const CHECK_EVERY := 0.5`.
- Exports: `@export var max_scoops := 3`, `@export var scoop_amount := 16`, `@export var blast_clear_pad := 1.5`, `@export var flood_clear_offset := 0.5`.
- Runtime state: `var city: CityWorld`, `var approach := Vector3.FORWARD`, `var proxy_mode := false`, `var scoops_left := 3`, `var depleted := false`, `@onready var visual_root: Node3D = get_node_or_null(^"Visual") as Node3D`, `@onready var siphon_area: Area3D = get_node_or_null(^"SiphonArea") as Area3D`, `@onready var vfx_root: Node3D = get_node_or_null(^"Vfx") as Node3D`.
- `_enforce_cel_materials(root: Node)`: walks every `MeshInstance3D` under `Visual` (the instanced `.glb`/`.fbx` model) and duplicates/clamps any `StandardMaterial3D` so `roughness = minf(mat.roughness, 0.85)`, `metallic = 0.0`, `specular_mode = BaseMaterial3D.SPECULAR_DISABLED` (preserving imported albedo/emission textures while staying cleanly out of `leaf_seed.glsl`'s `> 0.91` leaf mask!). Also strips/disables any stray collision bodies imported inside `.glb`/`.fbx` models so physical collision comes strictly from `dk_voxel` voxels!
- `setup(p_city: CityWorld, p_approach: Vector3, p_proxy := false)`: stores `city`, `approach`, `proxy_mode`, `scoops_left = max_scoops`.
- `_ready()`:
  - Calls `_enforce_cel_materials(visual_root)`.
  - If `proxy_mode`: disable `siphon_area` (`monitoring = false`, `monitorable = false`, `collision_layer = 0`), hide `vfx_root`, disable `_physics_process`, and return (keeps the instanced 3D model under `Visual` intact for `~85 m` distant proxies!).
  - Otherwise: ensure `siphon_area.collision_layer = SIPHON_LAYER`, `siphon_area.collision_mask = 0`, connect `city.world.exploded` to `_on_exploded`, call `_stamp_world()`.
- `can_siphon() -> bool`: `return not proxy_mode and not depleted and scoops_left > 0 and is_instance_valid(city)`.
- `siphon_scoop() -> Dictionary`: if not `can_siphon()`, return `{}`; decrement `scoops_left`; fetch `payload := _siphon_payload()` (`{"material": m, "state": st, "amount": scoop_amount}`); call `_on_scooped()`; if `scoops_left <= 0`, call `_deplete(true)`; return `payload`.
- `_physics_process(dt)`: check flood (`city.flood.level > global_position.y + flood_clear_offset` → `_deplete(false)`), call `_tick_live(dt)`, and every `CHECK_EVERY` seconds if `_uses_density_check()` is true, check `city.world.get_density(_core_check_pos()) < 0.5` → `_deplete(false)`.
- `_on_exploded(center: Vector3, radius: float, _res: Dictionary)`: if `global_position.distance_to(center) <= radius + blast_clear_pad`, call `_deplete(false)`.
- `_deplete(clear_voxels: bool)`: sets `depleted = true`, disables `siphon_area`, calls `_clear_world()` if `clear_voxels`, and calls `queue_free()`.
- Virtual hooks with safe defaults: `_stamp_world()`, `_clear_world()`, `_siphon_payload() -> Dictionary`, `_tick_live(_dt: float)`, `_uses_density_check() -> bool` (`true`), `_core_check_pos() -> Vector3` (`global_position + Vector3.UP * 0.45`), `_on_scooped()`.

- [ ] **Step 3: Author `BlazingBrazier` (`game/world/toys/blazing_brazier.gd` + `.tscn`)**

- `.tscn` scene tree: root `Node3D` (`BlazingBrazier`), `Visual` (`Node3D` instancing `res://game/world/toys/assets/brazier_standing.glb` normalized flush at `y = 0`, `~1.1–1.2 m` tall — zero primitive meshes!), `Vfx` (`Node3D`: authored rising ember `GPUParticles3D`), `SiphonArea` (`Area3D` `collision_layer = 16, collision_mask = 0` + `CollisionShape3D` `SphereShape3D` radius `0.95` at `y = 0.55`).
- `.gd` (`class_name BlazingBrazier extends ToyProp`):
  - `_uses_density_check()` returns `false` (replenishing coals never falsely despawn on burn-out).
  - `_stamp_world()`: builds `0.55 m` `Mat.FOUNDATION` base bowl + `0.65 m` `Mat.CHAR` coal bed (`y + 0.45`) and immediately stamps `{"temperature": 700.0, "fire_strength": 0.9}` (`radius = 1.0`, `lifetime = 1.5`, `rate = 20.0`).
  - `_tick_live(dt)`: every `1.0 s`, stamps `{"temperature": 700.0, "fire_strength": 0.9}` (`radius = 1.0`); every `8.0 s`, replenishes `Mat.CHAR` coals at `y + 0.45`.
  - `_clear_world()`: digs `1.0 m` sphere (`hardness = 255`) at `y + 0.4` to clear coals/bowl on depletion.
  - `_siphon_payload()`: `{"material": Mat.CHAR, "state": {"temperature": 700.0, "fire_strength": 0.95}, "amount": scoop_amount}`.

- [ ] **Step 4: Author `FuelDrumToy` (`game/world/toys/fuel_drum_toy.gd` + `.tscn`)**

- `.tscn` scene tree: root `Node3D` (`FuelDrumToy`), `Visual` (`Node3D` instancing `res://game/world/toys/assets/barel.fbx` normalized flush at `y = 0`, `~1.0 m` tall — zero primitive meshes!), `Vfx` (`Node3D`: authored dark oil-vapor shimmer `GPUParticles3D`), `SiphonArea` (`Area3D` layer `16`, `SphereShape3D` radius `0.95` at `y = 0.5`).
- `.gd` (`class_name FuelDrumToy extends ToyProp`):
  - `_stamp_world()`: `build_cylinder(..., 0.48, 0.85, Mat.FUEL, true)` + `add_element_sphere(global_position + Vector3(0, 0.25, 0), 1.1, {"oil": 1.0}, 20.0, 20.0)`.
  - `_clear_world()`: `dig_sphere(global_position + Vector3(0, 0.45, 0), 0.95, 255)`.
  - `_siphon_payload()`: `{"material": Mat.FUEL, "state": {"oil": 1.0}, "amount": scoop_amount}`.

- [ ] **Step 5: Author `RubberBumperToy` (`game/world/toys/rubber_bumper_toy.gd` + `.tscn`)**

- `.tscn` scene tree: root `Node3D` (`RubberBumperToy`, `max_scoops = 2`), `Visual` (`Node3D` instancing `res://game/world/toys/assets/pressure_plate.glb` normalized flush at `y = 0`, `~1.4 m` wide — zero primitive meshes!), `Vfx` (`Node3D`: authored `ChargedSparks` `GPUParticles3D`, `emitting = false` unless charged), `SiphonArea` (`Area3D` layer `16`, `SphereShape3D` radius `1.05` at `y = 0.35`).
- `.gd` (`class_name RubberBumperToy extends ToyProp`):
  - Export `@export var tilt_deg := 0.0` (set to `30.0` by `ToyProps` on chasm/crane pads, orienting the pad's normal along `approach`!).
  - `_stamp_world()`: applies yaw/tilt from `approach` & `tilt_deg`, stamps `city.world.build_box(global_transform.translated_local(Vector3(0, 0.28, 0)), Vector3(0.68, 0.28, 0.68), Mat.RUBBER, true)`.
  - `_tick_live(dt)`: checks `city.charged_rubber.is_charged(global_position + Vector3.UP * 0.4)` at `4 Hz` and toggles `ChargedSparks.emitting`.
  - `_clear_world()`: `dig_sphere(global_position + Vector3.UP * 0.3, 1.05, 255)`.
  - `_siphon_payload()`: `{"material": Mat.RUBBER, "state": {}, "amount": scoop_amount}`.

- [ ] **Step 6: Author `CryoTankToy` (`game/world/toys/cryo_tank_toy.gd` + `.tscn`)**

- `.tscn` scene tree: root `Node3D` (`CryoTankToy`), `Visual` (`Node3D` instancing `res://game/world/toys/assets/crystal_pillar.glb` normalized flush at `y = 0`, `~1.3 m` tall — zero primitive meshes!), `Vfx` (`Node3D`: authored drifting pale-blue cold mist `GPUParticles3D`), `SiphonArea` (`Area3D` layer `16`, `SphereShape3D` radius `0.95` at `y = 0.5`).
- `.gd` (`class_name CryoTankToy extends ToyProp`):
  - `_stamp_world()`: builds `0.75 m` `Mat.SNOW` core at `y + 0.45` + stamps `{"frost": 1.0, "temperature": -40.0}` (`radius = 1.2`).
  - `_tick_live(dt)`: re-stamps `{"frost": 1.0, "temperature": -40.0}` (`radius = 1.2`, `lifetime = 1.4`) every `1.0 s`.
  - `_clear_world()`: `dig_sphere(global_position + Vector3(0, 0.45, 0), 0.95, 255)`.
  - `_siphon_payload()`: `{"material": Mat.SNOW, "state": {"frost": 1.0, "temperature": -40.0}, "amount": scoop_amount}`.

- [ ] **Step 7: Author `SparkBoxToy` (`game/world/toys/spark_box_toy.gd` + `.tscn`)**

- `.tscn` scene tree: root `Node3D` (`SparkBoxToy`), `Visual` (`Node3D` instancing `res://game/world/toys/assets/6v_battery.glb` normalized flush at `y = 0`, `~0.95 m` tall — zero primitive meshes!), `Vfx` (`Node3D`: authored intermittent crackling blue-white electric arc `GPUParticles3D`), `SiphonArea` (`Area3D` layer `16`, `SphereShape3D` radius `0.95` at `y = 0.5`).
- `.gd` (`class_name SparkBoxToy extends ToyProp`):
  - `_stamp_world()`: builds `0.65 m` `Mat.STEEL` core at `y + 0.45` + stamps `{"charge": 1.0}` (`radius = 1.2`).
  - `_tick_live(dt)`: stamps `{"charge": 1.0}` (`radius = 1.2`, `lifetime = 0.8`, `rate = 20.0`) every `0.6 s`.
  - `_clear_world()`: `dig_sphere(global_position + Vector3(0, 0.45, 0), 0.95, 255)`.
  - `_siphon_payload()`: `{"material": Mat.RUBBLE, "state": {"charge": 1.0}, "amount": scoop_amount}`.

- [ ] **Step 8: Wire Layer-5 `ToyProp` siphon priority in `game/player/siphon_sprayer.gd`**

In `siphon_once()`:
- Cast an area ray on `ToyProp.SIPHON_LAYER` (`collide_with_areas = true`, `collide_with_bodies = false`) along `from -> from + dir * span`.
- If it hits an `Area3D` whose owner/parent is a `ToyProp` with `prop.can_siphon()` AND `d_toy <= minf(d_phys, d_terr) + 0.85` (allowing the `Area3D` to win cleanly over its own internal voxel core while still being occluded by walls in front of it!):
  - Call `_siphon_toy(prop, toy_hit.position)`: invokes `var payload := prop.siphon_scoop()`, fills `tank.fill(payload.material, payload.state, payload.amount)`, plays `siphon_vfx.emit_debris_collect()` + `camera_feel` kick, and calls `_finish_pulse(&"toy", point, {}, {mat: gained}, displaced)`.

- [ ] **Step 9: Verify scene & script loading + commit**

Run: `godot --headless --path . --quit-after 1` and verify all 5 `.tscn` scenes and imported models load cleanly with zero parse/resource errors.
Commit:
```bash
git add game/world/toys/ game/player/siphon_sprayer.gd
git commit -m "feat: add five authored elemental toy scenes with imported 3D models and prop-siphon path"
```

---

### Task 4: C++ Six Distinct POI Challenges, `CityChallengeAnchor`, `lock_mode` & GDExtension Bindings

**Files:**
- Modify: `addons/dk_voxel/src/terrain/city_terrain.h:45-115`
- Modify: `addons/dk_voxel/src/terrain/city_terrain.cpp:2245-2270`, `2906-3260`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.h:60-84`
- Modify: `addons/dk_voxel/src/terrain/terrain_resources.cpp:85-181`

**Interfaces:**
- Consumes: `CityPOI`, `CityProp` (`OBB`, `CYLINDER`, `ROCK_BLOB`, `carve`), `finalize_prop_bounds()`, `CityTerrain::pois`, `CityTerrain::starter_pier_yaw`.
- Produces:
  - `CityChestSpot::lock_mode` (`uint8_t`: `0=OPEN_AIR`, `1=BURIED_MOUND`, `2=ENCASED_VISIBLE`) exposed as `"lock_mode": int` in `CityTerrainGenerator.get_chest_spots()`
  - `struct dkv::CityChallengeAnchor { Vec3 pos; Vec3 approach; Kind kind; int poi_index; int chest_index; }`
  - `std::vector<CityChallengeAnchor> CityTerrain::challenge_anchors`
  - `CityTerrainGenerator.get_challenge_anchors() -> Array` returning `[{pos: Vector3, approach: Vector3, kind: StringName, poi_index: int, chest_index: int}]` with `kind` in `&"crane"`, `&"sea_cave"`, `&"vault"`, `&"chasm"`, `&"steam_shaft"`, `&"cargo_hold"`, `&"ice_lock"`, `&"wall_tunnel"`, `&"skylight_vault"`, `&"electric_cage"`, `&"showcase_bay"`.

- [ ] **Step 1: Declare `CityChallengeAnchor`, `lock_mode`, and `challenge_anchors` in `city_terrain.h`**

Add `struct CityChallengeAnchor` (with all 11 `Kind` enum values from spec §5.4.1), add `uint8_t lock_mode = 0;` to `CityChestSpot`, add `std::vector<CityChallengeAnchor> challenge_anchors;` to `CityTerrain`, and declare `void place_challenges();` (or run challenge carving/anchoring inside `place_chests()` before regular visible/buried passes).

- [ ] **Step 2: Implement the 6 POI SDF challenges & anchors in `city_terrain.cpp`**

Ensure `challenge_anchors.clear()` runs at the start of layout, and that all carved/added `CityProp`s finalize their bounds and expand `poi.bmin`/`poi.bmax` **before** `feature_ceiling` is computed!

Implement each POI archetype's deterministic SDF set-piece and reserve its challenge chest slot(s) before filling remaining visible/buried quota (preserving `VISIBLE_MIN_SPACING = 14.0 m`, full per-POI quotas, and `anchor_idx` Anchor Island identification):

1. **Sunken Islands (`ISLAND`, 2 chests total — User-decided 2A alternation):**
   - Standard Islands: `(poi.id % 2 == 0)` builds **`CRANE`**; `(poi.id % 2 == 1)` builds **`SEA_CAVE`**; 2nd chest fills via normal spaced visible / buried pass.
   - **Anchor Island (`poi_idx == anchor_idx`):** Builds **both** `CRANE` and `SEA_CAVE` (filling its 2-chest quota, keeping `>= 14.0 m` apart) PLUS emits **`SHOWCASE_BAY`** on the shore/dock side facing `(0, 0, 0)` (opposite `starter_pier_yaw`) with a cracked `CITY_CONCRETE` (`1.4 × 1.4 × 0.8 m`) target block beside the bay!
   - **`CRANE`:** `5.5 m`-tall slender stilt frame (`4` `CITY_TIMBER` corner legs `0.55 m` thick + `CITY_OVERGROWTH` cross-bracing + `2.2 × 0.5 × 2.2 m` `CITY_TIMBER` top platform), chest on top (`lock_mode = 0`).
   - **`SEA_CAVE`:** Find an outer cliff face on the island (`y ~ 2.0–4.5 m`); append a `carve = true` `OBB` (`half_extents = 1.8, 1.6, 1.8`) hollowing the pocket, plus a front plug `OBB` (`CITY_SAND` or `CITY_RUBBLE`, leaving a `1.0 m` top viewing gap); place chest inside on pocket floor (`lock_mode = 2`).
2. **Skyline Ruin Clusters (`RUIN_CLUSTER`, 2 chests total — User-decided 2A alternation):**
   - `(poi.id % 2 == 0)` builds **`VAULT`**; `(poi.id % 2 == 1)` builds **`CHASM`**; 2nd chest fills via normal spaced visible / buried pass.
   - **`VAULT`:** On the central monolith's lower/mid face (`y ~ 3.0–12.0 m`), append a `carve = true` `OBB` (`half_extents = 2.0, 1.75, 2.0`), front `1.2 m`-thick `CITY_CONCRETE`/`CITY_BRICK` lower breach wall (`height 2.2 m`) + `1.2 m`-tall `CITY_GLASS` upper viewing band; place chest inside (`lock_mode = 2`), emitting `VAULT` anchor with `approach` pointing outward.
   - **`CHASM`:** Place visible chest atop an inward-leaning flanking tower facing the central monolith across a `12–16 m` gap, emitting `CHASM` anchor on the facing launch lip of the opposite tower with `approach` pointing toward the chest!
3. **Smoldering Freighters (`SHIP`, 3 chests total):**
   - **`STEAM_SHAFT`:** Place visible chest atop the overhanging aft wheelhouse roof or foremast cross-yard (`11–14 m` above deck), and emit `STEAM_SHAFT` anchor on the clear open deck directly below it (`pos` = boiler stand point, `approach` = upward/toward chest).
   - **`CARGO_HOLD`:** Inside recessed midship hold `h1`, cap the hold opening with `CITY_TIMBER` & `CITY_BROKEN_CONCRETE` hatch beams (`1.0 m` thick, leaving a `1.0 m` center viewing gap) and place chest on the hold floor (`lock_mode = 2`), emitting `CARGO_HOLD` anchor on the adjacent deck rim.
   - 3rd chest fills via normal spaced visible / buried pass.
4. **Fractured Seawalls (`WALL`, 3 chests total):**
   - **`ICE_LOCK`:** On a bastion or mid-walkway spot, place chest (`lock_mode = 2`) and enclose it directly in a `CITY_ICE` `OBB` (`half_extents = 1.4, 1.4, 1.4`, centered at `chest.pos + (0, 1.1, 0)`), emitting `ICE_LOCK` anchor.
   - **`WALL_TUNNEL`:** Behind one recessed arched `CITY_GLASS` bay (`add_wall`), append a stepped rising series of `CITY_SNOW`/`CITY_RUBBLE` `OBB` segments (`2.6 m` wide) replacing the wall interior from bay base (`y ~ 6 m`) up to the mid-walkway/breach (`y ~ crown_y * 0.55`), emitting `WALL_TUNNEL` anchor right outside the glass bay entrance!
   - 2nd & 3rd chests fill crown / buried slots.
5. **Storm-Suspended Floating Islands (`FLOATING_ISLAND`, 3 chests total):**
   - **`SKYLIGHT_VAULT`:** Beneath the concrete highway deck center (`top_y`), append a `carve = true` `OBB` (`half_extents = 2.25, 1.9, 2.25`, centered at `top_y - 2.6`) + a `CITY_GLASS` skylight floor `OBB` (`half_extents = 1.6, 0.35, 1.6` at `top_y - 0.1`); place chest on the chamber floor (`lock_mode = 2`), emitting `SKYLIGHT_VAULT` anchor on the deck beside the glass.
   - **`CHASM`:** Emit a `CHASM` anchor on the outer deck launch edge with `approach` pointing across the sky gap; remaining 2 chests fill summit / buried slots.
6. **The Beacon Spire (`SPIRE`, 4 chests total):**
   - **`ELECTRIC_CAGE`:** On an upper collar deck (`crown_y` or top collar ring), build an open-barred `4.4 × 3.4 × 4.4 m` enclosure with **`1.8 m` center-to-center bar spacing** (`0.5 m` bar thickness → `~1.3 m` clear gaps >> `0.76 m` chest slide diameter!), wet conductive **`CITY_CONCRETE` / `CITY_WEATHERED_STONE`** floor & bars (non-magnetic so exterior magnets win cleanly!), and one **`CITY_GLASS`** side bay panel. Place chest inside (`lock_mode = 2`) within `<= 6.5 m` of the exterior collar deck, emitting `ELECTRIC_CAGE` anchor with `approach` pointing toward the clear exterior deck.
   - Remaining 3 chests fill spaced crown / buried slots.

Note: Retire legacy `place_pedestals()` for `ISLAND` (replaced by `CRANE`) while keeping pedestal fallback only where needed or keeping `place_pedestals()` clean and non-overlapping with anchors.

- [ ] **Step 3: Bind `lock_mode` and `get_challenge_anchors()` in `terrain_resources.{h,cpp}`**

- In `CityTerrainGenerator::get_chest_spots()`, add `d["lock_mode"] = (int)s.lock_mode;`.
- Add `Array CityTerrainGenerator::get_challenge_anchors() const` returning `{ "pos": Vector3, "approach": Vector3, "kind": StringName, "poi_index": int, "chest_index": int }` and bind it in `_bind_methods()`.

- [ ] **Step 4: Build GDExtension & commit**

Run: `./tools/build.sh`
Expected: clean C++ build with exit code 0 (including `selftest.cpp`).
Commit:
```bash
git add addons/dk_voxel/src/terrain/city_terrain.h addons/dk_voxel/src/terrain/city_terrain.cpp addons/dk_voxel/src/terrain/terrain_resources.h addons/dk_voxel/src/terrain/terrain_resources.cpp
git commit -m "feat: add 6 systemic POI SDF challenges and challenge anchors in CityTerrain"
```

---

### Task 5: `ToyProps` Combo-Sightline Director, Re-Anchored `Landmarks`, `Pickup` `lock_mode` & `Magnet` Priority

**Files:**
- Create: `game/world/toy_props.gd`
- Modify: `game/world/city_world.tscn:195-217`
- Modify: `game/world/city_world.gd:20-65`
- Modify: `game/world/landmarks.gd:15-65`
- Modify: `game/world/pickups.gd:40-175`, `240-266`
- Modify: `game/world/pickup.gd:20-45`, `135-175`
- Modify: `game/behaviours/magnet.gd:100-145`

**Interfaces:**
- Consumes: `CityTerrainGenerator.get_challenge_anchors()`, `CityTerrainGenerator.get_chest_spots()`, `ToyProp` scenes (`game/world/toys/*.tscn`), `TerrainDebris.spawn_piece()` (or loose `Bodies.spawn` steel shard), `CityWorld.built`.
- Produces:
  - `CityWorld.toy_props: ToyProps` (laid out in `CityWorld._ready()`)
  - `Pickup.lock_mode: int` (`0=OPEN_AIR`, `1=BURIED_MOUND`, `2=ENCASED_VISIBLE`)
  - `Magnet` priority for loose/player-built charged steel over ambient world static steel

- [ ] **Step 1: Create `game/world/toy_props.gd` (`class_name ToyProps extends Loot`)**

Preload all 5 scenes:
```gdscript
const SCENES := {
	&"brazier": preload("res://game/world/toys/blazing_brazier.tscn"),
	&"fuel_drum": preload("res://game/world/toys/fuel_drum_toy.tscn"),
	&"rubber_pad": preload("res://game/world/toys/rubber_bumper_toy.tscn"),
	&"cryo_tank": preload("res://game/world/toys/cryo_tank_toy.tscn"),
	&"spark_box": preload("res://game/world/toys/spark_box_toy.tscn"),
}
```
Implement:
- `lay()`: clears previous proxies & live props, calls `plan = deal(city.generator)`, resets `_waiting`, and spawns lightweight distant proxies (`proxy_mode = true`, `visibility_range_end = 85.0`, `visibility_range_end_margin = 15.0`) for each entry.
- `static func deal(g: CityTerrainGenerator) -> Array[Dictionary]`:
  - Reads `g.get_challenge_anchors()` and `g.get_pois()`.
  - Uses a clean surface-snapping helper `_find_footing(g, origin, dir, min_r, max_r)` to seat each prop firmly on solid terrain with clear headroom (`is_solid(p)` and not `is_solid(p + UP * 1.2)`), avoiding overlap (`>= 2.2 m` spacing).
  - Stages every guaranteed complete combo pair from spec §5.3.3 (`SHOWCASE_BAY`, `CRANE`, `SEA_CAVE`, `VAULT`, `CHASM`, `STEAM_SHAFT`, `CARGO_HOLD`, `ICE_LOCK`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `ELECTRIC_CAGE`—including `tilt_deg = 30.0` on `CHASM`/`CRANE`/`SHOWCASE_BAY` rubber pads!).
  - For `ELECTRIC_CAGE`, also plans a `&"cage_charge"` emitter entry (stamps periodic `{"charge": 1.0, "wetness": 0.8}` across the cage footprint + crackling arc particles) and 2 `&"loose_steel"` entries (`2.5–5.0 m` outside the cage, spawning persistent loose `Mat.STEEL` `VoxelFragment` chunks via `city.bodies.spawn(at, 0.55, Mat.STEEL)`—siphonable at H1 via `_siphon_fragment`, never despawning on a 45 s debris timer, and directly chargeable in place for the Magnetic Heist!).
  - Adds 1–2 general vertical approach toys (`brazier` near waterline or tilted `rubber_pad` near landing) per Island, Ruin Cluster, Ship, and Seawall.
- `_spawn(e)`: frees matching distant proxy; for `&"cage_charge"` attaches a lightweight periodic cage-charge emitter node; for `&"loose_steel"` spawns a persistent `Mat.STEEL` fragment via `city.bodies.spawn(e.at + Vector3.UP * 0.6, 0.55, Mat.STEEL)`; for the 5 toy kinds instantiates `SCENES[e.kind]`, sets `position`, `tilt_deg` (for `RubberBumperToy`), calls `prop.setup(city, e.approach, false)`, and adds as child.
- `_process(dt)`: calls `super._process(dt)` and every `0.5 s` frees drowned distant proxies (`city.flood.level > at.y + 1.5`).

- [ ] **Step 2: Wire `ToyProps` into `game/world/city_world.tscn` and `game/world/city_world.gd`**

Add `[node name="ToyProps" type="Node" parent="." node_paths=PackedStringArray("city")]` with `toy_props.gd` right after `Pickups` in `city_world.tscn`. In `city_world.gd`, add `@onready var toy_props: ToyProps = $ToyProps` and call `toy_props.lay()` right after `pickups.lay()` in `_ready()`.

- [ ] **Step 3: Re-anchor Ship Boilers in `game/world/landmarks.gd`**

In `Landmarks.deal(g)`: index `STEAM_SHAFT` entries from `g.get_challenge_anchors()` by `poi_index`; when placing a `&"boiler"` on a Ship POI whose `poi_index` has a `STEAM_SHAFT` anchor, place the boiler at `anchor.pos + Vector3.UP * Landmark.CORE` (falling back to `_stand(g, e.aabb)` if none).

- [ ] **Step 4: Support `lock_mode` in `game/world/pickups.gd` and `game/world/pickup.gd`**

- In `Pickups.deal(g)` and `Pickups.lay()` / `_spawn()`: preserve `lock_mode := int(spot.get("lock_mode", 1 if bool(spot.buried) else 0))`.
- In `Pickups.lay()`: skip distant proxy ONLY when `lock_mode == 1` (`BURIED_MOUND`); spawn distant visible proxies for both `OPEN_AIR` (`0`) and `ENCASED_VISIBLE` (`2`) so players see chests inside glass vaults, sea caves, ice monoliths, skylights, and cages!
- In `Pickup`: add `var lock_mode := 0`. In `_update_covered()`, run the lid-clearance check whenever `buried or lock_mode == 2` (`ENCASED_VISIBLE`): while solid voxels (such as `CITY_ICE` in `ICE_LOCK`) cover the lid, `_covered == true` (locked & anchored); as soon as air clears the lid (immediately true inside hollow `VAULT`/`SEA_CAVE`/`SKYLIGHT_VAULT`/`ELECTRIC_CAGE` rooms, or once `ICE_LOCK` melts/shatters), `_covered == false` so the chest opens or accepts `Magnet` pull cleanly!

- [ ] **Step 5: Prioritize player-built/fragment steel in `game/behaviours/magnet.gd`**

In `Magnet._find()`: track which `Pickup` targets already received a pull from a loose charged `VoxelFragment` (`sources`). When evaluating `_static_cells` for a `Pickup` target:
- Prefer any static cell inside `city.built.has(pos)` (player-built steel!) over ambient world steel (weight player-built score `× 100.0` or skip ambient world steel whenever a fragment or player-built steel source is within `REACH`), ensuring exterior Magnetic Heists always out-pull background architecture.

- [ ] **Step 6: Verify headless load & commit**

Run: `godot --headless --path . --quit-after 1`
Expected: clean scene load, zero script/parse/missing-node errors.
Commit:
```bash
git add game/world/toy_props.gd game/world/city_world.tscn game/world/city_world.gd game/world/landmarks.gd game/world/pickups.gd game/world/pickup.gd game/behaviours/magnet.gd
git commit -m "feat: wire ToyProps combo director, Steam Shaft boiler anchor, lock_mode chests, and Magnet priority"
```

---

### Task 6: Design Docs & Engine Versions Sync + Final Verification

**Files:**
- Modify: `docs/design-docs/flooded_city_tower_gdd.md`
- Modify: `docs/design-docs/elements-and-materials.md`
- Modify: `docs/design-docs/archipelago-and-pois.md`
- Modify: `ENGINE_VERSIONS.md`

**Interfaces:**
- Consumes: Final shipped values and behaviors from Tasks 1–5.
- Produces: Synchronized design docs & engine version record.

- [ ] **Step 1: Sync GDD, elements-and-materials, archipelago-and-pois, and `ENGINE_VERSIONS.md`**

Update:
- `flooded_city_tower_gdd.md` (§3.2–3.3, §6.2): LIFO tank (replacing random draw), `1.25 m` solid boulders / `1.50 m` dig bore / `80` base tank, compact elemental splashes, 5 readable local toy props, and 6 distinct POI challenges.
- `elements-and-materials.md` (§4.1, §7, §8): LIFO stack lifecycle, compact elemental splashes, terrain/sea Steam Geysers, 1–2 shot Wet+Frost & Glass Thermal Shock tuning.
- `archipelago-and-pois.md` (§4, §5, §6): Exact 6 POI set-pieces (`CRANE`/`SEA_CAVE`, `VAULT`/`CHASM`, `STEAM_SHAFT`/`CARGO_HOLD`, `ICE_LOCK`/`WALL_TUNNEL`, `SKYLIGHT_VAULT`/`CHASM`, `ELECTRIC_CAGE`, plus Anchor Island `SHOWCASE_BAY`) and 5 local toy prop pairings.
- `ENGINE_VERSIONS.md`: Document `CityChallengeAnchor`, `CityChestSpot::lock_mode`, `get_challenge_anchors()`, and `25_frost.cpp` `WET_GROW` update.

- [ ] **Step 2: Final build & headless verification + commit**

Run:
1. `./tools/build.sh` (verify clean C++ build, exit code 0)
2. `godot --headless --path . --quit-after 1` (verify zero GDScript or `.tscn` errors across main scene, `city_world.tscn`, `hud.tscn`, and all 5 `game/world/toys/*.tscn`)
3. `git status` (verify zero `tests/` directory or stray debug artifacts)

Commit:
```bash
git add docs/design-docs/flooded_city_tower_gdd.md docs/design-docs/elements-and-materials.md docs/design-docs/archipelago-and-pois.md ENGINE_VERSIONS.md
git commit -m "docs: sync GDD, elements, archipelago POIs, and ENGINE_VERSIONS with multiplicative challenges"
```
