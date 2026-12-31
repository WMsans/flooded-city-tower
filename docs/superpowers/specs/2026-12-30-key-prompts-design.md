# Contextual Key Reminder & Chest Label Fix Design

Date: 2026-12-30. Project: **Flooded City Tower** (Godot 4.8, Forward Plus, Jolt Physics). Size: **Focused feature** (touches `ClimbController`, `Player`, a new expandable `KeyPrompts` HUD widget + feedback profile, `Pickup` 3D label, and `world-readability.md`).

---

## 1. Intent & Why

Two real player-facing issues drive this work:
1. **Zero-tutorial onboarding for situational controls:** First-time players have no way to discover contextual moves like mounting down a cliff edge (`Ctrl`), latching onto a wall (`Space`), or climbing maneuvers (`Shift` lunge, `Space` jump-off, `Ctrl` drop) without guessing or reading external docs. Because the game forbids tutorial popups and control compendiums, situational keycaps need to appear right when an action is genuinely available.
2. **Broken close-up relic inspection on chests:** Currently, [pickup.tscn](file:///home/jeremy/Development/Godot/flooded-city-tower/game/world/pickup.tscn) renders its 3D `Label3D` at `y = 1.95 m` with `pixel_size = 0.01` and `font_size = 38` (~3.5 m wide in world space) inside an `18°` look cone. Standing far enough back to read the full relic description puts the player outside `PICKUP_REACH` (`2.2 m`), while stepping close enough to pick it up pushes the description—and its `[E]` hint—completely off-screen.

Success: players see clean, PEAK Field-Guide styled keycap prompts at the center-bottom of the HUD whenever a situational interaction is genuinely executable, with the same spring/wiggle juice as the rest of the UI; open chests keep their relic title and blurb as a crisp, readable 3D label that never overflows the viewport at pickup distance; and the prompt bar is cleanly structured so future actions (e.g., co-op revive or new world interactables) plug in with minimal friction.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **Center-bottom contextual key reminder (`KeyPrompts` / `KeyPrompt`):** A compact bottom-up wrapping `HFlowContainer` anchored flush at center-bottom (`offset_bottom = -28`) of `HUD`—staying in one horizontal row when prompts fit and wrapping upward into centered rows when wider—matching PEAK Field-Guide styling (`UiTheme` cream keycaps, brown Daruma text, subtle 3D keycap lip, soft shadows, cream action verbs) and `UiSpring` / `UiJuice` / `UiFeedback` motion.
- **Initial contextual prompt set (always-on whenever valid):**
  - `E` **Open** — within `PICKUP_REACH` of an uncovered closed chest.
  - `E` **Take** — within `PICKUP_REACH` of an open chest or `RelicPedestal`.
  - `Ctrl` **Climb Down** — grounded near a cliff drop-off where edge-descend would succeed.
  - `Space` **Climb** — grounded, airborne, or swimming near a steep climbable wall where pressing `Space` would latch.
  - While climbing: `Shift` **Lunge**, `Space` **Jump Off**, `Ctrl` **Drop** — displayed together in the wrapping center-bottom flow.
- **Dynamic keycap binding display:** Keycap text resolves from Godot's `InputMap` (`&"interact"`, `&"dive"`, `&"jump"`, `&"sprint"`, etc.) using clean short names (`E`, `Ctrl`, `Space`, `Shift`, `LMB`, `RMB`) rather than hardcoded strings.
- **Expandable prompt architecture:** Adding a new contextual action later requires only registering a prompt spec (`id`, `action`, `priority`, `evaluator`) rather than editing layout or animation plumbing.
- **Truthful availability probes:** Wall-climb and cliff-descend reminders reuse the exact same geometry, overhang, grip, and clearance rules as `ClimbController`, throttled on the physics tick with hold-off hysteresis so prompts never lie or flicker on voxel seams.
- **Fixed 3D chest description (`pickup.tscn` / `pickup.gd`):** Strip `[E] Open` and `[E]` from the 3D `Label3D`, hide the 3D label on closed chests, and switch open-chest descriptions to screen-constant sizing (`fixed_size = true`) with word wrap, lower height above the emblem, and a wider close-range viewing cone so the full relic title + blurb remains legible at `1.0–6.0 m`.
- **Aligned docs:** Document the center-bottom contextual key reminder row and updated chest label behavior in `docs/design-docs/world-readability.md`.

### Non-Goals
- No prompts for always-available baseline controls (`WASD`, `LMB` Siphon, `RMB` Spray, `F5` Restart).
- No tutorial popups, one-time-only hint dismissal, or persistent "learned controls" save state (prompts stay always-on whenever contextually valid, like *BotW* and *PEAK*).
- No 2D HUD relic inspection card (user explicitly chose to keep relic title/blurb as a fixed 3D label and keep the HUD bar strictly for key reminders).
- No changes to climbing physics, pickup reach, or input bindings in `project.godot`.
- No autoloads, no addons, and no tests (per `AGENTS.md`, no tests are allowed in this repository).

### Anti-Goals
- **False prompts:** Showing `[Ctrl] Climb Down` over shallow curbs/blocked ledges or `[Space] Climb` on flat floors/unclimbable overhangs where pressing the key does nothing.
- **Prompt flicker or layout thrash:** Rapidly toggling visibility frame-to-frame on jagged voxel lips or shifting the centered horizontal row left/right every time `Shift` lunge enters its `0.35 s` cooldown.
- **Visual clutter or collision with existing HUD:** Overlapping `BarStack` (bottom-left, `360 px` wide) or `ChestLocator` (bottom-right, `68 px` wide), or showing prompts while `player.active == false` (loading / Creative flight), `player.state == Player.DEAD`, or during a mantle/edge-descend transition.
- **UI copy leaking into gameplay scripts:** `player.gd` and `climb.gd` must expose only read-only gameplay queries/booleans, never display strings.

---

## 3. Constraints Found in the Codebase

- **Scene-authored HUD & zero child churn:** [hud.tscn](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/hud.tscn) authors static layout nodes directly in `.tscn` scenes; `ChemRow`, `Bar`, and `ChestLocator` avoid per-frame node allocation/freeing.
- **Existing HUD margins & wrapping safe lane:** `BarStack` sits at bottom-left (`offset_left = 28`, `offset_right = 388`, `offset_bottom = -28`, width `360`); `ChestLocator` sits at bottom-right (`offset_right = -28`, `offset_bottom = -28`, width `68`). In Godot's default `1152×648` (`expand`) canvas, screen center is `x = 576`, leaving a symmetric `~344 px` safe lane between `BarStack + 16 px margin` (`x = 404`) and its mirrored right bound (`x = 748`). Anchoring `KeyPrompts` flush at `offset_bottom = -28` inside a bottom-up centered `HFlowContainer` lets 1–2 prompts sit on a single horizontal row and automatically wrap wider sets (like 3 climbing prompts) upward into centered stacked rows without ever colliding with `BarStack` or `ChestLocator`.
- **PEAK Field-Guide tokens & UI system:** [ui_theme.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/system/ui_theme.gd) provides `CREAM`, `PAPER`, `PAPER_DARK`, `TEAL`, `BROWN`, `LIME_ACCENT`, `UiTheme.font()` (Daruma Drop One), and soft drop shadows; [ui_spring.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/system/ui_spring.gd), [ui_juice.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/system/ui_juice.gd), [ui_feedback.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/system/ui_feedback.gd), and [ui_transitions.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/system/ui_transitions.gd) govern all HUD motion and headless gating (`UiTransitions.is_enabled()`).
- **Physics query thread/tick safety:** Jolt `direct_space_state` queries in `ClimbController` must run inside `_physics_process` rather than `_process`.
- **`RelicPedestal` inheritance:** [relic_pedestal.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/debug/relic_pedestal.gd) extends `Pickup`, starts in `State.OPEN`, and calls `_update_label()`, so fixes to `Pickup`'s 3D label and `Player.nearest_interactable()` automatically apply in the white room too.
- **`CreativeMode` compatibility:** [creative.gd](file:///home/jeremy/Development/Godot/flooded-city-tower/game/debug/creative.gd) sets `player.active = false` during flight; gating prompts on `player.active and player.state != Player.DEAD` hides them cleanly in Creative flight and on death.

---

## 4. Approaches Considered

1. **Shared Read-Only Gameplay Queries + Scene-Authored HUD Pool *(Chosen by user)***
   - Split `ClimbController`'s wall-grab/mantle and cliff-descend probes into side-effect-free helpers, updating throttled cached booleans on the physics tick with hysteresis; share `Player.nearest_interactable()` with `interact()`.
   - Build a scene-authored, registry-driven `KeyPrompts` container + pooled `KeyPrompt` sub-scene in `game/ui/`, keeping all display strings, `InputMap` formatting, and PEAK visuals inside `game/ui/`.
   - Fix `Pickup`'s 3D `Label3D` to stay on-screen up close with `[E]` removed.
   - *Why chosen:* Matches every existing HUD widget (`ChestLocator`, `Crosshair`, `Bar`), keeps gameplay code free of UI text, guarantees prompts match real physics, and is cleanly extensible via a declarative prompt registry.
2. **Gameplay-Pushed Prompt List on `Player`**
   - `Player` / `ClimbController` / `Pickup` emit `{id, action, verb}` descriptors into a shared array on `Player` each physics tick, and the HUD renders the list blindly.
   - *Trade-off:* Plug-and-play for arbitrary world nodes, but mixes UI strings into simulation code and diverges from how `HUD` pulls state everywhere else.
3. **Simple HUD-Side Raycasts (Leave `climb.gd` Untouched)**
   - Run two standalone raycasts from `hud.gd` to guess wall/cliff proximity.
   - *Trade-off:* Smallest diff in `climb.gd`, but diverges from `ClimbController`'s overhang, clearance, and grip rules—producing misleading prompts on voxel terrain.

---

## 5. Decided Behavior & Design Specification

### 5.1 Read-Only Gameplay Queries (`game/player/player.gd`, `game/player/climb.gd`)

**`Player` (`game/player/player.gd`):**
- Add `func nearest_interactable() -> Pickup`: runs the exact chest-origin `PICKUP_REACH` (`2.2 m`) search over `&"pickup"` nodes where `not p.is_queued_for_deletion() and p.can_interact()`.
- Refactor `interact()` to call `var best := nearest_interactable(); if best: best.interact(self)` so prompt availability and interaction execution can never drift.
- At the end of `_physics_process` (while `active and state != DEAD`), call `climb.update_prompts(dt, intent, _look_pitch, state == SWIM)` so all space-state checks run strictly on the physics tick.

**`ClimbController` (`game/player/climb.gd`):**
- Split probing from triggering (zero duplicated physics logic):
  - `_find_edge_descend(intent: Dictionary) -> Dictionary` (returns `{end, apex, hit}` or `{}`); `_try_edge_descend(intent)` calls `_find_edge_descend(intent)` and passes any hit to `_begin_descend()`.
- Expose read-only cached/query availability API (no UI strings):
  - `can_edge_descend() -> bool` — true when grounded (`WALK` + `is_on_floor()`), not mantling, `_relatch_cd <= 0`, `grip > MIN_LATCH_GRIP`, not siphoning/spraying, and `_find_edge_descend(intent)` finds a valid drop-off face.
  - `can_climb_grab() -> bool` — true when not climbing/mantling, `_relatch_cd <= 0`, `grip > MIN_LATCH_GRIP`, not siphoning/spraying, `look_pitch` passes the floor/air pitch gate, and `_probe_grab(fwd, allow_down_air)` finds a genuine steep climbable face (`OVERHANG_MIN_Y <= n.y < _floor_cos()`). Intentionally excludes `_try_mantle_ahead()` so gentle walkable slopes (`11°–49°`) never trigger false `[Space] Climb` prompts, and so pressing `Space`—whether `W + Space` directly or a stationary `Space` hop-catch—always latches onto the probed wall.
  - `can_climb_lunge() -> bool` — true when `is_climbing()` and `(grip > 0.0 or in_clutch())` *(agent call: stays true across the brief `0.35 s` lunge cooldown so the centered climbing row does not jump horizontally on every lunge; exposes `is_lunge_ready() -> bool` if the HUD wants to dim the keycap slightly during cooldown)*.
  - `can_climb_kick() -> bool` — true when `is_climbing()` and `(grip > 0.0 or in_clutch())`.
  - `can_climb_drop() -> bool` — true when `is_climbing()`.
- **Throttling & hysteresis *(agent call)*:** `can_edge_descend` and `can_climb_grab` probe at ~`12.5 Hz` (`PROMPT_PROBE_INTERVAL := 0.08 s`) and retain a short hold-off (`PROMPT_HYSTERESIS := 0.12 s`) after going false while still in the same eligible movement mode, clearing immediately when entering `CLIMB`, starting a mantle/descend, leaving the floor (for edge descend), dying, or running out of grip.

### 5.2 Expandable Prompt Registry & Scene-Authored HUD (`game/ui/key_prompts.*`, `game/ui/key_prompt.*`)

**Scene tree in [hud.tscn](file:///home/jeremy/Development/Godot/flooded-city-tower/game/ui/hud.tscn):**
```
HUD (CanvasLayer, hud.gd)
├── ... (existing nodes unchanged)
├── ChestLocator (chest_locator.tscn)
└── KeyPrompts (key_prompts.tscn, HFlowContainer anchored bottom-center, offset_bottom = -28, grow_vertical = BEGIN)
    ├── Slot0 (key_prompt.tscn)
    ├── Slot1 (key_prompt.tscn)
    ├── Slot2 (key_prompt.tscn)
    └── Slot3 (key_prompt.tscn)
```

**Responsive Center-Bottom Wrapping Layout (User-Decided):**
- `KeyPrompts` extends `HFlowContainer` with `alignment = ALIGNMENT_CENTER`, `last_wrap_alignment = LAST_WRAP_ALIGNMENT_CENTER`, `reverse_fill = true` (fills bottom row first and wraps overflow lines upward while keeping the bottom edge flush at `offset_bottom = -28`), `grow_vertical = Control.GROW_DIRECTION_BEGIN`.
- On viewport resize / layout update, `KeyPrompts` sets its symmetric centered width to the safe lane clearing `BarStack` (`max_w = viewport_width - 2.0 * (bar_right_px + 16.0)`, ~`344 px` at `1152×648`, wider on ultrawide).
  - When prompts fit within `max_w` (e.g., 1–2 prompts on 16:9, or 3 on ultrawide), they sit in one centered horizontal row flush at `-28 px`.
  - When active prompts exceed `max_w` (e.g., 3 climbing prompts on 16:9), they wrap upward into a centered pyramid (2 prompts flush on the bottom row + 1 centered above them).
  - Fallback on very narrow `< 4:3` viewports where `max_w < 180 px`: lift `offset_bottom` above `BarStack` and widen `max_w` to `viewport_width - 56 px` so prompts remain centered and unclipped.

**Expandable Registry (`game/ui/key_prompts.gd`, `class_name KeyPrompts` extends `HFlowContainer`):**
- Holds an ordered array of prompt definitions (a lightweight inner class or typed dictionary):
  - `id: StringName` — stable identifier (e.g. `&"interact"`, `&"climb_down"`, `&"climb"`, `&"climb_lunge"`, `&"climb_kick"`, `&"climb_drop"`).
  - `action: StringName` — `InputMap` action name (e.g. `&"interact"`, `&"dive"`, `&"jump"`, `&"sprint"`).
  - `priority: int` — higher appears leftmost and wins if active prompts exceed `MAX_VISIBLE` (`3`).
  - `evaluate: Callable` — `(player: Player) -> Dictionary` (or verb `String`): returns `""` when inactive, or `{verb: String, dimmed: bool}` (or non-empty verb string) when active.
- Public extension API:
  - `register_prompt(id: StringName, action: StringName, priority: int, evaluate: Callable) -> void` (replaces existing `id` if re-registered, keeps list sorted by descending `priority`).
  - `unregister_prompt(id: StringName) -> void`.
- `_ready()` registers the 6 default contextual prompts:
  1. `&"interact"` (`&"interact"`, priority `100`): `"Open"` when `nearest_interactable().state == Pickup.State.CLOSED`, `"Take"` when `OPEN`.
  2. `&"climb_down"` (`&"dive"`, priority `80`): `"Climb Down"` when `player.climb.can_edge_descend()`.
  3. `&"climb_lunge"` (`&"sprint"`, priority `70`): `"Lunge"` when `player.climb.can_climb_lunge()` (dimmed slightly when `not player.climb.is_lunge_ready()`).
  4. `&"climb"` (`&"jump"`, priority `65`): `"Climb"` when `player.climb.can_climb_grab()`.
  5. `&"climb_kick"` (`&"jump"`, priority `60`): `"Jump Off"` when `player.climb.can_climb_kick()`.
  6. `&"climb_drop"` (`&"dive"`, priority `50`): `"Drop"` when `player.climb.can_climb_drop()`.
- **Pooled slot binding (`step(dt: float, player: Player)`):**
  - When `player == null or not player.active or player.state == Player.DEAD`, all active states clear and slots smoothly animate out.
  - Otherwise evaluates registered prompts in priority order, takes up to `MAX_VISIBLE` (`3`) active entries, and binds them stably by `id` to the pre-authored `KeyPrompt` pool (if a future caller ever raises `MAX_VISIBLE` above the scene's 4 slots, the pool grows lazily from `KEY_PROMPT_SCENE`).
  - No per-frame node creation or freeing.

**Single Prompt Item (`game/ui/key_prompt.tscn` / `game/ui/key_prompt.gd`, `class_name KeyPrompt` extends `HBoxContainer`):**
- Structure: `KeyCap` (`PanelContainer` containing `KeyLabel` centered) + `VerbLabel` (`Label`), `mouse_filter = IGNORE` on all nodes.
- **PEAK Field-Guide styling (`UiTheme`):**
  - Add `UiTheme.keycap() -> StyleBoxFlat`: `CREAM` (`#dedbc2`) fill, `PAPER_DARK` (`#c4c2ba`) `3 px` bottom border (tactile keycap lip, no dark outline), `radius = 8`, horizontal padding `9 px` / vertical `3 px`, soft black `0.30` drop shadow (`shadow_size = 6`, offset `(0, 3)`).
  - `KeyLabel`: Daruma Drop One `16 px`, `BROWN` (`#574d3d`), minimum keycap size `32×32` so single letters (`E`) form chunky rounded squares while wider keys (`Ctrl`, `Space`, `Shift`) widen naturally.
  - `VerbLabel`: Daruma Drop One `17 px`, `CREAM` (`#dedbc2`), soft black text shadow (`Color(0, 0, 0, 0.55)`, offset `(0, 2)`).
  - **Key label resolution:** Helper `KeyPrompts.action_key_text(action: StringName) -> String` inspects `InputMap.action_get_events(action)` (physical keycode / keycode / mouse button) and formats concise readable labels (`"E"`, `"Ctrl"`, `"Space"`, `"Shift"`, `"LMB"`, `"RMB"`), cached and refreshable.
- **UI Juice & Feedback (`UiSpring`, `UiJuice`, `UiFeedback`, `UiTransitions`):**
  - `UiSpring` drives show/hide (`0.0 ↔ 1.0`, stiffness `460`, damping `28`), animating alpha, scale (`0.82 → 1.0`), and a slight `6 px` upward pop on enter; snaps cleanly when `UiTransitions.is_enabled(self)` is false.
  - `UiJuice.attach(keycap)` attached once in `_ready()`.
  - New `UiFeedback` profile `prompt_pop` (`res://game/ui/system/profiles/prompt_pop.tres`, registered in `UiFeedback.KINDS`): subtle scale kick `0.10`, rotation kick `2.5°` played when a prompt appears or changes verb (e.g., `Open` → `Take`).
  - Pressing the bound `InputMap` action while a prompt is active plays `UiFeedback.play(&"activate", keycap)` and briefly tints the keycap toward `LIME_ACCENT` (`~0.14 s`) for immediate tactile confirmation.

### 5.3 Fixed 3D Chest Description (`game/world/pickup.tscn`, `game/world/pickup.gd`)

- **Closed chest:** `_label.visible = false` always (removes `"[E] Open"` from 3D space; HUD `[E] Open` replaces it).
- **Open chest & `RelicPedestal`:**
  - Strip `"  [E]"` from the label text so it displays only `"%s\n%s" % [_title, _blurb]`.
  - Switch `Label3D` in `pickup.tscn` to screen-constant sizing (`fixed_size = true`, `pixel_size = 0.0022`, `font_size = 24`, `outline_size = 6`, `autowrap_mode = TextServer.AUTOWRAP_WORD_SMART`, `width = 360.0`) so the description renders at a consistent, crisp readable size at both `1.2 m` (pickup range) and `6.0 m` (inspection range) without overflowing the viewport.
  - Lower `OPEN_LABEL_HEIGHT` from `1.95 m` to `1.48 m` (comfortably above the hovering relic emblem at `1.15 m`, staying inside the upper-center viewport when standing `1.2–2.2 m` away).
  - Widen the close-range look cone in `_update_label()`: interpolate allowed angle from `22°` at `LOOK_RANGE` (`6.0 m`) up to `45°` within `PROMPT_RANGE` (`2.6 m`) so standing close to a chest on the ground and angling the camera toward it keeps the full relic description visible while the HUD shows `[E] Take`.

### 5.4 Documentation (`docs/design-docs/world-readability.md`)

- Add **Contextual Key Reminders** to §1.1 Minimal HUD table (center-bottom, PEAK cream keycaps + short verb labels, hidden when no situational action applies).
- Update §5.2 **Two-Step Open & Opt-In Inspection** to note that `[E]` lives in the bottom-center HUD prompt while the 3D label above an open chest carries only the screen-constant relic Title + blurb.

---

## 6. Calls Made During Design (for User Review)

- **Physics-tick caching + hysteresis:** `ClimbController` updates `can_edge_descend` and `can_climb_grab` on a `0.08 s` physics timer with `0.12 s` hold-off (cleared immediately on state transitions) rather than running raycasts every render frame in `hud.gd`.
- **Wall-grab only for `[Space] Climb` (no walkable slope false positives):** `can_climb_grab()` probes `_probe_grab()` for actual steep climbable walls (`OVERHANG_MIN_Y <= n.y < _floor_cos()`) and omits `_try_mantle_ahead()` so gentle walkable hills (`11°–49°`) never show a false climb prompt, while facing a real wall shows `[Space] Climb` even before holding `W`.
- **Responsive bottom-up flow wrap (`HFlowContainer`):** Flush at `offset_bottom = -28` constrained to the symmetric center lane clearing `BarStack`, wrapping overflow rows upward centered like a pyramid (with a narrow-viewport vertical lift fallback only if `< 180 px` center width remains).
- **Stable climbing row during lunge cooldown:** `[Shift] Lunge` stays in the climbing row (slightly dimmed during the `0.35 s` cooldown) rather than popping in and out on every lunge and reflowing the other prompts.
- **Max 3 simultaneous prompts:** Capped at `3` visible prompts at once (priority order: `Interact > Climb Down > Lunge > Climb > Jump Off > Drop`) so the center-bottom row never collides with `BarStack` or `ChestLocator`.
- **Dynamic `InputMap` keycap text + tactile press kick:** Keycaps read live bindings from `InputMap` and fire a brief `LIME_ACCENT` / `UiFeedback` kick when pressed.
- **Screen-constant 3D label (`fixed_size = true`):** Chosen over fixed world-space shrinking so open-chest descriptions are equally legible at `1.2 m` and `5.5 m`.

---

## 7. Left to the Builder

- Exact `pixel_size`, `font_size`, `width`, and `OPEN_LABEL_HEIGHT` visual tuning on `pickup.tscn` / `pickup.gd` (verify in-game at `1.2 m`, `2.2 m`, and `5.0 m` in both `main.tscn` and `white_room.tscn`).
- Exact `KeyPrompt` spacing, keycap padding/min-size, `prompt_pop.tres` amplitudes, and dimmed-state alpha so the row sits cleanly balanced between `BarStack` and `ChestLocator` at `1152×648` and wider/narrower aspects.
- Clean handling of `Slot` visibility/width during `UiSpring` exit so exiting prompts fade/shrink smoothly without popping or leaving dead horizontal gaps in the `HFlowContainer`.
- Exact `InputMap` event-to-label mapping table covering physical keycodes, modifier keys (`KEY_CTRL` → `"Ctrl"`, `KEY_SHIFT` → `"Shift"`, `KEY_SPACE` → `"Space"`), and mouse buttons (`LMB`, `RMB`, `MMB`) for future actions.
