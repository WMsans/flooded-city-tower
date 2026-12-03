class_name DeviceLook
extends Node3D
## What a device looks like: salvaged city machinery built from a few plain shapes, with a marking that lights while
## it runs. Each shape points the way its device works (fans, rockets and emitters along -Z, springs and balloons up).

@export var kind: StringName
@export var size := Vector3.ONE

const RUST := Color(0.48, 0.27, 0.16)
const STEEL := Color(0.36, 0.38, 0.4)
const PAINT := Color(0.86, 0.62, 0.18) ## hazard yellow
const MARK := Color(0.3, 0.9, 0.85)

var _mark: StandardMaterial3D


func _ready() -> void:
	_mark = StandardMaterial3D.new()
	_mark.albedo_color = MARK
	_mark.emission_enabled = true
	_mark.emission = MARK
	_mark.emission_energy_multiplier = 0.2
	var s := size
	match kind:
		&"fan":
			_drum(Vector3.ZERO, s.x * 0.5, s.z, STEEL, Vector3(PI / 2, 0, 0))
			for i in 4:
				_box(Vector3(0, 0, -s.z * 0.35), Vector3(0.12, s.y * 0.85, 0.05), RUST, Vector3(0, 0, i * PI / 4))
		&"steering_stick":
			_box(Vector3(0, -s.y * 0.4, 0), Vector3(s.x, 0.12, s.z), STEEL)
			_drum(Vector3(0, 0, 0), 0.05, s.y * 0.8, PAINT)
			_drum(Vector3(0, s.y * 0.4, 0), 0.08, 0.3, RUST, Vector3(0, 0, PI / 2))
		&"balloon":
			_box(Vector3.ZERO, s, RUST)
			_ball(Vector3(0, 1.4, 0), 1.0, Color(0.82, 0.78, 0.68))
		&"rocket":
			_drum(Vector3.ZERO, s.x * 0.5, s.z, PAINT, Vector3(PI / 2, 0, 0))
			_drum(Vector3(0, 0, s.z * 0.55), s.x * 0.35, 0.2, STEEL, Vector3(PI / 2, 0, 0))
		&"cannon":
			_box(Vector3(0, -0.15, 0.2), Vector3(s.x, 0.3, s.z * 0.6), STEEL)
			_drum(Vector3(0, 0.05, -0.1), 0.18, s.z, RUST, Vector3(PI / 2, 0, 0))
		&"wheel":
			_drum(Vector3.ZERO, 0.5, 0.3, Color(0.12, 0.12, 0.13), Vector3(PI / 2, 0, 0))
			_drum(Vector3.ZERO, 0.22, 0.32, PAINT, Vector3(PI / 2, 0, 0))
		&"spring":
			_box(Vector3(0, -s.y * 0.35, 0), Vector3(s.x, 0.12, s.z), STEEL)
			_drum(Vector3.ZERO, s.x * 0.3, s.y * 0.6, RUST)
			_box(Vector3(0, s.y * 0.4, 0), Vector3(s.x * 0.9, 0.1, s.z * 0.9), PAINT)
		&"time_bomb":
			_ball(Vector3.ZERO, s.x * 0.5, Color(0.2, 0.2, 0.2))
			_drum(Vector3(0, s.y * 0.5, 0), 0.05, 0.2, PAINT)
		&"hover_plate":
			_box(Vector3.ZERO, s, Color(0.3, 0.33, 0.38))
		&"trigger":
			_box(Vector3.ZERO, s, PAINT)
		_: # flame, shock, chiller, stabilizer: a canister with a nozzle
			_box(Vector3.ZERO, s * Vector3(1, 1, 0.75), RUST if kind != &"chiller" else Color(0.7, 0.85, 0.9))
			_drum(Vector3(0, 0, -s.z * 0.45), s.x * 0.25, s.z * 0.3, STEEL, Vector3(PI / 2, 0, 0))
	_box(Vector3(0, s.y * 0.5 + 0.01, 0), Vector3(s.x * 0.6, 0.02, 0.08), Color.WHITE).material_override = _mark
	var d := DeviceTable.device(get_parent())
	if d:
		d.active_changed.connect(_light)
		_light(d.active)


func _light(on: bool) -> void:
	_mark.emission_energy_multiplier = 4.0 if on else 0.2


func _box(at: Vector3, s: Vector3, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = s
	return _add(m, at, color, rot)


func _drum(at: Vector3, r: float, h: float, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	return _add(m, at, color, rot)


func _ball(at: Vector3, r: float, color: Color) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return _add(m, at, color, Vector3.ZERO)


func _add(mesh: Mesh, at: Vector3, color: Color, rot: Vector3) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	add_child(mi)
	return mi
