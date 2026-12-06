class_name ChemBody
extends Node
## The four states of a body that is not voxels (a climber, a player, a device): burning, wet, charged and frozen, each
## 0..1. They meet each other on the body (fire and water cancel in a burst of steam; fire and frost cancel into
## water; frost bites twice as deep into a wet body), and they cross both ways with what the body touches: the voxels
## under and beside it, other bodies close by, a flame or a chiller's cone, a shock pulse, the flood.

signal changed(state: StringName, value: float)

const EVERY := 0.1 ## seconds between looks round; bodies take turns, so a frame does a share of them
const TOUCH := 0.8 ## metres between two bodies that touch
const FEEL := 0.9 ## how far round it a body feels for voxels
const WRITE := 0.3 ## a state above this is given to what it touches
const PASS_DOWN := 0.3 ## a state passed to a neighbour arrives this much weaker: two bodies cannot keep each other going
const DAMP := 0.25 ## the most wetness a wet body leaves on a surface: below slick (Surface.is_slick), enough to carry charge
const OIL_SMEAR := 0.5 ## oil smeared onto touched surfaces: above slick (0.3), leaving a flammable slick trail
## per second, at rest
const BURN_OUT := 0.1
const DRY := 0.05
const DRY_BURNING := 0.5
const DISCHARGE := 3.0
const THAW := 1.0 / 40.0
const OIL_DECAY := 0.005
const OIL_BURN := 0.15

static var last_usec := 0 ## all bodies' work in the last physics frame
static var _all: Array[ChemBody] = []
static var _frame := -1
static var _acc := 0
static var _grid := {} ## this frame's bodies by TOUCH-sized cell: who is near whom without asking everyone
static var _devices: Array = [] ## this frame's devices that are on

var burning := 0.0
var wet := 0.0:
	set(v):
		wet = v
		_conductive()
var charged := 0.0
var frozen := 0.0
var oiled := 0.0
var body: Node3D
var city: CityWorld

var _clock := 0.0
var _ray := PhysicsRayQueryParameters3D.new()



func _ready() -> void:
	body = get_parent() as Node3D
	_clock = randf() * EVERY # take turns
	_ray.collision_mask = 1
	if body is CollisionObject3D:
		_ray.exclude = [(body as CollisionObject3D).get_rid()]
	_all.append(self)
	_conductive()


func _exit_tree() -> void:
	_all.erase(self)


## Adds `amount` of a state, meeting what is there: the rules of the four.
func add(state: StringName, amount: float) -> void:
	if amount <= 0.0:
		return
	match state:
		&"burning":
			if oiled <= 0.2:
				var doused := minf(wet, amount)
				wet -= doused
				amount -= doused
				_steam(doused)
			var melted := minf(frozen, amount)
			frozen -= melted
			amount -= melted
			wet += melted
			if frozen <= 0.3:
				burning += amount
		&"frozen":
			var thawed := minf(burning, amount)
			burning -= thawed
			amount -= thawed
			wet += thawed
			var deeper := minf(amount, wet) # the water on it freezes too
			wet -= deeper
			frozen += amount + deeper
		&"wet":
			if oiled <= 0.2:
				var doused := minf(burning, amount)
				burning -= doused
				amount -= doused
				_steam(doused)
			wet += amount
		&"oiled":
			oiled += amount
		&"charged":
			if amount <= charged:
				return
			charged = amount
			_pass_charge() # a charge front is fast: it runs on through a wet crowd at once
	burning = clampf(burning, 0.0, 1.0)
	wet = clampf(wet, 0.0, 1.0)
	charged = clampf(charged, 0.0, 1.0)
	frozen = clampf(frozen, 0.0, 1.0)
	oiled = clampf(oiled, 0.0, 1.0)
	changed.emit(state, get(state))


func _pass_charge() -> void:
	if charged <= WRITE or wet <= WRITE:
		return
	for other in _near():
		if other.wet > WRITE and other.charged < charged * 0.8:
			other.add(&"charged", charged * 0.9) # losing a little at each


## The bodies within TOUCH of this one.
func _near() -> Array[ChemBody]:
	_index()
	var out: Array[ChemBody] = []
	var c := _cell(body.global_position)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for other: ChemBody in _grid.get(c + Vector2i(dx, dz), []):
				if other != self and is_instance_valid(other.body) and other.body.global_position.distance_to(body.global_position) <= TOUCH:
					out.append(other)
	return out


## A flat grid: bodies stand on things, so few share a column.
static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / TOUCH), floori(p.z / TOUCH))


## Once a frame: where everyone is, and which devices are on.
static func _index() -> void:
	var f := Engine.get_physics_frames()
	if f == _frame:
		return
	last_usec = _acc
	_acc = 0
	_frame = f
	_grid.clear()
	for b in _all:
		if is_instance_valid(b.body):
			var k := _cell(b.body.global_position)
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append(b)
	_devices.clear()
	var tree := Engine.get_main_loop() as SceneTree
	for d in tree.get_nodes_in_group(&"tk_device"):
		if (d as TkDevice).active and (d as TkDevice).part != null:
			_devices.append(d)


func _steam(amount: float) -> void:
	if amount > 0.05 and city:
		Steam.burst(city, body.global_position, amount)


func _conductive() -> void:
	if body == null:
		return
	if wet > WRITE: # a wet body carries charge: shock emitters find it
		body.set_meta(&"tk_conductive", true)
	elif body.has_meta(&"tk_conductive"):
		body.remove_meta(&"tk_conductive")


func _physics_process(dt: float) -> void:
	_clock -= dt # all else waits for this body's turn: a frame costs a subtraction a body
	if _clock > 0.0:
		return
	if city == null:
		city = get_tree().get_first_node_in_group(&"city") as CityWorld # a device or a player finds its own
	if city == null or body == null or not city.is_node_ready():
		return
	_index()
	var t0 := Time.get_ticks_usec()
	var span := EVERY - _clock # the time since its last turn
	_clock = EVERY
	burning = maxf(burning - BURN_OUT * span, 0.0)
	wet = maxf(wet - (DRY_BURNING if burning > WRITE else DRY) * span, 0.0)
	charged = maxf(charged - DISCHARGE * span, 0.0)
	frozen = maxf(frozen - THAW * span, 0.0)
	oiled = maxf(oiled - (OIL_BURN if burning > WRITE else OIL_DECAY) * span, 0.0)
	_look_round()
	_count(Time.get_ticks_usec() - t0)


static func _count(usec: int) -> void:
	_index()
	_acc += usec


func _look_round() -> void:
	var at := body.global_position
	if city.flood.depth_at(at) > 0.3: # the flood: wet through, and out
		add(&"wet", 1.0)
	var space := body.get_world_3d().direct_space_state
	var into: Vector3 = -body.normal if &"normal" in body else Vector3.DOWN # a climber feels the wall it clings to
	_ray.from = at
	_ray.to = at + into * FEEL
	var hit := space.intersect_ray(_ray)
	if not hit.is_empty():
		var s := Surface.read_hit(city, hit, false) # its state is all a body takes from it
		if s.burning:
			add(&"burning", 0.3)
		if s.wetness > 0.5:
			add(&"wet", 0.2) # soaked timber puts a burning body out rather than catch from it
		if s.charge > WRITE:
			add(&"charged", s.charge)
		if s.frost > 0.5 or s.temperature < -10.0:
			add(&"frozen", 0.2)
		var so: float = s.get("oil", 0.0)
		if so > maxf(0.3, oiled + 0.05): # only absorb oil stronger than what the body already carries (prevents self-smear loop)
			add(&"oiled", minf(0.25, so - oiled))
		_give(hit.position, s)
	if burning > WRITE or frozen > WRITE or oiled > WRITE: # charge passes on by itself (_pass_charge)
		_to_neighbours()
	_from_devices()


func _to_neighbours() -> void:
	for other in _near():
		if burning > WRITE and (other.wet < WRITE or other.oiled > 0.2) and other.burning < burning - PASS_DOWN:
			other.add(&"burning", minf(0.2, burning - PASS_DOWN - other.burning))
		if frozen > WRITE and other.frozen < frozen - PASS_DOWN:
			other.add(&"frozen", minf(0.1, frozen - PASS_DOWN - other.frozen))
		if oiled > WRITE and other.oiled < oiled - PASS_DOWN:
			other.add(&"oiled", minf(0.2, oiled - PASS_DOWN - other.oiled))


func _from_devices() -> void:
	var at := body.global_position
	for d in _devices:
		var dev := d as TkDevice
		if not is_instance_valid(dev) or dev.part == body or not dev.active:
			continue # the list is this frame's: one switched off since is passed over
		var to := at - dev.part.global_position
		if dev is FlameEmitter and _in_cone(to, dev.part, dev.range, dev.angle):
			add(&"burning", 0.3)
		elif dev is Chiller and _in_cone(to, dev.part, dev.range, dev.angle):
			add(&"frozen", 0.3)
		elif dev is ShockEmitter and to.length() < dev.radius and not _run_by_charge(dev):
			add(&"charged", 1.0 if wet > WRITE else 0.3)


## A shock emitter running only because it is charged pulses into the voxels but charges no body: two of them would
## charge each other for ever.
static func _run_by_charge(dev: TkDevice) -> bool:
	var st := dev.part.get_node_or_null(^"States") as DeviceStates
	return st != null and st._forced


static func _in_cone(to: Vector3, part: Node3D, reach: float, angle: float) -> bool:
	return to.length() < reach and to.normalized().dot(-part.global_basis.z.normalized()) >= cos(deg_to_rad(angle))


## What it gives to the voxels it touches at `at`, whose state is `s`.
## Only what the surface has not got already: a wet body on wet ground gives nothing.
func _give(at: Vector3, s: Dictionary) -> void:
	if burning > WRITE and (wet < WRITE or oiled > 0.2) and (s.wetness < WRITE or s.get("oil", 0.0) > 0.2) and not s.burning:
		city.world.add_element_sphere(at, 0.4, {"temperature": 600.0, "fire_strength": burning}, 0.15)
	if wet > WRITE and s.wetness < DAMP - 0.1: # a dripping body dampens what it touches, never soaks it slick
		city.world.add_element_sphere(at, 0.4, {"wetness": DAMP}, 0.15)
	var oil_target := minf(oiled * 0.8, OIL_SMEAR)
	if oiled > WRITE and oil_target > 0.3 and s.get("oil", 0.0) < oil_target - 0.05: # an oiled body leaves a slick trail weaker than itself
		city.world.add_element_sphere(at, 0.5, {"oil": oil_target}, 0.2, 20.0)
	if frozen > WRITE and s.frost < 0.5:
		city.world.add_element_sphere(at, 0.4, {"temperature": -30.0}, 0.15)
	if charged > WRITE and s.charge < charged - 0.2:
		city.world.add_element_sphere(at, 0.4, {"charge": charged}, 0.15)
