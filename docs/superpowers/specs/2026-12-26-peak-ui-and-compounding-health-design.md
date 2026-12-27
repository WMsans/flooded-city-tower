# PEAK-Style Unified UI System & Compounding Health/Exposure Design

Date: 2026-12-26. Project: **Flooded City Tower** (Godot 4.8, Forward Plus).

---

## 1. Intent & Why

The current HUD (`game/ui/hud.gd`, `game/ui/hud.tscn`) and end screen (`game/run/end_screen.tscn`) feel cluttered and inconsistent: nine disparate unstyled controls (`ReticlePrompts` unused in gameplay, a 40px rolling `TankNumber`, a `MixBar` that stretches to 100% width even at 1% full, a separate `Readout` label with unicode dots, raw Godot `ProgressBar` and labels), with no shared theme, motion, or visual polish. Meanwhile, Cold Snap and Heatwave exposure currently fills a hidden two-stage timer for `18–20 s` before ticking `5 HP/s`, which hides immediate environmental pressure and fails to compound visibly with prior injury.

This pass replaces that clutter with:
1. **Strict PEAK-style HUD simplicity:** two chunky, tactile capsule bars (`Bar`)—a compounding **Health** bar and a zero-number **Storage** bar—paired with minimal top-left relic chips, animated pickup toasts, subtle screen-edge vignettes, and a unified `EndScreen`.
2. **A self-contained, reusable UI system** (no autoloads) ported and adapted from `roguelike-star`'s theme, damped-spring juice, data-driven feedback profiles, and headless-safe transitions so every current and future screen shares one cohesive look and tactile feel.
3. **A PEAK-style compounding Health & Exposure model:** Injury locks in permanently from the right until Dawn; Cold Snap **Frost** (cyan) and Heatwave **Scorch** (orange) creep directly in from the right; counterplay (hearth, water/moving) pushes Frost/Scorch straight back out; hitting `Injury + Frost + Scorch >= 100` downs/kills the player.

Success: on first sight, a player reads remaining health, permanent injury, incoming Frost/Scorch, tank fullness, material mix, and live tank chemistry from two crisp bottom-left bars with zero text clutter, and every UI interaction/event feels springy and unified.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- **One self-contained UI system (`game/ui/system/`):** zero autoloads, zero external addons (`richtext2` not required), one source of truth for Classic PEAK Tactile styling, icons, damped springs, squash/wiggle juice, feedback profiles, and headless-safe transitions.
- **One reusable `Bar` control:** shader-clipped rounded capsule supporting left-to-right and right-to-left compounding segments, diagonal Injury stripes, capacity ticks, embedded icons, smooth spring chase, and flash pulses—used for both Health and Storage.
- **Strict PEAK minimal HUD:** cut `ReticlePrompts`, `TankNumber`, and `Readout`; fold tank fill, material mix, capacity scale, and chemistry badges cleanly into the Storage bar unit.
- **Direct compounding Health & Exposure:** remove the two-stage hidden timer + `5 HP/s` tick in `exposure.gd`; make `Injury + Frost + Scorch >= 100` lethal and clear all three at Dawn.
- **Unified `EndScreen`:** styled with `UiTheme`, translucent scrim, drop-in enter transition, and juicy hover/press buttons.
- **Tests & design docs updated:** `test_hud.gd`, `test_exposure.gd`, `docs/design-docs/balancing-and-pacing.md`, and `docs/design-docs/world-readability.md` reflect the new model cleanly while preserving existing `test_run.gd`, `test_player.gd`, and `test_siphon_spray.gd` invariants.

### Non-Goals
- Restyling 3D world-space relic labels (`game/world/pickup.gd`) or the debug creative palette (`game/debug/creative_ui.gd`).
- Adding 3D camera trauma/shake or floating screen-space damage numbers/popups.
- New HUD widgets (no clock, minimap, compass, recipe screen, or tutorial banners—per `world-readability.md` §1.2).
- Custom font licensing/embedding unless added later; use Godot's crisp sans fallback (or bold variation) consistently through `UiTheme`. *(Builder may verify/adjust weight/outline for legibility.)*
- Co-op downed/revive UI beyond keeping per-`Player` health/exposure state clean.

### Anti-Goals
- **No autoloads:** do not add entries to `[autoload]` in `project.godot`. The UI system must work purely via `class_name` static APIs, resources, and child nodes.
- **No HUD creep or redundant numbers:** zero numeric tank counters, zero HP numbers, zero material name labels on the HUD.
- **No per-frame Control churn:** `Bar` must not `queue_free()` / recreate child `ColorRect`s whenever tank contents or health change.
- **No headless test flakiness:** animations/transitions must respect `UiTransitions.is_enabled(node)` (off under `--headless` unless opted in), so deterministic tests snap cleanly.

---

## 3. Constraints Found in the Codebase

- **Engine & Viewport:** Godot `4.8` (`Forward Plus`), `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"`. HUD elements must anchor cleanly at any aspect ratio.
- **Existing Test & Scene Contracts to Preserve:**
  - `tests/test_run.gd:122` checks `EndScreen` via `screen.get_node(^"Panel/Box/Title") as Label` with text `"You died."` (and `EndScreen` connects `Panel/Box/Same` and `Panel/Box/New`). Keep the `Panel/Box/{Title,Seed,Same,New}` node paths intact.
  - `tests/test_run.gd:174-201` accesses `p.get_node(^"Exposure")` and gets/sets `&"cold"` and `&"heat"` (`0.0..1.0`). Keep `Exposure` as a child node named `&"Exposure"` with `cold: float` and `heat: float` in `[0.0, 1.0]`.
  - `tests/test_player.gd` and `tests/test_run.gd` assert `Player.MAX_HEALTH == 100.0`, `p.health` starting at `100.0`, `p.hurt(40.0)` yielding `p.health == 60.0`, and `p.heal_full()` restoring `p.health == 100.0` and emitting `health_changed(100.0)`.
  - `tests/test_siphon_spray.gd:247` calls `Num.short(...)` — keep `game/ui/num.gd` in place even though `TankNumber` is removed from `HUD`.
- **Material Swatch Colors:** In `game/materials/city_materials.tres`, textured materials like `Rubble` (`Mat.RUBBLE`) and `Concrete` (`Mat.CONCRETE`) set `color_a = Color(1, 1, 1, 1)` and `color_b = Color(1, 1, 1, 1)` because their visual color comes from albedo textures. Using `color_a.lerp(color_b, 0.5)` directly makes them indistinguishable pure white in the Storage bar; `UiTheme` must provide a curated swatch lookup table across all 25 `Mat` IDs (`0..24`).
- **Weather Exclusivity:** `Weather.CLASHES` already forbids `&"cold"` and `&"heat"` from occurring on the same night, though `Bar` and `Player` should handle both `cold > 0` and `heat > 0` gracefully (e.g., in tests or transitions).

---

## 4. Approaches Considered

1. **Approach 1 — Self-Contained `UiSystem` + Shader-Clipped `Bar` *(Chosen)*:**
   - Port `roguelike-star`'s theme, damped-spring juice, `.tres` feedback profiles, and headless-safe transitions into `game/ui/system/` as self-contained classes (no autoload).
   - Build one reusable `Bar` Control using custom `_draw()` clipped by a small rounded-capsule shader (`bar_clip.gdshader`) for anti-aliased pill corners, diagonal Injury stripes, capacity ticks, embedded procedural icons, and spring-eased segments.
   - *Why chosen:* Gives crisp PEAK tactile geometry with zero corner-bleed or child-node churn, and gives every current and future screen a unified, self-contained style/motion API without polluting `project.godot` with autoloads.
2. **Approach 2 — Pure Godot Control Composition (No Shader, No Profiles):**
   - Build both bars from `PanelContainer` (`clip_children`) + `HBoxContainer` + tiled stripe/icon textures, wiring juice ad-hoc per widget.
   - *Why rejected:* `clip_children` with rounded borders aliases across DPI scales, requires image assets for stripes/icons, encourages child churn on mix changes, and scatters feedback tuning across scripts.
3. **Approach 3 — Full UI + 3D Camera Shake & Floating Popups:**
   - Everything in Approach 1 plus 3D camera trauma/shake and screen-space floating damage/status popups.
   - *Why rejected:* Crosses out of UI/UX into 3D camera feel and adds floating text popups that work against strict PEAK minimalism.

---

## 5. Design Specification

### 5.1 Self-Contained Unified UI System (`game/ui/system/`)

All shared UI code lives under `game/ui/system/` with zero autoloads and zero addon dependencies:

| File | `class_name` | Responsibility |
|---|---|---|
| `game/ui/system/ui_theme.gd` | `UiTheme` | Classic PEAK Tactile palette, cached `Theme`, `StyleBoxFlat` builders (`panel`, `chip`, `toast`, `button_*`), curated `MAT_COLORS` (`0..24`), and procedural vector icons (`draw_icon`). |
| `game/ui/system/ui_spring.gd` | `UiSpring` | Frame-rate independent damped spring (`stiffness = 400.0`, `damping = 38.0`, `MAX_STEP = 1.0/120.0`), ported from `roguelike-star`'s `ChSpring`. |
| `game/ui/system/ui_juice.gd` | `UiJuice` | Child node (`name = "Juice"`) adding damped-spring scale/rotation + decaying sinusoidal wiggle beats (`juice_up`, `attach`, `of`) to any `Control`, ported from `ChJuice`. |
| `game/ui/system/ui_transitions.gd` | `UiTransitions` | Static headless-safe animation gate (`is_enabled`, `force_enabled`, `reset_for_tests`) + shared enter/exit tween helpers, ported from `ChTransitions`. |
| `game/ui/system/ui_feedback_profile.gd` | `UiFeedbackProfile` | `Resource` defining one UI feedback beat (`scale_kick`, `rotation_kick_deg`, `flash_color`, `flash_duration`). |
| `game/ui/system/ui_feedback.gd` | `UiFeedback` | Static self-contained feedback dispatcher (caches profiles in `static var _profiles`, owns `static var rng`). Exposes `UiFeedback.play(kind, target, overrides)` and `UiFeedback.attach_button(button)`. |
| `game/ui/system/profiles/*.tres` | — | Data-tuned profiles: `hurt`, `dawn_heal`, `siphon`, `spray`, `relic_pickup`, `hover`, `activate`. |
| `game/ui/system/bar.gd` | `Bar` | Reusable Classic PEAK Tactile capsule bar Control. |
| `game/ui/system/bar_clip.gdshader` | — | Lightweight CanvasItem SDF rounded-capsule clip + crisp ink rim + subtle top gloss & optional 45° Injury stripe overlay. |

#### Classic PEAK Tactile Visual Language (`UiTheme`)
- **Palette:**
  - `INK`: `#111822` (thick crisp outlines, dividers, hard drop shadow)
  - `TRACK`: `#17202b` (dark recessed bar background)
  - `PANEL`: `Color("#141d28", 0.90)` (chips, toasts, EndScreen panel)
  - `TEXT`: `#fff6e5` (warm high-contrast cream)
  - `TEXT_MUTED`: `#b8c7d9`
  - `ACCENT`: `#ffd15c` (hover/focus rim, gold highlights)
  - `HEALTH_OK_TOP / BOT`: `#62ec8c` / `#2ec964` (vibrant PEAK green)
  - `HEALTH_LOW_TOP / BOT`: `#ff6b6b` / `#d92626` (pulsing red below 25 effective HP)
  - `INJURY_A / B`: `#e63946` / `#c42836` (diagonal striped locked injury)
  - `FROST_TOP / BOT`: `#7be8ff` / `#37c5ef` (icy cyan)
  - `SCORCH_TOP / BOT`: `#ff9f38` / `#eb5e1a` (fiery orange)
  - Chemistry badge fills: `fire` `#ff7a22`, `wet` `#3797ff`, `oil` `#6e622d`, `frost` `#58d8ff`, `charge` `#f5d226`.
- **Geometry:**
  - Rounded capsules / pills with `3 px` `#111822` outline and subtle hard bottom shadow (`offset (0, 3)`, `#0a1018` at `65%` alpha).
  - Buttons use `UiTheme.theme()` with rounded `12 px` corners, `3 px` ink rim (gold `ACCENT` on hover/focus), subtle downward shift on press, and `UiFeedback.attach_button(btn)` for spring press/hover/activate feel.
- **Curated Material Swatches (`UiTheme.material_color(mat_id, fallback_def)`):**
  - Explicit readable color for every `Mat` (`0..24`), tuned so neighboring build/salvage materials are visually distinct at a glance (e.g., `FOAM` warm pale sand `#ecd287`, `TIMBER` warm cedar `#b57642`, `RUBBER` deep matte charcoal `#434954`, `CONCRETE` cool slab gray `#9aa6b2`, `BROKEN_CONCRETE` darker slate `#79848f`, `RUBBLE` dusty stone `#8c857b`, `STEEL` brushed blue-steel `#6c8399`, `RUSTED_STEEL` rust-oxide `#9e5b40`, `ICE` pale aqua `#9fe8ff`, `SNOW` crisp off-white `#eef7fc`, `WATER` bright coastal blue `#399ce8`, `FUEL` hazard crimson `#cf3a3a`, `CHAR` soot charcoal `#2c282a`, `BRICK` terracotta `#b85741`, `SAND` golden tan `#d9bc7a`, `GLASS` bright cyan-mint `#bceef5`, `OVERGROWTH`/`FOLIAGE` leaf greens `#4fa359`/`#3a7d44`, `SLUDGE` murky olive `#5a6345`, `PERMAFROST` glacial blue-gray `#7fa9bd`, `ROCK`/`CLIFF_ROCK`/`MOSS_STONE`/`WEATHERED_STONE`/`FOUNDATION` distinct stone tones).
- **Procedural Vector Icons (`UiTheme.draw_icon`):**
  - Crisp `draw_polyline` / `draw_colored_polygon` / `draw_circle` glyphs with subtle dark shadow for `&"injury"` (pulse/crack glyph), `&"frost"` (6-spoke snowflake), `&"scorch"` & `&"fire"` (flame), `&"wet"` (water drop), `&"oil"` (filled dark-gold drop), `&"charge"` (lightning bolt).

---

### 5.2 Shared Capsule `Bar` Control (`game/ui/system/bar.gd`)

One `Control` class (`class_name Bar`) renders both the Health bar and the Storage bar:

- **Inputs / API:**
  - `bar_height: float` / `custom_minimum_size` (Health: `280 × 30 px`; Storage: `280 × 20 px`).
  - `corner_radius: float` (defaults to half height for a true PEAK capsule).
  - `outline_width: float = 3.0`, `divider_width: float = 2.0`.
  - `tick_count: int = 0` (draws subtle evenly spaced vertical hairline ticks across the inner track).
  - `set_segments(segments: Array[Dictionary])` — each dict supports:
    - `id: StringName` (stable key for spring tracking)
    - `fraction: float` (`0.0..1.0` of total bar width)
    - `color: Color` (top/flat color) and optional `color_bottom: Color` (vertical two-stop gradient)
    - `side: StringName` (`&"left"` stacks left-to-right from `0.0`; `&"right"` stacks right-to-left from `1.0`)
    - `striped: bool` (diagonal 45° darker hatch stripes, used for permanent Injury)
    - `icon: StringName` (optional embedded icon drawn centered when rendered segment width `>= bar_height * 0.95`)
    - `icon_color: Color` (defaults to `Color.WHITE`)
  - `flash(color: Color, duration: float)` — additive/lerped capsule flash (used on Dawn restore).
  - `get_segment_fraction(id: StringName) -> float` — clean read accessor for tests and callers.
- **Spring Easing:**
  - Each active segment id maintains a `UiSpring` chasing its target `fraction` (stiff/responsive, no sluggish lag). When `UiTransitions.is_enabled(self)` is `false` (headless tests), displayed fractions snap immediately to target.
- **Rendering:**
  - Draws a hard drop shadow capsule slightly offset `(0, 3)`, then the clipped inner capsule (`bar_clip.gdshader` using rounded-rect SDF for smooth anti-aliased clipping of the dark track, colored segment rects, diagonal hatch stripes, subtle top specular highlight, capacity ticks, and `2 px` vertical ink dividers between adjacent visible segments), then the crisp `3 px` `#111822` outer ink border and embedded icons on top.
  - Zero child nodes created/freed per update.

---

### 5.3 Compounding Health & Exposure Mechanics

Replaces the two-stage exposure model in `game/player/exposure.gd` and integrates with `game/player/player.gd`:

#### Vitality Equation (`Player`)
- `health: float` remains in `[0.0, MAX_HEALTH]` (`100.0`). Every `player.hurt(amount)` reduces `health` as today; permanent **Injury** is `injury() -> float` = `MAX_HEALTH - health`.
- `exposure.cold` (`0.0..1.0`) represents **Frost** (`cold * MAX_HEALTH` effective HP eaten from the right).
- `exposure.heat` (`0.0..1.0`) represents **Scorch** (`heat * MAX_HEALTH` effective HP eaten from the right).
- `effective_health() -> float`: `maxf(0.0, health - (exposure.cold + exposure.heat) * MAX_HEALTH)` (or `health` if `exposure == null`).
- **Death rule (`check_vitality()` / `die()`):**
  - Called at the end of `hurt()` and whenever `Exposure` increases `cold` or `heat` during `_physics_process`.
  - If `state != DEAD` and `effective_health() <= 0.0`, call `die()`: sets `state = DEAD`, `velocity = Vector3.ZERO`, kills active `_mantle`, and emits `died.emit(self)`.
  - Example: a player with `40` Injury (`health == 60`) who accumulates `0.60` Frost (`60` HP of Frost) hits `effective_health() == 0` and dies/downs immediately—or if they have `0.50` Frost and take a `50 HP` lightning bolt, the combined `100` downs/kills them immediately.
- **Dawn Full Reset (`heal_full()`):**
  - Restores `health = MAX_HEALTH`, calls `exposure.clear()` (`cold = 0.0`, `heat = 0.0`, resets linger/fire timers), and emits `health_changed.emit(health)`.

#### Direct Creep Tuning (`Exposure`, `game/player/exposure.gd`)
*(My call, confirmed in conversation — tuned so total time-to-kill at 0 Injury stays close to `balancing-and-pacing.md` while biting immediately into any injured player.)*
- `COLD_FILL := 35.0` s (`0 → 1.0` in unheated lull at `+80 m`; `~63.6 s` at waterline where `s_body = 0.55`).
- `COLD_SQUALL_FILL := 16.0` s (`0 → 1.0` exposed in cold squall at `+80 m`; `2×` faster when `p.chem.wet > 0.3`).
- `HEAT_FILL := 32.0` s (`0 → 1.0` lingering on dry perch at `+80 m`, after `LINGER := 3.0 s` within `LINGER_MOVE := 2.0 m`).
- `HEAT_FLARE_FILL := 16.0` s (`0 → 1.0` in heat flare at `+80 m`).
- **Two-stage `DPS := 5.0` removed:** `Exposure` no longer calls `p.hurt(...)`; creeping `cold` / `heat` directly narrows `effective_health()` and calls `p.check_vitality()` when `cold + heat` grows.
- **Immediate counterplay drain (unchanged):**
  - `DRAIN_COLD := 3.0` s to clear `1.0 → 0.0` within `FIRE_REACH := 6.0 m` of a hot (`>= 250°C`) or burning voxel, or outside a Cold Snap front.
  - `DRAIN_HEAT := 4.0` s to clear `1.0 → 0.0` when wet (`p.chem.wet > 0.3`), on cool/wet footing (Water, Ice, Snow, wet surface), moving past `LINGER_MOVE`, or outside a Heatwave front.
- **Clamping for display & physics:** `cold` and `heat` stay clamped to `[0.0, 1.0]`. (Note: `Exposure` only calls `p.check_vitality()` inside `_physics_process` when `p.active` is true, preserving `test_run.gd`'s synchronous `old_exposure.set(&"cold", 1.0)` right before restart.)
- **Design Doc Updates:** Update `docs/design-docs/balancing-and-pacing.md` (§3.1, §4, altitude table) and `docs/design-docs/world-readability.md` (§1.1) to match the compounding bar and new fill rates.

---

### 5.4 Strict PEAK Minimal HUD (`game/ui/hud.gd` & `hud.tscn`)

#### Removed
- Delete `game/ui/reticle_prompts.gd` (unused anywhere in gameplay).
- Remove `ReticlePrompts`, `TankNumber`, and `Readout` from `hud.tscn` and `hud.gd`. *(Keep `game/ui/num.gd` for `test_siphon_spray.gd`.)*

#### Retained & Redesigned Layout
1. **`Vignette`** (child 0, full-rect `ColorRect` shader — kept from current `hud.gd`):
   - Subtle screen-edge cues for `hurt` (driven by injury fraction `1.0 - health / MAX_HEALTH` so subtle red edge tracks permanent damage), `night_water`, `cold`, `heat`, `fire`, `shock`. Keep edge alpha restrained (`max 0.65`) so the crisp bars stay primary.
2. **`Crosshair`** (screen center):
   - Minimal `6 px` crisp white circle with `2 px` `#111822` outline (custom small `Control` or drawn dot, replacing plain `"+"` text).
3. **Bottom-Left Bar Stack** (`VBoxContainer` anchored `PRESET_BOTTOM_LEFT`, `24 px` from left & bottom edges, `6 px` vertical spacing):
   - **`ChemRow`** (`HBoxContainer`, `height 22 px`, `separation 5 px`):
     - Shows compact `22 × 22 px` circular ink-outlined PEAK badges for live tank chemistry states on any held material exceeding threshold (`temperature > 100.0` or `fire_strength > 0.3` → `&"fire"`, `wetness > 0.3` → `&"wet"`, `oil > 0.3` → `&"oil"`, `frost > 0.3` → `&"frost"`, `charge > 0.3` → `&"charge"`). Pooled/reused badge nodes (max 5), hidden when inactive—zero text, zero allocation churn.
   - **`StorageBar`** (`Bar`, `280 × 20 px`):
     - Left-to-right segments for each material in `tank.held`, sorted deterministically by `amount` descending (tie-broken by material id ascending so equal stacks don't jitter).
     - Each segment's `fraction = float(amount) / float(max(tank.capacity, 1))`, colored with `UiTheme.material_color(m, def)`. Empty capacity on the right naturally exposes the dark recessed track.
     - `tick_count`: `3` at base capacity (`300`), increasing by `+2` per `Deep Tank` doubling (`clampi(3 + 2 * floori(log2(capacity / 300.0)), 3, 11)`) so exponential tank growth reads visually without numbers.
     - Attached `UiJuice`: subtle bounce on siphon gain (`UiFeedback.play(&"siphon", storage_bar)`) and gentle recoil kick on spray start (`UiFeedback.play(&"spray", storage_bar)`), rate-limited so continuous spraying doesn't buzz excessively.
   - **`HealthBar`** (`Bar`, `280 × 30 px`):
     - Left-side segment: `&"alive"` (`effective_health() / MAX_HEALTH`), vibrant green (`HEALTH_OK`), switching to pulsing red (`HEALTH_LOW`) when `effective_health() < 25.0`.
     - Right-side segments (ordered from far right inward):
       1. `&"injury"` (`injury / MAX_HEALTH`), striped crimson (`INJURY_A/B`), icon `&"injury"`.
       2. `&"frost"` (clamped to remaining room `minf(cold, health / MAX_HEALTH)`), icy cyan (`FROST`), icon `&"frost"`.
       3. `&"scorch"` (clamped to remaining room `minf(heat, maxf(0.0, health / MAX_HEALTH - cold))`), fiery orange (`SCORCH`), icon `&"scorch"`.
     - Attached `UiJuice`: `UiFeedback.play(&"hurt", health_bar)` on injury delta (rate-limited for continuous DPS like Night Water so it pulses rhythmically rather than every physics frame); `UiFeedback.play(&"dawn_heal", health_bar)` + white capsule `flash()` on Dawn restore.
4. **Top-Left `RelicRow`** (`HFlowContainer` anchored `PRESET_TOP_LEFT`, `24 px` margin, `8 px` separation):
   - Compact rounded ink-outlined pills (`UiTheme.chip`) showing a `8 px` tier-colored dot (`Relics.TIER_COLOR`) + relic title (`"Deep Tank"` or `"Deep Tank ×2"`). Wraps cleanly if the player collects many relics.
5. **Top-Center `Toasts`** (`VBoxContainer` anchored `PRESET_CENTER_TOP`, `28 px` from top):
   - Rounded ink-outlined pills (`UiTheme.toast(tier_color)`) showing relic title + one-line blurb on pickup. Animates in with scale/drop pop (`UiTransitions` + `UiFeedback.play(&"relic_pickup", toast)`), holds `3.0 s`, and fades/slides out cleanly before freeing.

---

### 5.5 Unified `EndScreen` (`game/run/end_screen.gd` & `.tscn`)

- Preserve exact node paths `Panel/Box/Title`, `Panel/Box/Seed`, `Panel/Box/Same`, `Panel/Box/New` so `tests/test_run.gd` works unchanged.
- Apply `UiTheme.theme()` on the root panel (`UiTheme.panel()` with `20 px` padding, rounded `16 px` corners, `3 px` ink outline, hard shadow).
- Add full-rect translucent ink scrim (`Color(UiTheme.INK, 0.48)`) behind `Panel`.
- Attach `UiFeedback.attach_button` to `Same` and `New` buttons; style `Title` bold/large in `TEXT` and `Seed` smaller in `TEXT_MUTED`.
- On `show_end(...)`: if `UiTransitions.is_enabled(self)`, play a crisp `0.26 s` drop-in + scale-pop (`TRANS_BACK`, `EASE_OUT`) alongside scrim fade-in (modeled on `roguelike-star`'s `ChResultPanel`); in headless mode, appear immediately with full alpha and scale `1.0`.
- Guard signal connections in `show_end(...)` (idempotent or connected in `_ready`) so repeated calls never double-connect.

---

## 6. Calls Made During Design (for Approval)

- **Exposure creep rates:** `COLD_FILL = 35 s` (`16 s` squall), `HEAT_FILL = 32 s` (`16 s` flare, keeping `3 s` linger), `DRAIN_COLD = 3 s`, `DRAIN_HEAT = 4 s` — chosen to match existing total TTK at 0 Injury while immediately pressuring injured players.
- **Storage bar capacity ticks:** `3` base ticks scaling gently up to `11` ticks with `Deep Tank` doublings so exponential tank size reads visually without numbers.
- **Chemistry badge threshold & placement:** Pooled row of up to 5 circular `22 px` PEAK badges perched directly above `StorageBar`, showing any active state across held materials (`temperature > 100°C` or `fire_strength > 0.3`, `wetness > 0.3`, `oil > 0.3`, `frost > 0.3`, `charge > 0.3`).
- **Vignette `hurt` driver:** Keep `Vignette` subtle (`<= 0.65` max edge alpha) and drive `hurt` from injury fraction (`1.0 - health / MAX_HEALTH`) while `cold`/`heat` track `exposure.cold`/`exposure.heat` as today.
- **`Num` retained:** Keep `game/ui/num.gd` untouched because `tests/test_siphon_spray.gd` calls `Num.short()`.
- **Continuous damage juice throttling:** Throttle `UiFeedback.play(&"hurt", health_bar)` and `siphon`/`spray` kicks to ~`0.25–0.35 s` cooldowns so sustained Night Water / spraying feels rhythmic instead of vibrating every frame.

---

## 7. Left to the Builder

- Exact SDF anti-aliasing math and stripe frequency inside `bar_clip.gdshader`.
- Exact polygon/line vertex coordinates for the 7 procedural vector icons in `UiTheme.draw_icon`.
- Exact `scale_kick` / `rotation_kick_deg` tuning values in `game/ui/system/profiles/*.tres` (keep subtle and snappy, matching `roguelike-star`'s ~`0.06–0.14` scale kicks and `2–5°` tilts).
- Exact curated hex values for the stone/earth `Mat` variants in `UiTheme.MAT_COLORS` as long as every common material is clearly distinguishable.
- Rewriting `tests/test_hud.gd` and `tests/test_exposure.gd` to thoroughly verify the new `Bar` API, compounding lethality, Dawn clearing, strict minimal HUD structure, `UiSpring`/`UiJuice`/`UiFeedback`/`UiTransitions`, and `EndScreen` styling, and running the full test suite (`tests/run.sh`) plus visual verification in-game.
