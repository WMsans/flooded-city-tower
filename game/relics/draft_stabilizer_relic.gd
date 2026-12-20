class_name DraftStabilizerRelic
extends Relic
## While spraying, Cyclone wind push and shot deflection are reduced hyperbolically.


func id() -> StringName:
	return &"draft_stabilizer"


func title() -> String:
	return "Draft Stabilizer"


func blurb() -> String:
	return "Spraying anchors you against Cyclone wind."


func modify(stat: StringName, v: float) -> float:
	if stat != Stats.WIND_PUSH or sprayer == null or not sprayer.spraying:
		return v
	return v / (1.0 + 0.8 * stacks)


func tier() -> StringName:
	return &"uncommon"
