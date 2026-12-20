class_name MagneticBoreRelic
extends Relic
## Every siphon pulse yanks loose shards, small fragments and relic pickups toward the nozzle.


const BASE_REACH := 6.0
const REACH_STEP := 3.0
const SMALL_FRAGMENT_VOLUME := 2.0 ## m3
const YANK_SPEED := 8.0 ## m/s impulse given to a pulled body
const PICKUP_PULL := 120.0 ## m/s2 acceleration given to a pulled pickup


func id() -> StringName:
	return &"magnetic_bore"


func title() -> String:
	return "Magnetic Bore"


func blurb() -> String:
	return "Siphoning yanks nearby shards and relics in."


func on_siphon(_pulse: Dictionary) -> void:
	if sprayer == null or sprayer.player == null or sprayer.player.city == null:
		return
	var player := sprayer.player
	var city := player.city
	var nozzle := player.camera.global_position if player.camera != null else player.global_position + Vector3.UP * Player.CHEST
	var reach := BASE_REACH + REACH_STEP * float(stacks - 1)
	for child in city.debris.get_children():
		var shard := child as RigidBody3D
		if shard != null and shard.has_meta(&"terrain_piece"):
			_yank(shard, nozzle, reach)
	for body in city.bodies.all():
		var frag := city.bodies.fragment_of(body)
		if frag != null and frag.get_volume() <= SMALL_FRAGMENT_VOLUME:
			_yank(body, nozzle, reach)
	for node in player.get_tree().get_nodes_in_group(&"pickup"):
		var pickup := node as Pickup
		if pickup == null or pickup.is_queued_for_deletion():
			continue
		var to := nozzle - pickup.global_position
		var d := to.length()
		if d > 0.001 and d <= reach:
			pickup.pull += to / d * PICKUP_PULL


func _yank(body: RigidBody3D, nozzle: Vector3, reach: float) -> void:
	if body.freeze or body.is_queued_for_deletion():
		return
	var to := nozzle - body.global_position
	var d := to.length()
	if d <= 0.001 or d > reach:
		return
	body.sleeping = false
	body.apply_central_impulse(to / d * minf(body.mass, 40.0) * YANK_SPEED)


func tier() -> StringName:
	return &"uncommon"
