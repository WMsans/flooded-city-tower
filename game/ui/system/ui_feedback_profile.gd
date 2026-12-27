class_name UiFeedbackProfile
extends Resource
## One UI feedback kind as data: what a beat does to the target. The `.tres` files under
## game/ui/system/profiles/ are the tuning surface; UiFeedback reads them and nothing else.
## The two kick fields are beat amplitudes, not impulses: `scale_kick` is how far the scale moves
## from 1.0 (0.10 = ten percent), and `rotation_kick_deg` is that tilt in degrees — a magnitude, so
## the dispatcher picks the sign per play.

@export var scale_kick: float = 0.0
@export var rotation_kick_deg: float = 0.0
@export var flash_color: Color = Color(1, 1, 1, 0)
@export var flash_duration: float = 0.0
