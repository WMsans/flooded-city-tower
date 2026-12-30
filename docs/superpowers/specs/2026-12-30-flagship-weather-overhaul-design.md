# Flagship Night Weather Overhaul — Design Spec

**Date:** 2026-12-30  
**Status:** Approved  
**Scope:** Night weather fronts (`game/run/weather.gd`, `game/player/exposure.gd`, `game/behaviours/wind.gd`, `game/run/storm_debris.gd`, `game/player/siphon_sprayer.gd`, `game/look/atmosphere/*`, `game/world/sea_ice.gd`, `game/ui/hud.gd`, and syncing `docs/design-docs/weather-and-nights.md`, `balancing-and-pacing.md`, `flooded_city_tower_gdd.md`).

---

## 1. Intent & The Why

In playtests, players continued doing normal daytime exploration at night and often **did not even notice a weather hazard existed**. Code inspection revealed four root causes working together:

1. **Night 1 had zero weather**, teaching players on their first cycle that night is just darker day.
2. **Altitude scaling (`0.1×` at the waterline → `1.0×` at `+80 m`) gutted Nights 2–3**, turning `Fog` sight into `250 m`, `Downpour` soaking into `~160 s`, and `Cyclone` gusts into a light breeze on low/mid rooftops.
3. **Accidental mechanical bypasses defanged each front**: pacing `2 m` reset Heatwave's `3 s` linger timer; `Thunderstorm`'s `30 m` global-highest scan hit taller neighboring skyscrapers instead of the player; `Storm Debris` scattered `1.5/s` across `1256 m²` and rarely touched exposed players; `Cyclone` max drift (`3.9 m/s`) was slower than walking (`5.0 m/s`) and never reached `ClimbController.WIND_STRIP_ACCEL` (`18.0 m/s²`).
4. **Static shelter fronts invited AFK box-sitting**: even if tuned louder, a fixed-direction Cyclone or passive roof front lets a player build one wall/box at dusk and wait `2:30` for Dawn—producing zero multiplicative gameplay.

**Goal:** Turn night weather into *Breath of the Wild*–style multiplicative environmental challenges where:
- Unavoidable pressure forces players to immediately read **what materials are around them, what they can spray/build, what's under their feet, and where they are in the city**—with multiple valid systemic answers per front.
- **Night 1** introduces a gentle weather hazard (roughly today's difficulty) so players learn night changes the rules from their first cycle.
- **Night 2 onward**, continuing normal daytime play is reliably fatal—and **every front physically breaks or invalidates static AFK shelters** through its own rules (no artificial anti-camp timers or separate night objectives).

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Four unmistakable flagship fronts** (`Blizzard`, `Thunderstorm`, `Heatwave`, `Tempest`) where every core material in the game acts as a lifeline in at least one front and a trap in another.
- **Uniform world-wide strength (no altitude scaling):** `NIGHT1_SCALE = 0.45` on Night 1, `1.0` everywhere on Nights 2–5.
- **World-only counterplay (inert tank preserved):** Carrying hot, frosted, or metallic matter inside the Siphon-Sprayer tank does *not* passively warm, cool, or attract lightning. All counterplay lives in sprayed builds, footing/cover materials, body chemistry (`ChemBody`), and spatial positioning/landmarks.
- **Self-invalidating static shelters:** Every front breaks single-step AFK camping purely via physical/chemical rules (fuel burn-out & squall flame-quenching, rotating gale + angled breaching wreckage, player-neighborhood roof-cratering + conductive lightning, voxel-superheating flares).
- **Immediate tactile & visual legibility:** Players feel and read the storm within seconds through world VFX, exposure vignettes, camera buffet/telegraphs, and immediate material reactions—zero tutorial popups.

### Non-Goals
- No daytime or regional biome weather system (night fronts only).
- No Tank-as-Gear passive interactions.
- No moving safe-eye zones or night-only objective loops.
- No bulk voxel snow-layer deposition, uncontrolled city-wide wildfires, persistent rigid-body debris piles, or `dk_voxel` C++ chemistry rewrites.
- **No automated tests** (per repository `AGENTS.md` rule).

### Anti-Goals (Failure Modes to Prevent)
- **2:30 AFK shelter:** Building one static wall, roof, or shade box at dusk and doing nothing until Dawn.
- **Accidental bypass:** Defeating a front by pacing in place, standing near a taller skyscraper, or staying low near the flood.
- **Cheap zero-telegraph death:** Killing a player without readable lead-in (`TELEGRAPH` / crackle / shadow / rising exposure) and multiple accessible material/spatial counters.

---

## 3. Approaches Considered

### Approach A: 4 Flagship Fronts — Systemic Rules on Existing Chemistry *(Selected)*
Trim from 8 fronts down to **4 pure flagship fronts**: `Blizzard` (`&"cold"`), `Thunderstorm` (`&"thunder"`), `Heatwave` (`&"heat"`), and `Tempest` (`&"tempest"`, merging Cyclone + Storm Debris). Drop standalone `Rain` (baked into `Thunderstorm`), standalone `Surge` (every night already has the rising Harmful Night Flood), and standalone `Fog`. Remove altitude scaling completely (`0.45×` Night 1, `1.0×` Nights 2–5). Implement all anti-AFK and material-reactivity rules cleanly in GDScript atop existing `dk_voxel` chemistry fields and `city.built` tracking.
- *Why selected:* Tightest, highest-identity roster; playtesters see all 4 fronts early enough to build real systemic mastery; zero C++ or FPS risk; every material shines as both lifeline and hazard.

### Approach B: 4 Flagship Fronts + Heavy World-Mutation Pass *(Rejected)*
Same 4 fronts plus bulk voxel snow-crust dumping, city-wide wildfire ignition, persistent dynamic `RigidBody3D` debris chunks, and skyscraper-wide charge sweeps.
- *Trade-off:* High spectacle, but severe FPS/chunk-meshing risk and visual noise that obscures clean cause-and-effect.

### Approach C: 5 Flagship Fronts (Approach A + Dedicated `Surge`) *(Rejected)*
Keep `Surge` as a 5th standalone front (`1.5×` flood rise + boiling 18 m flood band).
- *Trade-off:* Strong early vertical urgency, but weakens on Nights 4–5 once players live atop high Floating Islands and the Beacon Spire, where it ceases to pose a material puzzle.

---

## 4. Roster, 5-Night Schedule & Intensity Model

### 4.1 Flagship Front IDs & Compatibility
- **`Weather.FRONTS`:** `[&"cold", &"thunder", &"heat", &"tempest"]`
  - Display / Creative UI names: `Cold` (Blizzard), `Thunder` (Thunderstorm), `Heat` (Heatwave), `Tempest`.
- **Removed IDs:** `&"wind"`, `&"debris"`, `&"rain"`, `&"fog"`, `&"surge"`.
  - `RunClock.rise_scale` remains `1.0` (Surge removed).
  - `SeaIce` removes its `&"surge"` double-melt check (keeps standard day/night melt times).
  - `Sight.reach` remains `INF` (Fog removed).
- **`Weather.CLASHES` (Forbidden Pairs):**
  - `[&"cold", &"heat"]` — Blizzard cannot pair with Heatwave.
  - `[&"thunder", &"heat"]` — Thunderstorm (rain) cannot pair with Heatwave (dry flares).
  - **Valid Night 4–5 Pairs (4 distinct push-pull storms):**
    1. `Blizzard + Tempest` (rotating gale + angled wreckage trying to smash your hearth's windbreak)
    2. `Blizzard + Thunderstorm` (soaking rain freezes you `2×` faster while bolts blast your shelter roof)
    3. `Thunderstorm + Tempest` (rotating gale + debris smashes H1–H2 `Rubber` canopies while bolts electrify H5 `Steel`)
    4. `Heatwave + Tempest` (rotating gale + debris forces masonry/steel cover that flares turn into radiant ovens)

### 4.2 5-Night Schedule (`Weather.schedule(run_seed)`)
- **Night 1:** `1` flagship front (seeded from all 4) at **`NIGHT1_SCALE = 0.45`**. *(Designer call: rolling any of the 4 fronts at `0.45×` teaches the midday-horizon forecast and first-night adaptation without locking every run into the same opener.)*
- **Night 2:** `1` flagship front at **`1.0`**, different from Night 1.
- **Night 3:** `1` flagship front at **`1.0`**, different from Night 2.
- **Night 4:** `2` compatible flagship fronts at **`1.0`** (at least one front not present on Night 3).
- **Night 5:** `2` compatible flagship fronts at **`1.0`** (different unordered pair from Night 4).

### 4.3 Flat Intensity Model (Altitude Scaling Removed)
- Remove `ALTITUDE_FULL`, `strength_at(y)`, and `body_strength_at(y)`.
- Add `night_scale() -> float`: returns `NIGHT1_SCALE` (`0.45`) when `clock.night == 1`, else `1.0`.
- Add `intensity() -> float`: returns `night_scale() * ramp()` while `active()`, else `0.0` (where `ramp()` smoothly rises `0 → 1` during `DUSK` and stays `1.0` during `NIGHT`).
- **Squall / Lull Cycle (`NIGHT`):** Unchanged deterministic cycle—`LULL` (`10–14 s`, with the final `2.0 s` reporting `&"telegraph"`) alternating with `SQUALL` (`15–20 s`). During `DUSK`, `squall()` returns `&"lull"`.

---

## 5. Flagship Front Specifications

All rates below are at **`1.0` intensity** (Nights 2–5). Night 1 scales hazard intensity/rates by `NIGHT1_SCALE = 0.45` (so fill times lengthen by `1 / 0.45 ≈ 2.2×`, damage scales by `0.45×`, wind/debris rates scale by `0.45×`).

### 5.1 Blizzard (`&"cold"`)
*Core Identity:* Unrelenting chill + wind-driven freezing squalls + cold-conductive footing + hearth-quenching gusts.

- **Body Exposure (`exposure.gd`):**
  - **Relief:** Standing within `FIRE_REACH = 6.0 m` of live heat (`burning == true` or `temperature >= 250°C`—including Smoldering Freighter boilers, Driftwood Embers, burning `Timber`/`Char`, or Joule-heated `Charged Steel`) halts chill and drains Frost at `1 / 3.0 s`.
  - **Buildup (when not near heat):**
    - Base lull fill time: **`20.0 s`** (`base_rate = intensity / 20.0`).
    - **Exposed squall multiplier:** **`2.0×`** (`10.0 s` base) if `squall() == &"squall"` AND NOT wind-sheltered (`WindCone.sheltered` against `weather.heading`). Behind a windbreak, squall multiplier drops back to **`1.0×`** (still freezes in `20 s` without heat!).
    - **Wet body multiplier:** **`2.0×`** when `player.chem.wet > 0.3`.
    - **Footing material multiplier:**
      - Cold-conductive (`Mat.STEEL`, `Mat.RUSTED_STEEL`, `Mat.ICE`, `Mat.SNOW`, `Mat.PERMAFROST`): **`1.5×`**.
      - Thermal insulator (`Mat.FOAM`, `Mat.RUBBER`, `Mat.TIMBER`): **`0.65×`**.
      - All other materials / airborne: **`1.0×`**.
    - *(Effective buildup rate capped at `1 / 5.0 s` so stacked penalties feel brutally urgent without instant one-frame death.)*
- **World Chemistry & Anti-AFK (`weather.gd`):**
  - **Surface chilling:** Works across the `40×40 m` patch box at full `intensity()` (no `0.1×` waterline nerf), freezing damp/wet surfaces into `Ice`/`Permafrost` and cracking wet masonry into `Rubble`.
  - **Squall fire quenching:** During a Blizzard `squall`, scan burning voxels near each player (`get_burning_points` in a `16 m` box, up to `24` points, once per `0.5 s`). Any burning voxel that is **both unroofed** (sky raycast clear) **and unsheltered from `weather.heading`** (`not WindCone.sheltered`) receives a cold gust stamp (`{"temperature": -25.0, "frost": 0.45}`, `duration 0.3 s`, `rate 12.0`), snuffing exposed campfires in squalls while sparing hearths behind a windbreak or roof. *(Designer call: persistent `Landmark` cores like boilers/embers stay alive per `Landmark` rules, giving players real spatial "shrines" to race toward before the flood drowns them.)*
  - **Natural fuel burn-out:** `Timber` (`12 s`) → `Char` (`20 s`) burns out naturally, forbidding AFK hearth camping—players must keep stoking/foraging fuel, avoid igniting timber roofs or melting `Permafrost` ceilings, or hop between heat sources.
- **BotW Multiplicative Answers:**
  1. Build a windbreak (`Foam`/`Permafrost`/`Concrete`) around a stoked `Timber`/`Char` hearth.
  2. Spray burning `Timber`/`Char` "torch hops" along roofs during lulls.
  3. Lay insulating `Foam` footing to extend sprints and avoid bare `Steel`/`Ice` roofs.
  4. Sprint landmark-to-landmark to a **Smoldering Freighter boiler**, **Driftwood Embers**, or **Joule-heated Beacon Spire steel**.

---

### 5.2 Thunderstorm (`&"thunder"`)
*Core Identity:* Immediate Downpour soak + player-neighborhood targeted lightning that craters roofs, electrifies connected Steel/wet floors, and detonates Oil.

- **Downpour Rain (`weather.gd`):**
  - Wets sky-facing surfaces across the `40×40 m` patch box at **`RAIN_RATE = 4.5`** × `intensity()` (flat strength everywhere—soaks walls slick for climbing, turns `Rubble`/`Sand` into `Sludge`, and douses exposed fires unless roofed or `Oil`-waterproofed).
  - Directly wets unroofed players (`city.world.raycast(head, UP, 28.0).is_empty()`) via `player.chem.add(&"wet", 0.28 * intensity() * dt)` unless `oiled > 0.2`, so exposed players are visibly/mechanically wet within ~2 s.
- **Player-Neighborhood Targeted Lightning (`weather.gd`):**
  - Strike interval: **`9.0 s`** in lulls, **`5.5 s`** in squalls; on Night 1 (`0.45×`), lengthen interval to `~15 s` lull / `~10 s` squall so beginners have breathing room to read the telegraph.
  - **Telegraph:** `STRIKE_TELEGRAPH = 2.0 s` bright blue static crackle at the locked world spot (`strike_warned`), plus subtle camera static micro-shudder when the local player is within `PULSE_REACH` of an active telegraph.
  - **Per-Player Local Targeting Priority (replaces global 30 m skyscraper scan):**
    1. **Built Sacrificial Steel Rod (`4.0 m` to `15.0 m` horizontal from player):** Scan for the highest sky-exposed `Steel` or `Rusted Steel` surface with `city.built.has(spot)` strictly taller than the player (`spot.y >= player.y + 2.0`). If found, lightning reliably diverts to that built rod. *(Prevents random taller city skyscrapers from granting free passive immunity, while rewarding intentional player-built lightning rods—which still require upkeep because repeated strikes degrade/overload them below.)*
    2. **Player's Own Perch / Roof / Body (`0 m` to `5.0 m` horizontal from player):**
       - Check overhead roof (`city.world.raycast(head, UP, 28.0)`):
         - If **roofed**: find the sky-facing top of that roof column directly above the player (`_down(player.x, player.z, roof_hit.y + 60.0)` / top of column). Match if its surface is `Mat.RUBBER`, `Mat.STEEL`, `Mat.RUSTED_STEEL`, `Mat.FUEL`, soaked (`wetness >= 0.3`), **or oiled (`oil >= 0.2`)** *(our call: ensures Oil-waterproofed roofs attract and detonate on lightning instead of bypassing Priority 2 because Oil blocks rain soak)*. Lock onto that sky-top spot directly over the player.
         - If **unroofed**: if the player is wet (`chem.wet >= 0.3`) OR standing on `Steel`/`Rusted Steel`/wet ground (`wetness >= 0.3` and not `frost > 0.5`) OR oiled (`oil >= 0.2`), lock onto the player's current position (`feet` / `head`).
    3. **Fallback (dry non-conductive open ground, e.g., dry `Rubber`/`Foam`/frosted floor):** Strike the nearest conductive surface within `5–14 m` (ambient hazard; still detonates nearby Oil or electrifies nearby puddles).
  - **Strike Resolution (`_resolve_strike`):**
    - Track per-`2 m`-cell strike counts (`_strike_hits`) during the night (cleared on Dawn / `clear()`):
    - **`Mat.RUBBER` hit:** Charges Rubber (`city.charged_rubber.charge(spot, 2.5)`) with `0` player damage. To prevent zero-upkeep AFK Rubber bunkers on solo nights, repeated strikes on the same `2 m` Rubber cluster degrade it: on **strike 3**, the Rubber overheats and ignites (`{"temperature": 400.0, "fire_strength": 1.0}`); on **strike 4+**, the bolt punches through (`dig_sphere(spot, 1.5, 2)`), forcing patching or relocation.
    - **`Mat.STEEL` / `Mat.RUSTED_STEEL` hit:** Stamps `{"charge": 1.0}` (`radius 2.0 m`, `duration 0.6 s`, `rate 25.0`), driving `dk_voxel`'s native charge propagation and Joule heating (`900°C`) through connected steel and adjacent wet voxels.
      - `Mat.RUSTED_STEEL` (`H4`): craters (`dig_sphere(spot, 1.2, 4)`) on every strike so cheap rusted rods degrade rapidly.
      - Player-built `Mat.STEEL` (`H5`, `city.built.has(spot)`): holds for 2 strikes, then **overloads & blows apart on strike 3+** (`dig_sphere(spot, 1.5, 5)`), forbidding zero-upkeep AFK steel rods on solo nights.
    - **Any other material (`H1–H4`):** Stamps spark `{"charge": 1.0}` (instantly detonating any `Oil`/`Fuel` via `dk_voxel` chemistry!) AND blasts a structural crater via **`city.world.dig_sphere(spot, CRATER, 4)`** *(our call: replaces `city.world.explode` so lightning craters don't trigger `Blast.CHIP` / `21.9 m/s` blast launch or `Blast-Core` radius expansion against `Mat.RUBBER`-insulated players, keeping `BOLT`/`PULSE` as the sole lightning damage path)*.
    - **Player Damage (skipped completely if player stands on `Mat.RUBBER`):**
      - Within `BOLT_REACH = 2.0 m`: **`55.0 * intensity()` HP** + trauma/kick.
      - Within `PULSE_REACH = 9.0 m` AND standing on a conducting surface (`Steel`, `Rusted Steel`, or `wetness >= 0.3` with `frost <= 0.5`): **`22.0 * intensity()` HP** + `player.chem.add(&"charged", 0.6)`.
      - **Thick-Building Vertical Conduction (Anti-AFK under skyscrapers):** When a bolt strikes the sky-top of a thick structure directly above a roofed player (`horizontal_dist <= 5.0 m`, `spot.y > player.y + CRATER`) AND both the struck roof (`Steel`/`Rusted Steel`/wet) and the player's alcove floor (`Steel`/`Rusted Steel`, or `wetness >= 0.3` with `frost <= 0.5`) conduct, the bolt conducts straight down the building frame into the player's floor—stamping `{"charge": 1.0}` (`radius 1.5 m`, `duration 0.4 s`, `rate 20.0`) at the player's feet and dealing **`PULSE` damage (`22.0 * intensity()` HP)** + `player.chem.add(&"charged", 0.6)` unless the player insulates their footing with `Mat.RUBBER`, dry non-conductors, or `Frost`!
- **BotW Multiplicative Answers:**
  1. Coat your floor/canopy in scarce **`Rubber`** (blocks all bolt & shock damage AND harvests strikes into `16 m` catapult launches!).
  2. Spray a disconnected taller **`Steel` / `Rusted Steel` lightning rod** `5–14 m` away to draw bolts safely.
  3. Spray **`Frost`** onto wet floors (`frost > 0.5`) to break electrical conductivity.
  4. Read the `2.0 s` crackle telegraph and leap clear off conductive roofs (avoiding `Oil`-waterproofed roofs that explode on spark!).

---

### 5.3 Heatwave (`&"heat"`)
*Core Identity:* Continuous open-sky scorching + Thermal Flares that superheat actual terrain voxels around the player into radiant ovens and ignite dry tinder/oil.

- **Body Exposure (`exposure.gd`) — removes the `2 m` linger-reset exploit completely:**
  - **Cooling Relief (drains Scorch at `1 / 3.5 s`):** Any of:
    - Body is wet (`player.chem.wet > 0.3`), OR
    - Standing on `Mat.ICE`, `Mat.SNOW`, or wet footing (`floor.wetness >= 0.3`), OR
    - Within `6.0 m` of a cold voxel (`temperature <= 0°C` or `frost >= 0.4`, e.g., a **Cryo-Vault** or sprayed Snow/Ice cache, probed with the same lightweight ray/neighbor cadence as `_fire_near`).
  - **When NOT actively cooled above:**
    - Check `roofed` (`not city.world.raycast(head, UP, 20.0).is_empty()`) and `floor_temp` (from `Surface.read` / `get_chemistry` at feet).
    - **Superheated Ground / Radiant Oven (`floor_temp >= 65.0°C`):** Shade no longer helps! Scorch fills continuously at **`1 / 12.0 s`** × `intensity()`—forcing the player to drench the floor/themselves or hop to fresh cool ground.
    - **Shaded (`roofed` AND `floor_temp < 65.0°C`):**
      - In **lulls**: Shade provides mild relief—Scorch slowly drains at `1 / 8.0 s` (rewarding shade-hopping and building shade canopies between flares!).
      - In **flares (`squall`)**: Shade slows ambient air bake to **`1 / 28.0 s`** while the flare's voxel superheating rapidly heats stone/steel floors beneath you toward `65°C+`.
    - **Open Sky (`not roofed`):** Continuous Scorch buildup even while walking/sprinting:
      - Lull base fill: **`20.0 s`** (`intensity / 20.0`).
      - Flare (`squall`) base fill: **`11.0 s`** (`intensity / 11.0`).
      - Footing multiplier: heat-retaining masonry/metal (`Steel`, `Rusted Steel`, `Concrete`, `Brick`, `Rock`, `Cliff Rock`, `Moss Stone`, `Weathered Stone`) = **`1.35×`**; insulating `Foam` = **`0.7×`**; others = **`1.0×`**.
- **World Chemistry & Anti-AFK (`weather.gd`):**
  - **Rapid Drying:** Dries sky-facing surfaces in the `40×40 m` box at **`DRY_RATE = 14.0`** × `intensity()`, and accelerates body drying on `ChemBody` during active Heatwave flares (`DRY` boosted `2.5×`) so Water/Ice cooling is an active resource loop rather than permanent immunity.
  - **Flare Voxel Superheating (Anti-AFK!):** During a Heatwave `squall` (`flare`), stamp heat (`{"temperature": 160.0}`, `duration 0.4 s`, `rate 18.0`, direction `+1` warm-only) onto the **floor & wall voxels within `5.0 m` around each player** (once every `0.4 s`, **even under roofs/shade**!), driving stationary stone/steel shelters past `65°C+` in `~4–6 s` so lingering in one shade box turns it into a radiant oven. **Cryo-Vault Exemption *(our call)*:** Skip flare superheating whenever a live `&"cryo"` `Landmark` is within `6.0 m` of the player (`city.landmarks.source_at(player.global_position, 6.0)` with `kind == &"cryo"`), preserving Cryo-Vaults as true spatial sanctuaries while still melting player-sprayed `Ice`/`Snow` elsewhere. On exposed dry flammables (`Timber`, `Overgrowth`, `Foliage`, `Fuel` with `wetness < 0.2`), flares also pulse brief ignition heat (`{"temperature": 260.0, "fire_strength": 0.45}`) on a small random patch around the player every `~3 s`, making dry timber/oil forts dangerously volatile during flares!
- **BotW Multiplicative Answers:**
  1. Drench yourself and superheated floors with **`Water`**, **`Ice`**, or **`Snow`** (harvesting sea water or a Cryo-Vault).
  2. Hop between **building shadows / overhangs** or build a **`Foam` shade roof** for lulls, then leapfrog to fresh cool ground when a Flare superheats your spot.
  3. Rush a **Cryo-Vault** (`<= 0°C` sanctuary) or drop low near open water to splash-cool.
  4. Use melt-proof **`Oil` speed ramps** to cross open heat fast—while risking flare ignition!

---

### 5.4 Tempest (`&"tempest"`, Merging Cyclone + Storm Debris)
*Core Identity:* Brutal **rotating directional gale** + **wind-driven angled wreckage** that flanks static windbreaks, rips climbers off windward walls, and breaches weak roofs/walls.

- **Rotating Wind Heading (`weather.gd`):**
  - Starts each night at a seeded `heading` (shown on the midday horizon).
  - At the end of each `squall` (transitioning into `lull`), deterministically picks a new `target_heading` rotated by **`±90°` to `±135°`** (seeded per `(run_seed, night, squall_index)`).
  - During the lull, `heading` smoothly slews toward `target_heading` at `~25°/s` (finishing before the `2.0 s` `telegraph` window), visibly rotating wind motes, sky shear, and dust so players can read the new windward face and reposition or re-wall before the next squall slams in.
- **Gale Push (`weather.gd` & `wind.gd`):**
  - `GUST = 2800.0` N/m² at full squall (`1.0×`; `1260 N/m²` on Night 1 at `0.45×`).
  - `LULL_GUST = 0.25` (`700 N/m²` in lulls → `~3.0 m/s` drift: noticeable pressure you can sprint and build through).
  - At full squall (`1.0×`), an unsheltered player (`face 0.7`, `mass 80 kg`) feels **`24.5 m/s²`** acceleration:
    - Exceeds `ClimbController.WIND_STRIP_ACCEL` (`18.0 m/s²`), physically **ripping exposed windward climbers off walls**.
    - Produces `~12.25 m/s` horizontal `_drift()`, **overpowering `8.0 m/s` sprint** and flinging exposed players downwind off rooftops.
  - **Leeward Shelter (`WindCone.sheltered`):** Solid terrain within `12.0 m` upwind (`-heading`) cuts wind push to `0.05×`—completely reliable *until the heading rotates next squall*.
  - **Spray Deflection (`siphon_sprayer.gd`):** Checks `tonight.has(&"tempest")`, scaled by `intensity()` (`WIND_DEFLECT = 0.012` tuned to the higher `GUST` so squalls visibly curve spray arcs downwind while lulls stay controllable).
  - **Fire Fanning & Rafts:** Fans flames aggressively downwind; shoves/capsizes light unballasted rafts unless tucked in a leeward cove, ballasted with `Concrete`/`Steel`, or **magnet-anchored** with `Charged Steel`.
- **Wind-Driven Angled Wreckage (`storm_debris.gd`):**
  - Active whenever `tonight.has(&"tempest")`.
  - Spawn rate per player: **`2.2 / s`** in squalls, **`0.15 / s`** in lulls, scaled by `intensity()`.
  - **Player-Biased Targeting:** `50%` of squall pieces target within **`0–6.0 m`** of the player (so standing in the open is genuinely dangerous); `50%` target **`6.0–18.0 m`** for surrounding structural chaos.
  - **Angled Wind-Driven Trajectory:** Fall direction slants along the wind: `fall_dir = (Vector3.DOWN * 1.4 + weather.heading).normalized()` (~35° from vertical).
    - Casts along `fall_dir` from `45 m` upwind-and-above so wreckage hits **both sky-facing roofs AND windward walls / open windward overhangs**.
    - Telegraph ring (`TELEGRAPH = 1.2 s`) aligns to the hit surface normal (roof *or* wall!) before the spinning chunk streaks in along `fall_dir`.
    - Shield check (`_shielded`) tests along `-fall_dir` from the player's head/chest so a **leeward wall or windward shield** genuinely blocks angled impacts.
  - **Hardness Breaching:**
    - `H1–H2` (`Foam`, `Timber`, `Rubble`, `Ice`, `Glass`, `Rubber`): smashed clean through in **1 hit** (`BALL = 1.15 m`).
    - `H3–H4` (`Concrete`, `Brick`, `Permafrost`, `Rock`, `Rusted Steel`): degrades to `Broken Concrete` on hit **2**, breaches open on hit **3** (forcing frantic lull patching!).
    - `H5` (`Pure Steel`): holds intact (late-game payoff; countered on Nights 4–5 when Tempest pairs with Thunderstorm, Heatwave, or Blizzard).
  - **Player Hit:** Direct hit within `IMPACT_REACH = 1.5 m` (unshielded along `-fall_dir`) deals **`30.0 * intensity()` HP** + releases climb + **`12.0 m/s`** downwind knockback (`away` blended with `weather.heading`).
- **BotW Multiplicative Answers:**
  1. Read the lull wind rotation and move around skyscrapers to stay on the **leeward side**.
  2. Build and patch **H3–H5 windward corner walls + roofs** (`Concrete`, `Permafrost`, or `Steel`) during lulls.
  3. Ballast rafts with heavy `Concrete`/`Steel` or **magnet-anchor** with `Charged Steel` in leeward coves.
  4. Intentionally jump/launch **downwind** during a squall to cross huge chasms (paired with a `Foam`/`Rubber` catch-pad!).

---

## 6. Visual, Audio/Camera & UI Readability Deltas

To guarantee playtesters immediately recognize and feel every front:

1. **`WeatherProfile` (`weather_profile.gd`) & `AtmosphereDirector` (`atmosphere_director.gd`):**
   - Retain profiles for `&"cold"`, `&"thunder"`, `&"heat"`, and add `&"tempest"` (blending sheared dark storm clouds + strong `wind_motes` + `debris_ash` layers, `FORECAST_CODES[&"tempest"] = 4`). Remove unused `&"rain"`, `&"fog"`, `&"surge"`, `&"wind"`, `&"debris"` profiles from active scheduling (or keep only the 4 flagship entries in `PROFILES` / `FORECAST_CODES` cleanly).
   - Remove altitude attenuation in `AtmosphereDirector` (`altitude_f = 1.0`, or remove the parameter from `blend_profiles`). Pass `ramp = weather.intensity()` so Night 1 looks visually milder (`0.45`) and Nights 2–5 hit full visual drama (`1.0`).
   - Expose `weather.heading` continuously (it already feeds `AtmosphereDirector.wind_heading` and `LocalWeatherFx`, so rotating wind heading in Tempest automatically rotates snow/wind motes and sky cloud shear!).
2. **Exposure Vignettes (`hud.gd`):**
   - Apply a gentle ease-out visibility curve (`pow(exposure, 0.7)`) when driving `cold` / `heat` screen vignettes so even early exposure (`10–25%`) is unmistakably legible on screen edges before the player is near death.
3. **Camera Feedback (`player.gd` / `weather.gd`):**
   - `Tempest` unsheltered gusts drive unmistakable `wind_buffet` camera sway (`Player._physics_process` already hooks `_active_wind()`), which immediately calms when ducking behind a windbreak—giving instant tactile confirmation of leeward shelter.
   - `Thunderstorm` active telegraphs within `PULSE_REACH` add a light static shudder to `CameraFeel` during the `2.0 s` pre-strike window so players feel danger even if looking away from the crackle spot.
4. **Creative Mode (`creative.gd`):**
   - Automatically builds its "Tonight" toggle row from `Weather.FRONTS` (`Cold`, `Thunder`, `Heat`, `Tempest`), so playtesting any front or pair in F1 Creative Mode works out of the box.
5. **Design Doc Sync:**
   - Update `docs/design-docs/weather-and-nights.md`, `docs/design-docs/balancing-and-pacing.md`, and `docs/design-docs/flooded_city_tower_gdd.md` §7 to reflect the 4 flagship fronts, flat intensity (no altitude scaling), Night 1 mild intro, and anti-AFK mechanics.

---

## 7. Builder Discretion (Left to the Builder)

- Exact helper decomposition inside `weather.gd`, `exposure.gd`, `storm_debris.gd`, and `wind.gd` (e.g., whether Heatwave flare superheating lives in a helper method on `Weather` or a small companion component).
- Exact sampling cadence / ray budget for the Blizzard squall fire-quenching check, Heatwave cold-voxel probe (`_cold_near`), and Thunderstorm built-rod scan—provided frame budget stays lightweight (matching existing `FIRE_CHECK = 0.25 s` / `EVERY = 0.1–0.5 s` patterns).
- Exact visual tuning of `WeatherProfile.PROFILES[&"tempest"]` color/fog/particle scalars and `CameraFeel` telegraph static amplitude so it reads crisply without obscuring terrain.
- Whether unused legacy `LocalWeatherFx` emitters (`_fog_wisps`, `_surge_steam`) are deleted or kept dormant if cheap and harmless.
