class_name WeatherLightingOffset
extends RefCounted
## One front's lighting/atmosphere contribution; blended across active fronts each frame.

var overcast := 0.0
var dir_energy_scale := 1.0
var ambient_tint := Color.WHITE
var ambient_tint_weight := 0.0
var ambient_energy_scale := 1.0
var fog_tint := Color.WHITE
var fog_tint_weight := 0.0
var cel_shadow_tint := Color.WHITE
var cel_highlight_tint := Color.WHITE
var cel_tint_weight := 0.0
var cel_lum_gain_mul := 1.0
var cel_output_scale_mul := 1.0
var horizon_tint := Color.WHITE
var horizon_tint_weight := 0.0
var cloud_clear := 0.0
var fog_density_add := 0.0
var fog_sky_affect := 0.0


## Combine several fronts: max the environmental scalars, multiply the energy/cel
## scales within safe bounds, and weight-average each tint.
static func blend(offsets: Array[WeatherLightingOffset]) -> WeatherLightingOffset:
	var out := WeatherLightingOffset.new()
	if offsets.is_empty():
		return out
	var dir_scale := 1.0
	var amb_scale := 1.0
	var lum_scale := 1.0
	var out_scale := 1.0
	var ambient_sum := Color(0, 0, 0, 0)
	var ambient_w := 0.0
	var fog_sum := Color(0, 0, 0, 0)
	var fog_w := 0.0
	var shadow_sum := Color(0, 0, 0, 0)
	var highlight_sum := Color(0, 0, 0, 0)
	var cel_w := 0.0
	var horizon_sum := Color(0, 0, 0, 0)
	var horizon_w := 0.0
	var ambient_max := 0.0
	var fog_max := 0.0
	var cel_max := 0.0
	var horizon_max := 0.0
	for o in offsets:
		if o == null:
			continue
		out.overcast = maxf(out.overcast, o.overcast)
		out.cloud_clear = maxf(out.cloud_clear, o.cloud_clear)
		out.fog_density_add = maxf(out.fog_density_add, o.fog_density_add)
		out.fog_sky_affect = maxf(out.fog_sky_affect, o.fog_sky_affect)
		dir_scale *= maxf(o.dir_energy_scale, 0.0)
		amb_scale *= maxf(o.ambient_energy_scale, 0.0)
		lum_scale *= maxf(o.cel_lum_gain_mul, 0.0)
		out_scale *= maxf(o.cel_output_scale_mul, 0.0)

		var aw := clampf(o.ambient_tint_weight, 0.0, 0.85)
		if aw > 0.0:
			ambient_sum += o.ambient_tint * aw
			ambient_w += aw
			ambient_max = maxf(ambient_max, aw)
		var fw := clampf(o.fog_tint_weight, 0.0, 0.85)
		if fw > 0.0:
			fog_sum += o.fog_tint * fw
			fog_w += fw
			fog_max = maxf(fog_max, fw)
		var cw := clampf(o.cel_tint_weight, 0.0, 0.85)
		if cw > 0.0:
			shadow_sum += o.cel_shadow_tint * cw
			highlight_sum += o.cel_highlight_tint * cw
			cel_w += cw
			cel_max = maxf(cel_max, cw)
		var hw := clampf(o.horizon_tint_weight, 0.0, 0.85)
		if hw > 0.0:
			horizon_sum += o.horizon_tint * hw
			horizon_w += hw
			horizon_max = maxf(horizon_max, hw)

	out.dir_energy_scale = maxf(dir_scale, 0.35)
	out.ambient_energy_scale = maxf(amb_scale, 0.0)
	out.cel_lum_gain_mul = clampf(lum_scale, 0.85, 1.4)
	out.cel_output_scale_mul = clampf(out_scale, 0.75, 1.25)
	if ambient_w > 0.0:
		out.ambient_tint = ambient_sum / ambient_w
	out.ambient_tint_weight = ambient_max
	if fog_w > 0.0:
		out.fog_tint = fog_sum / fog_w
	out.fog_tint_weight = fog_max
	if cel_w > 0.0:
		out.cel_shadow_tint = shadow_sum / cel_w
		out.cel_highlight_tint = highlight_sum / cel_w
	out.cel_tint_weight = cel_max
	if horizon_w > 0.0:
		out.horizon_tint = horizon_sum / horizon_w
	out.horizon_tint_weight = horizon_max
	return out
