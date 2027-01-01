class_name Magnet
extends Node
## Charged steel is a magnet: charged Steel or Rusted Steel fragments and charged static steel terrain cells near
## players pull loose steel pieces, steel-ballasted rafts (>= 15% steel mass), and relic pickups within REACH, and let
## go when their charge drops.

const PULL := 0.5
const REACH := 9.0
const STRENGTH := 300.0 ## m/s^2 at a metre, at full charge; falls with the square of the distance
const MOST := 40.0 ## m/s^2
const EVERY := 0.1
const RAFT_STEEL_MASS := 0.15 ## minimum steel + rusted steel mass fraction to pull a raft
const SCAN_RADIUS := 16.0 ## metres around each player scanned for charged static steel

var city: CityWorld
var _clock := 0.0
var _pulls: Array = [] ## [RigidBody3D or Vector3, RigidBody3D or Pickup, strength 0..1], refreshed every EVERY
var _static_cells: Dictionary = {} ## Vector3i -> charge, cached charged static steel cells near players
var _scan_phase := 0 ## cycles 0..7 over 2 m parity sub-grids to cover every 1 m cell across 8 ticks


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock <= 0.0:
		_clock = EVERY
		_find()
	for e: Array in _pulls:
		var target: Variant = e[1]
		if not is_instance_valid(target) or (target as Node).is_queued_for_deletion():
			continue
		var src_pos: Vector3
		if e[0] is Vector3:
			src_pos = e[0]
		elif is_instance_valid(e[0]):
			src_pos = (e[0] as RigidBody3D).global_position
		else:
			continue
		var node := target as Node3D
		var to := src_pos - node.global_position
		if to.length_squared() < 1e-6:
			continue
		var d := maxf(to.length(), 1.0)
		var accel := to.normalized() * minf(STRENGTH * float(e[2]) / (d * d), MOST)
		if node is RigidBody3D:
			var b := node as RigidBody3D
			if b.freeze:
				continue
			b.sleeping = false
			b.apply_central_force(accel * b.mass)
		elif node is Pickup:
			(node as Pickup).pull += accel


static func is_steel(f: VoxelFragment) -> bool:
	var m := f.get_materials()
	var total := 0.0
	for k in m:
		total += m[k]
	return total > 0.0 and (m.get(Mat.STEEL, 0.0) + m.get(Mat.RUSTED_STEEL, 0.0)) / total > 0.5


func _is_target_fragment(f: VoxelFragment) -> bool:
	if is_steel(f):
		return true
	var mats := f.get_materials()
	if not mats.has(Mat.STEEL) and not mats.has(Mat.RUSTED_STEEL):
		return false
	var defs := city.world.material_set.materials if city.world and city.world.material_set else []
	var total := 0.0
	var steel := 0.0
	for id: int in mats:
		var vol := float(mats[id])
		var density := defs[id].density if id >= 0 and id < defs.size() and defs[id] != null else 600.0
		var mass := vol * density
		total += mass
		if id == Mat.STEEL or id == Mat.RUSTED_STEEL:
			steel += mass
	return total > 0.0 and steel / total >= RAFT_STEEL_MASS


func _is_static_steel(pos: Vector3) -> bool:
	var hit := city.world.raycast(pos, Vector3.UP, 0.01)
	if hit.is_empty():
		return false
	var mat := int(hit.get("material", -1))
	return mat == Mat.STEEL or mat == Mat.RUSTED_STEEL


func _find() -> void:
	_pulls.clear()
	var sources: Array[RigidBody3D] = []
	var targets: Array[Node3D] = []
	for p: RigidBody3D in city.bodies.all():
		var f := city.bodies.fragment_of(p)
		if f == null:
			continue
		if is_steel(f) and f.get_charge() >= PULL:
			sources.append(p)
		if not p.freeze and _is_target_fragment(f):
			targets.append(p)
	for node in get_tree().get_nodes_in_group(&"pickup"):
		var pk := node as Pickup
		if pk != null and is_instance_valid(pk) and not pk.is_queued_for_deletion():
			targets.append(pk)
	for node in get_tree().get_nodes_in_group(&"magnetic_toy"):
		var toy := node as ToyProp
		if toy != null and is_instance_valid(toy) and not toy.is_queued_for_deletion() and not toy.proxy_mode and not toy.depleted and not toy.freeze:
			targets.append(toy)
	var fragment_pulled := {} ## Pickup targets already pulled by a loose charged fragment
	for m in sources:
		var q := city.bodies.fragment_of(m).get_charge()
		for t in targets:
			if t == m or t.global_position.distance_to(m.global_position) > REACH:
				continue
			_pulls.append([m, t, q])
			if t is Pickup:
				fragment_pulled[t] = true
	_sample_static_sources(targets)
	if _static_cells.is_empty():
		return
	var reach_sq := REACH * REACH
	for t in targets:
		var best_score := 0.0
		var best_pos := Vector3.ZERO
		var best_q := 0.0
		var best_built_score := 0.0
		var best_built_pos := Vector3.ZERO
		var best_built_q := 0.0
		var t_pos := t.global_position
		for cell: Vector3i in _static_cells:
			var pos := Vector3(cell)
			var dist_sq := pos.distance_squared_to(t_pos)
			if dist_sq > reach_sq:
				continue
			var q := float(_static_cells[cell])
			var score := q / maxf(dist_sq, 1.0)
			if city.built != null and city.built.has(pos):
				if score > best_built_score:
					best_built_score = score
					best_built_pos = pos
					best_built_q = q
			elif score > best_score:
				best_score = score
				best_pos = pos
				best_q = q
		if best_built_score > 0.0:
			_pulls.append([best_built_pos, t, best_built_q])
		elif best_score > 0.0 and not (t is Pickup and fragment_pulled.has(t)):
			_pulls.append([best_pos, t, best_q])


func _any_within(players: Array[Player], pos: Vector3, r_sq: float) -> bool:
	for p: Player in players:
		if p.global_position.distance_squared_to(pos) <= r_sq:
			return true
	return false


func _sample_static_sources(targets: Array[Node3D]) -> void:
	var players: Array[Player] = []
	for node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p != null and p.active and p.state != Player.DEAD and (p.city == null or p.city == city):
			players.append(p)
	if players.is_empty():
		_static_cells.clear()
		return
	var scan_sq := SCAN_RADIUS * SCAN_RADIUS
	for cell: Vector3i in _static_cells.keys():
		var pos := Vector3(cell)
		if not _any_within(players, pos, scan_sq):
			_static_cells.erase(cell)
			continue
		if city.world.get_density(pos) < 0.5 or not _is_static_steel(pos):
			_static_cells.erase(cell)
			continue
		var q := float(city.world.get_chemistry(pos).get("charge", 0.0))
		if q < PULL:
			_static_cells.erase(cell)
		else:
			_static_cells[cell] = q
	var outer_sq := (SCAN_RADIUS + REACH) * (SCAN_RADIUS + REACH)
	var near_targets: Array[Node3D] = []
	for t in targets:
		if _any_within(players, t.global_position, outer_sq):
			near_targets.append(t)
	if near_targets.is_empty():
		return
	_scan_phase = (_scan_phase + 1) % 8
	var ox := _scan_phase & 1
	var oy := (_scan_phase >> 1) & 1
	var oz := (_scan_phase >> 2) & 1
	var reach_sq := REACH * REACH
	var seen: Dictionary = {}
	for t in near_targets:
		var tp := t.global_position
		var x0 := floori(tp.x - REACH)
		if (x0 - ox) & 1 != 0:
			x0 += 1
		var y0 := floori(tp.y - REACH)
		if (y0 - oy) & 1 != 0:
			y0 += 1
		var z0 := floori(tp.z - REACH)
		if (z0 - oz) & 1 != 0:
			z0 += 1
		var x1 := ceili(tp.x + REACH)
		var y1 := ceili(tp.y + REACH)
		var z1 := ceili(tp.z + REACH)
		for x in range(x0, x1 + 1, 2):
			for y in range(y0, y1 + 1, 2):
				for z in range(z0, z1 + 1, 2):
					var cell := Vector3i(x, y, z)
					if seen.has(cell):
						continue
					var pos := Vector3(x, y, z)
					if pos.distance_squared_to(tp) > reach_sq:
						continue
					seen[cell] = true
					if not _any_within(players, pos, scan_sq):
						continue
					if city.world.get_density(pos) < 0.5:
						continue
					var q := float(city.world.get_chemistry(pos).get("charge", 0.0))
					if q >= PULL and _is_static_steel(pos):
						_static_cells[cell] = q
