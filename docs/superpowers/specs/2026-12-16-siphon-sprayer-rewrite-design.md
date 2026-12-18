> **Superseded in part (2026-12-17):** §3 chambers and pressure, §4 nozzles and §6 pickups are replaced by `2026-12-17-tank-and-relics-design.md` (one tank, relics, no bot).

# Siphon-Sprayer rewrite — design

Source of truth for *what the game is*: `docs/design-docs/flooded_city_tower_gdd.md` (rewritten in f7e2b59; "the GDD"
below). This document records how the codebase gets from where it is (branch `survive-loop`, b10f4ad) to that game,
and the decisions made on 2026-12-16. **(user)** marks the creator's decisions; **(my call)** marks the author's, each
open to correction. Where this document and the GDD are silent, `2026-12-07-survive-loop-redesign-design.md` still
rules (its Core removal, 5-night clock, height rules, 4× scale and "never teach" stand; its devices, hand, tear tool,
glue and loot crates are superseded by the GDD).

## Intent and why

The GDD replaces an *additive* toolbox (UltraHand, glue, a dozen Zonai-style devices, dig/tear/bucket/shove tools) with
one *multiplicative* tool: the State-Carrying Voxel Siphon-Sprayer. Every verb — harvesting, sailing, climbing aid,
building, chemistry, fighting — goes through it, so its combinations (Material × Chemistry State × Nozzle × Target)
multiply instead of the parts list growing. This rewrite makes the codebase that game.

## Decisions

| | Decision | |
|---|---|---|
| Scope | Everything in the GDD except networking and co-op-only rules | user |
| Delivery | **One long rewrite** on one branch, not playable phases | user |
| Order | **Delete first, then build** on the bare dk_voxel foundation (Approach 1 below) | user |
| Architecture | GDD §3 Approach 1: pure dk_voxel + dynamically grown sprayed rafts | user (GDD) |
| Engine | Godot **4.8** (the repo was ported in b10f4ad; the GDD's "4.7" is stale) | my call |
| GDD *(Proposed Calls)* | All treated as decided | my call |
| Solo only | Solo with **true permadeath**: the first death ends the run. Today's "wake after 30 s by day / skip to dawn by night" goes | user (GDD) + my call |
| Co-op-only rules | Deferred with networking: downed state and revives, foam-raft rescues of a downed friend, "all down = run over", squad-scaled pickup counts. Sprayer, chamber and world state stay keyed per player so co-op can be added | my call |
| Creative mode | Kept, as a sprayer sandbox (grant any material/state/nozzle/chamber/pressure, scrub time, pick weather); every device and glue part of it goes | my call |
| Tests | Headless suite and balance bots rewritten for the new systems; tests of deleted systems are deleted | my call |
| Branch | New branch `siphon-sprayer` off `survive-loop` | my call |

## Goals

1. The GDD's game, solo: a 5-night run (~40 min) won at dawn 6, lost on the first death.
2. One tool, two triggers, no modes (GDD §4.4), usable while climbing.
3. Sprayed rafts that grow freeform, float by their real mass, and sail by spray recoil.
4. Every POI kind yields its own materials, live source and upgrades (GDD §6.2), every seed guaranteeing all of them.
5. Nights escalate by horizon-readable, altitude-scaled weather and three mutant roles (GDD §7).
6. 60 fps at 1080p on an Apple M1 (dynamic resolution), within dk_voxel's budgets.

## Non-goals (this project)

Networking; co-op rules (above); everything the GDD lists as a non-goal (§2): building/gluing/devices, side-tools,
voxel stress/flow simulation, survival meters, meta-progression, flyers, interiors, crafting, saves.

## Anti-goals

The GDD's §2 list, plus one for the rewrite: **legacy shapes leaking into the new code.** No compatibility shims
named after BondServer/VoxelBridge concepts (`bonds`, `part_from_hit`, `tear_box` on a bridge, anchoring); the new
body layer is designed for fragments and rafts, not as a drop-in for the old one.

## Approaches (order of work)

1. **Delete first, then build (chosen, user).** One early step removes tk_build, native, devices, the hand and the
   side-tools with their tests; the new systems are built on bare dk_voxel. Nothing old shapes the new code and nothing
   is kept working twice. Cost: the game is not properly playable until the body layer and the sprayer exist, so early
   work is checked headless.
2. **Build beside, then cut over (rejected).** Old tests guard longer, but the new code tends to copy the old APIs and
   both must be kept alive — phases in disguise, against the "one long rewrite" decision.

The GDD's own §3 also rejected fixed-envelope raft grids (an invisible wall while sculpting) and a GDScript-first
pivot with tk_build dormant (dead weight, and real rafts need the C++ anyway).

## What goes

- `addons/tk_build/` entirely; `native/` entirely (BondServer); their rows in `ENGINE_VERSIONS.md` and its tk_build
  local-changes list.
- `game/devices/`, `game/behaviours/borrow.gd` and `game/behaviours/borrow/`, `game/behaviours/device_states.gd`.
- `game/player/`: `game_hand.gd`, `dig_tool.gd`, `tear_tool.gd`, `shove.gd`, the current `sprayer.gd` (replaced),
  `inventory.gd` (hand/pack slots and the shared pouch are replaced by chambers), `refused.tres`/`selected.tres` if
  only the hand uses them.
- `game/items/` (bucket, backpack item), `game/ui/tear_ring.gd`, `game/ui/inventory_ui.gd` (replaced by a minimal
  chamber/nozzle readout).
- `game/behaviours/freeze_weld.gd` (it is welding; the GDD forbids rafts or pieces fusing) **(my call)**.
- `game/physics/support.gd` (exists only for the hand) and `game/world/loot.gd`'s device crates.
- Tests and play scripts of the above: `test_bond_freed`, `test_borrow`, `test_devices`, `test_device_states`,
  `test_glue`, `test_hand`, `test_engines`, `test_items`, and the device/glue scripts under `tools/play/scripts/`
  (`hub_joint.gd` too). `docs/totk-ultrahand-reference.md` is left as history.

## What stays (and is reworked off BondServer)

The city generator, VoxelWorld, flood, run clock, sky/look, climbing and swimming player body, climbers and swarm,
`ChemBody`, `ContactRules` (sparks, rubber charge — the GDD keeps both), `Magnet` (charged steel pulls loose steel; it is
chemistry, not a gadget **(my call)**), `OilSplatter`, `Sight`, `Haze`, `Steam`, `Budget`, `WindCone` (now driven by the
Wind front), `TerrainDebris`, `Buoyancy`, `TowerCull`, `Keeper`, `Surface`, `Start`, fuel drums and hanging slabs from
`loot.gd`, the end screen, the benchmarks and the play harness. Every one of them that calls `city.bonds` or
`city.bridge` (about 210 call sites) is rewritten against the new body layer.

## What gets built

### 1. Fragment bodies (replaces VoxelBridge + BondServer) — GDScript, `game/world/`

One node on `CityWorld` (GDD calls it `RaftRegistry`; the name is the builder's) that owns the map **VoxelFragment ↔
RigidBody3D** for every loose voxel body: debris, the start wreck, cut-off pieces, sprayed rafts. It:

- makes a body when dk_voxel tears or splits a fragment (`tear_sphere`/`tear_box`, `fragment_split`), keeps it in step
  on `fragment_changed` (`update_body`), frees it on `fragment_burned_out`;
- answers "which fragment is this collider / hit" for the sprayer, `Surface`, climbers, wind and buoyancy;
- reports contacts between bodies for `ContactRules` and impact shattering (what `BondServer.part_contact` and
  VoxelBridge `_on_contact` did), using Jolt contact monitoring;
- has **no** bonds, anchors, islands or hubs. A loose body is one fragment, period.

**Persistence (GDD §3):** a body whose ground has no collision (no player near) must not fall through; a raft far from
every player stays where it floats. `Keeper` keeps doing this, simplified to single bodies.

### 2. dk_voxel C++ additions (`addons/dk_voxel`, listed in `ENGINE_VERSIONS.md` local changes)

- `VoxelFragment::build_sphere(global_center, radius, material)`: adds voxels to a fragment, **growing its local grid**
  when the sphere reaches past it, then recomputes mass, centre of mass and collision so `update_body` and `Buoyancy`
  see the new hull at once.
- **Bounded 6-connected loosening:** after a solid-removing edit (dig, siphon, burn-out, chew, shatter), solids within
  a fixed **6 m** box around the edit that are no longer 6-connected to terrain outside the box become loose fragments
  (and so bodies). Same rule for ruins and sprayed builds. This is what makes "burn the timber supports and the steel
  beams drop" work.
- **Paint/veneer** for Wide Coat: replace the material (and stamp state) of existing surface solids in a thin shell,
  without adding volume. The builder may instead build a thin layer if that reads and plays the same.
- **Chemistry rules the GDD names that dk_voxel lacks**, each with a self-test. Check every rule in GDD §4.1 and §6.1
  against `src/core/chemistry/rules/`; at least sand + intense heat → glass, rusted steel + intense heat → steel, and
  hardness values matching the GDD's tiers in `city_materials.tres` are expected to be new.

### 3. The Siphon-Sprayer — GDScript, `game/player/`

Replaces DigTool, Sprayer, GameHand, TearTool, Bucket, Shove and Inventory. Per player:

- **Chambers** (1 → 3), each `{material_id, chem_state, amount}`, capacity ~60 units; one active.
  `chem_state` is the dk_voxel snapshot: `temperature, wetness, oil, fire_strength, frost, charge`.
- **Siphon (LMB hold)** follows GDD §4.1 exactly: carvable target (hardness ≤ Intake Pressure, any loose shard/fragment,
  flood water) → pull its material and live state (dig the terrain / fragment, read `get_chemistry` at the point);
  uncarvable live landmark or too-hard live surface → *infuse* the active chamber's carrier with that state, turning
  material where the chemistry says so (water + frost → ice, etc.). Empty chamber at a live source = nothing happens.
  Same material tops up and blends state; a different material goes to an empty chamber or is refused until vented.
- **Spray (RMB hold)** through the active nozzle: on terrain → `build_sphere` + `add_element_sphere` with the carried
  state; on a fragment → `VoxelFragment::build_sphere`; on open water → buoyant solids start a new raft fragment, dense
  solids sink (are lost), liquids/states make a flood-surface hazard (§5 below); on a body (climber, player, loose
  fragment) → impulse + damage by hardness + state onto its `ChemBody`/voxels. Sprayed **sea water wets and pushes;
  it builds no voxels** unless its carried state has frozen it to ice **(my call)**.
- **Recoil:** spray pushes the player (and the body they stand on) opposite the shot; baseline on Stream with water,
  strong on High-Pressure Jet. This is how rafts sail.
- **Close blast:** a short Spray tap at melee range knocks climbers off walls and shoves things over edges (no Shove).
- **Self-guard, vent (F), state decay** per GDD §4.2. Works while clinging.
- **Intake Pressure** 1–5, absolute tiers, sets carve hardness, reach and rate.

### 4. Nozzles — GDScript

Stream (start), Wide Coat, Mortar Glob, High-Pressure Jet, per GDD §4.3; cycled with R. Each is data plus a delivery
function (projectile arc / cone veneer / lobbed glob / beam) over the same spray-impact code.

### 5. Flood-surface hazard layer — GDScript

Timed zones on the flat flood plane from sprayed oil/fuel (floating, burnable slick), charged water (shock ring zapping
swimmers, swimming players and touching hulls), hot and chilled water. They never turn the sea into terrain.

### 6. World: landmarks, pickups, start

- **Live elemental landmarks:** boilers (fire/heat) on wrecked ships, cryo-vaults (frost) on seawalls, a lightning mast
  (charge) on the Beacon Spire, placed per POI from the generator's POI list like `loot.gd` places things today. Each is
  a persistent source players infuse at, uncarvable, until the flood covers it — then it is dead for the run.
- **Pickups** (E to take): nozzles, 2nd/3rd chamber, Intake Pressure tiers, distributed per GDD §6.2's table; every
  seed guarantees all 4 nozzles, both extra chambers, every pressure tier and all three landmark kinds. Solo spawns
  one of each pickup where the table puts it; squad-scaled counts come with co-op **(my call)**.
- **Start:** dawn of day 1 on a floating timber wreck (a fragment body) among floating buoyant shards, base sprayer.

### 7. Nights — GDScript

- **Weather fronts:** the 7 of GDD §7.2, seeded per run (night 1 clear; nights 4–5 may pair two), visible on the
  horizon from midday, active dusk to dawn, strength scaled linearly with altitude above the flood. Surge adds 50% to
  that night's rise. Wind reuses `WindCone`.
- **Mutants:** Climbers (exist), **Chewers** (night 2+, ~10%: chew time by hardness, never steel, never undermine a whole
  tower) and **Swimmers** (night 2+, ~10%: never climb, grab swimmers, latch onto raft hulls and drag down). Dead
  mutants burst into floating fuel/oil shards.
- **Dawn flotsam:** a few `TerrainDebris` pieces near loaded waterlines, within the piece budget.
- **Fall damage by landing hardness** for players and mutants (deep water breaks any fall), replacing today's flat
  speed rule.

### 8. HUD

Minimal: active chamber (material + a state tint/icon + amount), other chambers, nozzle, pressure tier. No hints,
tutorials or recipe UI (GDD anti-goal). Diegetic tank glow is welcome if cheap.

## Constraints

- Game logic in GDScript; C++ only in the project's own `addons/dk_voxel` copy, every change listed in
  `ENGINE_VERSIONS.md`; upstream engine repos untouched.
- No voxel stress, weight or flow simulation; loosening stays bounded to its 6 m box.
- 60 fps at 1080p on M1; dk_voxel's 10 Hz chemistry tick, debris/fragment budgets and 32-material cap. Raft size and
  fragment count are capped by budget, not by an invisible grid wall.
- Code stays multiplayer-ready: no singletons for "the player"; sprayer, chambers and pickups belong to a `Player`.

## Done means

Every GDD system above is in; the headless suite (`tests/run.sh`) passes with tests covering siphon/spray/infuse rules,
chambers, nozzles, raft growth and buoyancy, recoil, loosening, landmarks, pickups, weather, each mutant role and
permadeath; the balance bots finish runs; the city benchmark holds 60 fps at 1080p on M1; a human playtest sheet
(`docs/playtests/`) is written for the first full run.

## Left to the builder

Everything in GDD §9 (durations, rise metres, cull depth, capacities, ammo ratios, veneer thickness, recoil curves,
decay timers, pressure reach/rates, restitution, damage curve, chew times, wave counts, presentation), plus: the body
layer's name and API, how weather applies ambient chemistry (C++ ambient field or GDScript element boxes), the exact
6 m loosening box shape, the order of work within the rewrite, and how creative mode exposes the new systems.
