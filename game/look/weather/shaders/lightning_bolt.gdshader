shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 core_color = vec3(2.4, 2.9, 3.4);
uniform vec3 edge_color : source_color = vec3(0.35, 0.65, 1.0);
uniform float fade = 1.0;
uniform float billboard = 0.0;
uniform float max_half_angle = 0.012;
uniform float flood_y = -1000000.0;

varying float world_y;

void vertex() {
	vec3 world;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	if (billboard > 0.5) {
		vec3 center = MODEL_MATRIX[3].xyz;
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		vec3 to_cam = cam - center;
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
		float spark_k = min(1.0, distance(cam, center) * 0.085);
		world = center + right * (VERTEX.x * sx * spark_k) + up * (VERTEX.y * sy * spark_k);
	} else {
		vec3 center = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 tangent = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 to_cam = cam - center;
		if (length(to_cam) < 0.001) {
			to_cam = vec3(0.0, 0.0, 1.0);
		}
		vec3 side = cross(tangent, normalize(to_cam));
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
	world_y = world.y;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = world;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	float f = clamp(fade, 0.0, 1.5);
	if (f <= 0.001) {
		discard;
	}
	float across = abs(UV.x * 2.0 - 1.0);
	float weight;
	if (billboard > 0.5) {
		// Diamond spark glint.
		weight = across + abs(UV.y * 2.0 - 1.0) * 0.9;
		if (weight > 0.95) {
			discard;
		}
	} else {
		float tip = smoothstep(0.0, 0.10, UV.y) * smoothstep(0.0, 0.10, 1.0 - UV.y);
		if (step(across, 0.94) * step(0.03, tip) < 0.5) {
			discard;
		}
		weight = across;
	}
	// Crisp cel core: HDR cyan-white center (>1.8 luminance) with electric-blue edge.
	float outer = step(weight, 0.76);
	float core = step(weight, 0.34);
	vec3 col = edge_color;
	col = mix(col, edge_color * 1.7, outer);
	col = mix(col, core_color, core);
	ALBEDO = col * f;
	ALPHA = clamp(f * 2.0, 0.0, 1.0);
}
