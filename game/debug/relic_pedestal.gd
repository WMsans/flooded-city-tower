class_name RelicPedestal
extends Pickup
## A white-room display pedestal: an already-open relic chest resting atop a plinth; pressing [E] grants
## a stack immediately and leaves the display open for repeated testing.


func _ready() -> void:
	buried = false
	super._ready()
	# Start already open so every relic in the white room shows its emblem, title and blurb immediately.
	state = State.OPEN
	_lid_angle = _open_angle
	_lid_target = _open_angle
	if _lid_hinge != null:
		_lid_hinge.rotation.x = _open_angle
	if _lock != null:
		_lock.visible = false
	if _loot != null:
		_loot.visible = true
	if _emblem != null:
		_emblem.visible = true
		_emblem.position = Vector3(0.0, _emblem_pop_y, 0.0)
	_emblem_progress = 1.0
	if _solid_shape != null:
		_solid_shape.disabled = true


func _physics_process(_dt: float) -> void:
	_update_label()


func interact(p: Player) -> void:
	p.sprayer.relics.add(value)


func take(p: Player) -> void:
	p.sprayer.relics.add(value)
