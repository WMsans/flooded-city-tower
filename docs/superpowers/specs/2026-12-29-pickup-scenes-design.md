# Pickup scenes for editor tweaking

## Intent

Chest visuals, their relic emblem, and the rare-chest glint particles were constructed in code
(`ChestVisual.build()` in `game/world/chest_visual.gd`, called from `Pickup._ready()` in
`game/world/pickup.gd`). There was nothing to open in the Godot editor, so tuning the particle effect
(or emblem placement, label look, collider size) meant editing GDScript constants and relaunching.
The goal is authored `.tscn` files for the chest and its visual so those things can be adjusted in the
inspector.

## Goals

- Every pickup node, mesh, material, particle system and collider lives in a `.tscn`; runtime only
  selects/instantiates scenes and applies dynamic values (relic tier palette, relic colour, state).
- One chest visual scene per imported FBX (`ChestV1`, `ChestV2`, `ChestV3`) instead of one shared scene.
- Live chests and distant static proxies share the chest scenes.
- White-room relic pedestals keep working through a scene.

## Non-goals

- No visual change to chests, particles, or layouts.
- Fuel drums and concrete slabs (`Loot._spawn()`) are voxel constructs, not node trees; they get no scene.
- No new tunables for drum/slab particles (there are none today).
- No tests (repository rule).

## Approaches considered

1. **Whole chest as scenes** (picked): three chest scenes (one per FBX) with the model, materials,
   particles and exported per-model numbers, plus `pickup.tscn` with pose, collider, emblem and label.
2. **Particles-only scene**: extract `RareGlint` into `rare_glint.tscn` and instance it. Smallest
   change, but the rest of the chest stays code-built.
3. **Single shared chest scene selected by tier**: fewer files, but all three models/particle sets in
   one scene and tier branching in code.

## Design

### `game/world/chest/ChestV1.tscn`, `ChestV2.tscn`, `ChestV3.tscn` (new)

Each scene root is `Node3D` running `chest_visual.gd` and contains everything authored:

- `Model` — the FBX instanced with its scene transform (scale/centring), editable, with the authored
  body material override on every mesh (`ChestV*_Loot` also `visible = false`).
- `RareGlint` (`GPUParticles3D` with its `ParticleProcessMaterial` and sphere draw mesh) — only in
  `ChestV3.tscn`.
- Exported per-model numbers: `emblem_rest_y`, `emblem_pop_y`, `collider_size`.

`chest_visual.gd` becomes a scene script (`extends Node3D`). `build(relic, proxy_only)` instantiates the
scene for the relic's tier, applies the tier palette (duplicating the authored material so each chest has
its own tint/emission), resolves lid/lock/loot/glint, and hides glint for proxies and non-rare styles.
Proxy visibility ranges are still set in code.

### `game/world/pickup.tscn` (new)

Root `Area3D` running `pickup.gd` (`class_name Pickup`), containing:

- `Pose` (`Node3D`) > `SolidBody` (`StaticBody3D`, layer 8) > `Collider` (`CollisionShape3D` with a
  local-to-scene `BoxShape3D`). `ChestVisual` scene is added under `Pose` at runtime by tier.
- `RelicEmblem` (`MeshInstance3D`, authored sphere + emissive material, hidden by default, upright under
  the root).
- `Label` (`Label3D` with the font, size, outline, billboard and depth settings authored).

`pickup.gd` uses `@onready` node references; `_ready()` applies relic colour to the emblem material,
the visual's collider size/emblem heights, and chest yaw/tilt. Behaviour logic is unchanged.
`Pickups._spawn()` instantiates `pickup.tscn`; `Pickups.lay()` proxies instantiate the chest scene directly.

### `game/debug/relic_pedestal.tscn` (new)

Inherited from `pickup.tscn` with `relic_pedestal.gd` on the root and a baked `Plinth` mesh; white room
instantiates it instead of constructing `RelicPedestal.new()` in code.

## Constraints

- No new asset dependencies; existing `.fbx`, palette texture, font, and particle meshes/resources are reused.
