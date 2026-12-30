#include "terrain_resources.h"

#include "demo_terrain.h"
#include "level_terrain.h"

#include <godot_cpp/classes/file_access.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

std::shared_ptr<const dkv::Generator> DemoTerrainGenerator::create_generator() const {
	auto g = std::make_shared<dkv::DemoTerrain>();
	g->seed = seed;
	g->height = height;
	return g;
}

void DemoTerrainGenerator::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_seed", "v"), &DemoTerrainGenerator::set_seed);
	ClassDB::bind_method(D_METHOD("get_seed"), &DemoTerrainGenerator::get_seed);
	ADD_PROPERTY(PropertyInfo(Variant::INT, "seed"), "set_seed", "get_seed");
	ClassDB::bind_method(D_METHOD("set_height", "v"), &DemoTerrainGenerator::set_height);
	ClassDB::bind_method(D_METHOD("get_height"), &DemoTerrainGenerator::get_height);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "height"), "set_height", "get_height");
}

std::shared_ptr<const dkv::Generator> LevelTerrainGenerator::create_generator() const {
	loaded.reset();
	const PackedByteArray bytes = FileAccess::get_file_as_bytes(level_path);
	ERR_FAIL_COND_V_MSG(bytes.is_empty(), nullptr, "LevelTerrainGenerator: cannot read " + level_path);
	auto g = std::make_shared<dkv::LevelTerrain>();
	std::string err;
	ERR_FAIL_COND_V_MSG(!g->load(bytes.ptr(), (size_t)bytes.size(), err), nullptr, "LevelTerrainGenerator: " + level_path + ": " + String(err.c_str()));
	return loaded = g;
}

Vector3 LevelTerrainGenerator::get_level_size() const {
	if (!loaded) create_generator();
	auto g = std::static_pointer_cast<const dkv::LevelTerrain>(loaded);
	return g ? Vector3(g->size[0], g->size[1], g->size[2]) : Vector3();
}

Vector3 LevelTerrainGenerator::get_spawn_point() const {
	if (!loaded) create_generator();
	auto g = std::static_pointer_cast<const dkv::LevelTerrain>(loaded);
	return g ? Vector3(g->spawn[0], g->spawn[1], g->spawn[2]) : Vector3();
}

void LevelTerrainGenerator::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_level_path", "path"), &LevelTerrainGenerator::set_level_path);
	ClassDB::bind_method(D_METHOD("get_level_path"), &LevelTerrainGenerator::get_level_path);
	ADD_PROPERTY(PropertyInfo(Variant::STRING, "level_path", PROPERTY_HINT_FILE, "*.dkvl"), "set_level_path", "get_level_path");
	ClassDB::bind_method(D_METHOD("get_level_size"), &LevelTerrainGenerator::get_level_size);
	ClassDB::bind_method(D_METHOD("get_spawn_point"), &LevelTerrainGenerator::get_spawn_point);
}

const dkv::CityTerrain &CityTerrainGenerator::get_city() const {
	if (!city) city = std::make_shared<const dkv::CityTerrain>((uint32_t)seed);
	return *city;
}

std::shared_ptr<const dkv::Generator> CityTerrainGenerator::create_generator() const {
	get_city();
	return city;
}

bool CityTerrainGenerator::is_solid(Vector3 pos) const {
	return get_city().solid({(float)pos.x, (float)pos.y, (float)pos.z}, 0.5f);
}

bool CityTerrainGenerator::is_solid_lod(Vector3 pos, float cell) const {
	return get_city().solid({(float)pos.x, (float)pos.y, (float)pos.z}, cell);
}

int CityTerrainGenerator::get_material(Vector3 pos, float cell) const {
	return get_city().material({(float)pos.x, (float)pos.y, (float)pos.z}, cell);
}

float CityTerrainGenerator::get_starter_pier_yaw() const {
	return get_city().starter_pier_yaw;
}

PackedVector3Array CityTerrainGenerator::get_spawn_points(const StringName &kind) const {
	PackedVector3Array out;
	for (const dkv::Vec3 &p : get_city().spawn_points(String(kind).utf8().get_data())) out.push_back(Vector3(p.x, p.y, p.z));
	return out;
}

static StringName chest_tier_name(uint8_t tier) {
	switch (tier) {
		case 0: return StringName("starter_relic");
		case 1: return StringName("crate_low");
		case 2: return StringName("crate_mid");
		default: return StringName("crate_high");
	}
}

Array CityTerrainGenerator::get_chest_spots() const {
	Array out;
	for (const dkv::CityChestSpot &s : get_city().chest_spots) {
		Dictionary d;
		d["at"] = Vector3(s.pos.x, s.pos.y, s.pos.z);
		d["tier"] = chest_tier_name(s.tier);
		d["buried"] = s.buried;
		d["lock_mode"] = (int)s.lock_mode;
		d["yaw"] = s.yaw;
		d["tilt"] = Vector2(s.tilt_x, s.tilt_z);
		d["poi_index"] = s.poi_index;
		out.push_back(d);
	}
	return out;
}

static StringName challenge_kind_name(dkv::CityChallengeAnchor::Kind k) {
	switch (k) {
		case dkv::CityChallengeAnchor::CRANE: return StringName("crane");
		case dkv::CityChallengeAnchor::SEA_CAVE: return StringName("sea_cave");
		case dkv::CityChallengeAnchor::VAULT: return StringName("vault");
		case dkv::CityChallengeAnchor::CHASM: return StringName("chasm");
		case dkv::CityChallengeAnchor::STEAM_SHAFT: return StringName("steam_shaft");
		case dkv::CityChallengeAnchor::CARGO_HOLD: return StringName("cargo_hold");
		case dkv::CityChallengeAnchor::ICE_LOCK: return StringName("ice_lock");
		case dkv::CityChallengeAnchor::WALL_TUNNEL: return StringName("wall_tunnel");
		case dkv::CityChallengeAnchor::SKYLIGHT_VAULT: return StringName("skylight_vault");
		case dkv::CityChallengeAnchor::ELECTRIC_CAGE: return StringName("electric_cage");
		case dkv::CityChallengeAnchor::SHOWCASE_BAY: return StringName("showcase_bay");
		default: return StringName("showcase_bay");
	}
}

Array CityTerrainGenerator::get_challenge_anchors() const {
	Array out;
	for (const dkv::CityChallengeAnchor &a : get_city().challenge_anchors) {
		Dictionary d;
		d["pos"] = Vector3(a.pos.x, a.pos.y, a.pos.z);
		d["approach"] = Vector3(a.approach.x, a.approach.y, a.approach.z);
		d["kind"] = challenge_kind_name(a.kind);
		d["poi_index"] = a.poi_index;
		d["chest_index"] = a.chest_index;
		out.push_back(d);
	}
	return out;
}

PackedVector3Array CityTerrainGenerator::get_feature_points(const StringName &kind) const {
	PackedVector3Array out;
	for (const dkv::Vec3 &p : get_city().feature_points(String(kind).utf8().get_data())) out.push_back(Vector3(p.x, p.y, p.z));
	return out;
}

static StringName poi_kind_name(dkv::CityPOI::Kind k) {
	switch (k) {
		case dkv::CityPOI::ISLAND: return StringName("island");
		case dkv::CityPOI::SHIP: return StringName("ship");
		case dkv::CityPOI::WALL: return StringName("wall");
		case dkv::CityPOI::FLOATING_ISLAND: return StringName("floating_island");
		case dkv::CityPOI::SPIRE: return StringName("spire");
		case dkv::CityPOI::RUIN_CLUSTER: return StringName("ruin_cluster");
		default: return StringName("skyline");
	}
}

Array CityTerrainGenerator::get_pois() const {
	Array out;
	for (const dkv::CityPOI &p : get_city().pois) {
		Dictionary d;
		d["aabb"] = AABB(Vector3(p.bmin.x, p.bmin.y, p.bmin.z),
				Vector3(p.bmax.x - p.bmin.x, p.bmax.y - p.bmin.y, p.bmax.z - p.bmin.z));
		d["kind"] = poi_kind_name(p.kind);
		d["tier"] = p.tier;
		d["center"] = Vector3(p.center.x, p.center.y, p.center.z);
		d["prop_count"] = (int)p.props.size();
		d["yaw"] = p.yaw;
		out.push_back(d);
	}
	return out;
}

Array CityTerrainGenerator::get_towers() const {
	Array out;
	int cluster_idx = 0;
	for (const dkv::CityPOI &p : get_city().pois) {
		Dictionary d;
		const float y0 = std::max(0.0f, p.bmin.y);
		d["aabb"] = AABB(Vector3(p.bmin.x, y0, p.bmin.z),
				Vector3(p.bmax.x - p.bmin.x, std::max(1.0f, p.bmax.y - y0), p.bmax.z - p.bmin.z));
		d["cluster"] = (p.kind == dkv::CityPOI::ISLAND && cluster_idx < 3) ? cluster_idx++ : -1;
		d["kind"] = p.kind == dkv::CityPOI::SPIRE ? StringName("landmark") : poi_kind_name(p.kind);
		out.push_back(d);
	}
	return out;
}

void CityTerrainGenerator::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_seed", "seed"), &CityTerrainGenerator::set_seed);
	ClassDB::bind_method(D_METHOD("get_seed"), &CityTerrainGenerator::get_seed);
	ClassDB::bind_method(D_METHOD("is_solid", "pos"), &CityTerrainGenerator::is_solid);
	ClassDB::bind_method(D_METHOD("is_solid_lod", "pos", "cell"), &CityTerrainGenerator::is_solid_lod);
	ClassDB::bind_method(D_METHOD("get_material", "pos", "cell"), &CityTerrainGenerator::get_material, DEFVAL(0.5));
	ClassDB::bind_method(D_METHOD("get_starter_pier_yaw"), &CityTerrainGenerator::get_starter_pier_yaw);
	ClassDB::bind_method(D_METHOD("get_spawn_points", "kind"), &CityTerrainGenerator::get_spawn_points);
	ClassDB::bind_method(D_METHOD("get_chest_spots"), &CityTerrainGenerator::get_chest_spots);
	ClassDB::bind_method(D_METHOD("get_challenge_anchors"), &CityTerrainGenerator::get_challenge_anchors);
	ClassDB::bind_method(D_METHOD("get_feature_points", "kind"), &CityTerrainGenerator::get_feature_points);
	ClassDB::bind_method(D_METHOD("get_pois"), &CityTerrainGenerator::get_pois);
	ClassDB::bind_method(D_METHOD("get_towers"), &CityTerrainGenerator::get_towers);
	ADD_PROPERTY(PropertyInfo(Variant::INT, "seed"), "set_seed", "get_seed");
}

void dk_voxel_register_terrain() {
	GDREGISTER_CLASS(CityTerrainGenerator);
	GDREGISTER_CLASS(DemoTerrainGenerator);
	GDREGISTER_CLASS(LevelTerrainGenerator);
}
