// The terrain generation profiles shipped with the addon, as VoxelGenerator resources. A game with its own
// terrain adds its generators beside these (or instead of them) and registers them the same way.
#pragma once
#include "core/voxel_resources.h"
#include "city_terrain.h"

#include <godot_cpp/variant/packed_vector3_array.hpp>

// Today's hills, caves and ore.
class DemoTerrainGenerator : public VoxelGenerator {
	GDCLASS(DemoTerrainGenerator, VoxelGenerator)

	uint32_t seed = 7;
	float height = 64.0f;

public:
	std::shared_ptr<const dkv::Generator> create_generator() const override;

	void set_seed(uint32_t p_seed) { seed = p_seed; }
	uint32_t get_seed() const { return seed; }
	void set_height(float p_height) { height = p_height; }
	float get_height() const { return height; }

protected:
	static void _bind_methods();
};

// A hand-made level exported from Blender (tools/blender/dkv_export.py): a .dkvl file of voxelized parts.
// Outside the level is air. Size a bounded VoxelWorld with get_level_size() to hold all of it.
class LevelTerrainGenerator : public VoxelGenerator {
	GDCLASS(LevelTerrainGenerator, VoxelGenerator)

	String level_path;
	mutable std::shared_ptr<const dkv::Generator> loaded; // the last load, for the size and spawn getters

public:
	// Reads the file again every time, so a re-export applies on the next VoxelWorld.reset().
	std::shared_ptr<const dkv::Generator> create_generator() const override;

	void set_level_path(const String &p) { level_path = p; loaded.reset(); }
	String get_level_path() const { return level_path; }
	Vector3 get_level_size() const;
	Vector3 get_spawn_point() const;

protected:
	static void _bind_methods();
};

// This game's city (local to this project's copy of the addon; see ENGINE_VERSIONS.md).
class CityTerrainGenerator : public VoxelGenerator {
	GDCLASS(CityTerrainGenerator, VoxelGenerator)

	int64_t seed = 0;
	mutable std::shared_ptr<const dkv::CityTerrain> city; // for the queries; laid out once per seed

	const dkv::CityTerrain &get_city() const;

public:
	std::shared_ptr<const dkv::Generator> create_generator() const override;

	void set_seed(int64_t v) { seed = v; city.reset(); } // any int: taken modulo 2^32
	int64_t get_seed() const { return seed; }
	bool is_solid(Vector3 pos) const;
	bool is_solid_lod(Vector3 pos, float cell) const;
	int get_material(Vector3 pos, float cell = 0.5f) const;
	// Yaw (radians) of the Starter Pier: local +X points from (0, 0, 0) toward the closest island.
	float get_starter_pier_yaw() const;
	// Outdoor standing points for crate, crate_low, crate_mid, crate_high, drum, tank, slab, backpack, player, core or starter_relic.
	PackedVector3Array get_spawn_points(const StringName &kind) const;
	// Structured chest spots: {at: Vector3, tier: StringName, buried: bool, lock_mode: int, yaw: float, tilt: Vector2, poi_index: int}.
	Array get_chest_spots() const;
	// Pure deterministic tile sites for (gx, gz): {tile, domain, chests, hazards, toys, collapsibles}, or {} if empty.
	Dictionary get_tile_sites(int gx, int gz) const;
	// Deterministic POI-level sites: {hazards, toys, collapsibles}.
	Dictionary get_poi_sites() const;
	// Tile grid pitch in metres (matches BLDG_PITCH = 30.0).
	float get_tile_pitch() const;
	// Placed feature voxels, not standing points: rubber_pocket (waterline fender) or rubber_high (high cache).
	PackedVector3Array get_feature_points(const StringName &kind) const;
	// {aabb, kind (island, ship, wall, floating_island, spire, ruin_cluster), tier, center} for each non-skyline POI.
	Array get_pois() const;
	// Compatibility wrapper returning non-skyline POIs (mapping spire -> landmark).
	Array get_towers() const;

protected:
	static void _bind_methods();
};

// Registers the classes above. Call after dk_voxel_register_types().
void dk_voxel_register_terrain();
