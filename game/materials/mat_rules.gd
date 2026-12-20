class_name MatRules
## Per-material gameplay rules: dry climbability, fall-damage tier, and scarcity.

const BOUNCE := 0.0
const SOFT := 0.15
const MEDIUM := 0.6
const HARD := 1.0
const LETHAL := 1.6

const CLIMBABLE := {
	Mat.RUBBLE: true,
	Mat.CONCRETE: false,
	Mat.TIMBER: true,
	Mat.STEEL: false,
	Mat.ICE: false,
	Mat.FUEL: false,
	Mat.WATER: false,
	Mat.BROKEN_CONCRETE: true,
	Mat.RUBBER: false,
	Mat.FOAM: true,
	Mat.CHAR: true,
	Mat.FOUNDATION: false,
	Mat.SLUDGE: false,
	Mat.PERMAFROST: true,
	Mat.BRICK: true,
	Mat.OVERGROWTH: true,
	Mat.ROCK: true,
	Mat.SAND: true,
	Mat.RUSTED_STEEL: false,
	Mat.MOSS_STONE: true,
	Mat.CLIFF_ROCK: true,
	Mat.FOLIAGE: true,
	Mat.SNOW: true,
	Mat.WEATHERED_STONE: true,
	Mat.GLASS: false,
}

const FALL_TIER := {
	Mat.RUBBLE: SOFT,
	Mat.CONCRETE: LETHAL,
	Mat.TIMBER: MEDIUM,
	Mat.STEEL: LETHAL,
	Mat.ICE: HARD,
	Mat.FUEL: MEDIUM,
	Mat.WATER: BOUNCE,
	Mat.BROKEN_CONCRETE: MEDIUM,
	Mat.RUBBER: BOUNCE,
	Mat.FOAM: SOFT,
	Mat.CHAR: SOFT,
	Mat.FOUNDATION: LETHAL,
	Mat.SLUDGE: SOFT,
	Mat.PERMAFROST: HARD,
	Mat.BRICK: LETHAL,
	Mat.OVERGROWTH: SOFT,
	Mat.ROCK: LETHAL,
	Mat.SAND: SOFT,
	Mat.RUSTED_STEEL: LETHAL,
	Mat.MOSS_STONE: LETHAL,
	Mat.CLIFF_ROCK: LETHAL,
	Mat.FOLIAGE: SOFT,
	Mat.SNOW: SOFT,
	Mat.WEATHERED_STONE: LETHAL,
	Mat.GLASS: HARD,
}

const SCARCITY := {
	Mat.RUBBLE: &"abundant",
	Mat.CONCRETE: &"abundant",
	Mat.TIMBER: &"localized",
	Mat.STEEL: &"abundant",
	Mat.ICE: &"localized",
	Mat.FUEL: &"scarce",
	Mat.WATER: &"abundant",
	Mat.BROKEN_CONCRETE: &"common",
	Mat.RUBBER: &"scarce",
	Mat.FOAM: &"localized",
	Mat.CHAR: &"emergent",
	Mat.FOUNDATION: &"abundant",
	Mat.SLUDGE: &"emergent",
	Mat.PERMAFROST: &"emergent",
	Mat.BRICK: &"abundant",
	Mat.OVERGROWTH: &"common",
	Mat.ROCK: &"common",
	Mat.SAND: &"localized",
	Mat.RUSTED_STEEL: &"common",
	Mat.MOSS_STONE: &"common",
	Mat.CLIFF_ROCK: &"common",
	Mat.FOLIAGE: &"common",
	Mat.SNOW: &"localized",
	Mat.WEATHERED_STONE: &"common",
	Mat.GLASS: &"localized",
}


## Whether a dry vertical face of this material holds climbing grip.
static func climbable(m: int) -> bool:
	return bool(CLIMBABLE.get(m, false))


## Fall-damage multiplier for landing on this material (unknown/-1 defaults to HARD).
static func fall_tier(m: int) -> float:
	return float(FALL_TIER.get(m, HARD))


## Material hardness from city_materials.tres (unknown/out-of-range defaults to 0).
static func hardness(m: int) -> int:
	var set_ := Mat.set_()
	if set_ == null:
		return 0
	var defs := set_.materials
	if m < 0 or m >= defs.size():
		return 0
	var def: VoxelMaterialDef = defs[m]
	return def.hardness if def != null else 0


## World scarcity tier for this material.
static func scarcity(m: int) -> StringName:
	return SCARCITY.get(m, &"common")
