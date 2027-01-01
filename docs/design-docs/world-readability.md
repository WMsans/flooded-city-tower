# Diegetic World Readability & Audio-Visual Feedback

Zero-tutorial visual and minimal-HUD communication contract for **Flooded City Tower**: every surface rule, weather front, hazard and relic should be readable in the world on first sight.

> **Build status:** the game has **no audio** yet, and co-op is **not built**. Audio and teammate cues are listed as gaps (§7).

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§2, §10)  
**System Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md), [relics.md](relics.md), [archipelago-and-pois.md](archipelago-and-pois.md), [balancing-and-pacing.md](balancing-and-pacing.md)  
**Engine Reference:** `game/ui/`, `game/look/atmosphere/`, `game/look/sky_backdrop.gdshader`, `game/look/siphon_vfx.gd`, `game/world/pickup.gd`, `game/world/chest_visual.gd`

---

## 1. Zero-Tutorial UI Split (Minimal HUD vs. Diegetic World)

The game strictly forbids tutorials, popup tips, recipe compendiums, countdown clocks, minimaps, and inventory/mode screens. Information lives on the HUD **only** when the player cannot read it reliably from the 3D world:

### 1.1 Minimal HUD (`hud.gd`)
| Element | Screen Placement | Behavior & Visibility |
|---|---|---|
| **Health Bar** | Bottom-left | No numbers: remaining effective health, then one icon-marked segment per affliction (**Fall**, **Bruise**, **Poison**, **Burn**, **Frost** including current cold, **Flood**, **Shock**, and heat scorch). Red below `25` effective HP; Dawn clears it. |
| **Storage Bar & Chemistry Badges** | Bottom-left | Material fills by share of capacity with capacity ticks, no numbers; a row of chemistry tiles (`fire`, `wet`, `oil`, `frost`, `charge`) for the states held. |
| **Grip Arc** | Around the crosshair | Shows climbing grip, low grip, slipping and the clutch window. |
| **Relic Row & Pickup Toast** | Top-left & top-center | Tier-colored relic tags and a `3 s` toast on pickup. |
| **Exposure & Hazard Vignettes** | Screen edges | Crystalline blue frost rim (Cold Snap Frost), rippling ochre shimmer (Heatwave Scorch), dark caustic pulse (Harmful Night Water), fiery edge flicker (Burning body), electric blue flash (Shock). Lingering wounds keep a tint too; burn and shock stay faint (`0.2`) once the cause is gone. |
| **Chest Locator** | Bottom-right (contextual, hidden when quiet) | Borderless PEAK cream chest glyph + 1–3 chunky flat signal arcs driven by `UiJuice` / `UiFeedback` / `UiSpring` (visual only, no sound). Pings faster/stronger when moving or looking toward any unopened chest within `65 m`, shifts to warm gold/orange pinpoint within `8 m`, and vanishes when moving away or once opened. |
| **Contextual Key Reminders** | Center-bottom (contextual, hidden when quiet) | Bottom-up wrapping PEAK cream keycaps + short Daruma verb labels driven by `UiSpring` / `UiJuice` / `UiFeedback` (`E` Open/Take near chests, `Ctrl` Climb Down at drop-offs, `Space` Climb facing steep walls, and `Shift` Lunge / `Space` Jump Off / `Ctrl` Drop while climbing). Wraps upward into centered rows inside the safe lane clearing `BarStack`. |
| **End Card** | Full-screen overlay | Paper scouting-report card with dark-brown text and an outcome-tinted ribbon over a dark scrim, set in Daruma Drop One. |

### 1.2 Strictly Forbidden on HUD
* No numeric Day/Dusk/Night countdown clock (sun arc, sky warmth, and horizon fronts communicate time).
* No minimap, compass bar, or floating distant POI waypoint icons (layered horizon landmarks, natural smoke/frost plumes, and live elemental sources orient players organically).
* No crafting/chemistry recipe UI, no material picker, no tutorial text banners.

---

## 2. Sprayer Feedback

Siphoning pulls chips, crumbs, dust and water globs toward the nozzle, colored by the material, and the water palette darkens at night. Camera feel reacts to recoil, climbing and blasts. The tank's chemistry is read from the HUD badges; there are **no nozzle or third-person tells yet**.

---

## 3. Time-of-Day, Sky Clouds & Midday Weather Horizon (`atmosphere_director.gd` & `sky_backdrop.gdshader`)

### 3.1 Diegetic Clock (No On-Screen Timer)
* **Day (`0:00–2:30`):** Bright high coastal sun, crisp turquoise sea, clean blue sky, 2-layer painterly cloud canopy with 4-stop BotW shading, and subtle cool-luminous 3-band aerial air.
* **Midday (`2:30` into Day):** Tonight's weather bank(s) rise on the **upwind horizon** of the sky dome and build as Dusk nears.
* **Dusk (`5:00–6:00`):** Amber-violet sunset and the weather's atmosphere ramping from `0%` to `100%`.
* **Night (`6:00–8:30`):** Storm sky, dark indigo harmful water, squall and lull cycles, rain wetness on surfaces, visibly rising flood.
* **Dawn (`8:30`):** Warm sunbreak, clouds part, water returns to turquoise, and the health bar refills.

### 3.2 Horizon Forecast Signatures (`sky_backdrop.gdshader`)

| Front | Sky-Dome Signature |
|---|---|
| **Blizzard** | Pale glacial cloud wall with a crisp mist band on the sea line |
| **Thunderstorm** | Towering bruised anvil with sheet-lightning pulses |
| **Heatwave** | Wide golden-amber haze dome |
| **Tempest** | Sheared diagonal ochre-cream streaks across mid-sky |

When two fronts pair on Nights 4–5, both banks stand side by side around the upwind direction.

### 3.3 Post-Cel Atmospheric Pass (`atmosphere_effect.gd` & `atmosphere.glsl`)
* Runs in the `WorldEnvironment` compositor **after** `CelEffect` and **before** `VoxelSceneColorEffect` so flood water reflects and refracts the atmospherically fogged skyline.
* Combines 3-band BotW aerial fog (`fog_inner`, `fog_scatter`, `fog_world`), flood-anchored HDR vertical mist (`YFog`), Henyey-Greenstein Mie forward sun scatter, scrolling world-XZ cloud shadows on upward faces, and optional foreground-guarded heat shimmer (`<= 3 px`).
* Paired with `atmo_rain_wetness`, `atmo_hemi_sky`, `atmo_hemi_ground`, and `atmo_cloud_shadow_params` shader globals so terrain, water, and soft particles share one unified lighting/fog contract. Under-roof shelter (`WeatherShelter`) suppresses rain/snow overhead and leeward pockets stay visibly calmer.

---

## 4. Hazard, Squall & Reaction Telegraphs

All visual today. Every cue below still needs its sound.

| Event | Visual Tell |
|---|---|
| **Steam Geyser** (no damage) | Bright white billowing column |
| **Steam Leak** (scalds dry players) | Anchored jet from a fixed fitting |
| **Harmful Night Water** | Turquoise sea turns dark indigo (placeholder tint) |
| **Tempest Squall** (`2 s` warning) | Wind motes, dust streaks and cloud drift before the force hits; leeward pockets stay calm |
| **Storm Debris** (`1.2 s` warning) | Expanding shadow at the impact point and tumbling wreckage |
| **Lightning** (`2 s` warning) | Arcs climbing the targeted point, then a sky and ambient flash |
| **Explosion** | Flare and camera shake |
| **Charged Rubber / Magnetic Steel** | Reaction-driven; dedicated ripple and field-ring visuals are not built |

The elemental VFX for toys and hazards has an approved [design](../superpowers/specs/2027-01-01-elemental-toy-hazard-vfx-design.md) and is not yet built.

---

## 5. Surface States, Material Scarcity & POI Sea Beacons

### 5.1 Surface State Readability
* *Smooth `Concrete` / `Steel` / `Glass`:* Sleek specular highlight sheen—reads as slick footing and slide ramps.
* *Wet (`>= 0.3`):* Glossy dark wetness shader + active downward drips—reads as slick footing, charge conduction, and concrete primed for frost-crack.
* *Oiled (`>= 0.2`):* Slick rainbow-black film—reads as a melt-proof speed slide and an explosion hazard.
* *Frosted (`>= 0.3`):* Crystalline pale-blue ice glaze—reads as slick footing, defused oil, and broken wet circuits.

### 5.2 Scarce Resources & Relic Tier Tells
* **Scarce `Rubber`:** Deep matte charcoal, distinct from tan `Foam`, brown `Timber` and gray `Concrete`.
* **Scarce `Oil / Fuel`:** Banded fuel drums and glossy black oil seeps.
* **Relic World Chests (`chest_visual.gd`, `pickup.gd`, `pickups.gd`):**
  * **Physical Cel-Shaded Chests (No Glow Pillars or Floor Rings):** Imported opaque low-poly chests (`ChestV1/V2/V3.fbx` + `PolyPack_Main1.png`, `roughness = 0.85` to stay below the `0.91` leaf-scallop mask) inheriting the city's `CelEffect` color bands cleanly—with tier-distinct models and finishes:
    * **Common:** `ChestV1` warm weathered timber/iron.
    * **Uncommon:** `ChestV2` cool emerald-tinted chest.
    * **Rare:** `ChestV3` tall gilded chest + subtle close-range metallic glint (`<= 18 m`, no sky beam).
    * **Chaotic (Lunar):** `ChestV3` dark obsidian-violet chest + subtle violet-crimson emissive lock accent.
    * **Starter (`Bloody Burn`):** `ChestV2` warm ember-crimson chest resting openly on the Starter Pier tip plinth.
  * **Spaced Visible vs. Native-Dig Buried Mix (~2/3 Visible, ~1/3 Buried):** Visible chests enforce `>= 14 m` minimum separation (`1` chest per spot—no tight multi-relic clusters) and render lightweight static distant proxies out to `110 m` (`+20 m` fade margin, hidden when drowned). Buried chests sit physically inside POI-matched diggable SDF mounds (Sand/Rubble/Timber/Snow/Ice) with **zero** distant proxies and unlock as soon as the player siphons away the covering voxels.
  * **Two-Step Open & Opt-In Inspection:** Stepping within pickup reach (`2.2 m`) of an uncovered closed chest shows the center-bottom HUD `[E] Open` key reminder. Pressing `E` springs the hinged lid open (`~108°`), stops locator pings for that chest, and pops out a hovering relic emblem with a screen-constant, word-wrapped 3D **Title + one-line blurb** (`<= 6.0 m`, widened close-range look cone) while the HUD shows `[E] Take` within reach. Pressing `E` again claims the relic and leaves the empty chest open in the world; walking away leaves a Chaotic bargain safely untouched.

### 5.3 POI Pull Hierarchy — BotW "Gravity by Size" & Natural Atmospheric Cues (`poi_atmosphere.gd`)
Guidance follows *Breath of the Wild*'s **Gravity by Size**: macro skyline/silhouette → natural batched atmospheric cues spawned on `landmarks.laid` (independent of `40 m` chunk load) → recognizable POI shapes → mid-range `110 m` physical chest silhouettes & `65 m` contextual PEAK chest locator → close-up material tells. **No artificial glowing/shining VFX beacons** are placed on POIs (no neon pillars or sky beams).
* **Beacon Spire:** Towering `215–290 m` needle ringed by a high dark storm collar (`~900 m` range) with periodic lightning crown arcs (`2.5–5.0 s`), .
* **Floating Islands:** High sky silhouettes (`135–195 m`) ringed by drifting pale cloud/mist halos (`~800 m` range) and gleaming glass/steel undersides, pulling via scale, silhouette,.
* **Seawalls:** Monumental horizontal barrier wall spilling natural pale-cyan frost cascade mist downward (`~620 m` range).
* **Wrecked Freighters:** Tilted cargo hull silhouette + **natural dark charcoal/sooty-grey boiler smoke plume** (`~55–70 m` tall, readable out to `~700 m`, softly expanding and drifting downwind, with subtle warm furnace underglow on the lowest puffs above the boiler mouth). Spawned from `landmarks.plan` independent of `40 m` chunk streaming and permanently extinguished once the flood drowns the boiler (`flood.level > at.y + Landmark.CORE`).
* **Sunken Islands:** Terraced rubble, broken timber piers, driftwood ember smoke wisps (on 1/3 islands, `~450 m` range, extinguished when drowned), subtle shoreline surf mist (`~450 m` range), and bright yellow-tan `Foam` / charcoal `Rubber` pier trim.
* **Skyline Ruin Clusters:** Pale canyon mist pooled between dense urban ruins (`~580 m` range) adding atmospheric depth separation across distant city silhouettes.

---

## 6. Co-op Readability *(not built)*

Intent for when co-op exists: a downed teammate flare that cuts through storm whiteouts and night, a radial revive ring, and proximity voice muffled by squalls and walls.

---

## 7. Known Gaps

1. **Audio:** none at all (dusk siren, dawn cue, squall, debris and lightning warnings, material and reaction sounds).
2. **Nozzle tells** for the tank's dominant state.
3. **Toy and hazard VFX** (designed, not built).
4. **Surface tells:** frost-gelled oil matte override, charged rubber ripple, a finished night-water material.
5. **Distant chest readability** across storm fog has not been checked in play.
