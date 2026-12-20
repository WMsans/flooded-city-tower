class_name Relic
extends RefCounted
## One kind of relic, found around the map and held for the run. One script per relic; one instance per player, with
## `stacks` counting how many were taken. Override `id` and whatever hooks it needs: every hook is a no-op by default.
## A relic may keep any state it likes (a counter, a timer): stats are folded when used, never cached.

var stacks := 1
var sprayer: SiphonSprayer ## its owner, set before on_gain


func id() -> StringName:
	return &""


func title() -> String:
	return String(id()).capitalize()


func blurb() -> String:
	return ""


func tier() -> StringName:
	return &"common"


func color() -> Color:
	return Relics.TIER_COLOR.get(tier(), Color.WHITE)


## Relative chance of being dealt (0 means never dealt at random).
func weight() -> float:
	return 1.0


## Picked up, or one more stack taken.
func on_gain() -> void:
	pass


## A stat (see Stats) as this relic changes it: `value` is what the relics before it left. Return it unchanged by default.
func modify(_stat: StringName, value: float) -> float:
	return value


## A shot is about to fly: change its radius, speed, cost, delivery, material...
func on_shot(_shot: Shot) -> void:
	pass


## A shot landed. hit = {kind: &"terrain"|&"fragment"|&"body"|&"water", position, normal, collider, material, units}.
func on_impact(_shot: Shot, _hit: Dictionary) -> void:
	pass


## A siphon pulse dug or took something. pulse = {source: &"terrain"|&"fragment"|&"shard"|&"water", point,
## removed: {material: m3}, gained: {material: units}, displaced: units pushed out of the tank}.
func on_siphon(_pulse: Dictionary) -> void:
	pass


func on_close_blast(_targets: Array) -> void:
	pass


func on_tick(_dt: float) -> void:
	pass


## Launched by Rubber, Charged Rubber, a Steam Geyser or a blast.
func on_bounce(_source: StringName) -> void:
	pass


## An airborne physics frame.
func on_air_tick(_dt: float) -> void:
	pass


## Landed: multiplier on the fall damage from `impact_speed` on `material`. 1.0 changes nothing.
func on_land(_material: int, _impact_speed: float, _built: bool) -> float:
	return 1.0
