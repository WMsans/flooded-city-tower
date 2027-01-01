# Archipelago World, POIs & Challenges

What the world generator builds: scale and elevation, the named POIs, the streamed skyline and open ocean, voxel obstacles, collapse, toys, hazards and chests.

**Parent GDD:** [flooded_city_tower_gdd.md](flooded_city_tower_gdd.md) (§6)
**System Dependencies:** [elements-and-materials.md](elements-and-materials.md), [weather-and-nights.md](weather-and-nights.md), [relics.md](relics.md)
**Engine Reference:** `addons/dk_voxel/src/terrain/city_terrain.{h,cpp}`, `city_obstacles.inl`, `game/world/` (`pickups.gd`, `toy_props.gd`, `landmarks.gd`, `world_hazards.gd`, `loot.gd`, `flotsam.gd`)

---

## 1. World Scale & Elevation

`WORLD_SCALE = 1.5`, sea bed at `-14 m`, building tile pitch `30 m`. Each seed places about 23–28 named POIs at the positions below, then fills everything else procedurally.

| Named POI | Count | Distance from start | Top elevation | Chest tier | Flood fate (`22 / 54 / 96 / 138 / 180 m` after Nights 1–5) |
|---|---|---|---|---|---|
| Starter Pier | 1 | `0 m` (35 m of clear water around it) | deck `2 m`, plinth `3 m` | `Bloody Burn` | Night 1 |
| Islands | 5–6 | `85–445 m` | `28–46 m` | `crate_low` | Night 2 |
| Wrecked Freighters | 4–5 | `210–660 m` | `29–41 m` | `crate_mid` | Night 2 |
| Ruin Clusters | 4–5 | `130–570 m` | `43–73 m` | `crate_low` | Nights 2–3 |
| Seawalls | 3–4 | `390–690 m` | `82–112 m` | `crate_mid` | Nights 3–4 |
| Floating Islands | 5–6 | `225–705 m` | `135–195 m` (2 mid-range ones `135–165 m`) | `crate_high` | Nights 4–5; only the highest survive |
| Beacon Spire + Deep Frontier Spire | 2 | `350–490 m`, `580–735 m` | `215–290 m` | `crate_high` | Crowns survive |

The last night therefore leaves the spire crowns, the tallest Floating Islands and whatever the player has built.

---

## 2. Between the POIs: Skyline and Open Ocean

The whole map is content, generated per `30 m` tile from the seed and streamed around the player.

* **Skyline buildings.** Dense leaning-skyscraper ridges (`triangle_ridge_field`) form mountain chains separated by channels, up to about `105 m`. About 35% of buildings carry a voxel obstacle (§3) on the roof or flank. Buildings also roll `0–2` hazard anchors, `0–2` toys and sometimes a rooftop chest.
* **Open ocean.** Low-ridge tiles occasionally (14%, thinned so none are neighbors) hold one of four mid-sea structures rising from the sea bed.
* **Kept clear.** `24 m` around each named POI, and a `24 m`-wide arrival lane from the start to the nearest island.
* **Streaming.** Chests stream within `120 m` and unload past `165 m`. Opened chests, cleared hazards and collapsed structures stay that way for the run.

## 3. Voxel Obstacles (`city_obstacles.inl`)

24 composable structures, stamped into the voxel terrain so they show at every view distance and obey every chemistry and digging rule. No obstacle has a single intended solution.

| Family | Obstacles | What it asks |
|---|---|---|
| **Vaults & seams** | Grand Seam Vault, Open Hazard Den, Concentric Monolith (ice over glass over concrete), Boom-Vein Monolith (a fuel vein running to the chest), Double-Deck Drop, Encased Toy Crust (toy, no chest) | Breach the weak face, thread a narrow slot, or peel layers with chemistry |
| **Height & collapse** | Tall Overhung Spire, Slick Collar Tower, Cantilever Underside, Stilt Platform, Felling Mast, Hollow Silo, Exterior Buttress | Beat overhangs and slick bands, or bring the top down |
| **Volume & sightlines** | Hard Disk Column, Tunnelable Wall, Checkerboard Lattice, Vertical Dig Shaft, Cutaway Antfarm, Sunken Capped Pit, Angled Chute | Read the structure, dig the soft path, move the cap |
| **Open ocean** | Highway Pylon, Sea Cage, Crane Gantry, Sea Stack | Dry climbs and breaches in mid-sea |

* Named POIs get 1–2 obstacles (Islands, Ruins) or 2–3 (everything larger), drawn from a pool per POI type. The anchor island gets one, away from its first chest.
* **Collapse.** Some structures register a support zone. Once digging or blasting removes enough of it (under 10% remains), the part above breaks off as a falling voxel fragment.
* Natural terrain still matters: Islands and Ruins keep thin Timber/Rubble pedestals that can be undermined to drop a chest, and hanging concrete slabs can be cut loose.

---

## 4. Toys and Hazards

### 4.1 Carryable Toys (`game/world/toys/`)
Physics props, not voxels. Push them, hold them with `Ctrl`, throw them with `RMB`, shoot them, or siphon them.

| Toy | Siphon supply | Behavior |
|---|---|---|
| Blazing Brazier | finite | Burns on contact (`10 HP/s`); heats what it touches |
| Fuel Drum | finite | Explodes (radius `4.5 m`, H4) |
| Rubber Bumper | finite | Bounce pad; lightning charges it |
| Cryo Tank | finite | Chills on contact; shields from Thermal Flares |
| Spark Box | finite | Shocks on contact (`6`) with knockback |
| Campfire (1 island in 3) | unlimited | Hearth |
| Ship Boiler (every freighter) | unlimited | Windproof fire |
| Ice Core (every seawall) | unlimited | Floats, freezes floes in the flood |
| Heavy Battery (Beacon Spire) | unlimited | Charge source |
| Wind Fan | none | `12 m`, `22°` wind cone; carries whatever was shot into it downwind for `2.5 s` |
| Heavy Steel Cap | none | `2.6 m` magnetic slab, too heavy to carry; shatters glass and ice, crushes vines |
| Pressure Tank | 2 fuel scoops | Detonates on hard impact, sprinting into it, fire or charge; frost stabilizes it |

The anchor island holds a safe starter trio (brazier, rubber pad, fuel drum). Fuel never spawns within `10 m` of a fire or electric toy.

### 4.2 Anchored Hazards (`game/world/hazards/`)
Each one hurts a careless approach and is useful to a careful one.

| Hazard | Harm | Counter | Use |
|---|---|---|---|
| Thorn Vines | `12` + `8 HP/s` poison, knockback | Burn, or frost and shatter | |
| Lava Pool | `18 HP/s`, radiant heat | Water or frost quenches it into rock | Unlimited heat; geyser |
| Arc Pylon | `14` per arc, `3.5 m` | Rubber insulation | Unlimited charge |
| Electrified Grate | `12` | Siphon to discharge for `6 s` | Charge |
| Cryo Vent | `10 HP/s` frost, `4 m` cone | Plug it with solids | Unlimited frost; fire shot makes a geyser |
| Steam Leak | `12 HP/s` to dry players | Plug or frost it | A wet player rides it upward (`14 m/s`) |
| Oil Seep | Slows; explodes on fire or charge | Frost makes it inert | Unlimited oil; blast |
| Brittle Slab | Breaks `0.6 s` after a step | Reinforce with spray | Drop route |
| Suspended Load | Falls on whatever is below | Stay clear | Cut the timber strut to drop an `80 kg` crate (35% are fuel) |
| Balance Beam | Tips (`±32°`) | Mind the weight | Lever and bridge |

### 4.3 Resources
Dawn washes 6 `Foam`/`Timber` pieces up near each player, and a standing flotsam field keeps up to 32 chunks floating around them. Flotsam is never Rubber or Oil: those come from pier and hull fenders, fuel drums and oil seeps, mostly low enough to drown.

---

## 5. Chests

One relic per chest; quotas, tiers and streaming are in [relics.md](relics.md) §5.

* Visible POI chests are at least `14 m` apart; buried ones sit in diggable mounds matched to the POI.
* Obstacle chests are either open, buried, or visibly encased (ice).
* Visible chests read out to `110 m` as distant proxies. Buried chests have none.
* The chest locator on the HUD pings unopened chests within `65 m`.

---

## 6. Wayfinding

No minimap, compass or waypoint markers. Players steer by silhouette (spire crowns, floating islands, seawalls), by natural atmosphere (boiler smoke to about `700 m`, frost mist to `620 m`, a storm collar and arcs on the spire to `900 m`, cloud halos on floating islands to `800 m`, surf and ruin mist) and by the skyline ridges revealing new landmarks around each corner. The start faces along the arrival lane past the Starter Pier chest toward the nearest island.

---

## 7. Known Gaps

* Nothing guarantees a scarce-resource floor (rubber fenders, oil pools) per seed beyond what the generator stamps.
* None of the challenge density has been validated by a full playtest run; whether obstacles and hazards are too easy or too punishing is open.
* The elemental VFX for toys and hazards is designed ([spec](../superpowers/specs/2027-01-01-elemental-toy-hazard-vfx-design.md)) but not built.
