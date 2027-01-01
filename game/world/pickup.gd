class_name Pickup
extends Area3D
## One relic chest lying in the city (visible or buried inside diggable SDF terrain):
## CLOSED -> interact once uncovered to spring the lid open and pop out the relic emblem + Title/Blurb;
## OPEN   -> interact again to claim (or walk away to leave a Chaotic bargain);
## EMPTY  -> stays open in the world as a looted prop, ignored by interact/magnets/locator.

enum State { CLOSED, OPEN, EMPTY }

const PULL_DAMP := 4.0 ## 1/s drag on magnetic pull speed
const MAX_PULL_SPEED := 12.0 ## m/s cap on magnetic pull speed
const WALL_RADIUS := 0.42 ## horizontal clearance radius when sliding under magnetic pull
const HAZARD_HIT_LAYER := 32 ## Layer 6, bit 32: anchored WorldHazard grate frames
const FLOOR_CLEARANCE := 0.02 ## flush resting clearance on top of ground
const GRAVITY := 24.0 ## m/s^2 fall acceleration when unsupported
const COVER_CHECK_INTERVAL := 0.15 ## s between voxel lid-clearance checks for buried chests
const TERRAIN_CHECK_INTERVAL := 0.15 ## s between streamed-collision readiness checks while unsupported
const LOOK_RANGE := 6.0 ## m from the local camera the open-chest description appears
const CLOSE_LOOK_RANGE := 2.6 ## m within which the viewing cone widens for close-up inspection
const LOOK_ANGLE_FAR := deg_to_rad(22.0) ## aiming cone at LOOK_RANGE
const LOOK_ANGLE_NEAR := deg_to_rad(45.0) ## widened cone at pickup distance
const OPEN_LABEL_OFFSET := 0.30 ## m above _emblem_pop_y where the bottom-aligned Title + Blurb begins
const LID_SPRING_K := 260.0
const LID_SPRING_D := 16.0

var what: StringName = &"relic"
var value: Variant ## the relic's id
var pull := Vector3.ZERO ## m/s^2 acceleration applied this physics frame by magnets
var buried := false
var lock_mode := 0 ## 0=OPEN_AIR, 1=BURIED_MOUND, 2=ENCASED_VISIBLE
var plan_idx := -1
var site_id: StringName = &""
var chest_yaw := 0.0
var chest_tilt := Vector2.ZERO
var city: CityWorld
var state: State = State.CLOSED

var _velocity := Vector3.ZERO
var _covered := false
var _uncovered := false
var _cover_clock := 0.0
var _terrain_clock := 0.0
var _terrain_loaded := true
var _wall_sphere := SphereShape3D.new()
var _wall_query := PhysicsShapeQueryParameters3D.new()
@onready var _label: Label3D = $Label
@onready var _pose: Node3D = $Pose
@onready var _emblem: MeshInstance3D = $RelicEmblem
@onready var _solid_shape: CollisionShape3D = $Pose/SolidBody/Collider
var _lid_hinge: Node3D
var _lock: Node3D
var _loot: Node3D
var _glint: GPUParticles3D
var _lid_angle := 0.0
var _lid_vel := 0.0
var _lid_target := 0.0
var _open_angle := ChestVisual.OPEN_ANGLE
var _emblem_rest_y := 0.45
var _emblem_pop_y := 1.15
var _emblem_progress := 0.0
var _clock := 0.0
var _title := ""
var _blurb := ""
var _color := Color.WHITE


func _ready() -> void:
	add_to_group(&"pickup")
	var relic := Relics.make(value)
	_color = relic.color() if relic != null else Color.WHITE
	if relic != null:
		_title = relic.title()
		_blurb = relic.blurb()

	_pose.rotation = Vector3(chest_tilt.x, chest_yaw, chest_tilt.y)

	var visual := ChestVisual.build(relic)
	_pose.add_child(visual)
	_lid_hinge = visual.lid_hinge
	for animated: Node3D in [_lid_hinge, _emblem]: # turned and bobbed every rendered frame
		if animated != null:
			animated.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_lock = visual.lock
	_loot = visual.loot
	_glint = visual.glint
	_open_angle = ChestVisual.OPEN_ANGLE
	_emblem_rest_y = visual.emblem_rest_y
	_emblem_pop_y = visual.emblem_pop_y

	var box := _solid_shape.shape as BoxShape3D
	if box != null:
		box.size = visual.collider_size
		_solid_shape.position = Vector3(0.0, box.size.y * 0.5, 0.0)

	_emblem.position = Vector3(0.0, _emblem_rest_y, 0.0)
	var emblem_mat := _emblem.material_override as StandardMaterial3D
	if emblem_mat != null:
		var tinted := emblem_mat.duplicate() as StandardMaterial3D
		tinted.albedo_color = _color
		tinted.emission = _color
		_emblem.material_override = tinted

	_wall_sphere.radius = WALL_RADIUS
	_wall_query.shape = _wall_sphere
	_wall_query.collision_mask = 1 | HAZARD_HIT_LAYER
	_update_covered()


func is_covered() -> bool:
	return _covered


func can_interact() -> bool:
	return state == State.OPEN or (state == State.CLOSED and not _covered)


## Two-step chest flow: CLOSED (uncovered) -> OPEN (lid springs open, relic pops up); OPEN -> claims relic & stays EMPTY.
func interact(p: Player) -> void:
	if state == State.CLOSED:
		if _covered:
			return
		_open_chest()
	elif state == State.OPEN:
		take(p)


func _open_chest() -> void:
	state = State.OPEN
	_lid_target = _open_angle
	_emblem_progress = 0.0
	if _lock != null:
		_lock.visible = false
	if _loot != null:
		_loot.visible = true
	if _emblem != null:
		_emblem.visible = true
		_emblem.position = Vector3(0.0, _emblem_rest_y, 0.0)
	if _glint != null:
		_glint.emitting = false
	if city != null and city.pickups != null:
		if site_id != &"":
			city.pickups.mark_opened_id(site_id)
		if plan_idx >= 0:
			city.pickups.mark_opened(plan_idx)


## Gives `p` what this holds, hides the floating relic, and leaves the opened chest in the world.
func take(p: Player) -> void:
	p.sprayer.relics.add(value)
	state = State.EMPTY
	if _emblem != null:
		_emblem.visible = false
	if _label != null:
		_label.visible = false
	if _glint != null:
		_glint.emitting = false
	remove_from_group(&"pickup")


func _update_covered() -> void:
	if not (buried or lock_mode == 2) or state != State.CLOSED or city == null or city.world == null:
		_set_covered(false)
		return
	var base := global_position
	var top_solid := city.world.get_density(base + Vector3(0.0, 0.95, 0.0)) >= 0.5
	if _uncovered:
		# Once dug free, never re-lock from side walls or ledges; only re-cover if voxels are sprayed directly over the lid.
		_set_covered(top_solid and city.world.get_density(base + Vector3(0.0, 0.65, 0.0)) >= 0.5)
		return
	var upper_solid := 0
	for offset: Vector3 in [
		Vector3(0.0, 0.65, 0.0),
		Vector3(0.40, 0.60, 0.0),
		Vector3(-0.40, 0.60, 0.0),
		Vector3(0.0, 0.60, 0.40),
		Vector3(0.0, 0.60, -0.40),
	]:
		if city.world.get_density(base + offset) >= 0.5:
			upper_solid += 1
	var now_covered := top_solid or upper_solid >= 2
	if not now_covered:
		_uncovered = true
	_set_covered(now_covered)


func _set_covered(v: bool) -> void:
	_covered = v
	if _solid_shape != null:
		_solid_shape.disabled = _covered
	if _glint != null:
		_glint.emitting = not _covered and state == State.CLOSED and _glint.visible


func _supported() -> bool:
	var world3d := get_world_3d()
	if world3d == null or world3d.direct_space_state == null:
		return true
	var from := global_position + Vector3.UP * 0.25
	var to := global_position - Vector3.UP * 0.18
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	return not world3d.direct_space_state.intersect_ray(q).is_empty()


## Chunk collision only streams in near the player, so a chest left behind has no collider under it.
func _terrain_ready() -> bool:
	if city == null or city.world == null:
		return true
	var at := global_position
	return city.world.is_area_ready(AABB(at - Vector3(0.6, 0.6, 0.6), Vector3(1.2, 1.2, 1.2)), true)


func _update_label() -> void:
	if _label == null:
		return
	if state != State.OPEN:
		_label.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_label.visible = false
		return
	var from := cam.global_position
	var to := global_position + Vector3.UP * _emblem_pop_y
	var distance := from.distance_to(to)
	if distance > LOOK_RANGE:
		_label.visible = false
		return
	var forward := -cam.global_transform.basis.z.normalized()
	var dir := (to - from) / distance if distance > 0.001 else forward
	var angle := acos(clampf(forward.dot(dir), -1.0, 1.0))
	var close_t := clampf((distance - CLOSE_LOOK_RANGE) / maxf(LOOK_RANGE - CLOSE_LOOK_RANGE, 0.1), 0.0, 1.0)
	var max_angle := lerpf(LOOK_ANGLE_NEAR, LOOK_ANGLE_FAR, close_t)
	if angle > max_angle:
		_label.visible = false
		return
	_label.modulate = _color
	_label.position.y = _emblem_pop_y + OPEN_LABEL_OFFSET
	var text := "%s\n%s" % [_title, _blurb]
	if _label.text != text:
		_label.text = text
	_label.visible = true


func _process(dt: float) -> void:
	_clock += dt
	if _lid_hinge != null and (absf(_lid_angle - _lid_target) > 0.002 or absf(_lid_vel) > 0.002):
		var step_dt := minf(dt, 0.05)
		var acc := (_lid_target - _lid_angle) * LID_SPRING_K - _lid_vel * LID_SPRING_D
		_lid_vel += acc * step_dt
		_lid_angle += _lid_vel * step_dt
		_lid_hinge.rotation.x = _lid_angle
	if state == State.OPEN and _emblem != null and _emblem.visible:
		_emblem_progress = minf(_emblem_progress + dt * 3.4, 1.0)
		var ease_out := 1.0 - pow(1.0 - _emblem_progress, 3.0)
		var base_y := lerpf(_emblem_rest_y, _emblem_pop_y, ease_out)
		_emblem.position.y = base_y + sin(_clock * 2.1) * 0.07 * ease_out
		_emblem.rotation.y += dt * 1.1


func _physics_process(dt: float) -> void:
	if (buried or lock_mode == 2) and state == State.CLOSED:
		_cover_clock += dt
		if _cover_clock >= COVER_CHECK_INTERVAL:
			_cover_clock = 0.0
			_update_covered()
	_update_label()
	if _covered:
		pull = Vector3.ZERO
		_velocity = Vector3.ZERO
		return
	var on_ground := _supported()
	if not on_ground:
		_terrain_clock -= dt
		if _terrain_clock <= 0.0:
			_terrain_clock = TERRAIN_CHECK_INTERVAL
			_terrain_loaded = _terrain_ready()
		if not _terrain_loaded:
			# Unloaded ground reads as unsupported: hold the chest in place until collision streams back.
			pull = Vector3.ZERO
			_velocity = Vector3.ZERO
			return
		_velocity.y -= GRAVITY * dt
	else:
		_terrain_clock = 0.0
		_terrain_loaded = true
	if pull == Vector3.ZERO and _velocity == Vector3.ZERO:
		return
	_velocity += pull * dt
	pull = Vector3.ZERO
	_velocity *= exp(-PULL_DAMP * dt)
	var speed := _velocity.length()
	if speed > MAX_PULL_SPEED:
		_velocity = _velocity / speed * MAX_PULL_SPEED
		speed = MAX_PULL_SPEED
	if speed < 0.01:
		_velocity = Vector3.ZERO
		return
	var step := _velocity * dt
	if step.length_squared() < 1e-10:
		return
	var world3d := get_world_3d()
	if world3d == null:
		global_position += step
		return
	var space := world3d.direct_space_state
	var move_mask := 1 | HAZARD_HIT_LAYER
	var pos := global_position
	var rem := step
	for _pass in 2:
		if rem.length_squared() < 1e-10:
			break
		var dir := rem.normalized()
		if dir.y < -0.7:
			var origin := pos + Vector3.UP * 0.25
			var q := PhysicsRayQueryParameters3D.create(origin, origin + rem + dir * FLOOR_CLEARANCE, move_mask)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				pos += rem
				break
			var n := (hit.normal as Vector3).normalized()
			var hit_pos := (hit.position as Vector3) - Vector3.UP * 0.25
			var into_step := rem.dot(n)
			if into_step < 0.0:
				var perp := (pos - hit_pos).dot(n)
				var frac := clampf(maxf(perp - FLOOR_CLEARANCE, 0.0) / -into_step, 0.0, 1.0)
				pos += rem * frac
				rem = rem * (1.0 - frac)
				var post_perp := (pos - hit_pos).dot(n)
				if post_perp < FLOOR_CLEARANCE:
					pos += n * (FLOOR_CLEARANCE - post_perp)
				rem -= n * rem.dot(n)
			else:
				pos += rem
				rem = Vector3.ZERO
			var into := _velocity.dot(n)
			if into < 0.0:
				_velocity -= n * into
		else:
			var origin := pos + Vector3.UP * (WALL_RADIUS + 0.05)
			_wall_query.transform = Transform3D(Basis(), origin)
			_wall_query.motion = rem
			var fracs := space.cast_motion(_wall_query)
			if fracs.size() < 2 or float(fracs[0]) >= 1.0:
				# Godot Physics returns [1.0, 1.0] from cast_motion when the sphere starts overlapping
				# a concave mesh corner (e.g. a 0.40 m peek-slot edge). Verify the destination is clear
				# before advancing so a Magnet-pulled chest never tunnels through narrow steel slots.
				_wall_query.transform = Transform3D(Basis(), origin + rem)
				_wall_query.motion = Vector3.ZERO
				if space.intersect_shape(_wall_query, 1).is_empty():
					pos += rem
					break
				var rest := space.get_rest_info(_wall_query)
				if rest.is_empty():
					_velocity = Vector3.ZERO
					break
				var rn := (rest.normal as Vector3).normalized()
				var into_r := _velocity.dot(rn)
				if into_r < 0.0:
					_velocity -= rn * into_r
				rem -= rn * rem.dot(rn)
				continue
			var safe := float(fracs[0])
			var unsafe := float(fracs[1])
			_wall_query.transform = Transform3D(Basis(), origin + rem * unsafe)
			_wall_query.motion = Vector3.ZERO
			var info := space.get_rest_info(_wall_query)
			if info.is_empty():
				pos += rem * safe
				break
			var n := (info.normal as Vector3).normalized()
			pos += rem * safe
			rem *= 1.0 - safe
			rem -= n * rem.dot(n)
			var into := _velocity.dot(n)
			if into < 0.0:
				_velocity -= n * into
	global_position = pos
