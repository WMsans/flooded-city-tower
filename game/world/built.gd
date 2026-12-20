class_name Built
extends Node
## Run-scoped 1 m cell hash of terrain voxels placed by the player's sprayer.

var _cells: Dictionary = {}


## Marks every 1 m cell overlapping the sphere centered at `at` with `radius`.
func mark(at: Vector3, radius: float) -> void:
	var r := maxf(radius, 0.0)
	var r_sq := r * r
	var lo := Vector3i(floori(at.x - r), floori(at.y - r), floori(at.z - r))
	var hi := Vector3i(floori(at.x + r), floori(at.y + r), floori(at.z + r))
	for x in range(lo.x, hi.x + 1):
		var dx := maxf(maxf(float(x) - at.x, at.x - float(x + 1)), 0.0)
		for y in range(lo.y, hi.y + 1):
			var dy := maxf(maxf(float(y) - at.y, at.y - float(y + 1)), 0.0)
			for z in range(lo.z, hi.z + 1):
				var dz := maxf(maxf(float(z) - at.z, at.z - float(z + 1)), 0.0)
				if dx * dx + dy * dy + dz * dz <= r_sq:
					_cells[Vector3i(x, y, z)] = true


## Whether the 1 m cell containing `at` was marked as player-built.
func has(at: Vector3) -> bool:
	return _cells.has(Vector3i(floori(at.x), floori(at.y), floori(at.z)))


## Empties all recorded built cells.
func clear() -> void:
	_cells.clear()


func _exit_tree() -> void:
	clear()
