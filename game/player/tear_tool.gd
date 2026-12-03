class_name TearTool
extends Node
## Pulls pieces out of the city: a slab (2 x 2 x 0.5 m) or a ball (1 m radius), as a live part. Harder material takes
## longer to pull. On a part that is already loose it cuts instead. An ability of the player, not a slot.

const POWER := 5
const REACH := 4.0
const SLAB := Vector3(1.0, 1.0, 0.25) ## half extents, thin along the surface's normal

var player: Player
var _aim := {}
var _held := 0.0


func _ready() -> void:
	player = get_parent() as Player


## Seconds a material takes to pull, or -1 for what cannot be pulled.
static func pull_seconds(material: int) -> float:
	var h: int = Mat.set_().materials[material].hardness if material >= 0 else 0
	if h > POWER:
		return -1.0
	return 2.0 if h >= 5 else (1.0 if h >= 3 else 0.3)


## Tears a slab or ball at `at` on a surface facing `normal`, or cuts the part there. The new part, or null.
func pull(at: Vector3, normal: Vector3, slab: bool) -> RigidBody3D:
	var city := player.city
	var ray := PhysicsRayQueryParameters3D.create(at + normal * 0.3, at - normal * 0.5)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.collider is RigidBody3D:
		var part := city.bonds.part_from_hit(hit.collider, hit.shape)
		var f := city.bridge.fragment_of(part) if part else null
		if f:
			f.dig_box(_slab_xf(hit.position, normal), SLAB, POWER) # a cut: what falls away becomes its own part
		return null
	var vox := city.world.raycast(at + normal * 0.5, -normal, 1.5)
	if vox.is_empty() or pull_seconds(vox.material) < 0.0:
		return null
	if slab:
		return city.bridge.tear_box(_slab_xf(vox.position, normal), SLAB, POWER)
	var center: Vector3 = vox.position - normal * 0.3
	var ball := city.bridge.tear_sphere(center, 1.0, POWER)
	if ball:
		city.world.dig_sphere(center, 1.25, POWER) # a wider hole: a ball seated flush in its own socket cannot be pulled out
	return ball


func _slab_xf(at: Vector3, normal: Vector3) -> Transform3D:
	var n := normal.normalized()
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(-n, up), at - n * SLAB.z)


## Held use_tool pulls at the crosshair once the material's time has passed; sprint held asks for a ball.
func _physics_process(dt: float) -> void:
	if not player.is_local or not player.active or player.backpack.active_is(&"bucket"):
		return
	if not Input.is_action_pressed(&"use_tool"):
		_held = 0.0
		return
	var cam := player.camera
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * REACH)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		_held = 0.0
		return
	var vox := player.city.world.raycast(hit.position + hit.normal * 0.3, -hit.normal, 0.6)
	var need := pull_seconds(vox.material) if not vox.is_empty() else 0.3
	_held += dt
	if need >= 0.0 and _held >= need:
		_held = -10.0 # once per press
		pull(hit.position, hit.normal, not Input.is_action_pressed(&"sprint"))
