class_name Mat
## The ids of city_materials.tres, in order; CityMaterial in the generator's city_terrain.h is the same list.

const RUBBLE := 0
const CONCRETE := 1
const TIMBER := 2
const STEEL := 3
const GLASS := 4
const ICE := 5
const FUEL := 6
const WATER := 7
const BROKEN_CONCRETE := 8
const RUBBER := 9
const FOAM := 10
const CHAR := 11
const FOUNDATION := 12
const SLUDGE := 13
const PERMAFROST := 14


static func set_() -> VoxelMaterialSet:
	return load("res://game/materials/city_materials.tres")
