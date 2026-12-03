// The flooded archipelago: five POI tiers (islands, ships, huge walls, floating islands, beacon spire),
// solid ruined building hills, PEAK-style random exterior props, and a distant skyline.
#include "city_terrain.h"

#include "core/noise.h"

#include <algorithm>
#include <atomic>
#include <cmath>

namespace dkv {

namespace {

constexpr float PI_F = 3.14159265f;
constexpr float BED = -14.0f; // the sea bed
constexpr float FOUNDATION_HALF = 8.0f, FOUNDATION_TOP = 2.0f;
constexpr float FOUNDATION_CLEAR = 35.0f; // clear water radius around (0, 0) for sea-level POIs
constexpr float SEA_GAP = 32.5f; // macro 2D water gap so worst-case diagonal post-scatter bounds stay >= 28 m apart
constexpr float FLOAT_GAP = 25.0f; // macro 3D gap so post-scatter bounds stay >= 20 m apart
constexpr float SKY_FROM = 360.0f, SKY_PITCH = 56.0f;
constexpr int SKY_PERCENT = 30;
constexpr int ATTEMPTS = 512;

constexpr uint32_t SEED_LAYOUT = 101, SEED_SKY = 211, SEED_BED = 701;

// The solid nearest to a point, as it is built up.
struct Nearest {
	float sd = 1e9f;
	uint8_t m = CITY_RUBBLE;
	void add(float d, uint8_t material) {
		if (d < sd) sd = d, m = material;
	}
};

float box(const Vec3 &p, float x0, float y0, float z0, float x1, float y1, float z1) {
	const float qx = std::max(x0 - p.x, p.x - x1);
	const float qy = std::max(y0 - p.y, p.y - y1);
	const float qz = std::max(z0 - p.z, p.z - z1);
	const float ox = std::max(qx, 0.0f), oy = std::max(qy, 0.0f), oz = std::max(qz, 0.0f);
	return std::sqrt(ox * ox + oy * oy + oz * oz) + std::min(std::max(qx, std::max(qy, qz)), 0.0f);
}

float unit(uint32_t h) { return (h & 0xffff) / 65535.0f; }
float range(uint32_t h, float lo, float hi) { return lo + (hi - lo) * unit(h); }
float snap(float v) { return std::floor(v + 0.5f); }

// Compute world AABB for a yaw-rotated local box, padded for cantilevered/tilted/craggy macro features.
void compute_poi_bounds(CityPOI &poi) {
	const float c = std::fabs(std::cos(poi.yaw)), s = std::fabs(std::sin(poi.yaw));
	float pad = 0.0f;
	if (poi.kind == CityPOI::SPIRE) pad = 4.0f;
	else if (poi.kind == CityPOI::SKYLINE) pad = 12.0f;
	else if (poi.kind == CityPOI::RUIN_MASSIF) pad = 5.5f;
	else if (poi.kind == CityPOI::WALL || poi.kind == CityPOI::ISLAND || poi.kind == CityPOI::FLOATING_ISLAND) pad = 3.0f;
	else if (poi.kind == CityPOI::SHIP || poi.kind == CityPOI::RUIN_CLUSTER) pad = 2.5f;
	const float hx = poi.size.x * 0.5f + pad, hz = poi.size.z * 0.5f + pad;
	const float rx = c * hx + s * hz;
	const float rz = s * hx + c * hz;
	const float y_pad_lo = (poi.kind == CityPOI::SHIP) ? 4.0f : 0.0f;
	const float y_pad_hi = (poi.kind == CityPOI::SHIP) ? 3.5f
			: ((poi.kind == CityPOI::WALL) ? 8.0f : ((poi.kind == CityPOI::RUIN_MASSIF) ? 3.0f : 2.5f));
	poi.bmin = Vec3(poi.center.x - rx, poi.base_y - y_pad_lo, poi.center.z - rz);
	poi.bmax = Vec3(poi.center.x + rx, poi.roof_y + y_pad_hi, poi.center.z + rz);
}

float box_gap_2d(const Vec3 &amin, const Vec3 &amax, const Vec3 &bmin, const Vec3 &bmax) {
	const float dx = std::max(0.0f, std::max(amin.x - bmax.x, bmin.x - amax.x));
	const float dz = std::max(0.0f, std::max(amin.z - bmax.z, bmin.z - amax.z));
	return std::sqrt(dx * dx + dz * dz);
}

float box_gap_3d(const Vec3 &amin, const Vec3 &amax, const Vec3 &bmin, const Vec3 &bmax) {
	const float dx = std::max(0.0f, std::max(amin.x - bmax.x, bmin.x - amax.x));
	const float dy = std::max(0.0f, std::max(amin.y - bmax.y, bmin.y - amax.y));
	const float dz = std::max(0.0f, std::max(amin.z - bmax.z, bmin.z - amax.z));
	return std::sqrt(dx * dx + dy * dy + dz * dz);
}

bool crosses_aabb(const Vec3 &a, const Vec3 &b, const Vec3 &lo, const Vec3 &hi) {
	float from = 0.0f, to = 1.0f;
	for (int i = 0; i < 3; i++) {
		const float d = b[i] - a[i];
		if (std::fabs(d) < 1e-6f) {
			if (a[i] <= lo[i] || a[i] >= hi[i]) return false;
			continue;
		}
		const float u = (lo[i] - a[i]) / d, v = (hi[i] - a[i]) / d;
		from = std::max(from, std::min(u, v));
		to = std::min(to, std::max(u, v));
	}
	return to - from > 1e-4f;
}

// Rotate vector v by angle around unit axis k (Rodrigues' formula).
Vec3 rotate_axis(const Vec3 &v, const Vec3 &k, float angle) {
	const float c = std::cos(angle), s = std::sin(angle);
	const float dot = k.x * v.x + k.y * v.y + k.z * v.z;
	const Vec3 cross(k.y * v.z - k.z * v.y, k.z * v.x - k.x * v.z, k.x * v.y - k.y * v.x);
	return Vec3(
			v.x * c + cross.x * s + k.x * dot * (1.0f - c),
			v.y * c + cross.y * s + k.y * dot * (1.0f - c),
			v.z * c + cross.z * s + k.z * dot * (1.0f - c));
}

// Shared deterministic tilt parameters for a ruined building (used by SDF, occlusion, and rooftop scatter).
bool building_tilt(float cx, float cz, uint32_t id, float max_tilt_rad, bool lean_inward, Vec3 &axis, float &tilt) {
	if (max_tilt_rad <= 0.01f || (!lean_inward && (id % 4u) == 0u)) return false;
	const float min_t = std::min(0.16f, max_tilt_rad);
	tilt = min_t + (max_tilt_rad - min_t) * unit(id >> 4);
	float az = unit(id >> 12) * 2.0f * PI_F;
	if (lean_inward && (cx * cx + cz * cz) > 1.0f) {
		az = std::atan2(-cz, -cx) + (unit(id >> 12) * 2.0f - 1.0f) * 0.35f;
	}
	axis = Vec3(-std::sin(az), 0.0f, std::cos(az));
	return true;
}

// Solid unenterable ruined skyscraper monolith (BotW hill): deterministic tilt/lean, stepped setback,
// deep ~2.0 m 3D waffle-grid window pockets, broken roofline, and physical 3D draping overgrowth curtains.
// If lean_inward is true, the tower leans toward the local origin (0, 0) to form dramatic leaning voxel triangles.
void add_solid_building(Nearest &n, const Vec3 &lp, float x0, float z0, float x1, float z1, float y0, float roof,
		uint32_t id, float cell, float max_tilt_rad = 0.34f, bool lean_inward = false) {
	const float w = x1 - x0, d = z1 - z0;
	const float cx = (x0 + x1) * 0.5f, cz = (z0 + z1) * 0.5f;
	const float py = std::max(y0, 0.0f);

	// Deterministic tilt around waterline/plaza pivot so leaning towers blend into varied voxel triangles.
	Vec3 bp = lp;
	Vec3 axis;
	float tilt = 0.0f;
	if (building_tilt(cx, cz, id, max_tilt_rad, lean_inward, axis, tilt)) {
		const Vec3 rel(lp.x - cx, lp.y - py, lp.z - cz);
		// Positive query rotation tilts the building top toward (+cos(az), +sin(az)), i.e. inward when lean_inward.
		const Vec3 rot = rotate_axis(rel, axis, tilt);
		bp = Vec3(cx + rot.x, py + rot.y, cz + rot.z);
	}

	const float step_y = y0 + (roof - y0) * 0.65f;
	const float inset = std::min(1.8f, std::min(w, d) * 0.16f);
	float shell_sd = box(bp, x0, y0, z0, x1, step_y, z1);
	if (roof > step_y + 1.0f) {
		shell_sd = std::min(shell_sd, box(bp, x0 + inset, step_y - 0.5f, z0 + inset, x1 - inset, roof, z1 - inset));
	}

	// Diagonal broken shear + 3D noise crumbling on upper roofline.
	float roof_cut = -1e9f;
	if (bp.y > roof - 7.5f) {
		const float shear = ((id & 8u) ? 1.0f : -1.0f) * (bp.x - cx) * 0.20f;
		const float brk = (noise3(bp.x * 0.16f, bp.y * 0.16f, bp.z * 0.16f, id + 307u) - 0.22f) * 4.0f;
		roof_cut = bp.y - (roof + shear - std::max(0.0f, brk));
		shell_sd = std::max(shell_sd, roof_cut);
	}
	if (shell_sd >= cell * 2.0f + 0.6f) return;

	const int style = (int)(id % 4u);
	const uint8_t base_m = style == 0 ? CITY_CONCRETE
			: (style == 1 ? CITY_BRICK : (style == 2 ? CITY_WEATHERED_STONE : CITY_STEEL));
	const uint8_t pier_m = style == 0 ? CITY_STEEL
			: (style == 1 ? CITY_WEATHERED_STONE : CITY_RUSTED_STEEL);

	if (cell > 1.5f) {
		uint8_t m = base_m;
		if (bp.y > roof - 2.0f || roof_cut > -1.2f) m = (id & 4u) ? CITY_OVERGROWTH : CITY_BROKEN_CONCRETE;
		else if (lp.y < 2.0f && lp.y > -2.5f) m = CITY_MOSS_STONE;
		n.add(shell_sd, m);
		return;
	}

	// Physical 3D cascading overgrowth curtains draping down from roofline and ledges.
	if (bp.y > 2.2f && shell_sd < 1.0f && shell_sd > -1.2f) {
		const float top_bias = std::clamp((bp.y - (roof - 16.0f)) / 16.0f, 0.0f, 1.0f);
		const float drape = noise3(bp.x * 0.22f, bp.y * 0.045f, bp.z * 0.22f, id + 613u) + top_bias * 0.42f;
		if (drape > 0.56f) {
			n.add(shell_sd - 0.36f, (drape > 0.74f) ? CITY_FOLIAGE : CITY_OVERGROWTH);
		}
	}

	// Deep ~2.0 m 3D waffle-grid facade: solid CHAR inner core + carved outer structural grid.
	const float depth = std::min(2.0f, std::min(w, d) * 0.24f);
	float core_sd = box(bp, x0 + depth, y0, z0 + depth, x1 - depth, step_y, z1 - depth);
	if (roof > step_y + 1.0f) {
		const float ui = inset + depth;
		if (x1 - ui > x0 + ui + 1.0f && z1 - ui > z0 + ui + 1.0f) {
			core_sd = std::min(core_sd, box(bp, x0 + ui, step_y - 0.5f, z0 + ui, x1 - ui, roof - 1.0f, z1 - ui));
		}
	}
	if (bp.y > roof - 7.5f) core_sd = std::max(core_sd, roof_cut);

	const bool in_upper = bp.y > step_y && roof > step_y + 1.0f;
	const float cx0 = in_upper ? x0 + inset : x0;
	const float cx1 = in_upper ? x1 - inset : x1;
	const float cz0 = in_upper ? z0 + inset : z0;
	const float cz1 = in_upper ? z1 - inset : z1;

	float carved_shell = shell_sd;
	if (bp.y > std::max(y0 + 2.5f, 1.8f) && bp.y < roof - 2.2f) {
		const float fy = bp.y - std::floor(bp.y / 4.4f) * 4.4f;
		// Protruding floor slab 1.35 m tall; window opening 3.0 m tall.
		const float wy = std::max(1.35f - fy, fy - 4.35f);
		const float fx = std::fabs(bp.x - std::round(bp.x / 4.0f) * 4.0f);
		const float fz = std::fabs(bp.z - std::round(bp.z / 4.0f) * 4.0f);
		// Vertical mullions 1.24 m wide; window bay 2.76 m wide; solid corner piers 1.45 m.
		const float wx = 0.62f - fx;
		const float wz = 0.62f - fz;
		const float in_x_span = std::max((cx0 + 1.45f) - bp.x, bp.x - (cx1 - 1.45f));
		const float in_z_span = std::max((cz0 + 1.45f) - bp.z, bp.z - (cz1 - 1.45f));
		const float cav_x = std::max(wy, std::max(wx, in_x_span));
		const float cav_z = std::max(wy, std::max(wz, in_z_span));
		const float cav = std::min(cav_x, cav_z);
		carved_shell = std::max(shell_sd, -cav);
	}

	uint8_t shell_m = base_m;
	if (bp.y > roof - 1.4f || roof_cut > -1.1f) {
		shell_m = (id & 4u) ? CITY_OVERGROWTH : CITY_BROKEN_CONCRETE;
	} else if (lp.y < 2.0f && lp.y > -2.5f) {
		shell_m = (id & 2u) ? CITY_MOSS_STONE : CITY_BROKEN_CONCRETE;
	} else {
		const float dx = std::min(std::fabs(bp.x - cx0), std::fabs(bp.x - cx1));
		const float dz = std::min(std::fabs(bp.z - cz0), std::fabs(bp.z - cz1));
		if (dx < 1.45f && dz < 1.45f) shell_m = pier_m;
	}

	if (core_sd < carved_shell) n.add(core_sd, CITY_CHAR);
	else n.add(carved_shell, shell_m);
}

void add_island(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float plaza_y = 4.5f + (float)(poi.id % 4);
	// Stratified 3-tier rocky seawall plinth rising from seabed to stepped terraces.
	if (lp.y <= plaza_y + cell * 2.0f) {
		const float t = std::clamp((lp.y - BED) / (plaza_y - BED), 0.0f, 1.0f);
		// Stepped geological ledges instead of a smooth cone.
		const float step_t = std::floor(t * 4.0f) * 0.25f;
		const float taper = 1.0f - 0.16f * t - 0.10f * step_t;
		const float ex = lp.x / std::max(1.0f, rx * taper);
		const float ez = lp.z / std::max(1.0f, rz * taper);
		const float r_norm = std::sqrt(ex * ex + ez * ez);
		const float crag = cell <= 2.5f
				? noise3(lp.x * 0.12f, lp.y * 0.16f, lp.z * 0.12f, poi.id + 13u) * 0.15f
				: 0.0f;
		const float radial_sd = (r_norm - (1.0f + crag)) * std::min(rx, rz) * taper;
		// Raised inner plaza terrace stepping up 1.5 m above outer shore rim.
		const float local_top = (r_norm < 0.72f) ? plaza_y : (plaza_y - 1.8f);
		const float mound_sd = std::max(radial_sd, lp.y - local_top);
		uint8_t m = CITY_CLIFF_ROCK;
		if (lp.y >= local_top - 1.3f) {
			if (r_norm < 0.48f) m = (poi.id & 2u) ? CITY_WEATHERED_STONE : CITY_CONCRETE;
			else m = (r_norm < 0.78f) ? CITY_OVERGROWTH : CITY_FOLIAGE;
		} else if (lp.y >= -1.0f && lp.y <= 2.2f) {
			m = (crag > 0.0f) ? CITY_MOSS_STONE : CITY_SAND;
		} else if (lp.y > 2.2f) {
			m = (crag > 0.02f) ? CITY_ROCK : CITY_CLIFF_ROCK;
		}
		n.add(mound_sd, m);
	}
	// Chunky timber dock jutting into the water on +X with pilings descending to seabed.
	n.add(box(lp, rx * 0.52f, 0.4f, -2.4f, rx + 2.6f, 2.0f, 2.4f), CITY_TIMBER);
	if (cell <= 1.5f) {
		for (int p = 0; p < 2; p++) {
			const float px = rx * 0.72f + p * 3.8f;
			n.add(box(lp, px - 0.65f, BED, -2.3f, px + 0.65f, 2.6f, -1.1f), CITY_TIMBER);
			n.add(box(lp, px - 0.65f, BED, 1.1f, px + 0.65f, 2.6f, 2.3f), CITY_TIMBER);
		}
		// Weathered concrete seawall quay blocks flanking the dock landing.
		n.add(box(lp, rx * 0.35f, 0.0f, -5.2f, rx * 0.75f, plaza_y + 0.8f, -2.8f), CITY_WEATHERED_STONE);
		n.add(box(lp, rx * 0.35f, 0.0f, 2.8f, rx * 0.75f, plaza_y + 0.6f, 5.0f), CITY_BROKEN_CONCRETE);
	}
	// 2-3 detailed tilted/upright solid ruined buildings rising out of the island plaza.
	const int bcount = 2 + (int)((poi.id >> 3) % 2);
	for (int i = 0; i < bcount; i++) {
		const uint32_t bh = hash3(i, 11, (int)poi.id, 503u);
		const float bw = 7.5f + (float)(bh % 5), bd = 7.5f + (float)((bh >> 4) % 5);
		const float ox = (i == 0) ? -rx * 0.25f : ((i == 1) ? rx * 0.22f : -rx * 0.08f);
		const float oz = (i == 0) ? -rz * 0.22f : ((i == 1) ? rz * 0.20f : rz * 0.26f);
		const float bx = ox - bw * 0.5f, bz = oz - bd * 0.5f;
		const float broof = (i == 0) ? poi.roof_y
				: std::min(poi.roof_y - 2.5f, plaza_y + 8.5f + (float)((bh >> 8) % 8));
		add_solid_building(n, lp, bx, bz, bx + bw, bz + bd, plaza_y - 2.5f, broof, bh, cell,
				i == 0 ? 0.24f : 0.36f, i > 0);
	}
}

void add_ruin_cluster(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	// Submerged rubble & moss-stone reef linking the cluster.
	const float reef = box(lp, -rx, BED, -rz, rx, 1.8f, rz);
	n.add(reef, lp.y > 0.2f ? CITY_MOSS_STONE : CITY_RUBBLE);
	// Main central ruined monolith + 2 leaning flanking towers that lean inward into varied voxel triangles.
	const float mw = rx * 1.1f, md = rz * 1.1f;
	add_solid_building(n, lp, -mw * 0.5f, -md * 0.5f, mw * 0.5f, md * 0.5f, BED, poi.roof_y, poi.id, cell, 0.22f, false);
	const uint32_t h1 = hash3(1, 7, (int)poi.id, 509u);
	add_solid_building(n, lp, -rx + 0.5f, -rz + 0.5f, -rx + 10.5f, -rz + 10.5f, BED, poi.roof_y * 0.72f, h1 | 1u, cell, 0.42f, true);
	const uint32_t h2 = hash3(2, 7, (int)poi.id, 509u);
	add_solid_building(n, lp, rx - 10.5f, rz - 10.5f, rx - 0.5f, rz - 0.5f, BED, poi.roof_y * 0.58f, h2 | 2u, cell, 0.42f, true);
}

struct MassifTower {
	float x0, z0, x1, z1, roof, max_tilt;
	uint32_t id;
	bool lean_inward;
};

struct MassifLayout {
	MassifTower towers[7];
	int count = 0;
};

// Deterministic 5-7 leaning waffle-grid towers forming a stepped mountain-triangle ridge along local X.
MassifLayout massif_towers(const CityPOI &poi) {
	MassifLayout out;
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	auto push = [&](float cx, float cz, float w, float d, float roof, float max_tilt, uint32_t id, bool lean_inward) {
		if (out.count >= 7) return;
		const float hw = std::min(w * 0.5f, hx - 1.0f);
		const float hd = std::min(d * 0.5f, hz - 1.0f);
		const float x0 = std::clamp(cx - hw, -hx + 0.5f, hx - 2.0f * hw - 0.5f);
		const float z0 = std::clamp(cz - hd, -hz + 0.5f, hz - 2.0f * hd - 0.5f);
		out.towers[out.count++] = {x0, z0, x0 + 2.0f * hw, z0 + 2.0f * hd, roof, max_tilt, id, lean_inward};
	};

	// 2 central peak towers straddling local origin along X so they lean together into a bold mountain apex
	// without leaning broadside past ±Z AABB bounds.
	const uint32_t h0 = hash3(0, 19, (int)poi.id, 733u);
	const uint32_t h1 = hash3(1, 19, (int)poi.id, 733u);
	push(-range(h0, 4.2f, 6.5f), range(h0 >> 8, -1.0f, 1.0f), range(h0 >> 16, 13.0f, 16.0f),
			range(h0 >> 4, 12.0f, 15.0f), poi.roof_y, range(h0 >> 12, 0.16f, 0.22f), h0 | 1u, true);
	push(range(h1, 4.2f, 6.8f), range(h1 >> 8, -1.0f, 1.0f), range(h1 >> 16, 12.5f, 15.5f),
			range(h1 >> 4, 11.5f, 14.5f), poi.roof_y * range(h1 >> 12, 0.88f, 0.96f),
			range(h1 >> 20, 0.16f, 0.22f), h1 | 2u, true);

	// 2 mid-shoulder towers stepping down on both sides with Z stagger for 3D depth.
	for (int s = 0; s < 2; s++) {
		const float sign = (s == 0) ? -1.0f : 1.0f;
		const uint32_t hs = hash3(2 + s, 19, (int)poi.id, 733u);
		const float cx = sign * hx * range(hs, 0.30f, 0.36f);
		const float cz = ((s == 0) ? 1.0f : -1.0f) * range(hs >> 8, 1.5f, std::min(3.8f, hz * 0.30f));
		push(cx, cz, range(hs >> 16, 14.0f, 17.0f), range(hs >> 4, 12.5f, 15.0f),
				poi.roof_y * range(hs >> 12, 0.68f, 0.82f), range(hs >> 20, 0.16f, 0.24f), hs | 1u, true);
	}

	// 2 outer flank towers completing the broad triangular silhouette down toward the water.
	for (int s = 0; s < 2; s++) {
		const float sign = (s == 0) ? -1.0f : 1.0f;
		const uint32_t hf = hash3(4 + s, 19, (int)poi.id, 733u);
		const float cx = sign * hx * range(hf, 0.62f, 0.72f);
		const float cz = ((s == 0) ? -1.0f : 1.0f) * range(hf >> 8, 1.0f, std::min(3.4f, hz * 0.26f));
		push(cx, cz, range(hf >> 16, 13.0f, 16.0f), range(hf >> 4, 11.5f, 14.0f),
				poi.roof_y * range(hf >> 12, 0.46f, 0.60f), range(hf >> 20, 0.16f, 0.24f), hf | 1u, true);
	}

	// Optional 7th buttress tower on wider massifs for extra asymmetric ridge bulk.
	if (poi.size.x >= 72.0f) {
		const uint32_t hb = hash3(6, 19, (int)poi.id, 733u);
		const float sign = (hb & 1u) ? 1.0f : -1.0f;
		push(sign * hx * range(hb >> 4, 0.14f, 0.24f), -sign * range(hb >> 8, 4.0f, std::min(7.0f, hz * 0.45f)),
				range(hb >> 16, 9.5f, 12.5f), range(hb >> 12, 9.0f, 12.0f),
				poi.roof_y * range(hb >> 20, 0.48f, 0.64f), 0.34f, hb | 1u, true);
	}
	return out;
}

void add_ruin_massif(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	// Shared stepped craggy rubble/cliff skirt anchoring all towers into one ruined mountain base.
	const float x_norm = std::clamp(std::fabs(lp.x) / std::max(1.0f, hx), 0.0f, 1.5f);
	const float skirt_top = (x_norm < 0.45f) ? (7.5f + (float)(poi.id % 2) * 1.5f)
			: ((x_norm < 0.78f) ? 4.5f : 2.2f);
	if (lp.y <= skirt_top + cell * 2.0f + 1.5f) {
		const float t = std::clamp((lp.y - BED) / (skirt_top - BED), 0.0f, 1.0f);
		const float taper = 1.0f - 0.14f * t;
		const float ex = lp.x / std::max(1.0f, hx * taper);
		const float ez = lp.z / std::max(1.0f, hz * taper);
		const float r_norm = std::sqrt(ex * ex + ez * ez);
		const float crag = cell <= 2.5f
				? noise3(lp.x * 0.11f, lp.y * 0.15f, lp.z * 0.11f, poi.id + 47u) * 0.16f
				: 0.0f;
		const float radial_sd = (r_norm - (1.0f + crag)) * std::min(hx, hz) * taper;
		const float skirt_sd = std::max(radial_sd, lp.y - skirt_top);
		uint8_t m = CITY_CLIFF_ROCK;
		if (lp.y >= skirt_top - 1.2f) m = (crag > 0.02f) ? CITY_OVERGROWTH : CITY_BROKEN_CONCRETE;
		else if (lp.y >= -1.0f && lp.y <= 2.4f) m = (crag > 0.0f) ? CITY_MOSS_STONE : CITY_RUBBLE;
		else if (lp.y > 2.4f) m = (crag > 0.03f) ? CITY_BROKEN_CONCRETE : CITY_CLIFF_ROCK;
		n.add(skirt_sd, m);
	}

	const MassifLayout ml = massif_towers(poi);
	for (int i = 0; i < ml.count; i++) {
		const MassifTower &t = ml.towers[i];
		add_solid_building(n, lp, t.x0, t.z0, t.x1, t.z1, BED, t.roof, t.id, cell, t.max_tilt, t.lean_inward);
	}
}

// Accurate ray-vs-POI occlusion matching actual solid geometry (`is_solid()`):
// Checks solid cores of RUIN_MASSIF, WALL, SPIRE, RUIN_CLUSTER, and FLOATING_ISLAND; for RUIN_MASSIF,
// transforms the ray into each tower's exact tilted frame and tests both lower and stepped upper solid cores.
bool crosses_poi(const Vec3 &a, const Vec3 &b, const CityPOI &p) {
	if (p.kind == CityPOI::ISLAND || p.kind == CityPOI::SHIP || p.kind == CityPOI::SKYLINE) return false;
	if (!crosses_aabb(a, b, p.bmin, p.bmax)) return false;
	if (p.kind == CityPOI::SPIRE) {
		const Vec3 lo(p.center.x - 4.5f, BED, p.center.z - 4.5f);
		const Vec3 hi(p.center.x + 4.5f, p.roof_y - 20.0f, p.center.z + 4.5f);
		return crosses_aabb(a, b, lo, hi);
	}
	if (p.kind == CityPOI::FLOATING_ISLAND) {
		const float rx = p.size.x * 0.36f, rz = p.size.z * 0.36f;
		const float top_y = p.base_y + p.size.y * 0.68f;
		return crosses_aabb(a, b, Vec3(p.center.x - rx, p.base_y + 3.0f, p.center.z - rz),
				Vec3(p.center.x + rx, top_y, p.center.z + rz));
	}
	if (p.kind == CityPOI::RUIN_CLUSTER) {
		const float rx = p.size.x * 0.24f, rz = p.size.z * 0.24f;
		return crosses_aabb(a, b, Vec3(p.center.x - rx, BED, p.center.z - rz),
				Vec3(p.center.x + rx, p.roof_y - 6.0f, p.center.z + rz));
	}
	const float c = std::cos(-p.yaw), s = std::sin(-p.yaw);
	auto to_local = [&](const Vec3 &w) {
		const float dx = w.x - p.center.x, dz = w.z - p.center.z;
		return Vec3(c * dx - s * dz, w.y, s * dx + c * dz);
	};
	const Vec3 la = to_local(a), lb = to_local(b);
	const float hx = p.size.x * 0.5f, hz = p.size.z * 0.5f;
	if (p.kind == CityPOI::WALL) {
		return crosses_aabb(la, lb, Vec3(-hx + 2.0f, BED, -hz * 0.6f), Vec3(hx - 2.0f, p.roof_y - 10.0f, hz * 0.6f));
	}
	// RUIN_MASSIF: base rubble skirt + each tilted tower's solid inner core (lower + stepped upper tier).
	if (crosses_aabb(la, lb, Vec3(-hx * 0.80f, BED, -hz * 0.70f), Vec3(hx * 0.80f, 3.0f, hz * 0.70f)))
		return true;
	const MassifLayout ml = massif_towers(p);
	for (int i = 0; i < ml.count; i++) {
		const MassifTower &t = ml.towers[i];
		const float cx = (t.x0 + t.x1) * 0.5f, cz = (t.z0 + t.z1) * 0.5f;
		Vec3 ta = la, tb = lb;
		Vec3 axis;
		float tilt = 0.0f;
		if (building_tilt(cx, cz, t.id, t.max_tilt, t.lean_inward, axis, tilt)) {
			const Vec3 ra = rotate_axis(Vec3(la.x - cx, la.y, la.z - cz), axis, tilt);
			const Vec3 rb = rotate_axis(Vec3(lb.x - cx, lb.y, lb.z - cz), axis, tilt);
			ta = Vec3(cx + ra.x, ra.y, cz + ra.z);
			tb = Vec3(cx + rb.x, rb.y, cz + rb.z);
		}
		const float w = t.x1 - t.x0, d = t.z1 - t.z0;
		const float depth = std::min(2.0f, std::min(w, d) * 0.24f) + 0.5f;
		const float step_y = BED + (t.roof - BED) * 0.65f;
		const Vec3 lo_l(t.x0 + depth, BED, t.z0 + depth);
		const Vec3 hi_l(t.x1 - depth, step_y, t.z1 - depth);
		if (lo_l.x < hi_l.x && lo_l.z < hi_l.z && crosses_aabb(ta, tb, lo_l, hi_l)) return true;
		const float ui = depth + std::min(1.8f, std::min(w, d) * 0.16f);
		const Vec3 lo_u(t.x0 + ui, step_y, t.z0 + ui);
		const Vec3 hi_u(t.x1 - ui, std::max(step_y + 0.5f, t.roof - 7.0f), t.z1 - ui);
		if (lo_u.x < hi_u.x && lo_u.z < hi_u.z && crosses_aabb(ta, tb, lo_u, hi_u)) return true;
	}
	return false;
}

void add_ship(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	// Apply subtle deterministic roll & pitch so the freighter lists in the sea.
	const float roll = (((poi.id & 1) ? 1.0f : -1.0f) * (0.09f + 0.08f * unit(poi.id >> 8)));
	const float pitch = (((poi.id & 2) ? 1.0f : -1.0f) * (0.04f + 0.05f * unit(poi.id >> 16)));
	const float cr = std::cos(roll), sr = std::sin(roll);
	const float cp = std::cos(pitch), sp = std::sin(pitch);
	const float cy = lp.y - 6.0f;
	const float rx_x = cp * lp.x - sp * cy;
	const float ry_1 = sp * lp.x + cp * cy;
	const Vec3 sp_p(rx_x, cr * ry_1 - sr * lp.z + 6.0f, sr * ry_1 + cr * lp.z);

	const float hl = poi.size.x * 0.5f, hb = poi.size.z * 0.5f;
	const float deck_y = 9.5f + (float)(poi.id % 3);
	// Tapered bow half-beam for lx > 0.15 * hl.
	const float bow_t = std::clamp((sp_p.x - hl * 0.15f) / (hl * 0.85f), 0.0f, 1.0f);
	const float beam_here = std::max(1.2f, hb * (1.0f - 0.85f * bow_t * bow_t));
	float hull = box(sp_p, -hl, poi.base_y, -beam_here, hl, deck_y, beam_here);
	// Raised bow forecastle deck.
	if (sp_p.x > hl * 0.42f) {
		hull = std::min(hull, box(sp_p, hl * 0.45f, deck_y - 0.5f, -beam_here, hl, deck_y + 2.2f, beam_here));
	}
	// Horizontal hull strake/rib relief & 2 shallow recessed midship cargo holds.
	if (cell <= 1.5f) {
		const float fy = std::fabs(sp_p.y - std::round(sp_p.y / 2.6f) * 2.6f);
		if (fy < 0.45f && sp_p.y < deck_y - 0.8f && sp_p.y > poi.base_y + 1.0f) {
			hull = std::min(hull, box(sp_p, -hl, sp_p.y - 0.4f, -(beam_here + 0.45f), hl, sp_p.y + 0.4f, beam_here + 0.45f));
		}
		// 2 shallow recessed cargo hold wells along midship (hull stays solid below deck_y - 2.0).
		const float h1 = box(sp_p, -hl * 0.22f, deck_y - 2.0f, -(hb * 0.58f), hl * 0.08f, deck_y + 1.2f, hb * 0.58f);
		const float h2 = box(sp_p, hl * 0.16f, deck_y - 2.0f, -(hb * 0.52f), hl * 0.38f, deck_y + 1.2f, hb * 0.52f);
		hull = std::max(hull, -std::min(h1, h2));
	}
	if (hull < cell * 2.0f) {
		uint8_t hm = CITY_RUSTED_STEEL;
		if (sp_p.y >= deck_y - 1.1f) hm = CITY_TIMBER;
		else if (sp_p.y < 1.8f && sp_p.y > -2.0f) hm = CITY_SLUDGE;
		else if (sp_p.y > deck_y - 3.2f) hm = CITY_STEEL;
		n.add(hull, hm);
	}
	// Chunky perimeter gunwales & cargo hold coaming rims.
	if (sp_p.y >= deck_y - 0.5f && sp_p.y <= deck_y + 2.5f) {
		const float rim_out = box(sp_p, -hl, deck_y - 0.2f, -beam_here, hl, deck_y + 1.6f, beam_here);
		const float rim_in = box(sp_p, -hl + 1.6f, deck_y - 0.5f, -(beam_here - 1.6f), hl - 2.5f, deck_y + 2.5f, beam_here - 1.6f);
		n.add(std::max(rim_out, -rim_in), CITY_STEEL);
		if (cell <= 1.5f) {
			const float c1_out = box(sp_p, -hl * 0.22f - 0.8f, deck_y - 0.2f, -(hb * 0.58f + 0.8f), hl * 0.08f + 0.8f, deck_y + 1.0f, hb * 0.58f + 0.8f);
			const float c1_in = box(sp_p, -hl * 0.22f, deck_y - 0.5f, -(hb * 0.58f), hl * 0.08f, deck_y + 1.5f, hb * 0.58f);
			n.add(std::max(c1_out, -c1_in), CITY_RUSTED_STEEL);
		}
	}
	// Multi-tier aft bridge superstructure with overhanging wings, recessed 3D window band, and smokestack.
	const float bx0 = -hl * 0.88f, bx1 = -hl * 0.30f;
	const float bz = hb * 0.78f;
	const float bridge_top = poi.roof_y - 1.5f;
	const float bridge_mid = deck_y + (bridge_top - deck_y) * 0.55f;
	// Lower deckhouse tier.
	const float b_lo = box(sp_p, bx0, deck_y - 0.5f, -bz, bx1, bridge_mid, bz);
	n.add(b_lo, CITY_STEEL);
	// Upper wheelhouse tier with overhanging bridge wings & 1.2 m recessed 3D window band.
	const float wing_z = bz + 1.4f;
	const float b_hi_shell = box(sp_p, bx0 + 1.2f, bridge_mid - 0.4f, -wing_z, bx1 + 0.6f, bridge_top, wing_z);
	const float b_hi_core = box(sp_p, bx0 + 2.4f, bridge_mid - 0.4f, -(wing_z - 1.2f), bx1 - 0.6f, bridge_top - 0.8f, wing_z - 1.2f);
	if (cell <= 1.5f) {
		const float win_cut = box(sp_p, bx0 + 0.5f, bridge_top - 3.2f, -(wing_z + 0.5f), bx1 + 1.2f, bridge_top - 1.2f, wing_z + 0.5f);
		const float b_hi_carved = std::max(b_hi_shell, -win_cut);
		if (b_hi_core < b_hi_carved) n.add(b_hi_core, CITY_CHAR);
		else n.add(b_hi_carved, CITY_STEEL);
	} else {
		n.add(b_hi_shell, CITY_STEEL);
	}
	// Chunky cylindrical smokestack behind wheelhouse + radar mast.
	const float sx = bx0 + 2.4f;
	const float stack_r = std::sqrt((sp_p.x - sx) * (sp_p.x - sx) + sp_p.z * sp_p.z) - 1.7f;
	const float stack_y = std::max(bridge_mid - sp_p.y, sp_p.y - (bridge_top + 3.2f));
	const float stack_sd = std::sqrt(std::max(stack_r, 0.0f) * std::max(stack_r, 0.0f) + std::max(stack_y, 0.0f) * std::max(stack_y, 0.0f)) +
			std::min(std::max(stack_r, stack_y), 0.0f);
	n.add(stack_sd, sp_p.y > bridge_top + 2.0f ? CITY_CHAR : CITY_RUSTED_STEEL);
	// Stepped foremast + cross-yard + angled crane boom near bow.
	const float fx = hl * 0.32f;
	n.add(box(sp_p, fx - 1.1f, deck_y - 0.5f, -1.1f, fx + 1.1f, deck_y + 10.0f, 1.1f), CITY_RUSTED_STEEL);
	n.add(box(sp_p, fx - 0.8f, deck_y + 6.5f, -4.2f, fx + 0.8f, deck_y + 7.9f, 4.2f), CITY_STEEL);
}

void add_wall(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	const float crown_y = poi.roof_y - 2.0f;
	const float h_frac = std::clamp((lp.y - BED) / (crown_y - BED), 0.0f, 1.0f);
	const float thick = hz * (1.0f - 0.16f * h_frac);
	float sd = box(lp, -hx, BED, -thick, hx, crown_y, thick);

	// Recessed vertical arched wall bays (1.8 m deep) between buttress ribs on both faces.
	const float rib_period = 15.0f;
	const float rib_x = std::fabs(lp.x - std::round(lp.x / rib_period) * rib_period);
	if (cell <= 1.5f && std::fabs(lp.x) < hx - 3.5f && lp.y > 4.0f && lp.y < crown_y - 5.0f) {
		const float bay_half_w = 4.6f;
		const float bay_dx = std::fabs(rib_x - rib_period * 0.5f);
		// Arch taper at top of bay.
		const float arch_y = crown_y - 9.5f;
		const float arch_narrow = lp.y > arch_y ? (lp.y - arch_y) * 0.85f : 0.0f;
		const float eff_w = std::max(0.5f, bay_half_w - arch_narrow);
		if (bay_dx < eff_w + 2.0f) {
			const float bay_depth = std::min(1.8f, thick * 0.30f);
			const float bay_x_sd = bay_dx - eff_w;
			const float bay_y_sd = std::max(4.5f - lp.y, lp.y - (crown_y - 5.2f));
			const float bay_z_sd = (thick - bay_depth) - std::fabs(lp.z);
			const float bay_carve = std::max(bay_x_sd, std::max(bay_y_sd, bay_z_sd));
			sd = std::max(sd, -bay_carve);
		}
	}

	// Vertical buttress ribs every 15 m on both faces.
	if (std::fabs(lp.x) < hx - 3.0f && rib_x < 2.4f) {
		const float butt = box(Vec3(rib_x, lp.y, lp.z), -2.1f, BED, -(thick + 2.6f), 2.1f, crown_y - 1.2f, thick + 2.6f);
		sd = std::min(sd, butt);
	}

	// Protruding mid-height maintenance walkway ledge & conduit rib along both faces.
	const float walk_y = crown_y * 0.52f;
	if (std::fabs(lp.y - walk_y) < 3.0f) {
		sd = std::min(sd, box(lp, -hx + 1.0f, walk_y - 0.8f, -(thick + 1.7f), hx - 1.0f, walk_y + 0.7f, thick + 1.7f));
	}

	// Crenellated battlement parapets along both top edges.
	if (lp.y >= crown_y - 0.5f && lp.y <= poi.roof_y + cell) {
		const float merlon = std::fmod(std::fabs(lp.x + hx), 7.0f);
		if (merlon < 4.2f || cell > 2.0f) {
			const float p1 = box(lp, -hx, crown_y - 0.3f, -thick, hx, poi.roof_y, -thick + 1.8f);
			const float p2 = box(lp, -hx, crown_y - 0.3f, thick - 1.8f, hx, poi.roof_y, thick);
			sd = std::min(sd, std::min(p1, p2));
		}
	}

	// 2 protruding fortified gatehouse / watchtower bastions rising above crown_y.
	const float breach_side = (poi.id & 1u) ? 1.0f : -1.0f;
	const float bastion_xs[2] = {-breach_side * hx * 0.44f, breach_side * hx * 0.10f};
	bool in_bastion = false;
	for (int b = 0; b < 2; b++) {
		const float bx = bastion_xs[b];
		if (std::fabs(lp.x - bx) < 7.0f) {
			const float b_top = poi.roof_y + 6.0f;
			const float bast = box(lp, bx - 4.8f, crown_y - 8.0f, -(thick + 2.4f), bx + 4.8f, b_top, thick + 2.4f);
			if (bast < sd) {
				sd = bast;
				in_bastion = true;
			}
		}
	}

	// Jagged battle breach notched into the upper wall (kept away from bastions & center).
	const float breach_x = breach_side * hx * 0.52f;
	const float b_noise = noise3(lp.x * 0.16f, lp.y * 0.16f, lp.z * 0.16f, poi.id + 401u) * 3.0f;
	const float breach = box(lp, breach_x - 5.5f, crown_y - 10.5f, -hz - 4.0f, breach_x + 5.5f, poi.roof_y + 3.0f, hz + 4.0f) + b_noise;
	sd = std::max(sd, -breach);

	if (sd >= cell * 1.5f) return;
	uint8_t m = in_bastion ? CITY_WEATHERED_STONE : CITY_CONCRETE;
	if (lp.y < 2.0f && lp.y > -2.5f) m = CITY_MOSS_STONE;
	else if (std::fabs(breach) < 2.5f) m = CITY_BROKEN_CONCRETE;
	else if (std::fabs(lp.y - walk_y) < 1.1f && std::fabs(lp.z) > thick - 0.2f) m = CITY_STEEL;
	else if (lp.y >= crown_y - 1.0f && std::fabs(lp.z) < thick - 1.9f && !in_bastion) m = CITY_STEEL;
	else if (cell <= 1.5f && lp.y > crown_y - 12.0f && noise3(lp.x * 0.14f, lp.y * 0.05f, lp.z * 0.14f, poi.id + 77u) > 0.32f)
		m = CITY_OVERGROWTH;
	n.add(sd, m);
}

void add_floating_island(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float top_y = poi.base_y + poi.size.y * 0.68f;
	// Stratified inverted craggy underside with stepped geological rock ledges.
	if (lp.y <= top_y + cell * 2.0f) {
		const float t = std::clamp((lp.y - poi.base_y) / std::max(1.0f, top_y - poi.base_y), 0.0f, 1.0f);
		const float strata = std::floor(t * 4.5f) / 4.5f;
		const float taper = 0.14f + 0.56f * std::sqrt(t) + 0.30f * std::sqrt(strata);
		const float ex = lp.x / std::max(1.0f, rx * taper);
		const float ez = lp.z / std::max(1.0f, rz * taper);
		const float r_norm = std::sqrt(ex * ex + ez * ez);
		const float crag = cell <= 2.5f ? noise3(lp.x * 0.15f, lp.y * 0.20f, lp.z * 0.15f, poi.id + 71u) * 0.20f : 0.0f;
		const float cone_sd = std::max((r_norm - (1.0f + crag)) * std::min(rx, rz) * taper,
				std::max(poi.base_y - lp.y, lp.y - top_y));
		uint8_t m = CITY_CLIFF_ROCK;
		if (lp.y >= top_y - 1.5f) {
			if (r_norm < 0.45f) m = CITY_WEATHERED_STONE;
			else m = (r_norm < 0.78f) ? CITY_OVERGROWTH : CITY_FOLIAGE;
		} else if (t < 0.40f) {
			m = CITY_RUBBLE;
		} else if (crag > 0.03f) {
			m = CITY_ROCK;
		}
		n.add(cone_sd, m);
	}
	// Broken overhanging concrete highway / plaza deck slab with raised jersey barriers on top.
	if (lp.y >= top_y - 2.0f && lp.y <= top_y + 2.6f) {
		const float deck = box(lp, -rx * 0.88f, top_y - 1.2f, -3.6f, rx * 0.88f, top_y + 0.4f, 3.6f);
		n.add(deck, CITY_CONCRETE);
		if (cell <= 1.5f) {
			n.add(box(lp, -rx * 0.85f, top_y + 0.1f, -3.6f, rx * 0.85f, top_y + 1.4f, -2.5f), CITY_BROKEN_CONCRETE);
			n.add(box(lp, -rx * 0.85f, top_y + 0.1f, 2.5f, rx * 0.85f, top_y + 1.4f, 3.6f), CITY_BROKEN_CONCRETE);
		}
	}
	// Detailed tilted waffle-grid ruined building stub on the floating plaza.
	const float bw = rx * 0.74f, bd = rz * 0.74f;
	add_solid_building(n, lp, -bw * 0.5f, -bd * 0.5f, bw * 0.5f, bd * 0.5f, top_y - 1.5f, poi.roof_y,
			poi.id + 19u, cell, 0.22f, false);
}

void add_spire(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float crown_y = poi.roof_y - 18.0f;
	const float t = std::clamp((lp.y - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f);
	const float core_r = 6.8f - 2.2f * t;

	// Main chamfered octagonal reinforced concrete shaft with recessed vertical truss bays & collar rings.
	if (lp.y <= crown_y + cell) {
		const float sq = box(lp, -core_r, BED, -core_r, core_r, crown_y, core_r);
		const float oct = (std::fabs(lp.x) + std::fabs(lp.z)) * 0.7071f - (core_r * 1.18f);
		float shaft = std::max(sq, oct);
		// Recessed vertical truss bays (1.2 m deep) along shaft faces between horizontal collar rings.
		if (cell <= 1.5f && lp.y > 4.0f && lp.y < crown_y - 4.0f) {
			const float cy = lp.y - std::floor(lp.y / 14.0f) * 14.0f;
			if (cy > 2.4f && cy < 12.2f) {
				const float bay_depth = 1.2f;
				const float bay_x = std::max(std::fabs(lp.x) - 2.6f, (core_r - bay_depth) - std::fabs(lp.z));
				const float bay_z = std::max(std::fabs(lp.z) - 2.6f, (core_r - bay_depth) - std::fabs(lp.x));
				const float bay_y = std::max(2.6f - cy, cy - 12.0f);
				const float bay = std::max(bay_y, std::min(bay_x, bay_z));
				shaft = std::max(shaft, -bay);
			}
		}
		uint8_t m = CITY_CONCRETE;
		// Upper-altitude slick ice / snow / permafrost crusts for high-stake climbing.
		if (lp.y > 55.0f) {
			const float cn = noise3(lp.x * 0.12f, lp.y * 0.10f, lp.z * 0.12f, poi.id + 901u);
			if (cn > 0.28f) m = (lp.y > 75.0f) ? CITY_SNOW : CITY_ICE;
			else if (cn > 0.12f) m = (lp.y > 72.0f) ? CITY_ICE : CITY_PERMAFROST;
		} else if (lp.y < 2.5f) {
			m = CITY_MOSS_STONE;
		}
		n.add(shaft, m);

		// Horizontal mechanical collar rings every 14 m up the spire.
		const float collar_d = std::fabs(lp.y - std::round(lp.y / 14.0f) * 14.0f);
		if (lp.y > 6.0f && lp.y < crown_y - 3.0f && collar_d < 1.8f) {
			const float cr_r = core_r + 1.5f;
			n.add(box(lp, -cr_r, lp.y - 1.2f, -cr_r, cr_r, lp.y + 1.2f, cr_r), CITY_RUSTED_STEEL);
		}

		// 4 bold vertical steel exoskeleton ribs jutting out along +-X and +-Z.
		const float fin_r = core_r + 2.4f;
		n.add(box(lp, -fin_r, BED, -1.2f, fin_r, crown_y - 1.0f, 1.2f), CITY_STEEL);
		n.add(box(lp, -1.2f, BED, -fin_r, 1.2f, crown_y - 1.0f, fin_r), CITY_RUSTED_STEEL);

		// 5 cantilevered observation decks with raised parapet lips & underside support brackets.
		for (int k = 0; k < 5; k++) {
			const float dy = 16.0f + k * ((crown_y - 24.0f) / 4.5f);
			if (std::fabs(lp.y - dy) > 5.0f + cell) continue;
			const float side = (k & 1) ? 1.0f : -1.0f;
			const bool along_x = (k & 2) == 0;
			const float dx0 = along_x ? (side > 0 ? 0.0f : -11.5f) : -5.5f;
			const float dx1 = along_x ? (side > 0 ? 11.5f : 0.0f) : 5.5f;
			const float dz0 = along_x ? -5.5f : (side > 0 ? 0.0f : -11.5f);
			const float dz1 = along_x ? 5.5f : (side > 0 ? 11.5f : 0.0f);
			n.add(box(lp, dx0, dy - 1.8f, dz0, dx1, dy + 0.5f, dz1),
					dy > 68.0f ? CITY_SNOW : CITY_STEEL);
			// Underside tapered support bracket.
			n.add(box(lp, dx0 * 0.72f, dy - 3.6f, dz0 * 0.72f, dx1 * 0.72f, dy - 1.5f, dz1 * 0.72f), CITY_RUSTED_STEEL);
			if (cell <= 1.5f) {
				const float lip_out = box(lp, dx0, dy + 0.2f, dz0, dx1, dy + 1.5f, dz1);
				const float lip_in = box(lp, dx0 + 1.1f, dy - 0.2f, dz0 + 1.1f, dx1 - 1.1f, dy + 2.0f, dz1 - 1.1f);
				n.add(std::max(lip_out, -lip_in), CITY_STEEL);
			}
		}
	}

	// Wide stepped crown platform at crown_y with perimeter crenellations.
	n.add(box(lp, -8.2f, crown_y - 2.6f, -8.2f, 8.2f, crown_y + 0.5f, 8.2f), CITY_WEATHERED_STONE);
	n.add(box(lp, -6.5f, crown_y - 4.2f, -6.5f, 6.5f, crown_y - 2.2f, 6.5f), CITY_RUSTED_STEEL);
	if (cell <= 1.5f && lp.y >= crown_y && lp.y <= crown_y + 2.0f) {
		const float c_out = box(lp, -8.2f, crown_y + 0.2f, -8.2f, 8.2f, crown_y + 1.8f, 8.2f);
		const float c_in = box(lp, -6.8f, crown_y - 0.2f, -6.8f, 6.8f, crown_y + 2.2f, 6.8f);
		n.add(std::max(c_out, -c_in), CITY_SNOW);
	}
	// Twin chunky antenna masts rising +18 m above the crown with 3 cross-braces.
	n.add(box(lp, -5.5f, crown_y, -1.1f, -3.3f, poi.roof_y, 1.1f), CITY_RUSTED_STEEL);
	n.add(box(lp, 3.3f, crown_y, -1.1f, 5.5f, poi.roof_y, 1.1f), CITY_STEEL);
	n.add(box(lp, -5.5f, poi.roof_y - 5.0f, -0.9f, 5.5f, poi.roof_y - 3.2f, 0.9f), CITY_STEEL);
	n.add(box(lp, -5.5f, poi.roof_y - 10.5f, -0.9f, 5.5f, poi.roof_y - 9.0f, 0.9f), CITY_RUSTED_STEEL);
	n.add(box(lp, -5.5f, poi.roof_y - 15.2f, -0.9f, 5.5f, poi.roof_y - 13.8f, 0.9f), CITY_STEEL);
}

// Evaluate a single PEAK scatter prop SDF in world space.
float eval_prop(const CityProp &pr, const Vec3 &p, float cell) {
	const float margin = cell * 2.0f + pr.noise_amp;
	if (p.x < pr.bmin.x - margin || p.x > pr.bmax.x + margin ||
			p.y < pr.bmin.y - margin || p.y > pr.bmax.y + margin ||
			p.z < pr.bmin.z - margin || p.z > pr.bmax.z + margin)
		return 1e9f;
	const Vec3 rel(p.x - pr.pos.x, p.y - pr.pos.y, p.z - pr.pos.z);
	const Vec3 q = (std::fabs(pr.rot_angle) > 1e-4f) ? rotate_axis(rel, pr.rot_axis, -pr.rot_angle) : rel;
	const Vec3 &he = pr.half_extents;
	float d = 1e9f;
	if (pr.shape == CityProp::OBB) {
		d = box(q, -he.x, -he.y, -he.z, he.x, he.y, he.z);
	} else if (pr.shape == CityProp::CYLINDER) {
		const float r = std::sqrt(q.x * q.x + q.z * q.z) - he.x;
		const float dy = std::fabs(q.y) - he.y;
		d = std::sqrt(std::max(r, 0.0f) * std::max(r, 0.0f) + std::max(dy, 0.0f) * std::max(dy, 0.0f)) +
				std::min(std::max(r, dy), 0.0f);
	} else { // ROCK_BLOB
		const float ex = q.x / std::max(0.5f, he.x);
		const float ey = q.y / std::max(0.5f, he.y);
		const float ez = q.z / std::max(0.5f, he.z);
		const float rn = std::sqrt(ex * ex + ey * ey + ez * ez);
		d = (rn - 1.0f) * std::min(he.x, std::min(he.y, he.z));
	}
	if (pr.noise_amp > 0.01f && d < cell * 2.0f) {
		d += noise3(p.x * 0.28f, p.y * 0.28f, p.z * 0.28f, (uint32_t)(pr.material * 97u + 13u)) * pr.noise_amp;
	}
	return d;
}

void finalize_prop_bounds(CityProp &pr) {
	const float r = std::sqrt(pr.half_extents.x * pr.half_extents.x + pr.half_extents.y * pr.half_extents.y +
							  pr.half_extents.z * pr.half_extents.z) +
			pr.noise_amp;
	pr.bmin = Vec3(pr.pos.x - r, pr.pos.y - r, pr.pos.z - r);
	pr.bmax = Vec3(pr.pos.x + r, pr.pos.y + r, pr.pos.z + r);
	const float max_ext = std::max(pr.half_extents.x, std::max(pr.half_extents.y, pr.half_extents.z));
	pr.far_visible = max_ext >= 3.2f;
}

// PEAK-style dense clustered exterior scatter: throw 60-140 overlapping blobs, slabs, girders, foliage canopies,
// containers, and carve scars onto each POI's cliffs, bases, undersides, and climb-crusts while keeping
// macro architectural detail readable.
void scatter_poi_props(CityPOI &poi, uint32_t seed) {
	poi.props.clear();
	if (poi.kind == CityPOI::SKYLINE) return;
	const uint32_t base_s = poi.id ^ (seed * 1664525u + 1013904223u);
	const float cy = std::cos(poi.yaw), sy = std::sin(poi.yaw);
	const Vec3 macro_bmin = poi.bmin, macro_bmax = poi.bmax;
	const float pad = (poi.kind == CityPOI::FLOATING_ISLAND) ? -0.4f : 1.4f;

	auto to_world = [&](float lx, float ly, float lz) {
		return Vec3(poi.center.x + cy * lx - sy * lz, ly, poi.center.z + sy * lx + cy * lz);
	};
	auto rand_axis = [](uint32_t h) {
		const float ax = unit(h) * 2.0f - 1.0f;
		const float ay = unit(h >> 8) * 2.0f - 1.0f;
		const float az = unit(h >> 16) * 2.0f - 1.0f;
		const float alen = std::sqrt(ax * ax + ay * ay + az * az);
		return alen > 1e-3f ? Vec3(ax / alen, ay / alen, az / alen) : Vec3(0, 1, 0);
	};
	auto try_add = [&](CityProp pr) {
		finalize_prop_bounds(pr);
		// Reject any prop that would invade the starter foundation clear zone [-18, +18] XZ.
		if (pr.bmin.x < 18.0f && pr.bmax.x > -18.0f && pr.bmin.z < 18.0f && pr.bmax.z > -18.0f) return;
		// Clamp additive props against pre-scatter macro bounds so archipelago clearances never ratchet.
		if (!pr.carve) {
			if (pr.bmin.x < macro_bmin.x - pad || pr.bmax.x > macro_bmax.x + pad ||
					pr.bmin.z < macro_bmin.z - pad || pr.bmax.z > macro_bmax.z + pad ||
					pr.bmax.y > macro_bmax.y + 1.5f)
				return;
			if (poi.kind == CityPOI::FLOATING_ISLAND && pr.bmin.y < macro_bmin.y - 1.5f) return;
			poi.bmin.x = std::min(poi.bmin.x, pr.bmin.x);
			poi.bmin.y = std::min(poi.bmin.y, pr.bmin.y);
			poi.bmin.z = std::min(poi.bmin.z, pr.bmin.z);
			poi.bmax.x = std::max(poi.bmax.x, pr.bmax.x);
			poi.bmax.y = std::max(poi.bmax.y, pr.bmax.y);
			poi.bmax.z = std::max(poi.bmax.z, pr.bmax.z);
		}
		poi.props.push_back(pr);
	};

	// Emit a tight PEAK-style cluster of 3-6 overlapping blobs/slabs around a local anchor.
	auto emit_cluster = [&](int cid, float ax, float ay, float az, int count, float spread_xz, float spread_y,
								float min_s, float max_s, CityProp::Shape shape, uint8_t m0, uint8_t m1,
								float noise_amp = 0.45f, float max_tilt = 0.85f) {
		for (int j = 0; j < count; j++) {
			const uint32_t h1 = hash3(cid, j * 3 + 1, (int)poi.kind, base_s);
			const uint32_t h2 = hash3(cid, j * 3 + 2, (int)poi.kind, base_s);
			const uint32_t h3 = hash3(cid, j * 3 + 3, (int)poi.kind, base_s);
			CityProp pr;
			pr.shape = shape;
			const float ox = (unit(h1) * 2.0f - 1.0f) * spread_xz;
			const float oy = (unit(h1 >> 8) * 2.0f - 1.0f) * spread_y;
			const float oz = (unit(h1 >> 16) * 2.0f - 1.0f) * spread_xz;
			pr.pos = to_world(ax + ox, ay + oy, az + oz);
			pr.half_extents = Vec3(range(h2, min_s, max_s), range(h2 >> 8, min_s * 0.65f, max_s * 0.9f),
					range(h2 >> 16, min_s, max_s));
			pr.rot_axis = rand_axis(h3);
			pr.rot_angle = (unit(h3 >> 12) * 2.0f - 1.0f) * max_tilt;
			pr.material = (h1 & 1u) ? m1 : m0;
			pr.noise_amp = noise_amp;
			try_add(pr);
		}
	};

	// Emit a blocky voxel tree / bush canopy (timber trunk + overlapping foliage blobs).
	auto emit_tree = [&](int cid, float ax, float ay, float az) {
		const uint32_t h = hash3(cid, 99, (int)poi.kind, base_s);
		CityProp trunk;
		trunk.shape = CityProp::CYLINDER;
		trunk.pos = to_world(ax, ay + 1.4f, az);
		trunk.half_extents = Vec3(0.75f, 1.8f, 0.75f);
		trunk.rot_axis = rand_axis(h);
		trunk.rot_angle = (unit(h >> 12) * 2.0f - 1.0f) * 0.25f;
		trunk.material = CITY_TIMBER;
		try_add(trunk);
		emit_cluster(cid + 500, ax, ay + 3.4f, az, 4, 1.5f, 1.1f, 1.2f, 2.2f, CityProp::ROCK_BLOB,
				CITY_FOLIAGE, CITY_OVERGROWTH, 0.35f, 0.6f);
	};

	const float hx = poi.size.x * 0.46f, hz = poi.size.z * 0.46f;
	int cid = 0;

	if (poi.kind == CityPOI::ISLAND) {
		const float plaza_y = 4.5f + (float)(poi.id % 4);
		// 1. Dense coastal cliff rock-blob ring around the island plinth (~12 clusters x 4 = 48 blobs).
		for (int i = 0; i < 12; i++) {
			const uint32_t h = hash3(i, 11, 1, base_s);
			const float ang = (i + unit(h) * 0.6f) * (2.0f * PI_F / 12.0f);
			const float rx = std::cos(ang) * hx * range(h >> 8, 0.68f, 0.95f);
			const float rz = std::sin(ang) * hz * range(h >> 16, 0.68f, 0.95f);
			const float ry = range(h >> 4, 0.4f, plaza_y + 0.8f);
			emit_cluster(cid++, rx, ry, rz, 4, 2.0f, 1.3f, 1.1f, 2.3f, CityProp::ROCK_BLOB,
					CITY_CLIFF_ROCK, (i & 1) ? CITY_MOSS_STONE : CITY_ROCK, 0.45f);
		}
		// 2. Building-base rubble skirts & tilted concrete slabs/girders (~20 pieces).
		for (int i = 0; i < 6; i++) {
			const uint32_t h = hash3(i, 21, 1, base_s);
			const float lx = range(h, -hx * 0.65f, hx * 0.65f);
			const float lz = range(h >> 16, -hz * 0.65f, hz * 0.65f);
			emit_cluster(cid++, lx, plaza_y + 1.0f, lz, 3, 1.8f, 1.2f, 1.0f, 2.2f, CityProp::OBB,
					CITY_BROKEN_CONCRETE, (i & 1) ? CITY_RUSTED_STEEL : CITY_RUBBLE, 0.2f, 0.7f);
		}
		// 3. Rooftop & plaza voxel trees/foliage canopies (~3 trees x 5 = 15 pieces).
		for (int i = 0; i < 3; i++) {
			const uint32_t h = hash3(i, 31, 1, base_s);
			const float lx = range(h, -hx * 0.5f, hx * 0.5f);
			const float lz = range(h >> 16, -hz * 0.5f, hz * 0.5f);
			const float ly = (i == 0) ? (poi.roof_y - 1.0f) : (plaza_y + 0.5f);
			emit_tree(cid++, lx, ly, lz);
		}
		// 4. Corner crater carves (4 carves).
		for (int i = 0; i < 4; i++) {
			const uint32_t h = hash3(i, 41, 1, base_s);
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world((i & 1 ? 1.0f : -1.0f) * hx * 0.7f, range(h, 4.0f, poi.roof_y - 3.0f),
					(i & 2 ? 1.0f : -1.0f) * hz * 0.7f);
			pr.half_extents = Vec3(2.2f, 2.0f, 2.2f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::RUIN_CLUSTER) {
		// 1. Dense waterline shattered-concrete rubble skirt around cluster base (~12 clusters x 4 = 48 blobs).
		for (int i = 0; i < 12; i++) {
			const uint32_t h = hash3(i, 12, 2, base_s);
			const float ang = (i + unit(h) * 0.5f) * (2.0f * PI_F / 12.0f);
			const float rx = std::cos(ang) * hx * range(h >> 8, 0.55f, 0.92f);
			const float rz = std::sin(ang) * hz * range(h >> 16, 0.55f, 0.92f);
			const float ry = range(h >> 4, 0.2f, 6.5f);
			emit_cluster(cid++, rx, ry, rz, 4, 1.8f, 1.5f, 1.0f, 2.2f,
					(i % 3 == 0) ? CityProp::OBB : CityProp::ROCK_BLOB,
					CITY_BROKEN_CONCRETE, (i & 1) ? CITY_MOSS_STONE : CITY_RUBBLE, 0.4f);
		}
		// 2. Protruding steel girders & leaning concrete slabs on lower/mid flanks (~12 pieces).
		for (int i = 0; i < 12; i++) {
			const uint32_t h1 = hash3(i, 22, 2, base_s);
			const uint32_t h2 = hash3(i, 23, 2, base_s);
			CityProp pr;
			pr.shape = CityProp::OBB;
			pr.pos = to_world(range(h1, -hx * 0.72f, hx * 0.72f), range(h2, 4.0f, poi.roof_y - 5.0f),
					range(h1 >> 16, -hz * 0.72f, hz * 0.72f));
			pr.half_extents = (i & 1)
					? Vec3(range(h2 >> 4, 2.0f, 3.4f), 0.7f, 0.7f)
					: Vec3(range(h2 >> 4, 1.4f, 2.6f), 0.75f, range(h2 >> 10, 1.2f, 2.0f));
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.75f;
			pr.material = (i & 1) ? CITY_RUSTED_STEEL : CITY_BROKEN_CONCRETE;
			try_add(pr);
		}
		// 3. Rooftop foliage canopies (~3 clusters x 4 = 12 blobs).
		for (int i = 0; i < 3; i++) {
			const uint32_t h = hash3(i, 32, 2, base_s);
			emit_cluster(cid++, range(h, -hx * 0.35f, hx * 0.35f), poi.roof_y - 1.5f,
					range(h >> 16, -hz * 0.35f, hz * 0.35f), 4, 1.6f, 1.2f, 1.2f, 2.3f,
					CityProp::ROCK_BLOB, CITY_FOLIAGE, CITY_OVERGROWTH, 0.35f);
		}
		// 4. Jagged corner/facade crater carves (5 carves).
		for (int i = 0; i < 5; i++) {
			const uint32_t h = hash3(i, 42, 2, base_s);
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world((i & 1 ? 1.0f : -1.0f) * hx * 0.72f, range(h, 8.0f, poi.roof_y - 4.0f),
					(i & 2 ? 1.0f : -1.0f) * hz * 0.72f);
			pr.half_extents = Vec3(2.4f, 2.2f, 2.4f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::RUIN_MASSIF) {
		const MassifLayout ml = massif_towers(poi);
		// 1. Dense waterline rubble-cliff clusters along both broadside faces & flanks (~14 clusters x 4 = 56 blobs).
		for (int i = 0; i < 14; i++) {
			const uint32_t h = hash3(i, 17, 7, base_s);
			const float lx = range(h, -hx * 0.92f, hx * 0.92f);
			const float side = (i & 1) ? 1.0f : -1.0f;
			const float lz = side * hz * range(h >> 8, 0.62f, 0.94f);
			const float ly = range(h >> 16, 0.4f, 8.0f);
			emit_cluster(cid++, lx, ly, lz, 4, 2.2f, 1.6f, 1.1f, 2.5f, CityProp::ROCK_BLOB,
					CITY_CLIFF_ROCK, (i % 3 == 0) ? CITY_MOSS_STONE : CITY_BROKEN_CONCRETE, 0.45f);
		}
		// 2. Rooftop foliage canopies perched on each stepped massif tower's actual tilted roof (~6 towers x 4 = 24 blobs).
		for (int i = 0; i < ml.count; i++) {
			const MassifTower &t = ml.towers[i];
			const float tcx = (t.x0 + t.x1) * 0.5f, tcz = (t.z0 + t.z1) * 0.5f;
			Vec3 roof_pt(tcx, t.roof - 2.2f, tcz);
			Vec3 axis;
			float tilt = 0.0f;
			if (building_tilt(tcx, tcz, t.id, t.max_tilt, t.lean_inward, axis, tilt)) {
				const Vec3 rot = rotate_axis(Vec3(0.0f, t.roof - 2.2f, 0.0f), axis, -tilt);
				roof_pt = Vec3(tcx + rot.x, rot.y, tcz + rot.z);
			}
			emit_cluster(cid++, roof_pt.x, roof_pt.y, roof_pt.z, 4, 1.4f, 1.0f, 1.3f, 2.3f, CityProp::ROCK_BLOB,
					CITY_FOLIAGE, CITY_OVERGROWTH, 0.35f, 0.65f);
		}
		// 3. Leaning concrete slabs & rusted steel girders wedged in valleys between towers (~18 pieces).
		for (int i = 0; i < 18; i++) {
			const uint32_t h1 = hash3(i, 27, 7, base_s);
			const uint32_t h2 = hash3(i, 28, 7, base_s);
			CityProp pr;
			pr.shape = (i % 4 == 0) ? CityProp::CYLINDER : CityProp::OBB;
			pr.pos = to_world(range(h1, -hx * 0.78f, hx * 0.78f), range(h2, 5.0f, poi.roof_y * 0.62f),
					range(h1 >> 16, -hz * 0.72f, hz * 0.72f));
			pr.half_extents = (i % 4 == 0)
					? Vec3(0.95f, range(h2 >> 4, 1.8f, 3.0f), 0.95f)
					: ((i & 1) ? Vec3(range(h2 >> 4, 2.2f, 3.6f), 0.75f, 0.8f)
							   : Vec3(range(h2 >> 4, 1.6f, 2.8f), 0.8f, range(h2 >> 10, 1.2f, 2.2f)));
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.78f;
			pr.material = (i % 3 == 0) ? CITY_RUSTED_STEEL : ((i & 1) ? CITY_BROKEN_CONCRETE : CITY_STEEL);
			try_add(pr);
		}
		// 4. Outer-flank corner carves (5 carves, kept away from central peak).
		for (int i = 0; i < 5; i++) {
			const uint32_t h = hash3(i, 47, 7, base_s);
			const float sign = (i & 1) ? 1.0f : -1.0f;
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world(sign * range(h, hx * 0.35f, hx * 0.82f), range(h >> 8, 8.0f, poi.roof_y * 0.55f),
					(i & 2 ? 1.0f : -1.0f) * hz * 0.65f);
			pr.half_extents = Vec3(2.4f, 2.2f, 2.4f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::SHIP) {
		const float deck_y = 9.5f + (float)(poi.id % 3);
		// 1. Stacked & askew shipping container clusters on deck (~8 clusters x 3 = 24 containers).
		const uint8_t cont_mats[4] = {CITY_RUSTED_STEEL, CITY_FOAM, CITY_RUBBER, CITY_STEEL};
		for (int i = 0; i < 8; i++) {
			const uint32_t h = hash3(i, 13, 3, base_s);
			const float lx = range(h, -hx * 0.35f, hx * 0.55f);
			const float lz = range(h >> 16, -hz * 0.42f, hz * 0.42f);
			for (int stack = 0; stack < 3; stack++) {
				const uint32_t hs = hash3(i, stack + 40, 3, base_s);
				CityProp pr;
				pr.shape = CityProp::OBB;
				pr.pos = to_world(lx + (unit(hs) - 0.5f) * 1.4f, deck_y + 1.2f + stack * 2.1f,
						lz + (unit(hs >> 8) - 0.5f) * 1.2f);
				pr.half_extents = Vec3(2.4f, 1.05f, 1.15f);
				pr.rot_axis = Vec3(0, 1, 0);
				pr.rot_angle = (unit(hs >> 16) * 2.0f - 1.0f) * 0.42f;
				pr.material = cont_mats[(hs >> 4) % 4u];
				try_add(pr);
			}
		}
		// 2. Waterline rock/sludge barnacle crust clusters along both hull flanks (~10 clusters x 4 = 40 blobs).
		for (int i = 0; i < 10; i++) {
			const uint32_t h = hash3(i, 23, 3, base_s);
			const float lx = range(h, -hx * 0.85f, hx * 0.65f);
			const float side = (i & 1) ? 1.0f : -1.0f;
			emit_cluster(cid++, lx, range(h >> 8, 0.2f, 5.5f), side * hz * 0.85f, 4, 1.8f, 1.4f,
					0.9f, 2.0f, CityProp::ROCK_BLOB, CITY_SLUDGE, CITY_MOSS_STONE, 0.4f);
		}
		// 3. Leaning crane booms, steel beams & timber debris on deck (~10 pieces).
		for (int i = 0; i < 10; i++) {
			const uint32_t h1 = hash3(i, 33, 3, base_s);
			const uint32_t h2 = hash3(i, 34, 3, base_s);
			CityProp pr;
			pr.shape = CityProp::OBB;
			pr.pos = to_world(range(h1, -hx * 0.6f, hx * 0.6f), deck_y + range(h2, 1.0f, 3.8f),
					range(h1 >> 16, -hz * 0.5f, hz * 0.5f));
			pr.half_extents = Vec3(range(h2 >> 4, 1.8f, 3.2f), 0.65f, 0.8f);
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.6f;
			pr.material = (i & 1) ? CITY_TIMBER : CITY_STEEL;
			try_add(pr);
		}
		// 4. Hull breach carves (4 carves).
		for (int i = 0; i < 4; i++) {
			const uint32_t h = hash3(i, 43, 3, base_s);
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world(range(h, -hx * 0.6f, hx * 0.5f), 5.0f, (i & 1 ? 1.0f : -1.0f) * hz * 0.85f);
			pr.half_extents = Vec3(2.2f, 1.8f, 1.8f);
			pr.carve = true;
			pr.noise_amp = 0.35f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::WALL) {
		// 1. Dense waterline rubble-cliff clusters along both wall feet (~16 clusters x 4 = 64 blobs).
		for (int i = 0; i < 16; i++) {
			const uint32_t h = hash3(i, 14, 4, base_s);
			const float lx = range(h, -hx * 0.88f, hx * 0.88f);
			const float side = (i & 1) ? 1.0f : -1.0f;
			emit_cluster(cid++, lx, range(h >> 8, 0.5f, 8.0f), side * (hz + 0.5f), 4, 2.4f, 2.0f,
					1.2f, 2.6f, CityProp::ROCK_BLOB, CITY_CLIFF_ROCK,
					(i % 3 == 0) ? CITY_MOSS_STONE : CITY_BROKEN_CONCRETE, 0.45f);
		}
		// 2. Localized vertical climb-crust chains hugging buttresses (~10 clusters x 4 = 40 blobs).
		for (int i = 0; i < 10; i++) {
			const uint32_t h = hash3(i, 24, 4, base_s);
			const float rib = std::round(range(h, -hx * 0.8f, hx * 0.8f) / 15.0f) * 15.0f;
			const float side = (i & 1) ? 1.0f : -1.0f;
			const float ly = range(h >> 8, 12.0f, poi.roof_y - 6.0f);
			emit_cluster(cid++, rib, ly, side * (hz + 0.8f), 4, 1.8f, 2.4f, 1.0f, 2.1f,
					(i & 2) ? CityProp::OBB : CityProp::ROCK_BLOB,
					CITY_BROKEN_CONCRETE, (ly > poi.roof_y * 0.6f) ? CITY_OVERGROWTH : CITY_WEATHERED_STONE, 0.35f);
		}
		// 3. Protruding steel catwalk/pipe stubs & upper slick ice/sludge patches (~16 pieces).
		for (int i = 0; i < 16; i++) {
			const uint32_t h1 = hash3(i, 34, 4, base_s);
			const uint32_t h2 = hash3(i, 35, 4, base_s);
			const float side = (i & 1) ? 1.0f : -1.0f;
			CityProp pr;
			pr.shape = (i % 3 == 0) ? CityProp::CYLINDER : CityProp::OBB;
			pr.pos = to_world(range(h1, -hx * 0.84f, hx * 0.84f), range(h2, 10.0f, poi.roof_y - 4.0f),
					side * (hz + 0.6f));
			pr.half_extents = (i % 3 == 0) ? Vec3(1.1f, 2.0f, 1.1f) : Vec3(2.2f, 0.75f, 1.4f);
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 12) * 2.0f - 1.0f) * 0.45f;
			pr.material = (i % 4 == 1) ? ((i & 8) ? CITY_ICE : CITY_SLUDGE) : CITY_STEEL;
			try_add(pr);
		}
		// 4. Wall face scar carves (6 carves, kept away from center).
		for (int i = 0; i < 6; i++) {
			const uint32_t h = hash3(i, 44, 4, base_s);
			const float lx = range(h, -hx * 0.82f, hx * 0.82f);
			const float clx = (lx >= 0.0f ? 1.0f : -1.0f) * std::max(10.0f, std::fabs(lx));
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world(clx, range(h >> 8, 12.0f, poi.roof_y - 5.0f), (i & 1 ? 1.0f : -1.0f) * hz);
			pr.half_extents = Vec3(2.5f, 2.2f, 1.8f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::FLOATING_ISLAND) {
		const float top_y = poi.base_y + poi.size.y * 0.68f;
		// 1. Dense overlapping rock/rubble blobs packing the tapered underside (~12 clusters x 4 = 48 blobs).
		for (int i = 0; i < 12; i++) {
			const uint32_t h = hash3(i, 15, 5, base_s);
			const float t = range(h, 0.22f, 0.88f);
			const float ang = (i + unit(h >> 8) * 0.5f) * (2.0f * PI_F / 12.0f);
			const float rad_f = 0.20f + 0.52f * std::sqrt(t);
			const float ax = std::cos(ang) * hx * rad_f;
			const float az = std::sin(ang) * hz * rad_f;
			const float ay = poi.base_y + t * (top_y - poi.base_y);
			emit_cluster(cid++, ax, ay, az, 4, 1.6f, 1.3f, 0.9f, 2.0f, CityProp::ROCK_BLOB,
					CITY_CLIFF_ROCK, (t < 0.45f) ? CITY_RUBBLE : CITY_ROCK, 0.4f);
		}
		// 2. Dangling steel girders/pipes underneath + tilted top rim slabs (~14 pieces).
		for (int i = 0; i < 14; i++) {
			const uint32_t h1 = hash3(i, 25, 5, base_s);
			const uint32_t h2 = hash3(i, 26, 5, base_s);
			CityProp pr;
			pr.shape = CityProp::OBB;
			if (i & 1) {
				pr.pos = to_world(range(h1, -hx * 0.45f, hx * 0.45f), poi.base_y + range(h2, 2.5f, 5.0f),
						range(h1 >> 16, -hz * 0.45f, hz * 0.45f));
				pr.half_extents = Vec3(0.65f, range(h2 >> 8, 1.6f, 2.8f), 0.65f);
				pr.material = CITY_RUSTED_STEEL;
			} else {
				pr.pos = to_world(range(h1, -hx * 0.55f, hx * 0.55f), top_y + 0.8f,
						range(h1 >> 16, -hz * 0.55f, hz * 0.55f));
				pr.half_extents = Vec3(2.0f, 0.65f, 1.4f);
				pr.material = CITY_BROKEN_CONCRETE;
			}
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.5f;
			try_add(pr);
		}
		// 3. Rooftop foliage blobs + 4 small orbiting satellite floating rock chunks (~16 pieces).
		for (int i = 0; i < 2; i++) {
			const uint32_t h = hash3(i, 35, 5, base_s);
			emit_cluster(cid++, range(h, -hx * 0.4f, hx * 0.4f), top_y + 2.0f,
					range(h >> 16, -hz * 0.4f, hz * 0.4f), 4, 1.4f, 1.0f, 1.0f, 1.9f,
					CityProp::ROCK_BLOB, CITY_FOLIAGE, CITY_OVERGROWTH, 0.35f);
		}
		for (int i = 0; i < 4; i++) {
			const uint32_t h = hash3(i, 45, 5, base_s);
			const float ang = i * (PI_F * 0.5f) + unit(h) * 0.5f;
			emit_cluster(cid++, std::cos(ang) * hx * 0.78f, top_y - range(h >> 8, 2.0f, 5.5f),
					std::sin(ang) * hz * 0.78f, 2, 0.9f, 0.8f, 0.9f, 1.5f,
					CityProp::ROCK_BLOB, CITY_CLIFF_ROCK, CITY_ROCK, 0.35f);
		}
	} else if (poi.kind == CityPOI::SPIRE) {
		const float crown_y = poi.roof_y - 18.0f;
		// 1. Dense base rubble-cliff skirt ringing the spire waterline (~8 clusters x 4 = 32 blobs).
		for (int i = 0; i < 8; i++) {
			const uint32_t h = hash3(i, 16, 6, base_s);
			const float ang = (i + unit(h) * 0.5f) * (2.0f * PI_F / 8.0f);
			emit_cluster(cid++, std::cos(ang) * 7.2f, range(h >> 8, 0.5f, 8.0f), std::sin(ang) * 7.2f,
					4, 1.8f, 1.6f, 1.1f, 2.3f, CityProp::ROCK_BLOB,
					CITY_CLIFF_ROCK, (i & 1) ? CITY_MOSS_STONE : CITY_BROKEN_CONCRETE, 0.45f);
		}
		// 2. Clustered mechanical pods, steel struts & concrete climb-blobs up the lower/mid shaft (~10 clusters x 4 = 40 pieces).
		for (int i = 0; i < 10; i++) {
			const uint32_t h = hash3(i, 26, 6, base_s);
			const float ly = range(h, 12.0f, 58.0f);
			const float ang = unit(h >> 8) * 2.0f * PI_F;
			const float rad = range(h >> 16, 5.2f, 7.6f);
			const CityProp::Shape sh = (i % 3 == 0) ? CityProp::CYLINDER
					: ((i % 3 == 1) ? CityProp::OBB : CityProp::ROCK_BLOB);
			emit_cluster(cid++, std::cos(ang) * rad, ly, std::sin(ang) * rad, 4, 1.6f, 1.8f,
					0.9f, 2.0f, sh, (i & 1) ? CITY_STEEL : CITY_RUSTED_STEEL, CITY_CONCRETE, 0.25f);
		}
		// 3. Dense upper-altitude ice & snow climb-crust clusters above y=55 (~7 clusters x 4 = 28 blobs).
		for (int i = 0; i < 7; i++) {
			const uint32_t h = hash3(i, 36, 6, base_s);
			const float ly = range(h, 56.0f, crown_y - 3.0f);
			const float ang = unit(h >> 8) * 2.0f * PI_F;
			const float rad = range(h >> 16, 4.4f, 6.6f);
			emit_cluster(cid++, std::cos(ang) * rad, ly, std::sin(ang) * rad, 4, 1.5f, 1.8f,
					1.0f, 2.1f, CityProp::ROCK_BLOB, CITY_ICE, CITY_SNOW, 0.4f);
		}
	}
}

struct ActivePOI {
	const CityPOI *poi = nullptr;
	std::vector<const CityProp *> carves;
	std::vector<const CityProp *> adds;
};

void eval_poi_macro(Nearest &local, const CityPOI &poi, const Vec3 &p, float cell) {
	const float dx = p.x - poi.center.x, dz = p.z - poi.center.z;
	const float c = std::cos(-poi.yaw), s = std::sin(-poi.yaw);
	const Vec3 lp(c * dx - s * dz, p.y, s * dx + c * dz);

	switch (poi.kind) {
		case CityPOI::ISLAND: add_island(local, poi, lp, cell); break;
		case CityPOI::SHIP: add_ship(local, poi, lp, cell); break;
		case CityPOI::WALL: add_wall(local, poi, lp, cell); break;
		case CityPOI::FLOATING_ISLAND: add_floating_island(local, poi, lp, cell); break;
		case CityPOI::SPIRE: add_spire(local, poi, lp, cell); break;
		case CityPOI::RUIN_CLUSTER: add_ruin_cluster(local, poi, lp, cell); break;
		case CityPOI::RUIN_MASSIF: add_ruin_massif(local, poi, lp, cell); break;
		case CityPOI::SKYLINE: {
			const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
			add_solid_building(local, lp, -hx, -hz, hx, hz, poi.base_y, poi.roof_y, poi.id, cell, 0.14f, false);
			break;
		}
	}
}

void add_poi(Nearest &n, const CityPOI &poi, const Vec3 &p, float cell) {
	if (p.x < poi.bmin.x - cell || p.x > poi.bmax.x + cell ||
			p.y < poi.bmin.y - cell || p.y > poi.bmax.y + cell ||
			p.z < poi.bmin.z - cell || p.z > poi.bmax.z + cell)
		return;

	Nearest local;
	eval_poi_macro(local, poi, p, cell);

	// Apply subtractive PEAK carve props to the POI's macro monolith, then merge.
	for (const CityProp &pr : poi.props) {
		if (!pr.carve) continue;
		if (cell > 1.5f && !pr.far_visible) continue;
		const float cd = eval_prop(pr, p, cell);
		if (cd < cell * 2.0f) local.sd = std::max(local.sd, -cd);
	}
	n.add(local.sd, local.m);

	// Apply additive PEAK scattered props.
	for (const CityProp &pr : poi.props) {
		if (pr.carve) continue;
		if (cell > 1.5f && !pr.far_visible) continue;
		const float pd = eval_prop(pr, p, cell);
		if (pd < cell * 1.5f) n.add(pd, pr.material);
	}
}

void add_poi_active(Nearest &n, const ActivePOI &ap, const Vec3 &p, float cell) {
	const CityPOI &poi = *ap.poi;
	if (p.x < poi.bmin.x - cell || p.x > poi.bmax.x + cell ||
			p.y < poi.bmin.y - cell || p.y > poi.bmax.y + cell ||
			p.z < poi.bmin.z - cell || p.z > poi.bmax.z + cell)
		return;

	Nearest local;
	eval_poi_macro(local, poi, p, cell);

	for (const CityProp *pr : ap.carves) {
		const float cd = eval_prop(*pr, p, cell);
		if (cd < cell * 2.0f) local.sd = std::max(local.sd, -cd);
	}
	n.add(local.sd, local.m);

	for (const CityProp *pr : ap.adds) {
		const float pd = eval_prop(*pr, p, cell);
		if (pd < cell * 1.5f) n.add(pd, pr->material);
	}
}

} // namespace

CityTerrain::CityTerrain(uint32_t p_seed) : seed(p_seed) {
	static std::atomic<uint64_t> next_id{1};
	instance_id = next_id.fetch_add(1, std::memory_order_relaxed);
	for (uint32_t a = 0; a < ATTEMPTS && !fair; a++) fair = lay_out(a);
	for (CityPOI &poi : pois) scatter_poi_props(poi, seed);
}

bool CityTerrain::lay_out(uint32_t attempt) {
	pois.clear();
	const uint32_t s = seed * 2654435761u + attempt * 40503u + SEED_LAYOUT;
	const float turn = unit(hash3(0, 0, 0, s)) * 2.0f * PI_F;

	auto fits = [&](const CityPOI &cand) -> bool {
		// Never invade the starter foundation clear zone.
		const Vec3 cmin(-19.0f, -20.0f, -19.0f), cmax(19.0f, 200.0f, 19.0f);
		if (cand.bmin.x < cmax.x && cand.bmax.x > cmin.x &&
				cand.bmin.z < cmax.z && cand.bmax.z > cmin.z)
			return false;
		if (cand.kind != CityPOI::FLOATING_ISLAND) {
			const float dist = std::sqrt(cand.center.x * cand.center.x + cand.center.z * cand.center.z);
			if (dist < FOUNDATION_CLEAR) return false;
		}
		for (const CityPOI &other : pois) {
			if (cand.kind == CityPOI::FLOATING_ISLAND || other.kind == CityPOI::FLOATING_ISLAND) {
				if (box_gap_3d(cand.bmin, cand.bmax, other.bmin, other.bmax) < FLOAT_GAP) return false;
			} else {
				if (box_gap_2d(cand.bmin, cand.bmax, other.bmin, other.bmax) < SEA_GAP) return false;
			}
		}
		return true;
	};

	const Vec3 start_eye(0.0f, FOUNDATION_TOP + 1.7f, 0.0f);
	auto is_occluded_from_start = [&](const CityPOI &cand) -> bool {
		const float y = cand.bmax.y + 1.0f;
		const Vec3 pts[5] = {
			Vec3(cand.center.x, y, cand.center.z),
			Vec3(cand.bmin.x, y, cand.bmin.z),
			Vec3(cand.bmax.x, y, cand.bmin.z),
			Vec3(cand.bmin.x, y, cand.bmax.z),
			Vec3(cand.bmax.x, y, cand.bmax.z),
		};
		for (const Vec3 &pt : pts) {
			bool blocked = false;
			for (const CityPOI &other : pois) {
				if (crosses_poi(start_eye, pt, other)) {
					blocked = true;
					break;
				}
			}
			if (!blocked) return false;
		}
		return true;
	};

	float massif_angles[4] = {};
	int massif_count = 0;

	auto try_place = [&](CityPOI::Kind kind, int tier, int slot, float base_angle, float jitter_rad,
							 float r_lo, float r_hi, float sx_lo, float sx_hi, float sz_lo, float sz_hi,
							 float by_lo, float by_hi, float h_lo, float h_hi, bool tangent_yaw,
							 bool prefer_occluded = false) -> bool {
		const int total_tries = prefer_occluded ? 128 : 64;
		for (int t = 0; t < total_tries; t++) {
			const uint32_t h1 = hash3(slot, t * 3 + 1, (int)kind, s);
			const uint32_t h2 = hash3(slot, t * 3 + 2, (int)kind, s);
			const uint32_t h3 = hash3(slot, t * 3 + 3, (int)kind, s);
			const float jit = (t < 96) ? jitter_rad : std::min(PI_F, jitter_rad * 2.2f);
			const float center_ang = (prefer_occluded && t < 96 && massif_count > 0)
					? massif_angles[(slot + t) % massif_count]
					: base_angle;
			const float ang = center_ang + (unit(h1) * 2.0f - 1.0f) * jit;
			const float rad = range(h1 >> 16, r_lo, r_hi);
			CityPOI p;
			p.kind = kind;
			p.tier = tier;
			p.id = h3;
			p.center = Vec3(snap(std::cos(ang) * rad), 0.0f, snap(std::sin(ang) * rad));
			p.size.x = snap(range(h2, sx_lo, sx_hi));
			p.size.z = snap(range(h2 >> 16, sz_lo, sz_hi));
			p.base_y = snap(range(h3, by_lo, by_hi));
			const float height = snap(range(h3 >> 16, h_lo, h_hi));
			p.roof_y = p.base_y + height;
			p.size.y = height;
			p.center.y = (p.base_y + p.roof_y) * 0.5f;
			p.yaw = tangent_yaw ? (ang + PI_F * 0.5f + (unit(h1 >> 8) * 2.0f - 1.0f) * 0.25f)
								: (unit(h1 >> 8) * 2.0f * PI_F);
			compute_poi_bounds(p);
			if (!fits(p)) continue;
			if (prefer_occluded && t < 96 && !is_occluded_from_start(p)) continue;
			pois.push_back(p);
			return true;
		}
		return false;
	};

	// 1. Beacon Spire (1): towering macro landmark in the outer ring, framed by the open foreground corridor.
	if (!try_place(CityPOI::SPIRE, 5, 0, turn, 0.20f, 250.0f, 290.0f, 16.0f, 18.0f, 16.0f, 18.0f,
				BED, BED, 140.0f, 160.0f, false))
		return false;

	// 2. Foreground early Island (1): placed centered in the open corridor so massifs never collide with it.
	const float corridor_ang = turn;
	if (!try_place(CityPOI::ISLAND, 1, 20, corridor_ang, 0.16f, 56.0f, 82.0f, 24.0f, 34.0f, 24.0f, 34.0f,
				BED, BED, 28.0f, 36.0f, false))
		return false;

	// 3. Building-Triangle Massifs (3-4): wide stepped leaning-tower ridges in the inner-mid ring,
	// framing the open foreground corridor (~94 deg around `turn`) without colliding with Island 0 or Spire.
	const int want_massifs = 3 + (int)(hash3(5, 2, 0, s) % 2);
	const float m_r_lo = (want_massifs == 3) ? 82.0f : 96.0f;
	const float m_r_hi = (want_massifs == 3) ? 106.0f : 120.0f;
	for (int i = 0; i < want_massifs; i++) {
		const float frac = (i + 0.5f) / (float)want_massifs;
		const float ang = corridor_ang + 0.82f + frac * (2.0f * PI_F - 1.64f);
		if (!try_place(CityPOI::RUIN_MASSIF, 1, 60 + i, ang, 0.15f, m_r_lo, m_r_hi, 70.0f, 86.0f, 22.0f, 28.0f,
					BED, BED, 70.0f, 86.0f, true))
			return false;
		const CityPOI &m = pois.back();
		massif_angles[massif_count++] = std::atan2(m.center.z, m.center.x);
	}

	// 4. Huge Walls (2): Pocket Ring 2 behind two distinct massifs so they never crowd out inner pockets.
	for (int i = 0; i < 2; i++) {
		const float ang = massif_angles[i == 0 ? 0 : (massif_count - 1)];
		if (!try_place(CityPOI::WALL, 3, 10 + i, ang, 0.12f, 252.0f, 298.0f, 64.0f, 80.0f, 10.0f, 14.0f,
					BED, BED, 62.0f, 78.0f, true, true))
			return false;
	}

	// 5. Outer Islands (2-3): tucked into occluded pockets behind the building-triangle massifs.
	const int island_count = 3 + (int)(hash3(1, 2, 0, s) % 2);
	for (int i = 1; i < island_count; i++) {
		const float ang = massif_angles[(i - 1) % massif_count];
		if (!try_place(CityPOI::ISLAND, 1, 20 + i, ang, 0.22f, 175.0f, 275.0f, 24.0f, 34.0f, 24.0f, 34.0f,
					BED, BED, 28.0f, 36.0f, false, true))
			return false;
	}

	// 6. Huge Static Voxel Ships (2-3): tucked into occluded pockets behind the massifs.
	const int ship_count = 2 + (int)(hash3(2, 2, 0, s) % 2);
	for (int i = 0; i < ship_count; i++) {
		const float ang = massif_angles[(i + 1) % massif_count];
		if (!try_place(CityPOI::SHIP, 2, 30 + i, ang, 0.24f, 180.0f, 295.0f, 38.0f, 50.0f, 12.0f, 16.0f,
					-4.0f, -4.0f, 22.0f, 28.0f, false, true))
			return false;
	}

	// 7. Standalone Ruined Building Clusters (2-3): medium-scale building triangles in channels & outer pockets.
	const int ruin_count = 2 + (int)(hash3(3, 2, 0, s) % 2);
	for (int i = 0; i < ruin_count; i++) {
		const float ang = massif_angles[(i + 2) % massif_count];
		if (!try_place(CityPOI::RUIN_CLUSTER, 1, 40 + i, ang, 0.28f, 175.0f, 295.0f, 20.0f, 28.0f, 20.0f, 28.0f,
					BED, BED, 38.0f, 56.0f, false, true))
			return false;
	}

	// 8. Floating Islands (3-4): sky layer biased into occluded pockets behind massif ridges.
	const int float_count = 3 + (int)(hash3(4, 2, 0, s) % 2);
	for (int i = 0; i < float_count; i++) {
		const float ang = massif_angles[i % massif_count];
		if (!try_place(CityPOI::FLOATING_ISLAND, 4, 50 + i, ang, 0.16f, 195.0f, 292.0f, 20.0f, 28.0f, 20.0f, 28.0f,
					38.0f, 52.0f, 14.0f, 18.0f, false, true))
			return false;
	}

	return sightlines();
}

bool CityTerrain::sightlines() const {
	auto clear = [&](const Vec3 &a, const Vec3 &b, const CityPOI *ignore_a = nullptr,
						 const CityPOI *ignore_b = nullptr) {
		for (const CityPOI &p : pois) {
			if (&p == ignore_a || &p == ignore_b) continue;
			if (crosses_poi(a, b, p)) return false;
		}
		return true;
	};
	auto shows = [&](const Vec3 &eye, const CityPOI &target, const CityPOI *ignore_from = nullptr) {
		const float y = target.bmax.y + 1.0f;
		const Vec3 pts[5] = {
			Vec3(target.center.x, y, target.center.z),
			Vec3(target.bmin.x, y, target.bmin.z),
			Vec3(target.bmax.x, y, target.bmin.z),
			Vec3(target.bmin.x, y, target.bmax.z),
			Vec3(target.bmax.x, y, target.bmax.z),
		};
		for (const Vec3 &pt : pts)
			if (clear(eye, pt, ignore_from, &target)) return true;
		return false;
	};

	const Vec3 eye(0.0f, FOUNDATION_TOP + 1.7f, 0.0f);
	const CityPOI *spire = nullptr;
	int seen_islands = 0, occluded_islands = 0, occluded_ships = 0;
	int seen_non_massif = 0, total_non_massif = 0;
	std::vector<const CityPOI *> occluded_list;
	std::vector<const CityPOI *> visible_islands;

	for (const CityPOI &p : pois) {
		if (p.kind == CityPOI::RUIN_MASSIF) continue;
		total_non_massif++;
		if (p.kind == CityPOI::SPIRE) spire = &p;
		const bool vis = shows(eye, p);
		if (vis) {
			seen_non_massif++;
			if (p.kind == CityPOI::ISLAND) {
				seen_islands++;
				visible_islands.push_back(&p);
			}
		} else {
			occluded_list.push_back(&p);
			if (p.kind == CityPOI::ISLAND) occluded_islands++;
			if (p.kind == CityPOI::SHIP) occluded_ships++;
		}
	}

	if (!spire || !shows(eye, *spire)) return false;
	if (seen_islands < 1) return false;
	if (seen_non_massif > 5) return false;
	const int occluded_count = total_non_massif - seen_non_massif;
	if (occluded_count * 2 < total_non_massif) return false;
	if (occluded_islands < 1 || occluded_ships < 1) return false;

	// Macro navigation: every Island and Ship can see the Beacon Spire from its top.
	for (const CityPOI &p : pois) {
		if (p.kind != CityPOI::ISLAND && p.kind != CityPOI::SHIP) continue;
		const float y = p.bmax.y + 1.7f;
		const Vec3 froms[5] = {
			Vec3(p.center.x, y, p.center.z),
			Vec3(p.bmin.x, y, p.bmin.z),
			Vec3(p.bmax.x, y, p.bmin.z),
			Vec3(p.bmin.x, y, p.bmax.z),
			Vec3(p.bmax.x, y, p.bmax.z),
		};
		bool sees_spire = false;
		for (const Vec3 &f : froms) sees_spire = sees_spire || shows(f, *spire, &p);
		if (!sees_spire) return false;
	}

	// Reveal rule: each RUIN_MASSIF peak reveals >= 1 previously occluded POI, and >= 2 distinct
	// previously occluded POIs are revealed in aggregate across massif peaks + visible foreground islands.
	std::vector<const CityPOI *> revealed;
	auto mark_revealed = [&](const CityPOI *t) {
		if (std::find(revealed.begin(), revealed.end(), t) == revealed.end()) revealed.push_back(t);
	};
	for (const CityPOI &m : pois) {
		if (m.kind != CityPOI::RUIN_MASSIF) continue;
		const Vec3 peak(m.center.x, m.bmax.y + 1.7f, m.center.z);
		int m_rev = 0;
		for (const CityPOI *occ : occluded_list) {
			if (shows(peak, *occ, &m)) {
				m_rev++;
				mark_revealed(occ);
			}
		}
		if (m_rev < 1) return false;
	}
	for (const CityPOI *isl : visible_islands) {
		const Vec3 top(isl->center.x, isl->bmax.y + 1.7f, isl->center.z);
		for (const CityPOI *occ : occluded_list) {
			if (shows(top, *occ, isl)) mark_revealed(occ);
		}
	}
	if (revealed.size() < 2) return false;
	return true;
}

void CityTerrain::skyline(float x0, float z0, float x1, float z1, std::vector<CityPOI> &out) const {
	const int gx0 = (int)std::floor(x0 / SKY_PITCH) - 1, gx1 = (int)std::floor(x1 / SKY_PITCH) + 1;
	const int gz0 = (int)std::floor(z0 / SKY_PITCH) - 1, gz1 = (int)std::floor(z1 / SKY_PITCH) + 1;
	for (int gz = gz0; gz <= gz1; gz++) {
		for (int gx = gx0; gx <= gx1; gx++) {
			const float cx = (gx + 0.5f) * SKY_PITCH, cz = (gz + 0.5f) * SKY_PITCH;
			if (cx * cx + cz * cz < SKY_FROM * SKY_FROM) continue;
			const uint32_t h = hash3(gx, 0, gz, seed + SEED_SKY);
			if (h % 100 >= (uint32_t)SKY_PERCENT) continue;
			CityPOI t;
			t.kind = CityPOI::SKYLINE;
			t.center = Vec3(cx, 0.0f, cz);
			t.size = Vec3(14.0f + 2.0f * ((h >> 8) % 6), 0.0f, 14.0f + 2.0f * ((h >> 12) % 6));
			t.base_y = BED - 4.0f;
			t.roof_y = 24.0f + 4.0f * ((h >> 16) % 16);
			t.size.y = t.roof_y - t.base_y;
			t.yaw = 0.0f;
			t.id = h;
			compute_poi_bounds(t);
			out.push_back(t);
		}
	}
}

void CityTerrain::near_pois_ptrs(const float lo[2], const float hi[2], std::vector<const CityPOI *> &out,
		std::vector<CityPOI> &sky_buf) const {
	for (const CityPOI &p : pois) {
		if (p.bmax.x >= lo[0] && p.bmin.x <= hi[0] && p.bmax.z >= lo[1] && p.bmin.z <= hi[1]) out.push_back(&p);
	}
	skyline(lo[0], lo[1], hi[0], hi[1], sky_buf);
	sky_buf.erase(std::remove_if(sky_buf.begin(), sky_buf.end(), [&](const CityPOI &p) {
		return p.bmax.x < lo[0] || p.bmin.x > hi[0] || p.bmax.z < lo[1] || p.bmin.z > hi[1];
	}), sky_buf.end());
	for (const CityPOI &p : sky_buf) out.push_back(&p);
}

Voxel CityTerrain::voxel_at(const Vec3 &p, float cell, const std::vector<const CityPOI *> &near) const {
	Nearest n;
	n.add(p.y - BED - (p.y < BED + 4 ? noise3(p.x / 9, 0.5f, p.z / 9, seed + SEED_BED) : 0.0f), CITY_RUBBLE);
	n.add(box(p, -FOUNDATION_HALF, BED - 8, -FOUNDATION_HALF, FOUNDATION_HALF, FOUNDATION_TOP, FOUNDATION_HALF), CITY_FOUNDATION);
	for (const CityPOI *poi : near) add_poi(n, *poi, p, cell);
	return {sdf_to_density(std::clamp(n.sd / cell, -2.0f, 2.0f)), n.m};
}

Voxel CityTerrain::voxel(int x, int y, int z, float cell) const {
	const Vec3 p(x * cell, y * cell, z * cell);
	const float lo[2] = {p.x - cell, p.z - cell}, hi[2] = {p.x + cell, p.z + cell};
	std::vector<const CityPOI *> near;
	std::vector<CityPOI> sky_buf;
	near_pois_ptrs(lo, hi, near, sky_buf);
	return voxel_at(p, cell, near);
}

void CityTerrain::generate_block(const int origin[3], float cell, Voxel out[512]) const {
	static thread_local ColumnCache<char, 1, 1> key;
	static thread_local uint64_t cached_instance = 0;
	static thread_local std::vector<const CityPOI *> near;
	static thread_local std::vector<CityPOI> sky_buf;
	static thread_local std::vector<ActivePOI> active;
	bool fresh = false;
	key.acquire(settings_tag(seed, cell, 0), origin[0], origin[2], fresh);
	if (cached_instance != instance_id) fresh = true;
	const float lo[2] = {(origin[0] - 1) * cell, (origin[2] - 1) * cell};
	const float hi[2] = {(origin[0] + 8) * cell, (origin[2] + 8) * cell};
	if (fresh) {
		cached_instance = instance_id;
		near.clear();
		sky_buf.clear();
		near_pois_ptrs(lo, hi, near, sky_buf);
	}
	float top = BED + 4.0f;
	if (hi[0] >= -FOUNDATION_HALF && lo[0] <= FOUNDATION_HALF && hi[1] >= -FOUNDATION_HALF && lo[1] <= FOUNDATION_HALF)
		top = FOUNDATION_TOP;
	for (const CityPOI *p : near) top = std::max(top, p->bmax.y + 2.0f);
	if (origin[1] * cell > top + 2.0f * cell) {
		std::fill_n(out, 512, Voxel{});
		return;
	}
	const float bx0 = origin[0] * cell, bx1 = (origin[0] + 7) * cell;
	const float by0 = origin[1] * cell, by1 = (origin[1] + 7) * cell;
	const float bz0 = origin[2] * cell, bz1 = (origin[2] + 7) * cell;
	size_t active_count = 0;
	for (const CityPOI *p : near) {
		if (bx1 < p->bmin.x - cell || bx0 > p->bmax.x + cell ||
				by1 < p->bmin.y - cell || by0 > p->bmax.y + cell ||
				bz1 < p->bmin.z - cell || bz0 > p->bmax.z + cell)
			continue;
		if (active_count == active.size()) active.emplace_back();
		ActivePOI &ap = active[active_count++];
		ap.poi = p;
		ap.carves.clear();
		ap.adds.clear();
		for (const CityProp &pr : p->props) {
			if (cell > 1.5f && !pr.far_visible) continue;
			const float m = cell * 2.0f + pr.noise_amp;
			if (bx1 < pr.bmin.x - m || bx0 > pr.bmax.x + m ||
					by1 < pr.bmin.y - m || by0 > pr.bmax.y + m ||
					bz1 < pr.bmin.z - m || bz0 > pr.bmax.z + m)
				continue;
			if (pr.carve) ap.carves.push_back(&pr);
			else ap.adds.push_back(&pr);
		}
	}
	for (int i = 0; i < 512; i++) {
		const Vec3 pos((origin[0] + (i & 7)) * cell, (origin[1] + ((i >> 3) & 7)) * cell,
				(origin[2] + (i >> 6)) * cell);
		Nearest n;
		n.add(pos.y - BED - (pos.y < BED + 4 ? noise3(pos.x / 9, 0.5f, pos.z / 9, seed + SEED_BED) : 0.0f),
				CITY_RUBBLE);
		n.add(box(pos, -FOUNDATION_HALF, BED - 8, -FOUNDATION_HALF, FOUNDATION_HALF, FOUNDATION_TOP, FOUNDATION_HALF),
				CITY_FOUNDATION);
		for (size_t k = 0; k < active_count; k++) add_poi_active(n, active[k], pos, cell);
		out[i] = {sdf_to_density(std::clamp(n.sd / cell, -2.0f, 2.0f)), n.m};
	}
}

bool CityTerrain::solid(Vec3 p, float cell) const {
	const float lo[2] = {p.x - cell, p.z - cell}, hi[2] = {p.x + cell, p.z + cell};
	std::vector<const CityPOI *> near;
	std::vector<CityPOI> sky_buf;
	near_pois_ptrs(lo, hi, near, sky_buf);
	return voxel_at(p, cell, near).d >= 128;
}

std::vector<Vec3> CityTerrain::spawn_points(const std::string &kind) const {
	std::vector<Vec3> out;
	if (kind == "core") return {Vec3(0, 3, 0)};
	if (kind == "player") return {Vec3(4, 3, 0), Vec3(-4, 3, 0), Vec3(0, 3, 4), Vec3(0, 3, -4)};

	auto place_on_poi = [&](const CityPOI &poi, int want, float min_y, float max_y, uint32_t salt,
								std::vector<Vec3> &dst, int kind_slot = 0, bool center_first = false) {
		const float lo[2] = {poi.bmin.x - 1.0f, poi.bmin.z - 1.0f};
		const float hi[2] = {poi.bmax.x + 1.0f, poi.bmax.z + 1.0f};
		std::vector<const CityPOI *> near;
		std::vector<CityPOI> sky_buf;
		near_pois_ptrs(lo, hi, near, sky_buf);
		auto is_sol = [&](const Vec3 &p) { return voxel_at(p, 0.5f, near).d >= 128; };
		auto clear_spot = [&](const Vec3 &p) {
			if (is_sol(p) || is_sol(Vec3(p.x, p.y + 0.8f, p.z)) || !is_sol(Vec3(p.x, p.y - 1.2f, p.z)))
				return false;
			for (const Vec3 &prev : dst) {
				const float dx = p.x - prev.x, dy = p.y - prev.y, dz = p.z - prev.z;
				if (dx * dx + dy * dy + dz * dz < 9.0f) return false;
			}
			return true;
		};
		const float x0 = poi.bmin.x + 1.5f, x1 = std::max(x0 + 1.0f, poi.bmax.x - 1.5f);
		const float z0 = poi.bmin.z + 1.5f, z1 = std::max(z0 + 1.0f, poi.bmax.z - 1.5f);
		const float y_hi = std::min(max_y, poi.bmax.y + 1.5f);
		const float y_lo = std::max(min_y, 1.5f);
		const float ox = (kind_slot & 1) ? 0.75f : 0.0f;
		const float oz = (kind_slot & 2) ? 0.75f : 0.0f;
		int placed = 0;
		for (int t = 0; t < 112 && placed < want; t++) {
			const uint32_t h = hash3(t, (int)salt, (int)poi.id, seed + 601u);
			float px = (center_first && t == 0) ? poi.center.x : range(h, x0, x1);
			float pz = (center_first && t == 0) ? poi.center.z : range(h >> 16, z0, z1);
			if (!center_first) {
				px = std::floor(px / 1.5f) * 1.5f + ox;
				pz = std::floor(pz / 1.5f) * 1.5f + oz;
			}
			for (float py = y_hi; py >= y_lo; py -= 0.5f) {
				const Vec3 p(px, py, pz);
				if (is_sol(p)) {
					const Vec3 stand(px, py + 1.0f, pz);
					if (clear_spot(stand)) {
						dst.push_back(stand);
						placed++;
					}
					break;
				}
			}
		}
	};

	auto add_tier = [&](const std::string &tier_kind, std::vector<Vec3> &dst) {
		for (const CityPOI &p : pois) {
			if (tier_kind == "crate_low" && (p.kind == CityPOI::ISLAND || p.kind == CityPOI::RUIN_CLUSTER)) {
				place_on_poi(p, 2, 2.0f, p.bmax.y + 1.5f, 11u, dst);
			} else if (tier_kind == "crate_low" && p.kind == CityPOI::RUIN_MASSIF) {
				place_on_poi(p, 1, 2.0f, p.roof_y * 0.55f, 13u, dst);
			} else if (tier_kind == "crate_mid" && (p.kind == CityPOI::SHIP || p.kind == CityPOI::WALL)) {
				place_on_poi(p, 3, 4.0f, p.bmax.y + 1.5f, 23u, dst);
			} else if (tier_kind == "crate_high" && (p.kind == CityPOI::FLOATING_ISLAND || p.kind == CityPOI::SPIRE)) {
				place_on_poi(p, p.kind == CityPOI::SPIRE ? 3 : 2, 20.0f, p.bmax.y + 1.5f, 37u, dst);
			}
		}
	};

	if (kind == "crate_low" || kind == "crate_mid" || kind == "crate_high") {
		add_tier(kind, out);
	} else if (kind == "crate") {
		add_tier("crate_low", out);
		add_tier("crate_mid", out);
		add_tier("crate_high", out);
	} else if (kind == "drum") {
		for (const CityPOI &p : pois) {
			if (p.kind == CityPOI::SHIP) place_on_poi(p, 2, 4.0f, p.bmax.y + 1.5f, 51u, out, 1);
			else if (p.kind == CityPOI::ISLAND || p.kind == CityPOI::WALL) place_on_poi(p, 1, 2.0f, p.bmax.y + 1.5f, 53u, out, 1);
		}
	} else if (kind == "tank") {
		for (const CityPOI &p : pois) {
			if (p.kind == CityPOI::WALL || p.kind == CityPOI::SPIRE) place_on_poi(p, 2, 12.0f, p.bmax.y + 1.5f, 67u, out, 2);
			else if (p.kind == CityPOI::FLOATING_ISLAND) place_on_poi(p, 1, 40.0f, p.bmax.y + 1.5f, 71u, out, 2);
		}
	} else if (kind == "slab") {
		for (const CityPOI &p : pois) {
			if (p.kind == CityPOI::ISLAND) place_on_poi(p, 2, 2.0f, p.bmax.y + 1.5f, 83u, out, 3);
			else if (p.kind == CityPOI::RUIN_CLUSTER || p.kind == CityPOI::FLOATING_ISLAND) place_on_poi(p, 1, 4.0f, p.bmax.y + 1.5f, 89u, out, 3);
			else if (p.kind == CityPOI::RUIN_MASSIF) place_on_poi(p, 1, 2.0f, p.roof_y * 0.55f, 91u, out, 3);
		}
	} else if (kind == "backpack") {
		for (const CityPOI &p : pois) {
			if (p.kind != CityPOI::SPIRE) continue;
			const float crown_y = p.roof_y - 18.0f;
			place_on_poi(p, 1, crown_y - 6.0f, crown_y + 4.0f, 97u, out, 0, true);
			if (out.empty()) place_on_poi(p, 1, 20.0f, p.bmax.y + 1.5f, 99u, out, 0, true);
			break;
		}
	}
	return out;
}

} // namespace dkv
