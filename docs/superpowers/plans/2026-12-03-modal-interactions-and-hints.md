# Modal Interactions & Nintendo-Style Reticle Hints Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Unify the 15 fragmented non-movement bindings onto a 7-input Nintendo-style modal keyset via a central `Interaction` router on `Player`, and replace the plain-text `G  glue` label with styled reticle-adjacent prompt pills (strictly max 2 at once) plus a radial tear progress ring.

**Architecture:** A new `Interaction` node (`game/player/interaction.gd`) under `Player` owns the single crosshair raycast, resolves the active mode (`empty`, `holding`, `rotating`), routes modal inputs to the existing public methods on `GameHand`, `Backpack`, `TearTool`, and `Player`, and exposes `prompts()` (max 2 items) and `tear_progress` (`0..1`). `game/ui/hud.gd` becomes a pure renderer delegating to two focused UI controls: `ReticlePrompts` (2 pooled rounded pills with keycap/mouse badges) and `TearRing` (radial `draw_arc` progress ring).

**Tech Stack:** Godot 4.7 (Forward Plus), GDScript, headless test runner (`tests/run.sh`).

**Spec:** [docs/superpowers/specs/2026-12-03-modal-interactions-and-hints-design.md](file:///home/jeremy/Development/Godot/flooded-city-tower/docs/superpowers/specs/2026-12-03-modal-interactions-and-hints-design.md)

## Global Constraints

- Keyboard + mouse only (`project.godot` input map); no gamepad bindings.
- Existing public methods on `GameHand` (`grab`, `release`, `throw`, `bond`, `unbond`, `rotate_held`, `adjust_distance`), `Backpack` (`add`, `take`, `interact`, `set_pack`, `pocketable`), and `TearTool` (`pull_seconds`, `pull`) remain intact so all existing tests pass unmodified.
- Do not modify `addons/tk_build` or `addons/dk_voxel`.
- Strictly **at most 2 prompt pills** visible at once; common actions (`Grab`, `Drop`, `Throw`, `Tear`, `Push/Pull`, `Drop slot`, `Switch slot`, `Climb/Swim/Dismount`) are permanently hidden.
- No per-frame Control allocation in the HUD.

## Review Focus

1. **LMB on `tk_no_grab` RigidBody3D or distant (>4m) terrain:** Pressing/holding `primary` on a `tk_no_grab` body or terrain beyond `TearTool.REACH` (4.0m) must not start tearing (tested in Task 1).
2. **Release / DOWN while `R` (`rotate_hold`) is held:** `Interaction.is_rotating()` must immediately become `false` when `hand.is_holding()` becomes `false` so `WASD` movement never stays frozen (tested in Task 1).
3. **Immovable held build (`hand.immovable == true`):** Must suppress `E Glue`/`E Anchor` and `R Rotate` prompts, while still allowing `F Detach` when bonded (tested in Task 2).
4. **Burned-out device (`wear >= durability`) or multi-device part:** Burned-out device must not show `E Turn On`; any active non-burned-out device on a part shows `E Turn Off` (tested in Task 2).
5. **Bonded small fragment & rapid 0/1/2 pill transitions:** A bonded small fragment must show `F Detach` (never `F Pocket`); switching between 0, 1, and 2 prompts must reuse pooled pills without growing child count (tested in Task 2 and Task 3).

---

### Task 1: Unified Input Map & `Interaction` Modal Router

**Files:**
- Modify: `project.godot:60-139`
- Create: `game/player/interaction.gd`
- Modify: `game/player/player.tscn`
- Modify: `game/player/player.gd:50-55,181-190`
- Modify: `game/player/game_hand.gd:44-61`
- Modify: `game/player/backpack.gd:130-167`
- Modify: `game/player/tear_tool.gd:52-72`
- Test: `tests/test_interaction.gd`

**Interfaces:**
- Consumes: `GameHand` (`grab`, `release`, `throw`, `bond`, `unbond`, `rotate_held`, `adjust_distance`, `is_holding`, `get_held`, `get_bond_candidate`, `max_grab_distance`, `immovable`, `part`), `Backpack` (`add`, `take`, `interact`, `active_is`, `pocketable`, `slots`, `active`, `REACH`), `TearTool` (`pull_seconds`, `pull`, `REACH`).
- Produces:
  - `project.godot` input actions: `primary` (`LMB`), `secondary` (`RMB`), `interact` (`E`), `pocket_detach` (`F`), `drop_slot` (`Q`), `rotate_hold` (`R`), `scroll_up` (`Wheel Up`), `scroll_down` (`Wheel Down`), `slot_1`..`slot_5` (`1`..`5`).
  - `Backpack.select_slot(i: int) -> void`, `Backpack.cycle_slot(delta: int) -> void`, `Backpack.use_bucket() -> bool`.
  - `TearTool.step_hold(dt: float, holding: bool, slab: bool, hit: Dictionary) -> float`, `TearTool.reset_hold() -> void`.
  - `Player.interaction: Interaction` (`@onready var interaction: Interaction = $Interaction`).
  - `Interaction` (`class_name Interaction`):
    - `var player: Player`
    - `var tear_progress: float = 0.0`
    - `func refresh_aim() -> void`
    - `func is_rotating() -> bool`
    - `func set_rotating(on: bool) -> void` (also updated from `rotate_hold` input)
    - `func handle_action(action: StringName, pressed: bool = true) -> bool`

- [ ] **Step 1: Write the failing test in `tests/test_interaction.gd`**

Create `tests/test_interaction.gd` extending `TestLib` asserting:
- Input map has `primary`, `secondary`, `interact`, `pocket_detach`, `drop_slot`, `rotate_hold`, `scroll_up`, `scroll_down`, `slot_1`..`slot_5` and no longer has `hand_grab`, `hand_bond`, `use_tool`, `pocket`, `drop`.
- `p.interaction` is an `Interaction` node.
- **Hands empty:**
  - Aiming at a grabbable box + `handle_action(&"primary")` grabs it (`hand.is_holding()`).
  - Aiming at a `tk_no_grab` box + `handle_action(&"primary")` does not grab and does not start tearing (`tear_progress == 0.0`).
  - Aiming at timber terrain within 4m and holding primary via `TearTool.step_hold(...)` ramps `tear_progress` in `(0, 1]` and tears a slab; aiming at terrain > 4m away keeps `tear_progress == 0.0`.
  - `handle_action(&"scroll_down")` / `handle_action(&"scroll_up")` and `handle_action(&"slot_2")` switch `backpack.active`; `handle_action(&"drop_slot")` takes out the active slot.
  - Aiming at a crate within 3m + `handle_action(&"interact")` opens it; aiming at a pocketable device + `handle_action(&"pocket_detach")` pockets it.
  - With a bucket in active slot, `handle_action(&"secondary")` calls `backpack.use_bucket()` (fills from flood, then splashes).
- **Holding:**
  - `handle_action(&"primary")` releases (`not hand.is_holding()`).
  - `handle_action(&"secondary")` throws (sets non-zero velocity on a box; leaves Core velocity zero).
  - `handle_action(&"scroll_up")` / `handle_action(&"scroll_down")` adjusts `hand.hold_distance` by `+0.5` / `-0.5`.
  - `handle_action(&"interact")` bonds when a bond candidate is in reach.
  - `handle_action(&"pocket_detach")` unbonds when the held part is bonded, and pockets when unbonded & pocketable.
  - Holding `rotate_hold` (`set_rotating(true)`): `is_rotating()` is `true`; `handle_action(&"move_left")` / `handle_action(&"move_forward")` rotates `hand.hold_rel`; while rotating, local movement is zeroed; releasing the held object (`hand.release()`) makes `is_rotating()` immediately `false`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh interaction`
Expected: FAIL (`interaction` / `Interaction` class or actions not defined).

- [ ] **Step 3: Update `project.godot` input map**

Replace `hand_grab`, `hand_throw`, `hand_push`, `hand_pull`, `hand_yaw_left`, `hand_yaw_right`, `hand_pitch_up`, `hand_pitch_down`, `hand_bond`, `hand_unbond`, `use_tool`, `slot_prev`, `slot_next`, `pocket`, `drop`, `interact` with:
- `primary` (Mouse Button 1 / LMB)
- `secondary` (Mouse Button 2 / RMB)
- `scroll_up` (Mouse Button 4 / Wheel Up)
- `scroll_down` (Mouse Button 5 / Wheel Down)
- `interact` (Key E, physical_keycode 69)
- `pocket_detach` (Key F, physical_keycode 70)
- `drop_slot` (Key Q, physical_keycode 81)
- `rotate_hold` (Key R, physical_keycode 82)
- `slot_1`..`slot_5` (Keys 1..5, physical_keycodes 49..53)

Keep `move_*`, `jump`, `sprint`, `dive`, `restart` unchanged.

- [ ] **Step 4: Extract clean helpers and remove duplicate input handlers in `game_hand.gd`, `backpack.gd`, `tear_tool.gd`, and `player.gd`**

- `game/player/game_hand.gd`: remove `_unhandled_input(e)` (keep all public methods intact).
- `game/player/backpack.gd`: remove `_unhandled_input(e)`; add `select_slot(i: int) -> void`, `cycle_slot(delta: int) -> void`, and `use_bucket() -> bool` (moves the bucket fill/splash logic out of `_unhandled_input`).
- `game/player/tear_tool.gd`: replace `_physics_process(dt)` with `step_hold(dt: float, holding: bool, slab: bool, hit: Dictionary) -> float` and `reset_hold() -> void`. `step_hold` checks `hit` is non-empty and within `REACH`; on a `RigidBody3D` (cut) `need = 0.3`, on voxel terrain `need = pull_seconds(vox.material)`; returns `clampf(_held / need, 0.0, 1.0)` when `need > 0.0 and _held > 0.0`, and triggers `pull(hit.position, hit.normal, slab)` once `_held >= need` (setting `_held = -10.0` until release so it fires once per hold).
- `game/player/player.gd`: add `@onready var interaction: Interaction = $Interaction`; in `_physics_process`, if `is_local` and `interaction and interaction.is_rotating()`, set `intent.move = Vector2.ZERO`.

- [ ] **Step 5: Implement `game/player/interaction.gd` and wire into `game/player/player.tscn`**

Implement `class_name Interaction extends Node`:
- Holds single `_aim: Dictionary` updated each `_physics_process` via `refresh_aim()` (raycast from `camera.global_position` forward `hand.max_grab_distance`, excluding `player.get_rid()`).
- Tracks `_rotating := false` and `_primary_tearing := false` / `_secondary_tearing := false` so holding `LMB` after grabbing never accidentally tears, and holding `LMB` on a `tk_no_grab` body never tears.
- `is_rotating() -> bool`: returns `_rotating and player.hand != null and player.hand.is_holding() and not player.hand.immovable`.
- `handle_action(action: StringName, pressed: bool = true) -> bool`: routes every modal action per the spec table (`primary`, `secondary`, `interact`, `pocket_detach`, `drop_slot`, `rotate_hold`, `scroll_up`, `scroll_down`, `slot_1`..`slot_5`, and `move_left`/`move_right`/`move_forward`/`move_back` when `is_rotating()`).
- `_unhandled_input(e)`: gates on `player.is_local and player.active and player.state != Player.DOWN and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED`, forwards matching action presses/releases to `handle_action`.
- `_physics_process(dt)`: calls `refresh_aim()`; if hands empty and `player.is_local and player.active and player.state != Player.DOWN`, drives `player.tear_tool.step_hold(...)` while `_primary_tearing` (slab on terrain only) or `_secondary_tearing` (ball on terrain / cut on fragment) is held, storing the returned `0..1` value in `tear_progress`. Resets tear hold when holding an object or button released.
- Add `[node name="Interaction" type="Node" parent="."]` with `game/player/interaction.gd` to `game/player/player.tscn`.

- [ ] **Step 6: Run tests to verify Task 1 and existing suites pass**

Run: `tests/run.sh interaction hand items player`
Expected: `0 failed` for all four suites.

- [ ] **Step 7: Commit Task 1**

```bash
git add project.godot game/player/interaction.gd game/player/player.tscn game/player/player.gd game/player/game_hand.gd game/player/backpack.gd game/player/tear_tool.gd tests/test_interaction.gd
git commit -m "feat: unify player controls into modal Interaction router"
```

---

### Task 2: Contextual Prompt Resolution on `Interaction`

**Files:**
- Modify: `game/player/interaction.gd`
- Test: `tests/test_interaction.gd`

**Interfaces:**
- Consumes: `Interaction._aim`, `Interaction.is_rotating()`, `GameHand` (`is_holding`, `immovable`, `part`, `get_bond_candidate`), `Backpack` (`REACH`, `pocketable`, `slots`, `active`, `active_is`), `TkDevice` children on aimed parts (`active`, `is_burned_out()`).
- Produces:
  - `Interaction.prompts() -> Array[Dictionary]` — returns at most 2 dictionaries of shape `{"key": String, "label": String, "accent": StringName}` (where `accent` is `&"glue"` or `&""`).

- [ ] **Step 1: Add failing prompt tests to `tests/test_interaction.gd`**

Add a `print("prompts")` section to `tests/test_interaction.gd` asserting:
- Inactive or `DOWN` player -> `prompts().is_empty()`.
- Hands empty, aiming at open air or plain terrain -> `prompts().is_empty()` (common actions Grab/Tear stay hidden).
- Aiming at a crate within 3m -> `[{key = "E", label = "Open", accent = &""}]`.
- Aiming at a `backpack_item` within 3m -> `[{key = "E", label = "Equip", accent = &""}]`.
- Aiming at a loose inactive fan within 3m (with free slot) -> 2 pills: `E Turn On` then `F Pocket`. After toggling on -> `E Turn Off` then `F Pocket`.
- Aiming at a burned-out fan (`dev.wear = dev.durability`) -> `E Turn On` is absent (only `F Pocket` if slot free).
- With full backpack slots, aiming at a loose fan -> only 1 pill (`E Turn On`), no `F Pocket`.
- With bucket active & empty near flood -> `[{key = "RMB", label = "Fill", accent = &""}]`; when full -> `[{key = "RMB", label = "Splash", accent = &""}]`; when aiming at a crate + pocketable? (crate isn't pocketable; when aiming at a fan + full bucket, still capped at 2 pills: `E Turn On` and `F Pocket`!).
- Holding an unbonded pocketable part (no bond candidate) -> 2 pills: `F Pocket`, `R Rotate`.
- Holding a bonded small part (no bond candidate) -> 2 pills: `F Detach`, `R Rotate` (never `F Pocket`!).
- Holding a bonded part near a bond candidate -> 2 pills: `E Glue` (accent `&"glue"`), `F Detach` (`R Rotate` dropped to enforce max 2).
- Holding a part near an anchor (`tk_anchor`) -> first pill is `E Anchor` (accent `&"glue"`).
- Holding while `is_rotating()` is true -> 1 pill: `WASD Rotate`.
- Holding an `immovable` bonded build -> `E Glue` and `R Rotate` are absent; `F Detach` is shown.
- In every single assertion above, `prompts().size() <= 2`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh interaction`
Expected: FAIL (`prompts()` not defined on `Interaction`).

- [ ] **Step 3: Implement `prompts() -> Array[Dictionary]` in `game/player/interaction.gd`**

Implement `prompts()` following the exact priority order in the spec:
- Guard: if `not player.active or player.state == Player.DOWN or player.city == null`, return `[]`.
- Holding branch:
  1. If `is_rotating()`: return `[_p("WASD", "Rotate")]`.
  2. If `not hand.immovable`: check `hand.get_bond_candidate()`; if non-empty, append `_p("E", "Anchor" if cand.anchor else "Glue", &"glue")`.
  3. If `not city.bonds.get_bonds(hand.part).is_empty()`: append `_p("F", "Detach")`.
  4. Else if `Backpack.pocketable(city, hand.part) and backpack.slots.has(null)`: append `_p("F", "Pocket")`.
  5. If `out.size() < 2 and not hand.immovable`: append `_p("R", "Rotate")`.
- Empty branch:
  1. Resolve aimed node within `Backpack.REACH` from `_aim`.
  2. `E` interact: crate (`has_method(&"open")` -> `"Open"`), `backpack_item` group (`"Equip"`), or non-burned-out `TkDevice` child (`"Turn Off"` if any active else `"Turn On"`).
  3. `F` pocket: if `out.size() < 2` and `Backpack.pocketable(city, n)` and `backpack.slots.has(null)` -> `_p("F", "Pocket")`.
  4. `RMB` bucket: if `out.size() < 2` and `backpack.active_is(&"bucket")`: `"Fill"` if empty and flood water ahead, `"Splash"` if full.
- Return `out.slice(0, 2)`.

- [ ] **Step 4: Run test to verify it passes**

Run: `tests/run.sh interaction`
Expected: `0 failed`.

- [ ] **Step 5: Commit Task 2**

```bash
git add game/player/interaction.gd tests/test_interaction.gd
git commit -m "feat: add max-2 contextual prompt resolution to Interaction"
```

---

### Task 3: Nintendo-Style Reticle Prompt Pills & Radial Tear Ring HUD

**Files:**
- Create: `game/ui/reticle_prompts.gd`
- Create: `game/ui/tear_ring.gd`
- Modify: `game/ui/hud.tscn`
- Modify: `game/ui/hud.gd`
- Test: `tests/test_hud.gd`

**Interfaces:**
- Consumes: `Player.interaction` (`prompts() -> Array[Dictionary]`, `tear_progress: float`), `Player.hand` (`is_holding() -> bool`).
- Produces:
  - `ReticlePrompts` (`class_name ReticlePrompts extends VBoxContainer`):
    - `func set_prompts(items: Array[Dictionary], holding: bool) -> void`
    - `func visible_pill_count() -> int`
    - `func pill_labels() -> Array[String]`
  - `TearRing` (`class_name TearRing extends Control`):
    - `var progress := 0.0`
    - `func set_progress(p: float) -> void`

- [ ] **Step 1: Write the failing test in `tests/test_hud.gd`**

Create `tests/test_hud.gd` extending `TestLib` asserting:
- Instantiates `res://game/ui/hud.tscn` wired to a `Player` in a `CityWorld`.
- Old `Hint` node no longer exists; `ReticlePrompts` and `TearRing` exist.
- `set_prompts([], false)` -> `visible_pill_count() == 0`.
- `set_prompts([{key = "E", label = "Open", accent = &""}], false)` -> `visible_pill_count() == 1`, `pill_labels() == ["Open"]`.
- `set_prompts([p1, p2, p3], true)` (even if 3 passed) -> strictly caps at `visible_pill_count() == 2`, child count stays 2 (pooled, no allocation on repeated updates).
- Passing `&"glue"` accent applies the emerald highlight `StyleBoxFlat` on pill 0; second pill has reduced modulate alpha (`< 1.0`).
- Passing `key = "RMB"` displays the mouse glyph control instead of the text keycap label; passing `key = "E"` displays the keycap label with `"E"`.
- `TearRing.set_progress(0.0)` hides the ring (`not visible`); `set_progress(0.5)` makes it visible with `progress == 0.5`.
- Live HUD `_process` reflects `player.interaction.prompts()` and `player.interaction.tear_progress`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh hud`
Expected: FAIL (`ReticlePrompts` / `TearRing` not found).

- [ ] **Step 3: Implement `game/ui/reticle_prompts.gd` and `game/ui/tear_ring.gd`**

- `game/ui/reticle_prompts.gd` (`class_name ReticlePrompts extends VBoxContainer`):
  - Pre-allocates 2 reusable pill `PanelContainer` slots in `_ready()` (each containing an `HBoxContainer` with: a styled rounded `PanelContainer` keycap badge + `Label`, a custom `_draw()` mouse-silhouette `Control` for `RMB`, and an action `Label`).
  - Builds 3 shared `StyleBoxFlat` styles in code: default pill (dark translucent `Color(0.06, 0.09, 0.12, 0.82)`, pill radius `14`, subtle white border, soft shadow), glue-accent pill (deep emerald `Color(0.08, 0.28, 0.19, 0.90)` with bright mint border `Color(0.49, 0.95, 0.66)`), and keycap (light `Color(0.95, 0.97, 0.98)` with `2px` bottom border lip `#7b8c99`, radius `5`, dark bold text).
  - `set_prompts(items, holding)`: updates the 2 pooled pills in place, toggles mouse-glyph vs keycap based on `key == "RMB"`, dims pill 1 slightly (`modulate.a = 0.85`), and shifts horizontal offset slightly further right when `holding` is true (`+28px` vs `+18px` from center).
- `game/ui/tear_ring.gd` (`class_name TearRing extends Control`):
  - Fixed `36x36` centered on screen, `mouse_filter = MOUSE_FILTER_IGNORE`.
  - `set_progress(p: float)`: clamps `0..1`, sets `visible = p > 0.0`, calls `queue_redraw()` only when changed.
  - `_draw()`: draws translucent dark track circle (`draw_arc`) and crisp white progress arc starting at `-PI / 2` sweeping `TAU * progress`.

- [ ] **Step 4: Wire `game/ui/hud.tscn` and `game/ui/hud.gd`**

- `game/ui/hud.tscn`: remove `Hint` label; add `TearRing` (centered `36x36` on crosshair) and `ReticlePrompts` (anchored at screen center, offset right of crosshair).
- `game/ui/hud.gd`: in `_process(_dt)`, read `player.interaction.prompts()`, `player.interaction.tear_progress`, and `player.hand.is_holding()` and forward to `_prompts.set_prompts(...)` and `_tear_ring.set_progress(...)`.

- [ ] **Step 5: Run full test suite**

Run: `tests/run.sh hud interaction hand items player`
Expected: `0 failed` across all suites.

- [ ] **Step 6: Commit Task 3**

```bash
git add game/ui/reticle_prompts.gd game/ui/tear_ring.gd game/ui/hud.tscn game/ui/hud.gd tests/test_hud.gd
git commit -m "feat: add Nintendo-style reticle prompt pills and radial tear ring HUD"
```
