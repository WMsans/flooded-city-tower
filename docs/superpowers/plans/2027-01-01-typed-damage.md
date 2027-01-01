# Typed Damage Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every hit stays on the health bar as its own type; only falls are plain damage, and other types fade, faster with the right remedy.

**Architecture:** A small `Wounds` object on each `Player` holds one tally per type and fades them. `Player.health` becomes derived from it, so existing readers keep working. `Player` decides the recovery rate per type from wetness and three cached probes on `Exposure`.

**Tech Stack:** Godot 4.8, GDScript.

**Spec:** `docs/superpowers/specs/2027-01-01-typed-damage-design.md`

## Global Constraints

- `AGENTS.md`: no test runs before or between tasks, never the full suite. Tests are written and run once, in Task 4. This replaces the usual fail-first step.
- Damage amounts and weather Frost/Scorch rates do not change.
- Fade starts `3.0` s after the last hit of that type, at `1.0` HP/s. Remedy rates replace it: `5.0`, or `3.0` for burn near ice.
- Fall never fades. Nothing speeds up or heals flood except dawn.
- All tallies plus weather meters reaching 100 is death.
- Commit by path; leave the three untracked `tests/*.uid` files alone.

## Review Focus

1. Being hit by one type while another is fading: the other keeps fading.
2. Wet and near ice together: burn recovers at 5, not 8 and not 3.
3. Overkill, or any hit after death: health stays at 0, never negative, and nothing fades back.
4. Only flood damage left with Bloody Burn: nothing heals, and no heal is banked for later.
5. Mixed types that are each survivable but total 100: the player dies.

All five are pinned in Task 4.

---

### Task 1: Tallies, and a type on every hit

**Files:**
- Create: `game/player/wounds.gd`
- Modify: `game/player/player.gd`, `game/behaviours/blast.gd:63`, `game/behaviours/chem_body.gd:236`, `game/run/weather.gd:674,690`, `game/run/storm_debris.gd:233`, `game/world/toys/{blazing_brazier.gd:192,spark_box_toy.gd:103}`, `game/world/hazards/{lava_pool:110,thorn_vines:222,cryo_vent:141,steam_leak:132,electrified_grate:218,arc_pylon:157}_hazard.gd`

**Interfaces (produces):**
- `class_name Wounds extends RefCounted`
  - `enum { FALL, BURN, FROST, FLOOD, SHOCK, POISON, BRUISE, COUNT }`
  - `const FADE_DELAY := 3.0`, `const FADE := 1.0`
  - `func add(type: int, amount: float) -> void`: restarts that type's delay only
  - `func of(type: int) -> float`, `func total() -> float`, `func clear() -> void`
  - `func step(dt: float, rate_for: Callable) -> void`: `rate_for(type: int) -> float`
  - `func healable() -> float`: total without flood
  - `func heal(amount: float) -> void`
- `Player.wounds: Wounds`, `Player.hurt(amount: float, type: int) -> void`, `Player.health: float` (property)

- [ ] **Step 1: Write `Wounds`.** `step` calls `rate_for` only for non-fall types that are above zero and past their delay, so idle types cost no probes. `heal` takes from FALL first, then repeatedly from the largest other type except FLOOD, until the amount is spent.
- [ ] **Step 2: Derive `Player.health`.** Declare `var wounds := Wounds.new()` above it. Getter: `maxf(MAX_HEALTH - wounds.total(), 0.0)`. Setter: clear all tallies, then put `MAX_HEALTH - value` (when positive) on FALL. Delete `injury()`; Task 3 replaces its only reader, the HUD.
- [ ] **Step 3: Type `hurt`.** `type` has no default. Add `minf(amount, health)` to the tally; keep the signal, camera feel and death check as they are. `heal` guards on `wounds.healable() <= 0.0` and calls `wounds.heal`; `heal_full` calls `wounds.clear()`.
- [ ] **Step 4: Name the type at every call.**

| Type | Calls |
|---|---|
| `Wounds.FALL` | landing in `player.gd` |
| `Wounds.BURN` | burning in `_suffer`, blast, `_scald`, brazier, lava, steam leak |
| `Wounds.FROST` | cryo vent |
| `Wounds.FLOOD` | `NIGHT_WATER` in `player.gd` |
| `Wounds.SHOCK` | charged in `_suffer`, weather `BOLT` and `PULSE`, spark box, grate, pylon |
| `Wounds.POISON` | thorn vines |
| `Wounds.BRUISE` | storm debris |

- [ ] **Step 5: Check no call was missed.** Run `grep -rnE '\bhurt\(' game --include='*.gd'`. Expected: 20 lines, 17 of them calls, each passing a `Wounds.` type; the other 3 are the definitions of `Player.hurt` and `Fall.hurt` and the `Fall.hurt` call inside `fall.gd`.
- [ ] **Step 6: Commit** `feat(player): keep each damage type as its own tally`

### Task 2: Fading, remedies and the healing relic

**Files:**
- Modify: `game/player/player.gd`, `game/player/exposure.gd`, `game/relics/bloody_burn_relic.gd`

**Interfaces:**
- Consumes: `Wounds.step`, `Wounds.healable`, `Wounds.FADE`
- Produces: `Player.recovery_rate(type: int) -> float`; `Exposure.near_fire() -> bool`, `Exposure.near_cold() -> bool`, `Exposure.on_rubber() -> bool`

- [ ] **Step 1: Add the three probes to `Exposure`.** They wrap `_fire_near`, `_cold_near`, and `_footing(...)` material `== Mat.RUBBER`. Each caches its answer for `PROBE_CHECK` seconds of physics frames, returns false without a city, and is reset by `clear()`. Keep these caches separate from the weather's `_by_fire` and `_by_cold`.
- [ ] **Step 2: Add `Player.recovery_rate`** with `const REMEDY := 5.0` and `const ICE_REMEDY := 3.0`:
  - BURN: `REMEDY` if `chem.wet > 0.3`, else `ICE_REMEDY` if `near_cold()`, else `Wounds.FADE`
  - FROST: `REMEDY` if `near_fire()`; SHOCK: `REMEDY` if `on_rubber()`; otherwise `Wounds.FADE`
  - every other type: `Wounds.FADE`
- [ ] **Step 3: Step the tallies** with `wounds.step(dt, recovery_rate)` in `_physics_process`, right after the night-water block, so a dead or inactive player never fades. Do not emit `health_changed`.
- [ ] **Step 4: Point Bloody Burn at `p.wounds.healable() <= 0.0`** in place of its full-health check, so its clock resets when only flood remains. Update its header comment to the healing order.
- [ ] **Step 5: Commit** `feat(player): fade typed damage, faster with its remedy`

### Task 3: Health bar and screen edge

**Files:**
- Modify: `game/ui/system/ui_theme.gd`, `game/ui/hud.gd`

**Interfaces:**
- Consumes: `Player.wounds.of(type)`

- [ ] **Step 1: Theme colours and icons.** `SCORCH_TOP`/`SCORCH_BOT` become `#ff9a1f`. Add `BURN := ORANGE`, `FLOOD := #1f4fd8`, `SHOCK := #ffe03a`, `POISON := #9b4fd0`, `BRUISE := #7d7591`. Draw `&"scorch"` as a sun (disc and eight rays), leaving the flame to `&"fire"`. Add to `_ICON_KINDS` and draw `&"flood"` (two stacked waves), `&"poison"` (three bubbles) and `&"bruise"` (four-point impact star).
- [ ] **Step 2: Health bar segments**, right side, in this order after `alive`. Clamp each to the remaining room as today, and put every fraction in `_health_key`.

| id | amount | colour | icon |
|---|---|---|---|
| `injury` | FALL | `INJURY_A` | `injury` |
| `bruise` | BRUISE | `BRUISE` | `bruise` |
| `poison` | POISON | `POISON` | `poison` |
| `burn` | BURN | `BURN` | `fire` |
| `scorch` | `exposure.heat` | `SCORCH_TOP` | `scorch` |
| `frost` | FROST plus `exposure.cold` | `FROST_TOP` | `frost` |
| `flood` | FLOOD | `FLOOD` | `flood` |
| `shock` | SHOCK | `SHOCK` | `charge` |

- [ ] **Step 3: Screen edge**, each as a 0..1 fraction of `MAX_HEALTH`:
  - `hurt`: FALL + POISON + BRUISE
  - `fire`: larger of `chem.burning` and BURN
  - `cold`: larger of its current value and FROST
  - `night_water`: 0.75 in harmful water as now; otherwise ease towards FLOOD instead of 0
  - `shock`: larger of `chem.charged` and SHOCK capped at `0.2`, because this tint flickers fast and shock can take a minute to fade
- [ ] **Step 4: Commit** `feat(ui): show each damage type on the health bar`

### Task 4: Docs and verification

**Files:**
- Create: `tests/verify_typed_damage.gd`
- Modify: `tests/verify_hazards_and_chemistry.gd`, `docs/design-docs/balancing-and-pacing.md:65-67`, `docs/design-docs/relics.md:61`, `docs/design-docs/world-readability.md:18`

- [ ] **Step 1: Update the design docs** to the spec's type table, the fade rule, Bloody Burn's order and the new bar sections.
- [ ] **Step 2: Write `tests/verify_typed_damage.gd`** on the scaffold of `verify_hazards_and_chemistry.gd` (flat room, `_check`, `_spawn_player`, `_finish`). Tally checks call `step` directly with a fixed rate, so nothing waits in real time:

```gdscript
var plain := func(_t: int) -> float: return Wounds.FADE
var w := Wounds.new()
w.add(Wounds.BURN, 20.0)
w.add(Wounds.FALL, 10.0)
w.step(2.9, plain)
_check(is_equal_approx(w.of(Wounds.BURN), 20.0), "no fade before 3 s")
w.step(0.2, plain)
w.add(Wounds.SHOCK, 5.0) # Review Focus 1
var before := w.of(Wounds.BURN)
w.step(1.0, plain)
_check(is_equal_approx(w.of(Wounds.BURN), before - 1.0), "burn keeps fading through a shock")
_check(is_equal_approx(w.of(Wounds.SHOCK), 5.0), "shock waits its own 3 s")
w.step(100.0, plain)
_check(is_equal_approx(w.of(Wounds.FALL), 10.0) and is_zero_approx(w.of(Wounds.BURN)), "falls never fade")
```

  On a spawned player, one named check each:
  - `recovery_rate`: every type gives `1.0` on plain ground; BURN gives `5.0` with `chem.wet = 1.0`, `3.0` beside a `CryoTankToy`, and `5.0` with both (Focus 2).
  - Beside a lit `BlazingBrazier`, outside its contact radius: FROST `5.0`, FLOOD `1.0`. On rubber, set up as in `_test_arc_pylon`: SHOCK `5.0`, FLOOD `1.0`. Clear the `Exposure` cache with `clear()` between cases.
  - `hurt(60, BURN)` then `hurt(60, SHOCK)`: health is `0.0`, state is `DEAD`, and 10 more frames plus `hurt(5, FALL)` leave health at `0.0` (Focus 3).
  - `hurt(40)` each of BURN, FROST and POISON kills (Focus 5).
  - `hurt(10, FALL)`, `hurt(20, BURN)`, `hurt(30, FLOOD)`, then `heal(15)`: FALL `0`, BURN `15`, FLOOD `30`. A further `heal(50)`: BURN `0`, FLOOD `30`.
  - Flood only: 61 s of Bloody Burn `on_tick` leaves FLOOD unchanged and `_clock == 0.0` (Focus 4).
  - `heal_full()` empties every tally; `chem.burning = 1.0` for 5 frames fills BURN and not FALL; `chem.charged = 1.0` fills SHOCK and not FALL.
- [ ] **Step 3: Extend the hazard test.** Beside the existing contact checks, assert the type is above zero and FALL is zero: thorns POISON, lava BURN, pylon SHOCK, cryo FROST, brazier BURN. Change the plugged-vent check from equal health to `p.health >= hp_after_plug - 0.001`, since frost may now fade.
- [ ] **Step 4: Register the new scripts, then run the two focused tests.**

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/verify_typed_damage.gd
godot --headless --path . --script res://tests/verify_hazards_and_chemistry.gd
```

  Expected: `ALL CHECKS PASSED` from both, with no `SCRIPT ERROR` or `Parse Error` lines.
- [ ] **Step 5: Look at the bar.** Run the game, fill several types with temporary `hurt` calls, and screenshot it. Burn, scorch and shock must be easy to tell apart. Remove the temporary calls.
- [ ] **Step 6: Commit** the tests, docs and the two new `.uid` files: `test: verify typed damage`
