// The flooded city, written as rules like demo_terrain.cpp: tune the constants, or replace a rule.
#include "city_terrain.h"

#include "core/noise.h"

#include <algorithm>
#include <cmath>

namespace dkv {

namespace {

constexpr float PI_F = 3.14159265f;
constexpr float BED = -14.0f; // the sea bed
constexpr float FOUNDATION_HALF = 8.0f, FOUNDATION_TOP = 2.0f;
constexpr float CLUSTER_NEAR = 60.0f, CLUSTER_FAR = 90.0f, CLUSTER_JITTER = 20.0f; // metres, metres, degrees
constexpr float PITCH = 26.0f; // between tower centres: footprints of 12-20 m leave gaps of 6-14
constexpr float LANDMARK_AT = 150.0f, LANDMARK_HALF = 10.0f, LANDMARK_ROOF = 109.0f;
constexpr float GAP = 6.0f; // the least between any two towers
constexpr float SKY_FROM = 200.0f, SKY_PITCH = 40.0f;
constexpr int SKY_PERCENT = 35;
constexpr float FLOOR = 4.0f; // storey height; the walking surface is at FLOOR * k + 1
constexpr float SHAFT_AT = 3.0f, SHAFT = 4.0f; // the stair shaft: from the x0/z0 corner, and its side
constexpr float DETAIL_CELL = 0.75f; // coarser samples (the far levels) see a tower as a solid block
constexpr float BREAK_SCALE = 7.0f, BREAK_OVER = 0.2f; // where noise passes this the shell is gone
constexpr int ATTEMPTS = 64;

constexpr uint32_t SEED_LAYOUT = 101, SEED_SKY = 211, SEED_BREAK = 307, SEED_FACE = 401, SEED_ROOM = 503, SEED_SPAWN = 601, SEED_BED = 701;

// The solid nearest to a point, as it is built up.
struct Nearest {
	float sd = 1e9f;
	uint8_t m = CITY_RUBBLE;
	void add(float d, uint8_t material) {
		if (d < sd) sd = d, m = material;
	}
};

// Signed distance to a box given by its corners.
float box(const Vec3 &p, float x0, float y0, float z0, float x1, float y1, float z1) {
	const float qx = std::max(x0 - p.x, p.x - x1), qy = std::max(y0 - p.y, p.y - y1), qz = std::max(z0 - p.z, p.z - z1);
	const float ox = std::max(qx, 0.0f), oy = std::max(qy, 0.0f), oz = std::max(qz, 0.0f);
	return std::sqrt(ox * ox + oy * oy + oz * oz) + std::min(std::max(qx, std::max(qy, qz)), 0.0f);
}

float unit(uint32_t h) { return (h & 0xffff) / 65535.0f; }

// The height of the walking surface of the storey a height is in.
float floor_of(float y) { return std::floor((y - 1) / FLOOR) * FLOOR + 1; }

// One bay of one face on one storey: glass pane, hole, or plain wall.
bool is_opening(const CityTower &t, int face, int bay, int storey) {
	return hash3(face * 64 + bay, storey, (int)t.id, SEED_FACE) % 100 < 14;
}

// The shell: a 1 m skin of concrete bands and glass panes, holed, and broken away by noise.
void add_shell(Nearest &n, const CityTower &t, const Vec3 &p, float outer) {
	const float d = std::max(outer, -(outer + 1));
	if (d >= 1) return;
	const bool on_x = std::min(std::fabs(p.x - t.x0), std::fabs(p.x - t.x1)) <= std::min(std::fabs(p.z - t.z0), std::fabs(p.z - t.z1));
	const int face = on_x ? (std::fabs(p.x - t.x0) < std::fabs(p.x - t.x1) ? 0 : 1) : (std::fabs(p.z - t.z0) < std::fabs(p.z - t.z1) ? 2 : 3);
	const float along = on_x ? p.z - t.z0 : p.x - t.x0, span = on_x ? t.z1 - t.z0 : t.x1 - t.x0;
	const float fl = floor_of(p.y), up = p.y - fl; // 0..4 above the walking surface
	const int bay = (int)std::floor(along / 4), storey = (int)std::lround((fl - 1) / FLOOR);
	float hole = 1e9f; // signed distance to what is cut out of the skin
	// The way in: the middle of every face, through the waterline.
	hole = std::min(hole, std::max(std::max(span / 2 - 1.5f - along, along - span / 2 - 1.5f), std::max(-1 - p.y, p.y - 3)));
	if (is_opening(t, face, bay, storey)) {
		const float a = along - bay * 4;
		hole = std::min(hole, std::max(std::max(0.5f - a, a - 3.5f), std::max(-up, up - 2.5f)));
	}
	// The corner metre and a band at each slab never break, so nothing hangs in the air.
	const float wear = (noise3(p.x / BREAK_SCALE, p.y / BREAK_SCALE, p.z / BREAK_SCALE, t.id + SEED_BREAK) - BREAK_OVER) * 4;
	hole = std::min(hole, -wear);
	const bool pane = up > 0.5f && up < 3 && along > 1 && along < span - 1;
	n.add(std::max(d, -hole), pane ? CITY_GLASS : CITY_CONCRETE);
}

void add_floors(Nearest &n, const CityTower &t, const Vec3 &p) {
	const float fl = std::min(std::floor(p.y / FLOOR + 0.375f) * FLOOR, t.roof - 1); // the slab [fl, fl + 1] nearest to p
	float d = box(p, t.x0, fl, t.z0, t.x1, fl + 1, t.z1);
	const float sx = t.x0 + SHAFT_AT, sz = t.z0 + SHAFT_AT;
	d = std::max(d, -std::max(std::max(sx - p.x, p.x - sx - SHAFT), std::max(sz - p.z, p.z - sz - SHAFT))); // the shaft goes through
	n.add(d, CITY_CONCRETE);
	// The stairs, as 45-degree ramps a metre thick: one flight a storey, back and forth, 2 m wide each.
	const float base = floor_of(p.y);
	for (int k = -1; k <= 1; k++) {
		const float from = base + k * FLOOR;
		if (from + FLOOR > t.roof || from < BED) continue;
		const bool odd = ((int)std::lround((from - 1) / FLOOR) & 1) != 0;
		const float x0 = sx + (odd ? SHAFT / 2 : 0), run = odd ? sz + SHAFT - p.z : p.z - sz;
		const float lift = from + run - p.y; // how far below the ramp's surface
		const float slab = std::max(-lift, lift - 1.5f) * 0.7071f;
		n.add(std::max(slab, std::max(std::max(x0 - p.x, p.x - x0 - SHAFT / 2), std::max(sz - p.z, p.z - sz - SHAFT))), CITY_CONCRETE);
	}
}

void add_columns(Nearest &n, const CityTower &t, const Vec3 &p) {
	const float mx = std::floor((t.x0 + t.x1) / 2), mz = std::floor((t.z0 + t.z1) / 2);
	const float xs[3] = {t.x0 + 1, mx, t.x1 - 2}, zs[3] = {t.z0 + 1, mz, t.z1 - 2};
	for (int i = 0; i < 9; i++)
		if (i != 4) n.add(box(p, xs[i % 3], BED, zs[i / 3], xs[i % 3] + 1, t.roof, zs[i / 3] + 1), CITY_STEEL);
}

// What stands in a room: a partition across some storeys, and a block of furniture in some 4 m squares.
void add_rooms(Nearest &n, const CityTower &t, const Vec3 &p) {
	if (p.y > t.roof) return;
	const float fl = floor_of(p.y);
	const int storey = (int)std::lround((fl - 1) / FLOOR);
	const uint32_t h = hash3(storey, 0, (int)t.id, SEED_ROOM);
	if (h % 3) { // a wall across z, clear of the shaft, with a 2 m door
		const float at = t.z0 + SHAFT_AT + SHAFT + 2, door = t.x0 + 3 + (h >> 4) % 4;
		if (at + 3 < t.z1) {
			const float wall = box(p, t.x0 + 1, fl, at, t.x1 - 1, fl + 3, at + 1);
			n.add(std::max(wall, -box(p, door, fl - 1, at - 1, door + 2, fl + 2.5f, at + 2)), CITY_TIMBER);
		}
	}
	const int cx = (int)std::floor((p.x - t.x0) / 4), cz = (int)std::floor((p.z - t.z0) / 4);
	const float x0 = t.x0 + cx * 4 + 1.5f, z0 = t.z0 + cz * 4 + 1;
	const bool shaft = x0 < t.x0 + SHAFT_AT + SHAFT + 1 && z0 < t.z0 + SHAFT_AT + SHAFT + 1;
	if (shaft || x0 + 2 > t.x1 - 1 || z0 + 2 > t.z1 - 1) return;
	const uint32_t f = hash3(cx, storey, cz, t.id + SEED_ROOM);
	if (f % 100 >= 45) return;
	const int pick = (f >> 8) % 20;
	const uint8_t m = pick < 9 ? CITY_TIMBER : pick < 13 ? CITY_FOAM : pick < 17 ? CITY_RUBBER : CITY_STEEL;
	n.add(box(p, x0, fl, z0, x0 + 1 + (f >> 16 & 1), fl + 1 + (f >> 17 & 1), z0 + 1 + (f >> 18 & 1)), m);
}

void add_tower(Nearest &n, const CityTower &t, const Vec3 &p, float cell) {
	const float outer = box(p, t.x0, BED - 4, t.z0, t.x1, t.roof, t.z1);
	if (t.kind == CityTower::LANDMARK) { // a crane on the landmark's roof, seen from anywhere
		const float mx = (t.x0 + t.x1) / 2, mz = (t.z0 + t.z1) / 2;
		n.add(box(p, mx - 1, t.roof, mz - 1, mx + 1, t.roof + 12, mz + 1), CITY_STEEL);
		n.add(box(p, mx - 12, t.roof + 10, mz - 1, mx + 28, t.roof + 12, mz + 1), CITY_STEEL);
	}
	if (outer >= cell) return;
	if (cell > DETAIL_CELL) {
		const float up = p.y - floor_of(p.y);
		n.add(outer, up > 0.5f && up < 3 ? CITY_GLASS : CITY_CONCRETE);
		return;
	}
	add_shell(n, t, p, outer);
	add_floors(n, t, p);
	add_columns(n, t, p);
	add_rooms(n, t, p);
}

float snap(float v) { return std::floor(v + 0.5f); }

// Does the segment a-b pass through the box of a tower?
bool crosses(const Vec3 &a, const Vec3 &b, const CityTower &t) {
	float from = 0, to = 1;
	const float lo[3] = {t.x0, BED, t.z0}, hi[3] = {t.x1, t.roof, t.z1};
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

} // namespace

CityTerrain::CityTerrain(uint32_t p_seed) : seed(p_seed) {
	for (uint32_t a = 0; a < ATTEMPTS && !fair; a++) fair = lay_out(a);
}

// One try at a city. False when towers crowd each other or a sightline is blocked; the last try stands regardless.
bool CityTerrain::lay_out(uint32_t attempt) {
	towers.clear();
	const uint32_t s = seed * 2654435761u + attempt * 40503u + SEED_LAYOUT;
	const float turn = unit(hash3(0, 0, 0, s)) * 120;
	for (int c = 0; c < 3; c++) {
		const uint32_t h = hash3(c, 1, 0, s);
		const float angle = (turn + c * 120 + (unit(h) * 2 - 1) * CLUSTER_JITTER) * PI_F / 180;
		const float r = CLUSTER_NEAR + (CLUSTER_FAR - CLUSTER_NEAR) * unit(h >> 16);
		const float cx = snap(std::cos(angle) * r), cz = snap(std::sin(angle) * r);
		const bool wide = std::fabs(std::sin(angle)) > 0.7f; // the long side of the 3 x 2 grid lies across the line of sight
		const int count = 4 + hash3(c, 2, 0, s) % 3, skip = hash3(c, 3, 0, s) % 6;
		const int tallest = hash3(c, 4, 0, s) % count;
		for (int i = 0; i < count; i++) {
			const int slot = (i + skip) % 6;
			const float gx = wide ? slot % 3 - 1.0f : slot % 2 - 0.5f, gz = wide ? slot / 3 - 0.5f : slot / 2 - 1.0f;
			const uint32_t k = hash3(c, 10 + i, 0, s);
			const float w = 12 + 2 * (k % 5), d = 12 + 2 * ((k >> 8) % 5);
			CityTower t;
			t.x0 = cx + gx * PITCH - w / 2;
			t.z0 = cz + gz * PITCH - d / 2;
			t.x1 = t.x0 + w;
			t.z1 = t.z0 + d;
			t.roof = i == tallest ? 45.0f + 4 * ((k >> 16) & 1) : 17.0f + 4 * ((k >> 16) % 7);
			t.cluster = c;
			t.id = k;
			towers.push_back(t);
		}
	}
	const float angle = (turn + 60 + (unit(hash3(5, 5, 0, s)) * 2 - 1) * CLUSTER_JITTER) * PI_F / 180; // between two clusters
	CityTower l;
	const float cx = snap(std::cos(angle) * LANDMARK_AT), cz = snap(std::sin(angle) * LANDMARK_AT);
	l.x0 = cx - LANDMARK_HALF, l.x1 = cx + LANDMARK_HALF, l.z0 = cz - LANDMARK_HALF, l.z1 = cz + LANDMARK_HALF;
	l.roof = LANDMARK_ROOF;
	l.kind = CityTower::LANDMARK;
	l.id = hash3(6, 6, 0, s);
	towers.push_back(l);
	for (size_t i = 0; i < towers.size(); i++) {
		const CityTower &a = towers[i];
		const float out = FOUNDATION_HALF + 12; // open water round the foundation
		if (a.x1 > -out && a.x0 < out && a.z1 > -out && a.z0 < out) return false;
		for (size_t j = i + 1; j < towers.size(); j++) {
			const CityTower &b = towers[j];
			if (a.x0 < b.x1 + GAP && b.x0 < a.x1 + GAP && a.z0 < b.z1 + GAP && b.z0 < a.z1 + GAP) return false;
		}
	}
	return sightlines();
}

// The triangle rule on the towers' boxes, which hold everything solid in them: from the foundation every cluster
// shows a roof; from every cluster's tallest roof the landmark, the foundation and another cluster can be seen.
bool CityTerrain::sightlines() const {
	auto clear = [&](const Vec3 &a, const Vec3 &b) {
		return std::none_of(towers.begin(), towers.end(), [&](const CityTower &t) { return crosses(a, b, t); });
	};
	auto corner = [](const CityTower &t, int i, float up) { return Vec3(i & 1 ? t.x1 : t.x0, t.roof + up, i & 2 ? t.z1 : t.z0); };
	auto shows = [&](const Vec3 &eye, const CityTower &t) {
		for (int i = 0; i < 4; i++)
			if (clear(eye, corner(t, i, 0.5f))) return true;
		return false;
	};
	const Vec3 eye(0, FOUNDATION_TOP + 1.7f, 0);
	for (int c = 0; c < 3; c++) {
		bool seen = false;
		const CityTower *top = nullptr;
		for (const CityTower &t : towers) {
			if (t.cluster != c) continue;
			seen = seen || shows(eye, t);
			if (!top || t.roof > top->roof) top = &t;
		}
		if (!seen) return false;
		bool landmark = false, home = false, other = false;
		for (int i = 0; i < 4; i++) {
			const Vec3 from = corner(*top, i, 1.7f);
			landmark = landmark || shows(from, towers.back());
			home = home || clear(from, eye);
			for (const CityTower &t : towers) other = other || (t.cluster >= 0 && t.cluster != c && shows(from, t));
		}
		if (!landmark || !home || !other) return false;
	}
	return true;
}

void CityTerrain::skyline(float x0, float z0, float x1, float z1, std::vector<CityTower> &out) const {
	const int gx0 = (int)std::floor(x0 / SKY_PITCH), gx1 = (int)std::floor(x1 / SKY_PITCH);
	const int gz0 = (int)std::floor(z0 / SKY_PITCH), gz1 = (int)std::floor(z1 / SKY_PITCH);
	for (int gz = gz0; gz <= gz1; gz++)
		for (int gx = gx0; gx <= gx1; gx++) {
			const float cx = (gx + 0.5f) * SKY_PITCH, cz = (gz + 0.5f) * SKY_PITCH;
			if (cx * cx + cz * cz < SKY_FROM * SKY_FROM) continue;
			const uint32_t h = hash3(gx, 0, gz, seed + SEED_SKY);
			if (h % 100 >= (uint32_t)SKY_PERCENT) continue;
			const float w = 12 + 2 * ((h >> 8) % 5), d = 12 + 2 * ((h >> 12) % 5);
			CityTower t;
			t.x0 = cx - w / 2, t.x1 = cx + w / 2, t.z0 = cz - d / 2, t.z1 = cz + d / 2;
			t.roof = 21.0f + 4 * ((h >> 16) % 15);
			t.kind = CityTower::SKYLINE;
			t.id = h;
			out.push_back(t);
		}
}

// Every tower that could reach into the columns lo..hi.
void CityTerrain::near_towers(const float lo[2], const float hi[2], std::vector<CityTower> &out) const {
	for (const CityTower &t : towers) {
		const float reach = t.kind == CityTower::LANDMARK ? 30.0f : 0.0f; // the crane's arm
		if (t.x1 + reach >= lo[0] && t.x0 - reach <= hi[0] && t.z1 + reach >= lo[1] && t.z0 - reach <= hi[1]) out.push_back(t);
	}
	const size_t own = out.size();
	skyline(lo[0], lo[1], hi[0], hi[1], out);
	out.erase(std::remove_if(out.begin() + own, out.end(), [&](const CityTower &t) {
		return t.x1 < lo[0] || t.x0 > hi[0] || t.z1 < lo[1] || t.z0 > hi[1];
	}), out.end());
}

Voxel CityTerrain::voxel_at(const Vec3 &p, float cell, const std::vector<CityTower> &near) const {
	Nearest n;
	n.add(p.y - BED - (p.y < BED + 4 ? noise3(p.x / 9, 0.5f, p.z / 9, seed + SEED_BED) : 0.0f), CITY_RUBBLE);
	n.add(box(p, -FOUNDATION_HALF, BED - 8, -FOUNDATION_HALF, FOUNDATION_HALF, FOUNDATION_TOP, FOUNDATION_HALF), CITY_FOUNDATION);
	for (const CityTower &t : near) add_tower(n, t, p, cell);
	return {sdf_to_density(std::clamp(n.sd / cell, -2.0f, 2.0f)), n.m};
}

Voxel CityTerrain::voxel(int x, int y, int z, float cell) const {
	const Vec3 p(x * cell, y * cell, z * cell);
	const float lo[2] = {p.x - cell, p.z - cell}, hi[2] = {p.x + cell, p.z + cell};
	std::vector<CityTower> near;
	near_towers(lo, hi, near);
	return voxel_at(p, cell, near);
}

void CityTerrain::generate_block(const int origin[3], float cell, Voxel out[512]) const {
	// The towers near one column of blocks, kept for the blocks above and below it.
	static thread_local ColumnCache<char, 1, 1> key;
	static thread_local std::vector<CityTower> near;
	bool fresh = false;
	key.acquire(settings_tag(seed, cell, 0), origin[0], origin[2], fresh);
	const float lo[2] = {(origin[0] - 1) * cell, (origin[2] - 1) * cell}, hi[2] = {(origin[0] + 8) * cell, (origin[2] + 8) * cell};
	if (fresh) {
		near.clear();
		near_towers(lo, hi, near);
	}
	float top = BED + 4;
	if (hi[0] >= -FOUNDATION_HALF && lo[0] <= FOUNDATION_HALF && hi[1] >= -FOUNDATION_HALF && lo[1] <= FOUNDATION_HALF) top = FOUNDATION_TOP;
	for (const CityTower &t : near) top = std::max(top, t.kind == CityTower::LANDMARK ? t.roof + 12 : t.roof);
	if (origin[1] * cell > top + 2 * cell) {
		std::fill_n(out, 512, Voxel{});
		return;
	}
	for (int i = 0; i < 512; i++)
		out[i] = voxel_at(Vec3((origin[0] + (i & 7)) * cell, (origin[1] + ((i >> 3) & 7)) * cell, (origin[2] + (i >> 6)) * cell), cell, near);
}

bool CityTerrain::solid(Vec3 p) const {
	const float cell = 0.5f;
	const float lo[2] = {p.x - cell, p.z - cell}, hi[2] = {p.x + cell, p.z + cell};
	std::vector<CityTower> near;
	near_towers(lo, hi, near);
	return voxel_at(p, cell, near).d >= 128;
}

std::vector<Vec3> CityTerrain::spawn_points(const std::string &kind) const {
	std::vector<Vec3> out;
	if (kind == "core") return {Vec3(0, 3, 0)};
	if (kind == "player") return {Vec3(4, 3, 0), Vec3(-4, 3, 0), Vec3(0, 3, 4), Vec3(0, 3, -4)};
	auto stands = [&](const Vec3 &p) {
		return !solid(p) && !solid(p + Vec3(0, 0.6f, 0)) && solid(p - Vec3(0, 1.2f, 0));
	};
	// The first clear spot of a storey, walking a hashed start round the room.
	auto place = [&](const CityTower &t, float fl, uint32_t h) {
		const int w = (int)(t.x1 - t.x0) - 4, d = (int)(t.z1 - t.z0) - 4;
		for (int k = 0; k < w * d; k++) {
			const int i = (int)((h + (uint32_t)k * 7919u) % (uint32_t)(w * d));
			const Vec3 p(t.x0 + 2.5f + i % w, fl + 0.6f, t.z0 + 2.5f + i / w);
			const bool shaft = p.x < t.x0 + SHAFT_AT + SHAFT + 1 && p.z < t.z0 + SHAFT_AT + SHAFT + 1;
			if (!shaft && stands(p)) {
				out.push_back(p);
				return;
			}
		}
	};
	const CityTower *tallest = nullptr;
	for (const CityTower &t : towers) {
		if (t.cluster < 0) continue;
		if (!tallest || t.roof > tallest->roof) tallest = &t;
		const uint32_t h = hash3((int)t.id, 0, 0, SEED_SPAWN);
		if (kind == "crate") {
			for (float fl = 1; fl < t.roof; fl += FLOOR) place(t, fl, hash3((int)t.id, (int)fl, 1, SEED_SPAWN));
		} else if (kind == "drum") {
			place(t, 5, h + 3);
		} else if (kind == "tank") {
			place(t, t.roof, h + 5);
		} else if (kind == "slab") {
			place(t, t.roof, h + 11);
		}
	}
	if (kind == "backpack" && tallest) place(*tallest, tallest->roof, 17);
	return out;
}

} // namespace dkv
