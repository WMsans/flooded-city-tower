# Diegetic World Readability & Audio-Visual Feedback

Zero-tutorial visual, audio, and minimal-HUD communication contract for **Flooded City Tower**—ensuring every element, surface rule, weather front, squall telegraph, scarce resource, relic tier, and co-op rescue state is readable directly in the world on first sight.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§2, §10)  
**System Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md), [relics.md](relics.md), [archipelago-and-pois.md](archipelago-and-pois.md), [balancing-and-pacing.md](balancing-and-pacing.md)  
**Engine Reference:** `game/ui/hud.gd`, `game/look/atmosphere/atmosphere_director.gd`, `game/look/atmosphere/weather_profile.gd`, `game/look/atmosphere/atmosphere_effect.gd`, `game/look/atmosphere/local_weather_fx.gd`, `game/look/atmosphere/poi_atmosphere.gd`, `game/look/sky_backdrop.gdshader`, `game/look/voxel_flames.gd`, `game/look/underwater.gd`

---

## 1. Zero-Tutorial UI Split (Minimal HUD vs. Diegetic World)

The game strictly forbids tutorials, popup tips, recipe compendiums, countdown clocks, minimaps, and inventory/mode screens. Information lives on the HUD **only** when the player cannot read it reliably from the 3D world:

### 1.1 Minimal HUD (`hud.gd`)
| Element | Screen Placement | Behavior & Visibility |
|---|---|---|
| **Health Bar** | Bottom-left | Cream-rimmed deep-teal bar with zero numbers: flat lime remaining effective health on the left, flat right-side affliction segments with repeated icons for crimson **Fall**, slate **Bruise**, purple **Poison**, orange-red **Burn** (flame), amber **Scorch** (sun), icy-cyan **Frost** (wounds plus `cold * 100`), deep-blue **Flood** and yellow **Shock**; pulses red below `25` effective HP and flashes white as Dawn clears them all. |
| **Storage Bar & Chemistry Badges** | Bottom-left (badges row directly above the bar) | Cream-rimmed deep-teal bar with flat sorted material fills (`amount / capacity`), cream capacity tick marks (`3–11` with `Deep Tank`), and a pooled row of cream rounded-square chemistry tiles (`fire`, `wet`, `oil`, `frost`, `charge`) across held materials. |
| **Relic Row & Pickup Toast** | Top-left (`×N` tags) & Top-center (`3.0 s` paper toast) | Tier-colored paper relic tags + a banded paper toast on pickup, all set in Daruma Drop One. |
| **Exposure & Hazard Vignettes** | Screen edges | Crystalline blue frost rim (Cold Snap Frost), rippling ochre shimmer (Heatwave Scorch), dark caustic pulse (Harmful Night Water), fiery edge flicker (Burning body), electric blue flash (Shock). Lingering wounds keep a tint too; burn and shock stay faint (`0.2`) once the cause is gone. |
| **Chest Locator** | Bottom-right (contextual, hidden when quiet) | Borderless PEAK cream chest glyph + 1–3 chunky flat signal arcs driven by `UiJuice` / `UiFeedback` / `UiSpring` (visual only, no sound). Pings faster/stronger when moving or looking toward any unopened chest within `65 m`, shifts to warm gold/orange pinpoint within `8 m`, and vanishes when moving away or once opened. |
| **Contextual Key Reminders** | Center-bottom (contextual, hidden when quiet) | Bottom-up wrapping PEAK cream keycaps + short Daruma verb labels driven by `UiSpring` / `UiJuice` / `UiFeedback` (`E` Open/Take near chests, `Ctrl` Climb Down at drop-offs, `Space` Climb facing steep walls, and `Shift` Lunge / `Space` Jump Off / `Ctrl` Drop while climbing). Wraps upward into centered rows inside the safe lane clearing `BarStack`. |
| **End Card** | Full-screen overlay | Paper scouting-report card with dark-brown text and an outcome-tinted ribbon over a dark scrim, set in Daruma Drop One. |

### 1.2 Strictly Forbidden on HUD
* No numeric Day/Dusk/Night countdown clock (sun arc, sky warmth, Dusk siren, and horizon fronts communicate time).
* No minimap, compass bar, or floating distant POI waypoint icons (layered horizon landmarks, natural smoke/frost plumes, and live elemental sources orient players organically).
* No crafting/chemistry recipe UI, no material picker, no tutorial text banners.

---

## 2. Diegetic Sprayer & Tank Readability (1st- & 3rd-Person)

Both the local player (first-person nozzle) and co-op teammates (third-person tank/nozzle silhouette) can read what live element someone is carrying at a glance:

| Dominant Carried State | Nozzle / Tank Visual Tell | Subtle Ambient / Spray Audio |
|---|---|---|
| **Fire / Hot (`>= 200°C` / burning)** | Glowing ember intake rim + rising orange sparks/heat shimmer | Soft furnace crackle; roaring whoosh on spray |
| **Frost (`>= 0.3`)** | Frosted pale-cyan nozzle condensation + drifting ice motes | Crisp crystalline chime / cold hiss |
| **Charge (`>= 0.3`)** | Tiny jumping electric-blue arcs along metal nozzle collar | Quiet high-voltage hum / sharp snap on spray |
| **Oil (`>= 0.2`)** | Glossy dark-iridescent sheen + slow heavy black drips | Thick viscous glug |
| **Water / Wet (`>= 0.3`)** | Clean mist spray + bright turquoise droplets | Pressurized water rush |
| **Mixed-Tank Combo** | Alternating projectile trail colors & sparks reflect the deterministic newest-layer LIFO draw | Layered impact reactions teach mixed-tank combos instantly |

---

## 3. Time-of-Day, Sky Clouds & Midday Weather Horizon (`atmosphere_director.gd` & `sky_backdrop.gdshader`)

### 3.1 Diegetic Clock (No On-Screen Timer)
* **Day (`0:00–2:30`):** Bright high coastal sun, crisp turquoise sea, clean blue sky, 2-layer painterly cloud canopy with 4-stop BotW shading, and subtle cool-luminous 3-band aerial air.
* **Midday (`2:30` into Day):** Subtle distant low horn/wind shift + tonight's weather bank(s) rise unmistakably inside the **upwind horizon** sky dome (`slot0` / `slot1` in `sky_backdrop.gdshader`), building steadily as Dusk nears.
* **Dusk (`5:00–6:00`):** Deep amber-violet sunset, peak Henyey-Greenstein Mie sun halo (`g = 0.8`), HDR `YFog` horizon warmth, unmistakable **coastal warning siren** at Dusk start, rising ocean swell, and `WeatherProfile` atmosphere/FX ramping `0% → 100%`.
* **Night (`6:00–8:30`):** Dark storm sky, churning Harmful Night Water, active squall/lull audio-visual cycles, global rain wetness gleaming on smooth/terrain surfaces, and audible rising flood surge.
* **Dawn (`8:30`):** Warm golden sunbreak chord with luminous HDR `YFog` (`> 1.0`), clouds part, water calms instantaneously back to turquoise, and Health Bar flashes full `100 HP`.

### 3.2 All 8 Midday Horizon Forecast Signatures (`sky_backdrop.gdshader`)
Every front has a unique, colorblind-friendly **silhouette bank + tint**, rendered directly inside the sky dome anchored **upwind** (`-weather.heading`) so players can read incoming direction straight from the sky:

| Front | Role | Sky-Dome Forecast Signature | Sky Tint |
|---|---|---|---|
| **Cold Snap** | Shelter | Luminous pale glacial cloud wall + crisp horizon mist band | Pale glacial cyan `(0.72, 0.86, 0.98)` |
| **Storm Debris** | Shelter | Heavy dark umber-slate ash bank with slanted fall streaks | Slate-amber `(0.32, 0.24, 0.18)` |
| **Cyclone** | Shelter | Sheared diagonal wind-swept ochre-cream mid-sky streaks | Dusty ochre-cream `(0.86, 0.76, 0.58)` |
| **Surge** | Relocate | Churning deep toxic-teal vapor wall rolling along the sea line | Deep toxic teal `(0.12, 0.38, 0.40)` |
| **Thunderstorm** | Relocate | Towering dark bruised anvil + periodic sheet-lightning pulses | Deep storm violet `(0.16, 0.19, 0.30)` |
| **Heatwave** | Relocate | Wide blistering golden-amber haze dome thinning overhead cloud cover | Blistering amber `(1.0, 0.70, 0.30)` |
| **Downpour** | Modifier | Flat low dark slate deck + vertical rain curtain touching the sea | Cold storm slate `(0.30, 0.38, 0.48)` |
| **Fog** | Modifier | Level pearl-grey/white opaque mist bank swallowing the sea line | Pale mist gray `(0.86, 0.88, 0.90)` |

*When two fronts pair on Nights 3–5, both banks stand cleanly side-by-side at `±22°` around `-weather.heading` with tightened order-independent blending.*

### 3.3 Post-Cel Atmospheric Pass (`atmosphere_effect.gd` & `atmosphere.glsl`)
* Runs in the `WorldEnvironment` compositor **after** `CelEffect` and **before** `VoxelSceneColorEffect` so flood water reflects and refracts the atmospherically fogged skyline.
* Combines 3-band BotW aerial fog (`fog_inner`, `fog_scatter`, `fog_world`), flood-anchored HDR vertical mist (`YFog`), Henyey-Greenstein Mie forward sun scatter, scrolling world-XZ cloud shadows on upward faces, and optional foreground-guarded heat shimmer (`<= 3 px`).
* Paired with `atmo_rain_wetness`, `atmo_hemi_sky`, `atmo_hemi_ground`, and `atmo_cloud_shadow_params` shader globals so terrain, water, and soft particles share one unified lighting/fog contract. Under-roof shelter (`WeatherShelter`) suppresses rain/snow overhead and leeward pockets stay visibly calmer.

---

## 4. Unmistakable Hazard, Squall & Reaction Telegraphs

Every physical hazard uses a distinct, non-overlapping visual and audio signature so players always react fairly—even in Solo Permadeath:

| Event / State | Visual Tell | Audio Tell | Critical Contrast |
|---|---|---|---|
| **Safe Steam Geyser** *(Water + Fire, 0 dmg)* | **Bright clean white** billowing updraft column with upward swirling rings | Buoyant airy rush / soft hiss | Never confused with Surge Flood-Steam. |
| **Surge Flood-Steam** *(Relocate, 10 HP/s)* | **Dark charcoal-red** dense boiling vapor flecked with scalding orange embers rising from below | Angry pressurized kettle roar + sizzle | Visually screams "lethal—get out!" |
| **Daytime Sea vs. Harmful Night Water** | **Day:** calm bright turquoise. **Night:** churning dark ink-indigo chop with glowing caustic teal/amber froth + rising bubbles around eroding hulls | **Day:** gentle coastal lap. **Night:** heavy storm surf rumble + acid-fizz crackle on eroding `Foam`/`Timber` hulls | Unmistakable instant phase shift at Nightfall and Dawn. |
| **Cyclone Squall** *(2.0 s telegraph)* | Sweeping wind motes, sheared dust streaks, and elevated cloud drift crossing ledges before force hits; leeward safe zones stay visually calm via `WeatherShelter` | Rising tonal wind howl peaking right as gust slams | Clearly shows safe leeward shelter pockets! |
| **Storm Debris Barrage** *(1.2 s telegraph)* | Dark circular sky-shadows expanding rapidly on roofs/ground (`debris_vfx.gd`) + tumbling debris silhouettes and drifting ash overhead | Sharp descending whistle → thunderous crunch (solid clang on H5 Steel; shattering crack on H1–H3) | Lets exposed players dive under cover or dodge. |
| **Thunderstorm Strike** *(2.0 s telegraph)* | Tall vertical blue-white static arcs + crackling sparks climbing the exact highest targeted Steel/wet point (`lightning_bolt.gd`), plus brief sky/water/ambient flash pulse | Rising electric whine & Geiger-like snap → deafening thunderclap | Gives a fair 2 s window to leap off charged roofs or slap down Rubber. |
| **Oil Explosion** *(0.4 s Fire / 0 s Spark)* | Sharp flaring orange-white sizzle & swelling hiss on Fire; instant blinding blue-orange flash on Spark | Rapid rising hiss (`0.4 s`) → booming shockwave | Distinct from calm crackling `Timber`/`Char` hearth fire. |
| **Gelled Oil (Frost-Defused)** | Glossy black-iridescent oil turns **dull matte pale-slate with white rime crust** | Muted frosty crunch | Immediately tells players the oiled floor is safe from sparks until thawed. |
| **Charged Rubber Pad** | Matte charcoal Rubber arcs with vibrant electric cyan-white surface ripples & bouncy pulse | Hum + punchy elastic *TWANG* on launch | Clearly separates normal bounce (`6–8 m`) from super-catapult (`14–18 m`). |
| **Magnetic Charged Steel** | Charged steel hums with subtle violet-blue field rings pulling floating metallic dust/sparks inward | Deep low electromagnetic thrum | Signals both pull reach (~9 m) and barefoot shock danger. |

---

## 5. Surface States, Material Scarcity & POI Sea Beacons

### 5.1 Surface State Readability
* *Smooth `Concrete` / `Steel` / `Glass`:* Sleek specular highlight sheen—reads as slick footing and slide ramps.
* *Wet (`>= 0.3`):* Glossy dark wetness shader + active downward drips—reads as slick footing, charge conduction, and concrete primed for frost-crack.
* *Oiled (`>= 0.2`):* Slick rainbow-black film—reads as a melt-proof speed slide and an explosion hazard.
* *Frosted (`>= 0.3`):* Crystalline pale-blue ice glaze—reads as slick footing, defused oil, and broken wet circuits.

### 5.2 Scarce Resources & Relic Tier Tells
* **Scarce `Rubber`:** Distinct deep matte charcoal with ribbed industrial tire/fender treads (visually pops against bright tan `Foam`, warm brown `Timber`, and gray `Concrete`); distinct muffled *boing-thud* when walked or jumped on.
* **Scarce `Oil / Fuel`:** Bold weathered crimson-and-hazard-band cylinders (`Mat.FUEL` drums) and glossy black-iridescent open pools on Freighter decks.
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
* **Beacon Spire:** Towering `215–290 m` needle ringed by a high dark storm collar (`~900 m` range) with periodic lightning crown arcs (`2.5–5.0 s`), plus upper-crown apex relics revealing at `160 m`.
* **Floating Islands:** High sky silhouettes (`135–195 m`) ringed by drifting pale cloud/mist halos (`~800 m` range) and gleaming glass/steel undersides, pulling via scale, silhouette, and summit apex relic reveals.
* **Fractured Seawalls / Cryo-Vaults:** Monumental horizontal barrier wall spilling natural pale-cyan frost cascade mist downward (`~620 m` range), with upper-bastion apex relics visible at `160 m`.
* **Smoldering Freighters:** Tilted cargo hull silhouette + **natural dark charcoal/sooty-grey boiler smoke plume** (`~55–70 m` tall, readable out to `~700 m`, softly expanding and drifting downwind, with subtle warm furnace underglow on the lowest puffs above the boiler mouth). Spawned from `landmarks.plan` independent of `40 m` chunk streaming and permanently extinguished once the flood drowns the boiler (`flood.level > at.y + Landmark.CORE`).
* **Sunken Islands:** Terraced rubble, broken timber piers, driftwood ember smoke wisps (on 1/3 islands, `~450 m` range, extinguished when drowned), subtle shoreline surf mist (`~450 m` range), and bright yellow-tan `Foam` / charcoal `Rubber` pier trim.
* **Skyline Ruin Clusters:** Pale canyon mist pooled between dense urban ruins (`~580 m` range) adding atmospheric depth separation across distant city silhouettes.

---

## 6. Co-op Party & Rescue Readability

* **Downed Teammate Beacon:** A downed squadmate emits a pulsing high-contrast **amber-white distress flare & silhouette ring** that cuts cleanly through **Fog**, **Cold Snap** whiteouts, and **Night** darkness so teammates can organize heroic Foam-raft catches and revives over proximity voice.
* **Revive Progress:** Holding `E` near a downed teammate renders a clean diegetic radial progress ring (`3.0 s`) directly over them with rising rescue-chime audio.
* **Proximity Voice Space:** Natural 3D distance attenuation (slightly muffled in heavy Cyclone/Thunderstorm squalls or thick walls) reinforces sticking together in **Fog** and loud *Overcooked*-style callouts across shared rafts.

---

## 7. Implementation Deltas vs. Current Codebase

1. **Unified Atmosphere Shipped:** `AtmosphereDirector`, `AtmosphereState`, `WeatherProfile`, `AtmosphereEffect` (`atmosphere.glsl` + `atmosphere_fog.gdshaderinc`), sky-dome clouds & paired upwind forecasts (`sky_backdrop.gdshader`), `WeatherShelter`, `LocalWeatherFx`, `PoiAtmosphere`, and global rain wetness are active in `main.tscn`. Legacy `sky.gd` and `game/look/weather/` have been removed.
2. **`hud.gd`:** Add clean Health Bar and screen-edge thermal/hazard vignettes.
3. **`pickup.gd` / `pickups.gd`:** Verify distant chest silhouette readability across active `fog`/`heat`/`cold` nights.
4. **Nozzle & Surface Shaders / VFX:** Add first- and third-person sprayer nozzle elemental motes/audio for dominant tank state, Frost-gelled matte Oil visual override, Charged Rubber electric-ripple shader, safe white Steam Geyser VFX, and Daytime Turquoise → Night Indigo-Caustic flood material shift (`flood_material.tres`).
5. **Audio Telegraph Bank:** Add distinct spatial SFX for Dusk siren, Dawn sunbreak, Cyclone 2 s howl, Storm Debris 1.2 s whistle, Thunderstorm 2 s static rise, Oil 0.4 s sizzle fuse, and night-water hull erosion fizz.
