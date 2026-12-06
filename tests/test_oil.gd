# tests/run.sh oil
# Oil chemistry in the game: drum splatter on blast, oil-capable bucket, oiled surfaces/bodies, grip loss, and wind vapour.
extends TestLib

const BUCKET := preload("res://game/items/bucket.tscn")


func _run() -> void:
	var c := await city()
	var viewer := VoxelViewer.new()
	viewer.view_distance = 48.0
	viewer.chemistry_distance = 32.0
	viewer.position = Vector3(0, 12, 0)
	_root.add_child(viewer)
	await settle(c.world) # wait for chunks around y=10..20 to finish generating before building pads

	# Build a clean concrete platform above the foundation so tests don't collide with city geometry.
	var pad := Vector3(0, 10, 0)
	c.world.build_box(Transform3D(Basis(), pad), Vector3(12, 0.5, 6), Mat.CONCRETE, true)
	await settle(c.world)

	print("drum splatter")
	var drum_at := pad + Vector3(-8, 1.0, 0)
	c.world.build_cylinder(Transform3D(Basis(), drum_at), 0.45, 0.6, Mat.FUEL, true)
	await settle(c.world)
	c.world.add_element_sphere(drum_at, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	await wait(2.0)
	var near_drum := pad + Vector3(-3.5, 0.25, 0) # on the crater rim, outside the 4 m blast hole
	var oil_near_drum: float = c.world.get_chemistry(near_drum).get("oil", 0.0)
	check(oil_near_drum > 0.3, "fuel drum blast splatters oil onto crater rim concrete (%.2f)" % oil_near_drum)

	print("non-fuel blast does not splatter oil")
	var bomb_pad := pad + Vector3(8, 0.25, 0)
	var bomb: RigidBody3D = DeviceTable.scene(&"time_bomb").instantiate()
	c.parts.add_child(bomb)
	bomb.global_position = bomb_pad + Vector3(0, 0.7, 0)
	bomb.freeze = true
	DeviceTable.device(bomb).active = true
	await wait(3.5)
	var oil_near_bomb: float = c.world.get_chemistry(bomb_pad + Vector3(1.5, 0.0, 0)).get("oil", 0.0)
	check(oil_near_bomb < 0.05, "non-fuel explosion does not splatter oil (%.2f)" % oil_near_bomb)

	print("oil bucket")
	var fuel_src := pad + Vector3(-2, 1.0, 3)
	c.world.build_cylinder(Transform3D(Basis(), fuel_src), 0.45, 0.6, Mat.FUEL, true)
	await settle(c.world)
	var bucket := BUCKET.instantiate() as Bucket
	c.parts.add_child(bucket)
	bucket.freeze = true
	bucket.global_position = fuel_src + Vector3(0, 1.0, 0)
	check(bucket.fill(c, fuel_src), "bucket fills from a fuel drum")
	check(bucket.full and bucket.contents == &"oil", "bucket contents is oil (%s)" % [bucket.contents])
	var splash_at := pad + Vector3(2, 0.25, 3)
	bucket.splash(c, splash_at)
	check(not bucket.full and bucket.contents == &"", "bucket empties after splash")
	await wait(0.6)
	var splashed_oil: float = c.world.get_chemistry(splash_at).get("oil", 0.0)
	check(splashed_oil > 0.3, "oil splash coats concrete (%.2f)" % splashed_oil)
	c.world.add_element_sphere(splash_at, 0.7, {"temperature": 600.0, "fire_strength": 1.0}, 0.6, 10.0)
	await wait(0.8)
	check(c.world.get_chemistry(splash_at).get("burning", false), "oiled concrete ignites and burns")
	check(c.world.get_density(splash_at) > 0.5, "concrete voxel stays intact while oil burns on it")

	# Bucket still fills water from the flood.
	check(bucket.fill(c, Vector3(0, -1.0, 0)), "bucket still fills from flood")
	check(bucket.full and bucket.contents == &"water", "flood fill sets contents to water (%s)" % [bucket.contents])

	print("oiled surface and body")
	check(Surface.is_slick({"material": Mat.CONCRETE, "wetness": 0.0, "frost": 0.0, "oil": 0.5}), "oiled surface is slick")
	var climber_scene := preload("res://game/mutants/climber.tscn")
	var m := climber_scene.instantiate() as Climber
	m.city = c
	c.parts.add_child(m)
	m.global_position = pad + Vector3(0, 1.2, -3)
	await step(2)
	m.chem.wet = 1.0
	m.chem.add(&"oiled", 1.0)
	check(m.chem.oiled > 0.8, "climber becomes oiled (%.2f)" % m.chem.oiled)
	m.chem.add(&"burning", 0.6)
	check(m.chem.burning > 0.3, "oiled wet climber catches fire despite being wet (%.2f)" % m.chem.burning)
	m.chem.add(&"frozen", 0.7)
	check(m.chem.burning < 0.05, "frost still puts out oiled fire (%.2f)" % m.chem.burning)
	m.queue_free()

	print("oiled climber grip loss and smear")
	var wall_at := pad + Vector3(0, 3.0, -5.0)
	c.world.build_box(Transform3D(Basis(), wall_at), Vector3(3.0, 2.5, 0.5), Mat.CONCRETE, true)
	await settle(c.world)
	var m2 := climber_scene.instantiate() as Climber
	m2.city = c
	m2.idle = true
	c.parts.add_child(m2)
	m2.global_position = pad + Vector3(0, 1.0, -3.5)
	m2.freeze = true
	await step(2)
	var dry_hit := {"collider": c.world, "shape": 0, "position": wall_at + Vector3(0, 0, 0.5), "normal": Vector3.BACK}
	check(not m2._is_slick(dry_hit), "unoiled climber grips dry concrete wall")
	m2.chem.add(&"oiled", 1.0)
	check(m2._is_slick(dry_hit), "oiled climber loses grip on dry concrete wall")
	await wait(1.0)
	var smeared: float = c.world.get_chemistry(pad + Vector3(0, 0.25, -3.5)).get("oil", 0.0)
	check(smeared >= 0.3, "oiled climber smears slick oil onto touched concrete (%.2f)" % smeared)
	var oiled_before: float = m2.chem.oiled
	await wait(1.5)
	check(m2.chem.oiled < oiled_before - 0.002, "stationary oiled climber decays instead of locking at 1.0 (%.4f -> %.4f)" % [oiled_before, m2.chem.oiled])
	m2.queue_free()

	print("bucket oil from ground and onto climber")
	var oiled_ground := pad + Vector3(5, 0.25, 3)
	c.world.add_element_sphere(oiled_ground, 0.7, {"oil": 1.0}, 0.5, 20.0)
	await wait(0.6)
	bucket.contents = &""
	check(bucket.fill(c, oiled_ground + Vector3(0, 0.4, 0)) and bucket.contents == &"oil", "bucket fills oil from oiled ground")
	var m3 := climber_scene.instantiate() as Climber
	m3.city = c
	m3.idle = true
	c.parts.add_child(m3)
	m3.global_position = pad + Vector3(6, 1.0, -3)
	m3.freeze = true
	await step(2)
	bucket.splash(c, m3.global_position)
	check(m3.chem.oiled > 0.8, "oil bucket splash coats climber directly (%.2f)" % m3.chem.oiled)
	m3.queue_free()

	print("fuel fragment blast splatter")
	var fpad := pad + Vector3(0, 0, -10)
	c.world.build_box(Transform3D(Basis(), fpad), Vector3(5, 0.5, 5), Mat.CONCRETE, true)
	c.world.build_box(Transform3D(Basis(), fpad + Vector3(0, 1.25, 0)), Vector3(0.75, 0.75, 0.75), Mat.FUEL, true)
	await settle(c.world)
	var fuel_frag := c.bridge.tear_box(Transform3D(Basis(), fpad + Vector3(0, 1.25, 0)), Vector3(0.45, 0.45, 0.45), 250)
	c.world.dig_box(Transform3D(Basis(), fpad + Vector3(0, 1.25, 0)), Vector3(1.0, 1.0, 1.0), 250, true)
	await settle(c.world)
	if fuel_frag:
		fuel_frag.global_position = fpad + Vector3(0, 1.0, 0)
		fuel_frag.freeze = true
		c.world.add_element_sphere(fuel_frag.global_position, 0.8, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	await wait(2.0)
	var frag_rim_oil: float = c.world.get_chemistry(fpad + Vector3(4.2, 0.25, 0)).get("oil", 0.0)
	check(frag_rim_oil > 0.3, "exploding fuel fragment splatters oil onto crater rim (%.2f)" % frag_rim_oil)

	print("wind vapour flashback")
	# 1) Unfrozen fuel upwind + flame downwind -> vapour flashes back and ignites/blasts fuel.
	# Separate pads 10 m apart in Z so fuel_up's 4 m blast (6 m heat/oil rim) cannot reach the control lanes.
	var vpad := Vector3(0, 20, 0)
	for z_off in [0.0, 10.0, -10.0, 20.0]:
		c.world.build_box(Transform3D(Basis(), vpad + Vector3(0, 0, z_off)), Vector3(8, 0.5, 1.5), Mat.CONCRETE, true)
	var fuel_up := vpad + Vector3(-4, 1.0, 0)
	var timber_down := vpad + Vector3(0, 1.0, 0)
	c.world.build_box(Transform3D(Basis(), fuel_up), Vector3(0.5, 0.5, 0.5), Mat.FUEL, true)
	c.world.build_box(Transform3D(Basis(), timber_down), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
	# 2) Unfrozen fuel with NO downwind flame -> must NOT ignite.
	var fuel_alone := vpad + Vector3(-4, 1.0, 10.0)
	c.world.build_box(Transform3D(Basis(), fuel_alone), Vector3(0.5, 0.5, 0.5), Mat.FUEL, true)
	# 3) Frozen fuel upwind + flame downwind -> must NOT ignite.
	var fuel_frozen := vpad + Vector3(-4, 1.0, -10.0)
	var timber_down2 := vpad + Vector3(0, 1.0, -10.0)
	c.world.build_box(Transform3D(Basis(), fuel_frozen), Vector3(0.5, 0.5, 0.5), Mat.FUEL, true)
	c.world.build_box(Transform3D(Basis(), timber_down2), Vector3(0.75, 0.5, 0.75), Mat.TIMBER, true)
	# 4) Oiled voxel water pool upwind + 400 C spark downwind (no burning timber) -> flashes back and ignites oiled water.
	var water_lane := vpad + Vector3(0, 0, 20.0)
	c.world.build_box(Transform3D(Basis(), water_lane + Vector3(-4, 1.0, 0)), Vector3(1.0, 0.5, 1.0), Mat.WATER)
	await settle(c.world)
	c.world.add_element_sphere(water_lane + Vector3(-4, 1.0, 0), 1.0, {"oil": 1.0}, 0.6, 20.0)
	c.world.add_element_sphere(fuel_frozen, 1.0, {"frost": 1.0, "temperature": -40.0}, 4.0, 8.0)
	c.world.add_element_sphere(timber_down, 1.0, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	c.world.add_element_sphere(timber_down2, 1.0, {"temperature": 600.0, "fire_strength": 1.0}, 1.0, 10.0)
	c.world.add_element_sphere(water_lane + Vector3(0, 0.25, 0), 0.7, {"temperature": 450.0}, 2.0, 20.0) # hot spark on concrete, not burning
	await wait(1.0)
	var winds: Array[WindCone] = []
	for z_off in [0.0, 10.0, -10.0, 20.0]:
		var w := WindCone.new()
		_root.add_child(w)
		w.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), vpad + Vector3(-6.0, 1.4, z_off))
		w.length = 8.0
		w.angle = 12.0
		w.blowing = true
		winds.append(w)
	await wait(2.5)
	for w in winds:
		w.queue_free()
	check(c.world.get_density(fuel_up) < 0.5, "wind vapour flashes back from downwind flame to ignite fuel")
	check(c.world.get_density(fuel_alone) > 0.5, "wind over fuel with no downwind flame does not ignite")
	check(c.world.get_density(fuel_frozen) > 0.5, "wind over frozen fuel with downwind flame does not ignite")
	check(c.world.get_chemistry(water_lane + Vector3(-4, 1.0, 0)).get("burning", false), "wind vapour flashes back from downwind spark to ignite oiled water")
