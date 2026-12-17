# LIMIT=3000 tests/run.sh sweep   (about 25 minutes; not in the default run)
# LIMIT=3000 tests/run.sh sweep -- --table=elements   (or --table=pairs)
# The behaviour sweep: every element on every material (dry, wet, frozen); every material touching every other in each
# state. A cell is alive when something happens that the pieces apart do not do. Writes docs/sweep-report.md. Fails on
# an error, on energy that keeps growing once the inputs stop, or on a runaway budget.
extends TestLib

const MATS: Array[int] = [Mat.CONCRETE, Mat.BROKEN_CONCRETE, Mat.BRICK, Mat.ROCK, Mat.MOSS_STONE, Mat.WEATHERED_STONE,
	Mat.RUBBLE, Mat.SAND, Mat.TIMBER, Mat.OVERGROWTH, Mat.FOLIAGE, Mat.CHAR, Mat.STEEL, Mat.RUSTED_STEEL, Mat.RUBBER,
	Mat.FOAM, Mat.GLASS, Mat.ICE, Mat.SNOW, Mat.PERMAFROST, Mat.SLUDGE]
const STATES := ["dry", "wet", "frozen"]
const ELEMENTS := {"fire": {"temperature": 600.0, "fire_strength": 1.0}, "water": {"wetness": 1.0},
	"charge": {"charge": 1.0}, "frost": {"temperature": -60.0}, "wind": {}}
const UP := 45.0 ## metres: everything is built in the air (the world ends just under 60), above the flood plane, in
## a layer cleared of the city first
const SPACING := 3.5
const BLOW := 5000.0 ## N*s: more than frozen steel takes, less than anything unfrozen but glass

var c: CityWorld
var names := {}
var report: Array[String] = []
var alive_total := 0
var cells_total := 0
var stage := 0
var elements: Array[int] = [] ## what the sweep put in the world, taken out between batches


func _run() -> void:
	c = await city()
	var viewer := VoxelViewer.new() # chemistry runs round the sweep, up in the air
	viewer.view_distance = 64.0
	viewer.chemistry_distance = 40.0
	viewer.position = Vector3(0, UP, 0)
	wipe() # the city's tops
	await settle(c.world)
	_root.add_child(viewer)
	var consts: Dictionary = (load("res://game/materials/material_ids.gd") as Script).get_script_constant_map()
	for k: String in consts:
		names[consts[k]] = k.to_lower()
	report.append("# Behaviour sweep\n\nWritten by `tests/test_sweep.gd`. A cell is alive when something happens that the pieces apart do not do.\n")
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--table="):
			only = a.trim_prefix("--table=")
	if only in ["", "elements"]:
		await elements_table()
	if only in ["", "pairs"]:
		await pairs_table()
	var share := float(alive_total) / maxf(cells_total, 1.0)
	report.insert(1, "**%d of %d cells alive (%.0f%%)**.\n" % [alive_total, cells_total, share * 100.0])
	var f := FileAccess.open("res://docs/sweep-report.md", FileAccess.WRITE)
	f.store_string("\n".join(report) + "\n")
	f.close()
	check(Budget.waiting() < 200, "no budget runs away (%d waiting)" % Budget.waiting())


# ---- where things go ----

## The `i`th of `n` spots on a grid round the sweep's centre, as square in metres as the spacing allows (it must stay
## inside the chemistry's reach and the area cleared between batches).
func spot(i: int, n: int, wide := SPACING, deep := SPACING) -> Vector3:
	var cols := maxi(1, ceili(sqrt(float(n) * deep / wide)))
	return Vector3((i % cols - cols * 0.5) * wide, UP, (i / cols - ceili(float(n) / cols) * 0.5) * deep)


func clear_area() -> void:
	while Budget.waiting() > 0: # what the last batch set going (a bomb's pieces) lands before the next is built
		await wait(0.5)
	for id in elements: # a held charge would charge the next batch's bars
		c.world.remove_element(id)
	elements.clear()
	wipe()
	for p in c.parts.get_children():
		p.queue_free()
	await settle(c.world)
	await wait(0.5)


## The sweep's volume emptied, and a floor laid under it that stands on the foundation by a leg in one corner.
func wipe() -> void:
	c.world.dig_box(Transform3D(Basis(), Vector3(0, UP + 4.0, 0)), Vector3(38, 7, 38), 250, true)
	c.world.build_box(Transform3D(Basis(), Vector3(37, (UP - 2.0) / 2.0, 37)), Vector3(0.5, (UP - 2.0) / 2.0, 0.5), Mat.FOUNDATION, true)
	c.world.build_box(Transform3D(Basis(), Vector3(0, UP - 2.0, 0)), Vector3(37.5, 0.25, 37.5), Mat.FOUNDATION, true)


## A bar of `m` up in the air, on a post down to the floor: terrain that hangs on nothing is cut loose by the next edit
## near it.
func bar(at: Vector3, m: int) -> void:
	c.world.build_box(Transform3D(Basis(), at + Vector3.DOWN * 1.125), Vector3(0.25, 0.875, 0.25), Mat.FOUNDATION, true)
	c.world.build_box(Transform3D(Basis(), at), Vector3(1.0, 0.5, 0.5), m, true)


## The state of terrain round a point: what the sweep compares.
func look(at: Vector3) -> Dictionary:
	var ch := c.world.get_chemistry(at)
	var hit := c.world.raycast(at + Vector3.UP * 1.0, Vector3.DOWN, 1.6)
	return {"t": ch.temperature, "wet": ch.wetness, "frost": ch.frost, "charge": ch.charge, "burning": ch.burning,
		"material": hit.get("material", -1), "top": hit.get("position", Vector3.ZERO).y}


func differs(a: Dictionary, b: Dictionary) -> String:
	if a.material != b.material:
		return "material %s -> %s" % [names.get(b.material, b.material), names.get(a.material, a.material)]
	if absf(a.top - b.top) > 0.2:
		return "broken"
	if a.burning and not b.burning:
		return "burns"
	if absf(a.t - b.t) > 30.0:
		return "%+.0f°" % (a.t - b.t)
	if absf(a.wet - b.wet) > 0.2:
		return "wet %+.1f" % (a.wet - b.wet)
	if absf(a.frost - b.frost) > 0.3:
		return "frost %+.1f" % (a.frost - b.frost)
	if a.charge - b.charge > 0.1:
		return "charged"
	return ""


## What lasts where an element was put, against the same spot left alone: a change of material, a break, a fire, a
## surface gone slick, heat it holds.
func lasting(a: Dictionary, b: Dictionary) -> String:
	if a.material != b.material:
		return "material %s -> %s" % [names.get(b.material, b.material), names.get(a.material, a.material)]
	if absf(a.top - b.top) > 0.2:
		return "broken"
	if a.burning and not b.burning:
		return "burns"
	if (a.wet > 0.3 or a.frost > 0.5) and not (b.wet > 0.3 or b.frost > 0.5):
		return "slick"
	if a.t - b.t > 100.0:
		return "holds heat"
	return ""


func pre_state(at: Vector3, state: String, radius: float) -> void:
	match state:
		"wet":
			elements.append(c.world.add_element_sphere(at, radius, {"wetness": 1.0}, 1.5, 8.0))
		"frozen":
			elements.append(c.world.add_element_sphere(at, radius, {"temperature": -60.0}, 3.0, 8.0))
		"burning":
			elements.append(c.world.add_element_sphere(at, radius * 0.6, {"temperature": 600.0, "fire_strength": 1.0}, 0.4, 8.0))
		"charged":
			elements.append(c.world.add_element_sphere(at, radius, {"charge": 1.0}, 30.0, 20.0)) # held for the batch


## Kinetic energy of every loose body still up at the sweep: it must not keep growing once nothing is put in. What
## falls off the sweep gains speed all the way down, and is left out.
func energy() -> float:
	var e := 0.0
	for p in c.parts.get_children():
		if p is RigidBody3D and not (p as RigidBody3D).freeze and (p as RigidBody3D).global_position.y > UP - 5.0:
			e += 0.5 * (p as RigidBody3D).mass * (p as RigidBody3D).linear_velocity.length_squared()
	return e


func settles(what: String) -> void:
	var e0 := energy()
	await wait(5.0)
	var e1 := energy()
	check(e1 <= maxf(e0 * 1.5, 1000.0), "%s: energy does not keep growing once the inputs stop (%.0f J, then %.0f J)" % [what, e0, e1])


func table(title: String, rows: Array, cols: Array, alive: Dictionary, why: Dictionary) -> void:
	var n := 0
	for r in rows:
		for k in cols:
			n += 1 if alive.get([r, k], false) else 0
	alive_total += n
	cells_total += rows.size() * cols.size()
	report.append("## %s: %d of %d alive (%.0f%%)\n" % [title, n, rows.size() * cols.size(), 100.0 * n / maxf(rows.size() * cols.size(), 1)])
	report.append("| | " + " | ".join(cols.map(func(k: Variant) -> String: return str(k))) + " |")
	report.append("|---" + "|---".repeat(cols.size()) + "|")
	for r in rows:
		var line := "| %s |" % str(r)
		for k in cols:
			line += " %s |" % (why.get([r, k], "") if alive.get([r, k], false) else "·")
		report.append(line)
	report.append("")
	print("%s: %d of %d alive" % [title, n, rows.size() * cols.size()])


# ---- element x material x state ----

func elements_table() -> void:
	var alive := {}
	var why := {}
	var cols: Array = []
	for st: String in STATES:
		for el: String in ELEMENTS:
			cols.append("%s/%s" % [el, st])
	for el: String in ELEMENTS:
		await clear_area()
		var cells: Array = [] # [material, state, test bar, control bar]
		var n := MATS.size() * STATES.size()
		var i := 0
		for m in MATS:
			for st: String in STATES:
				var a := spot(i, n * 2, 3.5, 2.5)
				var b := spot(i + n, n * 2, 3.5, 2.5)
				for at in [a, b]:
					bar(at, m)
				cells.append([m, st, a, b])
				i += 1
		await settle(c.world)
		for e: Array in cells:
			for at: Vector3 in [e[2], e[3]]:
				pre_state(at, e[1], 1.4)
		await wait(3.5)
		var winds: Array[WindCone] = []
		for e: Array in cells:
			var near: Vector3 = e[2] + Vector3(-1.0, 0, 0)
			if el == "wind":
				var w := WindCone.new()
				_root.add_child(w)
				w.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), e[2] + Vector3(-1.6, 0.8, 0))
				w.length = 3.0
				w.blowing = true
				winds.append(w)
			else:
				c.world.add_element_sphere(near + Vector3(-0.2, 0, 0), 0.55, ELEMENTS[el], 2.5 if el == "frost" else 1.0, 8.0) # frost takes time to set
		var during := {}
		await wait(0.5)
		for e: Array in cells:
			during[e] = [look(e[2] + Vector3(0.75, 0, 0)), look(e[3] + Vector3(0.75, 0, 0))]
		await wait(1.5)
		for w in winds:
			w.queue_free()
		await wait(3.0)
		for e: Array in cells:
			var key := [names[e[0]], "%s/%s" % [el, e[1]]]
			var d: String = differs(during[e][0], during[e][1]) # the far end, while it is applied
			for dx in ([0.75] if el != "wind" else [-0.75, 0.0, 0.75]): # the far end after; for wind, all of it
				if d == "":
					d = differs(look(e[2] + Vector3(dx, 0, 0)), look(e[3] + Vector3(dx, 0, 0)))
			if d == "" and el == "wind" and Haze.blocks(e[2] + Vector3(0, 1.0, -2), e[2] + Vector3(0, 1.0, 2)):
				d = "dust"
			if d == "":
				d = lasting(look(e[2] + Vector3(-0.75, 0, 0)), look(e[3] + Vector3(-0.75, 0, 0)))
			alive[key] = d != ""
			why[key] = d
		var struck: Array = [] # last, as it breaks things: a blow on the treated end and on the control
		for e: Array in cells:
			if not alive[[names[e[0]], "%s/%s" % [el, e[1]]]]:
				c.world.impact(e[2] + Vector3(-0.75, 0, 0), BLOW)
				c.world.impact(e[3] + Vector3(-0.75, 0, 0), BLOW)
				struck.append(e)
		await settle(c.world)
		for e: Array in struck:
			var a := look(e[2] + Vector3(-0.75, 0, 0))
			var b := look(e[3] + Vector3(-0.75, 0, 0))
			if (a.material < 0 or absf(a.top - b.top) > 0.2) and b.material >= 0:
				alive[[names[e[0]], "%s/%s" % [el, e[1]]]] = true
				why[[names[e[0]], "%s/%s" % [el, e[1]]]] = "shatters"
		await settles("elements: %s" % el)
	table("Elements on materials", MATS.map(func(m: int) -> String: return names[m]), cols, alive, why)


# ---- material x material by touch ----

func pairs_table() -> void:
	var alive := {}
	var why := {}
	var rows: Array = []
	for m in MATS:
		for st: String in ["burning", "frozen", "charged", "wet"]:
			rows.append("%s/%s" % [names[m], st])
	var cols: Array = MATS.map(func(m: int) -> String: return names[m])
	for st: String in ["burning", "frozen", "charged", "wet"]:
		for part in 4: # a quarter of the touching materials a batch, to keep inside the chemistry's reach
			await clear_area()
			var cells: Array = [] # [a, b, a at, b at, b alone at]
			var bs := MATS.slice(part * 6, part * 6 + 6) if part < 3 else MATS.slice(18)
			var n := MATS.size() * bs.size()
			var i := 0
			for a in MATS:
				for b in bs:
					var at := spot(i, n + bs.size(), 5.5, 2.5)
					bar(at + Vector3(-1.0, 0, 0), a)
					bar(at + Vector3(1.0, 0, 0), b)
					cells.append([a, b, at + Vector3(-1.0, 0, 0), at + Vector3(1.0, 0, 0)])
					i += 1
			var alone := {}
			for b in bs:
				var at := spot(i, n + bs.size(), 5.5, 2.5) + Vector3(1.0, 0, 0)
				bar(at, b)
				alone[b] = at
				i += 1
			await settle(c.world)
			for e: Array in cells:
				pre_state(e[2], st, 0.6)
			await wait(4.0)
			for e: Array in cells:
				var key := ["%s/%s" % [names[e[0]], st], names[e[1]]]
				var d := differs(look(e[3] + Vector3(0.75, 0, 0)), look(alone[e[1]] + Vector3(0.75, 0, 0)))
				if d == "":
					d = differs(look(e[3] + Vector3(-0.6, 0, 0)), look(alone[e[1]] + Vector3(-0.6, 0, 0)))
				alive[key] = d != ""
				why[key] = d
	table("Materials touching materials", rows, cols, alive, why)
