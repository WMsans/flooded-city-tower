// TDM "Seascape"-inspired displaced CDLOD ocean shader with unified 3-band atmospheric fog + HDR YFog + Mie scatter.
// Geometry displacement runs 3 sea_octave() octaves in vertex() with FP-safe CDLOD geomorphing; fragment() runs
// distance-tapered 5-octave choppy normals, Fresnel sky reflection, crest subsurface glow, stormy whitecaps,
// shore depth fade, and distance-adaptive directional specular glints.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

// CDLOD per-patch instance parameters (set by Flood._emit_patch)
instance uniform float patch_size = 64.0;
instance uniform float patch_grid_res = 48.0;
instance uniform float min_lod_morph_distance = 128.0;
instance uniform float max_lod_morph_distance = 160.0;

// Seascape wave parameters (driven smoothly across day/dusk/night and weather fronts by AtmosphereDirector -> Flood)
uniform float sea_time = 0.0;
uniform float sea_height = 0.28;
uniform float sea_choppy = 2.2;
uniform float sea_freq = 0.135;
uniform vec3 sea_water_color : source_color = vec3(0.32, 0.62, 0.48);
uniform float sea_foam = 0.05;
uniform float disp_fade_start = 350.0;
uniform float disp_fade_end = 850.0;

// Base water, sky reflection, shore fade, and scene refraction/SSR compatibility uniforms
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

// Retained for FloodUnderwater / VoxelUnderwaterEffect normal wobble and subtle bed caustics
uniform float wave_speed = 1.0;
uniform float wave_strength = 1.0;
uniform float wave_scale = 0.05;
uniform sampler2D water_normal_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D water_height_tex : filter_linear_mipmap, repeat_enable;

const mat2 OCTAVE_M = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
const vec2 CAUSTIC_WIND = vec2(0.0100, 0.0060);

varying vec3 wpos;
varying float v_wave_h;
varying vec3 hl_normal;
varying float hl_dist;
varying float hl_weight;

// Bit-exact integer hash (avoids sin()-FMA rounding jumps across noise cell boundaries on Vulkan GPUs)
float sea_hash(ivec2 p) {
	uvec2 q = uvec2(p) * uvec2(1597334677u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334677u;
	n = (n ^ (n >> 16u)) * 2246822519u;
	return float(n) * (1.0 / 4294967295.0);
}

float sea_noise(vec2 p) {
	vec2 fl = floor(p);
	ivec2 i = ivec2(fl);
	vec2 f = p - fl;
	vec2 u = f * f * (3.0 - 2.0 * f);
	return -1.0 + 2.0 * mix(
		mix(sea_hash(i), sea_hash(i + ivec2(1, 0)), u.x),
		mix(sea_hash(i + ivec2(0, 1)), sea_hash(i + ivec2(1, 1)), u.x),
		u.y
	);
}

float sea_octave(vec2 uv, float choppy) {
	uv += sea_noise(uv);
	vec2 wv = 1.0 - abs(sin(uv));
	vec2 swv = abs(cos(uv));
	wv = mix(wv, swv, wv);
	float prod = max(wv.x * wv.y, 0.0);
	float ridge = max(1.0 - pow(prod, 0.65), 0.0);
	return pow(ridge, choppy);
}

// Mean height offset so displaced waves oscillate symmetrically around Flood.level
// (scaled by 0.50 alongside amp so sea_height maps directly to peak crest height above Flood.level).
float sea_mean_offset() {
	float chop_t = clamp((sea_choppy - 2.0) / 3.0, 0.0, 1.0);
	return sea_height * mix(0.39, 0.21, chop_t);
}

// 3-octave geometric wave height (for vertex displacement; sea_time is accumulated in phase space)
float sea_height_geom(vec2 xz) {
	float freq = sea_freq;
	float amp = sea_height * 0.50;
	float choppy = sea_choppy;
	vec2 uv = xz;
	uv.x *= 0.75;
	float f_scale = 1.0;
	float h = 0.0;
	for (int i = 0; i < 3; i++) {
		float ph = (1.0 + sea_time) * f_scale;
		float d = sea_octave(uv * freq + ph, choppy);
		d += sea_octave(uv * freq - ph, choppy);
		h += d * amp;
		uv = uv * OCTAVE_M;
		freq *= 1.9;
		f_scale *= 1.9;
		amp *= 0.22;
		choppy = mix(choppy, 1.0, 0.2);
	}
	return h - sea_mean_offset();
}

// 5-octave detailed wave height (for fragment normals), distance-tapered within Nyquist limits to prevent horizon sparkle
float sea_height_detail(vec2 xz, float dist) {
	float freq = sea_freq;
	float amp = sea_height * 0.50;
	float choppy = sea_choppy;
	vec2 uv = xz;
	uv.x *= 0.75;
	float f_scale = 1.0;
	float h = 0.0;
	float f2 = 1.0 - smoothstep(75.0, 260.0, dist);
	float f3 = 1.0 - smoothstep(28.0, 95.0, dist);
	float f4 = 1.0 - smoothstep(10.0, 40.0, dist);
	for (int i = 0; i < 5; i++) {
		float w = 1.0;
		if (i == 2) {
			w = f2;
		} else if (i == 3) {
			w = f3;
		} else if (i == 4) {
			w = f4;
		}
		if (w > 0.001) {
			float ph = (1.0 + sea_time) * f_scale;
			float d = sea_octave(uv * freq + ph, choppy);
			d += sea_octave(uv * freq - ph, choppy);
			h += d * amp * w;
		}
		uv = uv * OCTAVE_M;
		freq *= 1.9;
		f_scale *= 1.9;
		amp *= 0.22;
		choppy = mix(choppy, 1.0, 0.2);
	}
	return h - sea_mean_offset();
}

vec3 sea_normal(vec2 xz, float dist, out float h0) {
	float eps = clamp(dist * 0.0022, 0.05, 1.5);
	h0 = sea_height_detail(xz, dist);
	float hx = sea_height_detail(xz + vec2(eps, 0.0), dist);
	float hz = sea_height_detail(xz + vec2(0.0, eps), dist);
	return normalize(vec3(h0 - hx, eps, h0 - hz));
}

float sea_diffuse(vec3 n, vec3 l, float p) {
	return pow(clamp(dot(n, l) * 0.4 + 0.6, 0.0, 1.0), p);
}

float sea_caustic(vec2 xz, float time) {
	const float D = 4.0 / 256.0;
	vec2 w = CAUSTIC_WIND * (wave_speed * time);
	vec2 a = xz * 0.08 + w;
	vec2 b = xz * 0.06 - w;
	float l = textureQueryLod(water_normal_tex, a).x;
	vec2 n0 = textureLod(water_normal_tex, a, l).rg + textureLod(water_normal_tex, b, l).rg;
	vec2 nx = textureLod(water_normal_tex, a + vec2(D, 0.0), l).rg + textureLod(water_normal_tex, b + vec2(D, 0.0), l).rg;
	vec2 ny = textureLod(water_normal_tex, a + vec2(0.0, D), l).rg + textureLod(water_normal_tex, b + vec2(0.0, D), l).rg;
	float c = -((nx.x - n0.x) + (ny.y - n0.y)) * 3.0;
	return pow(1.0 - min(abs(c) / 0.35, 1.0), 3.0) * 0.65 + 0.35;
}

vec3 scene_view_pos(vec2 uv, mat4 inv_proj) {
	float d = max(texture(depth_tex, uv).r, 1e-7); // reverse Z: 0 is far plane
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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float vdist = length(wp - CAMERA_POSITION_WORLD);

	// FP-safe CDLOD vertex geomorphing: slides odd grid vertices onto even neighbors at LOD boundary
	float morph_span = max(max_lod_morph_distance - min_lod_morph_distance, 1e-4);
	float morph_factor = clamp((vdist - min_lod_morph_distance) / morph_span, 0.0, 1.0);
	vec2 grid_idx = round(UV * patch_grid_res);
	vec2 odd = mod(grid_idx, 2.0);
	vec2 morph_xz = odd * (patch_size / max(patch_grid_res, 1.0)) * morph_factor;
	wp.xz -= morph_xz;

	// 3-octave Seascape vertical displacement faded cleanly toward horizon (evaluated post-morph so LOD seams stay watertight)
	float post_dist = length(wp - CAMERA_POSITION_WORLD);
	float disp_fade = 1.0 - smoothstep(disp_fade_start, disp_fade_end, post_dist);
	float h = water_camera_in ? 0.0 : sea_height_geom(wp.xz) * disp_fade;
	wp.y += h;

	VERTEX.xz -= morph_xz / max(patch_size, 1e-4);
	VERTEX.y += h;
	wpos = wp;
	v_wave_h = h;
}

void fragment() {
	vec3 cam_delta = wpos - CAMERA_POSITION_WORLD;
	float frag_dist = length(cam_delta);
	vec3 v = -cam_delta / max(frag_dist, 1e-4);

	float h_detail = 0.0;
	vec3 n = sea_normal(wpos.xz, frag_dist, h_detail);
	if (!FRONT_FACING) {
		n = -n;
	}
	// Pull extreme grazing wave normals gently toward up so sky reflections never dip into black horizon bands
	bool below = !FRONT_FACING && water_camera_in;
	if (!below) {
		for (int i = 0; i < 4 && reflect(-v, n).y < 0.02; i++) {
			n = normalize(vec3(n.x * 0.5, max(n.y, 0.1), n.z * 0.5));
		}
	}

	float f_raw = clamp(1.0 - dot(n, v), 0.0, 1.0);
	float fresnel_sea = min(f_raw * f_raw * f_raw, 0.65);
	float f5 = 0.02 + 0.98 * pow(f_raw, 5.0);

	// Scene depth & shore fade against voxel terrain/buildings
	vec3 scene0 = scene_view_pos(SCREEN_UV, INV_PROJECTION_MATRIX);
	float view_dist = length(VERTEX);
	float t = max(length(scene0) - view_dist, 0.0);

	vec2 uv = SCREEN_UV;
	vec3 bed = scene0;
	if (scene_color_ready) {
		vec2 refr_off = n.xz * refraction_intensity * PROJECTION_MATRIX[1][1] / (3.0 + view_dist) * 0.015 * clamp(t, 0.0, 1.0);
		vec2 ruv = SCREEN_UV + refr_off;
		vec3 rv = scene_view_pos(ruv, INV_PROJECTION_MATRIX);
		float rt = length(rv) - view_dist;
		bool above = (INV_VIEW_MATRIX * vec4(rv, 1.0)).y > wpos.y + 0.02;
		if (rt > 0.0 && !above) {
			t = rt;
			uv = ruv;
			bed = rv;
		}
	}

	float raw_d = texture(depth_tex, SCREEN_UV).r;
	float depth_v = wpos.y - (INV_VIEW_MATRIX * vec4(scene0, 1.0)).y;
	float fade_vert = smoothstep(0.0, max(shore_fade_depth, 6.0 * fwidth(depth_v)), depth_v);
	float fade_ray = smoothstep(0.0, max(shore_fade_depth, 6.0 * fwidth(t)), t);
	float horiz_w = smoothstep(-0.08, 0.02, -v.y);
	float behind_wall = smoothstep(0.05, -0.05, depth_v);
	// Sky behind a wave crest (raw_d == 0.0) never fades; horizontal/upward views or taller walls behind a crest
	// fade by ray thickness `t` so rising silhouettes never punch holes while waterlines still soften cleanly.
	float shore_fade = (below || raw_d <= 0.0) ? 1.0 : mix(fade_vert, fade_ray, max(horiz_w, behind_wall));

	// Active celestial light direction (sun by day, opposite moon vector by night)
	float s_len = length(atmo_sun_dir);
	vec3 l_dir = s_len > 1e-4 ? (atmo_sun_dir / s_len) : normalize(vec3(0.0, 1.0, 0.8));
	if (l_dir.y < 0.0) {
		l_dir = normalize(vec3(-l_dir.x, max(-l_dir.y, 0.15), -l_dir.z));
	}

	// Sky reflection + optional SSR
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float F = mix(fresnel_sea, f5, 0.35) * shore_fade * (below ? 0.5 : 1.0);
	vec3 refl = below ? water_color : sky_reflection(reflect(-v, n));
	vec4 hit = vec4(0.0);
	if (scene_color_ready && !below && F > 0.03) {
		vec3 p0 = VERTEX + nv * (view_dist * 0.025 * (1.0 - f_raw) + 0.05);
		hit = ssr(p0, reflect(normalize(VERTEX), nv), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		hit.a *= smoothstep(0.03, 0.06, F);
		refl = mix(refl, hit.rgb, hit.a);
	}

	// Seascape refracted water body + crest subsurface glow + stormy whitecaps
	float diff_wrap = sea_diffuse(n, l_dir, 80.0);
	vec3 refr_body = water_color + diff_wrap * sea_water_color * 0.16;

	float crest_atten = max(1.0 - dot(cam_delta, cam_delta) * 0.00016, 0.0);
	float crest_h = max(mix(h_detail, v_wave_h, 0.45) + sea_height * 0.16, 0.0);
	vec3 crest_sss = sea_water_color * crest_h * 0.42 * crest_atten * shore_fade;

	float steep = clamp(1.0 - n.y, 0.0, 1.0);
	float h_norm = h_detail / max(sea_height, 0.15);
	float foam_dist = 1.0 - smoothstep(140.0, 520.0, frag_dist);
	float foam_mask = clamp(smoothstep(0.45, 1.0, h_norm * 0.65 + steep * 2.4) * sea_foam * foam_dist, 0.0, 0.85) * shore_fade;
	vec3 foam_albedo = mix(sky_horizon_color, vec3(0.92, 0.96, 1.0), 0.55);

	float alpha_body = below ? 0.0 : mix(0.45 + 0.55 * (1.0 - exp(-0.14 * t)), 1.0, clamp(fresnel_sea + foam_mask, 0.0, 1.0));
	alpha_body *= shore_fade;
	float trans = (1.0 - alpha_body) * (1.0 - F) * (below ? 1.0 - 0.9 * max(0.5 * sqrt(pow(f_raw, 4.0)), pow(f_raw, 4.0)) : 1.0);

	vec3 lit_body = mix(refr_body, foam_albedo, foam_mask);
	float refl_w = F * (1.0 - foam_mask * 0.85);

	if (scene_color_ready) {
		float caustic = 1.0;
		float caustic_w = caustic_strength * exp(-0.3 * t) * shore_fade;
		if (!below && caustic_w > 0.01) {
			vec3 bed_w = (INV_VIEW_MATRIX * vec4(bed, 1.0)).xyz;
			caustic += caustic_w * (sea_caustic(bed_w.xz, TIME) - 0.5);
		}
		vec3 scene = texture(scene_color_tex, uv).rgb * exp(-absorption * t);
		if (below) {
			vec3 rd = refract(-v, n, 1.33);
			if (dot(rd, rd) == 0.0) {
				scene = water_color;
			} else if (texture(depth_tex, uv).r == 0.0) {
				scene = sky_reflection(rd);
			}
		}
		ALBEDO = lit_body * alpha_body * (1.0 - refl_w);
		EMISSION = scene * caustic * trans + refl * refl_w + crest_sss * (1.0 - foam_mask);
		ALPHA = 1.0;
	} else {
		float a_out = max(1.0 - trans, 1e-4);
		ALBEDO = lit_body * alpha_body * (1.0 - refl_w) / a_out;
		EMISSION = (refl * refl_w + crest_sss * (1.0 - foam_mask)) / a_out;
		ALPHA = a_out;
	}

	hl_normal = nv;
	hl_dist = frag_dist;
	hl_weight = shore_fade * (1.0 - hit.a) * (1.0 - foam_mask * 0.75);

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
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float wrap = pow(clamp(dot(NORMAL, LIGHT) * 0.4 + 0.6, 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += mix(ndl, wrap, 0.25) * ATTENUATION * LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL && hl_weight > 0.0) {
		float s = clamp(2400.0 / max(hl_dist, 1.0), 24.0, 320.0);
		float nrm = (s + 8.0) / (PI * 8.0);
		float rdl = max(dot(reflect(-VIEW, hl_normal), LIGHT), 0.0);
		float sharp = pow(rdl, s) * nrm * 0.16;
		float shimmer = pow(rdl, 18.0) * 0.06;
		SPECULAR_LIGHT += (sharp + shimmer) * hl_weight * ATTENUATION * LIGHT_COLOR;
	}
}
