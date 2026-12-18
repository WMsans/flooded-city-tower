# Risk of Rain 2: Items

211 passive items in Risk of Rain 2 (incl. Survivors of the Void, Seekers of the Storm, Alloyed Collective and Hallowed Concepts content), plus 46 equipment, pulled from the RoR2 wiki's item data module on 2026-12-17.

Source: https://riskofrain2.wiki.gg (`Module:Items/Data`, `Module:Equipment/Data`; descriptions are the in-game text as the wiki records it, with the wiki's colour markup stripped; may lag behind live patches). Items the wiki marks *unused* and untiered scrap/hidden items are left out.

## How items work (summary)

- Every item is **passive and stacks without limit**: pick up the same item again and its number grows (or a second effect triggers). A run is a pile of 100+ items; power comes from the pile, not from any one of them.
- **Tiers** are the rarity: Common (white) are small flat bonuses, Uncommon (green) add a reactive effect, Legendary (red) change how the whole run plays, Boss (yellow) are guaranteed rewards for a boss, **Lunar (blue)** are strong with a built-in cost, **Void (purple)** swap an ordinary item for a stranger version (they "corrupt" it).
- **Stack types** matter as much as the effect. `Linear` adds the same each stack (+15% attack speed per stack). `Hyperbolic` approaches a ceiling and never reaches it (15% block chance per stack, never 100%). `Exponential` multiplies. `Reciprocal` shortens a cooldown or timer with diminishing returns. `Special` is a custom rule.
- **Proc coefficient:** each hit carries a 0-1 multiplier on how often it can trigger on-hit items, so an item that fires an attack cannot chain forever through other items. This is the engine's built-in loop breaker.
- **Equipment** is one active item with a cooldown (the second kind of pick-up): a short-cooldown trick, often with no stacking.
- **Corrupt** and **Unlock** are recorded where the wiki lists them (an item's void version and the achievement that unlocks it).

Column key: **Item** name · **Effect** in-game text; the bracket after a number is the per-stack growth · **Stacking** how the first listed stat scales · **Tags** wiki categories (damage, utility, healing, technology, mobility, on-kill...) · **DLC** SotV Survivors of the Void, SotS Seekers of the Storm, AC Alloyed Collective, HC Hallowed Concepts (blank is the base game).

## Counts by tier

| Tier | Count |
|---|---|
| Common | 36 |
| Uncommon | 42 |
| Legendary | 36 |
| Boss | 25 |
| Lunar | 20 |
| Void | 14 |
| Meal | 5 |
| Hallowed | 11 |
| Hex | 14 |
| Page | 8 |
| Equipment (all kinds) | 46 |

## Common (white) (36)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Armor-Piercing Rounds | Deal an additional 20% damage (+20% per stack) to bosses. | Damage: linear | Damage, Technology |  |  |
| Backup Magazine | Add +1 (+1 per stack) charge of your Secondary skill. | Charge: linear | Utility, Technology |  |  |
| Bison Steak | Increases maximum health by 25 (+25 per stack). | Health: linear | Healing, OnKillEffect |  |  |
| Bolstering Lantern | Increase your attack speed by 10% (+3.5% per stack) for up to 3 (+1 per stack) enemies and allies within 20 meters. | Attack Speed: linear; Buff Stacks: linear | Damage, Utility | SotS |  |
| Bundle of Fireworks | Activating an interactable launches 8 (+4 per stack) fireworks that deal 300% base damage. | Fireworks: linear | Damage, InteractableRelated |  |  |
| Bustling Fungus | After standing still for 1 second, create a zone that heals for 4.5% (+2.25% per stack) of your health every second to all allies within 3m (+1.5m per stack). | Health per Second: linear; Radius: linear | Healing |  | Weeping Fungus |
| Cautious Slug | Increases base health regeneration by +3 hp/s (+3 hp/s per stack) while outside of combat. | Health Regen: linear | Healing |  |  |
| Chronic Expansion | Killing an enemy increases your damage by 3.5% (+1% per stack), up to 10 (+5 per stack), for 7s. Dealing damage refreshes the timer. | Damage: linear; Buff Stacks: linear | Damage, OnKillEffect | SotS |  |
| Crowbar | Deal +75% (+75% per stack) damage to enemies above 90% health. | Damage: linear | Damage |  |  |
| Delicate Watch | Increase damage by 20% (+20% per stack). Taking damage to below 25% health breaks this item. | Damage: linear | Damage, LowHealth | SotV |  |
| Eclipse Lite | When a skill comes off cooldown, gain a temporary barrier for 1% (+0.25% per stack) of your maximum health per second of the skill's base cooldown. | Barrier on cooldown: linear | Healing | AC |  |
| Elusive Antlers | Spawns orbs of energy nearby every 10s (-10% per stack), giving +12% movement speed up to 3 (+3 per stack) times for 12s. | Energy Orb Spawn Cooldown: special; Energy Orb Stacks: linear | Utility, MobilityRelated | SotS |  |
| Energy Drink | Sprint speed is improved by 25% (+25% per stack). | Sprint Speed: linear | Utility, SprintRelated, MobilityRelated |  |  |
| Focus Crystal | Increase damage to enemies within 13m by 20% (+20% per stack). | Damage: linear | Damage |  |  |
| Gasoline | Killing an enemy ignites all enemies within 12m (+4m per stack) for 150% base damage. Additionally, enemies burn for 150% (+75% per stack) base damage. | Damage: linear; Radius: linear | Damage, OnKillEffect |  |  |
| Hiker's Boots | Striking enemies from a higher elevation grants +1% (+1% per stack) critical strike chance and critical strike damage, up to 10 times. Lasts 10 seconds. | Crit chance: linear; Crit damage: linear | Damage | AC |  |
| Item Scrap, White | Does nothing. Prioritized when used with 3D Printers. |  |  |  |  |
| Lens-Maker's Glasses | Your attacks have a 10% (+10% per stack) chance to 'Critically Strike', dealing double damage. | Critical Chance: linear | Damage |  | Lost Seer's Lenses |
| Medkit | 2 seconds after getting hurt, heal for 20 plus an additional 5% (+5% per stack) of maximum health. | Heal: linear | Healing |  |  |
| Mocha | Increases attack speed by 7.5% (+7.5% per stack) and movement speed by 7% (+7% per stack). | Attack Speed: linear; Movement Speed: linear | Damage, Utility, MobilityRelated | SotV |  |
| Monster Tooth | Killing an enemy spawns a healing orb that heals for 8 plus an additional 2% (+2% per stack) of maximum health. | Health per Orb: linear | Healing, OnKillEffect |  |  |
| Oddly-shaped Opal | Increase armor by 100 (+100 per stack) while out of danger. | Armor: linear | Utility | SotV |  |
| Paul's Goat Hoof | Increases movement speed by 14% (+14% per stack). | Movement Speed: linear | Utility, MobilityRelated |  |  |
| Personal Shield Generator | Gain a shield equal to 8% (+8% per stack) of your maximum health. Recharges outside of danger. | Shield: linear | Utility, Technology |  |  |
| Power Elixir | Taking damage to below 25% health consumes this item, healing you for 75% of maximum health. |  | Healing, LowHealth | SotV |  |
| Repulsion Armor Plate | Reduce all incoming damage by 5 (+5 per stack). Cannot be reduced below 1. | Damage Reduction: linear | Utility, Technology |  |  |
| Roll of Pennies | Gain 3 (+3 per stack) gold on taking damage from an enemy. Scales over time. | Base Gold: linear | Utility | SotV |  |
| Rusted Key | A hidden cache containing an item (80%/20%) will appear in a random location on each stage. Opening the cache consumes this item. |  | Utility, OnStageBeginEffect |  | Encrusted Key |
| Soldier's Syringe | Increases attack speed by 15% (+15% per stack). | Attack Speed: linear | Damage |  |  |
| Sticky Bomb | 5% (+5% per stack) chance on hit to attach a bomb to an enemy, detonating for 180% TOTAL damage. | Chance: linear | Damage |  |  |
| Stun Grenade | 5% (+5% on stack) chance on hit to stun enemies for 2 seconds. | Chance: hyperbolic | Utility, Technology |  |  |
| Topaz Brooch | Gain a temporary barrier on kill for 15 health (+15 per stack). | Barrier: linear | Utility, Healing, OnKillEffect |  |  |
| Tougher Times | 15% (+15% per stack) chance to block incoming damage. Unaffected by luck. | Block Chance: hyperbolic | Utility |  | Safer Spaces |
| Tri-Tip Dagger | 10% (+10% per stack) chance to bleed an enemy for 240% base damage. | Chance to Bleed: linear | Damage |  | Needletick |
| Warbanner | On level up or starting the Teleporter event, drop a banner that strengthens all allies within 16m (+8m per stack). Raise attack and movement speed by 30%. | Radius: linear | Utility, MobilityRelated |  |  |
| Warped Echo | The next source of damage is reduced by 10% and spread into 3 (+1 per stack) hits. All echoed damage is non-lethal except for the final hit. Recharges every 15s. | Spread hits: linear | Utility, Technology | SotS |  |

## Uncommon (green) (42)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| AtG Missile Mk. 1 | 10% chance to fire a missile that deals 300% (+300% per stack) TOTAL damage. | Damage: linear | Damage |  | Plasma Shrimp |
| Bandolier | 18% (+10% per stack) chance on kill to drop an ammo pack that resets all skill cooldowns. | Chance: special | Utility, OnKillEffect, Technology |  |  |
| Berzerker's Pauldron | Killing 4 enemies within 1 second sends you into a frenzy for 6s (+4s per stack). Increases movement speed by 50% and attack speed by 100%. | Frenzy Duration: linear | Damage, OnKillEffect, MobilityRelated |  |  |
| Box of Dynamite | Gain Lt. Droneboy. While in combat, your drones drop sticks of dynamite that detonate for 240% damage (+85% per stack), stunning enemies. Recharges after 10 seconds. | Dynamite Damage: linear | Damage, Technology | AC |  |
| Breaching Fin | Grounded enemies hit with any skill are launched and stunned. Enemies hit while airborne are launched again up to 2 times (+1 per stack). Launched enemies take increased damage by 10% from all sources per launch. | Airborne launches: linear | Utility, Damage | SotS |  |
| Chance Doll | 40% (+10% per stack) chance to get higher rarity items from chance shrines on success. | Higher rarity chance: linear | Utility | SotS |  |
| Chronobauble | Slow enemies on hit for -60% movement speed for 2s (+2s per stack). | Slow Duration: linear | Utility |  | Tentabauble |
| Collector's Compulsion | Picking up an item or other collectible increases all stats by +3% for 20 seconds, up to 3 (+2 per stack) times. Barrels grant minor pickups. | Health, Health Regen, Movement Speed, Damage, Attack Speed, Crit Chance, Armor: linear; Buff stacks: linear | Utility, InteractableRelated, MobilityRelated | AC |  |
| Death Mark | Enemies with 4 or more debuffs are marked for death, increasing damage taken by 50% from all sources for 7 (+7 per stack) seconds. | Debuff Duration: linear | Damage |  |  |
| Faraday Spur | Moving around builds up charge, granting up to +160% movement speed and +200% jump height at 100%. At 25% charge or higher, jumping triggers an explosive discharge for 400% (+280% per stack) damage in a 5m to 32.3m (+7.5m per stack) area. | Explosive Discharge Damage: linear; Explosive Discharge Area: linear | Damage, SprintRelated, MobilityRelated, Technology | AC |  |
| Fuel Cell | Hold an additional equipment charge (+1 per stack). Reduce equipment cooldown by 15% (+15% per stack). | Charges: linear; Cooldown Reduction: exponential | Utility, EquipmentRelated, Technology |  | Lysate Cell |
| Ghor's Tome | 4% (+4% on stack) chance on kill to drop a treasure worth $25. Scales over time. | Drop Chance: linear | Utility, OnKillEffect |  |  |
| Harvester's Scythe | Gain 5% critical chance. Critical strikes heal for 8 (+4 per stack) health. | Heal: linear | Healing |  |  |
| Hopoo Feather | Gain +1 (+1 per stack) maximum jump count. | Extra Jump: linear | Utility, MobilityRelated |  |  |
| Hunter's Harpoon | Killing an enemy increases movement speed by 125%, fading over 1 (+0.5 per stack) seconds. | Duration: linear | Utility, MobilityRelated | SotV |  |
| Ignition Tank | Ignite effects deal +300% (+300% per stack) more damage over time. | Damage: linear | Damage | SotV |  |
| Infusion | Killing an enemy increases your health permanently by 1 (+1 per stack), up to a maximum of 100 (+100 per stack) health. | Max Health Increase: linear; Health Per Kill: linear | Utility, Healing, OnKillEffect |  |  |
| Item Scrap, Green | Does nothing. Prioritized when used with 3D Printers. |  |  |  |  |
| Kinetic Dampener | Increases armor by 30 (+30 per stack) while you have a shield. When shield breaks, release a stunning pulse for 100% damage plus an amount equal to 100% (+10% per stack) of your max shield. Grants a shield for 4% of your max health. | Armor: linear; Shield Break Damage: linear | Healing, Utility | AC |  |
| Kjaro's Band | Hits that deal more than 400% damage also blasts enemies with a runic flame tornado, dealing 300% (+300% per stack) TOTAL damage over time. Recharges every 10 seconds. | Damage: linear | Damage |  | Singularity Band |
| Leeching Seed | Dealing damage heals you for 1 (+1 per stack) health. | Heal: linear | Healing |  |  |
| Lepton Daisy | Release a healing nova during the Teleporter event, healing all nearby allies for 50% of their maximum health. Occurs 1 (+1 per stack) times. | Healing Nova: linear | Healing, HoldoutZoneRelated |  |  |
| Luminous Shot | Activating Secondary skill stores up to 5 charges (+1 per stack). Requires 3 charges for your Primary skill to fire lightning strikes, dealing 175% TOTAL damage (+50% per stack) each. Reduces Secondary skill cooldown by 20%. | Bonus damage: linear; Max charges: linear | Damage, Utility, Technology | SotS |  |
| Noxious Thorn | Gain 10% chance to bleed an enemy. On killing an enemy, transfer 33% of every debuff stack to 1 enemy (+1 per stack) within 20m (+5m per stack). | Targets: linear; Radius: linear | Damage | SotS |  |
| Old Guillotine | Instantly kill Elite monsters below 13% (+13% per stack) health. | Threshold: hyperbolic | Damage |  |  |
| Old War Stealthkit | Falling below 25% health causes you to gain 40% movement speed and invisibility for 5s. Recharges every 30 seconds (-50% per stack). | Cooldown: exponential | Utility, LowHealth, MobilityRelated, Technology |  |  |
| Prayer Beads | Grows by gaining experience, storing 20% (+5% per stack) bonus stats (health, regeneration, and damage). On removal, gain all stored stats. | Stats stored: linear | Utility | SotS |  |
| Predatory Instincts | Critical strikes increase attack speed by 12%. Maximum cap of 36% (+24% per stack) attack speed. | Attack Speed Cap: linear | Damage |  |  |
| Razorwire | Getting hit causes you to explode in a burst of razors, dealing 160% damage. Hits up to 5 (+2 per stack) targets in a 25m (+10m per stack) radius | Targets: linear; Radius: linear | Damage |  |  |
| Red Whip | Leaving combat boosts your movement speed by 30% (+30% per stack). | Movement Speed : linear | Utility, MobilityRelated |  |  |
| Regenerating Scrap | Does nothing. Prioritized when used with Uncommon 3D Printers. At the start of each stage, it regenerates. |  | Utility, OnStageBeginEffect | SotV |  |
| Rose Buckler | Increase armor by 30 (+30 per stack) while sprinting. | Armor: linear | Utility, SprintRelated, MobilityRelated |  |  |
| Runald's Band | Hits that deal more than 400% damage also blasts enemies with a runic ice blast, slowing them by 80% for 3s (+3s per stack) and dealing 250% (+250% per stack) TOTAL damage. Recharges every 10 seconds. | Slow Duration: linear; Damage: linear | Damage |  | Singularity Band |
| Sale Star | Gain an extra item on the first chest opened per stage. Each additional Sale Star increases the chance of getting more items by 5%. | Extra item chance: hyperbolic | Utility | SotS |  |
| Shipping Request Form | A delivery containing 2 items (79%/20%/1%) will appear in a random location on each stage. (Increases rarity chances of the items per stack). | Rarity: special | Utility, OnStageBeginEffect | SotV |  |
| Shuriken | Activating your Primary skill also throws a shuriken that deals 400% (+100% per stack) base damage. You can hold up to 3 (+1 per stack) shurikens which all reload over 10 seconds. | Damage: linear; Shurikens: linear | Damage | SotV |  |
| Squid Polyp | Activating an interactable summons a Squid Turret that attacks nearby enemies at 100% (+100% per stack) attack speed. Lasts 30 seconds. | Attack Speed: linear | Damage, InteractableRelated |  |  |
| Ukulele | 25% chance to fire chain lightning for 80% TOTAL damage on up to 3 (+2 per stack) targets within 20m (+2m per stack). | Targets: linear; Radius: linear | Damage |  | Polylute |
| Unstable Transmitter | Falling below 25% health gives you a temporary barrier and a dimensional aura that bleeds and teleports away enemies for 8s. Enemies killed by the aura extend the duration by 1s. At the start of each stage, it regenerates. |  | Utility, LowHealth, Technology | SotS |  |
| War Horn | Activating your Equipment gives you +70% attack speed for 8s (+4s per stack). | Duration: linear | Damage, EquipmentRelated |  |  |
| Wax Quail | Jumping while sprinting boosts you forward by 10m (+10m per stack). | Boost: linear | Utility, SprintRelated, MobilityRelated |  |  |
| Will-o'-the-wisp | On killing an enemy, spawn a lava pillar in a 12m (+2.4m per stack) radius for 350% (+280% per stack) base damage. | Damage: linear; Radius: linear | Damage, OnKillEffect |  | Voidsent Flame |

## Legendary (red) (36)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| 57 Leaf Clover | All random effects are rolled +1 (+1 per stack) times for a favorable outcome. | Luck: linear | Utility |  | Benthic Bloom |
| Aegis | Healing past full grants you a temporary barrier for 50% (+50% per stack) of the amount you healed. | Healing Converted: linear | Utility, Healing |  |  |
| Alien Head | Reduce skill cooldowns by 25% (+25% per stack). | Cooldown: exponential | Utility |  |  |
| Ben's Raincoat | Prevents 1 (+1 per stack) debuff and instead grants a temporary barrier for 10% of maximum health. Recharges every 5 seconds. | Debuffs Blocked: linear | Utility, Healing | SotV |  |
| Bottled Chaos | Trigger a random equipment effect 1 (+1 per stack) time(s). | Effects: linear | Utility, EquipmentRelated | SotV |  |
| Brainstalks | Upon killing an elite monster, enter a frenzy for 4s (+4s per stack) where skills have no cooldowns. | Duration: linear | Utility, OnKillEffect |  |  |
| Brilliant Behemoth | All your attacks explode in a 4m (+1.5m per stack) radius for a bonus 60% TOTAL damage to nearby enemies. | Explosion Radius: linear | Damage, Technology |  |  |
| Ceremonial Dagger | Killing an enemy fires out 3 homing daggers that deal 150% (+150% per stack) base damage. | Damage: linear | Damage, OnKillEffect |  |  |
| Defensive Microbots | Shoot down 1 (+1 per stack) projectiles within 20m every 0.5 seconds. Recharge rate scales with attack speed. | Projectiles Shot: linear | Utility, Technology |  |  |
| Dio's Best Friend | Upon death, this item will be consumed and you will return to life with 3 seconds of invulnerability. | Uses: linear | Utility |  | Pluripotent Larva |
| Electric Boomerang | 15% chance on hit to fire an electric boomerang that slices through enemies dealing 120% base damage and deals an additional 120% (+120% per stack) base damage per second and stuns all enemies hit. Can strike enemies on the way back. | Initial Damage: linear; Damage per second: linear | Damage, Technology | SotS |  |
| Frost Relic | Killing an enemy surrounds you with an ice storm that deals 1200% damage per second and slows enemies by 80% for 1.5s. The storm grows with every kill, increasing its radius by 2m. Stacks up to 18m (+12m per stack). | Maximum Radius: linear | Damage, OnKillEffect |  |  |
| Growth Nectar | Grants 4% increase to ALL stats for each buff, up to a maximum of 4 (+4 per stack). | Health, Health Regen, Movement Speed, Damage, Attack Speed, Crit Chance, Armor: linear; Buff stacks: linear | Utility, MobilityRelated | SotS |  |
| H3AD-5T v2 | Increase jump height. Creates a 5m-100m radius kinetic explosion on hitting the ground, dealing 1000%-10000% base damage that scales up with fall distance. Recharges in 10 (-50% per stack) seconds. | Cooldown: reciprocal | Utility, Damage, MobilityRelated, Technology |  |  |
| Happiest Mask | Killing enemies has a 7% chance to spawn a ghost of the killed enemy with 1500% damage. Lasts 30s (+30s per stack). | Ghost Duration: linear | Damage, Utility, OnKillEffect |  |  |
| Hardlight Afterburner | Add +2 (+2 per stack) charges of your Utility skill. Reduces Utility skill cooldown by 33%. | Charges: linear | Utility, Technology |  |  |
| Interstellar Desk Plant | On kill, plant a healing fruit seed that grows into a plant after 5 seconds. The plant heals for 10% of maximum health every second to all allies within 5m (+5m per stack). Lasts 10 seconds. | Radius: linear | Healing, OnKillEffect |  |  |
| Item Scrap, Red | Does nothing. Prioritized when used with 3D Printers. |  |  |  |  |
| Laser Scope | Critical Strikes deal an additional 100% damage (+100% per stack). | Damage: linear | Damage, Technology | SotV |  |
| N'kuhana's Opinion | Store 100% (+100% per stack) of healing as Soul Energy. After your Soul Energy reaches 10% of your maximum health, fire a skull that deals 250% (+250% per stack) damage plus an amount equal to 250% of your Soul Energy. | Soul Energy conversion: linear; Damage (Base): linear | Damage |  |  |
| Networked Suffering | Infect up to 4 (+2 per stack) enemies with a computer virus that duplicates 45% of all damage taken and sends it to a global damage pool. Every 3 seconds, ALL infected enemies suffer 100% pooled damage. | Maximum Enemies Infected: linear | Damage, Technology | AC |  |
| Orphaned Core | Gain a friendly Solus unit that launches itself at enemies for 400% (+400% per stack) damage. The unit inherits your movement speed items and deals more damage the faster it moves. The unit can be pet to cleanse negative effects. Recharges after 15 seconds. | Solus Unit Damage: linear | Damage, Technology | AC |  |
| Pocket I.C.B.M. | All missile items and equipment fire an additional 2 missiles. Increase missile damage by 0% (+50% per stack). | Damage: linear | Damage, Technology | SotV |  |
| Rejuvenation Rack | Heal +100% (+100% per stack) more. | Heal: linear | Healing |  |  |
| Resonance Disc | Killing 4 enemies in 7 seconds charges the Resonance Disc. The disc launches itself toward a target for 300% base damage (+300% per stack), piercing all enemies it doesn't kill, and then explodes for 4000% base damage (+4000% per stack). Returns to the user, striking all enemies along the way for 300% base damage (+300% per stack). | Damage: linear; Explosion: linear | Damage, OnKillEffect, Technology |  |  |
| Runic Lens | 3% chance on hit to call down a meteor, dealing 2000% base damage. Every 100% attack damage dealt increases the activation chance by 3% (+3% per stack) and damage by 150% (+50% per stack). | Meteor chance per 100% damage: linear; Meteor bonus damage per 100% damage: linear | Damage | SotS |  |
| Sentient Meat Hook | 20% (+20% per stack) chance on hit to fire homing hooks at up to 10 (+5 per stack) enemies for 100% TOTAL damage. | Chance: hyperbolic; Targets: linear | Damage, Technology |  |  |
| Shattering Justice | After hitting an enemy 5 times, reduce their armor by 60 for 8 (+8 per stack) seconds. | Duration: linear | Damage |  |  |
| Sonorous Whispers | When a large monster is killed it will always drop an item. All elites have a 5% chance of dropping an item (+1% per stack). | Elite drop chance: linear | Utility | SotS |  |
| Soulbound Catalyst | Kills reduce equipment cooldown by 4s (+2s per stack). | Cooldown Reduction: linear | Utility, OnKillEffect, EquipmentRelated |  |  |
| Spare Drone Parts | Gain Col. Droneman. Drones gain +25% (+25% per stack) attack speed and cooldown reduction. Drones gain 10% chance to fire a missile on hit, dealing 150% TOTAL damage. Drones gain an automatic chain gun that deals 6x50% damage, bouncing to 2 enemies. | Attack Speed: linear; Cooldown Reduction: exponential | Damage, Technology | SotV |  |
| Substandard Duplicator | Picking up an item gives you a temporary copy of itself. Temporary items last an additional 10 (+10 per stack) seconds. Does not work with printers. | Temporary item duration increase: linear | Utility, Technology | AC |  |
| Symbiotic Scorpion | 100% chance on hit to reduce armor by 2 (+2 per stack) permanently. | Armor Reduction: linear | Damage | SotV |  |
| Unstable Tesla Coil | Fire out lightning that hits 3 (+2 per stack) enemies for 200% base damage every 0.5s. The Tesla Coil switches off every 10 seconds. | Targets: linear | Damage, Technology |  |  |
| Wake of Vultures | Gain the power of any killed elite monster for 8s (+5s per stack). | Duration: linear | Utility, Damage, OnKillEffect |  |  |
| War Bonds | During boss events, 5 missiles bombard the area, dealing 2.5% (+2.5 per stack) of bosses' Max Health in damage. Before the boss event, gain additional missiles, up to a maximum of 20 (+5 per stack), per 50 gold gained. Gold requirement scales with time. | Damage: linear; Max Missiles: linear | Damage, Technology | SotS |  |

## Boss (yellow) (25)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Artifact Key | A stone shard with immense power. |  | ObjectiveRelated |  |  |
| Charged Perforator | 10% chance on hit to down a lightning strike, dealing 500% (+500% per stack) damage. | Damage: linear | Damage |  | Newly Hatched Zoea |
| Defense Nucleus | Killing elite monsters spawns an Alpha Construct with bonus 300% damage and 300% health. Limited to 4 (+4 per stack). | Max Constructs: linear | Damage, OnKillEffect | SotV | Newly Hatched Zoea |
| Empathy Cores | Every 30 seconds, summon two Solus Probes that gain +100% (+100% per stack) damage per ally on your team. | Probe Damage: linear | Utility, Technology |  | Newly Hatched Zoea |
| Encrypted Cerebellum | Contains encrypted remnants of the Collective network. Needs to be decrypted before it can be returned. |  | ObjectiveRelated | AC |  |
| Exposed Cerebellum | A swarming data nexus representing the Collective network. Can be given to a powerful entity. |  | ObjectiveRelated | AC |  |
| Faulty Conductor | Every 15 (-20% per stack) seconds, release a wave of electricity that energizes nearby allies for 7 seconds. Energized allies gain +30% attack and movement speed, and ALWAYS land critical strikes with electric items and attacks. | Item cooldown: hyperbolic | Damage, Utility, Technology | AC | Newly Hatched Zoea |
| Functional Coupler | Hold 1 additional equipment (+1 per stack). Press the interact and equipment buttons to cycle through held equipment. | Extra equipment(s): linear | EquipmentRelated, Technology | AC | Newly Hatched Zoea |
| Genesis Loop | Falling below 25% health causes you to explode, dealing 6000% base damage. Recharges every 30 seconds (-50% per stack). | Recharge Speed: linear | Damage, LowHealth |  | Newly Hatched Zoea |
| Halcyon Seed | Summon Aurelionite during the teleporter event. It has 100% (+50% per stack) damage and 100% (+100% per stack) health. | Health: linear; Damage: linear | Utility, HoldoutZoneRelated |  | Newly Hatched Zoea |
| Irradiant Pearl | Increases ALL stats by 10% (+10% per stack). | Health: linear; Health Regen: linear; Movement Speed: linear; Damage: linear; Attack Speed: linear; Crit Chance: linear; Base Armor Multiplier: linear | Damage, Healing, Utility, MobilityRelated |  | Newly Hatched Zoea |
| Item Scrap, Yellow | Does nothing. Prioritized when used with 3D Printers. |  |  |  | Newly Hatched Zoea |
| Little Disciple | Fire a tracking wisp for 300% (+300% per stack) damage. Fires every 1.6 seconds while sprinting. Fire rate increases with movement speed. | Damage: linear | Damage, SprintRelated, MobilityRelated |  | Newly Hatched Zoea |
| Mired Urn | While in combat, the nearest 1 (+1 per stack) enemies to you within 13m will be 'tethered' to you, dealing 100% damage per second, applying tar, and healing you for 100% of the damage dealt. | Tethered Enemies: linear | Healing |  | Newly Hatched Zoea |
| Molten Perforator | 10% chance on hit to call forth 3 magma balls from an enemy, dealing 300% (+300% per stack) damage each. | Damage: linear | Damage |  | Newly Hatched Zoea |
| Mycelium Cap | Nullifies fall damage. Hitting the ground at a great enough speed creates 3 damaging spore clouds on impact that deal 1000% (+200% per stack) damage each over 10s. | Cloud Damage: linear | Utility, MobilityRelated | HC |  |
| Peace Flower | During The Wake, these flowers can be picked up and used to heal Soul Conduits, restoring 33% of their maximum health and damaging nearby foes within 50m for 2000% damage. |  |  | HC |  |
| Pearl | Increases maximum health by 10% (+10% per stack). | Health: linear | Utility |  | Newly Hatched Zoea |
| Planula | Heal from incoming damage for 15 (+15 per stack). | Healing: linear | Damage |  | Newly Hatched Zoea |
| Prison Matrix | Gain +50% armor. Can be placed in a Matrix Terminal. |  | ObjectiveRelated | AC |  |
| Queen's Gland | Every 30 seconds, summon a Beetle Guard with bonus 300% damage and 100% health. Can have up to 1 (+1 per stack) Guards at a time. | Beetle Guard: linear | Utility |  | Newly Hatched Zoea |
| Sentry Key | Gain +15% move speed. Can be placed in a Sentry Terminal or used for decryption. |  | ObjectiveRelated | AC |  |
| Shatterspleen | Critical Strikes bleed enemies for 240% base damage. Bleeding enemies explode on death for 400% (+400% per stack) damage, plus an additional 15% (+15% per stack) of their maximum health. | Damage (Base): linear; Damage (Max HP): linear | Damage |  | Newly Hatched Zoea |
| Titanic Knurl | Increase maximum health by 40 (+40 per stack) and base health regeneration by +1.6 hp/s (+1.6 hp/s per stack). | Maximum Health: linear; Health Regen: linear | Utility, Healing |  | Newly Hatched Zoea |
| Whispering Fragment | Every 5 kills, gain a temporary orbiting spirit that attacks with you up to 3 (+1 per stack) times, firing a projectile that explodes in a 8m radius for 360% base damage. | Spirit Attacks: linear | Damage, OnKillEffect | HC |  |

## Lunar (blue): a power with a price (20)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Beads of Fealty | Seems to do nothing... but... |  |  |  |  |
| Brittle Crown | 30% chance on hit to gain 2 (+2 per stack) gold. Scales over time. Lose gold on taking damage equal to 100% (+100% per stack) of the maximum health percentage you lost. | Gold Gained: linear; Gold Lost: linear | Utility |  |  |
| Corpsebloom | Heal +100% (+100% per stack) more. All healing is applied over time. Can heal for a maximum of 10% (-50% per stack) of your health per second. | Heal: linear; Maximum Heal: reciprocal | Healing |  |  |
| Defiant Gouge | Using a Shrine summons enemies nearby. Scales over time. | Enemy Difficulty: linear | Utility |  |  |
| Egocentrism | Every 3 (-50% per stack) seconds, gain an orbiting bomb that detonates on impact for 360% damage, up to a maximum of 3 bombs (+1 per stack). Every 60 seconds, a random item is converted into this item. | Charge time: reciprocal; Max orbs: linear | Utility | SotV |  |
| Essence of Heresy | Replace your Special Skill with Ruin. Dealing damage adds a stack of Ruin for 10 (+10 per stack) seconds. Activating the skill detonates all Ruin stacks at unlimited range, dealing 300% damage plus 120% damage per stack of Ruin. Recharges after 8 (+8 per stack) seconds. | Ruin Duration: linear; Cooldown: linear | Damage |  |  |
| Eulogy Zero | Items have a 5% (+5% per stack) chance to become a Lunar item instead. | Effect chance: linear | Utility | SotV |  |
| Focused Convergence | Teleporters charge 30% (+30% per stack) faster, but the size of the Teleporter zone is 50% (-50% per stack) smaller. | Charge Speed: linear; Teleporter Zone: reciprocal | Utility, HoldoutZoneRelated |  |  |
| Gesture of the Drowned | Reduce Equipment cooldown by 50% (+15% per stack). Forces your Equipment to activate whenever it is off cooldown. | Cooldown Reduction: exponential | Utility, EquipmentRelated |  |  |
| Hooks of Heresy | Replace your Secondary Skill with Slicing Maelstrom. Charge up a projectile that deals 875% damage per second to nearby enemies, exploding after 3 seconds to deal 700% damage and root enemies for 3 (+3 per stack) seconds. Recharges after 5 (+5 per stack) seconds. | Root Duration: linear; Cooldown: linear | Damage |  |  |
| Light Flux Pauldron | Decrease skill cooldowns by 50% (+50% per stack). Decrease attack speed by 50% (+50% per stack). | Skill Cooldowns: exponential; Attack Speed: reciprocal | Utility | SotV |  |
| Longstanding Solitude | On level up gain a free unlock for the next purchase (+1 per stack) but all gold is converted to experience. Anything that costs gold is increased by 50% (+50% per stack). | Free unlock: linear; Cost increase: linear; Experience received: linear | Utility, Damage | SotS |  |
| Mercurial Rachis | Creates a Ward of Power in a random location nearby that buffs both enemies and allies within 16m (+50% per stack), causing them to deal +50% damage. | Range: exponential | Utility |  |  |
| Neutronium Weight | Reduces your stats while in combat, but send this item to an enemy on hit. On death, this item will be sent to its holder's killer. Reduces damage by 30% (+10% per stack), attack speed by 30% (+10% per stack), movement speed by 30% (+10% per stack), and armor by 35 (+15 per stack). | Attack Damage, Attack Speed, Movement Speed: exponential; Armor: linear | Utility, OnKillEffect | AC |  |
| Purity | All skill cooldowns are reduced by 2 (+1 per stack) seconds. All random effects are rolled +1 (+1 per stack) times for an unfavorable outcome. | Cooldown Reduction: linear; Luck: linear | Utility |  |  |
| Shaped Glass | Increase base damage by 100% (+100% per stack). Reduce maximum health by 50% (+50% per stack). | Damage: exponential; Health Reduction: exponential | Damage |  |  |
| Stone Flux Pauldron | Increase max health by 100% (+100% per stack). Reduce movement speed by 50% (+50% per stack). | Max Health: linear; Speed: reciprocal | Utility | SotV |  |
| Strides of Heresy | Replace your Utility Skill with Shadowfade. Fade away, becoming intangible and gaining +30% movement speed. Heal for 25% (+25% per stack) of your maximum health. Lasts 3 (+3 per stack) seconds. | Heal: linear; Duration: linear | Utility |  |  |
| Transcendence | Convert all but 1 health into regenerating shields. Gain 50% (+25% per stack) maximum health. | Maximum Health: linear | Utility |  |  |
| Visions of Heresy | Replace your Primary Skill with Hungering Gaze. Fire a flurry of tracking shards that detonate after a delay, dealing 120% base damage. Hold up to 12 charges (+12 per stack) that reload after 2 seconds (+2 per stack). | Charges: linear; Reload: linear | Damage |  |  |

## Void (purple): corrupts a normal item into a trade-off (14)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Benthic Bloom | Upgrades 3 (+3 per stack) random items to items of the next higher rarity at the start of each stage. Corrupts all 57 Leaf Clovers. | Items upgraded: linear | Utility, OnStageBeginEffect | SotV |  |
| Encrusted Key | A hidden cache containing an item (60%/30%/10%) will appear in a random location on each stage. Opening the cache consumes this item. Corrupts all Rusted Keys. |  | Utility, OnStageBeginEffect | SotV |  |
| Lost Seer's Lenses | Your attacks have a 0.5% (+0.5% per stack) chance to instantly kill a non-Boss enemy. Corrupts all Lens-Maker's Glasses. | Kill chance: linear | Damage | SotV |  |
| Lysate Cell | Add +1 (+1 per stack) charge of your Special skill. Corrupts all Fuel Cells. | Charges: linear | Utility | SotV |  |
| Needletick | 10% (+10% per stack) chance to collapse an enemy for 400% base damage. Corrupts all Tri-Tip Daggers. | Chance to Collapse: linear | Damage | SotV |  |
| Newly Hatched Zoea | Every 60 (-50% per stack) seconds, gain a random Void ally. Can have up to 1 (+1 per stack) allies at a time. Corrupts all yellow items. | Charge time: reciprocal; Max allies: linear | Utility | SotV |  |
| Plasma Shrimp | Gain a shield equal to 10% of your maximum health. While you have a shield, hitting an enemy fires a missile that deals 40% (+50% per stack) TOTAL damage. Corrupts all AtG Missile Mk. 1s. | Damage: linear | Damage, Technology | SotV |  |
| Pluripotent Larva | Upon death, this item will be consumed and you will return to life with 3 seconds of invulnerability, and all of your items that can be corrupted will be. Corrupts all Dio's Best Friends. | Uses: linear | Utility | SotV |  |
| Polylute | 25% chance to fire lightning for 60% TOTAL damage up to 3 (+3 per stack) times. Corrupts all Ukuleles. | Hits: linear | Damage | SotV |  |
| Safer Spaces | Blocks incoming damage once. Recharges after 15 seconds (-10% per stack) Corrupts all Tougher Times. | Recharge: exponential | Utility | SotV |  |
| Singularity Band | Hits that deal more than 400% damage also fire a black hole that draws enemies within 15m into its center. Lasts 5 seconds before collapsing, dealing 100% (+100% per stack) TOTAL damage. Recharges every 20 seconds. Corrupts all Runald's and Kjaro's Bands. | Damage: linear | Damage, Utility | SotV |  |
| Tentabauble | 5% (+5% per stack) chance on hit to root enemies for 1s (+1s per stack). Corrupts all Chronobaubles. | Root chance: hyperbolic; Duration: linear | Utility | SotV |  |
| Voidsent Flame | Upon hitting an enemy at full health, spawn a lava pillar in a 12m (+2.4m per stack) radius for 260% (+156% per stack) base damage. Corrupts all Will-o'-the-wisps. | Damage: linear; Radius: linear | Damage | SotV |  |
| Weeping Fungus | Heals for 2% (+2% per stack) of your health every second while sprinting. Corrupts all Bustling Fungi. | HP per second: linear | Healing, SprintRelated, MobilityRelated | SotV |  |

## Meal (5)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Hearty Stew | Increases regeneration by +2.5 (+2.5 per stack) HP/s. At full health, your regeneration is added to your base damage. | Base Health Regen: linear | Utility, Healing | AC |  |
| Quick Fix | Increases bonus health and regeneration gains by 50% (+15% per stack). Does not affect bonuses from leveling up. | Non level Health Regen & Max Health: linear | Healing | AC |  |
| Sautéed Worms | On hit, 10% chance to summon a spectral wyrm that seeks out and damages and ignites enemies for 500% (+500% per stack) TOTAL damage per second for 10 seconds. | TOTAL Damage per second: linear | Damage | AC |  |
| Seared Steak | Increases maximum health by 50 (+50 per stack), plus an additional 5% (+5% per stack) of your max health. | Flat Health: linear; Max Health: linear | Healing | AC |  |
| Ultimate Meal | At full health, all random effects are rolled +2 (+2 per stack) extra times for a better outcome. | Luck: linear | Healing | AC |  |

## Hallowed (11)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Corpse Lily | Release an expanding cloud of noxious fumes during the Teleporter event that periodically inflicts stacking Blight for up to 180% (+60% per team's stack) damage per second, averaged among team members. The cloud expands as the event progresses, growing in size by 1% (+0.15% per stack) per 1% event charge. | Blight Damage per Second: linear; Cloud Growth per 1% Charge: linear | Damage, HoldoutZoneRelated | HC |  |
| Dream Crucible | When another item goes on cooldown or is consumed, 10% (+10% per stack) chance for this item to go on cooldown or be consumed instead. Dream Crucible cannot restore itself. At the start of each stage, it regenerates. | Absorb Chance: special | Utility | HC |  |
| Earthbound Vessel | Gain 3 (+2 per stack) extra jumps that recharge after being grounded for 5 seconds (-25% per stack). Each unused jump increases armor by 5. | Extra Jumps: linear; Recharge Delay: reciprocal | Utility, MobilityRelated | HC |  |
| Infernal Mark | After hitting an enemy with skills 10 times, stun and soul-brand that enemy for 5s (+5s per stack). Soul-branded enemies draw attention and have friendly fire enabled. Once soul-branding wears off, the target cannot be soul-branded again for 15 seconds. | Soul-brand Duration: linear | Utility | HC |  |
| Nightmare Demon | 20% chance on hit to haunt an enemy with a Nightmare Demon. Damaging a haunted enemy charges the demon. Upon reaching a charge of 1600% damage, hitting the demon with any skill causes it to explode for 600% (+600% per stack) base damage and activate all your On-kill effects. | Explosion Damage: linear | Damage, OnKillEffect | HC |  |
| Ritual Helmet | Sprinting grants a charge for every 10m (-10% per stack) traveled, up to a maximum of 10 charges. Once fully charged, move 10% faster and sprinting grants an additional 5% move speed per second, conjuring a phantasmal skull. When the skull collides with an enemy, it consumes a charge and deals 300% (+100% per stack) base damage, scaling with movement speed. | Distance per Charge: reciprocal; Skull Damage: linear | Damage, SprintRelated, MobilityRelated | HC |  |
| Sanguine Chalice | 10% chance to bleed an enemy. Your bleed damage heals you for 0.5% (+0.5% per stack) of your maximum health per tick. | Heal per Bleed Tick: linear | Healing | HC |  |
| Stained Scimitar | Gain 1% (+1% per stack) lifesteal. Healing 10% of your maximum health spawns an orbiting ghost blade for 5s, up to a maximum of 6 (+6 per stack). Each blade deals 100% damage on impact, plus an additional 240% as bleed damage. Activating your Secondary skill fires all blades forward. | Lifesteal: linear; Max Blades: linear | Damage | HC |  |
| Totem of Avarice | Hits that deal more than 400% damage also turn enemies within 5m (+5m per stack) into gold for 5s. Enemies turned into gold are immobilized and drop +50% (+50% per stack) more gold in the form of treasures. Recharges every 10 seconds. | Radius: linear; Bonus Gold: linear | Utility | HC |  |
| Vengeful Spirit | Gain 1 (+1 per stack) protective spirit that absorbs 50% of all damage taken. If the spirit is killed, become vengeful for the rest of the stage, gaining a 40% increased attack speed and 20% reduced skill cooldowns for 15s (+15s per stack) whenever an ally is killed. | Spirits: linear; Buff Duration: linear |  | HC |  |
| Vile Censer | Gain a 10% chance on hit to stun. Hitting a stunned target with a skill releases tendrils of black smoke, dealing 200% (+100% per stack) base damage and chaining to all other enemies within 14m (+4m per stack). This effect can repeat. | Tendril Damage: linear; Chain Radius: linear | Damage | HC |  |

## Hex (14)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Hex of Acceleration | All ground becomes slippery, hindering movement. Your acceleration is reduced by 40% (+30% per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Acceleration Reduction: hyperbolic | MobilityRelated | HC |  |
| Hex of Blindness | Reduces your vision to 100m (-50% per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Vision Range: exponential |  | HC |  |
| Hex of Famine | All healing is reduced by 40% (+40% per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Healing Reduction: hyperbolic | Healing | HC |  |
| Hex of Greed | Every 18 seconds, share a copy of 1 (+1 per stack) random item from your inventory with 3 enemies. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Items Shared: linear |  | HC |  |
| Hex of Haunting | Summons 2 (+1 per stack) Poltergeists every 30 seconds (-25% per stack) that haunts an interactable. Haunted interactables float and get thrown towards you, dealing damage. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Poltergeist Interval: reciprocal |  | HC |  |
| Hex of Leaping | Jumping reduces your jump height by 25%. Your jump height returns gradually over 6s (+6 per stack). Additionally, reduces the amount of distance you can fall without taking fall damage. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Recovery Time: linear | MobilityRelated | HC |  |
| Hex of Loss | Every 30 seconds, 10% of the items in your inventory (+10% per stack) become disabled. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Items Disabled: linear | SprintRelated, MobilityRelated | HC |  |
| Hex of Mimicry | Summons a Mimic every 30 seconds (-10% per stack). The Mimic gains a 0% increase to ALL stats (+10% per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Mimic Interval: reciprocal; Mimic Stat Bonus: linear |  | HC |  |
| Hex of Misfortune | Activating an interactable has a 50% chance to give 1 (+1 per stack) random debuff. Shrines of Chance guarantee a random debuff on failure and none on success. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Debuffs: special |  | HC |  |
| Hex of Ossification | Killing an enemy grants 100% (+100% per stack) of their maximum health as temporary barrier to all enemies within 30m (+15m per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Barrier Granted: linear; Radius: linear |  | HC |  |
| Hex of Pain | Reduces your maximum health by 30% (+30% per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Max Health Reduction: hyperbolic |  | HC |  |
| Hex of Patience | Standing outside of the Teleporter's radius harms you by 1% of your maximum health. Every 10s spent outside of the Teleporter multiplies the damage by 12.5% (+12.5% per stack). This effect applies to your allies as well. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Multiplier per 10s: linear | HoldoutZoneRelated | HC |  |
| Hex of Rain | Increases Difficulty by 25% (+25% per stack). Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Difficulty Increase: special |  | HC |  |
| Hex of Strife | The Teleporter receives 1 (+1 per stack) Shrine of the Mountain effects, without the extra rewards. Can be cleansed at a Hallowed Shrine to reveal a Hallowed item. | Mountain Shrine Effects: linear | HoldoutZoneRelated, InteractableRelated | HC |  |

## N'tormat Page (8)

| Item | Effect | Stacking | Tags | DLC | Corrupted by |
|---|---|---|---|---|---|
| Clarity | Unlocks the ritual Clarity within the N'tormat. Refreshes your skill and equipment cooldowns on use, and grants a 75% reduction for 10 seconds. |  |  | HC |  |
| Dark Alchemy | Unlocks the ritual Dark Alchemy within the N'tormat. Downgrades a targeted item to a lesser tier, while also dropping an extra copy. |  |  | HC |  |
| Fanatic Summons | Unlocks the ritual Fanatic Summons within the N'tormat. Summons 10 Lynx Pups, who rapidly bite foes for 100% damage. |  |  | HC |  |
| Purify | Unlocks the ritual Purify within the N'tormat. Cut the max health of nearby enemies by 50%. Bosses and strong enemies resist this effect. |  |  | HC |  |
| Reincarnation | Unlocks the ritual Reincarnation within the N'tormat. Kills you. If brought to the right location, allows you to travel to other locations. |  |  | HC |  |
| Shadow Cloak | Unlocks the ritual Shadow Cloak within the N'tormat. Cloak yourself and your allies in shadow for 30 seconds, becoming invisible, gaining 40% movement speed, and 100 armor. |  |  | HC |  |
| Shredded Page | Does nothing. What did you think would happen? |  |  | HC |  |
| Warp Gate | Unlocks the ritual Warp Gate within the N'tormat. Conjures a Warp Gate that can be used to explosively teleport to anywhere you can see. On arrival, spatial backlash damages enemies for 150% to 15000% based on distance traveled. Applies Freeze to enemies you hit. Limited to 4 uses per stage. |  |  | HC |  |

## Equipment

One slot, active use, cooldown in seconds.

### Standard (30)

| Equipment | Effect | Cooldown | Duration |
|---|---|---|---|
| Blast Shower | Cleanse all negative effects. Includes debuffs, damage over time, and nearby projectiles. | 20 |  |
| Deus Ex Machina | Briefly enter a countering stance that lets you parry any and ALL damage. A successful parry nullifies incoming damage, reduces your equipment cooldown by 75%, and grants Blessing, causing your next attack to ALWAYS activate your on-hit effects. | 60 |  |
| Disposable Missile Launcher | Fire a swarm of 12 missiles that deal 12x300% damage. | 45 | 1.5 |
| Eccentric Vase | Create a quantum tunnel of up to 1000m in length. Lasts 30 seconds. | 45 |  |
| Executive Card | Whenever you make a gold purchase, get 10% of the spent gold back. If the purchase is a multishop terminal, the other terminals will remain open. | 0.1 |  |
| Foreign Fruit | Instantly heal for 50% of your maximum health. | 45 |  |
| Forgive Me Please | Throw a cursed doll out that triggers any On-Kill effects you have every 1 second for 8 seconds. | 45 | 8 |
| Fuel Array | Looks like it could power something. EXTREMELY unstable... |  |  |
| Gnarled Woodsprite | Gain a Woodsprite follower that heals for 1.5% of your maximum health/second. Can be sent to an ally to heal them for 10% of their maximum health. | 15 |  |
| Goobo Jr. | Spawn a gummy clone that has 300% damage and 300% health. Expires in 30 seconds. | 100 | 30 |
| Gorag's Opus | All allies enter a frenzy for 7 seconds. Increases movement speed by 50% and attack speed by 100%. | 45 | 7 |
| Jade Elephant | Gain 500 armor for 5 seconds. | 45 | 5 |
| Milky Chrysalis | Sprout wings and fly for 15 seconds. Gain +20% movement speed and boost forwards when jumping for the duration. | 60 | 15 |
| Molotov (6-Pack) | Throw 6 molotov cocktails that ignites enemies for 500% base damage. Each molotov leaves a burning area for 200% damage per second. | 45 |  |
| Ocular HUD | Gain +100% Critical Strike Chance for 8 seconds. | 60 | 8 |
| Preon Accumulator | Fires preon tendrils, zapping enemies within 35m for up to 600% damage/second. On contact, detonate in an enormous 20m explosion for 4000% damage. | 140 |  |
| Primordial Cube | Fire a black hole that draws enemies within 30m into its center. Lasts 10 seconds | 60 | 10 |
| Radar Scanner | Reveal all interactables within 500m for 10 seconds. | 45 | 10 |
| Recycler | Transform an Item or Equipment into a different one. Can only be converted into the same tier one time. | 45 |  |
| Remote Caffeinator | Request an Eclipse Zero Vending Machine from the UES Safe Travels. Delivery guaranteed in 5 seconds, dealing 2000% damage. Heal up to 3 targets for 25% of their maximum health. | 60 |  |
| Royal Capacitor | Call down a lightning strike on a targeted monster, dealing 3000% damage and stunning nearby monsters. | 20 |  |
| Sawmerang | Throw three large saw blades that slice through enemies for 3x400% damage. Also deals an additional 3x100% damage per second while bleeding enemies. Can strike enemies again on the way back. | 45 |  |
| Seed of Life | Revive dead, friendly Survivors upon activation. Dying while holding this Equipment returns only you to life. Reviving gives 3s of invulnerability and consumes the equipment. | 60 |  |
| Seed of Life (Consumed) | Plant a sprout at the target location which drops healing orbs that heal for 2% life (maximum health). | 15 |  |
| Super Massive Leech | Heal for 20% of the damage you deal. Lasts 8 seconds. | 60 | 8 |
| The Back-up | Call 4 Strike Drones to fight for you. Lasts 25 seconds. | 100 | 25 |
| The Crowdfunder | Fires a continuous barrage that deals 100% damage per bullet. Costs $1 per bullet. Cost increases over time. |  |  |
| Trophy Hunter's Tricorn | Execute any enemy capable of spawning a unique reward, and it will drop that item. Equipment is consumed on use. | 0 |  |
| Trophy Hunter's Tricorn (Consumed) | Looks kinda cool, but that's about it. | 60 |  |
| Volcanic Egg | Turn into a draconic fireball for 5 seconds. Deal 500% damage on impact. Detonates at the end for 800% damage. | 30 | 5 |

### Lunar (with a price) (5)

| Equipment | Effect | Cooldown | Duration |
|---|---|---|---|
| Effigy of Grief | ALL characters within are slowed by 50% and have their armor reduced by 20. Can place up to 5. | 15 |  |
| Glowing Meteorite | Rain meteors from the sky, damaging ALL characters for 600% damage per blast. Lasts 20 seconds. | 140 | 20 |
| Helfire Tincture | Ignite ALL characters within 15m for 12s. Deal 5% of your maximum health/second as burning as damage. The burn is 0.5x stronger on yourself, 0.25x stronger on allies, and 24x stronger on enemies. | 45 | 12 |
| Spinel Tonic | Drink the Tonic, gaining a boost for 20 seconds. Increases damage by +100%. Increases attack speed by +70%. Increases armor by +20. Increases maximum health by +50%. Increases passive health regeneration by +300%. Increases movespeed by +30%. When the Tonic wears off, you have a 20% chance to gain a Tonic Affliction, reducing all of your stats by -5% (-5% per stack). | 60 | 20 |
| Totem of Sacrifice | Spawn a temporary Altar of Sacrifice. Nearby allies receive friendly fire. After 60s, it distributes rewards that scale based on the number and strength of enemies and allies killed within its radius. Equipment is consumed on use. |  |  |

### Elite aspects (drop from elite enemies) (11)

| Equipment | Effect | Cooldown | Duration |
|---|---|---|---|
| Aurelionite's Blessing | Become an aspect of radiance. | 25 |  |
| Her Biting Embrace | Become an aspect of ice. |  |  |
| His Reassurance | Become an aspect of earth. |  |  |
| His Spiteful Boon | Become an aspect of spite. |  |  |
| Ifrit's Distinction | Become an aspect of fire. |  |  |
| N'kuhana's Rebirth | Become an Aspect of Death. |  |  |
| N'kuhana's Retort | Become an aspect of corruption. |  |  |
| Of One Mind | Become an aspect of the Collective. |  |  |
| Shared Design | Become an aspect of perfection. |  |  |
| Silence Between Two Strikes | Become an aspect of lightning. |  |  |
| Spectral Circlet | Become an aspect of incorporeality. |  |  |
