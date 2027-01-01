// Shared body of elemental_sprite_add / elemental_sprite_mix: camera-facing or velocity-aligned particle billboard,
// optional noise erosion by particle age, depth soft-fade, near-camera fade and flood clipping.
// GPUParticles3D convention: INSTANCE_CUSTOM.x = angle (set angle_min/max for variety), .y = normalized age.
// velocity_align needs ParticleProcessMaterial.particle_flag_align_y.

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

uniform sampler2D sprite_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform vec3 tint_color : source_color = vec3(1.0);
uniform float emissive_gain = 1.0;
uniform float opacity = 1.0;
uniform float velocity_align = 0.0;
uniform float swap_uv = 0.0;
uniform float streak_aspect = 1.0;
uniform float rotate_by_phase = 0.0;
uniform float spin_speed = 0.0;
uniform float noise_scale = 1.0;
uniform vec2 scroll_speed = vec2(0.0, 0.5);
uniform float erode_strength = 0.0;
uniform float erode_softness = 0.35;
uniform float soft_fade_dist = 0.35;
uniform float near_fade_start = 0.25;
uniform float near_fade_end = 0.9;
uniform float flood_y = -1000000.0;

varying vec3 v_world_pos;
varying float v_phase;
varying float v_age;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	v_phase = INSTANCE_CUSTOM.x;
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	vec3 r;
	vec3 u;
	if (velocity_align < 0.5) {
		float ang = v_phase * rotate_by_phase + TIME * spin_speed;
		vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
		r = cam_right * cos(ang) + cam_up * sin(ang);
		u = -cam_right * sin(ang) + cam_up * cos(ang);
	} else {
		u = normalize(MODEL_MATRIX[1].xyz);
		r = cross(u, normalize(INV_VIEW_MATRIX[3].xyz - center));
		r = length(r) > 0.001 ? normalize(r) : normalize(INV_VIEW_MATRIX[0].xyz);
		sy *= streak_aspect;
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(r * sx, 0.0),
		vec4(u * sy, 0.0),
		vec4(normalize(cross(r, u)), 0.0),
		vec4(center, 1.0)
	);
	v_world_pos = center + r * (VERTEX.x * sx) + u * (VERTEX.y * sy);
}

// Alpha of this fragment before tint and fog.
float sprite_alpha(vec2 uv) {
	vec2 suv = swap_uv > 0.5 ? vec2(1.0 - uv.y, uv.x) : uv;
	float mask = texture(sprite_tex, suv).a;
	vec2 nuv = uv * noise_scale + scroll_speed * TIME + vec2(v_phase * 0.37, v_phase * 0.61);
	float n = texture(noise_tex, nuv).r;
	if (erode_strength > 0.001) {
		float erode = v_age * erode_strength;
		return smoothstep(erode, erode + max(erode_softness, 0.05), mask * n);
	}
	return mask * n;
}
