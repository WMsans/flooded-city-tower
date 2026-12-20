class_name AirbrakeSiphonRelic
extends Relic
## Holding Siphon airborne slows descent hyperbolically and nudges upward near a wall.


const WALL_NUDGE := 2.0 ## m/s2 upward acceleration while carving a wall


func id() -> StringName:
	return &"airbrake_siphon"


func title() -> String:
	return "Airbrake Siphon"


func blurb() -> String:
	return "Siphoning mid-air brakes your fall."


func on_air_tick(dt: float) -> void:
	if sprayer == null or sprayer.player == null or not sprayer.siphoning:
		return
	var player := sprayer.player
	if player.velocity.y < 0.0:
		var reduction := 1.0 - 1.0 / (1.0 + 0.55 * stacks)
		player.velocity.y = minf(player.velocity.y + Player.GRAVITY * reduction * dt, 0.0)
	if _carving_wall(player):
		player.velocity.y += WALL_NUDGE * dt


func _carving_wall(player: Player) -> bool:
	if player.city == null or player.camera == null:
		return false
	var from := player.camera.global_position
	var dir := -player.camera.global_basis.z
	var hit := player.city.world.raycast(from, dir, sprayer.reach())
	if hit.is_empty():
		return false
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	return normal.y < 0.75


func tier() -> StringName:
	return &"uncommon"
