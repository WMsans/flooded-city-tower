shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 streak_color : source_color = vec3(0.78, 0.86, 0.96);
uniform vec3 wind_dir = vec3(0.0, -1.0, 0.0);
uniform float streak_length = 1.75;
uniform float streak_width = 0.045;
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform vec3 cam_pos = vec3(0.0);
uniform sampler2D roof_height_tex : filter_nearest, repeat_disable;
uniform vec2 grid_origin_xz = vec2(0.0);
uniform float grid_span = 36.0;
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

varying vec3 world_pos;
varying float v_fade;

void vertex() {
	vec3 fall = normalize(wind_dir);
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 to_cam = cam_pos - center;
	if (length(to_cam) < 0.001) {
		to_cam = vec3(0.0, 0.0, 1.0);
	}
	to_cam = normalize(to_cam);
	vec3 right = cross(fall, to_cam);
	if (length(right) < 0.001) {
		vec3 alt = abs(fall.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		right = cross(fall, alt);
	}
	right = normalize(right);
	vec3 normal = normalize(cross(right, fall));

	// Camera-facing billboard stretched along the slanted fall axis.
	float w = streak_width * sx;
	float l = streak_length * sy;
	mat4 billboard = mat4(
		vec4(right * w, 0.0),
		vec4(fall * l, 0.0),
		vec4(normal, 0.0),
		vec4(center, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard;

	world_pos = center + right * (VERTEX.x * w) + fall * (VERTEX.y * l);
	v_fade = smoothstep(0.8, 2.2, distance(cam_pos, world_pos));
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

	// Crisp toon streak silhouette, tapered to points at both ends.
	float tip = smoothstep(0.0, 0.22, UV.y) * smoothstep(0.0, 0.22, 1.0 - UV.y);
	float shape = (1.0 - abs(UV.x * 2.0 - 1.0)) * tip;
	if (shape < 0.35) {
		discard;
	}
	float alpha = clamp(opacity, 0.0, 1.0) * v_fade;
	if (alpha < 0.02) {
		discard;
	}

	vec3 c = streak_color * max(sky_luminance, 0.16);
	ALBEDO = mix(c, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = clamp(alpha, 0.0, 1.0);
}
