extends SceneTree
## Focused headless verification for spray-to-toy reactions (direct hits, splash AoE, relics, and oiled voxels).
## Run with: godot --headless --path . --script res://tests/verify_toy_spray_reactions.gd

var _failures: Array[String] = []
var _checks := 0
var _started := false


func _process(_dt: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


func _run() -> void:
	var city_scene := load("res://game/world/city_world.tscn") as PackedScene
	var player_scene := load("res://game/player/player.tscn") as PackedScene
	_check(city_scene != null and player_scene != null, "Failed to load city_world.tscn or player.tscn")
	if city_scene == null or player_scene == null:
		_finish()
		return

	var city := city_scene.instantiate() as CityWorld
	city.run_seed = 42
	root.add_child(city)

	var player := player_scene.instantiate() as Player
	player.city = city
	player.position = Vector3(0.0, 20.0, 0.0)
	root.add_child(player)
	var sprayer := player.sprayer

	# Build a flat solid test pad in the air so voxel chemistry & raycasts have real terrain without POI noise.
	var pad_center := Vector3(0.0, 30.0, 0.0)
	city.world.build_sphere(pad_center + Vector3(0.0, -2.5, 0.0), 6.0, Mat.CONCRETE)
	await physics_frame
	await physics_frame

	var blasts: Array[Dictionary] = []
	city.world.exploded.connect(func(c: Vector3, r: float, _res: Dictionary) -> void:
		blasts.append({"center": c, "radius": r}))

	# 1. Siphon payload from FuelDrumToy -> Tank -> Shot -> direct spray onto CampfireToy explodes cleanly once.
	var drum := (ToyProps.SCENES[&"fuel_drum"] as PackedScene).instantiate() as FuelDrumToy
	drum.position = pad_center + Vector3(-12.0, 1.0, 0.0)
	root.add_child(drum)
	drum.setup(city, Vector3.FORWARD, false)
	drum.freeze = true

	var payload := drum.siphon_scoop()
	_check(int(payload.get("material", -1)) == Mat.FUEL and float((payload.get("state", {}) as Dictionary).get("oil", 0.0)) >= 0.9,
		"FuelDrumToy siphon_scoop() must yield Mat.FUEL with oil=1.0")
	sprayer.tank.clear()
	sprayer.tank.fill(int(payload.material), payload.state, int(payload.amount))
	var fuel_shot := sprayer.make_shot()
	_check(fuel_shot != null and fuel_shot.material == Mat.FUEL and fuel_shot.splash
			and ToyProp.shot_oil(fuel_shot.material, fuel_shot.state) >= 0.9,
		"Fuel shot from tank must be splash=true with oil>=0.9")

	var campfire := (Landmarks.SCENES[&"embers"] as PackedScene).instantiate() as CampfireToy
	campfire.position = pad_center + Vector3(0.0, 4.0, 0.0)
	root.add_child(campfire)
	campfire.setup(city, Vector3.FORWARD, false)
	campfire.freeze = true
	await physics_frame

	blasts.clear()
	sprayer._impact({"collider": campfire, "position": campfire.global_position, "normal": Vector3.UP},
		Vector3.FORWARD * 20.0, fuel_shot.material, fuel_shot.state, fuel_shot.radius, 0, false, 1.0, true,
		fuel_shot.splash, fuel_shot.splash_radius)
	_check(campfire.is_oil_fusing(), "Direct fuel spray onto lit CampfireToy must start oil sizzle fuse")
	for _f in 36:
		await physics_frame
	_check(blasts.size() == 1 and is_equal_approx(float(blasts[0].radius), ToyProp.OIL_BLAST_THICK),
		"Direct fuel spray onto CampfireToy must trigger 1 thick oil explosion (got %d, r=%.2f)" % [
			blasts.size(), float(blasts[0].radius) if not blasts.is_empty() else 0.0])

	# 2. Nearby terrain splash (0.85 m away, missing collider) delivers fuel to CampfireToy and explodes.
	blasts.clear()
	var splash_pos := campfire.global_position + Vector3(0.85, 0.0, 0.0)
	sprayer._impact({"collider": city.world, "position": splash_pos, "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.FUEL, {&"oil": 1.0}, SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true,
		true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(campfire.is_oil_fusing(), "Fuel splash hitting terrain 0.85 m from CampfireToy must ignite oil fuse")
	# Frost spray during fuse defuses it cleanly (zero explosion).
	sprayer._impact({"collider": campfire, "position": campfire.global_position, "normal": Vector3.UP},
		Vector3.DOWN * 10.0, Mat.SNOW, {&"frost": 1.0, &"temperature": -40.0},
		SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true, true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(not campfire.is_oil_fusing(), "Frost spray onto fusing CampfireToy must defuse oil fuse")
	for _f in 36:
		await physics_frame
	_check(blasts.is_empty(), "Defused CampfireToy oil fuse must not explode (got %d blasts)" % blasts.size())

	# 3. Frosted/gelled fuel does not explode on lit CampfireToy.
	campfire.receive_shot(Mat.FUEL, {&"oil": 1.0, &"frost": 0.8, &"temperature": -20.0},
		campfire.global_position, Vector3.UP, Vector3.ZERO, true)
	_check(not campfire.is_oil_fusing(), "Frost-gelled fuel must not trigger oil fuse on CampfireToy")

	# 4. Unlit CampfireToy does not explode on fuel spray, then explodes when relit with fire.
	campfire.lit = false
	blasts.clear()
	campfire.receive_shot(Mat.FUEL, {&"oil": 1.0}, campfire.global_position, Vector3.UP, Vector3.ZERO, true)
	_check(not campfire.is_oil_fusing(), "Unlit CampfireToy must not explode on fuel spray")
	campfire.receive_shot(Mat.CHAR, {&"temperature": 700.0, &"fire_strength": 0.95},
		campfire.global_position, Vector3.UP, Vector3.ZERO, true)
	_check(campfire.is_lit() and campfire.is_oil_fusing(),
		"Relighting oil-coated CampfireToy must ignite its oil fuse")
	for _f in 36:
		await physics_frame
	_check(blasts.size() == 1, "Relit oil-coated CampfireToy must explode once (got %d)" % blasts.size())

	# 5. SparkBoxToy + Fuel spray (direct and splash) triggers instant spark detonation.
	var spark := (ToyProps.SCENES[&"spark_box"] as PackedScene).instantiate() as SparkBoxToy
	spark.position = pad_center + Vector3(12.0, 4.0, 0.0)
	root.add_child(spark)
	spark.setup(city, Vector3.FORWARD, false)
	spark.freeze = true
	await physics_frame

	blasts.clear()
	sprayer._impact({"collider": city.world, "position": spark.global_position + Vector3(0.8, 0.0, 0.0), "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.FUEL, {&"oil": 1.0}, SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true,
		true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(blasts.size() == 1 and is_equal_approx(float(blasts[0].radius), ToyProp.OIL_BLAST_THICK),
		"Fuel splash near SparkBoxToy must detonate instantly (got %d blasts)" % blasts.size())

	# 6. FuelDrumToy nearby fire/charge splash ignites it, and frost splash defuses it.
	drum.position = pad_center + Vector3(-12.0, 4.0, 0.0)
	await physics_frame
	sprayer._impact({"collider": city.world, "position": drum.global_position + Vector3(0.8, 0.0, 0.0), "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.CHAR, {&"temperature": 700.0, &"fire_strength": 0.95},
		SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true, true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(drum.is_fusing(), "Fire splash 0.8 m from FuelDrumToy must ignite drum")
	sprayer._impact({"collider": city.world, "position": drum.global_position + Vector3(0.8, 0.0, 0.0), "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.SNOW, {&"frost": 1.0, &"temperature": -40.0},
		SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true, true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(not drum.is_fusing(), "Frost splash 0.8 m from fusing FuelDrumToy must defuse drum")
	sprayer._impact({"collider": city.world, "position": drum.global_position + Vector3(0.8, 0.0, 0.0), "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.RUBBLE, {&"charge": 1.0},
		SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true, true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(drum.is_fusing(), "Charge splash 0.8 m from FuelDrumToy must spark-ignite drum")
	drum._defuse()

	# 7. RubberBumperToy + CryoTankToy react to nearby terrain splashes.
	var rpad := (ToyProps.SCENES[&"rubber_pad"] as PackedScene).instantiate() as RubberBumperToy
	rpad.position = pad_center + Vector3(0.0, 4.0, 12.0)
	root.add_child(rpad)
	rpad.setup(city, Vector3.FORWARD, false)
	rpad.freeze = true
	var cryo := (ToyProps.SCENES[&"cryo_tank"] as PackedScene).instantiate() as CryoTankToy
	cryo.position = pad_center + Vector3(0.0, 4.0, -12.0)
	root.add_child(cryo)
	cryo.setup(city, Vector3.FORWARD, false)
	cryo.freeze = true
	await physics_frame

	sprayer._impact({"collider": city.world, "position": rpad.global_position + Vector3(0.8, 0.0, 0.0), "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.RUBBLE, {&"charge": 1.0},
		SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true, true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(rpad.is_charged(), "Charge splash 0.8 m from RubberBumperToy must energize pad")

	var cryo_before := cryo.scoops_left
	sprayer._impact({"collider": city.world, "position": cryo.global_position + Vector3(0.8, 0.0, 0.0), "normal": Vector3.UP},
		Vector3.DOWN * 20.0, Mat.CHAR, {&"temperature": 700.0, &"fire_strength": 0.95},
		SiphonSprayer.SPLASH_VISUAL_RADIUS, 0, false, 1.0, true, true, SiphonSprayer.SPLASH_STAMP_RADIUS)
	_check(cryo.scoops_left == cryo_before - 1,
		"Fire splash 0.8 m from CryoTankToy must trigger frost burst (scoops %d -> %d)" % [cryo_before, cryo.scoops_left])

	# 8. Relics (BlastCoreRelic & VolatileSparksRelic) splash toys on impact.
	var blast_core := BlastCoreRelic.new()
	blast_core.sprayer = sprayer
	var dummy_shot := Shot.stream(Mat.RUBBLE, {BlastCoreRelic.MARK: true})
	blast_core.on_impact(dummy_shot, {"position": campfire.global_position + Vector3(0.6, 0.0, 0.0)})
	_check(campfire.is_oil_fusing(), "BlastCoreRelic oil drip near lit CampfireToy must start oil fuse")
	campfire._oil_fuse_left = 0.0
	campfire._oil_fuse_level = 0.0

	var vsparks := VolatileSparksRelic.new()
	vsparks.sprayer = sprayer
	vsparks.on_impact(Shot.stream(Mat.RUBBLE, {}), {"position": drum.global_position + Vector3(0.6, 0.0, 0.0)})
	_check(drum.is_fusing(), "VolatileSparksRelic spark impact near FuelDrumToy must ignite drum")
	drum._defuse()

	# 9. End-to-end live siphon from FuelDrumToy -> aim at CampfireToy -> spray_once() -> explodes!
	player.set_physics_process(false)
	player.global_position = pad_center + Vector3(0.0, 3.6, 0.0)
	drum.freeze = true
	drum.global_position = pad_center + Vector3(0.0, 4.0, 2.5)
	campfire.freeze = true
	campfire.linear_velocity = Vector3.ZERO
	campfire.global_position = pad_center + Vector3(0.0, 4.0, -3.5)
	await physics_frame
	sprayer.tank.clear()
	player.look_at_point(drum.global_position + Vector3.UP * 0.4)
	var siphoned := sprayer.siphon_once()
	_check(siphoned > 0 and sprayer.tank.dominant() == Mat.FUEL,
		"siphon_once() aimed at FuelDrumToy must fill tank with Mat.FUEL (gained=%d dominant=%d)" % [
			siphoned, sprayer.tank.dominant()])
	player.look_at_point(campfire.global_position + Vector3.UP * 0.25)
	blasts.clear()
	var fired := sprayer.spray_once()
	_check(fired, "sprayer.spray_once() with fuel in tank must fire a projectile")
	for _f in 60:
		await physics_frame
		if not blasts.is_empty():
			break
	_check(blasts.size() == 1, "Live fuel projectile fired via spray_once() at CampfireToy must explode (got %d)" % blasts.size())

	# 10. Oiled terrain puddle + lit CampfireToy placed on top ignites the oiled voxels via _tick_live.
	var viewer := VoxelViewer.new()
	viewer.view_distance = 48.0
	player.add_child(viewer)
	var oil_pad := Vector3(0.0, 30.0, 20.0)
	city.world.build_sphere(oil_pad + Vector3(0.0, -1.5, 0.0), 3.0, Mat.CONCRETE)
	await physics_frame
	await physics_frame
	city.world.add_element_sphere(oil_pad + Vector3(0.0, 1.3, 0.0), 1.5, {"oil": 1.0}, 1.0, 20.0)
	for _f in 12:
		await physics_frame
	campfire.global_position = oil_pad + Vector3(0.0, 1.55, 0.0)
	campfire._prox_clock = 0.0
	campfire._oil_fuse_left = 0.0
	blasts.clear()
	for _f in 90:
		await physics_frame
		if not blasts.is_empty():
			break
	_check(not blasts.is_empty(), "Lit CampfireToy placed on sprayed oil puddle voxels must ignite and explode them")

	for n: Node in [campfire, spark, drum, rpad, cryo, player, city]:
		if is_instance_valid(n):
			n.free()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL TOY SPRAY REACTION CHECKS PASSED (%d assertions)" % _checks)
		quit(0)
	else:
		printerr("TOY SPRAY VERIFICATION FAILED (%d failure(s)):" % _failures.size())
		for msg in _failures:
			printerr("  - " + msg)
		quit(1)
