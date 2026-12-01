class_name Player
extends CharacterBody3D
## One player's body: walking and looking. Reads the input map only while `is_local`.

const WALK := 5.0
const SPRINT := 8.0
const JUMP := 9.0
const GRAVITY := 24.0
const ACCEL := 60.0
const LOOK := 0.0025

@export var is_local := true ## driven by this machine's input

var active := false ## held still while false (the city is not ready)

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	add_to_group(&"player")
	add_to_group(&"tk_rider")
	camera.current = is_local


func _unhandled_input(e: InputEvent) -> void:
	if not is_local:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * LOOK)
		camera.rotation.x = clampf(camera.rotation.x - e.relative.y * LOOK, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled() # the click that takes the mouse does nothing else
	elif e.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(dt: float) -> void:
	if not active:
		return
	var dir := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back") if is_local else Vector2.ZERO
	var speed := SPRINT if is_local and Input.is_action_pressed(&"sprint") else WALK
	var wish := global_basis * Vector3(dir.x, 0, dir.y).limit_length() * speed
	velocity.x = move_toward(velocity.x, wish.x, ACCEL * dt)
	velocity.z = move_toward(velocity.z, wish.z, ACCEL * dt)
	velocity.y -= GRAVITY * dt
	if is_local and is_on_floor() and Input.is_action_pressed(&"jump"):
		velocity.y = JUMP
	move_and_slide()
