class_name SiphonSprayer
extends Node
## The Siphon-Sprayer: draws voxels, debris and flood water with live chemistry state into tank chambers,
## and sprays them back out through the equipped nozzle.

signal changed

const MAX_CHAMBERS := 3
const REACH: Array[float] = [4.0, 5.0, 6.0, 7.0, 8.0]
const SIPHON_RATE: Array[float] = [6.0, 8.0, 10.0, 12.0, 14.0]
const UNIT_RADIUS := 0.5
const UNIT_VOLUME := 0.52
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
const VENT_DROP := 8
const MUZZLE := 4.0 ## metres out at which a shot is drawn full size: it leaves from the eye

var player: Player
var chambers: Array[Chamber] = []
var active := 0
var pressure := 1
var nozzles: Array[StringName] = [&"stream"]
var nozzle := &"stream"

var relics := RelicSet.new()

var _siphon_cd := 0.0
var _dug := false ## the last siphon dug something, whether or not it came to a whole unit
var _spray_cd := 0.0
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


## Damage dealt to a body by a projectile of `hardness`.
static func damage(hardness: int) -> float:
	if hardness <= 1:
		return 0.0
	return [5.0, 15.0, 30.0][hardness - 2] if hardness < 5 else 60.0


func _init() -> void:
	chambers = [Chamber.new()]


func _ready() -> void:
	player = get_parent() as Player
	relics.sprayer = self
	_rng.randomize()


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
				var rate := SIPHON_RATE[clampi(pressure - 1, 0, SIPHON_RATE.size() - 1)]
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


## Pulls one siphon pulse along camera aim into the active or first empty chamber, or infuses the active chamber at what
## cannot be carved. Returns units gained, 1 for an infusion.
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


## Fires one shot from the active chamber along camera aim using the equipped nozzle. Returns whether a shot was fired.
func spray_once() -> bool:
	if not _ready_to_act():
		return false
	var def := Nozzles.def(nozzle)
	if def.is_empty():
		return false
	var cost := int(def.get("cost", 1))
	var delivery: StringName = def.get("delivery", &"shot")
	var pulse := Nozzles.WIDE_COAT_PULSE if delivery == &"cone" else cost # what the chamber must hold to fire
	var ch := active_chamber()
	if ch == null or ch.amount < pulse:
		return false
	var mat := ch.material
	var st := ch.state.duplicate()
	if delivery != &"cone": # a cone is paid for by what it painted, below
		ch.take(cost)
		changed.emit()

	var cam := player.camera
	var origin := cam.global_position
	var aim_basis := cam.global_basis
	var aim := -aim_basis.z.normalized()
	_apply_recoil(aim, float(def.get("recoil", 0.0)) * (1.0 if mat == Mat.WATER else 0.5))

	var radius := float(def.get("radius", UNIT_RADIUS))
	if delivery == &"cone":
		var space := player.get_world_3d().direct_space_state
		var painted := Nozzles.deliver_cone(player.city, space, origin, aim, [player.get_rid()], radius, mat, st,
			_stamp_state, _apply_chem)
		ch.take(clampi(ceili(painted / UNIT_VOLUME), cost, pulse)) # what it painted, its cost at least; the rest stays
		changed.emit()
		return true

	var dir := Nozzles.aim_dir(aim_basis, delivery, _rng, SPREAD)
	var speed := float(def.get("speed", 26.0))
	var grav := float(def.get("gravity", 14.0))
	var mesh := MeshInstance3D.new()
	mesh.top_level = true
	mesh.mesh = player.city.debris.shard_mesh(_shard_idx)
	_shard_idx += 1
	mesh.material_override = player.city.debris.shard_material(mat)
	mesh.scale = Vector3.ONE * 0.05
	add_child(mesh)
	mesh.global_position = origin
	_projectiles.append({
		"node": mesh,
		"pos": origin,
		"from": origin,
		"vel": dir * speed,
		"gravity": grav,
		"radius": radius,
		"cost": cost,
		"mat": mat,
		"state": st,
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
	var ch := active_chamber()
	if ch == null or ch.take(1) <= 0:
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
	if player != null and player.city != null and player.active and player.state != Player.DEAD:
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
		var grav := float(proj.get("gravity", 14.0))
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
				_on_flood_impact(water_pos, int(proj.mat), proj.state as Dictionary,
					float(proj.get("radius", UNIT_RADIUS)), int(proj.get("cost", 1)))
				_remove_projectile(i)
				i -= 1
				continue
			hit = under
		if not hit.is_empty():
			_on_impact(hit, vel, int(proj.mat), proj.state as Dictionary,
				float(proj.get("radius", UNIT_RADIUS)), int(proj.get("cost", 1)))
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
			node.scale = Vector3.ONE * (float(proj.radius) / UNIT_RADIUS) * clampf(next_pos.distance_to(proj.from) / MUZZLE, 0.05, 1.0)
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
	if def == null:
		return 0
	var point: Vector3 = terrain.position
	var inside := point - (terrain.normal as Vector3) * 0.25
	if def.hardness > pressure:
		return _infuse_at(point, inside)
	var target := _target_chamber(mat)
	if target == null:
		return 0
	var st := player.city.world.get_chemistry(inside)
	var res := player.city.world.dig_sphere(point, UNIT_RADIUS, pressure)
	return _store_dig(target, mat, st, res)


## Infuses the active chamber from the landmark by `point`, or else from the surface there if its chemistry is live.
func _infuse_at(point: Vector3, inside: Vector3) -> int:
	var ch := active_chamber()
	if ch == null or ch.empty():
		return 0
	var source := {}
	var mark := player.city.landmarks.source_at(point, Landmark.LIVE)
	if mark != null:
		source = mark.source()
	elif player.city.flood.depth_at(point) <= 0.0: # a drowned surface gives nothing
		var st := player.city.world.get_chemistry(inside)
		if [&"fire_strength", &"frost", &"charge"].any(func(f: StringName) -> bool: return float(st.get(f, 0.0)) > 0.3):
			source = st
	if source.is_empty():
		return 0
	var out := Chamber.infuse(ch.material, ch.state, source)
	ch.material = out[0]
	ch.state = out[1]
	changed.emit()
	return 1


func _siphon_flood() -> int:
	var target := _target_chamber(Mat.WATER)
	if target == null:
		return 0
	var st := {"temperature": player.city.world.get_ambient_temperature()}
	var gained := target.fill(Mat.WATER, st, 1)
	if gained > 0:
		changed.emit()
	return gained


## Whole units of what a dig took, the fraction of one carried in the chamber to the next.
func _store_dig(target: Chamber, mat: int, st: Dictionary, res: Dictionary) -> int:
	var vol := float(res.get("volume", 0.0))
	if not res.get("changed", false) or vol <= 0.0:
		return 0
	_dug = true
	var whole := target.part + vol / UNIT_VOLUME
	var units := floori(whole)
	target.part = whole - units
	var gained := target.fill(mat, st, units)
	if gained > 0:
		changed.emit()
	return gained


func _on_impact(hit: Dictionary, vel: Vector3, mat: int, st: Dictionary, radius := UNIT_RADIUS, cost := 1) -> void:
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
				return
			_grow_fragment(body, frag, build_at, hit.position, radius, mat, st, cost)
		elif mat == Mat.WATER:
			_push_rigid(body, vel)
		return

	if col == city.world:
		if mat == Mat.WATER:
			_stamp_state(hit.position, mat, st, stamp_r)
			return
		if _overlaps_player_capsule(build_at, radius):
			_refund(mat, st, cost)
			return
		city.world.build_sphere(build_at, radius, mat)
		_stamp_state(hit.position, mat, st, stamp_r)


func _on_flood_impact(point: Vector3, mat: int, st: Dictionary, radius: float, cost: int) -> void:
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
	var target := _target_chamber(mat)
	if target != null and target.fill(mat, st, amount) > 0:
		changed.emit()


func _stamp_state(at: Vector3, mat: int, st: Dictionary, radius := STAMP_RADIUS) -> void:
	var values := _element_values(mat, st)
	if not values.is_empty():
		player.city.world.add_element_sphere(at, radius, values, STAMP_LIFETIME, STAMP_RATE)


func _try_fire_spray() -> void:
	if _spray_cd > 0.0:
		return
	if spray_once():
		var def := Nozzles.def(nozzle)
		_spray_cd = float(def.get("cooldown", 0.08))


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
