# PEAK Field-Guide UI Restyle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the generic dark-neon "PEAK" UI with PEAK's measured field-guide visual language (paper/cream/deep-teal/lime, Daruma Drop One, soft shadows, flat chunky shapes) and move all UI layout chrome into editable Godot scenes.

**Architecture:** `UiTheme` owns PEAK tokens, the bundled OFL font, StyleBox builders, and curated swatches; `Bar` + shader draw flat cream-rimmed bars with soft shadows from `bar.tscn`; `hud.tscn` composes `vignette.tscn`, `crosshair.tscn`, five `chem_badge.tscn` instances, two `bar.tscn` instances, `relic_chip.tscn`, and `toast.tscn`; `end_screen.tscn` is a paper field-report card with a placeholder ribbon sprite; `creative_ui.tscn` uses `palette_button.tscn` and the shared crosshair. Gameplay/data flow and UI spring/juice/feedback APIs stay unchanged.

**Tech Stack:** Godot 4.8 (Forward Plus), GDScript, Godot CanvasItem GLSL shader, Godot `.tscn` scenes, headless test runner (`tests/run.sh` + `TestLib`).

**Spec:** [docs/superpowers/specs/2026-12-27-peak-field-guide-ui-restyle-design.md](../specs/2026-12-27-peak-field-guide-ui-restyle-design.md)

## Global Constraints

- **Godot 4.8 Forward Plus**, `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"`.
- **Zero autoloads:** do not add `[autoload]` entries to `project.godot`.
- **Zero external addons:** no new plugins/dependencies; only the bundled OFL font + original placeholder SVG.
- **Scene-authored UI:** no runtime GDScript node construction for layout chrome; runtime construction is limited to instantiating authored scenes for data-driven content (chem badges are static scene instances; relic chips/toasts per event; palette buttons per data row) and `UiJuice`/`UiFeedback` behavior children.
- **Do not copy PEAK art assets:** only measured colors/geometry and the OFL Daruma Drop One font (`DarumadropOne-Regular.ttf`, SHA-256 `beef6d9031918823176ea0f9f729cb811a5f250598d7c8c684b3dee333810689`, with `OFL.txt`) are bundled; icons/ribbon placeholder stay original procedural/SVG drawing.
- **Preserve contracts:** `EndScreen` paths `Panel/Box/{Title,Seed,Same,New}`; HUD paths `Vignette`, `Crosshair`, `BarStack/ChemRow`, `BarStack/StorageBar`, `BarStack/HealthBar`, `RelicRow`, `Toasts`; `Bar.get_segment_fraction`/`get_target_fraction`/`get_segment_rect`/`flash`/`tick_count` and two static layers `FillLayer`/`OverlayLayer`; `Vignette.set_tint`/`get_tint` and 0.65 alpha cap; zero numeric tank labels; zero child churn in `Bar`/`ChemRow`.
- **Headless determinism:** transitions/juice gate on `UiTransitions.is_enabled(node)`; headless tests snap.

## Review Focus

1. **Bundled font import:** `UiTheme.font()` loads `res://game/ui/fonts/DarumadropOne-Regular.ttf` and `UiTheme.theme()` applies it without error in headless tests (pinned in Task 1).
2. **Sub-scenes instantiated standalone:** `bar.tscn`, `relic_chip.tscn`, `toast.tscn`, `chem_badge.tscn`, and `crosshair.tscn` resolve their `@onready` children and work before/without a HUD parent (pinned in Tasks 2–3).
3. **Ribbon placeholder swapping/tinting:** `EndScreen` `Ribbon` is a `TextureRect` with the placeholder texture; `show_end` changes tint per outcome and keeps texts/signals intact across repeated calls (pinned in Task 4).
4. **HUD paths/churn/pooling after scene refactor:** all existing node paths resolve, the five chem badges live in `ChemRow` with names `fire/wet/oil/frost/charge`, and updates never add/remove children (pinned in Task 3).
5. **Creative palette data-driven buttons:** material/row buttons are `palette_button.tscn` instances carrying required texts/swatches and working pressed/toggled signals; counts match materials/relics (pinned in Task 5).

---

### Task 1: Font Bundle, PEAK Tokens, Theme & StyleBoxes

**Files:**
- Create: `game/ui/fonts/DarumadropOne-Regular.ttf` (downloaded from Google Fonts `ofl/darumadropone/DarumadropOne-Regular.ttf`, SHA-256 `beef6d90…10689`)
- Create: `game/ui/fonts/OFL.txt` (Google Fonts `ofl/darumadropone/OFL.txt`)
- Modify: `game/ui/system/ui_theme.gd`
- Modify: `game/ui/system/ui_transitions.gd` (`SCRIM_ALPHA := 0.90`)
- Test: `tests/test_ui_system.gd`

**Interfaces:**
- Consumes: `Mat` (`game/materials/material_ids.gd`), `VoxelMaterialDef`.
- Produces:
  - `UiTheme` constants: `PAPER`, `PAPER_DARK`, `CREAM`, `TEAL`, `TEAL_LIGHT`, `BROWN`, `LIME`, `LIME_ACCENT`, `ORANGE`, `CYAN`, `RED_HOT`, `RED_DEEP`, `GOLD`, `SHADOW`, `TEXT`, `TEXT_MUTED`, `TEXT_ON_PAPER`, `TEXT_MUTED_ON_PAPER`; aliases `INK`, `TRACK`, `PANEL`, `ACCENT`, `HEALTH_OK_TOP`, `HEALTH_OK_BOT`, `HEALTH_LOW_TOP`, `HEALTH_LOW_BOT`, `INJURY_A`, `INJURY_B`, `FROST_TOP`, `FROST_BOT`, `SCORCH_TOP`, `SCORCH_BOT`, `CHEM_COLORS`, `MAT_COLORS`.
  - `static func font() -> Font` (cached `load("res://game/ui/fonts/DarumadropOne-Regular.ttf")`).
  - `static func theme() -> Theme`, `static func panel(_rim: Color = INK) -> StyleBoxFlat`, `static func chip(_rim: Color = INK) -> StyleBoxFlat`, `static func toast(rim: Color) -> StyleBoxFlat`, `static func material_color(mat_id: int, fallback: VoxelMaterialDef = null) -> Color`, `static func draw_icon(...)`.
  - `UiTransitions.SCRIM_ALPHA == 0.90`.

- [ ] **Step 1: Write the failing test changes in `tests/test_ui_system.gd`**

Update `_test_theme()` and `_test_transitions()` assertions to:

```gdscript
var panel := UiTheme.panel()
check(panel.border_width_left == 0 and panel.bg_color == UiTheme.PAPER
    and panel.shadow_offset == Vector2(0, 8) and panel.shadow_size == 12
    and panel.corner_radius_top_left == 12,
    "panel is a borderless soft-shadowed paper card")
check(UiTheme.font() != null and UiTheme.font() is Font
    and UiTheme.theme().default_font == UiTheme.font(),
    "UiTheme bundles and applies the Daruma Drop One font")
check(UiTheme.CREAM == Color("#dedbc2") and UiTheme.TEAL == Color("#1a444d")
    and UiTheme.LIME == Color("#59c700") and UiTheme.LIME_ACCENT == Color("#bded1c"),
    "PEAK palette tokens are defined")
```

and in `_test_transitions()`:

```gdscript
check(is_equal_approx(scrim.color.a, 0.90), "and snaps the scrim to 0.90 (%s)" % scrim.color.a)
```

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh ui_system`
Expected: FAIL (old panel border/shadow, missing `UiTheme.font()`, scrim 0.48).

- [ ] **Step 3: Bundle font and implement `UiTheme` / `UiTransitions`**

Download the font and license into `game/ui/fonts/`:

```bash
mkdir -p game/ui/fonts
curl -sSL -o game/ui/fonts/DarumadropOne-Regular.ttf https://raw.githubusercontent.com/google/fonts/main/ofl/darumadropone/DarumadropOne-Regular.ttf
curl -sSL -o game/ui/fonts/OFL.txt https://raw.githubusercontent.com/google/fonts/main/ofl/darumadropone/OFL.txt
sha256sum game/ui/fonts/DarumadropOne-Regular.ttf
```

Verify SHA-256 matches `beef6d9031918823176ea0f9f729cb811a5f250598d7c8c684b3dee333810689` (359,120 bytes).

Implement in `ui_theme.gd`:
- Tokens exactly as the spec table: `PAPER=#e3dbd1`, `PAPER_DARK=#c4c2ba`, `CREAM=#dedbc2`, `TEAL=#1a444d`, `TEAL_LIGHT=#2c6470`, `BROWN=#574d3d`, `LIME=#59c700`, `LIME_ACCENT=#bded1c`, `ORANGE=#ff5400`, `CYAN=#00bdff`, `RED_HOT=#c90a17`, `RED_DEEP=#910202`, `GOLD=#ffbd14`, `SHADOW=Color(0,0,0,0.30)`. Aliases: `INK=TEAL`, `TRACK=TEAL`, `PANEL=PAPER`, `TEXT=CREAM`, `TEXT_MUTED=Color("#dedbc2", 0.65)`, `TEXT_ON_PAPER=BROWN`, `TEXT_MUTED_ON_PAPER=Color("#574d3d", 0.65)`, `ACCENT=LIME_ACCENT`, `HEALTH_OK_TOP=LIME`, `HEALTH_OK_BOT=LIME`, `HEALTH_LOW_TOP=Color("#ff3b30")`, `HEALTH_LOW_BOT=RED_HOT`, `INJURY_A=Color("#e03642")`, `INJURY_B=INJURY_A`, `FROST_TOP=CYAN`, `FROST_BOT=CYAN`, `SCORCH_TOP=ORANGE`, `SCORCH_BOT=ORANGE`. `CHEM_COLORS`: fire `#ff5400`, wet `#00a6e8`, oil `#6e622d`, frost `#00bdff`, charge `#ffbd14`. Keep `MAT_COLORS` 25 curated swatches.
- `static var _font: Font`; `font()` returns loaded/cached `DarumadropOne-Regular.ttf`.
- `_build()` sets `default_font = font()`, `default_font_size = 18`, Label font_color `TEXT`, Button font colors `TEXT` and disabled `Color(TEXT, 0.4)`, Button styleboxes via new builders, PanelContainer panel `panel()`.
- `panel()`: PAPER bg, no border, radius 12, padding 26/22, shadow black 0.35 size 12 offset `(0,8)`.
- `chip()`: CREAM bg, no border, radius 8, padding 10/5, shadow black 0.30 size 6 offset `(0,3)`.
- `toast(rim)`: PAPER bg, `border_width_top=6`, `border_color=rim`, other borders 0, radius 10, padding 14/10, shadow black 0.30 size 8 offset `(0,4)`.
- Buttons: normal `TEAL` radius 10 padding 18/10 shadow 0.27 size 6 offset `(0,4)`, no border; hover `TEAL_LIGHT` with 3 px `LIME_ACCENT` border; pressed `#12343b` with 3 px `LIME_ACCENT` border and content margins top +2/bottom -2; focus transparent bg with 3 px `LIME_ACCENT` border; disabled `Color(TEAL, 0.5)` no shadow.
- `draw_icon` keeps all glyph kinds and draws its offset shadow in `Color(0,0,0,0.45)`.

Set `const SCRIM_ALPHA := 0.90` in `ui_transitions.gd`.

- [ ] **Step 4: Import and run tests**

Run: `godot --headless --path . --editor --quit > /dev/null 2>&1; tests/run.sh ui_system`
Expected: PASS (generates `game/ui/fonts/DarumadropOne-Regular.ttf.import`; commit it too).

- [ ] **Step 5: Commit**

```bash
git add game/ui/fonts/DarumadropOne-Regular.ttf game/ui/fonts/DarumadropOne-Regular.ttf.import game/ui/fonts/OFL.txt game/ui/system/ui_theme.gd game/ui/system/ui_transitions.gd tests/test_ui_system.gd
git commit -m "feat(ui): PEAK field-guide palette, Daruma Drop One font and paper theme"
```

---

### Task 2: Scene-Authored `Bar` with PEAK Painting

**Files:**
- Create: `game/ui/system/bar.tscn`
- Create: `game/ui/system/bar_fill_layer.gd`
- Create: `game/ui/system/bar_overlay_layer.gd`
- Modify: `game/ui/system/bar.gd`
- Modify: `game/ui/system/bar_clip.gdshader`
- Test: `tests/test_ui_system.gd`

**Interfaces:**
- Consumes: `UiTheme.TEAL`, `UiTheme.CREAM`, `UiTheme.SHADOW`, `UiSpring`, `UiTransitions`.
- Produces:
  - `game/ui/system/bar.tscn` root `Bar` with children named `FillLayer` (`BarFillLayer`) and `OverlayLayer` (`BarOverlayLayer`).
  - `Bar` exported properties `bar_height: float`, `corner_radius: float = -1.0`, `outline_width: float = 4.0`, `divider_width: float = 2.0`, `tick_count: int = 0`; `_fill_layer` / `_overlay_layer` are resolved `@onready` children; no runtime child creation in `Bar`.
  - `BarFillLayer.owner_bar` / `BarOverlayLayer.owner_bar` set by `Bar._ready()` so their `_draw()` calls `owner_bar._draw_fill(self)` / `owner_bar._draw_overlay(self)`.

- [ ] **Step 1: Update failing test in `tests/test_ui_system.gd`**

In `_test_bar()` replace `var bar := Bar.new()` with:

```gdscript
var bar: Bar = load("res://game/ui/system/bar.tscn").instantiate()
bar.size = Vector2(280, 30)
_root.add_child(bar)
var base_children := bar.get_child_count()
check(base_children == 2 and bar.get_node_or_null(^"FillLayer") != null
    and bar.get_node_or_null(^"OverlayLayer") != null,
    "bar.tscn authors its two static layers")
```

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh ui_system`
Expected: FAIL (missing `bar.tscn`, `Bar.new()` still builds layers in `_init`).

- [ ] **Step 3: Create layer scripts, `bar.tscn`, and update `bar.gd` / shader**

Create `bar_fill_layer.gd` / `bar_overlay_layer.gd` (`class_name BarFillLayer`, `class_name BarOverlayLayer`, both `extends Control`, `var owner_bar: Control`, `_draw()` calls `owner_bar._draw_fill(self)` / `_draw_overlay(self)` with validity/null guard).

Create `bar.tscn` with root `Control` (`Bar` script), children `FillLayer` and `OverlayLayer` full-rect mouse-ignore with their scripts. Remove `_FillLayer`/`_OverlayLayer` inner classes and all `add_child(...)` calls from `bar.gd`; resolve layers via `@onready` in `_ready` (set `owner_bar`, call `_refresh()`); keep exported setters null-safe before ready; set `mouse_filter = MOUSE_FILTER_IGNORE` in `_init`.

Painting changes in `bar.gd`:
- `SHADOW_COLOR := Color(0,0,0,0.30)`, `SHADOW_OFFSET := Vector2(0, 5)`, `SHADOW_SIZE := 10`, default `outline_width = 4.0`.
- `_shadow_box`: `draw_center = false`, `shadow_color = SHADOW_COLOR`, `shadow_offset = SHADOW_OFFSET`, `shadow_size = SHADOW_SIZE`, radius = effective radius; `_draw()` draws `_shadow_box` at `Rect2(Vector2.ZERO, size)`.
- `_outline_box`: `draw_center = false`, `border_color = UiTheme.CREAM`, border width = outline_width, radius = effective radius; `_draw()` uses `UiTheme.CREAM` rim.
- `_draw_fill`: track `UiTheme.TEAL`; segments flat (`draw_rect(rect, top)`), no diagonal hatch for `striped`; ticks `Color(UiTheme.CREAM, 0.22)`; dividers `UiTheme.TEAL.darkened(0.2)` or `UiTheme.TEAL`.
- `_draw_overlay`: draw outline; for each segment with `icon`, if `rect.size.x >= size.y * 1.3`, repeat icon across segment every `size.y * 1.45` centered vertically, size `size.y * 0.58`, color `Color(seg["icon_color"], 0.55)` where default `icon_color` is `UiTheme.CREAM`; update `set_segments` default icon_color to `UiTheme.CREAM`.
- Shader: `specular_strength` default `0.0` (or remove top band) keeping SDF clip + flash behavior; `rect_size` default `vec2(280.0, 30.0)` stays fine.

- [ ] **Step 4: Run tests to verify pass**

Run: `tests/run.sh ui_system`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/ui/system/bar.tscn game/ui/system/bar_fill_layer.gd game/ui/system/bar_overlay_layer.gd game/ui/system/bar.gd game/ui/system/bar_clip.gdshader tests/test_ui_system.gd
git commit -m "feat(ui): scene-authored Bar with PEAK cream rim and flat segments"
```

---

### Task 3: Scene-Authored HUD & Sub-Scenes

**Files:**
- Create: `game/ui/vignette.tscn`, `game/ui/vignette.gd`, `game/ui/vignette.gdshader`
- Create: `game/ui/crosshair.tscn`, `game/ui/crosshair.gd`
- Create: `game/ui/chem_badge.tscn`, `game/ui/chem_badge.gd`
- Create: `game/ui/relic_chip.tscn`, `game/ui/relic_chip.gd`
- Create: `game/ui/toast.tscn`, `game/ui/toast.gd`
- Modify: `game/ui/hud.tscn`
- Modify: `game/ui/hud.gd`
- Modify: `docs/design-docs/world-readability.md` (§1.1)
- Test: `tests/test_hud.gd`

**Interfaces:**
- Consumes: `UiTheme`, `Bar` (`bar.tscn`), `UiJuice`, `UiFeedback`, `UiTransitions`, `Relic` (`game/relics/relic.gd`).
- Produces:
  - `Vignette` (`class_name Vignette extends ColorRect`) with `KINDS`, `MAX_EDGE_ALPHA := 0.65`, `set_tint(kind, amount)`, `get_tint(kind)`.
  - `Crosshair` (`class_name Crosshair extends Control`) drawing cream dot + soft shadow.
  - `ChemBadge` (`class_name ChemBadge extends Control`) with `@export var kind: StringName`.
  - `RelicChip` (`class_name RelicChip extends PanelContainer`) with `func setup(r: Relic) -> void` updating `$Margin/Row/Swatch` and `$Margin/Row/Label`.
  - `RelicToast` (`class_name RelicToast extends PanelContainer`) with `func setup(r: Relic) -> void` updating `$Box/Title` and `$Box/Blurb` and applying `UiTheme.toast(r.color())`.
  - `hud.tscn` tree as in spec §5.3; `hud.gd` renders/unpacks `SubResource`? No: `hud.gd` has `@onready` refs `$Vignette`, `$Crosshair`, `$BarStack/ChemRow`, `$BarStack/StorageBar`, `$BarStack/HealthBar`, `$RelicRow`, `$Toasts`; no `_build_ui()`.

- [ ] **Step 1: Update failing `tests/test_hud.gd` assertions**

Change:
- `BarStack` offsets 28/-28 and separation 8.
- `StorageBar` 360 × 26; `HealthBar` 360 × 38.
- Add:
  ```gdscript
  check(hud.get_node_or_null(^"BarStack/ChemRow/fire") is ChemBadge
      and (hud.get_node(^"BarStack/ChemRow/fire") as Control).custom_minimum_size == Vector2(34, 34),
      "ChemRow holds scene-authored 34x34 ChemBadge instances")
  check(hud.get_node_or_null(^"Crosshair") is Crosshair, "Crosshair is the authored scene node")
  ```
- EndScreen scrim expectation `Color(0, 0, 0, 0.90)` and `scrim.color.a` threshold stays > 0.4.
- Keep all zero-number/churn/relic/toast/vignette/low-health checks.

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh hud`
Expected: FAIL (old sizes/offsets; still runtime-built nodes).

- [ ] **Step 3: Create sub-scenes/scripts and refactor HUD**

- `vignette.gdshader`: copy the existing shader body with hard cap `clamp(max_w, 0.0, 0.65) * edge` (no `%` formatting); `vignette.tscn` full-rect `ColorRect` with `vignette.gd` and a `ShaderMaterial` sub-resource referencing the shader; `vignette.gd` holds `KINDS`, `_tints`, `set_tint`, `get_tint`, `MAX_EDGE_ALPHA := 0.65`, and sets `mouse_filter = MOUSE_FILTER_IGNORE` in `_ready` (or tscn).
- `crosshair.gd`: `_draw()` at `size * 0.5`: `draw_circle(c + Vector2(0, 1.5), 5.5, Color(0,0,0,0.35))`, `draw_circle(c, 5.0, UiTheme.CREAM)`; `crosshair.tscn` root `Control` full-rect/ignore mouse or centered depending on parent usage (set anchors in each parent scene).
- `chem_badge.gd`: `@export var kind: StringName = &"fire"`; `_ready` ensures `custom_minimum_size = Vector2(34,34)` if zero, mouse ignore; `_draw()` draws soft-shadow rounded-square StyleBoxFlat (CREAM fill, radius 8, shadow black 0.30 size 5 offset `(0,2)`), then `UiTheme.draw_icon(self, kind, size * 0.5, 22.0, UiTheme.CHEM_COLORS.get(kind, Color.WHITE))`. `chem_badge.tscn` root Control with script, `custom_minimum_size = Vector2(34,34)`, visible=false.
- `relic_chip.tscn`/`relic_chip.gd`: PanelContainer with MarginContainer (`Margin/Row`) holding `Swatch` ColorRect 10×10 and `Label` (font size 16, brown color via UiTheme override or theme); `setup(r)` applies `UiTheme.chip()`, swatch = `r.color()`, text `"%s ×%d"` when stacks > 1 else title.
- `toast.tscn`/`toast.gd`: PanelContainer with `Box` VBox holding `Title` (18 px) and `Blurb` (14 px) labels; `setup(r)` applies `UiTheme.toast(r.color())`, sets title color `UiTheme.BROWN`, blurb color `UiTheme.TEXT_MUTED_ON_PAPER`, texts.
- `hud.tscn`: author the tree from spec §5.3 with positions/sizes/margins/separation (BarStack offsets left 28/top -28/right 388/bottom -28, grow begin, separation 8; ChemRow separation 6; RelicRow left/top 28, custom min 420; Toasts top 32 offsets ±150; Crosshair full-rect; Vignette full-rect; bar instances with exported `bar_height`/min size; ChemBadge instances names `fire/wet/oil/frost/charge` with matching `kind` exports).
- `hud.gd`: remove `_build_ui` and the inner `Vignette`, `Crosshair`, `ChemBadge` classes; declare `@onready` node refs; in `_ready` set `theme = UiTheme.theme()` on `_bar_stack`, `_relic_row`, `_toasts`; build `_chem_badges` map from existing ChemRow children; `UiJuice.attach` bars; keep update methods, signals, throttles, toast expiry; `_make_chip` returns `RelicChip` instantiated from `relic_chip.tscn` after `setup(r)`; `_spawn_toast` instantiates `toast.tscn`, calls `setup(r)`, adds `UiJuice`, plays feedback, expires after 3.0 s.
- Update HUD visual data calls: remove `color_bottom`/`darkened(0.18)` from storage segments; pass flat colors for health; crosshair/vignette from scenes.
- Update `docs/design-docs/world-readability.md` §1.1 rows to describe cream-rimmed deep-teal bars with flat lime fill, flat affliction segments with repeated icons, cream square chemistry tiles, Daruma Drop One, paper scouting-report end card.

- [ ] **Step 4: Run tests to verify pass**

Run: `tests/run.sh hud creative run`
Expected: PASS (creative test may still pass since it doesn't inspect HUD; run to catch regressions).

- [ ] **Step 5: Commit**

```bash
git add game/ui/vignette.tscn game/ui/vignette.gd game/ui/vignette.gdshader game/ui/crosshair.tscn game/ui/crosshair.gd game/ui/chem_badge.tscn game/ui/chem_badge.gd game/ui/relic_chip.tscn game/ui/relic_chip.gd game/ui/toast.tscn game/ui/toast.gd game/ui/hud.tscn game/ui/hud.gd docs/design-docs/world-readability.md tests/test_hud.gd
git commit -m "feat(ui): scene-authored PEAK HUD with paper chips, tiles and toasts"
```

---

### Task 4: EndScreen Paper Card & Placeholder Ribbon Sprite

**Files:**
- Create: `game/ui/placeholder_ribbon.svg`
- Modify: `game/run/end_screen.tscn`
- Modify: `game/run/end_screen.gd`
- Test: `tests/test_hud.gd`

**Interfaces:**
- Consumes: `UiTheme.theme`, `UiTheme.panel`, `UiTheme.GOLD`, `UiTheme.ORANGE`, `UiTheme.TEXT_ON_PAPER`, `UiTheme.TEXT_MUTED_ON_PAPER`, `UiFeedback.attach_button`, `UiTransitions.tween_enter_panel`.
- Produces: `Panel/Box/{Header,Ribbon,Title,Seed,Same,New}` in `end_screen.tscn`; `Ribbon` is a `TextureRect` using `res://game/ui/placeholder_ribbon.svg`.

- [ ] **Step 1: Update failing test in `tests/test_hud.gd` `_test_end_screen()`**

Update scrim expectation to `Color(0, 0, 0, 0.90)`; add:

```gdscript
var ribbon := screen.get_node_or_null(^"Panel/Box/Ribbon") as TextureRect
check(ribbon != null and ribbon.texture != null, "Ribbon is a TextureRect with the placeholder sprite")
check(panel != null and panel.get_theme_stylebox(&"panel").bg_color.is_equal_approx(UiTheme.PAPER),
    "Panel uses the paper card stylebox")
```

and after `show_end(&"won", 7)` check `ribbon.modulate == UiTheme.GOLD` (and after `show_end(&"died", 42)` `ribbon.modulate == UiTheme.ORANGE`).

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh hud`
Expected: FAIL (old scrim color, missing Ribbon).

- [ ] **Step 3: Create placeholder ribbon and update EndScreen scene/script**

Create `game/ui/placeholder_ribbon.svg` (original simple white ribbon/swallowtail banner silhouette, viewBox ~`0 0 340 58`, clear placeholder comment; fill white so `modulate` tints it).

In `end_screen.tscn`:
- `Scrim` color `Color(0, 0, 0, 0.90)`.
- `Panel` centered 420×~480 (`custom_minimum_size = Vector2(420, 460)`, offsets centered).
- `Panel/Box` separation 14, alignment center; add `Header` Label (`text = "FIELD REPORT"`, font size 13, brown 65% color, centered), `Ribbon` TextureRect (ext_resource placeholder svg, `custom_minimum_size = Vector2(340, 58)`, `expand_mode = 1`, `stretch_mode = 5`), then `Title` (font size 38, brown, centered), `Seed` (font size 13, brown 65%, centered), `Same`, `New` (min height 48, texts unchanged).

In `end_screen.gd`:
- `_ready`: scrim `Color(0, 0, 0, UiTransitions.SCRIM_ALPHA)`; panel theme = `UiTheme.theme()`; panel stylebox override `UiTheme.panel()`; `Box/separation` leave scene value or set 14; title color `UiTheme.TEXT_ON_PAPER`; seed color `UiTheme.TEXT_MUTED_ON_PAPER`; header color `UiTheme.TEXT_MUTED_ON_PAPER`; wire `Same`/`New` pressed to `again.emit(true/false)` once; `UiFeedback.attach_button` both.
- `show_end(how, run_seed)`: set title/seed text as before; `Ribbon.modulate = UiTheme.GOLD if how == &"won" else UiTheme.ORANGE`; visible true; `UiTransitions.tween_enter_panel($Panel, $Scrim)`.

- [ ] **Step 4: Run tests**

Run: `godot --headless --path . --editor --quit > /dev/null 2>&1; tests/run.sh hud ui_system`
Expected: PASS (imports placeholder SVG).

- [ ] **Step 5: Commit**

```bash
git add game/ui/placeholder_ribbon.svg game/ui/placeholder_ribbon.svg.import game/run/end_screen.tscn game/run/end_screen.gd tests/test_hud.gd
git commit -m "feat(ui): PEAK field-report EndScreen with placeholder ribbon sprite"
```

---

### Task 5: Creative Debug UI Scene Styling & `palette_button.tscn`

**Files:**
- Create: `game/debug/palette_button.tscn`
- Modify: `game/debug/creative_ui.tscn`
- Modify: `game/debug/creative_ui.gd`
- Test: `tests/test_creative.gd` (only add assertions if needed; existing behavior must keep passing)

**Interfaces:**
- Consumes: `UiTheme`, `Crosshair` (`crosshair.tscn`).
- Produces: `palette_button.tscn` root `Button` with styled normal/hover/pressed/focus styleboxes (PAPER_DARK fill, LIME_ACCENT hover/focus, radius 8, left aligned, Daruma 14 px, brown text); `creative_ui.gd` instantiates it in `build()` and `add_row()`; `creative_ui.tscn` `Crosshair` is a `crosshair.tscn` instance at the same node path.

- [ ] **Step 1: Add failing test checks in `tests/test_creative.gd` (optional extension)**

```gdscript
check(mode.ui.get_node_or_null(^"Crosshair") is Crosshair, "creative crosshair is the shared authored scene")
var palette_button: Button = load("res://game/debug/palette_button.tscn").instantiate()
check(palette_button.get_theme_stylebox(&"normal").bg_color.is_equal_approx(UiTheme.PAPER_DARK),
    "palette buttons use the authored PEAK button scene")
palette_button.free()
```

- [ ] **Step 2: Run test to verify it fails**

Run: `tests/run.sh creative`
Expected: FAIL (missing `palette_button.tscn`, old Crosshair Label).

- [ ] **Step 3: Create scene and update CreativeUI**

- `creative_ui.tscn`: replace `Crosshair` Label node with an instance of `crosshair.tscn` at path `Crosshair` (centered 24×24 via anchors 0.5 and offsets -12..12). Keep `Palette`, `Margin`, `Scroll`, `VBox`, `Title`, `Grid`, `Rows`, `Readout` paths.
- `palette_button.tscn`: root `Button` with embedded StyleBoxFlat sub-resources for normal (`PAPER_DARK`, radius 8, no border, padding 12/6), hover (`PAPER_DARK` + 2px `LIME_ACCENT` border), pressed (`#b3b0a7`), focus (transparent + 2px `LIME_ACCENT`), font ext_resource `DarumadropOne-Regular.ttf`, font size 14, font colors brown, `alignment = 0` left.
- `creative_ui.gd`: `const PALETTE_BUTTON_SCENE := preload("res://game/debug/palette_button.tscn")`; in `_ready` apply `UiTheme.theme()` to `_palette` and `_readout`, panel override `UiTheme.panel()`, title brown 18 px, readout cream 16 px with shadow color black 0.6 and shadow offsets `(0, 2)` via theme overrides; in `build()`/`add_row()` instantiate `PALETTE_BUTTON_SCENE` instead of `Button.new()`; keep text/icon/toggle/focus_mode/connections identical; keep `swatch`.

- [ ] **Step 4: Run tests**

Run: `tests/run.sh creative ui_system`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add game/debug/palette_button.tscn game/debug/creative_ui.tscn game/debug/creative_ui.gd tests/test_creative.gd
git commit -m "feat(ui): PEAK-styled scene-authored creative palette"
```

---

### Task 6: Full Verification & Import Cleanup

**Files:**
- Check/commit: any generated `*.import` files for the font, placeholder SVG, and new scenes (`.tscn` files don't need imports; font/SVG do).

- [ ] **Step 1: Run the full test suite**

Run: `tests/run.sh`
Expected: every test prints `0 failed`; no `SCRIPT ERROR`, `Parse Error`, or `ERROR:` lines; exit code 0.

- [ ] **Step 2: Verify Godot editor import parses all new scenes**

Run: `godot --headless --path . --editor --quit 2>&1 | grep -iE "error|invalid" || true`
Expected: no script/scene errors. Confirm `.ttf.import` and `.svg.import` exist and are staged.

- [ ] **Step 3: Review git status for stray files**

Run: `git status --short`
Expected: only intended UI/font/test/doc/import files changed; do not stage pre-existing `game/player/siphon_sprayer.gd` or `game/world/terrain_debris.gd` changes.

- [ ] **Step 4: Commit any remaining imports/docs**

```bash
git add game/ui/fonts/*.import game/ui/placeholder_ribbon.svg.import
git commit -m "chore(ui): import PEAK UI font and placeholder ribbon"
```
