# Weather Fronts, Harmful Night Flood & Night Structure

Detailed systems specification for **Flooded City Tower**'s five-night escalation, the **3 Shelter-Rewarding vs. 3 Relocation-Forcing** primary weather fronts, the **2 Modifier fronts**, **Telegraphed Squalls & Lulls**, **Harmful Night Water**, and altitude scaling.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§4.1–4.3, §7)  
**Chemistry Dependency:** [elements-and-materials.md](elements-and-materials.md)  
**Engine Reference:** `game/run/weather.gd`, `game/run/run_clock.gd`, `game/world/flood.gd`, `game/behaviours/wind.gd`

---

## 1. Strategic Philosophy & Settled Decisions

With zero enemies and zero combat, **weather + height + the rising flood** create the core nightly tension. Rather than making every storm punish shelter (which would collapse all runs into pure running/escaping), nights balance **two opposing architectural demands**:

* **3 Shelter-Rewarding Fronts (`Cold Snap`, `Storm Debris`, `Cyclone`):** Genuinely reward pre-dusk fortification, leeward siting, roof armoring, and active shelter upkeep—while **brutally punishing exposed escapers** caught running, climbing, or sailing in the open. *(No arbitrary interior cave-ins or anti-camp cheats when players build proper shelter.)*
* **3 Relocation-Forcing Fronts (`Surge`, `Thunderstorm`, `Heatwave`):** Actively break static camping—flushing players out of stationary boxes, steel bunkers, and baking perches, forcing mid-night vertical building, cool-surface hopping, or risky relocations.
* **Push-Pull Pairings (Nights 4–5):** Pairing one Shelter-Rewarding front with one Relocation-Forcing front creates signature dilemmas where *both* impulses collide (e.g., *Storm Debris + Surge* forces extruding a roofed tower upward floor-by-floor; *Cyclone + Thunderstorm* forces leaving a leeward steel tower or insulating it with scarce Rubber; *Cold Snap + Surge* forces hauling live fire upward before the flood drowns the hearth).
* **Telegraphed Squalls & Lulls:** Active fronts breathe in readable waves—**~15–20 s intense squall peaks** separated by **~10–15 s lulls** (plus **~2 s static crackle telegraphs** before lightning strikes). Squalls test architecture and nerve; lulls create frantic *PEAK* × *Overcooked* sprint, patch, and rescue windows.

---

## 2. Night Lifecycle & Altitude Squeeze

### 2.1 Forecast → Arrival → Resolution
1. **Midday Forecast (`DAY` progress ≥ 50%):** Tonight's seeded front(s) and wind heading appear unmistakably on the horizon (`FrontSky`), giving ~2:30 of daylight + ~1:00 of Dusk to decide tonight's strategy (fortify vs. stage escapes) and gather needed materials/elements.
2. **Dusk Ramp (`DUSK`, ~1:00):** Weather ramps smoothly from `0% → 100%` intensity while the siren sounds and sky darkens. Water remains navigable until `NIGHT` begins.
3. **Night Siege (`NIGHT`, ~2:30):** Full weather squall/lull cycle + **Permanent Flood Rise** (completing over the first ~83% of the night, matching `RunClock.RISE_SHARE`) + **Harmful Night Water**.
4. **Dawn Calm (`DAWN`):** Weather clears, sea calms back to navigable water at its new permanent height, fresh buoyant flotsam washes up near players, and downed co-op teammates wake near the squad (empty tank).

### 2.2 Altitude Scaling (Squeezed From Both Ends)
Every weather front's intensity scales linearly with height above the current flood plane (`weather.gd`), on two curves:
* **Forces and fields** use `s = clamp((y - flood) / 80, 0.1, 1.0)` (`0.1×` at the waterline → `1.0×` at `+80 m` and higher): Cyclone gust force, Downpour soak, fog thickness, Heatwave drying and warming of voxels, Cold Snap chilling of voxels, and shot deflection.
* **Body damage and exposure** use `s_body = 0.5 + 0.5 · s` (`0.55×` at the waterline → `1.0×` at `+80 m` and higher).

The hazard numbers in `balancing-and-pacing.md` §4 are the full-altitude values; at the waterline they scale by `s_body`:

| Hazard | At `+80 m` (doc number) | At the waterline |
|---|---:|---:|
| Storm Debris hit | `30 HP` | `16.5 HP` |
| Lightning direct / floor pulse | `55 / 20 HP` | `30 / 11 HP` |
| Cold Snap exposure fill (lull / squall) | `20 s / 8 s` | `36 s / 15 s` |
| Cold Snap frozen damage | `5 HP/s` | `2.75 HP/s` |
| Heatwave exposure fill (still / flare) | `18 s / 8 s` | `33 s / 15 s` |
| Heatwave scorch damage | `5 HP/s` | `2.75 HP/s` |
| Surge steam (rebalanced) | base `18 HP/s` | `9.9–11.3 HP/s` within its 12 m zone |

* **Not a front, not scaled:** Harmful Night Water (`14 HP/s`), burning body (`8 HP/s`), fall damage, and explosions.
* **Frequency does not scale:** Only how hard a front hits; lightning intervals, debris barrage density and the squall rhythm stay as written.

---

## 3. Primary Fronts: Shelter-Rewarding (Punish Exposed Escapers)

### 3.1 Cold Snap (Blizzard)
* **Strategic Role:** Rewards enclosed wind-tight shelter around an actively stoked **Timber / Char hearth**; punishes exposed sprinting, wet climbing, and unheated stone/steel boxes.
* **Squall / Lull Rhythm:**
  * *Baseline (Lull):* Ambient chill (`-15°C` effective) steadily drains body warmth **even inside unheated walls or carved steel** unless standing within **~6 m** of live fire (`burn > 0` or `temperature >= 250°C`). Wet surfaces slowly frost over.
  * *Squall (Blizzard Whiteout, ~15–20 s):* Wind-driven freeze spikes thermal drain **2.5×** on exposed players (windbreak walls cut squall multiplier back to `1.0×`), reduces visibility in swirling snow, and flash-freezes any wet surfaces into slick Ice or hard Permafrost.
* **Material & Element Interactions:**
  * **Timber → Char** burns cleanly as hearth fuel (must keep stoking without lighting timber walls/roofs or melting Permafrost ceilings!).
  * Spraying **Water** on cheap `Rubble`/`Sand` during Cold Snap instantly forges sturdy **Permafrost (H3)** walls/roofs.
  * Wet players freeze **2× faster**; falling into water or riding a Steam Geyser mid-Cold Snap is an immediate hypothermia emergency.

### 3.2 Storm Debris (Hail & Falling Wreckage)
* **Strategic Role:** Rewards building/holding a **roofed shelter** armored with H3–H5 masonry/steel (patching breaches in lulls); brutally punishes exposed runners, climbers, and open perches.
* **Squall / Lull Rhythm:**
  * *Lull (~10–15 s):* Light stray hail pings; safe window to sprint between buildings, harvest fallen shards, or patch roof damage.
  * *Squall (Wreckage Barrage, ~15–20 s):* Sky shadows and whistling telegraphs (~1.2 s warning) precede waves of falling city wreckage/hail impacting sky-facing surfaces around players.
* **Impact & Material Hardness Rules:**
  * **Exposed Players:** Direct hit deals heavy impact damage + knockback/ragdoll (flinging climbers off walls and runners off ledges).
  * **H1–H2 Roofs (`Foam`, `Rubble`, `Timber`, `Ice`, `Glass`, `Rubber`):** Smashed straight through on a single heavy debris hit—leaving gaping holes that require immediate re-roofing.
  * **H3–H4 Roofs (`Concrete`, `Brick`, `Permafrost`, `Rock`, `Rusted Steel`):** Absorbs **2–3 direct hits** before cracking/breaching (degrading `Concrete` → `Broken Concrete` → breach), creating tense *Overcooked* ceiling-patching during lulls.
  * **H5 Roofs (`Pure Steel`):** **Withstands debris impacts intact**—a legitimate late-game payoff for earning Intake 5 or forging Rusted Steel with Char/Boilers.
  * **No Fake Interior Collapse:** A solid roof genuinely protects everything beneath it; the threat is getting caught outside, losing a flimsy roof, or being forced out from underneath by a paired Relocation front.

### 3.3 Cyclone (Directional Gale)
* **Strategic Role:** Rewards building thick **leeward windbreak walls**, sheltering in leeward skyscraper canyons, and **magnet-anchoring** metal-ballasted rafts; brutally punishes exposed high peaks, narrow bare skybridges, mid-air climbs, and light rafts.
* **Squall / Lull Rhythm:**
  * *Heading:* Fixed directional heading broadcast on the midday horizon (slight `±15°` organic flutter, never random 180° flips—so a properly placed leeward wall genuinely holds all night).
  * *Lull (~10–15 s):* Moderate steady breeze (`0.3×` gust force); safe to sprint across open bridges, climb, or adjust anchor ballast.
  * *Squall (Gale Gust, ~15–20 s):* Audible howl + sweeping air streaks (~2 s telegraph), then full directional wind force (`1.0×`) flings unanchored exposed players downwind, strongly deflects sprayed shot arcs, violently shoves/capsizes light rafts, and whips any open fires downwind (leaping flames across gaps!).
* **Leeward Shelter & Counterplay:**
  * **Wall Occlusion Raycast (Required Delta for `wind.gd`):** Solid voxel walls/terrain upwind within ~12 m block wind force (`0.05×` residual draft), making leeward coves and player-built curved windbreaks completely reliable.
  * **Raft Anchoring:** Spraying dense ballast (`Concrete`/`Steel`) onto a raft resists capsize; **Charged Steel** magnet-anchors steel-ballasted hulls tightly to piers/ruins.
  * **Tailwind Exploits:** Bold players can intentionally jump or launch downwind during a squall for massive chasm crossings.

---

## 4. Primary Fronts: Relocation-Forcing (Break Static Camping)

### 4.1 Surge (Accelerated Flood & Scalding Steam)
* **Strategic Role:** Punishes low/mid static camps, dug-out caves, and lingering on rafts; forces rapid upward tower building, pre-built escape bridges, or climbs to Floating Islands / Beacon Spire.
* **Squall / Lull Rhythm:**
  * *Continuous Floor Pressure:* Tonight's permanent flood rises **1.5× faster and higher** (`RunClock.rise_scale = 1.5`), swallowing entire city tiers in one night.
  * *Squall (Scalding Flood-Steam Vents, ~15–20 s):* Boiling dark-red/orange steam surges upward from the rising flood into **enclosed low hollows and rooms within ~12 m above the waterline**, dealing steady scald damage at a base of **`18 HP/s`** (scaled by `s_body`) and flushing out players hunkered in carved skyscraper pockets.
  * *Lull (~10–15 s):* Steam vents subside briefly while the waterline keeps climbing—window to haul materials upward or finish the next tower floor.
* **Material & Element Interactions:**
  * Visually and mechanically distinct from player-made **Steam Geysers** (Surge flood-steam is dark/ember-flecked and scalds; reaction Steam Geysers are bright white and 0-damage updrafts).
  * Temporary **Sea-Ice** crusts melt twice as fast (`~5–6 s`) on Surge water.

### 4.2 Thunderstorm (Lightning, Craters & Shock Circuits)
* **Strategic Role:** Punishes camping atop or inside bare conductive **Steel skyscrapers**, standing on soaked floors, and waterproofing roofs with **Oil**; forces active relocation off charged roofs, **scarce Rubber insulation**, or sacrificial lightning-rod spires.
* **Squall / Lull Rhythm:**
  * *Continuous Baseline:* Includes full **Downpour** rain (soaking sky-facing surfaces, shedding climbing, dousing exposed flames).
  * *Telegraphed Strike Cycle (~10–14 s intervals, faster in squalls):* Scans within `30 m` of players for the **highest exposed conductor** (`Steel`, `Rusted Steel`, or soaked player/surface). Target point crackles brightly with rising blue arcs and loud static hiss for **~2.0 s** before the bolt slams down.
* **Strike Effects & Counterplay:**
  * **Roof Cratering:** Blasts a crater (~2 m radius) through H1–H4 roofs; **H5 Steel** survives structurally *but* conducts a lethal **Charge wavefront (`charge = 1.0`)** through the entire connected steel structure and any touching wet floors!
  * **Oil Catastrophe:** Lightning's instant spark **detonates any Oil-coated roof or slick** it touches (`0 s` fuse!).
  * **Three Valid Counters:**
    1. **Insulate with Scarce Rubber:** A Rubber canopy/floor blocks shock and **harvests lightning into a super-charged 14–18 m catapult pad**!
    2. **Sacrificial Lightning Rod:** Build a taller dry Steel spire ~10–15 m *away* from your shelter (not connected to your floor!) to draw strikes safely away.
    3. **Relocate on Telegraph:** Spot the 2 s crackle, leap clear (or freeze wet floors with Frost to break conductivity!), and move to another perch.

### 4.3 Heatwave (Superheating Perches & Blistering Flares)
* **Strategic Role:** Relocation-forcing thermal pressure—punishes hunkering inside dry static shelters, timber forts, or lingering on sun/heat-baked stone/steel perches; forces **continuous movement between cool surfaces**, leapfrogging damp/icy patches, descending briefly toward cooler lower air, and active **Water/Ice/Snow cooling**.
* **Squall / Lull Rhythm:**
  * *Baseline (Lull):* Dry scorching air (`45°C+`) evaporates wetness rapidly (`DRY_RATE` boosted), prevents passive shade relief, and steadily builds player **Heat** when standing on dry hot terrain—while lowering dry `Timber`/`Overgrowth` ignition risk so stray sparks ignite forts effortlessly.
  * *Squall (Blistering Thermal Flare, ~15–20 s):* Sky glows blinding ochre; surfaces around players **superheat rapidly**—turning stationary floors and enclosed stone/steel boxes into **radiant ovens** that accelerate Heat damage the longer you linger in the same spot, and can spontaneously ignite dry tinder/timber.
* **Counterplay & Relocation Loop:**
  * **Keep Moving / Fresh Perches:** Moving off a superheated perch onto cooler shaded/lower terrain or freshly drenched stone immediately drops thermal buildup (inspired by *PEAK*'s Caldera superheated rock).
  * **Active Cooling:** Spraying **Sea Water**, **Ice**, or **Snow** onto floors, yourself, or teammates cools both body and voxels cleanly—*but* dries fast under Heatwave, turning stationary camping into an unsustainable water sink unless you stay mobile or near open water/ice caches.
  * **Oil Advantage:** Unlike Ice (which melts immediately in Heatwave), **Oil speed-ramps** stay slick for rapid relocation—at the extreme fire risk of exploding if anything ignites nearby!

---

## 5. Modifier Fronts (Always Paired, Never Standalone)

Modifier fronts never roll alone on Nights 2–5—they always layer onto a compatible Primary front to multiply friction without creating passive nights:

| Modifier Front | Systemic Effect | Signature Amplification |
|---|---|---|
| **Downpour (Rain)** | Steadily soaks all sky-facing surfaces (`wetness → 1.0`), immediately **shedding climbing grip** on exposed walls, turning `Rubble`/`Sand` into slick `Sludge`, and extinguishing unroofed flames (unless protected by a roof or **Oil waterproofing**). | *+ Cold Snap:* Flash-freezes entire skyline into slick ice & cracks wet masonry. *+ Cyclone:* Wet footing + gale gusts = maximum blow-off chaos. *+ Surge:* Blocks emergency bare-wall climbing, forcing sprayed stairs/launches. |
| **Fog** | Dense mist collapses sightlines to **~8–15 m** (thickest at high altitude). Live firelight (**Timber/Char beacons**) and electrical arcs cut cleanly through the mist. | *+ Any Relocation Front (Surge / Thunderstorm / Heatwave):* Turns mid-night repositioning into high-tension proximity-voice navigation; rewards pre-dusk burning trail beacons. *+ Storm Debris / Cyclone:* Hides incoming trajectories & distant landmarks until close. |

---

## 6. Harmful Night Water & Raft Erosion

Daytime sea water is safe and navigable (`0` damage, supports floating rafts and breaks any fall). The instant `NIGHT` begins (reverting cleanly at `DAWN`), the rising flood turns hostile:

* **Swimmer Damage:** Immersing in Harmful Night Water rapidly drains player health (making prolonged treading water or waiting on submerged roofs impossible—exact DPS tuned in `balancing-and-pacing.md`, targeting ~6–8 s lethality from full HP so a quick rescue or emergency climb-out is possible, while swimming across a channel is fatal).
* **Storm Chop:** Night water applies rolling wave heave and lateral pitch impulses to floating rafts—tossing flat light barges and threatening to spill unanchored teammates into the sea.
* **Hull Erosion (Material-Differentiated):** Harmful Night Water actively dissolves every submerged buoyant voxel of a floating raft at that material's per-voxel rate, over the whole submerged surface rather than one waterline layer, so rafts work only as frantic emergency lifeboats, never calm overnight bases. The rate ramps up through the night: **`×1` at nightfall to `×4` by three quarters of the night**, and storm chop rolls rafts so more of them gets wet. Only floating rafts erode; sprayed static structure under the flood is left alone.
  * **`Foam` (H1):** Erodes **fast** (buys ~25 s of emergency floating for a typical day raft at nightfall).
  * **`Timber` (H2):** Erodes **slowly** (holds together ~75 s as a tough rescue raft before losing buoyancy).
  * **`Rubber` (H2, Scarce):** Erodes at **a quarter of Timber's rate** (still tossed heavily by storm chop and vulnerable to altitude/weather; Rubber trim buys a lifeboat a lot of time, but even an all-Rubber raft does not survive the night).
  * **`Sea-Ice` Crusts:** Melt rapidly in **~10 s** (`~5–6 s` during Surge)—purely desperate sprint stepping-stones.
  * **Raft size cap:** A raft at `MAX_RAFT_VOLUME` (`120 m³`) of any one buoyant material, flat slab or cube, sinks before the night ends.
* **Co-op Rescues:** Downed teammates bobbing in night water can be saved by spraying fresh `Foam` or `Rubber` catch-rafts underneath them, bouncing them onto dry ledges, or pulling them out before revives.

---

## 7. 5-Night Schedule & Compatibility Matrix

### 7.1 Progression Curve (Seeded per Run)
| Night | Front Composition | Design Purpose |
|---|---|---|
| **Night 1** | **Clear** + first Harmful Flood Rise | Cleanly teaches upward building, height urgency, and Harmful Night Water without weather overload. |
| **Night 2** | **1 Primary Front** (any of the 6) | Pure single-front test—introduces reading the midday horizon and choosing Fortify vs. Relocate. |
| **Night 3** | **1 Primary Front** (+ 50% chance of 1 compatible Modifier) | First systemic layering as conventional city buildings finish submerging around Day 3. |
| **Night 4** | **1 Primary + 1 compatible Modifier** *OR* **2 compatible Primaries** (50/50) | High-altitude survival atop player towers, Floating Islands, and the Beacon Spire. |
| **Night 5** | **Always 2 compatible Fronts** (70% chance of **1 Shelter-Rewarding + 1 Relocation-Forcing**, 30% chance of high-intensity Primary + Modifier) | Climax push-pull test forcing simultaneous architecture, chemistry, and improvisation before Dawn 6 rescue. |

*Anti-repeat rule:* No Primary front repeats on consecutive nights in the same seed.

### 7.2 Compatibility Matrix (`✓` Allowed · `✗` Forbidden)
| | **Cold Snap** | **Storm Debris** | **Cyclone** | **Surge** | **Thunderstorm** | **Heatwave** | **Downpour** | **Fog** |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **Cold Snap** *(Shelter)* | — | ✓ | ✓ | ✓ | ✓ | **✗** | ✓ | ✓ |
| **Storm Debris** *(Shelter)* | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Cyclone** *(Shelter)* | ✓ | ✓ | — | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Surge** *(Relocate)* | ✓ | ✓ | ✓ | — | ✓ | ✓ | ✓ | ✓ |
| **Thunderstorm** *(Relocate)* | ✓ | ✓ | ✓ | ✓ | — | **✗** | **✗**\* | ✓ |
| **Heatwave** *(Relocate)* | **✗** | ✓ | ✓ | ✓ | **✗** | — | **✗** | ✓ |
| **Downpour** *(Mod)* | ✓ | ✓ | ✓ | ✓ | **✗**\* | **✗** | — | **✗**\*\* |
| **Fog** *(Mod)* | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | **✗**\*\* | — |

*\*Thunderstorm already bundles Downpour.*  
*\*\*Two Modifiers never pair without a Primary front.*

---

## 8. Implementation Deltas vs. Current Codebase

1. **`weather.gd` Schedule & Front Roster:** Add `&"debris"` (`Storm Debris`); split `FRONTS` into `SHELTER_PRIMARIES`, `RELOCATE_PRIMARIES`, and `MODIFIERS` (`rain`, `fog`); enforce the 5-night schedule table, no-repeat rule, and compatibility matrix.
2. **Squall / Lull State Machine (`weather.gd`):** Add deterministic seeded squall/lull phase timer (~15–20 s peak, ~10–15 s lull, with ~2 s telegraph lead-in) driving intensity multipliers across all 6 primary fronts, plus a `2.0 s` pre-strike telegraph before `strike()` resolves.
3. **Storm Debris System (New):** Spawn telegraphed falling wreckage projectiles targeting sky-facing surfaces around players during squalls; resolve impact damage against voxel hardness (H1–H2 smash, H3–H4 crack/breach over 2–3 hits, H5 holds) and knockback on exposed players.
4. **`wind.gd` Leeward Occlusion:** Raycast upwind (`-dir`, up to ~12 m) from affected players/rafts against static terrain (`city.world`) before applying gale push so windbreak walls and leeward canyons genuinely shelter players; deflect sprayed `Shot` trajectories in open wind.
5. **Thermal Exposure & Heatwave Superheating:** Add ambient player thermal meters (Cold Snap warmth drain attenuated by nearby fire & windbreaks; Heatwave ambient/perch baking accelerated when lingering on hot dry voxels during flares, cooled by Water/Ice/Snow or moving to cool/lower surfaces).
6. **`flood.gd` Harmful Night Water & Surge Steam:** Activate swimmer DPS, raft storm-chop heave, and material-differentiated hull erosion (`Foam` fast, `Timber` slow, `Rubber` at a quarter of Timber's rate; rate ramping `×1` to `×4` over the first three quarters of the night) strictly during `NIGHT`; during `Surge` squalls, emit scalding steam volumes (`18 HP/s` base, scaled by `s_body`) inside enclosed cavities within ~12 m above `flood.level`. Two altitude curves: `s` for forces and fields, `s_body` for body damage and exposure (see §2.2).
