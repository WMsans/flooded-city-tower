# Solo loop playtests

Plan 2 asks for two whole runs played by hand. Claude cannot play; these are the creator's to fill in.
What the automated checks already say is at the bottom, to read the runs against.

## What to try in a run

- Swim out, tear a slab, and float back on it. Glue a fan to it and cross to an island.
- Carry the Core up an anchored tower before dusk. Try to cheat it up on a craft, a raft or a lever (it should drop).
- Climb the city; climb something wet or glass (you should slip).
- Pocket devices and a small piece; lose the backpack; go down with things in your slots.
- At night: throw climbers off by hand, then build something that throws or burns them instead.

## Runs

| Date | Seed | Won or lost | What was dull | What was unfair | Notes |
|---|---|---|---|---|---|
| | | | | | |
| | | | | | |

## What the bots say (tests/run.sh balance, seeds 1-3, 2026-12-03)

- A perfect hand that builds nothing loses the Core 30-50 s into the night.
- A pillar with a glass skirt, two springs and two flames, never throwing, lasts 110-180 s: on seed 3 it held to dawn,
  on seed 2 it fell at 110 s (2.2 times the hand). A modest tower helps a lot but does not reliably win the night alone.
- With the swarm at its cap (40), climbers add 3.7-4.6 ms of physics a frame on the M1 debug build.

## Plan 3: behaviours (2026-12-04)

Plan 3 asks for three runs by hand; still the creator's to play. What to try, now that elements meet materials:

- Soak a timber raft and try to light it; light a dry one. Soak a slab and lay it on dry concrete: the wet runs in.
- Play a flame on a steel plate, then lay timber on it: hot steel lights it. Glue a fan behind a burning pad and point
  it at the swarm.
- Charge a steel floor (shock emitter on it) and watch climbers come out of the flood wet. Freeze them with a chiller:
  frozen water does not carry the charge.
- Freeze two wet slabs together under a chiller; warm them and they come apart. Freeze a raft carrying the Core to the
  tower: it should not move, and the Core still never leaves it.
- Charge a steel plate above a loose steel bar (a magnet), drag steel fast along concrete (sparks), drop a struck rubber
  block onto steel (static).
- A cannon fires a ball cut out of what is at its breech; a time bomb on a slab throws pieces of it; a spring on rubber
  throws far, on glass once.

What the bots say now (tests/run.sh balance, seeds 1-3):

- The hand alone still loses at 40-50 s. Bot B (glass, springs, flames) held 2 of 3 nights (lost seed 2 at 112 s).
- Bot C, bot B's tower plus a charged steel floor and a chiller high on the pillar, held all three with no climber
  biting the Core (bot B let 4 bite). A charge stun now deals 10, so a charged floor kills a wet climber in three.
- A night varies run to run: bot B on seed 1 fell at 115 s once and held the night twice.
- Climbers alone add 3.5-4.2 ms of physics a frame; with a burning, charged tower the scene runs 7-9 ms of physics.

What the sweep says is in docs/sweep-report.md.
