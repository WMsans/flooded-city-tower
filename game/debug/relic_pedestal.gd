class_name RelicPedestal
extends Pickup
## A white-room pedestal: the normal relic look and label, but taking it grants a stack and leaves it in place.

const PLINTH_HEIGHT := 0.4
const PLINTH_RADIUS := 0.48


func _ready() -> void:
	super._ready()
	var plinth := MeshInstance3D.new()
	plinth.name = &"Plinth"
	var mesh := CylinderMesh.new()
	mesh.top_radius = PLINTH_RADIUS
	mesh.bottom_radius = PLINTH_RADIUS + 0.04
	mesh.height = PLINTH_HEIGHT
	mesh.radial_segments = 16
	mesh.rings = 1
	plinth.mesh = mesh
	plinth.position.y = -PLINTH_HEIGHT * 0.5
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.94, 0.94, 0.94)
	look.roughness = 0.85
	plinth.material_override = look
	add_child(plinth)


func _physics_process(_dt: float) -> void:
	_update_label()


func take(p: Player) -> void:
	p.sprayer.relics.add(value)
