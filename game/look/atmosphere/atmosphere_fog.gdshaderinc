// Shared BotW-inspired 3-band fog + HDR YFog + Mie forward sun-scattering math.
// Consumed by flood_water.gdshader, soft_mist.gdshader, soft_streak.gdshader, and transparent FX.
// Keep formulas in lockstep with game/look/atmosphere/atmosphere.glsl.

global uniform vec4 atmo_fog_inner_color : source_color;
global uniform vec4 atmo_fog_inner_params;   // x: start, y: end, z: max_alpha, w: unused
global uniform vec4 atmo_fog_scatter_color : source_color;
global uniform vec4 atmo_fog_scatter_params; // x: start, y: end, z: max_alpha, w: unused
global uniform vec4 atmo_fog_world_color : source_color;
global uniform vec4 atmo_fog_world_params;   // x: start, y: end, z: max_alpha, w: density_override
global uniform vec4 atmo_yfog_color;         // rgb: linear HDR mist color, a: max_alpha
global uniform vec4 atmo_yfog_params;        // x: flood_y, y: y_start, z: y_end, w: falloff
global uniform vec3 atmo_sun_dir;            // unit vector pointing toward the active celestial light
global uniform vec4 atmo_sun_scatter_color;  // rgb: linear HDR scatter tint, a: mie_strength
global uniform float atmo_mie_g;             // Henyey-Greenstein anisotropy (~0.8)

// Exact average of exp(-max(y - base_y, 0.0) / falloff) along the vertical segment [y0, y1].
// Returns 1.0 when the entire segment sits below base_y, smoothly decaying with height above it.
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

// Henyey-Greenstein phase function normalized to peak 1.0 at cos_theta == 1.0:
// HG(c, g) / HG(1, g) = ((1 - g)^2 / (1 + g^2 - 2*g*c))^1.5.
float atmo_mie_phase(float cos_theta, float g) {
	float gc = clamp(g, 0.0, 0.96);
	float om = 1.0 - gc;
	float denom = max(1.0 + gc * gc - 2.0 * gc * cos_theta, 1e-4);
	return clamp(pow((om * om) / denom, 1.5), 0.0, 1.0);
}

// Evaluates combined 3-band fog + HDR YFog + Mie forward sun-scattering in linear HDR space.
// Returns vec4(fog_rgb, fog_alpha) where fog_alpha is clamped to [0, 0.98].
vec4 atmo_eval_fog(vec3 world_pos, vec3 cam_pos) {
	vec3 delta = world_pos - cam_pos;
	float d = length(delta);
	vec3 ray = delta / max(d, 1e-4);

	// Band 1: subtle near air veil (fog_inner).
	float inner_end = max(atmo_fog_inner_params.y, atmo_fog_inner_params.x + 1e-3);
	float inner_a = smoothstep(atmo_fog_inner_params.x, inner_end, d) * clamp(atmo_fog_inner_params.z, 0.0, 0.98);

	// Band 2: cool luminous scattering air starting at camera (fog_scatter).
	float scatter_end = max(atmo_fog_scatter_params.y, atmo_fog_scatter_params.x + 1e-3);
	float scatter_a = smoothstep(atmo_fog_scatter_params.x, scatter_end, d) * clamp(atmo_fog_scatter_params.z, 0.0, 0.98);

	// Band 3: aerial perspective distance ramp (fog_world; tightens to ~25-28 m during fog night).
	float world_span = max(atmo_fog_world_params.y - atmo_fog_world_params.x, 1.0);
	float world_d = max(d - atmo_fog_world_params.x, 0.0);
	float world_max = clamp(atmo_fog_world_params.z, 0.0, 0.98);
	float k = mix(1.8, 3.0, clamp(atmo_fog_world_params.w, 0.0, 1.0));
	float world_a = (1.0 - exp(-k * world_d / world_span)) * world_max;

	// Band 4: HDR vertical height fog anchored to flood_y (YFog).
	float flood_y = atmo_yfog_params.x;
	float y_base = flood_y + atmo_yfog_params.y;
	float y_end = flood_y + atmo_yfog_params.z;
	float y_falloff = max(atmo_yfog_params.w, 1.0);
	float h_avg = atmo_height_avg(cam_pos.y, world_pos.y, y_base, y_falloff);
	float y_ceiling = 1.0 - smoothstep(y_end - y_falloff * 0.5, y_end + y_falloff, min(cam_pos.y, world_pos.y));
	float y_dist = 1.0 - exp(-d / max(world_span * 0.65, 24.0));
	float yfog_a = clamp(h_avg * max(y_ceiling, 0.15) * y_dist * clamp(atmo_yfog_color.a, 0.0, 0.98), 0.0, 0.98);

	// Compose transmittance smoothly across all 4 layers: alpha = 1 - prod(1 - a_i).
	float alpha = 1.0 - (1.0 - inner_a) * (1.0 - scatter_a) * (1.0 - world_a) * (1.0 - yfog_a);
	alpha = clamp(alpha, 0.0, 0.98);

	float w_sum = inner_a + scatter_a + world_a + yfog_a;
	vec3 fog_rgb = atmo_fog_world_color.rgb;
	if (w_sum > 1e-5) {
		fog_rgb = (
			atmo_fog_inner_color.rgb * inner_a +
			atmo_fog_scatter_color.rgb * scatter_a +
			atmo_fog_world_color.rgb * world_a +
			atmo_yfog_color.rgb * yfog_a
		) / w_sum;
	}

	// Mie forward sun-scattering glow added smoothly into the combined fog color.
	float sun_len = length(atmo_sun_dir);
	if (sun_len > 1e-4 && atmo_sun_scatter_color.a > 1e-4) {
		vec3 sdir = atmo_sun_dir / sun_len;
		float cos_t = clamp(dot(ray, sdir), -1.0, 1.0);
		float phase = atmo_mie_phase(cos_t, atmo_mie_g);
		float mie_depth = smoothstep(4.0, 120.0, d);
		fog_rgb += atmo_sun_scatter_color.rgb * (phase * atmo_sun_scatter_color.a * mie_depth);
	}

	return vec4(fog_rgb, alpha);
}

// Convenience wrapper blending linear scene color toward the evaluated atmospheric fog.
vec3 atmo_apply_fog(vec3 color, vec3 world_pos, vec3 cam_pos) {
	vec4 f = atmo_eval_fog(world_pos, cam_pos);
	return mix(color, f.rgb, f.a);
}
