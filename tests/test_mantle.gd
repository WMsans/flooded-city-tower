# tests/run.sh mantle
# Pulling up onto a ledge never takes the body through anything solid, and still works where there is room.
extends TestLib

const FACE := -2.0 ## z of every wall's near face; the foundation's top is y = 2

var c: CityWorld


## Concrete at `x`, from `y0` to `y1` above the foundation and `z0` to `z1` beyond the wall's face, tipped by `tilt` degrees.
func block(x: float, y0: float, y1: float, z0: float, z1: float, tilt := 0.0) -> void:
	var at := Vector3(x, 2.0 + (y0 + y1) / 2.0, FACE - (z0 + z1) / 2.0)
	c.world.build_box(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt)), at), Vector3(1.2, (y1 - y0) / 2.0, (z1 - z0) / 2.0), Mat.CONCRETE, true)


func _run() -> void:
	c = await city()
	c.world.build_box(Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(8, 1, 8), Mat.FOUNDATION, true)
	await settle(c.world)
	var blocked := {-6.4: "a thin wall with a floor behind it", -3.2: "a ledge under a balcony", 0.0: "a ledge under a low ceiling"}
	var open := {3.2: "a plain ledge", 6.4: "a ledge sloping away"}
	block(-6.4, 0.0, 5.0, 0.0, 0.6)
	block(-6.4, 0.0, 1.0, 0.6, 4.0)
	block(-3.2, 0.0, 1.2, 0.0, 4.0)
	block(-3.2, 2.4, 3.4, -2.0, 0.0)
	block(0.0, 0.0, 1.2, 0.0, 4.0)
	block(0.0, 2.6, 8.0, 0.0, 4.0) # too tall to climb over in the time given
	block(3.2, 0.0, 1.2, 0.0, 4.0)
	block(6.4, -1.0, 1.0, 0.0, 4.0, -15.0)
	await settle(c.world)
	for held: bool in [true, false]: # jump held on the way in, or pressed once against the wall
		print("jump held on the way in" if held else "jump pressed at the wall")
		var ps := {}
		for x: float in blocked.merged(open):
			ps[x] = player(c, Vector3(x, 2.1, -0.7))
		await step(10)
		var worst := {}
		var stood := {}
		for i in 160:
			for x: float in ps:
				ps[x].intent = {"move": Vector2(0, -1), "jump": held or i >= 40}
			await physics_frame
			for x: float in ps:
				var p: Player = ps[x]
				for h: float in [0.4, 0.9, 1.4]: # up the middle of the body, 0.35 m from its skin
					worst[x] = maxf(worst.get(x, 0.0), c.world.get_density(p.global_position + Vector3.UP * h))
				if p.global_position.z < FACE - 0.5 and p.global_position.y > 2.8 and p.is_on_floor():
					stood[x] = true
		for x: float in blocked:
			check(worst[x] < 0.4 and ps[x].global_position.z > FACE - 0.4, "not through %s (density %.2f, at %s)" % [blocked[x], worst[x], ps[x].global_position])
		for x: float in open:
			check(stood.has(x), "up onto %s (density %.2f, at %s)" % [open[x], worst[x], ps[x].global_position])
		for x: float in ps:
			ps[x].queue_free()
		await step(2)
