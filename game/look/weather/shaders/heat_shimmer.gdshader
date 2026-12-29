shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 shimmer_color : source_color = vec3(1.0, 0.74, 0.34);
uniform vec3 shimmer_core : source_color = vec3(1.0, 0.88, 0.56);
uniform vec3 cam_pos = vec3(0.0);
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform float speed = 1.6;
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

varying vec3 world_pos;
varying float phase;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	phase = dot(center, vec3(0.71, 0.37, 0.59));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to_cam = cam_pos - center;
	to_cam.y = 0.0;
	if (length(to_cam) < 0.001) {
		to_cam = vec3(0.0, 0.0, 1.0);
	}
	to_cam = normalize(to_cam);
	vec3 right = normalize(cross(up, to_cam));
	mat4 bb = mat4(
		vec4(right, 0.0),
		vec4(up, 0.0),
		vec4(to_cam, 0.0),
		vec4(center, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	world_pos = center + right * VERTEX.x + up * VERTEX.y;
}

void fragment() {
	if (world_pos.y < flood_y) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float warp = sin(UV.y * 7.5 + TIME * speed + phase) * 0.30
		+ sin(UV.y * 13.0 - TIME * speed * 1.7 + phase * 1.7) * 0.12;
	float x = p.x + warp * (0.4 + 0.6 * UV.y);
	float ribbon = 1.0 - smoothstep(0.18, 0.72, abs(x));
	float tips = smoothstep(0.0, 0.20, UV.y) * smoothstep(0.0, 0.20, 1.0 - UV.y);
	float shimmer = 0.55 + 0.45 * sin(UV.y * 18.0 - TIME * speed * 2.4 + phase);
	float alpha = clamp(opacity, 0.0, 1.0) * ribbon * tips * (0.20 + 0.28 * shimmer);
	if (alpha < 0.02) {
		discard;
	}
	vec3 col = mix(shimmer_color, shimmer_core, clamp(shimmer * 0.6, 0.0, 1.0));
	col *= max(sky_luminance, 0.16);
	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = clamp(alpha, 0.0, 0.55);
}
