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
const GLASS := 24 ## brittle panes on walls, floating islands and the spire; also forged from sand

const REFINE_HEAT := 850.0 ## temperature in degrees C required to refine sand or rusted steel (matches chem.h REFINE_HEAT)
const REFINE_TIME := 4.0 ## seconds at or above REFINE_HEAT needed to refine (matches chem.h REFINE_TIME)

## Curated readable swatch for every Mat id (0..24): textured materials like Rubble and Concrete
## have white color_a/color_b in city_materials.tres, so color cannot be read from the definitions.
const COLORS := {
	RUBBLE: Color("#8c857b"),
	CONCRETE: Color("#9aa6b2"),
	TIMBER: Color("#b57642"),
	STEEL: Color("#6c8399"),
	ICE: Color("#9fe8ff"),
	FUEL: Color("#cf3a3a"),
	WATER: Color("#399ce8"),
	BROKEN_CONCRETE: Color("#79848f"),
	RUBBER: Color("#434954"),
	FOAM: Color("#ecd287"),
	CHAR: Color("#2c282a"),
	FOUNDATION: Color("#6b665e"),
	SLUDGE: Color("#5a6345"),
	PERMAFROST: Color("#7fa9bd"),
	BRICK: Color("#b85741"),
	OVERGROWTH: Color("#4fa359"),
	ROCK: Color("#7f7a70"),
	SAND: Color("#d9bc7a"),
	RUSTED_STEEL: Color("#9e5b40"),
	MOSS_STONE: Color("#6f7f68"),
	CLIFF_ROCK: Color("#7d756a"),
	FOLIAGE: Color("#3a7d44"),
	SNOW: Color("#eef7fc"),
	WEATHERED_STONE: Color("#a39b8b"),
	GLASS: Color("#bceef5"),
}


static var _cache: VoxelMaterialSet = null

## Returns the shared city material set. Kept alive for the process: every load of the .tres re-reads its 92
## textures (1.5 s), and the HUD, the city and its world all ask for it.
static func set_() -> VoxelMaterialSet:
	if _cache != null:
		return _cache
	_cache = load("res://game/materials/city_materials.tres")
	return _cache


static func color(mat_id: int, fallback: VoxelMaterialDef = null, default_color := Color.WHITE) -> Color:
	if COLORS.has(mat_id):
		return COLORS[mat_id]
	if fallback != null:
		return fallback.color_a.lerp(fallback.color_b, 0.5)
	return default_color
