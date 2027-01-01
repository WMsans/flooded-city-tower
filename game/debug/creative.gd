class_name CreativeMode
extends Node
## Debug only: F1 flies the player through the city with no collision, LMB digs a ball of voxels, RMB builds one.
## With the mouse free (Esc) its palette is the sprayer's sandbox: any material in any state into the tank, and
## tonight's weather. What it grants stays when flying stops.
## It digs terrain and torn-off parts alike, and finds everything it needs at runtime, so no other node or script
## knows of it: take the node out of the scene and the game plays exactly as before.
##
## It flies by writing the player's global position while the player is held still (`active = false`), which keeps
## the VoxelViewer on the player, so chunks keep streaming. Mouse look is the player's own.
## While on, every relic pickup (spawned or still waiting for its ground to load) raises a tall vertical beacon
## beam in its tier colour, drawn through terrain, so its whole layout can be found from the air.

const FLY := 12.0 ## m/s
const BOOST := 40.0 ## m/s with Shift
const REACH := 60.0 ## m the aim ray reaches
const DIG_POWER := 255 ## enough for the foundation's hardness, so every material in the city's set breaks
const MIN_BRUSH := 0.6 ## m
const MAX_BRUSH := 5.0 ## m
const REPEAT := 0.07 ## seconds between held clicks
const TIME_STEP := 30.0 ## seconds stepped by [ and ] while creative mode is on
const PHASE_NAMES := ["DAY", "DUSK", "NIGHT", "DAWN"]
const BEACON_HEIGHT := 420.0 ## m tall beam raised over each pickup while creative mode is on
const BEACON_RADIUS := 0.5 ## m
const BEACON_ALPHA := 0.55
const STATES := {"Burning": {&"temperature": 600.0, &"fire_strength": 1.0}, "Red hot": {&"temperature": 900.0},
	"Wet": {&"wetness": 1.0}, "Oiled": {&"oil": 1.0}, "Frozen": {&"temperature": -40.0, &"frost": 1.0},
	"Charged": {&"charge": 1.0}} ## what the tank can be filled with; several at once, a later one's temperature winning

var on := false
var brush := 1.6
var material := Mat.CONCRETE
var states: Array[String] = [] ## the STATES a filled tank carries
var player: Player
var camera: Camera3D
var world: VoxelWorld
var bodies: Bodies
var pickups: Pickups
var clock: RunClock
var weather: Weather ## found when first asked for: the run makes it after this is ready
var hud: Node ## found when first asked for: the HUD joins its group when ready

var _cooldown := 0.0
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var _was_active := false
var _beacons := {} ## key -> MeshInstance3D: one beam per pending plan entry and per spawned pickup
var _beacon_root: Node3D

@onready var ui: CreativeUI = $UI


func _ready() -> void:
	for i in 8:
		if _wire():
			break
		await get_tree().process_frame
	if not _wire(): # no city to fly in: leave the game alone
		push_warning("CreativeMode: needs a VoxelWorld, Bodies and a camera to aim with; it stays off.")
		queue_free()
		return
	_beacon_root = Node3D.new()
	_beacon_root.name = "Beacons"
	add_child(_beacon_root)
	ui.build(world.material_set.materials, material)
	ui.add_row("Tank", ["Fill tank"], false, func(_name: String, _on: bool) -> void: grant())
	var relics := Relics.ids().map(func(id: StringName) -> String: return Relics.make(id).title())
	ui.add_row("Relics", relics + ["+10 Deep Tank"], false, func(name: String, _on: bool) -> void:
		if name == "+10 Deep Tank":
			grant_relic(&"deep_tank", 10)
		else:
			grant_relic(Relics.ids()[relics.find(name)]))
	ui.add_row("State", STATES.keys(), true, set_state)
	ui.add_row("Tonight", Weather.FRONTS.map(func(f: StringName) -> String: return String(f).capitalize()), true,
		func(front: String, on_now: bool) -> void: set_front(StringName(front.to_lower()), on_now))
	ui.material_chosen.connect(set_material)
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
	_update_beacons()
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
	if hud == null:
		hud = get_tree().get_first_node_in_group(&"hud")
	if hud != null:
		hud.call(&"set_relic_removal", on_now)
	set_physics_process(on_now)
	if on_now:
		_update_beacons()
	else:
		_clear_beacons()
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
		_refresh()


func set_state(name: String, carried: bool) -> void:
	states.erase(name)
	if carried and STATES.has(name):
		states.append(name)


## Empties the tank and fills it with the chosen material in the chosen states. Whether there was a tank to fill.
func grant() -> bool:
	if player == null:
		return false
	var state := {}
	for n in states:
		state.merge(STATES[n], true)
	var tank := player.sprayer.tank
	tank.clear()
	tank.fill(material, state, tank.capacity)
	player.sprayer.changed.emit()
	return true


## `stacks` of the relic `id` for the player; nothing for an id that is no relic or with no player.
func grant_relic(id: StringName, stacks := 1) -> void:
	if player == null or not Relics.ids().has(id):
		return
	for i in stacks:
		player.sprayer.relics.add(id)


## Puts `front` in tonight's weather or takes it out; it lasts until the night changes. Whether there is weather.
func set_front(front: StringName, blowing: bool) -> bool:
	if weather == null:
		for n in get_tree().root.find_children("*", "Node", true, false):
			if n is Weather:
				weather = n
	if weather == null:
		return false
	var fronts := weather.tonight.duplicate()
	fronts.erase(front)
	if blowing:
		fronts.append(front)
	weather.tonight = fronts
	return true


## Steps the run clock backward or forward silently by `delta_seconds` when present, syncing the flood with it.
## Returns whether a clock was stepped.
func step_time(delta_seconds: float) -> bool:
	if clock == null:
		return false
	clock.step_time(delta_seconds, true)
	_refresh()
	return true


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


## Builds a ball of the chosen material on the terrain `dir` from `from` meets. A part is not a foundation.
func place_ray(from: Vector3, dir: Vector3) -> bool:
	var hit := aim(from, dir)
	if hit.is_empty() or hit.fragment != null:
		return false
	_cooldown = REPEAT
	world.build_sphere(hit.position + hit.normal * brush * 0.5, brush, material)
	return true


## The nearer of the terrain surface and a part, as `{position, normal, fragment}`. Rays pass through water, so
## the bed is what gets aimed at. Empty when nothing is in reach.
func aim(from: Vector3, dir: Vector3) -> Dictionary:
	var terrain := world.raycast(from, dir, REACH)
	# Parts sit on the solid layer with the terrain's chunks: only a hit Bodies can name is a part.
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * REACH, 1)
	if player:
		q.exclude = [player.get_rid()]
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and bodies:
		var f := bodies.fragment_of(hit.collider)
		if f and (terrain.is_empty() or from.distance_to(hit.position) < from.distance_to(terrain.position)):
			return {position = hit.position, normal = hit.normal, fragment = f}
	if terrain.is_empty():
		return {}
	return {position = terrain.position, normal = terrain.normal, fragment = null}


## Shows a beam over every pickup location: pending plan entries at their spot, spawned pickups following the
## node. Drops beams whose pickup was taken or spawned away from the plan.
func _update_beacons() -> void:
	if _beacon_root == null:
		return
	var seen := {}
	if pickups != null:
		var pending := {}
		for i: int in pickups._waiting: # indices of plan entries whose ground is not loaded yet
			pending[i] = true
		for i in pickups.plan.size():
			if pending.has(i):
				var e: Dictionary = pickups.plan[i]
				_show_beacon("plan:%d" % i, e.at, _relic_color(e.value), seen)
	for n in get_tree().get_nodes_in_group(&"pickup"):
		var p := n as Pickup
		if p == null or p.is_queued_for_deletion():
			continue
		_show_beacon(p.get_instance_id(), p.global_position, _relic_color(p.value), seen)
	for key in _beacons.keys():
		if not seen.has(key):
			var old: MeshInstance3D = _beacons[key]
			_beacons.erase(key)
			old.queue_free()


func _show_beacon(key: Variant, at: Vector3, color: Color, seen: Dictionary) -> void:
	seen[key] = true
	var beam: MeshInstance3D = _beacons.get(key)
	if beam == null:
		beam = _make_beacon(color)
		_beacons[key] = beam
		_beacon_root.add_child(beam)
		beam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	beam.global_position = at + Vector3.UP * BEACON_HEIGHT * 0.5


func _make_beacon(color: Color) -> MeshInstance3D:
	var beam := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = BEACON_RADIUS
	cylinder.bottom_radius = BEACON_RADIUS
	cylinder.height = BEACON_HEIGHT
	cylinder.radial_segments = 8
	cylinder.rings = 1
	beam.mesh = cylinder
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.albedo_color = Color(color.r, color.g, color.b, BEACON_ALPHA)
	look.emission_enabled = true
	look.emission = color
	look.emission_energy_multiplier = 1.5
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.no_depth_test = true # readable through terrain, like the pickup label
	look.disable_fog = true
	beam.material_override = look
	return beam


func _clear_beacons() -> void:
	for beam: MeshInstance3D in _beacons.values():
		beam.queue_free()
	_beacons.clear()


static func _relic_color(value: Variant) -> Color:
	var relic := Relics.make(value)
	return Relics.TIER_COLOR.get(relic.tier(), Color.WHITE) if relic != null else Color.WHITE


func _refresh() -> void:
	var pick := "?"
	if world and world.material_set and material < world.material_set.materials.size():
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
	if world == null or bodies == null or clock == null:
		for n in get_tree().root.find_children("*", "", true, false):
			if world == null and n is VoxelWorld:
				world = n
			elif bodies == null and n is Bodies:
				bodies = n
			elif clock == null and n is RunClock:
				clock = n
			elif pickups == null and n is Pickups:
				pickups = n
	if camera == null:
		for n in get_tree().root.find_children("*", "Camera3D", true, false):
			camera = n
			break
	return world != null and bodies != null and camera != null
