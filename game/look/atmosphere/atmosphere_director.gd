class_name AtmosphereDirector
extends Node3D
## Single source of truth for the city's day-night sky, clouds, 3-band BotW air, HDR YFog, Mie scatter,
## lighting, flood water reflections/swell, local weather FX, and distant POI atmospheric signatures.

@export var city: CityWorld
@export var clock: RunClock

@export var weather: Weather:
	set(v):
		if weather == v:
			return
		_disconnect_weather()
		weather = v
		_connect_weather()

## Orbital plane tilt off vertical (degrees). Keeps midday shadows angled and avoids zenith gimbal flips.
const ORBIT_TILT := deg_to_rad(27.0)
## Horizon fade band on sky direction Y: energy reaches 0 strictly above the horizon for pop-free shadow handoffs.
const HORIZON_OFF := 0.015
const HORIZON_FULL := 0.14
## Angular half-separation between paired Midday upwind forecast fronts on Nights 3-5.
const PAIRED_FRONT_ANGLE := deg_to_rad(22.0)

const CLOUD_NOISE_A: Texture2D = preload("res://game/look/atmosphere/textures/cloud_noise_a.png")
const CLOUD_NOISE_B: Texture2D = preload("res://game/look/atmosphere/textures/cloud_noise_b.png")

## 9 Day/Night base keyframes along normalized cycle u in [0.0, 3.0]:
##   DAY: 0.0..1.0 | DUSK: 1.0..2.0 (horizon crossing at 1.5) | NIGHT: 2.0..3.0 (pre-dawn crossing at 2.917) | DAWN: 3.0
## Calibrated from BotW normal.bwinfo (EP_0..7) + master_field.baglenv:
##   - Preserves ORBIT_TILT = 27°, shadow handoff, base water colors/waves/caustics, and CelEffect curves.
##   - HDR YFog RGB exceeds 1.0 in Morning/Late Afternoon/Dawn so gentle AgX bloom gives BotW's luminous horizon air.
##   - Dynamic Mie strength scales ~0.15x at night -> 1.0x at noon -> ~6.5x at dawn/dusk with g = 0.8.
const KEYS: Array[Dictionary] = [
	{ # Morning (DAY 0.0 — BotW EP_0 Morning warm air)
		u = 0.0, fog_lum = 0.90,
		sun_e = 1.15, sun_c = Color(1.0, 0.90, 0.74),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.22, 0.44, 0.76), sky_hor = Color(0.95, 0.78, 0.62),
		gnd_bot = Color(0.42, 0.54, 0.68), gnd_hor = Color(0.84, 0.74, 0.64),
		amb_c = Color(0.58, 0.56, 0.58), amb_e = 1.0,
		hemi_sky = Color(0.86, 0.86, 0.96), hemi_gnd = Color(0.52, 0.40, 0.28),
		fog_inner_c = Color(0.88, 0.82, 0.76), fog_inner_a = 0.01,
		fog_scatter_c = Color(0.76, 0.82, 0.92), fog_scatter_a = 0.04,
		fog_world_c = Color(0.84, 0.76, 0.70), fog_world_s = 65.0, fog_world_e = 650.0, fog_world_a = 0.70,
		yfog_c = Vector3(1.12, 0.84, 0.58), yfog_s = 4.0, yfog_e = 105.0, yfog_fall = 28.0, yfog_a = 0.18,
		sun_scatter_c = Vector3(1.35, 1.00, 0.62), mie = 0.68,
		cloud_base = Color(0.94, 0.89, 0.84), cloud_hi = Color(1.0, 0.96, 0.88),
		cloud_sh = Color(0.50, 0.56, 0.72), cloud_rim = Color(1.0, 0.88, 0.66),
		water_c = Color(0.045, 0.24, 0.34), caustics = 0.9, waves = 1.0,
		sea_h = 0.28, sea_chop = 2.2, sea_spd = 0.52,
		sea_crest = Color(0.32, 0.62, 0.48), sea_foam = 0.05,
		cel_gain = 1.05, cel_scale = 0.98,
		cel_sh = Color(0.96, 0.95, 1.0), cel_hi = Color(1.0, 0.97, 0.92),
	},
	{ # Noon (DAY 0.5 — BotW EP_1 Midday crisp cerulean & turquoise air)
		u = 0.5, fog_lum = 1.0,
		sun_e = 1.3, sun_c = Color(1.0, 0.95, 0.84),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.20, 0.44, 0.78), sky_hor = Color(0.72, 0.82, 0.92),
		gnd_bot = Color(0.45, 0.60, 0.76), gnd_hor = Color(0.66, 0.78, 0.90),
		amb_c = Color(0.60, 0.57, 0.55), amb_e = 1.15,
		hemi_sky = Color(0.84, 0.86, 0.98), hemi_gnd = Color(0.47, 0.35, 0.25),
		fog_inner_c = Color(0.74, 0.84, 0.95), fog_inner_a = 0.01,
		fog_scatter_c = Color(0.66, 0.82, 0.96), fog_scatter_a = 0.04,
		fog_world_c = Color(0.68, 0.80, 0.93), fog_world_s = 70.0, fog_world_e = 720.0, fog_world_a = 0.66,
		yfog_c = Vector3(0.68, 0.82, 0.98), yfog_s = 4.0, yfog_e = 105.0, yfog_fall = 28.0, yfog_a = 0.14,
		sun_scatter_c = Vector3(1.25, 1.05, 0.78), mie = 0.18,
		cloud_base = Color(0.90, 0.93, 0.97), cloud_hi = Color(1.0, 0.99, 0.95),
		cloud_sh = Color(0.54, 0.63, 0.79), cloud_rim = Color(1.0, 0.95, 0.82),
		water_c = Color(0.045, 0.26, 0.36), caustics = 1.0, waves = 1.0,
		sea_h = 0.26, sea_chop = 2.1, sea_spd = 0.50,
		sea_crest = Color(0.34, 0.68, 0.52), sea_foam = 0.04,
		cel_gain = 1.0, cel_scale = 1.0,
		cel_sh = Color.WHITE, cel_hi = Color.WHITE,
	},
	{ # Late Afternoon (DAY 0.9 — BotW EP_2 Golden glow)
		u = 0.9, fog_lum = 0.92,
		sun_e = 1.1, sun_c = Color(1.0, 0.82, 0.58),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.24, 0.36, 0.66), sky_hor = Color(0.94, 0.68, 0.44),
		gnd_bot = Color(0.42, 0.48, 0.58), gnd_hor = Color(0.82, 0.64, 0.48),
		amb_c = Color(0.56, 0.48, 0.48), amb_e = 0.95,
		hemi_sky = Color(0.88, 0.78, 0.72), hemi_gnd = Color(0.54, 0.36, 0.22),
		fog_inner_c = Color(0.88, 0.76, 0.64), fog_inner_a = 0.01,
		fog_scatter_c = Color(0.82, 0.72, 0.66), fog_scatter_a = 0.04,
		fog_world_c = Color(0.82, 0.66, 0.54), fog_world_s = 60.0, fog_world_e = 620.0, fog_world_a = 0.70,
		yfog_c = Vector3(1.16, 0.78, 0.48), yfog_s = 4.0, yfog_e = 100.0, yfog_fall = 28.0, yfog_a = 0.18,
		sun_scatter_c = Vector3(1.45, 0.92, 0.50), mie = 0.78,
		cloud_base = Color(0.94, 0.83, 0.72), cloud_hi = Color(1.0, 0.92, 0.76),
		cloud_sh = Color(0.48, 0.47, 0.64), cloud_rim = Color(1.0, 0.78, 0.52),
		water_c = Color(0.04, 0.21, 0.30), caustics = 0.8, waves = 1.25,
		sea_h = 0.38, sea_chop = 2.6, sea_spd = 0.65,
		sea_crest = Color(0.36, 0.58, 0.44), sea_foam = 0.08,
		cel_gain = 1.15, cel_scale = 0.94,
		cel_sh = Color(0.92, 0.88, 0.98), cel_hi = Color(1.0, 0.93, 0.84),
	},
	{ # Dusk (DUSK 0.25 — BotW EP_3 Sunset peak Mie)
		u = 1.25, fog_lum = 0.74,
		sun_e = 0.85, sun_c = Color(1.0, 0.56, 0.28),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.22, 0.18, 0.36), sky_hor = Color(0.96, 0.46, 0.24),
		gnd_bot = Color(0.22, 0.16, 0.24), gnd_hor = Color(0.62, 0.34, 0.24),
		amb_c = Color(0.44, 0.34, 0.46), amb_e = 0.70,
		hemi_sky = Color(0.76, 0.50, 0.48), hemi_gnd = Color(0.38, 0.22, 0.18),
		fog_inner_c = Color(0.70, 0.46, 0.38), fog_inner_a = 0.015,
		fog_scatter_c = Color(0.64, 0.40, 0.40), fog_scatter_a = 0.06,
		fog_world_c = Color(0.58, 0.36, 0.32), fog_world_s = 55.0, fog_world_e = 560.0, fog_world_a = 0.72,
		yfog_c = Vector3(1.06, 0.52, 0.30), yfog_s = 4.0, yfog_e = 95.0, yfog_fall = 28.0, yfog_a = 0.20,
		sun_scatter_c = Vector3(1.55, 0.68, 0.30), mie = 1.12,
		cloud_base = Color(0.80, 0.52, 0.44), cloud_hi = Color(1.0, 0.72, 0.48),
		cloud_sh = Color(0.30, 0.22, 0.38), cloud_rim = Color(1.0, 0.60, 0.32),
		water_c = Color(0.035, 0.15, 0.23), caustics = 0.55, waves = 1.75,
		sea_h = 0.58, sea_chop = 3.3, sea_spd = 0.88,
		sea_crest = Color(0.30, 0.42, 0.40), sea_foam = 0.16,
		cel_gain = 1.45, cel_scale = 0.78,
		cel_sh = Color(0.80, 0.74, 0.96), cel_hi = Color(1.0, 0.86, 0.72),
	},
	{ # Twilight handoff (DUSK 0.5 — BotW EP_4 Dusk-to-Night)
		u = 1.5, fog_lum = 0.44,
		sun_e = 0.40, sun_c = Color(1.0, 0.42, 0.22),
		moon_e = 0.40, moon_c = Color(0.66, 0.78, 1.0),
		sky_top = Color(0.09, 0.10, 0.23), sky_hor = Color(0.46, 0.26, 0.31),
		gnd_bot = Color(0.08, 0.09, 0.16), gnd_hor = Color(0.28, 0.20, 0.26),
		amb_c = Color(0.26, 0.24, 0.38), amb_e = 0.48,
		hemi_sky = Color(0.36, 0.32, 0.48), hemi_gnd = Color(0.16, 0.13, 0.20),
		fog_inner_c = Color(0.26, 0.21, 0.30), fog_inner_a = 0.015,
		fog_scatter_c = Color(0.22, 0.19, 0.30), fog_scatter_a = 0.06,
		fog_world_c = Color(0.20, 0.16, 0.26), fog_world_s = 50.0, fog_world_e = 520.0, fog_world_a = 0.74,
		yfog_c = Vector3(0.28, 0.19, 0.30), yfog_s = 4.0, yfog_e = 95.0, yfog_fall = 28.0, yfog_a = 0.18,
		sun_scatter_c = Vector3(0.95, 0.48, 0.36), mie = 0.44,
		cloud_base = Color(0.30, 0.26, 0.38), cloud_hi = Color(0.64, 0.42, 0.44),
		cloud_sh = Color(0.13, 0.13, 0.24), cloud_rim = Color(0.84, 0.48, 0.36),
		water_c = Color(0.025, 0.09, 0.15), caustics = 0.30, waves = 2.1,
		sea_h = 0.76, sea_chop = 3.9, sea_spd = 1.08,
		sea_crest = Color(0.18, 0.28, 0.38), sea_foam = 0.25,
		cel_gain = 2.2, cel_scale = 0.52,
		cel_sh = Color(0.68, 0.72, 0.95), cel_hi = Color(0.95, 0.82, 0.88),
	},
	{ # Early Moonlit Night (NIGHT 0.0 — BotW EP_5)
		u = 2.0, fog_lum = 0.24,
		sun_e = 0.0, sun_c = Color(1.0, 0.50, 0.28),
		moon_e = 0.55, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.03, 0.05, 0.12), sky_hor = Color(0.10, 0.14, 0.24),
		gnd_bot = Color(0.02, 0.04, 0.08), gnd_hor = Color(0.07, 0.10, 0.18),
		amb_c = Color(0.18, 0.24, 0.38), amb_e = 0.36,
		hemi_sky = Color(0.20, 0.26, 0.42), hemi_gnd = Color(0.08, 0.10, 0.16),
		fog_inner_c = Color(0.09, 0.13, 0.22), fog_inner_a = 0.012,
		fog_scatter_c = Color(0.08, 0.12, 0.22), fog_scatter_a = 0.05,
		fog_world_c = Color(0.07, 0.11, 0.20), fog_world_s = 50.0, fog_world_e = 520.0, fog_world_a = 0.76,
		yfog_c = Vector3(0.05, 0.09, 0.18), yfog_s = 4.0, yfog_e = 90.0, yfog_fall = 28.0, yfog_a = 0.16,
		sun_scatter_c = Vector3(0.26, 0.34, 0.54), mie = 0.027,
		cloud_base = Color(0.14, 0.19, 0.30), cloud_hi = Color(0.26, 0.34, 0.48),
		cloud_sh = Color(0.06, 0.09, 0.16), cloud_rim = Color(0.46, 0.58, 0.82),
		water_c = Color(0.015, 0.06, 0.11), caustics = 0.25, waves = 2.5,
		sea_h = 0.95, sea_chop = 4.5, sea_spd = 1.30,
		sea_crest = Color(0.12, 0.22, 0.36), sea_foam = 0.38,
		cel_gain = 2.8, cel_scale = 0.36,
		cel_sh = Color(0.62, 0.72, 0.98), cel_hi = Color(0.86, 0.92, 1.0),
	},
	{ # Midnight peak (NIGHT 0.45 — BotW EP_6)
		u = 2.45, fog_lum = 0.22,
		sun_e = 0.0, sun_c = Color(1.0, 0.50, 0.28),
		moon_e = 0.65, moon_c = Color(0.72, 0.84, 1.0),
		sky_top = Color(0.025, 0.045, 0.11), sky_hor = Color(0.09, 0.14, 0.25),
		gnd_bot = Color(0.02, 0.035, 0.08), gnd_hor = Color(0.07, 0.10, 0.18),
		amb_c = Color(0.18, 0.25, 0.40), amb_e = 0.38,
		hemi_sky = Color(0.20, 0.27, 0.44), hemi_gnd = Color(0.08, 0.10, 0.17),
		fog_inner_c = Color(0.08, 0.13, 0.23), fog_inner_a = 0.012,
		fog_scatter_c = Color(0.08, 0.13, 0.23), fog_scatter_a = 0.05,
		fog_world_c = Color(0.07, 0.11, 0.20), fog_world_s = 50.0, fog_world_e = 520.0, fog_world_a = 0.76,
		yfog_c = Vector3(0.05, 0.09, 0.19), yfog_s = 4.0, yfog_e = 90.0, yfog_fall = 28.0, yfog_a = 0.16,
		sun_scatter_c = Vector3(0.28, 0.36, 0.58), mie = 0.027,
		cloud_base = Color(0.13, 0.18, 0.30), cloud_hi = Color(0.26, 0.35, 0.50),
		cloud_sh = Color(0.055, 0.08, 0.16), cloud_rim = Color(0.50, 0.62, 0.86),
		water_c = Color(0.015, 0.06, 0.11), caustics = 0.28, waves = 2.6,
		sea_h = 1.05, sea_chop = 4.8, sea_spd = 1.42,
		sea_crest = Color(0.11, 0.20, 0.36), sea_foam = 0.44,
		cel_gain = 2.6, cel_scale = 0.38,
		cel_sh = Color(0.60, 0.72, 1.0), cel_hi = Color(0.88, 0.94, 1.0),
	},
	{ # Pre-Dawn crossing (NIGHT 0.917 — BotW EP_7 Pre-Dawn)
		u = 2.917, fog_lum = 0.52,
		sun_e = 0.45, sun_c = Color(1.0, 0.62, 0.38),
		moon_e = 0.40, moon_c = Color(0.66, 0.78, 1.0),
		sky_top = Color(0.10, 0.14, 0.28), sky_hor = Color(0.56, 0.36, 0.40),
		gnd_bot = Color(0.10, 0.12, 0.18), gnd_hor = Color(0.36, 0.26, 0.30),
		amb_c = Color(0.30, 0.28, 0.40), amb_e = 0.52,
		hemi_sky = Color(0.42, 0.38, 0.54), hemi_gnd = Color(0.20, 0.16, 0.22),
		fog_inner_c = Color(0.36, 0.28, 0.36), fog_inner_a = 0.015,
		fog_scatter_c = Color(0.32, 0.26, 0.36), fog_scatter_a = 0.06,
		fog_world_c = Color(0.30, 0.24, 0.32), fog_world_s = 55.0, fog_world_e = 560.0, fog_world_a = 0.72,
		yfog_c = Vector3(0.48, 0.32, 0.36), yfog_s = 4.0, yfog_e = 95.0, yfog_fall = 28.0, yfog_a = 0.18,
		sun_scatter_c = Vector3(1.12, 0.62, 0.44), mie = 0.56,
		cloud_base = Color(0.40, 0.34, 0.44), cloud_hi = Color(0.84, 0.58, 0.50),
		cloud_sh = Color(0.17, 0.17, 0.28), cloud_rim = Color(0.96, 0.66, 0.48),
		water_c = Color(0.03, 0.12, 0.20), caustics = 0.35, waves = 1.9,
		sea_h = 0.65, sea_chop = 3.5, sea_spd = 0.92,
		sea_crest = Color(0.24, 0.38, 0.42), sea_foam = 0.18,
		cel_gain = 2.0, cel_scale = 0.56,
		cel_sh = Color(0.76, 0.76, 0.95), cel_hi = Color(1.0, 0.88, 0.82),
	},
	{ # Dawn (NIGHT 1.0 == DAWN — BotW EP_0 Sunrise HDR YFog)
		u = 3.0, fog_lum = 0.88,
		sun_e = 1.05, sun_c = Color(1.0, 0.84, 0.66),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.22, 0.42, 0.74), sky_hor = Color(0.98, 0.72, 0.50),
		gnd_bot = Color(0.42, 0.50, 0.64), gnd_hor = Color(0.86, 0.68, 0.54),
		amb_c = Color(0.56, 0.52, 0.56), amb_e = 0.95,
		hemi_sky = Color(0.84, 0.78, 0.88), hemi_gnd = Color(0.48, 0.34, 0.24),
		fog_inner_c = Color(0.88, 0.76, 0.70), fog_inner_a = 0.01,
		fog_scatter_c = Color(0.80, 0.74, 0.78), fog_scatter_a = 0.05,
		fog_world_c = Color(0.84, 0.70, 0.62), fog_world_s = 60.0, fog_world_e = 620.0, fog_world_a = 0.72,
		yfog_c = Vector3(1.18, 0.80, 0.52), yfog_s = 4.0, yfog_e = 105.0, yfog_fall = 28.0, yfog_a = 0.22,
		sun_scatter_c = Vector3(1.48, 0.84, 0.48), mie = 1.12,
		cloud_base = Color(0.92, 0.84, 0.78), cloud_hi = Color(1.0, 0.93, 0.78),
		cloud_sh = Color(0.48, 0.50, 0.68), cloud_rim = Color(1.0, 0.80, 0.54),
		water_c = Color(0.04, 0.22, 0.32), caustics = 0.85, waves = 1.2,
		sea_h = 0.36, sea_chop = 2.5, sea_spd = 0.62,
		sea_crest = Color(0.32, 0.56, 0.46), sea_foam = 0.08,
		cel_gain = 1.10, cel_scale = 0.94,
		cel_sh = Color(0.94, 0.90, 0.98), cel_hi = Color(1.0, 0.94, 0.86),
	},
]

var state := AtmosphereState.new()
var shelter: WeatherShelter
var local_fx: LocalWeatherFx
var poi_atmosphere: PoiAtmosphere

var _cel: CelEffect
var _atmo_fx: AtmosphereEffect
var _sky_bound_mat: ShaderMaterial
var _headless := false
var _flat_room := false
const SEA_FREQ := 0.135 ## fixed spatial frequency so day/night/weather transitions never scrub or reverse wave phase
const SQUALL_WAVE_SLEW := 0.35 ## per-second ramp for squall wave surge (~2.8 s full transition)

var _cloud_time := 0.0
var _squall_blend := 0.0
var _sky_flash := 0.0
var _sky_flash_color := Color(0.86, 0.92, 1.0)
var _fog_lum := 1.0
var _weather_connected: Weather


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_flat_room = city != null and city.flat_room
	shelter = WeatherShelter.new()
	_cel = _find_cel()
	_atmo_fx = city.find_atmosphere_effect() if city != null else null

	if not _headless and not _flat_room:
		local_fx = LocalWeatherFx.new()
		local_fx.name = &"LocalWeatherFx"
		local_fx.city = city
		add_child(local_fx)

		poi_atmosphere = PoiAtmosphere.new()
		poi_atmosphere.name = &"PoiAtmosphere"
		add_child(poi_atmosphere)

		if city != null and city.landmarks != null:
			if not city.landmarks.laid.is_connected(_on_landmarks_laid):
				city.landmarks.laid.connect(_on_landmarks_laid)
			if not city.landmarks.plan.is_empty():
				poi_atmosphere.lay(city)

	_connect_weather()
	if clock != null and city != null and not _flat_room:
		_update_frame(0.0, clock.phase, clock.phase_progress())
	elif city != null and _flat_room and not _headless:
		_apply_flat_room_defaults()


func _exit_tree() -> void:
	_disconnect_weather()
	if city != null and city.landmarks != null and city.landmarks.laid.is_connected(_on_landmarks_laid):
		city.landmarks.laid.disconnect(_on_landmarks_laid)


func _process(dt: float) -> void:
	if city == null or clock == null:
		return
	if _flat_room:
		return
	_update_frame(dt, clock.phase, clock.phase_progress())


## Unit vector pointing from the world toward a celestial body at orbital angle `orbit_angle` (radians).
## 0 = east (+X horizon), PI/2 = peak south (tilted ORBIT_TILT off zenith), PI = west (-X horizon).
static func body_direction(orbit_angle: float) -> Vector3:
	var s := sin(orbit_angle)
	return Vector3(cos(orbit_angle), s * cos(ORBIT_TILT), s * sin(ORBIT_TILT)).normalized()


## Deterministic cycle inspection/debugging entry point for a given (phase, progress).
func apply_cycle(phase: int, progress: float) -> void:
	if city == null:
		return
	_update_frame(0.0, phase, clampf(progress, 0.0, 1.0))


## Triggers a decaying storm sky/water/ambient lightning flash.
func pulse_flash(strength: float, color := Color(0.86, 0.92, 1.0)) -> void:
	_sky_flash = maxf(_sky_flash, maxf(strength, 0.0))
	_sky_flash_color = color


## Resets transient flashes, cloud drift clock, local weather emitters, and POI atmosphere pools.
func clear() -> void:
	_sky_flash = 0.0
	_sky_flash_color = Color(0.86, 0.92, 1.0)
	_cloud_time = 0.0
	_squall_blend = 0.0
	if local_fx != null:
		local_fx.clear()
	if poi_atmosphere != null:
		poi_atmosphere.clear()


func _update_frame(dt: float, phase: int, progress: float) -> void:
	var p := clampf(progress, 0.0, 1.0)
	var u := _cycle_u(phase, p)
	var sun_angle := _sun_angle(phase, p)
	var sun_dir := body_direction(sun_angle)
	var moon_dir := body_direction(sun_angle - PI)
	var k := _sample_keys(u)

	_sky_flash = maxf(_sky_flash - dt * 3.8, 0.0)
	var flash := _sky_flash
	var flash_color := _sky_flash_color

	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else Vector3.ZERO
	var cam_fwd := -cam.global_basis.z if cam != null else Vector3.FORWARD
	var flood_y := city.flood.level if city.flood != null else 0.0
	var is_underwater := city.underwater != null and city.underwater.is_underwater()

	var fronts: Array[StringName] = []
	var wind_heading := Vector3.FORWARD
	var forecast_vis := false
	var approach := 0.0
	var ramp := 0.0
	var squall_f := 0.0
	var altitude_f := 0.0

	if weather != null:
		fronts = weather.tonight
		if Vector2(weather.heading.x, weather.heading.z).length_squared() > 1e-6:
			wind_heading = Vector3(weather.heading.x, 0.0, weather.heading.z).normalized()
		forecast_vis = _is_forecast_visible(phase, p, fronts)
		approach = _compute_approach(phase, p, fronts)
		ramp = _compute_ramp(phase, p) * weather.night_scale()
		match weather.squall():
			&"squall":
				squall_f = 1.0
			&"telegraph":
				squall_f = 0.55
			_:
				squall_f = 0.0
		altitude_f = 1.0

	if shelter != null and city != null and not _headless:
		shelter.update(city, cam_pos, wind_heading, dt)

	var prof := WeatherProfile.blend_profiles(fronts, approach, ramp, squall_f, altitude_f)
	var wind_speed := float(prof[&"wind_speed"])
	_cloud_time += dt * lerpf(0.75, 2.6, clampf((wind_speed - 4.0) / 24.0, 0.0, 1.0))

	var overcast := clampf(float(prof[&"overcast"]), 0.0, 1.0)
	var dir_scale := maxf(float(prof[&"dir_energy_scale"]), 0.0)
	var sun_vis := smoothstep(HORIZON_OFF, HORIZON_FULL, sun_dir.y)
	var moon_vis := smoothstep(HORIZON_OFF, HORIZON_FULL, moon_dir.y)
	var sun_active := sun_dir.y >= moon_dir.y
	var star_vis := smoothstep(1.35, 1.95, u) * (1.0 - smoothstep(2.85, 2.98, u))

	var horizon_tint: Color = prof[&"horizon_tint"]
	var horizon_w := clampf(float(prof[&"horizon_tint_weight"]), 0.0, 1.0)
	var fog_tint: Color = prof[&"fog_tint"]
	var fog_w := clampf(float(prof[&"fog_tint_weight"]), 0.0, 1.0)
	var amb_tint: Color = prof[&"ambient_tint"]
	var amb_w := clampf(float(prof[&"ambient_tint_weight"]), 0.0, 1.0)
	var hemi_w := clampf(float(prof[&"hemi_weight"]), 0.0, 1.0)
	var cloud_tint: Color = prof[&"cloud_tint"]
	var cloud_w := clampf(float(prof[&"cloud_tint_weight"]), 0.0, 1.0)

	# Populate single AtmosphereState snapshot
	state.cycle_u = u
	state.phase = phase
	state.phase_progress = p
	state.sun_dir = sun_dir
	state.sun_color = k.sun_c
	state.sun_energy = float(k.sun_e) * sun_vis * dir_scale
	state.moon_dir = moon_dir
	state.moon_color = k.moon_c
	state.moon_energy = float(k.moon_e) * moon_vis * dir_scale
	state.star_visibility = star_vis

	state.sky_top = k.sky_top
	state.sky_horizon = k.sky_hor
	state.ground_bottom = k.gnd_bot
	state.ground_horizon = k.gnd_hor
	state.ambient_color = (k.amb_c as Color).lerp(amb_tint, amb_w)
	state.ambient_energy = minf(float(k.amb_e) * maxf(float(prof[&"ambient_energy_scale"]), 0.0) + flash * 0.8, 2.0)
	state.hemi_sky = (k.hemi_sky as Color).lerp(prof[&"hemi_sky"], hemi_w)
	state.hemi_ground = (k.hemi_gnd as Color).lerp(prof[&"hemi_ground"], hemi_w)

	# 3-band BotW fog (weather tint brightness scaled by time-of-day fog_lum so night fronts stay moody, never milky)
	var fog_lum := clampf(float(k.fog_lum), 0.15, 1.0)
	_fog_lum = fog_lum
	var fog_tint_tod := _scale_rgb(fog_tint, fog_lum)
	var air_blend := clampf(approach * ramp, 0.0, 1.0)
	var inner_a_base := float(k.fog_inner_a)
	var scatter_a_base := float(k.fog_scatter_a)
	var world_a_base := float(k.fog_world_a)
	var scatter_w := clampf(float(prof[&"fog_scatter_weight"]), 0.0, 1.0)
	var world_col_w := clampf(float(prof[&"fog_world_weight"]), 0.0, 1.0)
	var yfog_w := clampf(float(prof[&"yfog_weight"]), 0.0, 1.0)

	state.fog_inner_color = (k.fog_inner_c as Color).lerp(fog_tint_tod, fog_w * 0.6)
	state.fog_inner_start = 8.0
	state.fog_inner_end = 26.0
	state.fog_inner_alpha = maxf(inner_a_base, lerpf(inner_a_base, float(prof[&"fog_inner_alpha"]), air_blend))

	var base_scatter_c: Color = k.fog_scatter_c
	var prof_scatter_c := _scale_rgb(prof[&"fog_scatter_color"] as Color, fog_lum)
	state.fog_scatter_color = base_scatter_c.lerp(prof_scatter_c, scatter_w * 0.82)
	state.fog_scatter_start = 0.0
	state.fog_scatter_end = 480.0
	state.fog_scatter_alpha = maxf(scatter_a_base, lerpf(scatter_a_base, float(prof[&"fog_scatter_alpha"]), air_blend))

	var horizon_tint_tod := _scale_rgb(horizon_tint, fog_lum)
	var base_world_c: Color = (k.fog_world_c as Color).lerp(horizon_tint_tod, horizon_w * 0.35)
	var prof_world_c := _scale_rgb(prof[&"fog_world_color"] as Color, fog_lum)
	state.fog_world_color = base_world_c.lerp(prof_world_c, world_col_w * 0.85)
	state.fog_world_start = lerpf(float(k.fog_world_s), float(prof[&"fog_world_start"]), air_blend)
	state.fog_world_end = maxf(lerpf(float(k.fog_world_e), float(prof[&"fog_world_end"]), air_blend), state.fog_world_start + 1.0)
	state.fog_world_alpha = maxf(world_a_base, lerpf(world_a_base, float(prof[&"fog_world_alpha"]), air_blend))
	state.fog_world_density_override = float(prof[&"fog_world_density_override"])

	# HDR vertical height fog anchored to flood level (scaled by fog_lum^2.2 in linear space to match sRGB fog_world_color)
	var y_lum := pow(fog_lum, 2.2)
	var base_yfog_c: Vector3 = k.yfog_c
	var prof_yfog_c: Vector3 = (prof[&"yfog_color"] as Vector3) * y_lum
	var y_blend_c := base_yfog_c.lerp(prof_yfog_c, yfog_w * 0.82)
	state.yfog_color = Vector3(
		clampf(y_blend_c.x, 0.0, WeatherProfile.MAX_YFOG_HDR),
		clampf(y_blend_c.y, 0.0, WeatherProfile.MAX_YFOG_HDR),
		clampf(y_blend_c.z, 0.0, WeatherProfile.MAX_YFOG_HDR)
	)
	state.yfog_start = lerpf(float(k.yfog_s), float(prof[&"yfog_start"]), air_blend)
	state.yfog_end = maxf(lerpf(float(k.yfog_e), float(prof[&"yfog_end"]), air_blend), state.yfog_start + 1.0)
	state.yfog_falloff = maxf(lerpf(float(k.yfog_fall), float(prof[&"yfog_falloff"]), air_blend), 1.0)
	state.yfog_alpha = maxf(float(k.yfog_a), lerpf(float(k.yfog_a), float(prof[&"yfog_alpha"]), air_blend))

	# Mie forward scattering (sun during day/twilight, subtle moonlit scatter at night)
	state.sun_scatter_color = k.sun_scatter_c
	state.mie_strength = clampf(float(k.mie) * float(prof[&"mie_mul"]), 0.0, 2.4)
	state.mie_g = 0.8

	# 4-stop art-directed clouds
	var cloud_tint_tod := _scale_rgb(cloud_tint, lerpf(fog_lum, 1.0, 0.25))
	state.cloud_cover = float(prof[&"cloud_cover"])
	state.cloud_darkness = float(prof[&"cloud_darkness"])
	state.cloud_shear = float(prof[&"cloud_shear"])
	state.cloud_time = _cloud_time
	state.cloud0_base = (k.cloud_base as Color).lerp(cloud_tint_tod, cloud_w * 0.85)
	state.cloud0_hi = (k.cloud_hi as Color).lerp(cloud_tint_tod.lightened(0.18), cloud_w * 0.65)
	state.cloud0_shadow = (k.cloud_sh as Color).lerp(cloud_tint_tod.darkened(0.32), cloud_w * 0.80)
	state.cloud0_rim = (k.cloud_rim as Color).lerp(cloud_tint_tod.lightened(0.28), cloud_w * 0.45)

	# 2-slot Midday upwind horizon forecast
	_fill_forecast_slots(forecast_vis, fronts, wind_heading, approach)

	# Cel & water
	var cel_w := clampf(float(prof[&"cel_tint_weight"]), 0.0, 1.0)
	state.cel_shadow_tint = (k.cel_sh as Color).lerp(prof[&"cel_shadow_tint"], cel_w)
	state.cel_highlight_tint = (k.cel_hi as Color).lerp(prof[&"cel_highlight_tint"], cel_w)
	state.cel_lum_gain = clampf(float(k.cel_gain) * float(prof[&"cel_lum_gain_mul"]), 0.8, 3.6)
	state.cel_output_scale = clampf(float(k.cel_scale) * float(prof[&"cel_output_scale_mul"]), 0.28, 1.25)

	_squall_blend = squall_f if dt <= 0.0 else move_toward(_squall_blend, squall_f, dt * SQUALL_WAVE_SLEW)
	var wave_mul := float(prof[&"water_wave_mul"])
	var storm_surge := lerpf(1.0, 1.18, _squall_blend * ramp)
	state.water_color = k.water_c
	state.water_waves = float(k.waves) * wave_mul
	state.water_caustics = float(k.caustics)
	state.sea_height = clampf(float(k.sea_h) * lerpf(1.0, wave_mul, 0.45) * storm_surge, 0.15, 1.35)
	state.sea_choppy = clampf(float(k.sea_chop) * lerpf(1.0, wave_mul, 0.25) + _squall_blend * ramp * 0.35, 1.6, 5.2)
	state.sea_speed = clampf(float(k.sea_spd) * lerpf(1.0, wave_mul, 0.35) * lerpf(1.0, 1.15, _squall_blend * ramp), 0.35, 1.85)
	state.sea_freq = SEA_FREQ
	state.sea_water_color = k.sea_crest
	state.sea_foam = clampf(float(k.sea_foam) * lerpf(1.0, wave_mul, 0.65) + _squall_blend * ramp * 0.18, 0.0, 0.75)

	state.wind_dir = wind_heading
	state.wind_speed = wind_speed
	state.rain_wetness = float(prof[&"rain_wetness"])
	state.cloud_shadow_strength = float(prof[&"cloud_shadow_strength"])
	state.heat_shimmer = float(prof[&"heat_shimmer"])
	state.overcast = overcast
	state.sky_flash = flash
	state.sky_flash_color = flash_color

	state.approach = approach
	state.ramp = ramp
	state.squall_intensity = squall_f
	state.altitude_factor = altitude_f
	state.flood_level = flood_y
	state.cam_pos = cam_pos
	state.cam_forward = cam_fwd
	state.underwater = is_underwater
	state.shelter = shelter
	state.layers = prof[&"layers"]

	# Push directional lights (also valid headless for scene transforms/state)
	if city.sun != null:
		city.sun.global_basis = Basis.looking_at(-sun_dir, Vector3.UP)
		city.sun.light_color = state.sun_color
		city.sun.light_energy = state.sun_energy
		city.sun.shadow_enabled = sun_active
	if city.moon != null:
		city.moon.global_basis = Basis.looking_at(-moon_dir, Vector3.UP)
		city.moon.light_color = state.moon_color
		city.moon.light_energy = state.moon_energy
		city.moon.shadow_enabled = not sun_active

	var env := city.environment
	if env != null:
		env.ambient_light_color = state.ambient_color
		env.ambient_light_energy = state.ambient_energy
		if not _headless and env.sky != null and env.sky.sky_material is ShaderMaterial:
			_push_sky_uniforms(env.sky.sky_material as ShaderMaterial, moon_vis)

	# Flood water surface reflections, color, waves, caustics
	if city.flood != null and city.flood.material != null:
		var wm := city.flood.material
		var refl_top := _overcast_color(state.sky_top, overcast)
		var refl_hor := _overcast_color(state.sky_horizon.lerp(horizon_tint_tod, horizon_w), overcast)
		wm.set_shader_parameter(&"sky_color", _with_flash(refl_top, flash_color, flash))
		wm.set_shader_parameter(&"sky_horizon_color", _with_flash(refl_hor, flash_color, flash))
		city.flood.set_base_water_color(state.water_color)
		city.flood.set_wave_state(
			state.sea_height,
			state.sea_choppy,
			state.sea_speed,
			state.sea_freq,
			state.sea_water_color,
			state.sea_foam
		)
		wm.set_shader_parameter(&"caustic_strength", state.water_caustics)
		wm.set_shader_parameter(&"wave_strength", state.water_waves)

	if _headless:
		return

	state.push_shader_globals()

	if _atmo_fx == null:
		_atmo_fx = city.find_atmosphere_effect()
	if _atmo_fx != null:
		_atmo_fx.set_state(state)

	if _cel == null:
		_cel = _find_cel()
	if _cel != null:
		_cel.set_look(state.cel_lum_gain, state.cel_output_scale, state.cel_shadow_tint, state.cel_highlight_tint)

	if local_fx != null:
		local_fx.city = city
		local_fx.update_state(state)

	if poi_atmosphere != null:
		poi_atmosphere.update_state(state)

	ElementalVfx.update_atmosphere(state)


func _push_sky_uniforms(sky: ShaderMaterial, moon_vis: float) -> void:
	if _sky_bound_mat != sky:
		sky.set_shader_parameter(&"cloud_noise_a", CLOUD_NOISE_A)
		sky.set_shader_parameter(&"cloud_noise_b", CLOUD_NOISE_B)
		_sky_bound_mat = sky

	sky.set_shader_parameter(&"sky_top_color", state.sky_top)
	sky.set_shader_parameter(&"sky_horizon_color", state.sky_horizon)
	sky.set_shader_parameter(&"ground_bottom_color", state.ground_bottom)
	sky.set_shader_parameter(&"ground_horizon_color", state.ground_horizon)
	sky.set_shader_parameter(&"sun_color", state.sun_color)
	sky.set_shader_parameter(&"sun_energy", state.sun_energy)
	sky.set_shader_parameter(&"moon_color", state.moon_color)
	sky.set_shader_parameter(&"moon_energy", state.moon_energy * (0.65 + 0.35 * moon_vis) if moon_vis > 0.0 else 0.0)
	sky.set_shader_parameter(&"overcast", state.overcast)
	sky.set_shader_parameter(&"star_visibility", state.star_visibility)
	sky.set_shader_parameter(&"sky_flash", state.sky_flash)
	sky.set_shader_parameter(&"sky_flash_color", state.sky_flash_color)
	sky.set_shader_parameter(&"mie_strength", state.mie_strength)
	sky.set_shader_parameter(&"mie_g", state.mie_g)

	sky.set_shader_parameter(&"cloud_cover", state.cloud_cover)
	sky.set_shader_parameter(&"cloud_darkness", state.cloud_darkness)
	sky.set_shader_parameter(&"cloud_shear", state.cloud_shear)
	sky.set_shader_parameter(&"wind_dir", state.wind_dir)
	sky.set_shader_parameter(&"cloud_time", state.cloud_time)
	sky.set_shader_parameter(&"cloud_base_color", state.cloud0_base)
	sky.set_shader_parameter(&"cloud_hi_color", state.cloud0_hi)
	sky.set_shader_parameter(&"cloud_shadow_color", state.cloud0_shadow)
	sky.set_shader_parameter(&"cloud_rim_color", state.cloud0_rim)
	sky.set_shader_parameter(&"horizon_fog_color", state.fog_world_color)
	var horizon_fog_strength := 1.0 - (1.0 - clampf(state.fog_world_alpha, 0.0, 0.98)) * (1.0 - clampf(state.yfog_alpha, 0.0, 0.98))
	sky.set_shader_parameter(&"horizon_fog_strength", horizon_fog_strength)

	sky.set_shader_parameter(&"forecast_lum", _fog_lum)
	sky.set_shader_parameter(&"slot0_kind", state.slot0_kind)
	sky.set_shader_parameter(&"slot0_dir", state.slot0_dir)
	sky.set_shader_parameter(&"slot0_weight", state.slot0_weight)
	sky.set_shader_parameter(&"slot0_tint", state.slot0_tint)
	sky.set_shader_parameter(&"slot1_kind", state.slot1_kind)
	sky.set_shader_parameter(&"slot1_dir", state.slot1_dir)
	sky.set_shader_parameter(&"slot1_weight", state.slot1_weight)
	sky.set_shader_parameter(&"slot1_tint", state.slot1_tint)


func _fill_forecast_slots(forecast_vis: bool, fronts: Array[StringName], wind_heading: Vector3, approach: float) -> void:
	state.slot0_kind = 0
	state.slot0_weight = 0.0
	state.slot0_tint = Color.WHITE
	state.slot1_kind = 0
	state.slot1_weight = 0.0
	state.slot1_tint = Color.WHITE
	if not forecast_vis or fronts.is_empty():
		return

	var upwind := -wind_heading
	if Vector2(upwind.x, upwind.z).length_squared() <= 1e-6:
		upwind = Vector3.FORWARD
	else:
		upwind = Vector3(upwind.x, 0.0, upwind.z).normalized()

	var f0: StringName = fronts[0]
	var p0 := WeatherProfile.get_profile(f0)
	state.slot0_kind = WeatherProfile.forecast_code(f0)
	state.slot0_weight = clampf(approach, 0.0, 1.0)
	state.slot0_tint = p0.get(&"forecast_tint", Color.WHITE)

	if fronts.size() >= 2:
		var f1: StringName = fronts[1]
		var p1 := WeatherProfile.get_profile(f1)
		state.slot0_dir = upwind.rotated(Vector3.UP, -PAIRED_FRONT_ANGLE)
		state.slot1_kind = WeatherProfile.forecast_code(f1)
		state.slot1_dir = upwind.rotated(Vector3.UP, PAIRED_FRONT_ANGLE)
		state.slot1_weight = clampf(approach, 0.0, 1.0)
		state.slot1_tint = p1.get(&"forecast_tint", Color.WHITE)
	else:
		state.slot0_dir = upwind
		state.slot1_dir = upwind


func _apply_flat_room_defaults() -> void:
	ElementalVfx.reset_atmosphere_defaults()
	var neutral := AtmosphereState.new()
	neutral.push_shader_globals()
	var env := city.environment
	if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
		var sky := env.sky.sky_material as ShaderMaterial
		sky.set_shader_parameter(&"cloud_noise_a", CLOUD_NOISE_A)
		sky.set_shader_parameter(&"cloud_noise_b", CLOUD_NOISE_B)
		_sky_bound_mat = sky
	if _atmo_fx != null:
		_atmo_fx.set_state(neutral)


func _is_forecast_visible(phase: int, p: float, fronts: Array[StringName]) -> bool:
	if fronts.is_empty() or phase == RunClock.DAWN:
		return false
	return phase != RunClock.DAY or p >= 0.5


func _compute_approach(phase: int, p: float, fronts: Array[StringName]) -> float:
	if fronts.is_empty():
		return 0.0
	match phase:
		RunClock.DAY:
			return smoothstep(0.5, 1.0, p)
		RunClock.DUSK, RunClock.NIGHT:
			return 1.0
		_:
			return 0.0


func _compute_ramp(phase: int, p: float) -> float:
	match phase:
		RunClock.DUSK:
			return p
		RunClock.NIGHT:
			return 1.0
		_:
			return 0.0


func _connect_weather() -> void:
	if weather == null or weather == _weather_connected:
		return
	_weather_connected = weather
	if not weather.strike_warned.is_connected(_on_strike_warned):
		weather.strike_warned.connect(_on_strike_warned)
	if not weather.strike_resolved.is_connected(_on_strike_resolved):
		weather.strike_resolved.connect(_on_strike_resolved)


func _disconnect_weather() -> void:
	if _weather_connected != null and is_instance_valid(_weather_connected):
		if _weather_connected.strike_warned.is_connected(_on_strike_warned):
			_weather_connected.strike_warned.disconnect(_on_strike_warned)
		if _weather_connected.strike_resolved.is_connected(_on_strike_resolved):
			_weather_connected.strike_resolved.disconnect(_on_strike_resolved)
	_weather_connected = null


func _on_strike_warned(at: Vector3) -> void:
	if local_fx != null and not _headless and not _flat_room:
		var flood_y := city.flood.level if city != null and city.flood != null else 0.0
		local_fx.spawn_strike_telegraph(at, Weather.STRIKE_TELEGRAPH, flood_y)


func _on_strike_resolved(at: Vector3) -> void:
	if local_fx != null and not _headless and not _flat_room:
		var flood_y := city.flood.level if city != null and city.flood != null else 0.0
		local_fx.spawn_strike_bolt(at, flood_y)
	pulse_flash(1.2, Color(0.86, 0.92, 1.0))


func _on_landmarks_laid() -> void:
	if poi_atmosphere != null and city != null and not _headless and not _flat_room:
		poi_atmosphere.lay(city)


static func _scale_rgb(c: Color, s: float) -> Color:
	return Color(c.r * s, c.g * s, c.b * s, c.a)


static func _overcast_color(c: Color, overcast: float) -> Color:
	var lum := c.get_luminance()
	var storm := Color(lum, lum, lum).lerp(c, 0.3)
	storm = Color(storm.r * 0.62, storm.g * 0.62, storm.b * 0.62, 1.0)
	var out := c.lerp(storm, clampf(overcast, 0.0, 1.0))
	out.a = 1.0
	return out


static func _with_flash(c: Color, flash_color: Color, flash: float) -> Color:
	return Color(c.r + flash_color.r * flash, c.g + flash_color.g * flash, c.b + flash_color.b * flash, 1.0)


static func _cycle_u(phase: int, p: float) -> float:
	match phase:
		RunClock.DAY:
			return p
		RunClock.DUSK:
			return 1.0 + p
		RunClock.NIGHT:
			return 2.0 + p
		_:
			return 3.0


static func _sun_angle(phase: int, p: float) -> float:
	match phase:
		RunClock.DAY:
			return lerpf(deg_to_rad(15.0), deg_to_rad(165.0), p)
		RunClock.DUSK:
			return lerpf(deg_to_rad(165.0), deg_to_rad(195.0), p)
		RunClock.NIGHT:
			return lerpf(deg_to_rad(195.0), deg_to_rad(375.0), p)
		_:
			return deg_to_rad(375.0)


static func _sample_keys(u: float) -> Dictionary:
	var cu := clampf(u, float(KEYS[0].u), float(KEYS[-1].u))
	for i in range(KEYS.size() - 1):
		var a := KEYS[i]
		var b := KEYS[i + 1]
		if cu <= float(b.u) or i == KEYS.size() - 2:
			var span := maxf(float(b.u) - float(a.u), 1e-5)
			var t := clampf((cu - float(a.u)) / span, 0.0, 1.0)
			var out := {}
			for key: String in a:
				if key == "u":
					continue
				var va: Variant = a[key]
				var vb: Variant = b[key]
				if va is Color:
					out[key] = va.lerp(vb, t)
				elif va is Vector3:
					out[key] = va.lerp(vb, t)
				else:
					out[key] = lerpf(float(va), float(vb), t)
			return out
	return KEYS[-1]


func _find_cel() -> CelEffect:
	if not city or not city.world_environment or not city.world_environment.compositor:
		return null
	for fx in city.world_environment.compositor.compositor_effects:
		if fx is CelEffect:
			return fx
	return null
