extends Borrow
## Time bomb: its blast throws pieces of what it is glued to (or sits on), in their state. The blast's own hole takes
## the piece itself, so the pieces are made fresh of its material once the hole is dug, and thrown out of it.

const CHUNK := 0.4 ## half-size of each piece: the smallest a part can be torn as
const POWER := 250
const COUNT := 4
const OUT := 1.6 ## metres from the blast they are made at: past the brunt, inside the hole


func _ready() -> void:
	(get_parent().get_node(^"Device") as TimeBomb).detonated.connect(_detonated)


func _detonated(at: Vector3) -> void:
	var s := source()
	if not s.is_empty():
		_throw_soon(states.city, at, s.material, s.state, s.normal, (device as TimeBomb).strength)


## The bomb is gone by then, so this asks the tree, not the bomb.
static func _throw_soon(city: CityWorld, at: Vector3, material: int, st: Dictionary, normal: Vector3, strength: float) -> void:
	city.get_tree().create_timer(0.05, true, true).timeout.connect(func() -> void:
		if not is_instance_valid(city):
			return
		var side := normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.FORWARD).normalized()
		for i in COUNT:
			var dir := (side.rotated(normal, i * TAU / COUNT) + normal).normalized()
			Budget.ask(&"body", _chunk.bind(city, at + dir * OUT, dir, material, st, strength)))


static func _chunk(city: CityWorld, where: Vector3, dir: Vector3, material: int, st: Dictionary, strength: float) -> void:
	if not is_instance_valid(city) or not Borrow.cuttable(material, POWER):
		return # a blast-proof piece (the foundation) would leave the cube it builds behind
	var xf := Transform3D(Basis(), where)
	city.world.build_box(xf, Vector3.ONE * CHUNK, material, true)
	var p := city.bridge.tear_box(xf, Vector3.ONE * (CHUNK + 0.1), POWER)
	if p == null:
		return
	Borrow.paint(city, where, CHUNK + 0.3, st)
	p.apply_central_impulse(dir * minf(strength * 0.1, p.mass * 12.0))
