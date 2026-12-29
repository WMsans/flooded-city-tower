class_name WeatherShelter
extends RefCounted
## Lightweight overhead roof height-grid and leeward probe around the camera.

const GRID_SIZE := 9
const CELL_STEP := 4.0
const ROOF_RAY := 28.0
const UPDATE_HZ := 12.0
const OPEN_SKY := 100000.0
const HALF := GRID_SIZE >> 1

var roofed := false
var roof_y := OPEN_SKY
var leeward := false
var roof_cover := 0.0
var wind_cover := 0.0
var grid_origin_xz := Vector2.ZERO
var grid_span := GRID_SIZE * CELL_STEP
var roof_height_tex: ImageTexture

var _img: Image
var _heights := PackedFloat32Array()
var _accum := 0.0
var _scan := 0


func _init() -> void:
	_heights.resize(GRID_SIZE * GRID_SIZE)
	_heights.fill(OPEN_SKY)
	_img = Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	_sync_image()
	roof_height_tex = ImageTexture.create_from_image(_img)


func update(city: CityWorld, pos: Vector3, heading: Vector3, dt: float) -> void:
	var origin := Vector2(snappedf(pos.x, CELL_STEP), snappedf(pos.z, CELL_STEP))
	if origin != grid_origin_xz:
		_shift_grid(origin)
	roof_cover = move_toward(roof_cover, 1.0 if roofed else 0.0, 6.0 * dt)
	wind_cover = move_toward(wind_cover, 1.0 if leeward else 0.0, 5.0 * dt)
	if city == null or city.world == null:
		return
	_accum += dt
	var interval := 1.0 / UPDATE_HZ
	if _accum < interval:
		return
	_accum = fmod(_accum, interval)
	var center_hit := city.world.raycast(pos + Vector3.UP * 0.5, Vector3.UP, ROOF_RAY)
	roofed = not center_hit.is_empty()
	roof_y = float(center_hit.position.y) if roofed else OPEN_SKY
	_set_cell(HALF, HALF, roof_y)
	leeward = WindCone.sheltered(city, pos + Vector3.UP, heading)
	for _i in 9:
		var idx := _scan
		_scan = (_scan + 1) % (GRID_SIZE * GRID_SIZE)
		var ix := idx % GRID_SIZE
		var iz := floori(float(idx) / float(GRID_SIZE))
		var wx := grid_origin_xz.x + (ix - HALF) * CELL_STEP
		var wz := grid_origin_xz.y + (iz - HALF) * CELL_STEP
		var hit := city.world.raycast(Vector3(wx, pos.y, wz) + Vector3.UP * 0.5, Vector3.UP, ROOF_RAY)
		_heights[idx] = float(hit.position.y) if not hit.is_empty() else OPEN_SKY
	_sync_image()
	roof_height_tex.update(_img)


## Whether solid terrain within WindCone.SHELTER metres upwind shelters `at` from the wind.
func is_point_sheltered_wind(city: CityWorld, at: Vector3, heading: Vector3) -> bool:
	return WindCone.sheltered(city, at, heading)


func _shift_grid(origin: Vector2) -> void:
	var dx := int(roundf((origin.x - grid_origin_xz.x) / CELL_STEP))
	var dz := int(roundf((origin.y - grid_origin_xz.y) / CELL_STEP))
	if absi(dx) >= GRID_SIZE or absi(dz) >= GRID_SIZE:
		_heights.fill(OPEN_SKY)
	else:
		var old := _heights.duplicate()
		for iz in GRID_SIZE:
			for ix in GRID_SIZE:
				var ox := ix + dx
				var oz := iz + dz
				if ox >= 0 and ox < GRID_SIZE and oz >= 0 and oz < GRID_SIZE:
					_heights[iz * GRID_SIZE + ix] = old[oz * GRID_SIZE + ox]
				else:
					_heights[iz * GRID_SIZE + ix] = OPEN_SKY
	grid_origin_xz = origin
	_sync_image()
	roof_height_tex.update(_img)


func _set_cell(ix: int, iz: int, value: float) -> void:
	_heights[iz * GRID_SIZE + ix] = value


func _sync_image() -> void:
	for iz in GRID_SIZE:
		for ix in GRID_SIZE:
			_img.set_pixel(ix, iz, Color(_heights[iz * GRID_SIZE + ix], 0.0, 0.0, 1.0))
