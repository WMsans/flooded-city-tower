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
Every combo below is planned, works through the general physics and chemistry rules, has its parts placed near each
other, and is never pointed at by a tutorial, a prompt or a UI hint.

## Goals

1. A run from morning to dawn, about 9 minutes, that can be won and lost.
2. Build anything by hand from torn voxels and salvaged devices.
3. A small seeded city, read by sightlines rather than a minimap.
4. A flood that forces the Core upward.
5. A siege by mutants that obey the same physics and chemistry as everything else.
6. Every planned combo works, with a test proving it.
7. 60 fps at 1080p on the creator's M1 (8 GB), with dynamic resolution.

## Non-goals (later projects)

Networking, voice, downed-teammate rescue, the other mutant types, weather and events, rescue altitude and endless
mode, mid-rise and penthouse materials and devices, gliders, grappling, saving a run, menus beyond start and restart,
character customisation, music.

## Anti-goals

- Anything that makes a combo look authored: special-case code for one combo, a hint, an achievement.
- Lifting yourself or the Core with the hand, directly or through other objects.
- Flying the Core up.
- Code that assumes there is exactly one player. No singletons for player state; systems take a player or iterate the
  `player` group. No networking scaffolding either.
- Any edit to the engine repos **(user)**.
- Names, art, sounds or layouts from an existing game. Player-facing names and looks are this game's own: salvaged
  city machinery. Engine class names stay internal. **(my call)**

## Constraints

- Godot 4.7, Jolt, GDScript for the game. C++ only for the city generator.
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
together**)**. `ENGINE_VERSIONS.md` records the source commits and the exact local changes to dk_voxel: two new files,
one line in `SConscript`, one resource class and its registration in `terrain_resources.*`. Compiled libraries and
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
  and the backpack there. Every seed is guaranteed all eight devices, the backpack and at least 20 m³ of each
  material the combos need.
- **Materials.** `city_materials.tres` from the demo as the base: rubble, concrete, broken concrete, timber, steel,
  glass, fuel, plus ice and water left in place for later.
- **Flood.** One flat plane, `flood_y`, drawn with the engine's water shader on a plane mesh and passed to
  `VoxelWorld.flood_height`. It rises 6 m during the night **(my call)**, permanently.
- **Submerged parts.** Before anything is removed, every part that crosses `flood_y` and belongs to an anchored build
  is pinned with `set_anchored`; then parts wholly below `flood_y − 8 m` are released and freed. A test proves a
  healthy tower never falls because of this.

## Player

- First person, as in both demos, with the demo's cel look **(my call, shown and not corrected)**.
- Walk, sprint, jump, mantle ledges up to 1.5 m, swim at the surface and dive. No wall climbing. **(my call)**
- Health is hidden, shown by screen edges. Drowning starts after 10 s under water. Falls hurt above 14 m/s, not into
  deep water. **(my calls)**
- **Going down.** The first time in a day–night cycle you wake at the Core with your backpack dropped where you fell
  (it floats, and can be recovered). The second time before dawn ends the run (GDD).
- **Backpack.** 2 slots, 5 with the found backpack. Devices, the bucket and pieces of at most 0.25 m³ fit. Anything
  larger is carried by hand or hauled.
- **Tear tool.** Pulls a ball or a slab out of the city as a live part (`VoxelBridge.tear_sphere` / `tear_box`,
  slab 2×2×0.5 m). Pulling takes longer in harder material: 0.3 s timber, 2 s steel. Parts already built can be cut
  with it too.
- **Water bucket.** Fills from the flood; a throw is a wetness element (1.5 m ball). It places no standing water in
  this slice **(my call:** frozen ramps need a cold device, which is not in it**)**.
- **Shove.** Knocks a mutant back and does no damage; contraptions do the killing **(my call)**.

## The hand

Grab, carry, rotate, glue and shake loose are tk_build's `UltraHand`, with blueprints off (GDD: hand-built only).

**Support rule (user).** The hand cannot lift an object when lifting it would move the player or the Core in any way,
including indirectly. In practice:

- Refused at grab, and let go at once while carrying, when the player or the Core stands on the held build, or on
  something that rests on it, through any chain of contacts, welds and hinges.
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

A heavy `tk_unliftable` part: devices can push nothing it is welded to. Mass 50,000 kg, so being stood on or bumped
does not move it. 100 health; mutants claw it. It drowns when its centre is below `flood_y`. Water does not lift it
either: a build it is glued to, or rests on through the support chain, gets no buoyancy, so it cannot ride a raft up
with the flood **(my call**, extending the GDD's anti-lift rule from devices to water**)**. It starts on the
foundation at +3 m, so the 6 m night forces at least one real floor of tower. Its light shows its state: steady
secured, pulsing loose, red under attack. **(my calls, apart from the GDD's rules)**

## Devices

Eight, all from tk_build: fan, steering stick, balloon, flame emitter, shock emitter, spring, time bomb, trigger
plate **(my call)**. Found in crates, or struck to toggle (`hit_toggle`). All wear out and are consumed (GDD).

The demo's devices weigh 1/100 of full scale, tuned against 4 kg crates. Voxel parts here weigh real amounts (a
timber slab is 1.2 t), so game device scenes use full-scale masses, and `Spring.launch` and `TimeBomb.strength` scale
the same way **(my call)**. A test checks that one fan moves a one-slab timber raft and that two balloons lift it.

Parts float by volume against water density: timber and glass float, concrete and steel sink, and hollow builds
float as far as their own volume allows.

## Night

- **Clock.** Day 5:00, dusk 1:00, night 3:00 **(my calls)**. Dusk is told by siren, sky and swell. No on-screen timer.
- **Climbers.** The one mutant: a rotation-locked `RigidBody3D` in group `mutant`, so springs, blasts and falling
  slabs act on it as on anything. They swim up in three waves, 24 in all, at most 12 alive.
- **Movement.** They crawl any surface by feeling with short rays, steering along the surface toward the nearest of
  player, Core or what blocks them. No navmesh. Glass is too slick to climb.
- **Blocked.** After 4 s without progress they chew what is in front of them (`dig_sphere`), or climb over each
  other. They never choose a target at or below the waterline parts, so the tower's foot is safe from deliberate
  chewing (GDD).
- **Chemistry.** Each carries wet, burning and charged. They arrive wet. Charge in the voxels under them, or a shock
  pulse, stuns wet ones for 3 s. Fire hurts dry ones, dries wet ones, and a burning climber sets light to timber it touches.
- **Death.** Damage comes from impact impulse, fire, shock, falling and blasts. Bodies sink.
- **Dawn.** Survivors retreat over the edge. The run is won if the Core stands.
- **Lost.** Core drowned, Core destroyed, or the player down twice.

After a win or a loss: one screen with the seed, a restart on the same seed and a restart on a new one.

## Planned combos (never shown to the player)

Each is a headless test using only general systems. Parts for each spawn within sight of each other on every seed.

| # | Combo | Through |
|---|---|---|
| 1 | Steel floor + shock emitter: one pulse stuns every wet climber on it | conduction, wetness |
| 2 | Bucket makes dry climbers or a timber floor conduct | wetness |
| 3 | Fuel drum + anything burning: chain blast | explosion fire |
| 4 | Cut a hanging slab loose: it crushes what is below | splitting |
| 5 | Spring in a wall + trigger plate throws climbers into the sea | contacts |
| 6 | Glass skirt stops the climb until they chew it, and it drops them | friction, shatter |
| 7 | Balloon over a timber fire flies a raft | hot air |
| 8 | Burning raft on a fan rams the mob | thrust, fire |
| 9 | Burning climber lights your own tower; the bucket or the flood puts it out | fire, wetness |
| 10 | Time bomb beside fire goes off early: a fire fuse | ignition |
| 11 | Glass floor under a heavy block: a blow drops it | shatter |

Adding a combo means adding parts and a test, not code for the combo.

## Performance

Build order starts with the generator and a benchmark scene: the city, the flood plane and a 300-part tower at 1080p.
Target p99 ≤ 16.7 ms with dynamic resolution. If it misses, city density, facade detail and far levels are cut before
gameplay work starts.

## Testing

Headless Godot scripts in `tests/`, in the style of both engines: generator determinism and sightlines, flood and
culling, support rule and Core rule (a raft must not raise the Core), buoyancy and thrust, inventory, climber movement and chemistry, the eleven
combos, and a scripted run that wins and one that loses. Feel is judged by the creator playing it.

## Left to the builder

Exact tower rules and decoration, climber look and animation, key bindings, HUD details (hand, slots and crosshair
only), placeholder sound, particle looks, all tuning numbers above, file structure inside `game/`.
