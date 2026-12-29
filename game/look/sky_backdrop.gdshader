shader_type sky;

// Base sky & celestial
uniform vec3 sky_top_color : source_color = vec3(0.36, 0.50, 0.72);
uniform vec3 sky_horizon_color : source_color = vec3(0.78, 0.82, 0.86);
uniform vec3 ground_bottom_color : source_color = vec3(0.55, 0.66, 0.78);
uniform vec3 ground_horizon_color : source_color = vec3(0.72, 0.82, 0.92);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.84);
uniform float sun_energy = 1.3;
uniform vec3 moon_color : source_color = vec3(0.68, 0.80, 1.0);
uniform float moon_energy = 0.0;
uniform float star_visibility = 0.0;
uniform float sky_flash = 0.0;
uniform vec3 sky_flash_color : source_color = vec3(0.82, 0.90, 1.0);
uniform float overcast = 0.0;
uniform float mie_strength = 0.18;
uniform float mie_g = 0.8;

// 2-layer painterly cloud canopy
uniform sampler2D cloud_noise_a : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D cloud_noise_b : hint_default_black, filter_linear, repeat_enable;
uniform float cloud_cover = 0.42;
uniform float cloud_darkness = 0.0;
uniform float cloud_shear = 0.0;
uniform vec3 wind_dir = vec3(1.0, 0.0, 0.0);
uniform float cloud_time = 0.0;
uniform vec3 cloud_base_color : source_color = vec3(0.90, 0.92, 0.96);
uniform vec3 cloud_hi_color : source_color = vec3(1.0, 0.98, 0.93);
uniform vec3 cloud_shadow_color : source_color = vec3(0.58, 0.65, 0.78);
uniform vec3 cloud_rim_color : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 horizon_fog_color : source_color = vec3(0.74, 0.82, 0.92);
uniform float horizon_fog_strength = 0.0;

// 2-slot Midday upwind horizon forecast (codes match WeatherProfile.forecast_code(): 1..8)
uniform float forecast_lum = 1.0;
uniform int slot0_kind = 0;
uniform vec3 slot0_dir = vec3(0.0, 0.0, -1.0);
uniform float slot0_weight = 0.0;
uniform vec3 slot0_tint : source_color = vec3(1.0);

uniform int slot1_kind = 0;
uniform vec3 slot1_dir = vec3(0.0, 0.0, -1.0);
uniform float slot1_weight = 0.0;
uniform vec3 slot1_tint : source_color = vec3(1.0);

const float SUN_RADIUS = 0.038397; // 2.2 degrees
const float MOON_RADIUS = 0.033161; // 1.9 degrees

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += vnoise2(p) * 0.58;
	v += vnoise2(p * 2.13 + vec2(17.1, 31.7)) * 0.28;
	v += vnoise2(p * 4.27 + vec2(43.9, 11.3)) * 0.14;
	return v;
}

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	float denom = max(1.0 + g2 - 2.0 * g * cos_theta, 0.02);
	return (1.0 - g2) / (4.0 * PI * denom * sqrt(denom));
}

float stars(vec3 dir) {
	vec3 p = dir * 170.0;
	vec3 cell = floor(p);
	vec3 f = fract(p) - 0.5;
	float rnd = hash13(cell);
	float present = step(0.991, rnd);
	vec3 jitter = vec3(hash13(cell + 1.7), hash13(cell + 5.3), hash13(cell + 9.1)) - 0.5;
	jitter *= 0.55;
	float d = length(f - jitter);
	float core = 1.0 - smoothstep(0.015, 0.11, d);
	float twinkle = 0.55 + 0.45 * sin(TIME * (2.0 + rnd * 3.0) + hash13(cell + 13.7) * 6.2831853);
	return present * core * twinkle;
}

vec2 shear_uv(vec2 uv, vec2 wdir, vec2 wperp, float shear) {
	float s = clamp(shear, 0.0, 1.0);
	float along = dot(uv, wdir) * mix(1.0, 0.56, s);
	float across = dot(uv, wperp) * mix(1.0, 1.24, s);
	return wdir * along + wperp * across;
}

float apply_forecast_slot(
	inout vec3 col,
	inout float extra_cloud,
	vec3 dir,
	int kind,
	vec3 slot_dir,
	float weight,
	vec3 tint,
	bool paired
) {
	float w = clamp(weight, 0.0, 1.0);
	if (kind <= 0 || w <= 0.001) {
		return 0.0;
	}

	float dir_xz_len = length(dir.xz);
	if (dir_xz_len <= 0.0001) {
		return 0.0;
	}
	vec2 slot_raw = slot_dir.xz;
	float slot_len = length(slot_raw);
	vec2 slot_h = slot_len > 0.0001 ? (slot_raw / slot_len) : vec2(0.0, -1.0);
	vec2 dir_h = dir.xz / dir_xz_len;

	float az_dot = dot(dir_h, slot_h);
	float az_mask = paired ? smoothstep(0.74, 0.97, az_dot) : smoothstep(0.55, 0.96, az_dot);
	float above = smoothstep(-0.02, 0.015, dir.y);
	float m = az_mask * above * w;
	if (m <= 0.001) {
		return 0.0;
	}

	float y = max(dir.y, 0.0);
	vec2 slot_perp = vec2(-slot_h.y, slot_h.x);
	float cross_u = dot(dir_h, slot_perp);
	float billow = fbm2(vec2(cross_u * 4.2 + float(kind) * 3.7, y * 4.5));
	float lum_srgb = clamp(forecast_lum, 0.0, 1.0);
	float bank_lin = mix(0.028, 1.0, pow(lum_srgb, 2.4));
	float flash_lin = mix(0.45, 1.0, lum_srgb);

	if (kind == 1) {
		// 1: rain — flat low dark slate cloud deck + soft vertical rain-curtain darkening touching dir.y = 0
		float deck_top = 0.22 + (billow - 0.5) * 0.06;
		float deck = smoothstep(0.08, 0.14, y) * (1.0 - smoothstep(deck_top - 0.05, deck_top + 0.05, y));
		float streaks = 0.68 + 0.32 * vnoise2(vec2(cross_u * 26.0 + y * 2.4, y * 2.0 + TIME * 0.35));
		float curtain = (1.0 - smoothstep(0.02, 0.18, y)) * smoothstep(0.55, 0.96, az_dot) * streaks;
		vec3 deck_col = mix(vec3(0.20, 0.26, 0.34), tint * 0.78, 0.50) * bank_lin;
		vec3 cur_col = mix(vec3(0.14, 0.19, 0.27), tint * 0.56, 0.45) * bank_lin;
		col = mix(col, cur_col, curtain * 0.62 * m);
		col = mix(col, deck_col, deck * 0.80 * m);
		extra_cloud = max(extra_cloud, clamp(deck * 0.82 + curtain * 0.38, 0.0, 1.0) * m);
	} else if (kind == 2) {
		// 2: thunder — taller dark bruised anvil silhouette + periodic soft internal sheet-lightning pulses
		float anvil_core = smoothstep(0.68, 0.98, az_dot);
		float top_h = mix(0.20, 0.36, anvil_core) + (billow - 0.5) * 0.08;
		float flare = smoothstep(0.20, 0.30, y) * (1.0 - smoothstep(top_h, top_h + 0.06, y));
		float trunk = (1.0 - smoothstep(top_h - 0.08, top_h + 0.05, y)) * (0.62 + 0.38 * anvil_core);
		float anvil = clamp(max(trunk, flare * anvil_core), 0.0, 1.0);
		float base_dark = (1.0 - smoothstep(0.0, 0.14, y)) * anvil;
		vec3 bruised = mix(vec3(0.12, 0.14, 0.24), tint * 0.72, 0.45) * bank_lin;
		bruised *= mix(1.0, 0.68, base_dark);
		float pulse_seed = hash11(floor(TIME * 0.45));
		float pulse_env = smoothstep(0.76, 0.98, pulse_seed);
		float pulse_phase = fract(TIME * 0.45);
		float pulse_decay = exp(-pulse_phase * 5.2) * (0.7 + 0.3 * sin(pulse_phase * 28.0));
		float glow_region = smoothstep(0.07, 0.18, y) * (1.0 - smoothstep(0.24, 0.35, y)) * anvil_core * anvil;
		float sheet_glow = pulse_env * pulse_decay * glow_region * (0.55 + 0.45 * billow);
		col = mix(col, bruised, anvil * 0.88 * m);
		col += vec3(0.62, 0.72, 1.0) * sheet_glow * 0.95 * flash_lin * m;
		extra_cloud = max(extra_cloud, anvil * 0.92 * m);
	} else if (kind == 3) {
		// 3: cold — pale luminous glacial steel-blue cloud wall + bright crisp mist band hugging dir.y in [0.0, 0.10]
		float wall_top = 0.24 + (billow - 0.5) * 0.07;
		float wall = smoothstep(0.03, 0.09, y) * (1.0 - smoothstep(wall_top - 0.04, wall_top + 0.06, y));
		float crest = smoothstep(wall_top - 0.09, wall_top - 0.01, y) * wall;
		float mist_band = 1.0 - smoothstep(0.0, 0.10, y);
		vec3 wall_col = mix(vec3(0.62, 0.76, 0.94), tint, 0.50) * bank_lin;
		vec3 mist_col = mix(vec3(0.84, 0.93, 1.0), tint * 1.08, 0.35) * bank_lin;
		col = mix(col, wall_col, wall * 0.74 * m);
		col = mix(col, wall_col * 1.18, crest * 0.38 * m);
		col = mix(col, mist_col, mist_band * 0.72 * m);
		extra_cloud = max(extra_cloud, max(wall * 0.68, mist_band * 0.55) * m);
	} else if (kind == 4) {
		// 4: wind — sheared diagonal wind-swept ochre-cream cloud streaks streaming across mid-sky
		vec2 diag = vec2(cross_u * 3.1 - y * 6.8 - TIME * 0.24, y * 13.5 + cross_u * 2.2);
		float s1 = vnoise2(diag);
		float s2 = vnoise2(diag * vec2(1.9, 2.3) + vec2(7.3, -4.1));
		float band_env = smoothstep(0.02, 0.10, y) * (1.0 - smoothstep(0.28, 0.46, y));
		float streaks = smoothstep(0.42, 0.84, s1 * 0.65 + s2 * 0.35) * band_env;
		vec3 streak_col = mix(vec3(0.88, 0.76, 0.56), tint, 0.48) * bank_lin;
		float dust_haze = (1.0 - smoothstep(0.0, 0.18, y)) * 0.38;
		col = mix(col, streak_col * 0.92, dust_haze * m);
		col = mix(col, streak_col, streaks * 0.76 * m);
		extra_cloud = max(extra_cloud, streaks * 0.52 * m);
	} else if (kind == 5) {
		// 5: heat — wide blistering golden-amber haze dome thickening the upwind horizon
		float dome_h = 0.34 + (billow - 0.5) * 0.06;
		float dome = 1.0 - smoothstep(0.0, dome_h, y);
		float core_glow = (1.0 - smoothstep(0.0, 0.15, y)) * smoothstep(0.50, 0.96, az_dot);
		float shimmer = 0.92 + 0.08 * sin(y * 95.0 - TIME * 3.2 + cross_u * 18.0);
		vec3 amber = mix(vec3(1.0, 0.68, 0.28), tint, 0.50) * bank_lin;
		vec3 hot_rim = mix(vec3(1.18, 0.88, 0.44), tint * 1.2, 0.4) * bank_lin;
		col = mix(col, amber, dome * 0.62 * m);
		col += hot_rim * core_glow * 0.34 * shimmer * m;
	} else if (kind == 6) {
		// 6: fog — level pearl-grey/white opaque mist bank rising smoothly from the sea line (dir.y in [0.0, 0.18])
		float top = 0.16 + (vnoise2(vec2(cross_u * 3.6 + TIME * 0.04, 1.9)) - 0.5) * 0.03;
		float bank = 1.0 - smoothstep(max(top - 0.07, 0.02), top + 0.05, y);
		float top_soft = smoothstep(0.06, 0.16, y) * bank;
		vec3 fog_col = mix(vec3(0.84, 0.87, 0.90), tint, 0.45) * bank_lin;
		col = mix(col, mix(fog_col * 0.92, fog_col * 1.05, top_soft), bank * 0.88 * m);
		extra_cloud = max(extra_cloud, bank * 0.86 * m);
	} else if (kind == 7) {
		// 7: debris — heavy dark umber-slate ash bank with faint dark slanted fall streaks underneath
		float ash_top = 0.27 + (billow - 0.5) * 0.08;
		float bank = smoothstep(0.05, 0.13, y) * (1.0 - smoothstep(ash_top - 0.06, ash_top + 0.06, y));
		float fall_noise = vnoise2(vec2((cross_u - y * 0.55) * 24.0 + TIME * 0.14, y * 3.4));
		float fall = (1.0 - smoothstep(0.0, 0.19, y)) * smoothstep(0.36, 0.82, fall_noise);
		vec3 ash_col = mix(vec3(0.24, 0.19, 0.16), tint * 0.78, 0.48) * bank_lin;
		vec3 fall_col = mix(vec3(0.16, 0.13, 0.11), tint * 0.52, 0.40) * bank_lin;
		col = mix(col, fall_col, fall * 0.52 * m);
		col = mix(col, ash_col, bank * 0.86 * m);
		extra_cloud = max(extra_cloud, clamp(bank * 0.88 + fall * 0.34, 0.0, 1.0) * m);
	} else if (kind == 8) {
		// 8: surge — low churning deep toxic-teal vapor wall rolling along the sea horizon (dir.y in [0.0, 0.14])
		float churn = fbm2(vec2(cross_u * 6.5 - TIME * 0.18, y * 8.0));
		float wall_top = 0.12 + (churn - 0.5) * 0.05;
		float wall = 1.0 - smoothstep(max(wall_top - 0.05, 0.02), wall_top + 0.04, y);
		float crest = smoothstep(wall_top - 0.06, wall_top - 0.005, y) * wall;
		vec3 deep_teal = mix(vec3(0.08, 0.28, 0.32), tint * 0.76, 0.48) * bank_lin;
		vec3 vapor_rim = mix(vec3(0.22, 0.62, 0.62), tint * 1.25, 0.35) * bank_lin;
		col = mix(col, deep_teal, wall * 0.86 * m);
		col = mix(col, vapor_rim, crest * 0.48 * m);
		extra_cloud = max(extra_cloud, wall * 0.82 * m);
	}
	return m;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = clamp(dir.y, -1.0, 1.0);
	float over = clamp(overcast, 0.0, 1.0);
	float mie_g_c = clamp(mie_g, 0.0, 0.90);

	// 1. Base Rayleigh-inspired sky gradient
	vec3 upper = mix(sky_horizon_color, sky_top_color, smoothstep(0.0, 0.62, max(y, 0.0)));
	float lum = dot(upper, vec3(0.2126, 0.7152, 0.0722));
	vec3 storm = mix(vec3(lum), upper, 0.30) * 0.62;
	upper = mix(upper, storm, over);

	vec3 ground = mix(ground_horizon_color, ground_bottom_color, smoothstep(0.0, 0.65, max(-y, 0.0)));
	float h_fog_s = clamp(horizon_fog_strength, 0.0, 1.0);
	upper = mix(upper, horizon_fog_color, (1.0 - smoothstep(0.0, 0.18, max(y, 0.0))) * h_fog_s);
	ground = mix(ground, horizon_fog_color, (1.0 - smoothstep(0.0, 0.18, max(-y, 0.0))) * h_fog_s);
	vec3 col = mix(ground, upper, smoothstep(-0.010, 0.010, y));

	// 2. Mie forward-scattering halo around LIGHT0_DIRECTION (sun)
	float sun_cos = dot(dir, LIGHT0_DIRECTION);
	float sun_above = smoothstep(-0.18, 0.08, LIGHT0_DIRECTION.y);
	float horizon_mie_mask = smoothstep(-0.06, 0.04, y) * mix(1.0, 0.30, smoothstep(0.05, 0.55, max(y, 0.0)));
	float mie_raw = hg_phase(sun_cos, mie_g_c);
	float mie_soft = mie_raw / (1.0 + mie_raw * 0.45);
	float mie_k = max(mie_strength, 0.0) * sun_above * (1.0 - over * 0.65);
	col += sun_color * mie_soft * mie_k * horizon_mie_mask * 0.85;

	// 3. Sun & Moon discs (computed before clouds so clouds naturally soften/occlude them)
	float sun_d = acos(clamp(sun_cos, -1.0, 1.0));
	float sun_disc = 1.0 - smoothstep(SUN_RADIUS - 0.0012, SUN_RADIUS + 0.0012, sun_d);
	float sun_corona = exp(-sun_d * 9.0) * 0.28 + (1.0 - smoothstep(SUN_RADIUS, SUN_RADIUS * 5.0, sun_d)) * 0.12;
	float sun_k = max(sun_energy, 0.0) * (1.0 - over * 0.75);
	vec3 sun_contrib = sun_color * sun_k * (sun_disc * 1.6 + sun_corona);

	float moon_cos = dot(dir, LIGHT1_DIRECTION);
	float moon_d = acos(clamp(moon_cos, -1.0, 1.0));
	float moon_disc = 1.0 - smoothstep(MOON_RADIUS - 0.0010, MOON_RADIUS + 0.0010, moon_d);
	float moon_halo = exp(-moon_d * 14.0) * 0.16 + (1.0 - smoothstep(MOON_RADIUS, MOON_RADIUS * 4.5, moon_d)) * 0.10;
	float moon_k = max(moon_energy, 0.0) * (1.0 - over * 0.70);
	vec3 moon_contrib = moon_color * moon_k * (moon_disc * 1.4 + moon_halo);

	// 4. Two-layer painterly cloud dome projection
	vec2 wdir_raw = wind_dir.xz;
	float wlen = length(wdir_raw);
	vec2 wdir = wlen > 0.0001 ? (wdir_raw / wlen) : vec2(1.0, 0.0);
	vec2 wperp = vec2(-wdir.y, wdir.x);

	// Gentle overhead clearing when a solo heatwave forecast dominates the sky
	float heat_w = 0.0;
	if (slot0_kind == 5) {
		heat_w = max(heat_w, clamp(slot0_weight, 0.0, 1.0));
	}
	if (slot1_kind == 5) {
		heat_w = max(heat_w, clamp(slot1_weight, 0.0, 1.0));
	}
	float heat_clear = heat_w * (1.0 - smoothstep(0.15, 0.55, over)) * 0.65;
	float cover = clamp(cloud_cover * (1.0 - heat_clear), 0.0, 1.0);

	float cloud_alpha = 0.0;
	if (y > 0.0001) {
		vec2 cuv = dir.xz / (max(y, 0.0) + 0.22);

		// Cloud0: broad cumulus canopy
		vec2 uv0 = shear_uv(cuv * 0.26, wdir, wperp, cloud_shear);
		vec2 drift0 = wdir * (cloud_time * 0.012);
		float base_n = texture(cloud_noise_a, uv0 + drift0).r;
		float det_n = texture(cloud_noise_b, uv0 * 2.08 + drift0 * 1.35 + vec2(0.17, 0.31)).r;
		float field0 = base_n * 0.72 + det_n * 0.28;
		float thresh0 = mix(0.86, 0.28, cover);
		float edge0 = mix(0.11, 0.19, clamp(over + cloud_shear * 0.4, 0.0, 1.0));
		float d0 = smoothstep(thresh0 - edge0 * 0.5, thresh0 + edge0, field0);

		// Cloud1: high wispy veil
		vec2 uv1 = shear_uv(cuv * 0.20, wdir, wperp, max(cloud_shear, 0.35));
		vec2 drift1 = wdir * (cloud_time * 0.007) + wperp * (cloud_time * 0.0018);
		float wisp_hi = texture(cloud_noise_b, uv1 * 1.9 + drift1 + vec2(0.41, 0.13)).r;
		float wisp_mod = texture(cloud_noise_a, uv1 * 0.9 + drift1 * 0.6).r;
		float field1 = wisp_hi * 0.62 + wisp_mod * 0.38;
		float thresh1 = mix(0.86, 0.36, cover);
		float d1 = smoothstep(thresh1 - 0.10, thresh1 + 0.18, field1) * mix(0.32, 0.52, cover);

		// Active dominant light (avoids degenerate vector average when sun & moon oppose)
		float sun_w = smoothstep(-0.08, 0.12, LIGHT0_DIRECTION.y) * max(sun_energy, 0.0);
		float moon_w = smoothstep(-0.06, 0.12, LIGHT1_DIRECTION.y) * max(moon_energy, 0.0);
		float use_moon = (moon_w > sun_w && sun_w < 0.08) ? 1.0 : 0.0;
		vec3 active_light_dir = use_moon > 0.5 ? LIGHT1_DIRECTION : LIGHT0_DIRECTION;
		float light_strength = clamp(max(sun_w, moon_w), 0.0, 1.0);

		// One offset density tap toward active light for BotW directional cloud shading
		float light_n0 = base_n;
		if (!AT_CUBEMAP_PASS) {
			vec2 light_off = active_light_dir.xz * 0.085;
			light_n0 = texture(cloud_noise_a, uv0 + drift0 + light_off).r;
		}
		float light_field0 = light_n0 * 0.72 + det_n * 0.28;
		float light_d0 = smoothstep(thresh0 - edge0 * 0.5, thresh0 + edge0, light_field0);
		float lit_slope = clamp((d0 - light_d0) * 1.9 + 0.52, 0.0, 1.0);
		float thickness_ao = clamp(1.0 - d0 * 0.55, 0.35, 1.0);
		float crown = clamp(lit_slope * 0.72 + thickness_ao * 0.28 + active_light_dir.y * 0.10, 0.0, 1.0);

		float dark = clamp(cloud_darkness, 0.0, 1.0);
		vec3 c_shadow = mix(cloud_shadow_color, cloud_shadow_color * 0.42, dark);
		vec3 c_base = mix(cloud_base_color, cloud_shadow_color * 0.72, dark * 0.85);
		vec3 c_hi = mix(cloud_hi_color, mix(cloud_base_color, cloud_shadow_color, 0.45), dark * 0.78);
		vec3 c_rim = mix(cloud_rim_color, mix(cloud_rim_color, c_base, 0.55), dark * 0.65);

		vec3 night_tint = mix(vec3(1.0), moon_color * 0.65 + vec3(0.08, 0.11, 0.18), use_moon);
		float light_dim = mix(0.28, 1.0, light_strength);
		c_shadow *= night_tint * light_dim;
		c_base *= night_tint * light_dim;
		c_hi *= night_tint * mix(0.38, 1.0, light_strength);
		c_rim *= mix(vec3(1.0), moon_color, use_moon) * mix(0.25, 1.0, light_strength);

		vec3 cloud0_col = mix(c_shadow, c_base, smoothstep(0.14, 0.56, crown));
		cloud0_col = mix(cloud0_col, c_hi, smoothstep(0.54, 0.90, crown));

		float light_cos = dot(dir, active_light_dir);
		float rim_mie = hg_phase(light_cos, mie_g_c);
		float rim_phase = clamp(rim_mie / (1.0 + rim_mie * 0.6), 0.0, 1.0);
		float thin_edge = (1.0 - smoothstep(0.25, 0.88, d0)) * smoothstep(0.02, 0.35, d0);
		float rim_glow = rim_phase * (0.35 + thin_edge * 1.45) * (1.0 - dark * 0.55);
		cloud0_col += c_rim * rim_glow * (use_moon > 0.5 ? 0.38 : 0.72);

		vec3 cloud1_col = mix(c_base, c_hi, 0.55);
		cloud1_col += c_rim * rim_phase * (use_moon > 0.5 ? 0.18 : 0.42);

		// Smooth horizon dissolve into horizon_fog_color over dir.y in [0.0, 0.12]
		float horizon_fade = smoothstep(0.0, 0.12, y);
		float mist_blend = 1.0 - smoothstep(0.02, 0.22, y);
		vec3 fog_c = mix(horizon_fog_color, sky_horizon_color * 0.85, 0.15);
		cloud0_col = mix(cloud0_col, fog_c, mist_blend * 0.72);
		cloud1_col = mix(cloud1_col, fog_c, mist_blend * 0.82);

		float a1 = d1 * horizon_fade * smoothstep(0.0, 0.04, y);
		float a0 = d0 * horizon_fade;

		// Composite celestial bodies behind clouds so cloud banks naturally occlude sun/moon
		col += sun_contrib * (1.0 - clamp(a0 * 0.90 + a1 * 0.35, 0.0, 1.0));
		col += moon_contrib * (1.0 - clamp(a0 * 0.88 + a1 * 0.35, 0.0, 1.0));

		// Composite Cloud1 (high wispy veil) then Cloud0 (broad cumulus)
		col = mix(col, cloud1_col, a1);
		col = mix(col, cloud0_col, a0);
		cloud_alpha = clamp(a1 + a0 * (1.0 - a1), 0.0, 1.0);
	} else {
		col += sun_contrib + moon_contrib;
	}

	// 5. 2-slot Midday upwind forecast banks (tightened & order-independent when paired at +/-22 deg)
	float extra_cloud = 0.0;
	bool paired_slots = (slot0_kind > 0 && slot0_weight > 0.001 && slot1_kind > 0 && slot1_weight > 0.001);
	if (paired_slots) {
		vec3 c0 = col;
		vec3 c1 = col;
		float e0 = 0.0;
		float e1 = 0.0;
		float w0 = apply_forecast_slot(c0, e0, dir, slot0_kind, slot0_dir, slot0_weight, slot0_tint, true);
		float w1 = apply_forecast_slot(c1, e1, dir, slot1_kind, slot1_dir, slot1_weight, slot1_tint, true);
		float w_sum = w0 + w1;
		if (w_sum > 0.0001) {
			float blend_scale = max(w0, w1) / w_sum;
			col += ((c0 - col) + (c1 - col)) * blend_scale;
		}
		extra_cloud = max(e0, e1);
	} else {
		apply_forecast_slot(col, extra_cloud, dir, slot0_kind, slot0_dir, slot0_weight, slot0_tint, false);
		apply_forecast_slot(col, extra_cloud, dir, slot1_kind, slot1_dir, slot1_weight, slot1_tint, false);
	}

	// 6. Twinkling stars occluded by both cloud canopy and forecast fronts
	if (!AT_CUBEMAP_PASS && star_visibility > 0.001 && y > 0.01) {
		float total_cloud = clamp(cloud_alpha + extra_cloud * (1.0 - cloud_alpha), 0.0, 1.0);
		float star_mask = smoothstep(0.02, 0.20, y) * clamp(star_visibility, 0.0, 1.0) * (1.0 - over * 0.92);
		col += vec3(0.92, 0.96, 1.0) * stars(dir) * (1.0 - total_cloud) * star_mask;
	}

	// 7. Storm lightning sky flash
	col += sky_flash_color * sky_flash * smoothstep(-0.02, 0.15, y);

	COLOR = col;
}
