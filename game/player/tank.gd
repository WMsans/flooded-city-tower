class_name Tank
extends RefCounted
## The Siphon-Sprayer's one tank: a mix of materials, each with its own blended chemistry state, under one shared
## capacity. Nothing is organised: a shot is drawn from the mix in proportion to what is held.

const BASE_CAPACITY := 300
const DECAY_HALF_LIFE := 90.0
const UNIT_VOLUME := 0.52 ## m3 of one unit
const FIELDS: Array[StringName] = [&"temperature", &"wetness", &"oil", &"fire_strength", &"frost", &"charge"]

var capacity := BASE_CAPACITY ## the sprayer sets it from the tank_capacity stat
var held := {} ## {material: {"amount": int, "state": Dictionary}}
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


## Adds up to `n` units of `m` carrying state `s`, as many as there is room for, blending the state of a material
## already held weighted by amounts. Returns units taken.
func fill(m: int, s: Dictionary, n: int) -> int:
	var taken := mini(n, room())
	if m < 0 or taken <= 0:
		return 0
	if not held.has(m):
		var state := {}
		for f in FIELDS:
			state[f] = float(s.get(f, _default_field(f)))
		held[m] = {"amount": taken, "state": state}
		return taken
	var old: int = held[m].amount
	var w_old := float(old) / float(old + taken)
	var state: Dictionary = held[m].state
	for f in FIELDS:
		var d := _default_field(f)
		state[f] = float(state.get(f, d)) * w_old + float(s.get(f, d)) * (1.0 - w_old)
	held[m].amount = old + taken
	return taken


## Stores `volume` m3 of `m` as whole units (a fraction of one is carried to the next dig). What does not fit is lost.
func store(m: int, s: Dictionary, volume: float) -> Dictionary:
	var whole := float(carry.get(m, 0.0)) + volume / UNIT_VOLUME
	var units := floori(whole)
	carry[m] = whole - units
	var gained := fill(m, s, units)
	return {"gained": gained, "lost": units - gained}


## Removes up to `n` units of `m`. Returns units taken.
func take(m: int, n: int) -> int:
	if not held.has(m) or n <= 0:
		return 0
	var taken := mini(n, int(held[m].amount))
	held[m].amount -= taken
	if held[m].amount <= 0:
		held.erase(m)
		carry.erase(m)
	return taken


## Pays `n` units: from `first` first, then from other materials picked by weight. Fewer when the tank runs out.
func take_any(n: int, first: int, rng: RandomNumberGenerator) -> int:
	var paid := take(first, n)
	while paid < n and not empty():
		paid += take(_pick(rng), n - paid)
	return paid


## One unit drawn at random in proportion to what is held: {"material", "state"}, {} when empty.
func draw(rng: RandomNumberGenerator) -> Dictionary:
	if empty():
		return {}
	var m := _pick(rng)
	var out := {"material": m, "state": (held[m].state as Dictionary).duplicate()}
	take(m, 1)
	return out


## Relaxes each material's state toward `ambient`, half-life DECAY_HALF_LIFE.
func decay(dt: float, ambient: Dictionary) -> void:
	if dt <= 0.0 or empty():
		return
	var k := pow(0.5, dt / DECAY_HALF_LIFE)
	for m: int in held:
		var state: Dictionary = held[m].state
		for f in FIELDS:
			var target := float(ambient.get(f, _default_field(f)))
			state[f] = target + (float(state.get(f, target)) - target) * k


func _pick(rng: RandomNumberGenerator) -> int:
	var at := mini(int(rng.randf() * float(total())), total() - 1)
	for m: int in held:
		at -= int(held[m].amount)
		if at < 0:
			return m
	return dominant()


static func _default_field(f: StringName) -> float:
	return 20.0 if f == &"temperature" else 0.0
