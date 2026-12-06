# Benchmarks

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
