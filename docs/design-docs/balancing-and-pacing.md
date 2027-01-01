# Core Balancing, Pacing & Survival Tuning

Numeric tuning baseline for **Flooded City Tower**'s 5-night clock, permanent flood curve, Triangle Rule building vs. chemistry/launch economy, Dawn-only health model, fall-damage hardness curve, weather/hazard lethality, and solo-permadeath vs. 2–4 player co-op scaling.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§3–§4, §7, §10)  
**System Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md), [relics.md](relics.md), [archipelago-and-pois.md](archipelago-and-pois.md)  
**Engine Reference:** `game/run/run_clock.gd`, `game/player/player.gd`, `game/player/siphon_sprayer.gd`, `game/player/tank.gd`, `game/run/weather.gd`

> **Tuning Note:** Per project philosophy, balance is finalized by **hand playtests** (no automated balance bots). Every value below is a coherent, cross-checked starting point designed so all five systems reinforce each other from the first playtest.

---

## 1. Run Clock & 5-Night Flood Curve

### 1.1 Cycle Pacing (~42:30 Total Run to Dawn 6)
| Phase | Duration | Key Events & Player Verbs |
|---|---:|---|
| **Day (Early)** | `2:30` (`150 s`) | Sail, raid low/mid POIs before tonight's flood claims them, harvest scarce Rubber & Oil, gather relics. |
| **Day (Midday → Dusk)** | `2:30` (`150 s`) | Tonight's weather front(s) & Cyclone heading appear unmistakably on the horizon (`FrontSky`). Choose **Fortify vs. Relocate** and gather required materials/elements. |
| **Dusk** | `1:00` (`60 s`) | Siren & darkening sky; weather ramps `0% → 100%`; sea remains navigable—final sprint to shelter or tower start. |
| **Night** | `2:30` (`150 s`) | Permanent flood rises over first `125 s` (`RISE_SHARE = 0.833`); sea turns **Harmful Night Water**; active front(s) run **Squall (`15–20 s`) / Lull (`10–15 s`)** cycles. |
| **Dawn** | Instant transition | Storm clears, sea calms at permanent new level, **all living players heal to `100 HP`**, downed co-op teammates wake (`100 HP`, empty tank), fresh Foam/Timber flotsam washes up. **Dawn 6 = Rescue (Victory).** |

### 1.2 Permanent Flood Rise Curve (Aligned with `WORLD_SCALE = 1.5`)
| Night | Base Rise | Cumulative Flood Level | World & Strategic Milestone |
|---|---:|---:|---|
| **Start (Dawn 1)** | — | `0 m` | Start bay, timber wreck, clear sightlines. |
| **Night 1 → Dawn 2** | `+22 m` | **`22 m`** | Swallows low piers & lower Sunken Island terraces; Freighters remain exposed. |
| **Night 2 → Dawn 3** | `+32 m` | **`54 m`** | **Permanently drowns Sunken Islands & Smoldering Freighters** (and their Rubber/Oil/Boiler sources). |
| **Night 3 → Dawn 4** | `+42 m` | **`96 m`** | **Submerges virtually all conventional city skyscrapers!** Late game shifts to player towers, Seawall crowns, Floating Islands, & Spire. |
| **Night 4 → Dawn 5** | `+42 m` | **`138 m`** | **Drowns Fractured Seawalls & Cryo-Vaults.** Only Floating Islands (`135–195 m`), Beacon Spire (`215–290 m`), and player towers remain dry. |
| **Night 5 → Dawn 6** | `+42 m` | **`180 m`** | Laps upper Floating Islands & Beacon Spire crown; requires high sky-towers or summit survival until Rescue. |

---

## 2. Movement, Vertical Building & Sprayer Economy (The Triangle Rule)

Sprayed construction, chemistry/launch, and reading free terrain jump routes are tuned neck-and-neck so every way up competes genuinely with spending tank stock:

### 2.1 Player Movement (`player.gd`)
| Parameter | Value | Design Intent |
|---|---:|---|
| Walk / Sprint / Swim speed | `5.0` / `8.0` / `3.5 m/s` | Crisp platforming; slow swimming makes rafts essential for archipelago crossings. |
| Jump velocity / Gravity | `9.0 m/s` / `24.0 m/s²` | Punchy `~1.7 m` vertical hop. |
| Climb speed / Mantle | `2.2 m/s` up/lateral (`6.6 m/s` fast slide-down) / up to `1.6 m` | Sticky cling (`Space` + forward to latch, hands-free after; `Ctrl` while grounded near a drop-off to mount down over the edge without forced camera rotation; `S` fast `3×` slide-down); light contextual grip: `~9 s` continuous dry climb, `0.0 /s` idle dry hold, `0.25` lunge cost, `0.15` kick-off cost, `0.35 s` clutch-lunge grace window, `0.65 /s` ground/swim refill (no mid-air refill). Speed-capped mid-air catch (`4.0–13.5 m/s`, up to `0.35` grip cost). Continuous slickness: rhythmic slips on wet/frosted/oiled faces; continuous slide and dampened vertical lunges on glass/ice. No siphoning or spraying while climbing; building and launches remain the fastest routes. |
| **Rubber Jump** | `6–8 m` jump on Rubber; `14–18 m` along the surface normal on Charged Rubber | Walking/standing is normal; landing on Rubber takes no fall damage and bounces at `0.8` of landing speed; pressing jump on Rubber launches `6–8 m` up, on Charged Rubber `14–18 m` along the pad normal (angled pads throw sideways). Both fire `on_bounce`; Steam Geysers still launch with no jump needed. |
| **No Deep Diving** | Surface swimming only | Diving under and breath/drowning are gone; holding dive does not submerge the swimmer. |

### 2.2 Siphon-Sprayer Base Economy (`siphon_sprayer.gd` & `tank.gd`)
| Parameter | Base Value (0 Relics) | Effective Rate / Feel |
|---|---:|---|
| `tank_capacity` | `80` units (`41.6 m³`) | `1 unit = 0.52 m³`; LIFO layer stack with oldest bottom layers trimmed first when full; deterministic newest-layer spray draw; **zero state decay**. |
| `dig_radius` / `dig_rate` | `1.50 m` (`12 units/pulse` sea water; up to `~27 units/pulse` full terrain sphere) / `6.0 /s` | `~72 units/s` from sea water → fills the empty `80`-unit base tank in **`~1.1 s`** of digging. |
| `reach` / `carve_hardness` | `4.0 m` / `1` | Immediate access to Sea Water, Foam, Rubble, Sand, Snow, Oil pools, & loose shards. |
| Base Stream Shot | `radius 1.25 m`, `speed 26 m/s`, `gravity 14`, `~16 units` (volume-priced), `cooldown 0.18 s`, `recoil 0.6` | `~5.5 shots/s` → **~5 shots** per `80`-unit tank (volume-priced) |
| Close-Range Pulse (Tap) | `<= 0.15 s` tap, `1.5 m` reach, `6.0` shove impulse | Nudges teammates/debris or clears immediate hazards without a side-tool. |
| Day-1 Sea-Water Raft Speed | `~6.5–8.0 m/s` (modest `Foam`/`Timber` hull) | Reaches near Islands (`85–240 m`) in `15–35 s`, Freighters (`210–450 m`) in `35–70 s`. |

---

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
* **Immediate Counterplay:** Fire within `6 m` drains Frost (full meter in `3.0 s`); cooling, wet footing, or moving drains Scorch (full meter in `4.0 s`). Exposure no longer waits a hidden two-stage timer or ticks a separate `5 HP/s` once full.
* **Fall Damage Never Regenerates (Except `Bloody Burn`):** The **Starter Pier** relic **`Bloody Burn`** mends **`+10 HP` every `60 s`**: fall damage first, then the largest other wound. It never mends flood wounds or clears weather Frost or Scorch.
* **Dawn Full Reset:** Reaching **Dawn** restores every living player cleanly to **`100 HP`** and clears every wound, Frost and Scorch (and wakes unrescued downed co-op teammates near the squad at `100 HP` with an empty tank).
* **Solo Mode:** **Strict permadeath** — `effective_health <= 0` immediately ends the run.
* **Co-op Mode (2–4p):** At `effective_health <= 0`, the player enters **Downed** ragdoll (bobs in water / tumbles on land). Teammates can revive on the spot (**`3.0 s` interact hold** → revives at **`50 HP`**). If all players are simultaneously downed, the run ends immediately.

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
| **Blizzard (`&"cold"`)** | Compounding **Frost** fills in **`20 s`** lull (`10 s` exposed squall; `2×` wet; `1.5×` Steel/Ice/Snow/Permafrost; `0.65×` Foam/Rubber/Timber; `5 s` floor); drains in `3 s` within `6 m` of fire | **`100` Frost at full** (`cold * 100` effective HP); lethal when **Injury + Frost + Scorch >= `100`** | `~5–20 s` alone; faster with any Injury | Windbreak shelter + stoked `Timber`/`Char` hearth (squalls snuff open fires), torch-hops, Foam footing, or Boilers/Embers. |
| **Heatwave (`&"heat"`)** | Compounding **Scorch** fills continuously under open sky in **`20 s`** lull / **`11 s`** flare (`1.35×` stone/metal, `0.7×` Foam); **`12 s`** on superheated `>= 65°C` ground even under shade; drains in `3.5 s` when cooled (`8 s` in cool shade lull) | **`100` Scorch at full** (`heat * 100` effective HP); lethal when **Injury + Frost + Scorch >= `100`** | `~8–20 s` alone; faster with any Injury | Splash `Water`/`Ice`/`Snow`, hop off superheated flares, hug shade between flares, or rush a `Cryo-Vault`. |
| **Tempest Gale (`&"tempest"`)** | `~2.0 s` telegraph + lull heading rotation (`±90°–135°`) | **`0 HP` direct** — **`2800 N/m²`** (`24.5 m/s²` player accel, strips windward climbers, `~12.25 m/s` drift) | Lethal via fall / night sea | Reposition to rotating leeward side, build windward corners, ballast/magnet-anchor rafts, or ride tailwind launches. |
| **Tempest Angled Wreckage (`&"tempest"`)** | `1.2 s` surface-aligned ring along wind-slanted trajectory | **`30 HP`** + climb release + **`12 m/s`** downwind knockback | 4 direct hits (or 1 fall!) | H3–H5 leeward/windward cover (`Concrete`/`Permafrost`/`Steel`), patch H3–H4 breaches in lulls. |
| **Thunderstorm Bolt (`&"thunder"`)** | `2.0 s` bright blue static crackle + local camera shudder (`9.0 s` lull / `5.5 s` squall) | **`55 HP`** direct (`<= 2 m`); **`22 HP`** + `charged` floor pulse (`<= 9 m` or thick-building conduction) | 2 direct bolts / 5 pulses | Scarce `Rubber` canopies/floors (ignite strike 3, breach strike 4), disconnected built `Steel` rods (overload strike 3), `Frost` circuit-breaking, or leaping on telegraph. |
| **Active Fire (Burning Body)** | Ignited by flames / burning voxels | **`5 HP/s`** | `~20 s` | Spray Water/Frost at feet or dive into daytime sea. |
| **Oil Explosion (Player)** | `0.4 s` Fire sizzle / `0 s` Spark | **`5 HP`** chip/flinch + huge `18–25 m` launch | Negligible direct (fall kills!) | Aim blast-jumps into deep daytime water or onto `Foam`/`Rubber` pads. |
| **Steam Geyser / Charged Rubber** | Reaction trigger | **`0 HP`** (`12–16 m` updraft / `14–18 m` directional bounce) | Never direct (fall kills!) | Core multiplicative vertical traversal. |

### Harmful Night Water Hull Erosion Curve
Hull erosion is a per-voxel rate on every submerged buoyant voxel of a floating raft (whole submerged surface, not one waterline layer). The rate ramps from **`×1` at nightfall to `×4` by three quarters of the night**; storm chop rolls rafts so more of them gets wet. Only floating rafts erode: sprayed static structure under the flood is left alone. The windows below are for a typical day raft (about 9 m³, a 3 × 3 m deck 1 m thick) at nightfall; a raft at `MAX_RAFT_VOLUME` (`120 m³`) of any one buoyant material, flat slab or cube, sinks before the night ends.

| Raft Hull Material | Erosion Rate in `NIGHT` Water | Emergency Survival Window |
|---|---|---:|
| **`Sea-Ice` Crust** | Fast melt | `~10 s` |
| **`Foam` (H1)** | Fast submerged-surface dissolution | `~25 s` |
| **`Timber` (H2)** | Slow submerged-surface dissolution | `~75 s` |
| **`Rubber` (H2, Scarce)** | A quarter of Timber's rate (still tossed by storm chop) | Buys time, not the night (all-Rubber still sinks before dawn) |

---

## 5. Solo Permadeath vs. 2–4 Player Co-op Scaling

| System | Solo (1p) | 2 Players | 3 Players | 4 Players | Design Rationale |
|---|---:|---:|---:|---:|---|
| **Death Rule** | **Strict Permadeath** (`0 HP` = run over) | Downed (`3.0 s` revive → `50 HP`; all down = run over) | Same | Same | Solo keeps razor-sharp roguelike stakes; co-op fuels frantic rescue slapstick. |
| **Weather & Flood Lethality** | `1.0×` | `1.0×` | `1.0×` | `1.0×` | Identical world rules—every learned threshold transfers cleanly between solo and squad play. |
| **Total Relics per Seed** | `32` | `44` | `56` | `68` | `32 + 12*(P-1)`: enough relics for distinct squad specialists without saturating every player. |
| **Guaranteed `Intake` Relics** | `4` | `6` | `8` | `10` | `4 + 2*(P-1)`: solo always reaches H5; co-op squads can elevate 1–2 primary excavators early and more later. |
| **Dawn Flotsam (`Foam`/`Timber`)** | `6` pcs | `12` pcs | `18` pcs | `24` pcs | `6` pieces near each player (within global `TerrainDebris.MAX_PIECES` budget). |
| **Friendly Physics & Chemistry** | — | **100% Live** | **100% Live** | **100% Live** | Teammate blasts, Steam Geysers, Rubber pads, close-range shoves, and mixed-tank combos work identically on friends. |

---

## 6. Implementation Deltas vs. Current Codebase

1. **`run_clock.gd`:** Update `RISES` from `[16, 20, 24, 28, 32]` → **`[22.0, 32.0, 42.0, 42.0, 42.0]`**; restrict Dawn flotsam material selection strictly to `[Mat.FOAM, Mat.TIMBER]`; restore all living players to `100 HP` on Dawn.
2. **`player.gd`:** Movement is walk/sprint/jump/surface-swim plus slow climbing and mantling (no grip budget; hands busy while climbing); implement the **Fall Damage** curve by landing tier (`0× / 0.15× / 0.6× / 1.0× / 1.6×`) and compounding Cold Snap Frost / Heatwave Scorch bars (`0` passive HP regen; `Injury + Frost + Scorch >= 100` lethal).
3. **`flood.gd` & `buoyancy`:** Add `14 HP/s` swimmer DPS during `NIGHT` and per-voxel submerged-surface erosion on raft fragments (`Foam` `~25 s`, `Timber` `~75 s`, `Rubber` a quarter of Timber's rate), ramping `×1` at nightfall to `×4` by three quarters of the night.
4. **Co-op Downed / Revive Hooks (Prepared for Networking Pass):** Keep `health`, `exposure`, `tank`, and `relics` strictly per-`Player` instance with `downed` state and `3.0 s` revive API ready for multiplayer.
