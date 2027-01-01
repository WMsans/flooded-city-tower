class_name ElementalVfx
extends RefCounted
## Shared textured VFX for the elemental hazards and toys. Materials, meshes and ramps are cached and shared;
## each attach_* builder adds emitters under `parent` (switched off) and returns them for the prop to drive.

const ADD_SHADER := preload("res://game/look/vfx/shaders/elemental_sprite_add.gdshader")
const MIX_SHADER := preload("res://game/look/vfx/shaders/elemental_sprite_mix.gdshader")
const SURFACE_SHADER := preload("res://game/look/vfx/shaders/elemental_surface.gdshader")
const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")

const FLAME_TEX := preload("res://game/look/vfx/textures/flame_tongue.png")
const EMBER_TEX := preload("res://game/look/vfx/textures/ember_spark.png")
const ZAP_TEX := preload("res://game/look/vfx/textures/electric_zap.png")
const SNOWFLAKE_TEX := preload("res://game/look/vfx/textures/snowflake_crystal.png")
const DROPLET_TEX := preload("res://game/look/vfx/textures/oil_droplet.png")
const SPORE_TEX := preload("res://game/look/vfx/textures/briar_spore.png")
const STREAK_TEX := preload("res://game/look/vfx/textures/steam_streak.png")
const LAVA_NOISE := preload("res://game/look/vfx/textures/lava_crust_noise.png")
const OIL_NOISE := preload("res://game/look/vfx/textures/oil_ripple_noise.png")
const BILLOW_TEX := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const WISP_TEX := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const CURL_TEX := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")

## The same flow streaks the weather wind uses (LocalWeatherFx), shrunk to the fan's cone.
const WIND_FLOWS := preload("res://addons/Vefects/Wind VFX/VFX/Particles/VFX_Wind_Flows_02_Fast.tscn")

const DRAW_RANGE := 55.0
const AIRFLOW_ALPHA_BOOST := 7.0
const AIRFLOW_RATIO := 0.6 ## of the addon's 120 /s
const NIGHT_FLOOR := 0.42 ## night brightness kept on hazards that make no light of their own

## Glowing sprites: [texture, tint, emissive_gain, extra shader params]. Fog only dims them.
const ADD_PRESETS := {
	&"fire_flame": [FLAME_TEX, Color(1.0, 0.92, 0.8), 1.7,
		{&"noise_tex": WISP_TEX, &"scroll_speed": Vector2(0.0, 0.9), &"erode_strength": 0.45, &"rotate_by_phase": 1.0}],
	&"fire_ember": [EMBER_TEX, Color(1.0, 0.72, 0.35), 3.0, {&"rotate_by_phase": 1.0, &"spin_speed": 2.0}],
	&"electric_zap": [ZAP_TEX, Color(0.45, 0.92, 1.0), 3.0, {&"rotate_by_phase": 1.0}],
}
## Lit-by-day sprites: [texture, tint, opacity, night floor, extra shader params].
const MIX_PRESETS := {
	&"cryo_crystal": [SNOWFLAKE_TEX, Color(0.80, 0.96, 1.0), 0.95, NIGHT_FLOOR,
		{&"rotate_by_phase": 1.0, &"spin_speed": 0.7}],
	&"steam_streak": [STREAK_TEX, Color(1.0, 0.98, 0.95), 0.55, NIGHT_FLOOR,
		{&"velocity_align": 1.0, &"swap_uv": 1.0, &"streak_aspect": 2.4}],
	&"oil_bubble": [DROPLET_TEX, Color(0.10, 0.09, 0.07), 0.95, 0.25, {&"rotate_by_phase": 1.0}],
	&"water_drop": [DROPLET_TEX, Color(0.70, 0.88, 1.0), 0.80, NIGHT_FLOOR, {&"rotate_by_phase": 1.0}],
	&"briar_spore": [SPORE_TEX, Color(0.80, 0.12, 0.55), 0.95, 0.35, {}],
}
## soft_mist puffs: [base, lit, opacity, night floor].
const MIST_PRESETS := {
	&"cryo_mist": [Color(0.55, 0.80, 0.95), Color(0.86, 0.97, 1.0), 0.48, NIGHT_FLOOR],
	&"steam_plume": [Color(0.82, 0.79, 0.75), Color(1.0, 0.98, 0.94), 0.62, NIGHT_FLOOR],
	&"fire_soot": [Color(0.09, 0.08, 0.08), Color(0.26, 0.23, 0.21), 0.38, 0.25],
	&"oil_fume": [Color(0.14, 0.10, 0.04), Color(0.42, 0.30, 0.12), 0.68, 0.25],
	&"water_mist": [Color(0.55, 0.72, 0.86), Color(0.90, 0.96, 1.0), 0.40, NIGHT_FLOOR],
}

static var _mats := {}
static var _curves := {}
static var _ramps := {}
static var _quads := {}
static var _day := 1.0
static var _day_tint := Color.WHITE
static var _flood_y := -1000000.0


## Dims the non-glowing materials with the sky and clips them at the flood. Once per frame.
static func update_atmosphere(state: AtmosphereState) -> void:
	_day = clampf(state.sun_energy / 1.3, 0.0, 1.0)
	_day_tint = Color(0.70, 0.80, 1.0).lerp(Color.WHITE, _day)
	_flood_y = state.flood_level - 0.1
	for key: StringName in _mats:
		_apply_day(key)


static func reset_atmosphere_defaults() -> void:
	_day = 1.0
	_day_tint = Color.WHITE
	_flood_y = -1000000.0
	for key: StringName in _mats:
		_apply_day(key)


## A fresh material per prop (so one pool freezing leaves the others), sharing the shader and textures.
static func make_surface_material(mode: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE_SHADER
	mat.set_shader_parameter(&"mode", float(mode))
	mat.set_shader_parameter(&"noise_tex", LAVA_NOISE if mode == 0 else OIL_NOISE)
	mat.set_shader_parameter(&"curl_tex", CURL_TEX)
	mat.set_shader_parameter(&"disc_radius", 1.6 if mode == 0 else 1.75)
	mat.set_shader_parameter(&"freeze_mix", 0.0)
	return mat


static func set_emitters(emitters: Array, on: bool) -> void:
	for e: GPUParticles3D in emitters:
		if e.emitting != on:
			e.emitting = on


static func set_emitters_rate(emitters: Array, speed_mul: float, amount_ratio := 1.0) -> void:
	for e: GPUParticles3D in emitters:
		e.speed_scale = speed_mul
		e.amount_ratio = amount_ratio


## Switches off every emitter and arc rig under `root` (proxy, encased, cleared, depleted).
static func stop_all(root: Node) -> void:
	if root == null:
		return
	if root is GPUParticles3D:
		(root as GPUParticles3D).emitting = false
	elif root is ElectricArcRig:
		(root as ElectricArcRig).active = false
	for child in root.get_children():
		stop_all(child)


static func attach_fire_cluster(parent: Node3D, cfg := {}) -> Dictionary:
	var at: Vector3 = cfg.get("origin", Vector3.ZERO)
	var radius: float = cfg.get("radius", 0.3)
	var s: float = cfg.get("scale", 1.0)
	var soot_s: float = cfg.get("soot_scale", 1.0)
	var flames := _emitter(parent, &"Flames", &"fire_flame", Vector2(0.52, 0.80) * s, {
		"amount": cfg.get("flame_amount", 14), "lifetime": 0.7, "at": at + Vector3.UP * 0.22 * s,
		"radius": radius, "flat": 0.15, "spread": 8.0, "speed": Vector2(0.2, 0.7) * s, "gravity": Vector3(0, 0.9, 0),
		"scale": Vector2(0.75, 1.2), "angle": 9.0, "curve": &"flame", "ramp": &"flame", "local": true,
		"aabb": AABB(Vector3(-2.5, -1.0, -2.5), Vector3(5.0, 4.0, 5.0))})
	var embers := _emitter(parent, &"Embers", &"fire_ember", Vector2(0.11, 0.11) * s, {
		"amount": cfg.get("ember_amount", 14), "lifetime": 1.4, "at": at + Vector3.UP * 0.2,
		"radius": radius, "flat": 0.3, "spread": 22.0, "speed": Vector2(0.5, 1.2) * s, "gravity": Vector3(0, 0.35, 0),
		"scale": Vector2(0.5, 1.3), "angle": 180.0, "turbulence": 0.6, "curve": &"shrink", "ramp": &"ember",
		"aabb": AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 5.0, 6.0))})
	var soot := _emitter(parent, &"Soot", &"fire_soot", Vector2(0.62, 0.62) * s * soot_s, {
		"amount": cfg.get("soot_amount", 8), "lifetime": 2.4, "at": at + Vector3.UP * 0.9 * s,
		"radius": radius * 0.6, "spread": 14.0, "speed": Vector2(0.35, 0.75), "gravity": Vector3(0, 0.15, 0),
		"scale": Vector2(0.8, 1.4) , "angle": 180.0, "curve": &"grow", "ramp": &"puff",
		"aabb": AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 6.0, 6.0))})
	return {"flames": flames, "embers": embers, "soot": soot, "emitters": [flames, embers, soot]}


static func attach_electric_cluster(parent: Node3D, cfg := {}) -> Dictionary:
	var at: Vector3 = cfg.get("origin", Vector3.ZERO)
	var mode: int = cfg.get("mode", ElectricArcRig.Mode.LOCAL_TERMINAL)
	var s: float = cfg.get("scale", 1.0)
	var rig := ElectricArcRig.new()
	rig.name = &"ArcRig"
	# Pylon and grate arcs are placed in the hazard's own frame; terminal arcs are centred on the terminals.
	if mode == ElectricArcRig.Mode.LOCAL_TERMINAL:
		rig.position = at
	parent.add_child(rig)
	rig.configure(mode, s, cfg.get("pool_size", 4 if mode != ElectricArcRig.Mode.LOCAL_TERMINAL else 3))
	var opts := {
		"amount": cfg.get("spark_amount", 16), "lifetime": 0.22, "at": at, "radius": cfg.get("spark_radius", 0.35),
		"spread": 180.0, "speed": Vector2(0.1, 0.7), "scale": Vector2(0.6, 1.3), "angle": 180.0,
		"curve": &"shrink", "ramp": &"zap", "local": true, "random": 0.8,
		"aabb": AABB(Vector3(-3.0, -3.0, -3.0), Vector3(6.0, 6.0, 6.0))}
	if cfg.has("box_extents"):
		opts["box"] = cfg["box_extents"]
	var sparks := _emitter(parent, &"Zaps", &"electric_zap", Vector2(0.26, 0.26) * s, opts)
	var light: OmniLight3D = null
	if cfg.get("add_light", false):
		light = _light(parent, &"ArcLight", at, Color(0.3, 0.9, 1.0), 1.0, cfg.get("light_range", 3.5))
	return {"arc_rig": rig, "sparks": sparks, "light": light, "emitters": [sparks]}


static func attach_cryo_plume(parent: Node3D, cfg := {}) -> Dictionary:
	var at: Vector3 = cfg.get("origin", Vector3.ZERO)
	var length: float = cfg.get("length", 4.0)
	var end_r: float = cfg.get("end_radius", 1.65)
	var spread := rad_to_deg(atan((end_r - 0.45) / length))
	var box := AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, length + 2.0, 5.0))
	var mist := _emitter(parent, &"Mist", &"cryo_mist", Vector2(0.85, 0.85), {
		"amount": 26, "lifetime": 1.1, "at": at, "radius": 0.18, "spread": spread,
		"speed": Vector2(length * 0.85, length * 1.1), "damping": 1.0, "scale": Vector2(0.8, 1.35), "angle": 180.0,
		"curve": &"grow_big", "ramp": &"puff", "aabb": box})
	var crystals := _emitter(parent, &"Crystals", &"cryo_crystal", Vector2(0.15, 0.15), {
		"amount": 22, "lifetime": 1.15, "at": at, "radius": 0.22, "spread": spread * 1.1,
		"speed": Vector2(length * 0.7, length), "damping": 0.6, "gravity": Vector3(0, -0.5, 0),
		"scale": Vector2(0.5, 1.2), "angle": 180.0, "curve": &"shrink", "ramp": &"puff", "aabb": box})
	return {"mist": mist, "crystals": crystals, "emitters": [mist, crystals]}


static func attach_cryo_ambient(parent: Node3D, cfg := {}) -> Dictionary:
	var at: Vector3 = cfg.get("origin", Vector3.ZERO)
	var s: float = cfg.get("scale", 1.0)
	var box := AABB(Vector3(-2.5, -2.0, -2.5), Vector3(5.0, 4.0, 5.0))
	var mist := _emitter(parent, &"ColdMist", &"cryo_mist", Vector2(0.55, 0.45) * s, {
		"amount": 16, "lifetime": 2.2, "at": at, "ring": 0.62 * s, "ring_inner": 0.42 * s, "ring_height": 0.7 * s,
		"spread": 90.0, "speed": Vector2(0.05, 0.22),
		"gravity": Vector3(0, -0.18, 0), "scale": Vector2(0.8, 1.35), "angle": 180.0, "curve": &"grow",
		"ramp": &"puff", "aabb": box})
	var crystals := _emitter(parent, &"Frost", &"cryo_crystal", Vector2(0.13, 0.13) * s, {
		"amount": 14, "lifetime": 1.8, "at": at + Vector3.UP * 0.15, "ring": 0.80 * s, "ring_inner": 0.50 * s,
		"ring_height": 0.9 * s, "spread": 180.0,
		"speed": Vector2(0.03, 0.14), "gravity": Vector3(0, -0.08, 0), "scale": Vector2(0.5, 1.2), "angle": 180.0,
		"curve": &"twinkle", "ramp": &"puff", "aabb": box})
	return {"mist": mist, "crystals": crystals, "emitters": [mist, crystals]}


static func attach_steam_jet(parent: Node3D, cfg := {}) -> Dictionary:
	var at: Vector3 = cfg.get("origin", Vector3.ZERO)
	var length: float = cfg.get("length", 4.5)
	var outer: float = cfg.get("outer_radius", 1.35)
	var spread := rad_to_deg(atan((outer - 0.65) / length))
	var box := AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5.0, length + 2.0, 5.0))
	var plume := _emitter(parent, &"Plume", &"steam_plume", Vector2(0.75, 0.75), {
		"amount": 28, "lifetime": 0.9, "at": at, "radius": 0.14, "spread": spread,
		"speed": Vector2(6.2, 7.6), "damping": 4.0, "scale": Vector2(0.8, 1.3), "angle": 180.0,
		"curve": &"grow_big", "ramp": &"puff", "aabb": box})
	var streaks := _emitter(parent, &"Streaks", &"steam_streak", Vector2(0.16, 0.22), {
		"amount": 16, "lifetime": 0.32, "at": at, "radius": 0.12, "spread": spread * 0.6,
		"speed": Vector2(6.5, 8.5), "scale": Vector2(0.7, 1.3), "align": true, "curve": &"grow", "ramp": &"puff",
		"aabb": box})
	return {"plume": plume, "streaks": streaks, "emitters": [plume, streaks]}


static func attach_oil_seep_vfx(parent: Node3D, cfg := {}) -> Dictionary:
	var radius: float = cfg.get("radius", 1.65)
	var box := AABB(Vector3(-3.0, -0.5, -3.0), Vector3(6.0, 3.0, 6.0))
	var fumes := _emitter(parent, &"Fumes", &"oil_fume", Vector2(0.95, 0.8), {
		"amount": 10, "lifetime": 2.4, "at": Vector3(0, 0.35, 0), "ring": radius, "spread": 16.0,
		"speed": Vector2(0.2, 0.45), "scale": Vector2(0.8, 1.4), "angle": 180.0, "curve": &"grow", "ramp": &"puff",
		"aabb": box})
	var bubbles := _emitter(parent, &"Bubbles", &"oil_bubble", Vector2(0.24, 0.24), {
		"amount": 12, "lifetime": 0.9, "at": Vector3(0, 0.20, 0), "ring": radius, "spread": 10.0,
		"speed": Vector2(0.05, 0.25), "scale": Vector2(0.5, 1.2), "angle": 180.0, "curve": &"twinkle",
		"ramp": &"puff", "random": 0.8, "aabb": box})
	var rime := _emitter(parent, &"Rime", &"cryo_mist", Vector2(0.7, 0.4), {
		"amount": 7, "lifetime": 3.0, "at": Vector3(0, 0.30, 0), "ring": radius, "spread": 90.0,
		"speed": Vector2(0.03, 0.12), "scale": Vector2(0.8, 1.3), "angle": 12.0, "curve": &"grow",
		"ramp": &"faint", "aabb": box})
	return {"fumes": fumes, "bubbles": bubbles, "rime": rime, "emitters": [fumes, bubbles], "rime_emitters": [rime]}


static func attach_oil_drum_vfx(parent: Node3D, _cfg := {}) -> Dictionary:
	var box := AABB(Vector3(-2.5, -1.0, -2.5), Vector3(5.0, 4.0, 5.0))
	var vapor := _emitter(parent, &"OilVapor", &"oil_fume", Vector2(0.55, 0.55), {
		"amount": 11, "lifetime": 2.2, "at": Vector3(0, 1.14, 0), "radius": 0.24, "spread": 30.0,
		"speed": Vector2(0.08, 0.3), "gravity": Vector3(0, 0.1, 0), "scale": Vector2(0.8, 1.4), "angle": 180.0,
		"curve": &"grow", "ramp": &"puff", "aabb": box})
	var sparks := _emitter(parent, &"FuseSparks", &"fire_ember", Vector2(0.14, 0.14), {
		"amount": 28, "lifetime": 0.35, "at": Vector3(0, 1.08, 0), "radius": 0.12, "spread": 70.0,
		"speed": Vector2(1.4, 3.6), "gravity": Vector3(0, -4.5, 0), "scale": Vector2(0.6, 1.4), "angle": 180.0,
		"curve": &"shrink", "ramp": &"ember", "random": 0.6, "aabb": box})
	var flames := _emitter(parent, &"FuseFlames", &"fire_flame", Vector2(0.22, 0.34), {
		"amount": 8, "lifetime": 0.3, "at": Vector3(0, 1.16, 0), "radius": 0.07, "spread": 12.0,
		"speed": Vector2(0.2, 0.8), "scale": Vector2(0.7, 1.3), "angle": 14.0, "curve": &"flame", "ramp": &"flame",
		"local": true, "aabb": box})
	var light := _light(parent, &"FuseLight", Vector3(0, 1.15, 0), Color(1.0, 0.6, 0.2), 1.6, 4.0)
	light.visible = false
	return {"vapor": vapor, "fuse_emitters": [sparks, flames], "fuse_light": light, "emitters": [vapor]}


static func attach_pressure_tank_vfx(parent: Node3D, _cfg := {}) -> Dictionary:
	var box := AABB(Vector3(-2.5, -1.5, -2.5), Vector3(5.0, 4.0, 5.0))
	var hiss := _emitter(parent, &"ValveHiss", &"oil_fume", Vector2(0.34, 0.34), {
		"amount": 12, "lifetime": 0.6, "at": Vector3(0, 1.16, 0), "radius": 0.05, "spread": 38.0,
		"speed": Vector2(1.0, 2.0), "damping": 2.0, "scale": Vector2(0.7, 1.3), "angle": 180.0, "curve": &"grow_big",
		"ramp": &"puff", "aabb": box})
	var sparks := _emitter(parent, &"ValveSparks", &"fire_ember", Vector2(0.12, 0.12), {
		"amount": 10, "lifetime": 0.4, "at": Vector3(0, 1.16, 0), "radius": 0.08, "spread": 80.0,
		"speed": Vector2(1.0, 2.6), "gravity": Vector3(0, -4.0, 0), "scale": Vector2(0.5, 1.3), "angle": 180.0,
		"curve": &"shrink", "ramp": &"ember", "random": 1.0, "explosiveness": 0.6, "aabb": box})
	var mist := _emitter(parent, &"FrostMist", &"cryo_mist", Vector2(0.55, 0.45), {
		"amount": 10, "lifetime": 2.0, "at": Vector3(0, 0.58, 0), "ring": 0.56, "ring_inner": 0.40, "ring_height": 0.6,
		 "spread": 90.0,
		"speed": Vector2(0.04, 0.18), "gravity": Vector3(0, -0.18, 0), "scale": Vector2(0.8, 1.3), "angle": 180.0,
		"curve": &"grow", "ramp": &"puff", "aabb": box})
	var crystals := _emitter(parent, &"FrostGlints", &"cryo_crystal", Vector2(0.08, 0.08), {
		"amount": 8, "lifetime": 1.6, "at": Vector3(0, 0.62, 0), "radius": 0.48, "spread": 180.0,
		"speed": Vector2(0.02, 0.10), "scale": Vector2(0.5, 1.1), "angle": 180.0, "curve": &"twinkle",
		"ramp": &"puff", "aabb": box})
	var light := _light(parent, &"ValveLight", Vector3(0, 1.2, 0), Color(1.0, 0.55, 0.12), 0.8, 3.2)
	light.visible = false
	return {"unstable_emitters": [hiss, sparks], "frost_emitters": [mist, crystals], "valve_light": light,
		"emitters": [hiss, sparks, mist, crystals]}


static func attach_fuel_crate_vfx(parent: Node3D) -> Dictionary:
	var box := AABB(Vector3(-3.0, -2.0, -3.0), Vector3(6.0, 5.0, 6.0))
	var fumes := _emitter(parent, &"FuelFumes", &"oil_fume", Vector2(0.75, 0.7), {
		"amount": 14, "lifetime": 2.0, "at": Vector3(0, 0.85, 0), "box": Vector3(0.75, 0.12, 0.75), "spread": 30.0,
		"speed": Vector2(0.1, 0.35), "gravity": Vector3(0, 0.12, 0), "scale": Vector2(0.8, 1.4), "angle": 180.0,
		"curve": &"grow", "ramp": &"puff", "aabb": box})
	var glints := _emitter(parent, &"FuelGlints", &"fire_ember", Vector2(0.09, 0.09), {
		"amount": 6, "lifetime": 0.9, "at": Vector3.ZERO, "box": Vector3(0.90, 0.78, 0.90), "spread": 180.0,
		"speed": Vector2(0.05, 0.3), "scale": Vector2(0.5, 1.1), "angle": 180.0, "curve": &"twinkle",
		"ramp": &"ember", "random": 1.0, "aabb": box})
	return {"fumes": fumes, "glints": glints, "emitters": [fumes, glints]}


## `parent` is the surface-aligned node: its +Y is the patch's normal.
static func attach_thorn_vines_vfx(parent: Node3D) -> Dictionary:
	var box := AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 5.0, 6.0))
	var patch := Vector3(1.1, 0.25, 1.1)
	var spores := _emitter(parent, &"Spores", &"briar_spore", Vector2(0.22, 0.22), {
		"amount": 26, "lifetime": 2.6, "at": Vector3(0, 0.6, 0), "box": patch, "spread": 180.0,
		"speed": Vector2(0.04, 0.18), "turbulence": 0.3, "scale": Vector2(0.5, 1.3), "curve": &"twinkle",
		"ramp": &"puff", "local": true, "aabb": box})
	var flames := _emitter(parent, &"BurnFlames", &"fire_flame", Vector2(0.6, 0.9), {
		"amount": 22, "lifetime": 0.5, "at": Vector3(0, 0.5, 0), "box": patch, "spread": 12.0,
		"speed": Vector2(0.4, 1.2), "scale": Vector2(0.8, 1.3), "angle": 9.0, "curve": &"flame", "ramp": &"flame",
		"local": true, "aabb": box})
	var embers := _emitter(parent, &"BurnEmbers", &"fire_ember", Vector2(0.11, 0.11), {
		"amount": 18, "lifetime": 0.8, "at": Vector3(0, 0.5, 0), "box": patch, "spread": 50.0,
		"speed": Vector2(0.8, 2.2), "scale": Vector2(0.5, 1.3), "angle": 180.0, "curve": &"shrink",
		"ramp": &"ember", "aabb": box})
	var soot := _emitter(parent, &"BurnSoot", &"fire_soot", Vector2(0.75, 0.75), {
		"amount": 8, "lifetime": 1.4, "at": Vector3(0, 0.9, 0), "box": patch, "spread": 20.0,
		"speed": Vector2(0.4, 0.9), "scale": Vector2(0.8, 1.4), "angle": 180.0, "curve": &"grow", "ramp": &"puff",
		"aabb": box})
	var rime := _emitter(parent, &"Rime", &"cryo_mist", Vector2(0.75, 0.45), {
		"amount": 8, "lifetime": 2.6, "at": Vector3(0, 0.35, 0), "box": patch, "spread": 90.0,
		"speed": Vector2(0.02, 0.10), "scale": Vector2(0.8, 1.3), "angle": 12.0, "curve": &"grow",
		"ramp": &"faint", "local": true, "aabb": box})
	var crystals := _emitter(parent, &"Glints", &"cryo_crystal", Vector2(0.13, 0.13), {
		"amount": 16, "lifetime": 1.4, "at": Vector3(0, 0.6, 0), "box": patch, "spread": 180.0,
		"speed": Vector2(0.01, 0.07), "scale": Vector2(0.5, 1.2), "angle": 180.0, "curve": &"twinkle",
		"ramp": &"puff", "local": true, "aabb": box})
	return {"spores": spores, "burn_emitters": [flames, embers, soot], "brittle_emitters": [rime, crystals],
		"emitters": [spores, flames, embers, soot, rime, crystals]}


## Airflow down the fan's -Z, plus one stream per element WindCone.carry can hold.
static func attach_wind_fan_vfx(parent: Node3D, origin: Vector3) -> Dictionary:
	var airflow := _wind_flow(parent, origin)
	var carry := {
		&"fire": [
			_stream(parent, &"CarryFlames", &"fire_flame", Vector2(0.8, 1.1), origin, 30, {"angle": 25.0, "ramp": &"flame"}),
			_stream(parent, &"CarryEmbers", &"fire_ember", Vector2(0.18, 0.18), origin, 18, {"ramp": &"ember"})],
		&"frost": [
			_stream(parent, &"CarryFrostMist", &"cryo_mist", Vector2(0.7, 0.7), origin, 20, {"curve": &"grow_big"}),
			_stream(parent, &"CarryFlakes", &"cryo_crystal", Vector2(0.16, 0.16), origin, 18, {})],
		&"charge": [
			_stream(parent, &"CarryZaps", &"electric_zap", Vector2(0.65, 0.65), origin, 24, {"ramp": &"zap", "random": 0.8})],
		&"oil": [
			_stream(parent, &"CarryOil", &"oil_bubble", Vector2(0.16, 0.16), origin, 24, {}),
			_stream(parent, &"CarryFumes", &"oil_fume", Vector2(0.6, 0.6), origin, 14, {"curve": &"grow_big"})],
		&"water": [
			_stream(parent, &"CarrySpray", &"water_drop", Vector2(0.14, 0.14), origin, 30, {}),
			_stream(parent, &"CarrySprayMist", &"water_mist", Vector2(0.6, 0.6), origin, 14, {"curve": &"grow_big"})],
	}
	var all: Array = [airflow]
	for kind: StringName in carry:
		all.append_array(carry[kind])
	return {"airflow": airflow, "carry": carry, "emitters": all}


## The addon's emitter with its box, speed, size and life cut down to the cone. Its emission schedule is tied to its
## particle count, so that stays and amount_ratio thins it. Streaks travel down the node's -Z.
static func _wind_flow(parent: Node3D, origin: Vector3) -> GPUParticles3D:
	var scene := WIND_FLOWS.instantiate()
	var flow := scene.find_children("*", "GPUParticles3D", true, false)[0] as GPUParticles3D
	flow.owner = null
	flow.get_parent().remove_child(flow)
	scene.free()
	var proc := flow.process_material.duplicate() as ShaderMaterial
	var params := {
		&"world_space": false, &"shape_position": Vector3.ZERO, &"shape_scale": Vector3(0.9, 0.9, 0.3),
		# x = curve mode 3 (random between y and z)
		&"start_lifetime": Vector4(3, 0.8, 1.1, 0), &"start_speed": Vector4(3, 9.0, 12.0, 0),
		&"start_size_x": Vector4(3, 0.22, 0.4, 0), &"start_size_y": Vector4(3, 0.08, 0.16, 0),
		&"start_size_z": Vector4(3, 0.5, 1.2, 0),
	}
	for param: StringName in params:
		proc.set_shader_parameter(param, params[param])
	flow.set_meta(&"base_a", proc.get_shader_parameter(&"start_color_a"))
	flow.set_meta(&"base_b", proc.get_shader_parameter(&"start_color_b"))
	flow.name = &"Airflow"
	flow.process_material = proc
	var mat := flow.material_override.duplicate() as ShaderMaterial # the weather wind keeps the subtle original
	mat.set_shader_parameter(&"emission_multiply", 1.8)
	mat.set_shader_parameter(&"camera_depth_fade_length", 0.8)
	flow.material_override = mat
	flow.position = origin
	flow.emitting = false
	flow.preprocess = 0.0
	flow.amount_ratio = AIRFLOW_RATIO
	flow.visibility_aabb = AABB(Vector3(-7.0, -7.0, -14.0), Vector3(14.0, 14.0, 16.0))
	flow.visibility_range_end = DRAW_RANGE
	parent.add_child(flow)
	tint_airflow(flow, Color.WHITE)
	return flow


static func tint_airflow(flow: GPUParticles3D, tint: Color) -> void:
	var proc := flow.process_material as ShaderMaterial
	for pair: Array in [[&"start_color_a", &"base_a"], [&"start_color_b", &"base_b"]]:
		var base: Vector4 = flow.get_meta(pair[1])
		proc.set_shader_parameter(pair[0], Vector4(base.x * tint.r, base.y * tint.g, base.z * tint.b,
			clampf(base.w * AIRFLOW_ALPHA_BOOST, 0.0, 1.0)))


static func _stream(parent: Node3D, node_name: StringName, preset: StringName, size: Vector2, origin: Vector3,
		amount: int, extra: Dictionary) -> GPUParticles3D:
	var opts := {
		"amount": amount, "lifetime": 0.95, "at": origin, "radius": 0.34, "direction": Vector3(0, 0, -1),
		"spread": WindFanToy.FAN_ANGLE * 0.7, "speed": Vector2(10.0, 13.0), "scale": Vector2(0.7, 1.4),
		"angle": 180.0, "curve": &"grow", "ramp": &"puff",
		"aabb": AABB(Vector3(-7.0, -7.0, -14.0), Vector3(14.0, 14.0, 16.0))}
	opts.merge(extra, true)
	return _emitter(parent, node_name, preset, size, opts)


static func _light(parent: Node3D, node_name: StringName, at: Vector3, color: Color, energy: float,
		reach: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = at
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	parent.add_child(light)
	return light


static func _emitter(parent: Node3D, node_name: StringName, preset: StringName, size: Vector2,
		o: Dictionary) -> GPUParticles3D:
	var p := ParticleProcessMaterial.new()
	if o.has("box"):
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		p.emission_box_extents = o["box"]
	elif o.has("ring"):
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = o["ring"]
		p.emission_ring_inner_radius = o.get("ring_inner", 0.0)
		p.emission_ring_height = o.get("ring_height", 0.02)
	else:
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = o.get("radius", 0.1)
		p.emission_shape_scale = Vector3(1.0, o.get("flat", 1.0), 1.0)
	p.direction = o.get("direction", Vector3.UP)
	p.spread = o.get("spread", 20.0)
	var speed: Vector2 = o.get("speed", Vector2.ONE)
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = o.get("gravity", Vector3.ZERO)
	var damping: float = o.get("damping", 0.0)
	p.damping_min = damping
	p.damping_max = damping
	var scale: Vector2 = o.get("scale", Vector2.ONE)
	p.scale_min = scale.x
	p.scale_max = scale.y
	var angle: float = o.get("angle", 0.0)
	p.angle_min = -angle
	p.angle_max = angle
	p.scale_curve = _curve(o.get("curve", &"grow"))
	p.color_ramp = _ramp(o.get("ramp", &"puff"))
	p.particle_flag_align_y = o.get("align", false)
	if o.has("turbulence"):
		p.turbulence_enabled = true
		p.turbulence_noise_strength = o["turbulence"]
		p.turbulence_noise_scale = 2.0

	var e := GPUParticles3D.new()
	e.name = node_name
	e.emitting = false
	e.amount = o.get("amount", 12)
	e.lifetime = o.get("lifetime", 1.0)
	e.randomness = o.get("random", 0.3)
	e.explosiveness = o.get("explosiveness", 0.0)
	e.local_coords = o.get("local", false)
	e.position = o.get("at", Vector3.ZERO)
	e.process_material = p
	e.draw_pass_1 = _quad(preset, size)
	e.visibility_aabb = o.get("aabb", AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8)))
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.visibility_range_end = DRAW_RANGE
	parent.add_child(e)
	return e


static func _quad(preset: StringName, size: Vector2) -> QuadMesh:
	var key := "%s_%.3f_%.3f" % [preset, size.x, size.y]
	if not _quads.has(key):
		var quad := QuadMesh.new()
		quad.size = size
		quad.material = _material(preset)
		_quads[key] = quad
	return _quads[key]


static func _material(key: StringName) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var mat := ShaderMaterial.new()
	var params := {}
	if ADD_PRESETS.has(key):
		var a: Array = ADD_PRESETS[key]
		mat.shader = ADD_SHADER
		params = {&"sprite_tex": a[0], &"tint_color": a[1], &"emissive_gain": a[2]}
		params.merge(a[3])
	elif MIX_PRESETS.has(key):
		var m: Array = MIX_PRESETS[key]
		mat.shader = MIX_SHADER
		params = {&"sprite_tex": m[0], &"tint_color": m[1], &"opacity": m[2]}
		params.merge(m[4])
	else:
		var puff: Array = MIST_PRESETS[key]
		mat.shader = MIST_SHADER
		params = {&"noise_tex": BILLOW_TEX, &"detail_tex": WISP_TEX, &"curl_tex": CURL_TEX,
			&"opacity": puff[2], &"use_instance_custom": 0.0, &"rotate_by_phase": 1.0, &"rim_strength": 0.12,
			&"soft_fade_dist": 0.6, &"near_fade_start": 0.4, &"near_fade_end": 1.5, &"water_fade_dist": 0.3}
	for name_: StringName in params:
		mat.set_shader_parameter(name_, params[name_])
	_mats[key] = mat
	_apply_day(key)
	return mat


static func _apply_day(key: StringName) -> void:
	var mat: ShaderMaterial = _mats[key]
	if MIX_PRESETS.has(key):
		mat.set_shader_parameter(&"daylight_scale", lerpf(MIX_PRESETS[key][3], 1.0, _day))
		mat.set_shader_parameter(&"daylight_tint", Vector3(_day_tint.r, _day_tint.g, _day_tint.b))
		mat.set_shader_parameter(&"flood_y", _flood_y)
	elif MIST_PRESETS.has(key):
		var puff: Array = MIST_PRESETS[key]
		var k := lerpf(puff[3], 1.0, _day)
		var tint := Color(_day_tint.r * k, _day_tint.g * k, _day_tint.b * k)
		mat.set_shader_parameter(&"base_color", (puff[0] as Color) * tint)
		mat.set_shader_parameter(&"lit_color", (puff[1] as Color) * tint)
		mat.set_shader_parameter(&"rim_color", (puff[1] as Color) * tint)
		mat.set_shader_parameter(&"flood_y", _flood_y)


static func _curve(key: StringName) -> CurveTexture:
	if not _curves.has(key):
		var points: Array = {
			&"grow": [Vector2(0, 0.55), Vector2(1, 1.35)],
			&"grow_big": [Vector2(0, 0.35), Vector2(1, 2.2)],
			&"shrink": [Vector2(0, 1.0), Vector2(1, 0.2)],
			&"flame": [Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.25)],
			&"twinkle": [Vector2(0, 0.0), Vector2(0.4, 1.0), Vector2(1, 0.0)],
		}[key]
		var c := Curve.new()
		c.max_value = 4.0
		for point: Vector2 in points:
			c.add_point(point)
		var tex := CurveTexture.new()
		tex.curve = c
		_curves[key] = tex
	return _curves[key]


static func _ramp(key: StringName) -> GradientTexture1D:
	if not _ramps.has(key):
		var stops: Array = {
			&"flame": [[0.0, Color(1, 0.9, 0.55, 0.0)], [0.12, Color(1, 0.72, 0.22, 1.0)],
				[0.65, Color(1, 0.30, 0.05, 0.8)], [1.0, Color(0.6, 0.06, 0.02, 0.0)]],
			&"ember": [[0.0, Color(1, 0.9, 0.6, 1.0)], [0.6, Color(1, 0.45, 0.1, 1.0)], [1.0, Color(0.8, 0.15, 0.05, 0.0)]],
			&"zap": [[0.0, Color(1, 1, 1, 1)], [0.7, Color(0.6, 0.9, 1, 0.9)], [1.0, Color(0.3, 0.7, 1, 0.0)]],
			&"puff": [[0.0, Color(1, 1, 1, 0.0)], [0.18, Color(1, 1, 1, 1.0)], [0.65, Color(1, 1, 1, 0.75)],
				[1.0, Color(1, 1, 1, 0.0)]],
			&"faint": [[0.0, Color(1, 1, 1, 0.0)], [0.3, Color(1, 1, 1, 0.5)], [1.0, Color(1, 1, 1, 0.0)]],
		}[key]
		var g := Gradient.new()
		var offsets := PackedFloat32Array()
		var colors := PackedColorArray()
		for stop: Array in stops:
			offsets.append(stop[0])
			colors.append(stop[1])
		g.offsets = offsets
		g.colors = colors
		var tex := GradientTexture1D.new()
		tex.gradient = g
		_ramps[key] = tex
	return _ramps[key]
