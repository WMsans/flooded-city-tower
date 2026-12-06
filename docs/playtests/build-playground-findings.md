# Build playground findings (2026-12-06)

Found by playing the build system through the real player with `tools/play/` (see its README), 13 plays, seed 7.
Each finding names the play and its report (under `tools/play/out/`, gitignored: rerun the play to get a fresh one),
what happened, what TotK does (`docs/totk-ultrahand-reference.md`), and the cause where it was traced. Sorted by
severity. **Kind**: bug / unintuitive / visual / TotK gap.

## High

### F1. Grabbing a wheel turns it to NaN; no car can be built — bug
- **Play**: `car` (4 of 4 wheels, every run): `nan Wheel…: transform is not finite` the frame it is grabbed, then
  ~2,900 `!v.is_finite()` engine errors; the carry drops it, the glue is refused. Report `car/20261206-113559-52634`.
- **Cause (traced)**: `UltraHand._hold()` sets the held body's `gravity_scale` to 0 (`addons/tk_build/hand/ultra_hand.gd`,
  `_hold`). `Wheel._roll` takes `g = default_gravity * island.gravity_scale` = 0 (`addons/tk_build/devices/wheel.gd:45`)
  and divides by it: `load_kg = spring / g` (`wheel.gd:72`) = inf. The inf force makes the transform NaN. It fires
  whenever a held wheel's ray touches ground, so on every grab from the ground.
- **TotK**: a held wheel is just carried.

### F2. Placing a device switches it on — bug / TotK gap
- **Plays**: `selfcheck` (fan on before any switch), `fan_raft`, `bomb_cannon` (cannon "already on" after its glue),
  `probe_ride_stick`, `probe_switch_cause/20261206-114554-55003`: four 45° turns in the air leave a fan off, and
  **carrying it to the slab** switches it on, before the glue.
- **Cause (traced)**: every device has `hit_toggle = 200` N·s (`game/devices/device_table.gd:6`, set in `build`);
  `TkDevice._on_part_contact` flips `active` on any contact with a body at that impulse
  (`addons/tk_build/devices/device.gd:125-134`), the hand's own held build included. The hand drives a held build at
  up to `max_speed` 20 m/s (`ultra_hand.gd`, `_physics_process`: velocity = offset / dt), so a 300 kg device
  arriving at a part is a 200 N·s "hit". Pressed in slowly it stays off (`probe_bump_switch`).
- **TotK**: a device is switched by a strike (a weapon), never by being placed; the tutorial raft is "glue the fan,
  then turn it on" ([GameRant](https://gamerant.com/zelda-tears-of-the-kingdom-how-use-zonai-devices-activate-what-to-do-totk-tloz/)).
- **Knock-on**: a player cannot tell which devices are on (see V1); a build comes alive while being built; a fan
  glued to a raft starts it off by itself.

### F3. Standing at a steering stick traps the player and steers nothing — bug
- **Play**: `probe_ride_stick/20261206-114500-54312`: on a slab + stick + fan, player state SEATED (4),
  `piloted` false, `read_input` false; pushing forward moves nothing; walking off moves 0 m (stuck until jump).
- **Cause (traced)**: the game's stick Borrow calls `SteeringStick._ridden()` every physics frame
  (`game/behaviours/borrow/steering_stick.gd:13`); `_ridden()` marks the rider `tk_seated`
  (`addons/tk_build/devices/steering_stick.gd:100`), so `Player` goes SEATED and drops the move keys
  (`game/player/player.gd:216-218`). But nothing in the game sets `read_input`, so `tk_tick` never sets `piloted`
  or `drive`/`steer` (`steering_stick.gd:34-37`): the keys go nowhere.
- **TotK**: stand at the stick and the left stick steers; it switches the build's devices on
  ([Zelda Wiki](https://zeldawiki.wiki/wiki/Steering_Stick)).

### F6. Gluing a device beside a part that lies on the ground pins it to the world instead — bug / TotK gap
- **Plays**: `selfcheck` (a fan carried beside a slab on the foundation: preview `World`, 2 of 2 runs once the Core
  was out of the way; before that it picked the Core); `hover_flyer` (the first hover plate, carried beside the slab, glued to `World`: the plate was
  anchored, the hand let go, the flyer could not be finished); `shake_apart` earlier run (first block glued to
  `World`). Not every time: `probe_glue_beside` (a block brought beside a block, both 1 m cubes) picks the block.
- **Cause (suspected)**: `BondServer::find_bond` only falls back to anchors when no part probe succeeds
  (`native/src/bond_server.cpp:946-948`); the part probe (a test motion toward it) likely fails when the held part also
  touches the ground, as a heavy plate does. Not confirmed.
- **TotK**: there is no glue to bare terrain; only stakes fix a build to the ground.
- The preview does say "Anchor" instead of "Glue" (`interaction.gd:641`), but with no goo or target glow (V1) the
  player cannot see what it would pin.

### V1. No build feedback on screen: no held glow, target glow, glue preview or joint blobs — visual / TotK gap
- **Plays**: every `preview-*` shot, e.g. `probe_ride_stick/…/001-preview-stick.png`: the held stick looks like any
  object, the slab it will glue to is unmarked, nothing joins them; only the "E Glue" prompt says a glue is there.
  `fan_raft/…/003-preview-fan on raft.png`: the prompt shows, and neither the fan nor the raft is on screen.
- **Cause (traced)**: tk_build's `UltraHandFx` (held overlay, target overlay, glue goo, joint blobs; README
  "Visual feedback") is not added anywhere in `game/` (`grep -rn UltraHandFx game` is empty). The game's only
  highlight is `Interaction`'s SELECTED overlay on the aimed part, cleared while holding (`interaction.gd:583-611`).
- **TotK**: grabbable things glow green, the held one faintly green, the target yellow/orange, and green glue strings
  join them before A ([SI](https://videogames.si.com/guides/zelda-tears-of-the-kingdom-ultrahand), [Nintendo](https://www.nintendo.com/jp/zelda/totk/guide/en/index.html)).
- Also: nothing shows whether a device is on, except the device's own look.

## Medium

### F4. A 45° turn happens in one physics frame — TotK gap / feel
- **Plays**: every rotate, watchdog `spin` 41–47 rad/s on the held build (`selfcheck`, `probe_switch_cause`).
- **Cause**: `rotate_held` changes `hold_rel` at once (`ultra_hand.gd`, `rotate_held`); the hand then spins the body
  through 45° in one step (angular velocity = angle / dt). A big build swings through whatever is near it at that speed.
- **TotK**: 45° per D-pad press, animated (the table has rotation speeds; exact timing not traced).

### F5. The held build moves at up to 20 m/s, so turning the camera fast swings it hard — TotK gap / feel
- **Plays**: before the harness turned the head at 6 rad/s, every look that snapped swung the held build at
  100–160 rad/s and released builds flew 20 m (`fan_raft` earlier runs: the raft at x 31, 6.3 m/s). With realistic
  turning a release leaves at 0.7 m/s (`probe_release_fling`). A fast mouse flick still does what the snap did.
- **Cause**: `UltraHand._physics_process` sets velocity = offset / dt (capped 20 m/s), no speed limit on the hold point.
- **TotK**: the hold point moves at `UltraHandMoveSpeedFrontBack` 7.2, `…Vertical` 7.2, `…Horizontal` 1.2
  (RE: float table `0x7102D0A1D0`); push/pull is a held button that moves the build steadily, not 0.5 m jumps per wheel
  notch (`Interaction.PUSH_PULL_STEP`).

### F7. Builds on the water are out of sight from the shore — unintuitive
- **Play**: `fan_raft/…/003-preview-fan on raft.png`: standing at the foundation's edge, gluing a fan to the raft,
  the raft (water level 0, foundation top 2 m) is not on screen. The state dump now logs the camera pitch so this can be
  told apart from the harness's head pitch (rerun `fan_raft`).

## Low

### F8. The fan raft is slow — feel
- **Play**: `fan_raft`: 2.7 m in 6 s once switched on (and the run before it, the raft drifted 0.4–0.7 m).
- **TotK**: the tutorial raft crosses a lake under one fan; no speed was traced.

### F9. A spring throws a 1 m timber block 24 m up — feel
- **Play**: `spring_launcher/20261206-113559-52638`. `launch` 1200 N·s (`device_table.gd`, `spring`) is applied as a
  flat impulse whatever the mass: light pieces fly.

### F10. Welded parts' nodes sit 0.1–0.2 m from where their build holds them, at rest — bug? (unconfirmed)
- **Plays**: `snap_planks`, `bomb_cannon`: watchdog `drift`, both parts of a fresh weld by the same 0.12 m, the build at
  rest. `BondServer::sync` moves part nodes only when the assembly's transform changed (`bond_server.cpp:972`).
  Not yet seen in a screenshot: could be a mesh hovering above its collision, or the watchdog reading a stale node.

### F11. A thrown time bomb did not move a block pile — unclear
- **Play**: `bomb_cannon/20261206-113642-53243`: thrown at a 3-block pile 4 m away, 0 of 3 blocks moved; the cannon
  before it also missed. The throw's aim or the bomb's fuse and radius were not traced.

## Not findings (the harness, fixed)

- A camera that snaps in one frame swings the held build (now turns at 6 rad/s); releasing before the build settles
  flings it (`carry_to` waits); the Core in the middle of the foundation takes glue (moved to a corner); 7 runs at once
  fail Vulkan (max 3).

## Status after the fix passes

Every item below was fixed at its cause and rechecked by rerunning its play and `tests/run.sh hand interaction devices play_watchdog`.

| Finding | Fix |
|---|---|
| **F1** wheel NaN | `Wheel._roll` returns while the hand carries it (or gravity is 0): `load = spring / g` was inf (`wheel.gd`) |
| **F2** placing a device switched it on | a blow no longer counts when either body is held by the hand, **or the other body is a rider** (the player): `TkDevice._on_part_contact` (`device.gd`). Found later: **walking onto a car bumped its steering stick off**, so a hand-built car never drove. `car_drive` now drives 12 m and steers |
| **F3** stick steered nothing | the game's stick is built with `read_input = true` (`device_table.gd`). Getting off is by jumping, as in TotK (`probe_ride_stick` checks that) |
| **F4** 45° turn in one frame | the turn is eased in at `turn_rate` 9 rad/s; `bond()` snaps to the finished turn first, so a glue pressed mid-turn does not weld a half-turned build (`ultra_hand.gd`) |
| **F5** held build swings hard | a held build moves at most `carry_speed` 8 m/s (TotK 7.2) and, for heavy ones, at most `max_momentum` 12000 kg·m/s / mass (never under 3 m/s); spin capped at `max_spin` 8 rad/s. The Core keeps `max_speed`, it has to keep up with a walking player. The "stuck" release now also needs the build to be nearly still: a build still catching up is not stuck |
| **F6** glue went to the world | **not a game bug**: with a part in reach the preview always picked it (`probe_glue_device`). Two causes in the plays: the carried build **rammed the target off the foundation** (a held build drove at 20 m/s into a loose block, 30–40 m away, so the ground was all that was left), fixed by F5; and a device carried more than 3 m from the slab has only the ground in reach |
| **F8** raft slow | the fan was thrust-sideways: the play turned it by world axes, but turns are relative to the camera. `PlayLib.face` turns it until it points where wanted; the raft then crosses 17 m in 6 s |
| **F9** spring threw a block 24 m | the launch impulse is capped at `max_launch_speed` 14 m/s × mass (`spring.gd`); a block now rises 7 m |
| **F10** drift | not a bug: the node trails the body for the one frame a glue snaps the build 0.2 m. The watchdog now flags only a gap that lasts 6 frames |
| **F11** time bomb never exploded | a thrown, lit bomb was switched **off** by landing (a 200 N·s blow toggles). `TkDevice.hit_only_on` (set for `TimeBomb`): a blow can only switch it on. It now explodes 3 s after the fuse and moves the pile |
| **V1** no feedback | `GameHand` adds an `UltraHandFx`. The glow was blown out (additive HDR over a pale block hid its shape): the green held glow and the yellow target glow are retuned (`ultra_hand_glow.tres`, `ultra_hand_target.tres`), see `probe_glow` |
| engine errors | `buoyancy.gd:79` null direct state guarded; `UltraHandFx._restore_all` no longer assigns a freed mesh to a typed variable (a script error whenever a held part was freed) |

Also: a held build now squares up to a part within `adjust_axis_angle` 25° in the game (`game_hand.gd`; TotK's is 10°), because a held build turns with the camera and a hand-placed wheel is easily 20° off.

Added: **auto-rotate on glue** (`UltraHand.auto_rotate`, on in `GameHand`). A held build turns with the camera's yaw, so the yaw is hard to place by hand. Pressing glue now lays the nearest face flat and squares the build to the target part by the nearest quarter turn, whatever the angle (TotK does it only within 10°/20°); a turn that would lose the contact is skipped, as before. Checked by `tests/test_glue.gd` (a block held 27° off ends up exactly square) and by the hand-built `car`, which now passes. Only the rotation at the moment of the glue is automatic: the held build still shows its own pose until then.

Still open:
- `hover_flyer` is fixed; `bomb_cannon` and `probe_ride_stick` pass. `fan_raft` passes (the raft curves: an off-centre fan yaws it).
