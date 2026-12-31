class_name IceCoreToy
extends CryoTankToy
## Carryable glacial ice-core landmark with unlimited frosty snow scoops. Replaces the old voxel cryo-vault on
## Fractured Seawalls: shields players outdoors through Heatwave flares, survives blasts and impacts, floats
## indefinitely as a living iceberg, and freezes cracked-ice SeaIce floes in open floodwater.

const FLOE_COOLDOWN := 4.0 ## seconds between open-water sea-ice floe spawns
const FLOE_CHECK_RADIUS := 2.4 ## m horizontal clearance checked against existing SeaIce crusts
const FLOE_MIN_DEPTH := 0.15 ## m minimum flood submersion before freezing a floe


func _on_floating(depth: float, _dt: float) -> void:
	if depth <= FLOE_MIN_DEPTH or _ice_cd > 0.0:
		return
	if not is_instance_valid(city) or not is_instance_valid(city.sea_ice):
		return
	if city.sea_ice.has_crust_near(global_position, FLOE_CHECK_RADIUS):
		return
	var slab := city.sea_ice.crust(global_position, [get_rid()])
	if slab != null:
		_ice_cd = FLOE_COOLDOWN
