class_name RelicSet
extends RefCounted
## The relics one player holds, in pickup order.

signal changed

var sprayer: SiphonSprayer
var items: Array[Relic] = []


## Adds `r`, or a stack to the relic of its id already held. Returns the relic held.
func add_relic(r: Relic) -> Relic:
	var held := items.filter(func(x: Relic) -> bool: return x.id() == r.id())
	if held.is_empty():
		r.sprayer = sprayer
		items.append(r)
		held.append(r)
	else:
		(held[0] as Relic).stacks += 1
	(held[0] as Relic).on_gain()
	changed.emit()
	return held[0]


## Adds the relic of that id (null when there is none).
func add(id: StringName) -> Relic:
	var r := Relics.make(id)
	return add_relic(r) if r != null else null


func stacks_of(id: StringName) -> int:
	for r in items:
		if r.id() == id:
			return r.stacks
	return 0


## Drops the relic of that id, all stacks. Returns whether one was held.
func remove(id: StringName) -> bool:
	for i in items.size():
		if items[i].id() == id:
			items.remove_at(i)
			changed.emit()
			return true
	return false


## Fall-damage multiplier: the product of every relic's `on_land`.
func land_scale(material: int, speed: float, built: bool) -> float:
	var v := 1.0
	for r in items:
		v *= r.on_land(material, speed, built)
	return v


## `base` as every relic changes it, in pickup order.
func modify(stat: StringName, base: float) -> float:
	var v := base
	for r in items:
		v = r.modify(stat, v)
	return v


## Calls the hook method `hook` on every relic.
func emit(hook: StringName, args: Array) -> void:
	for r in items.duplicate():
		r.callv(hook, args)


func reset() -> void:
	items.clear()
	changed.emit()
