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

**Found while writing this, not fixed: decide before judging any strategy.**
- **Above about 40 m, nothing can reach you.** Terrain has collision only within 40 m of a player, so climbers far below
  swim through the buildings and tread water under you all night (measured on a pillar: bitten after 12 s at 20 m, 14 s
  at 35 m, never at 45 m). A tall ruin, the Spire or a floating island is a free night.
- **A roof with open water "under" it to the eye of a swimming climber stalls it:** a climber straight below its target
  has no direction to swim and no wall to find. The same happens under a raft's hull.
- **A high fall into deep water drowns you.** Water breaks the fall, but nothing slows the plunge: from 30 m you sink
  26 m and lose a little health, from 60 m you sink 51 m and drown before you surface. Late in a run the sea is that
  deep under every high perch.

Known gaps and tuning questions:
- **Climbers bite through a deck or a thin wall** (0.5 m): a bite only measures distance. Under a raft you cannot see
  or shoot them. Does it read as unfair? A line-of-reach check is easy, but then nothing gets them aboard: they sit
  under the hull. How should they board?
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
| idle (does nothing) | died at 12-13 s | | | | | dead | 0 |
| claim a ruin (about 205 m up) | lived, hp 100 | lived, hp 100 | lived, hp 100 | lived, hp 100 | died at 26 s | blown off, drowned | 0 |
| live on a raft | died at 25-32 s | | | | | dead | 1-3 |
| migrate nightly to a low roof | died at 38-46 s | | | | | dead | 1-4 |

Read these with the two findings above: the ruin's four free nights are the 40 m bug, not a strong strategy (on night 5 the
thunder and wind front blew the bot off, it plunged tens of metres and drowned before it could surface), and the raft
bot is bitten from under its own deck. One seed; the times move by several seconds from run to run, so the raft and
migrate bots are only asserted to knock climbers off with the spray (19 to 52 a run; none with it forced off).

The bots aim well (a head that turns at 8 rad/s, leading the shot), travel by teleport, and use no pickup, landmark,
pressure upgrade or nozzle but the Stream. They measure holding a place, not getting to it, and not what a player with
chemistry can do.

## Benchmark

`godot --path . --script benchmarks/bench_city.gd` (a storm, a 120 m3 raft, 32 hazard zones, then 60 climbers).
Measured on Linux, i7-13620H, RTX 4070 Laptop, 1920x1080, seed 7
(`benchmarks/results/city_2026-12-17T06-35-34.json`): worst p99 15.2 ms (loaded ship flyby with climbers), target 16.7,
met; loaded views at the 0.70 render-scale floor. 64 fragment bodies: physics 3.9 ms a frame. A chewer's refused bite
dry run over 216 m3: 3.5 ms. Details in `benchmarks/README.md`.

**The target is 60 fps at 1080p on an Apple M1, and these figures are not from an M1.** Run on the M1, from the repo's
root, about 5 minutes, with nothing else running and leave the window alone:

```
tools/build.sh && godot --path . --script benchmarks/bench_city.gd
```

It writes `benchmarks/results/city_<time>.json` with the machine's name in it. Pass: `worst p99 ... met` (16.7 ms) with a
median render scale of 0.7 or more.
