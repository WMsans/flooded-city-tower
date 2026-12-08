class_name Shove
extends Node
## A shove: every living climber within REACH of the eyes and ANGLE of where they look is knocked loose and sent away
## at SPEED. It never kills; a fall onto something hard does.

const REACH := 2.5
const ANGLE := 45.0 ## degrees either side of the look
const SPEED := 6.0 ## m/s away, and 1 m/s up
const COOLDOWN := 0.5

var _ready_at := 0.0 ## the time it may shove again


## Shoves; how many it reached. Nothing while it cools down.
func shove() -> int:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _ready_at:
		return 0
	_ready_at = now + COOLDOWN
	var player := get_parent() as Player
	var eye := player.camera.global_position
	var look := -player.camera.global_basis.z
	var n := 0
	for m: Climber in get_tree().get_nodes_in_group(&"mutant"):
		var to := m.global_position - eye
		if m.mode == Climber.DEAD or to.length() > REACH or rad_to_deg(look.angle_to(to)) > ANGLE:
			continue
		var away := Vector3(m.global_position.x - player.global_position.x, 0.0, m.global_position.z - player.global_position.z).normalized()
		m.knock()
		m.linear_velocity = away * SPEED + Vector3.UP
		n += 1
	return n
