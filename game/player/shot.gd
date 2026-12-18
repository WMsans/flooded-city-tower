class_name Shot
extends RefCounted
## One shot of the sprayer, built from a unit drawn from the tank. Relics change it in `on_shot` before it flies.

var material := -1
var state := {}
var radius := 0.5
var speed := 26.0
var gravity := 14.0
var cost := 1 ## units it takes from the tank
var cooldown := 0.08 ## s before the next
var recoil := 0.6
var delivery := &"shot" ## &"shot", &"cone", &"glob" or &"beam"


## The base Stream shot of `material` carrying `state`.
static func stream(material: int, state: Dictionary) -> Shot:
	var s := Shot.new()
	s.material = material
	s.state = state
	return s
