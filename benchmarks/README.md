# Benchmarks

## The final review's fixes (2026-12-17, later)

`results/city_2026-12-17T11-11-48.json`, **not the M1 target**: the same Linux laptop (i7-13620H, RTX 4070 Laptop,
Godot 4.8), seed 7, one run. The window manager gave a 1267x1375 window, not 1920x1080: compare with care.

| views | p50 ms | p99 ms | median render scale |
|---|---|---|---|
| bare | 1.4-2.3 | 4.0-10.4 | 0.70-0.95 |
| raft, zones, storm | 1.4-2.3 | 3.4-11.5 | 0.70 |
| and 60 climbers | 1.5-3.9 | 6.7-13.6 (ship flyby, sky orbit) | 0.70 |

| taken alone | physics p50 / p99 ms | frame p99 ms | chemistry tick p95 ms |
|---|---|---|---|
| 64 fragment bodies | 2.9 / 9.6 | 13.2 | 19.8 |
| 40 climbers up a 200 m wall, each anchored (new, 30 s) | 3.3 / 7.8 | 11.2 | 13.0 |

Worst p99 13.6 ms: met. The perch row is the cost of `Mutant`'s collision anchor: 40 climbers start in the water under
a player on a 200 m wall, each carrying a VoxelViewer (view 8 m, collision 6 m) while more than 35 m from the player;
they reach 197 m within the 30 s, and 6 still carry one at the end. A chewer's refused bite is now a C++ dry run
(`VoxelWorld.would_loosen`): p50 0.10 ms, max 0.13 ms over 216 m3 (was 3.5 / 5.5 ms in GDScript).

## The sprayer game (2026-12-17)

The load is now a night under a thunder and wind front, the largest sprayed raft (125 m3) and 32 hazard zones, then 60
climbers; the welded tower and stand-in crawlers below went with the old game. Three costs are taken alone, and each
result file names its machine. `results/city_2026-12-17T06-35-34.json`, **not the M1 target**: Linux, i7-13620H, RTX 4070
Laptop, Godot 4.8 editor binary, 1920x1080, seed 7, one run.

| views | p50 ms | p99 ms | median render scale |
|---|---|---|---|
| bare | 2.4-3.9 | 6.8-13.1 | 0.70-1.00 |
| raft, zones, storm | 2.3-3.5 | 6.0-14.1 | 0.70 |
| and 60 climbers | 2.4-4.3 | 9.6-15.2 (ship flyby) | 0.70 |

| taken alone (8 s each) | physics p50 / p99 ms | frame p99 ms | chemistry tick p95 ms |
|---|---|---|---|
| raft by day | 1.1 / 3.4 | 8.9 | 7.2 |
| raft in the storm | 1.5 / 2.1 | 8.7 | 8.9 |
| 64 fragment bodies (`Bodies.MAX_BODIES`) | 3.9 / 4.9 | 9.5 | 10.6 |

A chewer's refused bite over 216 m3 (the dry run): p50 3.5 ms, max 5.5 ms. One 192 ms hitch in the first view after the
60 climbers appear. The loaded views sit at the 0.70 floor with 2-4 ms median frames: spikes, not the average, hold
dynamic resolution down, so watch the scale on the M1.

## The city gate (plan 1, task 5)

```
godot --path . --script benchmarks/bench_city.gd            # everything, about 4.5 minutes
godot --path . --script benchmarks/bench_city.gd -- --load-only --only=flight --shadow=160   # one view, one change
```

Target: p99 ≤ 16.7 ms at 1080p with dynamic resolution, render scale ≥ 0.7. **Met.**

Mac mini, Apple M1, 8 GB, macOS 26.4, Godot 4.7.2 editor binary, seed 7, 2026-12-01. Three full runs, worst p99 of any view:

| | run 1 | run 2 | run 3 |
|---|---|---|---|
| before the cuts | 17.2 | 17.1 | 17.3 |
| after | **16.3** | **16.4** | **16.1** |

After, run 3 (p50 / p99 ms, median render scale): bare views 12.4–14.2 / 13.6–15.6 at 0.85–0.90, bare flight 12.8 / 14.7 at
0.70; under load 10.1–11.8 / 12.6–14.5 at 0.70–0.75, flight 13.5 / 16.1 at 0.70. Playable after 0.45 s, quiet after 1.6 s.

The only view near the limit is flight under load, where the whole city is on screen at the lowest scale.

### What was cut

- Sun shadows: 2 splits to 100 m (was 4 splits to 160 m). The one setting that moved flight.
- `DynamicResolution.target_fps` 64 (was 60), so it drops the scale before a frame is missed.
- Tried and put back: `far_levels` 2, view distance 96, no SSAO, no glow, fewer water reflection steps. None moved the p99 by more than 0.3 ms,
  partly because dynamic resolution steers every variant to the same frame time: compare the median scale too.

### Read these with care

- The window was 1920×1018: the window manager takes the rest.
- The editor binary loads the `template_debug` libraries (tk_build's are unoptimised); no export templates are installed here. An
  exported game should be somewhat faster on the main thread.
- GPU time reads 0 on this driver (Metal), so "GPU-bound" is inferred from camera-only and hidden-terrain runs.
- The load: 300 welded timber and steel parts and 60 stand-in crawlers. The fire spreads to all of it: 143–299 parts burn in
  the first two or three rows, well over the 30 asked for. In some runs it has burned out by the landmark row (0 burning),
  and it is out of chemistry range in the rooftop, walk and flight rows, which still have the parts and the crawlers.
- Crawlers here circle and cast 6 rays a tick. Real climbers cost more, and are measured again in plans 2 and 3.

## World scale 4× (2026-12-06)

Seed 7, same machine, `far_levels` 4, fog density 0.0003 (was 3 and 0.0012), orbit views 4× wider at the same camera
speed. Results `results/city_2026-12-06T09-53-41.json` against `results/city_2026-12-04T17-44-32.json`:

| | 12-04 worst p99 | 12-06 worst p99 |
|---|---|---|
| bare | 16.1 (sky orbit) | 15.8 (spire) |
| load | 18.7 (ship flyby) | 16.8 (island pan) |
| elements | 36.7 (island pan) | 16.8 (island pan) |

Every row is level with or better than 12-04. The gate misses by 0.1 ms on two loaded pan rows (16.8), at render
scale 0.70; bare views sit at 0.75–0.90.
