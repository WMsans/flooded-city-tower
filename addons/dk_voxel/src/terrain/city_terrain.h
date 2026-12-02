// The flooded city: a foundation ringed by three clusters of towers, a landmark, and a skyline to the horizon.
// Godot-free. Everything is a pure function of the seed and the place.
#pragma once
#include "core/voxel_generator.h"

#include <string>
#include <vector>

namespace dkv {

// The ids of game/materials/city_materials.tres, in order.
enum CityMaterial : uint8_t {
	CITY_RUBBLE,
	CITY_CONCRETE,
	CITY_TIMBER,
	CITY_STEEL,
	CITY_ICE,
	CITY_FUEL,
	CITY_WATER,
	CITY_BROKEN_CONCRETE,
	CITY_RUBBER,
	CITY_FOAM,
	CITY_CHAR,
	CITY_FOUNDATION,
	CITY_SLUDGE,
	CITY_PERMAFROST,
	CITY_BRICK,
	CITY_OVERGROWTH,
	CITY_ROCK,
	CITY_SAND,
	CITY_RUSTED_STEEL,
	CITY_MATERIALS,
};

struct CityTower {
	enum Kind : uint8_t { TOWER, LANDMARK, SKYLINE };
	float x0 = 0, z0 = 0, x1 = 0, z1 = 0, roof = 0; // whole metres; `roof` is the top of the roof slab
	int cluster = -1; // 0..2, -1 outside the clusters
	Kind kind = TOWER;
	uint32_t id = 0; // hashes everything inside
};

struct CityTerrain : Generator {
	uint32_t seed = 0;
	std::vector<CityTower> towers; // the clusters' and the landmark; the skyline is hashed where it is asked for

	bool fair = false; // the layout passed its own rules (spacing and sightlines)

	explicit CityTerrain(uint32_t seed);
	void generate_block(const int origin[3], float cell, Voxel out[512]) const override;
	Voxel voxel(int x, int y, int z, float cell) const; // the one voxel, as generate_block makes it
	bool solid(Vec3 p) const;
	// Standing points for one kind of thing (crate, drum, tank, slab, backpack, player, core): clear of solids, with
	// floor 1.2 m below.
	std::vector<Vec3> spawn_points(const std::string &kind) const;

private:
	bool lay_out(uint32_t attempt);
	bool sightlines() const;
	void skyline(float x0, float z0, float x1, float z1, std::vector<CityTower> &out) const;
	void near_towers(const float lo[2], const float hi[2], std::vector<CityTower> &out) const;
	Voxel voxel_at(const Vec3 &p, float cell, const std::vector<CityTower> &near) const;
};

} // namespace dkv
