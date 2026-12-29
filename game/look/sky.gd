extends Node
## Continuous day-night sky controller: orbits Sun and Moon across a tilted arc in sync with RunClock,
## driving sky, fog, ambient, flood water reflections/swell, and CelEffect exposure/tint with no HUD clock.

@export var city: CityWorld
@export var clock: RunClock

var weather: Weather ## the fronts that tint the horizon, if the run has any

## Orbital plane tilt off vertical (degrees). Keeps midday shadows angled and avoids zenith gimbal flips.
const ORBIT_TILT := deg_to_rad(27.0)
## Horizon fade band on sky direction Y: energy reaches 0 strictly above the horizon for pop-free shadow handoffs.
const HORIZON_OFF := 0.015
const HORIZON_FULL := 0.14

## Keyframes along normalized cycle u in [0.0, 3.0]:
##   DAY: 0.0..1.0 | DUSK: 1.0..2.0 (horizon crossing at 1.5) | NIGHT: 2.0..3.0 (pre-dawn crossing at 2.917) | DAWN: 3.0
const KEYS: Array[Dictionary] = [
	{ # Morning (DAY 0.0)
		u = 0.0,
		sun_e = 1.15, sun_c = Color(1.0, 0.90, 0.74),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.32, 0.50, 0.76), sky_hor = Color(0.95, 0.80, 0.66),
		gnd_bot = Color(0.48, 0.58, 0.70), gnd_hor = Color(0.84, 0.76, 0.68),
		amb_c = Color(0.58, 0.56, 0.58), amb_e = 1.0,
		fog_c = Color(0.84, 0.78, 0.74),
		water_c = Color(0.055, 0.26, 0.34), caustics = 0.9, waves = 1.0,
		cel_gain = 1.05, cel_scale = 0.98,
		cel_sh = Color(0.96, 0.95, 1.0), cel_hi = Color(1.0, 0.97, 0.92),
	},
	{ # Noon (DAY 0.5)
		u = 0.5,
		sun_e = 1.3, sun_c = Color(1.0, 0.95, 0.84),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.36, 0.50, 0.72), sky_hor = Color(0.78, 0.82, 0.86),
		gnd_bot = Color(0.55, 0.66, 0.78), gnd_hor = Color(0.72, 0.82, 0.92),
		amb_c = Color(0.60, 0.57, 0.55), amb_e = 1.15,
		fog_c = Color(0.70, 0.80, 0.92),
		water_c = Color(0.06, 0.28, 0.36), caustics = 1.0, waves = 1.0,
		cel_gain = 1.0, cel_scale = 1.0,
		cel_sh = Color.WHITE, cel_hi = Color.WHITE,
	},
	{ # Late Afternoon (DAY 0.9)
		u = 0.9,
		sun_e = 1.1, sun_c = Color(1.0, 0.82, 0.58),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.36, 0.44, 0.68), sky_hor = Color(0.94, 0.70, 0.48),
		gnd_bot = Color(0.46, 0.50, 0.60), gnd_hor = Color(0.84, 0.66, 0.52),
		amb_c = Color(0.56, 0.48, 0.48), amb_e = 0.95,
		fog_c = Color(0.82, 0.68, 0.58),
		water_c = Color(0.05, 0.22, 0.30), caustics = 0.8, waves = 1.25,
		cel_gain = 1.15, cel_scale = 0.94,
		cel_sh = Color(0.92, 0.88, 0.98), cel_hi = Color(1.0, 0.93, 0.84),
	},
	{ # Dusk (DUSK 0.25)
		u = 1.25,
		sun_e = 0.85, sun_c = Color(1.0, 0.56, 0.28),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.26, 0.20, 0.38), sky_hor = Color(0.96, 0.48, 0.26),
		gnd_bot = Color(0.24, 0.18, 0.26), gnd_hor = Color(0.64, 0.36, 0.26),
		amb_c = Color(0.44, 0.34, 0.46), amb_e = 0.70,
		fog_c = Color(0.62, 0.40, 0.36),
		water_c = Color(0.04, 0.16, 0.24), caustics = 0.55, waves = 1.75,
		cel_gain = 1.45, cel_scale = 0.78,
		cel_sh = Color(0.80, 0.74, 0.96), cel_hi = Color(1.0, 0.86, 0.72),
	},
	{ # Twilight handoff (DUSK 0.5)
		u = 1.5,
		sun_e = 0.40, sun_c = Color(1.0, 0.42, 0.22),
		moon_e = 0.40, moon_c = Color(0.66, 0.78, 1.0),
		sky_top = Color(0.10, 0.11, 0.24), sky_hor = Color(0.48, 0.28, 0.32),
		gnd_bot = Color(0.08, 0.09, 0.16), gnd_hor = Color(0.28, 0.20, 0.26),
		amb_c = Color(0.26, 0.24, 0.38), amb_e = 0.48,
		fog_c = Color(0.22, 0.18, 0.28),
		water_c = Color(0.025, 0.09, 0.15), caustics = 0.30, waves = 2.1,
		cel_gain = 2.2, cel_scale = 0.52,
		cel_sh = Color(0.68, 0.72, 0.95), cel_hi = Color(0.95, 0.82, 0.88),
	},
	{ # Early Moonlit Night (NIGHT 0.0)
		u = 2.0,
		sun_e = 0.0, sun_c = Color(1.0, 0.50, 0.28),
		moon_e = 0.55, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.03, 0.05, 0.12), sky_hor = Color(0.10, 0.14, 0.24),
		gnd_bot = Color(0.02, 0.04, 0.08), gnd_hor = Color(0.07, 0.10, 0.18),
		amb_c = Color(0.18, 0.24, 0.38), amb_e = 0.36,
		fog_c = Color(0.08, 0.12, 0.22),
		water_c = Color(0.015, 0.06, 0.11), caustics = 0.25, waves = 2.5,
		cel_gain = 2.8, cel_scale = 0.36,
		cel_sh = Color(0.62, 0.72, 0.98), cel_hi = Color(0.86, 0.92, 1.0),
	},
	{ # Midnight peak (NIGHT 0.45)
		u = 2.45,
		sun_e = 0.0, sun_c = Color(1.0, 0.50, 0.28),
		moon_e = 0.65, moon_c = Color(0.72, 0.84, 1.0),
		sky_top = Color(0.025, 0.045, 0.11), sky_hor = Color(0.09, 0.14, 0.25),
		gnd_bot = Color(0.02, 0.035, 0.08), gnd_hor = Color(0.07, 0.10, 0.18),
		amb_c = Color(0.18, 0.25, 0.40), amb_e = 0.38,
		fog_c = Color(0.08, 0.12, 0.22),
		water_c = Color(0.015, 0.06, 0.11), caustics = 0.28, waves = 2.6,
		cel_gain = 2.6, cel_scale = 0.38,
		cel_sh = Color(0.60, 0.72, 1.0), cel_hi = Color(0.88, 0.94, 1.0),
	},
	{ # Pre-Dawn crossing (NIGHT 0.917)
		u = 2.917,
		sun_e = 0.45, sun_c = Color(1.0, 0.62, 0.38),
		moon_e = 0.40, moon_c = Color(0.66, 0.78, 1.0),
		sky_top = Color(0.10, 0.14, 0.28), sky_hor = Color(0.58, 0.38, 0.42),
		gnd_bot = Color(0.10, 0.12, 0.18), gnd_hor = Color(0.36, 0.26, 0.30),
		amb_c = Color(0.30, 0.28, 0.40), amb_e = 0.52,
		fog_c = Color(0.32, 0.26, 0.34),
		water_c = Color(0.03, 0.12, 0.20), caustics = 0.35, waves = 1.9,
		cel_gain = 2.0, cel_scale = 0.56,
		cel_sh = Color(0.76, 0.76, 0.95), cel_hi = Color(1.0, 0.88, 0.82),
	},
	{ # Dawn (NIGHT 1.0 == DAWN)
		u = 3.0,
		sun_e = 1.05, sun_c = Color(1.0, 0.84, 0.66),
		moon_e = 0.0, moon_c = Color(0.68, 0.80, 1.0),
		sky_top = Color(0.34, 0.48, 0.72), sky_hor = Color(0.98, 0.74, 0.54),
		gnd_bot = Color(0.46, 0.54, 0.66), gnd_hor = Color(0.86, 0.70, 0.58),
		amb_c = Color(0.56, 0.52, 0.56), amb_e = 0.95,
		fog_c = Color(0.84, 0.72, 0.66),
		water_c = Color(0.05, 0.24, 0.32), caustics = 0.85, waves = 1.2,
		cel_gain = 1.10, cel_scale = 0.94,
		cel_sh = Color(0.94, 0.90, 0.98), cel_hi = Color(1.0, 0.94, 0.86),
	},
]

var _cel: CelEffect


func _ready() -> void:
	_cel = _find_cel()
	if city and clock:
		apply_cycle(clock.phase, clock.phase_progress())


func _process(_dt: float) -> void:
	if city and clock:
		apply_cycle(clock.phase, clock.phase_progress())


## Unit vector pointing from the world toward a celestial body at orbital angle `orbit_angle` (radians).
## 0 = east (+X horizon), PI/2 = peak south (tilted ORBIT_TILT off zenith), PI = west (-X horizon).
static func body_direction(orbit_angle: float) -> Vector3:
	var s := sin(orbit_angle)
	return Vector3(cos(orbit_angle), s * cos(ORBIT_TILT), s * sin(ORBIT_TILT)).normalized()


## Applies sun/moon pose, lighting, sky, fog, water reflections/swell, and cel parameters for (phase, progress).
func apply_cycle(phase: int, progress: float) -> void:
	if not city:
		return
	var p := clampf(progress, 0.0, 1.0)
	var u := _cycle_u(phase, p)
	var sun_angle := _sun_angle(phase, p)
	var sun_dir := body_direction(sun_angle)
	var moon_dir := body_direction(sun_angle - PI)
	var k := _sample_keys(u)
	var off := _lighting_offset()

	var overcast := clampf(float(off.overcast), 0.0, 1.0)
	var dir_scale := maxf(float(off.dir_energy_scale), 0.0)
	var flash := maxf(float(off.sky_flash), 0.0)
	var flash_color: Color = off.sky_flash_color
	var horizon_tint: Color = off.horizon_tint
	var horizon_weight := clampf(float(off.horizon_tint_weight), 0.0, 1.0)

	var sun_vis := smoothstep(HORIZON_OFF, HORIZON_FULL, sun_dir.y)
	var moon_vis := smoothstep(HORIZON_OFF, HORIZON_FULL, moon_dir.y)
	var sun_active := sun_dir.y >= moon_dir.y

	if city.sun:
		city.sun.global_basis = Basis.looking_at(-sun_dir, Vector3.UP)
		city.sun.light_color = k.sun_c
		city.sun.light_energy = float(k.sun_e) * sun_vis * dir_scale
		city.sun.shadow_enabled = sun_active
	if city.moon:
		city.moon.global_basis = Basis.looking_at(-moon_dir, Vector3.UP)
		city.moon.light_color = k.moon_c
		city.moon.light_energy = float(k.moon_e) * moon_vis * dir_scale
		city.moon.shadow_enabled = not sun_active

	var env := city.environment
	if env:
		var amb_c: Color = (k.amb_c as Color).lerp(off.ambient_tint, clampf(float(off.ambient_tint_weight), 0.0, 1.0))
		env.ambient_light_color = amb_c
		env.ambient_light_energy = minf(float(k.amb_e) * maxf(float(off.ambient_energy_scale), 0.0) + flash * 0.8, 2.0)
		if env.sky and env.sky.sky_material is ShaderMaterial:
			var sky := env.sky.sky_material as ShaderMaterial
			sky.set_shader_parameter(&"sky_top_color", k.sky_top)
			sky.set_shader_parameter(&"sky_horizon_color", k.sky_hor)
			sky.set_shader_parameter(&"ground_bottom_color", k.gnd_bot)
			sky.set_shader_parameter(&"ground_horizon_color", k.gnd_hor)
			sky.set_shader_parameter(&"sun_color", k.sun_c)
			sky.set_shader_parameter(&"sun_energy", float(k.sun_e) * sun_vis)
			sky.set_shader_parameter(&"moon_color", k.moon_c)
			sky.set_shader_parameter(&"moon_energy", float(k.moon_e) * moon_vis)
			sky.set_shader_parameter(&"overcast", overcast)
			sky.set_shader_parameter(&"star_visibility", smoothstep(1.35, 1.95, u) * (1.0 - smoothstep(2.85, 2.98, u)))
			sky.set_shader_parameter(&"sky_flash", flash)
			sky.set_shader_parameter(&"sky_flash_color", flash_color)
			sky.set_shader_parameter(&"horizon_tint", horizon_tint)
			sky.set_shader_parameter(&"horizon_tint_weight", horizon_weight)
			sky.set_shader_parameter(&"upwind_dir", -weather.heading if weather != null else Vector3.FORWARD)

	var fog_color: Color = (k.fog_c as Color).lerp(off.fog_tint, clampf(float(off.fog_tint_weight), 0.0, 1.0))
	if city.underwater:
		city.underwater.set_air_fog_color(fog_color)
	elif env:
		env.fog_light_color = fog_color

	if city.flood and city.flood.material:
		var wm := city.flood.material
		var refl_top := _overcast_color(k.sky_top, overcast)
		var refl_hor := _overcast_color((k.sky_hor as Color).lerp(horizon_tint, horizon_weight), overcast)
		wm.set_shader_parameter(&"sky_color", _with_flash(refl_top, flash_color, flash))
		wm.set_shader_parameter(&"sky_horizon_color", _with_flash(refl_hor, flash_color, flash))
		city.flood.set_base_water_color(k.water_c)
		wm.set_shader_parameter(&"caustic_strength", float(k.caustics))
		wm.set_shader_parameter(&"wave_strength", float(k.waves))

	if _cel == null:
		_cel = _find_cel()
	if _cel:
		var cel_w := clampf(float(off.cel_tint_weight), 0.0, 1.0)
		var cel_sh: Color = (k.cel_sh as Color).lerp(off.cel_shadow_tint, cel_w)
		var cel_hi: Color = (k.cel_hi as Color).lerp(off.cel_highlight_tint, cel_w)
		var cel_gain := clampf(float(k.cel_gain) * float(off.cel_lum_gain_mul), 0.8, 3.6)
		var cel_scale := clampf(float(k.cel_scale) * float(off.cel_output_scale_mul), 0.28, 1.25)
		_cel.set_look(cel_gain, cel_scale, cel_sh, cel_hi)


## Storm lighting state from the optional WeatherRig, neutral when it is absent.
func _lighting_offset() -> Dictionary:
	var off := {
		overcast = 0.0,
		dir_energy_scale = 1.0,
		ambient_tint = Color.WHITE,
		ambient_tint_weight = 0.0,
		ambient_energy_scale = 1.0,
		sky_flash = 0.0,
		sky_flash_color = Color(0.82, 0.90, 1.0),
		horizon_tint = Color.WHITE,
		horizon_tint_weight = 0.0,
		fog_tint = Color.WHITE,
		fog_tint_weight = 0.0,
		cel_shadow_tint = Color.WHITE,
		cel_highlight_tint = Color.WHITE,
		cel_tint_weight = 0.0,
		cel_lum_gain_mul = 1.0,
		cel_output_scale_mul = 1.0,
	}
	if weather == null:
		return off
	var rig: Variant = weather.get(&"rig")
	if rig == null:
		return off
	var src: Variant = rig
	if rig is Object and (rig as Object).has_method(&"lighting_offset"):
		src = (rig as Object).call(&"lighting_offset")
	if src == null:
		return off
	for key: String in off:
		var v: Variant = _offset_field(src, StringName(key))
		if v != null:
			off[key] = v
	return off


static func _offset_field(src: Variant, key: StringName) -> Variant:
	if src is Dictionary:
		var d := src as Dictionary
		if d.has(key):
			return d[key]
		return d.get(String(key))
	if src is Object:
		return (src as Object).get(key)
	return null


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
				out[key] = va.lerp(vb, t) if va is Color else lerpf(float(va), float(vb), t)
			return out
	return KEYS[-1]


func _find_cel() -> CelEffect:
	if not city or not city.world_environment or not city.world_environment.compositor:
		return null
	for fx in city.world_environment.compositor.compositor_effects:
		if fx is CelEffect:
			return fx
	return null
