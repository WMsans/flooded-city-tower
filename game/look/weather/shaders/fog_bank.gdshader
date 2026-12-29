shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 mist_light : source_color = vec3(0.94, 0.96, 0.99);
uniform vec3 mist_deep : source_color = vec3(0.76, 0.82, 0.90);
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform float overcast = 0.0;
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform float approach = 0.0;
uniform float squall_intensity = 0.35;
uniform float billboard_mode = 0.0;
uniform vec3 cam_pos = vec3(0.0);
uniform float drift_speed = 0.25;

varying vec3 world_pos;
varying float v_phase;
varying float v_cam_dist;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	v_phase = dot(center, vec3(0.37, 0.21, 0.43));
	v_cam_dist = distance(cam_pos, center);
	vec3 world = center;
	if (billboard_mode > 0.5) {
		float sx = length(MODEL_MATRIX[0].xyz);
		float sy = length(MODEL_MATRIX[1].xyz);
		vec3 to_cam = cam_pos - center;
		if (length(to_cam) < 0.001) {
			to_cam = vec3(0.0, 0.0, 1.0);
		}
		to_cam = normalize(to_cam);
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 right = cross(up, to_cam);
		if (length(right) < 0.001) {
			right = vec3(1.0, 0.0, 0.0);
		}
		right = normalize(right);
		up = normalize(cross(to_cam, right));
		mat4 bb = mat4(
			vec4(right * sx, 0.0),
			vec4(up * sy, 0.0),
			vec4(to_cam, 0.0),
			vec4(center, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * bb;
		world = center + right * (VERTEX.x * sx) + up * (VERTEX.y * sy);
	} else {
		// Gentle rolling top edge along the arc; base stays pinned at y = 0.
		float advance = clamp(approach, 0.0, 1.0);
		float roll = sin(UV.x * 8.0 + TIME * drift_speed + UV.y * 2.0 + v_phase);
		VERTEX.y += max(roll, 0.0) * (10.0 + 6.0 * advance) * smoothstep(0.1, 1.0, UV.y);
		world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
	world_pos = world;
}

void fragment() {
	if (world_pos.y < flood_y) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float band = 1.0;
	float edge = 1.0;
	float soft = 1.0;
	vec3 col = mist_deep;
	if (billboard_mode > 0.5) {
		float r = length(p);
		float ang = atan(p.y, p.x);
		float lobe = 0.84 + 0.12 * sin(ang * 3.0 + v_phase + TIME * 0.25);
		if (r > lobe) {
			discard;
		}
		soft = smoothstep(lobe, lobe * 0.30, r);
		float wisp = 0.5 + 0.5 * sin(p.y * 6.0 + p.x * 3.0 + TIME * 0.6 + v_phase);
		band = 0.55 + 0.45 * smoothstep(0.20, 0.85, wisp);
		edge = soft;
		col = mix(mist_deep, mist_light, soft * 0.7);
	} else {
		// Layered soft banded mist-wall strata scrolling lazily across the arc.
		float wobble = sin(UV.x * 6.0 + TIME * drift_speed * 0.7) * 0.05
			+ sin(UV.x * 13.0 - TIME * drift_speed * 0.45 * (0.7 + 0.6 * clamp(squall_intensity, 0.0, 1.0)) + 1.3) * 0.025;
		float v = clamp(UV.y + wobble, 0.0, 1.0);
		float s1 = 0.5 + 0.5 * sin(v * 22.0 + TIME * 0.35 + v_phase);
		float s2 = 0.5 + 0.5 * sin(v * 11.0 - TIME * 0.22 + 1.7 + UV.x * 2.0);
		band = 0.45 + 0.55 * smoothstep(0.25, 0.85, mix(s1, s2, 0.55));
		float side_fade = smoothstep(0.0, 0.16, UV.x) * smoothstep(0.0, 0.16, 1.0 - UV.x);
		float top_fade = 1.0 - smoothstep(0.62, 1.0, UV.y);
		float low_body = 1.0 - smoothstep(0.0, 0.82, UV.y) * 0.45;
		edge = side_fade * top_fade * low_body;
		col = mix(mist_deep, mist_light, band);
	}

	// Color-synced to the Environment fog so the bank melts seamlessly into it.
	col = mix(col, fog_color, clamp(0.70 + 0.25 * fog_blend, 0.0, 0.95));
	col *= max(sky_luminance, 0.16);
	col = mix(col, col * 0.80, clamp(overcast, 0.0, 1.0) * 0.55);

	float alpha = clamp(opacity, 0.0, 1.0) * edge * band;
	if (billboard_mode > 0.5) {
		alpha *= 0.30 * smoothstep(1.0, 4.0, v_cam_dist);
	} else {
		alpha *= 0.72;
	}
	if (alpha < 0.03) {
		discard;
	}
	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 0.85);
}
