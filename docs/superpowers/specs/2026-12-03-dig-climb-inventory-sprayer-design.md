# Design: DK Bananza-Style Digging, Climbing, Unified Inventory & Sprayer Building

**Date:** 2026-12-03  
**Status:** Draft (Pending Approval)  
**Scope:** Project — 4 interconnected gameplay systems: Direct DK Bananza Input & Instant Digging (`DigTool` + `TerrainDebris`), Sprayer Building (`Sprayer`), Unified `Inventory` + UI (2 Hand Slots + 4 Backpack Slots + 120-Piece Terrain Pouch), and Fluid Climbing (`Player`).

---

## 1. Intent & Why

Currently, building in Flooded City Tower feels slow and unsatisfying: players hold a button for 0.3–2.0 s to tear one chunk at a time, carry only 1–2 items, and haul blocks back one by one to weld them.

This overhaul replaces that with a fast, tactile, **zero-mode-switching DK Bananza-style** loop:

1. **Instant voxel destruction (`LMB`)** — carving terrain feels immediate and punchy, bursting into small physical terrain pieces.
2. **Fluid DK Bananza-style climbing** — scaling ruined skyscrapers and player-built towers is fast, auto-latching, all-directional, and works on irregular voxel surfaces.
3. **Collectible physical terrain pieces + unified inventory** — destroyed voxels drop real material-textured pieces you manually pick up (`E`, BotW-style) into a **120-piece Terrain Pouch** alongside **2 Hand Slots** and **4 Backpack Item Slots** (with items freely movable between Hands and Backpack).
4. **Always-live Sprayer building (`RMB`) + Grab/Rip (`MMB`/`G`)** — no TotK ability wheel or mode toggling. `LMB` smashes, `RMB` sprays stored pieces that fuse directly into `VoxelWorld` terrain on contact, `MMB`/`G` grabs parts/devices into your active Hand Slot (or rips a loose chunk straight out of terrain), and `E` picks up pieces / interacts / glues.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Make terrain destruction instantaneous and physical, matching `dk-voxel-engine`'s `VoxelTools` + `VoxelDebris` responsiveness.
- Make tower building rapid, expressive, and satisfying by spraying collected terrain pieces directly into continuous sculpted voxel geometry.
- Keep controls direct and cohesive — zero mode switching; every primary action lives on its own unambiguous input.
- Make climbing ruined exteriors and player-built towers effortless while preserving material chemistry (slick/frosted surfaces still cause slipping).
- Unify the 2 Hand Slots, 4 Backpack Item Slots, and 120-piece Terrain Pouch into one coherent `Inventory` system where grabbing a pocketable item *is* holding it in the active Hand Slot.

### Non-Goals
- TotK-style modal ability wheel or mode switching.
- Network replication / multiplayer sync for these systems (design keeps world-owned `TerrainDebris` co-op friendly, but netcode is out of scope here).
- Auto-magnet / Minecraft-style vacuum pickup (pickup is deliberately manual, BotW-style).
- Spraying terrain pieces onto moving `tk_build` vehicles/rafts as rigid-body welds (sprayed pieces fuse into `VoxelWorld` terrain only).
- Redesigning `tk_build` devices, mutant AI, or procedural city generation.

### Anti-Goals
- **Accidental tower destruction while grabbing:** Grabbing/ripping lives on `MMB`/`G` rather than `LMB`, so aiming at a small device on your tower floor never accidentally blows a hole under it.
- **Physics/FPS collapse from 120+ pieces:** Dropped debris and sprayed building must hold 60 fps without piling hundreds of permanent `RigidBody3D`s into `BondServer`.
- **Breaking contraption building:** Players can still rip loose `VoxelFragment` chunks (`MMB`/`G` on terrain), weld devices with `UltraHand`, and carry the `TowerCore` onto sprayed voxel towers.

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

## 4. Architecture & Approaches Considered

### Approach 1 — Direct `Interaction` Router + Modular Tool/Inventory Nodes + World `TerrainDebris` *(Selected)*
- Keep [interaction.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/player/interaction.gd) as a lean, zero-mode-switching router that owns the shared crosshair raycast, selection highlight, and reticle prompts, delegating directly to sibling nodes on `Player`:
  - `DigTool` (`game/player/dig_tool.gd`) — instant `LMB` voxel carving.
  - `Sprayer` (`game/player/sprayer.gd`) — `RMB` flying-piece terrain spraying.
  - `GameHand` (`game/player/game_hand.gd`) — `MMB`/`G` grab, terrain chunk-rip (via `TearTool`), rotate, glue/anchor, detach, throw.
  - `Inventory` (`game/player/inventory.gd`) — unified 2 Hand Slots + 4 Backpack Item Slots + 120-piece Terrain Pouch.
- Place `TerrainDebris` (`game/world/terrain_debris.gd`) under `CityWorld` (`city.debris`) so dropped pieces are shared world entities.
- *Trade-off:* Clean, small, testable scripts with zero mode-switching overhead and direct DK Bananza ergonomics.

### Approach 2 — TotK-Style Modal System (`ModeManager` + `PlayerMode` Switching) *(Rejected)*
- Separating `UltraHand`, `Dig`, and `Sprayer` behind a mode toggle adds unnecessary friction and breaks the immediate, physical DK Bananza feel.

---

## 5. Cohesive DK Bananza Input Map

Zero mode switching. Every primary action is always live when hands are free; holding a part in `UltraHand` cleanly shifts mouse/rotate/glue controls to that held part:

| Input | Free Hands (Running / Climbing) | Holding a Part (`UltraHand`) |
|---|---|---|
| **LMB** (`primary`) | **Smash / Instant Dig** (hold to carve → drops pieces) | **Release** (places part, frees active Hand Slot) |
| **RMB** (`secondary`) | **Spray-Build** (hold to spray pieces into terrain) | **Throw** (throws part, frees active Hand Slot) |
| **MMB** / **G** (`grab_rip`) | **Grab** part/device/Core into active Hand Slot · **Rip Chunk** on terrain (hold/press to tear loose slab & grab it) | **Release** |
| **E** (`interact`) | **Pick up** pieces (tap/hold, BotW-style) · **Interact** (open crate, toggle device) | **Glue / Anchor** (welds/anchors part, frees active Hand Slot) |
| **F** (`detach`) | *(unused)* | **Detach** bond / unanchor held part |
| **Scroll** (`scroll_up`/`down`) | **Cycle Spray Material** in Terrain Pouch | **Push / Pull** held part distance |
| **R + WASD** (`rotate_hold`) | — | **Rotate** held part |
| **1 / 2** (`slot_1`/`slot_2`) | Select **Hand Slot 1 / 2** (stows current pocketable held item & switches) | Stows pocketable held item in its slot & switches to the other Hand Slot |
| **C** (`use_hand`) | **Use active Hand Slot** (e.g. Bucket fill/splash) | — |
| **Q** (`drop_slot`) | **Drop** active Hand Slot item in front of player | **Release / Drop** held item |
| **Tab** (`inventory_toggle`) | Open/close **Inventory** overlay (Hand ↔ Backpack + Pouch) | Open/close **Inventory** overlay |
| **WASD / Space / Shift / Ctrl** | Move, **Auto-Latch Climb**, Jump / Wall-Jump, Sprint, Dive / Let go | Move / Jump (entering `CLIMB` releases held part) |

**Actions while Climbing (`Player.state == CLIMB`):**
- `LMB` Instant Dig, `RMB` Sprayer, `Scroll` material cycle, `E` debris pickup, and `C` hand-slot use are **allowed** while clinging to a wall (so players can carve footholds or spray ledges mid-climb).
- `MMB`/`G` Grab/Rip is **blocked** while climbing, and entering `CLIMB` releases any body currently held by `GameHand`.

---

## 6. System Design

### 6.1 Instant Voxel Destruction (`DigTool`) & World `TerrainDebris`

- **Instant Carving (`DigTool`, `game/player/dig_tool.gd`):**
  - Holding `LMB` (when not holding a part in `UltraHand`) fires on a `0.07 s` repeat cooldown within dig reach (`6.0 m` — *Proposed Call*).
  - Targets the nearer of `VoxelWorld` terrain (`city.world.raycast`) or a loose `VoxelFragment` (`RigidBody3D`).
  - Calls `world.dig_sphere(hit.position - hit.normal * brush * 0.3, brush, DIG_POWER)` (`brush := 1.2 m`, `DIG_POWER := 5` — breaks concrete/timber/brick/rock/steel while hardness-255 foundation stays indestructible). On a loose `VoxelFragment`, calls `fragment.dig_sphere(...)`.
  - Passes the edit `result` (`{removed: {material_id: volume_m3}}`) to `city.debris.burst(result, hit.position, force, brush)`.

- **Loose Chunk Rip (`TearTool` via `MMB`/`G` on terrain):**
  - Holding `MMB`/`G` while aiming at terrain (within `TearTool.REACH`, not climbing) runs `TearTool` hold-to-tear (driving `TearRing` on `HUD`) to tear a loose rigid-body `VoxelFragment` slab and immediately hand it to `GameHand` (so players can still build rafts/contraptions with `UltraHand`).
  - Aiming at an existing loose `RigidBody3D` part/device/Core with `MMB`/`G` grabs it immediately into `GameHand` (no hold timer).

- **Collectible World Pieces (`TerrainDebris`, `game/world/terrain_debris.gd`):**
  - Lives as a child of `CityWorld` (`city.debris`) so all dropped pieces exist in shared world space.
  - Uses 3–5 irregular low-poly shard meshes with matching convex collision shapes and caches one `StandardMaterial3D` per material id from `city.world.material_set` (using `inner_material` when defined, triplanar object-space UVs so textures tumble with the chunk, matching `dk-voxel-engine`'s `VoxelDebris`).
  - **Spawn count:** Converts removed volume per material into physical `TerrainPiece` (`RigidBody3D`) instances (`clampi(int(round(vol * 2.0)), 1, 8)` per material per dig pulse — *Proposed Call*), flung outward with gentle tumble velocity so they settle in and around the crater.
  - **Each `TerrainPiece` carries:** `material_id: int` and `value: int = 1`. Collision layer `8`, mask `1 | 8`.
  - **Lifecycle & Pool Cap:** Global cap of `240` active pieces (oldest freed when exceeded) and `45 s` despawn timer (*Proposed Call*).
  - **BotW-Style Manual Pickup (`E`):**
    - No auto-pickup on walk-over.
    - When aiming at a `TerrainPiece` (or within a forgiving pickup cone around the crosshair within `3.5 m` reach — *Proposed Call*), the reticle shows `[E] Pick up <Material>`.
    - Tapping `E` picks up the targeted piece into `Inventory.pouch` (freeing the body). Holding `E` repeats pickup every `0.08 s` on pieces in the crosshair cone so scooping a crater pile feels snappy without being automatic.

---

### 6.2 Sprayer Building (`Sprayer`)

- **Firing (`Sprayer`, `game/player/sprayer.gd`):**
  - Holding `RMB` (when not holding a part in `UltraHand`) fires one piece from `Inventory.selected_material` every `0.08 s` (~12.5 pieces/sec — *Proposed Call*).
  - If the active material hits 0, automatically selects the next non-empty material in `Inventory.pouch`.
  - `Scroll Up / Down` (when not holding a part) cycles through available non-empty materials in `Inventory.pouch`.
- **Flying Piece Projectile:**
  - Spawns a lightweight kinematic projectile reusing the shard mesh + material from `city.debris` (no heavy `RigidBody3D`, avoiding tunneling and Jolt overhead).
  - Travels along camera aim with slight spread (`~2°`) and light gravity arc (`speed := 26 m/s`, `gravity := 14 m/s²`, max lifetime `2.5 s` — *Proposed Call*).
  - Swept raycast (`collision_mask = 1`) each physics step from previous to next position.
- **Auto-Anchor / Fuse on Terrain Impact:**
  - On hitting `VoxelWorld` terrain (non-`RigidBody3D` static voxel collider):
    - Calls `city.world.build_sphere(hit.position + hit.normal * 0.25, SPRAY_RADIUS, material_id)` (`SPRAY_RADIUS := 0.75 m` — *Proposed Call*).
    - Self-entombment guard: skips building if within `1.3 m` of the player's capsule center and refunds the piece to `Inventory.pouch`.
    - Frees the projectile.
  - On hitting a `RigidBody3D`, water, or timing out: frees without building (*Proposed Call*).
- **Core Footing on Voxel Terrain (`Support.anchored_footing`):**
  - Update `Support.anchored_footing(player, city)` in [support.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/physics/support.gd) so standing on **any** `VoxelWorld` terrain (not just inside `foundation_aabb()`) counts as anchored footing, allowing players to carry the `TowerCore` onto Sprayer-built voxel towers or any terrain freely (anchored `RigidBody3D` builds continue to count).

---

### 6.3 Unified Inventory (`Inventory`) & Lightweight UI

Replaces `Backpack` (`game/player/backpack.gd`) with `Inventory` (`game/player/inventory.gd`):

- **Data Model:**
  1. **`hand_slots: Array` (size `2`):** The player's 2 active item-holding slots (`active_hand` is `0` or `1`, switched with `1`/`2`).
  2. **`pack_slots: Array` (size `4`):** General backpack item slots for stowing devices/bucket out of hand slots. Items move/swap freely between `hand_slots` and `pack_slots`.
  3. **`pouch: Dictionary` (`material_id: int -> count: int`) + `pouch_capacity := 120`:** Stores collected terrain pieces grouped by material id (`pouch_total() <= 120`), plus `selected_material: int` for `Sprayer`.

- **Grabbing IS Pocketing at the Active Hand Slot (No Separate `F` to Pocket):**
  - When the player grabs a **pocketable** item (`TkDevice`, `Bucket`, or small loose `VoxelFragment <= 1.25 m³`) with `MMB`/`G`:
    - If `hand_slots[active_hand]` is empty (or if the other hand slot is empty, auto-targeting the active slot first), the item occupies `hand_slots[active_hand]` and is held in `GameHand` (`UltraHand`) so the player can immediately position, rotate, glue, or throw it.
    - If the player switches to the other hand slot (`1`/`2`) or opens `Tab` Inventory and moves it to a `pack_slot`, the item stows cleanly out of the world into its slot, freeing the player's hands for `LMB` Dig / `RMB` Spray.
    - Switching back to a hand slot holding a stowed **placeable part** (device/fragment) brings it back into `GameHand` ready to place/glue/throw (or drop with `Q`); switching to a hand slot holding a **`Bucket`** equips it ready for `C` (fill/splash) without blocking `LMB`/`RMB` Dig/Spray *(Proposed Call)*.
    - Releasing (`LMB`), throwing (`RMB`), gluing/anchoring (`E`), or dropping (`Q`) leaves the item in the world and clears `hand_slots[active_hand]`.
  - When grabbing an **unpocketable** body (`TowerCore`, welded multi-part assembly, or large slab `> 1.25 m³`): `GameHand` holds it directly without storing it in `hand_slots`; switching slots or opening `Tab` does not stow it into the backpack.

- **Downed Behavior (`drop_all`):**
  - Drops all `hand_slots` and `pack_slots` items around the player as before, and bursts stored `pouch` pieces back into `city.debris` around the drop point (capped to avoid FPS spikes).

- **World `backpack_item` Pickup:**
  - *(Proposed Call)* Since every player starts with the unified 120-piece Terrain Pouch + 4 Backpack Item Slots, remove the old `backpack_item` spawn from `Loot.deal()`.

- **Lightweight Inventory UI (`Tab`):**
  - Toggling `inventory_toggle` (`Tab`) opens a minimal overlay on `HUD` (releases mouse cursor while open; `Tab` or `Esc` closes and recaptures mouse).
  - Shows **Hand Slots (2)** and **Backpack Item Slots (4)** (click-to-swap or right-click to quick-move between Hand ↔ Backpack), plus the **Terrain Pouch (`X / 120`)** material list (clicking a material selects it as active for `Sprayer`).

---

### 6.4 DK Bananza-Style Climbing (`Player`)

Upgrades [player.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/player/player.gd) from strict 1.8 m/s Space+W climbing to fluid, forgiving all-directional voxel climbing:

- **Entry (Auto-Latch):**
  - While walking, jumping, or swimming: pushing forward into a climbable wall (or pressing Jump while facing a wall within `REACH`) automatically latches into `CLIMB` — no need to hold Space constantly.
  - Accepts steep and irregular voxel surfaces (`absf(normal.y) <= 0.75`, handling vertical walls and moderate overhangs/craters).
  - Still rejects slick surfaces (`Surface.is_slick(...)` — wet/ice/sludge), preserving city chemistry gameplay.
  - Releases any body currently held by `GameHand` on climb start.
- **Movement while Climbing:**
  - **Speed:** `CLIMB_SPEED := 5.5 m/s` (`7.5 m/s` while sprinting — *Proposed Call*, up from `1.8 m/s`).
  - **All-directional:** `W/S` climbs up/down along the wall's local tangent-up vector; `A/D` strafes left/right along the wall.
  - **Wall-following:** Re-probes surface normal each frame so climbing smoothly wraps around curved/irregular voxel craters and pillars.
  - **Moving walls:** Retains `_carry(wall)` so climbing moving `RigidBody3D` builds continues to work.
- **Exit:**
  - **Auto-mantle:** Reaching the top edge while pushing up smoothly mantles onto the ledge (`_try_mantle`).
  - **Climb down to floor:** Moving downward onto solid ground (`is_on_floor()` while pressing down/back) transitions cleanly back to `WALK`.
  - **Wall-jump:** Fresh `Jump` press while climbing launches upward + away from `_wall_normal` (`Vector3.UP * 8.5 + _wall_normal * 6.0` — *Proposed Call*) into `WALK` with a `0.2 s` re-latch cooldown.
  - **Drop off:** Pressing `Dive` (`Ctrl`) lets go cleanly.
  - **Slip:** Becoming slick (`Surface.is_slick`) slips off into `WALK`.

---

## 7. HUD, Migration & Test Impact

- **HUD ([hud.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/hud.gd)):**
  - Bottom bar shows the **2 Hand Slots** (highlighting `active_hand`) + **Terrain Pouch** badge (`<Active Material> ×N  (Total / 120)`).
  - Existing `ReticlePrompts` (max 2 contextual prompts) and `TearRing` (used for `MMB`/`G` chunk rip) continue working via `Interaction`.
  - New `InventoryUI` overlay panel toggled by `Tab`.
- **Files added / modified:**
  - New: `game/player/dig_tool.gd`, `game/player/sprayer.gd`, `game/player/inventory.gd`, `game/world/terrain_debris.gd`, `game/ui/inventory_ui.gd`.
  - Updated: `game/player/interaction.gd`, `game/player/player.gd`, `game/player/player.tscn`, `game/physics/support.gd`, `game/world/city_world.gd`, `game/world/city_world.tscn`, `game/world/loot.gd`, `game/ui/hud.gd`, `game/ui/hud.tscn`, `project.godot` (input actions: `grab_rip`, `detach`, `use_hand`, `inventory_toggle`).
  - Removed: `game/player/backpack.gd` (replaced by `inventory.gd`).
- **Tests (`tests/run.sh`):**
  - Update existing tests (`test_interaction.gd`, `test_items.gd`, `test_hud.gd`, `test_player.gd`, `test_support.gd`, `test_hand.gd`).
  - Add tests covering: instant `DigTool` → `TerrainDebris` spawn → BotW `E` pickup → 120-piece pouch cap; `Sprayer` → `VoxelWorld` terrain fusion & self-entombment guard; `MMB`/`G` grab-as-hand-slot & Hand ↔ Backpack transfer; `Support.anchored_footing` on sprayed voxel terrain; DK Bananza climbing (auto-latch, all-directional move, wall-jump, auto-mantle, slick slip, dig/spray while climbing).

---

## 8. What's Left to the Builder

- Exact shard mesh generation/baking (3–5 irregular low-poly meshes via a small script or procedural `ArrayMesh`, matching `dk-voxel-engine`'s shard style).
- Exact visual polish of the `InventoryUI` panel styling, pouch HUD badge, and subtle audio/particle feedback on dig/pickup/spray.
- Exact tuning constants (dig brush radius, spray sphere radius, projectile speed/arc, climb wall-probe offsets, debris despawn timer) within the targets specified above.
