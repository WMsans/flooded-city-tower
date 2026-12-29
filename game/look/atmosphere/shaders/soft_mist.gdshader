shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/atmosphere/atmosphere_fog.gdshaderinc"

// BotW Effect_Smoke-inspired airy mist/smoke billboard shader for MultiMeshInstance3D and GPUParticles3D.
// Combines an invisible radial Gaussian brush (or optional puff_tex silhouette) with dual-scrolling
// seamless billow + wisp layers, curl normal-map UV warping, unrotated flow/lighting coordinates,
// world-space directional sun + sky soft-wrap shading, depth soft-fade, and unified 3-band fog.
//
// MultiMesh convention (use_instance_custom = 1.0):
//   INSTANCE_CUSTOM.x = phase, .y = erosion_progress, .z = tint_mix, .w = alpha_mul
// GPUParticles3D convention (use_instance_custom = 0.0):
//   Particle COLOR carries fade-in/out alpha & tint; INSTANCE_CUSTOM.x = seed/phase, .y = normalized age.

uniform float use_gaussian_envelope = 1.0;
uniform float envelope_power = 1.40;
uniform sampler2D puff_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;

uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D curl_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform vec3 base_color : source_color = vec3(0.68, 0.72, 0.78);
uniform vec3 lit_color : source_color = vec3(0.95, 0.96, 0.94);
uniform vec3 rim_color : source_color = vec3(1.0, 0.96, 0.88);
uniform float rim_strength = 0.20;
uniform float sun_lit_weight = 0.60;
uniform float backscatter_strength = 0.22;
uniform float opacity = 0.42;
uniform float emissive_gain = 1.0;
uniform float fog_strength = 1.0;

uniform float use_instance_custom = 1.0;
uniform float noise_scale = 1.55;
uniform vec2 scroll_speed = vec2(0.03, -0.09);
uniform float noise_influence = 0.85;
uniform float detail_scale = 1.15;
uniform vec2 detail_scroll = vec2(-0.02, -0.055);
uniform float detail_influence = 0.65;
uniform float curl_scale = 1.10;
uniform vec2 curl_scroll = vec2(0.015, -0.04);
uniform float warp_strength = 0.105;

uniform float erode_amount = 0.04;
uniform float erode_strength = 0.42;
uniform float erode_softness = 0.52;
uniform float tint_mix_base = 0.0;
uniform float spin_speed = 0.0;
uniform float rotate_by_phase = 0.0;

uniform float soft_fade_dist = 2.4;
uniform float near_fade_start = 0.8;
uniform float near_fade_end = 2.6;
uniform float flood_y = -1000000.0;
uniform float water_fade_dist = 0.45;

uniform float use_shelter = 0.0;
uniform sampler2D roof_height_tex : filter_nearest, repeat_disable;
uniform vec2 grid_origin_xz = vec2(0.0);
uniform float grid_span = 36.0;

varying vec3 v_world_pos;
varying vec2 v_unrot_uv;
varying vec2 v_dome_xy;
varying vec3 v_sun_local;
varying vec3 v_up_local;
varying float v_phase;
varying float v_erosion;
varying float v_tint_mix;
varying float v_alpha_mul;

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);

	if (use_instance_custom > 0.5) {
		bool custom_set = dot(abs(INSTANCE_CUSTOM), vec4(1.0)) > 0.0001;
		v_phase = INSTANCE_CUSTOM.x;
		v_erosion = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
		v_tint_mix = clamp(INSTANCE_CUSTOM.z, 0.0, 1.0);
		v_alpha_mul = custom_set ? clamp(INSTANCE_CUSTOM.w, 0.0, 1.0) : 1.0;
	} else {
		v_phase = INSTANCE_CUSTOM.x;
		v_erosion = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
		v_tint_mix = clamp(tint_mix_base, 0.0, 1.0);
		v_alpha_mul = 1.0;
	}

	float ang = v_phase * rotate_by_phase + TIME * spin_speed;
	float ca = cos(ang);
	float sa = sin(ang);
	vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
	vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 r = cam_right * ca + cam_up * sa;
	vec3 u = -cam_right * sa + cam_up * ca;

	mat4 bb = mat4(
		vec4(r * sx, 0.0),
		vec4(u * sy, 0.0),
		vec4(cam_fwd, 0.0),
		vec4(center, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	v_world_pos = center + r * (VERTEX.x * sx) + u * (VERTEX.y * sy);

	// Unrotated camera-space quad coordinates: +X right, +Y up.
	// Keeps scrolling noise flow and dome lighting world-locked even when billboards rotate.
	float qx = UV.x * 2.0 - 1.0;
	float qy = 1.0 - UV.y * 2.0;
	vec2 dome = vec2(qx * ca - qy * sa, qx * sa + qy * ca);
	v_dome_xy = dome;
	v_unrot_uv = dome * 0.5 + 0.5;

	float sun_len = length(atmo_sun_dir);
	vec3 sdir = sun_len > 1e-4 ? (atmo_sun_dir / sun_len) : vec3(0.0, 1.0, 0.0);
	v_sun_local = vec3(dot(sdir, cam_right), dot(sdir, cam_up), dot(sdir, cam_fwd));
	v_up_local = vec3(cam_right.y, cam_up.y, cam_fwd.y);
}

float roof_height_at(vec2 wxz) {
	vec2 uv = (wxz - grid_origin_xz) / max(grid_span, 0.001) + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 100000.0;
	}
	return texture(roof_height_tex, uv).r;
}

void fragment() {
	if (v_world_pos.y < flood_y) {
		discard;
	}
	if (use_shelter > 0.5) {
		float roof_y = roof_height_at(v_world_pos.xz);
		if (roof_y < 5000.0 && v_world_pos.y < roof_y) {
			discard;
		}
	}

	float env;
	if (use_gaussian_envelope > 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float r2 = dot(p, p);
		env = exp(-r2 * max(envelope_power, 0.5)) * (1.0 - smoothstep(0.38, 1.0, sqrt(r2)));
	} else {
		env = texture(puff_tex, UV).a;
	}

	vec2 curl_uv = v_unrot_uv * curl_scale + curl_scroll * TIME + vec2(v_phase * 0.29, v_phase * 0.53);
	vec2 warp = (texture(curl_tex, curl_uv).rg * 2.0 - 1.0) * warp_strength * mix(0.65, 1.35, v_erosion);

	vec2 n1_uv = v_unrot_uv * noise_scale + scroll_speed * TIME + vec2(v_phase * 0.37, v_phase * 0.61) + warp;
	vec2 n2_uv = v_unrot_uv * detail_scale + detail_scroll * TIME + vec2(v_phase * 0.71, v_phase * 0.23) - warp * 0.55;
	// Remap seamless noise maps so wisps carve genuine transparent gaps inside the Gaussian brush,
	// breaking up any circular/oval silhouette even on close-up particles.
	float n1 = smoothstep(0.12, 0.76, texture(noise_tex, n1_uv).r);
	float n2 = smoothstep(0.14, 0.74, texture(detail_tex, n2_uv).r);

	float cloud = mix(1.0, mix(0.06, 1.0, n1), clamp(noise_influence, 0.0, 1.0))
		* mix(1.0, mix(0.22, 1.0, n2), clamp(detail_influence, 0.0, 1.0));
	// Lift midtones after multiplying two layers so billow ridges reach full density while wispy valleys stay airy.
	cloud = pow(clamp(cloud, 0.0, 1.0), 0.62);
	float erode = clamp(erode_amount + v_erosion * erode_strength, 0.0, 0.88);
	float softness = max(erode_softness, 0.12);
	float mask = smoothstep(erode, erode + softness, env * cloud);

	float near_fade = smoothstep(near_fade_start, max(near_fade_end, near_fade_start + 0.05), distance(CAMERA_POSITION_WORLD, v_world_pos));
	float water_fade = water_fade_dist > 0.001 ? smoothstep(flood_y, flood_y + water_fade_dist, v_world_pos.y) : 1.0;

	float soft_depth = 1.0;
	if (soft_fade_dist > 0.001) {
		float d_raw = max(texture(depth_tex, SCREEN_UV).r, 1e-7); // Reverse Z: 0 is far plane
		vec4 scene_vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d_raw, 1.0);
		float depth_diff = length(scene_vp.xyz / scene_vp.w) - length(VERTEX);
		soft_depth = smoothstep(0.0, soft_fade_dist, depth_diff);
	}

	float alpha = mask * opacity * v_alpha_mul * COLOR.a * near_fade * water_fade * soft_depth;
	if (alpha < 0.003) {
		discard;
	}

	// World-space soft-wrap dome lighting locked to sun & sky (never spins with rotating quads).
	// Attenuate sun direction & backscatter below the horizon so night mist falls back cleanly to sky-up wrap.
	float sun_len = length(atmo_sun_dir);
	vec3 sdir = sun_len > 1e-4 ? (atmo_sun_dir / sun_len) : vec3(0.0, 1.0, 0.0);
	float sun_above = smoothstep(-0.05, 0.15, sdir.y);

	vec3 n_cam = normalize(vec3(
		v_dome_xy.x + (n1 - 0.5) * 0.24,
		v_dome_xy.y + (n2 - 0.5) * 0.24,
		0.82
	));
	float sun_wrap = clamp(dot(n_cam, v_sun_local) * 0.5 + 0.5, 0.0, 1.0);
	float sky_wrap = clamp(dot(n_cam, v_up_local) * 0.5 + 0.5, 0.0, 1.0);
	float lit_k = clamp(mix(sky_wrap, sun_wrap, clamp(sun_lit_weight, 0.0, 1.0) * sun_above) * 0.78 + v_tint_mix * 0.22, 0.0, 1.0);
	vec3 col = mix(base_color, lit_color, smoothstep(0.08, 0.92, lit_k));

	float edge = clamp(1.0 - mask * 0.70, 0.0, 1.0);
	vec3 ray_dir = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float cos_sun = clamp(dot(ray_dir, sdir), 0.0, 1.0);
	float backscatter = pow(cos_sun, 3.0) * backscatter_strength * sun_above * (1.0 - mask * 0.45);
	col += rim_color * (rim_strength * edge * (0.35 + 0.65 * lit_k) + backscatter);

	col *= COLOR.rgb * max(emissive_gain, 0.0);
	vec4 fog_eval = atmo_eval_fog(v_world_pos, CAMERA_POSITION_WORLD);
	// Preserve natural atmospheric perspective while letting distant landmark plumes stay readable
	// through calm daytime haze; dense Fog Night (fog_eval.a -> 0.95) still obscures them cleanly.
	float fog_k = mix(clamp(fog_strength, 0.0, 1.0), 1.0, smoothstep(0.70, 0.95, fog_eval.a));
	col = mix(col, fog_eval.rgb, fog_eval.a * fog_k);

	ALBEDO = col;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
