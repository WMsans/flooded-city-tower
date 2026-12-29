shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 splash_color : source_color = vec3(0.95, 0.98, 1.0);
uniform float sky_luminance = 1.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;
uniform float opacity = 1.0;
uniform float flood_y = 0.0;

varying float v_life;
varying float world_y;

void vertex() {
	// MultiMesh instance color alpha carries remaining lifetime (1 fresh -> 0 dead).
	v_life = COLOR.a;
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (world_y < flood_y) {
		discard;
	}
	float life = clamp(v_life, 0.0, 1.0);
	if (life <= 0.001) {
		discard;
	}
	float age = 1.0 - life;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ring_r = mix(0.16, 0.86, age);
	float band = smoothstep(ring_r - 0.10, ring_r - 0.04, r) * (1.0 - smoothstep(ring_r + 0.04, ring_r + 0.10, r));
	float fade = smoothstep(0.0, 0.25, life) * clamp(opacity, 0.0, 1.0);
	if (step(0.35, band * fade) < 0.5) {
		discard;
	}
	vec3 c = splash_color * max(sky_luminance, 0.16);
	ALBEDO = mix(c, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = clamp(band * fade, 0.0, 1.0);
}
