extends Node
## Dusk and night told without a timer: the light goes, the sky darkens, the swell rises, and a siren sounds at dusk.

@export var city: CityWorld
@export var clock: RunClock

## phase: [sun energy, sky top, horizon, ambient energy, wave strength]
const LOOKS := {
	RunClock.DAY: [1.3, Color(0.36, 0.5, 0.72), Color(0.78, 0.82, 0.86), 1.15, 1.0],
	RunClock.DUSK: [0.7, Color(0.36, 0.26, 0.42), Color(0.95, 0.55, 0.32), 0.8, 1.8],
	RunClock.NIGHT: [0.12, Color(0.03, 0.04, 0.09), Color(0.12, 0.13, 0.2), 0.35, 2.6],
	RunClock.DAWN: [1.0, Color(0.42, 0.5, 0.7), Color(0.98, 0.78, 0.6), 1.0, 1.2],
}
const TURN := 20.0 ## seconds a change of light takes

var _siren: AudioStreamPlayer


func _ready() -> void:
	clock.phase_changed.connect(_to)
	_siren = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.5
	_siren.stream = gen
	_siren.volume_db = -8.0
	add_child(_siren)


func _to(phase: int) -> void:
	var look: Array = LOOKS[phase]
	var sky := city.environment.sky.sky_material as ProceduralSkyMaterial
	var t := create_tween().set_parallel()
	t.tween_property(city.sun, ^"light_energy", look[0], TURN)
	if sky:
		t.tween_property(sky, ^"sky_top_color", look[1], TURN)
		t.tween_property(sky, ^"sky_horizon_color", look[2], TURN)
	t.tween_property(city.environment, ^"ambient_light_energy", look[3], TURN)
	t.tween_method(func(v: float) -> void: city.flood.material.set_shader_parameter(&"wave_strength", v),
		city.flood.material.get_shader_parameter(&"wave_strength") if city.flood.material.get_shader_parameter(&"wave_strength") != null else 1.0, look[4], TURN)
	if phase == RunClock.DUSK:
		_sound_siren()


## A rising and falling wail, made here rather than loaded: four seconds of it.
func _sound_siren() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_siren.play()
	var pb := _siren.get_stream_playback() as AudioStreamGeneratorPlayback
	var rate := 22050.0
	var phase_acc := 0.0
	for i in int(rate * 4.0):
		var t := i / rate
		var hz := 520.0 + 220.0 * sin(t * TAU * 0.5)
		phase_acc += TAU * hz / rate
		var s := sin(phase_acc) * 0.35
		if pb.can_push_buffer(1):
			pb.push_frame(Vector2(s, s))
		else:
			await get_tree().process_frame
