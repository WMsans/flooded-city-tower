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

// Compute world AABB for a yaw-rotated local box, padded for cantilevered macro features (docks, buttresses, decks).
void compute_poi_bounds(CityPOI &poi) {
	const float c = std::fabs(std::cos(poi.yaw)), s = std::fabs(std::sin(poi.yaw));
	float pad = 0.0f;
	if (poi.kind == CityPOI::SPIRE) pad = 4.0f;
	else if (poi.kind == CityPOI::WALL || poi.kind == CityPOI::ISLAND) pad = 3.0f;
	else if (poi.kind == CityPOI::SHIP) pad = 2.0f;
	const float hx = poi.size.x * 0.5f + pad, hz = poi.size.z * 0.5f + pad;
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

// Solid unenterable ruined skyscraper monolith (BotW hill): stepped setback, broken roofline, exterior banding only.
void add_solid_building(Nearest &n, const Vec3 &lp, float x0, float z0, float x1, float z1, float y0, float roof,
		uint32_t id, float cell) {
	const float w = x1 - x0, d = z1 - z0;
	const float step_y = y0 + (roof - y0) * 0.65f;
	float sd = box(lp, x0, y0, z0, x1, step_y, z1);
	const float inset = std::min(1.8f, std::min(w, d) * 0.16f);
	if (roof > step_y + 1.0f) {
		sd = std::min(sd, box(lp, x0 + inset, step_y - 0.5f, z0 + inset, x1 - inset, roof, z1 - inset));
	}
	// Broken upper roofline carved smoothly by 3D noise (keeps solid core intact).
	if (lp.y > roof - 4.0f) {
		const float brk = (noise3(lp.x * 0.18f, lp.y * 0.18f, lp.z * 0.18f, id + 307u) - 0.25f) * 3.5f;
		sd = std::max(sd, lp.y - (roof - std::max(0.0f, brk)));
	}
	if (sd >= cell * 1.5f) return;

	const int style = (int)(id % 3);
	uint8_t base_m = style == 0 ? CITY_CONCRETE : (style == 1 ? CITY_BRICK : CITY_STEEL);
	if (lp.y > roof - 1.2f) {
		n.add(sd, (id & 4) ? CITY_OVERGROWTH : CITY_BROKEN_CONCRETE);
		return;
	}
	if (lp.y < 1.5f && lp.y > -2.5f) {
		n.add(sd, CITY_BROKEN_CONCRETE);
		return;
	}
	if (cell <= 1.5f) {
		const float dx = std::min(std::fabs(lp.x - x0), std::fabs(lp.x - x1));
		const float dz = std::min(std::fabs(lp.z - z0), std::fabs(lp.z - z1));
		const bool corner = dx < 1.3f && dz < 1.3f;
		if (corner) {
			n.add(sd, style == 2 ? CITY_RUSTED_STEEL : CITY_STEEL);
			return;
		}
		const float wy = lp.y - std::floor(lp.y / 4.5f) * 4.5f;
		if (wy > 1.3f && wy < 3.2f && std::min(dx, dz) < 0.85f) {
			n.add(sd, CITY_CHAR);
			return;
		}
	}
	n.add(sd, base_m);
}

void add_island(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float plaza_y = 4.0f + (float)(poi.id % 4);
	// Tapered seabed-to-plaza rocky/sandy island plinth.
	if (lp.y <= plaza_y + cell * 2.0f) {
		const float t = std::clamp((lp.y - BED) / (plaza_y - BED), 0.0f, 1.0f);
		const float taper = 1.0f - 0.22f * t;
		const float ex = lp.x / std::max(1.0f, rx * taper);
		const float ez = lp.z / std::max(1.0f, rz * taper);
		const float r_norm = std::sqrt(ex * ex + ez * ez);
		const float crag = cell <= 2.5f ? noise3(lp.x * 0.11f, lp.y * 0.14f, lp.z * 0.11f, poi.id + 13u) * 0.12f : 0.0f;
		const float radial_sd = (r_norm - (1.0f + crag)) * std::min(rx, rz) * taper;
		const float mound_sd = std::max(radial_sd, lp.y - plaza_y);
		uint8_t m = CITY_ROCK;
		if (lp.y >= plaza_y - 1.4f) m = (r_norm < 0.55f) ? CITY_CONCRETE : CITY_OVERGROWTH;
		else if (lp.y >= -1.0f && lp.y <= 2.2f) m = CITY_SAND;
		n.add(mound_sd, m);
	}
	// Chunky timber dock jutting into the water on +X.
	n.add(box(lp, rx * 0.55f, 0.3f, -2.2f, rx + 2.5f, 1.9f, 2.2f), CITY_TIMBER);
	// 1-2 solid ruined building stubs rising out of the island plaza.
	const int bcount = 1 + (int)((poi.id >> 3) % 2);
	for (int i = 0; i < bcount; i++) {
		const uint32_t bh = hash3(i, 11, (int)poi.id, 503u);
		const float bw = 7.0f + (float)(bh % 5), bd = 7.0f + (float)((bh >> 4) % 5);
		const float bx = (i == 0 ? -rx * 0.28f : rx * 0.24f) - bw * 0.5f;
		const float bz = (i == 0 ? -rz * 0.22f : rz * 0.20f) - bd * 0.5f;
		const float broof = i == 0 ? poi.roof_y : std::min(poi.roof_y - 3.0f, plaza_y + 8.0f + (float)((bh >> 8) % 6));
		add_solid_building(n, lp, bx, bz, bx + bw, bz + bd, plaza_y - 2.0f, broof, bh, cell);
	}
}

void add_ruin_cluster(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	// Submerged rubble reef linking the cluster.
	n.add(box(lp, -rx, BED, -rz, rx, 1.5f, rz), CITY_RUBBLE);
	// Main central ruined monolith + 1-2 flanking stubs.
	const float mw = rx * 1.05f, md = rz * 1.05f;
	add_solid_building(n, lp, -mw * 0.5f, -md * 0.5f, mw * 0.5f, md * 0.5f, BED, poi.roof_y, poi.id, cell);
	const uint32_t h1 = hash3(1, 7, (int)poi.id, 509u);
	add_solid_building(n, lp, -rx + 0.5f, -rz + 0.5f, -rx + 9.5f, -rz + 9.5f, BED, poi.roof_y * 0.68f, h1, cell);
	if (poi.id & 1) {
		const uint32_t h2 = hash3(2, 7, (int)poi.id, 509u);
		add_solid_building(n, lp, rx - 9.5f, rz - 9.5f, rx - 0.5f, rz - 0.5f, BED, poi.roof_y * 0.55f, h2, cell);
	}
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
	const float hull = box(sp_p, -hl, poi.base_y, -beam_here, hl, deck_y, beam_here);
	if (hull < cell * 2.0f) {
		uint8_t hm = CITY_RUSTED_STEEL;
		if (sp_p.y >= deck_y - 1.2f) hm = CITY_TIMBER;
		else if (sp_p.y > deck_y - 3.0f) hm = CITY_STEEL;
		n.add(hull, hm);
	}
	// Chunky perimeter gunwales around the main deck.
	if (sp_p.y >= deck_y - 0.5f && sp_p.y <= deck_y + 2.2f) {
		const float rim_out = box(sp_p, -hl, deck_y - 0.2f, -beam_here, hl, deck_y + 1.5f, beam_here);
		const float rim_in = box(sp_p, -hl + 1.6f, deck_y - 0.5f, -(beam_here - 1.6f), hl - 2.5f, deck_y + 2.5f, beam_here - 1.6f);
		n.add(std::max(rim_out, -rim_in), CITY_STEEL);
	}
	// Aft bridge superstructure.
	const float bx0 = -hl * 0.88f, bx1 = -hl * 0.30f;
	const float bz = hb * 0.78f;
	const float bridge_top = poi.roof_y - 1.5f;
	const float bridge = box(sp_p, bx0, deck_y - 0.5f, -bz, bx1, bridge_top, bz);
	if (bridge < cell * 2.0f) {
		const bool win = sp_p.y > bridge_top - 3.5f && sp_p.y < bridge_top - 1.5f && sp_p.x > bx1 - 1.2f;
		n.add(bridge, win ? CITY_CHAR : CITY_STEEL);
	}
	// Chunky foremast / crane post near the bow.
	n.add(box(sp_p, hl * 0.32f - 1.1f, deck_y - 0.5f, -1.1f, hl * 0.32f + 1.1f, deck_y + 9.5f, 1.1f), CITY_RUSTED_STEEL);
}

void add_wall(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	const float crown_y = poi.roof_y - 2.0f;
	const float h_frac = std::clamp((lp.y - BED) / (crown_y - BED), 0.0f, 1.0f);
	const float thick = hz * (1.0f - 0.18f * h_frac);
	float sd = box(lp, -hx, BED, -thick, hx, crown_y, thick);

	// Vertical buttress ribs every 15 m on both faces.
	const float rib_period = 15.0f;
	const float rib_x = std::fabs(lp.x - std::round(lp.x / rib_period) * rib_period);
	if (std::fabs(lp.x) < hx - 3.0f && rib_x < 2.2f) {
		const float butt = box(Vec3(rib_x, lp.y, lp.z), -2.0f, BED, -(thick + 2.4f), 2.0f, crown_y - 1.5f, thick + 2.4f);
		sd = std::min(sd, butt);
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

	// 1-2 jagged battle breaches notched into the upper wall (kept away from center so span stays strong).
	const float breach_x = (poi.id & 1 ? 1.0f : -1.0f) * hx * 0.42f;
	const float b_noise = noise3(lp.x * 0.16f, lp.y * 0.16f, lp.z * 0.16f, poi.id + 401u) * 3.0f;
	const float breach = box(lp, breach_x - 5.5f, crown_y - 10.0f, -hz - 4.0f, breach_x + 5.5f, poi.roof_y + 3.0f, hz + 4.0f) + b_noise;
	sd = std::max(sd, -breach);

	if (sd >= cell * 1.5f) return;
	uint8_t m = CITY_CONCRETE;
	if (lp.y < 1.5f && lp.y > -2.5f) m = CITY_BROKEN_CONCRETE;
	else if (std::fabs(breach) < 2.5f) m = CITY_BROKEN_CONCRETE;
	else if (lp.y >= crown_y - 1.0f && std::fabs(lp.z) < thick - 1.9f) m = CITY_STEEL;
	n.add(sd, m);
}

void add_floating_island(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float top_y = poi.base_y + poi.size.y * 0.68f;
	// Inverted tapered craggy underside cone from base_y up to top_y.
	if (lp.y <= top_y + cell * 2.0f) {
		const float t = std::clamp((lp.y - poi.base_y) / std::max(1.0f, top_y - poi.base_y), 0.0f, 1.0f);
		const float taper = 0.14f + 0.86f * std::sqrt(t);
		const float ex = lp.x / std::max(1.0f, rx * taper);
		const float ez = lp.z / std::max(1.0f, rz * taper);
		const float r_norm = std::sqrt(ex * ex + ez * ez);
		const float crag = cell <= 2.5f ? noise3(lp.x * 0.14f, lp.y * 0.18f, lp.z * 0.14f, poi.id + 71u) * 0.18f : 0.0f;
		const float cone_sd = std::max((r_norm - (1.0f + crag)) * std::min(rx, rz) * taper,
				std::max(poi.base_y - lp.y, lp.y - top_y));
		uint8_t m = CITY_ROCK;
		if (lp.y >= top_y - 1.5f) m = (r_norm < 0.5f) ? CITY_CONCRETE : CITY_OVERGROWTH;
		else if (t < 0.45f) m = CITY_RUBBLE;
		n.add(cone_sd, m);
	}
	// 1 small ruined building stub on the floating plaza.
	const float bw = rx * 0.72f, bd = rz * 0.72f;
	add_solid_building(n, lp, -bw * 0.5f, -bd * 0.5f, bw * 0.5f, bd * 0.5f, top_y - 1.5f, poi.roof_y, poi.id + 19u, cell);
}

void add_spire(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float crown_y = poi.roof_y - 18.0f;
	const float t = std::clamp((lp.y - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f);
	const float core_r = 6.8f - 2.4f * t;

	// Main tapered octagonal/square reinforced concrete shaft.
	if (lp.y <= crown_y + cell) {
		const float shaft = box(lp, -core_r, BED, -core_r, core_r, crown_y, core_r);
		uint8_t m = CITY_CONCRETE;
		// Upper-altitude slick ice / permafrost patches for high-stake climbing.
		if (lp.y > 55.0f && noise3(lp.x * 0.12f, lp.y * 0.10f, lp.z * 0.12f, poi.id + 901u) > 0.18f)
			m = (lp.y > 75.0f) ? CITY_ICE : CITY_PERMAFROST;
		n.add(shaft, m);

		// 4 bold vertical steel exoskeleton ribs jutting out along +-X and +-Z.
		const float fin_r = core_r + 2.2f;
		n.add(box(lp, -fin_r, BED, -1.2f, fin_r, crown_y - 1.0f, 1.2f), CITY_STEEL);
		n.add(box(lp, -1.2f, BED, -fin_r, 1.2f, crown_y - 1.0f, fin_r), CITY_RUSTED_STEEL);

		// 5 cantilevered observation decks alternating directions up the spire.
		for (int k = 0; k < 5; k++) {
			const float dy = 16.0f + k * ((crown_y - 24.0f) / 4.5f);
			if (std::fabs(lp.y - dy) > 4.0f + cell) continue;
			const float side = (k & 1) ? 1.0f : -1.0f;
			const bool along_x = (k & 2) == 0;
			const float dx0 = along_x ? (side > 0 ? 0.0f : -11.5f) : -5.5f;
			const float dx1 = along_x ? (side > 0 ? 11.5f : 0.0f) : 5.5f;
			const float dz0 = along_x ? -5.5f : (side > 0 ? 0.0f : -11.5f);
			const float dz1 = along_x ? 5.5f : (side > 0 ? 11.5f : 0.0f);
			n.add(box(lp, dx0, dy - 1.8f, dz0, dx1, dy + 0.5f, dz1), CITY_STEEL);
		}
	}

	// Wide crown platform at crown_y.
	n.add(box(lp, -7.8f, crown_y - 2.2f, -7.8f, 7.8f, crown_y + 0.5f, 7.8f), CITY_CONCRETE);
	// Twin chunky antenna masts rising +18 m above the crown.
	n.add(box(lp, -5.5f, crown_y, -1.1f, -3.3f, poi.roof_y, 1.1f), CITY_RUSTED_STEEL);
	n.add(box(lp, 3.3f, crown_y, -1.1f, 5.5f, poi.roof_y, 1.1f), CITY_STEEL);
	// High crossbar linking the twin masts.
	n.add(box(lp, -5.5f, poi.roof_y - 5.5f, -0.9f, 5.5f, poi.roof_y - 3.5f, 0.9f), CITY_STEEL);
}

void add_poi(Nearest &n, const CityPOI &poi, const Vec3 &p, float cell) {
	if (p.x < poi.bmin.x - cell || p.x > poi.bmax.x + cell ||
			p.y < poi.bmin.y - cell || p.y > poi.bmax.y + cell ||
			p.z < poi.bmin.z - cell || p.z > poi.bmax.z + cell)
		return;
	const float dx = p.x - poi.center.x, dz = p.z - poi.center.z;
	const float c = std::cos(-poi.yaw), s = std::sin(-poi.yaw);
	const Vec3 lp(c * dx - s * dz, p.y, s * dx + c * dz);
	switch (poi.kind) {
		case CityPOI::ISLAND: add_island(n, poi, lp, cell); break;
		case CityPOI::SHIP: add_ship(n, poi, lp, cell); break;
		case CityPOI::WALL: add_wall(n, poi, lp, cell); break;
		case CityPOI::FLOATING_ISLAND: add_floating_island(n, poi, lp, cell); break;
		case CityPOI::SPIRE: add_spire(n, poi, lp, cell); break;
		case CityPOI::RUIN_CLUSTER: add_ruin_cluster(n, poi, lp, cell); break;
		case CityPOI::SKYLINE: {
			const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
			add_solid_building(n, lp, -hx, -hz, hx, hz, poi.base_y, poi.roof_y, poi.id, cell);
			break;
		}
	}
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
		for (int t = 0; t < 40; t++) {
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
	if (!try_place(CityPOI::SPIRE, 5, 0, turn, 0.35f, 150.0f, 185.0f, 16.0f, 18.0f, 16.0f, 18.0f,
				BED, BED, 114.0f, 134.0f, false))
		return false;

	// 2. Huge Walls (2): framing two other arcs of the outer ring.
	for (int i = 0; i < 2; i++) {
		const float ang = turn + (i == 0 ? 2.1f : 4.2f);
		if (!try_place(CityPOI::WALL, 3, 10 + i, ang, 0.35f, 150.0f, 190.0f, 62.0f, 84.0f, 10.0f, 14.0f,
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
		if (!try_place(CityPOI::SHIP, 2, 30 + i, ang, 0.75f, 88.0f, 145.0f, 38.0f, 50.0f, 12.0f, 16.0f,
					-4.0f, -4.0f, 22.0f, 28.0f, false))
			return false;
	}

	// 5. Standalone Ruined Building Clusters (2-3): mid ring.
	const int ruin_count = 2 + (int)(hash3(3, 2, 0, s) % 2);
	for (int i = 0; i < ruin_count; i++) {
		const float ang = turn + 1.6f + i * (2.0f * PI_F / ruin_count);
		if (!try_place(CityPOI::RUIN_CLUSTER, 1, 40 + i, ang, 0.9f, 88.0f, 145.0f, 20.0f, 28.0f, 20.0f, 28.0f,
					BED, BED, 38.0f, 56.0f, false))
			return false;
	}

	// 6. Floating Islands (3-4): sky layer above open channels.
	const int float_count = 3 + (int)(hash3(4, 2, 0, s) % 2);
	for (int i = 0; i < float_count; i++) {
		const float ang = turn + 0.75f + i * (2.0f * PI_F / float_count);
		if (!try_place(CityPOI::FLOATING_ISLAND, 4, 50 + i, ang, 0.55f, 82.0f, 160.0f, 20.0f, 28.0f, 20.0f, 28.0f,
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
