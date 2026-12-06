extends Borrow
## Cannon: cuts its shot out of the piece at its breech (or glued to it): the ball is that material, in that state,
## and the piece is left with a hole.

const R := 0.4 ## the shot's half-size: a cube, the smallest a part can be torn as
const POWER := 250
const LOAD := 0.15 ## seconds the shot sits in the barrel ## it cuts anything but the foundation


func _init() -> void:
	mouth = Vector3.BACK # its breech


func _ready() -> void:
	(get_parent().get_node(^"Device") as Cannon).fired.connect(_fired)


func _fired(ball: RigidBody3D) -> void:
	var s := source()
	if not s.is_empty():
		Budget.ask(&"body", _cut.bind(ball, s, states.city))


static func _cut(ball: RigidBody3D, s: Dictionary, city: CityWorld) -> void:
	if not is_instance_valid(ball) or not is_instance_valid(city) or not Borrow.cuttable(s.material, POWER):
		return # the foundation: the ball flies as it is, no cube left built at the muzzle
	var inside: Vector3 = s.point - s.normal * R
	if s.part == null:
		city.world.dig_sphere(inside, R, POWER)
	elif is_instance_valid(s.part) and city.bridge.fragment_of(s.part):
		(city.bridge.fragment_of(s.part) as VoxelFragment).dig_sphere(inside, R, POWER)
	else:
		return
	var at := ball.global_position # made where the ball is, out of nothing, at once
	city.world.build_box(Transform3D(Basis(), at), Vector3.ONE * R, s.material, true)
	var shot := city.bridge.tear_box(Transform3D(Basis(), at), Vector3.ONE * (R + 0.05), POWER)
	if shot == null:
		return
	shot.set_meta(&"tk_projectile", true)
	city.bonds.watch_contacts(shot, true)
	Borrow.paint(city, at, R + 0.2, s.state)
	shot.freeze = true # held in the barrel a moment, so it takes the piece's state before it flies
	var v := ball.linear_velocity
	ball.queue_free()
	city.get_tree().create_timer(LOAD, true, true).timeout.connect(func() -> void:
		if is_instance_valid(shot):
			shot.freeze = false
			shot.linear_velocity = v)
