shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

uniform vec3 lit_color : source_color = vec3(0.96, 0.99, 1.0);
uniform vec3 mid_color : source_color = vec3(0.76, 0.90, 0.96);
uniform vec3 shadow_color : source_color = vec3(0.48, 0.68, 0.82);
uniform vec3 rim_color : source_color = vec3(0.90, 0.98, 1.0);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform float overcast = 0.0;
uniform float opacity = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

void vertex() {
	float phase = dot(NODE_POSITION_WORLD, vec3(0.015, 0.010, 0.017)) + UV.y * 2.2;
	VERTEX += NORMAL * sin(TIME * 0.32 + phase) * 1.1;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float ndl = dot(n, l);

	// Three-step glacial cel ramp: cool cyan shadow -> pale sky -> snow white.
	float mid_k = smoothstep(-0.22, -0.10, ndl);
	float lit_k = smoothstep(0.28, 0.40, ndl);
	vec3 col = mix(shadow_color, mid_color, mid_k);
	col = mix(col, lit_color, lit_k);

	// Crisp luminous icy rim wrapping the silhouette and top billows.
	float rim = pow(1.0 - max(dot(n, VIEW), 0.0), 2.2);
	float top_hi = smoothstep(0.55, 0.85, UV.y);
	float rim_k = smoothstep(0.50, 0.66, rim * 0.62 + top_hi * 0.55 + max(dot(-VIEW, l), 0.0) * 0.25);
	col = mix(col, rim_color, clamp(rim_k * 0.9, 0.0, 1.0));

	float over = clamp(overcast, 0.0, 1.0);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 muted = mix(vec3(lum), col, 0.55) * 0.82;
	col = mix(col, muted, over);
	col *= max(sky_luminance, 0.16);

	float alpha = clamp(opacity, 0.0, 1.0) * smoothstep(0.0, 0.12, UV.y);
	if (alpha < 0.25) {
		discard;
	}

	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = alpha;
}
