class_name Sight
extends Node
## What mutants can see through: smoke off fires and dust (Haze) block a line of sight. Fires near players smoke.

const EVERY := 0.5
const NEAR := 30.0 ## metres round a player whose fires smoke
const SMOKE := 1.5 ## radius of a puff, over a burning point
const LASTS := 1.0

static var reach := INF ## metres anything is seen: a fog front shortens it

var city: CityWorld
var _clock := 0.0


static func blocked(from: Vector3, to: Vector3) -> bool:
	return from.distance_to(to) > reach or Haze.blocks(from, to)


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock > 0.0:
		return
	_clock = EVERY
	for p in get_tree().get_nodes_in_group(&"player"):
		var at := (p as Node3D).global_position
		for b: Vector3 in city.world.get_burning_points(AABB(at - Vector3.ONE * NEAR, Vector3.ONE * NEAR * 2.0), 16):
			Haze.add(b + Vector3.UP * SMOKE, SMOKE, LASTS + EVERY)
