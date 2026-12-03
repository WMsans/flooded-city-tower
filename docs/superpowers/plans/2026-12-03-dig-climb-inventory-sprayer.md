# DK Bananza-Style Digging, Climbing, Unified Inventory & Sprayer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace slow hold-to-tear block hauling with a zero-mode-switching DK Bananza gameplay loop: instant voxel destruction into collectible physical pieces, BotW-style pickup into a unified 2-hand / 4-pack / 120-piece inventory, terrain-fusing Sprayer building, and fluid all-directional climbing.

**Architecture:** `CityWorld` owns a pooled `TerrainDebris` manager (`city.debris`) on physics layer `8` for physical collectible terrain shards. `Player` replaces `Backpack` with `Inventory` (`hand_slots[2]`, `pack_slots[4]`, `pouch` up to 120 pieces) and adds `DigTool` (`LMB`) and `Sprayer` (`RMB`), with `Interaction` acting as a lean direct router (`LMB` Dig, `RMB` Spray, `MMB`/`G` Grab-as-Hand-Slot & terrain chunk-rip, `E` Pick up / Interact / Glue / Bucket, `F` Detach, `Scroll` Material / Distance, `1`/`2` Hand Slots, `Tab` Inventory UI).

**Tech Stack:** Godot 4.7, GDScript, Jolt Physics, `addons/dk_voxel` (`VoxelWorld`, `VoxelFragment`, `VoxelMaterialSet`), `addons/tk_build` (`UltraHand`, `BondServer`, `VoxelBridge`, `TkDevice`), headless test runner (`tests/run.sh`).

**Spec:** [docs/superpowers/specs/2026-12-03-dig-climb-inventory-sprayer-design.md](../specs/2026-12-03-dig-climb-inventory-sprayer-design.md)

## Global Constraints

- Godot 4.7 headless tests run via `./tests/run.sh <name>`; a test passes only when output contains `^0 failed$` and no `SCRIPT ERROR`, `Parse Error`, or `^ERROR:`.
- Physics layers: Layer 1 (`1`) = voxel terrain & `RigidBody3D` parts/devices/crates; Layer 2 (`2`) = `Player` (`mask = 5`); Layer 3 (`4`) = Mutants (`mask = 1`); Layer 4 (`8`) = collectible `TerrainPiece` debris (`layer = 8`, `mask = 1 | 8`).
- `VoxelWorld.dig_sphere()` respects `VoxelMaterialDef.hardness` (foundation hardness 255 stays indestructible; `DIG_POWER := 5`).
- Climbing preserves `Surface.is_slick()` (wet/ice/sludge/glass remain unclimbable).
- Zero mode switching: no `ModeManager` / `PlayerMode` state machine; `F` to pocket is removed (grabbing pocketable items binds to active Hand Slot); `Bucket` activates via `E` (`interact`) like other items.

## Review Focus

1. **Self-entombment while spraying close-range:** Spraying terrain within `1.3 m` of the player's capsule center must not call `build_sphere()` and must refund the consumed piece back to `Inventory.pouch` (tested in Task 3).
2. **Pouch overflow at 120 pieces:** Attempting to pick up a `TerrainPiece` when `pouch_total() == 120` must leave the piece alive in the world and keep `pouch_total() == 120` (tested in Tasks 2 & 5).
3. **Slot switching while holding an unpocketable body (`TowerCore` or large slab):** Pressing `1`/`2` while holding an unpocketable body must not stow or delete it (tested in Task 5).
4. **Carving the wall under your hands while climbing:** Digging away the wall you are clinging to in `CLIMB` state must cleanly drop `Player` back to `WALK` rather than floating in midair (tested in Tasks 4 & 5).
5. **Wall-jump / drop-off re-latch loop:** Wall-jumping (`Space`) or dropping off (`Ctrl`) while next to a wall must honor the `0.2 s` re-latch cooldown before auto-latching again (tested in Task 4).

---

## File Structure

- **Create:**
  - `game/world/terrain_debris.gd` — World-owned pool of physical `TerrainPiece` shard `RigidBody3D`s (layer `8`), shard mesh/material cache, `burst()`, `spawn_piece()`.
  - `game/player/inventory.gd` — Unified `Inventory` (`hand_slots[2]`, `pack_slots[4]`, `pouch` capacity 120, material cycling, item transfer, `drop_all()`).
  - `game/player/dig_tool.gd` — Instant DK Bananza voxel carving (`dig_step()`, `dig_once()`).
  - `game/player/sprayer.gd` — Kinematic shard projectiles that fuse into `VoxelWorld` on terrain hit (`spray_step()`, `fire_once()`).
  - `game/ui/inventory_ui.gd` — Lightweight `Tab` overlay for Hand ↔ Backpack item transfer and Terrain Pouch material selection.
  - `tests/test_debris.gd` — Unit/integration tests for `TerrainDebris`.
  - `tests/test_dig_spray.gd` — Integration tests for `DigTool`, `Sprayer`, and self-entombment guard.
- **Modify:**
  - `game/world/city_world.gd`, `game/world/city_world.tscn` — Attach `TerrainDebris` as `city.debris`.
  - `game/world/loot.gd` — Remove `&"backpack"` spawn from `Loot.deal()`.
  - `game/physics/support.gd` — Allow `Support.anchored_footing()` on any `VoxelWorld` terrain.
  - `game/player/player.gd`, `game/player/player.tscn` — Replace `Backpack` with `Inventory`, add `DigTool` & `Sprayer`, upgrade climbing to DK Bananza style.
  - `game/player/interaction.gd` — Rewrite to zero-mode-switching DK Bananza input router + BotW pickup + grab-as-hand-slot + `Bucket` via `E`.
  - `game/ui/hud.gd`, `game/ui/hud.tscn`, `game/ui/reticle_prompts.gd` — 2 Hand Slots + Terrain Pouch HUD badge, `InventoryUI` overlay, `MMB` mouse glyph.
  - `project.godot` — Add `grab_rip` (`MMB` + `G`), `detach` (`F`), `inventory_toggle` (`Tab`); remove `pocket_detach`, `slot_3`, `slot_4`, `slot_5`.
  - `tests/test_items.gd`, `tests/test_support.gd`, `tests/test_player.gd`, `tests/test_interaction.gd`, `tests/test_hud.gd` — Update for new interfaces and add new coverage.
- **Remove:**
  - `game/player/backpack.gd` — Replaced by `game/player/inventory.gd`.

---

### Task 1: World `TerrainDebris` Pool & `TerrainPiece` Spawning

**Files:**
- Create: `game/world/terrain_debris.gd`
- Modify: `game/world/city_world.gd:11-34`, `game/world/city_world.tscn`
- Test: `tests/test_debris.gd`

**Interfaces:**
- Consumes: `CityWorld.world: VoxelWorld` (`material_set: VoxelMaterialSet`).
- Produces:
  - `CityWorld.debris: TerrainDebris` (`@onready var debris: TerrainDebris = $Debris`).
  - `TerrainDebris.DEBRIS_LAYER := 8`, `MAX_PIECES := 240`, `DESPAWN_SECONDS := 45.0`.
  - `TerrainDebris.burst(result: Dictionary, at: Vector3, force: float, radius: float) -> Array[RigidBody3D]`
  - `TerrainDebris.spawn_piece(at: Vector3, material_id: int, vel := Vector3.ZERO) -> RigidBody3D`
  - `TerrainDebris.shard_mesh(index: int) -> Mesh`
  - `TerrainDebris.shard_material(material_id: int) -> Material`
  - `TerrainDebris.piece_count() -> int`
  - Spawned `RigidBody3D` pieces have `collision_layer = 8`, `collision_mask = 1 | 8`, `set_meta(&"terrain_piece", true)`, `set_meta(&"material_id", material_id)`, `set_meta(&"piece_value", 1)`.

- [ ] **Step 1: Write the failing test in `tests/test_debris.gd`**

```gdscript
# tests/run.sh debris
extends TestLib

func _run() -> void:
	var c := await city()
	check(c.debris != null, "CityWorld has debris manager")
	if c.debris == null:
		return
	var piece := c.debris.spawn_piece(Vector3(0, 4, 0), Mat.CONCRETE, Vector3.UP)
	check(piece != null and piece.collision_layer == 8 and piece.collision_mask == 9, "piece on layer 8, mask 1|8")
	check(piece.get_meta(&"terrain_piece", false) and piece.get_meta(&"material_id", -1) == Mat.CONCRETE, "piece carries material meta")
	check(c.debris.shard_mesh(0) != null and c.debris.shard_material(Mat.CONCRETE) != null, "exposes shard mesh and material")

	var spawned := c.debris.burst({"removed": {Mat.TIMBER: 2.0, Mat.CONCRETE: 0.5}}, Vector3(0, 4, 0), 3.0, 1.2)
	check(spawned.size() >= 2 and spawned.size() <= 16, "burst converts removed volume to pieces (%d)" % spawned.size())

	for i in TerrainDebris.MAX_PIECES + 15:
		c.debris.spawn_piece(Vector3(0, 5, 0), Mat.ROCK)
	await step(2)
	check(c.debris.piece_count() <= TerrainDebris.MAX_PIECES, "enforces MAX_PIECES cap (%d)" % c.debris.piece_count())
```

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh debris`
Expected: FAIL (`debris` property / `TerrainDebris` class not found).

- [ ] **Step 3: Implement `TerrainDebris` in `game/world/terrain_debris.gd` and wire into `CityWorld`**

- Create `class_name TerrainDebris extends Node3D` with `@export var world: VoxelWorld`.
- In `_ready()`, build 4 deterministic irregular low-poly rock shard `ArrayMesh`es (icosphere/octahedron vertices perturbed by deterministic RNG, radius ~0.22–0.32 m) and matching convex `Shape3D`s (`mesh.create_convex_shape()`).
- Implement `shard_material(material_id: int) -> Material` caching one `StandardMaterial3D` per material id from `world.material_set` (following `inner_material` if `>= 0`, `uv1_triplanar = true`, `uv1_scale = Vector3.ONE * d.pattern_scale`, `albedo_texture`, `normal_texture`, `roughness`, `metallic`).
- Implement `spawn_piece(at, material_id, vel)` enforcing `MAX_PIECES := 240` (freeing oldest valid entry when full), setting `collision_layer = 8`, `collision_mask = 1 | 8`, `mass = 4.0`, metas `&"terrain_piece"`, `&"material_id"`, `&"piece_value"`, and a `Timer` (`wait_time = DESPAWN_SECONDS := 45.0`) that frees the piece.
- Implement `burst(result, at, force, radius)` iterating `result.get("removed", {})`, spawning `clampi(int(round(vol * 2.0)), 1, 8)` pieces per material around `at` with outward/upward velocity and random angular spin.
- Add `[node name="Debris" type="Node3D" parent="."]` with `TerrainDebris` script (`world = NodePath("../World")`) to `game/world/city_world.tscn` and `@onready var debris: TerrainDebris = $Debris` to `game/world/city_world.gd`.

- [ ] **Step 4: Run test to verify it passes**

Run: `./tests/run.sh debris`
Expected: PASS (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add game/world/terrain_debris.gd game/world/city_world.gd game/world/city_world.tscn tests/test_debris.gd
git commit -m "feat: add world TerrainDebris pool for collectible voxel pieces"
```

---

### Task 2: Unified `Inventory` System (2 Hand Slots + 4 Backpack Slots + 120-Piece Pouch)

**Files:**
- Create: `game/player/inventory.gd`
- Remove: `game/player/backpack.gd` (and `.uid`)
- Modify: `game/player/player.gd:53,139-140`, `game/player/player.tscn`, `game/world/loot.gd:50-51,92-95`
- Test: `tests/test_items.gd`

**Interfaces:**
- Consumes: `CityWorld.debris.spawn_piece()`, `CityWorld.bridge`, `CityWorld.bonds`, `DeviceTable`, `Bucket`.
- Produces:
  - `Player.inventory: Inventory` (`@onready var inventory: Inventory = $Inventory`).
  - `Inventory` signals: `changed`.
  - `Inventory` constants: `HAND_SIZE := 2`, `PACK_SIZE := 4`, `POUCH_CAPACITY := 120`, `SMALL := 1.25`, `REACH := 3.5`.
  - `Inventory` state: `hand_slots: Array` (size 2), `pack_slots: Array` (size 4), `active_hand: int = 0`, `pouch: Dictionary = {}`, `selected_material: int = -1`.
  - `Inventory` methods:
    - `static func pocketable(city: CityWorld, n: Node) -> bool`
    - `func pouch_total() -> int`
    - `func add_piece(material_id: int, amount := 1) -> int` (caps at `POUCH_CAPACITY`, sets `selected_material` if `< 0`, returns actually added count)
    - `func consume_piece(material_id := -1) -> int` (consumes 1 of `material_id` or `selected_material`; returns consumed material id or `-1` if empty; auto-advances `selected_material` when count hits 0)
    - `func cycle_material(delta: int) -> int`
    - `func select_material(material_id: int) -> void`
    - `func stow_item(item: Node3D, section := &"hand", idx := -1) -> bool` (removes pocketable item from tree or untracks fragment into `{"fragment": f}` and stores in target slot or first free slot in `section`)
    - `func take_slot(section: StringName, idx: int, at: Variant = null) -> Node3D` (spawns stored item back into `city.parts` at `at` or in front of player and clears slot)
    - `func move_item(from_section: StringName, from_idx: int, to_section: StringName, to_idx: int) -> bool` (swaps/moves between `&"hand"` and `&"pack"`)
    - `func select_hand(idx: int) -> void`
    - `func drop_all(at: Vector3) -> Array[Node3D]` (drops all `hand_slots` and `pack_slots`, and bursts up to 24 physical pieces from `pouch` via `city.debris.spawn_piece`, clearing `pouch`)

- [ ] **Step 1: Update `tests/test_items.gd` with failing tests for `Inventory` and `Loot`**

Replace the old `backpack` section in `tests/test_items.gd` with checks for:
- `p.inventory != null`, `hand_slots.size() == 2`, `pack_slots.size() == 4`, `POUCH_CAPACITY == 120`.
- `Inventory.pocketable(c, small) == true` and `Inventory.pocketable(c, big) == false`.
- `stow_item(fan, &"hand", 0)` removes `fan` from tree; `move_item(&"hand", 0, &"pack", 2)` moves it to `pack_slots[2]`; `take_slot(&"pack", 2)` returns `fan` with preserved `wear`.
- `add_piece(Mat.CONCRETE, 100) == 100`, `add_piece(Mat.TIMBER, 30) == 20` (capped at 120 — Review Focus #2), `pouch_total() == 120`, `add_piece(Mat.ROCK, 1) == 0`.
- `selected_material == Mat.CONCRETE`; `cycle_material(1) == Mat.TIMBER`; `consume_piece()` decrements `Mat.TIMBER` and auto-advances when depleted.
- `drop_all(pos)` drops hand/pack items, empties `pouch` (`pouch_total() == 0`), and spawns pieces in `c.debris`.
- `Loot.deal(c.generator)` contains zero entries with `what == &"backpack"`.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh items`
Expected: FAIL (`Inventory` class / `p.inventory` not found).

- [ ] **Step 3: Implement `Inventory` in `game/player/inventory.gd`, update `Player` & `Loot`, remove `backpack.gd`**

- Implement `game/player/inventory.gd` with the exact interface above. Preserve `interact()` helper for opening crates and toggling devices on aimed bodies (no `backpack_item` branch).
- Update `game/player/player.tscn` (replace `Backpack` node with `Inventory` node pointing to `res://game/player/inventory.gd`).
- Update `game/player/player.gd` (`@onready var inventory: Inventory = $Inventory`, call `inventory.drop_all(...)` in `_go_down()`).
- Remove `&"backpack"` entries from `Loot.deal()` and `_spawn()` in `game/world/loot.gd`.
- Delete `game/player/backpack.gd` and `game/player/backpack.gd.uid`.
- Temporarily update any direct `player.backpack` references in `interaction.gd` / `hud.gd` only if needed for script parsing during `test_items.gd` (or keep `test_items` isolated).

- [ ] **Step 4: Run test to verify it passes**

Run: `./tests/run.sh items`
Expected: PASS (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add -A game/player/inventory.gd game/player/backpack.gd game/player/backpack.gd.uid game/player/player.gd game/player/player.tscn game/world/loot.gd tests/test_items.gd
git commit -m "feat: replace Backpack with unified Inventory (2 hands, 4 pack, 120 pouch)"
```

---

### Task 3: `DigTool`, `Sprayer`, and `Support.anchored_footing()`

**Files:**
- Create: `game/player/dig_tool.gd`
- Create: `game/player/sprayer.gd`
- Modify: `game/player/player.gd:51-55`, `game/player/player.tscn`, `game/physics/support.gd:67-74`
- Test: `tests/test_dig_spray.gd`, `tests/test_support.gd`

**Interfaces:**
- Consumes: `CityWorld.world` (`raycast`, `dig_sphere`, `build_sphere`), `CityWorld.debris` (`burst`, `shard_mesh`, `shard_material`), `CityWorld.bridge.fragment_of()`, `Player.inventory` (`consume_piece`, `add_piece`, `selected_material`).
- Produces:
  - `Player.dig_tool: DigTool` (`@onready var dig_tool: DigTool = $DigTool`).
  - `DigTool.COOLDOWN := 0.07`, `REACH := 6.0`, `BRUSH := 1.2`, `DIG_POWER := 5`.
  - `DigTool.dig_once() -> bool` and `DigTool.step(dt: float, holding: bool) -> bool`.
  - `Player.sprayer: Sprayer` (`@onready var sprayer: Sprayer = $Sprayer`).
  - `Sprayer.COOLDOWN := 0.08`, `SPEED := 26.0`, `GRAVITY := 14.0`, `SPRAY_RADIUS := 0.75`, `SELF_GUARD := 1.3`, `MAX_LIFE := 2.5`.
  - `Sprayer.fire_once() -> bool` and `Sprayer.step(dt: float, holding: bool) -> bool`.
  - `Support.anchored_footing(player: Player, city: CityWorld) -> bool` returns `true` for any non-`RigidBody3D` (`VoxelWorld`) floor contact as well as anchored `RigidBody3D` builds.

- [ ] **Step 1: Write failing tests in `tests/test_dig_spray.gd` and update `tests/test_support.gd`**

In `tests/test_dig_spray.gd`:
- Build a timber block at `Vector3(0, 3.0, -1.0)` (`half = Vector3(1.5, 1.5, 1.5)`), place player at `Vector3(0, 2.1, 2.5)` looking at it.
- Call `p.dig_tool.dig_once()`: assert returns `true`, `c.debris.piece_count() > 0`, and voxel density at the hit center decreased.
- Aim at foundation (`Mat.FOUNDATION`, hardness 255): assert `dig_once()` spawns 0 pieces and does not remove foundation.
- Add 5 `Mat.CONCRETE` pieces to `p.inventory`, aim at a distant terrain wall (`~4 m` away), call `p.sprayer.fire_once()`, wait `0.6 s`, settle world: assert `p.inventory.pouch_total() == 4` and `c.world.raycast(...)` hits `Mat.CONCRETE` where the projectile landed.
- **Review Focus #1 (self-entombment guard):** Aim straight down at player's own feet (`distance < 1.3 m`), record `before := p.inventory.pouch_total()`, call `p.sprayer.fire_once()`, wait `0.3 s`: assert `p.inventory.pouch_total() == before` (piece refunded, player not entombed).

In `tests/test_support.gd`:
- Build a concrete voxel column at `Vector3(0, 6.0, 0)` (well above `foundation_aabb()`), place player on top of it: assert `Support.anchored_footing(p, c) == true`.

- [ ] **Step 2: Run tests to verify they fail**

Run: `./tests/run.sh dig_spray support`
Expected: FAIL (`DigTool`/`Sprayer` missing, `anchored_footing` returns `false` above foundation).

- [ ] **Step 3: Implement `DigTool`, `Sprayer`, wire onto `Player`, and update `Support.anchored_footing()`**

- `game/player/dig_tool.gd`: `dig_once()` raycasts both `city.world.raycast(from, dir, REACH)` and physics space (mask 1) for a nearer `RigidBody3D` `VoxelFragment`. Calls `dig_sphere(p - n * BRUSH * 0.3, BRUSH, DIG_POWER)`, and if `result.get("volume", 0.0) > 0.0`, calls `city.debris.burst(result, p, 3.5, BRUSH)` and returns `true`.
- `game/player/sprayer.gd`: `fire_once()` calls `var mat := player.inventory.consume_piece()`. If `mat < 0`, returns `false`. Spawns a lightweight kinematic entry (`{node: MeshInstance3D, pos: Vector3, vel: Vector3, mat: int, life: float}`) in `_projectiles` using `city.debris.shard_mesh` and `city.debris.shard_material(mat)`. In `_physics_process(dt)`, steps each projectile with gravity `GRAVITY`, swept-raycasts (`collision_mask = 1`) from `pos` to `next_pos`. On hit: if `not (hit.collider is RigidBody3D)` and `hit.position.distance_to(player.global_position + Vector3.UP * 0.9) > SELF_GUARD`, calls `city.world.build_sphere(hit.position + hit.normal * 0.25, SPRAY_RADIUS, proj.mat)`; if blocked by `SELF_GUARD`, calls `player.inventory.add_piece(proj.mat, 1)`; removes projectile. On `RigidBody3D`, water (`city.flood.depth_at(pos) > 0.0`), or `life >= MAX_LIFE`, frees projectile.
- Add `DigTool` and `Sprayer` child nodes to `game/player/player.tscn` and `@onready` refs in `game/player/player.gd`.
- In `game/physics/support.gd`, change line 73 of `anchored_footing()` from `return city.foundation_aabb().grow(1.0).has_point(at.position)` to `return true` (any non-`RigidBody3D` static voxel terrain contact).

- [ ] **Step 4: Run tests to verify they pass**

Run: `./tests/run.sh dig_spray support`
Expected: PASS (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add game/player/dig_tool.gd game/player/sprayer.gd game/player/player.gd game/player/player.tscn game/physics/support.gd tests/test_dig_spray.gd tests/test_support.gd
git commit -m "feat: add DigTool, Sprayer, and allow Core footing on any voxel terrain"
```

---

### Task 4: DK Bananza-Style Climbing (`Player`)

**Files:**
- Modify: `game/player/player.gd:11-46,182-328`
- Test: `tests/test_player.gd`

**Interfaces:**
- Consumes: `Surface.read()`, `Surface.is_slick()`, `Player.intent` (`move`, `jump`, `sprint`, `dive`).
- Produces:
  - `Player.CLIMB_SPEED := 5.5`, `CLIMB_SPRINT_SPEED := 7.5`, `CLIMB_NORMAL_MAX_Y := 0.75`, `WALL_JUMP_UP := 8.5`, `WALL_JUMP_OUT := 6.0`, `RELATCH_COOLDOWN := 0.2`.
  - Auto-latch on pushing forward (`intent.move.y < -0.5`) into a climbable wall (no `jump` required), respecting `_relatch_cd <= 0.0`.
  - All-directional climbing (`W/S` along wall tangent-up, `A/D` along wall right), auto-mantle at top edge, transition to `WALK` when climbing down onto floor, wall-jump on fresh `jump` press (`not _jump_was`), drop-off on `dive` (`Ctrl`), release `hand` on climb start, and clean drop to `WALK` if wall disappears (e.g. dug out underneath).

- [ ] **Step 1: Update `tests/test_player.gd` with failing tests for DK Bananza climbing**

Update/add in `tests/test_player.gd`:
- Walking forward (`intent = {"move": Vector2(0, -1), "jump": false}`) into a 6 m concrete wall auto-latches (`p.state == Player.CLIMB`) and climbs `>= 4.0 m` in `1.0 s` (fast DK Bananza speed).
- While climbing, pressing back (`move = Vector2(0, 1)`) climbs downward and transitions back to `WALK` when reaching the floor.
- **Review Focus #5 (wall-jump + cooldown):** Pressing fresh `jump = true` while climbing launches away from wall (`state == WALK`, `velocity.y > 5.0`) and does not immediately re-latch for `0.2 s` even if `move.y == -1`.
- Pressing `dive = true` while climbing lets go (`state == WALK`) and respects `0.2 s` cooldown.
- **Review Focus #4 (wall dug out while climbing):** While in `CLIMB`, digging away the wall at `_wall_point` causes `p.state` to return to `WALK` within `0.3 s`.
- Keep existing assertions: glass and wet timber remain unclimbable (`Surface.is_slick`), climbing still releases a held `HandStub`, and moving-wall `_carry` still works.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh player`
Expected: FAIL (walking into wall without jump does not auto-latch; climb speed too slow; no climb-down or wall-jump).

- [ ] **Step 3: Implement DK Bananza climbing in `game/player/player.gd`**

- Track `_relatch_cd := 0.0` and `_jump_was := false` in `_physics_process(dt)`.
- In `_walk()` and `_swim()`: if `pushing and _relatch_cd <= 0.0`: try `_try_mantle(MANTLE)` (when jumping or low ledge) or `_try_climb()`.
- In `_try_climb()`: accept `absf(wall.normal.y) <= CLIMB_NORMAL_MAX_Y`, reject `Surface.is_slick`, release `hand` if holding, set `state = CLIMB`.
- In `_climb(dt)`:
  - If `intent.get("dive", false)`: set `_relatch_cd = RELATCH_COOLDOWN`, `state = WALK`, return.
  - If `intent.get("jump", false) and not _jump_was`: `velocity = Vector3.UP * WALL_JUMP_UP + _wall_normal * WALL_JUMP_OUT`, `_relatch_cd = RELATCH_COOLDOWN`, `state = WALK`, return.
  - Probe wall along `-_wall_normal` at chest height (and fallback probe slightly lower/higher for irregular craters). If empty: if pushing up (`m.y < -0.2`) try `_try_mantle(CHEST + MANTLE)`; otherwise `state = WALK` (clean drop when wall is dug away).
  - Check `Surface.is_slick(...)` → slip to `WALK`.
  - Compute tangent-up `var wall_up := (Vector3.UP - _wall_normal * Vector3.UP.dot(_wall_normal)).normalized()` and `var right := global_basis.x`.
  - `var speed := CLIMB_SPRINT_SPEED if intent.get("sprint", false) else CLIMB_SPEED`.
  - `velocity = wall_up * (-m.y) * speed + right * m.x * speed - _wall_normal * 1.5 + _carry(wall)`.
  - `move_and_slide()`; if `m.y > 0.2 and is_on_floor()`: `state = WALK`.

- [ ] **Step 4: Run test to verify it passes**

Run: `./tests/run.sh player`
Expected: PASS (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add game/player/player.gd tests/test_player.gd
git commit -m "feat: upgrade Player climbing to auto-latching DK Bananza style"
```

---

### Task 5: Cohesive DK Bananza Input Map & `Interaction` Router

**Files:**
- Modify: `project.godot:60-130`, `game/player/interaction.gd`
- Test: `tests/test_interaction.gd`

**Interfaces:**
- Consumes: `Player.dig_tool`, `Player.sprayer`, `Player.tear_tool`, `Player.inventory`, `Player.hand` (`GameHand`), `CityWorld.debris` (layer `8`).
- Produces:
  - Input actions in `project.godot`: `primary` (`LMB`), `secondary` (`RMB`), `grab_rip` (`MMB` + `G`), `interact` (`E`), `detach` (`F`), `drop_slot` (`Q`), `rotate_hold` (`R`), `inventory_toggle` (`Tab`), `scroll_up`, `scroll_down`, `slot_1` (`1`), `slot_2` (`2`). Removed: `pocket_detach`, `slot_3`, `slot_4`, `slot_5`.
  - `Interaction.inventory_open: bool` + signal `inventory_toggled(open: bool)`.
  - `Interaction.handle_action(action: StringName, pressed := true) -> bool` implementing the exact input map in Spec Section 5:
    - Free hands: `primary` → `DigTool`, `secondary` → `Sprayer`, `grab_rip` → Grab aimed `RigidBody3D` (or hold on terrain → `TearTool` chunk-rip straight into `GameHand`, blocked when `player.state == Player.CLIMB`), `interact` (tap/hold `0.08 s`) → BotW pickup of `TerrainPiece` (layer `8`, `3.5 m` cone) or crate/device interact, `scroll_up/down` → `inventory.cycle_material()`, `slot_1/2` → switch active hand slot, `drop_slot` → drop active hand slot, `inventory_toggle` → toggle `inventory_open`.
    - Holding a part (`hand.is_holding()`): `primary` / `grab_rip` / `drop_slot` → release (clears active hand slot if bound), `secondary` → throw (clears active hand slot), `interact` → if holding `Bucket`, fill/splash it; else `hand.bond()` (clears active hand slot on bond/anchor), `detach` (`F`) → `hand.unbond()`, `rotate_hold` + `WASD` → rotate, `scroll_up/down` → push/pull distance, `slot_1/2` → if held item is pocketable, stow into its hand slot & switch to target slot (pulling target slot's stowed item into `GameHand`); if unpocketable (e.g. `TowerCore`), refuse slot-stow (keep holding).
  - `Interaction.prompts() -> Array[Dictionary]` (max 2 pills): `[E] Pick up <Material>` for debris, `[MMB] Grab` for parts, `[E] Fill` / `[E] Splash` when holding `Bucket`, `[E] Glue` / `[E] Anchor`, `[F] Detach`, `[R] Rotate`.

- [ ] **Step 1: Update `tests/test_interaction.gd` with failing tests for the DK Bananza input map**

Test all of:
- InputMap has `primary`, `secondary`, `grab_rip`, `interact`, `detach`, `drop_slot`, `rotate_hold`, `inventory_toggle`, `scroll_up`, `scroll_down`, `slot_1`, `slot_2` and does NOT have `pocket_detach`, `slot_3`, `slot_4`, `slot_5`.
- Free hands: `primary` digs terrain (spawns debris, `tear_progress == 0.0`); `secondary` sprays from pouch; `scroll_up/down` cycles pouch material.
- BotW pickup: `interact` picks up aimed `TerrainPiece` into `inventory.pouch` and frees piece; when pouch is at 120, `interact` leaves piece alive in world (**Review Focus #2**).
- `grab_rip` on loose device grabs into `GameHand` AND binds to `hand_slots[active_hand]`; pressing `slot_2` stows it in `hand_slots[0]` and frees `GameHand`; pressing `slot_1` brings it back into `GameHand`; pressing `primary` releases it and clears `hand_slots[0]`.
- `grab_rip` held on near terrain ramps `tear_progress` and rips a slab straight into `GameHand`.
- **Review Focus #3:** Holding an unpocketable `TowerCore` (or `> 1.25 m³` slab) and pressing `slot_2` keeps holding it and does NOT stow or delete it.
- Bucket via `E`: grabbing a `Bucket` and pressing `interact` near water fills it; pressing `interact` while full splashes and empties it.
- Climbing integration (**Review Focus #4**): while `player.state == Player.CLIMB`, `primary` dig, `secondary` spray, and `interact` pickup work, while `grab_rip` is blocked; digging the climbed wall drops player to `WALK`.
- `detach` (`F`) unbonds a bonded held part; `inventory_toggle` toggles `inter.inventory_open`.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh interaction`
Expected: FAIL (old input actions and old `Interaction` behavior).

- [ ] **Step 3: Update `project.godot` input map and rewrite `game/player/interaction.gd`**

- Edit `project.godot` `[input]` section for `grab_rip` (`MOUSE_BUTTON_MIDDLE` + `KEY_G`), `detach` (`KEY_F`), `inventory_toggle` (`KEY_TAB`), removing `pocket_detach`, `slot_3`, `slot_4`, `slot_5`.
- Rewrite `game/player/interaction.gd` cleanly using `Player.dig_tool`, `Player.sprayer`, `Player.tear_tool`, `Player.inventory`, and `GameHand`.
- Track `_held_hand_slot: int = -1` (when a pocketable item is grabbed into `GameHand`, link it to `inventory.active_hand`; clear on release/throw/bond/drop/let_go; stow via `inventory.stow_item(held, &"hand", _held_hand_slot)` on `slot_1`/`slot_2` switch).
- Implement BotW pickup helper `_aimed_debris() -> RigidBody3D`: raycast layer `8` within `3.5 m`, with a small sphere/cone fallback (`0.45 m` radius along aim ray) so scooping pieces on uneven craters feels snappy; holding `interact` repeats every `0.08 s`.
- When `inventory_open == true`, block world input (`primary`/`secondary`/`grab_rip`) and set `Input.mouse_mode = Input.MOUSE_MODE_VISIBLE` (for local player); closing restores `Input.MOUSE_MODE_CAPTURED`.

- [ ] **Step 4: Run test to verify it passes**

Run: `./tests/run.sh interaction`
Expected: PASS (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add project.godot game/player/interaction.gd tests/test_interaction.gd
git commit -m "feat: implement cohesive DK Bananza input map and Interaction router"
```

---

### Task 6: HUD Updates & Lightweight `InventoryUI` Overlay

**Files:**
- Create: `game/ui/inventory_ui.gd`
- Modify: `game/ui/hud.gd`, `game/ui/hud.tscn`, `game/ui/reticle_prompts.gd`
- Test: `tests/test_hud.gd`

**Interfaces:**
- Consumes: `Player.inventory` (`changed`, `hand_slots`, `pack_slots`, `active_hand`, `pouch`, `pouch_total()`, `selected_material`, `move_item()`, `select_material()`), `Player.interaction` (`prompts()`, `tear_progress`, `inventory_open`, `inventory_toggled`).
- Produces:
  - `HUD` bottom bar: 2 Hand Slot labels + Terrain Pouch badge (`<Material> ×N (Total/120)`).
  - `InventoryUI` (`$InventoryUI` on `HUD`): `refresh()`, `click_slot(section: StringName, idx: int)` (selects then swaps via `inventory.move_item()`), `quick_move(section: StringName, idx: int)` (moves Hand ↔ first free Backpack slot), `click_material(mat_id: int)` (calls `inventory.select_material(mat_id)`).
  - `ReticlePrompts`: mouse glyph supports `&"LMB"`, `&"RMB"`, and `&"MMB"`.

- [ ] **Step 1: Update `tests/test_hud.gd` with failing tests for Hand Slots, Pouch badge, `InventoryUI`, and `MMB` prompt**

Add checks in `tests/test_hud.gd`:
- `hud.get_node_or_null(^"InventoryUI") != null` and hidden by default.
- Adding 12 `Mat.CONCRETE` pieces updates the pouch badge text to include `12/120`.
- Toggling `p.interaction.handle_action(&"inventory_toggle", true)` shows `InventoryUI`; toggling again hides it.
- Stowing a `fan` in `hand_slots[0]` and calling `inv_ui.quick_move(&"hand", 0)` moves it to `pack_slots[0]`; `inv_ui.click_material(Mat.TIMBER)` updates `p.inventory.selected_material`.
- `prompts.set_prompts([{"key": "MMB", "label": "Grab", "accent": &""}], false)` renders the mouse glyph with `button == &"MMB"`.

- [ ] **Step 2: Run test to verify it fails**

Run: `./tests/run.sh hud`
Expected: FAIL (`InventoryUI` missing, `player.backpack` missing, `MMB` glyph unhandled).

- [ ] **Step 3: Implement `InventoryUI`, update `HUD` & `ReticlePrompts`**

- Update `game/ui/reticle_prompts.gd` so `"MMB"` uses the mouse glyph (highlighting the middle wheel) alongside `"LMB"` and `"RMB"`.
- Create `game/ui/inventory_ui.gd` (`class_name InventoryUI extends PanelContainer`): builds 2 Hand Slot buttons, 4 Backpack Slot buttons, and a dynamic Pouch material chip row. Left-click selects/swaps slots via `inventory.move_item()`; right-click calls `quick_move()`; clicking a pouch chip calls `inventory.select_material()`.
- Update `game/ui/hud.tscn` to add `$InventoryUI` (centered overlay, hidden by default) and `$PouchLabel` next to `$Slots`.
- Update `game/ui/hud.gd` to bind to `player.inventory.changed` and `player.interaction.inventory_toggled`, rendering the 2 Hand Slots + active material & `total/120` pouch count.

- [ ] **Step 4: Run test to verify it passes**

Run: `./tests/run.sh hud`
Expected: PASS (`0 failed`).

- [ ] **Step 5: Commit**

```bash
git add game/ui/inventory_ui.gd game/ui/hud.gd game/ui/hud.tscn game/ui/reticle_prompts.gd tests/test_hud.gd
git commit -m "feat: add InventoryUI overlay, pouch HUD badge, and MMB prompt glyph"
```

---

### Task 7: Full Test Suite Verification & Stale Reference Cleanup

**Files:**
- Modify: any remaining files in `game/` or `tests/` referencing `player.backpack`, `Backpack`, or `pocket_detach` (e.g. `tests/test_hand.gd`, `tests/test_down.gd`, `tests/test_run.gd`, `game/debug/creative.gd`).

**Interfaces:**
- Consumes: all systems from Tasks 1–6.
- Produces: green full test suite (`./tests/run.sh`).

- [ ] **Step 1: Search for stale references across `game/` and `tests/`**

Run: `grep -rn "backpack\|pocket_detach\|slot_3\|slot_4\|slot_5" game/ tests/`
Expected: list of any remaining legacy callers to migrate.

- [ ] **Step 2: Update any remaining legacy callers/tests**

Migrate remaining references from `backpack` → `inventory` and `pocket_detach` → `detach`, and verify `test_hand.gd` expectations match the new `Support.anchored_footing()` rule (any `VoxelWorld` terrain is anchored footing).

- [ ] **Step 3: Run the full headless test suite**

Run: `./tests/run.sh`
Expected: Every test prints `0 failed` and script exits `0`.

- [ ] **Step 4: Commit**

```bash
git add -A game/ tests/
git commit -m "chore: migrate remaining tests and callers to unified Inventory and DK input map"
```
