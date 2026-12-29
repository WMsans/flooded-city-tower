shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always, fog_disabled;

uniform vec3 ribbon_color : source_color = vec3(0.92, 0.97, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float curl_strength = 1.0;
uniform float wave_amp = 0.35;
uniform float wave_freq = 8.0;
uniform float opacity = 1.0;
uniform float flood_y = 0.0;
uniform float clip_waterline : hint_range(0.0, 1.0) = 0.0;
uniform vec3 fog_color : source_color = vec3(0.70, 0.80, 0.92);
uniform float fog_blend = 0.0;

varying float world_y;

void vertex() {
	float t = UV.x;
	float phase = t * wave_freq - progress * 8.0;
	float wave_y = sin(phase) * wave_amp + sin(phase * 2.31 + 0.7) * wave_amp * 0.22;
	float wave_x = cos(phase * 0.78 + 1.1) * wave_amp * 0.45;
	VERTEX.y += wave_y;
	VERTEX.x += wave_x;

	// Loop-de-loop spiral curl concentrated near the head (UV.x 0.65..1).
	// The strip was built along -Z from z = 0 to z = -length, so -VERTEX.z / t recovers its length.
	float strip_len = -VERTEX.z / max(t, 0.05);
	float coil_t = smoothstep(0.65, 1.0, t);
	float curl_k = clamp(curl_strength, 0.0, 2.0);
	float coil_angle = curl_k * coil_t * 7.539822; // 1.2 turns at curl_strength 1
	float coil_r = max(strip_len * 0.07, wave_amp * 0.9) * (1.0 - 0.35 * coil_t);
	coil_r *= mix(0.55, 1.0, min(curl_k, 1.0));
	VERTEX.y += coil_r * (1.0 - cos(coil_angle));
	VERTEX.z += coil_r * sin(coil_angle);
	VERTEX.x += coil_r * sin(coil_angle * 0.5) * 0.30;

	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (clip_waterline > 0.5 && world_y < flood_y) {
		discard;
	}

	// Sliding lifetime window: head leads, tail follows from 0 -> 1.
	float head = progress * 1.35;
	float tail = head - 0.55;
	float window = smoothstep(tail, tail + 0.08, UV.x) * (1.0 - smoothstep(head - 0.10, head, UV.x));
	float width_taper = 1.0 - abs(UV.y * 2.0 - 1.0);
	float shape = window * width_taper;

	// Hard toon cutout: razor-sharp vector edge, no blurry smoke or depth flashing.
	float mask = step(0.32, shape * opacity);
	if (mask < 0.5) {
		discard;
	}

	ALBEDO = mix(ribbon_color, fog_color, clamp(fog_blend, 0.0, 1.0));
	ALPHA = 1.0;
}
