class_name Pickup
extends Area3D
## One upgrade lying in the city, for whoever takes it first. A glowing ball in the colour of its relic is a relic.

var what: StringName ## &"relic", or &"chamber", &"pressure" or &"nozzle" until the cut-over removes them
var value: Variant ## a relic's id, the tier of a pressure, the name of a nozzle


func _ready() -> void:
	add_to_group(&"pickup")
	var mesh := MeshInstance3D.new()
	var color: Color
	match what:
		&"relic":
			var ball := SphereMesh.new()
			ball.radius = 0.25
			ball.height = 0.5
			mesh.mesh = ball
			color = Relics.make(value).color()
		&"chamber":
			var tank := CylinderMesh.new()
			tank.top_radius = 0.18
			tank.bottom_radius = 0.18
			tank.height = 0.55
			mesh.mesh = tank
			color = Color(0.2, 0.9, 0.9)
		&"pressure":
			var ring := TorusMesh.new()
			ring.inner_radius = 0.14
			ring.outer_radius = 0.28
			mesh.mesh = ring
			mesh.rotation.x = PI / 2.0 # stood up, facing out
			color = Color(1.0, 0.55, 0.1)
		&"nozzle":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.04
			cone.bottom_radius = 0.22
			cone.height = 0.5
			mesh.mesh = cone
			color = Color(0.95, 0.25, 0.8)
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.emission_enabled = true # read at night and in the shade
	look.emission = color
	mesh.material_override = look
	add_child(mesh)


## Gives `p` what this is, and goes.
func take(p: Player) -> void:
	match what:
		&"relic":
			p.sprayer.relics.add(value)
		&"chamber":
			p.sprayer.add_chamber()
		&"pressure":
			p.sprayer.raise_pressure(value)
		&"nozzle":
			p.sprayer.add_nozzle(value)
	queue_free()
