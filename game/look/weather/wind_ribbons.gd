class_name WindRibbons
extends Node3D
## Pooled Wind Waker curl ribbons: either huge sweeping sky ribbons or crisp local gusts.

const RIBBON_SHADER := preload("res://game/look/weather/shaders/wind_ribbon.gdshader")

const SKY_LENGTH_RANGE := Vector2(380.0, 620.0)
const SKY_WIDTH_RANGE := Vector2(18.0, 32.0)
const LOCAL_LENGTH_RANGE := Vector2(7.0, 15.0)
const LOCAL_WIDTH_RANGE := Vector2(0.22, 0.42)
const LOCAL_FLUTTER := deg_to_rad(12.0)
const LOCAL_LIFETIME := Vector2(0.7, 1.4)
const SKY_LIFETIME := Vector2(9.0, 14.0)
const SKY_HEIGHT := Vector2(160.0, 680.0)

@export var sky_mode := false

var _max_count := 0
var _length := 12.0
var _width := 0.45
var _radius := 26.0
var _render_prio := 2
var _wave_amp := 0.35
var _wave_freq := 8.0
var _ribbons: Array[Dictionary] = []
var _spawn_accum := 0.0
var _seeded := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_process(false)


func configure(max_count: int, length: float, width: float, radius: float, render_prio: int) -> void:
	_max_count = maxi(max_count, 0)
	_length = length
	_width = width
	_radius = radius
	_render_prio = render_prio
	_spawn_accum = 0.0
	_seeded = false
	_clear_pool()
	_rng.seed = hash(["wind_ribbons", sky_mode, _max_count, length, width, radius])
	_wave_amp = clampf(width * (0.45 if sky_mode else 0.9), 4.0, 16.0) if sky_mode else clampf(width * 0.9, 0.12, 0.6)
	_wave_freq = 5.5 if sky_mode else 8.0
	for i in range(_max_count):
		var l := _draw_length(length)
		var w := _draw_width(width)
		var segs := 48 if sky_mode else 28
		var mat := ShaderMaterial.new()
		mat.shader = RIBBON_SHADER
		mat.render_priority = _render_prio
		var node := MeshInstance3D.new()
		node.name = "Ribbon%d" % i
		node.mesh = CloudMeshes.make_wind_ribbon(l, w, segs)
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_ribbons.append({
			node = node,
			mat = mat,
			active = false,
			age = 0.0,
			life = 1.0,
			pos = Vector3.ZERO,
			angle = 0.0,
			yaw = 0.0,
			pitch = 0.0,
			phase = 0.0,
			curl_mul = 1.0,
			amp_mul = 1.0,
			freq_mul = 1.0,
			opacity_mul = 1.0,
		})


## Advances active ribbons, spawns at `rate` per second, and pushes shader state.
func update_state(ctx: WeatherContext, rate: float, speed: float, opacity: float, tint: Color, curl_strength: float,
		slot_dir := Vector3.ZERO) -> void:
	if ctx == null or _ribbons.is_empty():
		return
	var dt := clampf(ctx.dt, 0.0, 0.1)
	var heading := ctx.heading
	if heading.length_squared() < 1e-6:
		heading = Vector3.FORWARD
	else:
		heading = heading.normalized()
	var anchor := Vector3(ctx.cam_pos.x, ctx.flood_level, ctx.cam_pos.z)
	if sky_mode:
		if is_inside_tree():
			global_position = anchor
		else:
			position = anchor

	var fog_blend := clampf(ctx.fog_blend, 0.0, 1.0)
	var local_fade := 1.0
	if not sky_mode and ctx.shelter != null:
		local_fade = 1.0 - clampf(ctx.shelter.wind_cover, 0.0, 1.0) * 0.85
	var effective_opacity := clampf(opacity, 0.0, 2.0) * local_fade

	if not _seeded:
		_seeded = true
		var avg_life := (SKY_LIFETIME.x + SKY_LIFETIME.y) * 0.5 if sky_mode else (LOCAL_LIFETIME.x + LOCAL_LIFETIME.y) * 0.5
		var initial := clampi(roundi(rate * avg_life), 0, _max_count)
		for _i in range(initial):
			if _spawn(ctx, heading, slot_dir):
				var age_frac := _rng.randf_range(0.05, 0.85)
				for r in _ribbons:
					if r.active and r.age == 0.0:
						r.age = float(r.life) * age_frac
						break

	_spawn_accum += maxf(rate, 0.0) * dt
	while _spawn_accum >= 1.0:
		_spawn_accum -= 1.0
		if not _spawn(ctx, heading, slot_dir):
			_spawn_accum = minf(_spawn_accum, 1.0)
			break

	for r in _ribbons:
		if not r.active:
			continue
		r.age = float(r.age) + dt
		if float(r.age) >= float(r.life):
			r.active = false
			(r.node as MeshInstance3D).visible = false
			continue

		var pos: Vector3 = r.pos
		if sky_mode:
			var a := float(r.angle)
			var radial := Vector3(sin(a), 0.0, cos(a))
			var tangent := Vector3(radial.z, 0.0, -radial.x)
			a += (tangent.dot(heading) / maxf(_radius, 1.0)) * speed * dt
			r.angle = a
			pos = Vector3(sin(a) * _radius, pos.y, cos(a) * _radius)
			r.pos = pos
		else:
			pos += heading * speed * dt
			r.pos = pos

		var node: MeshInstance3D = r.node
		var world_pos := anchor + pos if sky_mode else pos
		var basis := _ribbon_basis(ctx, heading, r)
		if node.is_inside_tree():
			node.global_position = world_pos
			node.global_basis = basis
		else:
			node.position = world_pos
			node.basis = basis
		node.visible = true

		var mat: ShaderMaterial = r.mat
		var progress := clampf(float(r.age) / maxf(float(r.life), 0.001), 0.0, 1.0)
		mat.set_shader_parameter(&"ribbon_color", tint)
		mat.set_shader_parameter(&"progress", progress)
		mat.set_shader_parameter(&"curl_strength", curl_strength * float(r.curl_mul))
		mat.set_shader_parameter(&"wave_amp", _wave_amp * float(r.amp_mul))
		mat.set_shader_parameter(&"wave_freq", _wave_freq * float(r.freq_mul))
		mat.set_shader_parameter(&"opacity", effective_opacity * float(r.opacity_mul))
		mat.set_shader_parameter(&"flood_y", ctx.flood_level)
		mat.set_shader_parameter(&"clip_waterline", 0.0 if sky_mode else 1.0)
		mat.set_shader_parameter(&"fog_color", ctx.fog_color)
		mat.set_shader_parameter(&"fog_blend", fog_blend)


func _spawn(ctx: WeatherContext, heading: Vector3, slot_dir := Vector3.ZERO) -> bool:
	var r: Dictionary = {}
	for entry in _ribbons:
		if not entry.active:
			r = entry
			break
	if r.is_empty():
		return false

	if sky_mode:
		var upwind := slot_dir if slot_dir.length_squared() > 1e-6 else -heading
		upwind.y = 0.0
		if upwind.length_squared() < 1e-6:
			upwind = Vector3.BACK
		var centre := atan2(upwind.x, upwind.z)
		var angle := centre + _rng.randf_range(-deg_to_rad(52.0), deg_to_rad(52.0))
		r.angle = angle
		r.pos = Vector3(sin(angle) * _radius, _rng.randf_range(SKY_HEIGHT.x, SKY_HEIGHT.y), cos(angle) * _radius)
		r.life = _rng.randf_range(SKY_LIFETIME.x, SKY_LIFETIME.y)
		r.yaw = 0.0
		r.pitch = 0.0
	else:
		var angle := _rng.randf() * TAU
		var dist := sqrt(_rng.randf()) * _radius
		var y := ctx.cam_pos.y + _rng.randf_range(-8.0, 12.0)
		var pos := Vector3(
			ctx.cam_pos.x + sin(angle) * dist,
			maxf(y, ctx.flood_level + 0.3),
			ctx.cam_pos.z + cos(angle) * dist)
		if ctx.shelter != null and ctx.city != null and ctx.city.world != null:
			if ctx.shelter.is_point_sheltered_wind(ctx.city, pos, ctx.heading):
				return false
		r.pos = pos
		r.life = _rng.randf_range(LOCAL_LIFETIME.x, LOCAL_LIFETIME.y)
		r.yaw = _rng.randf_range(-LOCAL_FLUTTER, LOCAL_FLUTTER)
		r.pitch = _rng.randf_range(-LOCAL_FLUTTER, LOCAL_FLUTTER)

	r.age = 0.0
	r.phase = _rng.randf() * TAU
	r.curl_mul = _rng.randf_range(0.75, 1.25)
	r.amp_mul = _rng.randf_range(0.80, 1.20)
	r.freq_mul = _rng.randf_range(0.85, 1.15)
	r.opacity_mul = _rng.randf_range(0.88, 1.0)
	r.active = true
	(r.node as MeshInstance3D).visible = true
	return true


func _ribbon_basis(ctx: WeatherContext, heading: Vector3, r: Dictionary) -> Basis:
	if sky_mode:
		return Basis.looking_at(heading, Vector3.UP)
	var wobble := sin(ctx.time * 2.7 + float(r.phase)) * deg_to_rad(3.0)
	var yaw := clampf(float(r.yaw) + wobble, -LOCAL_FLUTTER, LOCAL_FLUTTER)
	var pitch := clampf(float(r.pitch) + wobble * 0.7, -LOCAL_FLUTTER, LOCAL_FLUTTER)
	var dir := heading.rotated(Vector3.UP, yaw)
	var right := dir.cross(Vector3.UP)
	if right.length_squared() > 1e-6:
		dir = dir.rotated(right.normalized(), pitch)
	return Basis.looking_at(dir, Vector3.UP)


func _draw_length(base: float) -> float:
	var ranged := SKY_LENGTH_RANGE if sky_mode else LOCAL_LENGTH_RANGE
	return clampf(base * _rng.randf_range(0.85, 1.15), ranged.x, ranged.y)


func _draw_width(base: float) -> float:
	var ranged := SKY_WIDTH_RANGE if sky_mode else LOCAL_WIDTH_RANGE
	return clampf(base * _rng.randf_range(0.85, 1.15), ranged.x, ranged.y)


func _clear_pool() -> void:
	for r in _ribbons:
		var node: MeshInstance3D = r.node
		if is_instance_valid(node):
			if node.get_parent() == self:
				remove_child(node)
			node.queue_free()
	_ribbons.clear()
