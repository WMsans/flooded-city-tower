class_name VoxelFlames
extends GPUParticles3D
## One flame emitter (plus a pooled BotW-style rising smoke emitter) for burning cells around the camera.
## `world.get_burning_points` samples them ten times a second; flames emit per point while `FireSmoke`
## spatially thins points into 1.2 m cells on a 0.22 s cadence so large fires stay airy without overdraw.
##
## `emitting` stays off: it would also spray a stream of particles at the node itself. Manual emission is in
## world space (`local_coords` off), so a burning point is passed as it is; only the culling box is node-local.

const SAMPLE_SECONDS := 0.1 ## ten samples a second for flames
const REACH := 24.0 ## metres around the camera to look for fire
const MAX_POINTS := 96 ## burning cells sampled per tick; the node's `amount` covers a few ticks of them

const SMOKE_SAMPLE_SECONDS := 0.24 ## smoke emission cadence (reuses flame query; bounded within SMOKE_AMOUNT)
const SMOKE_CELL := 1.2 ## metres per deduplication cell
const SMOKE_MAX_PER_TICK := 12 ## hard cap per tick so dense fires stay translucent
const SMOKE_AMOUNT := 192
const SMOKE_LIFETIME := 3.8

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const TEX_BILLOW_SOFT := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const TEX_WISP_A := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const TEX_CURL := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")

@export var world: VoxelWorld
@export var camera: Camera3D
@export var atmosphere: AtmosphereDirector

var _clock := 0.0
var _smoke_clock := 0.0
var _smoke: GPUParticles3D
var _smoke_mat: ShaderMaterial


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_build_smoke_pool()


func _process(dt: float) -> void:
	if world == null or camera == null:
		return
	_clock += dt
	_smoke_clock += dt
	if _clock < SAMPLE_SECONDS:
		return
	_clock = 0.0
	var at := camera.global_position
	var box := AABB(at - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	visibility_aabb = AABB(to_local(box.position), box.size) # the camera roams; keep the culling box on it
	var pts := world.get_burning_points(box, MAX_POINTS)
	for p in pts:
		var lift := randf_range(1.2, 2.2)
		emit_particle(Transform3D(Basis(), p), Vector3(randf_range(-0.4, 0.4), lift, randf_range(-0.4, 0.4)),
				Color(1.0, randf_range(0.35, 0.7), 0.1), Color(1, 1, 1, 1),
				EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY | EMIT_FLAG_COLOR)

	if _smoke != null and _smoke_clock >= SMOKE_SAMPLE_SECONDS:
		_smoke_clock = 0.0
		_smoke.visibility_aabb = visibility_aabb
		_emit_smoke_tick(pts)


func _build_smoke_pool() -> void:
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = MIST_SHADER
	_smoke_mat.render_priority = 2
	_smoke_mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	_smoke_mat.set_shader_parameter(&"envelope_power", 1.40)
	_smoke_mat.set_shader_parameter(&"noise_tex", TEX_BILLOW_SOFT)
	_smoke_mat.set_shader_parameter(&"detail_tex", TEX_WISP_A)
	_smoke_mat.set_shader_parameter(&"curl_tex", TEX_CURL)
	_smoke_mat.set_shader_parameter(&"noise_scale", 1.45)
	_smoke_mat.set_shader_parameter(&"scroll_speed", Vector2(0.02, -0.12))
	_smoke_mat.set_shader_parameter(&"detail_scale", 1.10)
	_smoke_mat.set_shader_parameter(&"detail_scroll", Vector2(-0.015, -0.075))
	_smoke_mat.set_shader_parameter(&"curl_scroll", Vector2(0.018, -0.055))
	_smoke_mat.set_shader_parameter(&"warp_strength", 0.11)
	_smoke_mat.set_shader_parameter(&"base_color", Color(0.54, 0.56, 0.50))
	_smoke_mat.set_shader_parameter(&"lit_color", Color(0.84, 0.85, 0.76))
	_smoke_mat.set_shader_parameter(&"rim_color", Color(1.0, 0.95, 0.84))
	_smoke_mat.set_shader_parameter(&"rim_strength", 0.24)
	_smoke_mat.set_shader_parameter(&"sun_lit_weight", 0.62)
	_smoke_mat.set_shader_parameter(&"backscatter_strength", 0.26)
	_smoke_mat.set_shader_parameter(&"opacity", 0.84)
	_smoke_mat.set_shader_parameter(&"fog_strength", 0.72)
	_smoke_mat.set_shader_parameter(&"use_instance_custom", 0.0)
	_smoke_mat.set_shader_parameter(&"use_shelter", 0.0)
	_smoke_mat.set_shader_parameter(&"erode_amount", 0.02)
	_smoke_mat.set_shader_parameter(&"erode_strength", 0.36)
	_smoke_mat.set_shader_parameter(&"erode_softness", 0.40)
	_smoke_mat.set_shader_parameter(&"soft_fade_dist", 1.2)
	_smoke_mat.set_shader_parameter(&"near_fade_start", 0.6)
	_smoke_mat.set_shader_parameter(&"near_fade_end", 2.0)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = _smoke_mat

	var proc := ParticleProcessMaterial.new()
	proc.gravity = Vector3(0.0, 0.35, 0.0)
	proc.damping_min = 0.35
	proc.damping_max = 0.70
	proc.angle_min = -180.0
	proc.angle_max = 180.0
	proc.scale_min = 1.05
	proc.scale_max = 1.55
	proc.scale_curve = _make_smoke_scale_curve()
	proc.color_ramp = _make_smoke_color_ramp()
	proc.turbulence_enabled = true
	proc.turbulence_noise_strength = 0.65
	proc.turbulence_noise_scale = 2.2
	proc.turbulence_influence_min = 0.20
	proc.turbulence_influence_max = 0.55

	_smoke = GPUParticles3D.new()
	_smoke.name = &"FireSmoke"
	_smoke.emitting = false
	_smoke.amount = SMOKE_AMOUNT
	_smoke.lifetime = SMOKE_LIFETIME
	_smoke.local_coords = false
	_smoke.process_material = proc
	_smoke.draw_pass_1 = quad
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)


func _emit_smoke_tick(pts: PackedVector3Array) -> void:
	var wind_drift := Vector3.ZERO
	var flood_y := -1000000.0
	var base_col := Color(0.54, 0.56, 0.50)
	var lit_col := Color(0.84, 0.85, 0.76)
	var rim_col := Color(1.0, 0.94, 0.82)

	if atmosphere != null and atmosphere.state != null:
		var s := atmosphere.state
		flood_y = s.flood_level - 0.1
		var wxz := Vector3(s.wind_dir.x, 0.0, s.wind_dir.z)
		if wxz.length_squared() > 1e-6:
			wxz = wxz.normalized()
		wind_drift = wxz * clampf(maxf(s.wind_speed, 0.0) * 0.22, 0.0, 3.8)
		var sun_up := clampf(s.sun_dir.y * 2.5 + 0.18, 0.0, 1.0)
		var daylight := clampf(s.ambient_energy * 0.42 + s.sun_energy * 0.45 * sun_up, 0.14, 1.15)
		var day_tint := s.ambient_color.lerp(s.sun_color, sun_up * 0.55)
		base_col = base_col.lerp(day_tint, 0.30) * lerpf(0.26, 1.02, clampf(daylight, 0.0, 1.0))
		lit_col = lit_col.lerp(day_tint, 0.28) * lerpf(0.30, 1.04, clampf(daylight, 0.0, 1.0))
		rim_col = s.cloud0_rim.lerp(s.sun_color, 0.45 * sun_up) * clampf(daylight, 0.16, 1.15)

	if _smoke_mat != null:
		_smoke_mat.set_shader_parameter(&"flood_y", flood_y)
		_smoke_mat.set_shader_parameter(&"base_color", base_col)
		_smoke_mat.set_shader_parameter(&"lit_color", lit_col)
		_smoke_mat.set_shader_parameter(&"rim_color", rim_col)

	if pts.is_empty():
		return

	var seen_cells: Dictionary = {}
	var emitted := 0
	for p in pts:
		var cell := Vector3i(floori(p.x / SMOKE_CELL), floori(p.y / SMOKE_CELL), floori(p.z / SMOKE_CELL))
		if seen_cells.has(cell):
			continue
		seen_cells[cell] = true
		var spawn_pos := p + Vector3(randf_range(-0.18, 0.18), 0.5, randf_range(-0.18, 0.18))
		var vel := Vector3(randf_range(-0.28, 0.28), randf_range(2.0, 3.2), randf_range(-0.28, 0.28)) + wind_drift
		_smoke.emit_particle(Transform3D(Basis(), spawn_pos), vel, Color.WHITE, Color.WHITE,
				EMIT_FLAG_POSITION | EMIT_FLAG_VELOCITY)
		emitted += 1
		if emitted >= SMOKE_MAX_PER_TICK:
			break


static func _make_smoke_scale_curve() -> CurveTexture:
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = 3.3
	c.add_point(Vector2(0.0, 0.75))
	c.add_point(Vector2(0.45, 1.90))
	c.add_point(Vector2(1.0, 3.10))
	var tex := CurveTexture.new()
	tex.curve = c
	return tex


static func _make_smoke_color_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(0.24, 0.20, 0.17, 0.0))
	g.add_point(0.10, Color(0.32, 0.28, 0.25, 0.96))
	g.add_point(0.40, Color(0.68, 0.69, 0.62, 0.84))
	g.add_point(0.76, Color(0.74, 0.76, 0.70, 0.48))
	g.set_color(g.get_point_count() - 1, Color(0.74, 0.76, 0.72, 0.0))
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex
