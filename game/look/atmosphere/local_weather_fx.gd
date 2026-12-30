class_name LocalWeatherFx
extends Node3D
## Shared lightweight pooled local weather emitters driven by AtmosphereState.layers.
## Uses soft_mist.gdshader, soft_streak.gdshader, and WeatherShelter roof/leeward suppression.

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const STREAK_SHADER := preload("res://game/look/atmosphere/shaders/soft_streak.gdshader")
const VEFECTS_WIND_FLOWS_FAST := preload("res://addons/Vefects/Wind VFX/VFX/Particles/VFX_Wind_Flows_02_Fast.tscn")
const VEFECTS_WIND_DUST := preload("res://addons/Vefects/Wind VFX/VFX/Particles/VFX_Wind_Dust_Specs_01.tscn")

const TEX_RAIN := preload("res://game/look/atmosphere/textures/rain_streak.png")
const TEX_SNOW := preload("res://game/look/atmosphere/textures/snow_soft.png")
const TEX_DUST := preload("res://game/look/atmosphere/textures/dust_mote.png")
const TEX_BILLOW_SOFT := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const TEX_WISP_A := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const TEX_WISP_B := preload("res://game/look/atmosphere/textures/wisp_noise_b.png")
const TEX_CURL := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")

const RAIN_AMOUNT := 500
const RAIN_MIST_AMOUNT := 56
const SPLASH_COUNT := 64
const SPLASH_RADIUS := 18.0
const SPLASH_LIFE := 0.48
const SPLASH_TICK := 0.045
const SNOW_AMOUNT := 360
const FOG_WISP_AMOUNT := 38
const SURGE_STEAM_AMOUNT := 84
const HEAT_DUST_AMOUNT := 90
const DEBRIS_ASH_AMOUNT := 110
const ACTIVE_EPS := 0.01
const WIND_FX_SCALE := 0.5
const WIND_FLOW_ALPHA_BOOST := 3.0
const WIND_DUST_ALPHA_BOOST := 1.6

class VefectsFx:
	var root: Node3D
	var particles: GPUParticles3D
	var proc: ShaderMaterial
	var base_a := Vector4(1.0, 1.0, 1.0, 1.0)
	var base_b := Vector4(1.0, 1.0, 1.0, 1.0)
	var alpha_boost := 1.0
	var showing := false

const SPLASH_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

uniform vec3 splash_color : source_color = vec3(0.92, 0.96, 1.0);
uniform float opacity = 0.65;
uniform float flood_y = -1000000.0;

varying vec3 v_world_pos;
varying float v_life;

void vertex() {
	v_life = COLOR.a;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (v_world_pos.y < flood_y) {
		discard;
	}
	float life = clamp(v_life, 0.0, 1.0);
	if (life <= 0.002) {
		discard;
	}
	float age = 1.0 - life;
	float r = length(UV * 2.0 - 1.0);
	float ring_r = mix(0.14, 0.88, age);
	float band = smoothstep(ring_r - 0.14, ring_r - 0.03, r) * (1.0 - smoothstep(ring_r + 0.03, ring_r + 0.14, r));
	float alpha = band * smoothstep(0.0, 0.25, life) * clamp(opacity, 0.0, 1.0);
	if (alpha < 0.008) {
		discard;
	}
	vec3 col = atmo_apply_fog(splash_color, v_world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = col;
	ALPHA = alpha;
}
"""

var city: CityWorld = null

var _built := false
var _rng := RandomNumberGenerator.new()
var _last_usec := 0
var _transient: Node3D

# Rain
var _rain_streaks: GPUParticles3D
var _rain_streak_proc: ParticleProcessMaterial
var _rain_streak_mat: ShaderMaterial
var _rain_mist: GPUParticles3D
var _rain_mist_mat: ShaderMaterial
var _splash_node: MultiMeshInstance3D
var _splash_mm: MultiMesh
var _splash_mat: ShaderMaterial
var _rings: Array[Dictionary] = []
var _splash_accum := 0.0
var _splash_cursor := 0

# Snow & Spindrift
var _snow_motes: GPUParticles3D
var _snow_proc: ParticleProcessMaterial
var _snow_mat: ShaderMaterial
var _spindrift_flows: VefectsFx

# Wind
var _wind_flows: VefectsFx
var _wind_dust: VefectsFx

# Fog wisps
var _fog_wisps: GPUParticles3D
var _fog_proc: ParticleProcessMaterial
var _fog_mat: ShaderMaterial

# Surge steam
var _surge_steam: GPUParticles3D
var _surge_proc: ParticleProcessMaterial
var _surge_mat: ShaderMaterial

# Heat dust & Debris ash
var _heat_dust: GPUParticles3D
var _heat_mat: ShaderMaterial
var _debris_ash: GPUParticles3D
var _ash_proc: ParticleProcessMaterial
var _ash_mat: ShaderMaterial


func _ready() -> void:
	_ensure_built()


func update_state(s: AtmosphereState) -> void:
	if s == null:
		return
	_ensure_built()

	var now := Time.get_ticks_usec()
	var dt := 0.016 if _last_usec == 0 else clampf(float(now - _last_usec) * 1e-6, 0.0, 0.1)
	_last_usec = now

	var wdir := Vector3(s.wind_dir.x, 0.0, s.wind_dir.z)
	wdir = wdir.normalized() if wdir.length_squared() > 1e-6 else Vector3.RIGHT
	var wind_speed := maxf(s.wind_speed, 0.0)
	var squall := clampf(s.squall_intensity, 0.0, 1.0)
	var wind_atten := clampf(1.0 - (s.shelter.wind_cover * 0.9 if s.shelter != null else 0.0), 0.05, 1.0)
	var roof_ok := not s.underwater
	var layers := s.layers

	_update_rain(s, dt, wdir, wind_speed, squall, float(layers.get(&"rain", 0.0)) if roof_ok else 0.0)
	_update_snow(s, wdir, squall, wind_atten,
		float(layers.get(&"snow", 0.0)) if roof_ok else 0.0,
		float(layers.get(&"spindrift", 0.0)) if roof_ok else 0.0)
	_update_wind_motes(s, wdir, wind_speed, squall, wind_atten,
		float(layers.get(&"wind_motes", 0.0)) if roof_ok else 0.0)
	_update_fog_wisps(s, wdir, float(layers.get(&"fog_wisps", 0.0)) if roof_ok else 0.0)
	_update_surge_steam(s, wdir, squall, float(layers.get(&"surge_steam", 0.0)) if roof_ok else 0.0)
	_update_heat_dust(s, wdir, float(layers.get(&"heat_dust", 0.0)) if roof_ok else 0.0)
	_update_debris_ash(s, wdir, float(layers.get(&"debris_ash", 0.0)) if roof_ok else 0.0)


func spawn_strike_telegraph(at: Vector3, duration: float, flood_y: float) -> void:
	_ensure_built()
	LightningBolt.spawn_telegraph(_transient, at, duration, flood_y)


func spawn_strike_bolt(at: Vector3, flood_y: float) -> void:
	_ensure_built()
	LightningBolt.spawn_bolt(_transient, at, flood_y)


func clear() -> void:
	_last_usec = 0
	_splash_accum = 0.0
	if _built:
		for node in [
			_rain_streaks, _rain_mist, _snow_motes,
			_fog_wisps, _surge_steam, _heat_dust, _debris_ash
		]:
			if node != null:
				node.emitting = false
				node.visible = false
		_clear_vefects(_spindrift_flows)
		_clear_vefects(_wind_flows)
		_clear_vefects(_wind_dust)
		if _splash_node != null and _splash_mm != null:
			_splash_node.visible = false
			for i in _rings.size():
				_rings[i].active = false
				_rings[i].age = 0.0
				_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
				_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
	if _transient != null:
		for child in _transient.get_children():
			child.queue_free()


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_rng.seed = hash(["local_weather_fx_v1"])

	_transient = Node3D.new()
	_transient.name = &"TransientFx"
	add_child(_transient)

	var streak_ramp := _make_fade_ramp(0.14, 0.84, 1.0)
	var mist_ramp := _make_fade_ramp(0.22, 0.68, 1.0)

	# Rain streaks
	_rain_streak_proc = _make_box_proc(Vector3(19.0, 12.0, 19.0), Vector3.DOWN, 19.0, 25.0, 0.88, 1.15, streak_ramp)
	_rain_streak_mat = _make_streak_mat(TEX_RAIN, Color(0.84, 0.90, 0.97), 0.022, 1.6, 0.0, 0.0, 0.58, 1)
	_rain_streaks = _make_particles(&"RainStreaks", RAIN_AMOUNT, 1.05, _rain_streak_proc, _rain_streak_mat)

	# Rain low white ground/water mist
	var rain_mist_proc := _make_box_proc(Vector3(19.0, 1.6, 19.0), Vector3.RIGHT, 0.8, 2.2, 6.5, 11.5, mist_ramp)
	rain_mist_proc.spread = 42.0
	rain_mist_proc.gravity = Vector3(0.0, 0.14, 0.0)
	rain_mist_proc.angle_min = -180.0
	rain_mist_proc.angle_max = 180.0
	rain_mist_proc.scale_curve = _make_scale_curve(0.70, 1.15, 1.45)
	rain_mist_proc.turbulence_enabled = true
	rain_mist_proc.turbulence_noise_strength = 0.45
	rain_mist_proc.turbulence_noise_scale = 3.2
	_rain_mist_mat = _make_mist_mat(
		TEX_BILLOW_SOFT, TEX_WISP_A, Vector2(0.04, -0.025), Vector2(-0.025, -0.015),
		Color(0.74, 0.82, 0.90), Color(0.94, 0.96, 0.99), Color(1.0, 0.99, 0.96),
		0.20, 0.32, 0.08, 2.8, 0
	)
	_rain_mist = _make_particles(&"RainMist", RAIN_MIST_AMOUNT, 3.8, rain_mist_proc, _rain_mist_mat)

	# Rain splashes
	var splash_shader := Shader.new()
	splash_shader.code = SPLASH_SHADER_CODE
	_splash_mat = ShaderMaterial.new()
	_splash_mat.shader = splash_shader
	_splash_mat.render_priority = 1
	var splash_mesh := PlaneMesh.new()
	splash_mesh.size = Vector2(0.55, 0.55)
	splash_mesh.surface_set_material(0, _splash_mat)
	_splash_mm = MultiMesh.new()
	_splash_mm.transform_format = MultiMesh.TRANSFORM_3D
	_splash_mm.use_colors = true
	_splash_mm.mesh = splash_mesh
	_splash_mm.instance_count = SPLASH_COUNT
	_splash_node = MultiMeshInstance3D.new()
	_splash_node.name = &"RainSplashes"
	_splash_node.multimesh = _splash_mm
	_splash_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_node.top_level = true
	_splash_node.visible = false
	add_child(_splash_node)
	for i in SPLASH_COUNT:
		_rings.append({active = false, age = 0.0, pos = Vector3.ZERO})
		_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))

	# Snow motes
	_snow_proc = _make_box_proc(Vector3(18.0, 10.0, 18.0), Vector3.DOWN, 1.8, 3.2, 0.72, 1.35, streak_ramp)
	_snow_proc.spread = 18.0
	_snow_mat = _make_streak_mat(TEX_SNOW, Color(0.95, 0.98, 1.0), 0.14, 0.14, 0.0, 0.55, 0.78, 1)
	_snow_motes = _make_particles(&"SnowMotes", SNOW_AMOUNT, 4.2, _snow_proc, _snow_mat)

	# Spindrift wind ribbons
	_spindrift_flows = _make_vefects(VEFECTS_WIND_FLOWS_FAST, &"SpindriftFlows", WIND_FLOW_ALPHA_BOOST)

	# Tempest wind flows and dust specks
	_wind_flows = _make_vefects(VEFECTS_WIND_FLOWS_FAST, &"WindFlows", WIND_FLOW_ALPHA_BOOST)
	_wind_dust = _make_vefects(VEFECTS_WIND_DUST, &"WindDust", WIND_DUST_ALPHA_BOOST)
	_wind_dust.particles.preprocess = 8.0

	# Fog parallax wisps
	_fog_proc = _make_box_proc(Vector3(26.0, 9.0, 26.0), Vector3.RIGHT, 0.45, 1.15, 14.0, 24.0, mist_ramp)
	_fog_proc.spread = 48.0
	_fog_proc.angle_min = -180.0
	_fog_proc.angle_max = 180.0
	_fog_proc.scale_curve = _make_scale_curve(0.75, 1.15, 1.40)
	_fog_proc.turbulence_enabled = true
	_fog_proc.turbulence_noise_strength = 0.30
	_fog_proc.turbulence_noise_scale = 4.5
	_fog_mat = _make_mist_mat(
		TEX_BILLOW_SOFT, TEX_WISP_A, Vector2(0.025, -0.01), Vector2(-0.018, 0.012),
		Color(0.76, 0.82, 0.88), Color(0.92, 0.95, 0.98), Color(0.96, 0.97, 1.0),
		0.16, 0.32, 0.07, 4.5, 0
	)
	_fog_mat.set_shader_parameter(&"use_shelter", 0.0)
	_fog_mat.set_shader_parameter(&"near_fade_start", 1.6)
	_fog_mat.set_shader_parameter(&"near_fade_end", 5.0)
	_fog_wisps = _make_particles(&"FogWisps", FOG_WISP_AMOUNT, 7.2, _fog_proc, _fog_mat)

	# Surge boiling charcoal-crimson steam rising from flood_level up to Weather.SURGE_BAND (12 m)
	_surge_proc = _make_box_proc(Vector3(20.0, 1.8, 20.0), Vector3.UP, 1.6, 3.4, 5.5, 10.5, mist_ramp)
	_surge_proc.spread = 32.0
	_surge_proc.gravity = Vector3(0.0, 0.55, 0.0)
	_surge_proc.angle_min = -180.0
	_surge_proc.angle_max = 180.0
	_surge_proc.scale_curve = _make_scale_curve(0.65, 1.20, 1.55)
	_surge_proc.turbulence_enabled = true
	_surge_proc.turbulence_noise_strength = 0.75
	_surge_proc.turbulence_noise_scale = 2.2
	_surge_mat = _make_mist_mat(
		TEX_BILLOW_SOFT, TEX_WISP_B, Vector2(0.02, -0.11), Vector2(-0.015, -0.07),
		Color(0.14, 0.08, 0.10), Color(0.32, 0.13, 0.12), Color(0.92, 0.32, 0.11),
		0.40, 0.44, 0.10, 3.2, 1
	)
	_surge_mat.set_shader_parameter(&"use_shelter", 0.0)
	_surge_mat.set_shader_parameter(&"erode_amount", 0.04)
	_surge_mat.set_shader_parameter(&"erode_strength", 0.42)
	_surge_mat.set_shader_parameter(&"erode_softness", 0.48)
	_surge_steam = _make_particles(&"SurgeSteam", SURGE_STEAM_AMOUNT, 3.8, _surge_proc, _surge_mat)

	# Heat dust motes
	var heat_proc := _make_box_proc(Vector3(16.0, 8.0, 16.0), Vector3(0.2, 1.0, 0.0).normalized(), 0.7, 1.8, 0.7, 1.3, streak_ramp)
	heat_proc.spread = 48.0
	heat_proc.gravity = Vector3(0.0, 0.35, 0.0)
	_heat_mat = _make_streak_mat(TEX_DUST, Color(1.0, 0.82, 0.44), 0.10, 0.10, 0.0, 0.48, 0.58, 1)
	_heat_mat.set_shader_parameter(&"rim_color", Color(1.0, 0.96, 0.76))
	_heat_mat.set_shader_parameter(&"rim_mix", 0.35)
	_heat_dust = _make_particles(&"HeatDust", HEAT_DUST_AMOUNT, 4.0, heat_proc, _heat_mat)

	# Debris ash motes
	_ash_proc = _make_box_proc(Vector3(18.0, 10.0, 18.0), Vector3(0.45, -1.0, 0.0).normalized(), 2.2, 4.5, 0.75, 1.45, streak_ramp)
	_ash_proc.spread = 28.0
	_ash_mat = _make_streak_mat(TEX_DUST, Color(0.22, 0.19, 0.17), 0.11, 0.14, 0.0, 0.42, 0.65, 1)
	_debris_ash = _make_particles(&"DebrisAsh", DEBRIS_ASH_AMOUNT, 3.6, _ash_proc, _ash_mat)


func _update_rain(s: AtmosphereState, dt: float, wdir: Vector3, wind_speed: float, squall: float, w: float) -> void:
	var k := clampf(w, 0.0, 1.0)
	var show := k > ACTIVE_EPS
	_rain_streaks.visible = show
	_rain_streaks.emitting = show
	_rain_mist.visible = show
	_rain_mist.emitting = show

	if show:
		var slant := clampf(0.16 + wind_speed * 0.022 + squall * 0.24, 0.12, 0.62)
		var fall := (Vector3.DOWN + wdir * slant).normalized()
		_rain_streaks.amount_ratio = clampf(k, 0.06, 1.0)
		_set_world_pos(_rain_streaks, s.cam_pos + Vector3.UP * 2.5)
		_rain_streak_proc.direction = fall
		_rain_streak_mat.set_shader_parameter(&"fall_dir", fall)
		_rain_streak_mat.set_shader_parameter(&"opacity", clampf(0.62 * k, 0.0, 1.0))
		_rain_streak_mat.set_shader_parameter(&"flood_y", s.flood_level)
		_push_shelter(_rain_streak_mat, s.shelter)

		_rain_mist.amount_ratio = clampf(k, 0.08, 1.0)
		var mist_y := maxf(s.flood_level + 1.1, s.cam_pos.y - 1.2)
		_set_world_pos(_rain_mist, Vector3(s.cam_pos.x, mist_y, s.cam_pos.z))
		var rain_day := _daylight_mul(s)
		_rain_mist_mat.set_shader_parameter(&"base_color", Color(0.74, 0.82, 0.90).lerp(s.fog_world_color, 0.35) * rain_day)
		_rain_mist_mat.set_shader_parameter(&"lit_color", Color(0.94, 0.96, 0.99).lerp(s.fog_world_color, 0.25) * rain_day)
		_rain_mist_mat.set_shader_parameter(&"rim_color", s.cloud0_rim.lerp(Color(1.0, 0.99, 0.96), 0.35) * rain_day)
		_rain_mist_mat.set_shader_parameter(&"scroll_speed", Vector2(0.03 + clampf(wind_speed * 0.003, 0.0, 0.08), -0.025))
		_rain_mist_mat.set_shader_parameter(&"opacity", clampf(0.26 * k, 0.0, 0.38))
		_rain_mist_mat.set_shader_parameter(&"flood_y", s.flood_level)
		_push_shelter(_rain_mist_mat, s.shelter)

		_splash_mat.set_shader_parameter(&"opacity", clampf(0.62 * k, 0.0, 1.0))
		_splash_mat.set_shader_parameter(&"flood_y", s.flood_level)
		_splash_accum += dt
		while _splash_accum >= SPLASH_TICK:
			_splash_accum -= SPLASH_TICK
			_spawn_splash_tick(s)
	else:
		_splash_accum = 0.0

	_age_rings(dt)
	_splash_node.visible = show or _any_ring_active()


func _update_snow(s: AtmosphereState, wdir: Vector3, squall: float, wind_atten: float,
		snow_w: float, spin_w: float) -> void:
	var sk := clampf(snow_w, 0.0, 1.0)
	var show_snow := sk > ACTIVE_EPS
	_snow_motes.visible = show_snow
	_snow_motes.emitting = show_snow
	if show_snow:
		var slant := clampf(0.18 + squall * 0.65, 0.15, 0.85) * wind_atten
		var fall := (Vector3.DOWN + wdir * slant).normalized()
		_snow_motes.amount_ratio = clampf(sk, 0.08, 1.0)
		_set_world_pos(_snow_motes, s.cam_pos + Vector3.UP * 1.8)
		_snow_proc.direction = fall
		_snow_mat.set_shader_parameter(&"fall_dir", fall)
		_snow_mat.set_shader_parameter(&"swirl_amp", lerpf(0.55, 0.25, squall) * wind_atten)
		_snow_mat.set_shader_parameter(&"opacity", clampf(0.82 * sk, 0.0, 1.0))
		_snow_mat.set_shader_parameter(&"flood_y", s.flood_level)
		_push_shelter(_snow_mat, s.shelter)

	var spk := clampf(spin_w * lerpf(0.45, 1.0, squall * squall) * wind_atten, 0.0, 1.0)
	var show_spin := spk > ACTIVE_EPS
	var spin_day := _daylight_mul(s)
	var spin_tint := Color(0.82 * spin_day, 0.90 * spin_day, spin_day, 1.0)
	_apply_vefects(_spindrift_flows, show_spin, _wind_anchor(s.cam_pos, WIND_FX_SCALE), wdir, WIND_FX_SCALE,
		clampf(spk, 0.06, 1.0), lerpf(0.8, 1.7, squall), spin_tint)


func _update_wind_motes(s: AtmosphereState, wdir: Vector3, wind_speed: float, squall: float,
		wind_atten: float, w: float) -> void:
	var k := clampf(w * wind_atten, 0.0, 1.0)
	var show := k > ACTIVE_EPS
	var day := _daylight_mul(s)
	var warm_tint := Color(0.96 * day, 0.88 * day, 0.74 * day, 1.0)
	var anchor := _wind_anchor(s.cam_pos, WIND_FX_SCALE)
	var gust := clampf(wind_speed / 26.0 + squall * 0.3, 0.0, 1.0)
	_apply_vefects(_wind_flows, show, anchor, wdir, WIND_FX_SCALE, clampf(k, 0.05, 1.0),
		lerpf(0.7, 1.7, gust), warm_tint)
	_apply_vefects(_wind_dust, show, anchor, wdir, WIND_FX_SCALE, clampf(k, 0.08, 1.0),
		lerpf(0.8, 1.3, gust), warm_tint)


func _update_fog_wisps(s: AtmosphereState, wdir: Vector3, w: float) -> void:
	var k := clampf(w, 0.0, 1.0)
	var show := k > ACTIVE_EPS
	_fog_wisps.visible = show
	_fog_wisps.emitting = show
	if not show:
		return
	_fog_wisps.amount_ratio = clampf(k, 0.1, 1.0)
	_fog_proc.direction = wdir
	_set_world_pos(_fog_wisps, s.cam_pos)
	var mist_tint := s.fog_world_color
	var fog_day := _daylight_mul(s)
	_fog_mat.set_shader_parameter(&"base_color", mist_tint * 0.90)
	_fog_mat.set_shader_parameter(&"lit_color", mist_tint.lerp(Color.WHITE * fog_day, 0.32))
	_fog_mat.set_shader_parameter(&"rim_color", mist_tint.lerp(s.cloud0_rim, 0.35) * fog_day)
	_fog_mat.set_shader_parameter(&"opacity", clampf(0.36 * k, 0.0, 0.50))
	_fog_mat.set_shader_parameter(&"flood_y", s.flood_level)


func _update_surge_steam(s: AtmosphereState, wdir: Vector3, squall: float, w: float) -> void:
	var above := maxf(s.cam_pos.y - s.flood_level, 0.0)
	var band_fade := 1.0 - smoothstep(24.0, 50.0, above)
	var k := clampf(w * band_fade, 0.0, 1.0)
	var show := k > ACTIVE_EPS
	_surge_steam.visible = show
	_surge_steam.emitting = show
	if not show:
		return
	_surge_steam.amount_ratio = clampf(k, 0.08, 1.0)
	_surge_steam.speed_scale = lerpf(0.85, 1.45, squall)
	_surge_proc.direction = (Vector3.UP + wdir * 0.28).normalized()
	_set_world_pos(_surge_steam, Vector3(s.cam_pos.x, s.flood_level + 1.2, s.cam_pos.z))
	_surge_mat.set_shader_parameter(&"opacity", clampf(0.44 * k, 0.0, 0.58))
	_surge_mat.set_shader_parameter(&"flood_y", s.flood_level)


func _update_heat_dust(s: AtmosphereState, wdir: Vector3, w: float) -> void:
	var k := clampf(w, 0.0, 1.0)
	var show := k > ACTIVE_EPS
	_heat_dust.visible = show
	_heat_dust.emitting = show
	if not show:
		return
	_heat_dust.amount_ratio = clampf(k, 0.08, 1.0)
	var rise := (Vector3.UP + wdir * 0.25).normalized()
	_set_world_pos(_heat_dust, s.cam_pos)
	_heat_mat.set_shader_parameter(&"fall_dir", rise)
	_heat_mat.set_shader_parameter(&"opacity", clampf(0.58 * k, 0.0, 0.85))
	_heat_mat.set_shader_parameter(&"flood_y", s.flood_level)
	_push_shelter(_heat_mat, s.shelter)


func _update_debris_ash(s: AtmosphereState, wdir: Vector3, w: float) -> void:
	var k := clampf(w, 0.0, 1.0)
	var show := k > ACTIVE_EPS
	_debris_ash.visible = show
	_debris_ash.emitting = show
	if not show:
		return
	var fall := (Vector3.DOWN + wdir * 0.45).normalized()
	_debris_ash.amount_ratio = clampf(k, 0.08, 1.0)
	_ash_proc.direction = fall
	_set_world_pos(_debris_ash, s.cam_pos + Vector3.UP * 2.0)
	_ash_mat.set_shader_parameter(&"fall_dir", fall)
	_ash_mat.set_shader_parameter(&"opacity", clampf(0.65 * k, 0.0, 0.9))
	_ash_mat.set_shader_parameter(&"flood_y", s.flood_level)
	_push_shelter(_ash_mat, s.shelter)


func _spawn_splash_tick(s: AtmosphereState) -> void:
	var count := 3 if _rng.randf() < 0.5 else 4
	for _i in count:
		var angle := _rng.randf() * TAU
		var dist := sqrt(_rng.randf()) * SPLASH_RADIUS
		var x := s.cam_pos.x + sin(angle) * dist
		var z := s.cam_pos.z + cos(angle) * dist
		if city != null and is_instance_valid(city) and city.world != null:
			var from_y := maxf(s.cam_pos.y, s.flood_level) + 26.0
			var hit: Dictionary = city.world.raycast(Vector3(x, from_y, z), Vector3.DOWN, from_y - s.flood_level + 0.5)
			if hit.is_empty():
				_spawn_ring(Vector3(x, s.flood_level + 0.04, z))
			elif Vector3(hit.get("normal", Vector3.UP)).y > 0.5:
				_spawn_ring(Vector3(hit.position) + Vector3.UP * 0.04)
		elif s.cam_pos.y - s.flood_level < 22.0:
			_spawn_ring(Vector3(x, s.flood_level + 0.04, z))


func _spawn_ring(pos: Vector3) -> void:
	var idx := _splash_cursor
	_splash_cursor = (_splash_cursor + 1) % SPLASH_COUNT
	_rings[idx].active = true
	_rings[idx].age = 0.0
	_rings[idx].pos = pos


func _age_rings(dt: float) -> void:
	for i in _rings.size():
		var r: Dictionary = _rings[i]
		if not r.active:
			continue
		r.age = float(r.age) + dt
		var t := float(r.age) / SPLASH_LIFE
		if t >= 1.0:
			r.active = false
			_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 0.0))
			continue
		var s := lerpf(0.35, 1.15, t)
		_splash_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, 1.0, s)), r.pos))
		_splash_mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 1.0 - t))


func _any_ring_active() -> bool:
	for r in _rings:
		if r.active:
			return true
	return false


func _push_shelter(mat: ShaderMaterial, shelter: WeatherShelter) -> void:
	if shelter != null and shelter.roof_height_tex != null:
		mat.set_shader_parameter(&"use_shelter", 1.0)
		mat.set_shader_parameter(&"roof_height_tex", shelter.roof_height_tex)
		mat.set_shader_parameter(&"grid_origin_xz", shelter.grid_origin_xz)
		mat.set_shader_parameter(&"grid_span", shelter.grid_span)
	else:
		mat.set_shader_parameter(&"use_shelter", 0.0)


func _set_world_pos(node: Node3D, p: Vector3) -> void:
	if node.is_inside_tree():
		node.global_position = p
	else:
		node.position = p


func _make_vefects(scene: PackedScene, node_name: StringName, alpha_boost: float) -> VefectsFx:
	var fx := VefectsFx.new()
	fx.alpha_boost = alpha_boost
	fx.root = scene.instantiate() as Node3D
	fx.root.name = node_name
	fx.root.top_level = true
	fx.root.visible = false
	fx.particles = _find_particles(fx.root)
	fx.particles.emitting = false
	fx.proc = fx.particles.process_material.duplicate() as ShaderMaterial
	fx.particles.process_material = fx.proc
	fx.proc.set_shader_parameter(&"world_space", false)
	fx.base_a = fx.proc.get_shader_parameter(&"start_color_a")
	fx.base_b = fx.proc.get_shader_parameter(&"start_color_b")
	add_child(fx.root)
	return fx


func _find_particles(node: Node) -> GPUParticles3D:
	if node is GPUParticles3D:
		return node as GPUParticles3D
	for child in node.get_children():
		var found := _find_particles(child)
		if found != null:
			return found
	return null


func _apply_vefects(fx: VefectsFx, show: bool, pos: Vector3, wdir: Vector3, scale: float, density: float,
		speed: float, tint: Color) -> void:
	if fx == null:
		return
	fx.root.visible = show
	if show != fx.showing:
		fx.showing = show
		fx.particles.emitting = show
		if show:
			fx.particles.restart()
	if not show:
		return
	var basis := Basis.looking_at(wdir, Vector3.UP).scaled(Vector3.ONE * scale)
	fx.root.global_transform = Transform3D(basis, pos)
	fx.particles.amount_ratio = clampf(density, 0.02, 1.0)
	fx.particles.speed_scale = clampf(speed, 0.25, 2.5)
	var a := fx.base_a
	var b := fx.base_b
	fx.proc.set_shader_parameter(&"start_color_a",
		Vector4(a.x * tint.r, a.y * tint.g, a.z * tint.b, clampf(a.w * tint.a * fx.alpha_boost, 0.0, 1.0)))
	fx.proc.set_shader_parameter(&"start_color_b",
		Vector4(b.x * tint.r, b.y * tint.g, b.z * tint.b, clampf(b.w * tint.a * fx.alpha_boost, 0.0, 1.0)))


func _clear_vefects(fx: VefectsFx) -> void:
	if fx == null:
		return
	fx.particles.emitting = false
	fx.root.visible = false
	fx.showing = false


static func _wind_anchor(cam: Vector3, scale: float) -> Vector3:
	return Vector3(cam.x, cam.y - 10.0 * scale, cam.z)


func _make_particles(node_name: StringName, amount: int, life: float,
		proc: ParticleProcessMaterial, mat: ShaderMaterial) -> GPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.process_material = proc
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.top_level = true
	p.visible = false
	p.emitting = false
	add_child(p)
	return p


func _make_box_proc(extents: Vector3, dir: Vector3, v_min: float, v_max: float,
		s_min: float, s_max: float, ramp: GradientTexture1D) -> ParticleProcessMaterial:
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = extents
	proc.gravity = Vector3.ZERO
	proc.direction = dir
	proc.spread = 0.0
	proc.initial_velocity_min = v_min
	proc.initial_velocity_max = v_max
	proc.scale_min = s_min
	proc.scale_max = s_max
	proc.color_ramp = ramp
	return proc


func _make_streak_mat(tex: Texture2D, col: Color, width: float, length: float,
		swap_uv: float, swirl: float, opacity_val: float, priority: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = STREAK_SHADER
	mat.render_priority = priority
	mat.set_shader_parameter(&"streak_tex", tex)
	mat.set_shader_parameter(&"streak_color", col)
	mat.set_shader_parameter(&"streak_width", width)
	mat.set_shader_parameter(&"streak_length", length)
	mat.set_shader_parameter(&"swap_uv", swap_uv)
	mat.set_shader_parameter(&"swirl_amp", swirl)
	mat.set_shader_parameter(&"opacity", opacity_val)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	return mat


func _make_mist_mat(noise: Texture2D, detail: Texture2D, scroll_a: Vector2, scroll_b: Vector2,
		base_col: Color, lit_col: Color, rim_col: Color, rim_str: float, opacity_val: float,
		warp_val: float, soft_fade: float, priority: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = MIST_SHADER
	mat.render_priority = priority
	mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	mat.set_shader_parameter(&"envelope_power", 1.40)
	mat.set_shader_parameter(&"noise_tex", noise)
	mat.set_shader_parameter(&"detail_tex", detail)
	mat.set_shader_parameter(&"curl_tex", TEX_CURL)
	mat.set_shader_parameter(&"noise_scale", 1.60)
	mat.set_shader_parameter(&"detail_scale", 1.20)
	mat.set_shader_parameter(&"scroll_speed", scroll_a)
	mat.set_shader_parameter(&"detail_scroll", scroll_b)
	mat.set_shader_parameter(&"warp_strength", maxf(warp_val, 0.10))
	mat.set_shader_parameter(&"base_color", base_col)
	mat.set_shader_parameter(&"lit_color", lit_col)
	mat.set_shader_parameter(&"rim_color", rim_col)
	mat.set_shader_parameter(&"rim_strength", rim_str)
	mat.set_shader_parameter(&"sun_lit_weight", 0.55)
	mat.set_shader_parameter(&"backscatter_strength", 0.20)
	mat.set_shader_parameter(&"opacity", opacity_val)
	mat.set_shader_parameter(&"use_instance_custom", 0.0)
	mat.set_shader_parameter(&"use_shelter", 0.0)
	mat.set_shader_parameter(&"erode_amount", 0.03)
	mat.set_shader_parameter(&"erode_strength", 0.36)
	mat.set_shader_parameter(&"erode_softness", 0.46)
	mat.set_shader_parameter(&"soft_fade_dist", soft_fade)
	mat.set_shader_parameter(&"near_fade_start", 1.6)
	mat.set_shader_parameter(&"near_fade_end", 4.8)
	return mat


static func _daylight_mul(s: AtmosphereState) -> float:
	var sun_up := clampf(s.sun_dir.y * 2.5 + 0.18, 0.0, 1.0)
	var dl := clampf(s.ambient_energy * 0.42 + s.sun_energy * 0.45 * sun_up, 0.12, 1.15)
	return lerpf(0.28, 1.02, clampf(dl, 0.0, 1.0))


static func _make_scale_curve(start_s: float, mid_s: float, end_s: float) -> CurveTexture:
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = maxf(maxf(start_s, mid_s), end_s) + 0.1
	c.add_point(Vector2(0.0, start_s))
	c.add_point(Vector2(0.45, mid_s))
	c.add_point(Vector2(1.0, end_s))
	var tex := CurveTexture.new()
	tex.curve = c
	return tex


static func _make_fade_ramp(fade_in_end: float, fade_out_start: float, peak_alpha: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 1.0, 1.0, 0.0))
	g.add_point(clampf(fade_in_end, 0.02, 0.45), Color(1.0, 1.0, 1.0, peak_alpha))
	g.add_point(clampf(fade_out_start, 0.55, 0.98), Color(1.0, 1.0, 1.0, peak_alpha))
	g.set_color(g.get_point_count() - 1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex
