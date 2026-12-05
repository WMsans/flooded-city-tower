class_name DeviceStates
extends Node
## The four states on a device, the same for all fourteen. Charged, it runs whatever its switch says (a steel wire is
## a remote control). Hot, it runs half as strong again, wears three times as fast and heats what it is glued to.
## Frozen, it runs at half strength and stores the other half, let out at once when it thaws. Wet, it leaks any charge
## it has or makes into whatever wet touches it. Strength is one TkDevice property per device (OUTPUT), scaled from
## its first value; the device's Borrow row, if it has one, runs here too, on the same 10 Hz turn.

const EVERY := 0.1
const HOT := 250.0 ## degrees
const STORE := 2.5 ## the most stored: five seconds of the half held back
const OUTPUT := {&"fan": "thrust", &"steering_stick": "strength", &"balloon": "lift", &"flame": "range",
	&"shock": "radius", &"spring": "launch", &"time_bomb": "strength", &"rocket": "thrust", &"cannon": "muzzle_speed",
	&"wheel": "max_accel", &"hover_plate": "max_accel", &"stabilizer": "strength", &"chiller": "range"}

var device: TkDevice
var chem: ChemBody
var borrow: Borrow
var city: CityWorld
var factor := 1.0 ## what the states make of its strength now
var hot := false
var stored := 0.0

var _base := 0.0
var _prop := ""
var _forced := false
var _switch := false
var _clock := 0.0


func _ready() -> void:
	var part := get_parent()
	device = DeviceTable.device(part)
	chem = part.get_node(^"Chem")
	borrow = part.get_node_or_null(^"Borrow")
	_prop = OUTPUT.get(part.get_meta(&"device", &""), "")
	if _prop:
		_base = device.get(_prop)
	if borrow:
		borrow.states = self
		borrow.device = device
	_clock = randf() * EVERY


func _physics_process(dt: float) -> void:
	_clock -= dt
	if _clock > 0.0:
		return
	var span := EVERY - _clock
	_clock = EVERY
	if city == null:
		city = get_tree().get_first_node_in_group(&"city") as CityWorld
	if city == null or not is_instance_valid(device) or device.part == null:
		return
	var s := borrow.source() if borrow else {}
	var st: Dictionary = s.get("state", {})
	if not st.is_empty(): # what it is glued to, or touches with its mouth, it takes on
		if st.charge > ChemBody.WRITE:
			chem.add(&"charged", st.charge)
		if st.burning:
			chem.add(&"burning", 0.3)
		if st.frost > 0.5 or st.temperature < -10.0:
			chem.add(&"frozen", 0.2)
		if st.wetness > 0.5:
			chem.add(&"wet", 0.2)
	hot = chem.burning > ChemBody.WRITE or st.get("temperature", 20.0) > HOT
	_charged()
	if chem.frozen > ChemBody.WRITE:
		factor = 0.5
		if device.active:
			stored = minf(stored + 0.5 * span, STORE)
	elif stored > 0.0: # thawed: what it held back goes at once
		factor = 3.0
		stored = maxf(stored - 2.0 * span, 0.0)
	else:
		factor = 1.5 if hot else 1.0
	if _prop:
		device.set(_prop, _base * factor * (borrow.factor(s) if borrow else 1.0))
	if hot and device.active:
		if device.wears_now():
			device.spend(2.0 * span)
		if s.get("part") != null or not st.is_empty():
			city.world.add_element_sphere(s.point, 0.5, {"temperature": 300.0}, 0.15)
	_leak(s)
	if borrow:
		borrow.tick(s, span)


## Charged, it runs whatever its switch says; when the charge goes, the switch has it back.
func _charged() -> void:
	if chem.charged > ChemBody.WRITE:
		if not _forced and not device.is_burned_out():
			_forced = true
			_switch = device.active
			device.active = true
	elif _forced:
		_forced = false
		device.active = _switch


## Wet, its charge (its own, or a shock emitter's making) runs into every wet thing touching it.
## A shock emitter's own charge counts only while its switch has it on: one forced on by a charge would otherwise
## charge a wet neighbour, which charges it back, and so on for ever. What is passed on arrives weaker.
func _leak(s: Dictionary) -> void:
	var making := device is ShockEmitter and device.active and not _forced
	var q := 1.0 if making else chem.charged
	if chem.wet <= ChemBody.WRITE or q <= ChemBody.WRITE:
		return
	for o in chem._near():
		if o.wet > ChemBody.WRITE and o.charged < q - ChemBody.PASS_DOWN:
			o.add(&"charged", q - ChemBody.PASS_DOWN)
	if not s.is_empty() and s.state.wetness > ChemBody.WRITE:
		city.world.add_element_sphere(s.point, 0.5, {"charge": q}, 0.15)
