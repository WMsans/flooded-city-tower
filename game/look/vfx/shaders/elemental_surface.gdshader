shader_type spatial;
render_mode cull_back;

// Opaque animated lava (mode 0) / oil (mode 1) disc. Fog and cel shading come from the post passes, so this shader
// must stay opaque. Roughness below 0.5 keeps cel_outline.glsl from inking the veins and leaf_seed.glsl off it.

uniform float mode = 0.0;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D curl_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float freeze_mix = 0.0;
uniform float flow_speed = 1.0;
uniform float noise_scale = 0.38;
uniform float emissive_gain = 2.4;
uniform float disc_radius = 1.6;

varying vec2 v_world_xz;
varying vec2 v_local_xz;

void vertex() {
	v_world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	v_local_xz = VERTEX.xz;
}

void fragment() {
	float t = TIME * flow_speed * (1.0 - freeze_mix);
	vec2 curl = texture(curl_tex, v_world_xz * noise_scale * 0.6 + vec2(0.021, -0.017) * t).rg * 2.0 - 1.0;
	vec2 uv = v_world_xz * noise_scale + curl * 0.08;
	float n1 = texture(noise_tex, uv + vec2(0.017, 0.009) * t).r;
	float n2 = texture(noise_tex, uv * 1.7 - vec2(0.011, 0.023) * t).r;
	float rim = smoothstep(0.6, 1.0, length(v_local_xz) / max(disc_radius, 0.01));

	ROUGHNESS = 0.40;
	METALLIC = 0.0;
	SPECULAR = 0.0;

	if (mode < 0.5) {
		float n = n1 * 0.62 + n2 * 0.38;
		// Dark texels of the cracked noise are the molten veins between the crust islands.
		float vein = 1.0 - smoothstep(0.24, 0.52, n);
		float hot = 1.0 - smoothstep(0.08, 0.30, n);
		vein *= 1.0 - rim * 0.65;
		ALBEDO = mix(vec3(0.11, 0.08, 0.08), vec3(0.40, 0.08, 0.02), vein);
		EMISSION = mix(vec3(0.95, 0.22, 0.03), vec3(1.0, 0.72, 0.16), hot) * vein * emissive_gain
			* (0.85 + 0.15 * sin(TIME * 2.3 + n2 * 9.0));
	} else {
		float fresnel = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float swirl = n1 + n2 * 0.6 + fresnel * 0.8;
		// Only teal -> violet -> amber, never the full rainbow.
		float hue = fract(swirl) * 3.0;
		vec3 sheen = mix(vec3(0.05, 0.38, 0.36), vec3(0.30, 0.10, 0.45), clamp(hue, 0.0, 1.0));
		sheen = mix(sheen, vec3(0.45, 0.26, 0.04), clamp(hue - 1.0, 0.0, 1.0));
		sheen = mix(sheen, vec3(0.05, 0.38, 0.36), clamp(hue - 2.0, 0.0, 1.0));
		float band = smoothstep(0.52, 0.78, n1) * (0.35 + 0.65 * fresnel) * (1.0 - rim);
		vec3 frost = vec3(0.58, 0.72, 0.82) * (0.82 + 0.25 * n2);
		ALBEDO = mix(vec3(0.035, 0.038, 0.048), frost, freeze_mix);
		EMISSION = sheen * band * 0.22 * (1.0 - freeze_mix);
	}
}
