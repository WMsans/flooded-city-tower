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
| Night | Base Rise | Cumulative Flood Level | With `Surge` (`1.5×`) | World & Strategic Milestone |
|---|---:|---:|---:|---|
| **Start (Dawn 1)** | — | `0 m` | — | Start bay, timber wreck, clear sightlines. |
| **Night 1 → Dawn 2** | `+22 m` | **`22 m`** | — *(Night 1 Clear)* | Swallows low piers & lower Sunken Island terraces; Freighters remain exposed. |
| **Night 2 → Dawn 3** | `+32 m` | **`54 m`** | `+48 m` (`70 m`) | **Permanently drowns Sunken Islands & Smoldering Freighters** (and their Rubber/Oil/Boiler sources). |
| **Night 3 → Dawn 4** | `+42 m` | **`96 m`** | `+63 m` (`117 m`) | **Submerges virtually all conventional city skyscrapers!** Late game shifts to player towers, Seawall crowns, Floating Islands, & Spire. |
| **Night 4 → Dawn 5** | `+42 m` | **`138 m`** | `+63 m` (`159 m`) | **Drowns Fractured Seawalls & Cryo-Vaults.** Only Floating Islands (`135–195 m`), Beacon Spire (`215–290 m`), and player towers remain dry. |
| **Night 5 → Dawn 6** | `+42 m` | **`180 m`** | `+63 m` (`201 m`) | Laps upper Floating Islands & Beacon Spire crown; requires high sky-towers or summit survival until Rescue. |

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
| `tank_capacity` | `300` units (`156 m³`) | `1 unit = 0.52 m³`; proportional displacement when full; **zero state decay**. |
| `dig_radius` / `dig_rate` | `1.0 m` (`~8 units/pulse`) / `6.0 /s` | `~48 units/s` → fills empty `300`-unit tank in **`~6.2 s`** of digging. |
| `reach` / `carve_hardness` | `4.0 m` / `1` | Immediate access to Sea Water, Foam, Rubble, Sand, Snow, Oil pools, & loose shards. |
| Base Stream Shot | `radius 0.5 m`, `speed 26 m/s`, `gravity 14`, `cost 1`, `cooldown 0.08 s`, `recoil 0.6` | `12.5 shots/s` → **`~24 s`** of continuous building per full tank (**~1:4 dig-to-build time ratio**). |
| Close-Range Pulse (Tap) | `<= 0.15 s` tap, `1.5 m` reach, `6.0` shove impulse | Nudges teammates/debris or clears immediate hazards without a side-tool. |
| Day-1 Sea-Water Raft Speed | `~6.5–8.0 m/s` (modest `Foam`/`Timber` hull) | Reaches near Islands (`85–240 m`) in `15–35 s`, Freighters (`210–450 m`) in `35–70 s`. |

---

## 3. Health, Dawn-Only Recovery & Fall Damage

### 3.1 Health & Recovery Rules (*PEAK* Compounding Bar)
* **Max Health:** `100 HP`.
* **One Compounding Bar:** Remaining health is `effective_health = max(0, health - (cold + heat) * 100)`. Permanent **Injury** (`MAX_HEALTH - health`) locks in from the right until Dawn; Cold Snap **Frost** (`cold * 100`) and Heatwave **Scorch** (`heat * 100`) creep directly in from the right, each eating one-for-one into effective health. The player dies/downs when `Injury + Frost + Scorch >= 100` — whether a hit lands on existing Frost/Scorch or creeping exposure lands on existing Injury.
* **Immediate Counterplay:** Fire within `6 m` drains Frost (full meter in `3.0 s`); cooling, wet footing, or moving drains Scorch (full meter in `4.0 s`). Exposure no longer waits a hidden two-stage timer or ticks a separate `5 HP/s` once full.
* **Zero Passive Regen (Except `Bloody Burn`):** Injury **never regenerates** during Day or Night by default. The single **Starter Pier** relic **`Bloody Burn`** grants **`+10 HP` every `60 s`** while injured toward **Injury only**—it never clears active Frost or Scorch exposure, so every fall, burn, shock, or storm hit still carries lasting tension through the remainder of the cycle.
* **Dawn Full Reset:** Reaching **Dawn** restores every living player cleanly to **`100 HP`** and clears all Frost and Scorch (and wakes unrescued downed co-op teammates near the squad at `100 HP` with an empty tank).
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

All damage values are calibrated specifically for **Zero Mid-Night Regen** so mistakes hurt sharply without unfair cheap one-shots:

| Hazard Source | Buildup / Telegraph | Damage / Effect | Time-to-Kill (from `100 HP`) | Primary Counterplay |
|---|---|---|---:|---|
| **Harmful Night Water** | Instant on immersion during `NIGHT` | **`14 HP/s`** | `~7.1 s` | Get out immediately, spray Foam/Rubber raft underneath, or brief Sea-Ice sprint. |
| **Cold Snap (Frost)** | Compounding **Frost** fills in **`35 s`** unheated lull (`16 s` exposed squall; `2×` faster wet); drains in `3 s` within `6 m` of fire | **`100` Frost at full** (`cold * 100` effective HP) — no separate `5 HP/s` tick; lethal when **Injury + Frost + Scorch >= `100`** | `~35–64 s` alone (`16–29 s` exposed squall); faster with any Injury | Windbreak shelter + stoked `Timber`/`Char` hearth; stay dry. |
| **Heatwave (Scorch)** | Compounding **Scorch** fills in **`32 s`** static dry perch after `3 s` linger (`16 s` flare); drains in `4 s` on cool/wet footing or movement | **`100` Scorch at full** (`heat * 100` effective HP) — no separate `5 HP/s` tick; lethal when **Injury + Frost + Scorch >= `100`** | `~35–61 s` alone (`19–32 s` flare); faster with any Injury | Keep moving to fresh/lower perches; splash `Water`, `Ice`, or `Snow`. |
| **Storm Debris Hit** | `~1.2 s` sky shadow + whistle telegraph | **`30 HP`** + heavy knockback/ragdoll | 4 direct hits (or 1 fall!) | Roofed H3–H5 shelter (`Concrete`/`Steel`), patch H3 hits in lulls. |
| **Cyclone Gale** | `~2.0 s` rising howl + wind streaks | **`0 HP` direct** — fierce directional fling (`900 N/m²` @ full alt) | Lethal via fall / night sea | Leeward walls/canyons, ballasted/magnet-anchored rafts, `Draft Stabilizer`. |
| **Thunderstorm Bolt** | `~2.0 s` bright blue static crackle on highest steel/wet target | **`55 HP`** direct hit + knockback; **`20 HP`** per conductive floor pulse | 2 direct bolts / 5 pulses | Scarce `Rubber` canopy/floor (harvests launch!), sacrificial steel rod, relocate on telegraph, or freeze wet floor. |
| **Surge Flood-Steam** | Boiling dark red-orange vents inside low hollows (`<= 12 m` above flood) | **`18 HP/s` base** (at `+80 m`; `9.9–11.3 HP/s` at the waterline) | `~10 s` | Extrude tower upward or escape out of submerged hollows. |
| **Active Fire (Burning Body)** | Ignited by flames / burning voxels | **`8 HP/s`** | `~12.5 s` | Spray Water/Frost at feet or dive into daytime sea. |
| **Oil Explosion (Player)** | `0.4 s` Fire sizzle / `0 s` Spark | **`5 HP`** chip/flinch + huge `18–25 m` launch | Negligible direct (fall kills!) | Aim blast-jumps into deep daytime water or onto `Foam`/`Rubber` pads. |
| **Steam Geyser / Charged Rubber** | Reaction trigger | **`0 HP`** (`12–16 m` updraft / `14–18 m` directional bounce) | Never direct (fall kills!) | Core multiplicative vertical traversal. |

### Weather Altitude Scaling (Two Curves)
Forces and fields use `s = clamp((y - flood) / 80, 0.1, 1.0)`: Cyclone gust force, Downpour soak, fog thickness, Heatwave drying and warming of voxels, Cold Snap chilling of voxels, and shot deflection. Body damage and exposure use `s_body = 0.5 + 0.5 · s` (`0.55×` at the waterline → `1.0×` at `+80 m`). The table above gives the full-altitude numbers; at the waterline body damage scales by `s_body` and exposure fill times lengthen by `1 / s_body`:

| Hazard | At `+80 m` (doc number) | At the waterline |
|---|---:|---:|
| Storm Debris hit | `30 HP` | `16.5 HP` |
| Lightning direct / floor pulse | `55 / 20 HP` | `30 / 11 HP` |
| Cold Snap Frost fill (lull / squall) | `35 s / 16 s` | `64 s / 29 s` |
| Heatwave Scorch fill (still / flare) | `32 s / 16 s` | `58 s / 29 s` |
| Surge steam (rebalanced) | base `18 HP/s` | `9.9–11.3 HP/s` within its 12 m zone |

Frost and Scorch each consume `100` effective HP at a full meter (`cold * 100`, `heat * 100`), independent of altitude; only how fast the meters fill scales by `s_body`. Exposure no longer deals separate `5 HP/s` damage once full.

Harmful Night Water (`14 HP/s`), burning body (`8 HP/s`), fall damage and explosions are not weather fronts and do not scale. How often things happen (lightning interval, debris density, squall rhythm) does not scale; only how hard.

### Harmful Night Water Hull Erosion Curve
Hull erosion is a per-voxel rate on every submerged buoyant voxel of a floating raft (whole submerged surface, not one waterline layer). The rate ramps from **`×1` at nightfall to `×4` by three quarters of the night**; storm chop rolls rafts so more of them gets wet. Only floating rafts erode: sprayed static structure under the flood is left alone. The windows below are for a typical day raft (about 9 m³, a 3 × 3 m deck 1 m thick) at nightfall; a raft at `MAX_RAFT_VOLUME` (`120 m³`) of any one buoyant material, flat slab or cube, sinks before the night ends.

| Raft Hull Material | Erosion Rate in `NIGHT` Water | Emergency Survival Window |
|---|---|---:|
| **`Sea-Ice` Crust** | Fast melt | `~10 s` (`~5 s` in Surge) |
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
