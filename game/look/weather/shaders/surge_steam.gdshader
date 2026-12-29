shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 puff_dark : source_color = vec3(0.09, 0.045, 0.045);
uniform vec3 puff_red : source_color = vec3(0.24, 0.075, 0.055);
uniform vec3 rim_color : source_color = vec3(1.65, 0.46, 0.07);
uniform vec3 ember_color : source_color = vec3(1.80, 0.72, 0.16);
uniform vec3 cam_pos = vec3(0.0);
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

varying vec3 world_pos;
varying float phase;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	v_cam_dist = distance(cam_pos, center);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	phase = dot(center, vec3(0.73, 0.31, 0.57));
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
	vec3 puffed = VERTEX;
	puffed.x *= 1.0 + 0.08 * sin(TIME * 2.6 + phase);
	puffed.y *= 1.0 + 0.08 * cos(TIME * 2.2 + phase * 1.3);
	mat4 bb = mat4(
		vec4(right * sx, 0.0),
		vec4(up * sy, 0.0),
		vec4(to_cam, 0.0),
		vec4(center, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	world_pos = center + right * (puffed.x * sx) + up * (puffed.y * sy);
}

void fragment() {
	if (world_pos.y < flood_y) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float lobes = 0.84 + 0.10 * sin(ang * 3.0 + phase) + 0.06 * sin(ang * 5.0 - phase * 1.7 + TIME * 0.8);
	float rn = r / max(lobes, 0.01);
	if (rn > 1.0) {
		discard;
	}
	// Plump cel body: dark charcoal core with a bruised red mid band.
	float core = 1.0 - smoothstep(0.0, 0.55, rn);
	vec3 body = mix(puff_dark, puff_red, core * 0.85 + 0.15);
	body *= 0.60 + 0.40 * max(sky_luminance, 0.45);

	// Glowing scalding orange edge, kept > 1.3 HDR so it burns through night fog.
	float rim_band = smoothstep(0.62, 0.98, rn);
	float hot = smoothstep(0.72, 1.0, rn) * (0.65 + 0.35 * sin(ang * 4.0 + TIME * 3.0 + phase));
	vec3 col = body;
	col = mix(col, rim_color, rim_band * 0.82);
	col += rim_color * hot * 0.55;

	// Rising ember flecks: hot cel diamonds drifting upward inside the puff.
	vec2 ep = vec2(p.x * 3.2 + phase * 0.37, p.y * 3.2 - TIME * (2.2 + 0.8 * fract(phase)));
	vec2 eid = floor(ep);
	vec2 ef = fract(ep) - 0.5;
	float seed = hash21(eid + phase);
	float fleck = step(0.72, seed) * (1.0 - smoothstep(0.06, 0.16, length(ef)));
	float fleck_cut = step(0.18, rn) * (1.0 - smoothstep(0.94, 1.0, rn));
	col += ember_color * fleck * fleck_cut * 1.4;

	float alpha = clamp(opacity, 0.0, 1.0) * smoothstep(1.0, 0.86, rn) * smoothstep(0.5, 2.2, v_cam_dist);
	if (alpha < 0.10) {
		discard;
	}
	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0) * 0.35);
	ALPHA = alpha;
}
