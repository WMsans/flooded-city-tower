# Survive loop: redesign of the solo loop — design

Sources: the first hand playtest of the solo loop (six problems, below), `docs/loop-references.md` (99 Nights in the
Forest, PEAK, Raft, Breath of the Wild), and the conversation on 2026-12-07. **(user)** marks what the creator decided.
**(my call)** marks what the author filled in; every one is open to correction. Where this document is silent, the
existing specs still rule, chiefly `2026-12-01-solo-loop-design.md` (Behaviours, elements × materials) and
`2026-12-03-dig-climb-inventory-sprayer-design.md` (dig, sprayer, inventory, climbing). This document replaces the parts
of them that concern the Core, the night's goal, the starter pad, throwing, digging power, the tear tool and loot.
The world keeps its 4× scale (`2026-12-06-world-scale-4x-design.md`); the flood and the climbers are scaled to it.

## Intent and why

The playtest showed the solo loop is a solid foundation with a broken loop:

1. Items are sparse, some useless at sea (the wheel), and every resource is an item.
2. Everything breaks easily, so good material is trivial; digging is the only way to get any.
3. Points of interest pull the player out, and they cannot get back before night.
4. Every place gives the same things, so it gets boring.
5. A day's haul is too small to hold the night.
6. Throwing is a poor attack, and climbers push the player off machines and grabs.

The redesign keeps the engines, the city, the chemistry, climbing, the hand and the sprayer, and changes the loop
around them. **The goal is simply to survive (user).** There is no Core and no safe zone; day is the only safety, and it
is set by the clock, not by place **(user)**. The player chooses how to live: claim a ruin, build a raft, or anything
between **(user)**, and no way may be the single ideal one, nor a number tuned between raft and tower **(user)**.

**Height is the one currency (user approved).** As PEAK measures every hazard and item in one stamina bar, every rule
here reads and writes height. **The world is the toolbox (user):** a player who knows the rules of voxels and chemistry
sees in any ruin new ways to climb, defend and build, as BotW's landscape "poses questions" once its elements are
understood (Dohta, GDC 2017). **Knowledge is the only carry-over between runs, and the game never teaches (user).**
Within a run, the player grows stronger by getting stronger materials, in several ways (see Strength).

## Decisions

| | Decision | |
|---|---|---|
| Goal | Survive a fixed count: **5 nights**, rescue at dawn 6 | user |
| Core | Removed, with its rules | user |
| Safe zone | None; day is the only safety | user |
| Strategies | Claim a ruin, raft, or between; none ideal; not a raft↔tower slider | user |
| Claim a ruin | Easy to take; made hard to *hold*: scarce good material, the rising flood, trips home | user |
| Raft | Hard to protect: mutants come up directly beneath it | user |
| Home | Optional; worth only what you built there | user |
| Learning | Knowledge is the only carry-over between runs; never teach | user |
| Digging | By default the hand tears only weak material, slowly; the tear tool is a rare find | user |
| Strength in a run | All of: tools borrow strength from their material, tools found by place, refining by the rules, and mutants sometimes drop (usually bad) tools | user |
| Sprayer | Also a weapon: weak pieces push back, strong pieces deal tremendous damage | user |
| Devices | Element emitters stay and are **common** | user |
| Escalation | Mainly weather, not new mutant kinds | user |
| Weather | Visible on the horizon ahead of time; no surprises; hits harder the higher you are | user |
| High places | Floating islands and the spire are late-game places: climbers cannot reach them; greater risk, better rewards | user |
| Water | Deep water breaks every fall, for players and mutants alike | user |
| World scale | Keep 4×; scale the flood and the climbers to it | user |
| Building | Mainly with the sprayer, not glue; rafts are sprayed too: onto a floating piece, or onto water | user |
| Weak material | Its disadvantages come from the rules: climbable, harmless, chewed fast, slumps to mud when wet, a soft landing. Floating is by weight, not strength | user |
| Voxel physics | None: no weight, stress or flow simulation on voxels | user |
| Kept | First person, climbing, the hand, voxel chemistry, the city generator and its places, **the sprayer** | user |
| Approach | Rework this codebase in phases, each playable | user |

## Goals

1. A 5-night run of about 40 minutes that can be won (rescue at dawn 6) and lost.
2. Several ways to live through a night, each answering different questions (where you sleep, when you dive, how you
   get home, how you kill, when you move), whose worth changes with the seed and each night's weather and flood.
3. Good material costs knowledge and risk, not just time, and the player gets stronger at getting it during a run.
4. Each kind of place yields different things.
5. Nights escalate by weather, numbers and flood, readable ahead.
6. Fighting that feels physical and fair: the shove, the sprayer, gravity and the elements; no throwing; no being
   shoved around.

## Non-goals (this project)

Networking and co-op (the code stays multi-player-ready as before), flyers and other new mutant kinds beyond the two
below, a crafting menu, unlocks between runs, a rope or zipline device, collapse of whole skyscrapers, a freezing sea
surface, menus beyond start and restart, saving a run.

## Anti-goals

- **One dominant way to live.** If playtests find a strategy that wins every seed and every weather, the design failed.
- **Teaching.** No tutorial, hint, prompt, journal, notebook, compendium or unlock that explains a rule. The existing
  reticle prompts for controls (pick up, glue) stay; nothing names an interaction.
- **Rules that lie.** No special case for one pair, nothing random where a player is learning a rule (as before).
- **Surprise weather.** Tonight's weather is always readable from the sky before dusk.
- **Lost by the clock alone.** Being far from home at dusk must leave a real option (claim the nearest ruin), not a
  certain death.
- **Free good material.** No default tool that takes steel, timber or concrete out of the city by force.
- **A free night.** Going down must never be a cheaper way through a night than living through it.
- **Physics on voxels (user).** No weight, stress, slumping or flow simulation on voxels: a C++ disaster. Voxels change
  only by edits and by per-cell material transforms. (The loosening rule is a bounded connectivity check after an edit,
  not a simulation.)
- Everything in the old spec's anti-goals that does not concern the Core still holds (no engine-repo edits, no names,
  art or layouts from an existing game, no single-player assumptions).

## Constraints

As in the solo-loop spec: Godot 4.7, Jolt, GDScript for the game, C++ only in the project's local copy of dk_voxel
(`addons/dk_voxel`, changes recorded in `ENGINE_VERSIONS.md`), 60 fps at 1080p on the M1 with dynamic resolution,
the measured engine limits (1,000 tracked pieces, 10 Hz chemistry), `BondServer.max_parts` 1,000.

Known issue the plan must fix: `game/world/keeper.gd` does not keep welded builds, so a build left far from every
player can fall through terrain without collision. Sprayed homes are terrain and unaffected, but a raft or glued
contraption left behind must survive the player's absence.

## Approaches

| | For | Against |
|---|---|---|
| **1. Rework in phases on this codebase (picked, user)** | Keeps the chemistry behaviours, hand, sprayer, climbing and generator that the design runs on; each phase ends playable | The Core touches 22 files; the balance bots are rewritten |
| 2. A throwaway spike first, then phases | Tests the "ruin poses questions" feeling before committing | Days of code thrown away; the playtest already says the foundation is solid |
| 3. Rewrite the game layer | Clean | Throws away the behaviours this design depends on |

Work happens on a new branch off `solo-loop` **(my call)**.

---

## The world

- **4× (user).** `WORLD_SCALE` stays 4. From the generator (approximate; the plan re-measures): skyline ruins stand
  about 48–100 m at the fringes up to about 320 m at ridge peaks, ruin clusters 140–220 m; floating islands hang
  168–344 m up; the spire stands 620–820 m; the nearest skyline ruin is about 300 m from the centre.
- **High places (user).** Floating islands and the spire are late-game places: hard to reach (flight, launch, a long
  climb), climbers cannot reach a floating island at all, and weather hits hardest up there. They hold the best
  rewards (see Places).

## The run

- **Length (user).** Five day–night cycles. Survive night 5: rescue at dawn 6, the run is won.
- **Clock (my calls).** Day 5:00, dusk 1:00, night 2:30, per cycle; about 42 minutes in all. Dusk is told by siren, sky
  and swell, as now. No on-screen timer.
- **Flood (user: scaled to 4×; numbers my calls).** It rises during each night and stays: 16, 20, 24, 28, 32 m on
  nights 1–5 (120 m total), more under a surge (see Weather). Fringe ruins (48–100 m) drown on nights 3–5, so moving
  house becomes a real decision. The flood's rise per night replaces the 4× spec's unscaled rise.
- **Start (my call).** Dawn, on a small timber slab of floating wreckage, with empty hands, near (≤ 200 m) ruins of
  clearly different heights and at least one other kind of place in sight. The first decision is the whole game's in
  little: climb the tall bare ruin, the short one by the ship, or stay on the water. The generator gets a spawn point
  kind for it. The fixed starter foundation pad is removed.
- **Going down (my calls).** Two downs per run; the second ends it. **By day**, you are out for 30 s, then wake on the
  nearest spot you can stand above the flood. **By night** (or dusk), you are out until dawn: the game skips ahead, the
  night's flood rise applies at once, and the night counts as survived. Either way everything you carried drops where
  you fell (floating or sinking by its material). A down costs one of only two, so it is never a cheap night.
  (`RunState.downs` stops resetting at dawn.)
- **End.** One screen with the seed, the night reached, and restart on the same seed or a new one (as now).

## Height: five rules

All five are approved **(user)**; the details are **my calls**.

1. **The flood takes everything below it, each night, for good.** Height is life, and it shrinks.
2. **Going down is free, going up costs.** Dropping, jumping into water and sliding down are cheap; climbing, hauling and
   building up are slow. This needs no new code: it is how the movement and the hand already behave. The sprayed stair
   you climb home by is also the stair climbers use at night.
3. **The best material is low and in particular places, and the flood takes it.** The ruins' own fabric is concrete,
   brick and rubble; loose steel, timber, glass and fuel lie where the places put them (see Places), often near the
   waterline. Tonight's flood drowns what is low. The high places are the exception: rich, and dangerous to reach.
4. **Mutants come out of the water nearest you, and climb.** On a raft, that is directly beneath you **(user)**; on a
   ruin, its waterline. Slick surfaces shed them.
5. **The world answers to a few rules, and a ruin is made of materials (user).** Falling, fire, water, cold, charge and
   wind act on materials as the existing Behaviours tables say. Anything that falls onto something hard hurts; deep
   water breaks every fall, for players and mutants alike **(user)**.

## Knowing the rules (user: knowledge is the only carry-over; never teach)

There is nothing to unlock and nothing explains. What this requires of every system:

- **Every state is visible** on the voxels, bodies and devices that hold it: wet darkens and shines, frost tints, hot
  glows, burning burns, charge sparks, slick reads as slick, worn tools look worn. Where a state is not yet drawn,
  drawing it is part of the phase that makes it matter. **(my call)**
- **Same cause, same result,** always, everywhere (unchanged from the solo-loop spec).
- **Mutants obey the rules in plain view.** A climber that slips off wet glass, burns on a timber floor or dies landing
  on a rubble footing is the only demonstration there is.
- **Seeds vary** the city, the places' contents, the weather order and the start, so what carries over is the rules,
  not a route.
- **Runs are cheap to restart** (the end screen's restart), since each death is a lesson.

## Strength: a material is as strong as its hardness

One rule, read everywhere **(my call, following the user's four sources of strength)**: whatever a material does by
force (dig, hit as a sprayed piece, cut as a tool head) it does at its **hardness**. The existing data already has it
(`hardness` in `city_materials.tres`; `dig_sphere(power)` takes cells whose hardness ≤ power).

**Hardness changes (my calls)** so that "weak" means what the user meant (dirt and the like):

| Hardness | Materials |
|---|---|
| ≤ 1 (weak) | rubble, char, sand, sludge, overgrowth, foliage, snow |
| 2 | timber, rubber, foam, ice, glass, fuel, broken concrete |
| 3 | concrete, brick, permafrost, moss stone, weathered stone |
| 4 | rusted steel, rock, cliff rock |
| 5 | steel |
| 255 | foundation (seabed) |

(Today rubble, char, foam, ice, glass, fuel and sludge sit at 0, and timber and rubber at 1; those are the changes.)

### Digging

- **The bare hand (user):** digs at power 1, slowly. `DigTool` repeat goes from 0.07 s to about 0.35 s, brush from 1.2
  to about 0.6 m. `TearTool` hold-to-tear on terrain is no longer a default ability; grabbing loose bodies stays.
- **A held tool or piece (user: all four sources):** digging with a tool in the active hand slot digs at the hardness of
  its head, faster than the bare hand, and wears it.
  1. **Borrowed strength.** Any loose voxel piece held in the hand is a tool, its head the material it is made of: a
     concrete chunk digs timber, a steel bar digs concrete. It wears away as it digs (its volume shrinks), as the
     existing borrowing rules have devices take their nature from the piece they touch.
  2. **Found tools,** by place (see Places): a hand tool of one material with a durable head that wears slowly. Tiers
     by place (my calls): a **timber mallet** (2) on islands, a **pry bar** (4, rusted steel) on ships and walls, a
     **steel pick** (5) at high places. They wear (my call: a pick lasts about two days of steady use).
  3. **The tear tool (user: rare):** cuts and tears slabs at power 5 like today's default, wears out (about 60 s of
     use, my call). One or two per seed, at high places.
  4. **Mutant drops (user):** a dead mutant sometimes (my call: 1 in 8) drops a tool, usually bad: worn, or of a weak
     head (a rubble club, a timber mallet nearly worn through), rarely a good one, as BotW enemies drop poor weapons.
- **Refining by the rules (user).** Turning weak material into strong, using elements, where you have set them up. It
  is material data, not recipes **(my calls)**: what exists already (rubble or sand, frosted → permafrost, 3, until it
  thaws; wet concrete, frosted → cracked to rubble; timber, burnt → char) plus two new transforms: **sand, melted → glass**
  (2), and **rusted steel, heated → steel** (5). A settler with a flame emitter, a steel plate and sand has a glass
  works; nothing in the game says so.
- **Chewers** chew at power 2; climbers chew at power 3, as now.

### Freeing material

Everything not dug is freed by the rules. What already does it: frost on wet concrete cracks it to rubble; thermal
shock cracks brittle material; fire turns timber to char; blasts dig; chewing digs. What this project adds:

- **The loosening rule (C++, `addons/dk_voxel`).** After any edit that removes solid from `VoxelWorld` (dig, blast,
  chew, burning out, melting), the solid cells in a bounded region around the edit (my call: a 6 m-radius box, tuned
  against the performance budget) are split into 6-connected components. Any component that touches neither the
  region's boundary nor the seabed nor hardness-255 foundation is cut out of the world and becomes a `VoxelFragment`
  that keeps its materials and per-cell state, and falls. So a steel beam whose timber was burnt away comes loose; a
  stair whose foot was blown falls; a whole skyscraper does not. The existing `connected_cells` and fragment-split code
  in `fragment_core.cpp` are the starting point. New fragments go through the existing per-second budget.
- **Burning removes.** Char burnt again burns out and crumbles away (removed), so fire can free what it held. If the
  engine already does this (`burn_out`), a test confirms it; if not, it is added. **(my call)**
- **The flood frees what floats.** As the flood rises over a night, floating materials (timber, foam, rubber) it covers
  near loaded ground are cut loose and float up as fragments and pieces, so by dawn a debris field of good, light
  material drifts on the new waterline, and a raft drifting through it gathers it. Implementation is the builder's,
  bounded by the piece budget. **(my call)**

**The pouch is unchanged** (120 pieces by material); you spray what is in it, so a sprayed tower is rubble unless
better material was freed.

### Why not stay weak (user: this is enough pressure)

Weak material is the free baseline (ladders, piles, quick repairs). Each strong material earns its place by doing
something weak cannot. All of it follows from the rules:

- **Climbable.** Rubble is rough: a rubble tower is a ladder for climbers too. Slick defences need glass, ice or wet steel.
- **Harmless.** A sprayed weak piece only pushes (see Fighting).
- **Floating is by weight, not strength (user).** Whether a material floats depends only on its density against water:
  timber, foam and rubber float; rubble, sand, concrete and steel sink. A raft must be light, whatever its strength,
  so the strong heavy materials and the floating light ones pull a raft builder two ways.
- **Chewed fast (new).** Chewing time per bite grows with hardness (my call, tuning: about 1 s at hardness ≤ 1, 3 s at
  2, 8 s at 3; steel is never chewed). With more mutants each night, a rubble fort that held night 1 is eaten by night 3.
- **Slumps to mud when wet (new).** Rubble and sand reaching high wetness become **sludge** (slick, weak); sludge that
  dries becomes rubble again. A per-cell material transform like the frost and burn transforms (a new
  `wetted_material` / dried-back pair in the material data), never flow. Rain wears a rubble build's climbable face
  into slick mud: it sheds climbers that night, and the player cannot climb it either.
- **A soft landing (new).** Fall damage scales with the hardness of what is landed on, for players and mutants alike
  (my call, tuning: ×0.3 at hardness ≤ 1, ×0.6 at 2, full at 3 and above; deep water still breaks any fall). A shove
  onto a rubble apron does not kill; a concrete or steel apron does.

## Building (user: mainly with the sprayer)

Homes, walls, stairs and skirts are sprayed, not glued. Sprayed pieces fuse into the city's `VoxelWorld`, so a sprayed
home is terrain: everything that acts on ruins (chewing, the flood, weather, the loosening rule) acts on it too, and
it needs no keeping while the player is away.

**Rafts are sprayed too (user):**
- **Onto a floating piece:** a sprayed piece that strikes a loose `VoxelFragment` fuses into that fragment's own
  voxels, so a raft grows from the start wreckage or any floating piece. Today the sprayer frees a piece that hits a
  rigid body, and `VoxelFragment` has `dig_sphere` but no `build_sphere`: the C++ work is an additive edit on the
  fragment's local grid, growing the grid when an edit reaches past its bounds, then re-deriving its mass, centre of
  mass and collision (`update_body`). An edit, not a simulation.
- **Onto water:** a sprayed piece that lands on open water makes a new `VoxelFragment` of its material where it lands,
  which then floats or sinks by its material (timber, foam, rubber float; rubble and steel sink). Further pieces fuse
  into it. Spraying rubble on water does nothing useful, as it should.
- A sprayed raft keeps the buoyancy, chemistry and per-cell states every fragment has, and devices are still glued onto
  it with the hand. Gluing stays for devices and contraptions.

## Devices and items

- **Element emitters are common (user):** flame emitter, chiller, shock emitter. A controlled element: aimed,
  sustained, hit to toggle, wearing out. Raw elements also come as **loose materials**: fuel drums, timber, ice, the
  water bucket. Raw is cheaper and spreads or melts on its own; knowledge tells which is enough.
- **Motion devices are less common (my call):** fan, balloon, spring, rocket, hover plate, cannon, time bomb, steering
  stick, stabilizer, trigger plate.
- **Tools:** see Strength. Tools take a hand slot like any item.
- **The wheel leaves the loot table (my call);** its code stays.
- Durability, borrowing rules and device states are unchanged from the solo-loop spec.
- The inventory is unchanged (2 hand slots, 4 pack slots, 120-piece pouch). There is no backpack find.

## Places

Each kind of place has its own pool, so a new kind of place yields new things and a second island yields more island
things **(approved; contents my calls)**. `Loot.deal` keeps its shape (crates and loose things at the generator's spawn
points) and deals from per-place pools instead of three tiers:

| Place (generator POI kind) | Loose material | Devices and tools |
|---|---|---|
| Islands | timber planks, foam, rubber, sand | flame emitter, bucket, balloon, fan, timber mallet |
| Ships | steel beams, rusted steel, fuel drums | flame and shock emitters, cannon, rocket, steering stick, pry bar |
| Walls | concrete slabs, ice blocks, glass panes | chiller, spring, time bomb, pry bar |
| Ruin clusters and skyline ruins | rubble, the odd timber | any emitter, stabilizer, trigger plate |
| Floating islands (high) | steel, glass | hover plate, rocket, balloon, steel pick, tear tool |
| Spire (high) | steel | steel pick, tear tool, any emitter |

Emitters appear at every kind of place, weighted toward the place's own element. Every seed still guarantees every
device at least once. Generator spawn points are added for the kinds that lack them (my call).

## The night

**Mutants (my calls, within the user's "kinds are not the main escalation"):**
- **Climbers,** every night, as now, except: they crawl at about 6 m/s (user: scaled with the 4× world; was 3), so a
  300 m ruin takes them about 50 s; they target only players and what blocks them; they come up out of the
  water nearest the player (directly beneath a player on a raft or in the water; at the waterline of the ruin a player
  is on otherwise), spread around it.
- **Chewers,** from night 2, few (≈10% of the night): slower climbers that chew without waiting (power 2, every
  second). They keep "one rubble stair" and "a timber fort" from being free answers.
- **Swimmers,** from night 2, few (≈10%): fast in water, never climb; they grab a player in the water, or the edge of a
  floating build, and pull down (a steady downward force). They keep "a lazy raft" from being a free answer.
- A player on a floating island is out of every mutant's reach; there, the weather is the night's threat.
- Counts grow by night (tuning): 40, 70, 100, 130, 160 over the night; at most 40 alive.
- **Kills pay.** A dead mutant bursts 2–4 fuel pieces into the world (`TerrainDebris`, fuel material), which float, go
  into the pouch when picked up, and can be sprayed (fuel sprayed on the approaches and lit). Sometimes it drops a
  tool (see Strength).
- Dawn: survivors retreat into the water, as now.

**Fighting:**
- **No throwing (my call, from the user's "throwing is a bad idea").** The hand no longer grabs mutants, and its throw
  is removed altogether; letting go stays, so dropping a slab still works.
- **The sprayer is a weapon (user).** A sprayed piece that strikes a mutant pushes it back, and harms it by the
  piece's hardness: weak pieces only push, strong ones deal tremendous damage **(user)**. My calls (tuning): damage per
  piece ≈ 0 at hardness ≤ 1, then rising steeply (2: 5, 3: 15, 4: 30, 5: 60; a climber has 30 health); push on every
  hit (≈4 m/s). The piece is used up. So steel is building stock, ammunition and tool heads at once, and every shot
  is a choice.
- **Shove (approved; details my calls):** a short melee push (reach ≈2.5 m, a cone ahead, cooldown ≈0.5 s) that unsticks
  a climber from its wall and pushes it outward (≈6 m/s). No damage itself; it kills only if the climber lands on
  something hard (a ledge, a rubble footing, a raft, a sprayed apron at the base). Water saves it **(user)**. Key
  binding is the builder's.
- **Climbers do not push the player.** The player's body no longer collides with mutants for physics; climbers still
  bite within reach. Falling mutants and falling objects still hurt as before.
- Everything else that kills (fire, charge, shattering when frozen, blasts, heavy things) is unchanged.

## Weather (user: the main escalation; visible on the horizon; harder the higher you are)

**(my calls on content and numbers.)** Night 1 is clear. Nights 2–5 each have weather, drawn from the seed; nights 4 and
5 may pair two. The front appears on one horizon at midday, distinct per weather in colour and shape, grows through the
afternoon, arrives at dusk, lasts the night, clears at dawn.

Every weather acts only through existing rules, on the loaded area around the player, and **scales with height
(user):** its strength grows with height above the flood (my call: ×1 at the waterline, ×2 at 150 m, ×3 at 300 m and
above); lightning always seeks the highest point.

| Weather | Through the rules | Tends to punish | Tends to reward |
|---|---|---|---|
| **Rain** | Sky-facing surfaces and exposed bodies gain wetness steadily | fire defences, climbing home | charged steel floors |
| **Thunderstorm** | Rain, and lightning every few seconds on the highest conductive point (steel, or anything wet) near the player: charge and heat | sleeping on high steel | lower, insulated places, rubber |
| **Wind** | A steady world wind (the `WindCone` rules, as a field): pushes light bodies and floating builds, fans fire downwind | an unanchored raft, flames upwind of you, high places | fire sent downwind, fans and balloons |
| **Cold snap** | Ambient temperature falls: wet cells frost (the frost rule) | rafts and wet climbs, high places | free ice skirts on any wet wall |
| **Heat** | Ambient temperature rises: drying, easier ignition | timber forts | burning the approaches |
| **Fog** | Short sight for the player and mutants; light carries | planning by sight | fire as beacon and lure |
| **Surge** | Tonight's flood rises half as much again | a barely tall ruin | rafts, high places |

Pairs are both at once (rain + cold is a frozen city; wind + heat a firestorm). Mutant numbers and the flood rise
escalate alongside.

## What is kept, changed and removed

- **Kept (user):** first person, climbing (slick cannot be climbed), the hand (carry, glue, rotate, shake loose), the
  sprayer, the inventory, voxel chemistry and all Behaviours, the city generator and its places, sky and look.
- **Changed:** flood rise and climber speed scaled to 4×; hardness values; digging power and speed; tear-on-terrain becomes the rare tear
  tool; tools; two new material transforms; loot by place; mutant targeting, spawning and drops; the sprayer hurts
  mutants; the run clock (5 cycles, rising flood per night); downs per run; the end conditions.
- **Removed:** the Core (`game/core/`), the Core rule, the support rule's Core clauses (the rule that the hand cannot lift
  you stays), the starter foundation pad, the hand's throw and grabbing mutants, the wheel from loot, the old balance
  bots' Core measures.

## Phases (user: each ends playable)

1. **The new run.** Remove the Core, its rules and the pad; 5 cycles with the per-night flood; the
   wreckage start; downs as above; mutants target the player and come up from the nearest water; the shove; the
   sprayer as a weapon; no throwing; climbers do not push the player; home builds survive the player's absence
   (`keeper.gd`).
2. **Strength.** Hardness changes; weak-only bare hand; digging with held pieces and tools; the tear tool; the
   loosening rule; burning out; the new transforms (glass, steel, mud); chewing by hardness; landing by hardness.
   Spraying rafts (see Building).
3. **Places.** Per-place pools with tools; common emitters; the flood frees floaters; kills drop fuel and tools.
4. **Weather.** Fronts on the horizon, the seven weathers, scaling with height.
5. **Chewers and swimmers.**

Each phase is played by hand before the next; findings go to `docs/playtests/`.

## Testing

Headless scripts in `tests/`, as now. New or changed:
- The run: five cycles, flood rises per night, rescue at dawn 6; a down by day wakes after 30 s above the flood; a down
  by night skips to dawn with the rise applied; the second down in a run ends it.
- Spawning: with a player on a raft, climbers come up within a few metres beneath; on a ruin, at its waterline.
- The shove frees a clinging climber; one shoved onto a rubble footing from 30 m dies, one shoved into deep water lives.
- A sprayed rubble piece pushes a climber and does not hurt it; a steel piece kills it in one hit.
- Climbers never displace the player.
- Rafts: a timber piece sprayed on water floats; a rubble one sinks; timber sprayed onto a floating fragment joins it,
  grows its grid past the old bounds, and raises its buoyant volume.
- Weak material: a climber chews rubble faster than concrete and never steel; wet rubble turns to sludge and back when
  dry; a climber shoved onto rubble lives where one shoved onto concrete dies.
- Digging: the bare hand digs rubble and not timber; a held concrete chunk digs timber and wears; a steel bar digs
  concrete; the tear tool digs steel and wears out.
- Transforms: melted sand becomes glass; heated rusted steel becomes steel.
- The loosening rule: a beam held only by timber falls when the timber burns out; a cut stair falls; a cut ledge on a
  tall ruin falls without the ruin falling; nothing anchored to the seabed comes loose; the budget holds.
- Flood: floaters under the new waterline come loose; concrete does not.
- Weather: each weather changes the states it should and nothing else; strength grows with height; a front is visible
  from midday.
- Loot: each place deals only from its pool; every device appears at least once per seed; mutants drop tools at about
  the set rate, mostly weak or worn.
- A home build left while the player is 300 m away is still there on return.
- Balance bots are rewritten around a player's survival, e.g. a do-nothing bot on a ruin dies by night 2, a bot that
  sprays a slick skirt and sits high outlives it. Feel and "no ideal way" are judged by the creator's playtests.
- The pair sweep and Behaviours tests keep passing.

## Left to the builder

All numbers marked as tuning; key bindings; how weather fronts look; how fog is drawn; how tools and wear look; the
shape of the debris field; file structure inside `game/`; which existing tests are deleted or rewritten with the Core.
