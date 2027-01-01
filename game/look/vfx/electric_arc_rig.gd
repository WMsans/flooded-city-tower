class_name ElectricArcRig
extends Node3D
## A small pool of jagged lightning ribbons, rebuilt in place as each one expires. Reuses LightningBolt's ribbon
## mesh and shader with an electric cyan palette. Points are local to the rig.

enum Mode { PYLON, GRATE, LOCAL_TERMINAL }

const CORE := Vector3(2.2, 2.75, 3.0)
const CORONA := Color(0.16, 0.86, 1.0)
const GRATE_BAR_X: Array[float] = [-1.35, -0.93, -0.56, -0.19, 0.19, 0.56, 0.93, 1.35]
const DRAW_RANGE := 55.0

var active := true:
	set(v):
		active = v
		if not active:
			_hide_all()
		set_process(active)
var sputter_ratio := 0.0 ## 0 = normal, above 0 = shorter and slower (re-energize warning)
var mode := Mode.LOCAL_TERMINAL
var arc_scale := 1.0

var _slots: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func configure(p_mode: int, p_scale := 1.0, p_pool_size := 3) -> void:
	mode = p_mode as Mode
	arc_scale = p_scale
	_rng.randomize()
	for i in clampi(p_pool_size, 2, 4) - _slots.size():
		var mi := MeshInstance3D.new()
		mi.name = &"Arc%d" % i
		mi.mesh = ArrayMesh.new()
		var mat := LightningBolt._make_bolt_mat(LightningBolt.TELEGRAPH_PRIORITY, 0.0, 0.012, -1000000.0, CORE, CORONA)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = DRAW_RANGE
		mi.visible = false
		add_child(mi)
		_slots.append({"mesh": mi, "mat": mat, "age": 0.0, "life": 0.0, "cooldown": _rng.randf() * 0.15})


func _hide_all() -> void:
	for s in _slots:
		(s.mesh as MeshInstance3D).visible = false
		s.life = 0.0
		s.cooldown = 0.0


func _process(dt: float) -> void:
	if not active or not is_visible_in_tree():
		return
	var weak := clampf(sputter_ratio, 0.0, 1.0)
	for s in _slots:
		var mi: MeshInstance3D = s.mesh
		var mat: ShaderMaterial = s.mat
		if mi.visible:
			s.age += dt
			if s.age >= s.life:
				mi.visible = false
				s.cooldown = _rng.randf_range(0.02, 0.14) + weak * _rng.randf_range(0.15, 0.45)
			else:
				var k := 1.0 - float(s.age) / float(s.life)
				mat.set_shader_parameter(&"fade", k * (0.75 + 0.35 * _rng.randf()))
			continue
		s.cooldown -= dt
		if s.cooldown > 0.0:
			continue
		_rebuild(s, weak)


func _rebuild(s: Dictionary, weak: float) -> void:
	var reach := 1.0 - 0.55 * weak
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var jitter := 0.1
	var width := 0.03
	match mode:
		Mode.PYLON:
			var ang := _rng.randf() * TAU
			var out := Vector3(cos(ang), 0.0, sin(ang))
			if _rng.randf() < 0.5:
				a = Vector3(0.0, 2.12, 0.0)
				b = out * 0.42 + Vector3(0.0, _rng.randf_range(0.90, 1.82), 0.0)
				jitter = 0.16
				width = 0.035
			else:
				a = out * 0.35 + Vector3(0.0, _rng.randf_range(0.9, 2.2), 0.0)
				b = out * _rng.randf_range(1.8, 3.3) * reach + Vector3(0.0, _rng.randf_range(0.15, 2.2), 0.0)
				jitter = 0.32
				width = 0.055
		Mode.GRATE:
			if _rng.randf() < 0.22:
				a = Vector3(-1.15, 2.44, 0.0)
				b = Vector3(1.15 if _rng.randf() < 0.5 else 0.0, 2.44, 0.0)
			else:
				var i := _rng.randi_range(0, GRATE_BAR_X.size() - 3)
				var y := _rng.randf_range(0.25, 2.35)
				a = Vector3(GRATE_BAR_X[i], y, 0.07 if _rng.randf() < 0.5 else -0.07)
				b = Vector3(GRATE_BAR_X[i + _rng.randi_range(1, 2)], clampf(y + _rng.randf_range(-0.5, 0.5), 0.25, 2.35), a.z)
			b = a.lerp(b, reach)
			jitter = 0.13
			width = 0.028
		Mode.LOCAL_TERMINAL:
			var ang := _rng.randf() * TAU
			var start := Vector3(cos(ang), 0.0, sin(ang)) * _rng.randf_range(0.05, 0.24) * arc_scale
			var turn := ang + _rng.randf_range(1.8, 4.4)
			var dir := Vector3(cos(turn), _rng.randf_range(-0.25, 0.45), sin(turn)).normalized()
			a = start
			b = start + dir * _rng.randf_range(0.28, 0.55) * arc_scale * reach
			jitter = 0.08 * arc_scale
			width = 0.018 * arc_scale
	var segs := 6
	var pts: Array[Vector3] = []
	for j in segs + 1:
		var t := float(j) / float(segs)
		var p := a.lerp(b, t)
		if j > 0 and j < segs:
			p += Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) \
				* jitter * sin(t * PI)
		pts.append(p)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	LightningBolt._append_ribbon(verts, normals, uvs, uv2s, indices, pts, width, width * 0.45)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = (s.mesh as MeshInstance3D).mesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	(s.mat as ShaderMaterial).set_shader_parameter(&"fade", 1.0)
	(s.mat as ShaderMaterial).set_shader_parameter(&"trail_v_offset", _rng.randf())
	(s.mesh as MeshInstance3D).visible = true
	s.age = 0.0
	s.life = _rng.randf_range(0.07, 0.17)
