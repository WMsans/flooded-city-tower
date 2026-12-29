shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 flake_color : source_color = vec3(0.96, 0.98, 1.0);
uniform vec3 flake_rim : source_color = vec3(0.72, 0.90, 1.0);
uniform vec3 veil_color : source_color = vec3(0.86, 0.94, 1.0);
uniform vec3 fall_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 cam_pos = vec3(0.0);
uniform float opacity = 1.0;
uniform float veil_mix : hint_range(0.0, 1.0) = 0.0;
uniform float swirl_amp = 0.55;
uniform float flood_y = 0.0;
uniform sampler2D roof_height_tex : filter_nearest, repeat_disable;
uniform vec2 grid_origin_xz = vec2(0.0);
uniform float grid_span = 36.0;
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

varying vec3 world_pos;
varying float v_fade;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float phase = dot(center, vec3(0.73, 0.31, 0.57));
	center.x += sin(TIME * 1.15 + phase) * swirl_amp;
	center.z += cos(TIME * 0.95 + phase * 1.4) * swirl_amp;

	vec3 to_cam = cam_pos - center;
	if (length(to_cam) < 0.001) {
		to_cam = vec3(0.0, 0.0, 1.0);
	}
	to_cam = normalize(to_cam);
	vec3 fall = normalize(fall_dir);
	vec3 axis = fall - to_cam * dot(fall, to_cam);
	if (length(axis) < 0.001) {
		axis = vec3(0.0, 1.0, 0.0);
	}
	axis = normalize(axis);
	vec3 across = normalize(cross(to_cam, axis));

	mat4 bb = mat4(
		vec4(across * sx, 0.0),
		vec4(axis * sy, 0.0),
		vec4(to_cam, 0.0),
		vec4(center, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;

	world_pos = center + across * (VERTEX.x * sx) + axis * (VERTEX.y * sy);
	v_fade = smoothstep(0.6, 1.8, distance(cam_pos, world_pos));
}

float roof_height_at(vec2 wxz) {
	vec2 uv = (wxz - grid_origin_xz) / max(grid_span, 0.001) + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 100000.0;
	}
	return texture(roof_height_tex, uv).r;
}

void fragment() {
	float roof_y = roof_height_at(world_pos.xz);
	if ((roof_y < 5000.0 && world_pos.y < roof_y) || world_pos.y < flood_y) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float alpha = 0.0;
	vec3 col = flake_color;

	if (veil_mix > 0.5) {
		// Translucent directional frost-veil sheet with crisp cel streak bands.
		float sheet = (1.0 - smoothstep(0.45, 0.92, abs(p.x))) * (1.0 - smoothstep(0.55, 0.98, abs(p.y)));
		float stripes = step(0.48, fract(p.x * 2.2 + p.y * 1.3 + TIME * 0.35));
		float mask = step(0.30, sheet * stripes);
		if (mask < 0.5) {
			discard;
		}
		float veil_fade = smoothstep(2.6, 6.0, distance(cam_pos, world_pos));
		alpha = clamp(opacity, 0.0, 1.0) * sheet * 0.34 * veil_fade;
		col = mix(veil_color, flake_color, 0.35);
	} else {
		// Crisp stylized hexagonal/diamond cel snowflake.
		float hex = max(abs(p.y), abs(p.x) * 0.866 + abs(p.y) * 0.5);
		float diamond = abs(p.x) + abs(p.y);
		float shape = min(hex * 1.05, diamond * 0.72);
		float mask = step(shape, 0.78);
		if (mask < 0.5) {
			discard;
		}
		float core = step(shape, 0.34);
		col = mix(flake_rim, flake_color, core);
		alpha = clamp(opacity, 0.0, 1.0);
	}

	alpha *= clamp(v_fade, 0.0, 1.0);
	if (alpha < 0.02) {
		discard;
	}
	col *= max(sky_luminance, 0.42);
	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = clamp(alpha, 0.0, 1.0);
}
