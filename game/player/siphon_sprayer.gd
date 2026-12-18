class_name SiphonSprayer
extends Node
## The Siphon-Sprayer: draws voxels, debris and flood water with their chemistry state into one tank, a mix, and
## sprays it back out a unit at a time, drawn in proportion to what is held. Relics change its stats and behaviour.

signal changed

const BASE_DIG_RADIUS := 1.0 ## m, of the ball a siphon pulse digs
const BASE_DIG_RATE := 6.0 ## pulses a second
const BASE_REACH := 4.0
const BASE_HARDNESS := 1.0
const MAX_CAPACITY := 1e18 ## units: far below an int's limit, so room and fill sums cannot wrap
const MAX_DIG_RADIUS := 30.0
const KILL_RANGE := 40.0 ## m within which a mutant's death is a relic's on_kill
const UNIT_RADIUS := 0.5
const UNIT_VOLUME := Tank.UNIT_VOLUME
const TAP := 0.15
const CLOSE_RANGE := 1.5
const CLOSE_PUSH := 6.0
const PLAYER_MASS := 80.0
const MAX_LIFE := 2.5
const SPREAD := 0.005
const PUSH := 4.0
const MAX_RAFT_VOLUME := 120.0
const AWASH_REACH := 1.0 ## m past the water surface a shot still finds a raft deck
const RAFT_ATTACH_MARGIN := 0.35 ## m past shot radius an open-water buoyant shot still snaps into the nearest raft
const PENDING_BUILD_TTL := 0.5 ## s a recorded spawn/build_sphere stays visible before async collision catches up
const BUOYANT_RAFT_MATS: Array[int] = [Mat.FOAM, Mat.TIMBER, Mat.RUBBER, Mat.ICE]
const STAMP_RADIUS := 0.6
const STAMP_LIFETIME := 0.5
const STAMP_RATE := 10.0
const MUZZLE := 4.0 ## metres out at which a shot is drawn full size: it leaves from the eye

var player: Player
var tank := Tank.new()
var relics := RelicSet.new()

var _siphon_cd := 0.0
var _dug := false ## the last siphon dug something, whether or not it came to a whole unit
var _spray_cd := 0.0
var _last_cooldown := 0.08 ## the cooldown of the shot just fired
var _spray_was := false
var _spray_hold := 0.0
var _tap_pending := false
var _projectiles: Array[Dictionary] = []
var _pending_builds: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _shard_idx := 0


## `base` of sprayer stat `name` as the relics change it.
func stat(name: StringName, base: float) -> float:
	return relics.modify(name, base)


## The radius of the ball a siphon pulse digs, m.
func dig_radius() -> float:
	return clampf(stat(Stats.DIG_RADIUS, BASE_DIG_RADIUS), 0.25, MAX_DIG_RADIUS)


## The hardest material a siphon pulse digs, 1 to 5.
func carve_hardness() -> int:
	return clampi(int(stat(Stats.CARVE_HARDNESS, BASE_HARDNESS)), 1, 5)


func reach() -> float:
	return stat(Stats.REACH, BASE_REACH)


## Units of sea water one siphon pulse takes: those of its dig ball.
func water_units() -> int:
	return floori(4.0 / 3.0 * PI * pow(dig_radius(), 3.0) / UNIT_VOLUME)


func _sync_capacity() -> void:
	tank.capacity = int(minf(stat(Stats.TANK_CAPACITY, float(Tank.BASE_CAPACITY)), MAX_CAPACITY)) # past about 9e18 an int wraps


## Damage dealt to a body by a projectile of `hardness`.
static func damage(hardness: int) -> float:
	if hardness <= 1:
		return 0.0
	return [5.0, 15.0, 30.0][hardness - 2] if hardness < 5 else 60.0


func _ready() -> void:
	player = get_parent() as Player
	relics.sprayer = self
	_rng.randomize()
	get_tree().node_added.connect(_watch)
	for m in get_tree().get_nodes_in_group(&"mutant"):
		_watch(m)


func _exit_tree() -> void:
	for proj in _projectiles:
		var node: MeshInstance3D = proj.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_projectiles.clear()
	_pending_builds.clear()


## Advances hold-to-siphon and hold-to-spray timers for one frame.
func step(dt: float, siphon_held: bool, spray_held: bool) -> void:
	if not siphon_held:
		_siphon_cd = maxf(_siphon_cd - dt, 0.0)
	else:
		_siphon_cd -= dt
		if _siphon_cd <= 0.0:
			_dug = false
			if siphon_once() > 0 or _dug: # a dig worth less than a unit is a pulse too
				var rate := maxf(stat(Stats.DIG_RATE, BASE_DIG_RATE), 0.1)
				_siphon_cd = maxf(_siphon_cd + 1.0 / rate, 0.0)
			else:
				_siphon_cd = 0.0

	_spray_cd = maxf(_spray_cd - dt, 0.0)
	if spray_held:
		if not _spray_was:
			_spray_hold = 0.0
			_tap_pending = _has_close_target()
		_spray_hold += dt
		if _tap_pending:
			if _spray_hold >= TAP:
				_tap_pending = false
				_try_fire_spray()
		else:
			_try_fire_spray()
	else:
		if _spray_was and _tap_pending and _spray_hold < TAP:
			close_blast()
		_tap_pending = false
		_spray_hold = 0.0
	_spray_was = spray_held


## Pulls one siphon pulse along camera aim into the tank. Returns units gained.
func siphon_once() -> int:
	if not _ready_to_act():
		return 0
	_sync_capacity()
	var city := player.city
	var from := player.camera.global_position
	var dir := -player.camera.global_basis.z
	var span := reach()
	var space := player.get_world_3d().direct_space_state
	var phys := _cast_live(space, from, from + dir * span, 1 | TerrainDebris.DEBRIS_LAYER, [player.get_rid()], true)
	var terrain: Dictionary = city.world.raycast(from, dir, span)
	var d_phys := from.distance_to(phys.position) if not phys.is_empty() else INF
	var d_terr := from.distance_to(terrain.position) if not terrain.is_empty() else INF
	var d_water := INF
	if from.y > city.flood.level and dir.y < -0.0001:
		var t := (city.flood.level - from.y) / dir.y
		if t >= 0.0 and t <= span:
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

	if d_water <= span or (from.y <= city.flood.level and d_phys == INF and d_terr == INF):
		return _siphon_flood()

	return 0


## Draws one unit from the tank into a shot: the Stream, as the relics change it. Null when the tank is empty.
func make_shot() -> Shot:
	var drawn := tank.draw(_rng)
	if drawn.is_empty():
		return null
	var shot := Shot.stream(int(drawn.material), drawn.state)
	relics.emit(&"on_shot", [shot])
	shot.radius = stat(Stats.SHOT_RADIUS, shot.radius)
	shot.speed = stat(Stats.SHOT_SPEED, shot.speed)
	shot.recoil = stat(Stats.RECOIL, shot.recoil)
	shot.cooldown = shot.cooldown / maxf(stat(Stats.FIRE_RATE, 1.0), 0.01)
	return shot


## Fires one shot along camera aim. It always flies at full size: with fewer units in the tank than its cost it takes
## what is left. Returns whether a shot was fired (not with an empty tank).
func spray_once() -> bool:
	if not _ready_to_act():
		return false
	_sync_capacity()
	var shot := make_shot()
	if shot == null:
		return false
	shot.cost = 1 + tank.take_any(shot.cost - 1, shot.material, _rng) # the unit drawn is the first; the cost is what was there
	_last_cooldown = shot.cooldown
	changed.emit()

	var cam := player.camera
	var origin := cam.global_position
	var aim_basis := cam.global_basis
	var aim := -aim_basis.z.normalized()
	_apply_recoil(aim, shot.recoil * (1.0 if shot.material == Mat.WATER else 0.5))

	if shot.delivery == &"cone":
		var space := player.get_world_3d().direct_space_state
		var painted := Nozzles.deliver_cone(player.city, space, origin, aim, [player.get_rid()], shot.radius, shot.material,
			shot.state, _stamp_state, _apply_chem)
		# what it painted pays for it, a unit at least; the rest stays in the tank
		tank.take_any(maxi(maxi(ceili(painted / UNIT_VOLUME), 1) - shot.cost, 0), shot.material, _rng)
		changed.emit()
		return true

	var dir := Nozzles.aim_dir(aim_basis, shot.delivery, _rng, SPREAD)
	var mesh := MeshInstance3D.new()
	mesh.top_level = true
	mesh.mesh = player.city.debris.shard_mesh(_shard_idx)
	_shard_idx += 1
	mesh.material_override = player.city.debris.shard_material(shot.material)
	mesh.scale = Vector3.ONE * 0.05
	add_child(mesh)
	mesh.global_position = origin
	_projectiles.append({
		"node": mesh,
		"pos": origin,
		"from": origin,
		"vel": dir * shot.speed,
		"shot": shot,
		"life": 0.0,
	})
	return true


## Short-range close blast knocking clinging climbers loose and shoving loose bodies at the cost of 1 unit.
func close_blast() -> bool:
	if not _ready_to_act():
		return false
	var targets := _close_blast_targets()
	if targets.is_empty():
		return false
	if tank.take_any(1, tank.dominant(), _rng) <= 0:
		return false
	changed.emit()
	var eye := player.camera.global_position
	var aim := -player.camera.global_basis.z.normalized()
	for body in targets:
		var away := body.global_position - eye
		var horiz := Vector3(away.x, 0.0, away.z)
		var dir := horiz.normalized() if horiz.length_squared() > 0.001 else aim
		if body is Mutant:
			var c := body as Mutant
			c.knock()
			c.linear_velocity = dir * CLOSE_PUSH + Vector3.UP * 1.5
		else:
			body.sleeping = false
			body.apply_central_impulse(dir * CLOSE_PUSH * minf(body.mass, PLAYER_MASS))
	relics.emit(&"on_close_blast", [targets])
	return true


func _physics_process(dt: float) -> void:
	_sync_capacity()
	relics.emit(&"on_tick", [dt])
	if player != null and player.city != null and player.active and player.state != Player.DEAD:
		tank.decay(dt, {"temperature": player.city.world.get_ambient_temperature()})
	if _projectiles.is_empty():
		return
	if player == null or player.city == null or not player.is_inside_tree():
		_exit_tree()
		return
	var city := player.city
	var space := player.get_world_3d().direct_space_state
	var base_exclude: Array[RID] = [player.get_rid()]
	_prune_pending()
	var i := _projectiles.size() - 1
	while i >= 0:
		var proj: Dictionary = _projectiles[i]
		var life := float(proj.life) + dt
		var pos: Vector3 = proj.pos
		if life >= MAX_LIFE or city.flood.depth_at(pos) > 0.0:
			_remove_projectile(i)
			i -= 1
			continue
		var grav := (proj.shot as Shot).gravity
		var vel: Vector3 = proj.vel + Vector3.DOWN * grav * dt
		var next_pos := pos + vel * dt
		var hit := _cast_live(space, pos, next_pos, 1 | 2 | 4, base_exclude, false)
		var end_pos: Vector3 = hit.position if not hit.is_empty() else next_pos
		var pending_hit := _ray_pending_raft(pos, end_pos)
		if not pending_hit.is_empty():
			hit = pending_hit
			end_pos = hit.position
		if city.flood.depth_at(end_pos) > 0.0 and (hit.is_empty() or city.bodies.fragment_of(hit.collider) == null):
			var dy := pos.y - end_pos.y
			var t := clampf((pos.y - city.flood.level) / dy, 0.0, 1.0) if dy > 0.0001 else 0.0
			var water_pos := pos.lerp(end_pos, t)
			# a raft riding awash may lie just past where the shot meets the water
			var under := _cast_live(space, water_pos, water_pos + vel.normalized() * AWASH_REACH, 1, base_exclude, false)
			if under.is_empty() or city.bodies.fragment_of(under.collider) == null:
				_on_flood_impact(water_pos, proj.shot as Shot)
				_remove_projectile(i)
				i -= 1
				continue
			hit = under
		if not hit.is_empty():
			_on_impact(hit, vel, proj.shot as Shot)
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
			node.scale = Vector3.ONE * ((proj.shot as Shot).radius / UNIT_RADIUS) * clampf(next_pos.distance_to(proj.from) / MUZZLE, 0.05, 1.0)
		i -= 1


func _watch(n: Node) -> void:
	if n is Mutant and not (n as Mutant).died.is_connected(_on_died):
		(n as Mutant).died.connect(_on_died)


func _on_died(m: Mutant) -> void:
	if player != null and is_instance_valid(m) and m.global_position.distance_to(player.global_position) <= KILL_RANGE:
		relics.emit(&"on_kill", [m])


func _ready_to_act() -> bool:
	return player != null and player.city != null and player.camera != null and player.is_inside_tree()


func _material_def(mat: int) -> VoxelMaterialDef:
	var defs := player.city.world.material_set.materials if player.city.world.material_set else []
	return defs[mat] if mat >= 0 and mat < defs.size() else null


func _siphon_debris(piece: RigidBody3D, point: Vector3) -> int:
	var mat := int(piece.get_meta(&"material_id", -1))
	var gained := tank.fill(mat, player.city.world.get_chemistry(point), int(piece.get_meta(&"piece_value", 1)))
	if gained <= 0:
		return 0
	piece.queue_free()
	return _finish_pulse(&"shard", point, {}, {mat: gained}, 0)


func _siphon_fragment(frag: VoxelFragment, point: Vector3, normal: Vector3) -> int:
	var inside := point - normal * 0.25
	var mat := frag.get_material(inside)
	if mat < 0:
		mat = frag.get_material(point)
	if mat < 0:
		return 0
	return _store_dig(&"fragment", point, frag.get_chemistry(inside), frag.dig_sphere(point, dig_radius(), 255))


func _siphon_terrain(terrain: Dictionary) -> int:
	var mat := int(terrain.get("material", -1))
	var def := _material_def(mat)
	if def == null or def.hardness > carve_hardness():
		return 0 # too hard: there is no infusing, the siphon only takes material
	var point: Vector3 = terrain.position
	var inside := point - (terrain.normal as Vector3) * 0.25
	var world := player.city.world
	return _store_dig(&"terrain", point, world.get_chemistry(inside), world.dig_sphere(point, dig_radius(), carve_hardness()))


func _siphon_flood() -> int:
	var units := water_units()
	var gained := tank.fill(Mat.WATER, {"temperature": player.city.world.get_ambient_temperature()}, units)
	if gained <= 0:
		return 0
	return _finish_pulse(&"water", player.camera.global_position, {}, {Mat.WATER: gained}, units - gained)


## What a dig took goes into the tank by material; what does not fit is lost. Units gained.
func _store_dig(source: StringName, point: Vector3, st: Dictionary, res: Dictionary) -> int:
	if not res.get("changed", false) or float(res.get("volume", 0.0)) <= 0.0:
		return 0
	_dug = true
	var removed: Dictionary = res.get("removed", {})
	var gained := {}
	var lost := 0
	for m: int in removed:
		var stored := tank.store(m, st, float(removed[m]))
		if int(stored.gained) > 0:
			gained[m] = int(stored.gained)
		lost += int(stored.lost)
	return _finish_pulse(source, point, removed, gained, lost)


func _finish_pulse(source: StringName, point: Vector3, removed: Dictionary, gained: Dictionary, lost: int) -> int:
	var units := 0
	for m: int in gained:
		units += int(gained[m])
	changed.emit()
	relics.emit(&"on_siphon", [{"source": source, "point": point, "removed": removed, "gained": gained, "lost": lost}])
	return units


## A shot landed: what it did, then the relics' on_impact.
func _on_impact(hit: Dictionary, vel: Vector3, shot: Shot) -> void:
	var kind := _impact(hit, vel, shot.material, shot.state, shot.radius, shot.cost)
	if kind != &"":
		relics.emit(&"on_impact", [shot, {"kind": kind, "position": hit.position, "normal": hit.normal,
			"collider": hit.collider, "material": shot.material, "units": shot.cost}])


## What a shot of `mat` does where it lands. Returns the kind of thing it hit (see Relic.on_impact), &"" for nothing.
func _impact(hit: Dictionary, vel: Vector3, mat: int, st: Dictionary, radius: float, cost: int) -> StringName:
	var col: Object = hit.collider
	if col == null:
		return &""
	var def := _material_def(mat)
	var dmg := damage(def.hardness if def != null else 0)
	if col is Player:
		var p := col as Player
		p.hurt(dmg)
		p.velocity += vel.normalized() * PUSH
		_apply_chem(p.chem, mat, st)
		return &"body"
	if col.has_method(&"hurt"):
		col.hurt(dmg, &"spray")
		if col.has_method(&"knock"):
			col.knock()
		if col is RigidBody3D:
			(col as RigidBody3D).linear_velocity += vel.normalized() * PUSH
		_apply_chem(col.get(&"chem") as ChemBody, mat, st)
		return &"mutant" if col is Mutant else &"body"

	var city := player.city
	var stamp_r := maxf(STAMP_RADIUS, radius + 0.1)
	var build_at: Vector3 = hit.position + hit.normal * (radius * 0.5)
	if col is RigidBody3D:
		var body := col as RigidBody3D
		var frag := city.bodies.fragment_of(body)
		if frag != null:
			if mat == Mat.WATER:
				_stamp_state(hit.position, mat, st, stamp_r)
				_push_rigid(body, vel)
				return &"fragment"
			_grow_fragment(body, frag, build_at, hit.position, radius, mat, st, cost)
			return &"fragment"
		elif mat == Mat.WATER:
			_push_rigid(body, vel)
		return &"body"

	if col == city.world:
		if mat == Mat.WATER:
			_stamp_state(hit.position, mat, st, stamp_r)
			return &"terrain"
		if _overlaps_player_capsule(build_at, radius):
			_refund(mat, st, cost)
			return &"terrain"
		city.world.build_sphere(build_at, radius, mat)
		_stamp_state(hit.position, mat, st, stamp_r)
		return &"terrain"
	return &""


## A shot met the sea: what it does there, then the relics' on_impact.
func _on_flood_impact(point: Vector3, shot: Shot) -> void:
	_flood_impact(point, shot.material, shot.state, shot.radius, shot.cost)
	relics.emit(&"on_impact", [shot, {"kind": &"water", "position": point, "normal": Vector3.UP, "collider": null,
		"material": shot.material, "units": shot.cost}])


func _flood_impact(point: Vector3, mat: int, st: Dictionary, radius: float, cost: int) -> void:
	player.city.hazards.add(point, mat, st) # liquids leave a zone; anything burning lights a slick
	if not mat in BUOYANT_RAFT_MATS:
		return
	var spawn_at := point + Vector3.UP * 0.3
	var space := player.get_world_3d().direct_space_state
	var near := _find_nearby_raft(space, spawn_at, radius + RAFT_ATTACH_MARGIN)
	if not near.is_empty():
		var surf: Vector3 = near.point
		var delta := spawn_at - surf
		var d := delta.length()
		var build_at := surf + delta * (radius * 0.5 / d) if d > radius * 0.5 else spawn_at
		_grow_fragment(near.body as RigidBody3D, near.frag as VoxelFragment, build_at, surf, radius, mat, st, cost)
		return
	if _overlaps_player_capsule(spawn_at, radius):
		_refund(mat, st, cost)
		return
	var body := player.city.bodies.spawn(spawn_at, radius, mat)
	if body == null:
		_refund(mat, st, cost)
		return
	var frag := player.city.bodies.fragment_of(body)
	if frag != null:
		_record_build(body, frag, body.global_position, maxf(radius, 0.5))
	_stamp_state(body.global_position, mat, st, maxf(STAMP_RADIUS, radius + 0.1))


func _grow_fragment(body: RigidBody3D, frag: VoxelFragment, build_at: Vector3, stamp_at: Vector3,
		radius: float, mat: int, st: Dictionary, cost: int) -> void:
	if _overlaps_player_capsule(build_at, radius):
		_refund(mat, st, cost)
		return
	if frag.get_volume() >= MAX_RAFT_VOLUME:
		_refund(mat, st, cost)
		return
	var res := frag.build_sphere(build_at, radius, mat)
	if res.get("changed", false):
		_record_build(body, frag, build_at, radius)
		_stamp_state(stamp_at, mat, st, maxf(STAMP_RADIUS, radius + 0.1))
	else:
		_refund(mat, st, cost)


func _record_build(body: RigidBody3D, frag: VoxelFragment, world_pos: Vector3, radius: float) -> void:
	var now := Time.get_ticks_msec() * 0.001
	_pending_builds.append({
		"body": weakref(body),
		"frag": frag,
		"local": body.to_local(world_pos),
		"radius": radius,
		"expires": now + PENDING_BUILD_TTL,
	})


func _prune_pending() -> void:
	if _pending_builds.is_empty():
		return
	var now := Time.get_ticks_msec() * 0.001
	var bodies := player.city.bodies
	var write := 0
	for i in _pending_builds.size():
		var e: Dictionary = _pending_builds[i]
		var b := (e.body as WeakRef).get_ref() as RigidBody3D
		if float(e.expires) > now and b != null and not b.is_queued_for_deletion() \
				and bodies.fragment_of(b) == e.frag:
			_pending_builds[write] = e
			write += 1
	_pending_builds.resize(write)


func _find_nearby_raft(space: PhysicsDirectSpaceState3D, center: Vector3, reach: float) -> Dictionary:
	var city := player.city
	var best := {}
	var ball := SphereShape3D.new()
	ball.radius = reach
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis(), center)
	q.collision_mask = 1
	var exclude: Array[RID] = [player.get_rid()]
	q.exclude = exclude
	for _attempt in 8:
		var info := space.get_rest_info(q)
		if info.is_empty():
			break
		var col := instance_from_id(int(info.get("collider_id", 0)))
		if col is RigidBody3D and not (col as Node).is_queued_for_deletion():
			var frag := city.bodies.fragment_of(col)
			if frag != null:
				var pt: Vector3 = info.point
				var d := center.distance_to(pt)
				if d <= reach:
					best = {"body": col, "frag": frag, "point": pt, "dist": d}
				break
		var rid: RID = info.get("rid", RID())
		if not rid.is_valid():
			break
		exclude.append(rid)
		q.exclude = exclude
	for e in _pending_builds:
		var b := (e.body as WeakRef).get_ref() as RigidBody3D
		if b == null or b.is_queued_for_deletion() or city.bodies.fragment_of(b) != e.frag:
			continue
		var wc := b.to_global(e.local as Vector3)
		var er := float(e.radius)
		var to := center - wc
		var dist_c := to.length()
		var d := maxf(dist_c - er, 0.0)
		if d <= reach and (best.is_empty() or d < float(best.dist)):
			var pt := wc + (to / dist_c) * er if dist_c > 0.0001 else center
			best = {"body": b, "frag": e.frag, "point": pt, "dist": d}
	return best


func _ray_pending_raft(from: Vector3, to: Vector3) -> Dictionary:
	if _pending_builds.is_empty():
		return {}
	var seg := to - from
	var seg_len_sq := seg.length_squared()
	if seg_len_sq < 1e-8:
		return {}
	var bodies := player.city.bodies
	var best_t := 2.0
	var best := {}
	for e in _pending_builds:
		var b := (e.body as WeakRef).get_ref() as RigidBody3D
		if b == null or b.is_queued_for_deletion() or bodies.fragment_of(b) != e.frag:
			continue
		var wc := b.to_global(e.local as Vector3)
		var r := float(e.radius)
		var oc := from - wc
		var b_coef := oc.dot(seg)
		var c_coef := oc.dot(oc) - r * r
		var disc := b_coef * b_coef - seg_len_sq * c_coef
		if disc < 0.0:
			continue
		var t := (-b_coef - sqrt(disc)) / seg_len_sq
		if t >= 0.0 and t <= 1.0 and t < best_t:
			best_t = t
			var pt := from + seg * t
			var nrm := (pt - wc).normalized() if pt.distance_squared_to(wc) > 1e-8 else -seg.normalized()
			best = {"collider": b, "position": pt, "normal": nrm}
	return best


func _overlaps_player_capsule(center: Vector3, radius: float) -> bool:
	var cap_r := 0.35
	var cap_h := 1.8
	var cap_offset := Vector3.UP * 0.9
	var cs := player.get_node_or_null(^"Shape") as CollisionShape3D
	if cs != null and cs.shape is CapsuleShape3D:
		var cap := cs.shape as CapsuleShape3D
		cap_r = cap.radius
		cap_h = cap.height
		cap_offset = cs.position
	var half_seg := maxf(cap_h * 0.5 - cap_r, 0.0)
	var mid := player.global_position + player.global_basis * cap_offset
	var up := player.global_basis.y.normalized()
	var a := mid - up * half_seg
	var b := mid + up * half_seg
	return center.distance_to(Geometry3D.get_closest_point_to_segment(center, a, b)) <= cap_r + radius


func _refund(mat: int, st: Dictionary, amount := 1) -> void:
	if tank.fill(mat, st, amount) > 0:
		changed.emit()


func _stamp_state(at: Vector3, mat: int, st: Dictionary, radius := STAMP_RADIUS) -> void:
	var values := _element_values(mat, st)
	if not values.is_empty():
		player.city.world.add_element_sphere(at, radius, values, STAMP_LIFETIME, STAMP_RATE)


func _try_fire_spray() -> void:
	if _spray_cd > 0.0:
		return
	if spray_once():
		_spray_cd = _last_cooldown


func _apply_recoil(aim: Vector3, amount: float) -> void:
	if amount <= 0.0:
		return
	var recoil_vec := -aim * amount
	player.velocity += recoil_vec
	var floor_col := player.floor_collider()
	if floor_col is RigidBody3D:
		var body := floor_col as RigidBody3D
		if player.city.bodies.fragment_of(body) != null and not body.freeze:
			body.sleeping = false
			body.apply_central_impulse(recoil_vec * PLAYER_MASS)


func _has_close_target() -> bool:
	return not _close_blast_targets().is_empty()


func _close_blast_targets() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	if not _ready_to_act():
		return out
	var space := player.get_world_3d().direct_space_state
	var eye := player.camera.global_position
	var body_center := player.global_position + Vector3.UP * 0.9
	var aim := -player.camera.global_basis.z.normalized()
	var standing_on := player.floor_collider()
	var seen := {}

	var ray_hit := _cast_live(space, eye, eye + aim * CLOSE_RANGE, 1 | 4 | TerrainDebris.DEBRIS_LAYER, [player.get_rid()], false)
	if not ray_hit.is_empty():
		var rb := ray_hit.collider as RigidBody3D
		if _valid_blast_body(rb, standing_on):
			seen[rb] = true
			out.append(rb)

	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = CLOSE_RANGE + 0.3
	q.shape = ball
	q.transform = Transform3D(Basis(), body_center.lerp(eye, 0.5))
	q.collision_mask = 1 | 4 | TerrainDebris.DEBRIS_LAYER
	q.exclude = [player.get_rid()]
	for hit in Steam.rigid_hits(space, q, false):
		var rb := hit.collider as RigidBody3D
		if seen.has(rb) or not _valid_blast_body(rb, standing_on):
			continue
		var d := minf(rb.global_position.distance_to(eye), rb.global_position.distance_to(body_center))
		if d > CLOSE_RANGE:
			continue
		var to := rb.global_position - eye
		if to.length_squared() > 0.001 and aim.dot(to.normalized()) <= 0.25:
			continue
		if _blast_occluded(space, eye, rb):
			continue
		seen[rb] = true
		out.append(rb)
	return out


func _valid_blast_body(rb: RigidBody3D, standing_on: Object) -> bool:
	if rb == null or rb == standing_on or rb.freeze or rb.is_queued_for_deletion():
		return false
	if rb is Mutant and (rb as Mutant).mode == Mutant.DEAD:
		return false
	return true


func _blast_occluded(space: PhysicsDirectSpaceState3D, eye: Vector3, target: RigidBody3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(eye, target.global_position, 1)
	q.exclude = [player.get_rid(), target.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	return (hit.position as Vector3).distance_to(eye) < eye.distance_to(target.global_position) - 0.35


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
	body.apply_central_impulse(vel.normalized() * PUSH * minf(body.mass, PLAYER_MASS))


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
			or (col is Mutant and (col as Mutant).mode == Mutant.DEAD) \
			or (col is Player and (col as Player).state == Player.DEAD)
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
