# Solo loop: first playable — design

Source: `docs/design-docs/flooded_city_tower_gdd.md` (the GDD) and the conversation on 2026-12-01.
**(user)** marks what the creator decided in that conversation. **(my call)** marks what the author filled in; every
one is open to correction. The GDD rules wherever this document is silent.

## Intent and why

The game is a 2–4 player co-op roguelike: scavenge a drowned city and engineer contraptions by day, defend a tower
against mutants by night, climb as the flood rises. This project is its first playable: **one full day and night,
offline, one player (user)**. It exists to find out whether scavenging, building and defending are fun, and to tune
them, before co-op is built.

The feeling to serve **(user)**: the player *thinks* they made a moment nobody scripted. The surprise is designed.
We design **behaviours**, not combos **(user)**: what happens when any two pieces come together. The rules multiply, so
most of what players find was never written down, and nothing points at it: no tutorial, prompt or UI hint.

## Goals

1. A run from morning to dawn, about 9 minutes, that can be won and lost.
2. Build anything by hand from torn voxels and salvaged devices.
3. A small seeded city, read by sightlines rather than a minimap.
4. A flood that forces the Core upward.
5. A siege by mutants that obey the same physics and chemistry as everything else.
6. Multiplicative play **(user)**: elements × voxel materials first, then physics on top. Any two pieces that meet are
   likely to do something, with no code for that pair.
7. 60 fps at 1080p on the creator's M1 (8 GB), with dynamic resolution.

## Non-goals (later projects)

Networking, voice, downed-teammate rescue, the other mutant types, weather and events, rescue altitude and endless
mode, mid-rise and penthouse districts, homing carts, gliders, grappling, saving a run, menus beyond start and restart,
character customisation, music.

## Anti-goals

- A combo list in code or data: special-case code for one pair, a hint, an achievement.
- A piece that does nothing to the pieces it meets.
- Lifting yourself with the hand, or the Core by any route but the Core rule, directly or through other objects.
- Flying the Core up.
- Code that assumes there is exactly one player. No singletons for player state; systems take a player or iterate the
  `player` group. No networking scaffolding either.
- Any edit to the engine repos **(user)**.
- Names, art, sounds or layouts from an existing game. Player-facing names and looks are this game's own: salvaged
  city machinery. Engine class names stay internal. **(my call)**

## Constraints

- Godot 4.7, Jolt, GDScript for the game. C++ only for the city generator and the frost and thermal-shock rules.
- 32 material slots; `BondServer.max_parts` 1,000 per build; voxel cell 0.5 m.
- The engines' measured limits hold: 1,000 tracked pieces, 10 Hz chemistry.
- Player `CharacterBody3D` on its own collision layer, outside the builds' mask (tk_build README).
- The joint test of both addons passed on this machine on 2026-12-01 (0 failures).
- The procedural dk_voxel demo measured 21 ms p99 at 1080p here, so the city is benchmarked before anything is built on it.

## Approaches: how the city is made

| | For | Against |
|---|---|---|
| **1. C++ generator in a project-local copy of dk_voxel (picked, user)** | Seeded; far levels draw generator output, so distant towers are visible; an untouched block regenerates, so co-op later sends only edits | Layout tweaks need a rebuild |
| 2. GDScript stamps the city with `build_box` at load | Quick to iterate | Main-thread edits, invisible beyond view distance, held in memory, replayed or sent in co-op |
| 3. Blender towers (`.dkvl`) | Best-looking, authored | One fixed layout, not seeded |

The creator picked 1 with one change: the generator is not added to the engine repo. This project keeps its own copy.

## Layout of the project

```
addons/dk_voxel/        copy of dk-voxel-engine main 45e7d83, without bin/ build/ thirdparty/
  src/terrain/city_terrain.{h,cpp}   added here only
addons/tk_build/        copy of tk-building-engine flooded-city-addon-gaps e9c88a5, unchanged
native/                 copy of that repo's native/ sources, so tk_build builds here too
game/                   the game: scenes, scripts, materials, device scenes, copied cel look
tests/                  headless checks, one script per area
```

Both addons are copied, not only dk_voxel **(my call:** then neither repo is touched and the two versions are pinned
together**)**. `ENGINE_VERSIONS.md` records the source commits and the exact local changes to dk_voxel: the two
generator files, one line in `SConscript`, one resource class and its registration in `terrain_resources.*`, and the
frost and thermal-shock rules with the material properties they read (see Behaviours). Compiled libraries and
`thirdparty/` are git-ignored; each `build.sh` fetches godot-cpp and builds. The hand rule is a game subclass of
`UltraHand`, so tk_build stays a clean copy.

## World

- **Scale (my calls).** Waterline starts at y = 0. A fixed starter foundation, 16×16 m, top at +2 m, sits at the
  centre. Three clusters of 4–6 towers stand 60–90 m out; footprints 12–20 m, roofs 15–50 m above water. One landmark
  tower and crane at about 110 m height, 150 m out. Plain towers continue to the horizon as skyline.
- **Generator.** `CityTerrainGenerator` with a `seed`. Deterministic per block and thread-safe, as dk_voxel requires.
  Towers have concrete cores and floors every 4 m, timber partitions and furniture masses, glass facades, steel
  columns, broken corners and openings, a stair shaft, and an entry at or near the waterline. Interiors are walkable.
- **Sightlines.** From the foundation each cluster has a distinct silhouette; from each cluster another cluster, the
  landmark and the foundation are visible. A test checks this with raycasts on several seeds. Small rewards (device
  crates, roof tanks, fuel drums, hanging slabs) sit where they can be seen from below or across water.
- **Caches.** The generator exposes seeded spawn points (`get_spawn_points(kind)`), and the game places crates, drums
and the backpack there. Every seed is guaranteed every device, the backpack and at least 20 m³ of each material. Caches
prefer pieces that act on each other's states (see Behaviours), so things worth trying lie in sight of each other.
- **Materials.** `city_materials.tres` from the demo as the base: rubble, concrete, broken concrete, timber, steel,
  glass, ice, fuel and water, plus rubber (bouncy, insulating, floats), foam (very light, floats, burns fast) and
  char (what timber burns to). All three are data only. **(my call)**
- **Flood.** One flat plane, `flood_y`, drawn with the engine's water shader on a plane mesh and passed to
  `VoxelWorld.flood_height`. It rises 6 m during the night **(my call)**, permanently.
- **Submerged parts.** Before anything is removed, every part that crosses `flood_y` and belongs to an anchored build
  is pinned with `set_anchored`; then parts wholly below `flood_y − 8 m` are released and freed. A test proves a
  healthy tower never falls because of this.

## Player

- First person, as in both demos, with the demo's cel look **(my call, shown and not corrected)**.
- Walk, sprint, jump, mantle ledges up to 1.5 m, swim at the surface and dive. **(my call)**
- **Climb (user).** Any surface that is not slick: glass, ice, and anything wet or frosted are slick, to mutants as well as to
  players. Both hands must be free, so a held object is let go. No stamina meter **(my call)**. A moving wall carries you.
- Health is hidden, shown by screen edges. Drowning starts after 10 s under water. Falls hurt above 14 m/s, not into
  deep water. **(my calls)**
- **Going down.** The first time in a day–night cycle you wake at the Core with your backpack dropped where you fell
  (it floats, and can be recovered). The second time before dawn ends the run (GDD).
- **Backpack.** 2 slots, 5 with the found backpack. Devices, the bucket and pieces of at most 0.25 m³ fit. Anything
  larger is carried by hand or hauled.
- **Tear tool.** Pulls a ball or a slab out of the city as a live part (`VoxelBridge.tear_sphere` / `tear_box`,
  slab 2×2×0.5 m). Pulling takes longer in harder material: 0.3 s timber, 2 s steel. Parts already built can be cut
  with it too.
- **Water bucket.** Fills from the flood; a throw is a wetness element (1.5 m ball). Thrown
  into a hollow it stands there as voxel water, which can be frozen.
- **No weapons, no melee (user).** The hand is the only way to touch a mutant directly; see Night.

## The hand

Grab, carry, rotate, glue and shake loose are tk_build's `UltraHand`, with blueprints off (GDD: hand-built only).

**Support rule (user).** The hand cannot lift an object when lifting it would move the player or the Core in any way,
including indirectly. In practice:

- Refused at grab, and let go at once while carrying, when the player or the Core stands on or hangs from the held build,
  or something that rests on it, through any chain of contacts, welds and hinges.
- Pushing sideways: let go once the held build has pushed something carrying the player or the Core for 0.25 s hard
  enough to move it. Merely touching your own raft while gluing to it does not count. Threshold is tunable. **(my call)**
- An object that only rests on your raft can be picked up from it.
- The chain stops at anchored structure and terrain, which cannot move.
- A refusal is silent apart from the hand's glow turning red.

**Core rule (user).** The hand itself may carry the Core, but only while the player stands on anchored structure. This
is the one exception to the support rule.

- Anchored structure is the starter foundation, or a build pinned to the world. A city building's own floor is not;
  an anchored bridge built to it is. **(my call)**
- The city's `VoxelWorld` and the foundation carry `tk_anchor`, so a build can be pinned to either. **(my call)**
- Stepping off, or the structure being cut loose, drops the Core at once with no throw. A jump keeps it for up to 0.5 s.
- A Core glued to the tower is secured and must be shaken loose to move it.

## The Core

**Infinitely heavy to everything except the tower and terrain (user).** Only anchored structure and terrain hold it up.
Devices, water, buoyancy, loose builds, blasts, springs, mutants and frozen joints cannot lift, push or carry it.

- Set down on a raft or any loose piece, it falls straight through the support that piece would give: the piece is
  pushed down or aside as if the weight had no limit. Glued to a loose build, it takes that build down with it.
- A tower section cut loose with the Core on it falls, and the Core falls with it.
- It moves only by the Core rule, or by falling. Its mass is an implementation detail; a loose Core may well be
  script-driven, colliding only with anchored structure and terrain **(my call)**.

100 health; mutants claw it. It drowns when its centre is below `flood_y`. It starts on the foundation at +3 m, so the
6 m night forces at least one real floor of tower. Its light shows its state: steady secured, pulsing loose, red under
attack. **(my calls)**

## Devices

Fourteen **(my call**, up from eight: more pieces multiply better, and thirteen already exist in tk_build**)**: fan, steering
stick, balloon, flame emitter, shock emitter, spring, time bomb, trigger plate, rocket, cannon, wheel, hover plate,
stabilizer, and one new one, a chiller (the flame emitter's cold twin, a game script). Found in crates, struck to
toggle (`hit_toggle`). All wear out and are consumed (GDD).

**Builds should move (user).** The demo's devices weigh 1/100 of full scale, tuned against 4 kg crates, so on a 1.2 t
timber slab they would do nothing. Game device scenes use full-scale masses, and `Spring.launch` and `TimeBomb.strength`
scale the same way. A test checks that one fan drives a one-slab timber raft at 3 m/s or more within 10 s, and that two
balloons lift it.

Parts float by their volume against water density: timber, glass, rubber and foam float; concrete and steel sink.

## Night

- **Clock.** Day 5:00, dusk 1:00, night 3:00 **(my calls)**. Dusk is told by siren, sky and swell. No on-screen timer.
- **Climbers.** The one mutant: a rotation-locked `RigidBody3D` in group `mutant`, so springs, blasts and falling
  slabs act on it as on anything. It counts as a piece of a material, flesh, and takes every element by the table below.
- **Movement.** They crawl any surface by feeling with short rays, steering along the surface toward the nearest of
  player, Core or what blocks them. No navmesh. Slick surfaces shed them, exactly as they shed players.
- **Blocked.** After 4 s without progress they chew what is in front of them (`dig_sphere`), or climb over each
  other. They never choose a target at or below the waterline parts, so the tower's foot is safe from deliberate
  chewing (GDD).
- **Fighting (user).** The hand can pick up a mutant and throw it out. There is no other direct attack. The swarm is so
  large that the hand alone practically cannot hold: contraptions and elements must.
  - One mutant in the hand at a time, and nothing else with it. It struggles free after 1.5 s. **(my call)**
  - A throw delays; it does not kill. A thrown mutant that lands in the sea swims back. What kills is what it is thrown
    into: a fire, a wheel, a charged floor, a drop onto something hard. **(my call)**
  - A mutant in any state keeps it through the air: a burning one is a firebomb, a frozen one shatters.
  - They cannot be glued by hand (`tk_no_bond`), but a frozen one can be stuck by ice like any wet thing.
- **Swarm size (my calls).** 200 over the night, at most 60 alive, arriving in three swells that peak at 90 a minute. The
  hand manages about 20 throws a minute. Two tests fix the balance: a scripted player that throws perfectly every 2 s
  and builds nothing loses the Core before dawn; the same night with a modest contraption tower is won without a throw.
- **Elements on the swarm.** They arrive wet, so charge runs from one touching body to the next, frost takes hold twice as
  deep, and fire must dry them first.
- **Death.** Fire, charge, shattering, blasts, falling on hard ground and heavy things. Bodies sink.
- **Dawn.** Survivors retreat over the edge. The run is won if the Core stands.
- **Lost.** Core drowned, Core destroyed, or the player down twice.

After a win or a loss: one screen with the seed, a restart on the same seed and a restart on a new one.

## Behaviours

No pair is ever coded. **Element × voxel material is the heart (user)**: a material says how it takes each element, and
everything else (devices, bodies, physics) carries elements to materials or materials to each other.

Sources: roguelike-star's element rules (states and materials link both ways; cancel, double, jump), Noita's carriers
(a stain moves a state somewhere else), the dk_voxel chemistry rules, and joining two objects so each changes the other.

### What exists and what is new

| Element | In dk_voxel today | This project adds |
|---|---|---|
| fire | heat, ignition, spread, burning out, blasts | char, smoke, thermal shock |
| water | wetness, soaking, drying, standing voxel water | soaking changes weight and grip |
| electricity | charge through conductors and wet cells, heating | magnetism, static in rubber |
| **frost (user)** | only cold temperature, and water ⇄ ice | a `frost` field and rule: a frozen state for every solid |
| wind | nothing | game-side: a cone that moves the other four and pushes light things |

**Frost rule** (`25_frost.cpp`, in the local copy). `frost`, 0..1, is raised by a frost element, twice as fast on wet cells.
Reaching 1 uses up wetness and makes an ice coat. Heat melts frost back into wetness. Frost cancels burning. Frosted
wet cells stop conducting. It lasts about 40 s, then thaws **(my call)**. New material properties: `frozen_shatter_impulse`
(a blow that breaks the frozen cell, read by `impact`), and `soak` (how much water it holds, which adds to its mass).
Frozen state is drawn on the piece (frost tint), like the existing per-cell state.

### Elements × materials

Each cell follows from properties on the material, not from code for the pair. Numbers are tuning.

| | Fire | Water | Electricity | Frost | Wind |
|---|---|---|---|---|---|
| **timber** | burns slowly, leaves char | soaks: will not light, heavier, conducts | a direct strike lights it when dry | stiff and brittle; splits along a blow | fans its fire downwind |
| **foam** | flash fire, black smoke | sponge: soaks until it no longer floats | blocks; a strike flashes it | rigid and brittle, keeps floating | is blown away |
| **rubber** | burns long, thick smoke | slick only | insulates; holds a static charge and gives it on touch | hard, no bounce, shatters | nothing much |
| **char** | reburns hotter and longer | dies, becomes inert | conducts badly and glows hot: a heater | crumbles | embers fly and light things |
| **steel** | stores heat, glows, gives it later | slick, conducts better | carries charge far; becomes a magnet | brittle: shatters at a blow it would shrug off | cools it |
| **concrete** | holds heat | soaks a little, conducts weakly when wet | blocks when dry | if wet, freezing cracks it to rubble | nothing much |
| **rubble** | nothing much | turns soft, easy to dig, slumps | blocks when dry | frozen solid: as hard as concrete until it thaws | dust that blinds mutants |
| **glass** | hot: sudden cooling shatters it | slick | insulates | shatters at a tap | nothing much |
| **ice** | melts to water | grows colder and thicker when wet | insulates | does not melt, hardens | nothing much |
| **water** | boils to steam | joins | conducts to everything in it | becomes ice, walkable and buildable | sprayed: wets what is downwind |
| **fuel** | blasts, spreads, floats and burns on water | floats on it | ignites | gels: cannot ignite until it thaws | vapour carries a spark to it from further |
| **flesh** | burns once dry | wet | stuns, runs to the next wet one | slows, then freezes solid and can be shattered | pushed, or off a ledge |

### Elements × elements

| Meeting | Result |
|---|---|
| fire + water | cancel, with a burst of steam that scalds and pushes upward |
| fire + frost | cancel, leaving wetness; a brittle material that changes this fast cracks (thermal shock) |
| water + frost | ice: freezes twice as deep, and wet surfaces that touch freeze together into a real weld until thaw |
| water + electricity | the charge travels further, into everything wet it touches |
| frost + electricity | ice insulates: freezing a live puddle cuts it off |
| wind + fire | spreads downwind, and flares up |
| wind + water | dries what it blows over, carries spray further |
| wind + frost | reaches further, chills more |
| fire + electricity | a spark lights anything that would burn and is dry |

### Carriers and bodies

Devices, players, mutants and loose objects hold burning, wet, charged and frozen as plain numbers, exchanged **both
ways** with the voxels they touch. A burning body lights timber; a wet one wets it; a frozen one chills it. So any
thing that moves is a way to move an element: thrown mutants, floating rafts, rolling barrels, falling slabs.

### Physics on top

- Fast scraping of steel on steel, concrete or rubble throws sparks, which light what lights.
- Charged steel pulls loose steel within 4 m, and lets go when the charge goes.
- Wet, frosted, glass and icy surfaces are slick: cargo slides, climbers and players fall off.
- Heavy on brittle breaks it; the pieces keep their states and carry them down.
- Smoke and dust block mutants' sight.

### Devices carry elements to materials

Each of the five elements has a source: flame emitter, bucket, shock emitter, chiller, fan. Rules shared by all fourteen,
written once:

| State of the device | Effect |
|---|---|
| charged | runs, whatever its switch says; a wire of steel is a remote control |
| hot | runs half as strong again, wears three times as fast, heats what it is glued to |
| frozen | runs at half strength and stores the other half, let out at once when it thaws |
| wet | leaks any charge it has or makes into everything wet that touches it |

And one borrowing rule per device, over every material and state:

| Device | Borrows from the piece it is glued to, or that touches its mouth |
|---|---|
| fan | blows whatever element is at its back out of its front, and pushes light things |
| cannon | cuts its shot out of that piece: the ball is that material, in that state |
| time bomb | its blast throws pieces of it, in their state |
| spring | stiffness from it: rubber far, steel hard, glass once, as shards |
| balloon | lift from the temperature under it: hot rises, frozen sinks |
| rocket | its exhaust heats and shoves what is behind; glued fuel makes it burn longer |
| wheel | its rim is that material: grip, sparks, slip or cutting |
| flame, chiller, shock | pour into the whole piece when pressed to it, instead of a cone |
| trigger plate | senses that piece: weight on it, or its becoming burning, wet, charged or frozen |
| hover plate | holds while that piece is charged, lets go when it is not (with no conductor: its own switch) |
| stabilizer | rights the build toward that piece's up; frozen, it locks the angle |
| steering stick | drives every device in the build; its button pulses them all |

Adding a material, an element or a device multiplies: one new row meets everything above.

### Keeping it sane

- Chains cannot run away: a piece passes a given state on at most once per tick, and every new body, blast and weld comes
  from a capped per-second budget that delays rather than drops.
- Body and device states update at 10 Hz within 1 ms a frame in total, nearest first.
- Same cause, same result. Nothing is random where a player is trying to learn a rule.

### How we know it multiplies

A headless **sweep** applies every element to every material, dry, wet and frozen, then puts every device and material
against every other, by touch, glue and reach, and compares with the pieces apart. It reports dead cells and fails on
crashes, runaway energy or missed budgets. Target: at least 70% of cells do something **(my call)**. Dead cells are
fixed by a better general rule, never by a special case. Each row of the tables above also has one test.

## Performance

Build order starts with the generator and a benchmark scene: the city, the flood plane, a 300-part tower and 60 crawling stand-in mutants at 1080p.
Target p99 ≤ 16.7 ms with dynamic resolution. If it misses, city density, facade detail and far levels are cut before
gameplay work starts. Then the day–night loop, then Behaviours in rows, each playable as it lands.

## Testing

Headless Godot scripts in `tests/`, in the style of both engines: generator determinism and sightlines, flood and
culling, support rule and Core rule (a raft must not raise the Core), buoyancy and thrust, inventory, climber movement and states, the
behaviour rows and the pair sweep, the two swarm tests, and a scripted run that wins and one that loses. Feel is judged by the creator playing it.

## Left to the builder

Exact tower rules and decoration, climber look and animation, key bindings, HUD details (hand, slots and crosshair
only), placeholder sound, particle looks, all tuning numbers above, file structure inside `game/`.
