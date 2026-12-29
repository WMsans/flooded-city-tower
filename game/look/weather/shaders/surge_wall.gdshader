shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

uniform vec3 crest_color : source_color = vec3(0.28, 0.62, 0.62);
uniform vec3 mid_color : source_color = vec3(0.06, 0.26, 0.31);
uniform vec3 under_color : source_color = vec3(0.02, 0.11, 0.15);
uniform vec3 foam_turquoise : source_color = vec3(0.55, 1.15, 1.05);
uniform vec3 foam_amber : source_color = vec3(1.25, 0.68, 0.20);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform float overcast = 0.0;
uniform float opacity = 1.0;
uniform float approach = 0.0;
uniform float squall_intensity = 0.35;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;
uniform float flood_y = 0.0;

varying float world_y;
varying float v_wave;

void vertex() {
	float churn = 0.55 + 0.75 * clamp(squall_intensity, 0.0, 1.0);
	float world_phase = dot(NODE_POSITION_WORLD, vec3(0.007, 0.004, 0.009));
	float wave = sin(UV.x * 18.0 + TIME * 1.1 * churn + world_phase)
		+ 0.55 * sin(UV.x * 31.0 - TIME * 1.7 * churn + UV.y * 4.0 + world_phase * 1.7);
	// Positive-only crest lift keeps the base pinned to y = 0 while the top rolls.
	float crest_weight = smoothstep(0.02, 0.85, UV.y);
	VERTEX.y += (wave * 0.5 + 0.5) * 26.0 * crest_weight;
	VERTEX.x += sin(TIME * 0.8 * churn + UV.y * 5.0 + world_phase) * 10.0 * crest_weight;
	VERTEX.z += cos(TIME * 0.7 * churn + UV.x * 6.0 + world_phase) * 10.0 * crest_weight;
	v_wave = wave;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float ndl = dot(n, l);
	float squall = clamp(squall_intensity, 0.0, 1.0);
	float sector = floor(UV.x * 14.0);
	float seed = fract(sin(sector * 12.9898 + 4.1414) * 43758.5453);
	float rolling = 0.5 + 0.5 * sin(UV.y * 12.0 - TIME * (1.2 + 0.6 * squall) + v_wave * 0.6 + UV.x * 9.0);

	// Deep teal body: dark underbelly -> mid face -> pale crest.
	float body_k = smoothstep(0.08, 0.75, UV.y);
	vec3 col = mix(under_color, mid_color, body_k);
	col = mix(col, crest_color, smoothstep(0.62, 0.98, UV.y) * (0.55 + 0.30 * rolling));
	col *= 0.72 + 0.28 * smoothstep(-0.45, 0.55, ndl);
	// Crisp cel churn bands rolling up the crest.
	float band = smoothstep(0.55, 0.80, rolling);
	col = mix(col, crest_color * 1.08, band * 0.34 * smoothstep(0.35, 0.9, UV.y));

	// Eerie glowing turquoise-amber foam rim hugging the horizon base.
	float rim_y = 1.0 - smoothstep(0.0, 0.30, UV.y);
	float foam_noise = 0.5 + 0.5 * sin(UV.x * 46.0 + TIME * 1.6 + v_wave * 1.4 + seed * 6.283);
	float foam = smoothstep(0.52, 0.88, foam_noise) * rim_y;
	vec3 foam_col = mix(foam_turquoise, foam_amber,
		smoothstep(0.35, 0.9, 0.5 + 0.5 * sin(UV.x * 17.0 - TIME * 0.9 + seed * 4.0)));
	col += foam_col * foam * 1.10;

	float over = clamp(overcast, 0.0, 1.0);
	col = mix(col, col * 0.72, over * 0.55);
	col *= max(sky_luminance, 0.18);

	float alpha = clamp(opacity, 0.0, 1.0) * (0.92 + 0.08 * rolling);
	if (alpha < 0.25) {
		discard;
	}

	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0) * 0.6);
	ALPHA = alpha;
}
