# Physics-Driven Low-Poly Toys & Organic POI Sandbox Scatter

**Date:** 2026-12-30  
**Status:** Approved  
**Supersedes (POI Set-Pieces & Toy Implementation):** [2026-12-30-multiplicative-poi-challenges-design.md](2026-12-30-multiplicative-poi-challenges-design.md) (§5.3–§5.4)  
**Parent GDD:** [flooded_city_tower_gdd.md](../../design-docs/flooded_city_tower_gdd.md)  
**Related Docs:** [archipelago-and-pois.md](../../design-docs/archipelago-and-pois.md), [elements-and-materials.md](../../design-docs/elements-and-materials.md), [peak-challenges.md](../../design-docs/research/challenges/peak-challenges.md)

---

## 1. Intent & The Why

Playtesting the previous POI challenge implementation revealed two fundamental flaws:

1. **Passive self-triggering ruined discovery:** Because toys were voxelized into terrain and passively leaked oil, fire, and electric charge into the ground while spawning `2–4 m` apart, stepping within `40 m` of the Anchor Island (and nearly every other POI) caused braziers and spark boxes to detonate barrels by themselves before the player arrived—turning *"I'm a genius!"* into *"wait, what just exploded?"*
2. **Contrived procedural "puzzle boxes" were sloppy and broke immersion:** Bespoke C++ set-pieces (`ELECTRIC_CAGE`, `CARGO_HOLD`, `VAULT`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `SHOWCASE_BAY`) had glaring physical holes (e.g., `1.3 m` cage bar gaps and `1.0 m` hatch slots a `0.70 m` player walks straight through, `8 HP/s` shock that barely tickles, toys spawning halfway up a seawall instead of the tunnel entrance). Meanwhile, stamping voxel blobs over the five low-poly toy models hid their clean silhouettes inside lumpy spheres and cylinders.

**Goal:** Shift from contrived procedural escape-room puzzles to true *Breath of the Wild* / *PEAK* multiplicative sandbox design:
- Keep every POI's **clean, natural terrain architecture and goals** (high roofs and masts, buried mounds, timber/rubble pedestals, hard materials, live elemental landmarks, weather, rising flood), **enriched with a few bold, purely voxelized Natural Physical Obstacles** (like *BotW*'s giant skull camps—destructible, climbable, shelter-giving landmarks with zero pre-wired puzzle locks!).
- Rebuild all five toys as **clean, non-voxelized low-poly `RigidBody3D` physics props** that players can **push, pick up and carry (`Ctrl`), drop anywhere (even onto a raft), AND trigger or siphon with the Siphon-Sprayer**.
- **Scatter toys organically** across POIs with strict safety separation so nothing ever self-detonates, letting creative combos emerge naturally from the player's own goals and reading of the scenery.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Clean Low-Poly `RigidBody3D` Toys:** Zero voxel blobs stamped into terrain, zero passive chemistry fields leaking onto the ground at spawn. Each toy keeps its crisp imported low-poly `.glb` silhouette and authored particle cues.
- **Tactile *Zelda*-Style Carry & Push:** Every toy is a physical `RigidBody3D` you can walk-push, shove with close-blast/water/geysers/blasts, or pick up and carry by holding **`Ctrl`** (release to drop)—while still supporting full **Siphon-Sprayer** siphoning (Hardness 1, Layer-5 `SiphonArea`) and direct shot triggering.
- **Intentional, Unmistakable Reactions:** Toys only react when the player acts—via sprayer shots, carrying/pushing one toy next to another, tossing a toy into water, or triggering a chain reaction—with clear visual telegraphs (e.g., a `0.6–0.8 s` sizzle fuse before a barrel detonates).
- **Clean Natural POIs + Iconic Voxel Obstacles + Organic Scatter:** Remove the contrived C++ puzzle-box set-pieces (`ELECTRIC_CAGE`, `CARGO_HOLD` hatch, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `SEA_CAVE`, `SHOWCASE_BAY`, `CHASM`, `CityChallengeAnchor`, `CageCharge`) and instead bake **three bold, purely voxelized Natural Physical Obstacles** (like *BotW*'s skull camps—no pre-wired toy recipes!) alongside clean pedestals and well-spaced thematic toy scatter across real flat surfaces.
- **Preserve Working Systems from Previous Spec:** Keep the **LIFO `Tank`**, compact elemental splashes, `StorageBar` nozzle-tip readability, terrain/sea **Steam Geyser** triggers, `Glass` thermal-shock fix, `25_frost.cpp` Wet+Frost concrete cracking, and persistent flaming `Landmark` cores intact.

### Non-Goals
- No new toy archetypes or new 3D models in this pass (work with the existing 5 authored toy scenes and imported `.glb` assets).
- No contrived procedural puzzle rooms, locked doors, switches, or custom puzzle scripts.
- No enemies or combat.
- No running full test suites repeatedly—per updated `AGENTS.md`, write and run only focused invariant tests directly covering the new spawn-safety / toy-scatter logic once implementation is in place.

### Anti-Goals (Failure Modes to Prevent)
- **Self-detonating POIs:** Any toy exploding, igniting, or reacting on spawn without player involvement.
- **Voxelized/buried toy meshes:** Ever stamping `build_sphere`/`build_cylinder`/`build_box` over a toy's low-poly model.
- **Toys falling through unloaded terrain:** Physics props dropping into the ocean when chunk collision hasn't streamed in yet or after the player walks out of collision range.
- **Cluttered or cliff-tumbling spawns:** Spawning toys in tight piles (`< 4 m`) or on steep slopes where they immediately roll into the sea on load.
- **Breaking existing controls:** Breaking `Ctrl` underwater diving or wall-climb `Drop` / `Climb Down`, or accidentally blowing up a held toy in the player's own face.

---

## 3. Constraints

- **Engine & Physics:** Godot `4.8` (`Forward Plus`, `Jolt Physics`), `dk_voxel` GDExtension (`tools/build.sh` rebuilds C++ and compiles `addons/dk_voxel/src/selftest.cpp`).
- **Existing Physics Collision Layers:**
  - Layer `1` (bit `1`): Terrain (`VoxelWorld`), `VoxelFragment` bodies, floating chunks (`1 | 8`).
  - Layer `2` (bit `2`): `Player` (`collision_layer = 2`). Update `player.tscn` `collision_mask` from `9` (`1 | 8`) to **`13` (`1 | 4 | 8`)** so the player collides with, stands on, and pushes `ToyProp` bodies.
  - Layer `3` (bit `4`): Loose physics toys (`ToyProp` `RigidBody3D`, `collision_layer = 4`, `collision_mask = 1 | 2 | 4 | 8 = 15`). `SiphonSprayer` projectiles (`1 | 2 | 4`), `close_blast()` (`1 | 4 | 8`), `Geyser` (`1 | 4`), and `Bodies._spot()` (`1 | 2 | 4`) already query Layer `3`!
  - Layer `4` (bit `8`): `TerrainDebris` shards (`DEBRIS_LAYER = 8`) and `Pickup` solid chest body (`collision_layer = 8`, `collision_mask = 0`).
  - Layer `5` (bit `16`): `ToyProp` `SiphonArea` (`SIPHON_LAYER = 16`, `collision_mask = 0`), queried exclusively by `SiphonSprayer.siphon_once()`.
- **Cel Pipeline (`cel_effect.gd`, `leaf_seed.glsl`):** Keep `ToyProp._enforce_cel_materials()` clamping imported `StandardMaterial3D` surfaces to `roughness <= 0.80`, `metallic = 0.0`, `SPECULAR_DISABLED`—and keep authored `CollisionShape3D` nodes on the `RigidBody3D` root (never stripping root colliders; only strip stray collision nodes inside `Visual`!).
- **Streaming Boundary (`Loot.NEAR = 40.0 m`):** Live `ToyProp` bodies spawn within `40 m` once collision is ready; distant visual proxies (`proxy_mode = true`) render out to `85 m` with physics/collision/VFX disabled.
- **Targeted Testing (`AGENTS.md`):** Keep `addons/dk_voxel/src/selftest.cpp` compiling with `tools/build.sh`, and write/run only focused tests validating the scatter safety invariants (no self-triggering spawns across seeds) rather than running broad or repetitive test suites.

---

## 4. Approaches Considered

1. **Approach 1 — Pure Sandbox Scatter + Carryable Low-Poly Physics Toys:**
   - Remove all C++ set-pieces (`place_challenges()`, `CityChallengeAnchor`, `CageCharge`), rebuild all 5 toys as pure low-poly `RigidBody3D` props with `Ctrl` carry/drop + sprayer interaction + zero voxelization/passive leaking, and scatter them organically across POIs.
   - *Trade-off:* Simplest C++ layer, relying solely on standard rooftops, pedestals, and buried mounds for spatial variety.
2. **Approach 2 — Sandbox Scatter + Modular Voxel Obstacle Stamps *(Selected — evolved from Approach 1)*:**
   - Everything in Approach 1 (delete all contrived puzzle-box anchors/recipes like `ELECTRIC_CAGE`, `VAULT`, `CARGO_HOLD`, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `SEA_CAVE`, `SHOWCASE_BAY`, `CHASM`, `CityChallengeAnchor`, and `CageCharge`; rebuild all 5 toys as carryable low-poly `RigidBody3D` props with organic safe scatter), **plus** build a **POI-agnostic modular voxel obstacle stamper** in `city_terrain.cpp` with three self-rooting, headroom-validated stamps (**Timber Lookout Tower**, **Hollow Ruin Shell / "Skull Bunker"**, **Glacial Ice Monolith**) that can spawn on **any** POI archetype where they find a valid flat footing (no pre-wired toy recipes!).
   - *Trade-off:* Clean, reusable C++ stamp placement with zero POI-specific room hacks and zero GDScript anchor coupling—seeing a Hollow Shell on a Floating Island, a Lookout Tower on a Ship deck, or an Ice Monolith on an Island beach sparks different creative ideas every run.
3. **Approach 3 — Pure Sandbox Scatter + Expanded Toy Cast:**
   - Same cleanup and `RigidBody3D` system, plus adding 1–2 extra pure-physics toys (e.g., rolling boulder, float crate) immediately.
   - *Trade-off:* Requires sourcing/tuning new 3D assets and interactions before proving out the core 5 carryable toys.

**Why Approach 2:** Mirrors *BotW*'s modular camp props (a giant skull works in a valley, on a tower, or beside a river without breaking). One unified footing/skirt/headroom validator guarantees every stamp sits cleanly on any POI without floating corners or wall clipping, while zero pre-wired toy recipes keep gameplay genuinely emergent.

---

## 5. Detailed Design

### 5.1 C++ Terrain Cleanup & Modular Voxel Obstacle Stamps

**Files:** `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `addons/dk_voxel/src/terrain/terrain_resources.{h,cpp}`, `game/world/landmarks.gd`, `game/world/pickups.gd`, `game/world/pickup.gd`.

1. **Remove Contrived Challenge Anchors & Puzzle Boxes (`city_terrain.{h,cpp}`, `terrain_resources.{h,cpp}`):**
   - Delete `struct CityChallengeAnchor`, `challenge_anchors`, and the `CityTerrainGenerator::get_challenge_anchors()` GDExtension method/binding (toys are scattered organically and never depend on challenge anchors!).
   - Delete all POI-hardcoded puzzle set-pieces: `ELECTRIC_CAGE`, `CARGO_HOLD` hatch, `WALL_TUNNEL`, `SKYLIGHT_VAULT`, `SEA_CAVE`, `SHOWCASE_BAY`, `CHASM`, and the old narrow-slit `VAULT`.
   - Keep `CityChestSpot.lock_mode` (`0 = OPEN_AIR`, `1 = BURIED_MOUND`, `2 = ENCASED_VISIBLE`) solely for solid-encased chests (`ICE_MONOLITH`) so their distant proxy stays visible while `_update_covered()` keeps them locked until the surrounding ice is melted, blasted, or carved.
2. **POI-Agnostic Modular Voxel Obstacle Stamps (`city_terrain.cpp` — `place_natural_obstacles()`):**
   Instead of hardcoding one obstacle to one POI type, define **three self-contained, self-rooting modular voxel stamps** backed by one shared placement validator so any stamp can spawn cleanly on **any** non-skyline POI (Island, Ruin Cluster, Ship, Seawall, Floating Island, Spire) without floating, clipping, or breaking SDF bounds:
   - **Unified Placement Validator (`find_obstacle_spot(poi, footprint_half, height, needs_front_open)`):**
     - Deterministically scans candidate `(x, z)` surfaces on `poi` (`macro_eval` / `is_sol_w`) across dry ground (`y >= 1.5 m`).
     - **Full-footprint support:** Samples a `3×3` grid across `[-footprint_half, +footprint_half]`; every sample must find solid terrain within `±0.6 m` of center height `gy` (so it works cleanly on gently sloped islands and listed ship decks without overhanging cliffs!).
     - **Self-rooting foundation skirt:** Every stamp extrudes its base/legs `0.8 m` *downward* below `gy` into the terrain so corners NEVER float on slight slopes or decks!
     - **Full-volume headroom:** Samples the `3×3` footprint from `gy + 0.8 m` up to `gy + height + 1.0 m` and requires open air (`!is_sol_w`) so the stamp NEVER clips into an adjacent skyscraper wall, mast, or roof!
     - **Front-opening probe (`needs_front_open`):** For open-fronted stamps (`HOLLOW_SHELL`), tests 4 cardinal orientations (`0°, 90°, 180°, 270°` relative to `poi.yaw`) and picks a yaw where `2.5 m` in front of the entrance is open air.
     - **Bounds & scatter hygiene:** Clears decorative scatter inside the stamp volume, enforces `>= 14.5 m` spacing from any other obstacle chest, and expands `poi.bmin`/`poi.bmax` before `feature_ceiling` so SDF bounds and Lipschitz invariants stay valid everywhere.
   - **The Three Modular Stamps (Zero Pre-Wired Toy Recipes!):**
     1. **`LOOKOUT_TOWER` (`footprint_half = 1.25 m`, `height = 5.8 m`, `lock_mode = 0`):** Four-post `CITY_TIMBER` stilts (rooted `-0.8 m` below `gy`) + diagonal `CITY_OVERGROWTH` braces + `2.2 × 2.2 m` `CITY_TIMBER` top platform holding a visible chest. Fun on an Island beach, a Ship deck, a Ruin roof, or a Floating Island—burn the stilts, blast the base, bounce up, ride steam, or climb.
     2. **`HOLLOW_SHELL` — the *BotW* "Skull Bunker" (`footprint_half = 2.8 m`, `height = 4.4 m`, `needs_front_open = true`, `lock_mode = 0`):** Chunky hollow `CITY_CONCRETE` / `CITY_BRICK` (H3) bunker shell with a `-0.8 m` rooted foundation skirt, carved hollow room, **two large open `~1.6 × 1.6 m` roof skylights ("eye holes")**, and a **wide `CITY_GLASS` front opening** facing open air, holding a chest on its interior floor. Climb on top and drop a barrel through the eye holes, shatter the front glass, Wet+Frost crack the walls, or carry a Brazier/Cryo Tank inside for Blizzard/Heatwave shelter—completely different tactics whether it spawns on a Ruin plaza, a Seawall bastion, an Island, or a Floating Island!
     3. **`ICE_MONOLITH` (`footprint_half = 1.45 m`, `height = 2.8 m`, `lock_mode = 2` `ENCASED_VISIBLE`):** Solid `2.8 × 2.8 × 2.8 m` craggy `CITY_ICE` glacier block (rooted `-0.6 m` below `gy`) encasing a chest. Whether you find one on a Seawall, an Island beach, a Freighter deck near the boiler, or a Spire collar, you can melt it with a carried Brazier/Fire, blast it with a Barrel, thermal-shock it, or carve it with `Intake 2`.
   - **Cross-POI Weighted Rolling *(my call)*:** Each non-skyline POI deterministically rolls **`0` or `1` modular obstacle** (`~70%` chance per POI so not every landmark feels cluttered, guaranteed `1` on the Anchor Island and Seawalls). Weights give soft regional flavor while allowing **any** stamp on **any** POI where its footprint fits:
     - *Sunken Islands:* `LOOKOUT_TOWER (45%)`, `HOLLOW_SHELL (35%)`, `ICE_MONOLITH (20%)`.
     - *Ruin Clusters:* `HOLLOW_SHELL (50%)`, `LOOKOUT_TOWER (30%)`, `ICE_MONOLITH (20%)`.
     - *Smoldering Freighters:* `LOOKOUT_TOWER (40%)`, `ICE_MONOLITH (35%)`, `HOLLOW_SHELL (25%)` (auto-falls back to a smaller stamp if deck width is too tight for `HOLLOW_SHELL`!).
     - *Fractured Seawalls:* `ICE_MONOLITH (50%)`, `HOLLOW_SHELL (30%)`, `LOOKOUT_TOWER (20%)`.
     - *Floating Islands:* `HOLLOW_SHELL (40%)`, `LOOKOUT_TOWER (35%)`, `ICE_MONOLITH (25%)`.
     - *The Beacon Spire:* `ICE_MONOLITH (45%)`, `HOLLOW_SHELL (35%)`, `LOOKOUT_TOWER (20%)`.
     - *(If the rolled stamp cannot find a valid `find_obstacle_spot()` on that POI, try the next smaller stamp before cleanly skipping—never forcing a broken/clipping placement!)*
3. **Restore Pedestals & Standard Chests (`city_terrain.cpp`):**
   - In `CityTerrain::place_pedestals()`, restore `CityPOI::ISLAND` alongside `CityPOI::RUIN_CLUSTER`, `SHIP`, and `WALL`, keeping pedestals spaced away from placed modular obstacle footprints.
   - In `CityTerrain::place_chests()`, reserve placed modular obstacle chest spots first and fill each POI's full remaining quota (`2` Island/Ruin, `3` Ship/Wall/Floating Island, `4` Spire) via apex-first, pedestal, and buried-mound placement with `VISIBLE_MIN_SPACING = 14.0 m` and `4` guaranteed `Intake` relics.
4. **Clean Up GDScript Consumers (`landmarks.gd`, `pickups.gd`, `pickup.gd`):**
   - In `landmarks.gd`, simplify `Landmarks.deal()` so every Ship `boiler` places via `_stand(g, e.aabb)` directly (removing the `get_challenge_anchors()` lookup). Keep `Landmark`'s persistent foundation core + replenishing char collar + visible flames untouched!
   - Keep `pickups.gd` and `pickup.gd`'s existing `lock_mode` support cleanly so `ICE_MONOLITH` chests show distant proxies and unlock as soon as the ice around their lid is cleared.

---

### 5.2 Low-Poly Physics `ToyProp` Base (`game/world/toys/toy_prop.gd` & 5 `.tscn` Scenes)

**Root Node Change:** Change `ToyProp` from `extends Node3D` to **`extends RigidBody3D`**, and update all 5 `.tscn` root nodes accordingly. Keep each scene's `Visual` (imported low-poly `.glb`), `Vfx` (`GPUParticles3D`), and `SiphonArea` (`Area3D` on Layer `5`, bit `16`) intact, and add a fitted root `CollisionShape3D` (`CylinderShape3D` or `BoxShape3D`) directly under the `RigidBody3D` root.

#### Shared Physics, Streaming & Lifecycle Rules (`toy_prop.gd`)
- **Zero Voxelization & Zero Passive Leaking:** Remove `_stamp_world()`, `_clear_world()`, and voxel density polling. Toys never write voxels into `city.world` on spawn or idle.
- **Physics Setup (Live Mode):**
  - `collision_layer = 4` (Layer 3), `collision_mask = 15` (`1 | 2 | 4 | 8`), `continuous_cd = true` *(my call — prevents small props tunneling through thin rafts/decks)*, `contact_monitor = true`, `max_contacts_reported = 4`.
  - Default `linear_damp = 0.35`, `angular_damp = 1.2` *(my call — keeps props weighty and crisp without endless spinning)*.
  - Per-toy `@export var toy_mass := 15.0`, `@export var buoyant := false`, `@export var float_height := 0.35`, `@export var carry_offset := Vector3(0.0, -0.25, -1.65)`.
- **Proxy Mode (`proxy_mode = true`):**
  - `freeze = true`, `collision_layer = 0`, `collision_mask = 0`, `SiphonArea` disabled, `Vfx` hidden, `set_physics_process(false)`.
- **Terrain-Ready Freeze Guard *(my call)*:**
  - Just like `Pickup`, poll `city.world.is_area_ready(AABB(global_position - Vector3(0.8, 1.2, 0.8), Vector3(1.6, 2.4, 1.6)), true)` every `0.2 s` when not held and above flood level. If chunk collision underneath is not loaded yet (or unloads as the player leaves), temporarily set `freeze = true` so the toy never falls into the void; unfreeze as soon as terrain collision returns.
- **Buoyancy & Flood Interaction *(my call)*:**
  - Compute `depth := city.flood.depth_at(global_position)` each physics tick when live and not held.
  - When `depth > 0.0`:
    - If `buoyant`: apply upward spring buoyancy proportional to `clampf(depth / float_height, 0.0, 1.5)` plus strong water damping (`linear_damp` / opposing velocity drag) and gentle upright torque so floating drums and bounce pads ride calmly on the sea.
    - If non-buoyant: apply water drag so it sinks smoothly rather than plummeting; call `_on_submerged(depth, dt)` for subclass water reactions (Brazier steam geyser, Cryo Tank Sea-Ice crust, Spark Box water charge).
    - Despawn sunk non-buoyant toys once `depth > 8.0 m` (well underwater, never popping out visibly at the surface).
- **Blast Physics:**
  - On `city.world.exploded(center, radius, _res)`: if live and within `radius * Blast.REACH_SCALE`, apply an outward + upward physics impulse (`minf(mass * 14.0, 350.0) * falloff`) and notify `_on_nearby_blast(center, radius, dist)` (which `FuelDrumToy` and `CryoTankToy` override for chain detonation / frost shatter).
- **Siphon Scoops (Preserved Day-1 Access):**
  - `SiphonArea` stays on Layer `5` (`bit 16`, `collision_mask = 0`), queried by `SiphonSprayer.siphon_once()` before terrain digging—working at **Hardness 1** for all 5 toys (`16` units/scoop).
  - When `scoops_left <= 0`, calls `_deplete()`: cleanly releases player hold if held, disables collision, and frees itself (no voxel digging!).
- **Sprayer Shot Hook (`receive_shot(mat, state, hit_pos, hit_normal, vel, splash)`):**
  - Added to `SiphonSprayer._impact()`: when `col is ToyProp`, call `toy.receive_shot(...)` and apply a physical knockback impulse (`vel.normalized() * push_impulse`).
  - Solid building shots never stamp a voxel sphere *inside* the toy (splash shots trigger its chemistry directly; solid shots physically bump/push it and refund or skip building if overlapping the toy *(my call: bounce/push the toy without wasting a building block into mid-air)*).
  - Also keep `close_blast()` and `Geyser` working automatically since `ToyProp` is on Layer `3` (bit `4`)!

---

### 5.3 Player Carry (`Ctrl`) & Physical Pushing (`player.gd`, `player.tscn`, `key_prompts.gd`)

#### Physical Pushing (`player.gd`, `player.tscn`)
- Change `player.tscn` `collision_mask` from `9` (`1 | 8`) to **`13` (`1 | 4 | 8`)**.
- After `move_and_slide()` in `_walk(dt)`, inspect `get_slide_collision_count()`:
  - For any collision against a live `ToyProp` where the contact normal is mostly horizontal (`absf(col.get_normal().y) < 0.55`, so walking *onto* a `RubberBumperToy` never kicks it away!), apply a gentle horizontal push impulse (`-horiz_normal * minf(player_speed * 2.2, 18.0) * dt * toy.mass` capped per frame) at the contact point so pushing barrels and braziers feels weighty and responsive.

#### Hold / Carry (`Ctrl` — `player.gd`, `key_prompts.gd`)
- **Context-Sensitive `Ctrl` (`dive` action) *(my call)*:**
  - When `state == WALK` (not swimming, not climbing, not mantling):
    - `nearest_carryable_toy() -> ToyProp`: casts a ray from `camera.global_position` along `-camera.global_basis.z` up to `CARRY_REACH = 2.6 m` against Layer `4` (and checks occlusion against Layer `1` terrain).
    - While **holding `Ctrl`**:
      - If not carrying a toy and `nearest_carryable_toy()` returns a live, non-depleted `ToyProp`: pick it up (`held_toy = toy`, call `toy.begin_hold(self)`).
      - While `held_toy != null`: keep it carried in front of the camera!
      - On **releasing `Ctrl`**: drop it cleanly (`_release_held_toy(false)`).
    - **Auto-release guards:** Immediately drop `held_toy` if the player starts climbing (`CLIMB`), enters deep swim (`SWIM`), dies (`DEAD`), or if `held_toy` detonates/depletes/exits tree.
    - **No `Climb Down` conflict:** When aiming at a carryable toy (or currently holding one), suppress `climb.try_edge_descend()` so pressing `Ctrl` near a cliff edge grabs the toy instead of climbing down!
    - **Sprayer lock while carrying *(my call, BotW style)*:** While `held_toy != null`, `sprayer.step()` receives `siphon_held = false, spray_held = false` so your hands are occupied carrying the toy and you cannot accidentally shoot/detonate a barrel right in your own face. Release `Ctrl` to set it down, then aim and siphon/spray!
- **Spring-Follow Carry Physics *(my call)*:**
  - On `begin_hold(player)`: `freeze = false`, `add_collision_exception_with(player)`, `gravity_scale = 0.0`, higher `linear_damp = 8.0` and `angular_damp = 10.0`.
  - Each physics tick while held:
    - Target position = `camera.global_position + camera.global_basis * toy.carry_offset` (`~1.65 m` ahead, `0.25 m` below eye), clamped back by a Layer-`1` raycast from camera to target (`margin = 0.45 m`) so you cannot shove a held toy through a solid wall!
    - Drive `linear_velocity = (target - toy.global_position) * 14.0` (clamped to `18.0 m/s`), and smoothly slerp/torque its basis upright facing the player's horizontal yaw so braziers stay upright and bounce pads stay flat when set down!
    - If terrain geometry forces the toy more than `3.2 m` away from the target (e.g., snagged behind a pillar), auto-release cleanly.
  - On `end_hold(player, drop_velocity)`: restore `gravity_scale = 1.0`, default damping, `remove_collision_exception_with(player)`, and set `linear_velocity = drop_velocity` (player velocity + gentle `1.2 m/s` forward nudge so setting down feels crisp and never flies uncontrollably off a ledge).
- **HUD Prompts (`key_prompts.gd`):**
  - Register prompt `&"toy_hold"` on `&"dive"` at priority **`90`** (above `climb_down`'s `80`, below `interact`'s `100`):
    - Returns `"Release"` when `p.held_toy != null`.
    - Returns `"Hold"` when `p.can_hold_toy()`.
    - Returns `""` otherwise.

---

### 5.4 The Five Low-Poly Physics Toys (Exact Specs & Multiplicative Rules)

Every toy stays in its clean imported `.glb` form, never stamps voxel blobs, and runs lightweight proximity checks at **`2 Hz`** (only while live):

| Toy (`mass`, `max_scoops`, `buoyant`) | Direct Sprayer Triggers (`receive_shot`) | Physical / Proximity & Water Reactions | Siphon Payload (`16` units, Hardness 1) |
|---|---|---|---|
| **`BlazingBrazier`** (`18 kg`, `3` scoops, sinks) | **Water/wet shot** → instant `14 m` `Geyser.erupt()` (when `lit`; stays lit after `0.8 s` per-spot cooldown). **Fire/Hot or Charge shot** (when `lit == false` and **not** in an unsheltered Blizzard squall) → re-ignites (`lit = true`)! **Frost shot** → brief steam puff, cools briefly (`1.5 s`) then stays lit. | **Lit state (`lit := true`):** While `lit`: warms player against Cold Snap (`Exposure._fire_near()` checks live lit `BlazingBrazier` within `6.0 m`), triggers `FuelDrumToy` fuse within `1.8 m`, and stamps localized heat (`r = 0.85 m, temp = 700°C, fire_strength = 0.8, life = 0.6 s`) onto directly adjacent (`<= 1.2 m`) `Mat.ICE` / `Mat.SNOW` / `Mat.TIMBER` voxels so carrying a brazier to ice or timber melts/ignites it! **Blizzard squall weather rule:** when outside `WindCone.sheltered(...)` during a Blizzard squall, flame diminishes and goes out (`lit = false`, flame VFX/light off, warmth stops) and **cannot be re-lit until brought into shelter** (or squall ends). **Submerged in flood (`depth > 0.35 m`)** → if `lit`, erupts one `14 m` Steam Geyser, sets `lit = false`, and sinks. | `Mat.CHAR` (`temperature: 700, fire_strength: 0.95`) — 5 fiery splashes (only while `lit`; unlit brazier cannot give fire until re-lit *(my call)*). |
| **`FuelDrumToy`** (`14 kg`, `3` scoops, **buoyant**) | **Fire/Hot shot** (`temp >= 200` or `fire_strength >= 0.3`) → **`0.6 s` sizzle fuse** → explosion. **Charge shot** (`charge >= 0.3`) → **`0.25 s` spark fuse** → explosion (works in rain!). | **Floats on water** (pushable/driftable!). **Within `1.8 m` of a lit `BlazingBrazier`** OR resting on burning terrain (`burning == true`) → **`0.8 s` sizzle fuse** → explosion. **Within `1.5 m` of live `SparkBoxToy`** → **`0.25 s` spark fuse** → explosion. **Nearby blast (`<= radius * REACH_SCALE`)** → `0.15 s` chain detonation. **Weather safety:** Thunderstorm lightning and Heatwave flares **never** target or auto-ignite `FuelDrumToy`s (no off-screen weather self-detonations). **Explosion:** `city.world.explode(global_position, 4.5, 4, 700.0)` (real voxel crater cracking H1–H4 + `Blast` launch + chain triggers). During fuse: bright orange-white pulse + vigorous spark particles so cause-and-effect is 100% unmistakable! | `Mat.FUEL` (`oil: 1.0`) — 5 oil splashes / sea slicks. |
| **`RubberBumperToy`** (`16 kg`, `2` scoops, **buoyant**, wide flat box) | **Charge shot** (`charge >= 0.3`) → energizes pad for **`20.0 s`** (`ChargedSparks` emitting). | **Floats upright on water** (portable sea launch pad!). **Player stands/jumps on it** (`player.gd` checks `collider is RubberBumperToy`): uncharged = `7 m` bounce + fall cushion; **charged** = **`16 m` directional catapult** along pad's `global_basis.y` (tilt it by resting on a slope/wedge!). **Standing on it insulates** the player from shock underneath. **Auto-charges (`20.0 s`)** when within `2.2 m` of a live `SparkBoxToy` (with a visible cyan spark cue), resting on charged voxels (`charge >= 0.3`), OR near a **Thunderstorm lightning strike** *(my call — weather synergy without blowing anything up)*. | `Mat.RUBBER` (`{}`) — 1 portable `1.25 m` solid Rubber bounce boulder. |
| **`CryoTankToy`** (`15 kg`, `3` scoops, sinks → makes own ice!) | **Fire/Hot shot** → triggers localized **Frost Burst** (`r = 2.8 m`, `frost = 1.0, temp = -40°C`, `life = 2.0 s`), thermal-shocking hot glass, cracking wet concrete, or freezing wet electric circuits (costs `1` scoop). | **Cools player & shields floor:** cools player against Heatwave (`Exposure._cold_near()` checks live `CryoTankToy` within `6.0 m`) and exempts nearby floor (`r = 3.0 m`) from `Weather._heat_flare_superheat()`. **Heatwave flare weather rule *(my call)*:** while unsheltered under open sky during a Heatwave flare, its cold mist weakens and cooling pauses until brought into shade/shelter (mirroring Blizzard vs. Brazier). **Dropped into flood (`depth > 0.25 m`) *(my call)*:** calls `city.sea_ice.crust(global_position, [get_rid()])` (extending `SeaIce.crust()` / `Bodies.spawn()` to accept an optional exclusion list so the slab spawns cleanly directly underneath instead of nudging sideways!), **seats the tank on top of the new `2.5 m` Sea-Ice slab**, and **consumes `1` scoop** (depleting cleanly after its 3rd ice slab so it cannot infinitely leapfrog across the ocean for free!). **Caught in a blast** or slammed at `> 10 m/s` → shatters in a `3.2 m` Frost Burst and frees itself. | `Mat.SNOW` (`frost: 1.0, temperature: -40.0`) — 5 frost splashes. |
| **`SparkBoxToy`** (`14 kg`, `3` scoops, sinks) | **Water/wet shot** → brief crackling arc burst (`r = 2.2 m` localized `charge = 1.0` stamp into wet surfaces/metal). | **Zero passive ground current on non-steel surfaces!** **Within `2.2 m` of `RubberBumperToy`** → energizes pad (`20.0 s`). **Within `1.5 m` of `FuelDrumToy`** → triggers barrel's `0.25 s` spark fuse. **Touching `Mat.STEEL` / `Mat.RUSTED_STEEL` voxels (`<= 0.9 m`)** → stamps `charge = 1.0` (`r = 1.1 m`) into the steel (magnetizing beams/chunks on demand—and scatter strictly prevents spawning `SparkBoxToy` near Steel so this only happens when the player carries/places it onto steel!). **Submerged in flood (`depth > 0.25 m`)** → energizes a `FloodHazards` charge zone on the water around it (`2.0 s` interval while near surface). | `Mat.RUBBLE` (`charge: 1.0`) — 5 charge splashes. |

**`Exposure` & `Weather` Integration (`game/player/exposure.gd`, `game/run/weather.gd`):**
- **Blizzard × `BlazingBrazier`:** During an active Blizzard squall, `BlazingBrazier._tick_live()` checks `WindCone.sheltered(city, global_position + Vector3.UP * 0.5, weather.heading)`. When unsheltered, a short grace timer (`~2.0 s` of sputtering/diminishing flame particles) extinguishes the brazier (`lit = false`), and re-ignition is blocked until sheltered (or the squall ends). `Exposure._fire_near()` only counts `BlazingBrazier` instances with `lit == true` within `FIRE_REACH` (`6.0 m`).
- **Heatwave × `CryoTankToy`:** `Exposure._cold_near()` checks live, shaded/active `CryoTankToy` instances within `COLD_REACH` (`6.0 m`), and `Weather._near_cryo()` includes live `CryoTankToy`s (`r = 3.0 m`) so they shield the floor underneath from `160°C` flare superheating. During a Heatwave flare, unsheltered sky-exposed `CryoTankToy`s pause cooling until carried into shade *(my call)*.
- **Thunderstorm × Toys:** Lightning strikes in `weather.gd` may charge nearby `RubberBumperToy`s within strike radius *(my call)*, and **never** target or ignite `FuelDrumToy`s.

**`Player` Bounce & Insulation Integration (`game/player/player.gd`):**
- In `_walk(dt)` jump & landing checks, recognize `under.get("collider") is RubberBumperToy` as a rubber surface:
  - Jump uses `CHARGED_RUBBER_JUMP` along `pad.global_basis.y` when `pad.is_charged()`, else `RUBBER_JUMP` vertically.
  - Landing uses `RUBBER_RESTITUTION` bounce and zero fall damage.
- In `Surface.read()` / `ChemBody`, standing on `RubberBumperToy` reports `material = Mat.RUBBER` (so shock insulation works automatically).

---

### 5.5 Organic *BotW* / *PEAK* POI Toy Scatter (`game/world/toy_props.gd`)

Remove `CageCharge`, `loose_steel`, `get_challenge_anchors()`, and the old anchor-recipe switch block completely. Replace `ToyProps.deal(g)` with a deterministic, clean **organic surface scatter** across `g.get_pois()` (skipping `SKYLINE`):

#### Hard Safety & Readability Invariants (Anti-Blunder Rules)
1. **Universal Minimum Spacing:** `MIN_SPACING = 4.0 m` (horizontal) between any two toys, and `>= 2.5 m` from chest spots (so toys never sit on top of chests).
2. **Reactive Separation Guarantee:** `REACTIVE_SAFE_DIST = 10.0 m` (3D distance) between:
   - Any `fuel_drum` and any `brazier` or `spark_box`.
   - Any `fuel_drum` and any live `Landmark` (`boiler`, `embers`, `mast` — computed from `Landmarks.deal(g)`!).
   - Any `brazier` and any `Timber` pedestal top (`>= 5.0 m` from pedestals so braziers never burn a chest pedestal down by themselves!).
3. **Reactive Footing-Material Exclusion (Anti-Self-Trigger Rule):** Sample `g.get_material(probe)` at the footing surface and in a small neighborhood (`r = 1.5 m`, 8 horizontal points + ground below) before accepting a placement:
   - **`spark_box`:** Forbidden if any sampled terrain voxel within `1.5 m` is conductive metal (`Mat.STEEL`, `Mat.RUSTED_STEEL`)—prevents electrifying Freighter hulls or Spire steel decks at spawn! (If a POI like a Freighter has no non-steel footing left for a `spark_box`, fall back to a safe toy from that POI's pool like `rubber_pad` or `cryo_tank`.)
   - **`brazier`:** Forbidden if any sampled terrain voxel within `1.5 m` is flammable or meltable (`Mat.TIMBER`, `Mat.OVERGROWTH`, `Mat.FOLIAGE`, `Mat.CHAR`, `Mat.FUEL`, `Mat.ICE`, `Mat.SNOW`, `Mat.PERMAFROST`)—prevents burning Island piers/grass or melting Seawall snow/ice ledges at spawn!
   - **`fuel_drum`:** Forbidden if any sampled terrain voxel within `1.5 m` is `Mat.CHAR` or `Mat.FUEL` (or within `REACTIVE_SAFE_DIST` of any fire/charge source).
4. **Flat, Dry, Stable Footing Validation:**
   - Candidate `(x, z)` is sampled inside the POI's bounds (`poi.aabb`) from deterministic seed RNG (`hash([g.seed, poi.id])`), scanning down from `poi.aabb.end.y` to `maxf(poi.aabb.position.y, 1.2)` (or splitting between lower/mid/upper elevation bands on tall POIs so rooftops and decks get toys too!).
   - Footing `p` must satisfy:
     - `g.is_solid(p)` and `!g.is_solid(p + Vector3.UP * 1.4)` (clear headroom).
     - `p.y >= 1.2` (dry above Dawn 1 flood).
     - **Flatness check:** sample 4 cardinal neighbors at horizontal radius `0.55 m`; each neighbor's surface `y` must exist and differ from `p.y` by `<= 0.45 m` (prevents spawning `RigidBody3D` props on sharp cliffs or narrow spires where they immediately tumble into the sea!).
5. **Distant Silhouette Proxies (`~85 m`):** Keep `ToyProps`'s proxy system unchanged—each planned toy instantiates its `.tscn` scene in `proxy_mode = true` until `Loot.NEAR` (`40 m`) swaps it for the live `RigidBody3D` (or flood drowns the proxy).
6. **Focused Spawn-Safety Verification Test:** Include a targeted headless test (run once after implementation per `AGENTS.md`) that runs `ToyProps.deal(g)` across multiple seeds and asserts all spacing, `REACTIVE_SAFE_DIST`, footing-material exclusion, and flatness invariants hold with zero violations.

#### Per-POI Thematic Palettes & Budgets *(my call — inspired by BotW camp variety)*
Each POI rolls a small, readable set of toys (`2–4` per POI, zero filler spam) weighted by POI identity, with occasional wildcard rolls so two Islands or two Ruins never feel identical:

| POI Archetype | Budget | Thematic Pool & Rules |
|---|---|---|
| **Anchor Sunken Island** *(closest `ISLAND` to spawn)* | **3 toys** | Guaranteed **1 `brazier`** (lower shore facing Starter Pier), **1 `rubber_pad`** (mid terrace), **1 `fuel_drum`** (opposite flank, strictly `>= 10 m` from brazier) — clean, self-evident Day-1 sandbox with zero self-ignition! |
| **Other Sunken Islands** | **2–3 toys** | Weighted pool: `brazier (30%)`, `fuel_drum (30%)`, `rubber_pad (25%)`, `cryo_tank (8%)`, `spark_box (7%)`. |
| **Smoldering Freighters** | **3–4 toys** | Weighted pool: `fuel_drum (40%)`, `rubber_pad (30%)`, `spark_box (20%)`, `cryo_tank (10%)` (already has blazing `Boiler` landmark—barrels guaranteed `>= 10 m` from boiler and spark boxes!). |
| **Skyline Ruin Clusters** | **2–3 toys** | Split across base plaza + mid/upper roofs: `fuel_drum (25%)`, `rubber_pad (25%)`, `spark_box (20%)`, `brazier (15%)`, `cryo_tank (15%)`. |
| **Fractured Seawalls** | **2–3 toys** | Split across base landings + upper walkways/crown: `cryo_tank (30%)`, `brazier (25%)`, `fuel_drum (25%)`, `rubber_pad (20%)`. |
| **Floating Islands** | **2–3 toys** | Deck surfaces: `rubber_pad (35%)`, `spark_box (25%)`, `fuel_drum (20%)`, `cryo_tank (20%)`. |
| **The Beacon Spire** | **3–4 toys** | Collar decks & lower ledges: `rubber_pad (40%)`, `cryo_tank (30%)`, `spark_box (20%)`, `fuel_drum (10%)`. |

---

## 6. What's Left to the Builder

- **Exact `CollisionShape3D` Dimensions & Center-of-Mass Offsets per `.tscn`:** Fit each toy's root `CollisionShape3D` (`CylinderShape3D` for `BlazingBrazier`, `FuelDrumToy`, `CryoTankToy`; `BoxShape3D` for `RubberBumperToy`, `SparkBoxToy`) cleanly to its scaled `.glb` bounds, and tune `center_of_mass_mode = CENTER_OF_MASS_MODE_CUSTOM` (low CoM on `BlazingBrazier` and `RubberBumperToy`) so braziers and bounce pads land upright naturally instead of tipping sideways.
- **Carry Spring & Drop Feel Tuning:** Tune spring gain (`12–16`), velocity clamp, `carry_offset` per toy size, and player push impulse cap during hand playtesting so picking up, walking, jumping onto a raft, and setting down a toy feels effortless and jitter-free in Jolt Physics.
- **Barrel Fuse & Spark-Arc Visual Polish:** Tune the `FuelDrumToy` fuse glow/spark ramp (`0.6–0.8 s` fire fuse, `0.25 s` spark fuse) and the visual cue when a `SparkBoxToy` charges an adjacent `RubberBumperToy` (either cranked `ChargedSparks` + subtle pulse or lightweight beam/sparks).
- **Ship Deck Flatness Tolerance:** Freighters roll `15–22°`; verify the scatter flatness check (`0.45 m` across `0.55 m` radius ≈ `39°` max slope) comfortably accepts listed Ship decks while rejecting sheer cliffs, and nudge `linear_damp` / static friction (`PhysicsMaterial`) on toys so settled barrels and pads don't slowly slide off tilted ship decks on spawn!
- **Design Docs Sync:** Update `docs/design-docs/flooded_city_tower_gdd.md`, `docs/design-docs/archipelago-and-pois.md`, and `docs/design-docs/elements-and-materials.md` to reflect the carryable low-poly `RigidBody3D` toys and organic POI scatter.
