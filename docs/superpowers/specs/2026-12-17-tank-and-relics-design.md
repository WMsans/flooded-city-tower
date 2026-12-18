# One tank and relics — design

Reshapes the Siphon-Sprayer (`docs/design-docs/flooded_city_tower_gdd.md`, "the GDD"; its code is on branch `survive-loop`,
e468e8f) into a simpler tool whose progression is a pile of **relics**, in the manner of Risk of Rain 2 items and Balatro
jokers. Supersedes the GDD's §4.1 (infusion), §4.2 (chambers), §4.3 (nozzles), §4.4 (controls) and the upgrade rows of §6.2,
and the matching parts of `2026-12-16-siphon-sprayer-rewrite-design.md` (its §3 chambers and intake pressure, §4 nozzles,
§6 pickups). Everything else in that document and the GDD stands. **(user)** marks the creator's decisions, **(my call)**
the author's, each open to correction.

## Intent and why

The creator played the sprayer and found it too small and weak to give the fun of *building and destroying*, which both
rest on **massive destruction**: a tank of 60 units (31 m3) lasts five seconds of Stream, and a siphon pulse takes a ball
of radius 0.5 m (1 m across, one unit) at about 3 m3/s, in a city whose ruins are 200 m tall. They also find the tool over-built: three chambers, a
vent, infusion at landmarks, four nozzles and five pressure tiers are several progression systems for one tool.

So: one tank, one rule for what goes in (material, with its state), and **one progression system**. Relics found around the
map change the sprayer's stats and behaviour and stack, so a run's power visibly *grows*, to very large numbers, the way a
Risk of Rain 2 run does.

## Decisions

| | Decision | |
|---|---|---|
| Playtest bots | **Removed entirely.** Balance is tuned by hand playtests | user |
| Chambers | One tank for every material. No 2nd/3rd chamber, no chamber keys (1-3, scroll) | user |
| Tank contents | A *mix*: an amount per material, one shared capacity. Siphoning does not organise; spraying is mixed in proportion | user |
| Spraying a mix | Each shot picks one material at random, weighted by the amounts held | my call |
| Vent | Removed (F). Spraying empties the tank | user |
| Infusion | Removed. The siphon takes only material; its state comes with it (hot, frosted, charged, wet, oiled). Landmarks stay as they are: they stamp their state into the voxels within 2 m, and you siphon those | user + my call |
| Progression | **Relics replace the nozzle system, the Intake Pressure tiers and the chamber pickups** | user |
| Relics are code | Each relic is a GDScript class implementing one interface. Not a data table: a relic may do anything (e.g. spraying raises its own siphon radius 0.1% a shot) | user |
| Relic scope | Stats and behaviours of the sprayer. Stacking, unlimited, run-scoped | user |
| Relic dealing | Random from the pool, per seed | user |
| Relic pool | The **creator designs it in a separate pass.** This work builds the mechanism and ships placeholder relics | user |
| Tank numbers | Big numbers on the HUD (K/M/B), growing through the run | user |
| Dig overflow | A siphon digs whatever is in its ball even when the tank has no room; what does not fit is lost | my call |
| Order | Delete first, then build, as in the rewrite | my call |

## Goals

1. Digging and spraying feel like demolition and construction: a base pulse takes a ball of radius 1 m (2 m across, about
   8 units), a run's relics take bites tens of metres wide, and the tank grows with them. At base values a 300-unit tank
   fills in about 6 s of digging and empties in about 24 s of Stream; relics move both. These are starting points for hand
   tuning, and overflow is the normal case from the first minute.
2. Exactly one place for sprayer progression, `Relics`, and one way to write a relic.
3. A relic can change a stat, alter a shot before it flies, react to what a shot or a pulse did, and keep its own state.
4. A simpler tool: LMB, RMB, E, movement. No modes, no cycling, no venting, no picking.

## Non-goals

A relic pool designed here (the creator's pass); rarity tiers, shops, rerolls, selling or removing relics; meta-progression
(relics are run-scoped, lost on death); co-op rules (the tank and relic set stay per `Player`, as the rewrite requires);
a balance bot or any automated tuning.

## Anti-goals

- **A relic system that is a stat table in disguise.** If a relic cannot do something a data row cannot, the interface has
  failed the creator's brief.
- **One solved build.** A single stacked relic must not trivialise the run; the pool pass owns this.
- **Free high-tier materials** (GDD): base carving stays at hardness 1. See "Carving hardness" below.
- **Teaching clutter.** A relic gets an icon, a ×N and a one-line toast on pickup, nothing more.

## Constraints

Godot 4.8, GDScript for game logic, C++ only in `addons/dk_voxel` (changes listed in `ENGINE_VERSIONS.md`). 60 fps at 1080p
on an Apple M1; chemistry tick 10 Hz; fragment and debris budgets. No singletons for "the player": the tank and the relic
set belong to a `Player`. The tank and relic set must be resettable for F5 restart.

## Approaches

1. **Delete first, then build (chosen).** Remove the bot, chambers, vent, infusion, nozzle selection and pressure tiers in
   one early step, then build the tank and the relic set on what is left. Chamber code is referenced from the HUD,
   creative mode, pickups, the player and about ten tests; keeping both alive would mean writing each twice.
2. **Add relics beside chambers and cut over (rejected).** Same reason as the rewrite: two systems to keep working, and the
   new code copies the old shapes.
3. **Rejected by the creator:** a tank whose tier scales capacity, dig size and shot size together (progression in three
   linked numbers); a stack/"latest material" tank (siphon does not organise); fixed relics per kind of place (random
   from the pool); relics as data rows (relics are code).

## The design

### 1. What goes

- `tests/test_balance.gd`; `balance` in `tests/run.sh`'s `SLOW`; "What the bots say" in
  `docs/playtests/2026-siphon-sprayer.md` and the sentences that cite the bots. Older history docs are left.
- `Chamber` (class and file), `MAX_CHAMBERS`, `add_chamber`, `select`, `active`, `vent`, `VENT_DROP`; the `vent` input
  action and the 1-3/scroll/R bindings in `player.gd`; the HUD's chamber lines, nozzle and pressure readouts.
- `Chamber.infuse` and `SiphonSprayer._infuse_at`; `Landmarks.refine_heat` and `heat_active` if nothing else reads them
  (the world's sand-to-glass rule in `55_refine.cpp` is chemistry and stays). Siphoning a landmark core or a
  too-hard surface now does nothing.
- `Nozzles.ALL`/`DEFS`/`def`, `cycle_nozzle`, `add_nozzle`, `nozzles`, `nozzle`; `pressure`, `raise_pressure`, the `REACH` and
  `SIPHON_RATE` ladders. `Nozzles.deliver_cone` and `aim_dir` stay as helpers relics can call.
- The `chamber`, `pressure` and `nozzle` pickup kinds and their rows in `pickups.gd`.

### 2. The tank (`Tank`, replaces `Chamber`) — `game/player/tank.gd`

- Holds `{material_id: {amount: int, state: Dictionary}}` and a capacity from the stat `tank_capacity` (base **300** units;
  1 unit = 0.52 m3, as now). `total()` is the sum; `empty()` is total 0.
- `fill(material, state, n)` adds up to the room left, blending state fields for a material already held (weighted by
  amounts, as `Chamber.fill` does today). Returns units taken.
- `draw()` picks a material weighted by amount and takes one unit, returning `{material, state}`; `take(material, n)` for
  callers that need a specific one. A material that reaches 0 leaves the dictionary.
- State decays toward ambient per material with the current 90 s half-life.
- The part-unit carry (`part`) stays: a dig worth 0.4 of a unit is carried to the next.
- `changed` signal for the HUD.

### 3. The sprayer

- **Siphon (LMB hold)**: pulses at `dig_rate` per second along the aim, within `reach`. Carves hardness ≤ `carve_hardness`
  in a ball of `dig_radius`. A dig takes the ball's whole volume out of the world; the units that fit go to the tank
  (`dug volume / 0.52`, with the carry), the rest are gone. Loose shards and fragments are taken whole as now (a fragment
  dig uses the same ball). Sea water adds the units of one dig ball (`dig_radius`'s volume / 0.52, so 8 at base) with the
  ambient state, so it keeps pace with digging at every relic level. A target the siphon cannot carve does
  nothing; there is no infusion.
- **Spray (RMB hold, tap = close blast)**: builds a `Shot` (see below) from `draw()`, runs relics' `on_shot`, fires it.
  Impact code (`_on_impact`, raft growth, flood hazards, self-guard, recoil, chemistry on bodies) is unchanged except that
  it reads the material from the shot.
- **Base values (no relics)**: `tank_capacity` 300, `dig_radius` 1.0 m, `dig_rate` 6/s, `carve_hardness` 1, `reach` 4 m, and
  the Stream shot: radius 0.5, speed 26, gravity 14, cost 1 unit, cooldown 0.08 s, recoil 0.6, delivery `shot`.
- **Carving hardness** is now a stat. The pressure tiers' absolute jump (Spire gives 5 on day 1) is gone; `carve_hardness`
  rises by relic stacks. To keep the GDD's "base intake never strips concrete or steel" while still letting a run reach
  them, the dealer guarantees at least four `Intake`-style relics in every seed (placeholder below). *(my call; the pool
  pass may change how.)*
- **A shot never misfires for lack of units.** With the tank holding fewer units than a shot's `cost`, the shot still fires
  at full size and takes what is left (its cost becomes the units remaining). Only an empty tank cannot fire. The old
  Wide Coat rule (a cone needs 14 units in the tank to fire) goes too. **(user)**

### 4. Relics — `game/relics/`

**Interface** (`Relic`, `game/relics/relic.gd`, `class_name Relic extends RefCounted`). One script per relic, one instance per
player per kind; picking up the same relic again raises `stacks` on the existing instance.

```gdscript
var stacks := 1                 # how many the player holds
var sprayer: SiphonSprayer      # its owner, set before on_gain

func id() -> StringName         # unique; the pickup's value
func title() -> String          # the toast and the HUD
func blurb() -> String          # one line for the toast
func color() -> Color           # the pickup's and the icon's colour
func weight() -> float          # chance to be dealt, relative to the pool (default 1.0)

func on_gain() -> void          # picked up, or stacks changed
func modify(stat: StringName, value: float) -> float   # a stat, folded in pickup order; return value unchanged by default
func on_shot(shot: Shot) -> void                       # before a shot flies: mutate radius, speed, cost, delivery, material...
func on_impact(shot: Shot, hit: Dictionary) -> void    # a shot landed (terrain, fragment, body, water)
func on_siphon(pulse: Dictionary) -> void              # a pulse dug or took something: volume, material, units, point
func on_close_blast(targets: Array) -> void
func on_kill(mutant: Mutant) -> void
func on_tick(dt: float) -> void                        # every physics frame while held
```

Every hook defaults to a no-op. The list grows when a relic needs one; adding a hook is one `for r in relics` call site
in the sprayer. Stats are `StringName` constants in `Stats`: `tank_capacity`, `dig_radius`, `dig_rate`, `carve_hardness`,
`reach`, `fire_rate` (cooldown divisor), `shot_radius`, `shot_speed`, `recoil`. `SiphonSprayer.stat(name, base)` folds the
relics **at the time of use**, never cached, so a relic with changing state (the 0.1%-a-shot example: `on_shot` raises
`_bonus`, `modify(&"dig_radius", v)` returns `v * (1.0 + _bonus)`) just works.

`Shot` (`game/player/shot.gd`, a `RefCounted`): `material`, `state`, `radius`, `speed`, `gravity`, `cost`, `cooldown`,
`recoil`, `delivery` (`&"shot"`, `&"cone"`, `&"glob"`, `&"beam"`). Relics compose by mutating it in pickup
order, so with no nozzle to select, delivery-changing relics stack: the last to set `delivery` wins; every other field
multiplies or adds. *(my call; the open question below.)*

**Registry**: `Relics.ALL`, an explicit `const Array[Script]` of preloads (not a directory scan, which does not survive an
export); each file is `game/relics/<name>_relic.gd`, `class_name <Name>Relic extends Relic`. The set on a player is
`RelicSet` (`game/player/relic_set.gd`): `add(id)`, `stacks_of(id)`, `modify(stat, base)`, the `emit(hook, args)` dispatcher,
`changed` signal, `reset()` for restart. The sprayer owns one.

**Dealing**: `Pickups.deal` (still deterministic from the seed) deals about **30** relic pickups, drawn from `Relics.ALL` by
`weight()`, spread over the places as the chamber/pressure/nozzle rows were, with more at the riskier places
(floating islands, the Spire); the existing stray ruin-cluster slots become relic slots too. The pickup kind is
`&"relic"`, `value` the relic's id. *(Counts: my call, to be tuned by hand.)*

**Placeholders shipped so the game plays and every capability of the old system exists** (the creator replaces these in the
pool pass; none are final): `Deep Tank` (`tank_capacity` ×2 per stack), `Wide Bore` (`dig_radius` +15%), `Quick Pull`
(`dig_rate` +25%), `Heavy Shot` (`shot_radius` +15%), `Fast Trigger` (`fire_rate` +25%), `Backdraft` (`recoil` +30%),
`Intake` (`carve_hardness` +1 per stack, to 5), `Long Reach` (`reach` +25%), and the three old nozzles as relics:
`Wide Coat` (`on_shot`: delivery `cone`), `Mortar` (cost ×4, radius ×2.2, speed 14, gravity 18, cooldown
0.6, recoil ×2.5, delivery `glob`), `Jet` (speed 45, gravity 4, radius 0.35, cooldown 0.03, recoil ×3.7, delivery `beam`).

### 5. HUD and creative mode

HUD: the tank total as a big number with K/M/B suffixes that rolls up quickly on a change, a thin bar split by material
colour (the mix, readable at a glance), the state dots (as now, for the dominant material), a row of relic icons with ×N,
and a toast on pickup naming the relic and its blurb. The chamber lines, nozzle and pressure readouts go.

Creative mode: its palette fills the tank with any material and state, grants any relic by id and number of stacks (in place
of chambers, pressure and nozzles), and keeps the time/weather tools. `creative.gd` and its tests are updated.

### 6. Documents

GDD: §1 High Concept and "Why"; §2 goals; §4 rewritten (4.1 siphon without infusion and with dig overflow, 4.2 the tank and
state decay, 4.3 relics in place of nozzles, 4.4 controls without 1-3/R/F); §5.1 the start line; §6.2 upgrade column and the
"every seed guarantees" paragraph; §7.1 counters that name nozzles; §9. `docs/playtests/2026-siphon-sprayer.md`: controls, the
pillar lists, the bots section, and the questions (capacity, rate, relic feel). `ENGINE_VERSIONS.md` only if C++ changes.

## Risks to check by hand (there is no bot)

- **Big digs.** A 5 m+ ball is 500+ m3. Chunk remeshing, the fragment budget, and the 6 m loosening box around an edit
  (`VoxelWorld`): a dig wider than the box leaves part of what it cuts loose unchecked. The builder decides whether the box
  grows with the radius, and caps `dig_radius` if performance says so.
- **A dig that makes dozens of fragments at once** against the fragment and debris budgets.
- **Stacking.** Deep Tank ×2 per stack passes a million units in about 12 stacks: check the HUD number and `int` ranges.
- **Mixed spray into rafts.** A shot of dense material among buoyant ones sinks; a mixed tank can wreck a raft build. This is
  intended chemistry, but watch whether it feels unfair.

## Done means

The sprayer works on one tank with relics; every old capability is reachable as a relic; the headless suite (`tests/run.sh`)
passes with tests for: mixed fill and weighted draw, state blending and decay, dig overflow, the stat fold in pickup
order, each hook firing once at the right moment, a stateful relic (the 0.1% example), stacking, the dealer's determinism
and its guarantees, pickup to relic set, restart reset, creative grants; the chamber/nozzle/pressure/vent code and the
bot are gone (a grep finds none); the GDD, the playtest sheet and this directory's docs describe the new tool; the
creator has played it.

## Left to the creator (a separate pass)

The relic pool: which relics exist, their effects and per-stack numbers, rarity (or not), how many per seed, icons and
colours. The base values above are starting points for hand tuning.

## Left to the builder

The class layout beneath the interface (this document gives names, not a mandate), the exact `Stats` list beyond what the
placeholders need, tank draw's RNG source (per-player, seeded by the run), icon and toast presentation, how the loosening
box meets large digs, the order of work after "delete first", and which tests to rewrite versus delete.

## Calls made after the builder check (my calls; each open to correction)

- **Sea water** per pulse is the units of one dig ball, as above.
- **Slots.** Relic pickups use the generator's existing `crate` spawn points (a few per place), and one spot may hold
  several relics, offset by about 1 m. "About 30" is a target, not a ceiling or a floor: the dealer places as many as the
  seed's spots allow at up to 3 a spot, and the four `Intake`-style relics first. No C++ change.
- **`on_kill(mutant)`** fires when any mutant dies within 40 m of the player. Kills are not attributed to a source; a relic
  that needs "my shot killed it" can track its own last impact in `on_impact`. Threading a killer through `hurt` is out of
  scope.
- **Hook payloads are API** (the creator writes the pool against them), so these keys are fixed now and changing them is a
  breaking change:
  - `on_impact(shot, hit)`: `hit = {kind: &"terrain" | &"fragment" | &"body" | &"mutant" | &"water", position: Vector3,
    normal: Vector3, collider: Object or null, material: int, units: int}` (`units` is what the shot cost).
  - `on_siphon(pulse)`: `pulse = {source: &"terrain" | &"fragment" | &"shard" | &"water", point: Vector3, removed:
    {material: m3 dug}, gained: {material: units kept}, lost: units that did not fit}`; `removed` mirrors the `dig_sphere` result.
  - `on_close_blast(targets)`: `Array[Node3D]` of the bodies pushed.
- **A multi-unit shot** (`cost` above 1) draws its material once, by weight; its cost is paid from that material first and
  then from the others by weight. With fewer units in the tank than its cost it still fires at full size and takes what
  is left; only an empty tank cannot fire **(user)**. A cone is paid for by what it painted, capped by what the tank holds.
- **Mixed dig:** each material in the ball enters the tank by its own volume, with state sampled at the ball's centre; a
  float `carve_hardness` is truncated to the int `power` that `dig_sphere` takes.

## Settled by the creator

1. **Delivery relics with no nozzle to select** compose by mutating the shot in pickup order; the last `delivery` set wins.
   **(user)**
2. **Reaching hardness 5** goes through relics: the dealer guarantees four `Intake`-style relics in every seed, and
   hardness has no other route. **(user)**
