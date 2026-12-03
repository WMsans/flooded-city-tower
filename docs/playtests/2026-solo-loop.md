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
