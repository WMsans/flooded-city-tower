class_name WeatherProfile
extends RefCounted
## Declarative atmosphere/lighting/FX profiles for all 8 weather fronts, calibrated to BotW normal.bwinfo
## (WeatherInfluence_1, EP_24 cold, EP_48 humid, EP_96 heat, EP_168 dense fog) and PEAK readability.

const CALM_FOG_WORLD_START := 20.0
const CALM_FOG_WORLD_END := 380.0
const CALM_FOG_WORLD_ALPHA := 0.78
const CALM_FOG_INNER_ALPHA := 0.03
const CALM_FOG_SCATTER_ALPHA := 0.12
const CALM_YFOG_START := 20.0
const CALM_YFOG_END := 160.0
const CALM_YFOG_FALLOFF := 42.0
const CALM_YFOG_ALPHA := 0.28
const CALM_YFOG_COLOR := Vector3(0.85, 0.92, 1.05)
const CALM_CLOUD_COVER := 0.42
const CALM_CLOUD_SHADOW := 0.35
const CALM_WIND_SPEED := 4.0

const MAX_FOG_ALPHA := 0.98
const MAX_YFOG_HDR := 2.2
const MIN_DIR_ENERGY_SCALE := 0.32
const MAX_AMBIENT_ENERGY_SCALE := 1.9
const MAX_MIE_MUL := 3.0

const FORECAST_CODES: Dictionary = {
	&"rain": 1,
	&"thunder": 2,
	&"cold": 3,
	&"wind": 4,
	&"heat": 5,
	&"fog": 6,
	&"debris": 7,
	&"surge": 8,
}

const PROFILES: Dictionary = {
	&"rain": {
		&"overcast": 0.78,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.90,
		&"cloud_darkness": 0.55,
		&"cloud_shear": 0.15,
		&"cloud_tint": Color(0.36, 0.43, 0.50),
		&"cloud_tint_weight": 0.75,
		&"forecast_tint": Color(0.30, 0.38, 0.48),
		&"dir_energy_scale": 0.58,
		&"ambient_energy_scale": 1.65,
		&"ambient_tint": Color(0.48, 0.58, 0.66),
		&"ambient_tint_weight": 0.55,
		&"hemi_sky": Color(0.62, 0.70, 0.78),
		&"hemi_ground": Color(0.30, 0.34, 0.32),
		&"hemi_weight": 0.65,
		&"mie_mul": 2.0,
		&"rain_wetness": 0.95,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.04,
		&"fog_scatter_alpha": 0.34,
		&"fog_scatter_color": Color(0.50, 0.60, 0.64),
		&"fog_world_start": 16.0,
		&"fog_world_end": 260.0,
		&"fog_world_alpha": 0.88,
		&"fog_world_color": Color(0.42, 0.50, 0.56),
		&"fog_world_density_override": 0.0,
		&"yfog_start": 4.0,
		&"yfog_end": 120.0,
		&"yfog_falloff": 38.0,
		&"yfog_alpha": 0.42,
		&"yfog_color": Vector3(0.46, 0.58, 0.64),
		&"fog_tint": Color(0.44, 0.54, 0.60),
		&"fog_tint_weight": 0.72,
		&"horizon_tint": Color(0.36, 0.45, 0.54),
		&"horizon_tint_weight": 0.78,
		&"cel_shadow_tint": Color(0.76, 0.84, 0.94),
		&"cel_highlight_tint": Color(0.86, 0.92, 0.96),
		&"cel_tint_weight": 0.50,
		&"cel_lum_gain_mul": 1.08,
		&"cel_output_scale_mul": 0.90,
		&"water_wave_mul": 1.35,
		&"cloud_shadow_strength": 0.12,
		&"wind_speed": 11.0,
		&"layers": {&"rain": 1.0},
	},
	&"thunder": {
		&"overcast": 0.95,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.98,
		&"cloud_darkness": 0.85,
		&"cloud_shear": 0.30,
		&"cloud_tint": Color(0.18, 0.21, 0.32),
		&"cloud_tint_weight": 0.88,
		&"forecast_tint": Color(0.16, 0.19, 0.30),
		&"dir_energy_scale": 0.35,
		&"ambient_energy_scale": 1.55,
		&"ambient_tint": Color(0.36, 0.42, 0.56),
		&"ambient_tint_weight": 0.72,
		&"hemi_sky": Color(0.46, 0.52, 0.68),
		&"hemi_ground": Color(0.20, 0.22, 0.26),
		&"hemi_weight": 0.80,
		&"mie_mul": 2.2,
		&"rain_wetness": 1.0,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.05,
		&"fog_scatter_alpha": 0.42,
		&"fog_scatter_color": Color(0.34, 0.40, 0.50),
		&"fog_world_start": 12.0,
		&"fog_world_end": 220.0,
		&"fog_world_alpha": 0.92,
		&"fog_world_color": Color(0.24, 0.28, 0.40),
		&"fog_world_density_override": 0.0,
		&"yfog_start": 2.0,
		&"yfog_end": 110.0,
		&"yfog_falloff": 36.0,
		&"yfog_alpha": 0.46,
		&"yfog_color": Vector3(0.30, 0.36, 0.52),
		&"fog_tint": Color(0.26, 0.31, 0.44),
		&"fog_tint_weight": 0.85,
		&"horizon_tint": Color(0.20, 0.24, 0.38),
		&"horizon_tint_weight": 0.88,
		&"cel_shadow_tint": Color(0.66, 0.74, 0.92),
		&"cel_highlight_tint": Color(0.84, 0.88, 0.98),
		&"cel_tint_weight": 0.65,
		&"cel_lum_gain_mul": 1.15,
		&"cel_output_scale_mul": 0.84,
		&"water_wave_mul": 1.6,
		&"cloud_shadow_strength": 0.08,
		&"wind_speed": 16.0,
		&"layers": {&"rain": 0.85},
	},
	&"cold": {
		&"overcast": 0.65,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.82,
		&"cloud_darkness": 0.20,
		&"cloud_shear": 0.35,
		&"cloud_tint": Color(0.76, 0.84, 0.94),
		&"cloud_tint_weight": 0.72,
		&"forecast_tint": Color(0.72, 0.86, 0.98),
		&"dir_energy_scale": 0.70,
		&"ambient_energy_scale": 1.35,
		&"ambient_tint": Color(0.64, 0.76, 0.96),
		&"ambient_tint_weight": 0.65,
		&"hemi_sky": Color(0.80, 0.88, 1.0),
		&"hemi_ground": Color(0.46, 0.52, 0.66),
		&"hemi_weight": 0.70,
		&"mie_mul": 1.4,
		&"rain_wetness": 0.0,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.05,
		&"fog_scatter_alpha": 0.38,
		&"fog_scatter_color": Color(0.68, 0.78, 0.94),
		&"fog_world_start": 14.0,
		&"fog_world_end": 210.0,
		&"fog_world_alpha": 0.90,
		&"fog_world_color": Color(0.64, 0.74, 0.90),
		&"fog_world_density_override": 0.0,
		&"yfog_start": 0.0,
		&"yfog_end": 130.0,
		&"yfog_falloff": 44.0,
		&"yfog_alpha": 0.56,
		&"yfog_color": Vector3(0.82, 0.95, 1.18),
		&"fog_tint": Color(0.68, 0.78, 0.94),
		&"fog_tint_weight": 0.78,
		&"horizon_tint": Color(0.72, 0.84, 0.96),
		&"horizon_tint_weight": 0.75,
		&"cel_shadow_tint": Color(0.74, 0.82, 1.0),
		&"cel_highlight_tint": Color(0.92, 0.96, 1.0),
		&"cel_tint_weight": 0.62,
		&"cel_lum_gain_mul": 1.02,
		&"cel_output_scale_mul": 0.96,
		&"water_wave_mul": 1.15,
		&"cloud_shadow_strength": 0.25,
		&"wind_speed": 14.0,
		&"layers": {&"snow": 1.0, &"spindrift": 1.0},
	},
	&"wind": {
		&"overcast": 0.45,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.68,
		&"cloud_darkness": 0.25,
		&"cloud_shear": 1.0,
		&"cloud_tint": Color(0.84, 0.76, 0.62),
		&"cloud_tint_weight": 0.60,
		&"forecast_tint": Color(0.86, 0.76, 0.58),
		&"dir_energy_scale": 0.88,
		&"ambient_energy_scale": 1.15,
		&"ambient_tint": Color(0.82, 0.76, 0.64),
		&"ambient_tint_weight": 0.35,
		&"hemi_sky": Color(0.88, 0.84, 0.78),
		&"hemi_ground": Color(0.56, 0.44, 0.30),
		&"hemi_weight": 0.50,
		&"mie_mul": 1.8,
		&"rain_wetness": 0.12,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.03,
		&"fog_scatter_alpha": 0.24,
		&"fog_scatter_color": Color(0.82, 0.76, 0.64),
		&"fog_world_start": 18.0,
		&"fog_world_end": 270.0,
		&"fog_world_alpha": 0.84,
		&"fog_world_color": Color(0.78, 0.72, 0.60),
		&"fog_world_density_override": 0.0,
		&"yfog_start": 8.0,
		&"yfog_end": 110.0,
		&"yfog_falloff": 32.0,
		&"yfog_alpha": 0.34,
		&"yfog_color": Vector3(0.92, 0.84, 0.68),
		&"fog_tint": Color(0.82, 0.74, 0.60),
		&"fog_tint_weight": 0.58,
		&"horizon_tint": Color(0.88, 0.78, 0.60),
		&"horizon_tint_weight": 0.68,
		&"cel_shadow_tint": Color(0.90, 0.86, 0.80),
		&"cel_highlight_tint": Color(1.0, 0.94, 0.84),
		&"cel_tint_weight": 0.35,
		&"cel_lum_gain_mul": 1.0,
		&"cel_output_scale_mul": 1.0,
		&"water_wave_mul": 1.75,
		&"cloud_shadow_strength": 0.48,
		&"wind_speed": 28.0,
		&"layers": {&"wind_motes": 1.0},
	},
	&"heat": {
		&"overcast": 0.0,
		&"cloud_clear": 0.82,
		&"cloud_cover": 0.14,
		&"cloud_darkness": 0.0,
		&"cloud_shear": 0.0,
		&"cloud_tint": Color(1.0, 0.86, 0.60),
		&"cloud_tint_weight": 0.55,
		&"forecast_tint": Color(1.0, 0.70, 0.30),
		&"dir_energy_scale": 1.22,
		&"ambient_energy_scale": 1.12,
		&"ambient_tint": Color(1.0, 0.80, 0.52),
		&"ambient_tint_weight": 0.48,
		&"hemi_sky": Color(1.0, 0.86, 0.68),
		&"hemi_ground": Color(0.72, 0.44, 0.22),
		&"hemi_weight": 0.65,
		&"mie_mul": 2.8,
		&"rain_wetness": 0.0,
		&"heat_shimmer": 1.0,
		&"fog_inner_alpha": 0.03,
		&"fog_scatter_alpha": 0.28,
		&"fog_scatter_color": Color(0.98, 0.78, 0.46),
		&"fog_world_start": 20.0,
		&"fog_world_end": 280.0,
		&"fog_world_alpha": 0.80,
		&"fog_world_color": Color(0.96, 0.72, 0.40),
		&"fog_world_density_override": 0.0,
		&"yfog_start": 10.0,
		&"yfog_end": 135.0,
		&"yfog_falloff": 40.0,
		&"yfog_alpha": 0.38,
		&"yfog_color": Vector3(1.38, 0.94, 0.48),
		&"fog_tint": Color(0.96, 0.72, 0.38),
		&"fog_tint_weight": 0.68,
		&"horizon_tint": Color(1.0, 0.74, 0.36),
		&"horizon_tint_weight": 0.82,
		&"cel_shadow_tint": Color(1.0, 0.86, 0.72),
		&"cel_highlight_tint": Color(1.0, 0.95, 0.80),
		&"cel_tint_weight": 0.50,
		&"cel_lum_gain_mul": 0.96,
		&"cel_output_scale_mul": 1.08,
		&"water_wave_mul": 0.75,
		&"cloud_shadow_strength": 0.14,
		&"wind_speed": 5.5,
		&"layers": {&"heat_dust": 1.0},
	},
	&"fog": {
		&"overcast": 0.72,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.88,
		&"cloud_darkness": 0.18,
		&"cloud_shear": 0.0,
		&"cloud_tint": Color(0.84, 0.86, 0.88),
		&"cloud_tint_weight": 0.78,
		&"forecast_tint": Color(0.86, 0.88, 0.90),
		&"dir_energy_scale": 0.62,
		&"ambient_energy_scale": 1.48,
		&"ambient_tint": Color(0.80, 0.84, 0.88),
		&"ambient_tint_weight": 0.62,
		&"hemi_sky": Color(0.88, 0.90, 0.94),
		&"hemi_ground": Color(0.58, 0.60, 0.62),
		&"hemi_weight": 0.70,
		&"mie_mul": 1.6,
		&"rain_wetness": 0.22,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.10,
		&"fog_scatter_alpha": 0.52,
		&"fog_scatter_color": Color(0.84, 0.87, 0.90),
		&"fog_world_start": 2.0,
		&"fog_world_end": 28.0,
		&"fog_world_alpha": 0.96,
		&"fog_world_color": Color(0.86, 0.88, 0.91),
		&"fog_world_density_override": 1.0,
		&"yfog_start": -10.0,
		&"yfog_end": 150.0,
		&"yfog_falloff": 64.0,
		&"yfog_alpha": 0.72,
		&"yfog_color": Vector3(0.95, 0.98, 1.04),
		&"fog_tint": Color(0.86, 0.88, 0.91),
		&"fog_tint_weight": 0.90,
		&"horizon_tint": Color(0.86, 0.88, 0.90),
		&"horizon_tint_weight": 0.88,
		&"cel_shadow_tint": Color(0.86, 0.89, 0.93),
		&"cel_highlight_tint": Color(0.94, 0.95, 0.97),
		&"cel_tint_weight": 0.48,
		&"cel_lum_gain_mul": 1.0,
		&"cel_output_scale_mul": 0.95,
		&"water_wave_mul": 0.85,
		&"cloud_shadow_strength": 0.10,
		&"wind_speed": 3.5,
		&"layers": {&"fog_wisps": 1.0},
	},
	&"debris": {
		&"overcast": 0.82,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.92,
		&"cloud_darkness": 0.72,
		&"cloud_shear": 0.55,
		&"cloud_tint": Color(0.28, 0.23, 0.20),
		&"cloud_tint_weight": 0.82,
		&"forecast_tint": Color(0.32, 0.24, 0.18),
		&"dir_energy_scale": 0.52,
		&"ambient_energy_scale": 1.38,
		&"ambient_tint": Color(0.48, 0.38, 0.30),
		&"ambient_tint_weight": 0.62,
		&"hemi_sky": Color(0.56, 0.44, 0.34),
		&"hemi_ground": Color(0.28, 0.22, 0.18),
		&"hemi_weight": 0.72,
		&"mie_mul": 1.7,
		&"rain_wetness": 0.10,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.05,
		&"fog_scatter_alpha": 0.36,
		&"fog_scatter_color": Color(0.42, 0.36, 0.30),
		&"fog_world_start": 14.0,
		&"fog_world_end": 210.0,
		&"fog_world_alpha": 0.90,
		&"fog_world_color": Color(0.32, 0.27, 0.23),
		&"fog_world_density_override": 0.0,
		&"yfog_start": 4.0,
		&"yfog_end": 115.0,
		&"yfog_falloff": 36.0,
		&"yfog_alpha": 0.42,
		&"yfog_color": Vector3(0.46, 0.36, 0.26),
		&"fog_tint": Color(0.36, 0.30, 0.25),
		&"fog_tint_weight": 0.80,
		&"horizon_tint": Color(0.42, 0.31, 0.22),
		&"horizon_tint_weight": 0.82,
		&"cel_shadow_tint": Color(0.76, 0.68, 0.62),
		&"cel_highlight_tint": Color(0.95, 0.80, 0.64),
		&"cel_tint_weight": 0.58,
		&"cel_lum_gain_mul": 1.12,
		&"cel_output_scale_mul": 0.88,
		&"water_wave_mul": 1.45,
		&"cloud_shadow_strength": 0.20,
		&"wind_speed": 18.0,
		&"layers": {&"debris_ash": 1.0, &"wind_motes": 0.5},
	},
	&"surge": {
		&"overcast": 0.86,
		&"cloud_clear": 0.0,
		&"cloud_cover": 0.94,
		&"cloud_darkness": 0.68,
		&"cloud_shear": 0.25,
		&"cloud_tint": Color(0.14, 0.28, 0.32),
		&"cloud_tint_weight": 0.84,
		&"forecast_tint": Color(0.12, 0.38, 0.40),
		&"dir_energy_scale": 0.48,
		&"ambient_energy_scale": 1.42,
		&"ambient_tint": Color(0.24, 0.42, 0.46),
		&"ambient_tint_weight": 0.64,
		&"hemi_sky": Color(0.32, 0.48, 0.56),
		&"hemi_ground": Color(0.16, 0.34, 0.32),
		&"hemi_weight": 0.78,
		&"mie_mul": 1.9,
		&"rain_wetness": 0.60,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": 0.05,
		&"fog_scatter_alpha": 0.40,
		&"fog_scatter_color": Color(0.18, 0.38, 0.40),
		&"fog_world_start": 12.0,
		&"fog_world_end": 220.0,
		&"fog_world_alpha": 0.90,
		&"fog_world_color": Color(0.12, 0.28, 0.32),
		&"fog_world_density_override": 0.0,
		&"yfog_start": -4.0,
		&"yfog_end": 48.0,
		&"yfog_falloff": 18.0,
		&"yfog_alpha": 0.68,
		&"yfog_color": Vector3(0.18, 0.62, 0.64),
		&"fog_tint": Color(0.14, 0.32, 0.35),
		&"fog_tint_weight": 0.82,
		&"horizon_tint": Color(0.12, 0.30, 0.34),
		&"horizon_tint_weight": 0.84,
		&"cel_shadow_tint": Color(0.62, 0.82, 0.84),
		&"cel_highlight_tint": Color(0.86, 0.94, 0.92),
		&"cel_tint_weight": 0.60,
		&"cel_lum_gain_mul": 1.10,
		&"cel_output_scale_mul": 0.88,
		&"water_wave_mul": 1.8,
		&"cloud_shadow_strength": 0.12,
		&"wind_speed": 13.0,
		&"layers": {&"surge_steam": 1.0},
	},
}


## Stable integer code (0 = none, 1..8 = the 8 fronts) consumed by sky_backdrop.gdshader.
static func forecast_code(front: StringName) -> int:
	return int(FORECAST_CODES.get(front, 0))


## Returns a shallow copy of the declarative profile dictionary for `front` (empty if unknown).
static func get_profile(front: StringName) -> Dictionary:
	if not PROFILES.has(front):
		return {}
	var p: Dictionary = (PROFILES[front] as Dictionary).duplicate(false)
	p[&"layers"] = (p[&"layers"] as Dictionary).duplicate(false)
	return p


## Returns a neutral calm-day blended profile dictionary.
static func calm_profile() -> Dictionary:
	return {
		&"overcast": 0.0,
		&"cloud_clear": 0.0,
		&"cloud_cover": CALM_CLOUD_COVER,
		&"cloud_darkness": 0.0,
		&"cloud_shear": 0.0,
		&"cloud_tint": Color.WHITE,
		&"cloud_tint_weight": 0.0,
		&"dir_energy_scale": 1.0,
		&"ambient_energy_scale": 1.0,
		&"ambient_tint": Color.WHITE,
		&"ambient_tint_weight": 0.0,
		&"hemi_sky": Color(0.84, 0.84, 0.96, 1.0),
		&"hemi_ground": Color(0.47, 0.35, 0.25, 1.0),
		&"hemi_weight": 0.0,
		&"mie_mul": 1.0,
		&"rain_wetness": 0.0,
		&"heat_shimmer": 0.0,
		&"fog_inner_alpha": CALM_FOG_INNER_ALPHA,
		&"fog_scatter_alpha": CALM_FOG_SCATTER_ALPHA,
		&"fog_scatter_color": Color(0.70, 0.84, 0.94),
		&"fog_scatter_weight": 0.0,
		&"fog_world_start": CALM_FOG_WORLD_START,
		&"fog_world_end": CALM_FOG_WORLD_END,
		&"fog_world_alpha": CALM_FOG_WORLD_ALPHA,
		&"fog_world_color": Color(0.74, 0.82, 0.92),
		&"fog_world_weight": 0.0,
		&"fog_world_density_override": 0.0,
		&"yfog_start": CALM_YFOG_START,
		&"yfog_end": CALM_YFOG_END,
		&"yfog_falloff": CALM_YFOG_FALLOFF,
		&"yfog_alpha": CALM_YFOG_ALPHA,
		&"yfog_color": CALM_YFOG_COLOR,
		&"yfog_weight": 0.0,
		&"fog_tint": Color.WHITE,
		&"fog_tint_weight": 0.0,
		&"horizon_tint": Color.WHITE,
		&"horizon_tint_weight": 0.0,
		&"cel_shadow_tint": Color.WHITE,
		&"cel_highlight_tint": Color.WHITE,
		&"cel_tint_weight": 0.0,
		&"cel_lum_gain_mul": 1.0,
		&"cel_output_scale_mul": 1.0,
		&"water_wave_mul": 1.0,
		&"cloud_shadow_strength": CALM_CLOUD_SHADOW,
		&"wind_speed": CALM_WIND_SPEED,
		&"layers": AtmosphereState.default_layers(),
	}


## Blends 0, 1, or 2 simultaneous weather fronts with bounded max-blends for densities/overcast,
## normalized weighted averages for tints (including HDR YFog), union/max for local FX layers,
## and safe clamps so paired Nights 3-5 never crush shadows or blow out HDR bloom.
static func blend_profiles(
	fronts: Array[StringName],
	approach: float,
	ramp: float,
	squall: float,
	altitude: float
) -> Dictionary:
	var out := calm_profile()
	var ap := clampf(approach, 0.0, 1.0)
	if fronts.is_empty() or ap <= 1e-4:
		return out

	var unique_fronts: Array[Dictionary] = []
	var seen: Dictionary = {}
	for f in fronts:
		if seen.has(f) or not PROFILES.has(f):
			continue
		seen[f] = true
		unique_fronts.append(PROFILES[f])
	if unique_fronts.is_empty():
		return out

	var rp := clampf(ramp, 0.0, 1.0)
	var sq := clampf(squall, 0.0, 1.0)
	var alt := clampf(altitude, 0.0, 1.0)

	# Sky buildup leads during Midday forecast (`approach`), while heavy fog/wetness/particles follow `ramp`.
	var sky_w := ap
	var air_w := clampf(ap * rp, 0.0, 1.0)
	var layer_w := clampf(air_w * lerpf(0.65, 1.0, sq), 0.0, 1.0)
	var wind_alt_mul := lerpf(0.88, 1.12, alt)

	var overcast := 0.0
	var cloud_clear := 0.0
	var cloud_cover := CALM_CLOUD_COVER
	var cloud_darkness := 0.0
	var cloud_shear := 0.0
	var mie_mul := 1.0
	var rain_wetness := 0.0
	var heat_shimmer := 0.0
	var fog_inner_a := CALM_FOG_INNER_ALPHA
	var fog_scatter_a := CALM_FOG_SCATTER_ALPHA
	var fog_world_a := CALM_FOG_WORLD_ALPHA
	var fog_world_override := 0.0
	var yfog_a := CALM_YFOG_ALPHA
	var water_wave_mul := 1.0
	var wind_speed := CALM_WIND_SPEED
	var shadow_sum := 0.0
	var shadow_w_sum := 0.0

	var fog_world_start := CALM_FOG_WORLD_START
	var fog_world_end := CALM_FOG_WORLD_END
	var yfog_start := CALM_YFOG_START
	var yfog_end := -INF
	var yfog_falloff := -INF

	var dir_scale := 1.0
	var amb_scale := 1.0
	var lum_scale := 1.0
	var out_scale := 1.0

	var cloud_sum := Color(0.0, 0.0, 0.0, 0.0)
	var cloud_w_sum := 0.0
	var cloud_w_max := 0.0

	var amb_sum := Color(0.0, 0.0, 0.0, 0.0)
	var amb_w_sum := 0.0
	var amb_w_max := 0.0

	var hemi_sky_sum := Color(0.0, 0.0, 0.0, 0.0)
	var hemi_gnd_sum := Color(0.0, 0.0, 0.0, 0.0)
	var hemi_w_sum := 0.0
	var hemi_w_max := 0.0

	var fog_sum := Color(0.0, 0.0, 0.0, 0.0)
	var fog_w_sum := 0.0
	var fog_w_max := 0.0

	var scatter_sum := Color(0.0, 0.0, 0.0, 0.0)
	var scatter_w_sum := 0.0
	var scatter_w_max := 0.0

	var world_col_sum := Color(0.0, 0.0, 0.0, 0.0)
	var world_w_sum := 0.0
	var world_w_max := 0.0

	var yfog_col_sum := Vector3.ZERO
	var yfog_w_sum := 0.0
	var yfog_w_max := 0.0

	var hor_sum := Color(0.0, 0.0, 0.0, 0.0)
	var hor_w_sum := 0.0
	var hor_w_max := 0.0

	var cel_sh_sum := Color(0.0, 0.0, 0.0, 0.0)
	var cel_hi_sum := Color(0.0, 0.0, 0.0, 0.0)
	var cel_w_sum := 0.0
	var cel_w_max := 0.0

	var layers: Dictionary = out[&"layers"]

	for p in unique_fronts:
		# Bounded max-blends for densities & environmental scalars
		overcast = maxf(overcast, float(p[&"overcast"]) * sky_w)
		cloud_clear = maxf(cloud_clear, float(p[&"cloud_clear"]) * sky_w)
		cloud_cover = maxf(cloud_cover, lerpf(CALM_CLOUD_COVER, float(p[&"cloud_cover"]), sky_w))
		cloud_darkness = maxf(cloud_darkness, float(p[&"cloud_darkness"]) * sky_w)
		cloud_shear = maxf(cloud_shear, float(p[&"cloud_shear"]) * sky_w)

		mie_mul = maxf(mie_mul, lerpf(1.0, float(p[&"mie_mul"]), sky_w))
		rain_wetness = maxf(rain_wetness, float(p[&"rain_wetness"]) * air_w)
		heat_shimmer = maxf(heat_shimmer, float(p[&"heat_shimmer"]) * air_w)
		water_wave_mul = maxf(water_wave_mul, lerpf(1.0, float(p[&"water_wave_mul"]), air_w))
		wind_speed = maxf(wind_speed, lerpf(CALM_WIND_SPEED, float(p[&"wind_speed"]) * wind_alt_mul, air_w))
		shadow_sum += lerpf(CALM_CLOUD_SHADOW, float(p[&"cloud_shadow_strength"]), sky_w)
		shadow_w_sum += 1.0

		fog_inner_a = maxf(fog_inner_a, lerpf(CALM_FOG_INNER_ALPHA, float(p[&"fog_inner_alpha"]), air_w))
		fog_scatter_a = maxf(fog_scatter_a, lerpf(CALM_FOG_SCATTER_ALPHA, float(p[&"fog_scatter_alpha"]), air_w))
		fog_world_a = maxf(fog_world_a, lerpf(CALM_FOG_WORLD_ALPHA, float(p[&"fog_world_alpha"]), air_w))
		fog_world_override = maxf(fog_world_override, float(p[&"fog_world_density_override"]) * air_w)
		yfog_a = maxf(yfog_a, lerpf(CALM_YFOG_ALPHA, float(p[&"yfog_alpha"]), air_w))

		# Sightline and low-altitude fog ranges take the tightest active front so Fog/Cold/Surge retain identity on paired nights
		fog_world_start = minf(fog_world_start, lerpf(CALM_FOG_WORLD_START, float(p[&"fog_world_start"]), air_w))
		fog_world_end = minf(fog_world_end, lerpf(CALM_FOG_WORLD_END, float(p[&"fog_world_end"]), air_w))
		yfog_start = minf(yfog_start, lerpf(CALM_YFOG_START, float(p[&"yfog_start"]), air_w))
		yfog_end = maxf(yfog_end, lerpf(CALM_YFOG_END, float(p[&"yfog_end"]), air_w))
		yfog_falloff = maxf(yfog_falloff, lerpf(CALM_YFOG_FALLOFF, float(p[&"yfog_falloff"]), air_w))

		# Energy and cel scales multiply across fronts, clamped safely below
		dir_scale *= maxf(lerpf(1.0, float(p[&"dir_energy_scale"]), sky_w), 0.1)
		amb_scale *= maxf(lerpf(1.0, float(p[&"ambient_energy_scale"]), sky_w), 0.1)
		lum_scale *= maxf(lerpf(1.0, float(p[&"cel_lum_gain_mul"]), air_w), 0.1)
		out_scale *= maxf(lerpf(1.0, float(p[&"cel_output_scale_mul"]), air_w), 0.1)

		# Normalized weighted averages for tints
		var cw := clampf(float(p[&"cloud_tint_weight"]) * sky_w, 0.0, 0.92)
		if cw > 0.0:
			cloud_sum += (p[&"cloud_tint"] as Color) * cw
			cloud_w_sum += cw
			cloud_w_max = maxf(cloud_w_max, cw)

		var aw := clampf(float(p[&"ambient_tint_weight"]) * air_w, 0.0, 0.85)
		if aw > 0.0:
			amb_sum += (p[&"ambient_tint"] as Color) * aw
			amb_w_sum += aw
			amb_w_max = maxf(amb_w_max, aw)

		var hw := clampf(float(p[&"hemi_weight"]) * air_w, 0.0, 0.90)
		if hw > 0.0:
			hemi_sky_sum += (p[&"hemi_sky"] as Color) * hw
			hemi_gnd_sum += (p[&"hemi_ground"] as Color) * hw
			hemi_w_sum += hw
			hemi_w_max = maxf(hemi_w_max, hw)

		var fw := clampf(float(p[&"fog_tint_weight"]) * air_w, 0.0, 0.92)
		if fw > 0.0:
			fog_sum += (p[&"fog_tint"] as Color) * fw
			fog_w_sum += fw
			fog_w_max = maxf(fog_w_max, fw)

		var sw := clampf(float(p[&"fog_scatter_alpha"]) * air_w, 0.0, 0.95)
		if sw > 0.0:
			scatter_sum += (p[&"fog_scatter_color"] as Color) * sw
			scatter_w_sum += sw
			scatter_w_max = maxf(scatter_w_max, air_w)

		var ww := clampf(float(p[&"fog_world_alpha"]) * air_w, 0.0, 0.98)
		if ww > 0.0:
			world_col_sum += (p[&"fog_world_color"] as Color) * ww
			world_w_sum += ww
			world_w_max = maxf(world_w_max, air_w)

		var yw := clampf(float(p[&"yfog_alpha"]) * air_w, 0.0, 0.98)
		if yw > 0.0:
			yfog_col_sum += (p[&"yfog_color"] as Vector3) * yw
			yfog_w_sum += yw
			yfog_w_max = maxf(yfog_w_max, air_w)

		var hrw := clampf(float(p[&"horizon_tint_weight"]) * sky_w, 0.0, 0.92)
		if hrw > 0.0:
			hor_sum += (p[&"horizon_tint"] as Color) * hrw
			hor_w_sum += hrw
			hor_w_max = maxf(hor_w_max, hrw)

		var clw := clampf(float(p[&"cel_tint_weight"]) * air_w, 0.0, 0.85)
		if clw > 0.0:
			cel_sh_sum += (p[&"cel_shadow_tint"] as Color) * clw
			cel_hi_sum += (p[&"cel_highlight_tint"] as Color) * clw
			cel_w_sum += clw
			cel_w_max = maxf(cel_w_max, clw)

		# Union/max for local weather FX layers
		var p_layers: Dictionary = p[&"layers"]
		for key in p_layers.keys():
			var v := clampf(float(p_layers[key]) * layer_w, 0.0, 1.0)
			layers[key] = maxf(float(layers.get(key, 0.0)), v)

	# Clear sky when heatwave acts alone; smoothly yield as paired storm overcast rises.
	if cloud_clear > 0.0:
		var clear_gate := 1.0 - smoothstep(0.05, 0.35, overcast)
		cloud_cover = maxf(0.10, cloud_cover * (1.0 - cloud_clear * clear_gate * 0.82))

	# Clamp HDR YFog color per channel so paired bright fronts never blow out bloom.
	if yfog_w_sum > 0.0:
		var yc := yfog_col_sum / yfog_w_sum
		out[&"yfog_color"] = Vector3(
			clampf(yc.x, 0.0, MAX_YFOG_HDR),
			clampf(yc.y, 0.0, MAX_YFOG_HDR),
			clampf(yc.z, 0.0, MAX_YFOG_HDR)
		)
	out[&"yfog_weight"] = yfog_w_max

	out[&"overcast"] = clampf(overcast, 0.0, 1.0)
	out[&"cloud_clear"] = clampf(cloud_clear, 0.0, 1.0)
	out[&"cloud_cover"] = clampf(cloud_cover, 0.0, 1.0)
	out[&"cloud_darkness"] = clampf(cloud_darkness, 0.0, 1.0)
	out[&"cloud_shear"] = clampf(cloud_shear, 0.0, 1.0)
	out[&"mie_mul"] = clampf(mie_mul, 0.5, MAX_MIE_MUL)
	out[&"rain_wetness"] = clampf(rain_wetness, 0.0, 1.0)
	out[&"heat_shimmer"] = clampf(heat_shimmer, 0.0, 1.0)
	out[&"water_wave_mul"] = clampf(water_wave_mul, 0.5, 2.2)
	out[&"wind_speed"] = maxf(wind_speed, 0.0)
	out[&"cloud_shadow_strength"] = clampf(shadow_sum / shadow_w_sum if shadow_w_sum > 0.0 else CALM_CLOUD_SHADOW, 0.0, 1.0)

	out[&"fog_inner_alpha"] = clampf(fog_inner_a, 0.0, MAX_FOG_ALPHA)
	out[&"fog_scatter_alpha"] = clampf(fog_scatter_a, 0.0, MAX_FOG_ALPHA)
	out[&"fog_world_alpha"] = clampf(fog_world_a, 0.0, MAX_FOG_ALPHA)
	out[&"fog_world_density_override"] = clampf(fog_world_override, 0.0, 1.0)
	out[&"fog_world_start"] = fog_world_start
	out[&"fog_world_end"] = maxf(fog_world_end, fog_world_start + 1.0)
	out[&"yfog_alpha"] = clampf(yfog_a, 0.0, MAX_FOG_ALPHA)
	out[&"yfog_start"] = yfog_start
	out[&"yfog_end"] = maxf(yfog_end if yfog_end > -INF else CALM_YFOG_END, yfog_start + 1.0)
	out[&"yfog_falloff"] = maxf(yfog_falloff if yfog_falloff > -INF else CALM_YFOG_FALLOFF, 1.0)

	out[&"dir_energy_scale"] = clampf(dir_scale, MIN_DIR_ENERGY_SCALE, 1.35)
	out[&"ambient_energy_scale"] = clampf(amb_scale, 0.6, MAX_AMBIENT_ENERGY_SCALE)
	out[&"cel_lum_gain_mul"] = clampf(lum_scale, 0.85, 1.4)
	out[&"cel_output_scale_mul"] = clampf(out_scale, 0.75, 1.25)

	if cloud_w_sum > 0.0:
		out[&"cloud_tint"] = cloud_sum / cloud_w_sum
	out[&"cloud_tint_weight"] = cloud_w_max

	if amb_w_sum > 0.0:
		out[&"ambient_tint"] = amb_sum / amb_w_sum
	out[&"ambient_tint_weight"] = amb_w_max

	if hemi_w_sum > 0.0:
		out[&"hemi_sky"] = hemi_sky_sum / hemi_w_sum
		out[&"hemi_ground"] = hemi_gnd_sum / hemi_w_sum
	out[&"hemi_weight"] = hemi_w_max

	if fog_w_sum > 0.0:
		out[&"fog_tint"] = fog_sum / fog_w_sum
	out[&"fog_tint_weight"] = fog_w_max

	if scatter_w_sum > 0.0:
		out[&"fog_scatter_color"] = scatter_sum / scatter_w_sum
	out[&"fog_scatter_weight"] = scatter_w_max

	if world_w_sum > 0.0:
		out[&"fog_world_color"] = world_col_sum / world_w_sum
	out[&"fog_world_weight"] = world_w_max

	if hor_w_sum > 0.0:
		out[&"horizon_tint"] = hor_sum / hor_w_sum
	out[&"horizon_tint_weight"] = hor_w_max

	if cel_w_sum > 0.0:
		out[&"cel_shadow_tint"] = cel_sh_sum / cel_w_sum
		out[&"cel_highlight_tint"] = cel_hi_sum / cel_w_sum
	out[&"cel_tint_weight"] = cel_w_max

	return out
