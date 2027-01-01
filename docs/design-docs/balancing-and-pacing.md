# Core Balancing, Pacing & Survival Tuning

Numeric tuning baseline for **Flooded City Tower**'s 5-night clock, permanent flood curve, Triangle Rule building vs. chemistry/launch economy, Dawn-only health model, fall-damage hardness curve, weather/hazard lethality, and solo-permadeath vs. 2–4 player co-op scaling.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§3–§4, §7, §10)  
**System Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md), [relics.md](relics.md), [archipelago-and-pois.md](archipelago-and-pois.md)  
**Engine Reference:** `game/run/run_clock.gd`, `game/player/player.gd`, `game/player/climb.gd`, `game/player/wounds.gd`, `game/player/siphon_sprayer.gd`, `game/player/tank.gd`, `game/run/weather.gd`

> **Tuning Note:** Per project philosophy, balance is finalized by **hand playtests** (no automated balance bots). Every value below is a coherent, cross-checked starting point designed so all five systems reinforce each other from the first playtest.

---

## 1. Run Clock & 5-Night Flood Curve

### 1.1 Cycle Pacing (42:30 Total Run to Dawn 6)
| Phase | Duration | Key Events & Player Verbs |
|---|---:|---|
| **Day (first half)** | `2:30` (`150 s`) | Sail, raid low/mid POIs before tonight's flood claims them, harvest scarce Rubber & Oil, gather relics. |
| **Day (Midday → Dusk)** | `2:30` (`150 s`) | Tonight's weather front(s) appear on the upwind horizon of the sky dome. Choose **Fortify vs. Relocate** and gather required materials/elements. |
| **Dusk** | `1:00` (`60 s`) | Siren & darkening sky; weather ramps `0% → 100%`; sea remains navigable—final sprint to shelter or tower start. |
| **Night** | `2:30` (`150 s`) | Permanent flood rises over first `125 s` (`RISE_SHARE = 0.833`); sea turns **Harmful Night Water**; active front(s) run **Squall (`15–20 s`) / Lull (`10–14 s`)** cycles. |
| **Dawn** | Instant transition | Storm clears, sea calms at permanent new level, **all living players heal to `100 HP`**, 6 Foam/Timber pieces wash up near each player. **Dawn 6 = Rescue (Victory).** |

### 1.2 Permanent Flood Rise Curve (`RunClock.RISES`, `WORLD_SCALE = 1.5`)
| Night | Base Rise | Cumulative Flood Level | World & Strategic Milestone |
|---|---:|---:|---|
| **Start (Dawn 1)** | — | `0 m` | Start bay, timber wreck, clear sightlines. |
| **Night 1 → Dawn 2** | `+22 m` | **`22 m`** | Swallows low piers & lower Sunken Island terraces; Freighters remain exposed. |
| **Night 2 → Dawn 3** | `+32 m` | **`54 m`** | **Permanently drowns Islands & Wrecked Freighters** (and their Rubber/Oil/Boiler sources). |
| **Night 3 → Dawn 4** | `+42 m` | **`96 m`** | **Submerges most skyline buildings** (only the tallest ridge peaks, up to about `105 m`, still break the surface). Late game shifts to player towers, Seawall crowns, Floating Islands, and the Spires. |
| **Night 4 → Dawn 5** | `+42 m` | **`138 m`** | **Drowns the remaining Seawalls** and starts on the lower Floating Islands. Higher ones, the Spires, and player towers remain dry. |
| **Night 5 → Dawn 6** | `+42 m` | **`180 m`** | **Drowns most Floating Islands** (tops `135–195 m`). Survival means the highest of them, a Spire crown (`215–290 m`), or a player tower until rescue. |

---

## 2. Movement, Vertical Building & Sprayer Economy (The Triangle Rule)

Sprayed construction, chemistry/launch, and reading free terrain jump routes are tuned neck-and-neck so every way up competes genuinely with spending tank stock:

### 2.1 Player Movement (`player.gd`, `climb.gd`)
| Parameter | Value | Design Intent |
|---|---:|---|
| Walk / Sprint / Swim speed | `5.0` / `8.0` / `3.5 m/s` | Crisp platforming; slow swimming makes rafts essential. |
| Jump velocity / Gravity | `9.0` / `24.0` | About `1.7 m` of hop. |
| Rubber jump / Charged jump | `18.3` / `27.7 m/s` (apex about `7` / `16 m`) | Press jump while on rubber. Charged rubber throws along the surface normal. Landing on rubber does no damage and bounces at `0.8`. |
| Climb speed / Slide-down | `2.2` / `6.6 m/s` | `S` slides down fast. |
| Mantle | up to `1.65 m` | |
| Grip drain, moving | `0.24 /s` (about `4 s`, `9 m` of dry wall) | A single pitch, not a way up a tower. |
| Grip drain, hanging still | `0.045 /s` (about `22 s`) | |
| Overhang drain | up to `3×` | |
| Wet / frosted / oiled faces | rhythmic slips; moving drain `× (1 + 1.4 × slip)` | |
| Glass / ice faces | constant `2.8 m/s` slide, `0.38 /s` drain | |
| Lunge / Kick-off cost | `0.25` / `0.15` | |
| Clutch window at zero grip | `0.35 s` | One last lunge or kick. |
| Refill | `0.65 /s` on ground or swimming | No mid-air refill. |
| Wind | drains grip; at `18 m/s²` or more it rips the climber off | |
| No deep diving | Surface swimming only | No breath or drowning. |

Siphoning and spraying are locked while climbing or mantling, or while carrying a toy.

### 2.2 Siphon-Sprayer Base Economy (`siphon_sprayer.gd` & `tank.gd`)
| Parameter | Base Value (0 Relics) | Notes |
|---|---:|---|
| `tank_capacity` | `100` units (`52 m³`) | `1 unit = 0.52 m³`; LIFO layers, oldest trimmed first when full; no state decay. |
| `dig_radius` / `dig_rate` | `1.50 m` / `6 /s` | A full terrain sphere is about `27` units; a sea-water pulse is `12`. |
| `reach` / `carve_hardness` | `4.0 m` / `1` | |
| Base solid shot | radius `1.0 m`, `26 m/s`, gravity `14`, `8` units (volume-priced), cooldown `0.18 s`, recoil `0.6` | About 12 boulders per full tank. Non-water shots recoil half as much. |
| Elemental splash | cost `2` (water) or `3`, cooldown `0.10 s` | Chemistry only, no solid voxels. |
| Close-range pulse (tap `< 0.15 s`) | `1.5 m`, costs `1` unit | Shoves loose bodies. Only replaces the shot when something loose is in range. |

## 3. Health, Dawn-Only Recovery & Fall Damage

### 3.1 Health & Recovery Rules (*PEAK* Compounding Bar)
* **Max Health:** `100 HP`.
* **One Compounding Bar:** Every hit stays on the bar as what caused it (`game/player/wounds.gd`), from the right, beside the weather's **Frost** (`cold * 100`) and **Scorch** (`heat * 100`). Remaining health is `effective_health = max(0, 100 - all wounds - (cold + heat) * 100)`; at `0` the player dies/downs, whatever mix got there.

| Wound | Causes | Fades at (HP/s) |
|---|---|---|
| **Fall** | landings only | never |
| **Burn** | on fire, lava, brazier, steam leak, scalding water, explosions | `1`; `5` while wet; `3` near ice or cold |
| **Frost** | cryo vent | `1`; `5` near fire |
| **Flood** | swimming in harmful night water | `1`; nothing helps |
| **Shock** | lightning, pylon, grate, spark box, charged body | `1`; `5` standing on rubber |
| **Poison** | thorn vines | `1` |
| **Bruise** | storm debris | `1` |

* **Fade Delay:** each type starts to fade `3.0 s` after its own last hit.
* **Immediate Counterplay:** Fire within `6 m` drains Frost (full meter in `3.0 s`); a wet body, wet or icy footing, or nearby cold drains Scorch (full meter in `3.5 s`). Exposure no longer waits a hidden two-stage timer or ticks a separate `5 HP/s` once full.
* **Fall Damage Never Regenerates (Except `Bloody Burn`):** The **Starter Pier** relic **`Bloody Burn`** mends **`+10 HP` every `60 s`**: fall damage first, then the largest other wound. It never mends flood wounds or clears weather Frost or Scorch.
* **Dawn Full Reset:** Reaching **Dawn** restores every living player to **`100 HP`** and clears every wound, Frost and Scorch.
* **Permadeath:** at `effective_health <= 0` the run ends. Downed and revive states for co-op are **not built**.

### 3.2 Fall Damage by Landing Material Hardness
* **Safe Drop Threshold:** `<= 5.0 m` vertical drop = **`0 HP`** on any material.
* **Deep Daytime Water (`>= 1.5 m` deep):** **`0 HP`** from any height. *(Night water still breaks impact, then immediately applies Harmful Night Water DPS.)*
* **Formula:** `damage = max(0.0, fall_meters - 5.0) * 5.0 * tier_multiplier`

| Fall-Damage Tier | Materials | Multiplier | `10 m` Drop | `15 m` Drop | `25 m` Drop | Lethal Height |
|---|---|---:|---:|---:|---:|---:|
| **Cushion-Bounce** | `Rubber` | `0.00×` | `0 HP` (+ bounce) | `0 HP` (+ bounce) | `0 HP` (+ bounce) | Never |
| **Soft Cushion** | `Foam`, `Snow`, `Rubble`, `Sand`, `Sludge`, `Char`, `Overgrowth`, `Foliage` | `0.15×` | `4 HP` | `8 HP` | `15 HP` | `138 m` |
| **Medium** | `Timber`, `Fuel`, `Broken Concrete` | `0.60×` | `15 HP` | `30 HP` | `60 HP` | `38.3 m` |
| **Hard** | `Ice`, `Glass`, `Permafrost` | `1.00×` | `25 HP` | `50 HP` | **`100 HP`** | `25.0 m` |
| **Lethal** | `Concrete`, `Brick`, `Moss/Weathered Stone`, `Rock`, `Cliff Rock`, `Rusted Steel`, `Steel`, `Foundation` | `1.60×` | `40 HP` | `80 HP` | **`160 HP`** | **`17.5 m`** |

*Design Check:* A `22 m` Oil Blast-Jump onto concrete kills you cleanly (`136 HP`), while landing on a sprayed `Foam` catch-pad deals only `13 HP`—making gravity + landing prep the core traversal skill!

---

## 4. Weather, Flood & Chemistry Lethality

All values below are **flat world-wide (no altitude scaling)** at full Nights 2–5 intensity (`1.0×`). **Night 1** scales weather rates, wind/debris intensity, and direct weather damage by **`0.45×`** (`NIGHT1_SCALE`, lengthening exposure fill times by `~2.2×` and lightning intervals to `15 s` lull / `10 s` squall).

| Hazard Source | Buildup / Telegraph | Damage / Effect | Time-to-Kill (from `100 HP`) | Primary Counterplay |
|---|---|---|---:|---|
| **Harmful Night Water** | Instant on immersion during `NIGHT` | **`14 HP/s`** | `~7.1 s` | Get out immediately, spray Foam/Rubber raft underneath, or brief Sea-Ice sprint. |
| **Blizzard (`&"cold"`)** | Compounding **Frost** fills in **`20 s`** lull (`10 s` exposed squall; `2×` wet; `1.5×` Steel/Ice/Snow/Permafrost; `0.65×` Foam/Rubber/Timber; `5 s` floor); drains in `3 s` within `6 m` of fire | **`100` Frost at full** (`cold * 100` effective HP); lethal when **Injury + Frost + Scorch >= `100`** | `~5–20 s` alone; faster with any Injury | Windbreak shelter + stoked `Timber`/`Char` hearth (squalls snuff open fires), torch-hops, Foam footing, a ship boiler, or a lava pool. |
| **Heatwave (`&"heat"`)** | Compounding **Scorch** fills continuously under open sky in **`20 s`** lull / **`11 s`** flare (`1.35×` stone/metal, `0.7×` Foam); **`12 s`** on superheated `>= 65°C` ground even under shade; drains in `3.5 s` when cooled (`8 s` in cool shade lull) | **`100` Scorch at full** (`heat * 100` effective HP); lethal when **Injury + Frost + Scorch >= `100`** | `~8–20 s` alone; faster with any Injury | Splash `Water`/`Ice`/`Snow`, hop off superheated flares, hug shade between flares, or rush a cryo tank or ice core. |
| **Tempest Gale (`&"tempest"`)** | `~2.0 s` telegraph + lull heading rotation (`±90°–135°`) | **`0 HP` direct** — **`2800 N/m²`** (`24.5 m/s²` player accel, strips windward climbers, `~12.25 m/s` drift) | Lethal via fall / night sea | Reposition to rotating leeward side, build windward corners, ballast/magnet-anchor rafts, or ride tailwind launches. |
| **Tempest Angled Wreckage (`&"tempest"`)** | `1.2 s` surface-aligned ring along wind-slanted trajectory | **`30 HP`** + climb release + **`12 m/s`** downwind knockback | 4 direct hits (or 1 fall!) | H3–H5 leeward/windward cover (`Concrete`/`Permafrost`/`Steel`), patch H3–H4 breaches in lulls. |
| **Thunderstorm Bolt (`&"thunder"`)** | `2.0 s` bright blue static crackle + local camera shudder (`9.0 s` lull / `5.5 s` squall) | **`55 HP`** direct (`<= 2 m`); **`22 HP`** + `charged` floor pulse (`<= 9 m` or thick-building conduction) | 2 direct bolts / 5 pulses | Scarce `Rubber` canopies/floors (ignite strike 3, breach strike 4), disconnected built `Steel` rods (overload strike 3), `Frost` circuit-breaking, or leaping on telegraph. |
| **Active Fire (Burning Body)** | Ignited by flames / burning voxels | **`5 HP/s`** | `~20 s` | Spray Water/Frost at feet or jump into the daytime sea. |
| **Charged Body** | Touching charge | **`8 HP/s × charge`** | varies | Get off the conductor; stand on rubber. |
| **Lava Pool** | Glow | `18 HP/s` on contact, plus heat | `~6 s` | Quench it with water or frost into walkable rock. |
| **Arc Pylon / Electrified Grate** | Arcs | `14` / `12` per shock, with knockback | | Rubber within `1.2 m`; siphoning the grate discharges it for `6 s`. |
| **Steam Leak / Cryo Vent** | Jet or cone | `12` / `10 HP/s` | | Plug with sprayed solids; a wet body rides the steam safely. |
| **Thorn Vines** | Visible briar | `12` on entry plus `8 HP/s` | | Burn them, or frost then blast them. |
| **Brazier / Campfire / Boiler contact** | Flame | `10 HP/s` | `~10 s` | Keep off it. |
| **Spark Box / Battery contact** | Arcs | `6` per shock | | Keep off it. |
| **Oil Explosion (Player)** | `0.4 s` Fire sizzle / `0 s` Spark | **`5 HP`** chip/flinch + huge `18–25 m` launch | Negligible direct (fall kills!) | Aim blast-jumps into deep daytime water or onto `Foam`/`Rubber` pads. |
| **Steam Geyser / Charged Rubber** | Reaction trigger | **`0 HP`** (`14 m` updraft / about `16 m` directional launch) | Never direct (fall kills!) | Core multiplicative vertical traversal. |

### Harmful Night Water Hull Erosion Curve
Hull erosion is a per-voxel rate on every submerged buoyant voxel of a floating raft (whole submerged surface, not one waterline layer). The rate ramps from **`×1` at nightfall to `×4` by three quarters of the night**; storm chop rolls rafts so more of them gets wet. Only floating rafts erode: sprayed static structure under the flood is left alone. The windows below are for a typical day raft (about 9 m³, a 3 × 3 m deck 1 m thick) at nightfall; a raft at `MAX_RAFT_VOLUME` (`120 m³`) of any one buoyant material, flat slab or cube, sinks before the night ends.

| Raft Hull Material | Erosion Rate in `NIGHT` Water | Emergency Survival Window |
|---|---|---:|
| **`Sea-Ice` Crust** | Fast melt | `~10 s` |
| **`Foam` (H1)** | Fast submerged-surface dissolution | `~25 s` |
| **`Timber` (H2)** | Slow submerged-surface dissolution | `~75 s` |
| **`Rubber` (H2, Scarce)** | A quarter of Timber's rate (still tossed by storm chop) | Buys time, not the night (all-Rubber still sinks before dawn) |

---

## 5. Player Count

The game is **solo only**. No networking, downed state or revive exists, and relic and `Intake` counts do not scale. Health, exposure, grip, tank and relics are all stored per `Player`, so a later networking pass can add players. The 2–4 player goal in the GDD stands as future work.

Each dawn washes up 6 `Foam`/`Timber` pieces per player. Separately, a standing field of up to 32 floating chunks is kept around each player (64 in total) and replenished as they are harvested (`game/world/flotsam.gd`).

---

## 6. Open Tuning Questions

Balance is set by hand playtests; no automated balance bots. Not yet judged in play: whether `100` units and `8`-unit boulders make building competitive with a `9 m` climb, and whether unlimited hazard siphon sources make elemental scarcity meaningless.
