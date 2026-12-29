shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

// Velocity-stretched soft textured billboard for rain, snow, wind wisps, heat dust, and debris ash.
// Set swap_uv = 1.0 for landscape textures (e.g. wind_wisp.png) so their long axis follows fall_dir.

uniform sampler2D streak_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 streak_color : source_color = vec3(0.84, 0.90, 0.96);
uniform vec3 rim_color : source_color = vec3(0.96, 0.98, 1.0);
uniform float rim_mix = 0.0;
uniform vec3 fall_dir = vec3(0.0, -1.0, 0.0);
uniform float streak_width = 0.022;
uniform float streak_length = 1.6;
uniform float swap_uv = 0.0;
uniform float swirl_amp = 0.0;
uniform float swirl_speed = 1.1;
uniform float opacity = 0.65;

uniform float near_fade_start = 0.8;
uniform float near_fade_end = 2.0;
uniform float flood_y = -1000000.0;

uniform float use_shelter = 0.0;
uniform sampler2D roof_height_tex : filter_nearest, repeat_disable;
uniform vec2 grid_origin_xz = vec2(0.0);
uniform float grid_span = 36.0;

varying vec3 v_world_pos;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);

	if (swirl_amp > 0.0001) {
		float phase = dot(center, vec3(0.73, 0.31, 0.57)) + INSTANCE_CUSTOM.x * 6.283185;
		center.x += sin(TIME * swirl_speed + phase) * swirl_amp;
		center.z += cos(TIME * swirl_speed * 0.83 + phase * 1.37) * swirl_amp;
	}

	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 to_cam = cam - center;
	float cam_d = length(to_cam);
	to_cam = cam_d > 0.001 ? to_cam / cam_d : vec3(0.0, 0.0, 1.0);

	float f_len = length(fall_dir);
	vec3 axis = f_len > 0.001 ? fall_dir / f_len : vec3(0.0, -1.0, 0.0);
	vec3 right = cross(axis, to_cam);
	if (length(right) < 0.001) {
		vec3 alt = abs(axis.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		right = cross(axis, alt);
	}
	right = normalize(right);
	vec3 normal = normalize(cross(right, axis));

	float w = streak_width * sx;
	float l = streak_length * sy;
	mat4 bb = mat4(
		vec4(right * w, 0.0),
		vec4(axis * l, 0.0),
		vec4(normal, 0.0),
		vec4(center, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	v_world_pos = center + right * (VERTEX.x * w) + axis * (VERTEX.y * l);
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

	vec2 suv = swap_uv > 0.5 ? vec2(UV.y, UV.x) : UV;
	float shape = texture(streak_tex, suv).a;
	float near_fade = smoothstep(near_fade_start, max(near_fade_end, near_fade_start + 0.05), distance(CAMERA_POSITION_WORLD, v_world_pos));
	float alpha = shape * opacity * COLOR.a * near_fade;
	if (alpha < 0.008) {
		discard;
	}

	vec3 col = mix(streak_color, rim_color, clamp(rim_mix * (1.0 - shape), 0.0, 1.0)) * COLOR.rgb;
	col = atmo_apply_fog(col, v_world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
