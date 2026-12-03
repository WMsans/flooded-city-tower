class_name TowerCore
extends RigidBody3D
## The Core. Infinitely heavy to everything but the tower and terrain: devices may not push anything it is part of
## (tk_unliftable), and its mass leaves blows, springs, blasts and water nothing to move. Only the hand moves it, and
## only by GameHand's rule. Secured while glued to anchored structure; lost when it drowns or is destroyed.

signal lost(reason: StringName) ## &"drowned" or &"destroyed", once

const MASS := 1000000.0

@export var city: CityWorld

var health := 100.0
var _lost := false
var _hurt_at := -10.0

@onready var _light: OmniLight3D = $Light
@onready var _glow: MeshInstance3D = $Heart


func _ready() -> void:
	mass = MASS
	set_meta(&"tk_unliftable", true)
	add_to_group(&"core")


func is_secured() -> bool:
	return city != null and not city.bonds.get_bonds(self).is_empty() and city.bonds.is_anchored(self)


func hurt(amount: float) -> void:
	if _lost or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_hurt_at = _now()
	if health == 0.0:
		_lose(&"destroyed")


func _physics_process(_dt: float) -> void:
	if not _lost and city and city.flood.depth_at(_centre()) > 0.0:
		_lose(&"drowned")


func _process(_dt: float) -> void:
	var t := _now()
	var color := Color(1.0, 0.98, 0.92)
	var energy := 1.6
	if t - _hurt_at < 1.0:
		color = Color(1.0, 0.15, 0.1)
	elif not is_secured():
		color = Color(1.0, 0.62, 0.15)
		energy = 1.0 + 0.6 * sin(t * 5.0)
	_light.light_color = color
	_light.light_energy = energy
	(_glow.material_override as StandardMaterial3D).emission = color


func _centre() -> Vector3:
	return city.bonds.get_part_transform(self).origin if city.bonds.body_of(self) else global_position


func _lose(why: StringName) -> void:
	_lost = true
	lost.emit(why)


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
