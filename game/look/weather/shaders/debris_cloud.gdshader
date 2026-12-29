shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

uniform vec3 lit_color : source_color = vec3(0.54, 0.46, 0.36);
uniform vec3 mid_color : source_color = vec3(0.30, 0.27, 0.26);
uniform vec3 shadow_color : source_color = vec3(0.11, 0.10, 0.11);
uniform vec3 rim_color : source_color = vec3(0.72, 0.56, 0.36);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform float overcast = 0.0;
uniform float opacity = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;
uniform float flood_y = 0.0;

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float ndl = dot(n, l);

	// Hard angular three-band cel ramp: burnt charcoal -> bruised slate-amber -> dusty lit.
	float mid_k = smoothstep(-0.22, -0.14, ndl);
	float lit_k = smoothstep(0.24, 0.32, ndl);
	vec3 col = mix(shadow_color, mid_color, mid_k);
	col = mix(col, lit_color, lit_k);

	// Crisp bruised rim along the faceted crown.
	float rim = pow(1.0 - max(dot(n, VIEW), 0.0), 2.0);
	float top_rim = smoothstep(0.52, 0.88, UV.y);
	float rim_k = smoothstep(0.50, 0.64, rim * 0.70 + top_rim * 0.42);
	col = mix(col, rim_color, clamp(rim_k * 0.85, 0.0, 1.0));

	float over = clamp(overcast, 0.0, 1.0);
	float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
	vec3 muted = mix(vec3(lum), col, 0.30) * 0.62;
	col = mix(col, muted, over);
	col *= max(sky_luminance, 0.16);

	// Crisp discard edge prevents depth_draw_always overlaps from flashing.
	float alpha = clamp(opacity, 0.0, 1.0) * smoothstep(0.0, 0.10, UV.y);
	if (alpha < 0.25) {
		discard;
	}

	ALBEDO = mix(col, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = alpha;
}
