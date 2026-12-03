extends Node
## Makes its part a hub (a hinged part) for tk_build, as tk_build's own tests/hub.gd does.

func tk_joint() -> Dictionary:
	return {anchor = Transform3D(), type = "hinge", min = -180.0, max = 180.0, motor_force = 20.0}
