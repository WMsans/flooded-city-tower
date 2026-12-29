shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 outer_color : source_color = vec3(0.06, 0.05, 0.05);
uniform vec3 ring_color : source_color = vec3(1.0, 0.34, 0.08);
uniform vec3 inner_color : source_color = vec3(1.0, 0.76, 0.28);
uniform float opacity = 1.0;
uniform float flood_y = 0.0;

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);

	// Bold dark outer boundary fixing the landing footprint.
	float outer_ring = smoothstep(0.66, 0.72, r) * (1.0 - smoothstep(0.84, 0.92, r));
	float fill = (1.0 - smoothstep(0.65, 0.86, r)) * 0.16;

	// Bright amber-red inner ring shrinks toward the centre and snaps tight at impact.
	float k = clamp(progress, 0.0, 1.0);
	float ease = pow(k, 1.6);
	float inner_r = mix(0.62, 0.10, ease);
	float thickness = mix(0.11, 0.055, ease);
	float inner_ring = smoothstep(inner_r - thickness, inner_r - thickness * 0.5, r)
		* (1.0 - smoothstep(inner_r + thickness * 0.5, inner_r + thickness, r));
	float pulse = 1.0 + 0.25 * sin(TIME * (10.0 + 18.0 * k));

	vec3 col = outer_color;
	float alpha = max(outer_ring * 0.82, fill);
	if (inner_ring > 0.01) {
		vec3 ring_c = mix(ring_color, inner_color, clamp(k * 1.2, 0.0, 1.0)) * pulse;
		col = mix(col, ring_c, inner_ring);
		alpha = max(alpha, inner_ring * (0.92 + 0.08 * ease));
	}
	if (alpha < 0.04) {
		discard;
	}
	ALBEDO = col;
	ALPHA = clamp(alpha * clamp(opacity, 0.0, 1.0), 0.0, 1.0);
}
