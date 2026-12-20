class_name Pickup
extends Area3D
## One relic lying in the city, for whoever takes it first: a glowing ball in the colour of its relic.

const PULL_DAMP := 4.0 ## 1/s drag on magnetic pull speed
const MAX_PULL_SPEED := 12.0 ## m/s cap on magnetic pull speed
const RADIUS := 0.25 ## visual and collision clearance radius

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


func _physics_process(dt: float) -> void:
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
	if world3d != null:
		var space := world3d.direct_space_state
		var dir := step.normalized()
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step + dir * RADIUS, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var stop := (hit.position as Vector3) - dir * RADIUS
			if (stop - global_position).dot(dir) > 0.0:
				global_position = stop
			var n: Vector3 = hit.normal
			var into := _velocity.dot(n)
			if into < 0.0:
				_velocity -= n * into
			return
	global_position += step


## Gives `p` what this is, and goes.
func take(p: Player) -> void:
	p.sprayer.relics.add(value)
	queue_free()
