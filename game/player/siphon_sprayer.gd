class_name SiphonSprayer
extends Node
## The Siphon-Sprayer: draws voxels, debris and flood water with live chemistry state into tank chambers,
## and sprays them back out through the equipped nozzle.

signal changed

const MAX_CHAMBERS := 3
const REACH: Array[float] = [4.0, 5.0, 6.0, 7.0, 8.0]
const SIPHON_RATE: Array[float] = [6.0, 8.0, 10.0, 12.0, 14.0]
const UNIT_RADIUS := 0.5
const SELF_GUARD := 1.3
const UNIT_VOLUME := 0.52
const SPRAY_COOLDOWN := 0.08
const SPEED := 26.0
const GRAVITY := 14.0
const MAX_LIFE := 2.5
const SPREAD := 0.02
const PUSH := 4.0
const STAMP_RADIUS := 0.6
const STAMP_LIFETIME := 0.5
const STAMP_RATE := 10.0
const VENT_DROP := 8

var player: Player
var chambers: Array[Chamber] = []
var active := 0
var pressure := 1
var nozzles: Array[StringName] = [&"stream"]
var nozzle := &"stream"

var _siphon_cd := 0.0
var _spray_cd := 0.0
var _projectiles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _shard_idx := 0


## Damage dealt to a body by a projectile of `hardness`.
static func damage(hardness: int) -> float:
	if hardness <= 1:
		return 0.0
	return [5.0, 15.0, 30.0][hardness - 2] if hardness < 5 else 60.0


func _init() -> void:
	chambers = [Chamber.new()]


func _ready() -> void:
	player = get_parent() as Player
	_rng.randomize()


func _exit_tree() -> void:
	for proj in _projectiles:
		var node: MeshInstance3D = proj.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_projectiles.clear()


## Advances hold-to-siphon and hold-to-spray timers for one frame.
func step(dt: float, siphon_held: bool, spray_held: bool) -> void:
	if not siphon_held:
		_siphon_cd = maxf(_siphon_cd - dt, 0.0)
	else:
		_siphon_cd -= dt
		if _siphon_cd <= 0.0:
			if siphon_once() > 0:
				var rate := SIPHON_RATE[clampi(pressure - 1, 0, SIPHON_RATE.size() - 1)]
				_siphon_cd = maxf(_siphon_cd + 1.0 / rate, 0.0)
			else:
				_siphon_cd = 0.0

	_spray_cd = maxf(_spray_cd - dt, 0.0)
	if spray_held and _spray_cd <= 0.0:
		if spray_once():
			_spray_cd = SPRAY_COOLDOWN


## Pulls one siphon pulse along camera aim into the active or first empty chamber. Returns units gained.
func siphon_once() -> int:
	if not _ready_to_act():
		return 0
	var city := player.city
	var from := player.camera.global_position
	var dir := -player.camera.global_basis.z
	var reach := REACH[clampi(pressure - 1, 0, REACH.size() - 1)]
	var space := player.get_world_3d().direct_space_state
	var phys := _cast_live(space, from, from + dir * reach, 1 | TerrainDebris.DEBRIS_LAYER, [player.get_rid()], true)
	var terrain: Dictionary = city.world.raycast(from, dir, reach)
	var d_phys := from.distance_to(phys.position) if not phys.is_empty() else INF
	var d_terr := from.distance_to(terrain.position) if not terrain.is_empty() else INF
	var d_water := INF
	if from.y > city.flood.level and dir.y < -0.0001:
		var t := (city.flood.level - from.y) / dir.y
		if t >= 0.0 and t <= reach:
			d_water = t

	if d_phys <= d_terr and d_phys < d_water and not phys.is_empty():
		var col: Object = phys.collider
		if col is RigidBody3D and (col as Node).get_meta(&"terrain_piece", false):
			return _siphon_debris(col as RigidBody3D, phys.position)
		var frag := city.bodies.fragment_of(col)
		if frag != null:
			return _siphon_fragment(frag, phys.position, phys.normal)
		return 0

	if d_terr <= d_water and not terrain.is_empty():
		return _siphon_terrain(terrain)

	if d_water <= reach or (from.y <= city.flood.level and d_phys == INF and d_terr == INF):
		return _siphon_flood()

	return 0


## Fires one shot from the active chamber along camera aim. Returns whether a shot was fired.
func spray_once() -> bool:
	if not _ready_to_act():
		return false
	var ch := active_chamber()
	if ch == null or ch.empty():
		return false
	var mat := ch.material
	var st := ch.state.duplicate()
	if ch.take(1) <= 0:
		return false
	changed.emit()

	var cam := player.camera
	var origin := cam.global_position
	var aim_basis := cam.global_basis
	var dir := -aim_basis.z
	if SPREAD > 0.0:
		dir = (dir + aim_basis.x * _rng.randf_range(-SPREAD, SPREAD) + aim_basis.y * _rng.randf_range(-SPREAD, SPREAD)).normalized()
	var mesh := MeshInstance3D.new()
	mesh.top_level = true
	mesh.mesh = player.city.debris.shard_mesh(_shard_idx)
	_shard_idx += 1
	mesh.material_override = player.city.debris.shard_material(mat)
	add_child(mesh)
	mesh.global_position = origin
	_projectiles.append({
		"node": mesh,
		"pos": origin,
		"vel": dir * SPEED,
		"mat": mat,
		"state": st,
		"life": 0.0,
	})
	return true


## Dumps up to VENT_DROP units as debris shards at the player's feet and empties the active chamber.
func vent() -> void:
	var ch := active_chamber()
	if ch == null or ch.empty():
		return
	var mat := ch.material
	var drop := mini(ch.amount, VENT_DROP)
	ch.take(ch.amount)
	changed.emit()
	if player == null or player.city == null or not player.is_inside_tree():
		return
	if mat == Mat.WATER:
		player.city.world.add_element_sphere(player.global_position, 0.8, {"wetness": 1.0}, STAMP_LIFETIME, STAMP_RATE)
		return
	if player.city.debris == null:
		return
	var feet := player.global_position + Vector3.UP * 0.4
	for i in drop:
		var a := TAU * float(i) / float(maxi(drop, 1))
		var out := Vector3(cos(a), 0.0, sin(a))
		player.city.debris.spawn_piece(feet + out * 0.45, mat, out * 1.6 + Vector3.UP * 1.0)


## Selects chamber index `i` as the active chamber.
func select(i: int) -> void:
	if i < 0 or i >= chambers.size() or i == active:
		return
	active = i
	changed.emit()


## Cycles to the next unlocked nozzle.
func cycle_nozzle() -> void:
	if nozzles.size() <= 1:
		return
	var idx := nozzles.find(nozzle)
	nozzle = nozzles[(idx + 1) % nozzles.size()]
	changed.emit()


## Adds an empty tank chamber up to MAX_CHAMBERS. Returns whether one was added.
func add_chamber() -> bool:
	if chambers.size() >= MAX_CHAMBERS:
		return false
	chambers.append(Chamber.new())
	changed.emit()
	return true


## Raises Intake Pressure to `tier` if higher than the current tier.
func raise_pressure(tier: int) -> void:
	var next := clampi(maxi(pressure, tier), 1, REACH.size())
	if next != pressure:
		pressure = next
		changed.emit()


## Unlocks nozzle `n` if not already held.
func add_nozzle(n: StringName) -> void:
	if not nozzles.has(n):
		nozzles.append(n)
		changed.emit()


## Returns the currently active Chamber, or null if out of range.
func active_chamber() -> Chamber:
	return chambers[active] if active >= 0 and active < chambers.size() else null


func _physics_process(dt: float) -> void:
	if player != null and player.city != null and player.active and player.state != Player.DOWN:
		var ambient := {"temperature": player.city.world.get_ambient_temperature()}
		for ch in chambers:
			ch.decay(dt, ambient)
	if _projectiles.is_empty():
		return
	if player == null or player.city == null or not player.is_inside_tree():
		_exit_tree()
		return
	var city := player.city
	var space := player.get_world_3d().direct_space_state
	var base_exclude: Array[RID] = [player.get_rid()]
	var i := _projectiles.size() - 1
	while i >= 0:
		var proj: Dictionary = _projectiles[i]
		var life := float(proj.life) + dt
		var pos: Vector3 = proj.pos
		if life >= MAX_LIFE or city.flood.depth_at(pos) > 0.0:
			_remove_projectile(i)
			i -= 1
			continue
		var vel: Vector3 = proj.vel + Vector3.DOWN * GRAVITY * dt
		var next_pos := pos + vel * dt
		var hit := _cast_live(space, pos, next_pos, 1 | 2 | 4, base_exclude, false)
		if not hit.is_empty():
			if city.flood.depth_at(hit.position) <= 0.0:
				_on_impact(hit, vel, int(proj.mat), proj.state as Dictionary)
			_remove_projectile(i)
			i -= 1
			continue
		if city.flood.depth_at(next_pos) > 0.0:
			_remove_projectile(i)
			i -= 1
			continue
		proj.life = life
		proj.pos = next_pos
		proj.vel = vel
		var node: MeshInstance3D = proj.node
		if is_instance_valid(node):
			node.global_position = next_pos
			node.rotate_x(dt * 8.0)
			node.rotate_y(dt * 6.0)
		i -= 1


func _ready_to_act() -> bool:
	return player != null and player.city != null and player.camera != null and player.is_inside_tree()


func _target_chamber(mat: int) -> Chamber:
	var cur := active_chamber()
	if cur != null and cur.accepts(mat):
		return cur
	for ch in chambers:
		if ch.empty() and ch.accepts(mat):
			return ch
	return null


func _material_def(mat: int) -> VoxelMaterialDef:
	var defs := player.city.world.material_set.materials if player.city.world.material_set else []
	return defs[mat] if mat >= 0 and mat < defs.size() else null


func _siphon_debris(piece: RigidBody3D, point: Vector3) -> int:
	var mat := int(piece.get_meta(&"material_id", -1))
	var target := _target_chamber(mat)
	if target == null:
		return 0
	var st := player.city.world.get_chemistry(point)
	var gained := target.fill(mat, st, int(piece.get_meta(&"piece_value", 1)))
	if gained > 0:
		piece.queue_free()
		changed.emit()
	return gained


func _siphon_fragment(frag: VoxelFragment, point: Vector3, normal: Vector3) -> int:
	var inside := point - normal * 0.25
	var mat := frag.get_material(inside)
	if mat < 0:
		mat = frag.get_material(point)
	var target := _target_chamber(mat)
	if target == null:
		return 0
	var st := frag.get_chemistry(inside)
	var res := frag.dig_sphere(point, UNIT_RADIUS, 255)
	return _store_dig(target, mat, st, res)


func _siphon_terrain(terrain: Dictionary) -> int:
	var mat := int(terrain.get("material", -1))
	var def := _material_def(mat)
	if def == null or def.hardness > pressure:
		return 0
	var target := _target_chamber(mat)
	if target == null:
		return 0
	var point: Vector3 = terrain.position
	var inside := point - (terrain.normal as Vector3) * 0.25
	var st := player.city.world.get_chemistry(inside)
	var res := player.city.world.dig_sphere(point, UNIT_RADIUS, pressure)
	return _store_dig(target, mat, st, res)


func _siphon_flood() -> int:
	var target := _target_chamber(Mat.WATER)
	if target == null:
		return 0
	var st := {"temperature": player.city.world.get_ambient_temperature()}
	var gained := target.fill(Mat.WATER, st, 1)
	if gained > 0:
		changed.emit()
	return gained


func _store_dig(target: Chamber, mat: int, st: Dictionary, res: Dictionary) -> int:
	var vol := float(res.get("volume", 0.0))
	if not res.get("changed", false) or vol <= 0.0:
		return 0
	var units := maxi(1, int(ceil(vol / UNIT_VOLUME)))
	var gained := target.fill(mat, st, units)
	if gained > 0:
		changed.emit()
	return gained


func _on_impact(hit: Dictionary, vel: Vector3, mat: int, st: Dictionary) -> void:
	var col: Object = hit.collider
	if col == null:
		return
	var def := _material_def(mat)
	var dmg := damage(def.hardness if def != null else 0)
	if col is Player:
		var p := col as Player
		p.hurt(dmg)
		p.velocity += vel.normalized() * PUSH
		_apply_chem(p.chem, mat, st)
		return
	if col.has_method(&"hurt"):
		col.hurt(dmg, &"spray")
		if col.has_method(&"knock"):
			col.knock()
		if col is RigidBody3D:
			(col as RigidBody3D).linear_velocity += vel.normalized() * PUSH
		_apply_chem(col.get(&"chem") as ChemBody, mat, st)
		return

	var body_center := player.global_position + Vector3.UP * 0.9
	if (hit.position as Vector3).distance_to(body_center) <= SELF_GUARD:
		_refund(mat, st)
		return

	var city := player.city
	if col is RigidBody3D:
		var body := col as RigidBody3D
		var frag := city.bodies.fragment_of(body)
		if frag != null:
			if mat == Mat.WATER:
				_stamp_state(hit.position, mat, st)
				_push_rigid(body, vel)
			else:
				var res := frag.build_sphere(hit.position + hit.normal * 0.25, UNIT_RADIUS, mat)
				if res.get("changed", false):
					_stamp_state(hit.position, mat, st)
				else:
					_refund(mat, st)
		elif mat == Mat.WATER:
			_push_rigid(body, vel)
		return

	if col == city.world:
		if mat != Mat.WATER:
			city.world.build_sphere(hit.position + hit.normal * 0.25, UNIT_RADIUS, mat)
		_stamp_state(hit.position, mat, st)


func _refund(mat: int, st: Dictionary) -> void:
	var target := _target_chamber(mat)
	if target != null and target.fill(mat, st, 1) > 0:
		changed.emit()


func _stamp_state(at: Vector3, mat: int, st: Dictionary) -> void:
	var values := _element_values(mat, st)
	if not values.is_empty():
		player.city.world.add_element_sphere(at, STAMP_RADIUS, values, STAMP_LIFETIME, STAMP_RATE)


func _element_values(mat: int, st: Dictionary) -> Dictionary:
	var ambient_temp := player.city.world.get_ambient_temperature()
	var values := {}
	var temp := float(st.get(&"temperature", ambient_temp))
	if absf(temp - ambient_temp) > 0.5:
		values["temperature"] = temp
	for f: StringName in [&"wetness", &"oil", &"fire_strength", &"frost", &"charge"]:
		var v := float(st.get(f, 0.0))
		if v > 0.01:
			values[String(f)] = v
	if mat == Mat.WATER:
		values["wetness"] = 1.0
	return values


func _apply_chem(chem: ChemBody, mat: int, st: Dictionary) -> void:
	if chem == null:
		return
	var fire := float(st.get(&"fire_strength", 0.0))
	if fire > 0.3:
		chem.add(&"burning", fire)
	var wet := 1.0 if mat == Mat.WATER else float(st.get(&"wetness", 0.0))
	if wet > 0.3:
		chem.add(&"wet", wet)
	var charge := float(st.get(&"charge", 0.0))
	if charge > 0.3:
		chem.add(&"charged", charge)
	var frost := float(st.get(&"frost", 0.0))
	if frost > 0.3:
		chem.add(&"frozen", frost)
	var oil := float(st.get(&"oil", 0.0))
	if oil > 0.3:
		chem.add(&"oiled", oil)


func _push_rigid(body: RigidBody3D, vel: Vector3) -> void:
	if body.freeze:
		return
	body.sleeping = false
	body.apply_central_impulse(vel.normalized() * PUSH * minf(body.mass, 80.0))


func _cast_live(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int,
		base_exclude: Array[RID], skip_world: bool) -> Dictionary:
	var exclude := base_exclude.duplicate()
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = exclude
	for attempt in 8:
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		var col: Object = hit.collider
		var skip := (skip_world and col == player.city.world) \
			or (col is Node and (col as Node).is_queued_for_deletion()) \
			or (col is Climber and (col as Climber).mode == Climber.DEAD) \
			or (col is Player and (col as Player).state == Player.DOWN)
		if not skip:
			return hit
		var rid: RID = hit.get("rid", RID())
		if not rid.is_valid():
			return {}
		exclude.append(rid)
		q.exclude = exclude
	return {}


func _remove_projectile(idx: int) -> void:
	var proj: Dictionary = _projectiles[idx]
	var node: MeshInstance3D = proj.get("node")
	if is_instance_valid(node):
		node.queue_free()
	_projectiles.remove_at(idx)
