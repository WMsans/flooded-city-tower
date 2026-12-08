# Four reference games for the solo-loop redesign

Written 2026-12-07 after the first hand playtest of the solo loop. That playtest found six problems:

1. Items are sparse, some are useless at sea (the wheel), and every resource is an item.
2. Everything breaks easily, so good tower material is trivial to get. Digging is the only way to get building material.
3. Points of interest pull the player outward, but they cannot get back before night.
4. Every place gives the same items, so the game gets boring.
5. A day's haul is too small to hold the night.
6. Fighting is bad: throwing is a poor attack, and climbers push the player around.

This document records how four games handle the same problems, as material for the redesign. It does not propose
the redesign. Each fact carries its source: **[web]** a guide or wiki (listed per section), **[mem]** recalled and
not checked against a source this session (verify before building on it). Guides disagree on numbers, because
99 Nights and PEAK patch often; treat numbers as orders of magnitude.

---

## 1. 99 Nights in the Forest (Roblox, 2025): the loop to copy

Developers Alec Kieft, Cameron Angland and Matthew Hufton. Peak of 14.2 million concurrent players, 26 billion
visits by April 2026 **[web: Wikipedia, List of Roblox games]**.

### The loop

```
        ┌──────────── day: leave the light ────────────┐
        │  chop trees · loot chests · kill animals ·    │
        │  pick up junk · find kids' caves              │
        ▼                                               │
  carry it home (sack, drag) ──► CAMPFIRE ◄── fuel: log, coal, fuel canister
                                    │
               ┌────────────────────┼──────────────────────┐
               ▼                    ▼                      ▼
        fire levels up        GRINDER: junk → scrap   PELT TRADER: pelts → tools
        fog pulls back        BENCH: wood+scrap →     (better axe, bigger sack,
        bigger safe ring      beds, traps, walls,      flashlight, guns)
        stronger animals      farm, radar, ammo
        and better chests
        come into reach
               └──────────── night: stay in the light ─────────┘
                   the Deer (or Owl/Ram) hunts anyone outside it;
                   every few nights cultists raid the camp
```

Goal: survive 99 days **[web: Pixel Twelve]**. Rescuing the four lost children shortens the count: after one
rescue each night advances the counter by 2, after two by 3 **[web: Pixel Twelve missing-kids guide]**. Beds add
+1 day when slept in **[web: Beebom, Gamezebo]**.

### Mechanics in detail

**Campfire.** The single sink of the game. **[web: Pixel Twelve campfire guide]**
- Fed by dragging a log, coal or fuel canister onto the pile; food, saplings and scrap are not fuel.
- Shows a level and a bar out of 100. Each level needs more fuel per point, and the amount scales with party size.
  Six levels; level 6 still burns down and must be refuelled.
- Rain and blizzard burn it faster; higher levels resist weather better.
- Each level pushes the fog back and opens more forest. Fully upgraded, the whole map is revealed
  **[web: Pixel Twelve beginner guide]**.
- It is not a wall: cultists walk into camp, and an animal you attack follows you in.
- Torches (bench 3) extend the safe zone.

**Level-gated content.** What lies in each ring is tied to the fire's level **[web: Pocket Tactics, Pixel Twelve]**:
alpha wolves in the forest at fire 3–5, bears at 3+ and 5+; the four children's caves are revealed at fire 2–3
(Dino, guarded by 5 wolves), 4–5 (Kraken, alpha wolves), 5–6 (Squid, 2 bears), 6 (Koala, 6 bears). The last
guardian drops the key, the child is carried home in the sack, and gets a tent in camp. Cave locations change per run.

**Materials: three bulk kinds, everything else is a delivery.**
- **Wood**: chop thin trees with the axe (thick trees and saplings give nothing), or take log piles. Replant
  saplings by camp **[web: Pixel Twelve]**. Logs are both fuel and crafting stock: one material, two sinks, a
  constant choice.
- **Scrap**: every piece of metal junk goes into the grinder (sheet metal, old radios, bolts, broken fans, metal
  chairs); bigger junk gives more (a fan with two bolt icons gives 3) **[web: Beebom, ofzenandcomputing]**. There is no
  useless junk: anything metal is scrap.
- **Gems**: cultist gems (from cultists, the last of a raid always drops one) and the Gem of the Forest (final raid
  or stronghold) gate bench tiers 4 and 5 **[web: Pocket Tactics, Beebom]**.
- Everything else: **food** (morsels, steaks, carrots, berries), **pelts** (wolf, alpha wolf, bear, fox, polar
  bear) for the trader and workshop, **ammo** from cultists or the ammo crate, **keys** from guardians.

**Carrying.** Items are physical objects in the world. A loose log is dragged with the mouse onto the fire. The
**sack** stores items, unstored last-in-first-out with F; a fallen teammate or a rescued child also rides in it
**[web: Pixel Twelve]**. Capacity is a progression axis: the Good Sack is a first trade at the Pelt Trader, the
Scavenger class adds +2 slots **[web: Pixel Twelve, Gamezebo]**.

**Crafting bench** (costs per Beebom; Gamezebo differs slightly): **[web: Beebom, Gamezebo, ofzenandcomputing]**

| Tier | Upgrade cost | Unlocks |
|---|---|---|
| 1 | start | map, old bed (+1 day), bunny trap |
| 2 | 5 wood, 1 scrap | sundial, farm plot, regular bed, compass, rain storage, shelf, freezer, log wall, bear trap |
| 3 | 15 wood, 10 scrap | crock pot, good bed, radar, boost pad, biofuel processor, torch, lightning rod |
| 4 | 30 wood, 20 scrap, 2 cultist gems | ammo crate (scrap → ammo), giant bed, oil drill, teleporters |
| 5 | 50 wood, 50 scrap, Gem of the Forest | respawn capsule, temporal accelerometer (skip a night), weather machine |

Note the escalation: tier 2 is almost free (first minutes), tier 3 needs a real day, tier 4 needs a fight.

**Other sinks.** Pelt Trader (arrives day 2): bunny foot → good axe / good sack / old flashlight; wolf pelts → spear,
then revolver; alpha wolf pelts → rifle **[web: Pixel Twelve, Gamezebo]**. Tool workshop (an anvil across three floors
of a building guarded by cultists): bandages, chainsaw, helmets, riot shield, shotgun, from pelts, gems, tusks,
shells and scrap **[web: Beebom]**.

**Chests.** Common, Good, Gold, Ruby, Legendary. Good: spear, revolver. Gold: morningstar, strong axe, rifle. Ruby:
chainsaw, shotgun, kunai **[web: Gamezebo]**. Rarer chests lie farther out [mem], so distance pays in quality, not
in more of the same.

**Night threats.** **[web: Pocket Tactics]**
- **The Deer**: immortal; hunts players who wander too far from the fire; damage 25+ and speed 35+, rising with the
  day count; a flashlight stuns it, the fire's light is safe. Some nights the **Owl** (stay still or it chases) or
  the **Ram** (winds up, charges, flattens trees) takes its place. The night monster is about *where you are*, not
  about the camp.
- **Cultists**: melee, crossbow and juggernaut variants. Raids on camp from day 4, roughly every few nights,
  announced by a red bar. Drops: ammo, mossy coin, gems.
- **Animals** scale with the ring: wolf 75 HP, alpha wolf 125, bear 300, polar bear 500, mammoth 800 (neutral until
  hit). Every kill drops food and usually a pelt.
- Events add variety: aliens on night 2 (crashed UFOs, a mothership dungeon), meteor craters, a frog cave, a bat cave
  with shadow cultists.

**Combat.** Melee (old axe → good → strong axe, spear, morningstar, chainsaw, katana) and guns (revolver 6, rifle 1,
shotgun 4) with scarce ammo **[web: Gamezebo]**. A guide warns not to spend ammo on what you should evade
**[web: Pixel Twelve]**. Fighting is a resource decision: kills pay pelts, food and gems; the Deer cannot be killed.

**Meta.** Classes bought with diamonds, three perk levels each, change the starting kit: Ranger starts with a
revolver, 18 ammo and flashlight; Lumberjack with a good axe; Blacksmith gets extra scrap from the grinder; Medic
revives 5× faster **[web: Gamezebo class tier list]**. Each run plays differently from minute one.

### Why it works

1. **One centre, everything flows back to it.** Fire, bench, grinder, trader and the kids' tents sit in one clearing.
   Every trip ends there, so "what do I do with this" always has an answer.
2. **Few bulk materials with several sinks.** Wood is fuel *and* stock. Every metal thing is scrap. The player never
   holds a useless object; the question is only *which* sink.
3. **The safe zone is the progress bar, and it is visible.** A level-up pushes the fog back: the reward is space.
   The same act (feeding the fire) buys safety at night, new ground by day and harder content.
4. **Distance is tiered by the fire, so trips are planned.** Each ring has its own animals, chests and a child.
   The player knows how far "too far" is, and why going there is worth it.
5. **Night punishes position, not base strength.** The Deer hunts the player outside the light. The camp is safe
   unless you neglect the fire or a raid comes. Failure is gradual: a weak fire means a small ring, not an instant loss.
6. **Many short parallel goals.** Next fire level, next bench tier, next trader request, next child, a bigger sack,
   a better axe. At any moment several are a single trip away.
7. **Combat is ordinary melee and guns, and every fight pays.** Pelts, food, gems and keys come from fighting, so
   fights are worth choosing, and evading the unkillable Deer is its own skill.
8. **Co-op splits roles naturally**: one chops, one hunts, one explores, one tends fire. No code assigns them.

---

## 2. PEAK (Aggro Crab and Landfall, 2025): level, items and multiplayer

All facts below are **[web: peak.wiki.gg]** pages How to play, Stamina bar, Items, Locations, Luggage, Campfire,
Ascents, Badges and Scout (ghost) unless marked.

### The loop

Crash on an island; climb to the summit; light a flare there for the helicopter. No base, no return trip.
Biomes stack vertically, separated by campfires. 1–4 players.

### Level design

- **Seed.** The island, its biomes and hazards change every 24 hours (17:00 UTC), the same for everyone; food and
  luggage contents change per expedition. A shared daily map gives players something to compare.
- **Biome sequence.** Shore → Tropics *or* Roots → Alpine *or* Mesa → Caldera+Kiln *or* Gloom+Citadel → Peak. Each
  slot has two variants that rotate. Each biome has its own hazard verb: urchins and jellyfish; bees and poison
  shrooms; spores and wind; blizzard cold and geysers; sun heat, cacti and scorpions; rising lava; drowsy fog;
  arrow traps.
- **Campfires as gates.** A fog wall closes the next biome until the campfire at the top of the current one is lit.
  Lighting needs **every living player within 19.2 m**: the game forces the group back together once per biome.
  Lighting heals 20 injury, gives each player +25 bonus stamina, stops hunger, spawns a marshmallow or hot dog per
  player and a backpack, and autosaves.
- **Direction is never in doubt.** The peak is always up and almost always visible. The freedom is *which route*
  up the face, not *where to go*.

### The stamina bar: one currency

- 100 points; climbing, sprinting (5/s) and jumping (5) spend it; it refills at 20/s once grounded.
- Every affliction **occupies the bar from the right**: hunger (+0.05/s), injury (falls), poison, spores, cold, heat,
  drowsy, curse, weight (carried items), thorns. If afflictions fill it, the scout passes out.
- So every hazard, every item and every food reads in the same unit: *how much climb do I have left*. Weight is an
  affliction too: carrying more literally shortens your climb.
- Most afflictions decay over time (poison after 30 s, drowsy after 10 s); injury, hunger and curse need items.
  Cold and heat cancel each other.

### Items

- **3 hand slots + a backpack of 4**, found at the crash and by campfires. A friend can open your backpack.
  Slots never upgrade: scarcity is fixed.
- **Luggage** sits at fixed places; contents are rolled when opened, from a pool that depends on the biome
  (Heat Packs in Alpine). Types: regular (1, sometimes 2 items), big, explorer's (climbing gear), ancient (one
  mystical item, costs 20 injury to open), clown (six items, mostly balloons and banana peels).
- **Items are verbs, not stats.** Rope spool (a 10 m climbable rope), piton (a resting hold), chain launcher (a
  climbable chain between two points), magic bean (a 10 m vine), balloons (−18% gravity each, six fly), anti-rope
  (rope that rises), checkpoint flag, glider, jetpack, scout cannon. Each opens a route the group could not take.
- **Cures** answer one affliction each (bandage 30 injury, antidote, heat pack 360 cold, sports drink 200 heat).
- **Gambles**: shroomberries (red/yellow good, green bad, purple random), Pandora's lunchbox (random statuses),
  Napberry (full meal but 100 drowsy). Cooking at a campfire changes what most things do. These make stories.
- 134 items in all; each appears rarely enough to feel found.

### Multiplayer

- Physical help is the core co-op: right-click extends a hand to pull a friend up; a crouched scout is a step stool
  for another's jump; an unconscious scout can be carried in the backpack slot, which stops their death timer.
- Passing out drops everything except the worn backpack. A 60 s timer runs; most afflictions decay, so friends
  can simply wait or heal. Dead scouts become ghosts who can still talk; an ancient statue (adds curse) or a scout
  effigy revives them.
- Some items work only with others: Bugle of Friendship (infinite stamina nearby), scout effigy, blowgun, cursed skull
  (kills the holder, +50 stamina to others).
- Proximity voice with echo; pings; emotes that can make you fall.
- **Ascents** add one rule each (double fall damage, faster hunger, heavier items, no flares at the peak, cold
  nights, +40% stamina use, starting curse). Each cleared ascent unlocks the next, and a sash.
- 64 badges, each a cosmetic, many for odd play (open 15 luggage, escape without fall damage, revive 3 friends).

### Why it works

1. **One bar for everything** makes every choice legible: eat, carry, cure, climb all trade in the same unit.
2. **Items are verbs.** A rope or a balloon changes *where you can go*. Nothing is "+5 damage".
3. **Biome identity is a hazard and a loot pool**, so each band of the mountain plays differently and yields different
   things. Variety comes from the place, not the item count.
4. **Regroup points are forced** (campfire needs everyone), so co-op cannot drift apart; between them it is free.
5. **No way back is needed.** Progress and checkpoint move with the players.
6. **Failure is soft and social**: unconscious, carried, waited on, revived. Losing a friend is a story, not a reload.
7. **Physics comedy** (falls, slips, the wrong mushroom) is a feature: it is what players share.

---

## 3. Raft (Redbeet Interactive, 2018 EA, 2022 1.0): sailing and building

Sources **[web: Wikipedia, Raft (video game)]**, **[web: Steam store page]**, **[web: Steam thread "Raft Construction
-- Game Mechanics"]**. The wikis refused automated reads, so many details below are **[mem]**.

### The loop

```
  debris stream (planks, plastic, palm leaves, barrels) drifts past
        │  hook it in (later: collection nets do it passively)
        ▼
  RAFT = base = vehicle ──► expand foundations · craft · purify water · cook · farm
        │  sail / anchor / engine
        ▼
  islands come into view ──► anchor, go ashore and dive the reef
        │                    (trees, fruit, animals; ores, clay, sand, scrap underwater)
        ▼
  new material ─► research table ─► new blueprints ─► better gear and raft
        │
  receiver + antennas ─► story island coordinates ─► larger destinations, new tiers
```

### Mechanics in detail

- **Income comes to you.** The raft sits in a stream of floating debris; the hook is thrown and reeled to catch it.
  Planks, palm leaves and plastic are the bulk materials **[web: Wikipedia]**; barrels hold mixed loot **[mem]**.
  Collection nets on the raft's edge catch debris passively **[web: Wikipedia]**. The first hook is a quick timing
  skill; nets automate it later. The debris field drifts with the wind around the raft, about 26 tiles wide by one
  player's test **[web: Steam thread]**.
- **The raft is base and vehicle.** "Always pushed by a directional wind", steered with sails, paddles, anchors,
  engines and a steering wheel **[web: Wikipedia]**. Early on you drift; later you choose. Control of travel is
  itself a progression.
- **Islands pass by.** Small and large islands appear occasionally **[web: Wikipedia]**. You drift past them unless
  you anchor **[mem]**: every island is a short window and a decision. Surface: trees, fruit, flowers for paint,
  animals (cluckers, goats, llamas, bees to farm). Reef: metal and copper ore, clay, sand, scrap **[web: Wikipedia; ore
  names mem]**. Diving costs breath **[mem]**.
- **The shark.** Circles the raft, attacks swimmers and bites foundations **[web: Wikipedia]**. It was added because
  prototype players jumped in to grab debris; it gave the raft a physical threat and made reef dives tense
  **[web: Wikipedia, development]**. Fought with spear or bow; shark bait distracts it **[mem]**; armoured foundations
  became untargetable in Update 8 because "Bruce is annoying in late game" **[web: Steam thread quoting the patch
  note]**. It is a constant, low tax on the base and a risk on every dive.
- **Research table.** Put a new material on it to learn the recipes that use it **[web: Wikipedia]**. Finding a
  new material is progress in itself; exploration feeds the tech tree directly.
- **Processing chains.** Ore → smelter → ingot **[web: Wikipedia]**; sea water → purifier; raw → grill. Simple
  stations, each a reason to come back to the raft.
- **Receiver.** Built with a battery and antennas; shows nearby land as dots; a four-digit code from a note steers
  you to the next story island **[web: Wikipedia]**. Story islands (a radio tower, a cruise ship, a floating city,
  and more) take several in-game days, hold notes and new materials, and lead to the ending
  **[web: Wikipedia]**. Order (Radio Tower, Vasagatan, Balboa, Caravan Town, Tangaroa, Varuna Point, Temperance,
  Utopia) is **[mem]**.
- **Survival meters.** Hunger and thirst; health drains when either is empty. Co-op up to 10; a teammate revives
  you, else you respawn and lose part of your inventory **[web: Wikipedia]**.
- The designers' stated intent: the game "keeps them trapped on their small raft for most of the game"
  **[web: Wikipedia, quoting a 2019 Gamasutra interview]**.

### The Wind Waker feeling

What produces it, by this reading: an empty horizon on which a shape appears; the choice to turn toward it; the
crossing, which is short and slightly dangerous; the arrival. Raft adds that the crossing is not dead time: you are
on your base, hooking, cooking, building while you sail. And distance always feels bridgeable, because your home
comes with you.

### Why it works

1. **The base moves**, so "get back before dark" does not exist. Home is wherever you are.
2. **Baseline income needs no travel** (debris), so the player never ends a day empty-handed. Trips are for
   *new kinds* of material, not more of the same.
3. **Few bulk materials** (plank, plastic, palm leaf, scrap, later metal) feed everything. Building is snapping
   simple foundations, floors, walls: the expression is in layout, not in object variety.
4. **One persistent threat (the shark) taxes the base and every swim**, giving building a reason (reinforce the
   edge) and giving trips a cost, without a siege.
5. **Discovery is the tech tree**: a new material on the research table is new recipes.
6. **Passing windows** (islands drift by) create urgency without a clock.

---

## 4. Breath of the Wild (Nintendo, 2017): level design

Sources **[web]**: Matt Walker's translation of the CEDEC 2017 field talk by Hidemaro Fujibayashi and Makoto Yonezu
([gist](https://gist.github.com/idbrii/e39fe96279aa1670319bfa521d907399)); GMTK, "How Nintendo Solved Zelda's Open
World Problem"; Nic Phan, "Gravity to go forward" (Game Developer); Robert Yang, "Open world level design: spatial"
(Radiator blog); "5 design lessons" (Game Developer, on Dohta's GDC 2017 talk). The project already applies the
triangle rule to its massifs (`docs/superpowers/specs/2026-12-02-botw-triangle-massifs-design.md`); this section
records the rest.

### What failed first

The first plan put about 15 towers across the map with events on the routes between them. Playtesters felt pulled
along "an invisible, but obvious guide rope": about 80% walked tower to tower, the rest wandered aimlessly
**[web: GMTK, CEDEC gist]**. Heat maps of play showed flow on a few lines. The fix was not more paths but more
*attractors*, so curiosity did the guiding; the after-change heat map is spread evenly **[web: CEDEC gist]**.

### Methods

- **Triangle rule.** Pyramids and cones give a choice (over or around), draw the eye to the tip, and hide what is
  behind. Three sizes: large landmarks seen from far, medium shapes that hide, small ones that set tempo. A small
  hill beside a mountain makes the mountain look bigger. Rectangles hide completely; triangles reveal gradually
  **[web: CEDEC gist, Radiator]**.
- **Gravity.** Structures of different visibility and value pull in different directions so the player gets
  sidetracked. Attractors each read from far: shrines glow, campfires smoke, enemy camps sit in skull rocks, stables
  have a giant horse head, towers are tall **[web: GMTK]**. Which one pulls depends on what the player wants now
  (power → shrines and camps); night makes other things visible **[web: GMTK]**.
- **Reveal around the bend.** No straight critical path; never show a whole landmark from the start of a route;
  curve paths so two or three new places come into view on the way to one **[web: Radiator, GMTK]**.
- **Scarcity moves the player.** Hearts were removed so players hunt and gather in forests; rupees are rare so
  players go to mines; weapons break so players change kit **[web: GMTK, Game Developer]**.
- **Terrain gravity.** Walking, gliding and shield-surfing all favour going down; key places sit low (Zora's Domain
  in a crater, Goron City in a crevasse), main roads follow valleys. Climbing is slow and costs stamina; gliding is
  fast and cheap; so the natural move is *climb once, glide far* **[web: Nic Phan]**.
- **Chemistry engine.** "Active multiplicative" play: a few rules on elements and materials, so players invent
  solutions **[web: Game Developer on Dohta]**. (This project already designs the same way.)
- **Distance management** **[mem]**: shrines are fast-travel points, about 120 of them, so once found a place is
  never far; the glider makes outbound trips fast from any height; horses are registered at stables. Nothing needs
  to be carried home, because there is no home.

### Why it works

1. **Many small attractors beat a few big ones**, so the player always has a near goal on the way to a far one.
2. **The landscape hides and reveals**, so travel produces discoveries instead of dead time.
3. **Outbound is fast (glide), return is free (warp).** Distance is a cost going out, never coming back.
4. **Scarcity is placed**, so needs send players to specific kinds of place.

---

## 5. What the four say about the six problems

Observations, for discussion, not decisions.

| Problem | 99 Nights | PEAK | Raft | BotW |
|---|---|---|---|---|
| 1. Sparse, useless items; all resources are items | Three bulk materials (wood, scrap, gems); all metal junk is scrap; every object has a sink | Items are verbs (rope, balloon, piton); food and cures share one bar | Bulk materials float in; items are crafted, not found | Materials feed cooking and upgrades; scarcity placed by kind of place |
| 2. Breaking everything is easy; digging is the only source | Tool tiers gate harvest (axe for thin trees); good materials come from fights, chests, trader | No building | Debris stream, nets, reef ores, islands, crafting chains: many sources, each a different activity | No building |
| 3. Can't get back in time | Map rings around the fire; content gated by ring | No return: checkpoints move with the group | Base moves with you | Glide out, warp back |
| 4. Same items everywhere | Each ring has its own animals, chests, a child | Each biome its own hazard and loot pool | Each island type and story island brings a new material | Each attractor type gives a different thing |
| 5. Day's haul too small for the night | Night threatens *position*, not base strength; raids are periodic events; failure is gradual | No siege | Constant low threat (shark), no siege | No siege |
| 6. Throwing is bad; climbers push the player | Plain melee + scarce guns; kills drop loot; the unkillable Deer is evaded with light | Little combat; hazards instead | Spear and bow against one shark | Melee, bow, chemistry |

Things that stand out:

- **None of the four has a static core that a horde besieges.** 99 Nights' fire is the nearest thing, and it is a
  safe zone you invest in, not a hit-point bar the swarm attacks; raids are occasional. Raft's base moves. PEAK and
  BotW have no base. This bears on the question of keeping the Core.
- **Three of four separate bulk materials from items.** Bulk materials are few, universal and hauled; items are rare
  and do one thing well. The solo loop has only items, and a city that is all bulk material (dig anything).
- **Variety comes from place, not from item count.** Every game ties a kind of reward to a kind of place.
- **Distance is tiered or neutralised**, never left to the player to misjudge: rings (99 Nights), one-way travel
  (PEAK), a moving base (Raft), warps (BotW).
- **Sinks are central and visible**: 99 Nights' fire level, PEAK's campfire, Raft's research table. Progress is
  something you can look at.
