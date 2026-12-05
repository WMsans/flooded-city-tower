extends Borrow
## Wheel: its rim is the material it is glued to: its grip is that material's friction (ice slips, rubber holds),
## and a steel rim driven over the ground throws sparks.

const RIM := 0.7 ## the friction its own tuning is for: a timber rim
const SPARK := {"temperature": 450.0, "fire_strength": 0.6}

var _friction := -1.0
var _grip := -1.0


func _init() -> void:
	mouth = Vector3.ZERO # glued only


func tick(s: Dictionary, _span: float) -> void:
	var w := device as Wheel
	if _friction < 0.0:
		_friction = w.friction
		_grip = w.grip
	var m: int = s.get("material", -1)
	var d := Borrow.material_def(m)
	var k := d.friction / RIM if d else 1.0
	w.friction = _friction * k
	w.grip = _grip * k
	if (m == Mat.STEEL or m == Mat.RUSTED_STEEL) and w.active:
		var ground := states.city.world.raycast(w.part.global_position, Vector3.DOWN, w.radius + 0.3)
		if not ground.is_empty(): # a steel rim driven over the ground scrapes sparks
			states.city.world.add_element_sphere(ground.position, 0.3, SPARK, 0.15)
