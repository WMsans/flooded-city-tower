class_name SiphonSprayer
extends Node
## The Siphon-Sprayer: draws voxels, debris and flood water with their chemistry state into one tank, a LIFO stack,
## and sprays it back out a unit at a time, newest layer first. Relics change its stats and behaviour.

signal changed

const BASE_DIG_RADIUS := 1.5 ## m, of the ball a siphon pulse digs
const BASE_SHOT_RADIUS := 1.0 ## m, radius of a base Stream shot
const BASE_DIG_RATE := 6.0 ## pulses a second
const BASE_REACH := 4.0
const BASE_HARDNESS := 1.0
const MAX_CAPACITY := 1e18 ## units: far below an int's limit, so room and fill sums cannot wrap
const DIG_CAP := 5.5 ## m, soft cap on siphon dig radius before overflowing into yield
const SHOT_CAP := 3.5 ## m, soft cap on shot radius before overflowing into cost efficiency
const REACH_CAP := 28.0 ## m, hard cap on siphon reach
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
const STAMP_RADIUS := 0.6
const STAMP_LIFETIME := 1.4
const STAMP_RATE := 10.0
const SPLASH_VISUAL_RADIUS := 0.65
const SPLASH_STAMP_RADIUS := 1.35
const WATER_SHOT_COST := 2
const ELEMENT_SPLASH_COST := 3
const SPLASH_COOLDOWN := 0.10
const WATER_SCOOP_BASE := 12.0
const MUZZLE := 4.0 ## metres out at which a shot is drawn full size: it leaves from the eye
const PELLET_HALF_ANGLE := deg_to_rad(6.0) ## 12 deg full cone for multi-pellet volleys
const PELLET_RADIUS_MULT := 0.7
const BOUNCE_RADIUS_MULT := 0.6
const ECHO_INTERVAL := 0.15
const ECHO_RADIUS_MULT := 0.7
const RIBBON_TRAIL_PAD := 0.5 ## extra metres behind a flying projectile before extruding a ribbon sphere
const WIND_DEFLECT := 0.012 ## m/s^2 a shot gains across a Tempest front, per N/m^2 of Weather.GUST

var player: Player
var tank := Tank.new()
var relics := RelicSet.new()
var siphoning := false ## whether Siphon is held this frame
var spraying := false ## whether Spray is held this frame

var _weather: Weather

var _siphon_cd := 0.0
var _dug := false ## the last siphon dug something, whether or not it came to a whole unit
var _spray_cd := 0.0
var _last_cooldown := 0.08 ## the cooldown of the shot just fired
var _spray_was := false
var _spray_hold := 0.0
var _tap_pending := false
var _projectiles: Array[Dictionary] = []
var _pending_echoes: Array[Dictionary] = []
var _pending_builds: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _shard_idx := 0


## `base` of sprayer stat `name` as the relics change it.
func stat(name: StringName, base: float) -> float:
	return relics.modify(name, base)


## The radius of the ball a siphon pulse digs, m.
func dig_radius() -> float:
	return clampf(stat(Stats.DIG_RADIUS, BASE_DIG_RADIUS), 0.25, DIG_CAP)


## Yield multiplier from dig radius overflow past DIG_CAP, multiplying units stored per pulse.
func dig_yield() -> float:
	return pow(maxf(1.0, stat(Stats.DIG_RADIUS, BASE_DIG_RADIUS) / DIG_CAP), 3.0)


## The hardest material a siphon pulse digs, 1 to 5.
func carve_hardness() -> int:
	return clampi(int(stat(Stats.CARVE_HARDNESS, BASE_HARDNESS)), 1, 5)


## Maximum siphon range along camera aim, m.
func reach() -> float:
	return minf(stat(Stats.REACH, BASE_REACH), REACH_CAP)


## Cost-efficiency multiplier from shot radius overflow past SHOT_CAP, dividing shot unit cost.
func shot_efficiency(raw_radius := -1.0) -> float:
	var raw := raw_radius if raw_radius >= 0.0 else stat(Stats.SHOT_RADIUS, BASE_SHOT_RADIUS)
	return maxf(1.0, raw / SHOT_CAP)


## Units a shot of `radius` takes from the tank: the volume of the ball it builds, in whole units.
func shot_cost_for(radius: float) -> int:
	var volume := 4.0 / 3.0 * PI * pow(radius, 3.0)
	return maxi(1, roundi(volume / UNIT_VOLUME))


## Units of sea water one siphon pulse takes: capped and scaled by overflow yield.
func water_units() -> int:
	return floori(minf(WATER_SCOOP_BASE * dig_yield(), MAX_CAPACITY))


func _sync_capacity() -> void:
	tank.capacity = int(minf(stat(Stats.TANK_CAPACITY, float(Tank.BASE_CAPACITY)), MAX_CAPACITY)) # past about 9e18 an int wraps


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
	_pending_echoes.clear()
	_pending_builds.clear()


## Advances hold-to-siphon and hold-to-spray timers for one frame.
func step(dt: float, siphon_held: bool, spray_held: bool) -> void:
	siphoning = siphon_held
	spraying = spray_held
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
	var toy_hit := _cast_toy(space, from, from + dir * span)
	if not toy_hit.is_empty():
		var d_toy := from.distance_to(toy_hit.position)
		if d_toy <= minf(d_phys, d_terr) + 0.85:
			var prop := _toy_prop_of(toy_hit.collider)
			if prop != null and bool(prop.call(&"can_siphon")):
				return _siphon_toy(prop, toy_hit.position)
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
		var water_pt := from + dir * d_water if d_water <= span else from + dir * minf(2.5, span)
		return _siphon_flood(water_pt)

	return 0


## Draws one unit from the tank into a shot: the Stream, as the relics change it. Null when the tank is empty.
func make_shot() -> Shot:
	var drawn := tank.draw(_rng)
	if drawn.is_empty():
		return null
	var shot := Shot.stream(int(drawn.material), drawn.state)
	var splash := _is_splash_carrier(shot.material, shot.state)
	if splash:
		shot.splash = true
		shot.radius = SPLASH_VISUAL_RADIUS
		shot.splash_radius = SPLASH_STAMP_RADIUS
		shot.cooldown = SPLASH_COOLDOWN
	else:
		shot.radius = BASE_SHOT_RADIUS
	relics.emit(&"on_shot", [shot])
	var free := shot.cost <= 0
	if free:
		tank.fill(int(drawn.material), drawn.state, 1)
		shot.cost = 0
	if splash:
		if not free:
			var base_cost := WATER_SHOT_COST if shot.material == Mat.WATER else ELEMENT_SPLASH_COST
			shot.cost = maxi(1, roundi(float(base_cost) * shot.cost_scale))
	else:
		var raw_radius := stat(Stats.SHOT_RADIUS, shot.radius)
		shot.radius = minf(raw_radius, SHOT_CAP)
		if not free:
			shot.cost = maxi(1, roundi(float(shot_cost_for(shot.radius)) * shot.cost_scale / shot_efficiency(raw_radius)))
	shot.speed = stat(Stats.SHOT_SPEED, shot.speed)
	shot.recoil = stat(Stats.RECOIL, shot.recoil)
	shot.cooldown = shot.cooldown / maxf(stat(Stats.FIRE_RATE, 1.0), 0.01)
	return shot


## Whether a material fires as a compact chemistry splash rather than a solid building boulder.
func _is_splash_carrier(mat: int, st: Dictionary) -> bool:
	if mat == Mat.WATER or mat == Mat.FUEL:
		return true
	if mat == Mat.RUBBER:
		return false
	match mat:
		Mat.CHAR, Mat.SNOW, Mat.RUBBLE, Mat.SAND, Mat.SLUDGE, Mat.OVERGROWTH, Mat.FOLIAGE:
			return float(st.get(&"fire_strength", 0.0)) >= 0.3 \
				or float(st.get(&"temperature", 20.0)) >= 200.0 \
				or float(st.get(&"frost", 0.0)) >= 0.4 \
				or float(st.get(&"charge", 0.0)) >= 0.3 \
				or float(st.get(&"oil", 0.0)) >= 0.3
	return false


## Fires one shot along camera aim. It always flies at full size: with fewer units in the tank than its cost it takes
## what is left. Returns whether a shot was fired (not with an empty tank).
func spray_once() -> bool:
	if not _ready_to_act():
		return false
	_sync_capacity()
	var shot := make_shot()
	if shot == null:
		return false
	if shot.cost > 0:
		shot.cost = 1 + tank.take_any(shot.cost - 1, shot.material, _rng) # the unit drawn is the first; the cost is what was there
	_last_cooldown = shot.cooldown
	changed.emit()

	var cam := player.camera
	var origin := cam.global_position
	var aim_basis := cam.global_basis
	var aim := -aim_basis.z.normalized()
	_apply_recoil(aim, shot.recoil * (1.0 if shot.material == Mat.WATER else 0.5))
	_apply_spray_feel(shot, 1.0)

	var raw_pellets := maxi(shot.pellets, 1)
	var raw_echoes := maxi(shot.echoes, 0)
	var capped_echoes := mini(raw_echoes, Shot.MAX_PROJECTILES - 1)
	var capped_pellets := mini(raw_pellets, maxi(1, int(Shot.MAX_PROJECTILES / (1 + capped_echoes))))
	var volley_shot := shot
	if raw_pellets > 1:
		var excess_scale := sqrt(float(raw_pellets) / float(capped_pellets))
		volley_shot = shot.copy()
		volley_shot.radius = minf(volley_shot.radius * PELLET_RADIUS_MULT * excess_scale, SHOT_CAP)
	_fire_volley(aim_basis, origin, volley_shot, capped_pellets, false)
	if capped_echoes > 0:
		var echo_shot := volley_shot.copy()
		echo_shot.radius *= ECHO_RADIUS_MULT
		echo_shot.cost = 0
		echo_shot.echoes = 0
		echo_shot.recoil = 0.0
		for k in capped_echoes:
			_pending_echoes.append({
				"delay": ECHO_INTERVAL * float(k + 1),
				"shot": echo_shot,
				"count": capped_pellets,
			})
	return true


func _fire_volley(aim_basis: Basis, origin: Vector3, shot: Shot, count: int, free: bool) -> void:
	var base_dir := Nozzles.aim_dir(aim_basis, shot.trajectory, _rng, SPREAD)
	for idx in count:
		var dir := _pellet_dir(aim_basis, base_dir, idx, count)
		var mesh := MeshInstance3D.new()
		mesh.top_level = true
		mesh.mesh = player.city.debris.shard_mesh(_shard_idx)
		_shard_idx += 1
		mesh.material_override = player.city.debris.shard_material(shot.material)
		mesh.scale = Vector3.ONE * 0.05
		add_child(mesh)
		mesh.global_position = origin
		mesh.reset_physics_interpolation()
		_projectiles.append({
			"node": mesh,
			"pos": origin,
			"from": origin,
			"vel": dir * shot.speed,
			"shot": shot,
			"life": 0.0,
			"bounces_left": maxi(shot.bounces, 0),
			"ribbon_from": origin,
			"ribbon_spent": 0.0,
			"cost": shot.cost if idx == 0 and not free else 0,
			"free": free,
		})


func _pellet_dir(aim_basis: Basis, base_dir: Vector3, index: int, count: int) -> Vector3:
	if count <= 1 or index == 0:
		return base_dir
	var right := base_dir.cross(aim_basis.y).normalized()
	var up := right.cross(base_dir).normalized()
	var angle := TAU * float(index - 1) / float(count - 1)
	var radial := right * cos(angle) + up * sin(angle)
	return (base_dir * cos(PELLET_HALF_ANGLE) + radial * sin(PELLET_HALF_ANGLE)).normalized()


func _step_echoes(dt: float) -> void:
	if _pending_echoes.is_empty():
		return
	if player.state == Player.DEAD:
		_pending_echoes.clear()
		return
	var i := _pending_echoes.size() - 1
	while i >= 0:
		var entry: Dictionary = _pending_echoes[i]
		var delay := float(entry.delay) - dt
		if delay <= 0.0:
			_pending_echoes.remove_at(i)
			if _ready_to_act():
				_fire_volley(player.camera.global_basis, player.camera.global_position, entry.shot as Shot, int(entry.count), true)
				_apply_spray_feel(entry.shot as Shot, 0.3)
		else:
			entry.delay = delay
		i -= 1


## Short-range close blast shoving loose bodies at the cost of 1 unit.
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
		body.sleeping = false
		body.apply_central_impulse(dir * CLOSE_PUSH * minf(body.mass, PLAYER_MASS))
	if player.camera_feel != null:
		player.camera_feel.add_trauma(0.28, &"close_blast", 0.45)
		player.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, 0.0, 0.03), Vector3(deg_to_rad(1.2), 0.0, 0.0))
	relics.emit(&"on_close_blast", [targets])
	return true


func _physics_process(dt: float) -> void:
	_sync_capacity()
	relics.emit(&"on_tick", [dt])
	if _projectiles.is_empty() and _pending_echoes.is_empty():
		return
	if player == null or player.city == null or not player.is_inside_tree():
		_exit_tree()
		return
	_step_echoes(dt)
	if _projectiles.is_empty():
		return
	var city := player.city
	var space := player.get_world_3d().direct_space_state
	var base_exclude: Array[RID] = [player.get_rid()]
	var weather := _find_weather()
	_prune_pending()
	var i := _projectiles.size() - 1
	while i >= 0:
		var proj: Dictionary = _projectiles[i]
		var shot := proj.shot as Shot
		var life := float(proj.life) + dt
		var pos: Vector3 = proj.pos
		if life >= MAX_LIFE or city.flood.depth_at(pos) > 0.0:
			_extrude_ribbon(proj, pos, 0.0)
			_remove_projectile(i)
			i -= 1
			continue
		var wind := weather.heading * Weather.GUST * weather.gust() * weather.intensity() * WIND_DEFLECT \
			* stat(Stats.WIND_PUSH, 1.0) \
			if weather != null and weather.active() and weather.tonight.has(&"tempest") else Vector3.ZERO
		var vel: Vector3 = proj.vel + (Vector3.DOWN * shot.gravity + wind) * dt
		var next_pos := pos + vel * dt
		var hit := _cast_live(space, pos, next_pos, 1 | 2 | 4 | ToyProp.HAZARD_HIT_LAYER, base_exclude, false)
		var end_pos: Vector3 = hit.position if not hit.is_empty() else next_pos
		var pending_hit := _ray_pending_raft(pos, end_pos)
		if not pending_hit.is_empty():
			hit = pending_hit
			end_pos = hit.position
		var hit_target: Object = ToyProp.shot_target_of(hit.collider) if not hit.is_empty() else null
		if city.flood.depth_at(end_pos) > 0.0 and (hit.is_empty() or (city.bodies.fragment_of(hit.collider) == null and not (hit.collider is ToyProp) and hit_target == null)):
			var dy := pos.y - end_pos.y
			var t := clampf((pos.y - city.flood.level) / dy, 0.0, 1.0) if dy > 0.0001 else 0.0
			var water_pos := pos.lerp(end_pos, t)
			# a raft riding awash may lie just past where the shot meets the water
			var under := _cast_live(space, water_pos, water_pos + vel.normalized() * AWASH_REACH, 1, base_exclude, false)
			if under.is_empty() or city.bodies.fragment_of(under.collider) == null:
				_extrude_ribbon(proj, water_pos, 0.0)
				_on_flood_impact(water_pos, shot, int(proj.cost), bool(proj.free))
				_remove_projectile(i)
				i -= 1
				continue
			hit = under
		if not hit.is_empty():
			_extrude_ribbon(proj, hit.position as Vector3, 0.0)
			var bounces_left := int(proj.bounces_left)
			if bounces_left > 0 and hit.collider == city.world:
				var bounce_r := shot.radius * BOUNCE_RADIUS_MULT
				_on_impact(hit, vel, shot, bounce_r, 0, bool(proj.free))
				var nrm := (hit.normal as Vector3).normalized()
				var bounced_vel := vel.bounce(nrm)
				var clear_off := 0.05 if shot.veneer else bounce_r * 1.5 + 0.1
				var clear_pos: Vector3 = hit.position + nrm * clear_off
				proj.bounces_left = bounces_left - 1
				proj.life = life
				proj.pos = clear_pos
				proj.vel = bounced_vel
				proj.ribbon_from = clear_pos
				var bnode: MeshInstance3D = proj.node
				if is_instance_valid(bnode):
					bnode.global_position = clear_pos
				i -= 1
				continue
			_on_impact(hit, vel, shot, shot.radius, int(proj.cost), bool(proj.free))
			_remove_projectile(i)
			i -= 1
			continue
		_extrude_ribbon(proj, next_pos, shot.radius + RIBBON_TRAIL_PAD)
		proj.life = life
		proj.pos = next_pos
		proj.vel = vel
		var node: MeshInstance3D = proj.node
		if is_instance_valid(node):
			node.global_position = next_pos
			node.rotate_x(dt * 8.0)
			node.rotate_y(dt * 6.0)
			node.scale = Vector3.ONE * (shot.radius / UNIT_RADIUS) * clampf(next_pos.distance_to(proj.from) / MUZZLE, 0.05, 1.0)
		i -= 1


## The weather front of this run, found among the player's ancestors' children like Exposure does.
func _find_weather() -> Weather:
	if is_instance_valid(_weather):
		return _weather
	var n := get_parent()
	while n != null:
		for child in n.get_children():
			if child is Weather:
				_weather = child
				return _weather
		n = n.get_parent()
	return null


func _ready_to_act() -> bool:
	return player != null and player.city != null and player.camera != null and player.is_inside_tree()


func _material_def(mat: int) -> VoxelMaterialDef:
	var defs := player.city.world.material_set.materials if player.city.world.material_set else []
	return defs[mat] if mat >= 0 and mat < defs.size() else null


func _siphon_debris(piece: RigidBody3D, point: Vector3) -> int:
	var mat := int(piece.get_meta(&"material_id", -1))
	if _requires_second_siphon(piece):
		piece.set_meta(&"siphoned_on_water", true)
		_dug = true
		if player.siphon_vfx != null:
			player.siphon_vfx.emit_debris_loosen(point, mat)
		if player.camera_feel != null:
			player.camera_feel.add_trauma(0.08, &"siphon", 0.25, 0.07)
		return 0
	var before := tank.total()
	var value := int(piece.get_meta(&"piece_value", 1))
	var gained := tank.fill(mat, player.city.world.get_chemistry(point), value)
	if gained <= 0:
		return 0
	if player.siphon_vfx != null:
		player.siphon_vfx.emit_debris_collect(piece.global_position, mat, value)
	if player.camera_feel != null:
		player.camera_feel.add_trauma(0.12, &"siphon", 0.25, 0.07)
		player.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, 0.0, -0.008))
	piece.queue_free()
	return _finish_pulse(&"shard", point, {}, {mat: gained}, maxi(before + gained - tank.total(), 0))


## A piece floating on the water takes two clicks to collect; anything on dry land takes one.
func _requires_second_siphon(piece: RigidBody3D) -> bool:
	if not piece.has_meta(&"terrain_piece") or piece.get_meta(&"siphoned_on_water", false):
		return false
	if player.city == null or player.city.flood == null:
		return false
	return piece.global_position.y <= player.city.flood.level + 1.0


func _siphon_fragment(frag: VoxelFragment, point: Vector3, normal: Vector3) -> int:
	var inside := point - normal * 0.25
	var mat := frag.get_material(inside)
	if mat < 0:
		mat = frag.get_material(point)
	if mat < 0:
		return 0
	return _store_dig(&"fragment", point, normal, frag.get_chemistry(inside), frag.dig_sphere(point, dig_radius(), 255))


func _siphon_terrain(terrain: Dictionary) -> int:
	var mat := int(terrain.get("material", -1))
	var def := _material_def(mat)
	if def == null or def.hardness > carve_hardness():
		return 0 # too hard: there is no infusing, the siphon only takes material
	var point: Vector3 = terrain.position
	var normal: Vector3 = terrain.normal
	var inside := point - normal * 0.25
	var world := player.city.world
	return _store_dig(&"terrain", point, normal, world.get_chemistry(inside), world.dig_sphere(point, dig_radius(), carve_hardness()), mat)


## Area ray on the dedicated Layer-5 toy-prop siphon layer.
func _cast_toy(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, ToyProp.SIPHON_LAYER)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.exclude = [player.get_rid()]
	return space.intersect_ray(q)


func _toy_prop_of(col: Object) -> Node:
	var n := col as Node
	while n != null:
		if n.has_method(&"can_siphon") and n.has_method(&"siphon_scoop"):
			return n
		n = n.get_parent()
	return null


## Takes one authored scoop from a toy prop or WorldHazard into the tank, with the same feel as a debris collect.
func _siphon_toy(prop: Node, point: Vector3) -> int:
	var payload: Dictionary = prop.call(&"siphon_scoop")
	if payload.is_empty():
		return 0
	var mat := int(payload.get("material", -1))
	if mat < 0:
		return 0
	var amount := int(payload.get("amount", 1))
	var st: Dictionary = payload.get("state", {})
	var before := tank.total()
	var gained := tank.fill(mat, st, amount)
	if gained <= 0:
		return 0
	if player.siphon_vfx != null:
		player.siphon_vfx.emit_debris_collect(point, mat, gained)
	if player.camera_feel != null:
		player.camera_feel.add_trauma(0.12, &"siphon", 0.25, 0.07)
		player.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, 0.0, -0.008))
	return _finish_pulse(&"toy", point, {}, {mat: gained}, maxi(before + gained - tank.total(), 0))


func _siphon_flood(point: Vector3) -> int:
	var before := tank.total()
	var units := water_units()
	var gained := tank.fill(Mat.WATER, {"temperature": player.city.world.get_ambient_temperature()}, units)
	if gained <= 0:
		return 0
	if player.siphon_vfx != null:
		player.siphon_vfx.emit_water_siphon(point, dig_radius())
	if player.camera_feel != null:
		player.camera_feel.add_trauma(0.08, &"siphon_water", 0.16, 0.10)
	return _finish_pulse(&"water", point, {}, {Mat.WATER: gained}, maxi(before + gained - tank.total(), 0))


## What a dig took goes into the tank by material; when room is short, oldest bottom layers are trimmed. Units gained.
func _store_dig(source: StringName, point: Vector3, normal: Vector3, st: Dictionary, res: Dictionary, aim_mat: int = -1) -> int:
	if not res.get("changed", false) or float(res.get("volume", 0.0)) <= 0.0:
		return 0
	_dug = true
	var removed: Dictionary = res.get("removed", {})
	if player.siphon_vfx != null:
		player.siphon_vfx.emit_carve(point, normal, removed, dig_radius())
	if player.camera_feel != null:
		player.camera_feel.add_trauma(0.13 + clampf((dig_radius() - 1.0) * 0.035, 0.0, 0.14), &"siphon", 0.34, 0.07)
		player.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, 0.0, -0.012))
	var mult := dig_yield()
	var gained := {}
	var displaced := 0
	var mats: Array = removed.keys()
	mats.sort_custom(func(a: int, b: int) -> bool:
		if a == aim_mat:
			return false
		if b == aim_mat:
			return true
		return a < b
	)
	for m: int in mats:
		var stored := tank.store(m, st, float(removed[m]) * mult)
		if int(stored.gained) > 0:
			gained[m] = int(stored.gained)
		displaced += int(stored.displaced)
	return _finish_pulse(source, point, removed, gained, displaced)


func _finish_pulse(source: StringName, point: Vector3, removed: Dictionary, gained: Dictionary, displaced: int) -> int:
	changed.emit()
	relics.emit(&"on_siphon", [{"source": source, "point": point, "removed": removed, "gained": gained, "displaced": displaced}])
	var units := 0
	for m: int in gained:
		units += int(gained[m])
	return units


func _extrude_ribbon(proj: Dictionary, target_pos: Vector3, trailing: float) -> void:
	var shot := proj.shot as Shot
	if shot.ribbon_len <= 0.0 or shot.material == Mat.WATER or shot.splash:
		return
	var spent := float(proj.ribbon_spent)
	if spent >= shot.ribbon_len:
		return
	var step := maxf(shot.radius, 0.25)
	var from: Vector3 = proj.ribbon_from
	var seg := target_pos - from
	var dist := seg.length()
	if dist < step + trailing:
		return
	var dir := seg / dist
	var city := player.city
	var stamp_r := maxf(STAMP_RADIUS, shot.radius + 0.1)
	var charged := false
	var free := bool(proj.free)
	while dist >= step + trailing and spent < shot.ribbon_len:
		from += dir * step
		dist -= step
		spent += step
		if _overlaps_player_capsule(from, shot.radius):
			continue
		if not free:
			if tank.take_any(shot_cost_for(shot.radius), shot.material, _rng) <= 0:
				spent = shot.ribbon_len
				break
			charged = true
		city.world.build_sphere(from, shot.radius, shot.material)
		city.built.mark(from, shot.radius)
		_stamp_state(from, shot.material, shot.state, stamp_r)
		_splash_toys(from, stamp_r, shot.material, shot.state)
		_maybe_charge_rubber(city, from, shot.radius, shot.material, shot.state, false)
	proj.ribbon_from = from
	proj.ribbon_spent = spent
	if charged:
		changed.emit()


## A shot landed: what it did, then the relics' on_impact.
func _on_impact(hit: Dictionary, vel: Vector3, shot: Shot, radius: float, cost: int, free: bool) -> void:
	var kind := _impact(hit, vel, shot.material, shot.state, radius, cost, shot.veneer, shot.veneer_scale, free,
		shot.splash, shot.splash_radius)
	if kind != &"":
		relics.emit(&"on_impact", [shot, {"kind": kind, "position": hit.position, "normal": hit.normal,
			"collider": hit.collider, "material": shot.material, "units": cost}])


## Triggers a steam geyser and cooling/dousing stamp where an incoming wet and hot state meet.
func _try_steam_geyser(city: CityWorld, pos: Vector3, mat: int, st: Dictionary,
		target_chem: Dictionary, target_mat: int) -> bool:
	var in_wet := mat == Mat.WATER or float(st.get(&"wetness", 0.0)) >= 0.5
	var in_oiled := mat == Mat.FUEL or float(st.get(&"oil", 0.0)) >= 0.2
	var in_hot := (not in_oiled) and (float(st.get(&"fire_strength", 0.0)) >= 0.3 \
		or float(st.get(&"temperature", 20.0)) >= 200.0)
	var t_hot := float(target_chem.get("fire_strength", 0.0)) >= 0.3 \
		or float(target_chem.get("temperature", 20.0)) >= 200.0
	var t_wet := target_mat == Mat.WATER or float(target_chem.get("wetness", 0.0)) >= 0.5
	if (in_wet and t_hot) or (in_hot and t_wet):
		Geyser.erupt(city, pos, 1.0)
		city.world.add_element_sphere(pos, 1.2, {"temperature": 100.0, "wetness": 1.0, "fire_strength": 0.0}, 0.6, 20.0)
		return true
	return false


## What a shot of `mat` does where it lands. Returns the kind of thing it hit (see Relic.on_impact), &"" for nothing.
func _impact(hit: Dictionary, vel: Vector3, mat: int, st: Dictionary, radius: float, cost: int,
		veneer: bool, veneer_scale: float, free: bool, splash := false, splash_radius := SPLASH_STAMP_RADIUS) -> StringName:
	var col: Object = hit.collider
	if col == null:
		return &""
	if col is Player:
		var p := col as Player
		p.velocity += vel.normalized() * PUSH
		_apply_chem(p.chem, mat, st)
		return &"body"

	var city := player.city
	var stamp_r := maxf(STAMP_RADIUS, radius + 0.1)
	var splash_r := maxf(stamp_r, splash_radius)
	var build_at: Vector3 = hit.position + hit.normal * (radius * 0.5)
	if col is ToyProp:
		var hit_toy := col as ToyProp
		hit_toy.receive_shot(mat, st, hit.position, hit.normal, vel, splash)
		var notify_r := splash_r if splash else stamp_r
		_splash_toys(hit.position, notify_r, mat, st, hit_toy)
		if splash or mat == Mat.WATER:
			var oil_consumed := ToyProp.shot_oil(mat, st) >= ToyProp.OIL_IGNITION \
				and ToyProp.chem_field(st, &"frost", 0.0) <= ToyProp.OIL_FROST_GEL \
				and ((hit_toy is BlazingBrazier and (hit_toy as BlazingBrazier).is_lit()) or hit_toy is SparkBoxToy)
			if not oil_consumed:
				_stamp_state(hit.position, mat, st, notify_r)
		elif not free:
			_refund(mat, st, cost)
		return &"body"
	var shot_target := ToyProp.shot_target_of(col)
	if shot_target != null:
		shot_target.call(&"receive_shot", mat, st, hit.position, hit.normal, vel, splash)
		var notify_r := splash_r if splash else stamp_r
		_splash_toys(hit.position, notify_r, mat, st, shot_target)
		if splash or mat == Mat.WATER:
			_stamp_state(hit.position, mat, st, notify_r)
		elif not free:
			_refund(mat, st, cost)
		return &"body"
	var hit_rubber := false
	if city != null and city.charged_rubber != null and float(st.get(&"charge", st.get("charge", 0.0))) >= 0.5:
		hit_rubber = Surface.read(city, col, -1, hit.position as Vector3).material == Mat.RUBBER
	if col is RigidBody3D:
		var body := col as RigidBody3D
		var frag := city.bodies.fragment_of(body)
		if frag != null:
			var frag_inside: Vector3 = hit.position - (hit.normal as Vector3) * 0.25
			_try_steam_geyser(city, hit.position, mat, st, frag.get_chemistry(frag_inside), frag.get_material(frag_inside))
		if splash:
			_stamp_state(hit.position, mat, st, splash_r)
			_splash_toys(hit.position, splash_r, mat, st)
			_maybe_charge_rubber(city, hit.position, splash_r, mat, st, hit_rubber)
			_push_rigid(body, vel)
			return &"fragment" if frag != null else &"body"
		if frag != null:
			if mat == Mat.WATER:
				_stamp_state(hit.position, mat, st, stamp_r)
				_splash_toys(hit.position, stamp_r, mat, st)
				_maybe_charge_rubber(city, hit.position, radius, mat, st, hit_rubber)
				_push_rigid(body, vel)
				return &"fragment"
			if veneer:
				_paint_veneer(city, hit, radius * sqrt(maxf(veneer_scale, 0.0)), mat, st, cost, free)
				_splash_toys(hit.position, stamp_r, mat, st)
				_maybe_charge_rubber(city, hit.position, radius, mat, st, hit_rubber)
				return &"fragment"
			if _grow_fragment(body, frag, build_at, hit.position, radius, mat, st, cost):
				_splash_toys(hit.position, stamp_r, mat, st)
				_maybe_charge_rubber(city, hit.position, radius, mat, st, hit_rubber)
			return &"fragment"
		elif mat == Mat.WATER:
			_splash_toys(hit.position, stamp_r, mat, st)
			_push_rigid(body, vel)
		return &"body"

	if col == city.world:
		var normal: Vector3 = hit.normal
		var world_inside: Vector3 = hit.position - normal * 0.25
		var target_mat := int(city.world.raycast(hit.position + normal * 0.3, -normal, 0.6).get("material", -1))
		_try_steam_geyser(city, hit.position, mat, st, city.world.get_chemistry(world_inside), target_mat)
		if splash:
			_stamp_state(hit.position, mat, st, splash_r)
			_splash_toys(hit.position, splash_r, mat, st)
			_maybe_charge_rubber(city, hit.position, splash_r, mat, st, hit_rubber)
			return &"terrain"
		if mat == Mat.WATER:
			_stamp_state(hit.position, mat, st, stamp_r)
			_splash_toys(hit.position, stamp_r, mat, st)
			_maybe_charge_rubber(city, hit.position, radius, mat, st, hit_rubber)
			return &"terrain"
		if veneer:
			_paint_veneer(city, hit, radius * sqrt(maxf(veneer_scale, 0.0)), mat, st, cost, free)
			_splash_toys(hit.position, stamp_r, mat, st)
			_maybe_charge_rubber(city, hit.position, radius, mat, st, hit_rubber)
			return &"terrain"
		if _overlaps_player_capsule(build_at, radius):
			_refund(mat, st, cost)
			return &"terrain"
		city.world.build_sphere(build_at, radius, mat)
		city.built.mark(build_at, radius)
		_stamp_state(hit.position, mat, st, stamp_r)
		_splash_toys(hit.position, stamp_r, mat, st)
		_maybe_charge_rubber(city, hit.position, radius, mat, st, hit_rubber)
		return &"terrain"
	return &""


func _paint_veneer(city: CityWorld, hit: Dictionary, paint_r: float, mat: int, st: Dictionary,
		cost: int, free: bool) -> void:
	var painted := Nozzles.paint_surface(city, hit, paint_r, mat, st, _stamp_state)
	if not free and painted > 0.0:
		var extra := maxi(maxi(ceili(painted / UNIT_VOLUME), 1) - cost, 0)
		if extra > 0 and tank.take_any(extra, mat, _rng) > 0:
			changed.emit()


## A shot met the sea: what it does there, then the relics' on_impact.
func _on_flood_impact(point: Vector3, shot: Shot, cost: int, _free: bool) -> void:
	_flood_impact(point, shot.material, shot.state, shot.radius, cost, shot.veneer, shot.sinks, shot.splash,
		shot.splash_radius)
	relics.emit(&"on_impact", [shot, {"kind": &"water", "position": point, "normal": Vector3.UP, "collider": null,
		"material": shot.material, "units": cost}])


func _flood_impact(point: Vector3, mat: int, st: Dictionary, radius: float, cost: int, veneer: bool, sinks := false,
		splash := false, splash_radius := SPLASH_STAMP_RADIUS) -> void:
	player.city.hazards.add(point, mat, st) # liquids leave a zone; anything burning lights a slick
	var stamp_r := maxf(STAMP_RADIUS, radius + 0.1)
	_splash_toys(point, maxf(stamp_r, splash_radius) if splash else stamp_r, mat, st)
	var frosted := float(st.get(&"frost", 0.0)) >= 0.3
	var in_oiled := mat == Mat.FUEL or float(st.get(&"oil", 0.0)) >= 0.2
	var in_hot := (not in_oiled) and (float(st.get(&"fire_strength", 0.0)) >= 0.3 \
		or float(st.get(&"temperature", 20.0)) >= 200.0)
	if splash:
		if in_hot and player.city.hazards.at(point).oil < 0.2:
			Geyser.erupt(player.city, point, 1.0)
		if frosted:
			player.city.sea_ice.crust(point)
		return
	if veneer or mat == Mat.WATER or mat == Mat.FUEL: # liquids leave only their surface zone; every solid voxel can form a body
		if in_hot and player.city.hazards.at(point).oil < 0.2:
			Geyser.erupt(player.city, point, 1.0)
		if frosted:
			player.city.sea_ice.crust(point)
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
		if frosted:
			player.city.sea_ice.crust(point)
		return
	if sinks:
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
	if frosted:
		player.city.sea_ice.crust(point)


func _grow_fragment(body: RigidBody3D, frag: VoxelFragment, build_at: Vector3, stamp_at: Vector3,
		radius: float, mat: int, st: Dictionary, cost: int) -> bool:
	if _overlaps_player_capsule(build_at, radius):
		_refund(mat, st, cost)
		return false
	if frag.get_volume() >= MAX_RAFT_VOLUME:
		_refund(mat, st, cost)
		return false
	var res := frag.build_sphere(build_at, radius, mat)
	if res.get("changed", false):
		_record_build(body, frag, build_at, radius)
		_stamp_state(stamp_at, mat, st, maxf(STAMP_RADIUS, radius + 0.1))
		return true
	_refund(mat, st, cost)
	return false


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


func _splash_toys(at: Vector3, radius: float, mat: int, st: Dictionary, exclude: Object = null) -> void:
	if player == null or not player.is_inside_tree():
		return
	var w3d := player.get_world_3d()
	if w3d == null:
		return
	ToyProp.splash_in_radius(w3d.direct_space_state, at, radius, mat, st, exclude)


func _maybe_charge_rubber(city: CityWorld, at: Vector3, radius: float, mat: int, st: Dictionary, hit_rubber: bool) -> void:
	if city == null or city.charged_rubber == null:
		return
	if not (hit_rubber or mat == Mat.RUBBER):
		return
	if float(st.get(&"charge", st.get("charge", 0.0))) >= 0.5:
		city.charged_rubber.charge(at, maxf(radius, 0.5))


func _try_fire_spray() -> void:
	if _spray_cd > 0.0:
		return
	if spray_once():
		_spray_cd = _last_cooldown


func _apply_spray_feel(shot: Shot, scale := 1.0) -> void:
	if player == null or player.camera_feel == null:
		return
	var power := clampf((shot.recoil / 0.6) * 0.55 + (shot.radius / 0.75) * 0.45, 0.5, 3.2)
	player.camera_feel.add_trauma(clampf((0.10 + 0.10 * power) * scale, 0.04, 0.46),
		&"spray", clampf(0.28 + 0.12 * power, 0.28, 0.68), 0.05)
	var k := clampf((power - 0.5) / 2.7, 0.0, 1.0)
	var z := lerpf(0.015, 0.055, k) * scale
	var pitch := deg_to_rad(lerpf(0.5, 2.8, k)) * scale
	var roll_sign := 1.0 if randf() < 0.5 else -1.0
	var roll := roll_sign * deg_to_rad(randf_range(0.4, 1.4)) * scale
	player.camera_feel.add_kick(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0.0, 0.0, z), Vector3(pitch, 0.0, roll))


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
			# The hull gets the sprayer's recoil as a velocity change, not the rider's 80 kg impulse: a modest Foam or
			# Timber raft both cruise at the design sea-water speed instead of the heavy timber wreck barely moving.
			body.apply_central_impulse(recoil_vec * body.mass)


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
	for hit in Geyser.rigid_hits(space, q, false):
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
	if mat == Mat.WATER or absf(temp - ambient_temp) > 0.5:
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
