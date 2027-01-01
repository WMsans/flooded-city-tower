// 24 composable SDF architecture primitives shared by CityTerrain::place_natural_obstacles()
// and CityTerrain::skyline() / eval_tile_cell(). Included inside namespace dkv { namespace { ... } }
// in city_terrain.cpp. Zero CITY_FOUNDATION anywhere. Every peek-slot / grate / roof eye-socket
// opening is strictly <= 0.45 m (0.40 m clear gap).

enum ObstacleKind : uint8_t {
	// Family 1 (6): Enclosure, Vault & Seam Breaching
	GRAND_SEAM_VAULT,
	OPEN_HAZARD_DEN,
	CONCENTRIC_MONOLITH,
	BOOM_VEIN_MONOLITH,
	DOUBLE_DECK_DROP,
	ENCASED_TOY_CRUST,
	// Family 2 (7): Verticality, Overhangs & Structural Collapse
	TALL_OVERHUNG_SPIRE,
	SLICK_COLLAR_TOWER,
	CANTILEVER_UNDERSIDE,
	STILT_PLATFORM,
	FELLING_MAST,
	HOLLOW_SILO,
	EXTERIOR_BUTTRESS,
	// Family 3 (7): Terrain Volume, Sightlines & Spatial Logic
	HARD_DISK_COLUMN,
	TUNNELABLE_WALL,
	CHECKERBOARD_LATTICE,
	VERTICAL_DIG_SHAFT,
	CUTAWAY_ANTFARM,
	SUNKEN_CAPPED_PIT,
	ANGLED_CHUTE,
	// Family 4 (4): Open-Ocean Mid-Sea Landmarks
	OCEAN_HIGHWAY_PYLON,
	OCEAN_SEA_CAGE,
	OCEAN_CRANE_GANTRY,
	OCEAN_SEA_STACK,
	OBSTACLE_KIND_COUNT
};

inline bool obstacle_is_ocean(ObstacleKind k) {
	return k == OCEAN_HIGHWAY_PYLON || k == OCEAN_SEA_CAGE || k == OCEAN_CRANE_GANTRY || k == OCEAN_SEA_STACK;
}

inline bool obstacle_needs_front_open(ObstacleKind k) {
	switch (k) {
		case GRAND_SEAM_VAULT:
		case OPEN_HAZARD_DEN:
		case BOOM_VEIN_MONOLITH:
		case DOUBLE_DECK_DROP:
		case HOLLOW_SILO:
		case TUNNELABLE_WALL:
		case CHECKERBOARD_LATTICE:
		case CUTAWAY_ANTFARM:
		case ANGLED_CHUTE:
			return true;
		default:
			return false;
	}
}

inline float obstacle_footprint_half(ObstacleKind k) {
	switch (k) {
		case GRAND_SEAM_VAULT:     return 4.3f;
		case OPEN_HAZARD_DEN:      return 3.4f;
		case CONCENTRIC_MONOLITH:  return 3.4f;
		case BOOM_VEIN_MONOLITH:   return 3.6f;
		case DOUBLE_DECK_DROP:     return 3.6f;
		case ENCASED_TOY_CRUST:    return 1.6f;
		case TALL_OVERHUNG_SPIRE:  return 2.7f;
		case SLICK_COLLAR_TOWER:   return 2.2f;
		case CANTILEVER_UNDERSIDE: return 3.9f;
		case STILT_PLATFORM:       return 2.85f;
		case FELLING_MAST:         return 1.9f;
		case HOLLOW_SILO:          return 2.8f;
		case EXTERIOR_BUTTRESS:    return 4.5f;
		case HARD_DISK_COLUMN:     return 2.3f;
		case TUNNELABLE_WALL:      return 4.6f;
		case CHECKERBOARD_LATTICE: return 3.4f;
		case VERTICAL_DIG_SHAFT:   return 2.7f;
		case CUTAWAY_ANTFARM:      return 2.9f;
		case SUNKEN_CAPPED_PIT:    return 2.6f;
		case ANGLED_CHUTE:         return 3.4f;
		case OCEAN_HIGHWAY_PYLON:  return 4.6f;
		case OCEAN_SEA_CAGE:       return 3.4f;
		case OCEAN_CRANE_GANTRY:   return 4.7f;
		case OCEAN_SEA_STACK:      return 3.6f;
		default:                   return 3.0f;
	}
}

inline float obstacle_height(ObstacleKind k) {
	switch (k) {
		case GRAND_SEAM_VAULT:     return 5.8f;
		case OPEN_HAZARD_DEN:      return 5.2f;
		case CONCENTRIC_MONOLITH:  return 5.6f;
		case BOOM_VEIN_MONOLITH:   return 5.6f;
		case DOUBLE_DECK_DROP:     return 7.7f;
		case ENCASED_TOY_CRUST:    return 3.0f;
		case TALL_OVERHUNG_SPIRE:  return 16.5f;
		case SLICK_COLLAR_TOWER:   return 15.5f;
		case CANTILEVER_UNDERSIDE: return 9.6f;
		case STILT_PLATFORM:       return 13.5f;
		case FELLING_MAST:         return 14.5f;
		case HOLLOW_SILO:          return 13.5f;
		case EXTERIOR_BUTTRESS:    return 11.2f;
		case HARD_DISK_COLUMN:     return 7.2f;
		case TUNNELABLE_WALL:      return 5.4f;
		case CHECKERBOARD_LATTICE: return 5.7f;
		case VERTICAL_DIG_SHAFT:   return 7.8f;
		case CUTAWAY_ANTFARM:      return 11.2f;
		case SUNKEN_CAPPED_PIT:    return 1.2f;
		case ANGLED_CHUTE:         return 6.2f;
		case OCEAN_HIGHWAY_PYLON:  return 14.0f;
		case OCEAN_SEA_CAGE:       return 9.2f;
		case OCEAN_CRANE_GANTRY:   return 15.8f;
		case OCEAN_SEA_STACK:      return 14.8f;
		default:                   return 6.0f;
	}
}

inline Vec3 obs_yaw_to_world(const Vec3 &origin, float yaw, const Vec3 &l) {
	const float cy = std::cos(yaw), sy = std::sin(yaw);
	return Vec3(origin.x + cy * l.x - sy * l.z, origin.y + l.y, origin.z + sy * l.x + cy * l.z);
}

inline Vec3 obs_yaw_dir(float yaw, const Vec3 &l) {
	const float cy = std::cos(yaw), sy = std::sin(yaw);
	return Vec3(cy * l.x - sy * l.z, l.y, sy * l.x + cy * l.z);
}

inline Vec3 obs_yaw_fwd(float yaw) {
	return Vec3(-std::sin(yaw), 0.0f, std::cos(yaw));
}

inline void obs_expand_bounds(CityPOI &poi, const CityProp &pr) {
	poi.bmin.x = std::min(poi.bmin.x, pr.bmin.x);
	poi.bmin.y = std::min(poi.bmin.y, pr.bmin.y);
	poi.bmin.z = std::min(poi.bmin.z, pr.bmin.z);
	poi.bmax.x = std::max(poi.bmax.x, pr.bmax.x);
	poi.bmax.y = std::max(poi.bmax.y, pr.bmax.y);
	poi.bmax.z = std::max(poi.bmax.z, pr.bmax.z);
}

inline void obs_push_prop(CityPOI &poi, CityProp pr) {
	finalize_prop_bounds(pr);
	poi.props.push_back(pr);
	obs_expand_bounds(poi, poi.props.back());
}

inline void obs_add_obb(CityPOI &poi, const Vec3 &origin, float yaw, const Vec3 &lc, const Vec3 &he,
		uint8_t mat, bool carve = false, float local_angle = 0.0f) {
	CityProp pr;
	pr.shape = CityProp::OBB;
	pr.pos = obs_yaw_to_world(origin, yaw, lc);
	pr.half_extents = he;
	pr.material = mat;
	pr.carve = carve;
	pr.rot_axis = Vec3(0.0f, 1.0f, 0.0f);
	pr.rot_angle = -(yaw + local_angle);
	obs_push_prop(poi, pr);
}

// Convenience wrapper: place an OBB using exact non-overlapping local min/max corners.
inline void obs_add_box(CityPOI &poi, const Vec3 &origin, float yaw,
		float x0, float y0, float z0, float x1, float y1, float z1,
		uint8_t mat, bool carve = false) {
	const Vec3 lc((x0 + x1) * 0.5f, (y0 + y1) * 0.5f, (z0 + z1) * 0.5f);
	const Vec3 he(std::max(0.01f, (x1 - x0) * 0.5f), std::max(0.01f, (y1 - y0) * 0.5f), std::max(0.01f, (z1 - z0) * 0.5f));
	obs_add_obb(poi, origin, yaw, lc, he, mat, carve, 0.0f);
}

inline void obs_add_cyl(CityPOI &poi, const Vec3 &origin, float yaw, const Vec3 &lc, float radius, float half_h,
		uint8_t mat, bool carve = false) {
	CityProp pr;
	pr.shape = CityProp::CYLINDER;
	pr.pos = obs_yaw_to_world(origin, yaw, lc);
	pr.half_extents = Vec3(radius, half_h, radius);
	pr.material = mat;
	pr.carve = carve;
	pr.rot_axis = Vec3(0.0f, 1.0f, 0.0f);
	pr.rot_angle = -yaw;
	obs_push_prop(poi, pr);
}

inline void obs_add_brace(CityPOI &poi, const Vec3 &a, const Vec3 &b, float thick_x, float thick_z, uint8_t mat) {
	Vec3 d(b.x - a.x, b.y - a.y, b.z - a.z);
	const float len = std::sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
	if (len < 0.05f) return;
	d = Vec3(d.x / len, d.y / len, d.z / len);
	CityProp pr;
	pr.shape = CityProp::OBB;
	pr.pos = Vec3((a.x + b.x) * 0.5f, (a.y + b.y) * 0.5f, (a.z + b.z) * 0.5f);
	pr.half_extents = Vec3(thick_x, len * 0.5f, thick_z);
	pr.material = mat;
	const Vec3 up(0, 1, 0);
	Vec3 axis(up.y * d.z - up.z * d.y, up.z * d.x - up.x * d.z, up.x * d.y - up.y * d.x);
	const float al = std::sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z);
	if (al < 1e-4f) {
		pr.rot_axis = Vec3(1, 0, 0);
		pr.rot_angle = d.y >= 0.0f ? 0.0f : PI_F;
	} else {
		pr.rot_axis = Vec3(axis.x / al, axis.y / al, axis.z / al);
		pr.rot_angle = std::acos(std::clamp(d.y, -1.0f, 1.0f));
	}
	obs_push_prop(poi, pr);
}

// Oriented slab between local points `a` and `b` keeping local X strictly horizontal across any yaw.
inline void obs_add_chute_slab(CityPOI &poi, const Vec3 &origin, float yaw,
		const Vec3 &la, const Vec3 &lb, float half_w, float half_thick, uint8_t mat) {
	const float dy = lb.y - la.y;
	const float dz = lb.z - la.z;
	const float len = std::sqrt(dy * dy + dz * dz);
	if (len < 0.05f) return;
	const float pitch = std::atan2(-dy, dz);
	const float cy = std::cos(yaw * 0.5f), sy = std::sin(yaw * 0.5f);
	const float cp = std::cos(pitch * 0.5f), sp = std::sin(pitch * 0.5f);
	// q_total = q_yaw(-yaw around +Y) * q_pitch(pitch around +X)
	float qw = cy * cp;
	float qx = cy * sp;
	float qy = -sy * cp;
	float qz = sy * sp;
	if (qw < 0.0f) { qw = -qw; qx = -qx; qy = -qy; qz = -qz; }
	const float vlen = std::sqrt(qx * qx + qy * qy + qz * qz);
	CityProp pr;
	pr.shape = CityProp::OBB;
	pr.pos = obs_yaw_to_world(origin, yaw, Vec3((la.x + lb.x) * 0.5f, (la.y + lb.y) * 0.5f, (la.z + lb.z) * 0.5f));
	pr.half_extents = Vec3(half_w, half_thick, len * 0.5f);
	pr.material = mat;
	if (vlen < 1e-5f) {
		pr.rot_axis = Vec3(0.0f, 1.0f, 0.0f);
		pr.rot_angle = 0.0f;
	} else {
		pr.rot_axis = Vec3(qx / vlen, qy / vlen, qz / vlen);
		pr.rot_angle = 2.0f * std::atan2(vlen, qw);
	}
	obs_push_prop(poi, pr);
}

inline void obs_world_aabb(const Vec3 &origin, float yaw, const Vec3 &lmin, const Vec3 &lmax,
		Vec3 &out_min, Vec3 &out_max) {
	bool init = false;
	for (float lx : {lmin.x, lmax.x}) {
		for (float ly : {lmin.y, lmax.y}) {
			for (float lz : {lmin.z, lmax.z}) {
				const Vec3 w = obs_yaw_to_world(origin, yaw, Vec3(lx, ly, lz));
				if (!init) {
					out_min = w;
					out_max = w;
					init = true;
				} else {
					out_min.x = std::min(out_min.x, w.x);
					out_min.y = std::min(out_min.y, w.y);
					out_min.z = std::min(out_min.z, w.z);
					out_max.x = std::max(out_max.x, w.x);
					out_max.y = std::max(out_max.y, w.y);
					out_max.z = std::max(out_max.z, w.z);
				}
			}
		}
	}
}

inline void obs_emit_chest(std::vector<CityChestSpot> &out_chests, int poi_idx, uint8_t tier,
		const Vec3 &origin, float yaw, const Vec3 &local_pos, uint8_t lock_mode, float chest_yaw) {
	CityChestSpot s;
	s.pos = obs_yaw_to_world(origin, yaw, local_pos);
	s.tier = tier;
	s.buried = false;
	s.lock_mode = lock_mode;
	s.yaw = chest_yaw;
	s.poi_index = poi_idx;
	out_chests.push_back(s);
}

inline void obs_emit_hazard(std::vector<CityHazardSite> &out_hazards, const std::string &id,
		int poi_idx, const Vec3 &origin, float yaw, const Vec3 &local_pos, const Vec3 &local_normal,
		uint8_t slot) {
	CityHazardSite h;
	h.id = id;
	h.pos = obs_yaw_to_world(origin, yaw, local_pos);
	h.normal = obs_yaw_dir(yaw, local_normal);
	h.yaw = yaw;
	h.slot = slot;
	h.poi_index = poi_idx;
	out_hazards.push_back(h);
}

inline void obs_emit_toy(std::vector<CityToySite> &out_toys, const std::string &id,
		const Vec3 &origin, float yaw, const Vec3 &local_pos, const Vec3 &local_approach,
		uint8_t slot) {
	CityToySite t;
	t.id = id;
	t.pos = obs_yaw_to_world(origin, yaw, local_pos);
	t.approach = obs_yaw_dir(yaw, local_approach);
	t.slot = slot;
	out_toys.push_back(t);
}

inline void obs_emit_collapsible(std::vector<CityCollapsibleSite> &out_collapsibles, const std::string &id,
		const Vec3 &origin, float yaw,
		const Vec3 &sup_lmin, const Vec3 &sup_lmax,
		const Vec3 &up_lmin, const Vec3 &up_lmax,
		float threshold = 0.10f) {
	CityCollapsibleSite c;
	c.id = id;
	obs_world_aabb(origin, yaw, sup_lmin, sup_lmax, c.support_min, c.support_max);
	obs_world_aabb(origin, yaw, up_lmin, up_lmax, c.upper_min, c.upper_max);
	c.threshold = threshold;
	out_collapsibles.push_back(c);
}

// Stamp one of the 24 composable obstacle primitives onto `poi` at world base `pos` with yaw `yaw`.
// Completely decoupled from POI-local lambdas so both place_natural_obstacles() and skyline()/ocean
// generators can invoke it directly.
inline void stamp_obstacle_primitive(
		CityPOI &poi,
		int poi_idx,
		ObstacleKind kind,
		const Vec3 &pos,
		float yaw,
		uint8_t tier,
		uint32_t h,
		const std::string &id_prefix,
		std::vector<CityChestSpot> &out_chests,
		std::vector<CityHazardSite> &out_hazards,
		std::vector<CityToySite> &out_toys,
		std::vector<CityCollapsibleSite> &out_collapsibles) {
	const Vec3 fwd = obs_yaw_fwd(yaw);
	const float chest_yaw = std::atan2(fwd.x, fwd.z);
	const uint8_t shell_mat = (h & 1u) ? CITY_STEEL : CITY_RUSTED_STEEL;
	const uint8_t seam_pool[4] = {CITY_CONCRETE, CITY_BRICK, CITY_GLASS, CITY_ICE};
	const uint8_t seam_mat = seam_pool[(h >> 2) & 3u];
	const float seabed_local = BED - pos.y;

	switch (kind) {
		// ================= Family 1: Enclosure, Vault & Seam Breaching =================
		case GRAND_SEAM_VAULT: {
			// 8.4 m wide x 7.4 m deep x 5.6 m tall sealed shell (>= 1.0 m wall/roof thickness),
			// two 0.40 m vertical peek-slots, one 3.0 x 3.0 m reactive breach face, rear chest.
			obs_add_box(poi, pos, yaw, -3.2f, 0.4f, -2.7f, 3.2f, 4.6f, 2.7f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -4.2f, -1.0f, -3.7f, 4.2f, 0.4f, 3.7f, shell_mat); // floor
			obs_add_box(poi, pos, yaw, -4.2f, 4.6f, -3.7f, 4.2f, 5.6f, 3.7f, shell_mat);  // 1.0 m roof
			obs_add_box(poi, pos, yaw, -4.2f, 0.4f, -3.7f, 4.2f, 4.6f, -2.7f, shell_mat); // back wall
			obs_add_box(poi, pos, yaw, -4.2f, 0.4f, -2.7f, -3.2f, 4.6f, 2.7f, shell_mat); // left wall
			obs_add_box(poi, pos, yaw, 3.2f, 0.4f, -2.7f, 4.2f, 4.6f, 2.7f, shell_mat);   // right wall
			// Front wall (+Z, z in [2.7, 3.7]) with 3.0 x 3.0 m reactive seam at x in [-1.5, 1.5], y in [0.4, 3.4]
			obs_add_box(poi, pos, yaw, -1.5f, 0.4f, 2.7f, 1.5f, 3.4f, 3.7f, seam_mat);    // breach face
			obs_add_box(poi, pos, yaw, -1.5f, 3.4f, 2.7f, 1.5f, 4.6f, 3.7f, shell_mat);   // header
			// Left peek-slot: exact 0.40 m clear gap at x in [-2.7, -2.3], y in [1.0, 3.4]
			obs_add_box(poi, pos, yaw, -4.2f, 0.4f, 2.7f, -2.7f, 4.6f, 3.7f, shell_mat);
			obs_add_box(poi, pos, yaw, -2.3f, 0.4f, 2.7f, -1.5f, 4.6f, 3.7f, shell_mat);
			obs_add_box(poi, pos, yaw, -2.7f, 0.4f, 2.7f, -2.3f, 1.0f, 3.7f, shell_mat);
			obs_add_box(poi, pos, yaw, -2.7f, 3.4f, 2.7f, -2.3f, 4.6f, 3.7f, shell_mat);
			// Right peek-slot: exact 0.40 m clear gap at x in [2.3, 2.7], y in [1.0, 3.4]
			obs_add_box(poi, pos, yaw, 1.5f, 0.4f, 2.7f, 2.3f, 4.6f, 3.7f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.7f, 0.4f, 2.7f, 4.2f, 4.6f, 3.7f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.3f, 0.4f, 2.7f, 2.7f, 1.0f, 3.7f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.3f, 3.4f, 2.7f, 2.7f, 4.6f, 3.7f, shell_mat);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, -1.6f), 0, chest_yaw);
			break;
		}
		case OPEN_HAZARD_DEN: {
			// 6.5 x 5.0 x 6.5 m bunker, 2.6 x 2.8 m front doorway, two 0.40 x 0.40 m roof eye-sockets,
			// 1-2 den_interior hazard anchors between entry and rear chest.
			obs_add_box(poi, pos, yaw, -2.25f, 0.4f, -2.25f, 2.25f, 4.0f, 2.25f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -1.3f, 0.4f, 2.2f, 1.3f, 3.2f, 3.3f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -3.25f, -1.0f, -3.25f, 3.25f, 0.4f, 3.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -3.25f, 0.4f, -3.25f, 3.25f, 4.0f, -2.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -3.25f, 0.4f, -2.25f, -2.25f, 4.0f, 2.25f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.25f, 0.4f, -2.25f, 3.25f, 4.0f, 2.25f, shell_mat);
			// Front wall with open 2.6 x 2.8 m doorway (x in [-1.3, 1.3], y in [0.4, 3.2])
			obs_add_box(poi, pos, yaw, -3.25f, 0.4f, 2.25f, -1.3f, 4.0f, 3.25f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.3f, 0.4f, 2.25f, 3.25f, 4.0f, 3.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.3f, 3.2f, 2.25f, 1.3f, 4.0f, 3.25f, shell_mat);
			// 1.0 m roof (y in [4.0, 5.0]) with two 0.40 x 0.40 m eye-sockets at x in [-1.2,-0.8] and [0.8,1.2], z in [-0.2,0.2]
			obs_add_box(poi, pos, yaw, -3.25f, 4.0f, -3.25f, 3.25f, 5.0f, -0.2f, shell_mat);
			obs_add_box(poi, pos, yaw, -3.25f, 4.0f, 0.2f, 3.25f, 5.0f, 3.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -3.25f, 4.0f, -0.2f, -1.2f, 5.0f, 0.2f, shell_mat);
			obs_add_box(poi, pos, yaw, -0.8f, 4.0f, -0.2f, 0.8f, 5.0f, 0.2f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.2f, 4.0f, -0.2f, 3.25f, 5.0f, 0.2f, shell_mat);
			if (tier >= 2 || (h & 2u) != 0u) {
				obs_emit_hazard(out_hazards, id_prefix + "_den_0", poi_idx, pos, yaw,
						Vec3(-0.85f, 0.42f, 0.65f), Vec3(0.0f, 1.0f, 0.0f), 0);
				obs_emit_hazard(out_hazards, id_prefix + "_den_1", poi_idx, pos, yaw,
						Vec3(0.85f, 0.42f, 0.65f), Vec3(0.0f, 1.0f, 0.0f), 0);
			} else {
				obs_emit_hazard(out_hazards, id_prefix + "_den_0", poi_idx, pos, yaw,
						Vec3(0.0f, 0.42f, 0.75f), Vec3(0.0f, 1.0f, 0.0f), 0);
			}
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, -1.35f), 0, chest_yaw);
			break;
		}
		case CONCENTRIC_MONOLITH: {
			// 6.5 x 5.5 m non-overlapping nested layers: H2 Ice outer -> H2 Glass middle -> H3 Concrete core.
			// Inner core: x,z in [-1.45, 1.45], y in [-0.5, 2.9]
			obs_add_box(poi, pos, yaw, -1.45f, -0.5f, -1.45f, 1.45f, 2.9f, 1.45f, CITY_CONCRETE);
			// Middle Glass shell: 0.9 m walls/roof wrapping core
			obs_add_box(poi, pos, yaw, -2.35f, -0.5f, -2.35f, 2.35f, 3.8f, -1.45f, CITY_GLASS);
			obs_add_box(poi, pos, yaw, -2.35f, -0.5f, 1.45f, 2.35f, 3.8f, 2.35f, CITY_GLASS);
			obs_add_box(poi, pos, yaw, -2.35f, -0.5f, -1.45f, -1.45f, 3.8f, 1.45f, CITY_GLASS);
			obs_add_box(poi, pos, yaw, 1.45f, -0.5f, -1.45f, 2.35f, 3.8f, 1.45f, CITY_GLASS);
			obs_add_box(poi, pos, yaw, -1.45f, 2.9f, -1.45f, 1.45f, 3.8f, 1.45f, CITY_GLASS);
			// Outer Ice shell: 0.9 m walls / 1.7 m roof wrapping glass
			obs_add_box(poi, pos, yaw, -3.25f, -0.6f, -3.25f, 3.25f, 5.5f, -2.35f, CITY_ICE);
			obs_add_box(poi, pos, yaw, -3.25f, -0.6f, 2.35f, 3.25f, 5.5f, 3.25f, CITY_ICE);
			obs_add_box(poi, pos, yaw, -3.25f, -0.6f, -2.35f, -2.35f, 5.5f, 2.35f, CITY_ICE);
			obs_add_box(poi, pos, yaw, 2.35f, -0.6f, -2.35f, 3.25f, 5.5f, 2.35f, CITY_ICE);
			obs_add_box(poi, pos, yaw, -2.35f, 3.8f, -2.35f, 2.35f, 5.5f, 2.35f, CITY_ICE);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.1f, 0.0f), 2, chest_yaw);
			break;
		}
		case BOOM_VEIN_MONOLITH: {
			// 7.0 x 5.5 m CITY_RUSTED_STEEL / CITY_ROCK monolith with continuous 1.2 m-wide CITY_FUEL + CITY_RUBBLE
			// vein running from exterior front face (+Z) into inner chest chamber.
			const uint8_t mono_mat = (h & 1u) ? CITY_RUSTED_STEEL : CITY_ROCK;
			obs_add_box(poi, pos, yaw, -1.2f, 0.4f, -1.2f, 1.2f, 3.2f, 1.2f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -0.6f, 0.4f, 1.2f, 0.6f, 2.8f, 3.55f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -3.5f, -0.8f, -3.5f, 3.5f, 0.4f, 3.5f, mono_mat);  // floor
			obs_add_box(poi, pos, yaw, -3.5f, 3.2f, -3.5f, 3.5f, 5.5f, 3.5f, mono_mat);   // roof
			obs_add_box(poi, pos, yaw, -3.5f, 0.4f, -3.5f, 3.5f, 3.2f, -1.2f, mono_mat);  // back
			obs_add_box(poi, pos, yaw, -3.5f, 0.4f, -1.2f, -1.2f, 3.2f, 1.2f, mono_mat);  // left
			obs_add_box(poi, pos, yaw, 1.2f, 0.4f, -1.2f, 3.5f, 3.2f, 1.2f, mono_mat);    // right
			obs_add_box(poi, pos, yaw, -3.5f, 0.4f, 1.2f, -0.6f, 3.2f, 3.5f, mono_mat);   // front-left
			obs_add_box(poi, pos, yaw, 0.6f, 0.4f, 1.2f, 3.5f, 3.2f, 3.5f, mono_mat);     // front-right
			obs_add_box(poi, pos, yaw, -0.6f, 2.8f, 1.2f, 0.6f, 3.2f, 3.5f, mono_mat);    // vein lintel
			// Continuous 1.2 m-wide reactive fuel + rubble vein
			obs_add_box(poi, pos, yaw, -0.6f, 0.4f, 1.2f, 0.6f, 1.7f, 3.55f, CITY_FUEL);
			obs_add_box(poi, pos, yaw, -0.6f, 1.7f, 1.2f, 0.6f, 2.8f, 3.55f, CITY_RUBBLE);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, 0.0f), 0, chest_yaw);
			break;
		}
		case DOUBLE_DECK_DROP: {
			// Sealed outer shell (>= 1.0 m thick) with upper entry deck and reactive center drop-hatch
			// above lower vault chest, plus one 0.40 m lower peek-slit.
			const uint8_t hatch_mat = (tier <= 1) ? CITY_TIMBER : ((h & 2u) ? CITY_GLASS : CITY_ICE);
			obs_add_box(poi, pos, yaw, -2.5f, 0.4f, -2.5f, 2.5f, 6.6f, 2.5f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -3.5f, -0.8f, -3.5f, 3.5f, 0.4f, 3.5f, shell_mat);  // floor
			obs_add_box(poi, pos, yaw, -3.5f, 6.6f, -3.5f, 3.5f, 7.6f, 3.5f, shell_mat);   // 1.0 m roof
			obs_add_box(poi, pos, yaw, -3.5f, 0.4f, -3.5f, 3.5f, 6.6f, -2.5f, shell_mat);  // back
			obs_add_box(poi, pos, yaw, -3.5f, 0.4f, -2.5f, -2.5f, 6.6f, 2.5f, shell_mat);  // left
			obs_add_box(poi, pos, yaw, 2.5f, 0.4f, -2.5f, 3.5f, 6.6f, 2.5f, shell_mat);    // right
			// Lower front wall (y in [0.4, 3.8]) with 0.40 m peek-slit at x in [-0.2, 0.2], y in [1.4, 2.4]
			obs_add_box(poi, pos, yaw, -3.5f, 0.4f, 2.5f, -0.2f, 3.8f, 3.5f, shell_mat);
			obs_add_box(poi, pos, yaw, 0.2f, 0.4f, 2.5f, 3.5f, 3.8f, 3.5f, shell_mat);
			obs_add_box(poi, pos, yaw, -0.2f, 0.4f, 2.5f, 0.2f, 1.4f, 3.5f, shell_mat);
			obs_add_box(poi, pos, yaw, -0.2f, 2.4f, 2.5f, 0.2f, 3.8f, 3.5f, shell_mat);
			// Upper front wall with 2.4 x 2.4 m doorway
			obs_add_box(poi, pos, yaw, -3.5f, 3.8f, 2.5f, -1.2f, 6.6f, 3.5f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.2f, 3.8f, 2.5f, 3.5f, 6.6f, 3.5f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.2f, 6.2f, 2.5f, 1.2f, 6.6f, 3.5f, shell_mat);
			// Mid-deck ring + 3.0 x 3.0 m reactive center hatch (y in [3.2, 3.8])
			obs_add_box(poi, pos, yaw, -2.5f, 3.2f, -2.5f, 2.5f, 3.8f, -1.5f, shell_mat);
			obs_add_box(poi, pos, yaw, -2.5f, 3.2f, 1.5f, 2.5f, 3.8f, 2.5f, shell_mat);
			obs_add_box(poi, pos, yaw, -2.5f, 3.2f, -1.5f, -1.5f, 3.8f, 1.5f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.5f, 3.2f, -1.5f, 2.5f, 3.8f, 1.5f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.5f, 3.2f, -1.5f, 1.5f, 3.8f, 1.5f, hatch_mat);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, -0.8f), 0, chest_yaw);
			break;
		}
		case ENCASED_TOY_CRUST: {
			// 2.8 m CITY_ICE / CITY_TIMBER / CITY_FUEL shell emitting an encased toy anchor (no chest).
			const uint8_t crust_pool[3] = {CITY_ICE, CITY_TIMBER, CITY_FUEL};
			const uint8_t crust_mat = crust_pool[(h >> 1) % 3u];
			obs_add_box(poi, pos, yaw, -1.4f, -0.5f, -1.4f, 1.4f, 2.8f, 1.4f, crust_mat);
			obs_add_obb(poi, pos, yaw, Vec3(0.0f, 1.15f, 0.0f), Vec3(1.15f, 1.25f, 1.15f), crust_mat, false,
					35.0f * (PI_F / 180.0f));
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(0.0f, 1.1f, 0.0f),
					Vec3(0.0f, 0.0f, 1.0f), 1);
			break;
		}

		// ================= Family 2: Verticality, Overhangs & Structural Collapse =================
		case TALL_OVERHUNG_SPIRE: {
			const float H = 12.0f + float(h % 5u); // 12-16 m
			obs_add_box(poi, pos, yaw, -1.8f, -1.0f, -1.8f, 1.8f, 2.4f, 1.8f, CITY_ROCK);
			obs_add_box(poi, pos, yaw, -1.1f, 2.4f, -1.1f, 1.1f, H * 0.62f, 1.1f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -1.55f, H * 0.62f, -1.55f, 1.55f, H * 0.62f + 0.9f, 1.55f, CITY_STEEL);
			obs_add_box(poi, pos, yaw, -0.95f, H * 0.62f + 0.9f, -0.95f, 0.95f, H - 3.0f, 0.95f, CITY_WEATHERED_STONE);
			obs_add_box(poi, pos, yaw, -1.85f, H - 3.0f, -1.85f, 1.85f, H - 1.2f, 1.85f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -2.6f, H - 1.2f, -2.6f, 2.6f, H, 2.6f, shell_mat);
			obs_emit_hazard(out_hazards, id_prefix + "_overhang", poi_idx, pos, yaw,
					Vec3(0.0f, H - 1.25f, 2.1f), Vec3(0.0f, -1.0f, 0.0f), 4);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case SLICK_COLLAR_TOWER: {
			const float H = 11.0f + float(h % 5u); // 11-15 m
			const uint8_t slick_mat = (h & 2u) ? CITY_ICE : CITY_GLASS;
			const float cy0 = H * 0.42f, cy1 = H * 0.68f;
			obs_add_box(poi, pos, yaw, -1.35f, -1.0f, -1.35f, 1.35f, H, 1.35f, CITY_CONCRETE);
			// Non-overlapping slick collar wrapping mid-shaft so its material strictly wins
			obs_add_box(poi, pos, yaw, -2.1f, cy0, -2.1f, 2.1f, cy1, -1.35f, slick_mat);
			obs_add_box(poi, pos, yaw, -2.1f, cy0, 1.35f, 2.1f, cy1, 2.1f, slick_mat);
			obs_add_box(poi, pos, yaw, -2.1f, cy0, -1.35f, -1.35f, cy1, 1.35f, slick_mat);
			obs_add_box(poi, pos, yaw, 1.35f, cy0, -1.35f, 2.1f, cy1, 1.35f, slick_mat);
			obs_add_box(poi, pos, yaw, -1.9f, H - 0.7f, -1.9f, 1.9f, H, 1.9f, shell_mat);
			obs_emit_hazard(out_hazards, id_prefix + "_wall", poi_idx, pos, yaw,
					Vec3(0.0f, 3.0f, 1.38f), Vec3(0.0f, 0.0f, 1.0f), 3);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case CANTILEVER_UNDERSIDE: {
			// Vertical spine + horizontal cantilever arm + suspended lower shelf holding a toy.
			// Twin side braces & front-shifted tray keep the hanging crate clear on all sides.
			obs_add_box(poi, pos, yaw, -1.4f, -1.0f, -2.8f, 1.4f, 9.5f, -0.8f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -1.6f, 6.8f, -0.8f, 1.6f, 8.2f, 3.8f, shell_mat);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(-1.25f, 3.8f, -0.8f)),
					obs_yaw_to_world(pos, yaw, Vec3(-1.25f, 6.8f, 2.1f)), 0.20f, 0.25f, CITY_STEEL);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(1.25f, 3.8f, -0.8f)),
					obs_yaw_to_world(pos, yaw, Vec3(1.25f, 6.8f, 2.1f)), 0.20f, 0.25f, CITY_STEEL);
			// Suspended lower tray positioned forward of the hanging crate (z <= 2.25)
			obs_add_box(poi, pos, yaw, -1.2f, 3.6f, 2.45f, 1.2f, 4.2f, 3.8f, CITY_TIMBER);
			obs_add_box(poi, pos, yaw, -1.15f, 4.2f, 2.9f, -0.85f, 6.8f, 3.3f, CITY_STEEL);
			obs_add_box(poi, pos, yaw, 0.85f, 4.2f, 2.9f, 1.15f, 6.8f, 3.3f, CITY_STEEL);
			obs_emit_hazard(out_hazards, id_prefix + "_overhang", poi_idx, pos, yaw,
					Vec3(0.0f, 6.75f, 1.5f), Vec3(0.0f, -1.0f, 0.0f), 4);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(0.0f, 4.22f, 3.1f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 8.22f, 2.6f), 0, chest_yaw);
			break;
		}
		case STILT_PLATFORM: {
			// Upper deck <= 6.0 x 6.0 m (5.4 x 5.4 m) on 4 0.6 x 0.6 m TIMBER/CONCRETE legs (10-13 m tall).
			const float H = 10.0f + float(h % 4u);
			const uint8_t leg_mat = (h & 1u) ? CITY_TIMBER : CITY_CONCRETE;
			for (float sx : {-2.1f, 2.1f}) {
				for (float sz : {-2.1f, 2.1f}) {
					obs_add_box(poi, pos, yaw, sx - 0.3f, -1.0f, sz - 0.3f, sx + 0.3f, H - 0.8f, sz + 0.3f, leg_mat);
				}
			}
			obs_add_box(poi, pos, yaw, -2.7f, H - 0.8f, -2.7f, 2.7f, H, 2.7f, shell_mat);
			obs_emit_collapsible(out_collapsibles, id_prefix + "_collapse", pos, yaw,
					Vec3(-2.4f, 0.15f, -2.4f), Vec3(2.4f, H - 0.85f, 2.4f),
					Vec3(-2.75f, H - 0.8f, -2.75f), Vec3(2.75f, H + 0.1f, 2.75f),
					0.10f);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(0.0f, 0.25f, 0.0f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case FELLING_MAST: {
			// Tall mast (11-14 m) on weak notched timber base; emits exact CityCollapsibleSite.
			const float H = 11.0f + float(h % 4u);
			obs_add_box(poi, pos, yaw, -0.45f, -0.8f, -0.45f, 0.45f, 2.4f, 0.45f, CITY_TIMBER);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(-1.3f, 0.0f, 0.0f)),
					obs_yaw_to_world(pos, yaw, Vec3(-0.35f, 2.1f, 0.0f)), 0.18f, 0.18f, CITY_TIMBER);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(1.3f, 0.0f, 0.0f)),
					obs_yaw_to_world(pos, yaw, Vec3(0.35f, 2.1f, 0.0f)), 0.18f, 0.18f, CITY_TIMBER);
			obs_add_box(poi, pos, yaw, -0.65f, 2.4f, -0.65f, 0.65f, H - 1.2f, 0.65f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.75f, H - 1.2f, -1.75f, 1.75f, H, 1.75f, CITY_CONCRETE);
			obs_emit_collapsible(out_collapsibles, id_prefix + "_collapse", pos, yaw,
					Vec3(-0.6f, -0.5f, -0.6f), Vec3(0.6f, 2.35f, 0.6f),
					Vec3(-1.8f, 2.4f, -1.8f), Vec3(1.8f, H + 0.1f, 1.8f),
					0.10f);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case HOLLOW_SILO: {
			// 10-13 m tall hollow silo with reactive lower breach hatch and 0.40 x 0.40 m roof vent.
			const float H = 10.0f + float(h % 4u);
			obs_add_box(poi, pos, yaw, -1.85f, 0.4f, -1.85f, 1.85f, H - 0.8f, 1.85f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -2.7f, -1.0f, -2.7f, 2.7f, 0.4f, 2.7f, shell_mat); // floor
			obs_add_box(poi, pos, yaw, -2.7f, 0.4f, -2.7f, 2.7f, H - 0.8f, -1.85f, shell_mat); // back
			obs_add_box(poi, pos, yaw, -2.7f, 0.4f, -1.85f, -1.85f, H - 0.8f, 1.85f, shell_mat); // left
			obs_add_box(poi, pos, yaw, 1.85f, 0.4f, -1.85f, 2.7f, H - 0.8f, 1.85f, shell_mat);   // right
			// Front wall with 2.2 x 2.6 m reactive hatch
			obs_add_box(poi, pos, yaw, -2.7f, 0.4f, 1.85f, -1.1f, 3.0f, 2.7f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.1f, 0.4f, 1.85f, 2.7f, 3.0f, 2.7f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.1f, 0.4f, 1.85f, 1.1f, 3.0f, 2.7f, seam_mat);
			obs_add_box(poi, pos, yaw, -2.7f, 3.0f, 1.85f, 2.7f, H - 0.8f, 2.7f, shell_mat);
			// Roof with exact 0.40 x 0.40 m central vent opening
			obs_add_box(poi, pos, yaw, -2.7f, H - 0.8f, -2.7f, -0.2f, H, 2.7f, shell_mat);
			obs_add_box(poi, pos, yaw, 0.2f, H - 0.8f, -2.7f, 2.7f, H, 2.7f, shell_mat);
			obs_add_box(poi, pos, yaw, -0.2f, H - 0.8f, -2.7f, 0.2f, H, -0.2f, shell_mat);
			obs_add_box(poi, pos, yaw, -0.2f, H - 0.8f, 0.2f, 0.2f, H, 2.7f, shell_mat);
			obs_emit_hazard(out_hazards, id_prefix + "_wall", poi_idx, pos, yaw,
					Vec3(0.0f, H * 0.55f, 2.75f), Vec3(0.0f, 0.0f, 1.0f), 3);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, -0.6f), 0, chest_yaw);
			break;
		}
		case EXTERIOR_BUTTRESS: {
			// Leaning buttress ribs rising to an elevated landing (8.5-10.5 m) with flanking mid-height
			// ledges framing an open bridge_gap drop completely clear of the braces.
			const float H = 8.5f + float(h % 3u);
			obs_add_box(poi, pos, yaw, -1.8f, -1.0f, -2.8f, 1.8f, H, -1.2f, CITY_WEATHERED_STONE);
			obs_add_box(poi, pos, yaw, -4.2f, -1.0f, -2.8f, -3.5f, H, -1.2f, CITY_WEATHERED_STONE);
			obs_add_box(poi, pos, yaw, 3.5f, -1.0f, -2.8f, 4.2f, H, -1.2f, CITY_WEATHERED_STONE);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(-3.85f, 0.0f, 2.6f)),
					obs_yaw_to_world(pos, yaw, Vec3(-3.85f, H - 0.8f, -1.4f)), 0.35f, 0.45f, CITY_CONCRETE);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(3.85f, 0.0f, 2.6f)),
					obs_yaw_to_world(pos, yaw, Vec3(3.85f, H - 0.8f, -1.4f)), 0.35f, 0.45f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -4.2f, H - 0.8f, -2.8f, 4.2f, H, -0.2f, shell_mat);
			const float mid_y = H * 0.48f;
			obs_add_box(poi, pos, yaw, -4.2f, mid_y, 0.0f, -3.35f, mid_y + 0.5f, 2.0f, CITY_TIMBER);
			obs_add_box(poi, pos, yaw, 3.35f, mid_y, 0.0f, 4.2f, mid_y + 0.5f, 2.0f, CITY_TIMBER);
			obs_emit_hazard(out_hazards, id_prefix + "_bridge", poi_idx, pos, yaw,
					Vec3(0.0f, mid_y + 0.52f, 1.0f), Vec3(0.0f, 1.0f, 0.0f), 5);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, H + 0.02f, -1.5f), 0, chest_yaw);
			break;
		}

		// ================= Family 3: Terrain Volume, Sightlines & Spatial Logic =================
		case HARD_DISK_COLUMN: {
			// Stacked hard steel disks separated by weak TIMBER/RUBBLE spacers; emits exact CityCollapsibleSite.
			obs_add_cyl(poi, pos, yaw, Vec3(0.0f, -0.1f, 0.0f), 2.0f, 0.7f, CITY_RUSTED_STEEL);
			obs_add_cyl(poi, pos, yaw, Vec3(0.0f, 1.5f, 0.0f), 0.9f, 0.9f, CITY_TIMBER);
			obs_add_cyl(poi, pos, yaw, Vec3(0.0f, 3.1f, 0.0f), 2.1f, 0.7f, CITY_STEEL);
			obs_add_cyl(poi, pos, yaw, Vec3(0.0f, 4.7f, 0.0f), 0.95f, 0.9f, CITY_RUBBLE);
			obs_add_cyl(poi, pos, yaw, Vec3(0.0f, 6.3f, 0.0f), 2.2f, 0.7f, CITY_RUSTED_STEEL);
			obs_emit_collapsible(out_collapsibles, id_prefix + "_collapse", pos, yaw,
					Vec3(-1.0f, 0.6f, -1.0f), Vec3(1.0f, 2.35f, 1.0f),
					Vec3(-2.25f, 2.4f, -2.25f), Vec3(2.25f, 7.1f, 2.25f),
					0.10f);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 7.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case TUNNELABLE_WALL: {
			// 9.0 m wide x 4.5 m deep x 5.2 m tall hard wall with central soft diggable tunnel leading to rear chest.
			const uint8_t fill_mat = (h & 1u) ? CITY_SAND : CITY_RUBBLE;
			obs_add_box(poi, pos, yaw, -1.6f, 0.4f, -2.25f, 1.6f, 3.6f, 2.25f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -4.5f, -0.8f, -2.25f, 4.5f, 0.4f, 2.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -4.5f, 0.4f, -2.25f, -1.6f, 5.2f, 2.25f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.6f, 0.4f, -2.25f, 4.5f, 5.2f, 2.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.6f, 3.6f, -2.25f, 1.6f, 5.2f, 2.25f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.6f, 0.4f, -1.0f, 1.6f, 3.6f, 2.25f, fill_mat);
			obs_emit_hazard(out_hazards, id_prefix + "_floor", poi_idx, pos, yaw,
					Vec3(0.0f, 0.02f, 2.8f), Vec3(0.0f, 1.0f, 0.0f), 2);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, -1.6f), 0, chest_yaw);
			break;
		}
		case CHECKERBOARD_LATTICE: {
			// Hard steel grid frame with alternating destructible infill panels guarding a rear chest.
			obs_add_box(poi, pos, yaw, -2.4f, 0.4f, -1.8f, 2.4f, 4.8f, 1.6f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -3.2f, -0.8f, -2.6f, 3.2f, 0.4f, 2.6f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -3.2f, 0.4f, -2.6f, 3.2f, 4.8f, -1.8f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -3.2f, 0.4f, -1.8f, -2.4f, 4.8f, 1.6f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, 2.4f, 0.4f, -1.8f, 3.2f, 4.8f, 1.6f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -3.2f, 4.8f, -2.6f, 3.2f, 5.6f, 2.6f, CITY_RUSTED_STEEL);
			// Front steel grid bars (z in [1.6, 2.4])
			const float xs[4][2] = {{-3.2f, -2.75f}, {-1.25f, -0.75f}, {0.75f, 1.25f}, {2.75f, 3.2f}};
			for (int i = 0; i < 4; i++) {
				obs_add_box(poi, pos, yaw, xs[i][0], 0.4f, 1.6f, xs[i][1], 4.8f, 2.4f, CITY_STEEL);
			}
			const float ys[2][2] = {{1.8f, 2.2f}, {3.4f, 3.8f}};
			for (int j = 0; j < 2; j++) {
				obs_add_box(poi, pos, yaw, -2.75f, ys[j][0], 1.6f, 2.75f, ys[j][1], 2.4f, CITY_STEEL);
			}
			// 3x3 checkerboard panels
			const float cx[3][2] = {{-2.75f, -1.25f}, {-0.75f, 0.75f}, {1.25f, 2.75f}};
			const float cy[3][2] = {{0.4f, 1.8f}, {2.2f, 3.4f}, {3.8f, 4.8f}};
			for (int j = 0; j < 3; j++) {
				for (int i = 0; i < 3; i++) {
					const bool is_hard = ((i + j) & 1) == 0 && !(i == 1 && j == 0);
					const uint8_t pm = is_hard ? CITY_STEEL : (((i + j) % 3 == 0) ? CITY_GLASS : (((i + j) % 3 == 1) ? CITY_ICE : CITY_BRICK));
					obs_add_box(poi, pos, yaw, cx[i][0], cy[j][0], 1.65f, cx[i][1], cy[j][1], 2.35f, pm);
				}
			}
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, -0.8f), 0, chest_yaw);
			break;
		}
		case VERTICAL_DIG_SHAFT: {
			// Thick steel shaft capped with layered diggable plugs above a bottom chest chamber.
			obs_add_box(poi, pos, yaw, -1.5f, 0.4f, -1.5f, 1.5f, 7.6f, 1.5f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -2.6f, -1.0f, -2.6f, 2.6f, 0.4f, 2.6f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.6f, 0.4f, -2.6f, 2.6f, 7.6f, -1.5f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.6f, 0.4f, 1.5f, 2.6f, 7.6f, 2.6f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.6f, 0.4f, -1.5f, -1.5f, 7.6f, 1.5f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, 1.5f, 0.4f, -1.5f, 2.6f, 7.6f, 1.5f, CITY_RUSTED_STEEL);
			// Layered diggable plug
			obs_add_box(poi, pos, yaw, -1.5f, 4.6f, -1.5f, 1.5f, 6.0f, 1.5f, (h & 1u) ? CITY_SAND : CITY_RUBBLE);
			obs_add_box(poi, pos, yaw, -1.5f, 6.0f, -1.5f, 1.5f, 7.4f, 1.5f, (h & 2u) ? CITY_ICE : CITY_TIMBER);
			obs_emit_hazard(out_hazards, id_prefix + "_floor", poi_idx, pos, yaw,
					Vec3(0.0f, 7.62f, 2.05f), Vec3(0.0f, 1.0f, 0.0f), 2);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, 0.0f), 0, chest_yaw);
			break;
		}
		case CUTAWAY_ANTFARM: {
			// 5.5 x 2.5 x 11 m cutaway tower with CITY_GLASS front and 2.3 m staggered interior risers.
			obs_add_box(poi, pos, yaw, -2.15f, 0.4f, -0.55f, 2.15f, 10.3f, 0.75f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -2.75f, -0.8f, -1.25f, 2.75f, 0.4f, 1.25f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.75f, 10.3f, -1.25f, 2.75f, 11.0f, 1.25f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.75f, 0.4f, -1.25f, 2.75f, 10.3f, -0.55f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.75f, 0.4f, -0.55f, -2.15f, 10.3f, 1.25f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, 2.15f, 0.4f, -0.55f, 2.75f, 10.3f, 1.25f, CITY_RUSTED_STEEL);
			// Full CITY_GLASS front wall
			obs_add_box(poi, pos, yaw, -2.15f, 0.4f, 0.75f, 2.15f, 10.3f, 1.25f, CITY_GLASS);
			// 2.3 m staggered risers
			obs_add_box(poi, pos, yaw, -2.15f, 2.3f, -0.55f, 0.15f, 2.65f, 0.75f, CITY_TIMBER);
			obs_add_box(poi, pos, yaw, -0.15f, 4.6f, -0.55f, 2.15f, 4.95f, 0.75f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -2.15f, 6.9f, -0.55f, 0.15f, 7.25f, 0.75f, CITY_TIMBER);
			obs_add_box(poi, pos, yaw, -0.15f, 9.2f, -0.55f, 2.15f, 9.55f, 0.75f, CITY_CONCRETE);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(1.1f, 9.57f, 0.05f), 0, chest_yaw);
			break;
		}
		case SUNKEN_CAPPED_PIT: {
			// 2.0 x 2.0 x 4.0 m carved pit with CITY_RUSTED_STEEL liner + concrete rim supporting 2.6 x 2.6 m pit_cap (0.30 m overlap per side).
			obs_add_box(poi, pos, yaw, -1.0f, -4.0f, -1.0f, 1.0f, 0.8f, 1.0f, CITY_RUBBLE, true);
			obs_add_box(poi, pos, yaw, -2.5f, -4.8f, -2.5f, 2.5f, -4.0f, 2.5f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.5f, -4.0f, -2.5f, 2.5f, 0.0f, -1.0f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.5f, -4.0f, 1.0f, 2.5f, 0.0f, 2.5f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, -2.5f, -4.0f, -1.0f, -1.0f, 0.0f, 1.0f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, 1.0f, -4.0f, -1.0f, 2.5f, 0.0f, 1.0f, CITY_RUSTED_STEEL);
			// Concrete curb collar outside the 2.0 x 2.0 m opening
			obs_add_box(poi, pos, yaw, -2.5f, 0.0f, -2.5f, 2.5f, 0.45f, -1.0f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -2.5f, 0.0f, 1.0f, 2.5f, 0.45f, 2.5f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -2.5f, 0.0f, -1.0f, -1.0f, 0.45f, 1.0f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, 1.0f, 0.0f, -1.0f, 2.5f, 0.45f, 1.0f, CITY_CONCRETE);
			obs_emit_hazard(out_hazards, id_prefix + "_pit_cap", poi_idx, pos, yaw,
					Vec3(0.0f, 0.47f, 0.0f), Vec3(0.0f, 1.0f, 0.0f), 1);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, -3.98f, 0.0f), 0, chest_yaw);
			break;
		}
		case ANGLED_CHUTE: {
			// Hard steel trough ramp feeding down into a bottom chest behind a destructible plug,
			// with a top platform emitting an open toy anchor.
			obs_add_box(poi, pos, yaw, -2.0f, -0.8f, -3.2f, 2.0f, 0.4f, 3.2f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -2.0f, 0.4f, -3.2f, 2.0f, 4.2f, -1.6f, CITY_RUSTED_STEEL); // high launch pier
			// Sloped chute floor and side rails (yaw-invariant horizontal X)
			obs_add_chute_slab(poi, pos, yaw, Vec3(0.0f, 4.1f, -1.6f), Vec3(0.0f, 0.6f, 2.2f), 1.3f, 0.25f, CITY_STEEL);
			obs_add_chute_slab(poi, pos, yaw, Vec3(-1.3f, 4.7f, -1.6f), Vec3(-1.3f, 1.2f, 2.2f), 0.22f, 0.45f, CITY_RUSTED_STEEL);
			obs_add_chute_slab(poi, pos, yaw, Vec3(1.3f, 4.7f, -1.6f), Vec3(1.3f, 1.2f, 2.2f), 0.22f, 0.45f, CITY_RUSTED_STEEL);
			// Destructible stopper plug near chute exit + chest catchment
			obs_add_box(poi, pos, yaw, -1.1f, 0.4f, 1.2f, 1.1f, 2.2f, 1.85f, (h & 1u) ? CITY_ICE : CITY_FUEL);
			obs_add_box(poi, pos, yaw, -2.0f, 0.4f, 2.95f, 2.0f, 2.0f, 3.25f, CITY_RUSTED_STEEL);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(0.0f, 4.25f, -2.4f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, tier, pos, yaw, Vec3(0.0f, 0.42f, 2.35f), 0, chest_yaw);
			break;
		}

		// ================= Family 4: Open-Ocean Mid-Sea Landmarks =================
		case OCEAN_HIGHWAY_PYLON: {
			const float H = 10.0f + float(h % 4u); // 10-13 m above y=0
			const uint8_t chest_tier = std::max<uint8_t>(tier, 2);
			obs_add_box(poi, pos, yaw, -3.75f, seabed_local, -1.35f, -1.85f, H - 1.0f, 1.35f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, 1.85f, seabed_local, -1.35f, 3.75f, H - 1.0f, 1.35f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -4.5f, H - 1.0f, -2.1f, 4.5f, H, 2.1f, CITY_CONCRETE);
			obs_add_box(poi, pos, yaw, -4.5f, H, -2.1f, 4.5f, H + 0.65f, -1.75f, CITY_WEATHERED_STONE);
			obs_add_box(poi, pos, yaw, -4.5f, H, 1.75f, 4.5f, H + 0.65f, 2.1f, CITY_WEATHERED_STONE);
			obs_add_box(poi, pos, yaw, -2.0f, 2.6f, -1.2f, 2.0f, 3.2f, 1.2f, CITY_RUSTED_STEEL);
			obs_emit_hazard(out_hazards, id_prefix + "_deck", poi_idx, pos, yaw,
					Vec3(2.4f, H + 0.02f, 0.0f), Vec3(0.0f, 1.0f, 0.0f), 6);
			obs_emit_hazard(out_hazards, id_prefix + "_overhang", poi_idx, pos, yaw,
					Vec3(0.0f, H - 1.05f, 0.0f), Vec3(0.0f, -1.0f, 0.0f), 4);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(0.0f, 3.22f, 0.6f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, chest_tier, pos, yaw, Vec3(-2.4f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case OCEAN_SEA_CAGE: {
			// Sealed marine cage rooted to y = -14 m seabed, dry deck at y = 3.0 m, 1.0 m solid walls/roof,
			// three 0.40 m vertical cage bars on front, reactive breach hatch on right wall.
			const uint8_t chest_tier = std::max<uint8_t>(tier, 2);
			for (float sx : {-2.6f, 2.6f}) {
				for (float sz : {-2.6f, 2.6f}) {
					obs_add_box(poi, pos, yaw, sx - 0.5f, seabed_local, sz - 0.5f, sx + 0.5f, 2.0f, sz + 0.5f, shell_mat);
				}
			}
			obs_add_box(poi, pos, yaw, -3.2f, 2.0f, -3.2f, 3.2f, 3.0f, 3.2f, shell_mat);  // deck
			obs_add_box(poi, pos, yaw, -3.2f, 7.8f, -3.2f, 3.2f, 8.8f, 3.2f, shell_mat);  // 1.0 m roof
			obs_add_box(poi, pos, yaw, -3.2f, 3.0f, -3.2f, 3.2f, 7.8f, -2.2f, shell_mat); // back
			obs_add_box(poi, pos, yaw, -3.2f, 3.0f, -2.2f, -2.2f, 7.8f, 2.2f, shell_mat); // left
			// Right wall with 2.0 x 2.8 m reactive seam hatch
			obs_add_box(poi, pos, yaw, 2.2f, 3.0f, -2.2f, 3.2f, 7.8f, -1.0f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.2f, 3.0f, 1.0f, 3.2f, 7.8f, 2.2f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.2f, 5.8f, -1.0f, 3.2f, 7.8f, 1.0f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.2f, 3.0f, -1.0f, 3.2f, 5.8f, 1.0f, seam_mat);
			// Front wall (z in [2.2, 3.2]) with three exact 0.40 m vertical slots: [-1.8,-1.4], [-0.2,0.2], [1.4,1.8]
			obs_add_box(poi, pos, yaw, -3.2f, 3.0f, 2.2f, -1.8f, 7.8f, 3.2f, shell_mat);
			obs_add_box(poi, pos, yaw, -1.4f, 3.0f, 2.2f, -0.2f, 7.8f, 3.2f, shell_mat);
			obs_add_box(poi, pos, yaw, 0.2f, 3.0f, 2.2f, 1.4f, 7.8f, 3.2f, shell_mat);
			obs_add_box(poi, pos, yaw, 1.8f, 3.0f, 2.2f, 3.2f, 7.8f, 3.2f, shell_mat);
			obs_emit_hazard(out_hazards, id_prefix + "_deck", poi_idx, pos, yaw,
					Vec3(-0.8f, 8.82f, 0.0f), Vec3(0.0f, 1.0f, 0.0f), 6);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(1.6f, 8.82f, 1.6f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, chest_tier, pos, yaw, Vec3(0.0f, 3.02f, -0.8f), 0, chest_yaw);
			break;
		}
		case OCEAN_CRANE_GANTRY: {
			const float H = 13.0f + float(h % 3u); // 13-15 m above y=0
			obs_add_box(poi, pos, yaw, -3.9f, seabed_local, -0.7f, -2.5f, H, 0.7f, shell_mat);
			obs_add_box(poi, pos, yaw, 2.5f, seabed_local, -0.7f, 3.9f, H, 0.7f, shell_mat);
			obs_add_box(poi, pos, yaw, -3.9f, 2.9f, -1.3f, 3.9f, 3.5f, 1.3f, CITY_TIMBER);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(-2.5f, 3.5f, 0.0f)),
					obs_yaw_to_world(pos, yaw, Vec3(-1.2f, H - 1.2f, 0.0f)), 0.25f, 0.25f, CITY_STEEL);
			obs_add_brace(poi, obs_yaw_to_world(pos, yaw, Vec3(2.5f, 3.5f, 0.0f)),
					obs_yaw_to_world(pos, yaw, Vec3(1.2f, H - 1.2f, 0.0f)), 0.25f, 0.25f, CITY_STEEL);
			obs_add_box(poi, pos, yaw, -4.6f, H - 1.2f, -1.5f, 4.6f, H, 1.5f, shell_mat);
			// Suspended hook platform
			obs_add_box(poi, pos, yaw, 0.4f, 6.8f, -1.2f, 2.8f, 7.6f, 1.2f, CITY_RUSTED_STEEL);
			obs_add_box(poi, pos, yaw, 1.44f, 7.6f, -0.16f, 1.76f, H - 1.2f, 0.16f, CITY_STEEL);
			obs_emit_hazard(out_hazards, id_prefix + "_deck", poi_idx, pos, yaw,
					Vec3(-1.8f, 3.52f, 0.0f), Vec3(0.0f, 1.0f, 0.0f), 6);
			obs_emit_hazard(out_hazards, id_prefix + "_overhang", poi_idx, pos, yaw,
					Vec3(0.0f, H - 1.25f, 0.0f), Vec3(0.0f, -1.0f, 0.0f), 4);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(1.8f, 3.52f, 0.0f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, 3, pos, yaw, Vec3(0.0f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		case OCEAN_SEA_STACK: {
			const float H = 10.0f + float(h % 5u); // 10-14 m above y=0
			const uint8_t chest_tier = std::max<uint8_t>(tier, 2);
			obs_add_box(poi, pos, yaw, -2.5f, seabed_local, -2.5f, 2.5f, 2.2f, 2.5f, CITY_CLIFF_ROCK);
			obs_add_box(poi, pos, yaw, -1.9f, 2.2f, -1.9f, 1.9f, H - 1.0f, 1.9f, CITY_ROCK);
			obs_add_box(poi, pos, yaw, -2.2f, H - 1.0f, -2.2f, 2.2f, H, 2.2f, CITY_CLIFF_ROCK);
			// Stepped climbing ledges
			obs_add_box(poi, pos, yaw, 1.9f, 1.4f, -1.2f, 3.4f, 2.2f, 1.2f, CITY_MOSS_STONE);
			obs_add_box(poi, pos, yaw, -3.4f, 4.2f, -1.2f, -1.9f, 5.0f, 1.2f, CITY_ROCK);
			obs_add_box(poi, pos, yaw, -1.2f, 7.0f, 1.9f, 1.2f, 7.8f, 3.3f, CITY_CLIFF_ROCK);
			obs_emit_hazard(out_hazards, id_prefix + "_wall", poi_idx, pos, yaw,
					Vec3(0.0f, 4.0f, 1.95f), Vec3(0.0f, 0.0f, 1.0f), 3);
			obs_emit_hazard(out_hazards, id_prefix + "_deck", poi_idx, pos, yaw,
					Vec3(2.6f, 2.22f, 0.0f), Vec3(0.0f, 1.0f, 0.0f), 6);
			obs_emit_toy(out_toys, id_prefix + "_toy", pos, yaw, Vec3(-2.6f, 5.02f, 0.0f),
					Vec3(0.0f, 0.0f, 1.0f), 0);
			obs_emit_chest(out_chests, poi_idx, chest_tier, pos, yaw, Vec3(0.0f, H + 0.02f, 0.0f), 0, chest_yaw);
			break;
		}
		default:
			break;
	}
}
