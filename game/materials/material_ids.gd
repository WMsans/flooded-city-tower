class_name Mat
## The ids of city_materials.tres, in order; CityMaterial in the generator's city_terrain.h is the same list.

const RUBBLE := 0
const CONCRETE := 1
const TIMBER := 2
const STEEL := 3
const ICE := 4
const FUEL := 5
const WATER := 6
const BROKEN_CONCRETE := 7
const RUBBER := 8
const FOAM := 9
const CHAR := 10
const FOUNDATION := 11
const SLUDGE := 12
const PERMAFROST := 13
const BRICK := 14
const OVERGROWTH := 15
const ROCK := 16
const SAND := 17
const RUSTED_STEEL := 18
const MOSS_STONE := 19
const CLIFF_ROCK := 20
const FOLIAGE := 21
const SNOW := 22
const WEATHERED_STONE := 23
const GLASS := 24 ## the city places none; players bring it from elsewhere (see ENGINE_VERSIONS.md)

const REFINE_HEAT := 850.0 ## temperature in degrees C required to refine sand or rusted steel (matches chem.h REFINE_HEAT)
const REFINE_TIME := 4.0 ## seconds at or above REFINE_HEAT needed to refine (matches chem.h REFINE_TIME)


static func set_() -> VoxelMaterialSet:
	return load("res://game/materials/city_materials.tres")
