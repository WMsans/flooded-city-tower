// Game-local flood surface water shader mirroring addons/dk_voxel/water/voxel_water.gdshaderinc
// with shared wave math and unified atmospheric 3-band fog + HDR YFog + Mie sun scatter on the horizon.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

#include "res://addons/dk_voxel/water/water_waves.gdshaderinc"
#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

uniform vec3 water_color : source_color = vec3(0.06, 0.28, 0.36);
uniform vec3 absorption = vec3(0.30, 0.10, 0.07);
uniform float refraction_intensity = 2.0;
uniform float shore_fade_depth = 0.75;
uniform float side_thickness = 3.0;
uniform sampler2D scene_color_tex : filter_linear, repeat_disable;
uniform bool scene_color_ready = false;
uniform bool water_camera_in = false;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform int ssr_steps = 10;
const float SSR_GROWTH = 1.3;
uniform float ssr_max_distance = 60.0;
uniform vec3 sky_color : source_color = vec3(0.16, 0.36, 0.78);
uniform vec3 sky_horizon_color : source_color = vec3(0.72, 0.82, 0.92);
uniform float sky_curve = 0.15;
uniform float caustic_strength = 1.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 hl_normal;
varying vec3 hl_geo;
varying float hl_weight;
varying float hl_far;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = mat3(MODEL_MATRIX) * NORMAL;
}

vec3 scene_view_pos(vec2 uv, mat4 inv_proj) {
	float d = max(texture(depth_tex, uv).r, 1e-7); // reverse Z: 0 is the far plane
	vec4 p = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return p.xyz / p.w;
}

vec3 sky_reflection(vec3 dir) {
	float c = max(1.0 - acos(clamp(dir.y, -1.0, 1.0)) / (PI * 0.5), 0.0);
	return mix(sky_horizon_color, sky_color, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
}

vec4 ssr(vec3 p, vec3 r, mat4 proj, mat4 inv_proj) {
	float len = ssr_max_distance;
	if (r.z > 0.0) {
		len = clamp((-p.z - 0.1) / r.z, 0.01, len);
	}
	vec3 stp = r * (len * (SSR_GROWTH - 1.0) / (pow(SSR_GROWTH, float(ssr_steps)) - 1.0));
	vec3 a = p;
	vec4 behind = vec4(0.0);
	for (int i = 0; i < ssr_steps; i++) {
		vec3 b = a + stp;
		vec4 c = proj * vec4(b, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (b.z > -0.01 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			break;
		}
		float dz = scene_view_pos(uv, inv_proj).z - b.z;
		if (dz > 0.0 && behind.a == 0.0) {
			vec2 e = min(uv, 1.0 - uv);
			behind = vec4(uv, 1.0, smoothstep(0.0, 0.06, min(e.x, e.y)) + 1e-4);
		}
		if (dz > 0.0 && dz < max(abs(stp.z) * 1.5, 0.3)) {
			for (int k = 0; k < 4; k++) {
				vec3 m = (a + b) * 0.5;
				c = proj * vec4(m, 1.0);
				uv = c.xy / c.w * 0.5 + 0.5;
				if (scene_view_pos(uv, inv_proj).z > m.z) {
					b = m;
				} else {
					a = m;
				}
			}
			c = proj * vec4(b, 1.0);
			uv = c.xy / c.w * 0.5 + 0.5;
			vec2 e = min(uv, 1.0 - uv);
			float edge = smoothstep(0.0, 0.06, min(e.x, e.y));
			return vec4(texture(scene_color_tex, uv).rgb, edge);
		}
		a = b;
		stp *= SSR_GROWTH;
	}
	return behind.a > 0.0 ? vec4(texture(scene_color_tex, behind.xy).rgb, behind.a) : vec4(0.0);
}

void fragment() {
	vec3 ng = normalize(wnrm) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);

	vec3 a = abs(ng);
	vec3 tu = a.y >= max(a.x, a.z) ? vec3(1.0, 0.0, 0.0) : (a.x >= a.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 tv = a.y >= max(a.x, a.z) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 T = normalize(tu - ng * dot(ng, tu));
	vec3 B = normalize(tv - ng * dot(ng, tv) - T * dot(T, tv));
	vec2 plane = vec2(dot(wpos, tu), dot(wpos, tv));
	float fresnel_geo = clamp(1.0 - dot(ng, v), 0.0, 1.0);
	vec3 nlt;
	vec3 nt = water_wave_normal(plane, vec3(dot(v, T), dot(v, B), dot(v, ng)), TIME, fresnel_geo, nlt);
	vec3 n = normalize(T * nt.x + B * nt.y + ng * nt.z);
	vec3 nl = normalize(T * nlt.x + B * nlt.y + ng * nlt.z);
	float fresnel = clamp(1.0 - dot(n, v), 0.0, 1.0);

	float frag_dist = length(VERTEX);
	vec3 scene0 = scene_view_pos(SCREEN_UV, INV_PROJECTION_MATRIX);
	float t = length(scene0) - frag_dist;

	vec2 drift = texture(water_normal_tex, plane * (wave_scale * 0.5) - WATER_WIND * (0.7 * wave_speed * TIME)).rg * 2.0 - 1.0;
	vec2 uv = SCREEN_UV + drift * refraction_intensity * PROJECTION_MATRIX[1][1] / (3.0 + frag_dist) * 0.02 * clamp(t, 0.0, 1.0);
	vec3 rv = scene_view_pos(uv, INV_PROJECTION_MATRIX);
	float rt = length(rv) - frag_dist;
	bool above = ng.y > 0.5 && (INV_VIEW_MATRIX * vec4(rv, 1.0)).y > wpos.y + 0.02;
	vec3 bed = rv;
	if (rt > 0.0 && !above) {
		t = rt;
	} else {
		uv = SCREEN_UV;
		bed = scene0;
	}
	if (ng.y <= 0.5) {
		t = min(t, side_thickness);
	}

	float f4 = pow(fresnel, 4.0);
	bool below = !FRONT_FACING && water_camera_in;
	float alpha = below ? 0.0 : mix(0.25 + 0.75 * (1.0 - exp(-0.075 * max(t, 0.0))), 1.0, f4);
	float depth_v = wpos.y - (INV_VIEW_MATRIX * vec4(scene0, 1.0)).y;
	float shore_fade = below ? 1.0
			: ng.y > 0.5 ? smoothstep(0.0, max(shore_fade_depth, 6.0 * fwidth(depth_v)), depth_v)
			: smoothstep(0.0, 0.15, t);
	alpha *= shore_fade;

	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float F = (0.02 + 0.98 * pow(fresnel, 5.0)) * shore_fade * (below ? 0.5 : 1.0);
	vec3 refl = below ? water_color : sky_reflection(reflect(-v, n));
	vec4 hit = vec4(0.0);
	if (scene_color_ready && F > 0.025) {
		vec3 p0 = VERTEX + nv * (frag_dist * 0.025 * (1.0 - fresnel) + 0.05);
		hit = ssr(p0, reflect(normalize(VERTEX), nv), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		hit.a *= smoothstep(0.025, 0.05, F);
		refl = mix(refl, hit.rgb, hit.a);
	}

	hl_normal = normalize((VIEW_MATRIX * vec4(nl, 0.0)).xyz);
	hl_geo = normalize((VIEW_MATRIX * vec4(ng, 0.0)).xyz);
	hl_far = smoothstep(0.5, 3.0, textureQueryLod(water_normal_tex, plane * (wave_scale * 4.0)).x);
	hl_weight = shore_fade * (1.0 - hit.a);

	float trans = (1.0 - alpha) * (1.0 - F) * (below ? 1.0 - 0.9 * max(0.5 * sqrt(f4), f4) : 1.0);

	if (scene_color_ready) {
		float caustic = 1.0;
		float caustic_w = caustic_strength * exp(-0.3 * max(t, 0.0)) * shore_fade;
		if (ng.y > 0.5 && caustic_w > 0.01) {
			vec3 bed_w = (INV_VIEW_MATRIX * vec4(bed, 1.0)).xyz;
			caustic += caustic_w * (water_caustic(bed_w.xz, TIME) - 0.5);
		}
		vec3 scene = texture(scene_color_tex, uv).rgb * exp(-absorption * max(t, 0.0));
		if (below) {
			vec3 rd = refract(-v, n, 1.33);
			if (dot(rd, rd) == 0.0) {
				scene = water_color;
			} else if (texture(depth_tex, uv).r == 0.0) {
				scene = sky_reflection(rd);
			}
		}
		ALBEDO = water_color * alpha * (1.0 - F);
		EMISSION = scene * caustic * trans + refl * F;
		ALPHA = 1.0;
	} else {
		float a_out = max(1.0 - trans, 1e-4);
		ALBEDO = water_color * alpha * (1.0 - F) / a_out;
		EMISSION = refl * F / a_out;
		ALPHA = a_out;
	}

	if (!below) {
		vec4 afog = atmo_eval_fog(wpos, CAMERA_POSITION_WORLD);
		ALBEDO *= (1.0 - afog.a);
		EMISSION = EMISSION * (1.0 - afog.a) + afog.rgb * afog.a;
		hl_weight *= (1.0 - afog.a);
	}

	NORMAL = nv;
	METALLIC = 0.0;
	ROUGHNESS = 0.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL && hl_weight > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float nh = max(dot(hl_normal, h), 0.0);
		float nl = max(dot(hl_normal, LIGHT), 0.0);
		float mult = mix(pow(nl / max(dot(hl_geo, LIGHT), 0.17) * 1.1, 4.0) * 0.24, 0.24, hl_far);
		float a2 = pow(mix(0.015, 0.1, hl_far), 2.0);
		float q = nh * nh * (a2 - 1.0) + 1.0;
		float vh = max(dot(VIEW, h), 0.05);
		float f = 0.02 + 0.98 * pow(1.0 - vh, 5.0);
		SPECULAR_LIGHT += a2 / (PI * q * q) * f * 0.25 / (vh * vh) * nl * mult * hl_weight * ATTENUATION * LIGHT_COLOR / PI;
	}
}
