# Relics Catalog, Stacking & Dealing System

Detailed systems specification for **Flooded City Tower**'s 38-relic starter catalog, 4-tier rarity system, opt-in in-world inspection, composable `Shot` geometry modifiers, stacking math, POI-weighted dealing, and solo-permadeath guardrails.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§8, §10)  
**Chemistry & Weather Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md)  
**Engine Reference:** `game/relics/relic.gd`, `game/player/relic_set.gd`, `game/player/shot.gd`, `game/world/pickups.gd`

---

## 1. Design Philosophy & Architecture

Relics are **Flooded City Tower**'s sole progression system—combining *Risk of Rain 2*'s unlimited passive stacking and Lunar-style opt-in chaos with *Balatro*'s stateful conditional scalers and retriggers.

* **Relics are Code, Not Stat Rows:** Every relic is a GDScript class (`game/relics/<id>_relic.gd`) extending `Relic` with arbitrary internal state and direct hooks (`on_gain`, `modify`, `on_shot`, `on_impact`, `on_siphon`, `on_close_blast`, `on_tick`, plus new traversal bridges `on_bounce`, `on_air_tick`, `on_land`).
* **Sprayer-First + Sprayer×Body Bridges:** ~85% of relics strictly modify siphoning, tank mix, shot geometry, recoil, and chemistry; ~4–5 relics explicitly bridge **building/elements ↔ movement/launch** (zero passive "+Max HP" or free-flight stat sticks that would break the Triangle Rule).
* **4 Color-Coded Tiers + Opt-In Inspection:** Walking near any relic in-world displays its **Title, Tier Color, and One-Line Blurb** before pressing `E`. There is no inventory screen, shop, or reroll menu—players choose on the spot whether to grab a Chaotic bargain or call a teammate over to claim a role-fitting Rare.
* **Solo-Permadeath Guardrails:** Every Chaotic relic's downside is **readable, physical, and survivable with skill** (violent recoil, live sparks, slippery fresh surfaces, unforgiving hard-ground landings, spilled oil)—never random instant-death RNG or unavoidable direct HP drain.
* **No Tank-Decay Relics:** Because tank chemistry states do not decay (`elements-and-materials.md` §7), no relic slots are wasted on state-retention timers.

---

## 2. Composable `Shot` Geometry Architecture

Replaces the earlier "last `delivery` wins" override with **orthogonal composable fields on `Shot`**, so picking up multiple Rare geometry relics always multiplies into wild new building styles (*Noita* × *RoR2* synergy):

| `Shot` Field | Base Value | Modified By | Composition Rule |
|---|---|---|---|
| `trajectory` | `&"stream"` | `Mortar` (`&"mortar"`), `Jet` (`&"jet"`) | If **both** `Mortar` and `Jet` are held → resolves to **`&"cannonball"`** (huge radius + high flat velocity + massive recoil!). |
| `veneer` | `false` | `Wide Coat` | Orthogonal flag: impact paints a wide thin surface coat (`3×` area, thin shell) instead of a deep sphere. `Mortar + Wide Coat` = giant splash painter; `Jet + Wide Coat` = long-range roof skinner. |
| `ribbon_len` | `0.0` m | `Spanning Ribbon` | Orthogonal extrusion: solid trail extruded along flight path up to `ribbon_len`. `Mortar + Ribbon` = giant arched viaduct; `Jet + Ribbon` = instant straight skybridge. |
| `pellets` | `1` | `Scatter Cluster` | Multi-projectile split fired in a spread cone. Composes with every other flag (`Scatter + Mortar` = carpet-bomb rafts; `Scatter + Ricochet` = pinball scaffolding). |
| `bounces` | `0` | `Ricochet Glob` | Bounces off solid terrain `N` times before fusing, leaving a `0.6×` splash pad on each bounce. |
| `echoes` | `0` | `Echo Nozzle` | Retriggers `N` delayed phantom copies (`0.15 s` spacing, `0` tank cost, `0.7×` size) along current aim. |

---

## 3. Stacking Math & Performance Caps

Every relic stacks **without limit** using four standard curves (modeled on *RoR2*):
* **Linear (`L`):** `base + step * (n - 1)` — predictable scaling (`Quick Pull`, `Backdraft`, `Intake`).
* **Exponential (`E`):** `base * mult^n` — explosive K/M/B progression (`Deep Tank`).
* **Hyperbolic (`H`):** `1 - 1 / (1 + k * n)` — approaches a ceiling cleanly without ever hitting 100% (`Featherweight`, `Soft Touch`, `Draft Stabilizer`, `Airbrake Siphon`).
* **Reciprocal (`R`):** `base / (1 + k * (n - 1))` — shortens shot-cadence counts or intervals with diminishing returns (`Ember/Rime/Arc Cadence`, `Salvo Pump`).

### `dk_voxel` Engine Safety Soft-Caps (Overflow Conversion)
To keep 60 fps on M1 hardware even at 15+ stacks while letting HUD numbers still explode into K/M/B:
* **`dig_radius` soft-cap = `5.5 m`** (11 m diameter). Stacks pushing past `5.5 m` convert excess multiplier 1:1 into **bonus harvested unit yield** (multiplying tank fill into millions without spiking chunk remeshing).
* **`shot_radius` soft-cap = `3.5 m`** (7 m diameter). Stacks pushing past `3.5 m` convert excess multiplier into **free-shot efficiency** (reduced unit cost + bonus structural impact reach).
* **`reach` soft-cap = `28.0 m`** (within loaded voxel collision radius).
* **`pellets × (1 + echoes)` hard-cap = `18` projectiles per trigger pull** (excess stacks increase per-pellet radius/efficiency instead).

---

## 4. Complete 38-Relic Starter Catalog

### 4.0 Starter Relic — Ember-Crimson (1 Relic, Starter Pier Only)

| # | Relic ID | Title | One-Line Blurb | Effect & Stacking (`n` = stacks) | Curve | Key Hook(s) |
|---:|---|---|---|---|---|---|
| 0 | `bloody_burn` | **Bloody Burn** | *Restores 10 HP every minute.* | Starter Pier relic only. While wounded, restores `+10 HP` every `60 s` (`HEAL_AMOUNT * stacks`): fall damage first, then the largest other wound. Never mends flood wounds or clears weather Frost or Scorch; timer resets when nothing it can mend is left or `DEAD`. Distinct ember-crimson color; `weight() = 0.0` (never randomly dealt). | Fixed | `on_tick` |

### 4.1 Common Tier — White (11 Relics)
*Core excavation, tank scale, build cadence, and foundational traversal bridges.*

| # | Relic ID | Title | One-Line Blurb | Effect & Stacking (`n` = stacks) | Curve | Key Hook(s) |
|---:|---|---|---|---|---|---|
| 1 | `intake` | **Intake** | *Carve harder materials (+1 tier).* | `+1` `carve_hardness` per stack up to `5`. **Overflow past H5:** `+20%` `dig_radius` per extra stack (never dead). | L | `modify` |
| 2 | `deep_tank` | **Deep Tank** | *Doubles tank capacity.* | `tank_capacity × 2^n` (drives K/M/B rolling HUD numbers). | E | `modify` |
| 3 | `wide_bore` | **Wide Bore** | *Carves wider siphon craters.* | `dig_radius × (1 + 0.20 * n)` (soft-cap `5.5 m`; overflow → unit yield). | L | `modify`, `on_siphon` |
| 4 | `quick_pull` | **Quick Pull** | *Faster siphon pulse rate.* | `dig_rate × (1 + 0.25 * n)`. | L | `modify` |
| 5 | `long_reach` | **Long Reach** | *Siphon and spray from further away.* | `reach × (1 + 0.25 * n)` (soft-cap `28 m`). | L | `modify` |
| 6 | `heavy_shot` | **Heavy Shot** | *Sprays larger building mass.* | `shot_radius × (1 + 0.18 * n)` (soft-cap `3.5 m`; overflow → efficiency). | L | `modify` |
| 7 | `fast_trigger` | **Fast Trigger** | *Faster spray cadence.* | `fire_rate × (1 + 0.25 * n)`. | L | `modify` |
| 8 | `backdraft` | **Backdraft** | *Stronger spray recoil thrust.* | `recoil × (1 + 0.35 * n)` (faster raft propulsion & jump-boosts). | L | `modify` |
| 9 | `featherweight` | **Featherweight** | *Chance for shots to cost zero tank.* | `1 - 1/(1 + 0.18 * n)` chance (`15%`, `26%`, `35%`...) a shot consumes `0` units. | H | `on_shot` |
| 10 | `salvo_pump` | **Salvo Pump** | *Every Nth siphon pulse yields double.* | Every `max(2, 7 - n)`th siphon pulse doubles tank units gained (`×2`). | L | `on_siphon` |
| 11 | `soft_touch` | **Soft Touch** *(Bridge)* | *Your own sprayed builds cushion falls.* | Landing on player-sprayed voxels reduces fall damage by `1 - 1/(1 + 0.55 * n)` (`35%`, `52%`...) & dampens knockback. | H | `on_land` |

### 4.2 Uncommon Tier — Green (12 Relics)
*Reactive chemistry triggers, Balatro-style conditional scalers, and Sprayer×Body synergies.*

| # | Relic ID | Title | One-Line Blurb | Effect & Stacking (`n` = stacks) | Curve | Key Hook(s) |
|---:|---|---|---|---|---|---|
| 12 | `mix_catalyst` | **Mix Catalyst** | *More materials in tank = bigger, faster spray.* | Per distinct material held in tank (`k`): `shot_radius × (1 + 0.10*n*k)` & `fire_rate × (1 + 0.12*n*k)`. Rewards messy mixed tanks. | L | `modify` |
| 13 | `altitude_amp` | **Altitude Amplifier** | *Higher altitude boosts reach and shot speed.* | Up to `+50% + 35%*(n-1)` `reach` and `shot_speed`, scaled linearly from `0` at waterline to full at `+80 m` above flood. | L | `modify` |
| 14 | `magnetic_bore` | **Magnetic Bore** | *Siphoning yanks nearby shards and relics in.* | Every siphon pulse pulls loose shards, small fragments, and metallic relics within `6 + 3*(n-1)` m directly toward your nozzle. | L | `on_siphon` |
| 15 | `ember_cadence` | **Ember Cadence** | *Every Nth shot arrives superheated and burning.* | Every `round(8 / (1 + 0.35*(n-1)))`th shot (`8, 6, 5, 4...`, min 2) stamps `750°C` + `fire_strength 1.0`. Triggers surprise Steam Geysers & Oil blasts. | R | `on_shot` |
| 16 | `rime_cadence` | **Rime Cadence** | *Every Nth shot arrives deeply frosted.* | Every `round(8 / (1 + 0.35*(n-1)))`th shot (min 2) stamps `frost 1.0`, `-20°C`. Crusts Sea-Ice, forges Permafrost, cracks wet concrete. | R | `on_shot` |
| 17 | `arc_cadence` | **Arc Cadence** | *Every Nth shot arrives live-charged.* | Every `round(10 / (1 + 0.35*(n-1)))`th shot (min 3) stamps `charge 1.0`. Energizes Rubber pads, magnetizes steel, remote-detonates Oil. | R | `on_shot` |
| 18 | `flash_set` | **Flash-Set** | *Wet soft sprays harden instantly into Permafrost.* | Spraying wet `Rubble`, `Sand`, or `Sludge` hardens immediately on impact into H3 `Permafrost` across `1.0 + 0.8*(n-1)` m radius. | L | `on_impact` |
| 19 | `siphon_momentum` | **Siphon Momentum** | *Sustained digging ramps speed and bore size.* | Each continuous second siphoning builds `+5%` `dig_radius` and `+5%` `fire_rate` up to `+50% * n`; decays over `3 s` idle. | L | `on_siphon`, `on_tick`, `modify` |
| 20 | `thermal_siphon` | **Thermal Siphon** | *Siphoning live elements supercharges spray.* | Siphoning hot (`>200°C`), frosted (`>0.5`), or charged (`>0.5`) matter grants `+30%` `fire_rate` & `+20%` `reach` for `6 + 3*(n-1)` s. | L | `on_siphon`, `on_tick`, `modify` |
| 21 | `draft_stabilizer` | **Draft Stabilizer** | *Spraying anchors you against Cyclone wind.* | While spraying, Cyclone wind push on you and shot wind deflection are reduced by `1 - 1/(1 + 0.8 * n)` (`44%`, `62%`...). | H | `on_tick`, `on_shot` |
| 22 | `airbrake_siphon` | **Airbrake Siphon** *(Bridge)* | *Siphoning mid-air brakes your fall.* | Holding Siphon airborne slows descent by `1 - 1/(1 + 0.55 * n)` (`35%`, `52%`...) and nudges you upward if carving a wall within reach. | H | `on_air_tick` |
| 23 | `rebound_charge` | **Rebound Charge** *(Bridge)* | *Rubber and Steam launches supercharge next shots.* | Launching off `Rubber` or a `Steam Geyser` makes your next `3 + 2*(n-1)` shots fire at `1.8×` radius and `0` tank cost. | L | `on_bounce`, `on_shot` |

### 4.3 Rare Tier — Gold (8 Relics)
*Composable geometry benders, retriggers, and scarcity-breaking alchemy.*

| # | Relic ID | Title | One-Line Blurb | Effect & Stacking (`n` = stacks) | Curve | Key Hook(s) |
|---:|---|---|---|---|---|---|
| 24 | `mortar` | **Mortar** | *Fires massive lobbed artillery globs.* | Sets `trajectory = &"mortar"` (`&"cannonball"` if `Jet` held): `radius × (2.0 + 0.35*(n-1))`, `cost × 4`, `speed 14`, `gravity 18`, `cooldown 0.55 s`, `recoil × 2.0`. | L | `on_shot` |
| 25 | `jet` | **Jet** | *High-velocity beam with fierce recoil.* | Sets `trajectory = &"jet"` (`&"cannonball"` if `Mortar` held): `speed × (1.8 + 0.3*(n-1))`, `gravity × 0.25`, `fire_rate × 1.8`, `recoil × (2.5 + 0.6*(n-1))`. | L | `on_shot` |
| 26 | `wide_coat` | **Wide Coat** | *Paints wide thin surface veneers.* | Sets `veneer = true`: impacts paint a `3.0 + 0.8*(n-1)`× surface-area thin shell (stretches scarce Rubber/Oil across whole roofs or coats icy faces and ramps). | L | `on_shot`, `on_impact` |
| 27 | `spanning_ribbon` | **Spanning Ribbon** | *Extrudes solid bridges across mid-air gaps.* | Sets `ribbon_len = 8.0 + 4.0*(n-1)` m: shots extrude a continuous solid walkway along flight path (costs units proportional to length). | L | `on_shot`, `on_impact` |
| 28 | `scatter_cluster` | **Scatter Cluster** | *Splits every spray into a wide multi-pellet fan.* | Sets `pellets += 2 * n` (`3, 5, 7...`), each at `0.7×` radius, total `cost × 1.5`. Instant scaffolding & carpet-bomb raft hulls. | L | `on_shot` |
| 29 | `ricochet_glob` | **Ricochet Glob** | *Shots bounce off walls, painting stepping-pads.* | Adds `+1 * n` solid bounces before final fuse, leaving a `0.6×` pad on each bounce—banks builds around overhangs and up chimneys. | L | `on_shot`, `on_impact` |
| 30 | `echo_nozzle` | **Echo Nozzle** | *Fires free delayed phantom echo shots.* | Adds `+1 * n` delayed echo shots (`0.15 s` apart, `0` tank cost, `0.7×` radius) following live aim. | L | `on_shot` |
| 31 | `alchemist_press` | **Alchemist's Press** | *Transmutes soft rubble into Foam, Rubber, or Oil.* | Siphoning H1 soft debris converts `min(50%, 15% + 10%*(n-1))` into `Foam`; every `round(12 / (1 + 0.4*(n-1)))`th pulse condenses scarce **`Rubber`** (if wet/cold) or **`Oil`** (if hot/charred). | L / R | `on_siphon` |

### 4.4 Chaotic Tier — Purple (6 Relics, Opt-In Lunar Bargains)
*Massive building/traversal power paired with readable, physical, slapstick downsides—all solo-permadeath navigable.*

| # | Relic ID | Title | One-Line Blurb | Upside & Stacking | Physical Downside | Key Hook(s) |
|---:|---|---|---|---|---|---|
| 32 | `overpressure` | **Overpressure** | *Huge fast builds—with violent kickback.* | `shot_radius × (1.6 + 0.3*(n-1))`, `fire_rate × (1.4 + 0.2*(n-1))`. | **`recoil × 2.8^n`** — rapid spraying violently hurls careless builders backward off narrow roofs! | `modify` |
| 33 | `volatile_sparks` | **Volatile Sparks** | *Giant fast tank—impacts shower live sparks.* | `tank_capacity × 1.8^n`, `shot_speed × (1.5 + 0.25*(n-1))`. | Every impact emits live sparks (`500°C`, `fire_strength 0.8`)—igniting dry timber shelters or **detonating oiled roofs**! | `modify`, `on_impact` |
| 34 | `slick_surge` | **Slick Surge** | *Hyper cadence & raft thrust—wet slippery builds.* | `fire_rate × (1.7 + 0.35*(n-1))`, `recoil × (1.6 + 0.3*(n-1))`. | Freshly sprayed solids start soaked (`wetness 0.8` for `6 s`)—slick slides, Cold Snap flash-ice, and Thunderstorm shock risk! | `modify`, `on_impact` |
| 35 | `skyhook_recoil` | **Skyhook Recoil** *(Bridge)* | *Spray downward mid-air to rocket-fly—harder falls.* | Spraying downward (`pitch < -45°`) while airborne gives **`4.0 + 1.5*(n-1)`× upward rocket thrust**. | Landing on H3–H5 hard surfaces deals **`+30% * n` fall damage**—overshooting without water or a Foam/Rubber pad kills! | `on_shot`, `on_land` |
| 36 | `compactor_core` | **Compactor Core** | *Auto-hardens builds to Concrete—cannot seed rafts.* | `shot_radius × (1.5 + 0.25*(n-1))` & upgrades sprayed H1→H2 (`Timber`/`Ice`), H2→H3 (`Concrete`) on impact. | **All sprayed shots sink on bare open sea** (cannot start new rafts; can still armor an existing hull!). | `on_shot`, `on_impact` |
| 37 | `blast_core` | **Blast-Core** | *Double Oil explosions—shots periodically drip Oil.* | Oil explosion radius & launch impulse `× (2.0 + 0.4*(n-1))` (forging huge blast-jumps & craters). | Every `max(3, 7 - n)`th shot splashes live `Oil (0.5)` on impact—turning your fort into a live bomb near sparks or lightning! | `modify`, `on_impact` |

---

## 5. Seed Dealing, POI Quotas & Tier Weights

### 5.1 Per-POI Guaranteed Relics & Guaranteed `Intake` per Seed
Dealing no longer globally shuffles and truncates to `32`; each seed fills deterministic per-POI quotas on the generator's apex-first crate spots, plus the single Starter Pier relic:

| POI Archetype | Crate Tier | Guaranteed Relics / POI | Spot Allocation (Apex-First) |
|---|---|---:|---|
| **Starter Pier** | Fixed | **1** | `Bloody Burn` on tip plinth |
| **Sunken Island** | `crate_low` | **2** | 1 on apex crest + 1 pedestal/secondary spot |
| **Ruin Cluster** | `crate_low` | **2** | 1 on highest roof + 1 pedestal/secondary spot |
| **Smoldering Freighter (Ship)** | `crate_mid` | **3** | 2 on apex/upper deck + 1 secondary/pedestal spot |
| **Fractured Seawall** | `crate_mid` | **3** | 2 on bastion crown + 1 secondary/pedestal spot |
| **Floating Island** | `crate_high` | **3** | 3 on summit/crown spot(s) |
| **Beacon Spire** | `crate_high` | **4** | 3 on primary crown + 1 secondary upper spot |

* **Total Relics Dealt:** ~**68–72** per seed (solo baseline), guaranteeing every non-skyline POI has meaningful relic rewards—never an empty Ship or Island.
* **Guaranteed `Intake` Relics:** `4` per seed, with at least `2` below `45 m` and `1` on the anchor Sunken Island directly behind the Starter Pier (preferring a visible chest spot).
* **Spot Density & Spacing (`CityTerrain::place_chests`, `Pickups`):** Strictly **`1` chest per spot** (no multi-relic clusters), enforcing `>= 14.0 m` minimum separation between any two visible chests (~2/3 visible across apexes, pedestals, and scenic ledges; ~1/3 physically buried inside POI-matched diggable SDF mounds unlocked via native voxel siphoning, with automatic burial fallback if a compact POI cannot fit another visible spot at `>= 14 m`).

### 5.2 Tier Drop Weights by POI Danger Tier
Higher-risk landmarks pull players aggressively by skewing heavily toward Rare and Chaotic pools:

| Spawn Tier | Typical POI Elevation | Common | Uncommon | Rare | Chaotic |
|---|---|---:|---:|---:|---:|
| **`crate_low`** | Sunken Islands, Piers, Low Ruins *(drowns Nights 1–2)* | **72%** | 20% | 5% | 3% |
| **`crate_mid`** | Smoldering Freighters, Seawalls, Mid Ruins *(drowns Nights 2–3)* | **50%** | **30%** | 14% | 6% |
| **`crate_high`** | Floating Islands, Beacon Spire Crown *(survives all 5 nights)* | 25% | **30%** | **30%** | **15%** |

*Within each tier, relics roll equally by default (`weight() = 1.0`), except `Intake` has `weight() = 0.5` in random rolls since guaranteed copies are already placed, and `Bloody Burn` has `weight() = 0.0` (never randomly dealt).*

---

## 6. Implementation Deltas vs. Current Codebase

1. **`relic.gd`:** Remove `on_kill(mutant)` (no enemies); add tier metadata (`func tier() -> StringName`, `&"common"|&"uncommon"|&"rare"|&"chaotic"`), plus 3 lightweight traversal bridge hooks: `on_bounce(source: StringName)`, `on_air_tick(dt: float)`, and `on_land(material: int, impact_speed: float, was_player_built: bool) -> float`.
2. **`shot.gd`:** Replace single `delivery` enum with composable fields (`trajectory`, `veneer`, `ribbon_len`, `pellets`, `bounces`, `echoes`) and update `siphon_sprayer.gd` firing/impact pipelines to execute all flags cleanly within the 18-projectile cap.
3. **`pickups.gd` & `pickup.gd`:** Add tier-aware weighted rolling by spawn tier (`crate_low` / `crate_mid` / `crate_high`), squad-size scaling, tier color/silhouette visuals, and in-world look-at floating preview (`title` + `blurb`) before pressing `E`.
4. **Soft-Cap Overflow (`siphon_sprayer.gd`):** Implement the `dig_radius` (`5.5 m`) → unit-yield conversion and `shot_radius` (`3.5 m`) → cost-efficiency conversion so unlimited stacking scales HUD numbers smoothly into K/M/B at 60 fps.
5. **Relic Scripts (`game/relics/`):** Upgrade the 11 existing placeholder scripts and implement the remaining 26 scripts registered in `Relics.ALL`.
