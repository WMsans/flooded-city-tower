class_name DebrisVfx
extends RefCounted
## Lightweight shared falling-debris visuals consumed by StormDebris.
## Uses soft feathered shadow_disc.png telegraphs, scene-lit rubble shards, and BotW-style airy dust impact bursts.

const MIST_SHADER := preload("res://game/look/atmosphere/shaders/soft_mist.gdshader")
const STREAK_SHADER := preload("res://game/look/atmosphere/shaders/soft_streak.gdshader")
const SHADOW_TEX := preload("res://game/look/atmosphere/textures/shadow_disc.png")
const BILLOW_TEX := preload("res://game/look/atmosphere/textures/billow_noise_soft.png")
const WISP_TEX_NOISE := preload("res://game/look/atmosphere/textures/wisp_noise_a.png")
const CURL_TEX := preload("res://game/look/atmosphere/textures/smoke_curl_normal.png")
const DUST_TEX := preload("res://game/look/atmosphere/textures/dust_mote.png")
const WISP_TEX := preload("res://game/look/atmosphere/textures/wind_wisp.png")

const TELEGRAPH_SIZE := 1.65
const BURST_LIFE := 0.95

const SHADOW_SHADER_CODE := """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

uniform sampler2D disc_tex : source_color, filter_linear, repeat_disable;
uniform float progress = 0.0;
uniform float flood_y = -1000000.0;
uniform vec3 shadow_color : source_color = vec3(0.05, 0.04, 0.05);

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (v_world_pos.y < flood_y) {
		discard;
	}
	float p = clamp(progress, 0.0, 1.0);
	float d = texture(disc_tex, UV).a;
	float r = length(UV * 2.0 - 1.0);
	float core = (1.0 - smoothstep(0.0, 0.62, r)) * smoothstep(0.45, 1.0, p) * 0.28;
	float alpha = clamp(d * mix(0.18, 0.72, p * p) + core, 0.0, 0.82);
	if (alpha < 0.008) {
		discard;
	}
	vec3 col = atmo_apply_fog(shadow_color, v_world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = col;
	ALPHA = alpha;
}
"""

static var _shadow_shader: Shader
static var _smoke_ramp: GradientTexture1D
static var _smoke_scale: CurveTexture
static var _spark_ramp: GradientTexture1D


## Soft feathered dark expanding ground shadow telegraph (no hard neon rings).
static func make_telegraph_ring(flood_y: float) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = &"DebrisTelegraph"
	var quad := PlaneMesh.new()
	quad.size = Vector2(TELEGRAPH_SIZE, TELEGRAPH_SIZE)
	var mat := ShaderMaterial.new()
	mat.shader = _get_shadow_shader()
	mat.render_priority = 2
	mat.set_shader_parameter(&"disc_tex", SHADOW_TEX)
	mat.set_shader_parameter(&"progress", 0.0)
	mat.set_shader_parameter(&"flood_y", flood_y)
	ring.mesh = quad
	ring.material_override = mat
	ring.scale = Vector3.ONE * 0.65
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring


static func update_telegraph_ring(ring: MeshInstance3D, progress: float, flood_y: float) -> void:
	if ring == null or not is_instance_valid(ring):
		return
	var p := clampf(progress, 0.0, 1.0)
	var mat := ring.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"progress", p)
		mat.set_shader_parameter(&"flood_y", flood_y)
	var s := lerpf(0.65, 1.38, p * (2.0 - p))
	ring.scale = Vector3(s, 1.0, s)


## Orthonormal basis with local +Y aligned to `normal`.
static func orient_to_normal(node: Node3D, normal: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var basis: Basis
	if n.dot(Vector3.UP) < -0.999:
		basis = Basis(Vector3.RIGHT, PI)
	else:
		basis = Basis(Quaternion(Vector3.UP, n))
	if node.is_inside_tree():
		node.global_basis = basis
	else:
		node.transform.basis = basis


## Faceted dark rubble/concrete/steel chunk tinted to pick up scene lighting, with a soft motion wisp.
static func make_debris_chunk(rng: RandomNumberGenerator) -> MeshInstance3D:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = Time.get_ticks_usec()
	var chunk := MeshInstance3D.new()
	chunk.name = &"DebrisPiece"
	chunk.mesh = _make_shard_mesh(rng)
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var mat := StandardMaterial3D.new()
	mat.roughness = 0.92
	mat.metallic = 0.08
	match rng.randi_range(0, 2):
		0:
			mat.albedo_color = Color(0.28, 0.25, 0.23)
		1:
			mat.albedo_color = Color(0.20, 0.22, 0.25)
			mat.metallic = 0.35
			mat.roughness = 0.72
		_:
			mat.albedo_color = Color(0.30, 0.21, 0.16)
	chunk.material_override = mat

	var tail := MeshInstance3D.new()
	tail.name = &"MotionTail"
	var tail_quad := QuadMesh.new()
	tail_quad.size = Vector2(1.0, 1.0)
	# Shift vertices in billboard space [~0, +1] along +Y so the tail stays straight
	# above the chunk origin even while StormDebris rotates the parent chunk locally.
	tail_quad.center_offset = Vector3(0.0, 0.48, 0.0)
	var tail_mat := ShaderMaterial.new()
	tail_mat.shader = STREAK_SHADER
	tail_mat.render_priority = 2
	tail_mat.set_shader_parameter(&"streak_tex", WISP_TEX)
	tail_mat.set_shader_parameter(&"swap_uv", 1.0)
	tail_mat.set_shader_parameter(&"fall_dir", Vector3.UP)
	tail_mat.set_shader_parameter(&"streak_width", 0.36)
	tail_mat.set_shader_parameter(&"streak_length", 1.55)
	tail_mat.set_shader_parameter(&"streak_color", Color(0.26, 0.22, 0.19))
	tail_mat.set_shader_parameter(&"opacity", 0.42)
	tail_mat.set_shader_parameter(&"use_shelter", 0.0)
	tail.mesh = tail_quad
	tail.material_override = tail_mat
	tail.position = Vector3.ZERO
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(tail)
	return chunk


## Self-freeing BotW-style airy dust cloud + warm spark burst on impact.
static func spawn_impact_burst(parent: Node3D, at: Vector3, normal: Vector3) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if DisplayServer.get_name() == "headless":
		return
	if not parent.is_inside_tree():
		return

	var n := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var root := Node3D.new()
	root.name = &"DebrisImpactBurst"
	parent.add_child(root)
	root.global_position = at + n * 0.12
	root.reset_physics_interpolation()

	# Soft airy dust/smoke cloud.
	var smoke_mat := ShaderMaterial.new()
	smoke_mat.shader = MIST_SHADER
	smoke_mat.render_priority = 2
	smoke_mat.set_shader_parameter(&"use_gaussian_envelope", 1.0)
	smoke_mat.set_shader_parameter(&"envelope_power", 1.50)
	smoke_mat.set_shader_parameter(&"noise_tex", BILLOW_TEX)
	smoke_mat.set_shader_parameter(&"detail_tex", WISP_TEX_NOISE)
	smoke_mat.set_shader_parameter(&"curl_tex", CURL_TEX)
	smoke_mat.set_shader_parameter(&"warp_strength", 0.09)
	smoke_mat.set_shader_parameter(&"use_instance_custom", 0.0)
	smoke_mat.set_shader_parameter(&"use_shelter", 0.0)
	smoke_mat.set_shader_parameter(&"base_color", Color(0.34, 0.30, 0.26))
	smoke_mat.set_shader_parameter(&"lit_color", Color(0.70, 0.63, 0.52))
	smoke_mat.set_shader_parameter(&"rim_color", Color(0.86, 0.76, 0.60))
	smoke_mat.set_shader_parameter(&"rim_strength", 0.24)
	smoke_mat.set_shader_parameter(&"opacity", 0.74)
	smoke_mat.set_shader_parameter(&"erode_amount", 0.02)
	smoke_mat.set_shader_parameter(&"erode_strength", 0.38)
	smoke_mat.set_shader_parameter(&"erode_softness", 0.38)
	smoke_mat.set_shader_parameter(&"soft_fade_dist", 1.5)
	smoke_mat.set_shader_parameter(&"near_fade_start", 0.4)
	smoke_mat.set_shader_parameter(&"near_fade_end", 1.4)

	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.0, 1.0)
	smoke_quad.material = smoke_mat

	var smoke_proc := ParticleProcessMaterial.new()
	smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_proc.emission_sphere_radius = 0.28
	smoke_proc.direction = n
	smoke_proc.spread = 72.0
	smoke_proc.initial_velocity_min = 1.4
	smoke_proc.initial_velocity_max = 3.8
	smoke_proc.gravity = Vector3(0.0, 0.8, 0.0)
	smoke_proc.damping_min = 3.0
	smoke_proc.damping_max = 5.0
	smoke_proc.angle_min = -180.0
	smoke_proc.angle_max = 180.0
	smoke_proc.scale_min = 0.95
	smoke_proc.scale_max = 1.65
	smoke_proc.scale_curve = _get_smoke_scale()
	smoke_proc.color_ramp = _get_smoke_ramp()
	smoke_proc.turbulence_enabled = true
	smoke_proc.turbulence_noise_strength = 0.55
	smoke_proc.turbulence_noise_scale = 2.6

	var smoke := GPUParticles3D.new()
	smoke.name = &"SmokePuffs"
	smoke.amount = 14
	smoke.lifetime = 0.78
	smoke.one_shot = true
	smoke.explosiveness = 0.95
	smoke.local_coords = false
	smoke.process_material = smoke_proc
	smoke.draw_pass_1 = smoke_quad
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smoke)
	smoke.emitting = true

	# Warm grit/spark flecks.
	var spark_mat := ShaderMaterial.new()
	spark_mat.shader = STREAK_SHADER
	spark_mat.render_priority = 3
	spark_mat.set_shader_parameter(&"streak_tex", DUST_TEX)
	spark_mat.set_shader_parameter(&"fall_dir", n)
	spark_mat.set_shader_parameter(&"streak_width", 0.16)
	spark_mat.set_shader_parameter(&"streak_length", 0.22)
	spark_mat.set_shader_parameter(&"streak_color", Color(1.0, 0.78, 0.42))
	spark_mat.set_shader_parameter(&"rim_color", Color(1.0, 0.94, 0.76))
	spark_mat.set_shader_parameter(&"rim_mix", 0.35)
	spark_mat.set_shader_parameter(&"opacity", 0.9)
	spark_mat.set_shader_parameter(&"use_shelter", 0.0)
	spark_mat.set_shader_parameter(&"near_fade_start", 0.2)
	spark_mat.set_shader_parameter(&"near_fade_end", 0.8)

	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(1.0, 1.0)
	spark_quad.material = spark_mat

	var spark_proc := ParticleProcessMaterial.new()
	spark_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	spark_proc.emission_sphere_radius = 0.18
	spark_proc.direction = n
	spark_proc.spread = 68.0
	spark_proc.initial_velocity_min = 3.0
	spark_proc.initial_velocity_max = 7.2
	spark_proc.gravity = Vector3(0.0, -14.0, 0.0)
	spark_proc.damping_min = 1.5
	spark_proc.damping_max = 3.0
	spark_proc.scale_min = 0.65
	spark_proc.scale_max = 1.3
	spark_proc.color_ramp = _get_spark_ramp()

	var sparks := GPUParticles3D.new()
	sparks.name = &"Sparks"
	sparks.amount = 14
	sparks.lifetime = 0.46
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.local_coords = false
	sparks.process_material = spark_proc
	sparks.draw_pass_1 = spark_quad
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sparks)
	sparks.emitting = true

	var tree := parent.get_tree()
	if tree != null:
		tree.create_timer(BURST_LIFE).timeout.connect(root.queue_free)


static func _get_shadow_shader() -> Shader:
	if _shadow_shader == null:
		_shadow_shader = Shader.new()
		_shadow_shader.code = SHADOW_SHADER_CODE
	return _shadow_shader


static func _get_smoke_ramp() -> GradientTexture1D:
	if _smoke_ramp == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.94, 0.86, 0.0))
		g.add_point(0.14, Color(1.0, 0.95, 0.88, 0.95))
		g.add_point(0.55, Color(0.88, 0.84, 0.78, 0.65))
		g.set_color(g.get_point_count() - 1, Color(0.76, 0.74, 0.72, 0.0))
		_smoke_ramp = GradientTexture1D.new()
		_smoke_ramp.gradient = g
	return _smoke_ramp


static func _get_smoke_scale() -> CurveTexture:
	if _smoke_scale == null:
		var c := Curve.new()
		c.min_value = 0.0
		c.max_value = 2.3
		c.add_point(Vector2(0.0, 0.70))
		c.add_point(Vector2(0.45, 1.50))
		c.add_point(Vector2(1.0, 2.10))
		_smoke_scale = CurveTexture.new()
		_smoke_scale.curve = c
	return _smoke_scale


static func _get_spark_ramp() -> GradientTexture1D:
	if _spark_ramp == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.96, 0.78, 1.0))
		g.add_point(0.45, Color(1.0, 0.68, 0.30, 0.85))
		g.set_color(g.get_point_count() - 1, Color(0.8, 0.35, 0.15, 0.0))
		_spark_ramp = GradientTexture1D.new()
		_spark_ramp.gradient = g
	return _spark_ramp


static func _make_shard_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var sides := rng.randi_range(5, 7)
	var rx := rng.randf_range(0.24, 0.46)
	var rz := rng.randf_range(0.22, 0.42)
	var ry := rng.randf_range(0.24, 0.48)
	if rng.randf() < 0.35:
		rx *= 1.55
		ry *= 1.25
		rz *= 0.65
	var top := Vector3(rng.randf_range(-0.14, 0.14) * rx, ry * rng.randf_range(0.85, 1.05), rng.randf_range(-0.14, 0.14) * rz)
	var bottom := Vector3(rng.randf_range(-0.14, 0.14) * rx, -ry * rng.randf_range(0.75, 1.0), rng.randf_range(-0.14, 0.14) * rz)
	var ring: Array[Vector3] = []
	for i in sides:
		var ang := TAU * float(i) / float(sides) + rng.randf_range(-0.16, 0.16)
		var rr := rng.randf_range(0.72, 1.14)
		ring.append(Vector3(cos(ang) * rx * rr, rng.randf_range(-0.16, 0.16) * ry, sin(ang) * rz * rr))
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var indices: Array[int] = []
	for i in sides:
		var j := (i + 1) % sides
		_append_flat_tri(verts, normals, uvs, indices, top, ring[i], ring[j])
		_append_flat_tri(verts, normals, uvs, indices, bottom, ring[j], ring[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(verts)
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(normals)
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uvs)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(indices)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _append_flat_tri(verts: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2],
		indices: Array[int], p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	var n := (p2 - p0).cross(p1 - p0)
	if n.length_squared() < 1e-10:
		return
	var centroid := (p0 + p1 + p2) / 3.0
	if n.dot(centroid) < 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
		n = -n
	n = n.normalized()
	var base := verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	uvs.append(Vector2(0.5, 1.0))
	uvs.append(Vector2(0.5, 1.0))
	uvs.append(Vector2(0.5, 1.0))
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
