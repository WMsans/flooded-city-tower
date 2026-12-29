shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.36, 0.50, 0.72);
uniform vec3 sky_horizon_color : source_color = vec3(0.78, 0.82, 0.86);
uniform vec3 ground_bottom_color : source_color = vec3(0.55, 0.66, 0.78);
uniform vec3 ground_horizon_color : source_color = vec3(0.72, 0.82, 0.92);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.84);
uniform float sun_energy = 1.3;
uniform vec3 moon_color : source_color = vec3(0.68, 0.80, 1.0);
uniform float moon_energy = 0.0;
uniform float overcast = 0.0;
uniform float star_visibility = 0.0;
uniform float sky_flash = 0.0;
uniform vec3 sky_flash_color : source_color = vec3(0.82, 0.90, 1.0);
uniform vec3 horizon_tint : source_color = vec3(1.0);
uniform float horizon_tint_weight = 0.0;
uniform vec3 upwind_dir = vec3(0.0, 0.0, -1.0);

const float SUN_RADIUS = 0.038397; // 2.2 degrees
const float MOON_RADIUS = 0.033161; // 1.9 degrees

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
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

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = clamp(dir.y, -1.0, 1.0);

	vec3 upper = mix(sky_horizon_color, sky_top_color, smoothstep(0.0, 0.62, y));

	vec2 flat_dir = dir.xz;
	float flat_len = length(flat_dir);
	vec2 upwind = normalize(upwind_dir.xz + vec2(0.0001));
	float upwind_dot = flat_len > 0.0001 ? dot(flat_dir / flat_len, upwind) : 0.0;
	float upwind_bias = mix(0.35, 1.0, smoothstep(-0.7, 1.0, upwind_dot));
	float horizon_band = (1.0 - smoothstep(0.0, 0.30, y)) * clamp(horizon_tint_weight, 0.0, 1.0) * upwind_bias;
	upper = mix(upper, horizon_tint, clamp(horizon_band, 0.0, 0.8));

	float over = clamp(overcast, 0.0, 1.0);
	float lum = dot(upper, vec3(0.2126, 0.7152, 0.0722));
	vec3 storm = mix(vec3(lum), upper, 0.3) * 0.62;
	upper = mix(upper, storm, over);

	vec3 ground = mix(ground_horizon_color, ground_bottom_color, smoothstep(0.0, 0.65, -y));
	vec3 col = mix(ground, upper, smoothstep(-0.008, 0.008, y));

	float sun_d = acos(clamp(dot(dir, LIGHT0_DIRECTION), -1.0, 1.0));
	float sun_disc = 1.0 - smoothstep(SUN_RADIUS - 0.0012, SUN_RADIUS + 0.0012, sun_d);
	float sun_corona = exp(-sun_d * 9.0) * 0.28 + (1.0 - smoothstep(SUN_RADIUS, SUN_RADIUS * 5.0, sun_d)) * 0.12;
	float sun_k = sun_energy * (1.0 - over * 0.75);
	col += sun_color * sun_k * (sun_disc * 1.6 + sun_corona);

	float moon_d = acos(clamp(dot(dir, LIGHT1_DIRECTION), -1.0, 1.0));
	float moon_disc = 1.0 - smoothstep(MOON_RADIUS - 0.0010, MOON_RADIUS + 0.0010, moon_d);
	float moon_halo = exp(-moon_d * 14.0) * 0.16 + (1.0 - smoothstep(MOON_RADIUS, MOON_RADIUS * 4.5, moon_d)) * 0.10;
	float moon_k = moon_energy * (1.0 - over * 0.7);
	col += moon_color * moon_k * (moon_disc * 1.4 + moon_halo);

	float star_mask = smoothstep(0.02, 0.20, y) * clamp(star_visibility, 0.0, 1.0) * (1.0 - over * 0.92);
	col += vec3(0.92, 0.96, 1.0) * stars(dir) * star_mask;

	col += sky_flash_color * sky_flash * smoothstep(-0.02, 0.15, y);

	COLOR = col;
}
