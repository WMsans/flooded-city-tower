# PEAK-Style Unified UI System & Compounding Health/Exposure Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a self-contained Classic PEAK Tactile UI system (`UiTheme`, `UiSpring`, `UiJuice`, `UiTransitions`, `UiFeedback`, shader-clipped `Bar`), rework `Player`/`Exposure` into direct PEAK-style compounding vitality, strip the HUD down to strict PEAK minimalism, and unify `EndScreen`.

**Architecture:** All shared UI styling, procedural icons, damped-spring juice, headless-safe transitions, `.tres` feedback profiles, and the capsule `Bar` control live under `game/ui/system/` with zero autoloads and zero external addons. `Player` + `Exposure` unify Injury (`MAX_HEALTH - health`), Frost (`exposure.cold * 100`), and Scorch (`exposure.heat * 100`) under one `effective_health()` check; `HUD` and `EndScreen` consume the shared `game/ui/system/` primitives directly.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Godot CanvasItem GLSL shader (`bar_clip.gdshader`), headless test runner (`tests/run.sh` + `TestLib`).

**Spec:** [docs/superpowers/specs/2026-12-26-peak-ui-and-compounding-health-design.md](../specs/2026-12-26-peak-ui-and-compounding-health-design.md)

## Global Constraints

- **Godot 4.8 Forward Plus**, `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"`.
- **Zero autoloads:** do not add `[autoload]` entries to `project.godot`; the UI system must remain completely self-contained.
- **Zero external addons:** do not depend on `richtext2` or any external UI plugin.
- **Strict PEAK minimalism:** zero numeric tank counters, zero HP numbers, zero material-name readout text, and zero `ReticlePrompts` on the HUD.
- **No per-frame Control churn:** `Bar` and `ChemRow` must reuse/draw without freeing/recreating child nodes on every update.
- **Headless determinism:** all animations/transitions gate on `UiTransitions.is_enabled(node)` (false under `--headless` unless `UiTransitions.force_enabled = true`).
- **Existing test contracts preserved:** `EndScreen` keeps `Panel/Box/{Title,Seed,Same,New}`; `Player` keeps `MAX_HEALTH = 100.0`, `health`, `hurt()`, `heal_full()`, and child `&"Exposure"` with `cold`/`heat` in `[0.0, 1.0]`; `game/ui/num.gd` stays intact for `tests/test_siphon_spray.gd`.

## Review Focus

1. **Bidirectional compounding death:** dying from `hurt()` adding Injury onto existing Frost/Scorch AND dying from Frost/Scorch creeping into existing Injury must both fire `died` exactly once and cancel any active `_mantle` (pinned in Task 3).
2. **Overflowing right-side segments (`injury + frost + scorch > 1.0`):** `Bar` and `HUD` must clamp combined right-side fractions cleanly within `[0.0, 1.0]` with non-negative alive width and no overlapping segments (pinned in Tasks 2 & 4).
3. **Sustained DPS / continuous spray throttling & empty tank reset:** continuous Night Water hurt and continuous spraying throttle `UiFeedback.play` kicks (~`0.25–0.35 s`) so bars pulse cleanly instead of vibrating every physics frame; emptying a tank clears all storage segments and hides all chemistry badges cleanly (pinned in Task 4).
4. **Freed targets & headless gating in `UiFeedback` / `UiTransitions`:** passing a freed `Control` to `UiFeedback.play` must be a safe no-op (untyped `target` parameter in Godot 4.8), and `Bar` / `UiTransitions` must snap immediately under `--headless` while animating smoothly when `UiTransitions.force_enabled = true` (pinned in Tasks 1 & 2).
5. **Repeated `EndScreen.show_end()` & extreme `Deep Tank` capacity:** calling `show_end()` multiple times must never double-connect `Same`/`New` button signals; extreme `Deep Tank` capacity (`> 1e12`) or `capacity == 0` must never divide by zero or overflow `tick_count` (`3..11`) (pinned in Tasks 4 & 5).

---

### Task 1: Self-Contained UI System Foundation (`UiTheme`, `UiSpring`, `UiJuice`, `UiTransitions`, `UiFeedback`)

**Files:**
- Create: `game/ui/system/ui_theme.gd`
- Create: `game/ui/system/ui_spring.gd`
- Create: `game/ui/system/ui_juice.gd`
- Create: `game/ui/system/ui_transitions.gd`
- Create: `game/ui/system/ui_feedback_profile.gd`
- Create: `game/ui/system/ui_feedback.gd`
- Create: `game/ui/system/profiles/hurt.tres`
- Create: `game/ui/system/profiles/dawn_heal.tres`
- Create: `game/ui/system/profiles/siphon.tres`
- Create: `game/ui/system/profiles/spray.tres`
- Create: `game/ui/system/profiles/relic_pickup.tres`
- Create: `game/ui/system/profiles/hover.tres`
- Create: `game/ui/system/profiles/activate.tres`
- Test: `tests/test_ui_system.gd`

**Interfaces:**
- Consumes: `Mat` (`game/materials/material_ids.gd`), `Relics.TIER_COLOR` (`game/relics/relics.gd`).
- Produces:
  - `UiTheme`: palette constants (`INK`, `TRACK`, `PANEL`, `TEXT`, `TEXT_MUTED`, `ACCENT`, `HEALTH_OK_TOP`, `HEALTH_OK_BOT`, `HEALTH_LOW_TOP`, `HEALTH_LOW_BOT`, `INJURY_A`, `INJURY_B`, `FROST_TOP`, `FROST_BOT`, `SCORCH_TOP`, `SCORCH_BOT`, `CHEM_COLORS`, `MAT_COLORS`), `static func theme() -> Theme`, `static func panel(rim := INK) -> StyleBoxFlat`, `static func chip(rim := INK) -> StyleBoxFlat`, `static func toast(rim: Color) -> StyleBoxFlat`, `static func material_color(mat_id: int, fallback: VoxelMaterialDef = null) -> Color`, `static func draw_icon(canvas: CanvasItem, kind: StringName, center: Vector2, size: float, color := Color.WHITE) -> void`.
  - `UiSpring`: `var value: float`, `var velocity: float`, `var rest: float`, `var stiffness: float`, `var damping: float`, `var max_offset: float`, `func _init(rest_in: float)`, `func step(delta: float) -> void`.
  - `UiJuice`: `var scale_spring: UiSpring`, `var rotation_spring: UiSpring`, `var writes_parent: bool`, `func juice_up(scale_amp: float, rotation_amp_rad: float) -> void`, `func scale_value() -> float`, `func rotation_value() -> float`, `func advance(delta: float) -> void`, `static func of(target: Node) -> UiJuice`, `static func attach(target: CanvasItem) -> UiJuice`.
  - `UiTransitions`: `static var force_enabled: Variant`, `static func is_enabled(node: Node) -> bool`, `static func reset_for_tests() -> void`, `static func tween_enter_panel(panel: Control, scrim: ColorRect = null, duration := 0.26) -> Tween`.
  - `UiFeedbackProfile`: `@export var scale_kick: float`, `@export var rotation_kick_deg: float`, `@export var flash_color: Color`, `@export var flash_duration: float`.
  - `UiFeedback`: `const KINDS: Array[StringName]`, `static var rng: RandomNumberGenerator`, `static func profile(kind: StringName) -> UiFeedbackProfile`, `static func play(kind: StringName, target, overrides := {}) -> void`, `static func attach_button(button: BaseButton) -> void`.

- [ ] **Step 1: Write the failing test in `tests/test_ui_system.gd`**

Create `tests/test_ui_system.gd` extending `TestLib` asserting:
- `UiTheme.theme()` returns the same cached `Theme` instance on repeated calls and styles `PanelContainer`, `Button` (all 5 states), and `Label`.
- `UiTheme.MAT_COLORS` covers all 25 `Mat` IDs (`0..24`), and `UiTheme.material_color(Mat.RUBBLE)`, `Mat.CONCRETE`, `Mat.FOAM`, `Mat.TIMBER`, and `Mat.RUBBER` are pairwise distinct (none equal to pure `Color.WHITE`).
- `UiSpring.new(1.0)`: setting `value = 0.0` and stepping `1.0 s` in `1/60` increments converges within `0.01` of `1.0`; stepping a stalled `5.0 s` frame remains bounded within `[rest - max_offset, rest + max_offset]`.
- `UiJuice.attach(ctrl)` is idempotent (only one `"Juice"` child); `juice_up(0.12, deg_to_rad(4.0))` perturbs `ctrl.scale` after `advance(0.03)` and returns to `Vector2.ONE` after `advance(0.35)`.
- `UiTransitions.is_enabled(ctrl)` is `false` under `--headless`, flips to `true` when `UiTransitions.force_enabled = true`, and resets via `UiTransitions.reset_for_tests()`.
- `UiFeedback.profile(k)` loads a non-null `UiFeedbackProfile` for every kind in `[&"hurt", &"dawn_heal", &"siphon", &"spray", &"relic_pickup", &"hover", &"activate"]`.
- `UiFeedback.play(&"hurt", ctrl)` triggers a juice kick on `ctrl`, and `UiFeedback.play(&"hurt", freed_ctrl)` on a freed Control is a clean no-op without errors.
- `UiFeedback.attach_button(btn)` attaches `UiJuice`, is idempotent when called twice, lowers `scale_spring.rest` on `button_down`, and restores `1.0` on `button_up`.
- `project.godot` contains no `[autoload]` section.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh ui_system`
Expected: FAIL (missing `UiTheme` / `UiSpring` / `UiJuice` / `UiTransitions` / `UiFeedback` classes).

- [ ] **Step 3: Implement `UiSpring`, `UiJuice`, `UiTransitions`, `UiFeedbackProfile`, `UiFeedback`, `.tres` profiles, and `UiTheme`**

- `game/ui/system/ui_spring.gd`: port damped semi-implicit Euler spring from `roguelike-star`'s `ChSpring` (`MAX_OFFSET = 2.0`, `MAX_STEP = 1.0/120.0`, `stiffness = 400.0`, `damping = 38.0`; cap substeps per call so huge stalls never hang).
- `game/ui/system/ui_juice.gd`: port `ChJuice` (`SQUASH = 0.6`, `BEAT_TIME = 0.3`, `SCALE_OMEGA = 50.0`, `ROTATION_OMEGA = 42.0`, `MAX_SCALE_OFFSET = 0.35`, `MAX_ROTATION_OFFSET = deg_to_rad(25.0)`), centering `pivot_offset = control.size * 0.5` on `Control` targets.
- `game/ui/system/ui_transitions.gd`: port `ChTransitions` (`is_enabled`, `force_enabled`, `reset_for_tests`) plus `tween_enter_panel(panel, scrim, duration)` (drop `-40 px`, scale `0.86 -> 1.0` with `TRANS_BACK`/`EASE_OUT`, alpha `0 -> 1`, optional scrim alpha `0 -> 0.48`, returning `null` and snapping immediately when `not is_enabled(panel)`).
- `game/ui/system/ui_feedback_profile.gd`: `Resource` with `scale_kick`, `rotation_kick_deg`, `flash_color` (default `Color(1, 1, 1, 0)`), `flash_duration` (default `0.0`).
- `game/ui/system/ui_feedback.gd`: self-contained static dispatcher (no autoload). Caches profiles in `static var _profiles: Dictionary`, uses `static var rng := RandomNumberGenerator.new()`. `play(kind, target, overrides)` keeps `target` untyped, checks `is_instance_valid(target)`, kicks `UiJuice.of(target)` if present (randomizing rotation sign), and calls `target.flash(color, dur)` if `flash_duration > 0.0` and `target.has_method(&"flash")`. `attach_button(button)` calls `UiJuice.attach(button)` and idempotently wires `pressed -> activate`, `mouse_entered -> hover`, `button_down -> scale_spring.rest = 0.94`, `button_up -> scale_spring.rest = 1.0`.
- `game/ui/system/profiles/*.tres`: create the 7 tuned profiles (`hurt`: scale `0.09`, rot `2.5`; `dawn_heal`: scale `0.11`, rot `0.0`, flash white `0.40 s`; `siphon`: scale `0.05`, rot `1.2`; `spray`: scale `-0.04`, rot `1.0`; `relic_pickup`: scale `0.14`, rot `3.0`; `hover`: scale `0.04`, rot `0.8`; `activate`: scale `0.08`, rot `1.5`).
- `game/ui/system/ui_theme.gd`: implement Classic PEAK Tactile palette, cached `Theme`, `panel`/`chip`/`toast`/`button` rounded ink-outlined `StyleBoxFlat`s (`3 px` `#111822` border, hard bottom drop shadow `(0, 3)`), curated `MAT_COLORS` for all 25 `Mat` IDs (`0..24`), and procedural vector icons in `draw_icon` (`&"injury"`, `&"frost"`, `&"scorch"`, `&"fire"`, `&"wet"`, `&"oil"`, `&"charge"`).

- [ ] **Step 4: Run test to verify it passes**

Run: `tests/run.sh ui_system`
Expected: `0 failed`

- [ ] **Step 5: Commit**

```bash
git add game/ui/system/ tests/test_ui_system.gd
git commit -m "feat(ui): add self-contained PEAK UI theme, juice, spring, transitions, and feedback system"
```

---

### Task 2: Shared Shader-Clipped Capsule `Bar` Control

**Files:**
- Create: `game/ui/system/bar_clip.gdshader`
- Create: `game/ui/system/bar.gd`
- Modify: `tests/test_ui_system.gd`

**Interfaces:**
- Consumes: `UiTheme`, `UiSpring`, `UiTransitions`.
- Produces:
  - `Bar` (`extends Control`):
    - `@export var bar_height: float = 28.0`
    - `@export var corner_radius: float = -1.0` (`< 0` uses `size.y * 0.5`)
    - `@export var outline_width: float = 3.0`
    - `@export var divider_width: float = 2.0`
    - `@export var tick_count: int = 0`
    - `func set_segments(segments: Array[Dictionary]) -> void` — dict keys: `id: StringName`, `fraction: float`, `color: Color`, optional `color_bottom: Color`, `side: StringName` (`&"left"` / `&"right"`), `striped: bool`, `icon: StringName`, `icon_color: Color`.
    - `func get_segment_fraction(id: StringName) -> float` (returns displayed fraction `0.0..1.0`).
    - `func get_target_fraction(id: StringName) -> float` (returns target fraction `0.0..1.0`).
    - `func flash(color: Color, duration: float) -> void`.
    - `func get_segment_rect(id: StringName) -> Rect2` (for layout/clamping tests).

- [ ] **Step 1: Add failing `Bar` tests to `tests/test_ui_system.gd`**

Extend `tests/test_ui_system.gd` with a `_test_bar()` section asserting:
- Instantiating `Bar.new()` with size `Vector2(280, 30)` adds only its static internal layer(s) once; calling `set_segments(...)` 20 times with varying segment counts does not change `bar.get_child_count()`.
- Under headless (`UiTransitions.is_enabled(bar) == false`), `set_segments` snaps `get_segment_fraction` immediately to target: left `&"alive"` (`0.55`) starts at `x = 0` with width `0.55 * inner_w`, right `&"injury"` (`0.25`) touches right edge, right `&"frost"` (`0.20`) sits flush immediately left of `&"injury"`.
- Overflowing right-side segments (`injury = 0.70`, `frost = 0.50`, `scorch = 0.30` alongside `alive = 0.0`) clamp strictly inside `[0.0, inner_w]` with non-overlapping rects and zero negative widths.
- With `UiTransitions.force_enabled = true`, updating `&"alive"` from `1.0` to `0.5` eases smoothly via `UiSpring` (intermediate fraction strictly between `0.5` and `1.0` after 2 frames, converging near `0.5` after `0.5 s`), then `UiTransitions.reset_for_tests()`.
- `tick_count` clamps non-negative; `flash(Color.WHITE, 0.4)` activates and decays back to `0.0`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh ui_system`
Expected: FAIL (`Bar` class not found).

- [ ] **Step 3: Implement `game/ui/system/bar_clip.gdshader` and `game/ui/system/bar.gd`**

- Structure `Bar` cleanly with zero per-update child churn:
  - Background drop-shadow drawn directly in `Bar._draw()` (rounded capsule offset `(0, 3)` in `Color(0.04, 0.06, 0.09, 0.65)`).
  - One internal child `_fill_layer` (`Control`, `PRESET_FULL_RECT`, `MOUSE_FILTER_IGNORE`) carrying `ShaderMaterial` (`bar_clip.gdshader`) that SDF-clips all drawn segment fills, vertical gradients, 45° diagonal Injury stripes, subtle top specular band, capacity ticks, `2 px` vertical ink dividers between adjacent visible segments, and flash overlay cleanly inside the inner capsule rect (anti-aliased via `fwidth` / `smoothstep`).
  - One internal child `_overlay_layer` (`Control`, `PRESET_FULL_RECT`, `MOUSE_FILTER_IGNORE`) drawing the crisp `3 px` `#111822` outer rounded-capsule outline (via `StyleBoxFlat` with transparent fill) and centered embedded icons (`UiTheme.draw_icon`) for any segment whose rendered pixel width `>= size.y * 0.95`.
- Segment layout algorithm:
  - Clamp each incoming `fraction` to `[0.0, 1.0]`.
  - Compute left-side segments (`side == &"left"`) stacking from `0.0` upward, capped so cumulative width never exceeds `inner_w`.
  - Compute right-side segments (`side == &"right"`) stacking from `inner_w` leftward (first right-side segment touches right edge), capped so cumulative width never exceeds `inner_w` (and left-side segments yield if `left + right > inner_w` so right-side hazards always read accurately).
  - Track a `UiSpring` per segment `id` (`stiffness = 520.0`, `damping = 42.0`); snap immediately when `not UiTransitions.is_enabled(self)`. Remove stale springs once removed segments decay to `0.0`.

- [ ] **Step 4: Run test to verify it passes**

Run: `tests/run.sh ui_system`
Expected: `0 failed`

- [ ] **Step 5: Commit**

```bash
git add game/ui/system/bar_clip.gdshader game/ui/system/bar.gd tests/test_ui_system.gd
git commit -m "feat(ui): add reusable shader-clipped capsule Bar control"
```

---

### Task 3: Compounding Health & Exposure Mechanics + Design Docs

**Files:**
- Modify: `game/player/player.gd`
- Modify: `game/player/exposure.gd`
- Modify: `docs/design-docs/balancing-and-pacing.md`
- Modify: `docs/design-docs/world-readability.md`
- Test: `tests/test_exposure.gd`

**Interfaces:**
- Consumes: `Weather.body_strength_at(y)`, `Weather.active()`, `Weather.squall()`, `WindCone.sheltered(...)`, `ChemBody`.
- Produces:
  - `Player`:
    - `func injury() -> float` (`MAX_HEALTH - health`)
    - `func effective_health() -> float` (`maxf(0.0, health - (exposure.cold + exposure.heat) * MAX_HEALTH)` when `exposure != null`, else `health`)
    - `func check_vitality() -> void` (calls `die()` if `state != DEAD` and `effective_health() <= 0.0`)
    - `func die() -> void` (sets `state = DEAD`, `velocity = Vector3.ZERO`, kills `_mantle`, emits `died.emit(self)`)
    - `hurt(amount: float)` reduces `health`, emits `health_changed`, and calls `check_vitality()`.
    - `heal_full()` restores `health = MAX_HEALTH`, calls `exposure.clear()`, and emits `health_changed`.
  - `Exposure`:
    - `const COLD_FILL := 35.0`, `const COLD_SQUALL_FILL := 16.0`, `const HEAT_FILL := 32.0`, `const HEAT_FLARE_FILL := 16.0`, `const FIRE_REACH := 6.0`, `const LINGER := 3.0`, `const LINGER_MOVE := 2.0`, `const DRAIN_COLD := 3.0`, `const DRAIN_HEAT := 4.0` (no `DPS` constant).
    - `var cold: float = 0.0` (`0..1`), `var heat: float = 0.0` (`0..1`).
    - `func clear() -> void` (resets `cold`, `heat`, `_fire_clock`, `_by_fire`, `_anchor_set`, `_linger`).

- [ ] **Step 1: Rewrite `tests/test_exposure.gd` for direct compounding vitality**

Update `tests/test_exposure.gd` to assert:
- `Exposure` constants match `COLD_FILL=35.0`, `COLD_SQUALL_FILL=16.0`, `HEAT_FILL=32.0`, `HEAT_FLARE_FILL=16.0`, `FIRE_REACH=6.0`, `LINGER=3.0`, `LINGER_MOVE=2.0`, and `not consts.has("DPS")`.
- Cold Snap at `+80 m` fills `cold` at `1.0 / 35.0` per second (`~0.1` in `3.5 ± 0.4 s`, full in `35 ± 1.5 s` when uninjured) and kills at `cold >= 1.0` without reducing `p.health` (permanent Injury stays `0`).
- Cold Snap at waterline fills at `0.55 / 35.0` per second; Dusk uses `body_strength_at` (not `Weather.ramp()`); wet body fills `2×` faster; leeward shelter keeps lull rate vs squall (`16/35`).
- Heatwave standing still at `+80 m` begins after `3.0 s` linger and fills at `1.0 / 32.0` per second; walking a 10 m loop keeps `heat < 0.3`; wet body drops `heat` via `DRAIN_HEAT`.
- Fire within `6 m` (hot block or burning timber) clears `cold`; hot block beyond `6 m` does not.
- **Compounding lethality (both directions):**
  - Direction A: `p.hurt(60.0)` (`health == 40.0`, `injury == 60.0`) in Cold Snap at `+80 m` kills `p` as soon as `cold` reaches `>= 0.40` (emitting `died` once, `p.state == Player.DEAD`, `p.effective_health() == 0.0`).
  - Direction B: with `cold == 0.50` (`50` Frost), calling `p.hurt(50.0)` kills `p` immediately (`p.state == Player.DEAD`, `died` emitted once).
- **Dawn reset:** with `p.hurt(40.0)` and `cold = 0.35`, calling `p.heal_full()` restores `p.health == 100.0`, `e.cold == 0.0`, `e.heat == 0.0`, and `p.effective_health() == 100.0`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh exposure`
Expected: FAIL (old `COLD_FILL=20`, `DPS=5.0`, missing `effective_health()` / compounding death).

- [ ] **Step 3: Implement compounding vitality in `game/player/player.gd` and `game/player/exposure.gd`, and update design docs**

- In `game/player/player.gd`:
  - Add `injury() -> float`, `effective_health() -> float`, `check_vitality() -> void`, and `die() -> void`.
  - Update `hurt(amount: float)` to call `check_vitality()` instead of inline `if health == 0.0:` death logic.
  - Update `heal_full()` to call `if exposure != null: exposure.clear()` before emitting `health_changed`.
- In `game/player/exposure.gd`:
  - Update `COLD_FILL := 35.0`, `COLD_SQUALL_FILL := 16.0`, `HEAT_FILL := 32.0`, `HEAT_FLARE_FILL := 16.0`; remove `DPS`.
  - Add `clear() -> void`.
  - Replace the bottom `if cold >= 1.0: p.hurt(...)` / `if heat >= 1.0: p.hurt(...)` block with `if cold + heat > 0.0: p.check_vitality()` (runs only inside `_physics_process` when `p.active` and `p.state != Player.DEAD`).
- Update `docs/design-docs/balancing-and-pacing.md` (§3.1, §4 table, altitude scaling table) and `docs/design-docs/world-readability.md` (§1.1 minimal HUD table) to document the compounding bar and updated rates.

- [ ] **Step 4: Run exposure, player, and run tests to verify they pass**

Run: `tests/run.sh exposure player run`
Expected: `0 failed` for all three suites.

- [ ] **Step 5: Commit**

```bash
git add game/player/player.gd game/player/exposure.gd tests/test_exposure.gd docs/design-docs/balancing-and-pacing.md docs/design-docs/world-readability.md
git commit -m "feat(player): rework health and exposure into PEAK-style compounding vitality"
```

---

### Task 4: Strict PEAK Minimal HUD (`hud.gd` + `hud.tscn`, removing `reticle_prompts.gd`)

**Files:**
- Modify: `game/ui/hud.gd`
- Modify: `game/ui/hud.tscn`
- Delete: `game/ui/reticle_prompts.gd` (and `game/ui/reticle_prompts.gd.uid` if present)
- Test: `tests/test_hud.gd`

**Interfaces:**
- Consumes: `UiTheme`, `UiJuice`, `UiTransitions`, `UiFeedback`, `Bar`, `Player` (`health`, `injury()`, `effective_health()`, `health_changed`, `exposure`, `chem`, `sprayer.tank`, `sprayer.relics`, `sprayer.changed`), `Relics.TIER_COLOR`, `Mat.set_()`.
- Produces:
  - `HUD` (`game/ui/hud.tscn` / `hud.gd`) exposing stable child names for inspection/tests: `Vignette`, `Crosshair`, `BarStack/ChemRow`, `BarStack/StorageBar` (`Bar`), `BarStack/HealthBar` (`Bar`), `RelicRow` (`HFlowContainer`), `Toasts` (`VBoxContainer`).

- [ ] **Step 1: Rewrite `tests/test_hud.gd` for the strict PEAK minimal HUD**

Update `tests/test_hud.gd` to assert:
- **Strict minimal structure:** `ReticlePrompts`, `TankNumber`, `Readout`, `MixBar`, and `Hint` are all `null` (removed); `Vignette` (`ColorRect` with `ShaderMaterial`), `Crosshair`, `BarStack/ChemRow`, `BarStack/StorageBar` (`Bar`), `BarStack/HealthBar` (`Bar`), `RelicRow` (`HFlowContainer`), and `Toasts` (`VBoxContainer`) exist; zero numeric tank labels anywhere in `HUD`.
- **Compounding `HealthBar`:**
  - Starts with `&"alive" == 1.0`, `&"injury" == 0.0`, `&"frost" == 0.0`, `&"scorch" == 0.0`.
  - After `p.hurt(40.0)`: `&"injury" == 0.4`, `&"alive" == 0.6`.
  - Adding `p.exposure.cold = 0.25`: `&"injury" == 0.4`, `&"frost" == 0.25`, `&"alive" == 0.35`.
  - Overflow case (`p.exposure.cold = 0.50`, `p.exposure.heat = 0.30` while `injury == 0.40`): `&"alive" == 0.0` and `injury + frost + scorch <= 1.0 + 0.001`.
  - Below `25` effective HP, alive segment color shifts to low-health red (`r > 0.6 && g < 0.45`).
  - `p.heal_full()` restores `&"alive" == 1.0`, clears `&"injury"`, `&"frost"`, `&"scorch"`, and triggers Dawn flash.
  - Sustained hurt calls within `0.05 s` throttle `UiFeedback.play(&"hurt", ...)` so beats do not fire every single frame.
- **Zero-number `StorageBar` & `ChemRow`:**
  - Empty tank: `StorageBar` has `0` visible fill (`total_fill == 0.0`), all `ChemRow` badges hidden.
  - Stocking `60` Foam + `90` Concrete (`capacity == 300`): `StorageBar` shows 2 material segments with fractions `0.30` (Concrete, sorted first) and `0.20` (Foam), leaving `50%` empty dark track, using distinct `UiTheme.material_color` swatches (Concrete != Foam != pure white).
  - Setting `wetness = 0.8`, `temperature = 900.0`, `oil = 0.2` on held material lights up exactly `2` chemistry badges (`&"fire"`, `&"wet"`), ignoring trace oil (`<= 0.3`).
  - Adding `Deep Tank` relics (`×1`, `×2`, and extreme `tank.capacity = 1_000_000_000_000`) increases `StorageBar.tick_count` monotonically within `[3, 11]`; `tank.capacity = 0` guard produces `0.0` fill without error.
  - `empty_tank(p)` clears all storage segments and hides every `ChemRow` badge.
- **`RelicRow`, `Toasts`, and `Vignette`:**
  - Adding `deep_tank` twice renders 1 chip containing `"Deep Tank ×2"` and spawns an animated toast that frees after `3.0 s` (+ fade).
  - `Vignette` exposes `set_tint`/`get_tint` for all 6 kinds, tracks `hurt` / `night_water` / `cold` / `heat` / `fire` / `shock`, and keeps max edge alpha restrained (`<= 0.65`).

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh hud`
Expected: FAIL (old HUD nodes still present, `BarStack/HealthBar` and `BarStack/StorageBar` missing).

- [ ] **Step 3: Delete `game/ui/reticle_prompts.gd` and rebuild `game/ui/hud.tscn` + `game/ui/hud.gd`**

- Delete `game/ui/reticle_prompts.gd` (and `.uid` if present).
- Update `game/ui/hud.tscn` to contain only the root `HUD` `CanvasLayer` with `hud.gd` (or clean scene children for `Crosshair` + `BarStack` + `RelicRow` + `Toasts` wired cleanly in code/scene with `UiTheme.theme()`).
- Implement `game/ui/hud.gd`:
  - `Vignette`: keep shader overlay, cap final alpha at `0.65`, drive `hurt` from `p.injury() / Player.MAX_HEALTH`, `cold` from `maxf(p.exposure.cold, p.chem.frozen)`, `heat` from `p.exposure.heat`, plus `night_water`, `fire`, `shock`.
  - `Crosshair`: tiny centered `Control` drawing a crisp `3 px` white dot with `2 px` `UiTheme.INK` stroke.
  - `BarStack` (`VBoxContainer`, `PRESET_BOTTOM_LEFT`, `offset_left = 24`, `offset_bottom = -24`, `separation = 6`):
    - `ChemRow`: pre-allocates 5 pooled `22 × 22 px` circular ink-outlined badge `Control`s (`&"fire"`, `&"wet"`, `&"oil"`, `&"frost"`, `&"charge"`), toggling `.visible` based on max state across `tank.held` (`temperature > 100.0 or fire_strength > 0.3`, others `> 0.3`).
    - `StorageBar` (`Bar`, `280 × 20 px`, `UiJuice.attach`): draws sorted material chunks (`amount / max(capacity, 1)`), updates `tick_count = clampi(3 + 2 * floori(log(maxf(float(cap) / float(Tank.BASE_CAPACITY), 1.0)) / log(2.0)), 3, 11)`, triggers throttled (`0.25 s`) `siphon` / `spray` feedback beats when tank total rises or falls.
    - `HealthBar` (`Bar`, `280 × 30 px`, `UiJuice.attach`): feeds `&"alive"` (left) + `&"injury"`, `&"frost"`, `&"scorch"` (right, clamped to remaining room), pulses red below `25` effective HP, triggers throttled (`0.28 s`) `UiFeedback.play(&"hurt", _health_bar)` on injury increase and `UiFeedback.play(&"dawn_heal", _health_bar)` on Dawn restore.
  - `RelicRow` (`HFlowContainer`, `PRESET_TOP_LEFT`, `offset_left = 24`, `offset_top = 24`, `max_width ~420`): renders `UiTheme.chip()` pills with an `8 px` tier-colored dot + relic title (+ `×N`).
  - `Toasts` (`VBoxContainer`, `PRESET_CENTER_TOP`, `offset_top = 28`): creates `UiTheme.toast(tier_color)` panel on new relic stack, attaches `UiJuice`, plays `UiFeedback.play(&"relic_pickup", toast)`, holds `3.0 s`, fades out when `UiTransitions.is_enabled(toast)` is true, then frees.

- [ ] **Step 4: Run test to verify it passes**

Run: `tests/run.sh hud`
Expected: `0 failed`

- [ ] **Step 5: Commit**

```bash
git add -A game/ui/ tests/test_hud.gd
git commit -m "feat(ui): rebuild HUD into strict PEAK minimal Health and Storage bars"
```

---

### Task 5: Unified `EndScreen` + Full Test Suite Verification

**Files:**
- Modify: `game/run/end_screen.gd`
- Modify: `game/run/end_screen.tscn`
- Modify: `tests/test_hud.gd` (add `EndScreen` test section)

**Interfaces:**
- Consumes: `UiTheme`, `UiJuice`, `UiTransitions`, `UiFeedback`.
- Produces:
  - `EndScreen` (`game/run/end_screen.gd` / `.tscn`): preserves `Panel/Box/{Title,Seed,Same,New}` node paths, `signal again(same_seed: bool)`, and `func show_end(how: StringName, run_seed: int) -> void`.

- [ ] **Step 1: Add failing `EndScreen` tests to `tests/test_hud.gd`**

Extend `tests/test_hud.gd` with an `_test_end_screen()` section asserting:
- Instantiating `game/run/end_screen.tscn` keeps `Panel/Box/Title`, `Panel/Box/Seed`, `Panel/Box/Same`, `Panel/Box/New`, applies `UiTheme.theme()` to `Panel`, has a `Scrim` `ColorRect`, and attaches `UiJuice` to `Same` and `New`.
- Calling `show_end(&"died", 42)` sets `Title.text == "You died."`, `Seed.text == "seed 42"`, `visible == true`, and full opacity (`modulate.a == 1.0`, `scale == Vector2.ONE`) in headless mode.
- Calling `show_end(&"won", 7)` a second time and pressing `Same` emits `again(true)` **exactly once** (no duplicate signal connection).
- With `UiTransitions.force_enabled = true`, `show_end(&"won", 7)` runs the enter transition (`Scrim.color.a` reaches `> 0.4` after `0.35 s`), then `UiTransitions.reset_for_tests()`.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh hud`
Expected: FAIL (missing `UiTheme.theme()`, missing `Scrim`, double signal connection on repeated `show_end`).

- [ ] **Step 3: Unify `game/run/end_screen.tscn` and `game/run/end_screen.gd`**

- Keep exact scene node paths `Panel/Box/Title`, `Panel/Box/Seed`, `Panel/Box/Same`, `Panel/Box/New` in `end_screen.tscn`; add `Scrim` `ColorRect` behind `Panel` (`PRESET_FULL_RECT`, `mouse_filter = IGNORE`, `color = Color(UiTheme.INK, 0.48)`).
- In `end_screen.gd`:
  - In `_ready()`: apply `UiTheme.theme()` and `UiTheme.panel()` to `$Panel`, style `$Panel/Box` separation (`12`), style `Title` (size `26`, `UiTheme.TEXT`) and `Seed` (size `14`, `UiTheme.TEXT_MUTED`), connect `Same.pressed` and `New.pressed` once in `_ready()` (so repeated `show_end()` never duplicates), and call `UiFeedback.attach_button` on both buttons.
  - In `show_end(how: StringName, run_seed: int)`: set `Input.mouse_mode = Input.MOUSE_MODE_VISIBLE`, update `Title` & `Seed`, set `visible = true`, and call `UiTransitions.tween_enter_panel($Panel, $Scrim)`.

- [ ] **Step 4: Run the full headless test suite and check `project.godot`**

Run: `tests/run.sh`
Expected: Every test suite prints `0 failed`, exit code `0`, and `grep -c '\[autoload\]' project.godot` returns `0`.

- [ ] **Step 5: Commit**

```bash
git add game/run/end_screen.gd game/run/end_screen.tscn tests/test_hud.gd
git commit -m "feat(ui): unify EndScreen with PEAK theme, scrim, enter transition, and button juice"
```
