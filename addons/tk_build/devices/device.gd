class_name TkDevice
extends Node
## A part's behaviour. Put this node under a RigidBody3D part. Joins that part to its build through the
## BondServer found in the "bond_server" group.
##
## `active` gates tk_tick; switching it off calls tk_stop once, so a motor can let go. A device that reacts to
## contacts overrides uses_contacts() and tk_contact(); the part opts into the server's contact pump for it.

signal active_changed(on: bool) ## for a game's art: light up, spin, animate
signal burned_out ## durability ran out: the device is off for good

@export var active := true:
	set(v):
		if v == active or (v and is_burned_out()):
			return
		active = v
		active_changed.emit(v)
@export var durability := 0.0 ## seconds it runs, or uses for a device that acts in shots (a cannon); 0 = never wears out
@export var consume_on_burnout := false ## free the part when durability runs out
@export var hit_toggle := 0.0 ## N*s: something striking this part at least this hard switches the device; 0 = off
@export var hit_only_on := false ## a blow only ever switches it on (a thrown time bomb must not be knocked off by landing)

const HIT_GAP := 12 ## physics frames without touching before the same body counts as a new hit

var wear := 0.0 ## how much of `durability` is spent; set it back to 0 to repair
var part: RigidBody3D
var bonds: BondServer
var island: RigidBody3D ## the body that simulates the part (the part itself, or its welded island)
var _running := false
var _touched := {} # body id -> the frame it last touched the part, so leaning on a device is not hitting it
var _unliftable := false
var _revision := -1
var _shape := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	part = get_parent() as RigidBody3D
	if part == null:
		push_error("TkDevice must be a child of a RigidBody3D: %s" % get_path())
		set_physics_process(false)
		return
	bonds = get_tree().get_first_node_in_group(&"bond_server")
	add_to_group(&"tk_device")


func _physics_process(dt: float) -> void:
	if bonds == null:
		bonds = get_tree().get_first_node_in_group(&"bond_server") # the server may enter the tree after this device
		if bonds == null:
			return
	if (uses_contacts() or hit_toggle > 0.0) and not bonds.part_contact.is_connected(_on_part_contact):
		bonds.part_contact.connect(_on_part_contact)
		bonds.watch_contacts(part, true)
	island = bonds.body_of(part)
	if island == null:
		return
	if active:
		_running = true
		tk_tick(dt)
		if wears_now():
			spend(dt)
	elif _running:
		_running = false
		tk_stop()


## Override: whether running wears the device this tick. A device that acts in shots returns false and calls spend(1).
func wears_now() -> bool:
	return true


## Wear the device by `amount`. At `durability` it burns out: off, and it stays off.
func spend(amount: float) -> void:
	if durability <= 0.0 or is_burned_out():
		return
	wear += amount
	if is_burned_out():
		active = false
		burned_out.emit()
		if consume_on_burnout:
			part.queue_free()


func is_burned_out() -> bool:
	return durability > 0.0 and wear >= durability


## Switch every device on `p`, as a weapon's blow does. Returns the devices switched.
static func toggle_part(p: Node) -> int:
	var n := 0
	for c in p.get_children():
		if c is TkDevice:
			c.active = not c.active
			n += 1
	return n


## False while a tk_unliftable part is anywhere in the build: a device may not push, lift, hold or turn it.
func can_push() -> bool:
	if _revision != bonds.get_revision():
		_revision = bonds.get_revision()
		_unliftable = bonds.build_has_meta(part, &"tk_unliftable")
	return not _unliftable


## Override to hear part_contact for this device's part.
func uses_contacts() -> bool:
	return false


func tk_tick(_dt: float) -> void:
	pass


## Called once when `active` turns false.
func tk_stop() -> void:
	pass


## Override with uses_contacts() true. `other` is the body that touched this part.
func tk_contact(_other: Node, _point: Vector3, _normal: Vector3, _impulse: Vector3) -> void:
	pass


func _on_part_contact(p: RigidBody3D, other: Node, point: Vector3, normal: Vector3, impulse: Vector3) -> void:
	if hit_toggle > 0.0 and p == part and (other is RigidBody3D or other is CharacterBody3D) \
			and not (other.has_meta(&"tk_held") or (island and island.has_meta(&"tk_held")) or other.is_in_group(&"tk_rider")): # landing, the hand's own carrying, or a rider walking into it, is no blow
		var now := Engine.get_physics_frames()
		var fresh: bool = now - int(_touched.get(other.get_instance_id(), -HIT_GAP)) >= HIT_GAP
		if _touched.size() > 64:
			_touched.clear() # bodies long gone
		_touched[other.get_instance_id()] = now
		if fresh and impulse.length() >= hit_toggle:
			active = not active or hit_only_on
			return # the blow that switched it is not also what it reacts to
	if active and uses_contacts() and (p == part or wants_contact(p)):
		tk_contact(other, point, normal, impulse)


## Override to hear contacts of other parts too (e.g. the whole island a part is welded into).
func wants_contact(_p: RigidBody3D) -> bool:
	return false


## Rigid bodies within `radius`, one entry per body, skipping the body this part simulates.
## Each entry is {body = RigidBody3D, part = RigidBody3D}: the part whose shape was hit.
func bodies_within(center: Vector3, radius: float) -> Array:
	_shape.radius = radius
	_query.shape = _shape
	_query.transform = Transform3D(Basis(), center)
	_query.collide_with_bodies = true
	_query.collide_with_areas = false
	var out := []
	var seen := {}
	for hit in rigid_hits(part.get_world_3d().direct_space_state, _query):
		var b := hit.collider as RigidBody3D
		if b == island or seen.has(b):
			continue
		seen[b] = true
		out.append({body = b, part = bonds.part_from_hit(b, hit.shape)})
	return out


## The rigid bodies a shape query touches. A query returns 64 hits at most, and dense terrain alone can fill them,
## so what answers without being a rigid body is excluded and the query asked again.
static func rigid_hits(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, characters := false) -> Array:
	var out := []
	var skip: Array[RID] = query.exclude.duplicate()
	for attempt in 8:
		query.exclude = skip
		var hits := space.intersect_shape(query, 64)
		var again := false
		for hit in hits:
			if hit.collider is RigidBody3D or (characters and hit.collider is CharacterBody3D):
				out.append(hit)
			elif not skip.has(hit.rid):
				skip.append(hit.rid)
				again = true
		if hits.size() < 64 or not again:
			break
	return out


## Push the build with an acceleration of this device's own mass, at the part's anchor. TotK's devices push
## this way (ExecuteRocketMotion and the fan's impulse multiply by the device body's mass), so a heavier device
## pushes harder and every device brings its own weight with its force.
func push_own_mass(accel: Vector3) -> void:
	if not can_push():
		return
	island.sleeping = false
	bonds.apply_at_part(island, part, accel * part.mass)


## True while a SteeringStick on this build is flying it (its rider is on, or a game set `piloted`).
func is_piloted() -> bool:
	var s: Dictionary = island.get_meta(&"tk_stick", {})
	return s.get("frame", -10) >= Engine.get_physics_frames() - 1 and s.get("piloted", false)
