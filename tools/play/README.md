# Playtest harness

An agent (or you) runs the game through the real player, in the real city, and reads back what happened.

```
tools/play/play.sh smoke               # a starter in tools/play/scripts/
tools/play/play.sh path/to/mine.gd     # any script inside the project
tools/play/play.sh smoke --seed 3      # another city (default 7)
```

Each run prints `PLAY DONE <ok> ok <n> failed` (or `PLAY ABORTED …` when a script error killed the play: exit 1, and
the report says where) and the path of its `report.md`, in
`tools/play/out/<script>/<time>-<pid>/` (gitignored), next to its PNGs and `godot.log`. The report has the timeline
(every verb, its result, shots with the state of every nearby body), the anomalies the watchdog flagged, the
expectations, and the engine errors counted.

The window opens in the background (niri rule `app-id="FCTPlayground"`, `open-focused false`) and never reads or
captures the mouse or keyboard. Run **at most three at once**: more fail to get a Vulkan swapchain. A run is killed
after `LIMIT` seconds (600).

## Writing a play

`extends PlayLib`, override `_play()`. Starters: `smoke`, `selfcheck`.

| verb | what it does |
|---|---|
| `await spawn(name, at, yaw_deg)` | setup only: a timber `&"slab"` (2×0.5×2), `&"plank"` (3×0.5×0.5), or `&"block"` (1 m) torn from voxels |
| `ground` | the middle of the foundation's top (16×16 m, water all round) |
| `await look_at(p)`, `await look_at_part(part)` | turns the head at 6 rad/s, like a mouse |
| `await walk_to(p, near, timeout)` | walks by intent; stops at the water's edge |
| `await jump()` | |
| `await key(action, s)` | holds an input action through `Input` |
| `await wait(s)`, `await step(n)`, `await until(s, cond)` | game time: 60 physics frames a second |
| `await shot(label)` | PNG + state into the report |
| `note(text)`, `expect(ok, what)` | what you expected, and a check (never stops the play) |
| `state()` / `state_text()` | bodies near the player |

`city`, `player`, `bodies`, `main` are there for anything the verbs do not cover; reach past the verbs only to
look, not to act, or the play stops testing what a player gets.

## The watchdog (`watchdog.gd`)

Flags once per body and kind, with a shot: `nan`, `speed` (> 60 m/s), `spin` (> 40 rad/s), `fell` (y < −50),
`jitter` (6 velocity reversals in 0.5 s). The thresholds are constants at the top of the file.
`tests/run.sh play_watchdog` checks it; `tests/play_harness.sh` checks the runner and the verbs' freed-body guards.
