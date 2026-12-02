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
	return hash3(face * 64 + bay, storey, (int)t.id, SEED_FACE) % 100 < 12;
}

// Which architectural style this tower uses (0: modern curtain-wall, 1: brutalist concrete, 2: industrial steel loft).
int tower_style(const CityTower &t) {
	return t.kind == CityTower::LANDMARK ? 0 : (int)((t.id >> 24) % 3);
}

// Smooth ruin damage field for a tower's outer shell. Positive where the shell is broken away.
// Corners (within 1 m of edges) and the top roof slab are protected so nothing hangs in the air and rooflines match across LODs.
float shell_wear(const CityTower &t, const Vec3 &p, float along, float span) {
	if (along <= 1.0f || along >= span - 1.0f || p.y >= t.roof - 1.0f) return -2.0f;
	return (noise3(p.x / BREAK_SCALE, p.y / BREAK_SCALE, p.z / BREAK_SCALE, t.id + SEED_BREAK) - BREAK_OVER) * 4.0f;
}

// Shared facade material for both near-field shell and far-field LOD so the exterior look never pops.
// On far levels (where windows aren't cut open), window bays show dark shadowed interior (CITY_CHAR).
uint8_t facade_material(const CityTower &t, const Vec3 &p, float along, float span, float up, float wear, bool far_lod) {
	const int style = tower_style(t);
	const bool corner = along <= 1.0f || along >= span - 1.0f;
	const float bay_pos = along - std::floor(along / 4.0f) * 4.0f;
	const bool fractured = wear > -0.85f && !corner;
	// Waterline grime/weathering near y = 0..1.5.
	if (p.y < 1.3f && p.y > -2.5f && !corner && (up < 0.8f || style == 1))
		return CITY_BROKEN_CONCRETE;
	if (corner)
		return style == 2 ? CITY_STEEL : CITY_CONCRETE;
	if (style == 0) { // Modern concrete & steel: crisp steel mullions and concrete spandrels around open window bays
		const bool mullion = bay_pos < 0.65f || bay_pos > 3.35f;
		if (up < 0.85f || up >= 2.55f) return fractured ? CITY_BROKEN_CONCRETE : CITY_CONCRETE;
		if (mullion) return CITY_STEEL;
		return far_lod ? CITY_CHAR : CITY_CONCRETE;
	}
	if (style == 1) { // Brutalist concrete: heavy concrete pilasters & spandrels framing deep open windows
		const bool pilaster = bay_pos < 0.9f || bay_pos > 3.1f;
		if (up < 0.9f || up >= 2.55f || pilaster) return fractured ? CITY_BROKEN_CONCRETE : CITY_CONCRETE;
		return far_lod ? CITY_CHAR : CITY_CONCRETE;
	}
	// Industrial steel-frame loft: steel spandrels & piers, concrete sills, wide open bays
	const bool mullion = bay_pos < 0.65f || bay_pos > 3.35f;
	if (up < 0.45f || up >= 2.65f || mullion) return CITY_STEEL;
	if (up < 0.9f) return fractured ? CITY_BROKEN_CONCRETE : CITY_CONCRETE;
	return far_lod ? CITY_CHAR : CITY_STEEL;
}

// Face parameters of point p relative to a tower's outer walls.
void face_coords(const CityTower &t, const Vec3 &p, int &face, float &along, float &span) {
	const float dx0 = std::fabs(p.x - t.x0), dx1 = std::fabs(p.x - t.x1);
	const float dz0 = std::fabs(p.z - t.z0), dz1 = std::fabs(p.z - t.z1);
	const bool on_x = std::min(dx0, dx1) <= std::min(dz0, dz1);
	face = on_x ? (dx0 < dx1 ? 0 : 1) : (dz0 < dz1 ? 2 : 3);
	along = on_x ? p.z - t.z0 : p.x - t.x0;
	span = on_x ? t.z1 - t.z0 : t.x1 - t.x0;
}

// Signed distance to everything cut out of the tower's outer skin (waterline doors, open window bays, ruin wear).
float shell_hole(const CityTower &t, const Vec3 &p, int face, float along, float span, float up, float wear, bool with_windows) {
	float hole = 1e9f;
	// The way in: the middle of every face, through the waterline.
	hole = std::min(hole, std::max(std::max(span * 0.5f - 1.5f - along, along - span * 0.5f - 1.5f), std::max(-1.0f - p.y, p.y - 3.0f)));
	if (with_windows && along > 1.0f && along < span - 1.0f && p.y > 0.5f && p.y < t.roof - 1.0f) {
		const int style = tower_style(t);
		const float margin = style == 1 ? 0.9f : 0.65f;
		const float sill = style == 0 ? 0.85f : 0.9f;
		const float a = along - std::floor(along / 4.0f) * 4.0f;
		// Real open window bays framed by sills, lintels, and vertical mullions/pilasters.
		const float win = std::max(std::max(margin - a, a - (4.0f - margin)), std::max(sill - up, up - 2.55f));
		hole = std::min(hole, win);
		// Occasional larger broken-out bay (12%) where the sill/mullion also gave way.
		const float fl = floor_of(p.y);
		const int bay = (int)std::floor(along / 4.0f), storey = (int)std::lround((fl - 1.0f) / FLOOR);
		if (is_opening(t, face, bay, storey))
			hole = std::min(hole, std::max(std::max(0.45f - a, a - 3.55f), std::max(0.2f - up, up - 2.55f)));
	}
	hole = std::min(hole, -wear);
	return hole;
}

// The shell: a 1 m skin of styled concrete and steel with open framed windows, holed and broken away by noise.
void add_shell(Nearest &n, const CityTower &t, const Vec3 &p, float outer) {
	const float d = std::max(outer, -(outer + 1.0f));
	if (d >= 1.25f) return;
	int face;
	float along, span;
	face_coords(t, p, face, along, span);
	const float up = p.y - floor_of(p.y); // 0..4 above the walking surface
	const float wear = shell_wear(t, p, along, span);
	const float hole = shell_hole(t, p, face, along, span, up, wear, true);
	uint8_t m = facade_material(t, p, along, span, up, wear, false);
	// Steel lintel framing the waterline lobby entrance.
	if (p.y >= 2.85f && p.y <= 3.55f && std::fabs(along - span * 0.5f) <= 2.1f)
		m = CITY_STEEL;
	n.add(std::max(d, -hole), m);
}

void add_floors(Nearest &n, const CityTower &t, const Vec3 &p) {
	const float fl = std::min(std::floor(p.y / FLOOR + 0.375f) * FLOOR, t.roof - 1); // the slab [fl, fl + 1] nearest to p
	float d = box(p, t.x0, fl, t.z0, t.x1, fl + 1, t.z1);
	const float sx = t.x0 + SHAFT_AT, sz = t.z0 + SHAFT_AT;
	d = std::max(d, -std::max(std::max(sx - p.x, p.x - sx - SHAFT), std::max(sz - p.z, p.z - sz - SHAFT))); // the shaft goes through
	n.add(d, CITY_CONCRETE);
	// Stairwell core enclosure walls on the inner two sides of the shaft, with 2 m doorways on each floor.
	if (p.y >= BED && p.y < t.roof) {
		const float base = floor_of(p.y);
		const float east_wall = box(p, sx + SHAFT, base, sz, sx + SHAFT + 0.5f, base + 3.0f, sz + SHAFT + 0.5f);
		const float east_door = box(p, sx + SHAFT - 0.5f, base - 0.5f, sz + 1.0f, sx + SHAFT + 1.0f, base + 2.4f, sz + 3.0f);
		n.add(std::max(east_wall, -east_door), CITY_CONCRETE);
		const float south_wall = box(p, sx, base, sz + SHAFT, sx + SHAFT + 0.5f, base + 3.0f, sz + SHAFT + 0.5f);
		const float south_door = box(p, sx + 1.0f, base - 0.5f, sz + SHAFT - 0.5f, sx + 3.0f, base + 2.4f, sz + SHAFT + 1.0f);
		n.add(std::max(south_wall, -south_door), CITY_CONCRETE);
		// Central steel handrail divider between the two flights.
		n.add(box(p, sx + SHAFT * 0.5f - 0.15f, base, sz + 0.6f, sx + SHAFT * 0.5f + 0.15f, base + 1.1f, sz + SHAFT - 0.6f), CITY_STEEL);
	}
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
	// Exposed steel ceiling girders spanning between mid columns just beneath each floor slab.
	if (p.y >= BED && p.y < t.roof - 0.5f) {
		const float fl = floor_of(p.y);
		const float up = p.y - fl;
		if (up > 2.1f) {
			const float sx = t.x0 + SHAFT_AT, sz = t.z0 + SHAFT_AT;
			// Beam along X at mz, clear of the stair shaft
			float bx = box(p, t.x0 + 1.0f, fl + 2.65f, mz + 0.25f, t.x1 - 1.0f, fl + 3.05f, mz + 0.75f);
			bx = std::max(bx, -box(p, sx - 0.2f, fl, sz - 0.2f, sx + SHAFT + 0.2f, fl + 4.0f, sz + SHAFT + 0.2f));
			n.add(bx, CITY_STEEL);
			// Beam along Z at mx, clear of the stair shaft
			float bz = box(p, mx + 0.25f, fl + 2.65f, t.z0 + 1.0f, mx + 0.75f, fl + 3.05f, t.z1 - 1.0f);
			bz = std::max(bz, -box(p, sx - 0.2f, fl, sz - 0.2f, sx + SHAFT + 0.2f, fl + 4.0f, sz + SHAFT + 0.2f));
			n.add(bz, CITY_STEEL);
		}
	}
}

// Helper: add a desk (tabletop + side pedestals + optional divider and chair) instead of a solid cube.
void add_desk_set(Nearest &n, const Vec3 &p, float x0, float fl, float z0, bool flip, bool with_divider) {
	// Tabletop (1.6 m x 0.9 m at height 0.7..0.95)
	n.add(box(p, x0, fl + 0.65f, z0, x0 + 1.6f, fl + 0.95f, z0 + 0.9f), CITY_TIMBER);
	// Left & right legs / drawers
	n.add(box(p, x0, fl, z0, x0 + 0.35f, fl + 0.65f, z0 + 0.9f), CITY_TIMBER);
	n.add(box(p, x0 + 1.25f, fl, z0, x0 + 1.6f, fl + 0.65f, z0 + 0.9f), CITY_STEEL);
	// Cubicle privacy screen on the back edge
	if (with_divider) {
		const float dz = flip ? z0 + 0.85f : z0 - 0.2f;
		n.add(box(p, x0 - 0.1f, fl, dz, x0 + 1.7f, fl + 1.45f, dz + 0.25f), CITY_FOAM);
	}
	// Small office chair opposite the divider
	const float cz = flip ? z0 - 0.55f : z0 + 1.05f;
	n.add(box(p, x0 + 0.55f, fl, cz, x0 + 1.05f, fl + 0.55f, cz + 0.5f), CITY_RUBBER);
}

// Helper: add a sofa (cushioned base + backrest + low timber coffee table).
void add_lounge_set(Nearest &n, const Vec3 &p, float x0, float fl, float z0, bool along_x) {
	if (along_x) {
		n.add(box(p, x0, fl, z0, x0 + 2.2f, fl + 0.55f, z0 + 0.9f), CITY_FOAM);
		n.add(box(p, x0, fl + 0.55f, z0, x0 + 2.2f, fl + 1.05f, z0 + 0.35f), CITY_FOAM);
		n.add(box(p, x0 + 0.4f, fl, z0 + 1.35f, x0 + 1.8f, fl + 0.45f, z0 + 1.95f), CITY_TIMBER);
	} else {
		n.add(box(p, x0, fl, z0, x0 + 0.9f, fl + 0.55f, z0 + 2.2f), CITY_FOAM);
		n.add(box(p, x0, fl + 0.55f, z0, x0 + 0.35f, fl + 1.05f, z0 + 2.2f), CITY_FOAM);
		n.add(box(p, x0 + 1.35f, fl, z0 + 0.4f, x0 + 1.95f, fl + 0.45f, z0 + 1.8f), CITY_TIMBER);
	}
}

// Helper: add an industrial shelving rack (steel uprights + timber shelves).
void add_shelf_rack(Nearest &n, const Vec3 &p, float x0, float fl, float z0, float len) {
	// Uprights at both ends
	n.add(box(p, x0, fl, z0, x0 + 0.25f, fl + 2.3f, z0 + 0.7f), CITY_STEEL);
	n.add(box(p, x0 + len - 0.25f, fl, z0, x0 + len, fl + 2.3f, z0 + 0.7f), CITY_STEEL);
	// Two shelves
	n.add(box(p, x0, fl + 0.75f, z0, x0 + len, fl + 1.0f, z0 + 0.7f), CITY_TIMBER);
	n.add(box(p, x0, fl + 1.65f, z0, x0 + len, fl + 1.9f, z0 + 0.7f), CITY_TIMBER);
}

// What stands in a room: varied floor archetypes (lobby, office, apartment, storage, ruined) with real furniture.
void add_rooms(Nearest &n, const CityTower &t, const Vec3 &p) {
	if (p.y >= t.roof || p.y < BED) return;
	const float fl = floor_of(p.y);
	const float up = p.y - fl;
	const int storey = (int)std::lround((fl - 1.0f) / FLOOR);
	const uint32_t h = hash3(storey, 0, (int)t.id, SEED_ROOM);
	const float sx = t.x0 + SHAFT_AT, sz = t.z0 + SHAFT_AT;
	const float w = t.x1 - t.x0, d = t.z1 - t.z0;
	const float mx = std::floor((t.x0 + t.x1) * 0.5f), mz = std::floor((t.z0 + t.z1) * 0.5f);

	// Ground / Waterline Lobby (storey == 0): open reception + flooded silt/rubble corners.
	if (storey == 0) {
		// L-shaped reception counter opposite the stair shaft, clear of all 4 waterline doors
		const float rx = t.x1 - 4.5f, rz = t.z1 - 4.5f;
		if (rx > sx + SHAFT + 1.0f && rz > sz + SHAFT + 1.0f) {
			n.add(box(p, rx, fl, rz, rx + 2.4f, fl + 1.0f, rz + 0.75f), CITY_TIMBER);
			n.add(box(p, rx + 1.65f, fl, rz, rx + 2.4f, fl + 1.0f, rz + 2.0f), CITY_TIMBER);
		}
		// Flooded sludge & rubble deposits tucked in two corners near the floor
		if (up < 1.0f) {
			n.add(box(p, t.x1 - 2.6f, fl, t.z0 + 1.1f, t.x1 - 1.1f, fl + 0.55f, t.z0 + 2.5f), CITY_SLUDGE);
			n.add(box(p, t.x0 + 1.1f, fl, t.z1 - 2.6f, t.x0 + 2.5f, fl + 0.65f, t.z1 - 1.1f), CITY_RUBBLE);
		}
		return;
	}

	// Pick floor archetype: 0 = Office, 1 = Apartment, 2 = Storage/Mechanical, 3 = Ruined/Collapsed
	const int arch = (int)((h >> 2) % 10 < 2 ? 3 : (h >> 5) % 3);

	if (arch == 0) { // --- OFFICE FLOOR: open steel-framed partition, desks, server racks ---
		const float wall_z = sz + SHAFT + 2.0f;
		if (wall_z + 3.0f < t.z1) {
			// Steel-framed half-wall + transom header across Z with a 2 m doorway and open pass-throughs
			const float door_x = t.x0 + 3.0f + (float)((h >> 8) % std::max(1, (int)(w - 8.0f)));
			const float part = box(p, t.x0 + 1.0f, fl, wall_z, t.x1 - 1.0f, fl + 2.85f, wall_z + 0.5f);
			const float door = box(p, door_x, fl - 0.5f, wall_z - 0.5f, door_x + 2.0f, fl + 2.35f, wall_z + 1.0f);
			const float px = std::fmod(std::fabs(p.x - t.x0), 2.5f);
			const float win = std::max(std::max(0.35f - px, px - 2.15f), std::max(1.05f - up, up - 2.35f));
			n.add(std::max(std::max(part, -door), -win), CITY_STEEL);
		}
		// Tall steel server/filing cabinets lined up along the East wall (clear of windows)
		if (up < 2.4f && p.x > t.x1 - 2.6f) {
			for (float cz = t.z0 + 2.0f; cz + 1.6f < t.z1 - 2.0f; cz += 3.5f) {
				if (std::fabs(cz - wall_z) < 1.5f) continue;
				if ((hash3((int)cz, storey, 1, (int)t.id + SEED_ROOM) & 3) != 0)
					n.add(box(p, t.x1 - 1.9f, fl, cz, t.x1 - 1.1f, fl + 2.15f, cz + 1.3f), CITY_STEEL);
			}
		}
		// Desk rows on a clean 4 m grid, clear of shaft and partition
		if (up < 1.7f) {
			const int cx = (int)std::floor((p.x - t.x0) / 4.0f), cz = (int)std::floor((p.z - t.z0) / 4.0f);
			const float x0 = t.x0 + cx * 4.0f + 1.2f, z0 = t.z0 + cz * 4.0f + 1.2f;
			const bool in_shaft = x0 < sx + SHAFT + 1.2f && z0 < sz + SHAFT + 1.2f;
			const bool hits_wall = wall_z + 3.0f < t.z1 && std::fabs(z0 + 0.45f - wall_z) < 1.3f;
			if (!in_shaft && !hits_wall && x0 + 1.8f < t.x1 - 2.0f && z0 + 1.6f < t.z1 - 1.2f) {
				const uint32_t f = hash3(cx, storey, cz, t.id + SEED_ROOM);
				if (f % 100 < 60)
					add_desk_set(n, p, x0, fl, z0, (f & 1) != 0, (f & 2) != 0);
			}
		}
		return;
	}

	if (arch == 1) { // --- APARTMENT FLOOR: multi-room timber partitions, lounge, kitchenette ---
		const float wall_z = sz + SHAFT + 2.0f;
		if (wall_z + 3.0f < t.z1) {
			const float door_x = t.x0 + 3.0f + (float)((h >> 8) % std::max(1, (int)(w - 8.0f)));
			const float wz = box(p, t.x0 + 1.0f, fl, wall_z, t.x1 - 1.0f, fl + 2.95f, wall_z + 0.55f);
			const float dz = box(p, door_x, fl - 0.5f, wall_z - 0.5f, door_x + 2.0f, fl + 2.4f, wall_z + 1.1f);
			n.add(std::max(wz, -dz), CITY_TIMBER);
			// Cross-wall splitting the south room into two apartments/bedrooms
			if (w >= 14.0f) {
				const float wx = box(p, mx, fl, wall_z + 0.5f, mx + 0.55f, fl + 2.95f, t.z1 - 1.0f);
				const float dx = box(p, mx - 0.5f, fl - 0.5f, wall_z + 1.5f, mx + 1.1f, fl + 2.4f, wall_z + 3.5f);
				n.add(std::max(wx, -dx), CITY_TIMBER);
			}
			// Kitchenette counter + upper cabinets along the north side of wall_z
			if (t.x1 - 5.0f > sx + SHAFT + 1.0f) {
				const float kx = t.x1 - 4.6f;
				n.add(box(p, kx, fl, wall_z - 0.85f, kx + 2.8f, fl + 0.95f, wall_z), CITY_TIMBER);
				n.add(box(p, kx, fl + 1.95f, wall_z - 0.55f, kx + 2.8f, fl + 2.75f, wall_z), CITY_TIMBER);
			}
			// Lounge sofa + coffee table in the south-east room
			if (up < 1.3f && t.x1 - mx > 4.5f && t.z1 - wall_z > 4.5f)
				add_lounge_set(n, p, mx + 1.5f, fl, wall_z + 1.2f, true);
		}
		// Wardrobe / bookshelf against the east wall in the north half
		if (up < 2.3f && t.x1 - (sx + SHAFT) > 3.5f)
			n.add(box(p, t.x1 - 1.8f, fl, t.z0 + 2.2f, t.x1 - 1.1f, fl + 2.1f, t.z0 + 4.4f), CITY_TIMBER);
		return;
	}

	if (arch == 2) { // --- STORAGE / MECHANICAL FLOOR: shelving racks, cargo stacks, overhead ducts ---
		// Overhead steel ventilation duct running along Z
		if (up > 2.2f && t.x1 - (sx + SHAFT) > 3.0f) {
			const float duct_x = t.x1 - 3.2f;
			n.add(box(p, duct_x, fl + 2.45f, t.z0 + 1.2f, duct_x + 0.65f, fl + 2.95f, t.z1 - 1.2f), CITY_STEEL);
		}
		// Rows of steel shelving racks in the open half of the floor
		if (up < 2.5f) {
			for (float rz = t.z0 + 2.2f; rz + 1.0f < t.z1 - 2.0f; rz += 3.8f) {
				const float rx0 = rz < sz + SHAFT + 1.2f ? sx + SHAFT + 1.5f : t.x0 + 2.2f;
				const float rlen = std::min(3.6f, t.x1 - 2.0f - rx0);
				if (rlen >= 2.0f)
					add_shelf_rack(n, p, rx0, fl, rz, rlen);
			}
			// Stepped rubber/foam supply stack in the south-west corner
			if (t.z1 - (sz + SHAFT) > 3.5f) {
				n.add(box(p, t.x0 + 1.6f, fl, t.z1 - 3.2f, t.x0 + 3.0f, fl + 0.9f, t.z1 - 1.8f), CITY_RUBBER);
				n.add(box(p, t.x0 + 1.8f, fl + 0.9f, t.z1 - 3.0f, t.x0 + 2.7f, fl + 1.55f, t.z1 - 2.1f), CITY_FOAM);
			}
		}
		return;
	}

	// --- RUINED / COLLAPSED FLOOR (arch == 3): broken partitions, rubble mounds, charred debris ---
	const float wall_z = sz + SHAFT + 2.0f;
	if (wall_z + 3.0f < t.z1) {
		// Half-collapsed broken concrete partition with jagged noise top
		const float jag = 1.4f + noise3(p.x * 0.45f, fl * 0.2f, p.z * 0.45f, t.id + SEED_BREAK) * 1.4f;
		const float part = box(p, t.x0 + 1.0f, fl, wall_z, t.x1 - 1.0f, fl + jag, wall_z + 0.65f);
		const float gap = box(p, mx - 1.2f, fl - 0.5f, wall_z - 0.5f, mx + 1.2f, fl + 3.0f, wall_z + 1.2f);
		n.add(std::max(part, -gap), CITY_BROKEN_CONCRETE);
	}
	// Rubble & charred debris mounds near corners, keeping room center & spawns clear
	if (up < 1.35f) {
		const float m1 = box(p, t.x1 - 3.4f, fl, t.z0 + 1.4f, t.x1 - 1.2f, fl + 0.9f, t.z0 + 3.4f) - 0.25f * noise3(p.x, p.y, p.z, t.id + 17);
		n.add(m1, (h & 1) ? CITY_RUBBLE : CITY_BROKEN_CONCRETE);
		const float m2 = box(p, t.x0 + 1.4f, fl, t.z1 - 3.2f, t.x0 + 3.2f, fl + 0.75f, t.z1 - 1.4f);
		n.add(m2, CITY_CHAR);
	}
}

// Rooftop structures: stairwell bulkhead, weathered perimeter parapet (notched at corners for sightlines), HVAC units.
void add_roof(Nearest &n, const CityTower &t, const Vec3 &p, float cell) {
	if (p.y < t.roof - cell || p.y > t.roof + 4.0f + cell) return;
	if (p.x < t.x0 - cell || p.x > t.x1 + cell || p.z < t.z0 - cell || p.z > t.z1 + cell) return;
	const float sx = t.x0 + SHAFT_AT, sz = t.z0 + SHAFT_AT;
	// Stairwell bulkhead / roof access penthouse over the stair shaft (inset 3 m from corners).
	const float bulk_out = box(p, sx - 0.5f, t.roof, sz - 0.5f, sx + SHAFT + 0.5f, t.roof + 2.8f, sz + SHAFT + 0.5f);
	if (cell > DETAIL_CELL) {
		n.add(bulk_out, CITY_CONCRETE);
	} else {
		const float bulk_in = box(p, sx, t.roof - 0.5f, sz, sx + SHAFT, t.roof + 2.3f, sz + SHAFT);
		const float bulk_door = box(p, sx + 1.0f, t.roof - 0.5f, sz + SHAFT - 0.5f, sx + 3.0f, t.roof + 2.2f, sz + SHAFT + 1.0f);
		n.add(std::max(std::max(bulk_out, -bulk_in), -bulk_door), CITY_CONCRETE);
	}
	// Perimeter parapet wall along the middle of each edge (stopped 2.0 m before every corner so sightlines stay clear).
	if (p.y < t.roof + 1.2f + cell) {
		const float ph = 0.85f, pt = std::max(0.55f, cell * 0.45f);
		float par = 1e9f;
		if (t.x1 - t.x0 > 5.0f) {
			par = std::min(par, box(p, t.x0 + 2.0f, t.roof, t.z0, t.x1 - 2.0f, t.roof + ph, t.z0 + pt));
			par = std::min(par, box(p, t.x0 + 2.0f, t.roof, t.z1 - pt, t.x1 - 2.0f, t.roof + ph, t.z1));
		}
		if (t.z1 - t.z0 > 5.0f) {
			par = std::min(par, box(p, t.x0, t.roof, t.z0 + 2.0f, t.x0 + pt, t.roof + ph, t.z1 - 2.0f));
			par = std::min(par, box(p, t.x1 - pt, t.roof, t.z0 + 2.0f, t.x1, t.roof + ph, t.z1 - 2.0f));
		}
		if (par < cell) {
			const float wear = (noise3(p.x / BREAK_SCALE, p.y / BREAK_SCALE, p.z / BREAK_SCALE, t.id + SEED_BREAK) - BREAK_OVER) * 4.0f;
			n.add(std::max(par, wear), wear > -0.7f ? CITY_BROKEN_CONCRETE : CITY_CONCRETE);
		}
	}
	// Rooftop HVAC unit opposite the stair bulkhead (inset 2.5 m from corners).
	if (t.x1 - (sx + SHAFT) > 3.5f && t.z1 - (sz + SHAFT) > 3.5f) {
		const float hx = t.x1 - 4.2f, hz = t.z1 - 4.2f;
		n.add(box(p, hx, t.roof, hz, hx + 2.0f, t.roof + 1.3f, hz + 1.6f), CITY_STEEL);
	}
}

void add_tower(Nearest &n, const CityTower &t, const Vec3 &p, float cell) {
	const float outer = box(p, t.x0, BED - 4, t.z0, t.x1, t.roof, t.z1);
	if (t.kind == CityTower::LANDMARK) { // a crane on the landmark's roof, seen from anywhere
		const float mx = (t.x0 + t.x1) / 2, mz = (t.z0 + t.z1) / 2;
		n.add(box(p, mx - 1, t.roof, mz - 1, mx + 1, t.roof + 12, mz + 1), CITY_STEEL);
		n.add(box(p, mx - 12, t.roof + 10, mz - 1, mx + 28, t.roof + 12, mz + 1), CITY_STEEL);
		n.add(box(p, mx - 12, t.roof + 8.5f, mz - 1.5f, mx - 8, t.roof + 10, mz + 1.5f), CITY_CONCRETE); // counterweight
	}
	if (cell <= 2.5f) add_roof(n, t, p, cell);
	if (outer >= cell) return;
	if (cell > DETAIL_CELL) {
		int face;
		float along, span;
		face_coords(t, p, face, along, span);
		const float up = p.y - floor_of(p.y);
		if (cell > 4.5f) {
			// Distant horizon skyline (level 3+): styled facade bands & corners without fine holes.
			n.add(outer, facade_material(t, p, along, span, up, -2.0f, true));
			return;
		}
		// Mid/far LOD (levels 1 & 2): apply the SAME wear holes & entries over a dark recessed inner core,
		// so holes and broken silhouettes already exist before the near chunks stream in!
		const float wear = shell_wear(t, p, along, span);
		const float hole = shell_hole(t, p, face, along, span, up, wear, false);
		const uint8_t shell_m = facade_material(t, p, along, span, up, wear, true);
		n.add(std::max(outer, -hole), shell_m);
		const float inset = std::max(2.0f, cell * 1.15f);
		const float core = box(p, t.x0 + inset, BED - 4, t.z0 + inset, t.x1 - inset, t.roof - 1, t.z1 - inset);
		const uint8_t core_m = (up < 0.5f || up >= 2.95f) ? CITY_BROKEN_CONCRETE : CITY_CHAR;
		n.add(core, core_m);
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
	for (const CityTower &t : near) top = std::max(top, t.kind == CityTower::LANDMARK ? t.roof + 12.5f : t.roof + 3.5f);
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
