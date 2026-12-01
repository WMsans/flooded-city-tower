extends RigidBody3D
## A stand-in for a mutant: a capsule circling the tower at 3 m/s, feeling around itself with 6 rays a tick.

var turn := 0.0
var _rays: Array[Vector3] = [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
var _query := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	collision_layer = 4
	collision_mask = 5
	mass = 80.0
	gravity_scale = 0.0
	lock_rotation = true
	var s := CapsuleShape3D.new()
	s.radius = 0.3
	s.height = 1.2
	var cs := CollisionShape3D.new()
	cs.shape = s
	add_child(cs)
	var m := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 1.2
	m.mesh = mesh
	add_child(m)
	position = Vector3(cos(turn) * 8.0, 3.0 + fmod(turn * 7.0, 10.0), sin(turn) * 8.0)
	_query.exclude = [get_rid()]


func _physics_process(_dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for r in _rays:
		_query.from = global_position
		_query.to = global_position + r * 1.5
		space.intersect_ray(_query)
	var flat := Vector3(global_position.x, 0, global_position.z)
	var want := Vector3.UP.cross(flat.normalized()) * 3.0 - flat.normalized() * (flat.length() - 7.0)
	linear_velocity = Vector3(want.x, sin(turn + Time.get_ticks_msec() / 1500.0), want.z)
