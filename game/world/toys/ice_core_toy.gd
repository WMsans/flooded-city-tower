class_name IceCoreToy
extends CryoTankToy
## Carryable glacial ice-core landmark with unlimited frosty snow scoops. Replaces the old voxel cryo-vault on
## Fractured Seawalls: shields players outdoors through Heatwave flares, survives blasts and impacts, floats
## indefinitely as a living iceberg, and freezes cracked-ice SeaIce floes in open floodwater.

const FLOE_COOLDOWN := 4.0 ## seconds between open-water sea-ice floe spawns
const FLOE_RETRY_COOLDOWN := 1.0 ## seconds before retrying if Bodies cap or clearance blocks crust()
const FLOE_CHECK_RADIUS := 2.4 ## m horizontal clearance checked against existing SeaIce crusts
const FLOE_MIN_DEPTH := 0.15 ## m minimum flood submersion before freezing a floe


func _on_floating(depth: float, _dt: float) -> void:
	if depth <= FLOE_MIN_DEPTH or _ice_cd > 0.0:
		return
	if not is_instance_valid(city) or not is_instance_valid(city.sea_ice) or not is_instance_valid(city.flood):
		return
	if city.sea_ice.has_crust_near(global_position, FLOE_CHECK_RADIUS):
		return
	var slab := city.sea_ice.crust(global_position, [get_rid()])
	if slab == null:
		_ice_cd = FLOE_RETRY_COOLDOWN
		return
	global_basis = Basis(Vector3.UP, global_rotation.y)
	angular_velocity = Vector3.ZERO
	global_position = Vector3(slab.global_position.x, city.flood.level + SeaIce.HALF_THICK + 0.12, slab.global_position.z)
	linear_velocity.y = maxf(linear_velocity.y, 0.0)
	_ice_cd = FLOE_COOLDOWN
