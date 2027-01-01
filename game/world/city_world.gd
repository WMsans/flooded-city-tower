class_name CityWorld
extends Node3D
## The city of one run: the voxel world, the bodies of its loose pieces, the flood, and the look.

signal ready_to_play ## ready_box is meshed and solid

@export var run_seed := 0 ## -1: a new one, picked at random
@export var flat_room := false ## debug room: skip city generation, build a white test arena instead

var generator := CityTerrainGenerator.new()
var ready_box := AABB(Vector3(-2.8, -14, -2.8), Vector3(5.6, 16, 5.6)) ## what must be meshed before play: the foundation, or where a run starts
var visible_ready_box := AABB() ## what must be meshed before play, collision not needed

@onready var world: VoxelWorld = $World
@onready var bodies: Bodies = $Bodies
@onready var built: Built = $Built
@onready var debris: TerrainDebris = $Debris
@onready var flood: Flood = $Flood
@onready var erosion: Erosion = $Erosion
@onready var sea_ice: SeaIce = $SeaIce
@onready var blast: Blast = $Blast
@onready var charged_rubber: ChargedRubber = $ChargedRubber
@onready var hazards: FloodHazards = $FloodHazards
@onready var landmarks: Landmarks = $Landmarks
@onready var world_hazards: WorldHazards = $WorldHazards
@onready var pickups: Pickups = $Pickups
@onready var toy_props: ToyProps = $ToyProps
@onready var parts: Node3D = $Parts
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var environment: Environment = world_environment.environment
@onready var sun: DirectionalLight3D = $Sun
@onready var moon: DirectionalLight3D = $Moon
@onready var underwater: FloodUnderwater = $Underwater

func _ready() -> void:
	if flat_room:
		_ready_flat_room()
		return
	Geyser.reset_cooldowns()
	if run_seed < 0:
		run_seed = randi()
	generator.seed = run_seed
	debris.seed_for(run_seed)
	world.generator = generator
	world.add_to_group(&"dk_world")
	add_to_group(&"city")
	world.reset()
	flood.level = 0.0
	landmarks.lay()
	world_hazards.lay()
	pickups.lay()
	toy_props.lay()
	for rule in [ContactRules, Magnet, Sight, OilSplatter]: # what pieces do to each other where they touch
		var n: Node = rule.new()
		n.name = rule.get_global_name()
		n.city = self
		add_child(n)
	if DisplayServer.get_name() != "headless": # the effects need a renderer
		_build_look()
	_wait_ready()


func foundation_aabb() -> AABB:
	return AABB(Vector3(-2.8, -14, -2.8), Vector3(5.6, 16, 5.6))


func _ready_flat_room() -> void:
	Geyser.reset_cooldowns()
	add_to_group(&"city")
	world.add_to_group(&"dk_world")
	world.generator = null
	world.far_levels = 0
	world.material_set = Mat.set_()
	world.cell_size = 0.5
	world.reset()
	# Endless worlds only edit loaded chunks: let the room's air chunks stream in before building it.
	var room_box := AABB(Vector3(-60, -8, -60), Vector3(120, 32, 120))
	while not world.is_area_ready(room_box, false):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_build_flat_room()
	flood.level = -2.0
	flood.harmful = false
	for rule in [ContactRules, Magnet, Sight, OilSplatter]:
		var n: Node = rule.new()
		n.name = rule.get_global_name()
		n.city = self
		add_child(n)
	ready_box = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	visible_ready_box = AABB()
	if DisplayServer.get_name() != "headless" and world_environment.compositor:
		_build_look()
		var atmo := find_atmosphere_effect()
		if atmo:
			atmo.set_state(AtmosphereState.new())
	_wait_ready()


func _build_flat_room() -> void:
	world.build_box(Transform3D(Basis(), Vector3(0, -4, 0)), Vector3(60, 4, 60), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(0, 12, -47)), Vector3(50, 12, 1), Mat.CONCRETE, true)
	world.build_box(Transform3D(Basis(), Vector3(0, 12, 36)), Vector3(30, 12, 1), Mat.CONCRETE, true)
	world.dig_box(Transform3D(Basis(), Vector3(-35, -2.5, 15)), Vector3(10, 3.5, 10), 255, true)


func _wait_ready() -> void:
	while true:
		var solid := world.is_area_ready(ready_box.grow(8.0), true)
		var visible := not visible_ready_box.has_volume() or world.is_area_ready(visible_ready_box, false)
		if solid and visible:
			break
		await get_tree().process_frame
		if not is_inside_tree():
			return
	ready_to_play.emit()


## Returns the post-cel AtmosphereEffect in this scene's WorldEnvironment compositor, or null if absent.
func find_atmosphere_effect() -> AtmosphereEffect:
	if not world_environment or not world_environment.compositor:
		return null
	for effect in world_environment.compositor.compositor_effects:
		if effect is AtmosphereEffect:
			return effect
	return null


## Lights the scene for the cel look placed in this scene's WorldEnvironment (its compositor holds the cel effect,
## the atmosphere effect, the flood's scene copy and the underwater effect, in the order they must run).
func _build_look() -> void:
	if not world_environment.compositor:
		return
	for effect in world_environment.compositor.compositor_effects:
		if effect is CelEffect:
			effect.light(world.material, sun, environment)
			moon.light_specular = 0.0
		elif effect is VoxelSceneColorEffect and flood != null and flood.material != null:
			# Flood duplicates its material in _ready, so point the copy at the live one for SSR/refraction.
			effect.material = flood.material
