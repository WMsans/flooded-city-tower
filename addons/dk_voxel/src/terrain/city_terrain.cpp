// The flooded archipelago: five POI tiers (islands, ships, huge walls, floating islands, beacon spire),
// solid ruined building hills, PEAK-style random exterior props, and a distant skyline.
#include "city_terrain.h"

#include "core/noise.h"

#include <algorithm>
#include <cmath>

namespace dkv {

namespace {

constexpr float PI_F = 3.14159265f;
constexpr float BED = -14.0f; // the sea bed
constexpr float FOUNDATION_HALF = 8.0f, FOUNDATION_TOP = 2.0f;
constexpr float FOUNDATION_CLEAR = 35.0f; // clear water radius around (0, 0) for sea-level POIs
constexpr float SEA_GAP = 28.0f; // minimum 2D edge-to-edge water gap between sea-level POIs
constexpr float FLOAT_GAP = 20.0f; // minimum 3D gap between a floating island and any other POI
constexpr float SKY_FROM = 220.0f, SKY_PITCH = 48.0f;
constexpr int SKY_PERCENT = 30;
constexpr int ATTEMPTS = 64;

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

// Compute world AABB for a yaw-rotated local box [center + (-sx/2..sx/2, base_y..roof_y, -sz/2..sz/2)].
void compute_poi_bounds(CityPOI &poi) {
	const float c = std::fabs(std::cos(poi.yaw)), s = std::fabs(std::sin(poi.yaw));
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	const float rx = c * hx + s * hz;
	const float rz = s * hx + c * hz;
	poi.bmin = Vec3(poi.center.x - rx, poi.base_y, poi.center.z - rz);
	poi.bmax = Vec3(poi.center.x + rx, poi.roof_y, poi.center.z + rz);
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

// Placeholder macro SDF for Task 2 (replaced with full POI SDFs in Task 3).
uint8_t stub_material(CityPOI::Kind kind) {
	switch (kind) {
		case CityPOI::ISLAND: return CITY_OVERGROWTH;
		case CityPOI::SHIP: return CITY_RUSTED_STEEL;
		case CityPOI::WALL: return CITY_CONCRETE;
		case CityPOI::FLOATING_ISLAND: return CITY_ROCK;
		case CityPOI::SPIRE: return CITY_STEEL;
		case CityPOI::RUIN_CLUSTER: return CITY_BRICK;
		default: return CITY_CONCRETE;
	}
}

void add_poi(Nearest &n, const CityPOI &poi, const Vec3 &p, float cell) {
	if (p.x < poi.bmin.x - cell || p.x > poi.bmax.x + cell ||
			p.y < poi.bmin.y - cell || p.y > poi.bmax.y + cell ||
			p.z < poi.bmin.z - cell || p.z > poi.bmax.z + cell)
		return;
	const float dx = p.x - poi.center.x, dz = p.z - poi.center.z;
	const float c = std::cos(-poi.yaw), s = std::sin(-poi.yaw);
	const Vec3 lp(c * dx - s * dz, p.y, s * dx + c * dz);
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	const float d = box(lp, -hx, poi.base_y, -hz, hx, poi.roof_y, hz);
	n.add(d, stub_material(poi.kind));
}

} // namespace

CityTerrain::CityTerrain(uint32_t p_seed) : seed(p_seed) {
	for (uint32_t a = 0; a < ATTEMPTS && !fair; a++) fair = lay_out(a);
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

	auto try_place = [&](CityPOI::Kind kind, int tier, int slot, float base_angle, float jitter_rad,
							 float r_lo, float r_hi, float sx_lo, float sx_hi, float sz_lo, float sz_hi,
							 float by_lo, float by_hi, float h_lo, float h_hi, bool tangent_yaw) -> bool {
		for (int t = 0; t < 24; t++) {
			const uint32_t h1 = hash3(slot, t * 3 + 1, (int)kind, s);
			const uint32_t h2 = hash3(slot, t * 3 + 2, (int)kind, s);
			const uint32_t h3 = hash3(slot, t * 3 + 3, (int)kind, s);
			const float ang = base_angle + (unit(h1) * 2.0f - 1.0f) * jitter_rad;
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
			if (fits(p)) {
				pois.push_back(p);
				return true;
			}
		}
		return false;
	};

	// 1. Beacon Spire (1): macro landmark in outer ring.
	if (!try_place(CityPOI::SPIRE, 5, 0, turn, 0.35f, 145.0f, 180.0f, 16.0f, 18.0f, 16.0f, 18.0f,
				BED, BED, 114.0f, 134.0f, false))
		return false;

	// 2. Huge Walls (2): framing two other arcs of the outer ring.
	for (int i = 0; i < 2; i++) {
		const float ang = turn + (i == 0 ? 2.1f : 4.2f);
		if (!try_place(CityPOI::WALL, 3, 10 + i, ang, 0.35f, 140.0f, 180.0f, 62.0f, 84.0f, 10.0f, 14.0f,
					BED, BED, 62.0f, 78.0f, true))
			return false;
	}

	// 3. Islands (3-4): inner ring around the starter foundation.
	const int island_count = 3 + (int)(hash3(1, 2, 0, s) % 2);
	for (int i = 0; i < island_count; i++) {
		const float ang = turn + 0.5f + i * (2.0f * PI_F / island_count);
		if (!try_place(CityPOI::ISLAND, 1, 20 + i, ang, 0.35f, 52.0f, 82.0f, 24.0f, 34.0f, 24.0f, 34.0f,
					BED, BED, 28.0f, 36.0f, false))
			return false;
	}

	// 4. Huge Static Voxel Ships (2-3): mid ring.
	const int ship_count = 2 + (int)(hash3(2, 2, 0, s) % 2);
	for (int i = 0; i < ship_count; i++) {
		const float ang = turn + 0.9f + i * (2.0f * PI_F / ship_count);
		if (!try_place(CityPOI::SHIP, 2, 30 + i, ang, 0.55f, 90.0f, 132.0f, 38.0f, 50.0f, 12.0f, 16.0f,
					-4.0f, -4.0f, 22.0f, 28.0f, false))
			return false;
	}

	// 5. Standalone Ruined Building Clusters (2-3): mid ring.
	const int ruin_count = 2 + (int)(hash3(3, 2, 0, s) % 2);
	for (int i = 0; i < ruin_count; i++) {
		const float ang = turn + 1.6f + i * (2.0f * PI_F / ruin_count);
		if (!try_place(CityPOI::RUIN_CLUSTER, 1, 40 + i, ang, 0.7f, 90.0f, 135.0f, 20.0f, 28.0f, 20.0f, 28.0f,
					BED, BED, 38.0f, 56.0f, false))
			return false;
	}

	// 6. Floating Islands (3-4): sky layer above open channels.
	const int float_count = 3 + (int)(hash3(4, 2, 0, s) % 2);
	for (int i = 0; i < float_count; i++) {
		const float ang = turn + 0.75f + i * (2.0f * PI_F / float_count);
		if (!try_place(CityPOI::FLOATING_ISLAND, 4, 50 + i, ang, 0.45f, 82.0f, 155.0f, 20.0f, 28.0f, 20.0f, 28.0f,
					46.0f, 68.0f, 14.0f, 18.0f, false))
			return false;
	}

	return sightlines();
}

bool CityTerrain::sightlines() const {
	auto clear = [&](const Vec3 &a, const Vec3 &b) {
		for (const CityPOI &p : pois) {
			if (crosses_aabb(a, b, p.bmin, p.bmax)) return false;
		}
		return true;
	};
	auto shows = [&](const Vec3 &eye, const CityPOI &target) {
		const float y = target.bmax.y + 1.0f;
		const Vec3 pts[5] = {
			Vec3(target.center.x, y, target.center.z),
			Vec3(target.bmin.x, y, target.bmin.z),
			Vec3(target.bmax.x, y, target.bmin.z),
			Vec3(target.bmin.x, y, target.bmax.z),
			Vec3(target.bmax.x, y, target.bmax.z),
		};
		for (const Vec3 &pt : pts)
			if (clear(eye, pt)) return true;
		return false;
	};

	const Vec3 eye(0.0f, FOUNDATION_TOP + 1.7f, 0.0f);
	const CityPOI *spire = nullptr;
	int seen_islands = 0, seen_ships = 0, seen_walls = 0, seen_floats = 0;
	for (const CityPOI &p : pois) {
		if (p.kind == CityPOI::SPIRE) spire = &p;
		if (p.kind == CityPOI::ISLAND && shows(eye, p)) seen_islands++;
		if (p.kind == CityPOI::SHIP && shows(eye, p)) seen_ships++;
		if (p.kind == CityPOI::WALL && shows(eye, p)) seen_walls++;
		if (p.kind == CityPOI::FLOATING_ISLAND && shows(eye, p)) seen_floats++;
	}
	if (!spire || !shows(eye, *spire)) return false;
	if (seen_islands < 2 || seen_ships < 1 || seen_walls < 1 || seen_floats < 1) return false;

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
		bool sees_home = false, sees_spire = false;
		for (const Vec3 &f : froms) {
			sees_home = sees_home || clear(f, eye);
			sees_spire = sees_spire || shows(f, *spire);
		}
		if (!sees_home || !sees_spire) return false;
	}
	return true;
}

void CityTerrain::skyline(float x0, float z0, float x1, float z1, std::vector<CityPOI> &out) const {
	const int gx0 = (int)std::floor(x0 / SKY_PITCH), gx1 = (int)std::floor(x1 / SKY_PITCH);
	const int gz0 = (int)std::floor(z0 / SKY_PITCH), gz1 = (int)std::floor(z1 / SKY_PITCH);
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

void CityTerrain::near_pois(const float lo[2], const float hi[2], std::vector<CityPOI> &out) const {
	for (const CityPOI &p : pois) {
		if (p.bmax.x >= lo[0] && p.bmin.x <= hi[0] && p.bmax.z >= lo[1] && p.bmin.z <= hi[1]) out.push_back(p);
	}
	const size_t own = out.size();
	skyline(lo[0], lo[1], hi[0], hi[1], out);
	out.erase(std::remove_if(out.begin() + own, out.end(), [&](const CityPOI &p) {
		return p.bmax.x < lo[0] || p.bmin.x > hi[0] || p.bmax.z < lo[1] || p.bmin.z > hi[1];
	}), out.end());
}

Voxel CityTerrain::voxel_at(const Vec3 &p, float cell, const std::vector<CityPOI> &near) const {
	Nearest n;
	n.add(p.y - BED - (p.y < BED + 4 ? noise3(p.x / 9, 0.5f, p.z / 9, seed + SEED_BED) : 0.0f), CITY_RUBBLE);
	n.add(box(p, -FOUNDATION_HALF, BED - 8, -FOUNDATION_HALF, FOUNDATION_HALF, FOUNDATION_TOP, FOUNDATION_HALF), CITY_FOUNDATION);
	for (const CityPOI &poi : near) add_poi(n, poi, p, cell);
	return {sdf_to_density(std::clamp(n.sd / cell, -2.0f, 2.0f)), n.m};
}

Voxel CityTerrain::voxel(int x, int y, int z, float cell) const {
	const Vec3 p(x * cell, y * cell, z * cell);
	const float lo[2] = {p.x - cell, p.z - cell}, hi[2] = {p.x + cell, p.z + cell};
	std::vector<CityPOI> near;
	near_pois(lo, hi, near);
	return voxel_at(p, cell, near);
}

void CityTerrain::generate_block(const int origin[3], float cell, Voxel out[512]) const {
	static thread_local ColumnCache<char, 1, 1> key;
	static thread_local std::vector<CityPOI> near;
	bool fresh = false;
	key.acquire(settings_tag(seed, cell, 0), origin[0], origin[2], fresh);
	const float lo[2] = {(origin[0] - 1) * cell, (origin[2] - 1) * cell};
	const float hi[2] = {(origin[0] + 8) * cell, (origin[2] + 8) * cell};
	if (fresh) {
		near.clear();
		near_pois(lo, hi, near);
	}
	float top = BED + 4.0f;
	if (hi[0] >= -FOUNDATION_HALF && lo[0] <= FOUNDATION_HALF && hi[1] >= -FOUNDATION_HALF && lo[1] <= FOUNDATION_HALF)
		top = FOUNDATION_TOP;
	for (const CityPOI &p : near) top = std::max(top, p.bmax.y + 2.0f);
	if (origin[1] * cell > top + 2.0f * cell) {
		std::fill_n(out, 512, Voxel{});
		return;
	}
	for (int i = 0; i < 512; i++) {
		out[i] = voxel_at(
				Vec3((origin[0] + (i & 7)) * cell, (origin[1] + ((i >> 3) & 7)) * cell, (origin[2] + (i >> 6)) * cell),
				cell, near);
	}
}

bool CityTerrain::solid(Vec3 p, float cell) const {
	const float lo[2] = {p.x - cell, p.z - cell}, hi[2] = {p.x + cell, p.z + cell};
	std::vector<CityPOI> near;
	near_pois(lo, hi, near);
	return voxel_at(p, cell, near).d >= 128;
}

std::vector<Vec3> CityTerrain::spawn_points(const std::string &kind) const {
	if (kind == "core") return {Vec3(0, 3, 0)};
	if (kind == "player") return {Vec3(4, 3, 0), Vec3(-4, 3, 0), Vec3(0, 3, 4), Vec3(0, 3, -4)};
	return {};
}

} // namespace dkv
