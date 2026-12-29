shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

uniform vec3 lit_color : source_color = vec3(0.58, 0.54, 0.78);
uniform vec3 mid_color : source_color = vec3(0.34, 0.31, 0.55);
uniform vec3 shadow_color : source_color = vec3(0.14, 0.13, 0.28);
uniform vec3 rim_color : source_color = vec3(0.88, 0.86, 1.0);
uniform vec3 flash_color : source_color = vec3(0.86, 0.80, 1.0);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform float overcast = 0.0;
uniform float opacity = 1.0;
uniform float sheet_flash = 0.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	float phase = dot(NODE_POSITION_WORLD, vec3(0.017, 0.011, 0.019)) + UV.y * 2.4;
	VERTEX += NORMAL * sin(TIME * 0.35 + phase) * 1.6;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float ndl = dot(n, l);

	// Three hard cel bands: deep indigo shadow -> storm violet -> pale violet lit.
	float mid_k = smoothstep(-0.24, -0.12, ndl);
	float lit_k = smoothstep(0.26, 0.38, ndl);
	vec3 col = mix(shadow_color, mid_color, mid_k);
	col = mix(col, lit_color, lit_k);

	// Bright silver-lavender rim along the towering top and outer silhouette.
	float rim = pow(1.0 - max(dot(n, VIEW), 0.0), 2.4);
	float top_rim = smoothstep(0.80, 0.96, UV.y);
	float rim_k = max(top_rim, smoothstep(0.45, 0.65, rim));
	col = mix(col, rim_color, clamp(rim_k * 0.85, 0.0, 1.0));

	float over = clamp(overcast, 0.0, 1.0);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 muted = mix(vec3(lum), col, 0.42) * 0.72;
	col = mix(col, muted, over);
	col *= max(sky_luminance, 0.16);

	// Internal sheet lightning pulses: COLOR.r masks the anvil core, scrolling
	// noise breaks the flash into crawling violet-white sheets visible even at midday.
	float core = clamp(COLOR.r, 0.0, 1.0);
	float sheet = vnoise(UV * vec2(7.0, 4.0) + vec2(TIME * 0.85, -TIME * 1.35));
	sheet = 0.65 * sheet + 0.35 * vnoise(UV * vec2(13.0, 9.0) - vec2(TIME * 1.4, TIME * 0.6));
	float pulse = clamp(sheet_flash, 0.0, 1.5) * core * smoothstep(0.26, 0.76, sheet);
	col += flash_color * pulse * 1.55;

	float alpha = clamp(opacity, 0.0, 1.0) * smoothstep(0.0, 0.10, UV.y);
	if (alpha < 0.25) {
		discard;
	}

	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = alpha;
}
