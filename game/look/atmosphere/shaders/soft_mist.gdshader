shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

// Shared soft textured mist/smoke billboard shader supporting both MultiMeshInstance3D and GPUParticles3D.
// MultiMesh convention (use_instance_custom = 1.0):
//   INSTANCE_CUSTOM.x = phase, .y = erosion_progress, .z = tint_mix, .w = alpha_mul
// GPUParticles3D convention (use_instance_custom = 0.0):
//   Particle COLOR carries fade-in/out alpha & tint; INSTANCE_CUSTOM.x = seed/phase, .y = normalized age.

uniform sampler2D puff_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform vec3 base_color : source_color = vec3(0.76, 0.80, 0.86);
uniform vec3 lit_color : source_color = vec3(0.96, 0.97, 1.0);
uniform vec3 rim_color : source_color = vec3(1.0, 0.96, 0.88);
uniform float rim_strength = 0.18;
uniform float use_puff_rgb = 0.0;
uniform float opacity = 0.45;
uniform float emissive_gain = 1.0;

uniform float use_instance_custom = 1.0;
uniform float noise_scale = 1.35;
uniform vec2 scroll_speed = vec2(0.035, -0.025);
uniform float noise_influence = 0.65;
uniform float erode_amount = 0.08;
uniform float erode_strength = 0.55;
uniform float erode_softness = 0.34;
uniform float tint_mix_base = 0.0;
uniform float spin_speed = 0.0;
uniform float rotate_by_phase = 0.0;

uniform float soft_fade_dist = 1.8;
uniform float near_fade_start = 0.8;
uniform float near_fade_end = 2.6;
uniform float flood_y = -1000000.0;
uniform float water_fade_dist = 0.45;

uniform float use_shelter = 0.0;
uniform sampler2D roof_height_tex : filter_nearest, repeat_disable;
uniform vec2 grid_origin_xz = vec2(0.0);
uniform float grid_span = 36.0;

varying vec3 v_world_pos;
varying float v_phase;
varying float v_erosion;
varying float v_tint_mix;
varying float v_alpha_mul;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);

	if (use_instance_custom > 0.5) {
		bool custom_set = dot(abs(INSTANCE_CUSTOM), vec4(1.0)) > 0.0001;
		v_phase = INSTANCE_CUSTOM.x;
		v_erosion = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
		v_tint_mix = clamp(INSTANCE_CUSTOM.z, 0.0, 1.0);
		v_alpha_mul = custom_set ? clamp(INSTANCE_CUSTOM.w, 0.0, 1.0) : 1.0;
	} else {
		v_phase = INSTANCE_CUSTOM.x;
		v_erosion = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
		v_tint_mix = clamp(tint_mix_base, 0.0, 1.0);
		v_alpha_mul = 1.0;
	}

	float ang = v_phase * rotate_by_phase + TIME * spin_speed;
	float ca = cos(ang);
	float sa = sin(ang);
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 r = cam_right * ca + cam_up * sa;
	vec3 u = -cam_right * sa + cam_up * ca;

	mat4 bb = mat4(
		vec4(r * sx, 0.0),
		vec4(u * sy, 0.0),
		vec4(cam_fwd, 0.0),
		vec4(center, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	v_world_pos = center + r * (VERTEX.x * sx) + u * (VERTEX.y * sy);
}

float roof_height_at(vec2 wxz) {
	vec2 uv = (wxz - grid_origin_xz) / max(grid_span, 0.001) + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 100000.0;
	}
	return texture(roof_height_tex, uv).r;
}

void fragment() {
	if (v_world_pos.y < flood_y) {
		discard;
	}
	if (use_shelter > 0.5) {
		float roof_y = roof_height_at(v_world_pos.xz);
		if (roof_y < 5000.0 && v_world_pos.y < roof_y) {
			discard;
		}
	}

	vec4 puff = texture(puff_tex, UV);
	vec2 n_uv = UV * noise_scale + scroll_speed * TIME + vec2(v_phase * 0.37, v_phase * 0.61);
	float n = texture(noise_tex, n_uv).r;
	float erode = clamp(erode_amount + v_erosion * erode_strength, 0.0, 0.96);
	float softness = max(erode_softness, 0.04);
	float mask = smoothstep(erode, erode + softness, puff.a * mix(1.0, n, clamp(noise_influence, 0.0, 1.0)));

	float near_fade = smoothstep(near_fade_start, max(near_fade_end, near_fade_start + 0.05), distance(CAMERA_POSITION_WORLD, v_world_pos));
	float water_fade = water_fade_dist > 0.001 ? smoothstep(flood_y, flood_y + water_fade_dist, v_world_pos.y) : 1.0;

	float soft_depth = 1.0;
	if (soft_fade_dist > 0.001) {
		float d_raw = max(texture(depth_tex, SCREEN_UV).r, 1e-7); // Reverse Z: 0 is far plane
		vec4 scene_vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d_raw, 1.0);
		float depth_diff = length(scene_vp.xyz / scene_vp.w) - length(VERTEX);
		soft_depth = smoothstep(0.0, soft_fade_dist, depth_diff);
	}

	float alpha = mask * opacity * v_alpha_mul * COLOR.a * near_fade * water_fade * soft_depth;
	if (alpha < 0.004) {
		discard;
	}

	float lit_h = clamp(1.0 - UV.y, 0.0, 1.0);
	float tint_k = clamp(smoothstep(0.15, 0.85, lit_h) * 0.72 + v_tint_mix * 0.28, 0.0, 1.0);
	vec3 col = mix(base_color, lit_color, tint_k);
	float edge = clamp(1.0 - mask * 0.85, 0.0, 1.0);
	col += rim_color * (rim_strength * edge * (0.35 + 0.65 * lit_h));
	col *= mix(vec3(1.0), puff.rgb, clamp(use_puff_rgb, 0.0, 1.0));
	col *= COLOR.rgb * max(emissive_gain, 0.0);
	col = atmo_apply_fog(col, v_world_pos, CAMERA_POSITION_WORLD);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
