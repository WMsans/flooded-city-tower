class_name Chamber
extends RefCounted
## One tank chamber of the Siphon-Sprayer: holds a stack of one material and its blended chemistry state.

const CAPACITY := 60
const DECAY_HALF_LIFE := 90.0
const FIELDS: Array[StringName] = [&"temperature", &"wetness", &"oil", &"fire_strength", &"frost", &"charge"]

var material := -1
var state := {}
var amount := 0


## Whether this chamber can accept units of `m`: empty or holding `m` with space left.
func accepts(m: int) -> bool:
	return m >= 0 and (empty() or material == m) and amount < CAPACITY


## Adds up to `n` units of `m` with state `s`, blending fields weighted by amounts. Returns units taken.
func fill(m: int, s: Dictionary, n: int) -> int:
	if n <= 0 or not accepts(m):
		return 0
	var taken := mini(n, CAPACITY - amount)
	if taken <= 0:
		return 0
	var old_amt := amount
	if empty():
		material = m
		amount = taken
		for f: StringName in FIELDS:
			state[f] = float(s.get(f, _default_field(f)))
		return taken
	var new_amt := old_amt + taken
	var w_old := float(old_amt) / float(new_amt)
	var w_new := float(taken) / float(new_amt)
	for f: StringName in FIELDS:
		var def_val := _default_field(f)
		var old_v := float(state.get(f, def_val))
		var new_v := float(s.get(f, def_val))
		state[f] = old_v * w_old + new_v * w_new
	amount = new_amt
	return taken


## Removes up to `n` units, resetting the chamber when empty. Returns units taken.
func take(n: int) -> int:
	if n <= 0 or empty():
		return 0
	var taken := mini(n, amount)
	amount -= taken
	if amount <= 0:
		amount = 0
		material = -1
		state = {}
	return taken


## Whether the chamber holds nothing.
func empty() -> bool:
	return amount <= 0 or material < 0


## Relaxes carried state fields toward `ambient` with half-life DECAY_HALF_LIFE.
func decay(dt: float, ambient: Dictionary) -> void:
	if dt <= 0.0 or (empty() and state.is_empty()):
		return
	var k := pow(0.5, dt / DECAY_HALF_LIFE)
	for f: StringName in FIELDS:
		var target := float(ambient.get(f, _default_field(f)))
		var cur := float(state.get(f, target))
		state[f] = target + (cur - target) * k


static func _default_field(f: StringName) -> float:
	return 20.0 if f == &"temperature" else 0.0
