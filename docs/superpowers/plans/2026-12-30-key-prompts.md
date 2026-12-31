# Contextual Key Reminder & Fixed 3D Chest Label Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a PEAK Field-Guide styled, expandable center-bottom contextual key reminder row (`KeyPrompts` / `KeyPrompt`) backed by truthful read-only queries on `Player` and `ClimbController`, and fix `Pickup`'s 3D relic label so open chests stay readable at pickup distance with `[E]` removed.

**Architecture:** `Player` exposes `nearest_interactable()` (shared directly with `interact()`) and `ClimbController` updates throttled, hysteresis-smoothed availability booleans on the physics tick using its real probe helpers—keeping all gameplay scripts free of UI strings. In `game/ui/`, a scene-authored, registry-driven `KeyPrompts` (`HFlowContainer` with bottom-up centered pyramid wrapping flush at `offset_bottom = -28`) maps gameplay state to a zero-churn pool of `KeyPrompt` items styled with `UiTheme` and animated with `UiSpring`, `UiJuice`, and `UiFeedback`. `Pickup` drops `[E]` from its 3D `Label3D`, hides the label when closed, and switches open-chest relic text to screen-constant `fixed_size` with word wrap, lower height, and a wider close-range viewing cone.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Jolt Physics, `UiTheme` / `UiSpring` / `UiJuice` / `UiFeedback` / `UiTransitions`.

**Spec:** [docs/superpowers/specs/2026-12-30-key-prompts-design.md](../specs/2026-12-30-key-prompts-design.md)

## Global Constraints

- **No tests allowed (`AGENTS.md`):** Do not create, restore, or run tests, and do not add a `tests/` directory. Verify every task via Godot headless parse/class-cache check (`godot --headless --path . --editor --quit`) with zero `SCRIPT ERROR` or `ERROR:` lines, plus targeted code/contract inspection.
- **No autoloads, no addons, no new input actions:** Keep `[input]` in `project.godot` unchanged; read live bindings from `InputMap` (handling `physical_keycode` when `keycode == KEY_NONE`, plus mouse buttons).
- **PEAK Field-Guide visuals only:** Use `UiTheme` tokens (`CREAM`, `PAPER_DARK`, `BROWN`, `LIME_ACCENT`, `UiTheme.font()` Daruma Drop One, flat fills, soft drop shadows); never introduce `#111822` ink rims, gradients, or default Godot sans.
- **Scene-authored HUD & zero per-frame child churn:** Author static UI structure in `.tscn` scenes (`key_prompt.tscn`, `key_prompts.tscn`, `hud.tscn`) and reuse pooled `KeyPrompt` slots.
- **No UI copy in gameplay code:** `game/player/player.gd` and `game/player/climb.gd` expose only read-only gameplay queries/booleans, never display strings.
- **Headless transition safety:** Respect `UiTransitions.is_enabled(node)` on every new spring/juice animation so headless runs snap cleanly without dangling tweens.

## Review Focus

1. **Walkable slope or shallow curb false prompts:** `ClimbController.can_climb_grab()` must probe only genuine steep climbable faces (`OVERHANG_MIN_Y <= n.y < _floor_cos()`, omitting `_try_mantle_ahead()`), and `can_edge_descend()` must reuse `_find_edge_descend()` verbatim so gentle hills (`11°–49°`) and shallow curbs (`<= 1.0 m`) never show false prompts (owned by Task 1).
2. **Stale prompts on state transitions, death, or Creative flight:** Entering `CLIMB`, starting a mantle/descend, leaving the floor, losing grip, dying (`Player.DEAD`), or flying in `CreativeMode` (`player.active == false`) must clear cached availability immediately without lingering hysteresis and hide all prompts cleanly (owned by Tasks 1 & 3).
3. **Exiting prompt leaving dead horizontal gaps or re-popping siblings:** Pooled `KeyPrompt` slots must bind stably by `id` (so active siblings never re-trigger `prompt_pop` when another prompt appears/disappears) and set `visible = false` once faded out so `HFlowContainer` collapses unused slots with zero empty gaps (owned by Tasks 2 & 3).
4. **Viewport aspect-ratio collision with `BarStack`:** At `1152×648` (16:9), `KeyPrompts` must constrain its width to the symmetric center lane clearing `BarStack` (`~344 px`) so 3 climbing prompts wrap upward into a centered pyramid flush at `offset_bottom = -28`; on narrow `< 4:3` viewports (`safe_w < 180 px`), it must lift above `BarStack` instead of clipping (owned by Task 3).
5. **Open chest and white-room `RelicPedestal` 3D label clipped up close:** At `1.0–2.2 m` pickup distance, open chests and `RelicPedestal` must keep the full wrapped relic title + blurb legible inside the screen (`fixed_size = true`, lower height `1.48 m`, wider close-range cone up to `45°`), with zero `[E]` text in 3D and zero 3D label on closed chests (owned by Task 4).

---

### Task 1: Read-Only Gameplay Queries on `ClimbController` and `Player`

**Files:**
- Modify: `game/player/climb.gd`
- Modify: `game/player/player.gd`

**Interfaces:**
- Consumes:
  - Existing `ClimbController` helpers (`_probe_grab`, `_validate_descend`, `_begin_descend`, `_forward_flat`, `_floor_cos`, `is_climbing`, `is_mantling`, `in_clutch`).
  - Existing `Player` constants & groups (`PICKUP_REACH`, `CHEST`, `&"pickup"`, `Pickup.can_interact()`).
- Produces:
  - `Player.nearest_interactable() -> Pickup` (shared by `Player.interact()`).
  - `ClimbController.update_prompts(dt: float, intent: Dictionary, look_pitch: float, from_water: bool) -> void` (called from `Player._physics_process` on the physics tick).
  - `ClimbController.clear_prompts() -> void` (called on inactive/death/release).
  - `ClimbController.can_edge_descend() -> bool`
  - `ClimbController.can_climb_grab() -> bool`
  - `ClimbController.can_climb_lunge() -> bool`
  - `ClimbController.is_lunge_ready() -> bool`
  - `ClimbController.can_climb_kick() -> bool`
  - `ClimbController.can_climb_drop() -> bool`

- [ ] **Step 1: Extract side-effect-free `_find_edge_descend(intent: Dictionary) -> Dictionary` in `game/player/climb.gd`**

Refactor `_try_edge_descend(intent: Dictionary) -> bool` so the probe loop lives in `_find_edge_descend(intent: Dictionary) -> Dictionary` returning the first valid `{end, apex, hit}` from `_validate_descend(...)` (or `{}`), and `_try_edge_descend(intent)` simply calls `var cand := _find_edge_descend(intent); return _begin_descend(cand) if not cand.is_empty() else false`.

- [ ] **Step 2: Add throttled physics-tick prompt availability tracking and getters in `game/player/climb.gd`**

Add constants and cached fields:
- `PROMPT_PROBE_INTERVAL := 0.08`
- `PROMPT_HYSTERESIS := 0.12`
- `_prompt_cd := 0.0`
- `_can_descend := false`, `_descend_hold := 0.0`
- `_can_grab := false`, `_grab_hold := 0.0`

Implement `clear_prompts() -> void` resetting `_prompt_cd = 0.0`, `_can_descend = false`, `_descend_hold = 0.0`, `_can_grab = false`, `_grab_hold = 0.0`. Call `clear_prompts()` inside `_enter_climb()`, `_begin_mantle()`, `_begin_descend()`, `release()`, and `reset_on_death()`.

Implement `update_prompts(dt: float, intent: Dictionary, look_pitch: float, from_water: bool) -> void`:
- If `_player == null or _player.city == null or not _player.active or _player.state == Player.DEAD or is_climbing() or is_mantling() or _relatch_cd > 0.0 or grip <= MIN_LATCH_GRIP or bool(intent.get("siphon", false)) or bool(intent.get("spray", false))`: call `clear_prompts()` and return.
- Compute `on_floor := not from_water and _player.is_on_floor()` and `allow_down_air := not from_water and not on_floor and _player.velocity.y <= AIR_DOWN_MAX_VY`.
- Immediately clear `_can_descend` and `_descend_hold` whenever `not on_floor` (so leaving a ledge drops `[Ctrl] Climb Down` on the exact frame).
- Tick `_descend_hold = maxf(_descend_hold - dt, 0.0)`, `_grab_hold = maxf(_grab_hold - dt, 0.0)`, and `_prompt_cd = maxf(_prompt_cd - dt, 0.0)`.
- When `_prompt_cd <= 0.0`:
  - Reset `_prompt_cd = PROMPT_PROBE_INTERVAL`.
  - Edge descend: if `on_floor` and `not _find_edge_descend(intent).is_empty()`, set `_can_descend = true` and `_descend_hold = PROMPT_HYSTERESIS`.
  - Wall grab: check `min_pitch := AIR_LATCH_DOWN_PITCH if allow_down_air else MAX_LATCH_DOWN_PITCH`. Only if `look_pitch > min_pitch`, run `hit := _probe_grab(_forward_flat(), allow_down_air)` and check `not hit.is_empty() and hit.normal.y < _floor_cos() and hit.normal.y >= OVERHANG_MIN_Y` (omitting `_try_mantle_ahead` so walkable slopes never false-trigger). If true, set `_can_grab = true` and `_grab_hold = PROMPT_HYSTERESIS`.
- Because `PROMPT_HYSTERESIS (0.12 s) > PROMPT_PROBE_INTERVAL (0.08 s)`, steady hits keep the hold timer positive; after ticking timers, clear `_can_descend = false` if `_descend_hold <= 0.0` and `_can_grab = false` if `_grab_hold <= 0.0`.

Implement public read-only getters:
- `can_edge_descend() -> bool`: `return _can_descend`
- `can_climb_grab() -> bool`: `return _can_grab`
- `can_climb_lunge() -> bool`: `return is_climbing() and (grip > 0.0 or in_clutch())`
- `is_lunge_ready() -> bool`: `return can_climb_lunge() and _lunge_cd <= 0.0 and _lunge_timer <= 0.0`
- `can_climb_kick() -> bool`: `return is_climbing() and (grip > 0.0 or in_clutch())`
- `can_climb_drop() -> bool`: `return is_climbing()`

- [ ] **Step 3: Add `nearest_interactable()` and invoke `climb.update_prompts()` in `game/player/player.gd`**

- Add `func nearest_interactable() -> Pickup` with the exact chest-origin `PICKUP_REACH` search over `get_tree().get_nodes_in_group(&"pickup")` (returning `null` if `not active or state == DEAD` or none in range).
- Refactor `interact()` to `var best := nearest_interactable(); if best != null: best.interact(self)`.
- In `_physics_process(dt)`:
  - In the `if not active or state == DEAD:` early exit, call `if climb != null: climb.clear_prompts()`.
  - After movement/climb stepping (while `state != DEAD`), call `if climb != null: climb.update_prompts(dt, intent, _look_pitch, state == SWIM)`.

- [ ] **Step 4: Verify Godot parse and contract invariants**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.
Confirm zero UI strings or `Input.*` calls in `climb.gd`, and `nearest_interactable()` is the single source of truth for `interact()`.

- [ ] **Step 5: Commit**

```bash
git add game/player/climb.gd game/player/player.gd
git commit -m "feat(player): add read-only climb and interactable availability queries"
```

---

### Task 2: PEAK Keycap Style, `prompt_pop` Feedback Profile & `KeyPrompt` Sub-Scene

**Files:**
- Modify: `game/ui/system/ui_theme.gd`
- Modify: `game/ui/system/ui_feedback.gd`
- Create: `game/ui/system/profiles/prompt_pop.tres`
- Create: `game/ui/key_prompt.tscn`
- Create: `game/ui/key_prompt.gd`

**Interfaces:**
- Consumes:
  - `UiTheme` (`CREAM`, `PAPER_DARK`, `BROWN`, `LIME_ACCENT`, `font()`, `_box()`, `_with_shadow()`).
  - `UiSpring`, `UiJuice`, `UiFeedback`, `UiTransitions`.
- Produces:
  - `UiTheme.keycap() -> StyleBoxFlat`
  - `UiFeedback.KINDS` entry `&"prompt_pop"` backed by `res://game/ui/system/profiles/prompt_pop.tres`.
  - `res://game/ui/key_prompt.tscn` (`class_name KeyPrompt extends HBoxContainer`):
    - `bind(id: StringName, action: StringName, key_text: String, verb: String, dimmed := false) -> void`
    - `deactivate() -> void`
    - `notify_pressed() -> void`
    - `step_visual(dt: float) -> void`
    - `is_active() -> bool`
    - `prompt_id() -> StringName`
    - `action_name() -> StringName`

- [ ] **Step 1: Add `UiTheme.keycap()` in `game/ui/system/ui_theme.gd` and register `&"prompt_pop"` in `game/ui/system/ui_feedback.gd`**

In `game/ui/system/ui_theme.gd`:
- Add `static func keycap() -> StyleBoxFlat`:
  - Base `_box(CREAM, 8, 9.0, 3.0)` with `_with_shadow(..., 0.30, 6, Vector2(0, 3))`
  - Bottom tactile keycap lip: `box.border_color = PAPER_DARK`, `box.border_width_bottom = 3` (no top/left/right border, no dark ink outline).

In `game/ui/system/ui_feedback.gd`:
- Append `&"prompt_pop"` to `KINDS`.

Create `game/ui/system/profiles/prompt_pop.tres`:
- `UiFeedbackProfile` resource with `scale_kick = 0.10`, `rotation_kick_deg = 2.5`, `flash_color = Color(1, 1, 1, 0)`, `flash_duration = 0.0`.

- [ ] **Step 2: Author `game/ui/key_prompt.tscn`**

Scene hierarchy (`mouse_filter = 2` on every node, `visible = false` by default):
```
KeyPrompt (HBoxContainer, key_prompt.gd, theme_override_constants/separation = 7)
├── KeyCap (PanelContainer, custom_minimum_size = Vector2(32, 32), size_flags_vertical = 4)
│   └── KeyLabel (Label, horizontal_alignment = 1, vertical_alignment = 1, font_size = 16)
└── VerbLabel (Label, vertical_alignment = 1, font_size = 17, font_shadow_color = Color(0, 0, 0, 0.55), shadow_offset_x = 0, shadow_offset_y = 2)
```

- [ ] **Step 3: Implement `game/ui/key_prompt.gd`**

Implement `class_name KeyPrompt extends HBoxContainer`:
- Constants: `SHOW_STIFFNESS := 460.0`, `SHOW_DAMPING := 28.0`, `MIN_SCALE := 0.82`, `DIM_ALPHA := 0.55`, `PRESS_FLASH_TIME := 0.14`.
- In `_ready()`:
  - Apply `UiTheme.keycap()` override to `_keycap`, `UiTheme.BROWN` font color to `_key_label`, `UiTheme.CREAM` font color to `_verb_label`, `UiTheme.theme()` if not inherited.
  - Configure `_show_spring` (`UiSpring.new(0.0)`, stiffness/damping above) and attach `UiJuice.attach(_keycap)`.
  - Start hidden (`visible = false`, `modulate.a = 0.0`).
- `bind(id, action, key_text, verb, dimmed := false)`:
  - Determine if newly appearing (`not _active or _id != id`) or verb/key changed (`_verb_label.text != verb or _key_label.text != key_text`).
  - Store `_id`, `_action`, `_active = true`, `_dimmed = dimmed`, set label texts, `_show_spring.rest = 1.0`.
  - Set `visible = true`.
  - If newly appearing or verb/key changed: play `UiFeedback.play(&"prompt_pop", _keycap)` (skipping if `not UiTransitions.is_enabled(self)`).
- `deactivate()`:
  - Set `_active = false`, `_show_spring.rest = 0.0`.
- `notify_pressed()`:
  - If not `_active`: return.
  - Set `_press_flash = PRESS_FLASH_TIME` and play `UiFeedback.play(&"activate", _keycap)`.
- `step_visual(dt: float)`:
  - If `not UiTransitions.is_enabled(self)`: snap `_show_spring.value = _show_spring.rest`, `_show_spring.velocity = 0.0`, `_press_flash = 0.0`.
  - Else: `_show_spring.step(dt)`, `_press_flash = maxf(_press_flash - dt, 0.0)`.
  - `var show_t := clampf(_show_spring.value, 0.0, 1.0)`
  - If `not _active and show_t <= 0.01`: set `visible = false`, `modulate.a = 0.0`, `_id = &""`, return (collapses slot in `HFlowContainer` with zero dead width).
  - Set `visible = true`, `pivot_offset = size * 0.5`, `scale = Vector2.ONE * lerpf(MIN_SCALE, 1.0, show_t)`.
  - Target alpha: `show_t * (DIM_ALPHA if _dimmed else 1.0)`; apply to `modulate.a`.
  - Apply press tint on `_keycap`: `Color.WHITE.lerp(UiTheme.LIME_ACCENT, clampf(_press_flash / PRESS_FLASH_TIME, 0.0, 1.0) * 0.75)` (keeps `_keycap` neutral `Color.WHITE` at rest).

- [ ] **Step 4: Verify Godot parse cleanly**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.

- [ ] **Step 5: Commit**

```bash
git add game/ui/system/ui_theme.gd game/ui/system/ui_feedback.gd game/ui/system/profiles/prompt_pop.tres game/ui/key_prompt.tscn game/ui/key_prompt.gd
git commit -m "feat(ui): add PEAK KeyPrompt sub-scene, keycap style, and prompt_pop feedback"
```

---

### Task 3: Expandable `KeyPrompts` Flow Widget & `HUD` Integration

**Files:**
- Create: `game/ui/key_prompts.tscn`
- Create: `game/ui/key_prompts.gd`
- Modify: `game/ui/hud.tscn`
- Modify: `game/ui/hud.gd`

**Interfaces:**
- Consumes:
  - `Player.nearest_interactable() -> Pickup`, `Player.active`, `Player.state`, `Player.climb`.
  - `ClimbController` getters from Task 1 (`can_edge_descend`, `can_climb_grab`, `can_climb_lunge`, `is_lunge_ready`, `can_climb_kick`, `can_climb_drop`).
  - `KeyPrompt` scene & API from Task 2.
  - `Pickup.State.CLOSED` / `Pickup.State.OPEN`.
- Produces:
  - `res://game/ui/key_prompts.tscn` (`class_name KeyPrompts extends HFlowContainer`) wired into `HUD` at node path `KeyPrompts`.
  - Public extension API:
    - `register_prompt(id: StringName, action: StringName, priority: int, evaluate: Callable) -> void`
    - `unregister_prompt(id: StringName) -> void`
    - `step(dt: float, player: Player) -> void`
    - `static func action_key_text(action: StringName) -> String`

- [ ] **Step 1: Author `game/ui/key_prompts.tscn`**

Scene hierarchy (`HFlowContainer`, `key_prompts.gd`):
- `anchors_preset = 7` (Bottom Wide / Bottom Center: `anchor_left = 0.5`, `anchor_top = 1.0`, `anchor_right = 0.5`, `anchor_bottom = 1.0`, `offset_left = -172.0`, `offset_top = -28.0`, `offset_right = 172.0`, `offset_bottom = -28.0`, `grow_horizontal = 2`, `grow_vertical = 0`)
- `mouse_filter = 2`
- `alignment = 1` (`ALIGNMENT_CENTER`)
- `last_wrap_alignment = 2` (`LAST_WRAP_ALIGNMENT_CENTER`)
- `reverse_fill = true`
- `theme_override_constants/h_separation = 18`
- `theme_override_constants/v_separation = 8`
- Children: `Slot0`, `Slot1`, `Slot2`, `Slot3` — four instances of `res://game/ui/key_prompt.tscn`.

- [ ] **Step 2: Implement `game/ui/key_prompts.gd`**

Implement `class_name KeyPrompts extends HFlowContainer`:
- Constants:
  - `KEY_PROMPT_SCENE := preload("res://game/ui/key_prompt.tscn")`
  - `MAX_VISIBLE := 3`
  - `BOTTOM_MARGIN := 28.0`
  - `BAR_CLEAR_X := 404.0` (`28` left margin + `360` `BarStack` width + `16` breathing margin)
  - `MIN_SAFE_WIDTH := 180.0`
  - `NARROW_BOTTOM_MARGIN := 152.0` (clears `BarStack` + `ChemRow` when viewport is narrower than 4:3)
- Registry state: `_entries: Array[Dictionary] = []` (sorted by descending `priority`, each `{id, action, priority, evaluate}`), `_slots: Array[KeyPrompt] = []`, `_key_cache: Dictionary = {}`.
- In `_ready()`:
  - `theme = UiTheme.theme()`
  - Collect pre-authored `KeyPrompt` children into `_slots`.
  - Call `_register_defaults()` registering the 6 built-in prompts:
    1. `&"interact"` (`&"interact"`, `100`): checks `player.nearest_interactable()` → `"Open"` if `CLOSED` else `"Take"`.
    2. `&"climb_down"` (`&"dive"`, `80`): `"Climb Down"` if `player.climb.can_edge_descend()`.
    3. `&"climb_lunge"` (`&"sprint"`, `70`): `{"verb": "Lunge", "dimmed": not player.climb.is_lunge_ready()}` if `player.climb.can_climb_lunge()`.
    4. `&"climb"` (`&"jump"`, `65`): `"Climb"` if `player.climb.can_climb_grab()`.
    5. `&"climb_kick"` (`&"jump"`, `60`): `"Jump Off"` if `player.climb.can_climb_kick()`.
    6. `&"climb_drop"` (`&"dive"`, `50`): `"Drop"` if `player.climb.can_climb_drop()`.
  - Connect `get_viewport().size_changed` to `_update_layout_bounds` and call `_update_layout_bounds()` once.
- Implement `_update_layout_bounds() -> void`:
  - Read `vw := get_viewport_rect().size.x` (guard `vw <= 0.0`).
  - `var safe_w := vw - 2.0 * BAR_CLEAR_X`
  - If `safe_w >= MIN_SAFE_WIDTH`:
    - `offset_left = -safe_w * 0.5`, `offset_right = safe_w * 0.5`
    - `offset_bottom = -BOTTOM_MARGIN`, `offset_top = -BOTTOM_MARGIN`
  - Else (very narrow viewport fallback):
    - `var wide_w := maxf(vw - 56.0, 120.0)`
    - `offset_left = -wide_w * 0.5`, `offset_right = wide_w * 0.5`
    - `offset_bottom = -NARROW_BOTTOM_MARGIN`, `offset_top = -NARROW_BOTTOM_MARGIN`
- Implement `register_prompt(...)` and `unregister_prompt(...)` (deduplicating by `id` and maintaining descending `priority` order).
- Implement `static func action_key_text(action: StringName) -> String`:
  - Inspect `InputMap.action_get_events(action)`.
  - For `InputEventKey`: resolve `code := ev.physical_keycode if ev.physical_keycode != KEY_NONE else (ev.keycode if ev.keycode != KEY_NONE else ev.key_label)`. Map common keys (`KEY_CTRL` → `"Ctrl"`, `KEY_SHIFT` → `"Shift"`, `KEY_ALT` → `"Alt"`, `KEY_SPACE` → `"Space"`, `KEY_ESCAPE` → `"Esc"`, `KEY_TAB` → `"Tab"`, `KEY_ENTER`/`KEY_KP_ENTER` → `"Enter"`, `KEY_BACKSPACE` → `"Bksp"`), otherwise `OS.get_keycode_string(code)`.
  - For `InputEventMouseButton`: map `MOUSE_BUTTON_LEFT` → `"LMB"`, `MOUSE_BUTTON_RIGHT` → `"RMB"`, `MOUSE_BUTTON_MIDDLE` → `"MMB"`.
  - Fallback: `String(action).to_upper()`.
- Implement `step(dt: float, player: Player) -> void`:
  - First, if `Input.mouse_mode == Input.MOUSE_MODE_CAPTURED`: for each currently active slot in `_slots`, if `Input.is_action_just_pressed(slot.action_name())`, call `slot.notify_pressed()`.
  - Evaluate active prompts (empty if `player == null or not player.active or player.state == Player.DEAD`):
    - Iterate `_entries` in priority order; call `entry.evaluate.call(player)`.
    - Accept either a non-empty `String` (verb, `dimmed = false`) or a `Dictionary` with non-empty `"verb"` and optional `"dimmed"`.
    - Stop once `active.size() >= MAX_VISIBLE`.
  - Ensure pool size covers `active.size()` (lazy instantiate from `KEY_PROMPT_SCENE` only if a future caller exceeds 4).
  - Bind stably by `id`:
    - Keep any slot whose `prompt_id()` is still in `active` bound to the same slot (updating verb/dimmed in place without re-popping); `deactivate()` any slot whose `prompt_id()` is no longer active; assign newly active ids to hidden free slots first (falling back to the lowest-alpha deactivating slot if all 4 slots are busy).
    - Keep active slots ordered by descending priority (`move_child(slot, idx)` only when index differs) so higher-priority prompts stay consistently leftmost/bottom-left without churn.
  - Step every slot's `step_visual(dt)`.

- [ ] **Step 3: Wire `KeyPrompts` into `game/ui/hud.tscn` and `game/ui/hud.gd`**

- In `game/ui/hud.tscn`: add `[ext_resource type="PackedScene" path="res://game/ui/key_prompts.tscn" id="key_prompts"]` and instance `[node name="KeyPrompts" parent="." instance=ExtResource("key_prompts")]`.
- In `game/ui/hud.gd`: add `@onready var _key_prompts: KeyPrompts = $KeyPrompts`, and inside `_process(dt)` call `if _key_prompts != null: _key_prompts.step(dt, player)`.

- [ ] **Step 4: Verify Godot parse cleanly**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.

- [ ] **Step 5: Commit**

```bash
git add game/ui/key_prompts.tscn game/ui/key_prompts.gd game/ui/hud.tscn game/ui/hud.gd
git commit -m "feat(ui): add expandable wrapping KeyPrompts HUD widget"
```

---

### Task 4: Fix 3D Chest Description Label & Sync World-Readability Docs

**Files:**
- Modify: `game/world/pickup.tscn`
- Modify: `game/world/pickup.gd`
- Modify: `docs/design-docs/world-readability.md`

**Interfaces:**
- Consumes:
  - `Pickup.State` (`CLOSED`, `OPEN`, `EMPTY`), `Player.PICKUP_REACH`, `RelicPedestal` subclassing `Pickup` (inherits `_update_label()`).
- Produces:
  - Screen-constant, word-wrapped 3D relic description on open chests and `RelicPedestal` with zero `[E]` text and zero closed-chest 3D label.
  - Updated `docs/design-docs/world-readability.md` §1.1 and §5.2.

- [ ] **Step 1: Update `Label3D` properties in `game/world/pickup.tscn`**

On `[node name="Label" type="Label3D" parent="."]`:
- Set `transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1.48, 0)`
- Set `pixel_size = 0.0022`
- Set `fixed_size = true`
- Set `font_size = 24`
- Set `outline_size = 6`
- Set `autowrap_mode = 3` (`TextServer.AUTOWRAP_WORD_SMART`)
- Set `width = 360.0`
- Keep `billboard = 1`, `no_depth_test = true`, `font = ExtResource("2_font")`, `visible = false`.

- [ ] **Step 2: Remove `[E]` text, hide closed 3D label, and widen close-range look cone in `game/world/pickup.gd`**

Update constants in `game/world/pickup.gd`:
- Remove `CLOSED_LABEL_HEIGHT` (no longer needed) and `PROMPT_RANGE` if unused elsewhere (or keep `CLOSE_LOOK_RANGE := 2.6` for the close-range angle ramp).
- Replace `LOOK_ANGLE := deg_to_rad(18.0)` with `LOOK_ANGLE_FAR := deg_to_rad(22.0)` and `LOOK_ANGLE_NEAR := deg_to_rad(45.0)`.
- Change `OPEN_LABEL_HEIGHT := 1.48`.

Update `_update_label()`:
- Hide immediately unless `state == State.OPEN` (`if state != State.OPEN: _label.visible = false; return`).
- Target `to := global_position + Vector3.UP * _emblem_pop_y`, reject if `distance > LOOK_RANGE`.
- Compute distance-adaptive max angle: `var close_t := clampf((distance - CLOSE_LOOK_RANGE) / maxf(LOOK_RANGE - CLOSE_LOOK_RANGE, 0.1), 0.0, 1.0)` and `var max_angle := lerpf(LOOK_ANGLE_NEAR, LOOK_ANGLE_FAR, close_t)`. Reject if `angle > max_angle`.
- Display only `"%s\n%s" % [_title, _blurb]` (zero `"[E]"` suffix), tinted with `_color`, at `_label.position.y = OPEN_LABEL_HEIGHT`, `_label.visible = true`.
- Update header doc comment at top of `game/world/pickup.gd` so it no longer describes `[E]` on the 3D label.

- [ ] **Step 3: Sync `docs/design-docs/world-readability.md`**

- In §1.1 (`Minimal HUD`): add a **Contextual Key Reminders** row describing the center-bottom wrapping PEAK keycap row (`E Open/Take`, `Ctrl Climb Down`, `Space Climb`, and climbing `Shift Lunge` / `Space Jump Off` / `Ctrl Drop`), hidden when no situational action applies.
- In §5.2 (`Two-Step Open & Opt-In Inspection`): note that `[E]` is shown in the center-bottom HUD key reminder while the open chest's 3D world-space label carries only the screen-constant relic Title + blurb (`<= 6.0 m`).

- [ ] **Step 4: Verify Godot parse and review full diff**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -E "SCRIPT ERROR|^ERROR:" || echo "PARSE_OK"`
Expected: `PARSE_OK`.
Run: `git status --short` and check that no `tests/` files were created or modified.

- [ ] **Step 5: Commit**

```bash
git add game/world/pickup.tscn game/world/pickup.gd docs/design-docs/world-readability.md
git commit -m "fix(pickup): keep open-chest 3D label readable up close and strip [E] text"
```
