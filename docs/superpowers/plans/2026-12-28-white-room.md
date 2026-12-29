# White Room Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (or superpowers:subagent-driven-development) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a standalone white-room debug scene with a superflat white voxel floor, two large white walls, a sunken water pond, and reusable pedestals for all 38 relics.

**Architecture:** Reuse `CityWorld` with a new `flat_room` flag that skips city generation and builds the white room's voxel geometry instead. Reuse `Pickup` via a small `RelicPedestal` subclass that grants stacks without disappearing. A dedicated `white_room.tscn` controller wires the player, HUD, lighting, and reset key.

**Tech Stack:** Godot 4.8, GDScript, `dk_voxel` `VoxelWorld` boxes/digs.

**Spec:** `docs/superpowers/specs/2026-12-28-white-room-design.md`

## Global Constraints

- **No tests are allowed in this repository** (`AGENTS.md`). Do not create, restore, or run tests, and do not add a `tests/` directory. Verification is running the scene headlessly and checking for script/runtime errors.
- Normal game behavior must stay unchanged when `flat_room` is false.
- Room constants from the spec: floor `x,z ∈ [-60, 60]`, top `y = 0`, bottom `y = -8`; back wall `x ∈ [-50, 50]`, `y ∈ [0,24]`, front face `z = -46`, thickness `2`; shoot wall `x ∈ [-30,30]`, `y ∈ [0,24]`, centered `z = 36`, thickness `2`; pond `x ∈ [-45,-25]`, `z ∈ [5,25]`, floor `y = -6`, flood level `y = -2`.
- Pedestal rows: starter `z = -38`, common `z = -34`, uncommon `z = -30`, rare `z = -26`, chaotic `z = -22`; spacing `2.4 m`, centered on `x = 0`.
- White voxels use `Mat.FOUNDATION` with hardness `255` and a pure-white flat look; other material defs keep their city behavior.
- Player spawns at `(0, 0.5, 0)` facing the pedestal rows; F5 reloads the scene.

## Review Focus

- Entering the white room before the edited floor chunks have collision: the player must stay held still until the spawn area is solid, then activate without falling through.
- Pressing `E` repeatedly on a pedestal: each press adds one stack and the pedestal stays present; labels and prompts remain valid.
- Walking into the pond: water sits at `y = -2`, the pond bottom at `y = -6`, and the player can swim/climb out; the flat ground stays dry.
- Shooting the separate wall: the wall has collision at its front face, is not destroyed by ordinary spray, and is reachable from the spawn lane.
- Loading the normal `main.tscn`: `flat_room` defaults false and city generation still runs exactly as before.

---

### Task 1: Flat-room support in `CityWorld`

**Files:**
- Modify: `game/world/city_world.gd`

**Interfaces:**
- Produces: `@export var flat_room := false`; when true, `_ready()` calls `_ready_flat_room()` and emits the existing `ready_to_play` signal after the spawn area is solid.
- Produces: helper `_flat_material_set() -> VoxelMaterialSet` and `_build_flat_room() -> void`.

- [ ] **Step 1: Add the flag and branch in `_ready()`**

At the top of the class add:

```gdscript
@export var flat_room := false ## debug room: skip city generation, build a white test arena instead
```

In `_ready()`, before the existing seed/generator logic:

```gdscript
if flat_room:
    _ready_flat_room()
    return
```

- [ ] **Step 2: Implement `_ready_flat_room()`**

It must:
1. `add_to_group(&"city")` and `world.add_to_group(&"dk_world")`.
2. Set `world.generator = null`, `world.far_levels = 0`, `world.material_set = _flat_material_set()`, `world.cell_size = 0.5`, then call `world.reset()`.
3. Call `_build_flat_room()`.
4. Set `flood.level = -2.0` and `flood.harmful = false`.
5. Add the same rule nodes as the city path: `[ContactRules, Magnet, Sight, OilSplatter]`, each with `city = self`.
6. Set `ready_box = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))`, `visible_ready_box = AABB()`, then call `_wait_ready()`.
7. Call `_build_look()` only when `DisplayServer.get_name() != "headless"` and `world_environment.compositor` exists (same guard as the normal path).

Do **not** run `landmarks.lay()`, `pickups.lay()`, flotsam, or the city generator in this path.

- [ ] **Step 3: Implement `_flat_material_set()`**

Build a fresh `VoxelMaterialSet` whose defs are the city's defs except `Mat.FOUNDATION` is replaced with a pure-white def:

- Copy `Mat.set_().materials` into a typed array.
- Make a duplicate of the Foundation def.
- Set `name = "White Room"`, `color_a = Color.WHITE`, `color_b = Color.WHITE`, `hardness = 255`, `inner_material = -1`, `albedo` to a 2×2 white `ImageTexture`, `normal = null`, `roughness_map = null`, `ao_map = null`, `roughness = 1.0`, `pattern_scale = 0.01`.
- Create a `VoxelMaterialSet`, assign the copied defs, return it.

- [ ] **Step 4: Implement `_build_flat_room()`**

Use exact boxes/digs:

```gdscript
world.build_box(Transform3D(Basis(), Vector3(0, -4, 0)), Vector3(60, 4, 60), Mat.FOUNDATION, true)
world.build_box(Transform3D(Basis(), Vector3(0, 12, -47)), Vector3(50, 12, 1), Mat.FOUNDATION, true)
world.build_box(Transform3D(Basis(), Vector3(0, 12, 36)), Vector3(30, 12, 1), Mat.FOUNDATION, true)
world.dig_box(Transform3D(Basis(), Vector3(-35, -2.5, 15)), Vector3(10, 3.5, 10), 255, true)
```

The floor slab spans `x,z ∈ [-60,60]`, `y ∈ [-8,0]`; the back wall front face is `z = -46`; the shoot wall spans `z ∈ [35,37]`; the pond pit spans `x ∈ [-45,-25]`, `z ∈ [5,25]`, `y ∈ [-6,1]` clearing the top opening while leaving the floor below `y = -6`.

- [ ] **Step 5: Commit**

```bash
git add game/world/city_world.gd
git commit -m "feat(debug): flat room world support"
```

---

### Task 2: Reusable relic pedestal

**Files:**
- Create: `game/debug/relic_pedestal.gd`

**Interfaces:**
- `class_name RelicPedestal extends Pickup`
- Overrides `take(p: Player) -> void` so the pickup stays in the tree and grants one stack.
- `_ready()` builds a white plinth below the pickup origin.

- [ ] **Step 1: Write `relic_pedestal.gd`**

```gdscript
class_name RelicPedestal
extends Pickup
## A white-room pedestal: the normal relic look and label, but taking it grants a stack and leaves it in place.

const PLINTH_HEIGHT := 0.4
const PLINTH_RADIUS := 0.48


func _ready() -> void:
    super._ready()
    var plinth := MeshInstance3D.new()
    plinth.name = &"Plinth"
    var mesh := CylinderMesh.new()
    mesh.top_radius = PLINTH_RADIUS
    mesh.bottom_radius = PLINTH_RADIUS + 0.04
    mesh.height = PLINTH_HEIGHT
    mesh.radial_segments = 16
    mesh.rings = 1
    plinth.mesh = mesh
    plinth.position.y = -PLINTH_HEIGHT * 0.5
    var look := StandardMaterial3D.new()
    look.albedo_color = Color(0.94, 0.94, 0.94)
    look.roughness = 0.85
    plinth.material_override = look
    add_child(plinth)


func take(p: Player) -> void:
    p.sprayer.relics.add(value)
```

The pedestal node sits at `y = PLINTH_HEIGHT`, so the plinth occupies `y = 0..0.4` above the floor while the relic visual starts at the top.

- [ ] **Step 2: Commit**

```bash
git add game/debug/relic_pedestal.gd
git commit -m "feat(debug): reusable relic pedestal"
```

---

### Task 3: White room scene and controller

**Files:**
- Create: `game/debug/white_room.gd`
- Create: `game/debug/white_room.tscn`

**Interfaces:**
- `WhiteRoom` root script owns styling, pedestal layout, HUD, player activation, and F5 reload.
- Scene children: `City` (instance of `city_world.tscn` with `flat_room = true`), `Player` (instance of `player.tscn`), `Creative` (instance of `creative.tscn`).

- [ ] **Step 1: Create `white_room.gd`**

```gdscript
extends Node3D
## Standalone white test room: superflat floor, two walls, a pond, and every relic on reusable pedestals.

const TIER_ROWS := {&"common": -34.0, &"uncommon": -30.0, &"rare": -26.0, &"chaotic": -22.0}
const STARTER_ROW := -38.0
const ROW_SPACING := 2.4
const PEDESTAL_Y := 0.4
const SPAWN := Vector3(0, 1.0, 0)
const LOOK_AT := Vector3(0, 1.4, -30)

@onready var city: CityWorld = $City
@onready var player: Player = $Player


func _ready() -> void:
    _style_room()
    player.city = city
    player.position = SPAWN
    city.ready_to_play.connect(_start)
    _place_pedestals()
    _add_hud()
    _add_help()


func _unhandled_input(e: InputEvent) -> void:
    if e.is_action_pressed(&"restart"):
        get_tree().reload_current_scene()


func _start() -> void:
    player.look_at_point(LOOK_AT)
    player.active = true


func _style_room() -> void:
    var env := city.environment
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0.94, 0.96, 0.98)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color.WHITE
    env.ambient_light_energy = 1.2
    env.fog_enabled = false
    city.sun.light_color = Color.WHITE
    city.sun.light_energy = 1.25


func _place_pedestals() -> void:
    var ids := Relics.ids()
    var starter: Array[StringName] = []
    var by_tier := {&"common": [], &"uncommon": [], &"rare": [], &"chaotic": []}
    for id: StringName in ids:
        if id == &"bloody_burn":
            starter.append(id)
        else:
            by_tier[Relics.make(id).tier()].append(id)
    _place_row(starter, STARTER_ROW)
    for tier: StringName in TIER_ROWS:
        _place_row(by_tier[tier], TIER_ROWS[tier])


func _place_row(ids: Array, z: float) -> void:
    var n := ids.size()
    for i in n:
        var id: StringName = ids[i]
        var pedestal := RelicPedestal.new()
        pedestal.what = &"relic"
        pedestal.value = id
        pedestal.position = Vector3((i - (n - 1) * 0.5) * ROW_SPACING, PEDESTAL_Y, z)
        add_child(pedestal)


func _add_hud() -> void:
    var hud: Node = load("res://game/ui/hud.tscn").instantiate()
    hud.player = player
    add_child(hud)


func _add_help() -> void:
    var layer := CanvasLayer.new()
    layer.layer = 60
    add_child(layer)
    var label := Label.new()
    label.text = "WHITE ROOM   E: take relic   F1: creative   F5: reset"
    label.position = Vector2(16, 14)
    label.add_theme_color_override(&"font_color", Color(0.18, 0.18, 0.2))
    label.add_theme_font_size_override(&"font_size", 16)
    layer.add_child(label)
```

- [ ] **Step 2: Create `white_room.tscn`**

Use instances of the existing scenes and set `flat_room = true` on `City`:

```ini
[gd_scene load_steps=5 format=3]

[ext_resource type="Script" path="res://game/debug/white_room.gd" id="1"]
[ext_resource type="PackedScene" path="res://game/world/city_world.tscn" id="2"]
[ext_resource type="PackedScene" path="res://game/player/player.tscn" id="3"]
[ext_resource type="PackedScene" path="res://game/debug/creative.tscn" id="4"]

[node name="WhiteRoom" type="Node3D"]
script = ExtResource("1")

[node name="City" parent="." instance=ExtResource("2")]
flat_room = true

[node name="Player" parent="." instance=ExtResource("3")]

[node name="Creative" parent="." instance=ExtResource("4")]
```

- [ ] **Step 3: Commit**

```bash
git add game/debug/white_room.gd game/debug/white_room.tscn
git commit -m "feat(debug): standalone white room scene"
```

---

### Task 4: Run and verify the room

**Files:**
- Verify only; commit any fixes from this step.

- [ ] **Step 1: Run the white room headlessly**

Run:

```bash
godot --headless --path . --quit-after 4 res://game/debug/white_room.tscn
```

Expected: exits cleanly with no GDScript parse errors, missing node/resource errors, or `VoxelWorld` errors. If the floor readiness wait or a node path is wrong, fix it in the owning file and rerun.

- [ ] **Step 2: Verify the normal main scene still parses and starts**

Run:

```bash
godot --headless --path . --quit-after 4 res://game/main.tscn
```

Expected: no new script or scene errors caused by the `flat_room` branch; the normal city path still runs.

- [ ] **Step 3: Check the room constants against the spec**

Confirm in the diff that the floor bounds, both wall positions/heights, pond pit, flood level `-2`, pedestal rows, spawn point, reusable `take()`, HUD, creative node, and F5 handling match the spec. Fix any mismatch.

- [ ] **Step 4: Commit any fixes**

```bash
git add game/world/city_world.gd game/debug/relic_pedestal.gd game/debug/white_room.gd game/debug/white_room.tscn
git commit -m "fix(debug): white room runtime fixes"
```

Only commit if Step 1–3 produced changes; otherwise skip.
