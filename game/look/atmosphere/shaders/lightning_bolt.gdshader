shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

// Textured lightning ribbon & crackle spark shader.
// BotW-tuned pale-gold/white HDR core with soft violet-blue outer corona, fogged smoothly into storm air.

uniform sampler2D trail_tex : source_color, filter_linear, repeat_enable;
uniform vec3 core_color = vec3(2.8, 2.744, 2.352);
uniform vec3 edge_color : source_color = vec3(0.46, 0.54, 0.96);
uniform float fade = 1.0;
uniform float billboard = 0.0;
uniform float max_half_angle = 0.014;
uniform float trail_v_scale = 1.0;
uniform float trail_v_offset = 0.0;
uniform float flood_y = -1000000.0;

varying vec3 v_world_pos;

void vertex() {
	vec3 world;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	if (billboard > 0.5) {
		vec3 center = MODEL_MATRIX[3].xyz;
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		vec3 to_cam = cam - center;
		float tlen = length(to_cam);
		to_cam = tlen > 0.001 ? to_cam / tlen : vec3(0.0, 0.0, 1.0);
		vec3 right = cross(vec3(0.0, 1.0, 0.0), to_cam);
		if (length(right) < 0.001) {
			right = vec3(1.0, 0.0, 0.0);
		}
		right = normalize(right);
		vec3 up = normalize(cross(to_cam, right));
		float spark_k = min(1.0, distance(cam, center) * 0.09);
		world = center + right * (VERTEX.x * sx * spark_k) + up * (VERTEX.y * sy * spark_k);
	} else {
		vec3 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 tangent = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 to_cam = cam - center;
		float tlen = length(to_cam);
		to_cam = tlen > 0.001 ? to_cam / tlen : vec3(0.0, 0.0, 1.0);
		vec3 side = cross(tangent, to_cam);
		if (length(side) < 0.001) {
			side = cross(tangent, vec3(1.0, 0.0, 0.0));
		}
		if (length(side) < 0.001) {
			side = vec3(1.0, 0.0, 0.0);
		}
		side = normalize(side);
		float dist = distance(cam, center);
		float half_w = min(UV2.x, dist * max_half_angle);
		world = center + side * ((UV.x * 2.0 - 1.0) * half_w);
	}
	v_world_pos = world;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
}

void fragment() {
	if (v_world_pos.y < flood_y) {
		discard;
	}
	float f = clamp(fade, 0.0, 1.5);
	if (f <= 0.002) {
		discard;
	}

	float alpha;
	float core_w;
	if (billboard > 0.5) {
		float d = abs(UV.x * 2.0 - 1.0) + abs(UV.y * 2.0 - 1.0) * 0.85;
		alpha = 1.0 - smoothstep(0.18, 0.98, d);
		core_w = 1.0 - smoothstep(0.08, 0.42, d);
	} else {
		float across = abs(UV.x * 2.0 - 1.0);
		float tip = smoothstep(0.0, 0.06, UV.y) * smoothstep(0.0, 0.09, 1.0 - UV.y);
		vec2 tuv = vec2(clamp(UV.x, 0.0, 1.0), UV.y * trail_v_scale + trail_v_offset);
		float trail_a = texture(trail_tex, tuv).a;
		float corona = exp(-across * across * 3.6);
		alpha = clamp(max(trail_a * 1.15, corona * 0.48) * (1.0 - smoothstep(0.68, 1.0, across)), 0.0, 1.0) * tip;
		core_w = smoothstep(0.32, 0.82, max(trail_a, exp(-across * across * 14.0)));
	}

	alpha *= clamp(f * 1.25, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}

	vec3 col = mix(edge_color, core_color, core_w) * f;
	col = atmo_apply_fog(col, v_world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
