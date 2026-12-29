shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 rain_color : source_color = vec3(0.60, 0.70, 0.82);
uniform vec3 light_dir = vec3(0.35, 0.80, 0.45);
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;
uniform float approach = 0.0;
uniform float squall_intensity = 0.35;
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform float column_count = 36.0;
uniform float slant = 0.18;

varying float world_y;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	vec3 n = normalize(NORMAL);
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_dir), 0.0)).xyz);
	float lit = 0.55 + 0.45 * max(dot(n, l), 0.0);

	// Slanted cel-banded shafts scrolling down from the cloud deck.
	float sheared_x = UV.x + (1.0 - UV.y) * slant;
	float shaft_col = sheared_x * column_count;
	float id = floor(shaft_col);
	float local_x = fract(shaft_col);
	float seed = hash11(id + 3.17);
	float shaft = smoothstep(0.18, 0.26, local_x) * (1.0 - smoothstep(0.74, 0.82, local_x));
	float speed = 0.55 + seed * 0.75;
	float scroll = fract(UV.y * 3.0 - TIME * speed + seed * 5.0);
	float dash = step(0.18, scroll) * (1.0 - step(0.72, scroll));
	float band = step(0.55, shaft * (0.62 + 0.38 * dash));

	// Taper horizontal arc edges and the top where the deck meets the curtain.
	float edge = smoothstep(0.0, 0.16, UV.x) * smoothstep(0.0, 0.16, 1.0 - UV.x);
	float top = 1.0 - smoothstep(0.72, 1.0, UV.y);
	float alpha = band * edge * top * clamp(opacity, 0.0, 1.0);
	alpha *= mix(0.65, 1.0, clamp(squall_intensity, 0.0, 1.0));
	if (alpha < 0.18) {
		discard;
	}

	vec3 shaft_color = rain_color * (0.80 + 0.20 * lit) * max(sky_luminance, 0.40);
	ALBEDO = mix(shaft_color, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = clamp(alpha, 0.0, 0.85);
}
