class_name CameraFeel
extends Node
## Unified camera feel: trauma noise shake, spring-damped kicks, and named sustained pose/shudder channels.

@export var intensity: float = 1.0

const TRAUMA_DECAY := 1.65
const MAX_POS := Vector3(0.055, 0.055, 0.02)
const MAX_ROT := Vector3(deg_to_rad(2.4), deg_to_rad(1.8), deg_to_rad(3.6))
const SPRING_STIFFNESS := 210.0
const SPRING_DAMPING := 24.0
const CHANNEL_SMOOTH := 14.0

var pos_offset := Vector3.ZERO
var rot_offset := Vector3.ZERO
var fov_offset := 0.0

var _trauma := 0.0
var _noise_time := 0.0
var _source_last: Dictionary = {}

var _kick_pos := Vector3.ZERO
var _kick_pos_vel := Vector3.ZERO
var _kick_rot := Vector3.ZERO
var _kick_rot_vel := Vector3.ZERO
var _kick_fov := 0.0
var _kick_fov_vel := 0.0

var _channels: Dictionary = {}
var _chan_pos := Vector3.ZERO
var _chan_rot := Vector3.ZERO
var _chan_fov := 0.0

var _shudders: Dictionary = {}
var _shudder_time := 0.0
var _shud_pos := Vector3.ZERO
var _shud_roll := 0.0


func add_trauma(amount: float, source := &"", max_trauma := 1.0, min_interval := 0.0) -> void:
	if amount <= 0.0:
		return
	if source != &"" and min_interval > 0.0 and _source_last.has(source):
		if _noise_time - float(_source_last[source]) < min_interval:
			return
	var ceiling := clampf(max_trauma, 0.0, 1.0)
	if _trauma >= ceiling:
		return
	_trauma = minf(_trauma + amount, ceiling)
	if source != &"":
		_source_last[source] = _noise_time


func add_kick(pos_vel := Vector3.ZERO, rot_vel := Vector3.ZERO, fov_vel := 0.0,
		instant_pos := Vector3.ZERO, instant_rot := Vector3.ZERO, instant_fov := 0.0) -> void:
	_kick_pos_vel += pos_vel
	_kick_rot_vel += rot_vel
	_kick_fov_vel += fov_vel
	_kick_pos += instant_pos
	_kick_rot += instant_rot
	_kick_fov += instant_fov


func set_channel(id: StringName, pos := Vector3.ZERO, rot := Vector3.ZERO, fov := 0.0) -> void:
	_channels[id] = {"pos": pos, "rot": rot, "fov": fov}


func clear_channel(id: StringName) -> void:
	_channels.erase(id)


func set_shudder(id: StringName, strength: float, down_bias := 0.0) -> void:
	_shudders[id] = {"strength": strength, "down_bias": down_bias}


func clear_shudder(id: StringName) -> void:
	_shudders.erase(id)


func step(dt: float) -> void:
	var d := maxf(dt, 0.0)
	_trauma = maxf(_trauma - TRAUMA_DECAY * d, 0.0)
	_noise_time += d

	var shake := _trauma * _trauma
	var t := _noise_time
	var n_pos := Vector3(
		sin(t * 31.7) * 0.65 + sin(t * 17.3 + 1.1) * 0.35,
		sin(t * 27.1 + 2.3) * 0.65 + sin(t * 13.9 + 0.4) * 0.35,
		sin(t * 23.3 + 4.1) * 0.65 + sin(t * 11.7 + 2.0) * 0.35)
	var n_rot := Vector3(
		sin(t * 29.3 + 0.7) * 0.65 + sin(t * 13.1 + 2.9) * 0.35,
		sin(t * 24.7 + 1.6) * 0.65 + sin(t * 12.7 + 4.3) * 0.35,
		sin(t * 33.1 + 3.2) * 0.65 + sin(t * 15.3 + 0.9) * 0.35)
	var trauma_pos := Vector3(n_pos.x * MAX_POS.x, n_pos.y * MAX_POS.y, n_pos.z * MAX_POS.z) * shake
	var trauma_rot := Vector3(n_rot.x * MAX_ROT.x, n_rot.y * MAX_ROT.y, n_rot.z * MAX_ROT.z) * shake

	var sdt := minf(d, 0.05)
	_kick_pos_vel += (-SPRING_STIFFNESS * _kick_pos - SPRING_DAMPING * _kick_pos_vel) * sdt
	_kick_pos += _kick_pos_vel * sdt
	_kick_rot_vel += (-SPRING_STIFFNESS * _kick_rot - SPRING_DAMPING * _kick_rot_vel) * sdt
	_kick_rot += _kick_rot_vel * sdt
	_kick_fov_vel += (-SPRING_STIFFNESS * _kick_fov - SPRING_DAMPING * _kick_fov_vel) * sdt
	_kick_fov += _kick_fov_vel * sdt
	if _kick_pos.length_squared() < 1e-10 and _kick_pos_vel.length_squared() < 1e-10:
		_kick_pos = Vector3.ZERO
		_kick_pos_vel = Vector3.ZERO
	if _kick_rot.length_squared() < 1e-10 and _kick_rot_vel.length_squared() < 1e-10:
		_kick_rot = Vector3.ZERO
		_kick_rot_vel = Vector3.ZERO
	if absf(_kick_fov) < 1e-6 and absf(_kick_fov_vel) < 1e-6:
		_kick_fov = 0.0
		_kick_fov_vel = 0.0

	var k := 1.0 - exp(-CHANNEL_SMOOTH * sdt)
	var chan_target_pos := Vector3.ZERO
	var chan_target_rot := Vector3.ZERO
	var chan_target_fov := 0.0
	for entry: Dictionary in _channels.values():
		var ep: Vector3 = entry.pos
		var er: Vector3 = entry.rot
		chan_target_pos += ep
		chan_target_rot += er
		chan_target_fov += float(entry.fov)
	_chan_pos = _chan_pos.lerp(chan_target_pos, k)
	_chan_rot = _chan_rot.lerp(chan_target_rot, k)
	_chan_fov = lerpf(_chan_fov, chan_target_fov, k)
	if _channels.is_empty() and _chan_pos.length_squared() < 1e-10 and _chan_rot.length_squared() < 1e-10 and absf(_chan_fov) < 1e-6:
		_chan_pos = Vector3.ZERO
		_chan_rot = Vector3.ZERO
		_chan_fov = 0.0

	var shud_target_pos := Vector3.ZERO
	var shud_target_roll := 0.0
	if not _shudders.is_empty():
		_shudder_time += d
		var strength := 0.0
		var down_bias := 0.0
		for entry: Dictionary in _shudders.values():
			strength += float(entry.strength)
			down_bias = maxf(down_bias, float(entry.down_bias))
		shud_target_pos = Vector3(
			sin(_shudder_time * 48.0) * 0.015,
			cos(_shudder_time * 37.0) * 0.015,
			0.0) * strength
		shud_target_pos.y -= absf(sin(_shudder_time * 52.0)) * 0.02 * down_bias * strength
		shud_target_roll = sin(_shudder_time * 41.0) * deg_to_rad(1.2) * strength
	_shud_pos = _shud_pos.lerp(shud_target_pos, k)
	_shud_roll = lerpf(_shud_roll, shud_target_roll, k)
	if _shudders.is_empty() and _shud_pos.length_squared() < 1e-10 and absf(_shud_roll) < 1e-6:
		_shud_pos = Vector3.ZERO
		_shud_roll = 0.0

	var scale := maxf(intensity, 0.0)
	pos_offset = (trauma_pos + _kick_pos + _chan_pos + _shud_pos) * scale
	rot_offset = (trauma_rot + _kick_rot + _chan_rot + Vector3(0.0, 0.0, _shud_roll)) * scale
	fov_offset = (_kick_fov + _chan_fov) * scale


func reset() -> void:
	_trauma = 0.0
	_noise_time = 0.0
	_source_last.clear()
	_kick_pos = Vector3.ZERO
	_kick_pos_vel = Vector3.ZERO
	_kick_rot = Vector3.ZERO
	_kick_rot_vel = Vector3.ZERO
	_kick_fov = 0.0
	_kick_fov_vel = 0.0
	_channels.clear()
	_chan_pos = Vector3.ZERO
	_chan_rot = Vector3.ZERO
	_chan_fov = 0.0
	_shudders.clear()
	_shudder_time = 0.0
	_shud_pos = Vector3.ZERO
	_shud_roll = 0.0
	pos_offset = Vector3.ZERO
	rot_offset = Vector3.ZERO
	fov_offset = 0.0


static func shake_at(tree: SceneTree, origin: Vector3, max_radius: float, peak_trauma: float,
		kick_strength := 0.0, source := &"", max_trauma := 1.0) -> void:
	if tree == null or max_radius <= 0.0 or peak_trauma <= 0.0:
		return
	for node in tree.get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or not p.is_local or p.state == Player.DEAD or not p.active or p.camera == null:
			continue
		var feel := p.get(&"camera_feel") as CameraFeel
		if feel == null:
			continue
		var d := p.camera.global_position.distance_to(origin)
		if d >= max_radius:
			continue
		var falloff := pow(1.0 - d / max_radius, 2.0)
		feel.add_trauma(peak_trauma * falloff, source, max_trauma)
		if kick_strength > 0.0:
			var away := p.camera.global_position - origin
			if away.length_squared() > 0.0001:
				var local_away := p.camera.global_basis.inverse() * away.normalized()
				feel.add_kick(local_away * kick_strength * falloff * 12.0)
