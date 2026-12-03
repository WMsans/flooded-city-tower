class_name Backpack
extends Node
## What a player carries: two slots, five with the backpack. Devices, the bucket and the smallest torn pieces (1.25 m3 at
## most) fit; a pocketed thing leaves the world as it is, wear and all, and comes back where it is taken out. Also
## the player's pick-up and opening: the backpack itself, and crates.

signal changed

const SMALL := 1.25 ## m3: the largest piece that fits — the smallest piece the voxels keep is 8 cells, 1 m3
const REACH := 3.0

var player: Player
var slots: Array = [null, null] ## a Node3D, {"fragment": VoxelFragment}, or null
var active := 0 ## the slot use_tool and drop act on
var has_pack := false


func _ready() -> void:
	player = get_parent() as Player


## Whether `n` may be pocketed: a device, the bucket or a small piece, not welded to anything, not the Core.
static func pocketable(city: CityWorld, n: Node) -> bool:
	if not n is RigidBody3D or n is TowerCore or n.is_in_group(&"mutant") or n.is_in_group(&"loot"):
		return false
	if not city.bonds.get_bonds(n).is_empty():
		return false
	var f := city.bridge.fragment_of(n)
	if f:
		return f.get_volume() <= SMALL
	return DeviceTable.device(n) != null or n is Bucket


func count() -> int:
	return slots.filter(func(s: Variant) -> bool: return s != null).size()


func active_is(kind: StringName) -> bool:
	var s: Variant = slots[active] if active < slots.size() else null
	return s is Bucket if kind == &"bucket" else false


## Pockets `item` into the first free slot. False when it does not fit or the slots are full.
func add(item: Node3D) -> bool:
	var city := player.city
	if not pocketable(city, item):
		return false
	var i := slots.find(null)
	if i < 0:
		return false
	if player.hand and player.hand.is_holding() and player.hand.get_held() == item:
		player.hand.release()
	var f := city.bridge.fragment_of(item)
	if f:
		city.world.untrack_fragment(f)
		slots[i] = {"fragment": f}
		item.queue_free() # the piece is its voxels; it gets a new body when taken out
	else:
		item.get_parent().remove_child(item)
		slots[i] = item
	changed.emit()
	return true


## Takes slot `i` out, in front of the player. The thing, or null for an empty slot.
func take(i: int) -> Node3D:
	return _place(i, _in_front())


func drop_all(at: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for i in slots.size():
		if slots[i] != null:
			out.append(_place(i, at + Vector3(0, 0.6 * out.size(), 0)))
	return out


## Wears the backpack (five slots) or loses it (two): what no longer fits is dropped.
func set_pack(on: bool) -> Array[Node3D]:
	has_pack = on
	var out: Array[Node3D] = []
	if on:
		slots.resize(5)
	else:
		var keep := slots.filter(func(s: Variant) -> bool: return s != null)
		slots = keep.slice(0, 2)
		for s in keep.slice(2):
			slots.append(s)
			out.append(_place(slots.size() - 1, _in_front() + Vector3(0, 0.6 * out.size(), 0)))
		slots.resize(2)
	active = mini(active, slots.size() - 1)
	changed.emit()
	return out


func _place(i: int, at: Vector3) -> Node3D:
	var s: Variant = slots[i]
	slots[i] = null
	if s == null:
		return null
	var out: Node3D
	if s is Dictionary:
		out = player.city.bridge.make_part(s.fragment, Transform3D(Basis(), at))
	else:
		out = s
		player.city.parts.add_child(out)
		out.global_position = at
		if out is RigidBody3D:
			out.linear_velocity = Vector3.ZERO
	changed.emit()
	return out


func _in_front() -> Vector3:
	var cam := player.camera
	return cam.global_position - cam.global_basis.z * 1.5


## What is under the crosshair within reach, as a body.
func _aimed() -> Node:
	var cam := player.camera
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * REACH)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return null
	return player.city.bonds.part_from_hit(hit.collider, hit.shape) if hit.collider is RigidBody3D else hit.collider


## X: what is under the crosshair — open a crate, pick up the backpack, or switch the device on the part.
func interact() -> void:
	var n := _aimed()
	if n and n.has_method(&"open"):
		n.open()
	elif n and n.is_in_group(&"backpack_item"):
		n.queue_free()
		set_pack(true)
	elif n:
		TkDevice.toggle_part(n)


func _unhandled_input(e: InputEvent) -> void:
	if not player.is_local or not player.active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e.is_action_pressed(&"pocket"):
		var held: Node3D = player.hand.get_held() if player.hand.is_holding() else null
		add(held if held else _aimed())
	elif e.is_action_pressed(&"drop"):
		take(active)
	elif e.is_action_pressed(&"slot_next"):
		active = (active + 1) % slots.size()
		changed.emit()
	elif e.is_action_pressed(&"slot_prev"):
		active = (active + slots.size() - 1) % slots.size()
		changed.emit()
	elif e.is_action_pressed(&"interact"):
		interact()
	elif e.is_action_pressed(&"use_tool") and active_is(&"bucket"):
		var b: Bucket = slots[active]
		var cam := player.camera
		var ahead := cam.global_position - cam.global_basis.z * REACH
		if not b.full:
			b.fill(player.city, ahead + Vector3.DOWN)
		else:
			var hit := player.city.world.raycast(cam.global_position, -cam.global_basis.z, REACH * 2.0)
			b.splash(player.city, hit.get("position", ahead))
		changed.emit()
