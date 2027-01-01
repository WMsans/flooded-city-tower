shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://game/look/vfx/shaders/elemental_sprite_common.gdshaderinc"

// Pushed once per frame by ElementalVfx.update_atmosphere().
uniform float daylight_scale = 1.0;
uniform vec3 daylight_tint = vec3(1.0);
uniform float fog_strength = 1.0;

void fragment() {
	if (v_world_pos.y < flood_y) {
		discard;
	}
	float soft_depth = 1.0;
	if (soft_fade_dist > 0.001) {
		float d_raw = max(texture(depth_tex, SCREEN_UV).r, 1e-7); // Reverse Z: 0 is far plane
		vec4 scene_vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d_raw, 1.0);
		soft_depth = smoothstep(0.0, soft_fade_dist, length(scene_vp.xyz / scene_vp.w) - length(VERTEX));
	}
	float near_fade = smoothstep(near_fade_start, max(near_fade_end, near_fade_start + 0.05),
		distance(CAMERA_POSITION_WORLD, v_world_pos));
	float alpha = sprite_alpha(UV) * opacity * COLOR.a * near_fade * soft_depth;
	if (alpha < 0.004) {
		discard;
	}
	vec4 fog_eval = atmo_eval_fog(v_world_pos, CAMERA_POSITION_WORLD);
	vec3 col = tint_color * COLOR.rgb * daylight_tint * daylight_scale * emissive_gain;
	// Dense Fog Night swallows the sprite whatever fog_strength says, matching soft_mist.gdshader.
	float fog_k = mix(clamp(fog_strength, 0.0, 1.0), 1.0, smoothstep(0.70, 0.95, fog_eval.a));
	ALBEDO = mix(col, fog_eval.rgb, fog_eval.a * fog_k);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
