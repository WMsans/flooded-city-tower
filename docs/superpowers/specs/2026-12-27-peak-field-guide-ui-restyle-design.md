# PEAK Field-Guide UI Restyle Design

Date: 2026-12-27. Project: **Flooded City Tower** (Godot 4.8, Forward Plus).

Supersedes the visual layer of `2026-12-26-peak-ui-and-compounding-health-design.md`; its HUD structure, node paths, `Bar`/`UiTheme`/`UiJuice`/`UiFeedback`/`UiTransitions` APIs, and compounding health/exposure model stay intact.

---

## 1. Intent & Why

The current HUD, end screen, and debug creative palette read as generic / AI-generated. The previous pass called its look "Classic PEAK Tactile" from memory: `#111822` ink rims, hard 3 px offset shadows, gradient neon-green/red bars, a gold accent, pill-shaped everything, default Godot sans on every label, a dark end-screen panel, and unstyled raw Godot controls in the creative palette.

Reference recon of the shipped PEAK 3.1.0 install (`/home/jeremy/.local/share/Steam/steamapps/common/PEAK`):

- REA managed inspection of `PEAK_Data/Managed/Assembly-CSharp.dll` (SHA-256 `a3643f11…82038`, Evidence `ev_2d8e8962…`, `ev_7f59e623…`): `StaminaBar` / `BarAffliction` / `EndScreen` / `InventoryItemUI` field layouts (afflictions are right-side segments with fill/outline/icon; end screen is a panel + banner + pip timeline).
- Unity typetree read of `level3` HUD (`Canvas_HUD`): bottom-left `Bar` 600×45 with `defaultBackingColor` `(0.10, 0.27, 0.30)` = `#1a444d`, `outOfStaminaBackingColor` `(0.57, 0.01, 0.01)` = `#910202`; cream rim/text `(0.87, 0.86, 0.76)` = `#dedbc2`; fill green `(0.35, 0.78, 0.00)` = `#59c700`; lime accent `(0.75, 0.93, 0.11)` = `#bded1c`; soft pure-black shadows at 27–35 % alpha; 70×70 rounded-square inventory slots with radius 11.4; `EndScreen` as a `#e3dbd1` paper card with dark brown `(0.34, 0.30, 0.24)` = `#574d3d` text and colored ribbon banners over a 0.90 black scrim; buttons as flat chunky fills with soft shadows, not ink-stroked pills.
- Font assets: **Daruma Drop One** (TMP `DarumaDropOne-Regular SDF`) drives nearly all HUD/menu text; LiberationSans is only for input fields and glyph sprites. Daruma Drop One is SIL Open Font License 1.1, so the real typeface can be bundled legally from Google Fonts (`ofl/darumadropone/DarumadropOne-Regular.ttf`, SHA-256 `beef6d90…10689`, 359,120 bytes) with `OFL.txt`.

The mismatch between our guessed dark-neon "PEAK" and PEAK's actual warm field-guide/paper/scout-camp identity is the main source of the slop feel. This pass moves our whole UI onto PEAK's measured visual language while keeping gameplay, layout logic, and the self-contained UI system API.

---

## 2. Goals, Non-Goals & Anti-Goals

### Goals
- Replace `UiTheme` visuals with PEAK's measured tokens: paper/cream/deep-teal/lime palette, Daruma Drop One display font, flat fills, soft blurred shadows, chunky rounded geometry, no gradients.
- Bundle Daruma Drop One (`game/ui/fonts/DarumadropOne-Regular.ttf`) and its `OFL.txt`; load it once through `UiTheme.font()` and use it as the `UiTheme.theme()` default font for every UI surface.
- Restyle HUD chrome using PEAK's real forms: cream-rimmed deep-teal bars with flat lime fill and flat affliction segments (repeated icons, no hatch), cream rounded-square chemistry tiles, paper relic tags and tier-banded paper toasts, cream dot crosshair.
- Restyle `EndScreen` as PEAK's "scouting report" card: 0.90 black scrim, `#e3dbd1` paper panel, dark brown text, a **placeholder ribbon sprite** (`TextureRect` using an original placeholder SVG that can be swapped for a final sprite), chunky teal buttons.
- Restyle the debug creative palette (`creative_ui.gd` / `.tscn`) with the same theme, font, paper panel, and chunky buttons.
- **Scene-authored UI:** move all layout chrome out of runtime GDScript construction into editable `.tscn` scenes and reusable sub-scenes (`hud.tscn`, `vignette.tscn`, `crosshair.tscn`, `bar.tscn`, `chem_badge.tscn`, `relic_chip.tscn`, `toast.tscn`, `palette_button.tscn`, plus the existing `end_screen.tscn` and `creative_ui.tscn`), so designers and devs can open and customize the nodes in the Godot editor.
- Update the tests that pin the old visual values and update `docs/design-docs/world-readability.md` §1.1 to describe the new look.

### Non-Goals
- No HUD layout transplant (chem badges stay above the bars in the bottom-left stack; no bottom-right inventory slots; no new widgets).
- No new gameplay or data: health/exposure mechanics, relic effects, tank chemistry, weather, and HUD data flow are unchanged.
- No changes to `UiSpring`, `UiJuice`, `UiFeedback`, `UiTransitions` animation math, feedback profiles, or `Bar`'s spring/segment layout behavior (only its painting/rim/shadow styling and explicit size constants).
- No autoloads and no addons.
- No copying PEAK art assets (textures, sprites, banner images, icons) into the repo. Only measured color/geometry values and the OFL font are used; all icons and ribbons stay original procedural Godot drawing.

### Anti-Goals
- No `#111822` ink outlines or hard 3 px offset ink shadows.
- No vertical gradients on bar segments, no glow-on-everything, no gold `#ffd15c` accent, no pill-shaped inputs/cards/chips.
- No default Godot sans on HUD/menus/debug UI.
- No fabricated content, fake stats, or new UI features.

---

## 3. Constraints Found in the Codebase

- `tests/test_ui_system.gd` currently asserts the old tokens directly: paper-less panel border `== 3`, `border_color == UiTheme.INK`, `shadow_offset == Vector2(0, 3)`, `UiTheme.ACCENT`, `UiTheme.HEALTH_OK_TOP`, and scrim snap `0.48`. These assertions must move to the new PEAK expectations (soft shadow, paper panel, new accent/scrim) while keeping API names where practical.
- `tests/test_hud.gd` pins: `BarStack` offsets 24/-24 and separation 6; StorageBar 280×20; HealthBar 280×30; 5 pooled chem badges; `Vignette` shader string contains `0.65`; heal flash is `Color.WHITE`; low-health alive segment red (`r > 0.6, g < 0.45`) and pulsing across ≥2 colors; EndScreen `Panel/Box/{Title,Seed,Same,New}` paths, panel theme identity, scrim color `Color(UiTheme.INK, 0.48)`, and title texts. Structural checks (node paths, child counts, zero numeric labels, signals) must keep passing; visual constants and bar/stack dimensions update to the new spec.
- `tests/test_run.gd` checks the EndScreen title text and restart flow. `tests/test_creative.gd` checks button count/text and behavior only.
- `game/ui/hud.tscn` is currently an empty `CanvasLayer`; HUD nodes are built in `hud.gd` (`BarStack`, `ChemRow`, `StorageBar`, `HealthBar`, `RelicRow`, `Toasts`, `Vignette`, `Crosshair`). This pass moves them into the scene tree while keeping these node paths and the zero-child-churn guarantees.
- `Bar._init()` currently creates its two internal `FillLayer`/`OverlayLayer` children in GDScript; this pass moves them into `bar.tscn` and updates tests to instantiate `bar.tscn` instead of `Bar.new()`.
- `Vignette` shader and `UiTheme.draw_icon` glyph kinds (`injury`, `frost`, `scorch`, `fire`, `wet`, `oil`, `charge`) are referenced by tests and HUD; keep the kinds and vignette alpha cap at 0.65.
- `Bar` keeps `set_segments`, `get_segment_fraction`, `get_target_fraction`, `get_segment_rect`, `flash`, `tick_count`, `bar_height`, `corner_radius`, `outline_width`, `divider_width`, and the two static layers `FillLayer` / `OverlayLayer` with zero per-update child churn.
- Window stretch is `canvas_items` / `expand`; HUD offsets are in canvas pixels. The project has no [autoload] section and must not gain one.
- Network access exists for fetching the OFL font from `raw.githubusercontent.com/google/fonts/main/ofl/darumadropone/`.

---

## 4. Approaches Considered

1. **PEAK Field-Guide Reskin *(chosen, user picked 1)*** — keep HUD layout/logic and the `UiTheme`/`Bar` API; replace the visual tokens, font, shadows, geometry, HUD chrome, EndScreen, and creative palette with PEAK's measured look. Update tests/docs that pin old visuals.
   - *Why chosen:* fixes the actual slop causes (wrong palette, hard ink outlines, gradients, default sans, unstyled debug UI) with bounded churn and no risk to gameplay or HUD readability.
2. **PEAK HUD Layout Transplant** — everything in 1 plus moving chemistry badges bottom-right as 70 px inventory-slot tiles, widening/re-arranging bars like PEAK's 1920 layout.
   - *Why rejected:* more layout/test churn, starts adding visual mass to a deliberately minimal HUD, and risks conflicting with the world-readability contract. We keep the bottom-left stack that already works.
3. **Palette/Font-only tune** — swap only colors and font, keep hard ink rims, hard shadows, gradients, and pill shapes.
   - *Why rejected:* leaves the underlying generic styling and gradient/glow slop in place; doesn't deliver "stylized".

---

## 5. Design Specification

### 5.1 PEAK Field-Guide Tokens (`game/ui/system/ui_theme.gd`)

**Palette (measured from PEAK where noted; aliases kept for existing callers):**

| Token | Value | Use |
|---|---|---|
| `PAPER` | `#e3dbd1` | EndScreen card, toasts, palette panel |
| `PAPER_DARK` | `#c4c2ba` | Secondary paper, creative button cells |
| `CREAM` | `#dedbc2` | HUD text, bar rim, relic tags, crosshair dot, dark-surface text |
| `TEAL` | `#1a444d` | Bar track/backing, primary buttons, dark surfaces |
| `TEAL_LIGHT` | `#2c6470` | Button hover fill, dividers |
| `BROWN` | `#574d3d` | Text on paper |
| `LIME` | `#59c700` | Health/stamina fill, success |
| `LIME_ACCENT` | `#bded1c` | Focus/hover rim, key highlights (`ACCENT` alias) |
| `ORANGE` | `#ff5400` | Scorch/injury-warm accent, fire chemistry |
| `CYAN` | `#00bdff` | Frost chemistry/bar |
| `RED_HOT` | `#c90a17` | Low-health fill |
| `RED_DEEP` | `#910202` | Out-of-health backing / danger |
| `GOLD` | `#ffbd14` | Charge chemistry, reward/tier accents |
| `SHADOW` | `Color(0, 0, 0, 0.30)` | Soft drop shadow tint |
| `TEXT` | `CREAM` | Theme `Label` default on dark surfaces |
| `TEXT_MUTED` | `Color(#dedbc2, 0.65)` | Secondary cream labels |
| `TEXT_ON_PAPER` | `BROWN` | Paper labels/chips/toasts |
| `TEXT_MUTED_ON_PAPER` | `Color(#574d3d, 0.65)` | Seed/header on paper |

Existing names map as: `INK -> TEAL` (dark backing only, no longer a rim), `TRACK -> TEAL`, `PANEL -> PAPER`, `ACCENT -> LIME_ACCENT`, `HEALTH_OK_TOP/BOT -> LIME`, `HEALTH_LOW_TOP -> #ff3b30`, `HEALTH_LOW_BOT -> RED_HOT`, `INJURY_A/B -> #e03642`, `FROST_TOP/BOT -> CYAN`, `SCORCH_TOP/BOT -> ORANGE`. `MAT_COLORS` (all 25 ids) and `CHEM_COLORS` stay curated and distinct, shifted to PEAK-like flat hues where needed (`fire #ff5400`, `wet #00a6e8`, `oil #6e622d`, `frost #00bdff`, `charge #ffbd14`).

**Typography:**
- `UiTheme.FONT_PATH := "res://game/ui/fonts/DarumadropOne-Regular.ttf"`; `static func font() -> Font` caches the loaded font.
- `UiTheme.theme()` sets `default_font = font()`, `default_font_size = 18`, Label font color `TEXT` (cream), Button font colors cream. Sizes are per-control overrides: HUD relic chip 16, toast title 18 / blurb 14, EndScreen title 38 / seed 13 / buttons 20 / header 13, creative palette title 18 / buttons 14 / readout 16.
- Keep copy strings unchanged (tests and clarity): relic titles like `"Deep Tank ×2"`, `"seed 42"`, `"You died."`, `"Again, same city"`. Daruma Drop One supplies the hand-drawn character without forcing uppercase rewrites.
- Add `game/ui/fonts/OFL.txt` next to the TTF. Commit the Godot `.ttf.import` that the first import generates.

**StyleBox builders (flat fills, soft shadows, chunky radii):**
- `panel()` — paper card: `PAPER` fill, no border, radius 12, padding 26 h / 22 v, `SHADOW` black 0.35, `shadow_size = 12`, `shadow_offset = Vector2(0, 8)`.
- `chip()` — relic tag: `CREAM` fill, no border, radius 8, padding 10 h / 5 v, black 0.30 shadow size 6 offset `(0, 3)`.
- `toast(rim)` — paper card with tier-color band: `PAPER` fill, `border_width_top = 6`, `border_color = rim`, other borders 0, radius 10, padding 14 h / 10 v, black 0.30 shadow size 8 offset `(0, 4)`.
- Button styleboxes: `normal` = `TEAL` fill, radius 10, padding 18 h / 10 v, black 0.27 shadow size 6 offset `(0, 4)`, no border; `hover` = `TEAL_LIGHT` fill with 3 px `LIME_ACCENT` border; `pressed` = darker teal `#12343b` with 3 px `LIME_ACCENT` border and content margins shifted 2 px down; `focus` = transparent fill with 3 px `LIME_ACCENT` border; `disabled` = `TEAL` at 50 % alpha, no shadow. Keep total height stable between normal/pressed so controls don't jump.
- `UiTheme.draw_icon` keeps all 7 glyph kinds and its ink-shadow-then-glyph drawing, with the shadow tinted `Color(0, 0, 0, 0.45)` instead of `#111822`.

### 5.2 `Bar` and Shader (`game/ui/system/bar.gd`, `bar_clip.gdshader`)

- Track fill = `TEAL`; outer rim = 4 px `CREAM` (`outline_width` default changes 3 → 4); shadow = soft black 0.30 with `shadow_size`/blur via `StyleBoxFlat` (`shadow_size = 10`, offset `(0, 5)`, radius = half height) instead of the hard offset dark capsule. `Bar` continues to draw a hard fallback shadow box only when transitions are disabled? No: shadow is static soft stylebox drawn in `_draw`.
- Segment fills are flat: ignore vertical `color_bottom` gradient (draw top/`color` flat) — keep the dictionary key accepted for API compatibility. Shader keeps SDF rounded clip and flash, drops the top gloss band (`specular_strength` default 0) so fills read flat like PEAK.
- Affliction segments: keep right-to-left compounding layout. Replace diagonal hatch stripes with PEAK-style repeated segment icons: when a segment is wider than ~1.3× bar height, draw its `icon` repeated every `bar_height * 1.45` in `CREAM` at 55 % alpha; `striped` remains accepted in the segment dict but no longer draws hatch. Capacity ticks become thin `CREAM` 22 % hairlines (already similar).
- Bar dimensions in HUD: HealthBar `360 × 38`, StorageBar `360 × 26`; `BarStack` anchored bottom-left with 28 px margins and 8 px separation; `ChemRow` separation 6 px with 34×34 tiles.

### 5.3 Scene-Authored HUD (`game/ui/hud.tscn`, `game/ui/hud.gd`, `game/ui/system/*`)

No runtime node construction for layout: `hud.gd` stops calling `_build_ui()` and instead binds to nodes authored in `hud.tscn`. The scene tree is:

```
HUD (CanvasLayer, hud.gd)
├── Vignette (vignette.tscn)
├── Crosshair (crosshair.tscn)
├── BarStack (VBoxContainer)
│   ├── ChemRow (HBoxContainer)
│   │   ├── fire (chem_badge.tscn, kind=&"fire")
│   │   ├── wet (chem_badge.tscn, kind=&"wet")
│   │   ├── oil (chem_badge.tscn, kind=&"oil")
│   │   ├── frost (chem_badge.tscn, kind=&"frost")
│   │   └── charge (chem_badge.tscn, kind=&"charge")
│   ├── StorageBar (bar.tscn: bar_height=26, tick_count=3)
│   └── HealthBar (bar.tscn: bar_height=38)
├── RelicRow (HFlowContainer)
└── Toasts (VBoxContainer)
```

- **`vignette.tscn`** — `ColorRect` + `vignette.gd` (exposes `set_tint`/`get_tint`) + `vignette.gdshader` with the existing uniform-driven shader and 0.65 alpha cap, extracted from the inner class in `hud.gd`. Full-rect, mouse ignore.
- **`crosshair.tscn`** — `Control` + `crosshair.gd` drawing the 5 px `CREAM` dot with a 1.5 px black 35 % soft offset shadow `(0, 1.5)`, no black ring.
- **`chem_badge.tscn`** — `Control` + `chem_badge.gd` with `@export var kind: StringName` and 34×34 custom min size; draws the rounded-square cream tile (radius 8, soft 0.30 shadow) and centered colored icon at ~22 px. The five instances live in `hud.tscn` with names `fire`, `wet`, `oil`, `frost`, `charge` (keeps `_visible_chem_kinds` contract), start hidden, zero churn.
- **`bar.tscn`** — `Bar` (`Control` + `bar.gd`) with `FillLayer` and `OverlayLayer` child nodes authored in the scene; `bar.gd` no longer adds children at runtime. Exported `bar_height`/`corner_radius`/`outline_width`/`tick_count` are set in the scene for HealthBar/StorageBar. Above PEAK dimensions/tokens: alive `LIME` flat, low-health pulse `#ff3b30 ↔ RED_HOT`, injury `#e03642` repeated icon, frost `CYAN` repeated icon, scorch `ORANGE` repeated icon; storage segments flat `UiTheme.material_color` (no `darkened(0.18)` gradient).
- **`relic_chip.tscn`** — `PanelContainer` + `relic_chip.gd` with a `Margin/HBox` containing a 10×10 tier-color swatch `ColorRect` and `Label`; scene has the cream paper chip stylebox/font/size; `setup(relic)` sets swatch color and text (`"Deep Tank ×2"`). `hud.gd` instantiates this scene per held relic instead of building nodes.
- **`toast.tscn`** — `PanelContainer` + `toast.gd` with a `VBox` containing `Title` and `Blurb` labels; `setup(relic)` applies `UiTheme.toast(relic.color())` and text. `hud.gd` instantiates this scene per pickup, keeps the `3.0 s` hold + `0.25 s` fade + `UiJuice`/`UiFeedback` behavior.
- **Layout values in scene:** `BarStack` bottom-left offsets 28/-28, separation 8; `ChemRow` separation 6; `RelicRow` top-left 28 px margins, h/v separation 8/6; `Toasts` top-center at 32 px. `hud.gd` only updates state on existing nodes and reuses its pooled badges.

### 5.4 EndScreen (`game/run/end_screen.gd`, `.tscn`)

- The whole card is authored in `end_screen.tscn`; `end_screen.gd` only wires signals, sets text/ribbon tint, and plays the transition.
- Root `CanvasLayer` keeps `Scrim` behind `Panel`, paths `Panel/Box/{Title,Seed,Same,New}` intact.
- `UiTransitions.SCRIM_ALPHA` changes 0.48 → 0.90; `Scrim` color `Color(0, 0, 0, 0.90)` (PEAK end BG). Update `test_ui_system` / `test_hud` expectations accordingly.
- `Panel` becomes a 420 × ~480 centered paper card (`custom_minimum_size`, offsets centered) with `UiTheme.panel()`: `PAPER` fill, soft shadow, 26/22 padding, radius 12.
- `Panel/Box` children in the `.tscn` (order):
  1. `Header` Label — `"FIELD REPORT"` (13 px, `BROWN` at 65 % alpha, centered).
  2. `Ribbon` — **`TextureRect` with a placeholder sprite** (`res://game/ui/placeholder_ribbon.svg`, an original simple ribbon silhouette created for this pass; clearly a placeholder to be swapped for a final sprite by art). `custom_minimum_size = Vector2(340, 58)`, `expand_mode = EXPAND_IGNORE_SIZE`, `stretch_mode = STRETCH_KEEP_ASPECT_CENTERED`. `show_end` tints it via `modulate`: `won` → `GOLD`/`#c9c818`, `died` → `ORANGE`. No procedural ribbon drawing and no copied PEAK art.
  3. `Title` Label — 38 px Daruma, `BROWN`, centered, text unchanged (`"You died."` / `"Dawn. The rescue came."`).
  4. `Seed` Label — 13 px Daruma, `BROWN` 65 %, centered, text unchanged (`"seed %d"`).
  5. `Same` and `New` Buttons — teal chunky buttons with `LIME_ACCENT` hover/focus, min height 48; existing signals and `UiFeedback.attach_button` unchanged.
- `Box` separation 14 px; panel enter transition still `UiTransitions.tween_enter_panel`.

### 5.5 Creative Debug UI (`game/debug/creative_ui.gd`, `.tscn`, `palette_button.tscn`)

- Static chrome (`Palette/Margin/Scroll/VBox/{Title,Grid,Rows}`, `Readout`, `Crosshair`) stays authored in `creative_ui.tscn`; `Crosshair` is replaced by an instance of `crosshair.tscn` at the same node path. `_ready` applies the theme/styleboxes to existing nodes only.
- **`palette_button.tscn`** — a styled `Button` scene (Daruma 14 px, dark-brown text, `PAPER_DARK` normal fill, `LIME_ACCENT` hover/focus, chunky radius 8, left-aligned) instantiated by `build()` and `add_row()` for the data-driven material/row buttons instead of `Button.new()`. Swatch icons are assigned on the instance as today. Button texts/counts unchanged.
- Palette title label: `BROWN`, 18 px. `Readout` label: `CREAM` 16 px Daruma with soft dark shadow overrides (`font_shadow_color = Color(0,0,0,0.6)`, offset `(0, 2)`), no change to its text format.
- Keep `CreativeUI.swatch` as-is.

### 5.6 Tests & Docs to Update

- `tests/test_ui_system.gd`: panel assertions → paper fill, no border, soft shadow offset `(0, 8)`; add Daruma font load check (`UiTheme.font() != null`); scrim snap 0.90; instantiate `bar.tscn` instead of `Bar.new()` in `_test_bar`; keep everything else behavior-focused.
- `tests/test_hud.gd`: update bar sizes (360×38 / 360×26), stack offsets 28/-28, separation 8, EndScreen scrim `Color(0, 0, 0, 0.90)`, new panel/paper check, check `Ribbon` is a `TextureRect` with the placeholder texture; add checks for the new HUD specifics that are cheap: chem badges are 34×34, crosshair exists. Keep low-health red/pulse, heal white flash, zero-number, child-churn, relic/toast/vignette invariant checks.
- `docs/design-docs/world-readability.md` §1.1: describe the PEAK field-guide look (cream-rimmed deep-teal bars, lime live fill, flat affliction segments with repeated icons, cream square chemistry tiles, Daruma Drop One, paper scouting-report end screen).
- No changes to `tests/test_run.gd`, `tests/test_creative.gd` expectations unless an assertion breaks; run the full `tests/run.sh` suite plus a visual in-game check.

---

## 6. Calls Made During Design

- **Layout stays Approach 1:** bottom-left stack remains chem row → storage bar → health bar; no PEAK inventory-slot transplant.
- **Bar sizes:** 360×38 Health / 360×26 Storage with 28 px margins, matching PEAK's ~31 % viewport-width bar scaled to the project's default 1152-wide canvas.
- **Injury styling:** drop diagonal hatch stripes (PEAK has none) in favor of repeated flat-color segment icons; keep the `striped` key accepted in `set_segments` for API compatibility.
- **Font source:** fetch Daruma Drop One from Google Fonts OFL (`ofl/darumadropone/DarumadropOne-Regular.ttf`, SHA-256 `beef6d90…10689`) and commit with `OFL.txt`; do not extract proprietary PEAK sprites/textures into the repo.
- **EndScreen ribbon:** a `TextureRect` using an original placeholder ribbon SVG (`game/ui/placeholder_ribbon.svg`), tinted by outcome; art will replace the texture later without changing the scene structure.
- **EndScreen scrim:** 0.90 black like PEAK's end canvas; `UiTransitions.SCRIM_ALPHA` updated to match.
- **CreativeUI scope:** theme and restyle the palette/readout/crosshair, keep behavior and node paths.
- **Scene-authored nodes:** all layout chrome moves into `.tscn` scenes/sub-scenes; runtime construction is limited to instantiating authored scenes for data-driven content (chem badges are static scene instances; relic chips/toasts per event; palette buttons per data row) and `Bar.FillLayer`/`OverlayLayer` live in `bar.tscn`.
- **Material swatches:** keep the existing 25 curated swatches (already distinct and non-white); only flatten their rendered bar segments (no `darkened` gradient).

---

## 7. Left to the Builder

- Exact placeholder ribbon SVG artwork (simple original ribbon silhouette; will be replaced by a sprite) and the `won`/`died` tint pairs.
- Exact StyleBoxFlat shadow sizes/offsets and content margin values within the stated bounds so text never clips in Godot's default 1152×648 window.
- Exact repeated-icon spacing/alpha in `Bar._draw_overlay` and `draw_icon` stroke tweaks for legibility at 34 px tiles.
- Exact button/label overrides in `creative_ui.gd` and `end_screen.gd` needed to get brown-on-paper vs cream-on-teal contrast right (verify WCAG-style contrast against the fills).
- Exact `.tscn` node property values (anchors/offsets, exported bar/badge properties, theme overrides) so all scenes open cleanly in the Godot editor.
- Running Godot's import so the `.ttf.import`/SVG import files are generated and committed, and visual verification via the game/tests.
