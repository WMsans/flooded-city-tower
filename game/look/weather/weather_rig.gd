class_name WeatherRig
extends Node3D
## Orchestrates ambient clouds, breeze ribbons, shelter state, and active WeatherFrontPiece nodes.

static var FRONT_BUILDERS := { ## front id -> Callable returning a new WeatherFrontPiece
	&"rain": func() -> WeatherFrontPiece: return RainFront.new(),
	&"wind": func() -> WeatherFrontPiece: return WindFront.new(),
	&"thunder": func() -> WeatherFrontPiece: return ThunderFront.new(),
	&"cold": func() -> WeatherFrontPiece: return ColdFront.new(),
	&"heat": func() -> WeatherFrontPiece: return HeatFront.new(),
	&"debris": func() -> WeatherFrontPiece: return DebrisFront.new(),
	&"surge": func() -> WeatherFrontPiece: return SurgeFront.new(),
	&"fog": func() -> WeatherFrontPiece: return FogFront.new(),
}

const FLASH_DECAY := 10.0
const SQUALL_LERP := 3.0
const DAWN_FADE := 3.0
const BREEZE_COUNT := 10
const BREEZE_RENDER_PRIORITY := 2

var weather: Weather
var city: CityWorld
var clock: RunClock

var _headless := false
var _base_fog := 0.0
var _blended := WeatherLightingOffset.new()
var _sky_flash := 0.0
var _sky_flash_color := Color(0.82, 0.90, 1.0)
var _squall_intensity := 0.35
var _approach := 0.0
var _time := 0.0
var _last_phase := -1
var _dawn_elapsed := 0.0
var _dawn_start := 0.0
var _synced_tonight: Array[StringName] = []
var _pieces := {}
var _shelter: WeatherShelter
var _ambient: AmbientClouds
var _breeze: WindRibbons


func _ready() -> void:
	_base_fog = _read_base_fog()
	_headless = DisplayServer.get_name() == "headless"
	if _headless:
		set_process(false)
		return
	_shelter = WeatherShelter.new()
	_ambient = AmbientClouds.new()
	_ambient.name = &"AmbientClouds"
	add_child(_ambient)
	_breeze = WindRibbons.new()
	_breeze.name = &"BreezeRibbons"
	_breeze.sky_mode = false
	add_child(_breeze)
	_breeze.configure(BREEZE_COUNT, 11.0, 0.32, 26.0, BREEZE_RENDER_PRIORITY)
	if weather != null:
		if not weather.strike_warned.is_connected(_on_strike_warned):
			weather.strike_warned.connect(_on_strike_warned)
		if not weather.strike_resolved.is_connected(_on_strike_resolved):
			weather.strike_resolved.connect(_on_strike_resolved)


func _exit_tree() -> void:
	clear()


func _process(dt: float) -> void:
	if weather == null or city == null or clock == null:
		return
	_update_approach(dt)
	var squall_phase := weather.squall()
	var target := 0.35
	if squall_phase == &"telegraph":
		target = 0.65
	elif squall_phase == &"squall":
		target = 1.0
	_squall_intensity = lerpf(_squall_intensity, target, clampf(SQUALL_LERP * dt, 0.0, 1.0))
	_sky_flash *= exp(-FLASH_DECAY * dt)
	_time += dt

	var ctx := _build_context(dt, squall_phase)
	var underwater := ctx.underwater
	visible = not underwater

	_sync_pieces(ctx)
	var offsets: Array[WeatherLightingOffset] = []
	for piece in _pieces.values():
		if not is_instance_valid(piece):
			continue
		piece.update_state(ctx)
		var offset: WeatherLightingOffset = piece.lighting_offset(ctx)
		if offset != null:
			offsets.append(offset)
	_blended = WeatherLightingOffset.blend(offsets)

	if _ambient != null:
		_ambient.update_state(ctx, _blended.overcast, _blended.cloud_clear)
	if _breeze != null:
		_update_breeze(ctx)
	if city.underwater != null and is_instance_valid(city.underwater):
		city.underwater.set_air_fog_density(_base_fog + _blended.fog_density_add)
		city.underwater.set_air_fog_sky_affect(_blended.fog_sky_affect)


## Aggregated storm lighting state consumed by sky.gd.
func lighting_offset() -> Dictionary:
	var off := _blended
	var flash := _sky_flash
	if _headless or off == null:
		off = WeatherLightingOffset.new()
		flash = 0.0
	return {
		"overcast": off.overcast,
		"dir_energy_scale": off.dir_energy_scale,
		"ambient_tint": off.ambient_tint,
		"ambient_tint_weight": off.ambient_tint_weight,
		"ambient_energy_scale": off.ambient_energy_scale,
		"fog_tint": off.fog_tint,
		"fog_tint_weight": off.fog_tint_weight,
		"cel_shadow_tint": off.cel_shadow_tint,
		"cel_highlight_tint": off.cel_highlight_tint,
		"cel_tint_weight": off.cel_tint_weight,
		"cel_lum_gain_mul": off.cel_lum_gain_mul,
		"cel_output_scale_mul": off.cel_output_scale_mul,
		"horizon_tint": off.horizon_tint,
		"horizon_tint_weight": off.horizon_tint_weight,
		"sky_flash": flash,
		"sky_flash_color": _sky_flash_color,
	}


## Momentary lightning illumination of the sky and clouds.
func pulse_flash(strength: float, color := Color(0.82, 0.90, 1.0)) -> void:
	if _headless:
		return
	_sky_flash = maxf(_sky_flash, maxf(strength, 0.0))
	_sky_flash_color = color


## Frees active front pieces and restores flash and visual fog state.
func clear() -> void:
	_clear_pieces()
	_synced_tonight.clear()
	_sky_flash = 0.0
	_sky_flash_color = Color(0.82, 0.90, 1.0)
	_squall_intensity = 0.35
	_approach = 0.0
	_time = 0.0
	_last_phase = -1
	_dawn_elapsed = 0.0
	_dawn_start = 0.0
	_blended = WeatherLightingOffset.new()
	_restore_fog()


func _read_base_fog() -> float:
	if is_instance_valid(city) and city.environment != null:
		return float(city.environment.fog_density)
	if weather != null:
		var wfog: Variant = weather.get(&"_fog")
		if wfog is float or wfog is int:
			return float(wfog)
	return 0.0


func _restore_fog() -> void:
	if is_instance_valid(city) and city.underwater != null and is_instance_valid(city.underwater):
		city.underwater.set_air_fog_density(_base_fog)
		city.underwater.set_air_fog_sky_affect(0.0)


func _update_approach(dt: float) -> void:
	var phase := clock.phase
	if phase == RunClock.DAWN:
		if _last_phase != RunClock.DAWN:
			_dawn_elapsed = 0.0
			_dawn_start = maxf(_approach, 1.0 if _last_phase == RunClock.NIGHT else 0.0)
		else:
			_dawn_elapsed += dt
		_approach = _dawn_start * (1.0 - smoothstep(0.0, DAWN_FADE, _dawn_elapsed))
	else:
		_dawn_elapsed = 0.0
		var p := clock.phase_progress()
		match phase:
			RunClock.DAY:
				_approach = 0.0 if p < 0.5 else lerpf(0.15, 0.45, (p - 0.5) * 2.0)
			RunClock.DUSK:
				_approach = lerpf(0.45, 1.0, p)
			RunClock.NIGHT:
				_approach = 1.0
			_:
				_approach = 0.0
	_last_phase = phase


func _build_context(dt: float, squall_phase: StringName) -> WeatherContext:
	var ctx := WeatherContext.new()
	ctx.city = city
	ctx.weather = weather
	ctx.clock = clock
	ctx.dt = dt
	ctx.time = _time

	var cam := get_viewport().get_camera_3d()
	var focus := Vector3.ZERO
	if cam != null:
		focus = cam.global_position
		ctx.cam_pos = focus
		ctx.cam_forward = -cam.global_basis.z
	else:
		var players := get_tree().get_nodes_in_group(&"player")
		if not players.is_empty() and players[0] is Node3D:
			focus = (players[0] as Node3D).global_position
		ctx.cam_pos = focus
		ctx.cam_forward = Vector3.FORWARD

	ctx.flood_level = city.flood.level if city.flood != null else 0.0
	var heading := weather.heading
	heading.y = 0.0
	ctx.heading = heading.normalized() if heading.length_squared() > 1e-6 else Vector3.FORWARD
	var upwind := -ctx.heading
	ctx.upwind_dir = upwind.normalized()

	var sun_dir := Vector3.UP
	var moon_dir := Vector3.DOWN
	if is_instance_valid(city.sun):
		var sd := city.sun.global_basis.z
		if sd.length_squared() > 1e-6:
			sun_dir = sd.normalized()
	if is_instance_valid(city.moon):
		var md := city.moon.global_basis.z
		if md.length_squared() > 1e-6:
			moon_dir = md.normalized()
	ctx.sun_dir = sun_dir
	ctx.moon_dir = moon_dir
	ctx.light_dir = sun_dir if sun_dir.y >= moon_dir.y else moon_dir

	var env := city.environment
	if env != null:
		ctx.sky_luminance = clampf(env.ambient_light_color.get_luminance() * maxf(env.ambient_light_energy, 0.0), 0.16, 1.0)
		ctx.fog_color = env.fog_light_color
	ctx.fog_blend = clampf(_blended.fog_density_add / maxf(Weather.FOG, 0.0001), 0.0, 1.0)

	ctx.approach = _approach
	ctx.ramp = clampf(_approach, 0.0, 1.0) if clock.phase == RunClock.DAWN else weather.ramp()
	ctx.squall_phase = squall_phase
	ctx.squall_intensity = _squall_intensity
	ctx.altitude_visual = weather.body_strength_at(focus.y)
	ctx.altitude_force = weather.strength_at(focus.y)
	ctx.underwater = city.underwater != null and is_instance_valid(city.underwater) and city.underwater.is_underwater()
	if _shelter != null:
		_shelter.update(city, focus, ctx.heading, dt)
	ctx.shelter = _shelter
	return ctx


func _sync_pieces(ctx: WeatherContext) -> void:
	if _synced_tonight == weather.tonight:
		return
	for id: StringName in _pieces.keys():
		if not weather.tonight.has(id):
			_free_piece(id)
	var count := weather.tonight.size()
	for i in count:
		var id: StringName = weather.tonight[i]
		if _pieces.has(id):
			var existing: WeatherFrontPiece = _pieces[id]
			if is_instance_valid(existing):
				existing.slot_index = i
				existing.slot_count = count
				existing.rig = self
			continue
		var builder: Variant = FRONT_BUILDERS.get(id)
		if not (builder is Callable) or not (builder as Callable).is_valid():
			continue
		var made: Variant = (builder as Callable).call()
		if not (made is WeatherFrontPiece):
			continue
		var piece := made as WeatherFrontPiece
		piece.front_id = id
		piece.slot_index = i
		piece.slot_count = count
		piece.rig = self
		piece.name = id
		_pieces[id] = piece
		add_child(piece)
		piece.setup(ctx)
	_synced_tonight = weather.tonight.duplicate()


func _free_piece(id: StringName) -> void:
	var piece: Variant = _pieces.get(id)
	_pieces.erase(id)
	if not is_instance_valid(piece):
		return
	var node := piece as Node
	if node.get_parent() == self:
		remove_child(node)
	node.queue_free()


func _clear_pieces() -> void:
	for id: StringName in _pieces.keys():
		_free_piece(id)


func _update_breeze(ctx: WeatherContext) -> void:
	var from_midday := clock.phase == RunClock.DUSK or clock.phase == RunClock.NIGHT \
		or (clock.phase == RunClock.DAY and clock.phase_progress() >= 0.5)
	var active := from_midday and not weather.tonight.has(&"wind") and not ctx.underwater
	_breeze.update_state(ctx, 0.6 if active else 0.0, 5.5 if active else 0.0,
		0.55 if active else 0.0, Color(0.92, 0.96, 1.0), 0.55)


func _on_strike_warned(at: Vector3) -> void:
	for piece in _pieces.values():
		if is_instance_valid(piece):
			piece.on_strike_warned(at)


func _on_strike_resolved(at: Vector3) -> void:
	for piece in _pieces.values():
		if is_instance_valid(piece):
			piece.on_strike_resolved(at)
