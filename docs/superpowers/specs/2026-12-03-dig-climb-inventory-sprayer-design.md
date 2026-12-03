# Design: DK-Style Digging, Climbing, Unified Inventory & Sprayer Building

**Date:** 2026-12-03  
**Status:** Draft (Pending Approval)  
**Scope:** Project — 4 interconnected gameplay systems (`ModeManager` + `PlayerMode`s, `DigMode` + `TerrainDebris`, `SprayerMode`, Unified `Inventory` + UI, and DK Bananza-style Climbing).

---

## 1. Intent & Why

Currently, building in Flooded City Tower feels slow and unsatisfying: players hold a button for 0.3–2.0 s to tear one chunk at a time, carry only 1–2 items, and haul blocks back one by one to weld them.

This overhaul replaces that loop with a fast, tactile **harvest → collect → spray-build** loop paired with effortless traversal:

1. **Instant DK Bananza-style voxel destruction** — carving terrain feels immediate and punchy, bursting into small physical terrain pieces.
2. **Fluid DK Bananza-style climbing** — scaling ruined skyscrapers and player-built towers is fast, responsive, and works on irregular voxel surfaces.
3. **Collectible physical terrain pieces + unified inventory** — destroyed voxels drop real material-textured pieces you manually pick up (BotW-style) into a 120-piece backpack alongside 2 quick hand slots (with hand items stowable into the backpack).
4. **Extensible mode system + Sprayer building** — switch cleanly between `UltraHand`, `Dig`, and `Sprayer` (with an architecture ready for future modes), where `Sprayer` shoots stored pieces that fly out and fuse directly into `VoxelWorld` terrain on contact.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Make terrain destruction feel instantaneous and physical, matching `dk-voxel-engine`'s `VoxelTools` + `VoxelDebris` responsiveness.
- Make tower building rapid, expressive, and satisfying by spraying collected terrain pieces directly into continuous sculpted voxel geometry.
- Make climbing ruined exteriors and player-built towers effortless while preserving material chemistry (slick/frosted surfaces still cause slipping).
- Unify hand slots, stowable items, and the 120-piece terrain pouch into one coherent `Inventory` system.
- Establish a modular `PlayerMode` architecture so future tools/abilities plug in cleanly without bloating a central input router.

### Non-Goals
- Network replication / multiplayer sync for these systems (design keeps world-owned `TerrainDebris` co-op friendly, but netcode is out of scope here).
- Auto-magnet / Minecraft-style vacuum pickup (pickup is deliberately manual, BotW-style).
- Spraying terrain pieces onto moving `tk_build` vehicles/rafts as rigid-body welds (sprayed pieces fuse into `VoxelWorld` terrain only).
- Redesigning `tk_build` devices, mutant AI, or procedural city generation.

### Anti-Goals
- **Accidental tower destruction while grabbing:** Trying to grab a small device on your tower floor must never accidentally blow a hole under it (solved by separating `UltraHand` and `Dig` into distinct modes).
- **Physics/FPS collapse from 120+ pieces:** Dropped debris and sprayed building must hold 60 fps without piling hundreds of permanent `RigidBody3D`s into `BondServer`.
- **Breaking existing contraption building:** Players must still be able to use `UltraHand` on devices/chunks and obtain loose chunks if needed.

---

## 3. Constraints

- **Engine & Addons:** Godot 4.7, Jolt Physics, `addons/dk_voxel` (`VoxelWorld`, `VoxelFragment`, `VoxelMaterialSet`), `addons/tk_build` (`UltraHand`, `BondServer`, `VoxelBridge`, `TkDevice`).
- **Physics Layers (existing + new):**
  - Layer 1 (`1`): Voxel terrain and `RigidBody3D` parts/devices/crates.
  - Layer 2 (`2`): `Player` (`collision_mask = 5`, collides with layers 1 & 3).
  - Layer 3 (`4`): Mutants (`collision_mask = 1`).
  - **Layer 4 (`8`, new):** Collectible `TerrainPiece` debris (`collision_layer = 8`, `collision_mask = 1 | 8`). Does not block players or mutants; pickup queries target layer 8 directly.
- **Material Hardness & Chemistry:** `VoxelWorld.dig_sphere()` respects `VoxelMaterialDef.hardness` (foundation/bedrock stays unbreakable at hardness 255). Climbing still checks `Surface.is_slick()` so wet/ice/sludge surfaces remain slippery.

---

## 4. Approaches Considered

### Approach 1 — Modular `PlayerMode` Nodes + Dedicated `Inventory` & World `TerrainDebris` *(Selected)*
- Refactor `Interaction` into a thin `ModeManager` delegating to child `PlayerMode` nodes (`UltraHandMode`, `DigMode`, `SprayerMode`).
- Replace `Backpack` with a unified `Inventory` (`hand_slots[2]`, `pack_slots[4]`, `pouch` up to 120 pieces) + lightweight `Tab` inventory overlay.
- Place `TerrainDebris` under `CityWorld` so dropped terrain pieces are shared world entities.
- *Trade-off:* Cleanest extensibility for future modes and co-op; requires updating existing `Interaction`/`Backpack` tests.

### Approach 2 — Extend `Interaction` & `Backpack` In Place
- Keep `Interaction` as a single router with a mode dictionary and bolt `pack_slots`/`pouch` onto `Backpack`.
- *Trade-off:* Smaller initial diff and less test churn, but turns `Interaction` and `Backpack` into coupled god-objects as soon as more modes are added.

**Why Approach 1:** The mode system is explicitly intended to host more modes in the future. Isolating each mode as a self-contained `PlayerMode` node keeps every script small, focused, and easy to test.

---

## 5. System Design

### 5.1 Extensible Player Mode System (`ModeManager` + `PlayerMode`)

Replaces the monolithic `Interaction` router (`game/player/interaction.gd`) with a thin `ModeManager` node on `Player` plus pluggable `PlayerMode` child nodes under `Player/Modes/`:

- **`PlayerMode` (base class, `game/player/modes/player_mode.gd`):**
  - `mode_id: StringName`, `display_name: String`.
  - Lifecycle & hooks: `enter()`, `exit()`, `handle_action(action: StringName, pressed: bool) -> bool`, `physics_step(dt: float, aim: Dictionary)`, `prompts(aim: Dictionary) -> Array[Dictionary]`, `highlight_target(aim: Dictionary) -> Node`.
  - `can_switch_out() -> bool` (default `true`; e.g., `UltraHandMode` releases a held item cleanly on `exit()`).
- **`ModeManager` (`game/player/mode_manager.gd`):**
  - Discovers child `PlayerMode` nodes in scene order (starting with `UltraHandMode`, `DigMode`, `SprayerMode`).
  - Owns the single shared crosshair raycast (`refresh_aim()`, layer mask `1 | 8` or separate terrain/part ray + debris pickup query) and selection highlight (`SELECTED` overlay).
  - Handles **global actions** regardless of active mode:
    - Mode switching: cycle modes (`mode_next` / `mode_prev` or `mode_cycle`, e.g. `V` or `Tab`-free key — see Section 6) and direct mode hotkeys if desired.
    - BotW-style pickup of `TerrainPiece`s (`interact` / `E` when aiming at or near a piece).
    - Inventory screen toggle (`inventory_toggle`, e.g. `Tab` or `I`).
    - Quick hand-slot selection (`slot_1`, `slot_2`), drop active hand item (`drop_slot` / `Q`), and world interactions (opening crates, toggling devices).
  - Delegates mode-specific actions (`primary`, `secondary`, `scroll_up`, `scroll_down`, `rotate_hold`, `pocket_detach`) to the active `PlayerMode`.
  - Exposes `active_mode: PlayerMode`, `switch_mode(id: StringName)`, `cycle_mode(delta: int)`, and `prompts()` for `HUD`.

**Registered Modes (initial set):**
1. **`UltraHandMode` (`&"ultrahand"`):** Wraps existing `GameHand` grab/release/throw/rotate/bond/unbond/distance-adjust logic and bucket use (`RMB` when active hand slot holds a `Bucket`). Never digs terrain on `LMB`. Grabbing is blocked while `Player.state == CLIMB`.
2. **`DigMode` (`&"dig"`):** Instant DK Bananza voxel destruction on `LMB` (hold to carve continuously). `RMB` retains `TearTool` hold-to-tear for pulling loose rigid-body `VoxelFragment` slabs and cutting loose fragments (for crafting rafts/vehicles with `UltraHand`), driving `TearRing` progress on `HUD`.
3. **`SprayerMode` (`&"sprayer"`):** Sprays collected terrain pieces from the Inventory's Terrain Pouch on `LMB` (hold for rapid stream); `Scroll` cycles which stored material is active.

**Actions while Climbing (`Player.state == CLIMB`):**
- `DigMode` (`LMB`/`RMB`), `SprayerMode` (`LMB`/`Scroll`), and global `E` debris pickup are **allowed** while clinging to a wall (so players can carve footholds or spray ledges mid-climb).
- `UltraHandMode` grabbing is **blocked** while climbing, and entering `CLIMB` releases any body currently held by `GameHand`.

---

### 5.2 Instant Voxel Destruction (`DigMode`) & World `TerrainDebris`

- **Instant Carving (`DigMode`):**
  - Holding `LMB` fires on a short repeat cooldown (`0.07 s`, matching `dk-voxel-engine`'s `VoxelTools`) within dig reach (`~6.0 m`, configurable; shorter than demo's 14 m to stay grounded in first-person gameplay — *Proposed Call*).
  - Targets the nearer of `VoxelWorld` terrain (`city.world.raycast`) or a loose `VoxelFragment` (`RigidBody3D`).
  - Calls `world.dig_sphere(hit.position - hit.normal * brush * 0.3, brush, DIG_POWER)` (default `brush := 1.2 m`, `DIG_POWER := 5` so concrete/timber/brick/rock/steel break cleanly while hardness-255 foundation stays indestructible). On a loose `VoxelFragment`, calls `fragment.dig_sphere(...)`.
  - Emits the edit `result` (`{removed: {material_id: volume_m3}}`) to `city.debris.burst(result, hit.position, force, brush)`.
  - No hold-to-tear progress ring on `LMB` (`TearRing` is hidden during instant dig).

- **Collectible World Pieces (`TerrainDebris`, `game/world/terrain_debris.gd`):**
  - Lives as a child of `CityWorld` (`city.debris`) so all dropped pieces exist in shared world space.
  - Uses pre-baked/generated irregular shard meshes (3–5 low-poly rocky/chunky shard variants with matching convex collision shapes) and caches one `StandardMaterial3D` per material id from `city.world.material_set` (using `inner_material` when defined, triplanar object-space UVs so textures tumble with the chunk, matching `dk-voxel-engine`'s `VoxelDebris`).
  - **Spawn count:** Converts removed volume per material into physical `TerrainPiece` (`RigidBody3D`) instances (e.g. `clampi(int(round(vol * 2.0)), 1, 8)` per material per dig pulse — *Proposed Call*), flung outward with gentle tumble velocity so they settle in and around the crater rather than flying off cliffs.
  - **Each `TerrainPiece` carries:** `material_id: int` (and `value: int = 1` piece). Collision layer `8`, mask `1 | 8`.
  - **Lifecycle & Pool Cap:** Global cap of `240` active pieces (oldest freed when exceeded) and a generous despawn timer (`45 s` — *Proposed Call*, much longer than the demo's 4–7 s so players have plenty of time to finish digging and scoop pieces up).
  - **BotW-Style Manual Pickup:**
    - No auto-pickup on walk-over.
    - When aiming at a `TerrainPiece` (or within a forgiving pickup cone/sphere around the crosshair within `3.5 m` reach — *Proposed Call* so picking up small chunks off uneven craters feels snappy like BotW), the reticle shows `[E] Pick up <Material>`.
    - Pressing `E` picks up the targeted piece into `Inventory` (freeing the body). Holding `E` repeats pickup rapidly (every `0.08 s`) on pieces in the crosshair cone so collecting a pile of 20 chunks feels effortless without being automatic.

---

### 5.3 Sprayer Building (`SprayerMode`)

- **Firing:**
  - While in `SprayerMode`, holding `LMB` fires one piece from the active material in `Inventory.pouch` every `0.08 s` (~12.5 pieces/sec — *Proposed Call*).
  - If the active material hits 0, automatically selects the next non-empty material in the pouch (or shows an empty click/prompt if pouch is empty).
  - `Scroll Up / Down` cycles through available materials in the pouch (only materials with count > 0).
- **Flying Piece Projectile:**
  - Spawns a lightweight visual/kinematic projectile using the same shard mesh + material from `city.debris` (not a heavy `RigidBody3D` to avoid tunneling and Jolt overhead).
  - Travels forward along the camera aim with slight spread (`~2°`) and light gravity arc (`speed := 26 m/s`, `gravity := 14 m/s²`, max lifetime `2.5 s` — *Proposed Call*).
  - Each physics step performs a swept raycast (`collision_mask = 1`) from previous position to next position.
  - **Auto-Anchor / Fuse on Terrain Impact (User Decision — Option A):**
  - When the projectile hits `VoxelWorld` terrain (non-`RigidBody3D` static voxel collider):
    - Calls `city.world.build_sphere(hit.position + hit.normal * 0.25, SPRAY_RADIUS, material_id)` (`SPRAY_RADIUS := 0.75 m` — *Proposed Call*, sized so 120 pieces build substantial walls/ramps/platforms without feeling tiny or wildly overpowered).
    - Safety check: skips building if the sphere would overlap the player's own capsule (`distance > 1.3 m` from player center) so you don't entomb yourself, refunding the piece if blocked.
    - Frees the projectile.
  - If the projectile hits a `RigidBody3D` (device, crate, vehicle) or expires in midair/water: frees without building (*Proposed Call*).
- **Core Footing on Voxel Terrain (`Support.anchored_footing` — User Decision):**
  - Update `Support.anchored_footing(player, city)` in `game/physics/support.gd` so standing on **any** `VoxelWorld` terrain (not just inside `foundation_aabb()`) counts as anchored footing, allowing players to carry the `TowerCore` onto Sprayer-built voxel towers or any terrain freely (anchored `RigidBody3D` builds also continue to count).

---

### 5.4 Unified Inventory (`Inventory`) & Lightweight UI

Replaces `Backpack` (`game/player/backpack.gd`) with `Inventory` (`game/player/inventory.gd`):

- **Data Model (User Decision — Option A):**
  1. **`hand_slots: Array` (size `2`):** Quick-access slots for usable/holdable items (`TkDevice` parts, `Bucket`, or small `VoxelFragment`s). One is `active_hand` (`0` or `1`), selected via `1` / `2`.
  2. **`pack_slots: Array` (size `4`):** General backpack item slots for stowing devices/bucket out of hand slots. Items can be freely moved/swapped between `hand_slots` and `pack_slots`.
  3. **`pouch: Dictionary` (`material_id: int -> count: int`) + `pouch_capacity := 120`:** Stores collected terrain pieces grouped by material id. `pouch_total()` is the sum of all counts (`<= 120`). Tracks `selected_material: int` for `SprayerMode`.
- **Operations:**
  - `add_piece(material_id: int, amount := 1) -> int` (returns amount added; respects `pouch_capacity = 120`).
  - `consume_piece(material_id: int) -> bool` (decrements material, removes key at 0, auto-advances `selected_material`).
  - `add_item(item: Node3D) -> bool` (places into first free `hand_slot`, overflowing into first free `pack_slot`).
  - `move_item(from_section, from_idx, to_section, to_idx)` (swaps/moves between `hand_slots` and `pack_slots`).
  - `stow_active_hand() -> bool` (quick-stows `hand_slots[active_hand]` into first free `pack_slot`).
  - `take_hand(idx: int) -> Node3D` (spawns item in front of player, like old `Backpack.take`).
  - `drop_all(at: Vector3)` (on player downed: drops hand/pack items as before, and bursts stored pouch pieces back into `city.debris` around `at` up to a sensible cap so going down still has stakes without tanking FPS).
- **World `backpack_item` Pickup:**
  - *(Proposed Call)* Since every player now starts with the unified 120-piece backpack + 4 pack slots, remove the old `backpack_item` spawn from `Loot.deal()` (and keep a no-op or capacity-upgrade hook only if desired later).
- **Lightweight Inventory UI (`Tab` / `I`):**
  - Toggling `inventory_toggle` opens a clean, minimal overlay on `HUD` (releases mouse cursor while open, pauses player look/attack input; pressing `Tab`/`Esc` closes and recaptures mouse).
  - Displays:
    - **Hand Slots (2)** and **Backpack Item Slots (4)**: click an item then click another slot to move/swap between Hand and Backpack (or right-click to quick-move between Hand ↔ Backpack, or drop).
    - **Terrain Pouch (`X / 120`)**: read-only material chips with counts (clicking a material selects it as active for the Sprayer).

---

### 5.5 DK Bananza-Style Climbing (`Player`)

Upgrades `Player` (`game/player/player.gd`) from the current strict 1.8 m/s Space+W climb to fluid, forgiving all-directional voxel climbing:

- **Entry (Auto-Latch):**
  - While walking, jumping, or swimming: if the player is pushing forward into a climbable wall (or presses Jump while facing a wall within `REACH`), `Player` latches into `CLIMB` automatically — no need to hold Space the entire time.
  - Accepts steeper and irregular voxel surfaces (surface normal `absf(normal.y) <= 0.75`, handling both vertical walls and moderate overhangs/slopes common in dual-contouring craters).
  - Still rejects slick surfaces (`Surface.is_slick(...)` — wet/ice/sludge), preserving city chemistry gameplay.
  - Does **not** forcibly break the active mode (if `UltraHand` is holding a rigid body, releasing the held body on climb start still applies so you aren't flying on your own held plank).
- **Movement while Climbing:**
  - **Speed:** `CLIMB_SPEED := 5.5 m/s` (sprintable to `7.5 m/s` — *Proposed Call*, up from `1.8 m/s`).
  - **All-directional:** `W/S` moves up/down along the wall's local tangent-up vector (`wall_normal.cross(right)` or projected world-up); `A/D` strafes left/right along the wall.
  - **Wall-following:** Multi-ray / sphere surface probe tracks curved and irregular voxel walls smoothly (re-projecting `_wall_normal` each frame so you climb seamlessly around craters and pillars).
  - **Carrying moving walls:** Retains `_carry(wall)` so climbing moving `RigidBody3D` builds still works.
- **Exit:**
  - **Auto-mantle:** Reaching the top edge of a wall while pushing up smoothly mantles onto the ledge (`_try_mantle`).
  - **Climb down to floor:** Moving downward onto solid ground (`is_on_floor()` while pressing back/down) cleanly transitions back to `WALK`.
  - **Wall-jump:** Pressing `Jump` (fresh press, not held from latch) while climbing launches the player upward + away from `_wall_normal` (`Vector3.UP * 8.5 + _wall_normal * 6.0` — *Proposed Call*) and transitions to `WALK`, with a brief `0.2 s` re-latch cooldown so you don't immediately stick back to the same wall.
  - **Drop off:** Pressing `Dive` (`Ctrl`) or `Crouch` while climbing lets go cleanly.
  - **Slip:** If the surface becomes slick (`Surface.is_slick`), slips off into `WALK`.

---

## 6. Controls & HUD Summary *(Proposed Defaults)*

| Action | Input | Behavior |
|---|---|---|
| Switch Mode | `V` (or `Middle Click` / `3`-way cycle) | Cycles `UltraHand` → `Dig` → `Sprayer` |
| Direct Mode Keys | `Z` / `X` / `C` *(optional, or `Tab` wheel later)* | Optional direct jump; `V` cycle is primary |
| Hand Slots | `1`, `2` | Select active hand slot (bucket/device) |
| Primary (`LMB`) | Left Mouse | **UltraHand:** Grab/Release · **Dig:** Instant Carve (hold) · **Sprayer:** Spray Pieces (hold) |
| Secondary (`RMB`) | Right Mouse | **UltraHand:** Throw / Bucket · **Dig:** Tear Loose Slab *(Proposed)* · **Sprayer:** *(unused / future)* |
| Scroll Wheel | Mouse Wheel | **UltraHand (holding):** Push/Pull · **Sprayer:** Cycle Pouch Material |
| Interact / Pickup (`E`) | `E` (tap or hold) | Pick up `TerrainPiece` (BotW-style), open crate, toggle device, glue/anchor in UltraHand |
| Pocket / Detach (`F`) | `F` | Stow aimed/held item into Inventory, or detach bond in UltraHand |
| Drop Hand Item (`Q`) | `Q` | Drop active hand slot item in front of player |
| Inventory Overlay | `Tab` | Open/close Hand ↔ Backpack item transfer & Pouch view |
| Climb | Move into wall (`W`) | Auto-latch, `WASD` climb all directions, `Space` wall-jump, `Ctrl` let go |

**HUD updates ([hud.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/hud.gd)):**
- Mode indicator badge (shows active mode: `UltraHand` / `Dig` / `Sprayer` + switch hint).
- Bottom bar shows the **2 Hand Slots** + **Terrain Pouch** summary (`<Active Material> ×N  (Total / 120)`), highlighting the active Sprayer material when in `Sprayer` mode.
- Existing `ReticlePrompts` (max 2 contextual prompts) continues working seamlessly via `ModeManager.prompts()`.

---

## 7. Migration & Test Impact

- `game/player/interaction.gd` → replaced by `game/player/mode_manager.gd` + `game/player/modes/` (`player_mode.gd`, `ultrahand_mode.gd`, `dig_mode.gd`, `sprayer_mode.gd`).
- `game/player/backpack.gd` → replaced by `game/player/inventory.gd` (update `player.tscn`, `player.gd`, `hud.gd`, `main.gd`, and tests `test_interaction.gd`, `test_items.gd`, `test_hud.gd`, `test_player.gd`).
- `game/world/city_world.tscn` / `city_world.gd` → add `TerrainDebris` child node (`city.debris`).
- `game/physics/support.gd` → update `Support.anchored_footing()` to accept any `VoxelWorld` terrain contact (update `test_support.gd` / `test_hand.gd` expectations accordingly).
- `game/world/loot.gd` → remove `backpack_item` spawn (players start with the full inventory).
- `tests/run.sh` → all existing tests updated for the new interfaces plus new unit/integration tests for:
  - Mode switching & extensibility (`ModeManager`)
  - Instant dig → `TerrainDebris` spawn → BotW pickup → `Inventory` pouch cap (120)
  - `SprayerMode` firing → `VoxelWorld` terrain fusion & pouch consumption
  - Hand ↔ Backpack item movement
  - DK Bananza climbing (auto-latch, all-directional move, wall-jump, auto-mantle, slick slip)

---

## 8. What's Left to the Builder

- Exact shard mesh generation/baking (3–5 irregular low-poly meshes via a small script or procedural `ArrayMesh`, matching `dk-voxel-engine`'s shard style).
- Exact visual polish of the `InventoryUI` panel styling, mode badge layout, and subtle audio/particle feedback on dig/pickup/spray.
- Exact tuning constants (dig brush radius, spray sphere radius, projectile speed/arc, climb wall-probe offsets, debris despawn timer) within the targets specified above.
- Whether `player.backpack` keeps a thin compatibility alias or all callers are cleanly migrated to `player.inventory` (clean migration preferred).
