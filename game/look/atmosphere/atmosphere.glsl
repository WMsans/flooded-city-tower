#[compute]
#version 450

// Post-cel atmospheric pass (AtmosphereEffect, PRE_TRANSPARENT):
// - Reconstructs world position from reverse-Z depth.
// - Applies subtle scrolling world-XZ cloud shadow modulation on upward terrain faces.
// - Optional heat-shimmer UV distortion (only when snapshot copy is active, <= 3 px, foreground-guarded).
// - Applies 3-band BotW fog + HDR YFog + Henyey-Greenstein Mie sun scatter matching atmosphere_fog.gdshaderinc.
// - Leaves sky (depth == 0.0) untouched by distance/height fog (optional horizon shimmer only).
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0) uniform sampler2D src; // color snapshot (used only when size_flags.z != 0)
layout(rgba16f, set = 0, binding = 1) uniform restrict image2D dst; // in-place read/write when size_flags.z == 0
layout(set = 0, binding = 2) uniform sampler2D depth_buf; // nearest, reverse-Z (0 = sky)
layout(set = 0, binding = 3) uniform sampler2D distort_tex; // heat_distortion_normal.png (linear repeat)
layout(set = 0, binding = 4) uniform sampler2D cloud_shadow_tex; // cloud_noise_a.png (linear repeat)

layout(set = 0, binding = 5, std140) uniform Params {
	mat4 inv_view_proj;         // clip (y down, reverse-Z) -> world
	vec4 cam_pos_flood_y;       // xyz: camera world pos, w: flood level y
	ivec4 size_flags;           // xy: render size px, z: use_snapshot (0/1), w: reserved
	vec4 fog_inner_color;       // rgb: linear
	vec4 fog_inner_params;      // x: start, y: end, z: max_alpha
	vec4 fog_scatter_color;     // rgb: linear
	vec4 fog_scatter_params;    // x: start, y: end, z: max_alpha
	vec4 fog_world_color;       // rgb: linear
	vec4 fog_world_params;      // x: start, y: end, z: max_alpha, w: density_override
	vec4 yfog_color;            // rgb: linear HDR, a: max_alpha
	vec4 yfog_params;           // x: flood_y, y: y_start, z: y_end, w: falloff
	vec4 sun_dir_mie_g;         // xyz: unit vector toward celestial light, w: mie_g
	vec4 sun_scatter_color;     // rgb: linear HDR scatter tint, a: mie_strength
	vec4 cloud_shadow_params;   // xy: wind_dir_xz, z: cloud_time, w: cloud_shadow_strength
	vec4 heat_shimmer_params;   // x: strength, y: time, z: max_px, w: reserved
} u;

// Exact average of exp(-max(y - base_y, 0.0) / falloff) along [y0, y1] (sync with atmosphere_fog.gdshaderinc).
float atmo_height_avg(float y0, float y1, float base_y, float falloff) {
	float inv_f = 1.0 / max(falloff, 1.0);
	float lo = min(y0, y1);
	float hi = max(y0, y1);
	float span = hi - lo;
	if (span < 1e-3) {
		return exp(-max(lo - base_y, 0.0) * inv_f);
	}
	float below = clamp(base_y - lo, 0.0, span);
	float above_lo = max(lo - base_y, 0.0);
	float above_hi = max(hi - base_y, 0.0);
	float int_above = (exp(-above_lo * inv_f) - exp(-above_hi * inv_f)) / inv_f;
	return clamp((below + int_above) / span, 0.0, 1.0);
}

// Henyey-Greenstein phase normalized to peak 1.0 at cos_theta == 1.0 (sync with atmosphere_fog.gdshaderinc).
float atmo_mie_phase(float cos_theta, float g) {
	float gc = clamp(g, 0.0, 0.96);
	float om = 1.0 - gc;
	float denom = max(1.0 + gc * gc - 2.0 * gc * cos_theta, 1e-4);
	return clamp(pow((om * om) / denom, 1.5), 0.0, 1.0);
}

// 3-band fog + HDR YFog + Mie forward sun scatter (sync with atmosphere_fog.gdshaderinc).
vec4 atmo_eval_fog(vec3 world_pos, vec3 cam_pos) {
	vec3 delta = world_pos - cam_pos;
	float d = length(delta);
	vec3 ray = delta / max(d, 1e-4);

	float inner_end = max(u.fog_inner_params.y, u.fog_inner_params.x + 1e-3);
	float inner_a = smoothstep(u.fog_inner_params.x, inner_end, d) * clamp(u.fog_inner_params.z, 0.0, 0.98);

	float scatter_end = max(u.fog_scatter_params.y, u.fog_scatter_params.x + 1e-3);
	float scatter_a = smoothstep(u.fog_scatter_params.x, scatter_end, d) * clamp(u.fog_scatter_params.z, 0.0, 0.98);

	float world_span = max(u.fog_world_params.y - u.fog_world_params.x, 1.0);
	float world_d = max(d - u.fog_world_params.x, 0.0);
	float world_max = clamp(u.fog_world_params.z, 0.0, 0.98);
	float k = mix(1.8, 3.0, clamp(u.fog_world_params.w, 0.0, 1.0));
	float world_a = (1.0 - exp(-k * world_d / world_span)) * world_max;

	float flood_y = u.yfog_params.x;
	float y_base = flood_y + u.yfog_params.y;
	float y_end = flood_y + u.yfog_params.z;
	float y_falloff = max(u.yfog_params.w, 1.0);
	float h_avg = atmo_height_avg(cam_pos.y, world_pos.y, y_base, y_falloff);
	float y_ceiling = 1.0 - smoothstep(y_end - y_falloff * 0.5, y_end + y_falloff, min(cam_pos.y, world_pos.y));
	float y_dist = 1.0 - exp(-d / max(world_span * 0.65, 24.0));
	float yfog_a = clamp(h_avg * max(y_ceiling, 0.15) * y_dist * clamp(u.yfog_color.a, 0.0, 0.98), 0.0, 0.98);

	float alpha = 1.0 - (1.0 - inner_a) * (1.0 - scatter_a) * (1.0 - world_a) * (1.0 - yfog_a);
	alpha = clamp(alpha, 0.0, 0.98);

	float w_sum = inner_a + scatter_a + world_a + yfog_a;
	vec3 fog_rgb = u.fog_world_color.rgb;
	if (w_sum > 1e-5) {
		fog_rgb = (
			u.fog_inner_color.rgb * inner_a +
			u.fog_scatter_color.rgb * scatter_a +
			u.fog_world_color.rgb * world_a +
			u.yfog_color.rgb * yfog_a
		) / w_sum;
	}

	vec3 sdir_raw = u.sun_dir_mie_g.xyz;
	float sun_len = length(sdir_raw);
	if (sun_len > 1e-4 && u.sun_scatter_color.a > 1e-4) {
		vec3 sdir = sdir_raw / sun_len;
		float cos_t = clamp(dot(ray, sdir), -1.0, 1.0);
		float phase = atmo_mie_phase(cos_t, u.sun_dir_mie_g.w);
		float mie_depth = smoothstep(4.0, 120.0, d);
		fog_rgb += u.sun_scatter_color.rgb * (phase * u.sun_scatter_color.a * mie_depth);
	}

	return vec4(fog_rgb, alpha);
}

vec3 world_at(ivec2 p, float depth, vec2 inv_size) {
	vec2 ndc = (vec2(p) + 0.5) * inv_size * 2.0 - 1.0;
	vec4 w = u.inv_view_proj * vec4(ndc, depth, 1.0);
	return w.xyz / w.w;
}

vec3 world_at_safe(ivec2 p, vec3 fallback, vec2 inv_size) {
	float d = texelFetch(depth_buf, p, 0).r;
	if (d <= 0.0) {
		return fallback;
	}
	return world_at(p, d, inv_size);
}

vec3 nearer(vec3 a, vec3 b) {
	return dot(a, a) > 0.0 && (dot(b, b) == 0.0 || dot(a, a) < dot(b, b)) ? a : b;
}

vec2 shimmer_offset_px(vec2 uv, float mask) {
	float t = u.heat_shimmer_params.y;
	vec2 n0 = textureLod(distort_tex, uv * vec2(3.5, 2.2) + vec2(0.03 * t, -0.18 * t), 0.0).rg * 2.0 - 1.0;
	vec2 n1 = textureLod(distort_tex, uv * vec2(6.1, 3.8) + vec2(-0.05 * t, -0.27 * t), 0.0).rg * 2.0 - 1.0;
	vec2 off = (n0 * 0.65 + n1 * 0.35) * (u.heat_shimmer_params.x * u.heat_shimmer_params.z * mask);
	float max_px = max(u.heat_shimmer_params.z, 0.0);
	float len = length(off);
	if (len > max_px && len > 1e-5) {
		off *= max_px / len;
	}
	return off;
}

void main() {
	ivec2 size = u.size_flags.xy;
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(p, size))) {
		return;
	}
	vec2 inv_size = 1.0 / vec2(size);
	vec2 uv = (vec2(p) + 0.5) * inv_size;
	ivec2 max_p = size - 1;
	bool use_snapshot = u.size_flags.z != 0;
	vec3 cam_pos = u.cam_pos_flood_y.xyz;
	float flood_y = u.cam_pos_flood_y.w;
	float raw_depth = texelFetch(depth_buf, p, 0).r;

	// Sky pixels: skip distance/height fog; optional subtle horizon heat shimmer.
	if (raw_depth <= 0.0) {
		if (!use_snapshot) {
			return;
		}
		vec2 ndc = uv * 2.0 - 1.0;
		vec4 far_w = u.inv_view_proj * vec4(ndc, 0.5, 1.0);
		vec3 ray = normalize(far_w.xyz / far_w.w - cam_pos);
		float horizon_mask = 1.0 - smoothstep(0.06, 0.25, abs(ray.y));
		vec4 col = texelFetch(src, p, 0);
		if (horizon_mask > 0.001 && u.heat_shimmer_params.x > 0.001) {
			vec2 off_px = shimmer_offset_px(uv, horizon_mask * 0.65);
			vec2 suv = clamp(uv + off_px * inv_size, inv_size * 0.5, 1.0 - inv_size * 0.5);
			ivec2 sp = clamp(ivec2(suv * vec2(size)), ivec2(0), max_p);
			if (texelFetch(depth_buf, sp, 0).r <= 0.0) {
				col = textureLod(src, suv, 0.0);
			}
		}
		imageStore(dst, p, col);
		return;
	}

	// Terrain pixels (post-cel opaque buffer).
	vec3 wp = world_at(p, raw_depth, inv_size);
	float d = length(wp - cam_pos);
	vec4 col;
	if (use_snapshot) {
		col = texelFetch(src, p, 0);
		if (u.heat_shimmer_params.x > 0.001) {
			float shimmer_mask = smoothstep(10.0, 95.0, d) * exp(-max(wp.y - flood_y, 0.0) / 80.0);
			if (shimmer_mask > 0.001) {
				vec2 off_px = shimmer_offset_px(uv, shimmer_mask);
				vec2 suv = clamp(uv + off_px * inv_size, inv_size * 0.5, 1.0 - inv_size * 0.5);
				ivec2 sp = clamp(ivec2(suv * vec2(size)), ivec2(0), max_p);
				float sd = texelFetch(depth_buf, sp, 0).r;
				// Reverse-Z: reject shifted samples that hit sky (0.0) or closer foreground silhouettes.
				if (sd > 0.0 && sd <= raw_depth + 1e-5) {
					col = textureLod(src, suv, 0.0);
				}
			}
		}
	} else {
		col = imageLoad(dst, p);
	}

	// Scrolling world-XZ cloud shadow modulation on upward terrain faces.
	float cloud_strength = u.cloud_shadow_params.w;
	if (cloud_strength > 0.001) {
		vec3 wp_r = world_at_safe(min(p + ivec2(1, 0), max_p), wp, inv_size);
		vec3 wp_l = world_at_safe(max(p - ivec2(1, 0), ivec2(0)), wp, inv_size);
		vec3 wp_d = world_at_safe(min(p + ivec2(0, 1), max_p), wp, inv_size);
		vec3 wp_u = world_at_safe(max(p - ivec2(0, 1), ivec2(0)), wp, inv_size);
		vec3 dx = nearer(wp_r - wp, wp - wp_l);
		vec3 dy = nearer(wp_d - wp, wp - wp_u);
		vec3 nrm = cross(dx, dy);
		float up = dot(nrm, nrm) > 1e-8 ? abs(normalize(nrm).y) : 1.0;
		float up_mask = smoothstep(0.3, 0.7, up);
		vec2 cloud_uv = wp.xz * 0.0038 + u.cloud_shadow_params.xy * (u.cloud_shadow_params.z * 0.012);
		float cn = textureLod(cloud_shadow_tex, cloud_uv, 0.0).r;
		float cn2 = textureLod(cloud_shadow_tex, cloud_uv * 1.73 + vec2(0.37, 0.61), 0.0).r;
		float cloud_mask = smoothstep(0.46, 0.78, mix(cn, cn2, 0.35));
		float dist_fade = 1.0 - smoothstep(260.0, 520.0, d);
		col.rgb *= mix(1.0, 0.84, cloud_mask * cloud_strength * up_mask * dist_fade);
	}

	// 3-band fog + HDR YFog + Mie forward sun scatter.
	vec4 afog = atmo_eval_fog(wp, cam_pos);
	col.rgb = mix(col.rgb, afog.rgb, afog.a);
	imageStore(dst, p, col);
}
