shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

uniform vec3 lit_color : source_color = vec3(1.0, 0.97, 0.90);
uniform vec3 mid_color : source_color = vec3(0.82, 0.87, 0.95);
uniform vec3 shadow_color : source_color = vec3(0.48, 0.58, 0.76);
uniform vec3 rim_color : source_color = vec3(1.0, 0.93, 0.70);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform float overcast = 0.0;
uniform float opacity = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

void vertex() {
	// Slow billowing puff wobble, phase anchored in world space so clouds do not pulse in sync.
	float phase = dot(NODE_POSITION_WORLD, vec3(0.017, 0.011, 0.019)) + UV.y * 2.4;
	VERTEX += NORMAL * sin(TIME * 0.4 + phase) * 1.3;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float ndl = dot(n, l);

	// Three-step cel ramp: shadow -> mid -> lit.
	float mid_k = smoothstep(-0.20, -0.10, ndl);
	float lit_k = smoothstep(0.30, 0.40, ndl);
	vec3 col = mix(shadow_color, mid_color, mid_k);
	col = mix(col, lit_color, lit_k);

	// Crisp backlit rim.
	float rim = pow(1.0 - max(dot(n, VIEW), 0.0), 2.5) * max(dot(-VIEW, l), 0.0);
	col += rim_color * rim;

	// Overcast desaturates/darkens, sky luminance carries clouds through dusk into night.
	float over = clamp(overcast, 0.0, 1.0);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 muted = mix(vec3(lum), col, 0.35) * 0.68;
	col = mix(col, muted, over);
	col *= max(sky_luminance, 0.16);

	// Cel edge dissolve at the base; discard keeps depth_draw_always from flashing overlapping lobes.
	float alpha = clamp(opacity, 0.0, 1.0) * smoothstep(0.0, 0.14, UV.y);
	if (alpha < 0.25) {
		discard;
	}

	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = alpha;
}
