class_name Inventory
extends Node
## Unified player inventory: 2 active hand slots, 4 backpack item slots, and a 120-piece terrain pouch.

signal changed

const HAND_SIZE := 2
const PACK_SIZE := 4
const POUCH_CAPACITY := 120
const SMALL := 1.25 ## m3: the largest torn voxel piece that fits
const REACH := 3.5

var player: Player
var hand_slots: Array = [] ## size HAND_SIZE: Node3D, {"fragment": VoxelFragment}, or null
var pack_slots: Array = [] ## size PACK_SIZE: Node3D, {"fragment": VoxelFragment}, or null
var active_hand := 0
var pouch: Dictionary = {} ## material_id: int -> count: int
var selected_material := -1


func _init() -> void:
	hand_slots.resize(HAND_SIZE)
	pack_slots.resize(PACK_SIZE)


func _ready() -> void:
	player = get_parent() as Player


## Whether `n` may be pocketed: a device, the bucket, or a small loose fragment, not welded or Core.
static func pocketable(city: CityWorld, n: Node) -> bool:
	if not n is RigidBody3D or n is TowerCore or n.is_in_group(&"mutant") or n.is_in_group(&"loot"):
		return false
	if not city.bonds.get_bonds(n).is_empty():
		return false
	var f := city.bridge.fragment_of(n)
	if f:
		return f.get_volume() <= SMALL
	return DeviceTable.device(n) != null or n is Bucket


func pouch_total() -> int:
	var total := 0
	for mat: Variant in pouch:
		total += int(pouch[mat])
	return total


func add_piece(material_id: int, amount := 1) -> int:
	if amount <= 0:
		return 0
	var space := POUCH_CAPACITY - pouch_total()
	var added := mini(amount, maxi(space, 0))
	if added <= 0:
		return 0
	pouch[material_id] = int(pouch.get(material_id, 0)) + added
	if selected_material < 0 or int(pouch.get(selected_material, 0)) <= 0:
		selected_material = material_id
	changed.emit()
	return added


func consume_piece(material_id := -1) -> int:
	var mat := selected_material if material_id < 0 else material_id
	if mat < 0 or int(pouch.get(mat, 0)) <= 0:
		return -1
	var left := int(pouch[mat]) - 1
	if left <= 0:
		pouch.erase(mat)
		if selected_material == mat:
			var mats := _pouch_materials()
			selected_material = mats[0] if not mats.is_empty() else -1
	else:
		pouch[mat] = left
	changed.emit()
	return mat


func cycle_material(delta: int) -> int:
	var mats := _pouch_materials()
	if mats.is_empty():
		selected_material = -1
		return -1
	var idx := mats.find(selected_material)
	if idx < 0:
		selected_material = mats[0]
	else:
		selected_material = mats[posmod(idx + delta, mats.size())]
	changed.emit()
	return selected_material


func select_material(material_id: int) -> void:
	if material_id < 0 or int(pouch.get(material_id, 0)) <= 0:
		return
	if selected_material != material_id:
		selected_material = material_id
		changed.emit()


func stow_item(item: Node3D, section := &"hand", idx := -1) -> bool:
	if item == null or player == null or player.city == null:
		return false
	var city := player.city
	if not pocketable(city, item):
		return false
	var target := _section_slots(section)
	if target.is_empty():
		return false
	if idx >= 0:
		if idx >= target.size() or target[idx] != null:
			return false
	else:
		idx = target.find(null)
		if idx < 0:
			return false
	if player.hand and player.hand.is_holding() and player.hand.get_held() == item:
		player.hand.release()
	var f := city.bridge.fragment_of(item)
	if f:
		city.world.untrack_fragment(f)
		target[idx] = {"fragment": f}
		item.queue_free()
	else:
		if item.get_parent():
			item.get_parent().remove_child(item)
		target[idx] = item
	changed.emit()
	return true


func take_slot(section: StringName, idx: int, at: Variant = null) -> Node3D:
	var target := _section_slots(section)
	if idx < 0 or idx >= target.size():
		return null
	var pos: Vector3 = at if at != null else _in_front()
	var out := _spawn_from_slot(target, idx, pos)
	if out != null:
		changed.emit()
	return out


func move_item(from_section: StringName, from_idx: int, to_section: StringName, to_idx: int) -> bool:
	var from_arr := _section_slots(from_section)
	var to_arr := _section_slots(to_section)
	if from_arr.is_empty() or to_arr.is_empty():
		return false
	if from_idx < 0 or from_idx >= from_arr.size() or to_idx < 0 or to_idx >= to_arr.size():
		return false
	if from_section == to_section and from_idx == to_idx:
		return false
	if from_arr[from_idx] == null:
		return false
	var tmp: Variant = to_arr[to_idx]
	to_arr[to_idx] = from_arr[from_idx]
	from_arr[from_idx] = tmp
	changed.emit()
	return true


func select_hand(idx: int) -> void:
	if idx >= 0 and idx < hand_slots.size() and idx != active_hand:
		active_hand = idx
		changed.emit()


func drop_all(at: Vector3) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for i in hand_slots.size():
		if hand_slots[i] != null:
			var item := _spawn_from_slot(hand_slots, i, at + Vector3(0, 0.6 * out.size(), 0))
			if item != null:
				out.append(item)
	for i in pack_slots.size():
		if pack_slots[i] != null:
			var item := _spawn_from_slot(pack_slots, i, at + Vector3(0, 0.6 * out.size(), 0))
			if item != null:
				out.append(item)
	var had_pouch := not pouch.is_empty()
	if had_pouch:
		_burst_pouch(at)
		pouch.clear()
		selected_material = -1
	if not out.is_empty() or had_pouch:
		changed.emit()
	return out


## E: what is under the crosshair — open a crate, or switch the device on the part.
func interact() -> void:
	var n := _aimed()
	if n and n.has_method(&"open"):
		n.open()
	elif n:
		TkDevice.toggle_part(n)


func _section_slots(section: StringName) -> Array:
	if section == &"hand":
		return hand_slots
	if section == &"pack":
		return pack_slots
	return []


func _pouch_materials() -> Array[int]:
	var mats: Array[int] = []
	for mat: Variant in pouch:
		if int(pouch[mat]) > 0:
			mats.append(int(mat))
	mats.sort()
	return mats


func _spawn_from_slot(arr: Array, idx: int, pos: Vector3) -> Node3D:
	var s: Variant = arr[idx]
	arr[idx] = null
	if s == null:
		return null
	var out: Node3D
	if s is Dictionary:
		out = player.city.bridge.make_part(s.fragment, Transform3D(Basis(), pos))
	else:
		out = s
		player.city.parts.add_child(out)
		out.global_position = pos
		if out is RigidBody3D:
			out.linear_velocity = Vector3.ZERO
			out.angular_velocity = Vector3.ZERO
	return out


func _burst_pouch(at: Vector3) -> void:
	if player == null or player.city == null or player.city.debris == null:
		return
	var remaining := {}
	var mats := _pouch_materials()
	for mat in mats:
		remaining[mat] = int(pouch[mat])
	var dropped := 0
	var cursor := 0
	while dropped < 24 and not mats.is_empty():
		var mat := mats[cursor % mats.size()]
		var angle := TAU * float(dropped) / 24.0
		var offset := Vector3(cos(angle) * 0.6, 0.4 + 0.05 * float(dropped % 4), sin(angle) * 0.6)
		var vel := Vector3(cos(angle) * 2.5, 2.5, sin(angle) * 2.5)
		player.city.debris.spawn_piece(at + offset, mat, vel)
		dropped += 1
		remaining[mat] = int(remaining[mat]) - 1
		if int(remaining[mat]) <= 0:
			mats.erase(mat)
		else:
			cursor += 1


func _in_front() -> Vector3:
	var cam := player.camera
	return cam.global_position - cam.global_basis.z * 1.5


## What is under the crosshair within reach, as a body.
func _aimed() -> Node:
	var cam := player.camera
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * REACH, 1 | 2 | 4)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return null
	return player.city.bonds.part_from_hit(hit.collider, hit.shape) if hit.collider is RigidBody3D else hit.collider
