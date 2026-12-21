# Remove Climbing and Auto-Mantle: Implementation Design

Removes wall-climbing and ledge mantling from the design docs and the game. After this change the only ways up
are jumping, sprayed construction, and elemental/physical launches.

## Intent & Why

The creator decided climbing and auto-mantling should not exist in **Flooded City Tower**. Vertical progress must
always be paid for with tank stock, chemistry setup, or launch risk. The GDD's "Triangle Rule" (Climb × Build ×
Chemistry) is reframed around the remaining routes: **Build × Chemistry/Launch**.

## Goals

- No wall-climbing and no auto-mantle anywhere in the game or its design docs.
- The design stays coherent: the Triangle Rule, POI competing approaches, material tables, weather fronts,
  relics, HUD, and balancing all read correctly without climbing.
- All existing tests pass with climbing/mantle tests deleted (not skipped), and one new assertion proves the
  removal (walking and jumping into a 2 m wall never climbs or mantles it).

## Non-Goals

- No replacement free vertical movement (no grapple, ladders, jump-pads-as-base-kit, etc.).
- No terrain regeneration: `addons/dk_voxel/src/terrain/city_terrain.cpp` is untouched. Its existing stepped
  outcrops and ledges become jump terraces and build anchors; comments there are left as is.
- Historical material (`docs/design-docs/research/`, `docs/playtests/`, earlier
  `docs/superpowers/specs|plans/`, `docs/loop-references.md`, `benchmarks/`) is not edited.
- No new gameplay systems, relics, or tuning changes beyond removing climbing.

## Constraints

- Jump/sprint/swim/fall/rubber-bounce/geyser/blast/recoil behavior stays exactly as it is today.
- The `dive` input action stays: `game/debug/creative.gd` uses it for fly-down and tests exercise it against
  swimmers. `Player.intent` keeps its `"dive"` key; player logic simply ignores it.
- Never break the zero-mode controls: Siphon (primary hold), Spray (secondary hold, tap = pulse), Interact.
- Follow the existing companion-doc authority order: `balancing-and-pacing.md` > system companion > GDD.

## Approaches

- **A. Pure removal, reframed docs (picked).** Delete climbing and mantling from code and all seven design docs;
  rewrite the Triangle Rule and POI approaches around Build × Chemistry/Launch; delete the Footing Spray relic.
  Trades losing one design pillar for a simpler, honest design.
- **B. Remove code only, leave docs.** Rejected: the docs are the source of truth and would contradict the
  build (and every companion doc describes climbing rules).
- **C. Replace climbing with another free vertical verb.** Rejected: the creator wants all vertical ascent to be
  paid for, not a renamed climbing mechanic.

## Decisions

### Movement (creator-decided)

- **Removed:** wall-climb state, auto-latch, climb grip budget/refill/sprint drain, wall-jump, dive drop-off,
  wall-riding, hands-busy gate, auto-mantle of 1.5 m ledges.
- **Kept:** walk (`5.0 m/s`), sprint (`8.0 m/s`), jump (`9.0 m/s` velocity, `24 m/s²` gravity → ~1.7 m hop),
  surface-swim (`3.5 m/s`), fall damage, rubber bounce, elemental launches, spray recoil.
- Walls higher than a jump are sheer obstacles: solve with sprayed stairs/ledges/bridges/ramps, an elemental
  launch, or a found stepped jump route.

### The Triangle Rule, reframed

The GDD's three competing routes become **Build × Chemistry/Launch** (heading may say "Vertical Routes" or
similar):

1. **Build:** spend tank stock on permanent sprayed routes (stairs, shelves, bridges, ramps, bounce pads) — works
   on any face and in any weather; leaves routes for teammates.
2. **Chemistry / Launch:** turn live elements or scarce stock into ascent or vault — Steam Geysers, Oil
   blast-jumps, Charged Rubber catapults, Frost sea-ice bridges, spray-recoil boosts (`Backdraft`, `Jet`,
   `Skyhook Recoil`).
3. **Terrain / Physics:** read ruins for free routes — stepped rubble/balcony ledges within jump height (~1.5 m
   hops), walkable broken skybridges, undercutting/burning rigging to drop caches, magnet pulls.

GDD §3.1 is rewritten from "Movement & Constrained Climbing (The Triangle Rule)" to movement + this reframing.
"Hands Busy" and "Surface & Weather Shedding" constraints disappear (there is no cling state; hands are always
free). Wet/oiled/frosted slickness stays in the design only for what it already does: slick sludge/slopes, charge
conduction, frost-cracking concrete, oil's slide ramp.

### Relics

- Delete **Footing Spray** (`game/relics/footing_spray_relic.gd` + `.uid`, its `Relics.ALL` entry, its
  `test_relics.gd` metadata and effect tests).
- Catalog is now **37 relics**: Common tier 11, Uncommon 12, Rare 8, Chaotic 6. Renumber the catalog rows 1–37
  sequentially in `docs/design-docs/relics.md`; update "38" counts to "37" in the GDD §10, `relics.md`, and
  `tests/test_relics.gd` (ids count, all-held count, 100-spray count).
- `relics.md` §6 delta wording: relic script count adjusts from 27 remaining to 26 (37 total).
- Other relic text edits: `Wide Coat` "grips icy walls" → coats icy faces/ramps; `Slick Surge` "unclimbable
  slides" → "slick slides"; intro "4–5 relics bridge building/elements ↔ climbing/movement" → movement/launch.

### Materials & code removals

- `game/materials/mat_rules.gd`: delete `CLIMBABLE` and `climbable()`.
- `game/world/surface.gd`: delete `is_slick()` (its only consumers were climbing and tests); update comments
  mentioning climbers/climbing.
- `game/player/player.gd`: delete `CLIMB` from the state enum (`{ WALK, SWIM, DEAD }`), the climb/mantle
  constants (`CLIMB_SPEED`, `CLIMB_SPRINT_SPEED`, `GRIP`, `SPRINT_DRAIN`, `GRIP_DELAY`, `GRIP_REFILL`,
  `OVERHANG_Y`, `CLIMB_NORMAL_MAX_Y`, `WALL_JUMP_UP`, `WALL_JUMP_OUT`, `RELATCH_COOLDOWN`, `MANTLE`, `REACH`),
  and state (`grip`, `_floor_time`, `_wall*`, `_relatch_cd`, `_jump_was`, `_ray`); delete `hands_free()`,
  `_try_latch()`, `_wall_ahead()`, `_try_mantle()`, `_climbable_normal()`, `_refill_grip()`, `_try_climb()`,
  `_set_wall()`, `_probe_climb_wall()`, `_climb()`, `release_climb()`, `_carry()`. `_physics_process` always
  resolves `SWIM`/`WALK` and calls `sprayer.step(dt, siphon, spray)` directly; `floor_contact()` drops the
  `CLIMB` branch; `_walk()`/`_swim()` drop `_try_latch()`. Keep `_probe`/`_probe_result` (standing-floor probe),
  `CHEST`, `SWIM_DEPTH`, `peak_y`, all jump/fall/rubber logic.
- `game/behaviours/geyser.gd`: delete `p.release_climb()`.
- `game/behaviours/blast.gd`, `game/run/storm_debris.gd`: delete the `if p.state == Player.CLIMB` blocks.
- `game/ui/hud.gd`: delete the `GripArc` class, `_grip_arc`, `_update_grip()` and its call sites, and the
  "climb grip arc" from the doc comment.
- `game/player/siphon_sprayer.gd`: no logic change; adjust the `siphoning`/`spraying` doc comments that mention
  "hands are free".
- `game/behaviours/chem_body.gd`: update the comment referencing `Surface.is_slick`.

### Tests

- `test_player.gd`: delete the surfaces/slick, mantling, climbing, moving-wall, and grip-burst/hands-busy sections
  (and the `highest()` climb helper). Keep riding, water, falls, rubber, spray-mark, deep-water tests. Add one
  check: holding forward + jump into a 2 m brick wall never raises the player over it and never leaves `WALK`
  (replacing the old "a 2 m wall is climbed" case).
- `test_materials.gd`: delete the `climbable` and `is_slick` checks; keep size coverage via `FALL_TIER` and
  `SCARCITY`.
- `test_oil.gd`: delete the `is_slick` check and the two `_try_climb` grip assertions (keep oil smear/decay).
- `test_frost.gd`: delete the `is_slick` assertion.
- `test_elements.gd`: delete the climber-released-by-geyser block (keep geyser launch tests).
- `test_siphon_spray.gd`: delete the "hands busy while climbing" section.
- `test_hud.gd`: delete `GripArc` presence/visibility checks; `get_child_count()` expectation drops by one
  (10 → 9) and its message is updated.
- `test_relics.gd`: delete `footing_spray` catalog/effect tests; update 38 → 37 counts.

### Design docs rewordings

All seven docs in `docs/design-docs/` (GDD + six companions) are edited. Standing replacements:
- Delete climbing/mantling rules, numbers, HUD gauge, audio/visual tells, and metadata (`climbable_dry`).
- Delete the "Climb (Dry)" column and "Climbable (Dry)" definition in `elements-and-materials.md`; keep other
  material traits.
- Reword "climbable/sheds climbing/unclimbable/wet climbs/mid-air climbs/emergency climb-out" to the remaining
  mechanics (slick footing/slopes, wet bodies, exposed runners, sprayed stairs/launches, ascent).
- Remove "6–8 m climb burst" from scale/elevation rationale; keep `14–22 m` elemental launches and Day-3
  submergence.

Per-doc specifics:
- **GDD:** §1 overview verbs ("sculpt, launch, improvise, and scramble"; multiplicative engine "Building ×
  Vertical Launch × Materials × ..."); §2 Goals "Competing traversal routes"; §2 Anti-Goal replaces "Climbing
  dominating building" with a no-free-vertical-traversal rule; §3 title & §3.1 rewrite; §3.4 controls; §4.1 Day
  sentence; §4.2 "climbing stamina micromanagement" wording; §4.3 Rule 2; §5.1 & §5.2 tables; §6.2 POI table
  header and rows; §10 companion summaries (37 relics, drop climbability/surface grip feedback, new balance
  bullet wording).
- **POI table/blueprints (`GDD §6.2`, `archipelago-and-pois.md` §4):** every "Climb" bullet and geometry line
  becomes a non-climbing approach:
  - Sunken Islands: stepped rubble/sand backside terraces within jump height (~1.5 m risers) as a zero-tank
    terrain route; pillars stay `9–11 m` (too tall to jump).
  - Smoldering Freighters: hull geometry is steep/slick wet rusted steel; no climb claims; existing
    Steam/Build/Blast approaches stand.
  - Skyline Ruin Clusters: "Terrain (Jump Route)" replaces "Climb (Triangle Detour)" — read stepped broken
    balconies, tilted slabs, and rubble terraces within jump height; smooth collars/balconies stay `9–12 m`
    apart (far beyond a jump).
  - Fractured Seawalls: "Build + Climb Hybrid" → sprayed `Foam` switchback stairs/shelves up the sheer facade
    (plus existing Frost/Fire and spiral-ramp approaches).
  - Floating Islands: geometry says no ledge within jump height / no ground approach.
  - Beacon Spire: "Build + Climb" → "Build + Launch" (sprayed anchor ledges/switchbacks + blasts + recoil
    rockets).
- **`elements-and-materials.md`:** §3 Water/Oil matrix cells, §4.1 trade-off, §4.3 "climbable/shelter
  structure", §5 definition/table/column, §8 delta 7 metadata list.
- **`weather-and-nights.md`:** drop "climbing" from Shelter-Rewarding punishment lists, Storm Debris knockback,
  Cyclone lull/climbs, Surge approach wording, Thunderstorm Downpour baseline, Downpour modifier row (keep soak,
  sludge, extinguish, Cold Snap/Cyclone amplification; + Surge wording becomes slick Sludge forcing sprayed
  stairs/launches), swimmer-damage "climb-out".
- **`relics.md`:** as above under Relics.
- **`archipelago-and-pois.md`:** intro `Build × Chemistry/Launch`, §1 scale rationale, §4 preamble (sprayed
  construction + `14–22 m` launches + 6-connected loosening + 5×5 chemistry), §4.1–4.6 geometry/approaches.
- **`balancing-and-pacing.md`:** intro & §2 title/paragraph; §2.1 movement table drops climb/sprint-climb/grip
  burst/grip recovery/hands-busy/shedding rows and states jump ~1.7 m with no climb or mantle; "No Deep Diving"
  row drops "dive key lets go of a wall"; §6 delta 2 describes movement without climb; delta 4 drops `grip`
  from per-Player state.
- **`world-readability.md`:** drop Climb Grip Arc row; Reword Surge "climb out!" → "get out!"; §5 heading and
  §5.1 rewritten as surface-state readability (wet sheen, oiled film, frosted glaze, slick ice/glass ramps) with
  hand-scrape rejection deleted; §7 delta 2 drops grip arc; delta 5 drops hand-scrape SFX.

## What's Left to the Builder

- Exact prose wording of the rewritten GDD §3.1, Triangle Rule paragraphs, and each POI approach, following the
  decisions above.
- Order of edits and whether to land as one commit or several; keep tests green at every commit.
- Confirm no leftover references remain (`grep -rni "climb\|mantle\|grip\|slick" game tests docs/design-docs/*.md`)
  except intentional words (e.g. "sparks climbing" in Thunderstorm visuals, `dive` comments, historical docs).
