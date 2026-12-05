# Behaviour sweep

Written by `tests/test_sweep.gd`. A cell is alive when something happens that the pieces apart do not do.

**2215 of 3549 cells alive (62%)**; target 70%.

## Elements on materials: 188 of 315 alive (60%)

| | fire/dry | water/dry | charge/dry | frost/dry | wind/dry | fire/wet | water/wet | charge/wet | frost/wet | wind/wet | fire/frozen | water/frozen | charge/frozen | frost/frozen | wind/frozen |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| concrete | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| broken_concrete | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| brick | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| rock | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| moss_stone | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| weathered_stone | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| rubble | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | holds heat | · | holds heat | · | +38° |
| sand | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | holds heat | · | holds heat | · | +38° |
| timber | burns | wet +0.4 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| overgrowth | burns | wet +0.4 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| foliage | burns | wet +0.4 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| char | burns | wet +0.4 | · | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| steel | +101° | wet +0.4 | charged | slick | · | +48° | · | charged | shatters | wet -0.2 | +59° | · | charged | · | +39° |
| rusted_steel | +86° | wet +0.4 | charged | slick | · | +41° | · | charged | shatters | wet -0.2 | +52° | · | charged | · | +39° |
| rubber | burns | wet +0.4 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +35° |
| foam | burns | wet +0.4 | material foam -> -1 | slick | · | material foam -> -1 | · | charged | shatters | wet -0.2 | holds heat | · | holds heat | · | +32° |
| glass | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +37° |
| ice | frost +1.0 | frost +0.5 | frost +1.0 | slick | material ice -> -1 | material ice -> -1 | · | · | · | material ice -> -1 | · | · | · | · | +39° |
| snow | wet +0.7 | wet +0.3 | wet +1.0 | slick | material snow -> -1 | material snow -> -1 | · | · | · | wet -0.2 | · | · | · | · | +38° |
| permafrost | holds heat | wet +0.3 | holds heat | slick | material permafrost -> rubble | · | · | · | · | wet -0.2 | holds heat | · | holds heat | · | +38° |
| sludge | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | holds heat | · | holds heat | · | +31° |

## Devices glued to materials: 1108 of 1470 alive (75%)

| | concrete | broken_concrete | brick | rock | moss_stone | weathered_stone | rubble | sand | timber | overgrowth | foliage | char | steel | rusted_steel | rubber | foam | glass | ice | snow | permafrost | sludge |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| fan/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| fan/wet | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | blows wetness | x0.5 | x0.5 | x0.5 | blows wetness |
| fan/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| fan/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | x1.5 | x1.5 | x1.5 | x1.5 | · | · | x1.5 | · | · | · | · | · | -457° |
| fan/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | on | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| steering_stick/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| steering_stick/wet | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | x0.5 | x0.5 | x0.5 | · |
| steering_stick/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| steering_stick/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | · | · | · | · | -458° |
| steering_stick/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | on | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| balloon/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| balloon/wet | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | x0.5 | x0.5 | x0.5 | · |
| balloon/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| balloon/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | hot air | hot air | x1.5 | · | hot air | · | · | · | -457° |
| balloon/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | on | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| flame/dry | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | material ice -> -1 | material snow -> -1 | x1.5 | x1.5 |
| flame/wet | broken | broken | broken | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | broken | x0.5 | x0.5 | x0.5 | x1.5 |
| flame/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| flame/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| flame/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| shock/dry | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | radius x0.1 | radius x0.1 | x1.5 | x1.5 | x1.5 | material ice -> -1 | material snow -> -1 | x1.5 | x1.5 |
| shock/wet | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | radius x0.1 | x0.5 | x0.5 | x0.5 | radius x0.1 |
| shock/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| shock/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | x1.5 | material ice -> -1 | material snow -> -1 | x1.5 | x1.5 |
| shock/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | radius x0.1 | radius x0.1 | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| spring/dry | launch x0.8 | launch x0.8 | launch x0.9 | launch x0.9 | launch x0.9 | launch x0.9 | launch x0.7 | launch x0.8 | launch x0.8 | launch x0.8 | launch x0.8 | launch x0.7 | · | launch x0.9 | launch x2.0 | launch x0.7 | launch x0.7 | launch x0.7 | launch x0.8 | launch x0.9 | launch x0.7 |
| spring/wet | launch x0.8 | launch x0.8 | launch x0.9 | launch x0.9 | launch x0.9 | launch x0.9 | launch x0.7 | launch x0.7 | launch x0.8 | launch x0.8 | launch x0.8 | launch x0.7 | · | launch x0.9 | launch x2.0 | launch x0.7 | launch x0.7 | x0.5 | x0.5 | x0.5 | launch x0.7 |
| spring/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| spring/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | launch x0.9 | x1.5 | · | launch x0.7 | · | · | launch x0.7 | launch x0.7 |
| spring/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | launch x0.9 | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| time_bomb/dry | · | of broken_concrete | x1.5 | of rock | of moss_stone | x1.5 | of rubble | x1.5 | material timber -> -1 | of overgrowth | material foliage -> -1 | material char -> -1 | of steel | x1.5 | material rubber -> -1 | of foam | of glass | material ice -> -1 | of snow | of permafrost | of sludge |
| time_bomb/wet | · | of broken_concrete | wet -0.8 | of rock | of moss_stone | x1.5 | · | x1.5 | material timber -> -1 | of overgrowth | material foliage -> -1 | material char -> -1 | of steel | x1.5 | material rubber -> -1 | of foam | of glass | x0.5 | x0.5 | x0.5 | of sludge |
| time_bomb/frozen | x0.5 | x0.5 | material brick -> -1 | x0.5 | x0.5 | broken | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | material glass -> -1 | x0.5 | x0.5 | x0.5 | x0.5 |
| time_bomb/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | material timber -> -1 | material overgrowth -> -1 | material foliage -> -1 | material char -> -1 | x1.5 | +572° | material rubber -> -1 | · | of glass | material ice -> -1 | · | x1.5 | of sludge |
| time_bomb/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | x1.5 | x1.5 | material timber -> -1 | material overgrowth -> -1 | material foliage -> -1 | material char -> -1 | x1.5 | +713° | material rubber -> -1 | · | of glass | · | · | x1.5 | x1.5 |
| trigger/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| trigger/wet | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | senses | x0.5 | x0.5 | x0.5 | senses |
| trigger/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| trigger/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | · | · | · | · | -460° |
| trigger/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | senses | senses | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| rocket/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rocket/wet | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | x0.5 | x0.5 | x0.5 | · |
| rocket/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| rocket/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | · | x1.5 | · | · | · | · | · | -455° |
| rocket/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| cannon/dry | · | of broken_concrete | of brick | of rock | of moss_stone | of weathered_stone | of rubble | of sand | of timber | of overgrowth | of foliage | of char | of steel | of rusted_steel | of rubber | of foam | of glass | of ice | of snow | of permafrost | of sludge |
| cannon/wet | · | of broken_concrete | of brick | of rock | of moss_stone | of weathered_stone | · | · | of timber | of overgrowth | of foliage | of char | of steel | of rusted_steel | of rubber | of foam | of glass | x0.5 | x0.5 | x0.5 | of sludge |
| cannon/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| cannon/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | of steel | of rusted_steel | x1.5 | · | of glass | · | · | · | of sludge |
| cannon/charged | · | -880° | of brick | -880° | x1.5 | -880° | · | -880° | x1.5 | x1.5 | x1.5 | x1.5 | of steel | · | x1.5 | · | · | · | · | · | · |
| wheel/dry | grip x1.43 | grip x1.43 | grip x1.21 | grip x1.29 | grip x1.21 | grip x1.21 | grip x1.43 | grip x1.07 | · | grip x1.14 | grip x1.14 | · | grip x0.86 | grip x0.93 | grip x1.71 | grip x1.14 | grip x0.36 | grip x0.03 | grip x0.50 | grip x0.57 | grip x0.29 |
| wheel/wet | grip x1.43 | grip x1.43 | grip x1.21 | grip x1.29 | grip x1.21 | grip x1.21 | grip x0.29 | grip x0.29 | · | grip x1.14 | grip x1.14 | · | grip x0.86 | grip x0.93 | grip x1.71 | grip x1.14 | grip x0.36 | x0.5 | x0.5 | x0.5 | grip x0.29 |
| wheel/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| wheel/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | grip x0.86 | grip x0.93 | x1.5 | · | grip x0.36 | · | · | grip x1.43 | grip x0.29 |
| wheel/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | on | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| hover_plate/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| hover_plate/wet | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | x0.5 | x0.5 | x0.5 | · |
| hover_plate/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| hover_plate/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | · | x1.5 | · | · | · | · | · | -457° |
| hover_plate/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | on | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| stabilizer/dry | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| stabilizer/wet | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | x0.5 | x0.5 | x0.5 | · |
| stabilizer/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| stabilizer/burning | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | · | · | x1.5 | · | · | · | · | · | -458° |
| stabilizer/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | on | on | x1.5 | · | x1.5 | · | · | x1.5 | x1.5 |
| chiller/dry | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| chiller/wet | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| chiller/frozen | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 |
| chiller/burning | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | x0.5 | range x0.1 | range x0.1 | x0.5 | x1.5 | x0.5 | x0.5 | x0.5 | · | broken | · | · | x0.5 | x0.5 |
| chiller/charged | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x1.5 | x0.5 | x0.5 | x0.5 | range x0.1 | range x0.1 | x0.5 | x0.5 | x0.5 | x0.5 | · | x1.5 | · | · | x0.5 | x0.5 |

## Materials touching materials: 919 of 1764 alive (52%)

| | concrete | broken_concrete | brick | rock | moss_stone | weathered_stone | rubble | sand | timber | overgrowth | foliage | char | steel | rusted_steel | rubber | foam | glass | ice | snow | permafrost | sludge |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| concrete/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| concrete/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| concrete/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +34° | · | · | · |
| concrete/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| broken_concrete/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| broken_concrete/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| broken_concrete/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +34° | · | · | · |
| broken_concrete/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| brick/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| brick/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| brick/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +34° | · | · | · |
| brick/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| rock/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rock/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rock/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +34° | · | · | · |
| rock/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| moss_stone/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| moss_stone/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| moss_stone/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +34° | · | · | · |
| moss_stone/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| weathered_stone/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| weathered_stone/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| weathered_stone/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +34° | · | · | · |
| weathered_stone/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| rubble/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rubble/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rubble/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rubble/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| sand/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| sand/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| sand/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +41° | +37° | +36° | · |
| sand/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| timber/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +433° | +382° | burns | material foam -> -1 | +66° | wet +1.0 | material snow -> -1 | material permafrost -> rubble | burns |
| timber/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| timber/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +429° | +377° | burns | material foam -> -1 | +64° | material ice -> -1 | wet +1.0 | material permafrost -> rubble | burns |
| timber/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| overgrowth/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +396° | +350° | burns | material foam -> -1 | +61° | frost +1.0 | material snow -> -1 | material permafrost -> rubble | burns |
| overgrowth/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| overgrowth/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +397° | +351° | burns | material foam -> -1 | +61° | frost +1.0 | wet +1.0 | material permafrost -> rubble | burns |
| overgrowth/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| foliage/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +396° | +350° | burns | material foam -> -1 | +61° | frost +1.0 | material snow -> -1 | material permafrost -> rubble | burns |
| foliage/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| foliage/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +397° | +351° | burns | material foam -> -1 | +61° | frost +1.0 | wet +1.0 | material permafrost -> rubble | burns |
| foliage/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| char/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +543° | +481° | burns | material foam -> -1 | +85° | wet +0.9 | material snow -> -1 | material permafrost -> rubble | burns |
| char/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| char/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +310° | +260° | burns | burns | burns | wet +1.0 | material snow -> -1 | material permafrost -> rubble | burns |
| char/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| steel/burning | +104° | +104° | +104° | +104° | +106° | +104° | +112° | +104° | +96° | +96° | +97° | +99° | +74° | +78° | +121° | +127° | +116° | wet +0.6 | wet +0.7 | material permafrost -> rubble | +128° |
| steel/frozen | -47° | -47° | -47° | -47° | -47° | -47° | -50° | -47° | -44° | -44° | -44° | -46° | -30° | -32° | -47° | -50° | -46° | frost +0.6 | frost +0.7 | frost +0.7 | -50° |
| steel/charged | charged | charged | charged | charged | charged | charged | charged | charged | charged | charged | charged | +70° | charged | +39° | charged | charged | charged | +37° | +32° | +32° | charged |
| steel/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| rusted_steel/burning | +93° | +93° | +93° | +93° | +93° | +93° | +101° | +94° | +86° | +86° | +86° | +90° | +65° | +67° | +107° | +113° | +102° | wet +0.6 | wet +0.7 | material permafrost -> rubble | +113° |
| rusted_steel/frozen | -41° | -41° | -41° | -41° | -41° | -41° | -44° | -41° | -38° | -38° | -38° | -39° | · | · | -41° | -43° | -39° | frost +0.4 | frost +0.5 | frost +0.5 | -44° |
| rusted_steel/charged | +44° | +44° | +44° | +44° | +44° | +44° | +47° | +44° | +41° | +41° | +41° | +36° | charged | +39° | +44° | +47° | +42° | material ice -> -1 | material snow -> -1 | material permafrost -> rubble | +47° |
| rusted_steel/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| rubber/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +359° | +319° | +552° | material foam -> -1 | +59° | frost +1.0 | material snow -> -1 | material permafrost -> rubble | burns |
| rubber/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rubber/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +361° | +320° | +561° | material foam -> -1 | +57° | material ice -> -1 | wet +1.0 | material permafrost -> rubble | burns |
| rubber/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| foam/burning | broken | broken | broken | broken | broken | broken | broken | broken | burns | burns | burns | burns | +283° | +255° | burns | material foam -> -1 | +53° | frost +1.0 | material snow -> -1 | material permafrost -> rubble | broken |
| foam/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| foam/charged | broken | broken | broken | broken | broken | broken | broken | broken | burns | burns | burns | burns | +299° | +268° | burns | material foam -> -1 | +53° | frost +1.0 | wet +1.0 | material permafrost -> rubble | broken |
| foam/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| glass/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +51° | +46° | +46° | · |
| glass/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| glass/charged | +63° | +63° | +63° | +63° | +63° | +63° | +70° | +63° | +58° | +58° | +58° | +58° | +57° | +57° | +63° | +68° | +58° | +88° | +83° | +83° | +69° |
| glass/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| ice/burning | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | frost +0.3 | wet +0.3 | wet +0.3 | wet +0.3 |
| ice/frozen | -37° | -37° | -37° | -37° | -37° | -37° | -38° | -37° | -36° | -36° | -36° | -37° | -36° | -36° | -38° | -38° | -37° | frost +0.7 | frost +0.8 | frost +0.7 | -38° |
| ice/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +0.3 | wet +0.3 | wet +0.3 |
| ice/wet | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 |
| snow/burning | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | frost +0.3 | wet +0.3 | wet +0.3 | wet +0.3 |
| snow/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| snow/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +0.5 | wet +0.5 | wet +0.5 |
| snow/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| permafrost/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| permafrost/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| permafrost/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| permafrost/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |
| sludge/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| sludge/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| sludge/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| sludge/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 |

