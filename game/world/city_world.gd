class_name CityWorld
extends Node3D
## The city of one run: the voxel world, the bonds and bridge that make its pieces buildable, the flood, and the look.

signal ready_to_play ## the foundation is meshed and solid

@export var run_seed := 0

var generator := CityTerrainGenerator.new()

@onready var world: VoxelWorld = $World
@onready var bonds: BondServer = $Bonds
@onready var bridge: VoxelBridge = $Bridge
@onready var flood: Flood = $Flood
@onready var parts: Node3D = $Parts
@onready var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
@onready var sun: DirectionalLight3D = $Sun


func _ready() -> void:
	generator.seed = run_seed
	world.generator = generator
	world.set_meta(&"tk_anchor", true)
	world.reset()
	flood.level = 0.0
	if DisplayServer.get_name() != "headless": # the effects need a renderer
		_build_look()
	_wait_ready()


func foundation_aabb() -> AABB:
	return AABB(Vector3(-8, -14, -8), Vector3(16, 16, 16))


func _wait_ready() -> void:
	while not world.is_area_ready(foundation_aabb().grow(8.0), true):
		await get_tree().process_frame
		if not is_inside_tree():
			return
	ready_to_play.emit()


## The cel look, the flood's view of the scene behind it, and the underwater effect, in the order they must run.
func _build_look() -> void:
	var copy := VoxelSceneColorEffect.new()
	copy.material = flood.material
	var cel := CelEffect.new()
	cel.outline_color = Color(0.219, 0.219, 0.3)
	cel.thickness = 2.0
	cel.depth_threshold = 2.0
	cel.scene_color = copy
	var under := VoxelUnderwaterEffect.new()
	var c := Compositor.new()
	c.compositor_effects = [cel, copy, under] as Array[CompositorEffect]
	($WorldEnvironment as WorldEnvironment).compositor = c
	($Underwater as FloodUnderwater).effect = under
	cel.light(world.material, sun, environment)
