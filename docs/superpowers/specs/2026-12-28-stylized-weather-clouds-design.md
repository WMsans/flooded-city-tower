# Stylized Modular Weather & Cloud System — Design

Source: design conversation on 2026-12-28. **(user)** = decided by the creator; **(my call)** = filled in, open to correction.
Builds on [day-night-cycle](2026-12-07-day-night-cycle-design.md), [weather-and-nights](../../design-docs/weather-and-nights.md), and [world-readability](../../design-docs/world-readability.md).

---

## 1. Intent & Why

The current weather and sky presentation is too rough to serve either atmosphere or gameplay readability:

- **Sky & forecast ([city_world.tscn](../../../game/world/city_world.tscn), [sky.gd](../../../game/look/sky.gd), [front_sky.gd](../../../game/look/front_sky.gd)):** A bare `ProceduralSkyMaterial` with no clouds, stars, or storm deck, paired with 48-column flat unshaded cardboard strips pinned 1,500 m out that never advance overhead and are both ugly and hard to recognize.
- **Active night storm feel ([weather.gd](../../../game/run/weather.gd), [storm_debris.gd](../../../game/run/storm_debris.gd)):** No rain, snow, or heat-haze visuals at all; 24 tiny boxes for wind streaks; a 0.15 s rigid box for lightning; 16 tiny cubes for Surge steam; plain `BoxMesh` falling debris; and flat uniform fog with `fog_sky_affect = 0.0` (so the sky stays crisp while the city washes out).

Because **Flooded City Tower** has no HUD weather forecast or countdown clock, players rely directly on the sky to read tonight's front(s) and upwind direction from midday, and rely on visceral storm feedback at night to feel the contrast between exposed danger and built shelter.

### Aesthetic North Stars **(user)**
- **Sky, clouds, lighting & storm mood:** *The Legend of Zelda: Breath of the Wild* and *PEAK* — bold, painterly, cel-friendly silhouettes and cohesive atmospheric color shifts, never realistic or noisy.
- **Wind:** *The Legend of Zelda: The Wind Waker* — sweeping, sharp-edged white curved curl/spiral wind ribbons slicing cleanly through the air.
- **Spatial role of clouds:** Climbing *into* or *above* 3D clouds at Floating Island / Beacon Spire height (150–290 m) is **not** needed. Clouds belong to the sky/horizon backdrop; local weather FX live around the player.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Modular node/particle-per-piece architecture (user):** Every cloud type, incoming front formation, and wind/weather element is its own dedicated `Node3D` / `MeshInstance3D` / `GPUParticles3D` piece with its own shader and FX—easy to inspect, tune, or swap individually without touching a monolithic uber-shader.
- **Unmistakable midday horizon forecast (zero HUD):** All 8 fronts (`Cold Snap`, `Storm Debris`, `Cyclone`, `Surge`, `Thunderstorm`, `Heatwave`, `Downpour`, `Fog`)—including 2-front pairings on Nights 3–5—read clearly on the upwind horizon (`-weather.heading`) from midday (`DAY` progress ≥ 0.5) using genuine stylized meteorological cues rather than abstract polygon strips.
- **Rolling storm lifecycle:** Incoming fronts physically advance and expand from the upwind horizon at midday to full overhead storm presence by Nightfall, breathe with `weather.squall()` (`lull` → `telegraph` → `squall`), and clear rapidly at Dawn.
- **Visceral, shelter-aware night storm FX:** Every front delivers distinct stylized local weather around the player that visibly quiets or parts under player-built roofs and behind leeward windbreaks **(my call)**.
- **Cohesive pipeline fit:** Works cleanly alongside Godot 4.8 Forward+, `CelEffect` (`PRE_TRANSPARENT`), `VoxelWater` sky reflections, `FloodUnderwater` fog handoff, and the 64 fps `DynamicResolution` target **(my call)**.

### Non-Goals
- **No gameplay or balance changes (my call):** Weather damage, squall/lull durations, chemistry ticks, wind forces, debris hardness rules, lightning targeting, and flood rise remain unchanged in `weather.gd`, `wind.gd`, `storm_debris.gd`, and `flood.gd`.
- **No volumetric cloud traversal (user):** No 3D raymarched clouds to climb inside or walk above.
- **No external addons or plugins (my call):** Pure Godot 4.8 GDScript, procedural/authored meshes, `GPUParticles3D`, and `.gdshader` files—zero third-party dependencies.
- **No audio authoring (my call):** Audio cues are out of scope (clean signals remain available for future SFX hookup).
- **No tests:** Per `AGENTS.md`, no automated tests or `tests/` directory may be created.

### Anti-Goals (Failure Modes to Prevent)
- Fronts looking like flat cardboard polygons, or paired fronts overlapping into an unreadable soup at midday.
- Sky/horizon cloud meshes clipping *in front* of distant skyscrapers, Floating Islands, or the Beacon Spire, or picking up noisy outlines/dark luminance clamping from `CelEffect`.
- Rain, blizzard snow, or *Wind Waker* cyclone ribbons pouring straight through a roofed shelter or leeward windbreak wall.
- Fog turning the city solid grey while leaving a razor-sharp bright sky above (`fog_sky_affect = 0.0`).
- Diving underwater and surfacing with corrupted or stale storm fog.
- Frame-time regressions pushing `DynamicResolution` down during paired squalls (e.g. `Cyclone + Thunderstorm` or `Storm Debris + Surge`).

---

## 3. Approaches Considered

1. **Custom *BotW*/*PEAK* Monolithic Sky Shader + Local Storm FX:** Pack all clouds and all 8 directional horizon-to-overhead front formations into one `shader_type sky`. Very fast (<0.5 ms) and automatic sky cubemap updates, but packs 8 distinct fronts + 2-front pairings into one complex shader, making individual clouds and front silhouettes hard to isolate, sculpt, and iterate on.
2. **Modular Node/Particle-Per-Piece Clouds & Fronts over Lightweight Stylized Sky Backdrop — Picked (user):** Keep a lean `shader_type sky` strictly for the atmospheric gradient, stylized sun/moon discs, twinkling stars, and storm flash/overcast base; build ambient clouds, all 8 incoming front formations, *Wind Waker* wind ribbons, and all local night FX as individual modular Godot nodes/particles, each with its own dedicated shader and FX. Gives full per-piece artistic control, trivial 2-front composition (just spawn both front nodes side-by-side), and clean fit with `CelEffect` + `VoxelWater`.
3. **Stylized Volumetric Clouds Addon (*Sunshine Clouds 2*) + Local Storm FX:** Drop in an open-source `CompositorEffect` volumetric raymarcher. Gives dramatic 3D clouds out of the box, but adds a heavy compute/upscaling pass next to `CelEffect`, leans softer than *BotW*/*PEAK*'s crisp graphic look, and makes 8 distinct readable front silhouettes harder to art-direct—especially when volumetric cloud traversal isn't needed.

---

## 4. Rendering Pipeline Integration **(my call)**

### 4.1 `CelEffect`, Sky-Dome Space & Depth Ordering
- [cel_effect.gd](../../../game/look/cel/cel_effect.gd) runs at `EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT`, cel-banding opaque pixels (`depth > 0.0`) and leaving sky (`depth == 0.0`) smooth.
- **Transparent-pass shaders with `depth_draw_always` on sculpted cloud/ribbon geometry (user):** All cloud, front-sky, wind-ribbon, and local storm-FX materials render in Godot's transparent pass *after* `CelEffect` and *after* `VoxelSceneColorEffect` copies opaque color, so they never receive `CelEffect` outlines or luminance clamping and instead apply their own dedicated stylized cel/toon shading.
  - **Sculpted 3D cloud & crisp ribbon shaders** (`cloud_puff`, `thunder_anvil`, `frost_cloud`, `debris_cloud`, `surge_wall`, `wind_ribbon`) set **`render_mode depth_draw_always;`** with a clean alpha `discard` cutoff so overlapping 3D cloud lobes and faces sort strictly by hardware depth with **zero face flashing**.
  - **Soft translucent mist/curtain/shimmer shaders** (`rain_curtain`, `heat_dome`, `fog_bank`, `surge_steam`, `heat_shimmer`, `rain_streak`, `snow_flake`, `rain_splash`) keep `depth_draw_never` so soft feathered edges layer cleanly without punching holes in behind-layers.
- **Skyline occlusion & world-Y (`flood.level`) horizon anchoring (user):** The player camera's `far` clip is `3000.0` m (`game/player/player.tscn`), while `city_world.tscn` (`far_levels = 4`) + `player.tscn` (`view_distance = 128 m`) renders ruined skyscrapers out to **`~2176 m`**. All sky-layer cloud and front-formation nodes sit at horizontal radii **`2350–2850 m`** (strictly outside the `2176 m` far skyline and strictly inside `Camera3D.far = 3000 m`, needing no `Camera3D.far` or `Flood.SIZE` changes), with standard depth testing enabled and `cast_shadow = OFF`.
  - **Camera-XZ + `flood.level` World-Y anchoring:** Sky-layer roots track **`Vector3(cam.x, flood.level, cam.z)`** (never Camera-Y!) so horizon storm walls sit squarely on the ocean surface with **no floating gaps when looking down from high perches** like the `290 m` Beacon Spire.
  - **Generous overhead cloud ceiling (`flood.level + 480..900 m`):** Ambient clouds and advancing overhead storm decks arch across `y = flood.level + 480..900 m` — always well above the `290 m` Beacon Spire on Night 1 and rising naturally with `flood.level` across all 5 nights. Every skyscraper, Floating Island, and the Beacon Spire cleanly silhouettes *in front* of all sky/horizon clouds with zero clipping. Distant tower obfuscation on `Fog` nights is handled by `Environment` fog + `fog_sky_affect` + local mist wisps.
- **`Flood` water transparent sorting & render priority stack (back → front):** `Flood` (`game/look/flood_material.tres`) uses `voxel_water.gdshader` (`ALPHA = 1.0`, no depth write in the transparent pass) at `render_priority = 0`, which would otherwise chop the bottom off horizon storm walls when viewed from high perches and erase local storm FX over open ocean. Without modifying `addons/dk_voxel/`, we set **`game/look/flood_material.tres` to `render_priority = -14`**:
  - `-14`: `Flood` ocean surface (`game/look/flood_material.tres`)
  - `-12`: Ambient daytime/overcast stylized clouds (`r = 2650–2850 m`, `y >= flood.level + 480 m`)
  - `-10`: Horizon/approaching front cloud banks & mist walls (`r = 2450–2650 m`, `y >= flood.level`)
  - `-8`: Horizon precipitation curtains, distant debris streaks, heat-shimmer bands (`r = 2350–2500 m`, `y >= flood.level`)
  - `-6`: High-altitude *Wind Waker* sky wind ribbons (`r = 2350 m`, `y >= flood.level + 120 m`)
  - `0`: Existing world transparents (`VoxelFlames`, `Landmarks` smoke, `Pickup` wisps)
  - `1..4`: Local night storm FX around the player (rain streaks, splash rings, snow, *Wind Waker* local wind ribbons, lightning bolts, heat shimmer, Surge steam, local mist wisps) — guaranteed never to be erased by `Flood` behind them.
  - **Waterline clipping & underwater masking:** Every horizon and local storm FX keeps geometry at `world_y >= flood.level` (never dipping beneath the ocean plane) and `WeatherRig` hides its sky-layer & local FX nodes cleanly while `city.underwater.is_underwater()` is true, so nothing draws over underwater murk.
- **Fog control on distant sky nodes:** Because sky/horizon nodes sit `2350–2850 m` away, exponential `Environment` fog would erase them before Dusk. All sky-layer cloud/front shaders set `render_mode fog_disabled;` and take explicit `fog_color` and `fog_blend` uniforms driven by `WeatherRig`, so fronts stay crisp at midday and melt into atmospheric mist only during heavy `Fog` or night haze.

### 4.2 Per-Front World Lighting & `CelEffect` Overrides **(user)**
- In addition to momentary lightning flashes, active storms subtly shift **world lighting (`Sun`, `Moon`, `Environment` ambient) and `CelEffect` (`lum_gain`, `output_scale`, `shadow_tint`, `highlight_tint`)** on top of [sky.gd](../../../game/look/sky.gd)'s 9 day–night keyframes as `weather.ramp()` and squall intensity rise:
  - **Overcast fronts (`Thunderstorm`, `Downpour`, `Storm Debris`, `Fog`):** Gently attenuate direct Sun/Moon energy, soften contrast slightly toward storm ambient fill, and shift `shadow_tint` / `highlight_tint` subtly toward cool storm-violet/slate (while keeping `lum_gain` compensated so terrain stays cleanly multi-banded rather than collapsing into a flat dark band).
  - **Heatwave (`heat`):** Shifts night/dusk lighting away from cool blue moonlight into a **warm, dry ochre cel tint**, brightening `highlight_tint` and ambient warmth noticeably during blistering thermal flares.
  - **Cold Snap (`cold`):** Shifts shadow/highlight tints subtly crisper glacial blue-white during blizzard squalls.
  - **Surge (`surge`):** Adds a faint eerie deep-teal undertone to horizon fog and shadow fill.
  - **Two-front blending (my call):** Each `WeatherFrontPiece` exposes a lightweight `LightingOffset` struct (directional energy multiplier, ambient tint/weight, cel shadow/highlight tint, `lum_gain`/`output_scale` nudges, and `overcast` factor). When two fronts pair, `WeatherRig` averages tint shifts weighted by each front's active intensity and takes the stronger overcast/flash factor, clamped within safe `CelEffect` band bounds so terrain always remains readable and HDR emissives (`lum > 1.0`) still pop cleanly.

### 4.3 Water Reflections & Underwater Fog Handoff
- [voxel_water.gdshaderinc](../../../addons/dk_voxel/water/voxel_water.gdshaderinc) computes sky reflection fallback from `sky_color` and `sky_horizon_color` shader uniforms (not the radiance cubemap). [sky.gd](../../../game/look/sky.gd) continues updating those uniforms, now incorporating active storm overcast darkening, front mood tint, and momentary lightning sky-flash pulses so the ocean reflects approaching storms coherently.
- [underwater.gd](../../../game/look/underwater.gd) (`FloodUnderwater`) is extended with `set_air_fog_sky_affect(v: float)` alongside `set_air_fog_color` and `set_air_fog_density`, saving/restoring `fog_sky_affect` cleanly across dives so `Fog` nights blend seamlessly into the sky without breaking underwater visibility.

### 4.4 Headless Safety & Performance Budget
- In headless mode (`DisplayServer.get_name() == "headless"`), `WeatherRig` skips creating GPU visual nodes/particles so headless tools and play scripts incur zero cost.
- Target GPU cost for the full stylized sky + ambient clouds + 2 paired active fronts + local squall FX: stay comfortably within the 64 fps `DynamicResolution` budget without forcing sustained downscaling.

---

## 5. System Architecture

### 5.1 File Layout **(my call)**
```
game/look/
  sky.gd                              # Updated: drives sky_backdrop shader, sun/moon/water/cel + storm tint/flash
  sky_backdrop.gdshader               # New: lean stylized sky gradient, sun/moon discs, twinkling stars, overcast/flash
  underwater.gd                       # Updated: adds set_air_fog_sky_affect()
  weather/
    weather_rig.gd                    # New: owns ambient clouds, daytime breeze ribbons, shelter probe, and active FrontPiece nodes
    weather_context.gd                # New: lightweight RefCounted frame-state bundle passed to every piece
    weather_front_piece.gd            # New: base Node3D class for each of the 8 modular front pieces
    ambient_clouds.gd                 # New: modular stylized 3D cumulus cluster nodes drifting across the sky dome
    wind_ribbons.gd                   # New: reusable Wind Waker curved curl-ribbon particle/trail node (used by ambient breeze & Cyclone)
    lightning_bolt.gd                 # New: jagged branching cel lightning bolt + flash emitter
    fronts/
      thunder_front.gd                # Thunderstorm sky anvil + sheet-lightning + branching bolts/crackle (+ bundles local rain)
      wind_front.gd                   # Cyclone high sky wind-ribbons + intense shelter-aware Wind Waker local curls
      cold_front.gd                   # Cold Snap glacial cloud bank + snow-veil horizon + blizzard snow & whiteout gusts
      rain_front.gd                   # Downpour flat dark nimbus deck + horizon rain shafts + slanted rain streaks & splash rings
      heat_front.gd                   # Heatwave blistering ochre mirage/sun-halo band + rising heat shimmer & ember motes
      debris_front.gd                 # Storm Debris bruised amber storm-shelf + distant falling streaks + debris visual upgrade hooks
      surge_front.gd                  # Surge low boiling deep-teal horizon wall + billowing dark-red toon steam plumes
      fog_front.gd                    # Fog luminous rolling mist banks + dynamic fog_sky_affect + drifting local mist wisps
    shaders/
      cloud_puff.gdshader             # Ambient BotW/PEAK pillowy cel-shaded clouds
      wind_ribbon.gdshader            # Wind Waker hard-edged curling spiral wind ribbons
      thunder_anvil.gdshader          # Sculpted dark storm anvil with internal sheet-lightning pulses
      frost_cloud.gdshader            # Glacial cyan backlit cloud bank & icy rim
      rain_curtain.gdshader           # Slanted horizon rain-shaft curtains
      rain_streak.gdshader            # Local slanted stylized rain streaks (shelter-faded)
      rain_splash.gdshader            # Crisp expanding white water/roof splash rings
      snow_flake.gdshader             # Stylized cel snowflakes & whiteout drift sheets
      heat_dome.gdshader              # Blistering ochre horizon glare & wavy mirage
      heat_shimmer.gdshader           # Local rising heat-haze distortion & glowing motes
      debris_cloud.gdshader           # Bruised rough-faceted debris storm-shelf
      debris_telegraph.gdshader       # Pulsing/shrinking high-contrast cel landing ring
      surge_wall.gdshader             # Churning deep-teal horizon sea-mist squall wall
      surge_steam.gdshader            # Billowing dark charcoal-red ember-rimmed toon steam
      fog_bank.gdshader               # Layered luminous horizon & local mist wisps
```
[front_sky.gd](../../../game/look/front_sky.gd) is retired and removed once `WeatherRig` replaces it.

### 5.2 Clean Decoupling from Gameplay ([weather.gd](../../../game/run/weather.gd) & [storm_debris.gd](../../../game/run/storm_debris.gd)) **(my call)**
- **`weather.gd`:**
  - Keeps all scheduling, squall/lull state machine, altitude curves, chemistry ticks, wind cone physics, Surge damage, `Sight.reach`, and lightning scan/damage untouched.
  - Removes inline placeholder VFX (`FrontSky`, `_streaks`, `_steam_puffs`, `_bolt`, `_crackle`).
  - Delegates visual fog writes (`set_air_fog_density` and `set_air_fog_sky_affect`) to `WeatherRig` / `FogFront` (leaving gameplay `Sight.reach` in `_world_wide()`), so fog ramps smoothly across `DUSK` via `weather.ramp()` instead of snapping at `DUSK 0.0` and restores base `_fog` cleanly on `clear()` / `_exit_tree()`.
  - Adds `signal strike_resolved(at: Vector3)` alongside existing `signal strike_warned(at: Vector3)` and exposes a read-only `is_surge_scalding(player: Player) -> bool` helper so `WeatherRig` / `SurgeFront` drives the boiling steam FX strictly from `weather.gd`'s exact gameplay condition.
  - Spawns `WeatherRig` as a child (replacing `FrontSky`) and passes a reference to `Sky` so `sky.gd` can read aggregated storm overcast, front lighting/cel offsets, and momentary `sky_flash`.
- **`storm_debris.gd`:**
  - Keeps all spawn timing, surface raycasts, damage, knockback, and hardness breach rules intact.
  - Replaces its plain `BoxMesh` projectile and flat black `CylinderMesh` shadow with stylized helpers (or delegates mesh creation to `DebrisFront` / shared stylized builders): irregular faceted tumbling wreckage meshes with falling streak trails, pulsing/shrinking `debris_telegraph.gdshader` landing rings, and stylized impact dust/shard puffs.

### 5.3 Shared Lifecycle, Altitude Scaling & Two-Front Composition
Every `WeatherFrontPiece` receives `WeatherContext` each frame, including a normalized **`approach` curve (`0.0..1.0`)**:
- **`DAY` `0.0..0.5`:** `approach = 0.0` (front piece hidden; clean coastal sky + ambient clouds + subtle daytime breeze ribbons).
- **`DAY` `0.5..1.0`:** `approach` rises smoothly **`0.15 → 0.45`** — the front's sky formation rises clearly above the upwind horizon (`-weather.heading`) right at midday so players can identify it immediately without waiting for Dusk.
- **`DUSK` `0.0..1.0`:** `approach` advances **`0.45 → 1.0`** — the horizon formation physically sweeps closer/higher into an overhead storm deck while local night FX fade in via `weather.ramp()`.
- **`NIGHT` `0.0..1.0`:** `approach = 1.0` — full overhead storm presence + full local FX, breathing smoothly with `weather.squall()`:
  - `&"lull"` → baseline storm intensity (`~0.35`)
  - `&"telegraph"` → sharp anticipatory swell (`~0.65`, rising wind ribbons / dark rumble)
  - `&"squall"` → peak tempest (`1.0`).
- **`DAWN`:** `approach` and local FX fade smoothly back to `0.0` over ~3 s as golden dawn breaks.

**Visual altitude scaling (user):**
- Local storm FX intensity (rain streak density, blizzard snow & whiteout, *Wind Waker* wind ribbon density/speed, heat shimmer) scales with `weather.body_strength_at(cam_y)` (**`0.55×` at the waterline → `1.0×` at `+80 m` and higher**) rather than the steep `0.1×` force curve, so low-altitude early nights still feel dramatic while climbing high visibly intensifies the storm.
- For **`Fog`**, `fog_sky_affect` couples directly to the active effective fog density (scaling cleanly with `weather.ramp()` and `strength_at`), so the sky never turns opaque mist over a clear low-altitude city while thickening smoothly into near-whiteout at higher altitudes.

**Two-front pairing (Nights 3–5):**
- When `weather.tonight.size() == 2`, `WeatherRig` spawns **both** front pieces independently.
- During midday/dusk approach, slot 0 anchors at upwind azimuth **`-26°`** and slot 1 at **`+26°`** around `-weather.heading`, guaranteeing both silhouettes sit cleanly side-by-side on the upwind horizon without colliding. As `approach → 1.0` into Night, both overhead decks expand to cover the sky together, and both local FX rigs run simultaneously (deduplicating Downpour rain if paired with Thunderstorm, which is already forbidden by `Weather.CLASHES`).

### 5.4 Shelter Awareness (`WeatherShelter` probe) **(my call)**
- `WeatherRig` maintains a lightweight shelter state around the active local player/camera (updated ~12 Hz using `city.world.raycast` and `WindCone.sheltered`):
  - `roofed`: whether solid terrain sits overhead within `24 m`, plus the world-space `roof_y` ceiling height.
  - `leeward`: whether `WindCone.sheltered(city, chest, heading)` is true (solid terrain within `12 m` upwind).
  - Smoothed `roof_cover` (`0..1`) and `wind_cover` (`0..1`) floats so visual transitions feel smooth when ducking in and out of doorways or overhangs.
- **How local FX use shelter:**
  - **Rain & Snow:** Each local precipitation `GPUParticles3D` rig emits across a broad canopy around the player (`~28 m` radius) and passes `roof_cover` + a lightweight per-cell overhead height mask (or local shelter cylinder/raycast spawn filter) so **particles visibly continue falling outside your shelter roof/overhang while stopping cleanly under your roof**—rather than merely turning off the whole storm globally when you step indoors!
  - **Wind Ribbons (*Wind Waker*):** Ribbons spawn across the surrounding skyline and fade/deflect inside leeward shelter pockets (`wind_cover` + upwind raycast check on spawn), so you literally *see* furious white curls racing past your windbreak wall while the leeward nook stays calm.

---

## 6. Per-Piece Visual Specification

### 6.1 Sky Backdrop & Ambient Clouds
- **Sky Backdrop (`sky_backdrop.gdshader`):** Crisp *BotW*/*PEAK* gradient driven by `sky.gd`'s 9 time-of-day keyframes, plus stylized hard-rimmed Sun disc + warm glow, crisp Moon disc + cool halo, twinkling night stars (dimmed by `overcast`), storm overcast tinting, and momentary `sky_flash` illumination on lightning strikes.
- **Ambient Clouds (`ambient_clouds.gd` + `cloud_puff.gdshader`):** ~14–18 individual stylized 3D cloud-cluster nodes arranged in a wide sky ring around the camera. Each cluster is a procedural composition of overlapping rounded lobes with unified outward pillowy normals (no sharp faceted seam lighting), shaded with 2–3 crisp cel bands toward the active Sun/Moon, a warm/cool backlit rim, and soft bottom fade. They drift lazily downwind by day, darken and thicken as `overcast` rises into Dusk/Night, and thin out to clear scorching sky during `Heatwave`.
- **Ambient Daytime Breeze (`wind_ribbons.gd`):** Very sparse, gentle pale-white *Wind Waker* wisps drifting along `weather.heading` from midday onward so players feel the coastal breeze and get a subtle diegetic hint of wind heading even before Dusk.

### 6.2 All 8 Modular Front Pieces
| Front | Sky / Horizon Piece (Midday → Overhead) | Local Night FX Piece (Shelter-Aware) | Dedicated Shader Signature |
|---|---|---|---|
| **Thunderstorm (`thunder`)** | Towering multi-tier **dark indigo-violet anvil cloud cluster** rising high above a flat dark rain-foot; **periodic bright violet-white sheet-lightning flashes** pulse inside the cloud body even at midday. | **Jagged branching cel lightning bolts** from sky to target + brief full-sky/ambient flash + tall crackling electric-blue telegraph arcs during the 2 s warning + local slanted rain sheets & splash rings. | `thunder_anvil.gdshader` (cel dark underbelly, silver top rim, travelling internal flash mask) + `lightning_bolt.gdshader` (HDR cel core + crisp cyan glow). |
| **Cyclone (`wind`)** | High-altitude **sheared/hooked cloud streaks** plus **giant arcing *Wind Waker* sky ribbons** curving visibly across the upwind horizon in `weather.heading`. | **Signature *Wind Waker* sweeping white curl ribbons**—long tapered curved strips that snake downwind and whip into tight spiral curls; calm in lull, sudden bright surge in 2 s telegraph, full dramatic cinema in squalls while parting cleanly around leeward windbreaks. | `wind_ribbon.gdshader` (compound sine/spiral vertex curl + hard `step()` toon alpha cutout, zero muddy soft-smoke blur). |
| **Cold Snap (`cold`)** | Billowing **pale glacial-cyan frost cloud bank** with crisp icy rim lighting and slanted **pale snow-veil curtains** hanging toward the sea. | Multi-scale **stylized cel snowflakes** swirling diagonally with wind + translucent **blizzard whiteout drift-sheets** surging during squalls; calmed sharply under roofs and behind windbreaks. | `frost_cloud.gdshader` (bright icy backlit cel ramp) + `snow_flake.gdshader` (crisp graphic flakes + directional frost veil). |
| **Downpour (`rain`)** | Wide, heavy **flat-bottomed dark-slate nimbus cloud deck** with clearly visible slanted **rain-shaft curtains** dropping straight to the water. | Dense **slanted cel rain streaks** tilted with wind heading (occluded under roofs so rain curtains visibly past overhangs) + crisp expanding **white splash rings** popping on nearby sky-facing roofs and water. | `rain_curtain.gdshader` (scrolling banded shafts) + `rain_streak.gdshader` & `rain_splash.gdshader`. |
| **Heatwave (`heat`)** | **Blistering ochre-amber horizon haze & oversized pulsing sun-corona / mirage band** shimmering along the upwind sky; evaporates ambient cumulus into a stark scorching dome. | Rising **wavy heat-shimmer mirage ribbons** off hot dry surfaces + drifting **glowing ember/heat-dust motes**, spiking into blinding warm ochre glare during blistering thermal flares. | `heat_dome.gdshader` (layered sun-halo rings + animated heat wave) + `heat_shimmer.gdshader`. |
| **Storm Debris (`debris`)** | Heavy **bruised slate-amber jagged storm-shelf cluster** with unmistakable **dark slanted falling debris streaks** raining beneath its underside. | Upgrades `storm_debris.gd`: irregular **chunky faceted tumbling wreckage meshes** with sharp falling streaks, **pulsing/shrinking high-contrast cel telegraph rings** on landing spots, and stylized dust/shard impact bursts. | `debris_cloud.gdshader` (rough angular cel shading) + `debris_telegraph.gdshader` (animated shrinking warning ring). |
| **Surge (`surge`)** | Low, ominous **deep-teal churning squall-wall & boiling sea-mist bank** hugging the waterline along the upwind horizon with eerie dark-teal cloud underglow. | **Billowing dark charcoal-red toon steam plumes** flecked with glowing scalding orange embers rising around the player inside low roofed hollows during Surge squalls (visually unmistakable vs. bright white safe Steam Geysers) + churning low sea-spray mist. | `surge_wall.gdshader` (rolling low wave-mist silhouette + teal foam rim) + `surge_steam.gdshader` (cel-shaded dark smoke puffs with hot orange rim). |
| **Fog (`fog`)** | Layered **luminous pale mist-wall banks** advancing low along the upwind sky horizon behind the skyline. | Smoothly ramps `Environment` fog density **and `fog_sky_affect` (coupled to effective density, up to `0.85` at full strength)** across `DUSK → NIGHT` so distant towers and the horizon melt seamlessly into mist, paired with soft drifting **stylized local mist-wisp particles** while fire/lightning glow cuts cleanly through. | `fog_bank.gdshader` (soft banded translucent mist strata, sky-color synced). |

---

## 7. Verification & Inspection Plan **(my call)**

Per `AGENTS.md`, no automated tests are added. Visual verification is done directly in Godot using existing debug tooling:
- **Creative Mode (`F1`):** Toggle each of the 8 fronts individually and in key pairs (`Thunderstorm + Cyclone`, `Storm Debris + Surge`, `Cold Snap + Fog`, `Heatwave + Storm Debris`) via the `"Tonight"` palette row, and scrub time (`[` / `]`) across Morning (`DAY 0.2`), Midday Forecast (`DAY 0.6`), Dusk Approach (`DUSK 0.5`), Night Lull/Squall (`NIGHT 0.4`), and Dawn (`DAWN`).
- **Shelter check:** Build an overhang roof and a leeward windbreak wall in Creative Mode; verify rain/snow visibly curtain outside the roof while staying dry inside, and *Wind Waker* wind ribbons visibly calm behind the leeward wall.
- **Pipeline checks:** Dive underwater and surface during an active `Fog` / `Thunderstorm` night to confirm fog & `fog_sky_affect` restore cleanly; verify no sky cloud clips in front of skyscrapers, Floating Islands, or the Beacon Spire; verify 64 fps frame budget under paired squalls.

---

## 8. Left to the Builder

- Procedural mesh generation math (vertex/lobe layout and smoothed outward normal computation) for the pillowy ambient cloud clusters, thunderhead anvil, storm shelves, and curved *Wind Waker* ribbon geometry.
- Exact shader uniforms, cel-step thresholds, color palettes, noise scales, particle counts/lifetimes, and `sky_flash` decay curves—tuned via live screenshots in Godot until every front reads unmistakably at midday and feels dramatic at night.
- Exact local roof-occlusion mechanism for rain & snow particles (e.g., a lightweight camera-centered height-map / grid of upward raycasts sampled in the particle/fragment shader vs. filtered spawn positions) that keeps rain/snow falling cleanly outside overhangs without leaking indoors or spiking CPU time.
- Exact `WeatherRig` ↔ `Sky` `LightingOffset` struct fields, per-front cel tint/overcast/flash weights, and 2-front blending clamp thresholds—tuned live so terrain keeps crisp cel banding under heavy overcast and bright Heatwave flares.
