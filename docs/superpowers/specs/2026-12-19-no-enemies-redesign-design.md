# No-Enemies Redesign: Implementation Design

Turns the game built through `survive-loop` (mutants at night, shove and sprayer as weapons) into the game described by
commits `67b4f91` and `3d45cc6`: no enemies, constrained climbing, a harmful night flood, eight weather fronts with
squalls, a 38-relic catalog, and a smaller world. One rewrite, so the creator can hand-playtest the new loop and tune its
numbers.

## Source of truth

The design lives in `docs/design-docs/`: the GDD and its six companions. Each companion ends with an "Implementation
Deltas" list; together those lists are the work. Where documents disagree on a number, the order is
`balancing-and-pacing.md` > the system's own companion > the GDD. This document only records what the creator decided
about the rewrite and the calls made where the docs leave a gap.

## Intent

A build the creator can sit down and play from Dawn 1 to Dawn 6 (or to death), where every rule in the docs is live and
readable, so the doc numbers can be tuned by hand. Balance itself is not this work's job: the doc numbers go in as written.

## Scope (decided by the creator)

- **In:** every gameplay rule in the docs; all 38 relics; placeholder visuals for every tell a rule needs to be readable.
- **Placeholder visuals means:** colored particles, tints, simple meshes, `Label3D`, `ColorRect` vignettes. No new
  shaders, no art polish (charged-rubber ripple shader, nozzle motes, night-water caustics, relic wisp effects stay
  for a later pass; a plain colored stand-in takes each one's place).
- **Out:** audio (the repo has no sound files: the audio telegraph bank is skipped, visual tells carry every warning);
  co-op, networking, downed/revive (no networking exists; the docs defer it). Solo is strict permadeath. Health,
  exposure, grip, tank and relics stay per-`Player` so a networking pass can add more players later.

## Approach (picked by the creator)

Considered:
- **A. One branch in stages** — one rewrite, one merge, done in a fixed order; the game launches and tests pass after
  every stage. *Picked*: playability is checked along the way, and a breakage points at one stage.
- **B. Everything at once, then fix** — fewest steps on paper; ~40 deltas landing together in the sprayer, player and
  weather code make the first launch a tangle of failures with no way to tell which change caused which.
- **C. Parallel per-system agents on separate worktrees** — faster wall-clock, but the systems meet in the same files
  (`siphon_sprayer.gd`, `player.gd`, `weather.gd`): painful merges and no integration until the end.

Work happens on a new branch off `survive-loop` (call: `redesign`). One commit (or a few) per stage.

## Stages

Each stage ends with: `tests/run.sh` green (old tests for removed behaviour deleted, not skipped), the main scene
launching headless without script errors, and a short run (a play script reaching Night 1) without errors. New
non-trivial rules leave one test each behind.

1. **Remove the enemies.** Delete `game/mutants/` and its tests (`test_swarm`, `test_climbers`, `test_swimmers`, and
   the mutant parts of `test_contacts`, `test_wind`, `test_chem_body`, `test_flood_hazards`, `test_oil`, `test_nozzles`,
   `test_siphon_spray`, `test_weather`). Remove `Swarm` from `main.tscn`/`main.gd`, `Relic.on_kill`, the sprayer's
   kill watching and projectile body-damage (`SiphonSprayer.damage`), and `Mutant` branches in wind, steam, fall,
   nozzles, sight, chem_body, weather. Remove the old "down and wake 30 s later" rule (`test_down`): solo death ends the
   run. Impulse on bodies from shots and the close-range pulse stay.
2. **Body rules** (`balancing-and-pacing.md` §2.1, §3, §4; `player.gd`, `fall.gd`, `run_clock.gd`, `flood.gd`):
   climb grip burst (7 m vertical budget, 4.5 / 6.5 m/s, sprint 1.5× drain, 0.25 s footing delay then 1.5 s refill);
   hands busy while climbing; shedding on wet/oiled/frosted/smooth/overhang; fall damage by drop height and landing
   tier (replaces the speed table in `Fall`); 100 HP, no regen, full heal at Dawn; harmful night water 14 HP/s;
   flood curve `[22, 32, 42, 42, 42]`; Dawn flotsam Foam/Timber only; per-voxel hull erosion at night (see the
   erosion decision below) and storm chop on rafts; plain Rubber bounce (see the Rubber decision below). HUD: health bar, grip arc (shown only while climbing or
   refilling), night-water vignette.
3. **Tank and sprayer** (`elements-and-materials.md` §7, `relics.md` §2–3; `tank.gd`, `shot.gd`,
   `siphon_sprayer.gd`, `nozzles.gd`): no state decay; proportional displacement when full; a shot fires full size on
   a low tank; `Shot` gets composable fields (`trajectory`, `veneer`, `ribbon_len`, `pellets`, `bounces`, `echoes`)
   replacing `delivery`, with the 18-projectile cap; the soft caps (dig radius 5.5 m → yield, shot radius 3.5 m →
   efficiency, reach 28 m). The existing 11 relics are ported to the new `Shot` here so nothing regresses.
4. **Chemistry** (`elements-and-materials.md` §4, §8): oil blocks wetness (C++ `20_wetness.cpp`); oil always explodes
   on fire (0.4 s fuse) or spark (instant) unless frost-gelled, scaled by concentration (C++ `30_fire.cpp` emits the
   event; GDScript applies blast, crater and launch, reusing the existing explosion code in `bodies.gd`/
   `oil_splatter.gd` where it fits); steam geysers launch players 12–16 m with 0 damage and wet them; charged rubber
   catapult 14–18 m; magnets read charged static steel, 9 m reach, pull steel-ballasted rafts and relic pickups;
   sea-ice crusts and oil slicks on open water; material table fixes (Glass density 2500, Timber 650). Rebuild the
   addon with `tools/build.sh` and run its self-test.
5. **Weather** (`weather-and-nights.md` §7–8, `balancing-and-pacing.md` §4): add Storm Debris; split fronts into
   shelter / relocate / modifier; the 5-night schedule, no-repeat rule and compatibility matrix; seeded squall/lull
   cycle driving every front; 2 s lightning telegraph, roof cratering, steel charge wavefront, rubber harvest;
   Cyclone leeward occlusion and shot deflection; Cold Snap and Heatwave exposure meters; Surge steam. Placeholder
   tells: debris shadows, lightning crackle, wind streaks, white geyser vs dark-red surge steam, exposure vignettes,
   the Storm Debris horizon silhouette in `front_sky.gd`.
6. **World** (`archipelago-and-pois.md` §6): `WORLD_SCALE` 4.0 → 1.5 and Floating Islands lifted to 135–195 m
   (C++ `city_terrain.cpp`); Rubber fenders and unlit oil pools / fuel drums placed per the scarce-resource floor;
   some relic spots on thin Timber/Rubble supports so undermining drops them; Glass panes on Seawalls, Floating
   Islands and the Spire; landmarks die when the flood covers them. City and start tests get new expectations; the
   seed invariants in §5 become a test. Benchmark results go stale; that is accepted.
7. **Relics** (`relics.md` §4–6): all 38 scripts registered in `Relics.ALL`, with tiers; the new hooks (`on_bounce`,
   `on_air_tick`, `on_land`); dealing of `32` relics solo with 4 guaranteed Intake and tier weights by spot tier;
   pickups show a tier-colored wisp and a look-at `Title + blurb` label; the HUD relic row uses tier colors.

The order puts each stage on top of what it needs: relics last because they hook into everything before them; world
before relics because dealing needs the new spot counts.

## Decisions the creator made on the reviewer's questions

These override the design docs where they differ; the design docs get the same changes in the stage that builds them.

### Every front hazard scales with altitude (rebalanced)

The creator: everything scales, rebalance what sounds wrong. With the existing curve
(`s = clamp(height above flood / 80, 0.1, 1.0)`), body damage near the water would mostly vanish: Surge steam (which
lives within 12 m of the flood) would fall to 1–2 HP/s and a low unheated shelter would never freeze in a 150 s night.
So two curves:

- **Forces and fields** keep the existing curve `s` (0.1× at the waterline → 1.0× at +80 m): Cyclone gust force,
  Downpour soak, fog thickness, Heatwave drying and warming of voxels, Cold Snap chilling of voxels, shot deflection.
- **Body damage and exposure** use `s_body = 0.5 + 0.5 · s` (0.55× at the waterline → 1.0× at +80 m). The numbers in
  `balancing-and-pacing.md` §4 become the full-altitude values:

| Hazard | At +80 m (doc number) | At the waterline |
|---|---|---|
| Storm Debris hit | 30 HP | 16.5 HP |
| Lightning direct / floor pulse | 55 / 20 HP | 30 / 11 HP |
| Cold Snap exposure fill (lull / squall) | 20 s / 8 s | 36 s / 15 s |
| Cold Snap frozen damage | 5 HP/s | 2.75 HP/s |
| Heatwave exposure fill (still / flare) | 18 s / 8 s | 33 s / 15 s |
| Heatwave scorch damage | 5 HP/s | 2.75 HP/s |
| **Surge steam** (rebalanced) | base **18 HP/s** | 9.9–11.3 HP/s within its 12 m zone |

  Surge steam's base rises from 10 to 18 so that inside the only band where it exists it still kills in about 10 s, as
  the doc intends. An unheated low shelter in a Cold Snap still kills in about 70 s, so the hearth stays necessary.
- **Not a front, not scaled:** Harmful Night Water (14 HP/s), burning body (8 HP/s), fall damage, explosions. These
  are the flood and chemistry, not weather.
- How often things happen (lightning interval, debris barrage density, squall rhythm) does not scale; only how hard.

### Rubber bounces on a jump

- Walking and standing on Rubber is normal, so Rubber floors and canopies are usable in a Thunderstorm.
- Landing on Rubber: 0 fall damage, and the body bounces back at 0.8 of its landing speed (`bounce = 0.8`).
- **Pressing jump while on Rubber** launches 6–8 m up. On **Charged Rubber** that jump launches 14–18 m along the
  pad's surface normal (an angled pad throws sideways). Both fire `on_bounce`.
- Steam Geysers still launch with no jump needed.

### Night-water erosion is a per-voxel rate, rebalanced so no raft survives a night

- Every buoyant voxel of a floating raft that is under the night water dissolves at its material's rate. Erosion works
  on the whole submerged surface, not one waterline layer, and storm chop rolls rafts so more of them gets wet.
- The rate **ramps up through the night**: ×1 at nightfall, up to ×4 by three quarters of the night.
- **Targets** (each becomes a test):
  - A typical day raft (about 9 m³, a 3 × 3 m deck 1 m thick) lasts about the doc windows at nightfall: Foam ~25 s,
    Timber ~75 s.
  - A raft at the existing size cap (`MAX_RAFT_VOLUME`, 120 m³) of any one buoyant material, as a flat slab or a
    cube, sinks before the night ends.
- **Rubber erodes too** (a change to the docs, which call it immune): at a quarter of Timber's rate. Rubber trim still
  buys a lifeboat a lot of time, but even an all-Rubber raft does not survive the night. Sea-Ice keeps its ~10 s
  (~5 s in Surge) melt.
- Only floating rafts erode. Sprayed static structure under the flood is left alone: it does not collapse, and the
  flood has already claimed it.

## Calls made where the docs leave a gap (the creator can overturn any)

- **No deep diving:** the GDD lists only surface-swimming. Diving under and breath/drowning go; the dive key still
  lets go of a wall.
- **Material rule table in GDScript:** climbable-when-dry, fall tier and scarcity live in a table in
  `game/materials/mat_rules.gd` (`class_name MatRules`), not as new fields on the C++ material type. Same data, no
  extension change.
- **Charged rubber state in GDScript:** a registry of charged rubber spots with a 20 s expiry, set when charge touches
  rubber (charged shot, charged neighbour, lightning), instead of a new C++ field.
- **"Enclosed hollow" for Surge steam:** a player within 12 m above the flood with solid overhead within a few metres.
- **"Lingering" for Heatwave:** heat builds while the player stands on dry ground and has moved little over the last
  few seconds; it drops on wet, icy or snowy footing, when the body is wet, or after moving to a new spot.
- **Storm debris** falls as physics projectiles with a shadow disc telegraph; H3–H4 voxels hit count toward
  Concrete → Broken Concrete → breach.
- **Branch name** `redesign`; stage commits on it; merging is the creator's call at the end.

## Goals, non-goals, anti-goals

- **Goals:** every doc rule live; all 38 relics working and stackable; every hazard readable without sound; a full
  run playable to Dawn 6 or death.
- **Non-goals:** audio, shaders and visual polish, co-op and networking, balance beyond the doc numbers.
- **Anti-goals:** a stage that leaves the game unlaunchable; dead enemy code left behind; numbers that silently differ
  from the docs (any deviation is written into this document); tests skipped instead of rewritten.

## Left to the builder

File layout of new systems, test design, the look of each placeholder, performance work within the docs' soft caps,
and splitting a stage into smaller commits.
