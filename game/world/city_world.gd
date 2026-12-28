class_name CityWorld
extends Node3D
## The city of one run: the voxel world, the bodies of its loose pieces, the flood, and the look.

signal ready_to_play ## ready_box is meshed and solid

@export var run_seed := 0 ## -1: a new one, picked at random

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
@onready var pickups: Pickups = $Pickups
@onready var parts: Node3D = $Parts
@onready var world_environment: WorldEnvironment = $WorldEnvironment
@onready var environment: Environment = world_environment.environment
@onready var sun: DirectionalLight3D = $Sun
@onready var moon: DirectionalLight3D = $Moon
@onready var underwater: FloodUnderwater = $Underwater
var flotsam: Flotsam ## floating salvage on open water around players


func _ready() -> void:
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
	pickups.lay()
	flotsam = Flotsam.new()
	flotsam.name = &"Flotsam"
	flotsam.city = self
	add_child(flotsam)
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


## Lights the scene for the cel look placed in this scene's WorldEnvironment (its compositor holds the cel effect,
## the flood's scene copy and the underwater effect, in the order they must run).
func _build_look() -> void:
	if not world_environment.compositor:
		return
	for effect in world_environment.compositor.compositor_effects:
		if effect is CelEffect:
			effect.light(world.material, sun, environment)
			moon.light_specular = 0.0
