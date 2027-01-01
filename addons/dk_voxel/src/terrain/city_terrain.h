// The flooded archipelago: a central foundation ringed by five POI tiers (islands, ships, walls, floating islands,
// beacon spire), solid ruined building hills, PEAK-style random exterior props, and a skyline to the horizon.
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
	CITY_MOSS_STONE,
	CITY_CLIFF_ROCK,
	CITY_FOLIAGE,
	CITY_SNOW,
	CITY_WEATHERED_STONE,
	CITY_GLASS, // brittle panes on walls, floating islands and the spire
	CITY_MATERIALS,
};

struct CityProp {
	enum Shape : uint8_t { OBB, CYLINDER, ROCK_BLOB };
	Shape shape = OBB;
	Vec3 pos{0, 0, 0};
	Vec3 half_extents{1, 1, 1};
	Vec3 rot_axis{0, 1, 0};
	float rot_angle = 0.0f;
	uint8_t material = CITY_CONCRETE;
	float noise_amp = 0.0f;
	float blend_k = 0.0f; // > 0: smooth-union radius (m) so rock/foliage clusters fuse into cohesive formations
	bool carve = false;
	Vec3 bmin{0, 0, 0}, bmax{0, 0, 0};
};

struct CityPOI {
	enum Kind : uint8_t { ISLAND, SHIP, WALL, FLOATING_ISLAND, SPIRE, RUIN_CLUSTER, SKYLINE, OCEAN_SITE };
	Kind kind = ISLAND;
	Vec3 center{0, 0, 0};
	Vec3 size{16, 16, 16}; // local extents (x, y, z) before yaw rotation
	float yaw = 0.0f;
	float base_y = -14.0f;
	float roof_y = 12.0f;
	Vec3 bmin{0, 0, 0}, bmax{0, 0, 0}; // world AABB enclosing macro shape and props
	int tier = 1;
	uint32_t id = 0;
	std::vector<CityProp> props;
	std::vector<Vec3> pedestal_tops; // crate spot standing points atop this POI's thin support columns
};

struct CityChestSpot {
	Vec3 pos{0, 0, 0}; // resting surface base (visible) or recessed base inside SDF mound (buried)
	uint8_t tier = 0; // 0 = starter_relic, 1 = crate_low, 2 = crate_mid, 3 = crate_high
	bool buried = false;
	uint8_t lock_mode = 0; // 0 = OPEN_AIR, 1 = BURIED_MOUND, 2 = ENCASED_VISIBLE
	float yaw = 0.0f;
	float tilt_x = 0.0f;
	float tilt_z = 0.0f;
	int poi_index = -1; // index into CityTerrain::pois (-1 for starter pier)
};

struct CityHazardSite {
	std::string id;
	Vec3 pos{0, 0, 0};
	Vec3 normal{0, 1, 0};
	float yaw = 0.0f;
	uint8_t slot = 0; // 0=den_interior, 1=pit_cap, 2=floor, 3=wall, 4=overhang, 5=bridge_gap, 6=ocean_deck
	int poi_index = -1;
};

struct CityToySite {
	std::string id;
	Vec3 pos{0, 0, 0};
	Vec3 approach{0, 0, 1};
	uint8_t slot = 0; // 0=open, 1=encased
};

struct CityCollapsibleSite {
	std::string id;
	Vec3 support_min{0, 0, 0}, support_max{0, 0, 0};
	Vec3 upper_min{0, 0, 0}, upper_max{0, 0, 0};
	float threshold = 0.10f;
};

struct CityTerrain : Generator {
	static constexpr float TILE_PITCH = 30.0f; // matches BLDG_PITCH (20.0f * WORLD_SCALE)

	struct TileSites {
		int gx = 0;
		int gz = 0;
		std::string domain; // "skyline" or "ocean"
		std::vector<CityChestSpot> chests;
		std::vector<CityHazardSite> hazards;
		std::vector<CityToySite> toys;
		std::vector<CityCollapsibleSite> collapsibles;
		bool empty() const {
			return chests.empty() && hazards.empty() && toys.empty() && collapsibles.empty();
		}
	};

	uint32_t seed = 0;
	uint64_t instance_id = 0;
	std::vector<CityPOI> pois; // non-skyline POIs; dense building-triangle ranges are hashed on demand
	std::vector<CityChestSpot> chest_spots; // deterministic chest spots (starter + spaced visible + SDF buried)
	std::vector<CityHazardSite> poi_hazard_sites; // deterministic hazard anchors on POIs and obstacles
	std::vector<CityToySite> poi_toy_sites; // deterministic toy anchors (open or encased)
	std::vector<CityCollapsibleSite> poi_collapsibles; // deterministic collapsible structure zones

	bool fair = false; // the layout passed its clearance rules
	float starter_pier_yaw = 0.0f; // local +X aims from (0, 0, 0) toward the closest island
	Vec3 starter_relic_point{10.5f, 4.0f, 0.0f}; // standing point atop the starter pier plinth

	explicit CityTerrain(uint32_t seed);
	void generate_block(const int origin[3], float cell, Voxel out[512]) const override;
	std::unique_ptr<SdfSampler> make_sdf_sampler(const Vec3 &lo, const Vec3 &hi) const override;
	int uniform_region(const Vec3 &lo, const Vec3 &hi) const override;
	Voxel voxel(int x, int y, int z, float cell) const; // the one voxel, as generate_block makes it
	bool solid(Vec3 p, float cell = 0.5f) const;
	uint8_t material(Vec3 p, float cell = 0.5f) const; // solid voxel's material, or 255 for air
	// Outdoor standing points for one kind of thing (crate, crate_low, crate_mid, crate_high, drum, tank, slab,
	// backpack, player, core): clear of solids, with floor 1.2 m below.
	std::vector<Vec3> spawn_points(const std::string &kind) const;
	// Positions of placed world features, not standing points: "rubber_pocket" is the solid CITY_RUBBER voxel of a
	// waterline fender pocket on an island dock or ship hull, and "rubber_high" is the solid CITY_RUBBER voxel of a
	// high cache on a spire crown or floating island.
	std::vector<Vec3> feature_points(const std::string &kind) const;
	// Pure deterministic per-tile sites (chests, hazards, toys, collapsibles) for SKYLINE and open-ocean cells.
	TileSites tile_sites(int gx, int gz) const;

private:
	// Thread-local 16 m cell cache of the near POIs and the props that reach the cell, for point queries
	// (solid/material/voxel). The cached box is a superset of every point inside the cell.
	void query_point(Vec3 p, bool &is_solid, uint8_t &mat) const;
	float feature_ceiling = 0.0f; // highest possible solid/SDF surface y, with safety margin
	float solid_floor = 0.0f; // below this y the field is provably solid everywhere
	struct Sampler;
	struct ObstacleChestPlan {
		CityChestSpot spot;
		Vec3 footprint_center{0, 0, 0};
		float footprint_radius = 0.0f;
	};
	std::vector<ObstacleChestPlan> obstacle_chest_plans;
	bool lay_out(uint32_t attempt);
	void place_natural_obstacles();
	void place_pedestals();
	void place_chests();
	bool eval_tile_cell(int gx, int gz, CityPOI *out_poi, TileSites *out_sites) const;
	void skyline(float x0, float z0, float x1, float z1, std::vector<CityPOI> &out) const;
	void near_pois_ptrs(const float lo[2], const float hi[2], std::vector<const CityPOI *> &out,
			std::vector<CityPOI> &sky_buf) const;
	Voxel voxel_at(const Vec3 &p, float cell, const std::vector<const CityPOI *> &near) const;
};

} // namespace dkv
