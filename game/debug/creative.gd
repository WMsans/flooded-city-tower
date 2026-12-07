class_name CreativeMode
extends Node
## Debug only: F1 flies the player through the city with no collision, LMB digs a ball of voxels, RMB builds one or
## spawns the chosen item. It digs terrain and torn-off parts alike, and finds everything it needs at runtime, so no
## other node or script knows of it: take the node out of the scene and the game plays exactly as before.
##
## It flies by writing the player's global position while the player is held still (`active = false`), which keeps
## the VoxelViewer on the player, so chunks keep streaming. Mouse look is the player's own.

const FLY := 12.0 ## m/s
const BOOST := 40.0 ## m/s with Shift
const REACH := 60.0 ## m the aim ray reaches
const DIG_POWER := 255 ## enough for the foundation's hardness, so every material in the city's set breaks
const MIN_BRUSH := 0.6 ## m
const MAX_BRUSH := 5.0 ## m
const REPEAT := 0.07 ## seconds between held clicks
const TIME_STEP := 30.0 ## seconds stepped by [ and ] while creative mode is on
const PHASE_NAMES := ["DAY", "DUSK", "NIGHT", "DAWN"]
const BUCKET := preload("res://game/items/bucket.tscn")

var on := false
var brush := 1.6
var material := Mat.CONCRETE
var item := &"" ## empty while RMB builds the material; otherwise what RMB spawns
var player: Player
var camera: Camera3D
var world: VoxelWorld
var bridge: VoxelBridge
var bonds: BondServer
var clock: RunClock

var _cooldown := 0.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _was_active := false

@onready var ui: CreativeUI = $UI


func _ready() -> void:
	for i in 8:
		if _wire():
			break
		await get_tree().process_frame
	if not _wire(): # no city to fly in: leave the game alone
		push_warning("CreativeMode: needs a VoxelWorld, a VoxelBridge and a camera to aim with; it stays off.")
		queue_free()
		return
	ui.build(world.material_set.materials, material)
	ui.build_items(items())
	ui.material_chosen.connect(set_material)
	ui.item_chosen.connect(set_item)
	ui.set_on(false)
	set_physics_process(false)
	_refresh()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F1:
		set_on(not on)
		get_viewport().set_input_as_handled()
	elif on and e is InputEventKey and e.pressed and e.keycode == KEY_BRACKETLEFT:
		if step_time(-TIME_STEP):
			get_viewport().set_input_as_handled()
	elif on and e is InputEventKey and e.pressed and e.keycode == KEY_BRACKETRIGHT:
		if step_time(TIME_STEP):
			get_viewport().set_input_as_handled()
	elif on and e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_brush(brush + 0.2)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_brush(brush - 0.2)


func _physics_process(dt: float) -> void:
	if not on or player == null:
		return
	player.active = false # the game sets it back once the city is ready; flight must not fight it
	player.velocity = Vector3.ZERO
	var dir := Vector2.ZERO
	if player.is_local:
		dir = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var speed := BOOST if Input.is_action_pressed(&"sprint") else FLY
	var v: Vector3 = Basis(Vector3.UP, player.global_rotation.y) * Vector3(dir.x, 0.0, dir.y) * speed
	v.y += (float(Input.is_action_pressed(&"jump")) - float(Input.is_action_pressed(&"dive"))) * speed
	player.global_position += v * dt

	if Input.mouse_mode != _mouse_mode: # the click that captures the mouse must not dig
		_mouse_mode = Input.mouse_mode
		_cooldown = 0.15
	_cooldown -= dt
	if _cooldown > 0.0 or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		dig()
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		place()


func set_on(on_now: bool) -> void:
	on = on_now
	ui.set_on(on_now)
	set_physics_process(on_now)
	if player:
		if on_now:
			_was_active = player.active
			player.active = false
		else:
			player.velocity = Vector3.ZERO
			player.active = _was_active
	_refresh()


func set_brush(r: float) -> void:
	brush = clampf(r, MIN_BRUSH, MAX_BRUSH)
	_refresh()


func set_material(id: int) -> void:
	if world and id >= 0 and id < world.material_set.materials.size():
		material = id
		item = &""
		_refresh()


func set_item(name: StringName) -> void:
	if items().has(name):
		item = name
		_refresh()


## Steps the run clock backward or forward silently by `delta_seconds` when present. Returns whether a clock was stepped.
func step_time(delta_seconds: float) -> bool:
	if clock == null:
		return false
	clock.step_time(delta_seconds, true)
	_refresh()
	return true


## What RMB can spawn: a bucket and every device of the table.
static func items() -> Array[StringName]:
	var out: Array[StringName] = [&"bucket"]
	out.append_array(DeviceTable.NAMES)
	return out


func dig() -> bool:
	return dig_ray(camera.global_position, -camera.global_basis.z)


## Digs a ball of voxels where `dir` from `from` first meets terrain or a part. Returns whether it hit anything.
func dig_ray(from: Vector3, dir: Vector3) -> bool:
	var hit := aim(from, dir)
	if hit.is_empty():
		return false
	_cooldown = REPEAT
	var at: Vector3 = hit.position - hit.normal * brush * 0.3 # pulled back, so it cuts a hole not a dent
	var f: VoxelFragment = hit.fragment
	if f:
		f.dig_sphere(at, brush, DIG_POWER)
	else:
		world.dig_sphere(at, brush, DIG_POWER)
	return true


func place() -> bool:
	return place_ray(camera.global_position, -camera.global_basis.z)


## Builds a ball of the chosen material, or spawns the chosen item, on the terrain `dir` from `from` meets. A part is
## not a foundation.
func place_ray(from: Vector3, dir: Vector3) -> bool:
	var hit := aim(from, dir)
	if hit.is_empty() or hit.fragment != null:
		return false
	_cooldown = REPEAT
	if item != &"":
		spawn(hit.position + hit.normal * 0.5, hit.normal)
	else:
		world.build_sphere(hit.position + hit.normal * brush * 0.5, brush, material)
	return true


## A new bucket or device standing on `at`, in the group that keeps it from falling through terrain that is not
## loaded. Its half height lifts it clear of the ground it stands on.
func spawn(at: Vector3, up: Vector3) -> RigidBody3D:
	var n: RigidBody3D = BUCKET.instantiate() if item == &"bucket" else DeviceTable.scene(item).instantiate()
	n.add_to_group(&"kept")
	(bridge.parts_parent if bridge.parts_parent else world.get_parent()).add_child(n)
	n.global_position = at + up * n.get_meta(&"half_height", 0.35)
	return n


## The nearer of the terrain surface and a part, as `{position, normal, fragment}`. Rays pass through water, so
## the bed is what gets aimed at. Empty when nothing is in reach.
func aim(from: Vector3, dir: Vector3) -> Dictionary:
	var terrain := world.raycast(from, dir, REACH)
	# Parts sit on the solid layer with the terrain's chunks: only a hit the bridge can name is a part.
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * REACH, 1)
	if player:
		q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and bonds and bridge:
		var p: RigidBody3D = bonds.part_from_hit(hit.collider, hit.shape)
		var f: VoxelFragment = null
		if p:
			f = bridge.fragment_of(p) as VoxelFragment
		if f and (terrain.is_empty() or from.distance_to(hit.position) < from.distance_to(terrain.position)):
			return {position = hit.position, normal = hit.normal, fragment = f}
	if terrain.is_empty():
		return {}
	return {position = terrain.position, normal = terrain.normal, fragment = null}


func _refresh() -> void:
	var pick := "?"
	if item != &"":
		pick = String(item).replace("_", " ").capitalize()
	elif world and world.material_set and material < world.material_set.materials.size():
		pick = str(world.material_set.materials[material].name)
	var time_label := ""
	if clock:
		var pname: String = PHASE_NAMES[clampi(clock.phase, 0, PHASE_NAMES.size() - 1)]
		time_label = "%s %d%%" % [pname, roundi(clock.phase_progress() * 100.0)]
	ui.set_readout(pick, brush, time_label)


## Everything this mode plays with, looked up by type and group so nothing has to be wired to it.
func _wire() -> bool:
	if player == null:
		player = get_tree().get_first_node_in_group(&"player") as Player
		if player:
			camera = player.camera
	if world == null or bridge == null or clock == null:
		for n in get_tree().root.find_children("*", "", true, false):
			if world == null and n is VoxelWorld:
				world = n
			elif bridge == null and n is VoxelBridge:
				bridge = n
			elif clock == null and n is RunClock:
				clock = n
	if bonds == null and bridge:
		bonds = bridge.bonds if bridge.bonds else get_tree().get_first_node_in_group(&"bond_server") as BondServer
	if camera == null:
		for n in get_tree().root.find_children("*", "Camera3D", true, false):
			camera = n
			break
	return world != null and bridge != null and camera != null
