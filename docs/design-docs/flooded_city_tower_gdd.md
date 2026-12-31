# Game Design Document: Flooded City Tower (Working Title)

## 1. Overview & Intent

**High Concept:** A 2–4 player co-op (and true-permadeath solo) roguelike survival-building party game set in a permanently flooding ruined metropolis. There are **no enemies and no combat**. Armed with **one tool—the State-Carrying Siphon-Sprayer**—players sail a procedural skyscraper archipelago by day to harvest functional materials, live elemental states, and relics that warp how the sprayer builds and behaves, then sculpt, launch, improvise, and scramble through **five escalating hostile nights** of violent weather and a **harmful rising flood** until rescue arrives at Dawn 6. By around **Day 3**, the permanent tide swallows conventional city rooftops altogether—leaving late-run survival to the towers players build, high Floating Islands, and the crown of the Beacon Spire.

**The Why (Core Fantasy):** **Building up with chaos** through **multiplicative gameplay**.
- Inspired by ***Breath of the Wild***, the world provides **Situations and Goals**, not prescribed puzzle answers: `Player Action × Field × Object → Goal`. Once players perceive the connections between geometry, materials, and live chemistry, the ruined skyline stops looking like decoration and begins posing questions—and **always responds** to whatever creative idea they try.
- Inspired by ***PEAK***, gravity, altitude, and shrinking margins turn vertical ascent and weather survival into desperate, improvised physical drama.
- Inspired by ***Overcooked* and *Moving Out***, chaos is spatial, physical, and often self-inflicted: spreading fires, blown-open roofs, capsizing rafts, missed bounces, and frantic co-op rescues under a rising clock.
- Inspired by ***The Wind Waker***, layered horizon landmarks pull players across flooded channels, where every detour is a real risk-vs-daylight decision before the permanent tide swallows low ground forever.

Cutting all enemies, weapons, contraptions, and side-tools purifies the entire game into one multiplicative engine: **Building × Vertical Launch × Materials × Live Chemistry × Relics × Weather × Teammates**.

**Target Experience:**
* **Players:** 2–4 players online co-op party survival; solo-playable with **strict permadeath** (one death ends the run).
* **Session Length:** ~40 minutes across **5 day–night cycles** (Day ~5:00, Dusk ~1:00, Night ~2:30; rescue at Dawn 6), with no on-screen countdown timer.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
* **Building-first multiplicative depth:** Every core verb—harvesting, sea travel, vertical ascent, shelter construction, environmental problem-solving, and co-op rescue—flows through the Siphon-Sprayer interacting with the world's physical and chemical rules.
* **Real decision-making while "Wind Wakering":** Exploring the archipelago offers constant, meaningful trade-offs—which low sites to raid before tonight's flood drowns them forever, which materials and live elements to siphon first, and which risky relic situations you are equipped to crack before dusk.
* **Competing traversal routes (The Triangle Rule):** Sprayed construction, elemental/physical launches, and reading terrain jump routes must remain genuine competing choices that multiply together—never letting free ledge-hopping erase building, nor letting building erase the value of reading terrain routes.
* **Hostile, uncampable nights without enemies:** Weather fronts and the harmful rising flood must generate both frantic fort-maintenance emergencies and desperate mid-night relocations—including late in a run after players reach top carving hardness.
* **Readable, untaught systemic world:** Every material, chemistry state, weather front, and relic situation is legible directly in the world; same cause always produces the same result; players carry only **knowledge** between runs (knowledge locks).
* **Slapstick co-op synergy:** Proximity-voice teamwork where teammates carrying different tank mixes naturally combine chemistry, share rafts, rescue falls, and accidentally trigger hilarious emergencies.

### Non-Goals
* **No enemies, monsters, or combat:** Zero hostile AI, zero shooting health bars, zero kill-triggered progression, and zero bespoke turret/trap-only contraptions invented solely to guard loot.
* **No modular contraption or gluing systems:** No welding or bolting parts together, no mechanical devices (fans, wheels, rockets, balloons, cannons, steering sticks), and no blueprint pasting.
* **No separate handheld side-tools:** No pickaxes, water buckets, melee shoves, or dedicated movement gadgets; everything lives inside the Siphon-Sprayer and base body movement.
* **No survival micromanagement or meta-progression:** No hunger, thirst, sleep, crafting menus, persistent saves, or permanent stat unlocks between runs.
* **No enterable skyscraper interiors:** All traversal, exploration, and building happen across exterior ruins, rooftops, bridges, wrecks, and open water.

### Anti-Goals (Failure Modes to Prevent)
* **AFK camping (bunker or barge):** Digging a static cave, spraying a closed dome, or sitting on a calm waterline raft to safely wait out a night without active building, chemistry, or movement.
* **Free vertical traversal undermining building:** Climbing must stay a tactile supporting traversal tool alongside building and launches—bounded by a light contextual grip pool, occupying both hands, and slipping on wet, frosted, oiled, ice, or glass faces—rather than an unlimited way up.
* **Plain open-water sailing:** Flat empty seas dotted with unguarded crates where visiting a landmark feels like a chore rather than a visual pull and a tactical gamble.
* **Additive feature creep:** Adding one-off gadgets or bespoke puzzle locks with a single "intended" key instead of systemic physical/chemical situations.
* **Surprise weather:** Tonight's weather front must always be readable on the horizon from midday before dusk locks in.
* **Teaching clutter:** Tutorials, tip popups, recipe UIs, or interaction compendiums. Minimal control prompts only; the world's reactions teach every rule in plain sight.
* **Free high-tier materials:** Base carving hardness must never trivially strip concrete or steel from starting ruins without either chemistry knowledge or exploration relics.

---

## 3. Movement, Vertical Building & The Siphon-Sprayer

### 3.1 Movement & Vertical Routes (The Triangle Rule)

Players can walk, sprint, jump (~1.7 m hop), surface-swim, and climb: press `Space` while pushing at a wall to latch into sticky cling (hands-free afterward), press `Ctrl` while grounded near a drop-off to mount down over the lip onto the wall below (without forced camera rotation), `WASD` moves 4-way along the wall's surface tangents with `S` accelerating into a *PEAK*-style fast slide-down (`6.6 m/s`), `Shift` performs a directional lunge, `Space` kicks off the wall, and `Ctrl` drops cleanly. Proactive smooth lip mantling (up to `1.6 m`) flows into walking, and mid-air catches are speed-capped and cost grip. Wet, frosted, oiled, ice, and glass faces never hard-reject: slickness is continuous, causing rhythmic slips on wet/frosted/oiled surfaces and a continuous slide with dampened vertical lunges on glass/ice. A climber cannot siphon or spray, and a light contextual grip pool (with a short clutch-lunge grace window at zero grip) keeps climbing as a supporting way out of the water and up ruins rather than the fastest route.

**The Triangle Rule — three competing ways up:**
* **Build:** Spend tank stock spraying permanent stairs, shelves, ramps, bridges, or bounce-pads directly up any face, in any weather, leaving a route for teammates.
* **Chemistry / Launch:** Turn live elements or scarce stock into ascent or vaults—Steam Geysers, Oil blast-jumps, Charged Rubber catapults, Frost sea-ice bridges, and spray-recoil boosts (Backdraft, Jet, Skyhook Recoil).
* **Terrain / Physics:** Climb dry walls slowly, or read ruins for free jump routes—stepped rubble and broken balconies within jump height, undercutting or burning rigging to drop caches, and magnet pulls—zero tank stock spent, but slow and exposed to weather.

**Why this creates active decision-making:** Looking up at any ruin or landmark poses a genuine *Breath of the Wild* question:
* *Find a free stepped jump route up the broken backside?* (Zero tank stock spent, slower, vulnerable to slick footing and weather.)
* *Spend tank stock building straight up the sheer front with sprayed stairs, foam ledges, or rubber bounce-pads?* (Fast, works on sheer/slick/overhanging faces and in rain, and leaves a permanent route for teammates.)
* *Hybridize with chemistry or launch?* (Hop to a broken sill, spray a resting platform, then ride a Steam Geyser or Charged Rubber catapult past a slick overhang.)

### 3.2 The Two Halves: Siphon ↔ Spray

Every player carries one tool: the **Siphon-Sprayer**. There is no ability wheel and no mode switching—intake and output are always live on opposing triggers.

* **Siphon (Primary Hold):** Pulses along aim within **reach**, carving a **1.50 m** base dig sphere from terrain, loose buoyant pieces, debris shards, Layer-5 toy props, or open liquids (sea water, open oil pools) into the player's **LIFO Tank**.
  * *Matter carries state:* The tank holds a **mix** of materials, each retaining the live chemistry snapshot (temperature, wetness, oil, fire, frost, charge) it was siphoned with. Elemental states arrive only on matter—siphon burning timber, frosted rubble, or charged wet debris rather than "pure fire." A live landmark's core is too hard to carve; the affected matter surrounding it carries its state.
  * *Full-Tank Displacement (Never Jammed, Never Locked Out):* Every siphon pulse carves its full volume out of the world. The tank is a **run-length LIFO stack of layers** (base **80 units**, `1 unit = 0.52 m³`): newly siphoned matter joins or pushes the top layer, and when full the **oldest bottom layers lose units first**—so a player holding concrete or steel can *always* pull emergency Sea Water, Fire, or Frost on the fly without needing a manual venting button or dumping a massive stacked tank.
  * *Carving Hardness (1–5):* Base hardness **1** draws open sea water, open liquid oil pools, loose shards of *any* material, and soft terrain (foam, rubble, sand, snow, sludge, char, overgrowth). Raising carving hardness through **Intake** relics unlocks: **2** (timber, rubber, ice, glass, sealed fuel/oil drums), **3** (concrete, brick, permafrost), **4** (rusted steel, hard rock), **5** (pure steel—the structural backbone of most tall skyscrapers). Every seed guarantees enough Intake relics for players to reach hardness 5.
  * *Chemistry Knowledge Locks (Weakening vs. Forging):* Players never have to wait for Intake relics to manipulate strong materials. Chemistry works in two directions: **weakening or blasting** hard surfaces so base hardness can breach them early (wetting + frosting concrete cracks it into carvable rubble; detonating **Oil + Fire/Spark** blasts open masonry and shatters glass/ice), and **forging** softer materials in place into stronger structures (heating sand into glass, freezing wet rubble into sturdy permafrost, heating rusted steel into refined steel).

* **Spray (Secondary Hold):** Fires material from the tank **newest layer first** (a true LIFO nozzle tip—alternating layers spray in reverse siphon order, never a random mix draw) as a physical shot that reshapes the world on impact. Solid shots fuse **1.25 m** base boulders; liquids and state-carrying elemental carriers fire as **compact elemental splashes** (`0.65 m` visual, `1.35 m` chemistry stamp, `1.4 s` lifetime, `2` Water / `3` other-element units) that spread live chemistry without stamping solid voxels. Only an empty tank cannot fire.
  * *On Static Terrain:* Fuses new solid matter and stamps the shot's carried chemistry state—sculpting stairs, pillars, bridges, windbreaks, shelters, and roofs, or painting thin functional skins with the Wide Coat relic. Fused sprayed structures hold steady without collapsing, enabling audacious cantilevers and towers; by contrast, **loose props, rigged caches, and relic pedestals drop under gravity** whenever their direct support is removed.
  * *On Open Water & Rafts:*
    * **Buoyant solids** (foam, timber, rubber, ice) spawn a floating raft on open water; subsequent shots striking that raft fuse into and grow it organically, dynamically shifting its weight, balance, and buoyancy.
    * **Separate Bodies:** Sprayed shots grow whichever body they hit—rafts never magically fuse into static ruins or other rafts. Anchoring a raft against wind is purely physical: tucking into a leeward cove, spraying dense ballast (rubble, concrete, steel) onto the deck to ground or stabilize it, or **magnet-anchoring** a steel-ballasted hull with Charge, then siphoning the ballast off to set sail again. *(Player-sprayed matter remains clearable by teammates so a downed player's ballast never permanently strands a squad's raft.)*
    * **Dense solids** (rubble, concrete, steel) sink on open water unless sprayed onto a buoyant hull, where their real weight pushes the raft deeper or tilts it.
    * **Liquids & States on Water:** Spraying oil, frost, fire, or charge onto open sea creates localized physical surface reactions—**Frost** crusts temporary floating **Ice stepping-stones/bridges** without freezing the entire ocean solid, **Oil** forms floating slicks ready to **explode** on fire or spark, **Fire** meets sea water in rising **Steam Geysers**, and **Charge** ripples across the water surface.
  * *Physical Recoil & Impulse:* Every shot pushes back on the sprayer (providing baseline Day-1 raft propulsion by spraying sea water backward, and scaling into aerial recoil-boosting with relics) and imparts physical impulse and chemistry states to loose objects and teammates.
  * *Close-Range Pulse (Secondary Tap):* A tight short-range burst shoves loose debris, nudges teammates out of danger (or off ledges), or clears immediate slick/burning residue without needing a separate tool.

### 3.3 The Tank & State Lifecycle

* **One LIFO Mixed Tank:** Every player carries a single tank with no chambers, no material picker, and no venting menu. Internally it is a **run-length LIFO stack of material layers** (`layers`, oldest bottom → active nozzle tip on top); each layer carries its material and blended live chemistry state. Siphoning the same material as the top layer tops up and blends that layer proportionally; siphoning a new material pushes a new top layer. When full, the oldest bottom layers are trimmed first. **Distinct materials remain chemically inert toward each other inside the tank** (sea water in your tank will not douse burning timber until both are sprayed into the world together). Spraying pops units from the **active top layer first**, so a mixed tank sprays in reverse siphon order and the HUD stack reads oldest-left → active-tip-right.
* **Escalating Scale:** Capacity starts at **80 units** and multiplies dramatically through relics—displaying the total as a bold rolling number (scaling into K/M/B) over a proportional stack bar with a highlighted nozzle tip on the active rightmost layer.
* **Persistent Carried States (No In-Tank Decay):** Captured chemistry states (burning, superheated, deeply frosted, charged, oiled, wet) **do not decay inside the tank**—persisting indefinitely until sprayed or displaced. Hauling live elements home costs expedition daylight and tank share rather than fighting a hidden timer.
* **Self-Guard:** Spraying solid matter cannot trap or entomb the player's own body.

### 3.4 Cohesive Zero-Mode Controls

* **Primary Hold:** Siphon / Carve into the tank (trimming the oldest bottom layers first when full)
* **Secondary Hold:** Spray from the tank (**Tap:** close-range pulse)
* **Movement:** Walk, sprint, jump, surface-swim; `Space` + forward against a wall to sticky-cling latch/mantle, `Ctrl` at a ledge to mount down over the edge onto the wall below, `WASD` 4-way climb (`S` fast slide-down), `Shift` directional lunge, `Space` wall kick-off, `Ctrl` drop off wall; **`Ctrl` while walking near a physics toy holds/carries it** (release to drop; locks sprayer while carrying)
* **Interact:** Pick up relics, revive downed teammates

---

## 4. Core Gameplay Loop, Permanent Flood & Rules of Height

### 4.1 The 5-Night Run

* **Start (Dawn 1):** Players wake on a small floating timber wreck surrounded by loose buoyant debris, framed by ruined steel-and-masonry skyscrapers of varied heights and clear sightlines to early landmarks. Every player starts with the base Siphon-Sprayer (empty tank, hardness 1, standard Stream delivery with baseline sea-water recoil, zero relics).
* **Day (~5:00) — Sail, Scout & Scavenge:** Propel your wreck (or spray fresh foam rafts) across flooded channels by spraying sea water backward, or hop across broken ridges with jumps, sprayed stairs, rubber bounce-pads, and recoil boosts. Harvest functional materials, capture live elemental states, and crack POI situations for relics before the flood claims low sites. At **midday**, tonight's **Weather Front(s)** appear unmistakably on the horizon.
* **Dusk (~1:00) — Read the Sky & Prepare:** Siren, darkening sky, and rising swell warn of nightfall. Players read the incoming front(s), pick tonight's survival plan—fortifying a high ruin with a hearth or debris roof, staging escape bridges to taller towers, or preparing an emergency lifeboat—and regroup before the sea turns hostile.
* **Night (~2:30) — Harmful Flood & Hostile Weather:**
  * **Permanent Flood Rise (City Submerges by ~Day 3):** The waterline climbs steadily and permanently every night. There is **no deep diving**—once the flood swallows lower city floors, material pockets, low relics, and elemental landmarks, murky crushing depths claim them **forever**. By around **Day 3**, almost all conventional city buildings are submerged beneath the sea, leaving Nights 4–5 to play out atop **player-built towers**, high **Floating Islands**, and the **Beacon Spire's** upper crown. As water rises, already-loose buoyant fragments float upward and fresh dawn flotsam gathers along the new waterline.
  * **Harmful Night Flood (Hostile to Swimmers and Rafts Alike):** While navigable by day, the rising flood turns **violently harmful at night**—rapidly injuring anyone immersed in it, **actively eroding weak buoyant raft hulls (foam/timber)**, and tossing flat barges with heavy storm chop. You cannot tread water, stand on a submerged roof, or calmly camp overnight on a waterline raft: rafts are thrilling daytime vessels and frantic emergency lifeboats, while surviving the night demands going **up**.
  * **Weather Siege:** Tonight's seeded weather front(s) hit hardest at altitude, driving frantic shelter maintenance, forced mid-night relocation, or both.
* **Dawn — Regroup & Ascend:** The night storm clears and the sea calms back to navigable water—now permanently higher. In co-op, any unrescued downed teammates wake near the squad (having lost their tank contents).
* **Victory:** Survive Night 5; rescue arrives at Dawn 6.
* **Defeat:**
  * **Solo Mode:** **Strict permadeath**—one death immediately ends the run.
  * **Co-op Mode:** Downed players ragdoll on land or bob dangerously in water and can be revived on the spot (teammates can spray foam catch-rafts underneath friends in harmful night water, bounce them clear of hazards, or build shields around them to revive). If all players are simultaneously down, the run ends immediately.

### 4.2 Player Survival & Vulnerability

Without combat or stamina micromanagement, survival centers on a clean **Health bar** pressured by readable physical and environmental hazards:
* **Fall Hardness:** Deep daytime water breaks every fall; landing on solid surfaces deals damage scaled sharply by **material hardness** (foam, snow, and soft rubble cushion falls; concrete and steel kill).
* **Harmful Night Flood:** Immersing in the flood at night rapidly drains health until you reach dry terrain or a dry emergency hull.
* **Thermal Exposure (Cold & Heat):** Prolonged exposure to Cold Snap without nearby live heat freezes and drains health; prolonged exposure to Heatwave without active cooling (water, ice) scorches health—even inside static shade.
* **Active Chemistry & Impacts:** Catching fire, taking direct lightning or conductive shock fronts, being struck by falling storm debris, or getting caught in storm-collapsed hollows all deal immediate, legible damage.

### 4.3 Five Rules of Height

Height is the single universal currency of survival:
1. **The flood claims everything below it permanently.** Safe ground—and unharvested low-altitude loot—shrinks forever every night until the city itself is gone by ~Day 3.
2. **Going down is free; going up costs.** Dropping into deep daytime water is effortless; going up spends tank stock, time, and launch setup—forcing real trade-offs between building, chemistry/launch, and finding terrain jump routes.
3. **Rich rewards sit low (and drown) or ultra-high (and hurt).** Low wrecks and islands hold accessible foam, timber, rubber, fuel, and early relics that tonight's flood will erase; floating islands and the Beacon Spire hold steel, glass, live charge, and dense relic caches at lethal fall and storm stakes.
4. **Night squeezes you from both ends.** The harmful night flood erodes rafts and kills swimmers from below, while altitude-scaled weather hits hardest at the top—forcing active vertical building and sheltercraft rather than passive waterline or peak camping.
5. **Deep daytime water breaks every fall; hard ground kills.** Building soft foam or rubber catch-pads beneath risky vertical projects turns fatal drops into survivable slapstick.

---

## 5. Elements, Reactions & Functional Materials

The world runs on *Breath of the Wild*'s three systemic chemistry laws:
1. **Elements transform materials** (fire ignites timber and refines rusted steel; water turns rubble to slick mud and conducts charge; frost freezes water into ice and cracks wet concrete; charge magnetizes steel; oil waterproofs roofs and slicks ramps).
2. **Elements transform other elements**—producing dramatic physical reactions (**Fire + Water → Steam Geyser**, **Oil + Fire / Spark → Explosion**, **Frost + Water → Instant Ice**, **Fire + Frost → Meltwater**).
3. **Materials alone remain neutral** (solid touching solid stays predictable until physics or an element intervenes).

### 5.1 The Five Elements & Core Physical Reactions

Every element is grounded in real-world intuition and built around **active building, vertical traversal, rafting, and chaotic chain reactions**:

| Element | Active Building & Traversal Role | Key Element × Element Reactions | Chaotic Risk |
|---|---|---|---|
| **Water (Wet)** | Infinite Day-1 raft propulsion (recoil), Heatwave cooling, dousing fires, mud-making, concrete-priming. | **+ Fire → Steam Geyser** (erupts a rising updraft launching players, rafts, and loose debris skyward while dousing flames). **+ Frost → Instant Ice / Permafrost.** **+ Charge → Conductive Circuit.** | Wets surfaces (turns rubble to slick mud), conducts charge, and spreads electrical shock across wet floors. |
| **Fire (Heat)** | Cold Snap hearth warmth, Fog beacons, burning timber supports to drop rigged caches, forging Sand → Glass and Rusted Steel → Steel, melting Ice barriers. | **+ Water → Steam Geyser** (vertical launch updraft). **+ Oil → EXPLOSION.** **+ Frost → Meltwater.** | Spreads rapidly across dry timber and oil in Heatwave or Cyclone—turning poorly planned shelters into blazing infernos. |
| **Frost (Cold)** | Essential Heatwave cooling; hardens wet rubble into sturdy **Permafrost**; cracks wet concrete into carvable **Rubble** (early excavation bypass). | **+ Open Water → Instant Sea Ice Bridges/Rafts** (temporary floating ice stepping-stones—even allowing frantic brief sprints across the harmful night flood before melting or shattering). **+ Fire → Meltwater.** | Freezes footing slick and amplifies cold exposure on wet bodies. |
| **Oil** | **Waterproofing coat** (sheds Downpour rain to keep timber dry or shield concrete from wet-frost cracking) and **all-weather speed slide** (slick ramp that never melts in Heatwave). | **+ Fire or Charge Spark → EXPLOSION** (violent blast that cracks concrete/masonry without Intake relics, shatters ice/glass, and catapults players, rafts, and debris skyward). | Waterproofing a shelter with oil in a Thunderstorm or beside a hearth turns one stray spark into a catastrophic blast; oiled surfaces stay slick and flammable. |
| **Charge (Electromagnetism)** | **Magnetic Pull & Anchoring** (charged steel attracts loose shards, dropped relics, and steel-ballasted rafts—anchoring boats in Cyclones or pulling distant loot) and **Kinetic Catapult** (charged elastic Rubber super-launches players and objects skyward). | **+ Oil → Remote Spark Detonation (EXPLOSION)** (works even in Downpour where open flames struggle). **+ Wet Surfaces / Metal → Conductive Shock Circuit.** | Arcs dangerously across wet floors and bare steel in Thunderstorms unless insulated with Rubber. |

**Explosion (Emergent Reaction — Oil + Fire or Charge Spark):**
Explosions are not a separate weapon or gadget—they emerge directly whenever concentrated Oil meets Fire or a Charge spark. Every blast serves four multiplicative roles:
* **Knowledge-Lock Excavation:** Cracks high-hardness concrete/brick and shatters brittle ice/glass early without waiting for Intake relics (only Pure Steel withstands blasts intact).
* **High-Risk Vertical Propulsion:** Launches nearby players, rafts, and loose props violently upward—enabling daring blast-jumps onto high ruins or Floating Islands (paired with foam/rubber catch-pads or daytime water landings).
* **Chain-Reaction Chaos:** Ignites nearby flammables and triggers adjacent oil pools, turning messy fuel handling or Thunderstorm strikes into hilarious *Overcooked*-style emergencies.
* **Demolition:** Blows out rubble pillars and timber rigging to drop perched relic caches or clear jammed rubble instantly.

### 5.2 Functional Materials

Every functional material archetype alters how building, traversal, rafting, and night survival behave:

| Material Group | Hardness | Buoyancy | Physical & Building Role | Key Chemistry Rules |
|---|---|---|---|---|
| **Sea Water** | 1 (Liquid) | — | Infinite Day-1 raft propellant (recoil), dousing wash, essential Heatwave coolant, shock conductor. | Wets surfaces (conducts charge, turns rubble/sand to slick sludge, primes concrete for frost-crack); **+ Fire → Steam Geyser**; **+ Frost → Ice**. |
| **Rubble / Sand / Snow / Char** | 1 (Weak) | Sinks | Cheap emergency stairs, quick patches, soft landing cushions; easily smashed by storm debris or blasts. | Rubble/sand + wet → slick **Sludge** (dries back); sand + intense heat → **Glass**; wet rubble/sand + frost → sturdy **Permafrost** (3); burnt char crumbles away. |
| **Foam** | 1 | **Floats** | Immediate Day-1 **sprayed raft** hull stock, light sea stepping-stones, soft fall cushion for blast-jumps; eroded quickly by harmful night water and smashed by storm debris. | Resists water soak, maximizes buoyant lift, non-flammable. |
| **Timber** | 2 | **Floats** | Sturdier **sprayed raft** hulls, rapid walkable bridges, and primary **Cold Snap hearth fuel**; slowly eroded by harmful night water. | Burns steadily into char (radiating life-saving warmth, fueling Steam Geysers with water, or accidentally burning down your own fort in Heatwave/Cyclone). |
| **Rubber** | 2 | **Floats** | **High-bounce / elastic launch surface** (vertical bounce-pads, gap catapults, safe catch-pads, cushioned rafts). | **Electrical insulator** (blocks lethal Thunderstorm lightning & charged wet-steel floors); **+ Charge → super-charged kinetic launch pad** without electrocuting the builder. |
| **Ice / Glass** | 2 | Ice floats / Glass sinks | **Slick surfaces** (fast downhill slides and low-friction ramps). | Ice melts near heat (valuable for Heatwave cooling or melting slick barriers) and shatters under blasts/heavy impacts; brittle glass shatters under explosions or thermal shock. |
| **Fuel / Oil** *(Scarce)* | 1 (open pool) / 2 (sealed drum) | **Floats** | **Waterproof roof coat**, melt-proof slick speed ramps, and **explosive blasting / blast-jump stock**. *(Timber → Char owns calm hearths & Fog beacons.)* | Repels water/Downpour; floats on open water; **always explodes on Fire (~0.4 s fuse) or Charge Spark (instant)** unless frost-gelled (`frost > 0.3`). |
| **Concrete / Brick** | 3 | Sinks | Durable fortifications, **storm-debris roof armor**, heavy raft ballast, lethal fall surfaces. | Wet concrete + frost → cracks into weak carvable **Rubble**; **Explosions** and thermal shock crack brittle masonry. |
| **Rusted Steel / Steel** | 4–5 | Sinks | Structural backbone of tall skyscrapers; blast-proof and debris-proof armor, sacrificial **lightning rods**, heavy ballast/anchors; sinks rafts if over-applied. | Highly **conductive**; **+ Charge → Magnetic field** (pulls loose shards/relics and magnet-anchors metal-ballasted rafts); rusted steel + intense heat → refined **Steel** (5); wet steel becomes extremely slick. |

---

## 6. Archipelago Exploration & Multiplicative POIs (*Wind Waker* × *BotW*)

### 6.1 Layered Gravity & Horizon Guidance

Exploration is designed so sailing the archipelago never feels like crossing empty water to check off flat icons:
* **Triangle Occlusion & Gradual Reveal:** The city is framed by massive ruined-skyscraper ridges, broken towers, and tilted seawalls ("big triangles") that deliberately hide and **gradually reveal** mid-sized landmarks as you sail around corners—constantly pulling your gaze onto a new silhouette mid-voyage.
* **Three Tiers of Pull (Layered Gravity):**
  1. **Macro Anchors:** The towering Beacon Spire, storm-haloed Floating Islands, and massive Seawalls visible from across the map, serving as navigation compasses and late-run goals.
  2. **Mid-Tier Landmarks:** Sunken Islands, Wrecked Ships, Seawalls, and Ruin Clusters—each broadcasting an unmistakable **visual tell** from the sea (billowing smoke and orange glow, shimmering frost haze, crackling blue arcs, gleaming sheer faces) so players can judge risk, material needs, and daylight cost *from their raft*.
  3. **Micro Pulls:** Drifting flotsam, floating rubber fenders, smoldering driftwood, exposed material pockets, and stray glowing relics tucked onto broken balconies—giving even the sea lanes *between* landmarks constant micro-decisions.
* **Shifting Flood Economy:** Because tonight's permanent flood erases lower sites forever—and submerges conventional city buildings by around Day 3—the archipelago's gravity transforms every morning. Days 1–2 pull urgently toward low wrecks, islands, and ruin bases before they drown; Days 3–5 pull sharply upward toward upper seawalls, Floating Islands, the Beacon Spire, and the player's own rising towers.

### 6.2 POI Archetypes: Physical & Chemical Situations

Relics are **never** guarded by enemies or bespoke trap-only machines. Instead, every POI places relics, high-value materials, and live elemental sources inside readable **physical & chemical Situations (`Action × Field × Object → Goal`)** built explicitly around **building, terrain jump routes, pure physics, and chemistry knowledge locks**. Every situation supports multiple creative solutions and always responds honestly to player experiments.

| POI Archetype | Elevation & Flood Fate | Materials & Live Element | The Situation (What Guards the Relics) | Competing Approaches (`Build?` vs. `Chemistry?` vs. `Launch / Physics?`) |
|---|---|---|---|---|
| **Sunken Islands & Wrecked Piers** *(Early, Low Stake)* | Waterline to low. **Drowns Nights 1–2.** | Foam, timber, rubber, sand; occasional **Driftwood Embers** (live Fire). | Broken low-rise piers split by water gaps, slick wet-moss ledges, and rough rubble mounds. Relics perch atop crumbling pillars just beyond a single jump. | **Terrain (Jump Route):** Hop the stepped rubble/sand terraces up the dry backside (zero tank spent). **Build:** Spray a quick foam bridge or rubber bounce-pad directly over the gap. **Chemistry / Physics:** Siphon embers early or undercut weak rubble supports so the relic pedestal drops cleanly to you. |
| **Smoldering Freighters (Wrecked Ships)** *(Early–Mid, Mid Stake)* | Low–Mid. **Drowns Nights 1–3.** | Open oil pools, fuel drums, rusted steel, steel beams, rubber fenders; **Smoldering Boilers** (live Fire/Heat). | Heavily listed, wet rusted-steel hulls slick with burning oil pools and steep canted decks with no walkable approach. Relics sit above blazing boiler wells or out on overhanging timber cranes. | **Chemistry / Launch:** Spray Sea Water onto the blazing boiler deck to ride a **Steam Geyser** straight up to the crane, or detonate oil pools to blast open lower hatches. **Build:** Spray elevated foam/rubble catwalks or bounce clear on a rubber pad. **Physics:** Burn or blast away timber rigging supporting a perched relic cache so it drops to the waterline. |
| **Fractured Seawalls & Cryo-Vaults** *(Mid, Mid–High Stake)* | Mid–High. **Mostly drowned by Night 3–4.** | Concrete slabs, ice blocks, glass panes; **Ruptured Cryo-Vaults** (live Deep Frost). | Towering, smooth concrete barriers sheeted in freezing runoff and slick ice overhangs—too sheer to jump. Relics sit in recessed ice shelves and atop smooth sheer parapets. | **Build (Switchback):** Spray foam stairs and resting shelves up the sheer facade, or a spiral exterior ramp. **Chemistry:** Spray **Frost** on the sea for an instant ice bridge approach, bring Fire/Oil from a wreck to **blast** a breach or melt ice ledges, or wet + frost concrete to carve a switchback tunnel. **Launch:** Catapult up from a ballasted raft with **Rubber** / **Backdraft** recoil. |
| **Skyline Ruin Clusters & Broken Skybridges** *(Everywhere, Early–Mid Backbone)* | Low to High. **Submerged by ~Day 3.** | Steel structural cores, brick/rubble facades, concrete ledges, scattered timber; weather-driven states. | Dense, jagged steel-and-brick skyscrapers with broken balconies spaced far beyond a jump (8–12 m gaps), smooth concrete/steel bands, and fragile rubble partitions. | **Terrain (Jump Route):** Read the facade for stepped broken balconies, tilted slabs, and rubble terraces within jump height (~1.5 m hops) around the building. **Build:** Spray direct staircases, bridge broken skybridges, or place rubber launch pads between balconies. **Carve / Blast:** Tunnel through soft brick/rubble or detonate an Oil+Fire blast to punch through masonry partitions. |
| **Storm-Suspended Floating Islands** *(Late, High Stake)* | Very High. **Survives all 5 nights.** | Pure steel, glass, foam & rubber remnants; exposed to **high-altitude Frost & Storm Charge**. | Shattered, overhanging sky-slabs floating clear of the flooded city with zero ground ramp, smooth steel/glass undersides, and fatal hard-ground drops below. | **Build:** Construct an audacious multi-player cantilevered tower or stepping-stone spiral upward from surviving high ledges. **Elemental Launch:** Ride a **Steam Geyser**, **Charged Rubber catapult**, or controlled **Oil blast-jump** across the chasm. **Risk Play:** Spray a soft foam catch-pad below before attempting a reckless leap. |
| **The Beacon Spire** *(Centerpiece Magnet, Extreme Stake)* | Full height. **Upper crown survives all 5 nights.** | Pure steel, glass, high-altitude ice; **Crackling Lightning Mast** (live Charge). | A colossal skyscraper crown wrapped in conductive wet steel, brittle glass spires, sheer overhangs, and pulsing electrical arcs around its richest relic caches. | **Chemistry:** Coat conductive wet steel with insulating **Rubber**—turning the Spire's own live Charge into **super-charged catapult pads**, or magnetize steel beams to yank distant relic caches toward you. **Build + Launch:** Spray anchor ledges and stair switchbacks between broken masonry ribs while dodging wet circuits, or rocket straight up the exterior using stacked recoil, mortar ledges, or ribbon-bridges. |

**POI-Agnostic Modular Voxel Obstacles (C++ `CityTerrain::place_natural_obstacles()`):** Replacing the old hardcoded puzzle-box set-pieces (`CityChallengeAnchor` / `get_challenge_anchors()` removed), every non-skyline POI deterministically rolls `0` or `1` self-rooting modular voxel obstacle (`~70%` chance, guaranteed `1` on the Anchor Island and Seawalls): **`LOOKOUT_TOWER`** (`Timber` stilts + `Overgrowth` braces + platform, `lock_mode = 0`), **`HOLLOW_SHELL`** (hollow `Concrete`/`Brick` "skull bunker" with two open roof skylights and a wide `Glass` front opening, `lock_mode = 0`), or **`ICE_MONOLITH`** (solid `Ice` glacier encasing an `ENCASED_VISIBLE` chest, `lock_mode = 2`). A unified `3×3` footing/headroom validator with downward skirts keeps every stamp grounded and clear on any POI archetype where it fits.

**Five Carryable Low-Poly Physics Toys & Organic Scatter (`game/world/toys/`, `game/world/toy_props.gd`):** All five authored toys—**`BlazingBrazier`** (`Mat.CHAR`, `700°C`/`0.95` fire when `lit`; snuffed by unsheltered Blizzard squalls; erupts Steam Geysers on water), **`FuelDrumToy`** (buoyant, starts inert, `Mat.FUEL` + oil; `0.6 s` fire / `0.25 s` charge / `0.8 s` brazier-or-ground-fire fuse to `4.5 m` H4 blast; never auto-ignited by weather), **`RubberBumperToy`** (buoyant, `Mat.RUBBER` bounce/cushion/insulation; charges `20 s` via charge shot, `SparkBoxToy`, charged floor, or lightning), **`CryoTankToy`** (`Mat.SNOW`, `−40°C`/frost `1.0`; cools player/floor unless sky-exposed in a Heatwave flare; freezes `SeaIce` slabs on water drop at `1` scoop cost), and **`SparkBoxToy`** (charged `Mat.RUBBLE`, zero passive ground current off steel; charges rubber pads, sparks fuel drums, and electrifies steel/flood water)—are non-voxelized **`RigidBody3D`** props with zero passive ground leaking. Players can push them, carry them (`Ctrl`), drop them on rafts or obstacles, siphon Hardness-1 scoops via Layer-5 `SiphonArea`, or trigger them with sprayer shots. `ToyProps.deal(g)` scatters `2–4` toys organically across flat dry POI surfaces (`MIN_SPACING = 4.0 m`, `REACTIVE_SAFE_DIST = 10.0 m`, footing-material exclusions for `spark_box`/`brazier`/`fuel_drum`, and a safe 3-toy Anchor Island trio `>= 10.0 m` apart; proxies to `85 m`, live spawns within `40 m`). Imported CC0 model provenance is recorded in `game/world/toys/assets/LICENSE.txt`.

Every seed guarantees all three persistent live elemental sources (Fire, Frost, Charge) across the archipelago and scales Intake relic spawns with squad size so players can reach full carving hardness (5).

---

## 7. Hostile, Uncampable Nights (4 Flagship Weather Fronts & Harmful Flood)

With no enemies, surviving a night is a high-stakes *Breath of the Wild*–style test of **materials around you, sprayed architecture, footing, body chemistry, and spatial awareness**.

* **No Altitude Scaling & World-Only Counterplay:** Weather hits at **uniform strength everywhere** (no waterline loophole), and the Siphon-Sprayer tank stays inert—every answer happens in the world through what you spray, what you stand on, and where you are.
* **Night 1 Mild Intro → Night 2+ Lethal:** **Night 1** rolls `1` flagship front at **`0.45×`** gentle introductory strength alongside the first **Harmful Flood Rise** so players immediately learn that night changes the rules. **Nights 2–3** roll `1` flagship front at full **`1.0×`** (where continuing daytime play is reliably fatal); **Nights 4–5** pair **`2` compatible flagship fronts** simultaneously (never `Blizzard + Heatwave` or `Thunderstorm + Heatwave`). Every front appears clearly on the midday horizon, ramps across dusk, and breathes in **Telegraphed Squalls (`15–20 s`) and Lulls (`10–14 s`)**.
* **Self-Invalidating Static Shelters:** No front can be AFK-camped behind one static box for `2:30`—every flagship front physically degrades, rotates past, or overheats static shelters through its own systemic rules.

### 7.1 The Four Flagship Fronts

| Weather Front | Systemic Rule & Anti-AFK Mechanism | Punishes | Multiplicative Answers |
|---|---|---|---|
| **Blizzard (`&"cold"`)** | Relentless chill everywhere (`2×` wet, `1.5×` on bare `Steel`/`Ice`/`Permafrost`, `0.65×` on insulating `Foam`/`Rubber`/`Timber`). Hearth fuel burns out (`Timber` → `Char`) and squalls snuff unroofed, unsheltered fires while freezing wet terrain. | Exposed daytime play, unheated boxes, wet bodies, bare metal/ice roofs. | Build windbreak + stoked `Timber`/`Char` hearth, spray burning torch-hops, lay insulating `Foam` footing, forge `Permafrost`, or sprint to Boilers/Embers/Spire. |
| **Thunderstorm (`&"thunder"`)** | Immediate Downpour soaking walls and unroofed players + **player-neighborhood lightning** (`2 s` crackle) cratering H1–H4 roofs, detonating `Oil` roofs, conducting shock down thick conductive skyscrapers into wet/metal alcoves, and degrading `Rubber` canopies (strike 3–4) and built `H5 Steel` rods (strike 3). | Camping under H1–H4 or thick metal/wet ruins, bare steel perches, `Oil`-waterproofed roofs, wet footing. | Coat footing/canopy in scarce `Rubber` (harvesting `16 m` launches!), erect disconnected built `Steel` rods, freeze wet floors with `Frost`, or leap clear on telegraph. |
| **Heatwave (`&"heat"`)** | Continuous open-sky scorching (no pace-reset), faster on `Steel`/`Concrete`; **Thermal Flares** superheat actual voxels around players (`>= 65°C` radiant ovens even under shade), rapidly dry water (`2.5×`), and pulse ignition onto dry `Timber`/`Oil`. | Static stone/steel shade boxes, lingering on one perch, dry timber/oil forts. | Drench yourself and hot floors with `Water`/`Ice`/`Snow`, hop shade between flares and relocate during flares, rush a `Cryo-Vault`, or ride melt-proof `Oil` ramps at fire risk. |
| **Tempest (`&"tempest"`)** | Brutal gusts (`2800 N/m²`) that strip exposed windward climbers and overpower sprinting—**rotating heading `±90°–135°` after every squall**—while hurling **player-biased, wind-angled wreckage** that smashes H1–H2 cover in 1 hit and breaches H3–H4 in 2–3 hits. | Single static windbreaks, open windward overhangs, flimsy H1–H2 roofs/walls, unballasted rafts. | Read lull wind shifts to circle onto leeward skyscraper faces, build & patch H3–H5 corners (`Concrete`/`Permafrost`/`Steel`), ballast/magnet-anchor rafts, or ride tailwind jumps. |

---

## 8. Relics: Chaotic Building, Traversal & Chemistry Rule-Benders

Progression comes from **run-scoped Relics** discovered across the archipelago (~30 per seed solo, scaling up with squad size, denser at riskier POI situations). Relics follow an **unlimited stacking** model—picking up the same relic again stacks its power with zero inventory UI or slot management—focused entirely on **building scale, geometry reshaping, chemistry twists, and messy physical trade-offs**.

Relics are **individual pickups** in co-op, encouraging teammates to split roles organically across a run. While the final balanced relic catalog is a dedicated design pass, the pool is organized around **four chaotic pillars**:

### 8.1 Scale & Excavation Multipliers
Push the core sprayer numbers until a single siphon pulse carves a crater, a tank holds millions of units, and a spray extrudes a skyscraper tower in seconds:
* **Deep Tank** (multiplies tank capacity), **Wide Bore** (larger siphon carve radius), **Quick Pull** (faster siphon rate), **Long Reach** (longer siphon & build range).
* **Intake** (raises carving hardness +1 per stack, up to 5; guaranteed spawns scale with squad size).
* **Heavy Shot** (larger sprayed building mass), **Fast Trigger** (higher spray cadence), **Backdraft** (multiplies spray recoil—turning sea water into jet-pack thrust and raft hyper-drive).

### 8.2 Delivery & Geometry Benders
Transform *what shape* your spray creates so stacked runs build in wildly different ways:
* **Wide Coat:** Sprays a thin surface veneer—skinning wet steel in insulating rubber, coating slick ice with rough foam footing, laying oil trails, or fireproofing timber walls.
* **Mortar:** Fires a slow, massive high-arc glob—seeding a wide buoyant foam raft hull in one shot, dropping instant barricade boulders, or lobbing flaming oil beacons across chasms.
* **Jet:** Fires a high-velocity, high-recoil beam—jet-skiing heavy armored rafts, boosting skyward over overhangs, or blasting far-off ledges into place.
* **Building-Shape Extensions *(Direction for Relic Pass)*:** Relics that reshape spray into **spanning bridges/ribbons** across air gaps, **scatter/burst clusters** for instant wide scaffolding, or **bouncing/ricochet globs** that bank around corners and up into overhangs.

### 8.3 Chemistry & Alchemy Mutators
Bend the world's physical and chemical rules in response to *how you build and move* (triggered on siphon, spray, impact, tank mix, altitude, or mid-air state):
* **Mix Catalyst:** Carrying multiple distinct materials in your tank multiplies sprayed volume or speed—rewarding messy, improvised mixed tanks over neat single-material hoarding.
* **Elemental Cadence:** Every *N*th shot arrives superheated, deeply frosted, oiled, or charged regardless of source—triggering surprise **Steam Geysers**, **Ice crusts**, **Magnetic pulses**, or **Explosions** mid-build.
* **Thermal Siphon:** Siphoning live hot, frosted, or charged matter supercharges spray cadence and reach for several seconds—rewarding active elemental harvesting.
* **Flash-Set / Transmute:** Sprayed wet rubble hardens instantly into sturdy masonry/permafrost on impact, or siphoning soft debris converts a fraction into buoyant foam or bouncy rubber.
* **Blast-Core / Magnetic Bore:** Amplifies Oil detonation lift/excavation radius, or imbues siphon pulses with magnetic pull that yanks nearby loose shards and relics straight into reach.
* **Altitude Amplifier:** Building higher above the waterline increases spray volume and reach—directly rewarding high-wire tower architecture once the city drowns.

### 8.4 Double-Edged Chaotic Relics (Slapstick Power)
High-impact building or mobility powers paired with volatile physical side-effects that fuel *Overcooked / Moving Out* hilarity:
* **Overpressure:** Dramatically multiplies shot size and building speed, *but* every burst kicks you backward violently—threatening to launch careless builders straight off their own roofs.
* **Volatile Sparks:** Boosts tank capacity and spray velocity, *but* high-speed impacts throw live sparks that can accidentally ignite nearby timber shelters—or **detonate** oiled surfaces into surprise blasts.
* **Slick Surge:** Hyper-charges spray cadence and raft thrust, *but* freshly sprayed surfaces start briefly wet/slippery—turning hasty staircases into comedy slides.
* **Skyhook Recoil:** Spraying downward while airborne gives huge upward rocket-boosts, turning tank stock into chaotic vertical flight—at the constant risk of overshooting into a fatal hard-ground landing.

---

## 9. Co-op Party Chaos & Replayability

* **Day-1 Mixed-Tank Synergy:** Because each player carries whatever mix they siphoned, squads naturally form live elemental combos from minute one—one player sprays sea water while another sprays frost-chilled rubble to build instant permafrost bridges, or one lays rubber pads while another hauls burning timber for tonight's Cold Snap hearth.
* **Shared Rafts & Coordinated Hauls:** Multiple teammates sculpt onto the same floating raft simultaneously, twin-jet backward to haul heavily ballasted hulls across daytime channels, and scramble over proximity voice when someone sprays too much concrete onto one corner and capsizes the boat—or when night falls mid-crossing and the harmful sea starts eating the hull out from under their feet.
* **Improvised Rescues & Self-Inflicted Disasters:** Every physical and chemical rule affects teammates equally. Catching a falling friend on a last-second sprayed rubber pad, launching a squadmate up a sheer wall with a well-timed **Steam Geyser** or **Oil blast-jump**, floating a downed teammate out of harmful night water on sprayed foam, accidentally waterproof-oiling your shelter roof right before a Thunderstorm spark blows the whole squad sky-high, or blasting a friend off a narrow tower with stacked Backdraft recoil creates effortless *PEAK* × *Overcooked* party comedy.
* **Emergent Squad Roles:** Individual relic pickups naturally turn teammates into distinct chaotic specialists mid-run ("the Mason" with huge Mortar walls, "the Alchemist" carrying live frost and fire, "the Rocketeer" boosting across Floating Islands with Backdraft + Rubber pads).
* **Roguelike Replayability:** Seeded procedural archipelagos, horizon weather schedules, and relic distributions allow solo runners and friend squads to restart instantly, race shared seeds, and discover new knowledge-lock shortcuts every run.

---

## 10. Detailed Systems Design Documents

Each core system and open tuning area from this GDD is specified in full in its own companion document in `docs/design-docs/` (numeric baselines remain open to hand-playtest refinement):

* **[elements-and-materials.md](elements-and-materials.md):** Complete 5×5 element reaction matrix, Oil always-explodes rule, 0-dmg/toybox elemental launches, scarce Rubber & Oil economy, all 25 engine materials mapped with hardness/buoyancy/fall tiers, 3 forging heat sources, open-sea reactions, and zero-decay mixed-tank rules.
* **[weather-and-nights.md](weather-and-nights.md):** Symmetric 3 Shelter-Rewarding (`Cold Snap`, `Storm Debris`, `Cyclone`) vs. 3 Relocation-Forcing (`Surge`, `Thunderstorm`, `Heatwave`) primary fronts, 2 paired modifiers (`Downpour`, `Fog`), Telegraphed Squalls & Lulls, Harmful Night Water & hull erosion, altitude squeeze, and 5-night pairing matrix.
* **[relics.md](relics.md):** Full 37-relic starter catalog across 4 color-coded tiers (Common / Uncommon / Rare / Chaotic) with opt-in look-before-you-grab inspection, composable `Shot` geometry modifiers, stacking curves, `dk_voxel` performance soft-caps, POI-weighted dealing, co-op scaling, and solo-permadeath guardrails.
* **[archipelago-and-pois.md](archipelago-and-pois.md):** Traversal-matched `WORLD_SCALE ≈ 1.5` elevation & sailing bands, *Wind Waker* layered horizon gravity, front-loaded scarce Rubber/Oil flood economy, concrete 3-approach (`Build × Chemistry/Launch`) blueprints for all 6 POI archetypes, and seed invariants.
* **[balancing-and-pacing.md](balancing-and-pacing.md):** 5-night clock & `[22, 32, 42, 42, 42] m` flood curve, Build × Chemistry/Launch traversal vs. `1:4` sprayer dig-to-build economy, Dawn-only `100 HP` healing model, hardness-scaled fall damage curve, zero-regen hazard lethality table, and 1–4 player scaling.
* **[world-readability.md](world-readability.md):** Zero-tutorial HUD vs. diegetic world split, 1st/3rd-person sprayer nozzle tells, all 8 midday horizon silhouettes (`front_sky.gd`), safe white Steam Geyser vs. lethal dark-red Surge steam contrast, squall/hazard telegraphs, surface-state readability, relic tier wisps, and co-op rescue cues.
