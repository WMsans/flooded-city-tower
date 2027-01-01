# Toy & Hazard Meshes

**Status:** Approved

**Why:** the 13 code-built hazards and toys (boxes, cylinders, tori) look like placeholders.

**Approaches:** swap visuals inside each script for downloaded models (picked: smallest change);
or author a `.tscn` per prop like the older toys (tidier, much more restructuring).

**Design:** models in `game/world/models/`, fitted to each prop's existing dimensions by one helper.
Collisions, behaviour, VFX and the lava/oil surface shaders are unchanged. The balance-beam plank stays
(live voxel fragment). Grate bars must keep matching their colliders. Tesla coil and cryo pipe are weak
picks the user accepted for now. Two CC-BY models are credited in `game/world/models/LICENSE.txt`.
