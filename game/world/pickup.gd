class_name Pickup
extends Area3D
## One relic lying in the city, for whoever takes it first: a glowing ball in the colour of its relic.

const PULL_DAMP := 4.0 ## 1/s drag on magnetic pull speed
const MAX_PULL_SPEED := 12.0 ## m/s cap on magnetic pull speed
const RADIUS := 0.25 ## visual and collision clearance radius
const GRAVITY := 24.0 ## m/s^2 fall acceleration when unsupported
const SUPPORT_REACH := RADIUS + 0.08 ## how far down a pickup looks for ground under it

var what: StringName = &"relic"
var value: Variant ## the relic's id
var pull := Vector3.ZERO ## m/s^2 acceleration applied this physics frame by magnets

var _velocity := Vector3.ZERO


func _ready() -> void:
	add_to_group(&"pickup")
	var mesh := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = RADIUS
	ball.height = RADIUS * 2.0
	mesh.mesh = ball
	var color := Relics.make(value).color()
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.emission_enabled = true # read at night and in the shade
	look.emission = color
	mesh.material_override = look
	add_child(mesh)


func _supported() -> bool:
	var world3d := get_world_3d()
	if world3d == null or world3d.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * SUPPORT_REACH, 1)
	return not world3d.direct_space_state.intersect_ray(q).is_empty()


func _physics_process(dt: float) -> void:
	if not _supported():
		_velocity.y -= GRAVITY * dt
	if pull == Vector3.ZERO and _velocity == Vector3.ZERO:
		return
	_velocity += pull * dt
	pull = Vector3.ZERO
	_velocity *= exp(-PULL_DAMP * dt)
	var speed := _velocity.length()
	if speed > MAX_PULL_SPEED:
		_velocity = _velocity / speed * MAX_PULL_SPEED
		speed = MAX_PULL_SPEED
	if speed < 0.01:
		_velocity = Vector3.ZERO
		return
	var step := _velocity * dt
	if step.length_squared() < 1e-10:
		return
	var world3d := get_world_3d()
	if world3d == null:
		global_position += step
		return
	var space := world3d.direct_space_state
	var pos := global_position
	var rem := step
	for _pass in 2:
		if rem.length_squared() < 1e-10:
			break
		var dir := rem.normalized()
		var q := PhysicsRayQueryParameters3D.create(pos, pos + rem + dir * RADIUS, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			pos += rem
			break
		var n := (hit.normal as Vector3).normalized()
		var into_step := rem.dot(n)
		if into_step < 0.0:
			var perp := (pos - (hit.position as Vector3)).dot(n)
			var frac := clampf(maxf(perp - RADIUS, 0.0) / -into_step, 0.0, 1.0)
			pos += rem * frac
			rem = rem * (1.0 - frac)
			var post_perp := (pos - (hit.position as Vector3)).dot(n)
			if post_perp < RADIUS:
				pos += n * (RADIUS - post_perp)
			rem -= n * rem.dot(n)
		else:
			pos += rem
			rem = Vector3.ZERO
		var into := _velocity.dot(n)
		if into < 0.0:
			_velocity -= n * into
	global_position = pos


## Gives `p` what this is, and goes.
func take(p: Player) -> void:
	p.sprayer.relics.add(value)
	queue_free()
