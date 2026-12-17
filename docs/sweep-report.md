# Behaviour sweep

Written by `tests/test_sweep.gd`. A cell is alive when something happens that the pieces apart do not do.

**1204 of 2079 cells alive (58%)**.

## Elements on materials: 188 of 315 alive (60%)

| | fire/dry | water/dry | charge/dry | frost/dry | wind/dry | fire/wet | water/wet | charge/wet | frost/wet | wind/wet | fire/frozen | water/frozen | charge/frozen | frost/frozen | wind/frozen |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| concrete | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| broken_concrete | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| brick | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| rock | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| moss_stone | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| weathered_stone | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +34° |
| rubble | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | holds heat | · | holds heat | · | +39° |
| sand | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | holds heat | · | holds heat | · | +39° |
| timber | burns | +31° | burns | +31° | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| overgrowth | burns | wet +0.3 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| foliage | burns | wet +0.3 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| char | burns | +39° | · | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +37° |
| steel | +85° | wet +0.4 | charged | slick | · | +37° | · | charged | shatters | wet -0.2 | +48° | · | charged | · | +39° |
| rusted_steel | +71° | wet +0.4 | charged | slick | · | +30° | · | charged | shatters | wet -0.2 | +42° | · | charged | · | +39° |
| rubber | burns | wet +0.3 | burns | slick | · | burns | · | charged | shatters | wet -0.2 | · | · | · | · | +35° |
| foam | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | shatters | wet -0.2 | holds heat | · | holds heat | · | +32° |
| glass | holds heat | wet +0.4 | holds heat | slick | · | holds heat | · | charged | · | wet -0.2 | · | · | · | · | +37° |
| ice | wet +0.2 | wet +0.3 | · | slick | material ice -> -1 | material ice -> -1 | · | · | · | material ice -> -1 | · | · | · | · | +40° |
| snow | wet +0.7 | wet +0.4 | wet +1.0 | wet +0.5 | material snow -> -1 | material snow -> -1 | · | · | · | wet -0.2 | · | · | · | · | +39° |
| permafrost | holds heat | wet +0.3 | wet +0.3 | slick | material permafrost -> rubble | · | · | · | · | wet -0.2 | holds heat | · | holds heat | · | +39° |
| sludge | holds heat | wet +0.4 | holds heat | slick | material sludge -> rubble | holds heat | · | charged | · | wet -0.2 | holds heat | · | holds heat | · | material sludge -> rubble |

## Materials touching materials: 1016 of 1764 alive (58%)

| | concrete | broken_concrete | brick | rock | moss_stone | weathered_stone | rubble | sand | timber | overgrowth | foliage | char | steel | rusted_steel | rubber | foam | glass | ice | snow | permafrost | sludge |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| concrete/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet -0.5 | wet -0.3 | wet -0.4 |
| concrete/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| concrete/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +33° | material -1 -> snow | -34° | wet -0.3 |
| concrete/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| broken_concrete/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet -0.5 | · | wet -0.4 |
| broken_concrete/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| broken_concrete/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +33° | material -1 -> snow | -34° | wet -0.3 |
| broken_concrete/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| brick/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet -0.5 | wet -0.3 | wet -0.4 |
| brick/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| brick/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +33° | material -1 -> snow | -34° | wet -0.3 |
| brick/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | wet +0.2 |
| rock/burning | · | · | · | · | · | · | · | · | · | · | wet +0.3 | · | · | · | · | · | wet +0.3 | · | wet -0.5 | wet -0.3 | wet -0.4 |
| rock/frozen | · | · | wet +0.2 | · | · | · | · | · | wet +0.3 | · | · | · | · | · | · | · | · | · | · | · | · |
| rock/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +33° | material -1 -> snow | -34° | wet -0.3 |
| rock/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| moss_stone/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet -0.5 | wet -0.3 | wet -0.4 |
| moss_stone/frozen | · | · | · | · | · | wet +0.2 | · | · | · | · | · | wet +0.3 | · | · | · | · | · | frost +0.7 | · | · | · |
| moss_stone/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +33° | material -1 -> snow | -34° | wet -0.3 |
| moss_stone/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | wet +0.2 |
| weathered_stone/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet -0.3 | wet -0.3 | wet -0.4 |
| weathered_stone/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| weathered_stone/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +33° | material -1 -> snow | -34° | wet -0.3 |
| weathered_stone/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| rubble/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +1.0 | wet -0.3 | wet -0.4 |
| rubble/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rubble/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +1.0 | -34° | wet -0.3 |
| rubble/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | frost -1.0 | wet +0.5 | wet +0.2 |
| sand/burning | · | · | · | · | · | · | · | · | · | · | wet +0.3 | · | · | · | · | · | wet +0.3 | · | wet +1.0 | +35° | wet -0.4 |
| sand/frozen | · | · | wet +0.2 | · | · | · | · | · | wet +0.2 | · | · | · | · | · | · | · | · | · | · | · | · |
| sand/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +42° | wet +1.0 | +37° | +31° |
| sand/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| timber/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +351° | +305° | burns | burns | +89° | material ice -> -1 | material snow -> -1 | wet -0.3 | material sludge -> rubble |
| timber/frozen | · | wet +0.4 | · | · | wet +0.4 | wet +0.2 | · | wet +0.3 | · | · | wet +0.2 | · | · | · | · | · | · | · | · | · | · |
| timber/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +347° | +301° | burns | burns | +87° | material ice -> -1 | burns | -34° | frost +1.0 |
| timber/wet | wet +0.5 | wet +0.4 | wet +0.5 | wet +0.5 | wet +0.4 | wet +0.2 | wet +0.5 | wet +0.2 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +32° | frost -1.0 | +32° | frost +1.0 |
| overgrowth/burning | burns | burns | burns | wet +0.3 | burns | wet +0.4 | burns | burns | burns | burns | burns | burns | +320° | +281° | burns | burns | +86° | material ice -> -1 | material snow -> -1 | wet -0.2 | material sludge -> rubble |
| overgrowth/frozen | · | · | · | wet +0.4 | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +0.6 | · | · |
| overgrowth/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +318° | +278° | burns | burns | +84° | material ice -> -1 | burns | material permafrost -> rubble | material sludge -> rubble |
| overgrowth/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.4 | +37° | frost +1.0 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | frost +1.0 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | frost +1.0 | wet +0.6 | wet +0.5 | wet +0.2 |
| foliage/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +316° | +315° | burns | burns | +85° | material ice -> -1 | material snow -> -1 | wet -0.3 | material sludge -> rubble |
| foliage/frozen | wet +0.4 | · | +33° | · | · | wet +0.4 | wet +0.3 | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| foliage/charged | wet +0.4 | burns | burns | burns | burns | burns | wet +0.2 | burns | burns | burns | burns | burns | +305° | +313° | burns | burns | +83° | material ice -> -1 | burns | -34° | material sludge -> rubble |
| foliage/wet | wet +0.4 | wet +0.5 | +44° | wet +0.5 | wet +0.5 | wet +0.4 | wet +0.3 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +32° | frost -1.0 | +32° | wet +0.2 |
| char/burning | burns | wet +0.3 | burns | wet +0.3 | burns | burns | burns | burns | burns | burns | burns | burns | +444° | +412° | burns | +36° | +106° | material ice -> -1 | material snow -> -1 | +36° | material sludge -> rubble |
| char/frozen | · | · | wet +0.4 | · | +46° | · | · | · | +38° | · | · | · | · | · | · | · | · | · | wet +0.6 | · | · |
| char/charged | burns | burns | wet +0.4 | burns | burns | burns | burns | burns | burns | burns | burns | burns | +335° | +300° | burns | +36° | +66° | material ice -> -1 | wet +1.0 | material permafrost -> rubble | material sludge -> rubble |
| char/wet | +32° | wet +0.5 | wet +0.4 | wet +0.5 | +51° | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +32° | wet +0.6 | wet +0.5 | wet +0.2 |
| steel/burning | +91° | +83° | +91° | +75° | +98° | +85° | +99° | +92° | +87° | +73° | +92° | +86° | +59° | +61° | +93° | +85° | +98° | wet +0.6 | wet +0.7 | wet -0.3 | +76° |
| steel/frozen | -35° | wet +0.4 | -35° | -33° | wet +0.4 | wet +0.4 | -38° | wet +0.3 | -33° | -31° | wet +0.3 | wet +0.4 | · | · | -35° | -36° | -38° | frost +1.0 | · | frost +0.3 | -37° |
| steel/charged | charged | charged | charged | charged | charged | +39° | +35° | +32° | charged | +37° | +36° | +77° | charged | +48° | +33° | +41° | +36° | material ice -> -1 | wet +1.0 | -34° | +40° |
| steel/wet | wet +0.5 | wet +0.4 | wet +0.5 | wet +0.5 | wet +0.4 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.2 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +31° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| rusted_steel/burning | +77° | +76° | +78° | +71° | +79° | +67° | +86° | +77° | +73° | +71° | +75° | +67° | +50° | +52° | +81° | +80° | +78° | wet +0.6 | wet +0.7 | material permafrost -> rubble | +78° |
| rusted_steel/frozen | · | · | · | wet +0.5 | · | wet +0.3 | -32° | · | · | wet +0.4 | · | · | · | · | · | wet +0.3 | · | · | · | wet +0.3 | -32° |
| rusted_steel/charged | +43° | +49° | +49° | +50° | +47° | +47° | +61° | +68° | +62° | +62° | +63° | +35° | charged | +40° | +67° | +70° | +65° | material ice -> -1 | wet +1.0 | +52° | +64° |
| rusted_steel/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.3 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.2 | wet +0.5 | +33° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| rubber/burning | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +280° | +289° | +520° | burns | +82° | material ice -> -1 | wet +1.0 | wet -0.3 | wet +0.4 |
| rubber/frozen | wet +0.4 | · | · | · | · | wet +0.4 | wet +0.3 | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| rubber/charged | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | burns | +280° | +288° | +536° | burns | +80° | material ice -> -1 | material -1 -> snow | -34° | material sludge -> rubble |
| rubber/wet | wet +0.4 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.4 | wet +0.2 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +31° | frost -1.0 | wet +0.5 | wet +0.2 |
| foam/burning | · | wet +0.3 | · | wet +0.3 | · | · | · | · | · | wet +0.3 | wet +0.3 | · | · | · | · | · | · | · | wet +1.0 | wet -0.2 | wet -0.4 |
| foam/frozen | · | · | wet +0.2 | wet +0.2 | wet +0.4 | · | · | · | wet +0.6 | · | wet +0.3 | · | · | · | wet +0.5 | · | · | · | · | · | · |
| foam/charged | · | · | +80° | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +1.0 | · | wet -0.3 |
| foam/wet | wet +0.5 | wet +0.5 | wet +0.4 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +30° | frost -1.0 | wet +0.5 | material sludge -> rubble |
| glass/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | +49° | wet +1.0 | wet -0.3 | wet -0.4 |
| glass/frozen | · | wet +0.2 | wet +0.3 | wet +0.3 | · | · | · | · | wet +0.3 | · | · | · | · | · | · | · | · | wet +0.2 | · | · | · |
| glass/charged | +46° | +47° | +47° | +47° | +47° | wet +0.2 | +63° | +58° | +54° | +54° | +51° | +53° | +53° | +53° | +58° | +63° | +53° | +83° | material -1 -> snow | -34° | +64° |
| glass/wet | wet +0.5 | wet +0.4 | wet +0.3 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.2 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | +31° | frost -1.0 | wet +0.5 | wet +0.2 |
| ice/burning | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.4 | frost +0.4 | wet +0.3 | frost +1.0 | wet +0.3 |
| ice/frozen | -33° | -34° | -34° | -33° | -34° | -33° | -34° | -34° | -34° | -34° | -34° | -34° | -33° | -34° | -34° | -34° | -33° | frost +0.6 | frost +1.0 | frost +0.6 | -35° |
| ice/charged | +41° | +70° | +66° | +67° | +66° | +66° | +82° | +70° | +69° | +69° | +74° | +84° | wet +0.5 | +39° | +64° | +66° | +76° | material ice -> -1 | wet +1.0 | +65° | +75° |
| ice/wet | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.4 | wet +0.3 | wet +0.3 | wet +0.2 | wet +0.3 | wet +0.3 | wet +0.2 | wet +0.2 | wet +0.3 | wet +0.4 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | frost -1.0 | wet +0.3 | frost +0.9 |
| snow/burning | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.3 | wet +0.4 | wet +0.4 | wet +0.3 | wet +0.4 | wet +0.4 | wet +0.4 | wet +0.4 | wet +0.4 | wet +0.3 | wet +0.4 | wet +0.4 | frost +0.5 | wet +0.3 | wet +1.0 | wet +0.3 |
| snow/frozen | wet +0.4 | · | wet +0.3 | · | · | · | wet +0.3 | · | wet +0.2 | · | · | · | frost +0.5 | · | · | · | · | · | · | · | · |
| snow/charged | +69° | +72° | +44° | +71° | +71° | +71° | +77° | +79° | +78° | +71° | +71° | +84° | wet +0.5 | +44° | +74° | +70° | +63° | material ice -> -1 | wet +1.0 | +67° | +77° |
| snow/wet | wet +0.4 | wet +0.7 | wet +0.3 | wet +0.7 | wet +0.5 | wet +0.5 | wet +0.2 | wet +0.5 | wet +0.3 | wet +0.5 | wet +0.5 | wet +0.5 | frost +1.0 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | frost -1.0 | wet +0.5 | material sludge -> rubble |
| permafrost/burning | · | wet +0.3 | · | · | · | · | · | · | · | · | · | frost +0.3 | · | · | · | · | · | · | wet -0.5 | wet -0.3 | frost +0.4 |
| permafrost/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +0.2 | · | · | · | · | wet +0.3 | · |
| permafrost/charged | · | · | +65° | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | material -1 -> snow | -34° | wet -0.3 |
| permafrost/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | frost -1.0 | wet +0.5 | material sludge -> rubble |
| sludge/burning | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | frost -0.6 | wet +0.3 | wet -0.2 |
| sludge/frozen | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · |
| sludge/charged | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | · | wet +1.0 | -34° | material sludge -> rubble |
| sludge/wet | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | wet +0.5 | frost -1.0 | wet +0.5 | material sludge -> rubble |

