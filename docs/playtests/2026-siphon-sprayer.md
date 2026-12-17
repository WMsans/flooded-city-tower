# Siphon-Sprayer playtests (first full run)

The rewrite to the GDD (`docs/design-docs/flooded_city_tower_gdd.md`), solo: one tool, five nights to a rescue, the
first death ends the run. Claude cannot play; the runs are the creator's to fill in. What the bots and the benchmark
say is at the bottom.

**Controls:** LMB siphon, RMB spray (a short press at arm's length is the close blast), 1-3 or the mouse's side buttons
chamber, R nozzle, F vent, E take, WASD/Space/Shift/Ctrl move, F5 restart. Debug: F1 flies; with the mouse free (Esc)
its palette fills a chamber with any material and state, grants pressure, nozzles and chambers, and sets tonight's
weather; `[` and `]` scrub time (silently: no flood rise, no swarm).

## What to try, by GDD pillar

**One tool, many uses**
- Siphon the sea and spray it at a wall, a climber, the flood, your own feet.
- Carry a material to a live source (boiler on a ship, cryo-vault on a seawall, mast on the Spire, island embers) and
  hold LMB: does the infusion read? Then water at the vault (ice), sand at the boiler (glass).
- Burn the timber under a steel thing and see it drop.
- Each nozzle on the same target. Wide Coat a slick apron; Jet for speed on a raft.
- Swap chambers mid-climb; carve a foothold; spray a ledge.

**The archipelago pulls you**
- Start: paddle for the ruin you can see by spraying water behind you, or stay.
- Is there a reason to sail to each kind of place? Find a chamber, a pressure tier, a nozzle. Time each trip.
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
- The HUD: chamber lines, state dots, nozzle and pressure. Enough? Legible against sky and water?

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
- **Painting then siphoning can dig through steel at Pressure 1.** A coat turns the surface it lands on, steel
  included, into the sprayed material, so the siphon then takes that layer as the softer one. It makes no material
  (Wide Coat is priced by the volume it paints, and a dig credits only whole units), but it opens steel that
  Pressure 1 should not. Painting has no hardness limit, by decision.

Known gaps and tuning questions:
- Pre-existing char burns at 900 C, above the 750 C relay line, so any flame on a char island spreads across it.
- Weather: no leeward shelter, rain or fog particles, or weather sound; latched climbers are not blown off.
- A swimmer's pull (`SINK_PULL` 4000 N) barely sinks a 3x3 m raft (about 5 cm per swimmer). Is that a threat?
- Wreck shards, kill drops and dawn flotsam despawn after 45 s. Long enough to collect them?
- Health never regenerates. Five nights on one bar: tension or a slow death sentence?
- A landing at 10 m/s or less does not hurt.
- Chewers stay on ceilings higher than about 3.95 m.
- Sea water knocks climbers off but never hurts, and a tank is 60 shots (about 5 s held down). Is restocking a rhythm
  or a chore? From a high roof the sea is out of reach: what do you fight with up there?

## Runs

| Date | Seed | Strategy | Night reached | What was dull | What was unfair | Notes |
|---|---|---|---|---|---|---|
| | | | | | | |
| | | | | | | |

## What the bots say

`LIMIT=4000 tests/run.sh balance`: seed 7, day 30 s, dusk 5 s, night 150 s, the flood rising 16/20/24/28/32 m.

| Bot | Night 1 | 2 | 3 | 4 | 5 | End | Kills |
|---|---|---|---|---|---|---|---|
| idle (does nothing) | died at 12 s | | | | | dead | 1 |
| claim a ruin (about 205 m up) | died at 83 s | | | | | dead | 4 |
| live on a raft | died at 77-80 s | | | | | dead | 17-19 |
| migrate nightly to a low roof | died at 41 s | | | | | dead | 1 |

After the final review's fixes (2026-12-17). Before them the ruin bot lived four nights at full health and the raft
bot died at 25-32 s to bites through its own deck: the ruin's free nights were the 40 m bug, not a strong strategy.
Now climbers come up the ruin's walls (36 knocked off before it died), and on the raft they board from the side, which
the bot's spray answers (86-88 knocks). One seed; the times move by several seconds from run to run, so the raft and
migrate bots are only asserted to knock climbers off with the spray (46 to 88 a run; none with it forced off).

The bots aim well (a head that turns at 8 rad/s, leading the shot), travel by teleport, and use no pickup, landmark,
pressure upgrade or nozzle but the Stream. They measure holding a place, not getting to it, and not what a player with
chemistry can do.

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
