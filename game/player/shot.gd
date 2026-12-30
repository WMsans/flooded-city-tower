class_name Shot
extends RefCounted
## One shot of the sprayer, built from a unit drawn from the tank. Relics change it in `on_shot` before it flies.

const MAX_PROJECTILES := 18

var material := -1
var state := {}
var radius := 1.25
var speed := 26.0
var gravity := 14.0
var cost := 1 ## units it takes from the tank; make_shot prices it from the ball volume
var cost_scale := 1.0 ## fractional multiplier applied once in SiphonSprayer.make_shot
var cooldown := 0.18 ## s before the next
var recoil := 0.6
var trajectory: StringName = &"stream" ## &"stream", &"mortar", &"jet" or &"cannonball"
var veneer := false
var veneer_scale := 3.0
var ribbon_len := 0.0
var pellets := 1
var bounces := 0
var echoes := 0
var sinks := false ## true: the shot cannot seed a raft on bare open sea
var splash := false ## true: stamps chemistry only, never builds solid voxels
var splash_radius := 1.35


## The base Stream shot of `material` carrying `state`.
static func stream(material: int, state: Dictionary) -> Shot:
	var s := Shot.new()
	s.material = material
	s.state = state
	return s


## Returns a copy of this shot with duplicated state.
func copy() -> Shot:
	var s := Shot.new()
	s.material = material
	s.state = state.duplicate()
	s.radius = radius
	s.speed = speed
	s.gravity = gravity
	s.cost = cost
	s.cost_scale = cost_scale
	s.cooldown = cooldown
	s.recoil = recoil
	s.trajectory = trajectory
	s.veneer = veneer
	s.veneer_scale = veneer_scale
	s.ribbon_len = ribbon_len
	s.pellets = pellets
	s.bounces = bounces
	s.echoes = echoes
	s.sinks = sinks
	s.splash = splash
	s.splash_radius = splash_radius
	return s
