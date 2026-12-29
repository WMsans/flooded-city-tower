shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 core_color = vec3(2.4, 2.9, 3.4);
uniform vec3 edge_color : source_color = vec3(0.35, 0.65, 1.0);
uniform float fade = 1.0;
uniform float billboard = 0.0;
uniform vec3 cam_pos = vec3(0.0);

void vertex() {
	if (billboard > 0.5) {
		vec3 center = MODEL_MATRIX[3].xyz;
		vec3 to_cam = cam_pos - center;
		if (length(to_cam) < 0.001) {
			to_cam = vec3(0.0, 0.0, 1.0);
		}
		to_cam = normalize(to_cam);
		vec3 right = cross(vec3(0.0, 1.0, 0.0), to_cam);
		if (length(right) < 0.001) {
			right = vec3(1.0, 0.0, 0.0);
		}
		right = normalize(right);
		vec3 up = normalize(cross(to_cam, right));
		mat4 bb = mat4(
			vec4(right, 0.0),
			vec4(up, 0.0),
			vec4(to_cam, 0.0),
			vec4(center, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	}
}

void fragment() {
	float f = clamp(fade, 0.0, 1.5);
	if (f <= 0.001) {
		discard;
	}
	float across = abs(UV.x * 2.0 - 1.0);
	float tip = smoothstep(0.0, 0.10, UV.y) * smoothstep(0.0, 0.10, 1.0 - UV.y);
	float mask = step(across, 0.94) * step(0.03, tip);
	if (mask < 0.5) {
		discard;
	}
	// Crisp cel core: HDR cyan-white center (>1.8 luminance) with electric-blue edge.
	float outer = step(across, 0.76);
	float core = step(across, 0.34);
	vec3 col = edge_color;
	col = mix(col, edge_color * 1.7, outer);
	col = mix(col, core_color, core);
	ALBEDO = col * f;
	ALPHA = clamp(f, 0.0, 1.0);
}
