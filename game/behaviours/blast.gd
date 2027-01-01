class_name Blast
extends Node
## What an explosion does to players: chips health, launches them up and away by radius and distance, and emits bounced.

const CHIP := 5.0 ## HP taken by a blast within reach
const REACH_SCALE := 1.5 ## reach = radius * REACH_SCALE
const CORE_FRAC := 0.25 ## inner core where launch stays at full strength before falling off to MIN_FALLOFF
const MIN_FALLOFF := 0.3
const HORIZ_BIAS := 0.35 ## outward horizontal share relative to upward lift when blast is at or below top height
const BODY_HEIGHT := 1.8 ## player capsule height; blasts above feet + BODY_HEIGHT are strictly overhead
const RELIC_REACH := 10.0 ## m: a player's blast relics affect an explosion this close to them

@export var city: CityWorld


func _ready() -> void:
	if city == null:
		city = get_parent() as CityWorld
	if city == null:
		return
	if city.is_node_ready():
		_connect_world()
	else:
		city.ready.connect(_connect_world, CONNECT_ONE_SHOT)


func _connect_world() -> void:
	if is_instance_valid(city.world) and not city.world.exploded.is_connected(_on_exploded):
		city.world.exploded.connect(_on_exploded)


## Vertical launch speed (m/s) at full falloff for a blast of `radius` metres:
## 2.5 m -> sqrt(2*24*10) = 21.9 m/s (~10 m apex), 4.0 m -> 30.5 m/s (~19.4 m apex),
## 5.5 m -> 34.6 m/s (~25.0 m apex); linear between.
static func launch_speed(radius: float) -> float:
	var thin := sqrt(2.0 * 24.0 * 10.0)
	if radius <= 2.5:
		return thin
	if radius <= 4.0:
		return lerpf(thin, 30.5, (radius - 2.5) / 1.5)
	if radius <= 5.5:
		return lerpf(30.5, 34.6, (radius - 4.0) / 1.5)
	return 34.6


func _on_exploded(center: Vector3, radius: float, _result: Dictionary) -> void:
	if not is_instance_valid(city) or radius <= 0.0:
		return
	var r := radius * _radius_scale(center)
	CameraFeel.shake_at(city.get_tree(), center, maxf(r * 6.0, 28.0), clampf(0.55 + r * 0.08, 0.55, 1.0), 0.045, &"blast")
	var reach := r * REACH_SCALE
	for node in city.get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.state == Player.DEAD or (p.city != null and p.city != city):
			continue
		var d := _distance_to_body(p, center)
		if d > reach:
			continue
		_apply_to_player(p, center, r, reach, d)


func _apply_to_player(p: Player, center: Vector3, radius: float, reach: float, d: float) -> void:
	p.hurt(CHIP, Wounds.BURN)
	if p.state == Player.DEAD:
		return
	var core := radius * CORE_FRAC
	var span := maxf(reach - core, 0.001)
	var falloff := clampf(1.0 - maxf(d - core, 0.0) / span, MIN_FALLOFF, 1.0)
	var speed := launch_speed(radius) * falloff * _impulse_scale(center, p)
	var away := _launch_dir(p, center)
	p.release_climb()
	p.velocity += away * speed
	p.bounced.emit(&"blast")


## Distance from `center` to the player's vertical capsule segment [feet, top].
static func _distance_to_body(p: Player, center: Vector3) -> float:
	var feet := p.global_position
	var closest_y := clampf(center.y, feet.y, feet.y + BODY_HEIGHT)
	return Vector3(feet.x, closest_y, feet.z).distance_to(center)


## Outward direction biased upward unless the blast is strictly overhead (above feet + BODY_HEIGHT).
static func _launch_dir(p: Player, center: Vector3) -> Vector3:
	var diff := p.global_position - center
	var horiz := Vector3(diff.x, 0.0, diff.z)
	if diff.y >= -BODY_HEIGHT:
		if horiz.length_squared() > 0.0025:
			return (horiz.normalized() * HORIZ_BIAS + Vector3.UP).normalized()
		return Vector3.UP
	return diff.normalized()


## Hook for relics (e.g. Blast-Core) multiplying blast radius around `center`.
func _radius_scale(center: Vector3) -> float:
	return _relic_mult(center, Stats.BLAST_RADIUS)


## Hook for relics (e.g. Blast-Core) multiplying blast launch speed for `p`.
func _impulse_scale(center: Vector3, _p: Player) -> float:
	return _relic_mult(center, Stats.BLAST_IMPULSE)


func _relic_mult(center: Vector3, stat: StringName) -> float:
	var mult := 1.0
	if not is_instance_valid(city):
		return mult
	for node in city.get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or p.sprayer == null or (p.city != null and p.city != city):
			continue
		if p.global_position.distance_to(center) > RELIC_REACH:
			continue
		mult = maxf(mult, p.sprayer.relics.modify(stat, 1.0))
	return mult
