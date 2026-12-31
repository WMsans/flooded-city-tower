class_name AtmosphereState
extends RefCounted
## Single per-frame snapshot of sky, clouds, 3-band fog, HDR YFog, Mie scatter, lighting, wind, and local FX.
## Populated by AtmosphereDirector and pushed to global shader parameters, sky_backdrop.gdshader, and AtmosphereEffect.

# Time of day
var cycle_u := 0.5
var phase := 0
var phase_progress := 0.5

# Sun & moon
var sun_dir := Vector3(0.0, 0.891, 0.454)
var sun_color := Color(1.0, 0.95, 0.84)
var sun_energy := 1.3
var moon_dir := Vector3(0.0, -0.891, -0.454)
var moon_color := Color(0.68, 0.80, 1.0)
var moon_energy := 0.0
var star_visibility := 0.0

# Sky gradient & hemisphere bounce (BotW master_field.baglenv calm defaults)
var sky_top := Color(0.36, 0.50, 0.72)
var sky_horizon := Color(0.78, 0.82, 0.86)
var ground_bottom := Color(0.55, 0.66, 0.78)
var ground_horizon := Color(0.72, 0.82, 0.92)
var ambient_color := Color(0.60, 0.57, 0.55)
var ambient_energy := 1.15
var hemi_sky := Color(0.84, 0.84, 0.96, 1.0)
var hemi_ground := Color(0.47, 0.35, 0.25, 1.0)

# 3-band BotW fog (fog_inner, fog_scatter, fog_world; synced to WeatherProfile.CALM_*)
var fog_inner_color := Color(0.74, 0.84, 0.95, 1.0)
var fog_inner_start := 8.0
var fog_inner_end := 26.0
var fog_inner_alpha := WeatherProfile.CALM_FOG_INNER_ALPHA

var fog_scatter_color := Color(0.66, 0.82, 0.96, 1.0)
var fog_scatter_start := 0.0
var fog_scatter_end := 480.0
var fog_scatter_alpha := WeatherProfile.CALM_FOG_SCATTER_ALPHA

var fog_world_color := Color(0.68, 0.80, 0.93, 1.0)
var fog_world_start := WeatherProfile.CALM_FOG_WORLD_START
var fog_world_end := WeatherProfile.CALM_FOG_WORLD_END
var fog_world_alpha := WeatherProfile.CALM_FOG_WORLD_ALPHA
var fog_world_density_override := 0.0

# HDR vertical height fog anchored to flood_level (RGB in linear space, may exceed 1.0 for bloom)
var yfog_color := WeatherProfile.CALM_YFOG_COLOR
var yfog_alpha := WeatherProfile.CALM_YFOG_ALPHA
var yfog_start := WeatherProfile.CALM_YFOG_START
var yfog_end := WeatherProfile.CALM_YFOG_END
var yfog_falloff := WeatherProfile.CALM_YFOG_FALLOFF

# Mie forward sun scattering (RGB in linear HDR space)
var sun_scatter_color := Vector3(1.25, 1.05, 0.78)
var mie_strength := 0.18
var mie_g := 0.8

# 4-stop art-directed 2-layer clouds (cloud0: cumulus canopy, cloud1: high wispy veil)
var cloud_cover := WeatherProfile.CALM_CLOUD_COVER
var cloud_darkness := 0.0
var cloud_shear := 0.0
var cloud_time := 0.0

var cloud0_base := Color(0.90, 0.92, 0.96)
var cloud0_hi := Color(1.0, 0.98, 0.93)
var cloud0_shadow := Color(0.58, 0.65, 0.78)
var cloud0_rim := Color(1.0, 0.93, 0.78)
var cloud0_density := 0.85

var cloud1_base := Color(0.92, 0.94, 0.98)
var cloud1_hi := Color(1.0, 0.98, 0.94)
var cloud1_shadow := Color(0.70, 0.76, 0.88)
var cloud1_rim := Color(1.0, 0.95, 0.84)
var cloud1_density := 0.45

# Upwind horizon forecast slots (supports 2 simultaneous fronts on Nights 3-5)
var slot0_kind := 0
var slot0_dir := Vector3(0.0, 0.0, -1.0)
var slot0_weight := 0.0
var slot0_tint := Color.WHITE

var slot1_kind := 0
var slot1_dir := Vector3(0.0, 0.0, -1.0)
var slot1_weight := 0.0
var slot1_tint := Color.WHITE

# Cel shading calibration
var cel_shadow_tint := Color.WHITE
var cel_highlight_tint := Color.WHITE
var cel_lum_gain := 1.0
var cel_output_scale := 1.0

# Flood water tint & surface animation
var water_color := Color(0.06, 0.28, 0.36)
var water_waves := 1.0
var water_caustics := 1.0
var sea_height := 0.28
var sea_choppy := 2.2
var sea_speed := 0.52
var sea_freq := 0.135
var sea_water_color := Color(0.32, 0.62, 0.48)
var sea_foam := 0.05

# Wind, wetness, cloud shadows, shimmer, storm flashes
var wind_dir := Vector3(1.0, 0.0, 0.0)
var wind_speed := WeatherProfile.CALM_WIND_SPEED
var rain_wetness := 0.0
var cloud_shadow_strength := WeatherProfile.CALM_CLOUD_SHADOW
var heat_shimmer := 0.0
var overcast := 0.0
var sky_flash := 0.0
var sky_flash_color := Color(0.82, 0.90, 1.0)

# Envelopes & scene context
var approach := 0.0
var ramp := 0.0
var squall_intensity := 0.0
var altitude_factor := 0.0
var flood_level := 0.0
var cam_pos := Vector3.ZERO
var cam_forward := Vector3(0.0, 0.0, -1.0)
var underwater := false
var shelter: WeatherShelter = null

# Local weather particle layer weights [0..1]
var layers: Dictionary = default_layers()


## Returns a fresh dictionary of all local weather FX layer weights initialized to 0.
static func default_layers() -> Dictionary:
	return {
		&"rain": 0.0,
		&"snow": 0.0,
		&"spindrift": 0.0,
		&"wind_motes": 0.0,
		&"fog_wisps": 0.0,
		&"surge_steam": 0.0,
		&"heat_dust": 0.0,
		&"debris_ash": 0.0,
	}


## Pushes all 15 `atmo_*` global shader parameters registered in project.godot.
## RenderingServer.global_shader_parameter_set() does NOT convert sRGB->linear automatically,
## so color fog globals are explicitly linearized here to match AtmosphereEffect and sky_backdrop.gdshader.
func push_shader_globals() -> void:
	var sdir := sun_dir.normalized() if sun_dir.length_squared() > 1e-6 else Vector3.UP
	var wdir := Vector2(wind_dir.x, wind_dir.z)
	if wdir.length_squared() > 1e-6:
		wdir = wdir.normalized()
	else:
		wdir = Vector2(1.0, 0.0)

	RenderingServer.global_shader_parameter_set(&"atmo_fog_inner_color", fog_inner_color.srgb_to_linear())
	RenderingServer.global_shader_parameter_set(
		&"atmo_fog_inner_params",
		Vector4(fog_inner_start, maxf(fog_inner_end, fog_inner_start + 0.01), clampf(fog_inner_alpha, 0.0, 0.98), 0.0)
	)
	RenderingServer.global_shader_parameter_set(&"atmo_fog_scatter_color", fog_scatter_color.srgb_to_linear())
	RenderingServer.global_shader_parameter_set(
		&"atmo_fog_scatter_params",
		Vector4(fog_scatter_start, maxf(fog_scatter_end, fog_scatter_start + 0.01), clampf(fog_scatter_alpha, 0.0, 0.98), 0.0)
	)
	RenderingServer.global_shader_parameter_set(&"atmo_fog_world_color", fog_world_color.srgb_to_linear())
	RenderingServer.global_shader_parameter_set(
		&"atmo_fog_world_params",
		Vector4(fog_world_start, maxf(fog_world_end, fog_world_start + 1.0), clampf(fog_world_alpha, 0.0, 0.98), clampf(fog_world_density_override, 0.0, 1.0))
	)
	RenderingServer.global_shader_parameter_set(
		&"atmo_yfog_color",
		Vector4(maxf(yfog_color.x, 0.0), maxf(yfog_color.y, 0.0), maxf(yfog_color.z, 0.0), clampf(yfog_alpha, 0.0, 0.98))
	)
	RenderingServer.global_shader_parameter_set(
		&"atmo_yfog_params",
		Vector4(flood_level, yfog_start, maxf(yfog_end, yfog_start + 1.0), maxf(yfog_falloff, 1.0))
	)
	RenderingServer.global_shader_parameter_set(&"atmo_sun_dir", sdir)
	RenderingServer.global_shader_parameter_set(
		&"atmo_sun_scatter_color",
		Vector4(maxf(sun_scatter_color.x, 0.0), maxf(sun_scatter_color.y, 0.0), maxf(sun_scatter_color.z, 0.0), maxf(mie_strength, 0.0))
	)
	RenderingServer.global_shader_parameter_set(&"atmo_mie_g", clampf(mie_g, 0.0, 0.96))
	RenderingServer.global_shader_parameter_set(&"atmo_rain_wetness", clampf(rain_wetness, 0.0, 1.0))
	RenderingServer.global_shader_parameter_set(&"atmo_hemi_sky", hemi_sky)
	RenderingServer.global_shader_parameter_set(&"atmo_hemi_ground", hemi_ground)
	RenderingServer.global_shader_parameter_set(
		&"atmo_cloud_shadow_params",
		Vector4(wdir.x, wdir.y, cloud_time, clampf(cloud_shadow_strength, 0.0, 1.0))
	)
