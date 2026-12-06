# Build playground

An agent (or you) plays the build system through the real player, in the real city, and reads back what happened.

```
tools/play/play.sh fan_raft            # a starter in tools/play/scripts/
tools/play/play.sh path/to/mine.gd     # any script inside the project
tools/play/play.sh car --seed 3        # another city (default 7)
```

Each run prints `PLAY DONE <ok> ok <n> failed` (or `PLAY ABORTED …` when a script error killed the play: exit 1, and
the report says where) and the path of its `report.md`, in
`tools/play/out/<script>/<time>-<pid>/` (gitignored), next to its PNGs and `godot.log`. The report has the timeline
(every verb, its result, shots with the state of every nearby build, the hand and the HUD prompts), the anomalies the
watchdog flagged, the expectations, and the engine errors counted.

The window opens in the background (niri rule `app-id="FCTPlayground"`, `open-focused false`) and never reads or
captures the mouse or keyboard. Run **at most three at once**: more fail to get a Vulkan swapchain. A run is killed
after `LIMIT` seconds (600).

## Writing a play

`extends PlayLib`, override `_play()`. Starters to copy: `fan_raft`, `car`, `snap_planks`, `hover_flyer`,
`spring_launcher`, `bomb_cannon`, `shake_apart`; `selfcheck` checks the verbs themselves.

| verb | what it does (the path the keyboard takes) |
|---|---|
| `await spawn(name, at, yaw_deg)` | setup only: a `DeviceTable` device, `&"bucket"`, or a timber `&"slab"` (2×0.5×2), `&"plank"` (3×0.5×0.5), `&"block"` (1 m). Keep pieces 0.3 m clear of the ground: they are torn out of voxels built there |
| `ground` | the middle of the foundation's top (16×16 m, water all round; the Core is moved to a corner) |
| `await look_at(p)`, `await look_at_part(part)` | turns the head at 6 rad/s, like a mouse (a held build swings with it) |
| `await walk_to(p, near, timeout)` | walks by intent; stops at the water's edge |
| `await jump()` | |
| `await grab(part)` | look at it, LMB. True when holding it |
| `await rotate(&"left"/&"right"/&"forward"/&"back", steps)` | R held + a move key: 45° a step |
| `await pull(notches)` | the wheel: + away, − closer (0.5 m a notch) |
| `await carry_to(p)` | aim at `p` and scroll until the held build is there and settled |
| `await glue()` | E while holding: glues to what the preview shows |
| `await unglue()` | F while holding: shake it off |
| `await drop()`, `await throw()` | LMB / RMB while holding |
| `await attach(part, at, turns, label)` | grab, rotate, carry, shot, glue, drop |
| `await switch(part)`, `await turn_on(part)` | E with empty hands at a device (walks into reach); `turn_on` only if it is off |
| `await key(action, s)` | holds an input action, for what reads `Input` (a ridden steering stick) |
| `await press/down/up/hold(action)` | any action through `Interaction.handle_action` |
| `await wait(s)`, `await step(n)`, `await until(s, cond)` | game time: 60 physics frames a second |
| `await shot(label)` | PNG + state into the report |
| `note(text)`, `expect(ok, what)` | what you expected, and a check (never stops the play) |
| `state()` / `state_text()` | builds near the player, the hand (held part, glue preview, last_why), the HUD prompts |

`city`, `player`, `hand`, `bonds`, `main` are there for anything the verbs do not cover; reach past the verbs only to
look, not to act, or the play stops testing what a player gets.

## The watchdog (`watchdog.gd`)

Flags once per part and kind, with a shot: `nan`, `speed` (> 60 m/s), `spin` (> 40 rad/s), `fell` (y < −50),
`drift` (a welded part's node > 5 cm from where its build holds it, at rest), `jitter` (6 velocity reversals in 0.5 s),
`dropped` (the hold ended without the play asking), `refused` (GameHand let go or refused, with why),
`glue_mismatch` (welded to another body than the preview showed), `idle_device` (a fan, rocket, wheel or balloon on
for 3 s without its build moving). The thresholds are constants at the top of the file.
`tests/run.sh play_watchdog` checks it; `tests/play_harness.sh` checks the runner and the verbs' freed-part guards.
