class_name Tank
extends RefCounted
## The Siphon-Sprayer's one tank: a mix of materials, each with its own blended chemistry state, under one shared
## capacity. Nothing is organised: a shot is drawn from the mix in proportion to what is held.

const BASE_CAPACITY := 300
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


## Adds up to `n` units (capped at `capacity`) of `m` carrying state `s`. When room is short, other materials lose
## units in proportion to their amounts first, then `m` itself if needed, blending `m`'s state by amounts.
## Returns units taken.
func fill(m: int, s: Dictionary, n: int) -> int:
	var taken := mini(n, capacity)
	if m < 0 or taken <= 0:
		return 0
	var short := maxi(total() + taken - capacity, 0)
	if short > 0:
		_displace(m, short)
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


## Stores `volume` m3 of `m` as whole units (a fraction of one is carried to the next dig). When room is short,
## existing units are displaced.
func store(m: int, s: Dictionary, volume: float) -> Dictionary:
	var whole := float(carry.get(m, 0.0)) + volume / UNIT_VOLUME
	var units := floori(whole)
	carry[m] = whole - units
	var before := total()
	var gained := fill(m, s, units)
	return {"gained": gained, "displaced": maxi(before + gained - total(), 0)}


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


func _displace(keep: int, amount: int) -> void:
	var other_total := 0
	var max_amt := 0
	var others: Array[int] = []
	for k: int in held:
		if k != keep:
			var amt := int(held[k].amount)
			others.append(k)
			other_total += amt
			max_amt = maxi(max_amt, amt)
	var drop_other := mini(amount, other_total)
	if drop_other > 0:
		if drop_other >= other_total:
			for k: int in others:
				held.erase(k)
				carry.erase(k)
		else:
			_displace_proportional(others, other_total, max_amt, drop_other)
	var drop_self := amount - drop_other
	if drop_self > 0 and held.has(keep):
		var left_self := int(held[keep].amount) - drop_self
		if left_self <= 0:
			held.erase(keep)
			carry.erase(keep)
		else:
			held[keep].amount = left_self


func _displace_proportional(others: Array[int], other_total: int, max_amt: int, drop_other: int) -> void:
	var entries: Array[Dictionary] = []
	var sum_drops := 0
	var exact_int := drop_other <= 2_000_000_000 and max_amt <= 2_000_000_000
	for k: int in others:
		var amt := int(held[k].amount)
		var drop := 0
		var rem := 0.0
		if exact_int:
			var prod := drop_other * amt
			drop = prod / other_total
			rem = float(prod % other_total)
		else:
			var exact := float(drop_other) * (float(amt) / float(other_total))
			drop = mini(floori(exact), amt)
			rem = exact - float(drop)
		sum_drops += drop
		entries.append({"mat": k, "amt": amt, "drop": drop, "rem": rem})
	var left := drop_other - sum_drops
	if left > 0:
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.rem) > float(b.rem))
		while left > 0:
			for e: Dictionary in entries:
				if left == 0:
					break
				if int(e.drop) < int(e.amt):
					e.drop = int(e.drop) + 1
					left -= 1
	elif left < 0:
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.rem) < float(b.rem))
		while left < 0:
			for e: Dictionary in entries:
				if left == 0:
					break
				if int(e.drop) > 0:
					e.drop = int(e.drop) - 1
					left += 1
	for e: Dictionary in entries:
		var left_amt := int(e.amt) - int(e.drop)
		if left_amt <= 0:
			held.erase(e.mat)
			carry.erase(e.mat)
		else:
			held[e.mat].amount = left_amt


func _pick(rng: RandomNumberGenerator) -> int:
	var at := mini(int(rng.randf() * float(total())), total() - 1)
	for m: int in held:
		at -= int(held[m].amount)
		if at < 0:
			return m
	return dominant()


static func _default_field(f: StringName) -> float:
	return 20.0 if f == &"temperature" else 0.0
