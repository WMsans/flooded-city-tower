class_name TestLib
extends SceneTree
## Base of every headless test: subclasses override _run(). Prints one line a check and "<n> failed" at the end,
## which is what tests/run.sh reads.

const MATERIALS := "res://game/materials/city_materials.tres"

var fails := 0
var _root: Node3D ## holds whatever a test makes


func _initialize() -> void:
	_root = Node3D.new()
	root.add_child(_root)
	await step(2)
	await _run()
	done()


## Override: the test. May await.
func _run() -> void:
	pass


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func done() -> void:
	print("%d failed" % fails)
	quit(mini(fails, 1))


## n physics frames.
func step(n: int) -> void:
	for i in n:
		await physics_frame


func wait(s: float) -> void:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t:
		await physics_frame


## Waits until c() is true, at most s seconds. Returns whether it became true.
func until(s: float, c: Callable) -> bool:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t:
		if c.call():
			return true
		await physics_frame
	return c.call()


## Waits until every body has come to rest (asleep), at most `s` seconds: wall-clock waits give fewer physics frames
## when the machine is busy, so a test that needs things settled waits for that, not for time.
func rest(bodies: Array, s := 4.0) -> bool:
	return await until(s, func() -> bool: return bodies.all(func(b: Variant) -> bool:
		return not is_instance_valid(b) or b.sleeping or b.freeze))


## A loose body outside the voxel world.
func box(pos: Vector3, mass := 1.0, size := Vector3.ONE) -> RigidBody3D:
	var b := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	b.mass = mass
	b.position = pos
	_root.add_child(b)
	return b


## An empty bounded voxel world with the city's materials and the fragment-body layer over it.
func small_world() -> Dictionary:
	var world := VoxelWorld.new()
	world.cell_size = 0.5
	world.bounds_size = Vector3i(8, 4, 8)
	world.material_set = load(MATERIALS)
	_root.add_child(world)
	world.reset()
	var viewer := VoxelViewer.new()
	viewer.chemistry_distance = 40.0
	viewer.position = Vector3(32, 16, 32)
	_root.add_child(viewer)
	var bodies := Bodies.new()
	bodies.world = world
	bodies.parent = _root
	_root.add_child(bodies)
	await settle(world)
	return {"world": world, "bodies": bodies, "viewer": viewer}


## The real city scene, seed 7, ready to play on: the foundation (16 x 16 m, top y = 2) at the origin, open water round it.
func city() -> CityWorld:
	var c: CityWorld = load("res://game/world/city_world.tscn").instantiate()
	c.run_seed = 7
	var viewer := VoxelViewer.new()
	viewer.view_distance = 64.0
	viewer.chemistry_distance = 40.0
	viewer.position = Vector3(0, 4, 0)
	_root.add_child(c)
	_root.add_child(viewer)
	await c.ready_to_play
	return c


## A player in `c`, standing at `at`, moved by its intent rather than by the keyboard.
func player(c: CityWorld, at: Vector3) -> Player:
	var p: Player = load("res://game/player/player.tscn").instantiate()
	p.is_local = false
	p.city = c
	_root.add_child(p)
	p.global_position = at
	p.active = true
	return p


## `n` units of `material` carrying `state` into `p`'s tank.
func stock(p: Player, material: int, n: int, state := {}) -> void:
	p.sprayer.tank.fill(material, state, n)
	p.sprayer.changed.emit()


## `p`'s tank emptied.
func empty_tank(p: Player) -> void:
	p.sprayer.tank.held.clear()
	p.sprayer.changed.emit()


## The material of the solid at `at` (just inside a surface, say), or -1 for none. Tears a 0.6 m sample out to read it:
## a raycast reports the material of the air voxel at the surface, which stays what was built there, whatever the
## solid under it became.
func inside_material(world: VoxelWorld, at: Vector3) -> int:
	var f: VoxelFragment = world.tear_box(Transform3D(Basis(), at), Vector3(0.4, 0.4, 0.4), 250) # a piece keeps 8 cells at least
	if f == null:
		return -1
	var best := -1
	var most := 0.0
	var m: Dictionary = f.get_materials()
	for id: int in m:
		if m[id] > most:
			most = m[id]
			best = id
	return best


## A glass skirt round a pillar of `half` x/z, `height` tall at `y`: a shell of glass over the pillar's own concrete. Glass
## built straight over concrete only moves the surface a little and leaves it concrete, so the band is dug and rebuilt.
func skirt(world: VoxelWorld, centre: Vector3, half: float, height: float) -> void:
	var band := Transform3D(Basis(), centre)
	world.dig_box(band, Vector3(half + 0.2, height / 2.0, half + 0.2), 250, true)
	world.build_box(band, Vector3(half - 0.4, height / 2.0, half - 0.4), Mat.CONCRETE, true)
	world.build_box(band, Vector3(half + 0.1, height / 2.0, half + 0.1), Mat.GLASS, true)


## Waits until the voxel workers have nothing left to mesh.
func settle(world: VoxelWorld) -> void:
	for i in 15:
		await process_frame
	while world.get_pending_count() > 0:
		await process_frame
	for i in 15:
		await process_frame
