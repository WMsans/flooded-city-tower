class_name WeatherContext
extends RefCounted
## Per-frame read-only snapshot handed to weather visuals.

var city: CityWorld
var weather: Weather
var clock: RunClock
var cam_pos := Vector3.ZERO
var cam_forward := Vector3.FORWARD
var flood_level := 0.0
var heading := Vector3.FORWARD
var upwind_dir := Vector3.BACK
var sun_dir := Vector3.UP
var moon_dir := Vector3.DOWN
var light_dir := Vector3.UP
var sky_luminance := 1.0
var fog_color := Color.WHITE
var fog_blend := 0.0
var approach := 0.0
var ramp := 0.0
var squall_phase := &"lull"
var squall_intensity := 0.35
var altitude_visual := 0.55
var altitude_force := 0.1
var underwater := false
var shelter: WeatherShelter
var time := 0.0
var dt := 0.0
