class_name DeviceTable
## The fourteen devices of this game: tk_build's device scripts on parts of full-scale weight, tuned in one place, with
## a look of their own (DeviceLook). Scenes are built from this table once and cached.

const NAMES: Array[StringName] = [&"fan", &"steering_stick", &"balloon", &"flame", &"shock", &"spring", &"time_bomb",
	&"trigger", &"rocket", &"cannon", &"wheel", &"hover_plate", &"stabilizer", &"chiller"]
const HIT_TOGGLE := 200.0 ## N*s: a blow this hard switches any of them

## name: [device script, kg, collision box, durability (s, or uses), {device property: value}]
const SPECS := {
	&"fan": ["res://addons/tk_build/devices/fan.gd", 300.0, Vector3(1.0, 1.0, 0.6), 60.0, {}],
	&"steering_stick": ["res://addons/tk_build/devices/steering_stick.gd", 100.0, Vector3(0.5, 0.9, 0.5), 60.0, {}],
	&"balloon": ["res://addons/tk_build/devices/balloon.gd", 600.0, Vector3(1.2, 0.6, 1.2), 60.0, {}],
	&"flame": ["res://addons/tk_build/devices/flame_emitter.gd", 100.0, Vector3(0.6, 0.6, 0.8), 60.0, {}],
	&"shock": ["res://addons/tk_build/devices/shock_emitter.gd", 100.0, Vector3(0.7, 0.7, 0.7), 60.0, {}],
	&"spring": ["res://addons/tk_build/devices/spring.gd", 1000.0, Vector3(1.0, 0.5, 1.0), 20.0, {"launch": 1200.0}],
	&"time_bomb": ["res://addons/tk_build/devices/time_bomb.gd", 300.0, Vector3(0.7, 0.7, 0.7), 0.0, {"strength": 12000.0}],
	&"trigger": ["res://addons/tk_build/devices/trigger.gd", 80.0, Vector3(1.0, 0.25, 1.0), 20.0, {"plate_at": Vector3(0, 0.125, 0)}],
	&"rocket": ["res://addons/tk_build/devices/rocket.gd", 300.0, Vector3(0.5, 0.5, 1.2), 10.0, {}],
	&"cannon": ["res://addons/tk_build/devices/cannon.gd", 100.0, Vector3(0.6, 0.6, 1.1), 20.0, {"recoil": 800.0, "auto_fire": true}],
	&"wheel": ["res://addons/tk_build/devices/wheel.gd", 200.0, Vector3(1.0, 1.0, 0.3), 60.0, {}],
	&"hover_plate": ["res://addons/tk_build/devices/hover_stone.gd", 2500.0, Vector3(1.2, 0.4, 1.2), 60.0, {}],
	&"stabilizer": ["res://addons/tk_build/devices/stabilizer.gd", 100.0, Vector3(0.6, 0.6, 0.6), 60.0, {}],
	&"chiller": ["res://game/devices/chiller.gd", 100.0, Vector3(0.6, 0.6, 0.8), 60.0, {}],
}

static var _scenes := {}


static func scene(name: StringName) -> PackedScene:
	if not _scenes.has(name):
		var part := build(name)
		var s := PackedScene.new()
		s.pack(part)
		part.free()
		_scenes[name] = s
	return _scenes[name]


## The device under a part, or null.
static func device(part: Node) -> TkDevice:
	if part == null:
		return null
	for c in part.get_children():
		if c is TkDevice:
			return c
	return null


static func build(name: StringName) -> RigidBody3D:
	var spec: Array = SPECS[name]
	var part := RigidBody3D.new()
	part.name = String(name).to_pascal_case()
	part.mass = spec[1]
	part.set_meta(&"half_height", (spec[2] as Vector3).y / 2.0)
	part.set_meta(&"device", name)
	var cs := CollisionShape3D.new()
	cs.name = &"Shape"
	if name == &"wheel":
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.5
		cyl.height = 0.3
		cs.shape = cyl
		cs.rotation = Vector3(PI / 2, 0, 0) # the axle along Z, as Wheel rolls
	else:
		var b := BoxShape3D.new()
		b.size = spec[2]
		cs.shape = b
	part.add_child(cs)
	var d: TkDevice = (load(spec[0]) as Script).new()
	d.name = &"Device"
	d.active = name == &"steering_stick" # a stick starts ready to be ridden; the rest wait for a switch
	d.durability = spec[3]
	d.consume_on_burnout = spec[3] > 0.0
	d.hit_toggle = HIT_TOGGLE
	if name == &"steering_stick":
		d.set("read_input", true) # standing at it, the move keys steer the build
	for k: String in spec[4]:
		d.set(k, spec[4][k])
	part.add_child(d)
	if name == &"fan": # a fan blows: its wind blows while it runs (Borrow fills what it carries)
		var wind := WindCone.new()
		wind.name = &"Wind"
		wind.device = d
		wind.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, spec[2].z * 0.5)) # thrust is along -Z: the air leaves by +Z
		part.add_child(wind)
		wind.owner = part
	if name == &"rocket": # its exhaust: a short hot wind out of its back
		var exhaust := WindCone.new()
		exhaust.name = &"Wind"
		exhaust.device = d
		exhaust.length = 3.0
		exhaust.strength = 3000.0
		exhaust.carry = {"temperature": 600.0, "fire_strength": 1.0}
		exhaust.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, spec[2].z * 0.5))
		part.add_child(exhaust)
		exhaust.owner = part
	var chem := ChemBody.new() # a device takes fire, water, charge and frost as any body does
	chem.name = &"Chem"
	part.add_child(chem)
	var look := DeviceLook.new()
	look.name = &"Look"
	look.kind = name
	look.size = spec[2]
	part.add_child(look)
	var states := DeviceStates.new() # charged, hot, frozen, wet: the same for every device
	states.name = &"States"
	part.add_child(states)
	var borrow := Borrow.for_device(name) # and what it takes from the piece it is glued to
	if borrow:
		borrow.name = &"Borrow"
		part.add_child(borrow)
		borrow.owner = part
	for n in [cs, d, chem, states, look]:
		n.owner = part
	return part
