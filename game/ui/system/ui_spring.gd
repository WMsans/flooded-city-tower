class_name UiSpring
extends RefCounted
## One damped spring per scalar: the settle behind UI juice and the smooth chase of bar segments.
## Semi-implicit Euler at a fixed substep, so one frame's motion reads the same at any frame rate.

const MAX_OFFSET := 2.0
## A longer frame is split into substeps of at most this, which is what keeps a stiff spring from
## blowing up when one frame stalls.
const MAX_STEP := 1.0 / 120.0
# shortcut: a stalled frame simulates at most MAX_SUBSTEPS (2 s); a spring chasing a target across a
# multi-second stall can take an extra frame or two to catch up. Upgrade if a spring ever needs to
# track a stalled delta beyond 2 s in one call.
const MAX_SUBSTEPS := 240

var value: float
var velocity := 0.0
var rest: float
var stiffness := 400.0
var damping := 38.0
# The value never sits further than this from rest: a bound on the spring's own travel, so a
# stalled frame cannot fling it off. Juice springs keep the default; a long-travel chase can lift it.
var max_offset := MAX_OFFSET


func _init(rest_in: float) -> void:
	rest = rest_in
	value = rest_in


func step(delta: float) -> void:
	var remaining := delta
	var steps := 0
	while remaining > 0.0 and steps < MAX_SUBSTEPS:
		var h := minf(remaining, MAX_STEP)
		velocity += (-stiffness * (value - rest) - damping * velocity) * h
		value += velocity * h
		value = clampf(value, rest - max_offset, rest + max_offset)
		remaining -= h
		steps += 1
