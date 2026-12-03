# Modal Interactions & Nintendo-Style Reticle Hints Design

**Date:** 2026-12-03  
**Scope:** Small-to-medium feature (input unification + HUD prompt system)

## Intent & Why

Currently, the player controls feel unintuitive because 15 separate non-movement action bindings are spread across the keyboard and mouse (`LMB`, `RMB`, `MMB`, `Wheel`, `Q`, `E`, `R`, `F`, `G`, `V`, `X`, `C`, `Z`, `1`, `2`), most of which sit idle half the time, while only one action (`G  glue`) has an on-screen hint — rendered as plain, undecorated text in [hud.tscn](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/hud.tscn).

We want interactions to feel immediately readable in the spirit of Nintendo's *Tears of the Kingdom* / *Breath of the Wild*:
1. Unify all existing abilities onto a small, comfortable, context-modal keyset where keys cleanly change role between **Hands Empty** and **Holding (UltraHand)**.
2. Replace the plain-text hint with styled reticle-adjacent prompt pills capped strictly at **at most 2 prompts at once**, keeping common default actions out of the way so the viewport stays calm and legible.

## Goals, Non-Goals, and Anti-Goals

### Goals
- Keep every existing gameplay ability (grab, drop, throw, push/pull, 4-way 45° rotate, glue/anchor, unbond/detach, tear slab, tear ball, cut loose fragment, open crate, equip backpack, toggle device, pocket, drop slot, switch slot, bucket fill/splash).
- Consolidate non-movement bindings onto 7 intuitive inputs (`LMB`, `RMB`, `Scroll`, `E`, `F`, `Q`, `R`, plus `1`–`5` direct slot keys).
- Render crisp, Nintendo-style rounded pills with keycap/mouse badges beside the crosshair, strictly capped at **2 pills maximum**.
- Show a clean radial progress ring around the crosshair while holding to tear, with no text pill clutter.
- Keep the HUD guaranteed in sync with actual input behavior via a single source of truth on `Player`.

### Non-Goals
- Gamepad / controller support (all bindings in `project.godot` remain keyboard + mouse).
- Tutorial / onboarding banners, control-legend overlays, or first-use fade-out tracking (common actions are permanently hidden from the HUD).
- Reworking the inventory slot bar beyond keeping it compatible with `Scroll` and `1`–`5` slot selection.
- Touching `addons/tk_build` or `addons/dk_voxel` internals.

### Anti-Goals
- **HUD clutter:** Showing more than 2 prompt pills at once, adding a permanent bottom control strip or corner legend card, or displaying always-obvious defaults (`Grab`, `Drop`, `Throw`, `Tear`, `Push/Pull`, `Drop slot`).
- **Lying prompts:** Showing a prompt for an action that does nothing when pressed (e.g., `Pocket` when slots are full or the part is bonded, `Turn On` on a burned-out device, or `Glue` when `immovable`).
- **Breaking headless tests:** Existing tests (`tests/test_hand.gd`, `tests/test_items.gd`, `tests/test_player.gd`, etc.) call public methods (`grab()`, `pull()`, `add()`, `take()`, `interact()`) directly and must keep passing without rewiring.

## Constraints

- Godot 4.7 Forward Plus, GDScript, following the project's concise, flat script style.
- `Player` movement (`WASD`) is driven by `player.intent` in `game/player/player.gd` and also read by `SteeringStick` when seated; holding `R` to rotate a held object must pause walking (`intent.move = Vector2.ZERO`) without interfering with tests that set `player.intent` directly.
- `GameHand` (`addons/tk_build/hand/ultra_hand.gd` subclass) has `max_grab_distance = 30.0`, `Backpack.REACH = 3.0`, and `TearTool.REACH = 4.0`. The single crosshair raycast must respect each action's reach.
- `Backpack.pocketable(city, n)` already guarantees a bonded part is never pocketable, so `F` cleanly handles both **Pocket** (unbonded) and **Detach** (bonded) with zero conflict.

## Approaches

### 1. Central `Interaction` Router on `Player` (Chosen)
Add a single script `game/player/interaction.gd` as a child node of `Player` (`game/player/player.tscn`). It owns the single crosshair raycast, tracks the current interaction mode (`EMPTY`, `HOLDING`, `ROTATING`), routes all unified modal inputs to the existing public methods on `GameHand`, `Backpack`, `TearTool`, and `Player`, and exposes:
- `prompts() -> Array[Dictionary]` (at most 2 items, each `{key: String, label: String, accent: StringName}`)
- `tear_progress: float` (`0.0..1.0`, `0.0` when not tearing)
- `is_rotating() -> bool`

`game/ui/hud.gd` becomes a pure renderer of those two outputs.

- **Pros:** Single source of truth so prompts can never disagree with key behavior; eliminates duplicate raycasts across 4 scripts; keeps `GameHand`, `Backpack`, and `TearTool` public APIs untouched for tests.
- **Cons:** Moves `_unhandled_input` (and TearTool's hold-input loop) out of `game_hand.gd`, `backpack.gd`, and `tear_tool.gd` into `interaction.gd`.

### 2. Distributed Input Handlers + HUD Poller (Rejected)
Keep `_unhandled_input` split across `game_hand.gd`, `backpack.gd`, `tear_tool.gd`, and `player.gd` with cross-checks (`if hand.is_holding()`, `if is_rotating()`), and have `hud.gd` independently raycast and poll state each frame.

- **Pros:** No new script under `Player`.
- **Cons:** Modal priority rules and raycasts get duplicated across 5 files; easy for HUD hints and real key behavior to drift apart.

*(A full `Interactable` component hierarchy on world objects was also considered and dropped: overkill for this repo's flat scripts and would couple `addons/tk_build` devices to game UI.)*

## Decided Design

### 1. Modal Keymap (`project.godot`)

Replace the old fragmented actions with clean semantic actions:

| Action | Binding | Hands Empty | Holding (`GameHand`) |
|---|---|---|---|
| `primary` | `LMB` | Aimed at grabbable `RigidBody3D` (within `hand.max_grab_distance`): **Grab** (press). Otherwise aimed at tearable terrain (within `TearTool.REACH`): **Tear slab** (hold). | **Drop / Release** (press). |
| `secondary` | `RMB` | Active slot is `Bucket`: **Fill** (empty) / **Splash** (full) (press). Otherwise aimed at tearable terrain or loose fragment (within `TearTool.REACH`): **Tear ball** on terrain / **Cut** on fragment (hold). | **Throw** (press; ignored on Core). |
| `interact` | `E` | Within `Backpack.REACH`: **Open** crate, **Equip** backpack, or **Turn On / Turn Off** device. | **Glue / Anchor** (when `hand.get_bond_candidate()` is non-empty and not `immovable`). |
| `pocket_detach` | `F` | Within `Backpack.REACH`: **Pocket** aimed item (if `pocketable` & free slot). | If held part has bonds: **Detach** (`hand.unbond()`). Else if `pocketable` & free slot: **Pocket** held item. |
| `drop_slot` | `Q` | Take out / drop active slot item (`backpack.take(active)`). | *(no-op)* |
| `rotate_hold` | `R` | *(no-op)* | Hold `R` to enter rotate mode: pauses walking (`WASD` stops moving player); tapping `A`/`D` snaps yaw ±45°, tapping `W`/`S` snaps pitch ±45° via `hand.rotate_held(...)`. |
| `scroll_up` / `scroll_down` | `Wheel Up` / `Wheel Down` | Switch active slot (prev / next). | Push (`+0.5m`) / Pull (`-0.5m`) held object (`hand.adjust_distance`). |
| `slot_1` .. `slot_5` | Keys `1`–`5` | Directly select slot index `0..4` (clamped/ignored if index >= `backpack.slots.size()`). | *(no-op or allowed — builder's call; allowed only when hands empty is cleanest)* |

Notes on edge cases:
- **LMB Grab vs. Tear slab:** On `primary` press while hands empty, check if the crosshair hit (up to `hand.max_grab_distance`) is a `RigidBody3D` that can be grabbed (a valid `bonds.part_from_hit(...)` without `tk_no_grab`). If yes, call `hand.grab()` immediately (which also flashes red if `GameHand` refuses it for support/Core rules). If no, begin holding to tear a slab if the hit is within `TearTool.REACH` on tearable voxel terrain (not a `RigidBody3D` and `TearTool.pull_seconds(material) >= 0`).
- **RMB Bucket vs. Tear ball / Cut:** When `backpack.active_is(&"bucket")`, `secondary` press uses the bucket (fill if empty, splash if full), matching existing behavior. Otherwise, holding `secondary` within `TearTool.REACH` tears a ball on voxel terrain or cuts a loose fragment (using `TearTool.pull(..., false)`).
- **Holding `R` (Rotate mode):** Only active while `hand.is_holding()` and `Input.is_action_pressed(&"rotate_hold")`. While active, `player.gd` zeros `intent.move` for local input so the player stands still while rotating, and `move_left`/`move_right`/`move_forward`/`move_back` press events trigger `hand.rotate_held(Vector3.UP, ±1)` and `hand.rotate_held(Vector3.RIGHT, ±1)`. Releasing `hand` exits rotate mode immediately.
- **Keep `restart` (`F5`) and movement (`WASD`, `Space`, `Shift`, `Ctrl`) unchanged.**

### 2. Reticle Prompt Rules (Strictly Max 2 Pills, Common Actions Hidden)

Common actions (`Grab`, `Drop`, `Throw`, `Tear slab/ball`, `Push/Pull`, `Drop slot`, `Switch slot`, `Climb/Swim/Dismount`) are **always hidden**.

`Interaction.prompts()` returns at most **2** entries in strict priority order:

**While Holding (`hand.is_holding()`):**
1. If rotating (`is_rotating()`):
   - `[ {key: "WASD", label: "Rotate", accent: &""} ]` (1 pill — takes over while `R` is held).
2. Otherwise, collect up to 2 in priority order:
   - **Glue / Anchor** (if `not hand.immovable` and `not hand.get_bond_candidate().is_empty()`):
     `{key: "E", label: "Anchor" if candidate.anchor else "Glue", accent: &"glue"}`
   - **Detach** (if `not city.bonds.get_bonds(hand.part).is_empty()`):
     `{key: "F", label: "Detach", accent: &""}`
   - **Pocket** (else if `Backpack.pocketable(city, hand.part)` and `backpack.slots.has(null)`):
     `{key: "F", label: "Pocket", accent: &""}`
   - **Rotate** (if fewer than 2 pills so far and `not hand.immovable`):
     `{key: "R", label: "Rotate", accent: &""}`

**While Hands Empty (and `player.active` and `player.state != Player.DOWN`):**
Collect up to 2 in priority order from the aimed target within `Backpack.REACH`:
1. **Interact (`E`)**:
   - Aimed node has method `open` (crate): `{key: "E", label: "Open", accent: &""}`
   - Aimed node in group `backpack_item`: `{key: "E", label: "Equip", accent: &""}`
   - Aimed node has a non-burned-out `TkDevice` child: `{key: "E", label: "Turn Off" if any_active else "Turn On", accent: &""}`
2. **Pocket (`F`)**:
   - Aimed node is `Backpack.pocketable(city, n)` and `backpack.slots.has(null)`:
     `{key: "F", label: "Pocket", accent: &""}`
3. **Bucket (`RMB`)** (only if fewer than 2 pills so far and `backpack.active_is(&"bucket")`):
   - If bucket is empty and flood water is within reach ahead (`city.flood.depth_at(ahead + Vector3.DOWN) > 0.0`):
     `{key: "RMB", label: "Fill", accent: &""}`
   - Else if bucket is full:
     `{key: "RMB", label: "Splash", accent: &""}`

When holding `LMB` or `RMB` to tear, `tear_progress` ramps smoothly from `0.0` to `1.0` (`_held / need`, clamped) and resets to `0.0` on completion or release; no tear text pill is shown.

### 3. Nintendo-Style Visual Presentation (`game/ui/hud.tscn` + `game/ui/hud.gd`)

- **Reticle Stack:** Positioned just to the right of the center crosshair (slightly further right when holding an object so it clears the held mesh). Vertical `VBoxContainer` holding at most 2 pill panels (reused/pooled or toggled visible — no per-frame node allocation).
- **Pill Styling:** Rounded dark translucent `PanelContainer` (`StyleBoxFlat` with pill corner radius, subtle light border, soft drop shadow).
  - First pill = primary size; second pill = slightly subtler opacity/scale.
  - `&"glue"` accent = deep emerald tint with bright mint border/glow (matching TotK Ultrahand green).
- **Keycap Badge:** Rounded white-to-light-gray keycap (`StyleBoxFlat` with subtle bottom lip) with dark bold key text (`E`, `F`, `R`, `WASD`), or a clean custom-drawn / vector mouse icon for `RMB` (right-button highlighted).
- **Tear Progress Ring:** A lightweight custom `Control` centered on the crosshair using `_draw()` (`draw_arc`) — dark translucent track + crisp white progress arc, visible only while `tear_progress > 0.0`.
- **Existing `Hint` label removed** and replaced by the reticle stack. Existing `Crosshair` and `Slots` remain.

## What's Left to the Builder

- Exact pixel offsets, font sizes, padding, corner radii, and colors for the `StyleBoxFlat` pills and keycaps (guided by the approved Option B visual direction).
- Whether `1`–`5` slot keys are ignored while holding or allowed while holding.
- Whether `RMB` badge uses a custom `_draw()` mouse silhouette Control or a styled keycap badge (custom `_draw()` mouse silhouette is preferred for the Nintendo feel, and is ~20 lines of GDScript).
- Subtle fade/scale polish on pill appearance/disappearance (optional, must stay snappy and zero-latency).
- Cleanup of old unused input actions in `project.godot` (confirming no other scene or debug script references them — `creative.gd` should be checked).
