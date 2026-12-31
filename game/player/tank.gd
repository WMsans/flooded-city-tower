class_name Tank
extends RefCounted
## The Siphon-Sprayer's one tank: a run-length LIFO stack of material layers, each with its own blended chemistry state,
## under one shared capacity. The newest layer (index -1) is the active nozzle tip and sprays first.

const BASE_CAPACITY := 100
const UNIT_VOLUME := 0.52 ## m3 of one unit
const FIELDS: Array[StringName] = [&"temperature", &"wetness", &"oil", &"fire_strength", &"frost", &"charge"]

var capacity := BASE_CAPACITY ## the sprayer sets it from the tank_capacity stat
var layers: Array[Dictionary] = [] ## [{material: int, amount: int, state: Dictionary}], 0 oldest -> -1 active tip
var held := {} ## {material: {"amount": int, "state": Dictionary}} legacy summary mirrored from `layers`
var carry := {} ## {material: float} the fraction of a unit left over from the last dig


func total() -> int:
	var n := 0
	for m: int in held:
		n += int(held[m].amount)
	return n


func empty() -> bool:
	return held.is_empty()


func room() -> int:
	return maxi(capacity - total(), 0)


func amount_of(m: int) -> int:
	return int(held[m].amount) if held.has(m) else 0


func state_of(m: int) -> Dictionary:
	return held[m].state if held.has(m) else {}


## The material with the most units, -1 when empty.
func dominant() -> int:
	var best := -1
	var most := 0
	for m: int in held:
		if int(held[m].amount) > most:
			most = int(held[m].amount)
			best = m
	return best


func clear() -> void:
	layers.clear()
	held.clear()
	carry.clear()


func top_layer() -> Dictionary:
	return {} if layers.is_empty() else layers[-1]


func stack_layers() -> Array[Dictionary]:
	return layers


## Adds up to `n` units (capped at `capacity`) of `m` carrying state `s` onto the top of the stack. When room is short,
## the oldest bottom layers lose units first; if the top layer is already `m`, its state blends weighted by amounts.
## Returns units taken.
func fill(m: int, s: Dictionary, n: int) -> int:
	var taken := mini(n, capacity)
	if m < 0 or taken <= 0:
		return 0
	var overflow := total() + taken - capacity
	while overflow > 0 and not layers.is_empty():
		var bottom: Dictionary = layers[0]
		var bottom_amt := int(bottom.amount)
		if bottom_amt <= overflow:
			overflow -= bottom_amt
			layers.pop_front()
		else:
			bottom.amount = bottom_amt - overflow
			overflow = 0
	if not layers.is_empty() and int(layers[-1].material) == m:
		var top: Dictionary = layers[-1]
		var old := int(top.amount)
		var w_old := float(old) / float(old + taken)
		var state: Dictionary = top.state
		for f in FIELDS:
			var d := _default_field(f)
			state[f] = float(state.get(f, d)) * w_old + float(s.get(f, d)) * (1.0 - w_old)
		top.amount = old + taken
	else:
		var state := {}
		for f in FIELDS:
			state[f] = float(s.get(f, _default_field(f)))
		layers.append({"material": m, "amount": taken, "state": state})
	_sync_held()
	return taken


## Stores `volume` m3 of `m` as whole units (a fraction of one is carried to the next dig). When room is short,
## oldest bottom layers are trimmed.
func store(m: int, s: Dictionary, volume: float) -> Dictionary:
	var whole := float(carry.get(m, 0.0)) + volume / UNIT_VOLUME
	var units := floori(whole)
	carry[m] = whole - units
	var before := total()
	var gained := fill(m, s, units)
	return {"gained": gained, "displaced": maxi(before + gained - total(), 0)}


## Removes up to `n` units of `m`, topmost layer downward. Returns units taken.
func take(m: int, n: int) -> int:
	if n <= 0:
		return 0
	var remaining := n
	var taken := 0
	var i := layers.size() - 1
	while i >= 0 and remaining > 0:
		var layer: Dictionary = layers[i]
		if int(layer.material) == m:
			var amt := int(layer.amount)
			var use := mini(amt, remaining)
			taken += use
			remaining -= use
			if use >= amt:
				layers.remove_at(i)
			else:
				layer.amount = amt - use
		i -= 1
	if taken > 0:
		_sync_held()
	return taken


## Pays `n` units: from `first` (topmost downward) first, then from the current top layer downward.
func take_any(n: int, first: int, _rng: RandomNumberGenerator) -> int:
	var paid := take(first, n)
	while paid < n and not layers.is_empty():
		var top: Dictionary = layers[-1]
		var amt := int(top.amount)
		var need := n - paid
		if amt <= need:
			paid += amt
			layers.pop_back()
		else:
			top.amount = amt - need
			paid += need
	if paid > 0:
		_sync_held()
	return paid


## Pops one unit from the active nozzle tip: {"material", "state"}, {} when empty.
func draw(_rng: RandomNumberGenerator) -> Dictionary:
	if layers.is_empty():
		return {}
	var top: Dictionary = layers[-1]
	var out := {"material": int(top.material), "state": (top.state as Dictionary).duplicate()}
	var left := int(top.amount) - 1
	if left <= 0:
		layers.pop_back()
	else:
		top.amount = left
	_sync_held()
	return out


## Rebuilds `held` from `layers` (summing amounts and blending states of repeated materials) and drops stale carries.
func _sync_held() -> void:
	held.clear()
	for layer: Dictionary in layers:
		var m := int(layer.material)
		var amt := int(layer.amount)
		if amt <= 0:
			continue
		if not held.has(m):
			held[m] = {"amount": amt, "state": (layer.state as Dictionary).duplicate()}
			continue
		var old := int(held[m].amount)
		var w_old := float(old) / float(old + amt)
		var state: Dictionary = held[m].state
		var layer_state: Dictionary = layer.state
		for f in FIELDS:
			var d := _default_field(f)
			state[f] = float(state.get(f, d)) * w_old + float(layer_state.get(f, d)) * (1.0 - w_old)
		held[m].amount = old + amt
	for m: int in carry.keys():
		if not held.has(m):
			carry.erase(m)


static func _default_field(f: StringName) -> float:
	return 20.0 if f == &"temperature" else 0.0
