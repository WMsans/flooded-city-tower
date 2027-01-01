# Weather Fronts, Harmful Night Flood & Night Structure

Detailed systems specification for **Flooded City Tower**'s five-night escalation, the **4 Flagship Fronts** (`Blizzard`, `Thunderstorm`, `Heatwave`, `Tempest`), **Telegraphed Squalls & Lulls**, **Uniform World-Wide Strength (No Altitude Scaling)**, and **Harmful Night Water**.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§4.1–4.3, §7)  
**Chemistry Dependency:** [elements-and-materials.md](elements-and-materials.md)  
**Engine Reference:** `game/run/weather.gd`, `game/run/storm_debris.gd`, `game/player/exposure.gd`, `game/behaviours/wind.gd`, `game/run/run_clock.gd`, `game/world/flood.gd`

---

## 1. Strategic Philosophy & Settled Decisions

With zero enemies and zero combat, **weather + height + the rising flood** create the core nightly tension. Every weather front follows *Breath of the Wild*–style multiplicative design:

* **4 Flagship Fronts (`Blizzard`, `Thunderstorm`, `Heatwave`, `Tempest`):** Each front creates unavoidable pressure that hooks directly into **what materials are around you, what you spray/build, what is under your feet, your body's chemistry (`ChemBody`), and which landmarks/geometry are nearby**. Every core material acts as a lifeline in at least one front and a trap in another.
* **World-Only Counterplay (Inert Tank Preserved):** Carrying hot, cold, or metallic matter inside the Siphon-Sprayer tank does *not* passively warm, cool, or attract lightning. All solutions happen in the world.
* **No Static AFK Shelters:** Every flagship front physically breaks or invalidates single-step static boxes through its own systemic rules—no artificial anti-camp cheats and no moving safe-eye gimmicks:
  * *Blizzard:* Hearth fuel burns out naturally (`Timber` → `Char`) and squalls snuff unshielded flames.
  * *Thunderstorm:* Player-neighborhood bolts crater H1–H4 roofs, degrade `Rubber` canopies (ignite strike 3, breach strike 4) and built `H5 Steel` rods (overload strike 3), and conduct shock down thick conductive skyscrapers into wet/metal alcove floors.
  * *Heatwave:* Open sky bakes continuously (no 2 m pace-reset), and Thermal Flares superheat the voxels around players (`65°C+` radiant ovens even under shade) while drying water rapidly and igniting dry flammables.
  * *Tempest:* Wind heading rotates `±90°–135°` between squalls (flanking static windbreaks) while driving angled wreckage that smashes H1–H2 cover in 1 hit and breaches H3–H4 in 2–3 hits.
* **Uniform Strength Everywhere (No Altitude Scaling):** Altitude scaling is removed completely so low/mid rooftops never become weather loopholes. **Night 1** runs a gentle introductory front at **`0.45×`** (`NIGHT1_SCALE`); **Nights 2–5** hit at full **`1.0×`** everywhere, making normal daytime play reliably fatal unless adapted.
* **No audio yet:** every warning is visual or camera shudder.
* **Telegraphed Squalls & Lulls:** Active fronts breathe in deterministic waves—**`15–20 s` intense squalls** separated by **`10–14 s` lulls** (with the final **`2.0 s`** reporting `telegraph`, plus **`2.0 s`** blue static crackles before lightning strikes and **`1.2 s`** impact rings before angled Tempest wreckage).

---

*Superseded:* the earlier eight-front design (Surge, Fog, Downpour, Storm Debris, Cyclone and the altitude squeeze) is gone. Storm Debris and Cyclone merged into Tempest, and Downpour became part of Thunderstorm.

---

## 2. Night Lifecycle

1. **Midday Forecast (`DAY` progress ≥ 50%):** Tonight's seeded front(s) and initial wind heading appear unmistakably on the horizon from Day 1 onward, giving ~2:30 of daylight + ~1:00 of Dusk to choose a survival plan and gather materials/elements.
2. **Dusk Ramp (`DUSK`, ~1:00):** Weather ramps smoothly from `0% → 100%` of tonight's scale (`0.45×` Night 1, `1.0×` Nights 2–5) while the sky darkens. Water remains navigable until `NIGHT` begins.
3. **Night Siege (`NIGHT`, ~2:30):** Full weather squall/lull cycle + **Permanent Flood Rise** (completing over the first ~83% of the night, `RunClock.RISE_SHARE`) + **Harmful Night Water**.
4. **Dawn Calm (`DAWN`):** Weather clears, sea calms back to navigable water at its new permanent height, living players reset to `100 HP` with exposure cleared, fresh buoyant `Foam`/`Timber` flotsam washes up, and downed co-op teammates wake near the squad (empty tank).

---

## 3. The Four Flagship Fronts

All values below are at **`1.0×`** intensity (Nights 2–5). Night 1 scales rates, forces, and direct damage by **`0.45×`** (lengthening fill times by `~2.2×` and lightning intervals to `15 s` lull / `10 s` squall).

### 3.1 Blizzard (`&"cold"`)
* **Core Threat:** Relentless ambient chill everywhere + wind-driven freezing squalls + cold-conductive footing + squall fire-quenching.
* **Exposure Rules (`exposure.gd`):**
  * **Relief:** Live fire (`burning` or `temperature >= 250°C`, a lit brazier, campfire or ship boiler toy, burning `Timber`/`Char`, a lava pool, or Joule-heated charged steel) within **`6.0 m`** halts chill and drains Frost in **`3.0 s`**.
  * **Buildup (without heat):** Base lull fill **`20.0 s`**; exposed squall **`2.0×`** (`10.0 s`; windbreak cuts squall back to `1.0×`); wet body (`wet > 0.3`) **`2.0×`**; bare conductive footing (`Steel`, `Rusted Steel`, `Ice`, `Snow`, `Permafrost`) **`1.5×`**; insulating footing (`Foam`, `Rubber`, `Timber`) **`0.65×`** (effective rate capped at `5.0 s` minimum freeze time).
* **World Chemistry & Anti-AFK:**
  * Chills wet surfaces and open water across the `40×40 m` patch box at full intensity (`COLD_RATE = 14.0`), forging wet `Rubble`/`Sand` into `Permafrost (H3)` and frost-cracking wet concrete.
  * **Squall Fire Quenching:** During squalls, unroofed AND unsheltered burning voxels near players are hit with cold drafts (`-25°C`, `frost: 0.45`), extinguishing open fires while sparing sheltered hearths. Unsheltered braziers and campfire toys are also snuffed after a 2 s grace; the ship boiler is windproof.
  * **Fuel Burn-Out:** `Timber` (`12 s`) → `Char` (`20 s`) burns out naturally, forbidding AFK camping and requiring active stoking/foraging, torch-hopping, or sprints to a boiler or lava pool.

### 3.2 Thunderstorm (`&"thunder"`)
* **Core Threat:** Full Downpour rain soaking walls and exposed players + player-neighborhood targeted lightning that craters roofs, electrifies connected Steel/wet floors, degrades Rubber/built Steel rods, and detonates Oil.
* **Downpour Rules:**
  * Soaks sky-facing terrain at **`RAIN_RATE = 4.5`** (immediately slicking climb walls, turning `Rubble`/`Sand` to `Sludge`, dousing open flames unless roofed or `Oil`-waterproofed).
  * Directly wets unroofed, non-oiled players at `0.28/s` so exposed players are soaked in ~2 s.
* **Per-Player Local Targeting (`9.0 s` lull / `5.5 s` squall; `2.0 s` crackle telegraph + local `CameraFeel` shudder):**
  1. **Priority 1 — Built Sacrificial Steel Rod (`4–15 m` horizontal, `>= 2 m` taller than player):** Reliably diverts bolts to sky-exposed player-built (`city.built`) `Steel` or `Rusted Steel` spires—preventing neighboring city skyscrapers from giving free passive immunity.
  2. **Priority 2 — Player's Own Roof / Perch / Body:** If roofed, targets the sky-top of that column whenever it is `Rubber`, `Steel`, `Rusted Steel`, `Fuel`, soaked (`wet >= 0.3`), or oiled (`oil >= 0.2`). If unroofed, targets wet/oiled players or players standing on conductive/oiled ground.
  3. **Priority 3 — Fallback (`5–14 m`):** Nearest conducting/oiled/fuel surface when standing on dry non-conductive ground.
* **Toys:** A strike charges any rubber bumper toy within `9 m`.
* **Impact, Degradation & Conduction:**
  * **`Mat.RUBBER`:** Absorbs shock (`0` player damage) and charges into a `16 m` catapult pad; **strike 3** on the same `2 m` cluster ignites (`400°C`), **strike 4+** breaches (`dig_sphere` `1.5 m`).
  * **`Mat.STEEL` / `Mat.RUSTED_STEEL`:** Stamps `charge = 1.0` (`2.0 m` radius) through connected steel and wet floors; `Rusted Steel` craters (`1.2 m`) every strike; player-built `Pure Steel` rods **overload and blow apart on strike 3+** (`dig_sphere` `1.5 m`, power 5).
  * **Other H1–H4 surfaces:** Sparks `charge = 1.0` (instantly detonating any `Oil`/`Fuel` via voxel chemistry) and carves a **`2.0 m`** structural crater (`dig_sphere`).
  * **Player Damage (0 on `Mat.RUBBER` footing):** **`55 HP`** direct (`<= 2.0 m`); **`22 HP`** + `charged` pulse (`<= 9.0 m` on Steel or unfrozen wet floor, broken by `frost > 0.5`).
  * **Thick-Building Vertical Conduction:** Strikes on a conductive sky-top directly over a roofed player (`<= 5.0 m` horizontal, `> 2.0 m` above) conduct a **`22 HP` `PULSE`** + `charge = 1.0` down into a conducting alcove floor unless insulated with `Rubber`, dry non-conductors, or `Frost`.

### 3.3 Heatwave (`&"heat"`)
* **Core Threat:** Continuous open-sky scorching + Thermal Flares that superheat actual terrain voxels around players into radiant ovens and ignite dry flammables.
* **Exposure Rules (`exposure.gd`):**
  * **Cooling Relief (drains Scorch in `3.5 s`):** Wet body (`wet > 0.3`), standing on `Ice`/`Snow` or wet footing (`wet >= 0.3`), or within **`6.0 m`** of an actively cooling cryo tank or ice core toy, or a cold voxel (`temperature <= 0°C` or `frost >= 0.4`).
  * **Radiant Oven (`floor_temp >= 65°C`):** Shade no longer helps—Scorch fills in **`12.0 s`** even under a roof until you cool the surface/yourself or hop to fresh cool ground.
  * **Shaded (`roofed` and `floor_temp < 65°C`):** Drains slowly (`8.0 s`) in lulls (rewarding shade-hopping and shade roofs between flares); builds slowly (`28.0 s`) during flares while the floor heats toward `65°C+`.
  * **Open Sky (continuous even while moving):** **`20.0 s`** lull / **`11.0 s`** flare; heat-retaining stone/metal (`Steel`, `Concrete`, `Brick`, `Rock`, etc.) **`1.35×`** faster; insulating `Foam` **`0.7×`** slower.
* **World Chemistry & Anti-AFK:**
  * Rapidly dries sky-facing terrain (`DRY_RATE = 14.0`) and accelerates `ChemBody` drying (`2.5×`) during flares.
  * **Flare Voxel Superheating:** During flares, warms a `5.0 m` zone around each player toward `160°C` (`direction = +1`, even under roofs), turning static stone/steel shelters into `65°C+` ovens in `~4–6 s`—**sparing players near an actively cooling cryo tank or ice core toy** while still melting player-sprayed `Ice`/`Snow` elsewhere. Also pulses periodic ignition heat (`260°C`) onto nearby dry exposed flammables (`Timber`, `Overgrowth`, `Foliage`, `Fuel`).

### 3.4 Tempest (`&"tempest"`)
* **Core Threat:** Fierce **rotating directional gale** + **player-biased, wind-driven angled wreckage** that flanks static windbreaks, strips climbers off windward walls, and breaches weak roofs and walls.
* **Rotating Heading:** At the end of each squall, deterministically rotates target heading **`±90°–135°`**, smoothly slewing `heading` at `25°/s` during the lull so swirling wind motes and sky shear telegraph the new windward face before the next squall hits.
* **Gale Push (`GUST = 2800.0 N/m²`, `LULL_GUST = 0.25`):**
  * Full squall applies **`24.5 m/s²`** to unsheltered players—exceeding `ClimbController.WIND_STRIP_ACCEL` (`18.0 m/s²`) to rip exposed windward climbers off walls and producing **`~12.25 m/s`** horizontal drift (overpowering `8.0 m/s` sprint).
  * Solid terrain within `12.0 m` upwind (`WindCone.sheltered`) cuts wind push to `0.05×` until the next heading rotation.
  * Deflects sprayed shots downwind, fans fires aggressively downwind, and shoves/capsizes unballasted rafts unless leeward-sheltered, ballasted (`Concrete`/`Steel`), or magnet-anchored (`Charged Steel`).
* **Wind-Driven Angled Wreckage (`storm_debris.gd`):**
  * **`2.2 / s`** per player in squalls (`0.15 / s` in lulls); **50% of squall hits target `0–6 m`** around each player, **50% target `6–18 m`**.
  * Streaks in along `fall_dir = (Vector3.DOWN * 1.4 + heading).normalized()` (~35° slant), striking **both roofs AND windward walls/overhangs** after a `1.2 s` surface-aligned telegraph ring.
  * **Hardness Breaching (`BALL = 1.15 m`):** H1–H2 smashed in **1 hit**; H3–H4 cracks to `Broken Concrete` on hit **2** and breaches on hit **3**; H5 `Pure Steel` holds intact (countered on Nights 4–5 by paired Thunderstorm/Heatwave/Blizzard).
  * Direct unshielded hit (`<= 1.5 m`) deals **`30 HP`** + releases climb + **`12 m/s`** downwind knockback.

---

## 4. Harmful Night Water & Raft Erosion

Daytime sea water is safe and navigable (`0` damage, supports floating rafts and breaks any fall). Strictly during `NIGHT` (reverting cleanly at `DAWN`), the rising flood turns hostile:

* **Swimmer Damage:** **`14 HP/s`** (`~7.1 s` lethality from `100 HP`).
* **Storm Chop & Submerged-Surface Hull Erosion:** Ramps from **`×1` at nightfall to `×4` by three quarters of the night** across every submerged buoyant voxel of a floating raft (static sprayed terrain is untouched):
  * `Sea-Ice` crusts melt in **`~10 s`** (`~25 s` by day).
  * `Foam (H1)` dissolves fast (`~25 s` for a typical day raft).
  * `Timber (H2)` dissolves slowly (`~75 s`).
  * `Rubber (H2, Scarce)` erodes at a quarter of Timber's rate (buys emergency time, still sinks before Dawn even at `MAX_RAFT_VOLUME = 120 m³`).

---

## 5. 5-Night Schedule & Compatibility Matrix

### 5.1 Progression Curve (Seeded per Run)
| Night | Composition | Intensity | Design Purpose |
|---|---|---:|---|
| **Night 1** | **1 Flagship Front** (any of the 4) | **`0.45×`** | Gentle intro alongside first Harmful Flood Rise—immediately teaches midday forecast reading and night counterplay. |
| **Night 2** | **1 Flagship Front** (≠ Night 1) | **`1.0×`** | First lethal single-front test—normal daytime play fails; demands active material/spatial counterplay. |
| **Night 3** | **1 Flagship Front** (≠ Night 2) | **`1.0×`** | Full-strength front as conventional city rooftops finish submerging around Day 3. |
| **Night 4** | **2 Compatible Flagship Fronts** (≥ 1 ≠ Night 3) | **`1.0×`** | High-altitude dual-front dilemma atop player towers, Floating Islands, and the Beacon Spire. |
| **Night 5** | **2 Compatible Flagship Fronts** (≠ Night 4 pair) | **`1.0×`** | Climax dual-front survival test before Dawn 6 rescue. |

### 5.2 Compatibility Matrix (`✓` Allowed · `✗` Forbidden)
| | **Blizzard** | **Thunderstorm** | **Heatwave** | **Tempest** |
|---|:---:|:---:|:---:|:---:|
| **Blizzard (`&"cold"`)** | — | ✓ | **✗** | ✓ |
| **Thunderstorm (`&"thunder"`)** | ✓ | — | **✗** | ✓ |
| **Heatwave (`&"heat"`)** | **✗** | **✗** | — | ✓ |
| **Tempest (`&"tempest"`)** | ✓ | ✓ | ✓ | — |
