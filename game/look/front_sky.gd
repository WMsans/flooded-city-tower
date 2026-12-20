class_name FrontSky
extends Node3D
## Tonight's fronts on the horizon, upwind, from midday: each its own outline and tint.

const FAR := 1500.0 ## metres off: behind the city, inside the camera's far
const ARC := deg_to_rad(80.0) ## of the horizon each front takes
const COLUMNS := 48
const TALL := 2.0 ## the outlines stand this much taller than drawn, to clear the skyline
const TINT := {&"rain": Color(0.30, 0.36, 0.46), &"thunder": Color(0.16, 0.12, 0.26), &"wind": Color(0.72, 0.66, 0.50),
	&"cold": Color(0.74, 0.90, 1.0), &"heat": Color(1.0, 0.46, 0.20), &"fog": Color(0.80, 0.80, 0.78),
	&"surge": Color(0.06, 0.30, 0.30), &"debris": Color(0.48, 0.42, 0.36)}

var weather: Weather

var _shown: Array[StringName] = []


## The outline of a front, left to right: COLUMNS of (foot, top), metres over the water at FAR before TALL.
static func outline(front: StringName) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in COLUMNS:
		var t := (i + 0.5) / COLUMNS
		var c := Vector2.ZERO
		match front:
			&"rain": # a low flat bank
				c.y = 130.0 + 15.0 * sin(t * 17.0)
			&"thunder": # an anvil over a dark foot
				c.y = 420.0 if absf(t - 0.5) < 0.22 else 130.0
				if absf(t - 0.5) >= 0.12 and absf(t - 0.5) < 0.22:
					c.x = 330.0
					out.append(c)
					continue
			&"wind": # torn streaks, high
				c.x = 160.0 + 90.0 * float(i / 6 % 3)
				c.y = c.x + (35.0 if i % 6 < 4 else 0.0)
			&"cold": # sharp peaks
				c.y = 90.0 + 210.0 * absf(fposmod(t * 7.0, 1.0) - 0.5) * 2.0
			&"heat": # a wide low dome, shimmering
				c.y = 170.0 * sin(t * PI) + 20.0 * float(i % 2)
			&"fog": # a level wall
				c.y = 220.0
			&"surge": # a wave rearing and breaking
				c.y = 40.0 + 300.0 * t * t if t < 0.8 else 80.0
			&"debris": # a jagged bank of shards
				c.x = 35.0 * float(i % 4)
				c.y = 90.0 + 200.0 * absf(fposmod(t * 11.0, 1.0) - 0.5) * 2.0 + 30.0 * float(i % 2)
		c *= minf(1.0, minf(t, 1.0 - t) * 6.0) # it thins away at its ends
		out.append(c)
	return out


func _process(_dt: float) -> void:
	refresh()


## Shows tonight's fronts round the camera, if they are to be seen.
func refresh() -> void:
	visible = weather.visible()
	if not visible:
		return
	if _shown != weather.tonight:
		_shown = weather.tonight.duplicate()
		for c in get_children():
			remove_child(c)
			c.queue_free()
		for f in _shown:
			add_child(_mesh(f))
	var cam := get_viewport().get_camera_3d()
	if cam:
		position = Vector3(cam.global_position.x, weather.city.flood.level, cam.global_position.z)
	var from := atan2(-weather.heading.x, -weather.heading.z)
	var sky := weather.city.environment.sky.sky_material as ProceduralSkyMaterial
	var light := clampf(sky.sky_horizon_color.get_luminance() * 1.3, 0.35, 1.0) # unshaded, so it darkens with the sky by hand
	for i in get_child_count():
		var band := get_child(i) as MeshInstance3D
		band.rotation.y = from + i * ARC * 0.6 # a second front stands beside the first
		(band.mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(TINT[_shown[i]] * light, 0.85)


## A band of the horizon towards +Z, in the shape of `front`.
static func _mesh(front: StringName) -> MeshInstance3D:
	var cols := outline(front)
	var points := PackedVector3Array()
	for i in cols.size():
		var a := (float(i) / cols.size() - 0.5) * ARC
		var b := (float(i + 1) / cols.size() - 0.5) * ARC
		var l := Vector3(sin(a), 0, cos(a)) * FAR
		var r := Vector3(sin(b), 0, cos(b)) * FAR
		var lo := Vector3.UP * cols[i].x * TALL
		var hi := Vector3.UP * cols[i].y * TALL
		points.append_array([l + lo, l + hi, r + hi, l + lo, r + hi, r + lo])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.disable_fog = true
	mesh.surface_set_material(0, look)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
