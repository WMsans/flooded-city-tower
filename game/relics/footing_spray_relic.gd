class_name FootingSprayRelic
extends Relic
## Spraying a solid within 4 m restores a burst of climbing grip.

const RANGE := 4.0


func id() -> StringName:
	return &"footing_spray"


func title() -> String:
	return "Footing Spray"


func blurb() -> String:
	return "Spraying nearby refills climbing grip."


func on_impact(_shot: Shot, hit: Dictionary) -> void:
	if sprayer == null or sprayer.player == null or hit.get("kind", &"") == &"water":
		return
	var player := sprayer.player
	var from := player.camera.global_position if player.camera != null else player.global_position + Vector3.UP * Player.CHEST
	if (hit.get("position", Vector3.ZERO) as Vector3).distance_to(from) > RANGE:
		return
	var burst := minf(0.40 + 0.30 * float(stacks - 1), 1.0)
	player.grip = minf(player.grip + burst * Player.GRIP, Player.GRIP)
