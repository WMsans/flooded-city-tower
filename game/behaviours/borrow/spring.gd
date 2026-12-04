extends Borrow
## Spring: stiffness from what it stands on. Rubber throws far, steel hard, glass once, as shards.

const STIFF := {Mat.RUBBER: 1.8, Mat.FOAM: 0.5, Mat.GLASS: 1.4, Mat.ICE: 1.2, Mat.TIMBER: 1.1, Mat.CHAR: 0.6}


func _ready() -> void:
	(get_parent().get_node(^"Device") as Spring).launched.connect(_launched)


func factor(s: Dictionary) -> float:
	return STIFF.get(s.get("material", -1), 1.0)


func _launched(_b: RigidBody3D) -> void:
	var s := source()
	if s.get("material", -1) != Mat.GLASS:
		return
	var f: VoxelFragment = states.city.bridge.fragment_of(s.part) if s.part else null # it springs once, and shatters
	if f:
		f.impact(s.point - s.normal * 0.1, 1e6)
	else:
		states.city.world.impact(s.point - s.normal * 0.1, 1e6)
