# Siphon-Sprayer playtests (first full run)

The rewrite to the GDD (`docs/design-docs/flooded_city_tower_gdd.md`), solo: one tool, five nights to a rescue, the
first death ends the run. Claude cannot play; the runs are the creator's to fill in. What the benchmark says is at the
bottom.

**Controls:** LMB siphon, RMB spray (a short press at arm's length is the close blast), E take a relic,
WASD/Space/Shift/Ctrl move, F5 restart. There is one tank, a mix of what you siphoned, and the relics you find change
its numbers. Debug: F1 flies; with the mouse free (Esc) its palette fills the tank with any material and state, grants
relics by name (and "+10 Deep Tank"), and sets tonight's weather; `[` and `]` scrub time (silently: the flood follows the scrubbed clock, no swarm).

## What to try, by GDD pillar

**One tool, many uses**
- Siphon the sea and spray it at a wall, a climber, the flood, your own feet.
- Siphon what a live source has made (the matter round a boiler on a ship, a cryo-vault on a seawall, a mast on the
  Spire, island embers): does the carried state read in the tank's dots and on the spray?
- Burn the timber under a steel thing and see it drop.
- Each shape-changing relic (Wide Coat, Mortar, Jet) on the same target. Wide Coat a slick apron; Jet for speed on a raft.
- Spray a mix; carve a foothold mid-climb; spray a ledge.

**The archipelago pulls you**
- Start: paddle for the ruin you can see by spraying water behind you, or stay.
- Is there a reason to sail to each kind of place? Find relics, and the four that raise carving hardness. Time each trip.
- A day is five minutes: how far do you get, and do you make it somewhere before dusk?

**No dominant strategy** (one run each, same seed, then another seed)
- Claim one tall ruin and never leave.
- Live on a raft: grow it, armour its rim, sail it.
- Move every day to a perch just above the water.

**Readable, untaught**
- At midday, can you name tonight's front from the horizon alone?
- After a death, do you know what killed you and what you would change?
- Does wet, oiled, charged, burning and frozen each look like itself, in the world and on the HUD's dots?

## Questions for the first run

Never looked at on screen by a person:
- Landmarks and pickups: do you see them, and tell what each is, from a boat?
- The HUD: the tank number and mix bar, state dots, the relic row and pickup toast. Enough? Legible against sky and water?

**Found while writing this, fixed in the final review (2026-12-17):**
- **Above about 40 m, nothing could reach you.** Terrain collides only within 40 m of a player, so climbers far below
  swam through buildings. Now a mutant more than 35 m from every player carries its own small collision viewer
  (`Mutant` anchor: view 8 m, collision 6 m, no chemistry), so it can climb at any height (test: a player 60 m up a
  pillar is bitten; bench: 40 climbers up a plain 200 m wall reach the top). That alone did not get them up seed 7's
  205 m ruin in a night (highest 72-78 m: a real ruin's floors and ledges hold them), so for a player more than 40 m
  over the water, climbers also come up the perch's own walls 25-35 m below them (test: bitten on that ruin's roof
  within the first night's swarm).
- **A climber straight below its target had no direction to swim** (under a roof or a raft's hull). Now it picks a
  way of its own; one with something overhead swims out from under it, away from the target, and climbs its side.
- **A high fall into deep water drowned you.** Now water brakes a plunge (entry drag) and you surface faster when deep:
  a 115 m fall into a 90 m sea leaves you at full health.
- **Climbers bit through a deck or a thin wall.** A bite now needs a clear line to the player; climbers under a raft go
  out to its side and board it (test: one rising under a raft ends on the deck biting the player).

**Open:**
- **The M1 frame time is unmeasured.** Every benchmark figure here is from a Linux laptop; see Benchmark below.
- **Painting then siphoning can dig through steel at hardness 1.** A coat turns the surface it lands on, steel
  included, into the sprayed material, so the siphon then takes that layer as the softer one. It makes no material
  (a Wide Coat is priced by the volume it paints, and a dig credits only whole units), but it opens steel that
  hardness 1 should not. Painting has no hardness limit, by decision.

Known gaps and tuning questions:
- Pre-existing char burns at 900 C, above the 750 C relay line, so any flame on a char island spreads across it.
- Weather: no leeward shelter, rain or fog particles, or weather sound; latched climbers are not blown off.
- A swimmer's pull (`SINK_PULL` 4000 N) barely sinks a 3x3 m raft (about 5 cm per swimmer). Is that a threat?
- Wreck shards, kill drops and dawn flotsam despawn after 45 s. Long enough to collect them?
- Health never regenerates. Five nights on one bar: tension or a slow death sentence?
- A landing at 10 m/s or less does not hurt.
- Chewers stay on ceilings higher than about 3.95 m.
- Sea water knocks climbers off but never hurts, and a base tank is 300 shots (about 24 s held down; about 6 s to fill
  digging). Is restocking a rhythm or a chore? From a high roof the sea is out of reach: what do you fight with up there?

## Relic feel

Placeholder relics only (the pool is the creator's pass); run each in creative mode and by hand:
- How fast does the tank fill and empty at base (about 6 s digging, about 24 s spraying a Stream)?
- Does a stacked tank feel like progress (the number rolling up, K/M/B), or does it only get longer to fill?
- Does a 30 m dig hold 60 fps, and do the chunks load in time? (5, 15 and 30 m, on rock and on a tower.)
- What does a fully stacked run look like: 12 Deep Tank stacks, a mixed spray onto the sea, Wide Coat plus Mortar?
- Does four Intake relics being guaranteed feel like a goal or a chore to hunt?

**Hand check, 2026-12-17** (`tools/play/play.sh handcheck`, seed 7, Linux laptop, a 60 x 40 x 28 m concrete block built next
to the foundation because the playground city has no ruin; frame figures are while holding siphon for 2 s, which is 12
pulses into the same face; the worst frame is the one that carves):
- Dig radius 5.4 m (12 Wide Bore): 2.6 ms mean, 10.5 ms worst; 3434 units taken; no fragments left loose.
- 16.4 m (20 stacks): 2.5 ms mean, 28.2 ms worst; 23 577 units taken.
- 30 m (25 stacks, the cap): 2.8 ms mean, 110.7 ms worst, a visible hitch on the first pulse; 81 078 units taken. Worth a
  look by hand; unmeasured on an M1.
- Fragment count stayed 1 (the player's wreck) at every radius: the block is one solid, so nothing went loose.
- 12 Deep Tank: capacity 1 228 800, the HUD shows "737.3K"-style numbers and a mix bar; relic row reads "Deep Tank x12".
- A mixed spray (200 foam, 100 concrete) onto the sea fires both; Wide Coat with Mortar fires a glob (the last delivery).
- Not checked by a person: how any of it feels. Fill the table below.

## Runs

| Date | Seed | Strategy | Night reached | What was dull | What was unfair | Notes |
|---|---|---|---|---|---|---|
| | | | | | | |
| | | | | | | |

## Benchmark

`godot --path . --script benchmarks/bench_city.gd` (a storm, a 125 m3 raft, 32 hazard zones, then 60 climbers, then
40 climbers coming up a 200 m wall). Measured on Linux, i7-13620H, RTX 4070 Laptop, seed 7, in a 1267x1375 window
(`benchmarks/results/city_2026-12-17T11-11-48.json`): worst p99 13.6 ms (ship flyby and sky orbit with climbers),
target 16.7, met; loaded views at the 0.70 render-scale floor. 64 fragment bodies: physics 2.9 ms a frame at p50. The 40
anchored climbers on the wall: frame p99 11.2 ms. A chewer's refused bite dry run over 216 m3: 0.10 ms. Details in
`benchmarks/README.md`.

**The target is 60 fps at 1080p on an Apple M1, and these figures are not from an M1.** Run on the M1, from the repo's
root, about 5 minutes, with nothing else running and leave the window alone:

```
tools/build.sh && godot --path . --script benchmarks/bench_city.gd
```

It writes `benchmarks/results/city_<time>.json` with the machine's name in it. Pass: `worst p99 ... met` (16.7 ms) with a
median render scale of 0.7 or more.
