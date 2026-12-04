extends Borrow
## Flame, chiller and shock: pressed to a piece, they pour into the whole of it instead of a cone.

var pour := {} ## the element poured


func _init() -> void:
	mouth = Vector3.FORWARD # its front


func _pressed(s: Dictionary) -> bool:
	return s.get("part") != null


func factor(s: Dictionary) -> float:
	return 0.05 if _pressed(s) else 1.0 # no cone: it all goes in


func tick(s: Dictionary, _span: float) -> void:
	if not device.active or not _pressed(s):
		return
	var box := Borrow.bounds(s.part)
	# a row of small spheres along its longest side: the whole piece, and little round it
	var axis := 0 if box.size.x >= maxf(box.size.y, box.size.z) else (1 if box.size.y >= box.size.z else 2)
	var r := maxf(0.5, box.size[(axis + 1) % 3] * 0.75)
	var n := maxi(1, ceili(box.size[axis] / r))
	for i in n:
		var local := box.get_center()
		local[axis] = box.position[axis] + box.size[axis] * (i + 0.5) / n
		states.city.world.add_element_sphere(s.part.global_transform * local, r, pour, 0.15, 8.0)
