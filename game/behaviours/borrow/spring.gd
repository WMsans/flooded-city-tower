extends Borrow
## Spring: stiffness from what it stands on: its bounce throws far (rubber), its hardness throws hard (steel), and
## what breaks at the spring's own blow (glass) springs once, as shards.


func _ready() -> void:
	(get_parent().get_node(^"Device") as Spring).launched.connect(_launched)


func factor(s: Dictionary) -> float:
	var d := Borrow.material_def(s.get("material", -1))
	if d == null:
		return 1.0
	return (1.0 + 2.0 * d.bounce) * (0.7 + 0.06 * d.hardness)


func _launched(_b: RigidBody3D) -> void:
	var s := source()
	if s.is_empty():
		return
	var blow: float = (device as Spring).launch # the blow it pushes off with lands on what it stands on
	var at: Vector3 = s.point - s.normal * 0.1
	var f: VoxelFragment = states.city.bridge.fragment_of(s.part) if s.part else null
	if f:
		f.impact(at, blow)
	else:
		states.city.world.impact(at, blow)
