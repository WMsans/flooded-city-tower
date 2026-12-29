shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 band_color : source_color = vec3(1.0, 0.56, 0.20);
uniform vec3 core_color : source_color = vec3(1.0, 0.83, 0.46);
uniform vec3 ring_color : source_color = vec3(1.0, 0.70, 0.32);
uniform vec3 line_color : source_color = vec3(1.0, 0.90, 0.62);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;
uniform float approach = 0.0;
uniform float squall_intensity = 0.35;
uniform float flare = 0.0;
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform float ring_count = 7.0;
uniform float line_count = 46.0;

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	float over = clamp(flare + squall_intensity * 0.35, 0.0, 1.0);
	float pulse = mix(1.0, 3.4, over);

	// Wide burnt-orange / ochre mirago band strongest along the horizon.
	float horizon_band = 1.0 - smoothstep(0.0, 0.72, UV.y);

	// Wavy vertical distortion lines that shimmy faster during thermal flares.
	float wave = sin(UV.y * 18.0 + TIME * 1.7 * pulse + floor(UV.x * line_count) * 0.7);
	float lx = fract(UV.x * line_count + wave * 0.12);
	float line = smoothstep(0.40, 0.48, lx) * (1.0 - smoothstep(0.52, 0.60, lx));
	float lanes = line * horizon_band * 0.85;

	// Animated concentric heat-halo rings pulsing out from the horizon base.
	vec2 c = vec2((UV.x - 0.5) * 2.0, UV.y * 0.9 - 0.04);
	float radial = length(c);
	float rings = sin(radial * ring_count * 6.28318 - TIME * 2.6 * pulse);
	float ring_band = smoothstep(0.35, 0.55, rings);
	float ring_fade = 1.0 - smoothstep(0.55, 1.15, radial);
	float halos = ring_band * ring_fade * 0.55;

	float appr = clamp(approach, 0.0, 1.0);
	float body = horizon_band * (0.45 + 0.35 * over) * mix(0.82, 1.0, appr);
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(0.0, 0.18, 1.0 - UV.x);
	float shimmer = 0.85 + 0.15 * sin(UV.x * 34.0 + TIME * 1.4 * pulse);
	float alpha = clamp(opacity, 0.0, 1.0) * edge * shimmer * clamp(body + lanes + halos, 0.0, 1.0);
	if (alpha < 0.04) {
		discard;
	}

	vec3 col = mix(band_color, core_color, horizon_band * 0.75);
	col = mix(col, ring_color, clamp(halos * 1.4, 0.0, 1.0));
	col = mix(col, line_color, clamp(lanes * 0.9, 0.0, 1.0));
	col *= max(sky_luminance, 0.16) * (0.92 + 0.18 * over);

	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = clamp(alpha, 0.0, 0.80);
}
