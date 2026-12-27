shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_size = vec2(280.0, 30.0);
uniform float corner_radius = 15.0;
uniform float specular_strength = 0.14;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flash_alpha = 0.0;

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec2 p = local_pos;
	vec2 half_size = rect_size * 0.5;
	float r = clamp(corner_radius, 0.0, min(rect_size.x, rect_size.y) * 0.5);
	vec2 q = abs(p - half_size) - (half_size - vec2(r));
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
	float aa = max(fwidth(d), 0.001);
	float mask = 1.0 - smoothstep(-aa, aa, d);

	vec4 base = COLOR;
	float top_band = 1.0 - smoothstep(0.0, max(rect_size.y * 0.46, 0.001), p.y);
	base.rgb = mix(base.rgb, vec3(1.0), top_band * specular_strength);
	float flash = clamp(flash_alpha, 0.0, 1.0);
	base.rgb = mix(base.rgb, flash_color.rgb, flash * 0.78);
	base.a *= mask;
	COLOR = base;
}
