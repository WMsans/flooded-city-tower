class_name AmbientClouds
extends Node3D
## Wide ring of stylized ambient cumulus clusters anchored to the camera at flood level.

const COUNT := 16
const RADIUS_MIN := 2650.0
const RADIUS_MAX := 2850.0
const HEIGHT_MIN := 480.0
const HEIGHT_MAX := 860.0
const RENDER_PRIORITY := -12

const CLOUD_SHADER := preload("res://game/look/weather/shaders/cloud_puff.gdshader")

const DAY_LIT := Color(1.0, 0.97, 0.90)
const DAY_MID := Color(0.82, 0.87, 0.95)
const DAY_SHADOW := Color(0.48, 0.58, 0.76)
const DAY_RIM := Color(1.0, 0.93, 0.70)
const DUSK_LIT := Color(1.0, 0.68, 0.42)
const DUSK_MID := Color(0.88, 0.62, 0.58)
const DUSK_SHADOW := Color(0.42, 0.36, 0.55)
const DUSK_RIM := Color(1.0, 0.60, 0.30)
const NIGHT_LIT := Color(0.90, 0.95, 1.0)
const NIGHT_MID := Color(0.56, 0.66, 0.86)
const NIGHT_SHADOW := Color(0.30, 0.38, 0.58)
const NIGHT_RIM := Color(0.74, 0.85, 1.0)

var _clouds: Array[Dictionary] = []
var _built := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = hash(["ambient_clouds", COUNT])
	for i in range(COUNT):
		var angle := TAU * float(i) / float(COUNT) + _rng.randf_range(-0.10, 0.10)
		var radius := _rng.randf_range(RADIUS_MIN, RADIUS_MAX)
		var height := _rng.randf_range(HEIGHT_MIN, HEIGHT_MAX)
		var width := _rng.randf_range(180.0, 290.0)
		var cloud_height := _rng.randf_range(62.0, 115.0)
		var lobes := _rng.randi_range(6, 9)
		var mesh := CloudMeshes.make_cumulus_cluster(i, lobes, width, cloud_height)
		var mat := ShaderMaterial.new()
		mat.shader = CLOUD_SHADER
		mat.render_priority = RENDER_PRIORITY
		var node := MeshInstance3D.new()
		node.name = "Cloud%d" % i
		node.mesh = mesh
		node.material_override = mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_clouds.append({
			node = node,
			mat = mat,
			angle = angle,
			radius = radius,
			height = height,
			base_scale = _rng.randf_range(0.90, 1.15),
			spin_speed = _rng.randf_range(-0.016, 0.016),
			wind_mul = _rng.randf_range(0.75, 1.30),
			opacity_mul = _rng.randf_range(0.86, 1.0),
			tint_mul = _rng.randf_range(0.94, 1.06),
			phase = _rng.randf() * TAU,
		})


## Updates ring anchor, drift, colors and overcast/clear response from the weather snapshot.
func update_state(ctx: WeatherContext, overcast: float, cloud_clear: float) -> void:
	if ctx == null:
		return
	if not _built:
		_build()
	if _clouds.is_empty():
		return

	var anchor := Vector3(ctx.cam_pos.x, ctx.flood_level, ctx.cam_pos.z)
	if is_inside_tree():
		global_position = anchor
	else:
		position = anchor

	var dt := clampf(ctx.dt, 0.0, 0.1)
	var over := clampf(overcast, 0.0, 1.0)
	var clear := clampf(cloud_clear, 0.0, 1.0)
	var wind_active := ctx.squall_phase == &"squall"
	var drift_speed := 8.0 + clampf(ctx.squall_intensity, 0.0, 1.5) * (38.0 if wind_active else 14.0)
	var heading := ctx.heading
	heading.y = 0.0
	if heading.length_squared() < 1e-6:
		heading = Vector3.FORWARD
	else:
		heading = heading.normalized()

	var pal := _palette(ctx)
	var lit: Color = pal[0]
	var mid: Color = pal[1]
	var shadow: Color = pal[2]
	var rim: Color = pal[3]

	var opacity := clampf((1.0 - clear * 0.92) * (0.86 + 0.14 * over), 0.0, 1.0)
	var puff_xz := 1.0 + 0.12 * over - 0.22 * clear
	var puff_y := 1.0 + 0.16 * over - 0.35 * clear

	for c in _clouds:
		var angle: float = c.angle
		var radius: float = c.radius
		var radial := Vector3(sin(angle), 0.0, cos(angle))
		var tangent := Vector3(radial.z, 0.0, -radial.x)
		var along := tangent.dot(heading)
		angle += (along / maxf(radius, 1.0)) * drift_speed * float(c.wind_mul) * dt
		c.angle = angle

		var node: MeshInstance3D = c.node
		var local_dir := Vector3(sin(angle), 0.0, cos(angle))
		node.position = local_dir * radius + Vector3.UP * float(c.height)
		var puff := float(c.base_scale)
		node.scale = Vector3(puff * puff_xz, puff * puff_y, puff * puff_xz)
		node.rotation.y = float(c.phase) + ctx.time * float(c.spin_speed)

		var cloud_opacity := clampf(opacity * float(c.opacity_mul), 0.0, 1.0)
		node.visible = cloud_opacity >= 0.25
		if not node.visible:
			continue

		var mat: ShaderMaterial = c.mat
		var tm := Color(float(c.tint_mul), float(c.tint_mul), float(c.tint_mul))
		mat.set_shader_parameter(&"lit_color", lit * tm)
		mat.set_shader_parameter(&"mid_color", mid * tm)
		mat.set_shader_parameter(&"shadow_color", shadow * tm)
		mat.set_shader_parameter(&"rim_color", rim * tm)
		mat.set_shader_parameter(&"light_dir", ctx.light_dir)
		mat.set_shader_parameter(&"sky_luminance", ctx.sky_luminance)
		mat.set_shader_parameter(&"overcast", over)
		mat.set_shader_parameter(&"opacity", cloud_opacity)
		mat.set_shader_parameter(&"fog_color", ctx.fog_color)
		mat.set_shader_parameter(&"fog_blend", ctx.fog_blend)


func _palette(ctx: WeatherContext) -> Array[Color]:
	var day_k := smoothstep(0.08, 0.38, ctx.sun_dir.y)
	var night_k := smoothstep(0.05, 0.30, ctx.moon_dir.y) * (1.0 - day_k)
	var dusk_k := clampf(1.0 - day_k - night_k, 0.0, 1.0)
	var out: Array[Color] = []
	for pair in [
		[DAY_LIT, DUSK_LIT, NIGHT_LIT],
		[DAY_MID, DUSK_MID, NIGHT_MID],
		[DAY_SHADOW, DUSK_SHADOW, NIGHT_SHADOW],
		[DAY_RIM, DUSK_RIM, NIGHT_RIM],
	]:
		var col: Color = (pair[0] as Color) * day_k + (pair[1] as Color) * dusk_k + (pair[2] as Color) * night_k
		out.append(col.lerp(ctx.fog_color, 0.12))
	return out
