# White Room — design

A standalone debug scene for playtesting every relic in isolation from the run loop.

## Intent and why

Relics are tested today by playing the live city or using F1 creative mode's grant buttons. Both bring
the run with them: flood, weather, clock, loot, hazards, and a city that is not shaped for controlled
relic tests. The white room is a clean place to walk up to any relic, take it, and try it without a run
getting in the way.

## Goals

- Separate scene at `res://game/debug/white_room.tscn`, launchable directly without changing the
  normal game's main scene or run.
- Open white superflat voxel ground, a large white wall behind the relic pedestals, and a second large
  white wall to shoot at.
- 38 relic pedestals — one per relic — arranged in tier groups, using the normal relic look,
  label, and `E` prompt.
- A rectangular pond pit in the flat ground, with water lower than the surrounding terrain.
- Bright, clean white lighting; no flood over the flat ground, no weather, run clock, loot, or
  win/loss state.
- F1 creative mode stays available for filling the tank with any material/state and digging/placing.
- F5 reloads the scene, resetting relics, health, and terrain.

## Non-goals

- No new relic effects or balance changes.
- No changes to the normal run's main scene, city generation, or UI.
- No tests in the repository (per `AGENTS.md`).

## Anti-goals

- A room where the floor or walls disappear under ordinary siphoning/spraying.
- Pedestals that vanish on pickup and force a scene reload for each stack.
- Run systems leaking in: water covering the flat, weather damage, clock phase changes, end screens.

## Approaches

1. **Extend F1 creative mode in the live city (rejected).** Least new code, but the city's flood,
   hazards, and geometry still interfere with controlled tests.
2. **Standalone white-room scene reusing the city's voxel/player/relic systems (chosen).** Keeps all
   relic behavior real, while the room controls the terrain and omits the run systems.
3. **Static mesh room with a simplified sprayer (rejected).** Easier to look at, but siphoning,
   spraying, chemistry, and fragments would not match the real game.

## Layout and constants

- Voxel world cell size `0.5 m`; white material uses `Mat.FOUNDATION` (hardness 255) with a pure-white
  look. The rest of the material set stays intact so sprayed/siphoned materials keep their normal
  behavior.
- Superflat slab: `x, z ∈ [-60, 60]`, top at `y = 0`, bottom at `y = -8`.
- Back wall (behind pedestals): `x ∈ [-50, 50]`, `y ∈ [0, 24]`, front face at `z = -46`, thickness
  `2 m`.
- Shooting wall: `x ∈ [-30, 30]`, `y ∈ [0,24]`, centered at `z = 36`, thickness `2 m`.
- Pond: rectangular pit `x ∈ [-45, -25]`, `z ∈ [5, 25]`, floor at `y = -6`; flood level `y = -2`
  (2 m below the flat, 4 m deep).
- Player spawn: `(0, 0.5, 0)`, facing the pedestal wall.
- Pedestals: rows in front of the back wall by tier — starter at `z = -38`, common at `z = -34`,
  uncommon at `z = -30`, rare at `z = -26`, chaotic at `z = -22`; `2.4 m` horizontal spacing, centered
  on `x = 0`.

## Parts

### White room world

`CityWorld` gains an optional `flat_room` flag (default `false`). When true its `_ready` skips city
generation, landmarks, loot/pickups and flotsam, uses an empty generator, builds the white floor,
both walls and the pond with voxel boxes, sets the flood to `y = -2`, installs the room's lighting, and
still emits `ready_to_play` once the spawn area is solid. Existing city setup is untouched when the
flag is false.

### Relic pedestals

A `RelicPedestal` extends `Pickup` and overrides `take(player)` to grant one stack and keep the pedestal
present, so repeated `E` presses stack the relic. Each pedestal has a low white plinth mesh under the
normal relic visual. The room script creates one pedestal per id in `Relics.ids()`, placing them by
tier using the layout above.

### White room scene

`white_room.tscn` holds the flat-room `CityWorld`, a `Player`, the existing `HUD`, and the white-room
controller. On readiness it assigns the city to the player, activates them facing the pedestals, builds
the pedestals, and handles `restart` (F5) by reloading the scene. A small help label names `E`, `F1`,
and `F5`.

## What's left to the builder

- Exact helper names and boxing math for building the slab, walls and pond.
- How the pure-white foundation def is produced (runtime copy of the material set or a dedicated room
  resource).
- Exact help-label styling, matching the existing UI theme where practical.
