shader_type spatial;
render_mode blend_mix, unshaded, cull_back, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

// Stylized cel-shaded liquid water glob for siphon VFX.
// Two-tone sun-lit teal body, crisp seafoam Fresnel rim, glossy specular glint, and smooth near-camera fade.

uniform vec3 deep_color : source_color = vec3(0.08, 0.34, 0.48);
uniform vec3 body_color : source_color = vec3(0.22, 0.66, 0.80);
uniform vec3 rim_color : source_color = vec3(0.84, 0.96, 1.0);
uniform vec3 spec_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float opacity = 0.92;
uniform float near_fade_start = 0.14;
uniform float near_fade_end = 0.42;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(v_world_nrm);
	vec3 v = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 sun = length(atmo_sun_dir) > 0.001 ? normalize(atmo_sun_dir) : normalize(vec3(0.2, 0.9, 0.3));

	float ndl = dot(n, sun) * 0.5 + 0.5;
	float lit = smoothstep(0.36, 0.58, ndl);
	vec3 col = mix(deep_color, body_color, lit);

	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 2.3);
	float rim = smoothstep(0.30, 0.70, fres);
	col = mix(col, rim_color, rim * 0.80);

	vec3 hv = sun + v;
	vec3 h = length(hv) > 0.001 ? normalize(hv) : n;
	float spec = smoothstep(0.85, 0.93, max(dot(n, h), 0.0));
	col += spec_color * (spec * 0.65);

	col = atmo_apply_fog(col, v_world_pos, CAMERA_POSITION_WORLD);

	float near_a = smoothstep(near_fade_start, max(near_fade_end, near_fade_start + 0.05), distance(CAMERA_POSITION_WORLD, v_world_pos));
	float alpha = clamp(mix(opacity * 0.82, 1.0, clamp(rim * 0.7 + spec * 0.3, 0.0, 1.0)) * near_a, 0.0, 1.0);
	if (alpha < 0.02) {
		discard;
	}

	ALBEDO = col;
	ALPHA = alpha;
}
