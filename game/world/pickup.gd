class_name Pickup
extends Area3D
## One relic lying in the city, for whoever takes it first: a glowing ball in the colour of its relic.

var what: StringName = &"relic"
var value: Variant ## the relic's id


func _ready() -> void:
	add_to_group(&"pickup")
	var mesh := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.25
	ball.height = 0.5
	mesh.mesh = ball
	var color := Relics.make(value).color()
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.emission_enabled = true # read at night and in the shade
	look.emission = color
	mesh.material_override = look
	add_child(mesh)


## Gives `p` what this is, and goes.
func take(p: Player) -> void:
	p.sprayer.relics.add(value)
	queue_free()
