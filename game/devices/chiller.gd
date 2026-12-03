class_name Chiller
extends TkDevice
## The flame emitter's cold twin: while on, it chills a cone in front of it (its -Z), voxels and bodies alike.

signal chilled(body: Node)

@export var range := 5.0
@export var angle := 30.0 ## half-angle of the cone, degrees
@export var cold := -60.0 ## degrees it pulls the cone toward

var _world: VoxelWorld
var _elements: Array[int] = []
var _inside := {}


func tk_tick(_dt: float) -> void:
	if _world == null:
		_world = get_tree().get_first_node_in_group(&"dk_world")
		if _world == null:
			return
	var fwd := -part.global_basis.z.normalized()
	for i in 3: # three balls along the cone, as VoxelBridge does for flames
		var along := range * (0.25 + 0.3 * i)
		var at := part.global_position + fwd * along
		if _elements.size() <= i:
			_elements.append(_world.add_element_sphere(at, maxf(0.4, along * tan(deg_to_rad(angle)) * 0.6), {"temperature": cold}, 1e9))
		else:
			_world.move_element(_elements[i], Transform3D(Basis(), at))
	var cos_limit := cos(deg_to_rad(angle))
	var now := {}
	for e in bodies_within(part.global_position, range):
		var to: Vector3 = e.body.global_position - part.global_position
		if to.length() > 0.01 and to.normalized().dot(fwd) >= cos_limit:
			now[e.body] = true
			if not _inside.has(e.body):
				chilled.emit(e.body)
	_inside = now


func tk_stop() -> void:
	for id in _elements:
		_world.remove_element(id)
	_elements.clear()
	_inside.clear()


func _exit_tree() -> void:
	if not _elements.is_empty() and is_instance_valid(_world):
		tk_stop()
