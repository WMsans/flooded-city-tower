## Post-cel atmospheric pass (PRE_TRANSPARENT): 3-band BotW fog, HDR YFog, Henyey-Greenstein Mie sun scatter,
## scrolling world-XZ cloud shadow modulation, and optional heat-shimmer UV distortion.
## Runs in the WorldEnvironment Compositor after CelEffect and before VoxelSceneColorEffect so water reflects
## and refracts the atmospherically fogged skyline.
class_name AtmosphereEffect
extends CompositorEffect

const UBO_BYTES := 288 # 18 * 16 bytes (std140)
const SHIMMER_EPS := 0.001
const MAX_SHIMMER_PX := 3.0

const DISTORT_TEX: Texture2D = preload("res://game/look/atmosphere/textures/heat_distortion_normal.png")
const CLOUD_SHADOW_TEX: Texture2D = preload("res://game/look/atmosphere/textures/cloud_noise_a.png")

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _copy_shader: RID
var _copy_pipeline: RID
var _ubo: RID
var _nearest: RID
var _linear_clamp: RID
var _linear_repeat: RID
var _copy: RID # allocated lazily only when heat_shimmer > SHIMMER_EPS
var _size := Vector2i.ZERO
var _format := -1

# Render-thread snapshot of AtmosphereState fields (plain value types, updated atomically via set_state()).
var _rt_flood_y := 0.0
var _rt_fog_inner_color := Color(0.76, 0.84, 0.94)
var _rt_fog_inner_params := Vector4(5.0, 20.0, 0.03, 0.0)
var _rt_fog_scatter_color := Color(0.70, 0.84, 0.94)
var _rt_fog_scatter_params := Vector4(-5.0, 300.0, 0.12, 0.0)
var _rt_fog_world_color := Color(0.74, 0.82, 0.92)
var _rt_fog_world_params := Vector4(20.0, 380.0, 0.78, 0.0)
var _rt_yfog_color := Vector4(0.85, 0.92, 1.05, 0.28)
var _rt_yfog_params := Vector4(0.0, 20.0, 160.0, 42.0)
var _rt_sun_dir_mie_g := Vector4(0.0, 0.891, 0.454, 0.8)
var _rt_sun_scatter_color := Vector4(1.25, 1.05, 0.78, 0.18)
var _rt_cloud_shadow_params := Vector4(1.0, 0.0, 0.0, 0.35)
var _rt_heat_shimmer := 0.0


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	_copy_defaults_from_state(AtmosphereState.new())
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.call_on_render_thread(_init_rd)


func _copy_defaults_from_state(s: AtmosphereState) -> void:
	var sdir := s.sun_dir.normalized() if s.sun_dir.length_squared() > 1e-6 else Vector3.UP
	var wdir := Vector2(s.wind_dir.x, s.wind_dir.z)
	wdir = wdir.normalized() if wdir.length_squared() > 1e-6 else Vector2(1.0, 0.0)
	_rt_flood_y = s.flood_level
	_rt_fog_inner_color = s.fog_inner_color.srgb_to_linear()
	_rt_fog_inner_params = Vector4(s.fog_inner_start, maxf(s.fog_inner_end, s.fog_inner_start + 0.01), clampf(s.fog_inner_alpha, 0.0, 0.98), 0.0)
	_rt_fog_scatter_color = s.fog_scatter_color.srgb_to_linear()
	_rt_fog_scatter_params = Vector4(s.fog_scatter_start, maxf(s.fog_scatter_end, s.fog_scatter_start + 0.01), clampf(s.fog_scatter_alpha, 0.0, 0.98), 0.0)
	_rt_fog_world_color = s.fog_world_color.srgb_to_linear()
	_rt_fog_world_params = Vector4(s.fog_world_start, maxf(s.fog_world_end, s.fog_world_start + 1.0), clampf(s.fog_world_alpha, 0.0, 0.98), clampf(s.fog_world_density_override, 0.0, 1.0))
	_rt_yfog_color = Vector4(maxf(s.yfog_color.x, 0.0), maxf(s.yfog_color.y, 0.0), maxf(s.yfog_color.z, 0.0), clampf(s.yfog_alpha, 0.0, 0.98))
	_rt_yfog_params = Vector4(s.flood_level, s.yfog_start, maxf(s.yfog_end, s.yfog_start + 1.0), maxf(s.yfog_falloff, 1.0))
	_rt_sun_dir_mie_g = Vector4(sdir.x, sdir.y, sdir.z, clampf(s.mie_g, 0.0, 0.96))
	_rt_sun_scatter_color = Vector4(maxf(s.sun_scatter_color.x, 0.0), maxf(s.sun_scatter_color.y, 0.0), maxf(s.sun_scatter_color.z, 0.0), maxf(s.mie_strength, 0.0))
	_rt_cloud_shadow_params = Vector4(wdir.x, wdir.y, s.cloud_time, clampf(s.cloud_shadow_strength, 0.0, 1.0))
	_rt_heat_shimmer = maxf(s.heat_shimmer, 0.0)


func _init_rd() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_rd = RenderingServer.get_rendering_device()
	if not _rd:
		return
	_shader = _rd.shader_create_from_spirv(load("res://game/look/atmosphere/atmosphere.glsl").get_spirv())
	_pipeline = _rd.compute_pipeline_create(_shader)
	_copy_shader = _rd.shader_create_from_spirv(load("res://addons/dk_voxel/water/scene_color.glsl").get_spirv())
	_copy_pipeline = _rd.compute_pipeline_create(_copy_shader)
	_ubo = _rd.uniform_buffer_create(UBO_BYTES)

	_nearest = _rd.sampler_create(RDSamplerState.new())

	var lc := RDSamplerState.new()
	lc.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	lc.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	lc.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	lc.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	_linear_clamp = _rd.sampler_create(lc)

	var lr := RDSamplerState.new()
	lr.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	lr.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	lr.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	lr.repeat_v = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
	_linear_repeat = _rd.sampler_create(lr)


## Atomically snapshots an AtmosphereState to the render thread (matching CelEffect.set_look()).
func set_state(s: AtmosphereState) -> void:
	if s == null or DisplayServer.get_name() == "headless":
		return
	var flood_y := s.flood_level
	var fic := s.fog_inner_color.srgb_to_linear()
	var fip := Vector4(s.fog_inner_start, maxf(s.fog_inner_end, s.fog_inner_start + 0.01), clampf(s.fog_inner_alpha, 0.0, 0.98), 0.0)
	var fsc := s.fog_scatter_color.srgb_to_linear()
	var fsp := Vector4(s.fog_scatter_start, maxf(s.fog_scatter_end, s.fog_scatter_start + 0.01), clampf(s.fog_scatter_alpha, 0.0, 0.98), 0.0)
	var fwc := s.fog_world_color.srgb_to_linear()
	var fwp := Vector4(s.fog_world_start, maxf(s.fog_world_end, s.fog_world_start + 1.0), clampf(s.fog_world_alpha, 0.0, 0.98), clampf(s.fog_world_density_override, 0.0, 1.0))
	var yfc := Vector4(maxf(s.yfog_color.x, 0.0), maxf(s.yfog_color.y, 0.0), maxf(s.yfog_color.z, 0.0), clampf(s.yfog_alpha, 0.0, 0.98))
	var yfp := Vector4(s.flood_level, s.yfog_start, maxf(s.yfog_end, s.yfog_start + 1.0), maxf(s.yfog_falloff, 1.0))
	var sdir := s.sun_dir.normalized() if s.sun_dir.length_squared() > 1e-6 else Vector3.UP
	var sdg := Vector4(sdir.x, sdir.y, sdir.z, clampf(s.mie_g, 0.0, 0.96))
	var ssc := Vector4(maxf(s.sun_scatter_color.x, 0.0), maxf(s.sun_scatter_color.y, 0.0), maxf(s.sun_scatter_color.z, 0.0), maxf(s.mie_strength, 0.0))
	var wdir := Vector2(s.wind_dir.x, s.wind_dir.z)
	wdir = wdir.normalized() if wdir.length_squared() > 1e-6 else Vector2(1.0, 0.0)
	var csp := Vector4(wdir.x, wdir.y, s.cloud_time, clampf(s.cloud_shadow_strength, 0.0, 1.0))
	var heat := maxf(s.heat_shimmer, 0.0)
	RenderingServer.call_on_render_thread(func() -> void:
		_rt_flood_y = flood_y
		_rt_fog_inner_color = fic
		_rt_fog_inner_params = fip
		_rt_fog_scatter_color = fsc
		_rt_fog_scatter_params = fsp
		_rt_fog_world_color = fwc
		_rt_fog_world_params = fwp
		_rt_yfog_color = yfc
		_rt_yfog_params = yfp
		_rt_sun_dir_mie_g = sdg
		_rt_sun_scatter_color = ssc
		_rt_cloud_shadow_params = csp
		_rt_heat_shimmer = heat)


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or not _rd:
		return
	for rid in [_copy, _ubo, _nearest, _linear_clamp, _linear_repeat, _copy_shader, _shader]:
		if rid.is_valid():
			_rd.free_rid(rid)


func _render_callback(type: int, render_data: RenderData) -> void:
	if not _rd or type != effect_callback_type:
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers:
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	var distort_rd := RenderingServer.texture_get_rd_texture(DISTORT_TEX.get_rid())
	var cloud_rd := RenderingServer.texture_get_rd_texture(CLOUD_SHADOW_TEX.get_rid())
	if not distort_rd.is_valid() or not cloud_rd.is_valid():
		return

	var color := buffers.get_color_layer(0)
	var depth := buffers.get_depth_layer(0)
	var format := _rd.texture_get_format(color).format
	var groups := Vector3i(ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	var use_snapshot := _rt_heat_shimmer > SHIMMER_EPS

	if use_snapshot:
		_ensure_copy(size, format)
		_dispatch(_copy_shader, _copy_pipeline, groups, [
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, [color]),
			_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [_copy]),
		])

	var scene := render_data.get_render_scene_data()
	var cam := scene.get_cam_transform()
	var inv_vp := Projection(cam) * scene.get_cam_projection().inverse()
	var heat_time := fmod(Time.get_ticks_usec() * 1e-6, 3600.0)
	var ubo_bytes := _pack_ubo(inv_vp, cam.origin, size, use_snapshot, heat_time)
	_rd.buffer_update(_ubo, 0, ubo_bytes.size(), ubo_bytes)

	var src_tex := _copy if use_snapshot else cloud_rd # unread placeholder when use_snapshot == false
	_dispatch(_shader, _pipeline, groups, [
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 0, [_linear_clamp, src_tex]),
		_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, [color]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 2, [_nearest, depth]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 3, [_linear_repeat, distort_rd]),
		_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 4, [_linear_repeat, cloud_rd]),
		_uniform(RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER, 5, [_ubo]),
	])


func _ensure_copy(size: Vector2i, format: int) -> void:
	if _copy.is_valid() and size == _size and format == _format:
		return
	if _copy.is_valid():
		_rd.free_rid(_copy)
	var fmt := RDTextureFormat.new()
	fmt.format = format
	fmt.width = size.x
	fmt.height = size.y
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_copy = _rd.texture_create(fmt, RDTextureView.new())
	_size = size
	_format = format


func _pack_ubo(inv_vp: Projection, cam_pos: Vector3, size: Vector2i, use_snapshot: bool, heat_time: float) -> PackedByteArray:
	var head := PackedFloat32Array()
	for c in [inv_vp.x, inv_vp.y, inv_vp.z, inv_vp.w]:
		head.append_array([c.x, c.y, c.z, c.w])
	head.append_array([cam_pos.x, cam_pos.y, cam_pos.z, _rt_flood_y])
	var size_flags := PackedInt32Array([size.x, size.y, 1 if use_snapshot else 0, 0]).to_byte_array()
	var tail := PackedFloat32Array([
		_rt_fog_inner_color.r, _rt_fog_inner_color.g, _rt_fog_inner_color.b, 0.0,
		_rt_fog_inner_params.x, _rt_fog_inner_params.y, _rt_fog_inner_params.z, _rt_fog_inner_params.w,
		_rt_fog_scatter_color.r, _rt_fog_scatter_color.g, _rt_fog_scatter_color.b, 0.0,
		_rt_fog_scatter_params.x, _rt_fog_scatter_params.y, _rt_fog_scatter_params.z, _rt_fog_scatter_params.w,
		_rt_fog_world_color.r, _rt_fog_world_color.g, _rt_fog_world_color.b, 0.0,
		_rt_fog_world_params.x, _rt_fog_world_params.y, _rt_fog_world_params.z, _rt_fog_world_params.w,
		_rt_yfog_color.x, _rt_yfog_color.y, _rt_yfog_color.z, _rt_yfog_color.w,
		_rt_yfog_params.x, _rt_yfog_params.y, _rt_yfog_params.z, _rt_yfog_params.w,
		_rt_sun_dir_mie_g.x, _rt_sun_dir_mie_g.y, _rt_sun_dir_mie_g.z, _rt_sun_dir_mie_g.w,
		_rt_sun_scatter_color.x, _rt_sun_scatter_color.y, _rt_sun_scatter_color.z, _rt_sun_scatter_color.w,
		_rt_cloud_shadow_params.x, _rt_cloud_shadow_params.y, _rt_cloud_shadow_params.z, _rt_cloud_shadow_params.w,
		_rt_heat_shimmer, heat_time, MAX_SHIMMER_PX, 0.0,
	])
	return head.to_byte_array() + size_flags + tail.to_byte_array()


func _dispatch(shader: RID, pipeline: RID, groups: Vector3i, uniforms: Array) -> void:
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, pipeline)
	_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(shader, 0, uniforms), 0)
	_rd.compute_list_dispatch(list, groups.x, groups.y, groups.z)
	_rd.compute_list_end()


func _uniform(type: int, binding: int, ids: Array) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	for id in ids:
		u.add_id(id)
	return u
