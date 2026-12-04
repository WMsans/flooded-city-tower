extends Borrow
## Trigger plate: senses the piece it is glued to (or sits on): weight coming onto it, or its becoming burning, wet,
## charged or frozen. Each change sets it off as a press would.

var _was := {}
var _box := BoxShape3D.new()
var _q := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	mouth = Vector3.DOWN


func tick(s: Dictionary, _span: float) -> void:
	var t := device as TkTrigger
	if s.is_empty() or not t.active:
		_was.clear()
		return
	var st: Dictionary = s.state
	var now := {"burning": st.burning, "wet": st.wetness > 0.5, "charged": st.charge > ChemBody.WRITE,
		"frozen": st.frost > 0.5 or st.temperature < -10.0, "loaded": _loaded(s)}
	var fire := false
	for k: String in now:
		if now[k] and _was.has(k) and not _was[k]:
			fire = true
	_was = now
	if fire:
		t._left = t.hold
		if not t.pressed:
			t.pressed = true
			t._switch(true)
			t.triggered.emit(s.part if s.part else t.part)
			t.spend(1.0)


## Something other than its own build resting on the piece.
func _loaded(s: Dictionary) -> bool:
	var p: RigidBody3D = s.part
	if p == null:
		return false
	var box := Borrow.bounds(p)
	_box.size = Vector3(box.size.x, 0.3, box.size.z)
	_q.shape = _box
	_q.transform = p.global_transform.orthonormalized() * Transform3D(Basis(), box.get_center() + Vector3.UP * (box.size.y * 0.5 + 0.15))
	_q.exclude = [device.island.get_rid()] if device.island else []
	_q.collision_mask = 1 | 2 | 4
	return not TkDevice.rigid_hits(p.get_world_3d().direct_space_state, _q, true).is_empty()
