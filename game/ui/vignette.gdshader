shader_type canvas_item;
uniform float hurt = 0.0;
uniform float night_water = 0.0;
uniform float cold = 0.0;
uniform float heat = 0.0;
uniform float fire = 0.0;
uniform float shock = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5)) * 1.41;
	float edge = smoothstep(0.45, 1.0, d);
	float nw = night_water * (0.75 + 0.25 * sin(TIME * 4.0 + UV.x * 8.0));
	float ht = heat * (0.80 + 0.20 * sin(TIME * 6.0 + UV.y * 12.0));
	float fr = fire * (0.75 + 0.25 * sin(TIME * 14.0 + UV.x * 10.0));
	float sk = shock * (0.70 + 0.30 * sin(TIME * 24.0));
	vec3 rgb = vec3(0.55, 0.0, 0.0) * hurt
		+ vec3(0.08, 0.14, 0.38) * nw
		+ vec3(0.55, 0.85, 1.0) * cold
		+ vec3(0.95, 0.55, 0.18) * ht
		+ vec3(1.0, 0.38, 0.08) * fr
		+ vec3(0.35, 0.75, 1.0) * sk;
	float wsum = hurt + nw + cold + ht + fr + sk;
	float max_w = max(max(max(hurt, nw), max(cold, ht)), max(fr, sk));
	vec3 out_col = vec3(0.0);
	if (wsum > 0.0001) {
		out_col = rgb / wsum;
	}
	COLOR = vec4(out_col, clamp(max_w, 0.0, 0.65) * edge);
}
