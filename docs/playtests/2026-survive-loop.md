# Survive loop playtests (phase 1: a new run)

Phase 1 of the survive loop redesign (`docs/superpowers/specs/2026-12-07-survive-loop-redesign-design.md`): no Core,
five nights to a rescue, the flood up 16/20/24/28/32 m, a start on floating wreckage, climbers that hunt the player
from the nearest water, the shove and the sprayer as weapons, no throwing. Claude cannot play; the runs are the
creator's to fill in. What the bots say is at the bottom.

## What to try by hand

- Start on the wreck and choose: paddle for the ruin you can see, or stay on the water.
- Go down by day (you wake 30 s later on the nearest dry footing) and by night (the night is skipped; the flood comes
  up its whole rise at once). A second down ends the run.
- Shove (V) climbers off a ruin: over rock and over water. The fall onto something hard kills; deep water does not.
- Spray rubble at a climber (a push, no hurt), then concrete and steel (it hurts, then it kills).
- Glue a raft together, leave it on a ruin, swim 300 m away and come back: it should still be there.
- Stand on a raft at night: they come up beneath you. Stand on a ruin: they come out of the water nearest you.

## Runs

| Date | Seed | Night reached | What was dull | What was unfair | Notes |
|---|---|---|---|---|---|
| | | | | | |
| | | | | | |

## What the bots say (LIMIT=4000 tests/run.sh balance, night 2: 70 climbers in 150 s, flood held still)

| Seed | Bot A: on the pad, doing nothing | Bot B: 20 m pillar, 6 m glass skirt, shoving | Physics added by 30-40 climbers (bot B) |
|---|---|---|---|
| 1 | down at 13 s (8 spawned) | down at 96 s (40 spawned) | 4.1 ms (1.3 by day, 5.4 with them) |
| 2 | down at 11 s (4 spawned) | down at 100 s (40 spawned) | 3.4 ms |
| 3 | down at 23 s (15 spawned) | down at 93 s (40 spawned) | 2.9 ms |

Bot B lasts 4-9 times as long as bot A but does not see the dawn of night 2: a tall pillar and a shove buy time, not
the night. Whether a player who also sprays, builds higher or keeps moving should see it is the hand playtest's
question. Bot A never sees 30 alive at once; its first swell is enough. The physics stays under the 4.5 ms budget.
