# One Tank and Relics Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the Siphon-Sprayer's three chambers, vent, infusion, nozzles and pressure tiers with one mixed tank and a stack of code-defined relics found around the map, and remove the playtest bot.

**Architecture:** `Tank` (a bag of `{material: {amount, state}}` with one shared capacity) and `RelicSet` (per-player list of `Relic` script instances, folded into stats on use, dispatching event hooks) are built and tested on their own first, then the sprayer is cut over to them in one task (everything that names chambers, nozzles or pressure changes together, because nothing is kept alive twice). Relic pickups replace the chamber/pressure/nozzle pickups before the cut-over so every task ends with a green suite.

**Tech Stack:** Godot 4.8, GDScript, headless tests (`tests/run.sh <name>` runs `tests/test_<name>.gd`; a test passes when it prints `0 failed`). `addons/dk_voxel` is not changed.

**Spec:** `docs/superpowers/specs/2026-12-17-tank-and-relics-design.md` (read it first; the GDD is `docs/design-docs/flooded_city_tower_gdd.md`). Work on a new branch `tank-relics` off `survive-loop`.

## Global Constraints

- Relics are **GDScript classes**, one file each (`game/relics/<name>_relic.gd`, `class_name <Name>Relic extends Relic`), listed in an explicit `const` preload array, never a directory scan and never a data table.
- Base values, no relics: `tank_capacity` 300 units; unit = 0.52 m3 (`UNIT_VOLUME`), radius 0.5; `dig_radius` 1.0 m; `dig_rate` 6 pulses/s; `carve_hardness` 1; `reach` 4.0 m; Stream shot: radius 0.5, speed 26, gravity 14, cost 1, cooldown 0.08, recoil 0.6, delivery `shot`.
- A shot never misfires for lack of units: it fires at full size and takes what is left; only an empty tank cannot fire. No `min_units`.
- A siphon digs its whole ball even when the tank has no room; units that do not fit are lost (`lost`). Sea water per pulse = the units of one dig ball (`floori(4/3 * PI * r^3 / 0.52)`, 8 at base).
- Hook payload keys are API (fixed): `on_impact(shot, hit)` with `hit = {kind: &"terrain"|&"fragment"|&"body"|&"mutant"|&"water", position, normal, collider, material, units}`; `on_siphon(pulse)` with `pulse = {source: &"terrain"|&"fragment"|&"shard"|&"water", point, removed: {material: m3}, gained: {material: units}, lost: int}`; `on_close_blast(targets: Array)`; `on_kill(mutant)` fires when any mutant dies within 40 m of the player.
- Delivery relics compose by mutating the `Shot` in pickup order; the last `delivery` set wins.
- Hardness 5 is reachable only through relics: the dealer guarantees at least four `intake` relics per seed.
- No singletons for "the player": tank and relic set belong to the `Player`'s `SiphonSprayer`.
- Godot's exit code is 0 on a script error: a test passes only on `0 failed` with no `SCRIPT ERROR`/`Parse Error` (what `tests/run.sh` checks).
- Do not edit old history docs; do not touch `addons/dk_voxel`.

## Review Focus

Failure modes the spec implies that no feature task would exercise unprompted; each is pinned in the task named.

1. Spraying, close-blasting and venting-by-spraying with an **empty tank** do nothing and raise no error (Task 5).
2. A dig with a **full tank** still carves the ball and reports `lost` (Tasks 1, 5).
3. A **stack of 40 `Deep Tank`** keeps `tank_capacity` an exact integer, the HUD number formats it, and `dig_radius` stays capped at 30 m (Tasks 2, 3, 5, 6).
4. The **same relic taken twice** is one instance with `stacks` 2, and F5 restart leaves no relics (Tasks 2, 4).
5. **Two delivery relics** held together (Wide Coat then Mortar) fire the last one's delivery without error (Tasks 3, 5).

---

### Task 0: Branch and remove the bot

**Files:** Delete `tests/test_balance.gd` (and its `.uid`); Modify `tests/run.sh`, `docs/playtests/2026-siphon-sprayer.md`.

- [ ] **Step 1:** `git switch -c tank-relics`.
- [ ] **Step 2:** Delete `tests/test_balance.gd` and `tests/test_balance.gd.uid`; in `tests/run.sh` change `SLOW="balance sweep"` to `SLOW="sweep"`; in `docs/playtests/2026-siphon-sprayer.md` delete the "What the bots say" section, the sentence in the intro that points to it ("What the bots and the benchmark say is at the bottom" becomes "What the benchmark says is at the bottom"), and the "Bots" mentions in "Known gaps".
- [ ] **Step 3:** Run `grep -rn "test_balance\|balance" tests tools game docs/playtests --include=* | grep -v "\.worktrees"`. Expected: no hit that refers to the bot (a hit in `test_swarm.gd` about "balance" the word is fine; check it).
- [ ] **Step 4:** Run `tests/run.sh swarm`. Expected `0 failed`.
- [ ] **Step 5:** Commit `git add -A tests docs/playtests && git commit -m "remove the balance bot"`.

---

### Task 1: `Tank`

**Files:** Create `game/player/tank.gd`, `tests/test_tank.gd`.

**Interfaces — Produces** (`class_name Tank extends RefCounted`):
```gdscript
const BASE_CAPACITY := 300
const DECAY_HALF_LIFE := 90.0
const FIELDS: Array[StringName]   # same six as Chamber.FIELDS
var capacity := BASE_CAPACITY      # the sprayer sets it from the tank_capacity stat
var held := {}                     # {material:int -> {"amount": int, "state": Dictionary}}
var carry := {}                    # {material:int -> float} a fraction of a unit carried between digs
func total() -> int
func empty() -> bool
func room() -> int                 # capacity - total, never below 0
func amount_of(m: int) -> int
func state_of(m: int) -> Dictionary
func dominant() -> int             # material with the most units, -1 when empty
func fill(m: int, s: Dictionary, n: int) -> int            # units taken (limited by room); blends state weighted by amounts
func store(m: int, s: Dictionary, volume: float) -> Dictionary  # {"gained": int, "lost": int}: volume/0.52 plus carry, whole units; what does not fit is lost
func take(m: int, n: int) -> int
func take_any(n: int, first: int, rng: RandomNumberGenerator) -> int  # n units, from `first` first, then others by weight; fewer when it runs out
func draw(rng: RandomNumberGenerator) -> Dictionary        # {} when empty; else {"material","state"} and one unit taken, material picked by weight
func decay(dt: float, ambient: Dictionary) -> void         # per material, half-life DECAY_HALF_LIFE, as Chamber.decay does
```

- [ ] **Step 1: Write the failing test** `tests/test_tank.gd` (`# tests/run.sh tank`, `extends TestLib`), assertions:
  - new tank: `empty()`, `total() == 0`, `capacity == 300`, `draw(rng) == {}`.
  - `fill(Mat.FOAM, {"temperature": 100.0}, 10) == 10`, `fill(Mat.CONCRETE, {}, 5) == 5`, `total() == 15`, `amount_of(Mat.FOAM) == 10` (a mix, not a stack).
  - `fill(Mat.FOAM, {"temperature": 20.0}, 10)` then `state_of(Mat.FOAM).temperature` is 60.0 (weighted by amounts).
  - `capacity = 20`: `fill(Mat.TIMBER, {}, 100)` returns the room left and `total() == 20`, `room() == 0`.
  - weighted draw: capacity 10000, foam 3000, concrete 1000, a seeded `RandomNumberGenerator` (seed 1), 2000 draws: `total() == 2000`, foam drawn share between 0.70 and 0.80.
  - `take_any(4, Mat.FOAM, rng)` on `{FOAM 2, CONCRETE 5}` returns 4, leaving FOAM 0 and CONCRETE 3; `take_any(10, Mat.FOAM, rng)` then returns 3 and `empty()`.
  - `store(Mat.FOAM, {}, 0.3)` gives `gained == 0`; a second `store(.., 0.3)` gives `gained == 1` (carry); with `capacity = 10`, `store(Mat.FOAM, {}, 10.4)` (20 units) gives `gained + lost == 20` and `total() <= 10` and `lost > 0`.
  - `decay(Tank.DECAY_HALF_LIFE, {"temperature": 20.0})` on a 100 C stack gives 60.0.
  - `dominant()` returns the larger material, `-1` when empty.
- [ ] **Step 2:** Run `tests/run.sh tank`. Expected: FAIL (`Tank` not defined).
- [ ] **Step 3:** Implement `Tank` in `game/player/tank.gd`, lifting `Chamber.fill`'s blending and `decay`/`_default_field` from `game/player/chamber.gd` (`Chamber` itself stays until Task 5). A material that reaches 0 leaves `held` and `carry`.
- [ ] **Step 4:** Run `tests/run.sh tank`. Expected: `0 failed`.
- [ ] **Step 5:** Commit `git add game/player/tank.gd tests/test_tank.gd && git commit -m "add Tank: one shared tank holding a mix of materials"`.

---

### Task 2: The relic framework

**Files:** Create `game/relics/stats.gd`, `game/relics/relic.gd`, `game/relics/relics.gd`, `game/player/shot.gd`, `game/player/relic_set.gd`, `tests/test_relics.gd`; Modify `game/player/siphon_sprayer.gd` (add only `relics` and `stat`).

**Interfaces — Produces:**
```gdscript
# stats.gd — class_name Stats: const TANK_CAPACITY := &"tank_capacity", DIG_RADIUS := &"dig_radius", DIG_RATE := &"dig_rate",
#   CARVE_HARDNESS := &"carve_hardness", REACH := &"reach", FIRE_RATE := &"fire_rate", SHOT_RADIUS := &"shot_radius",
#   SHOT_SPEED := &"shot_speed", RECOIL := &"recoil"
# shot.gd — class_name Shot extends RefCounted
var material := -1; var state := {}; var radius := 0.5; var speed := 26.0; var gravity := 14.0
var cost := 1; var cooldown := 0.08; var recoil := 0.6; var delivery := &"shot"   # &"shot" | &"cone" | &"glob" | &"beam"
static func stream(material: int, state: Dictionary) -> Shot
# relic.gd — class_name Relic extends RefCounted
var stacks := 1
var sprayer: SiphonSprayer
func id() -> StringName; func title() -> String; func blurb() -> String; func color() -> Color; func weight() -> float   # weight default 1.0
func on_gain() -> void
func modify(stat: StringName, value: float) -> float                 # default: value
func on_shot(shot: Shot) -> void
func on_impact(shot: Shot, hit: Dictionary) -> void
func on_siphon(pulse: Dictionary) -> void
func on_close_blast(targets: Array) -> void
func on_kill(mutant: Mutant) -> void
func on_tick(dt: float) -> void
# relic_set.gd — class_name RelicSet extends RefCounted
signal changed
var sprayer: SiphonSprayer
var items: Array[Relic] = []                     # pickup order
func add_relic(r: Relic) -> Relic                # a held id gains a stack (and on_gain), else appended; emits changed
func add(id: StringName) -> Relic                # add_relic(Relics.make(id))
func stacks_of(id: StringName) -> int
func modify(stat: StringName, base: float) -> float   # folds items in order
func emit(hook: StringName, args: Array) -> void      # calls each item's method `hook` with args
func reset() -> void
# relics.gd — class_name Relics
const ALL: Array[Script] = []                    # explicit preloads; filled in Task 3
static func make(id: StringName) -> Relic        # new instance of that id's script, null when unknown
static func ids() -> Array[StringName]
```
`SiphonSprayer` gets `var relics := RelicSet.new()` (its `sprayer` set in `_ready`) and `func stat(name: StringName, base: float) -> float: return relics.modify(name, base)`.

- [ ] **Step 1: Write the failing test** `tests/test_relics.gd` using inner test relics (`class Doubler extends Relic` with `id()` `&"t_double"` and `modify(TANK_CAPACITY, v)` returning `v * pow(2.0, stacks)`; `class Counter extends Relic` with `on_shot` incrementing a field and `modify(DIG_RADIUS, v)` returning `v * (1.0 + 0.001 * hits)` — the creator's "spraying raises siphon radius 0.1%" example; `class Setter extends Relic` setting `shot.delivery = &"cone"` in `on_shot`). Assertions:
  - `add_relic(Doubler.new())` twice → `items.size() == 1`, `stacks_of(&"t_double") == 2`, `modify(Stats.TANK_CAPACITY, 300.0) == 1200.0`; 40 stacks give `300.0 * 2^40` exactly and `int()` of it is exact.
  - `modify` of an unrelated stat returns the base.
  - fold order: relic A (`+1`) then B (`*2`) gives `(base+1)*2`; B then A gives `base*2+1`.
  - `emit(&"on_shot", [shot])` reaches every item once; after 10 emits `modify(Stats.DIG_RADIUS, 1.0)` is `1.01`.
  - two shot-mutating relics: the last to set `delivery` wins.
  - `changed` fires on `add_relic`; `reset()` empties `items` and emits `changed`.
  - `Shot.stream(Mat.FOAM, {})` has the base values from Global Constraints.
- [ ] **Step 2:** Run `tests/run.sh relics`. Expected: FAIL.
- [ ] **Step 3:** Implement the files above. `Relics.make` instantiates `ALL`'s scripts once into a cached `{id: Script}` map (built on first use). `RelicSet.emit` uses `callv`. Add `relics`/`stat` to the sprayer; `RelicSet.sprayer` is set in `SiphonSprayer._ready`, and `add_relic` sets `r.sprayer` before `on_gain`.
- [ ] **Step 4:** Run `tests/run.sh relics`, then `tests/run.sh siphon_spray` (the sprayer must still pass). Expected `0 failed` both.
- [ ] **Step 5:** Commit `git add game/relics game/player tests/test_relics.gd && git commit -m "add the relic framework: Relic, RelicSet, Shot, Stats"`.

---

### Task 3: Placeholder relics

**Files:** Create `game/relics/{deep_tank,wide_bore,quick_pull,heavy_shot,fast_trigger,backdraft,intake,long_reach,wide_coat,mortar,jet}_relic.gd`; Modify `game/relics/relics.gd` (fill `ALL`); Test `tests/test_relics.gd` (extend).

**Interfaces — Consumes:** Task 2. **Produces:** each relic's `id()` is its snake name (`&"deep_tank"`, `&"intake"`, `&"wide_coat"`...).

Per-stack behaviour, all **placeholders** the creator replaces: `deep_tank` `tank_capacity` ×2; `wide_bore` `dig_radius` ×1.15; `quick_pull` `dig_rate` ×1.25; `heavy_shot` `shot_radius` ×1.15; `fast_trigger` `fire_rate` ×1.25; `backdraft` `recoil` ×1.3; `intake` `carve_hardness` +1 per stack; `long_reach` `reach` ×1.25 (every one compounds as `pow(k, stacks)` except `intake`, which adds `stacks`). `wide_coat` `on_shot`: `shot.delivery = &"cone"`, `shot.radius = 1.5`, `shot.speed = 0`, `shot.gravity = 0`, `shot.cooldown = 0.12`, `shot.recoil = 0.2`. `mortar`: cost 4, radius 1.1, speed 14, gravity 18, cooldown 0.6, recoil 1.5, delivery `glob`. `jet`: speed 45, gravity 4, radius 0.35, cooldown 0.03, recoil 2.2, delivery `beam`. (These are the values in `Nozzles.DEFS` today.) All use `weight()` 1.0 except `intake` 0.0 (the dealer places it by guarantee, Task 4).

- [ ] **Step 1: Extend the failing test:** for each id, `Relics.make(id) != null`, `ids().size() == 11`, ids unique; applying each stat relic with `stacks = 1` to its base gives the table's number (`deep_tank` 300 → 600; `intake` 1 → 2; `intake` with `stacks = 4` → 5); a `wide_coat` `on_shot` on `Shot.stream` gives `delivery == &"cone"` and `radius == 1.5`; `mortar` after `wide_coat` ends `delivery == &"glob"`, `cost == 4`.
- [ ] **Step 2:** Run `tests/run.sh relics`. Expected FAIL.
- [ ] **Step 3:** Write the eleven scripts (each ~15 lines) and the `ALL` preload list.
- [ ] **Step 4:** Run `tests/run.sh relics`. Expected `0 failed`.
- [ ] **Step 5:** Commit `git add game/relics tests/test_relics.gd && git commit -m "add placeholder relics"`.

---

### Task 4: Relic pickups and the dealer

**Files:** Modify `game/world/pickup.gd`, `game/world/pickups.gd`, `tests/test_pickups.gd`.

**Interfaces — Consumes:** `Relics.ids()`, `Relics.make(id).weight()`/`color()`, `RelicSet.add`. **Produces:** `Pickup.what == &"relic"`, `Pickup.value` a relic id (`StringName`); `Pickups.deal(g: CityTerrainGenerator) -> Array[Dictionary]` entries `{"what": &"relic", "value": StringName, "at": Vector3}`.

Dealer rules (pinned): `rng` seeded from `g.seed`; spots from `g.get_spawn_points(&"crate_low")`, `crate_mid`, `crate_high` (low spots hold 1 relic, mid 2, high 3, the extra ones offset by 1 m on a circle); target 30 relics, stopping at the target or when spots run out; four `intake` entries are placed first on four different spots drawn across the tiers; the rest drawn by `weight()`; deterministic per seed; no spot holds more than 3. The old `chamber`/`pressure`/`nozzle` kinds are still in `pickup.gd` and untouched here (they are no longer dealt; Task 5 deletes them).

- [ ] **Step 1: Rewrite the failing parts of `tests/test_pickups.gd`:** over seeds 1..20: every entry is `what == &"relic"` with a known id; `count(value == &"intake") >= 4`; no `at` shared by more than 3 entries; `plan.size() >= 8` (the floor is the spots available; log the sizes) and `<= 30`; `Pickups.deal(g) == Pickups.deal(g)` for seed 7; two different seeds deal differently. In the city: `c.pickups.plan == Pickups.deal(c.generator)`; a relic pickup `take(p)` gives `p.sprayer.relics.stacks_of(id) == 1` and frees itself; taking the same id twice gives 2 stacks.
- [ ] **Step 2:** Run `tests/run.sh pickups`. Expected FAIL.
- [ ] **Step 3:** In `pickup.gd` add the `&"relic"` kind (a `SphereMesh` radius 0.25 in `Relics.make(value).color()`, emissive like the others) and its `take`: `p.sprayer.relics.add(value)`. Replace `Pickups.deal`'s table with the rules above; keep `_nearest`, `_spawn`, `lay`.
- [ ] **Step 4:** Run `tests/run.sh pickups`. Expected `0 failed`.
- [ ] **Step 5:** Commit `git add game/world tests/test_pickups.gd && git commit -m "deal relics instead of chambers, pressure and nozzles"`.

---

### Task 5: Cut the sprayer over to the tank, shots and relics

This task is the cut-over: it must land whole, and leaves nothing of the chamber, vent, infusion, nozzle or pressure systems. Work through the file groups in order; run the tests named at the end of each.

**Files:** Modify `game/player/siphon_sprayer.gd`, `game/player/nozzles.gd`, `game/player/player.gd`, `game/ui/hud.gd`, `game/debug/creative.gd`, `game/world/landmarks.gd`, `game/world/pickup.gd`, `project.godot`, `tests/lib.gd`, `tests/test_siphon_spray.gd`, `tests/test_nozzles.gd`, `tests/test_rafts.gd`, `tests/test_landmarks.gd`, `tests/test_down.gd`, `tests/test_flood_hazards.gd`, `tests/test_hud.gd`, `tests/test_creative.gd`, `tools/play/scripts/smoke.gd`, any other hit of the grep in Step 1; Delete `game/player/chamber.gd` (+ `.uid`).

**Interfaces — Produces** (`SiphonSprayer`):
```gdscript
const MAX_DIG_RADIUS := 30.0
const BASE_DIG_RADIUS := 1.0; const BASE_DIG_RATE := 6.0; const BASE_REACH := 4.0; const BASE_HARDNESS := 1.0
const KILL_RANGE := 40.0
var tank := Tank.new()
var relics: RelicSet
func dig_radius() -> float          # clampf(stat(Stats.DIG_RADIUS, 1.0), 0.25, MAX_DIG_RADIUS)
func carve_hardness() -> int        # clampi(int(stat(Stats.CARVE_HARDNESS, 1.0)), 1, 5)
func reach() -> float
func water_units() -> int           # floori(4/3*PI*r^3 / UNIT_VOLUME) for dig_radius()
func make_shot() -> Shot            # draws one unit, builds Shot.stream, runs relics' on_shot, then applies the stat fold to radius/speed/recoil, cooldown / fire_rate; null when the tank is empty
func spray_once() -> bool           # as before, from make_shot(); pays shot.cost - 1 more units via tank.take_any; fires with what is left
```
`tests/lib.gd` gets `func stock(p: Player, material: int, n: int, state := {}) -> void` (`p.sprayer.tank.fill(...)` then `p.sprayer.changed.emit()`) for the rewritten tests.

- [ ] **Step 1: Map the blast radius.** Run `grep -rn -E "chamber|Chamber|active_chamber|nozzle|add_nozzle|cycle_nozzle|pressure|raise_pressure|vent\(|refine_heat|heat_active|infuse|REACH|SIPHON_RATE" game tests tools --include=*.gd` and keep the list; every hit must be gone or renamed at the end.
- [ ] **Step 2: Sprayer core (`siphon_sprayer.gd`).**
  - Delete: `MAX_CHAMBERS`, `REACH`, `SIPHON_RATE`, `VENT_DROP`, `chambers`, `active`, `pressure`, `nozzles`, `nozzle`, `vent`, `select`, `cycle_nozzle`, `add_chamber`, `raise_pressure`, `add_nozzle`, `active_chamber`, `_target_chamber`, `_infuse_at` and the too-hard-surface branch (a target harder than `carve_hardness()` now returns 0).
  - `step`: pulse interval `1 / stat(Stats.DIG_RATE, 6.0)`; each pulse takes `reach()`.
  - `_physics_process`: set `tank.capacity = int(stat(Stats.TANK_CAPACITY, 300.0))`, `tank.decay(dt, ambient)`, `relics.emit(&"on_tick", [dt])`.
  - Siphon: `_siphon_terrain` always calls `world.dig_sphere(point, dig_radius(), carve_hardness())` for a carvable material, even when the tank is full; the result's `removed` ({material: m3}) goes in by `tank.store(material, state, m3)` per material (state sampled at `inside` as today); a fragment dig uses the same radius via `frag.dig_sphere`; a shard goes in whole by `tank.fill`; the flood pulse fills `water_units()` of `Mat.WATER` with the ambient temperature. After each pulse call `relics.emit(&"on_siphon", [pulse])` with the payload in Global Constraints and `changed.emit()`. `_dug` logic stays (a pulse that dug but gained 0 whole units still counts as a pulse).
  - Spray: `spray_once` as in the interface block. A `&"cone"` shot calls `Nozzles.deliver_cone` and pays `clampi(ceili(painted / UNIT_VOLUME), 1, Nozzles.WIDE_COAT_PULSE) - 1` more units via `take_any`; the other deliveries (`shot`/`glob`/`beam`) build the projectile from the `Shot` (the projectile dictionary carries `"shot": Shot` in place of `mat`/`state`/`radius`/`cost`). `_try_fire_spray` sets `_spray_cd = shot.cooldown / stat(Stats.FIRE_RATE, 1.0)` (store the last shot's cooldown on the sprayer). Recoil keeps `* (1.0 if water else 0.5)`.
  - `_on_impact`, `_on_flood_impact`, `_grow_fragment` take the `Shot`; after each real impact `relics.emit(&"on_impact", [shot, hit])` with the `kind` mapping in Global Constraints; `_refund` fills `tank` (no per-chamber targeting).
  - `close_blast`: `tank.take_any(1, tank.dominant(), _rng)`; nothing happens on an empty tank; then `relics.emit(&"on_close_blast", [targets])`.
  - `on_kill`: in `_ready`, `get_tree().node_added.connect(_watch)`; `_watch(n)` connects `Mutant.died` for a `Mutant`; the handler emits `on_kill` when the mutant is within `KILL_RANGE` of the player.
- [ ] **Step 3: `nozzles.gd`:** delete `ALL`, `DEFS`, `def`; keep `WIDE_COAT_RANGE`, `WIDE_COAT_DEPTH`, `WIDE_COAT_PULSE` (14), `aim_dir`, `deliver_cone`. Delete `game/player/chamber.gd`.
- [ ] **Step 4: Player and input.** In `player.gd` delete `CHAMBER_ACTIONS` and the chamber/nozzle/vent cases of `_handle_sprayer_input` (keep `interact`); in `project.godot` delete the input actions `chamber_1`, `chamber_2`, `chamber_3`, `chamber_prev`, `chamber_next`, `nozzle_cycle`, `vent`.
- [ ] **Step 5: HUD and creative, minimal.** `hud.gd`: the readout is one line, `"%s %d"` of the dominant material's name and the tank total, plus a dot per state of the dominant material as today (`-` when empty); delete the nozzle and pressure lines. `creative.gd`: `grant()` fills `tank` with the chosen material/state to capacity; delete `grant_chamber`, `grant_nozzles`, `set_pressure` and their palette rows (relic grants arrive in Task 7). `pickup.gd`: delete the `chamber`, `pressure`, `nozzle` kinds and their `take` branches.
- [ ] **Step 6: Landmarks.** Delete `Landmarks.refine_heat` and `heat_active` if the grep shows nothing but infusion read them; if `weather.gd` sets `heat_active`, remove that line. Landmarks keep stamping state; `Landmark` is unchanged.
- [ ] **Step 7: Rewrite the tests against the new API** (delete a test only when it tests removed behaviour; a deleted chamber-only unit block is replaced by `test_tank.gd`'s). Assertions to carry into `tests/test_siphon_spray.gd` and its neighbours:
  - empty tank: `spray_once() == false`, `close_blast() == false`, no error (Review Focus 1).
  - a base pulse on foam gains at least 3 units; water gains exactly `water_units() == 8`; with `Deep Tank` ×1 `tank.capacity == 600` after a physics frame.
  - **overflow:** tank `capacity = 10` filled to 10, a pulse on foam still removes terrain (density drops) and the pulse's `lost > 0` via an `on_siphon` recorder relic (Review Focus 2).
  - a tank of foam 30 + concrete 10: 200 shots (`make_shot` via `spray_once` against open sky) fire mostly foam; `total()` falls by 200 (up to `total()`).
  - **under-resource:** a Mortar-style shot with cost 4 and 2 units left fires, takes 2, `total() == 0`.
  - `intake` ×1 carves timber (hardness 2) and not concrete (3); `carve_hardness()` is 5 at four stacks; `dig_radius()` with 40 `wide_bore` stacks is `30.0` (Review Focus 3).
  - `wide_coat` then `mortar` held: a shot fires with delivery `glob` and no error (Review Focus 5).
  - a recorder relic sees `on_shot` once per shot, `on_impact` with the right `kind` on terrain/water/mutant, `on_siphon` once per pulse, `on_close_blast` once, `on_kill` for a mutant killed within 40 m and not one killed 100 m away.
  - landmark core: siphoning it changes nothing (no infusion); the existing "landmark stamps state into voxels in 2 m" test stays; a siphon of that stamped material carries the state (`tank.state_of(m)` has the frost/heat).
  - raft tests: replace `chamber.fill(...)`/`active_chamber()` with `stock(...)`; a mixed foam + concrete tank sprays both (a concrete shot on open water sinks, a foam shot makes the raft).
  - HUD test: readout `"Foam 12"` style line and dots; no nozzle/pressure lines; creative test: fill grants the tank.
- [ ] **Step 8:** Run, in order, `tests/run.sh tank relics siphon_spray nozzles rafts landmarks down flood_hazards hud creative pickups`, then the whole suite `LIMIT=900 tests/run.sh`. Expected: every test `0 failed`.
- [ ] **Step 9:** Run the Step 1 grep again. Expected: no hits in `game`, `tests`, `tools` (a hit inside a comment about history is also removed). Run `tools/play/play.sh` per `tools/play/README.md` with `smoke.gd` updated to `stock(...)`/`tank`: expected it finishes without error.
- [ ] **Step 10:** Commit `git add -A game tests tools project.godot && git commit -m "cut the sprayer over to one tank, shots and relics"`.

---

### Task 6: Tank number, mix bar, relic row and toast on the HUD

**Files:** Create `game/ui/num.gd`; Modify `game/ui/hud.gd`, `game/ui/hud.tscn` (only if a node is needed), `tests/test_hud.gd`.

**Interfaces — Produces:** `class_name Num`: `static func short(n: int) -> String` — below 1000 the plain integer; `1500 → "1.5K"`, `2_000_000 → "2.0M"`, `3_000_000_000 → "3.0B"`, above that still `B` (`1e12 → "1000.0B"`).

- [ ] **Step 1: Write the failing tests:** `Num.short(999) == "999"`, `Num.short(1000) == "1.0K"`, `Num.short(1500) == "1.5K"`, `Num.short(2_000_000) == "2.0M"`, `Num.short(3_000_000_000) == "3.0B"`, `Num.short(300 << 40).ends_with("B")` (a 40-stack tank does not error); HUD (in `test_hud.gd`): the tank number node text equals `Num.short(tank.total())`; after `relics.add(&"deep_tank")` twice the relic row shows an entry "Deep Tank ×2"; adding a relic shows a toast containing `title()` and `blurb()` that frees itself after 3 s; the mix bar has one segment per material held, widths proportional to amounts.
- [ ] **Step 2:** Run `tests/run.sh hud`. Expected FAIL.
- [ ] **Step 3:** Implement. The number rolls to its target in about 0.3 s (a `Tween` on a displayed float); the mix bar is a `HBoxContainer` of `ColorRect`s coloured from each material's albedo (as the shard material does); the relic row is a `HBoxContainer` of labels coloured by `Relic.color()`; connect to `sprayer.changed` and `sprayer.relics.changed`.
- [ ] **Step 4:** Run `tests/run.sh hud`. Expected `0 failed`.
- [ ] **Step 5:** Commit `git add game/ui tests/test_hud.gd && git commit -m "HUD: big tank number, mix bar, relic row, pickup toast"`.

---

### Task 7: Creative mode grants relics

**Files:** Modify `game/debug/creative.gd`, `game/debug/creative_ui.gd` (a row), `tests/test_creative.gd`.

**Interfaces — Produces:** `CreativeMode.grant_relic(id: StringName, stacks := 1) -> void` (`player.sprayer.relics.add(id)` that many times); a palette row "Relics" with a button per `Relics.ids()` and "+10 Deep Tank".

- [ ] **Step 1: Failing test:** `mode.grant_relic(&"deep_tank", 3)` gives `stacks_of(&"deep_tank") == 3`; an unknown id changes nothing and does not error; the Relics row has `Relics.ids().size()` buttons.
- [ ] **Step 2:** Run `tests/run.sh creative`. Expected FAIL.
- [ ] **Step 3:** Implement `grant_relic` and the row.
- [ ] **Step 4:** Run `tests/run.sh creative`. Expected `0 failed`.
- [ ] **Step 5:** Commit `git add game/debug tests/test_creative.gd && git commit -m "creative mode grants relics"`.

---

### Task 8: GDD and playtest sheet

**Files:** Modify `docs/design-docs/flooded_city_tower_gdd.md`, `docs/playtests/2026-siphon-sprayer.md`, `docs/superpowers/specs/2026-12-16-siphon-sprayer-rewrite-design.md` (one line at its top saying §3 chambers/pressure, §4 nozzles and §6 pickups are superseded by `2026-12-17-tank-and-relics-design.md`).

- [ ] **Step 1:** Edit the GDD to match the spec's "Documents" list: §1 (High Concept, "The Why"), §2 goals/anti-goals wording that names chambers, nozzles or pressure, §4.1 (siphon takes material only; dig overflow; sea water per pulse), §4.2 (the tank, mixed spray, state decay; delete chamber rules and vent), §4.3 (relics replace nozzles: the interface in prose, the placeholder pool listed as placeholders), §4.4 controls (LMB, RMB, E, movement; no 1–3, R, F-vent), §5.1 start line, §6.2 upgrade column and the guarantees paragraph (relics dealt per seed, four hardness relics guaranteed), §7.1 counters that name nozzles, §9 builder list.
- [ ] **Step 2:** Edit the playtest sheet: controls line, the pillar bullets that mention chambers/nozzles/pressure, the "Known gaps" tank-size question, and add a "Relic feel" block: how fast does the tank fill and empty at base (about 6 s / 24 s), does a stacked tank feel like progress, does a 30 m ball hold 60 fps and load, what does a fully stacked run look like.
- [ ] **Step 3:** Run `grep -rn -i -E "chamber|nozzle|intake pressure|vent" docs/design-docs docs/playtests/2026-siphon-sprayer.md`. Expected: no hit except inside text that says they were removed.
- [ ] **Step 4:** Commit `git add docs && git commit -m "GDD and playtest sheet: one tank and relics"`.

---

### Task 9: Whole-branch verification and the hand check

**Files:** none (a checklist; record results in `docs/playtests/2026-siphon-sprayer.md` under "Runs").

- [ ] **Step 1:** `LIMIT=900 tests/run.sh`. Expected: every test `0 failed`, no `SCRIPT ERROR`.
- [ ] **Step 2:** `grep -rn -E "Chamber|active_chamber|add_chamber|cycle_nozzle|add_nozzle|raise_pressure|infuse|refine_heat|test_balance" game tests tools addons/dk_voxel/src`. Expected: no hit.
- [ ] **Step 3:** `godot --path . --script benchmarks/bench_city.gd` is not required; run the game (`godot --path .`) and, by hand, check the spec's risks: a `dig_radius` 5 m, then 15 m, then 30 m (creative: grant `wide_bore`) cut into a ruin: note frame time, whether pieces left unloose beside the 6 m loosening box, fragment count; a 12-stack `deep_tank` number on the HUD; a mixed foam + concrete spray onto the sea; Wide Coat + Mortar together. Record findings in the playtest sheet.
- [ ] **Step 4:** Commit the sheet `git add docs/playtests && git commit -m "playtest sheet: first hand check of the tank and relics"`.
