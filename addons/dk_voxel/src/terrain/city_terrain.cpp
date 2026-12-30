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
// Every overall size, distance and altitude in the city is this many times its first design. Details (windows,
// ribs, collars, relief, props, anything player-sized at the waterline) keep their size and repeat more often.
constexpr float WORLD_SCALE = 1.5f;
constexpr float S = WORLD_SCALE;
constexpr float BED = -14.0f; // the sea bed
constexpr float PIER_RADIUS = 14.0f, PIER_TOP = 3.5f;
constexpr float FOUNDATION_CLEAR = 35.0f; // clear water radius around (0, 0) for sea-level POIs
constexpr float SEA_GAP = 32.5f * S; // macro 2D water gap so worst-case diagonal post-scatter bounds stay >= 28 m apart
constexpr float FLOAT_GAP = 25.0f * S; // macro 3D gap so post-scatter bounds stay >= 20 m apart
constexpr float BLDG_FROM = 78.0f * S, BLDG_PITCH = 20.0f * S;
constexpr int ATTEMPTS = 64;

constexpr uint32_t SEED_LAYOUT = 101, SEED_SKY = 211, SEED_BED = 701;

// Continuous 2D macro ridge/mountain field in [0, 1]: high values form dense multi-building triangle ranges
// across the entire world, while low values leave wide navigable flooded bays and channels.
float triangle_ridge_field(float x, float z, uint32_t seed) {
	const float n0 = noise3(x / (145.0f * S), 0.3f, z / (145.0f * S), seed + SEED_SKY);
	const float n1 = noise3(x / (68.0f * S), 1.7f, z / (68.0f * S), seed + SEED_SKY + 31u);
	return std::clamp(0.49f + 0.92f * n0 + 0.38f * n1, 0.0f, 1.0f);
}

// Polynomial smooth minimum (Inigo Quilez): fuses overlapping rock/foliage lobes into cohesive formations
// and organically roots rock outcrops into cliffs and ground.
inline float smin_poly(float a, float b, float k) {
	const float h = std::max(k - std::fabs(a - b), 0.0f) / k;
	return std::min(a, b) - h * h * k * 0.25f;
}

inline bool is_foliage_mat(uint8_t m) {
	return m == CITY_FOLIAGE || m == CITY_OVERGROWTH;
}

// Smooth-fillet radius when geological rock outcrops meet a POI's underlying macro surface:
// generous on natural rock/cliff/ground, subtle on stone/concrete walls, zero on crisp metal/timber/char.
inline float macro_rock_blend_k(uint8_t m) {
	switch (m) {
		case CITY_CLIFF_ROCK:
		case CITY_ROCK:
		case CITY_RUBBLE:
		case CITY_MOSS_STONE:
		case CITY_SAND:
		case CITY_OVERGROWTH:
		case CITY_FOLIAGE:
		case CITY_SLUDGE:
		case CITY_ICE:
		case CITY_SNOW:
		case CITY_PERMAFROST:
			return 0.85f;
		case CITY_BROKEN_CONCRETE:
		case CITY_WEATHERED_STONE:
		case CITY_CONCRETE:
		case CITY_BRICK:
			return 0.45f;
		default:
			return 0.0f;
	}
}

constexpr float ROCK_GROUND_BLEND_MAX = 0.85f;

// Fixed margins matching the old near (0.5 m cell) path: cell*2, cell*1.5, cell.
constexpr float NEAR_CELL = 0.5f;
constexpr float PROBE_CELL = 2.0f; // scatter snapping probe spacing (previous layout probe)
constexpr float PROBE_NEAR_CELL = NEAR_CELL; // scatter prop seating probe spacing
constexpr float REACH_2 = NEAR_CELL * 2.0f; // 1.0 m
constexpr float REACH_15 = NEAR_CELL * 1.5f; // 0.75 m
constexpr float REACH_1 = NEAR_CELL; // 0.5 m
// Lipschitz constants used to turn a field value into a conservative distance lower bound.
// noise3's gradient is bounded empirically below ~3; these include the coordinate scale and displacement amplitude.
constexpr float LB_ROOF = 5.0f; // building roof shear + 3D crumble noise
constexpr float LB_WALL_BREACH = 3.0f; // wall breach noise (amp 3*S at 0.16/S m^-1)
constexpr float LB_CRAG = 3.0f; // skyline footing crag noise
constexpr float LB_ISLAND = 5.0f; // island radial crag + taper
constexpr float LB_FLOAT = 4.0f; // floating island radial crag + sqrt taper (cusp fallback)
constexpr float LB_PROP = 4.0f; // prop shape + noise displacement
constexpr float LB_BED = 1.3f; // sea bed noise (grad 1 + 3.2/9)
// noise3's gradient components are in [-127.5, 127.5] and its corner dot products are bounded by
// 3*127.5/110 = 3.477 before convex interpolation, so |noise3| <= 3.5 everywhere.
constexpr float NOISE_BOUND = 3.5f;
constexpr float BED_TOP_Y = BED + NOISE_BOUND; // highest possible sea bed zero crossing
constexpr float LOW_MARGIN = 1.0f;
constexpr float SOLID_BELOW_Y = BED - NOISE_BOUND - LOW_MARGIN; // provably solid below this
constexpr float FEATURE_MARGIN = 8.0f; // clearance above the highest layout feature bound
// Highest possible skyline roof_y + compute_poi_bounds y pad: 14 + 56*t^1.15*peak_scale + 11*peak_scale
// <= 81 pre-snap at t = peak_scale = 1, snap <= 81*S + 0.5, plus y_pad_hi = 2.5*S.
constexpr float SKYLINE_TOP_Y = 81.0f * S + 0.5f + 2.5f * S;
// Smooth union can move a zero level further than k/4 metres through a non-metric ellipse field; subtract the full k.
constexpr float SMOOTH_BOUND_PENALTY = 1.0f;

// Lower bound on |distance| to a zero set from a continuous L-Lipschitz field value, allowing a cumulative jump `jump`.
inline float lbd(float d, float L = 1.0f, float jump = 0.0f) {
	const float a = std::fabs(d) - jump;
	return a > 0.0f ? a / L : 0.0f;
}

inline float aabb_dist(const Vec3 &p, const Vec3 &mn, const Vec3 &mx) {
	const float dx = std::max(0.0f, std::max(mn.x - p.x, p.x - mx.x));
	const float dy = std::max(0.0f, std::max(mn.y - p.y, p.y - mx.y));
	const float dz = std::max(0.0f, std::max(mn.z - p.z, p.z - mx.z));
	return std::sqrt(dx * dx + dy * dy + dz * dz);
}

inline float aabb_dist2(const Vec3 &p, const Vec3 &mn, const Vec3 &mx) {
	const float dx = std::max(0.0f, std::max(mn.x - p.x, p.x - mx.x));
	const float dy = std::max(0.0f, std::max(mn.y - p.y, p.y - mx.y));
	const float dz = std::max(0.0f, std::max(mn.z - p.z, p.z - mx.z));
	return dx * dx + dy * dy + dz * dz;
}

// The solid nearest to a point, as it is built up, plus a conservative lower bound on the distance from the
// sample point to this partial field's zero set.
struct Nearest {
	float sd = 1e9f;
	uint8_t m = CITY_RUBBLE;
	float bd = 1e9f;
	void add_b(float d, uint8_t material, float bound) {
		if (d < sd) sd = d, m = material;
		if (bound < bd) bd = bound > 0.0f ? bound : 0.0f;
	}
	// Exact 1-Lipschitz primitives (boxes, cylinders, max/min combinations of boxes): |d| is a valid lower bound.
	void add(float d, uint8_t material) { add_b(d, material, std::fabs(d)); }
	void add_bound(float bound) {
		if (bound < bd) bd = bound > 0.0f ? bound : 0.0f;
	}
	void add_smooth(float d, uint8_t material, float k, float bound = -1.0f) {
		if (bound < 0.0f) bound = std::fabs(d);
		if (k <= 0.01f) {
			add_b(d, material, bound);
			return;
		}
		if (d < sd) m = material;
		const bool empty = sd > 1e8f;
		sd = smin_poly(sd, d, k);
		if (empty) {
			if (bound < bd) bd = bound > 0.0f ? bound : 0.0f;
		} else {
			const float b = std::min(bd, bound) - k * SMOOTH_BOUND_PENALTY;
			bd = b > 0.0f ? b : 0.0f;
		}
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
	if (poi.kind == CityPOI::SPIRE) pad = 4.0f * S;
	else if (poi.kind == CityPOI::SKYLINE) pad = std::max(10.0f * S, std::max(0.0f, poi.roof_y) * 0.28f + 3.0f * S);
	else if (poi.kind == CityPOI::WALL || poi.kind == CityPOI::ISLAND || poi.kind == CityPOI::FLOATING_ISLAND) pad = 3.0f * S;
	else if (poi.kind == CityPOI::SHIP || poi.kind == CityPOI::RUIN_CLUSTER) pad = 2.5f * S;
	const float hx = poi.size.x * 0.5f + pad, hz = poi.size.z * 0.5f + pad;
	const float rx = c * hx + s * hz;
	const float rz = s * hx + c * hz;
	const float y_pad_lo = (poi.kind == CityPOI::SHIP) ? 4.0f * S : 0.0f;
	const float y_pad_hi = ((poi.kind == CityPOI::SHIP) ? 3.5f : ((poi.kind == CityPOI::WALL) ? 8.0f : 2.5f)) * S;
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
		uint32_t id, float max_tilt_rad = 0.34f, bool lean_inward = false) {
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
	const float shell_lo = box(bp, x0, y0, z0, x1, step_y, z1);
	const float shell_hi = roof > step_y + 1.0f
			? box(bp, x0 + inset, step_y - 0.5f, z0 + inset, x1 - inset, roof, z1 - inset)
			: 1e9f;
	const float shell_noroot = std::min(shell_lo, shell_hi);
	float shell_sd = shell_noroot;

	// Diagonal broken shear + 3D noise crumbling on upper roofline.
	float roof_cut = -1e9f;
	const bool roof_region = bp.y > roof - 7.5f;
	if (roof_region) {
		const float shear = ((id & 8u) ? 1.0f : -1.0f) * (bp.x - cx) * 0.20f;
		const float brk = (noise3(bp.x * 0.16f, bp.y * 0.16f, bp.z * 0.16f, id + 307u) - 0.22f) * 4.0f;
		roof_cut = bp.y - (roof + shear - std::max(0.0f, brk));
		shell_sd = std::max(shell_sd, roof_cut);
	}

	const int style = (int)(id % 4u);
	const uint8_t base_m = style == 0 ? CITY_CONCRETE
			: (style == 1 ? CITY_BRICK : (style == 2 ? CITY_WEATHERED_STONE : CITY_STEEL));
	const uint8_t pier_m = style == 0 ? CITY_STEEL
			: (style == 1 ? CITY_WEATHERED_STONE : CITY_RUSTED_STEEL);

	// Deep ~2.0 m 3D waffle-grid facade: solid CHAR inner core + carved outer structural grid.
	const float depth = std::min(2.0f, std::min(w, d) * 0.24f);
	const float core_lo = box(bp, x0 + depth, y0, z0 + depth, x1 - depth, step_y, z1 - depth);
	float core_noroot = core_lo;
	const float ui = inset + depth;
	if (roof > step_y + 1.0f && x1 - ui > x0 + ui + 1.0f && z1 - ui > z0 + ui + 1.0f) {
		core_noroot = std::min(core_noroot, box(bp, x0 + ui, step_y - 0.5f, z0 + ui, x1 - ui, roof - 1.0f, z1 - ui));
	}
	float core_sd = core_noroot;
	if (roof_region) core_sd = std::max(core_sd, roof_cut);

	const bool in_upper = bp.y > step_y && roof > step_y + 1.0f;
	const float cx0 = in_upper ? x0 + inset : x0;
	const float cx1 = in_upper ? x1 - inset : x1;
	const float cz0 = in_upper ? z0 + inset : z0;
	const float cz1 = in_upper ? z1 - inset : z1;

	// Window grid geometry (evaluated unconditionally for the conservative distance bound).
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
	const float win_lo = std::max(y0 + 2.5f, 1.8f);
	const float win_hi = roof - 2.2f;

	// Conservative lower bound for this building's zero set: each field piece's zero level is covered by the
	// shell/core boxes (exact 1-Lipschitz), the cavity grid and roof noise contours, or the discontinuity planes
	// where the piecewise conditions switch. Inner terms are only needed inside the outer box, where the solid lives.
	float bb = shell_noroot >= 0.0f ? std::max(0.0f, shell_noroot - 0.36f) : -shell_noroot; // overgrowth drapes 0.36 m outside
	if (shell_noroot < 0.0f) {
		float inner = std::fabs(core_noroot);
		inner = std::min(inner, lbd(roof_cut, LB_ROOF));
		inner = std::min(inner, std::fabs(bp.y - (roof - 7.5f)));
		inner = std::min(inner, std::fabs(bp.y - win_lo));
		inner = std::min(inner, std::fabs(bp.y - win_hi));
		inner = std::min(inner, std::min(fy, 4.4f - fy));
		inner = std::min(inner, lbd(cav, 1.0f));
		bb = std::min(bb, inner);
	}

	// Overgrowth curtains add shell_sd - 0.36 inside a band of shell_sd and a noise/y gate. Cover the curtain's
	// own zero contour, the band edges, and (when the curtain can be solid) its noise-threshold and y>2.2 boundaries.
	bb = std::min(bb, std::min(std::fabs(shell_noroot - 0.36f), lbd(roof_cut - 0.36f, LB_ROOF)));
	bb = std::min(bb, std::min(std::fabs(shell_noroot + 1.2f), lbd(roof_cut + 1.2f, LB_ROOF)));
	if (shell_noroot < 0.36f) bb = std::min(bb, std::fabs(bp.y - (roof - 7.5f)));
	if (shell_sd < 0.36f && shell_sd > -1.2f) {
		bb = std::min(bb, std::fabs(bp.y - 2.2f));
		if (bp.y > 2.2f) {
			const float top_bias = std::clamp((bp.y - (roof - 16.0f)) / 16.0f, 0.0f, 1.0f);
			const float drape_val = noise3(bp.x * 0.22f, bp.y * 0.045f, bp.z * 0.22f, id + 613u) + top_bias * 0.42f;
			bb = std::min(bb, lbd(drape_val - 0.56f, 1.2f));
		}
	}

	if (shell_sd >= REACH_2 + 0.6f) {
		n.add_b(shell_sd, base_m, bb);
		return;
	}

	// Physical 3D cascading overgrowth curtains draping down from roofline and ledges.
	if (bp.y > 2.2f && shell_sd < 1.0f && shell_sd > -1.2f) {
		const float top_bias = std::clamp((bp.y - (roof - 16.0f)) / 16.0f, 0.0f, 1.0f);
		const float drape = noise3(bp.x * 0.22f, bp.y * 0.045f, bp.z * 0.22f, id + 613u) + top_bias * 0.42f;
		if (drape > 0.56f) {
			n.add_b(shell_sd - 0.36f, (drape > 0.74f) ? CITY_FOLIAGE : CITY_OVERGROWTH, std::max(0.0f, bb - 0.5f));
		}
	}

	float carved_shell = shell_sd;
	if (bp.y > win_lo && bp.y < win_hi) {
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

	if (core_sd < carved_shell) n.add_b(core_sd, CITY_CHAR, bb);
	else n.add_b(carved_shell, shell_m, bb);
}

void add_island(Nearest &n, const CityPOI &poi, const Vec3 &lp) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float min_r = std::min(rx, rz);
	const float plaza_y = (4.5f + (float)(poi.id % 4)) * S;
	// Stratified 3-tier rocky seawall plinth rising from seabed to stepped terraces.
	const float t = std::clamp((lp.y - BED) / (plaza_y - BED), 0.0f, 1.0f);
	// Stepped geological ledges instead of a smooth cone.
	const float step_t = std::floor(t * 4.0f) * 0.25f;
	const float taper = 1.0f - 0.16f * t - 0.10f * step_t;
	const float ex = lp.x / std::max(1.0f, rx * taper);
	const float ez = lp.z / std::max(1.0f, rz * taper);
	const float r_norm = std::sqrt(ex * ex + ez * ez);
	const float crag = noise3(lp.x * 0.12f, lp.y * 0.16f, lp.z * 0.12f, poi.id + 13u) * 0.15f;
	const float radial_sd = (r_norm - (1.0f + crag)) * min_r * taper;
	// Raised inner plaza terrace stepping up 1.5 m above outer shore rim.
	const float local_top = (r_norm < 0.72f) ? plaza_y : (plaza_y - 1.8f * S);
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
	float mound_bound;
	const float outer = box(lp, -(1.3f * rx + 1.0f), BED - 1.0f, -(1.3f * rz + 1.0f), 1.3f * rx + 1.0f,
			plaza_y + 1.0f, 1.3f * rz + 1.0f);
	if (outer > 0.0f) {
		mound_bound = outer;
	} else {
		mound_bound = lbd(radial_sd, LB_ISLAND);
		mound_bound = std::min(mound_bound, std::fabs(lp.y - local_top));
		mound_bound = std::min(mound_bound, 0.85f * std::fabs(r_norm - 0.72f) * min_r * taper);
		for (int k = 1; k <= 4; k++)
			mound_bound = std::min(mound_bound, std::fabs(lp.y - (BED + k * 0.25f * (plaza_y - BED))));
	}
	n.add_b(mound_sd, m, mound_bound);
	// Chunky timber dock jutting into the water on +X with pilings descending to seabed.
	n.add(box(lp, rx * 0.52f, 0.4f, -2.4f, rx + 2.6f, 2.0f, 2.4f), CITY_TIMBER);
	// Waterline rubber fender pockets on the outer dock sides.
	n.add(box(lp, rx + 1.1f, 0.2f, 2.2f, rx + 2.5f, 2.6f, 2.95f), CITY_RUBBER);
	n.add(box(lp, rx + 1.1f, 0.2f, -2.95f, rx + 2.5f, 2.6f, -2.2f), CITY_RUBBER);
	for (int p = 0; p < 2; p++) {
		const float px = rx * 0.72f + p * 3.8f;
		n.add(box(lp, px - 0.65f, BED, -2.3f, px + 0.65f, 2.6f, -1.1f), CITY_TIMBER);
		n.add(box(lp, px - 0.65f, BED, 1.1f, px + 0.65f, 2.6f, 2.3f), CITY_TIMBER);
	}
	// Weathered concrete seawall quay blocks flanking the dock landing.
	n.add(box(lp, rx * 0.35f, 0.0f, -5.2f * S, rx * 0.75f, plaza_y + 0.8f, -2.8f), CITY_WEATHERED_STONE);
	n.add(box(lp, rx * 0.35f, 0.0f, 2.8f, rx * 0.75f, plaza_y + 0.6f, 5.0f * S), CITY_BROKEN_CONCRETE);
	// 2-3 detailed tilted/upright solid ruined buildings rising out of the island plaza.
	const int bcount = 2 + (int)((poi.id >> 3) % 2);
	for (int i = 0; i < bcount; i++) {
		const uint32_t bh = hash3(i, 11, (int)poi.id, 503u);
		const float bw = (7.5f + (float)(bh % 5)) * S, bd = (7.5f + (float)((bh >> 4) % 5)) * S;
		const float ox = (i == 0) ? -rx * 0.25f : ((i == 1) ? rx * 0.22f : -rx * 0.08f);
		const float oz = (i == 0) ? -rz * 0.22f : ((i == 1) ? rz * 0.20f : rz * 0.26f);
		const float bx = ox - bw * 0.5f, bz = oz - bd * 0.5f;
		const float broof = (i == 0) ? poi.roof_y
				: std::min(poi.roof_y - 2.5f * S, plaza_y + (8.5f + (float)((bh >> 8) % 8)) * S);
		add_solid_building(n, lp, bx, bz, bx + bw, bz + bd, plaza_y - 2.5f * S, broof, bh,
				i == 0 ? 0.24f : 0.36f, i > 0);
	}
}

void add_ruin_cluster(Nearest &n, const CityPOI &poi, const Vec3 &lp) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	// Submerged rubble & moss-stone reef linking the cluster.
	const float reef = box(lp, -rx, BED, -rz, rx, 1.8f, rz);
	n.add(reef, lp.y > 0.2f ? CITY_MOSS_STONE : CITY_RUBBLE);
	// Main central ruined monolith + 2 leaning flanking towers that lean inward into varied voxel triangles.
	const float mw = rx * 1.1f, md = rz * 1.1f;
	add_solid_building(n, lp, -mw * 0.5f, -md * 0.5f, mw * 0.5f, md * 0.5f, BED, poi.roof_y, poi.id, 0.22f, false);
	const uint32_t h1 = hash3(1, 7, (int)poi.id, 509u);
	add_solid_building(n, lp, -rx + 0.5f * S, -rz + 0.5f * S, -rx + 10.5f * S, -rz + 10.5f * S, BED, poi.roof_y * 0.72f, h1 | 1u, 0.42f, true);
	const uint32_t h2 = hash3(2, 7, (int)poi.id, 509u);
	add_solid_building(n, lp, rx - 10.5f * S, rz - 10.5f * S, rx - 0.5f * S, rz - 0.5f * S, BED, poi.roof_y * 0.58f, h2 | 2u, 0.42f, true);
}

void add_ship(Nearest &n, const CityPOI &poi, const Vec3 &lp) {
	// Apply subtle deterministic roll & pitch so the freighter lists in the sea.
	const float roll = (((poi.id & 1) ? 1.0f : -1.0f) * (0.09f + 0.08f * unit(poi.id >> 8)));
	const float pitch = (((poi.id & 2) ? 1.0f : -1.0f) * (0.04f + 0.05f * unit(poi.id >> 16)));
	const float cr = std::cos(roll), sr = std::sin(roll);
	const float cp = std::cos(pitch), sp = std::sin(pitch);
	const float cy = lp.y - 6.0f * S;
	const float rx_x = cp * lp.x - sp * cy;
	const float ry_1 = sp * lp.x + cp * cy;
	const Vec3 sp_p(rx_x, cr * ry_1 - sr * lp.z + 6.0f * S, sr * ry_1 + cr * lp.z);

	const float hl = poi.size.x * 0.5f, hb = poi.size.z * 0.5f;
	const float deck_y = (9.5f + (float)(poi.id % 3)) * S;
	// Tapered bow half-beam for lx > 0.15 * hl.
	const float bow_t = std::clamp((sp_p.x - hl * 0.15f) / (hl * 0.85f), 0.0f, 1.0f);
	const float beam_here = std::max(1.2f, hb * (1.0f - 0.85f * bow_t * bow_t));
	const float hull_main = box(sp_p, -hl, poi.base_y, -beam_here, hl, deck_y, beam_here);
	const float hull_fore = box(sp_p, hl * 0.45f, deck_y - 0.5f, -beam_here, hl, deck_y + 2.2f * S, beam_here);
	float hull = hull_main;
	// Raised bow forecastle deck.
	if (sp_p.x > hl * 0.42f) hull = std::min(hull, hull_fore);
	// Horizontal hull strake/rib relief & 2 shallow recessed midship cargo holds.
	const float fy = std::fabs(sp_p.y - std::round(sp_p.y / 2.6f) * 2.6f);
	const float hull_strake = box(sp_p, -hl, sp_p.y - 0.4f, -(beam_here + 0.45f), hl, sp_p.y + 0.4f, beam_here + 0.45f);
	if (fy < 0.45f && sp_p.y < deck_y - 0.8f && sp_p.y > poi.base_y + 1.0f) hull = std::min(hull, hull_strake);
	// 2 shallow recessed cargo hold wells along midship (hull stays solid below deck_y - 2.0).
	const float h1 = box(sp_p, -hl * 0.22f, deck_y - 2.0f * S, -(hb * 0.58f), hl * 0.08f, deck_y + 1.2f, hb * 0.58f);
	const float h2 = box(sp_p, hl * 0.16f, deck_y - 2.0f * S, -(hb * 0.52f), hl * 0.38f, deck_y + 1.2f, hb * 0.52f);
	hull = std::max(hull, -std::min(h1, h2));
	uint8_t hm = CITY_RUSTED_STEEL;
	if (sp_p.y >= deck_y - 1.1f) hm = CITY_TIMBER;
	else if (sp_p.y < 1.8f && sp_p.y > -2.0f) hm = CITY_SLUDGE;
	else if (sp_p.y > deck_y - 3.2f) hm = CITY_STEEL;
	float hull_bound = lbd(hull_main, 1.5f);
	hull_bound = std::min(hull_bound, lbd(hull_fore, 1.5f));
	hull_bound = std::min(hull_bound, std::fabs(sp_p.x - hl * 0.42f));
	hull_bound = std::min(hull_bound, lbd(hull_strake, 1.5f));
	hull_bound = std::min(hull_bound, std::fabs(fy - 0.45f));
	hull_bound = std::min(hull_bound, std::fabs(sp_p.y - (deck_y - 0.8f)));
	hull_bound = std::min(hull_bound, std::fabs(sp_p.y - (poi.base_y + 1.0f)));
	hull_bound = std::min(hull_bound, std::fabs(h1));
	hull_bound = std::min(hull_bound, std::fabs(h2));
	n.add_b(hull, hm, hull_bound);
	// Waterline rubber fender pads hugging both hull flanks.
	for (int side = -1; side <= 1; side += 2) {
		const float z0 = side > 0 ? hb - 0.2f : -(hb + 1.2f);
		const float z1 = side > 0 ? hb + 1.2f : -(hb - 0.2f);
		n.add(box(sp_p, -hl * 0.15f, 0.2f, z0, hl * 0.15f, 2.8f, z1), CITY_RUBBER);
	}
	// Chunky perimeter gunwales & cargo hold coaming rims.
	const float rim_plane = std::min(std::fabs(sp_p.y - (deck_y - REACH_1)), std::fabs(sp_p.y - (deck_y + 2.5f)));
	if (sp_p.y >= deck_y - REACH_1 && sp_p.y <= deck_y + 2.5f) {
		const float rim_out = box(sp_p, -hl, deck_y - 0.2f, -beam_here, hl, deck_y + 1.6f, beam_here);
		const float rim_in = box(sp_p, -hl + 1.6f, deck_y - 0.5f, -(beam_here - 1.6f), hl - 2.5f, deck_y + 2.5f, beam_here - 1.6f);
		const float rim = std::max(rim_out, -rim_in);
		n.add_b(rim, CITY_STEEL, std::min(lbd(rim, 1.5f), rim_plane));
		const float c1_out = box(sp_p, -hl * 0.22f - 0.8f, deck_y - 0.2f, -(hb * 0.58f + 0.8f), hl * 0.08f + 0.8f, deck_y + 1.0f, hb * 0.58f + 0.8f);
		const float c1_in = box(sp_p, -hl * 0.22f, deck_y - 0.5f, -(hb * 0.58f), hl * 0.08f, deck_y + 1.5f, hb * 0.58f);
		const float c1 = std::max(c1_out, -c1_in);
		n.add_b(c1, CITY_RUSTED_STEEL, std::min(lbd(c1, 1.5f), rim_plane));
	} else {
		n.add_bound(rim_plane);
	}
	// Multi-tier aft bridge superstructure with overhanging wings, recessed 3D window band, and smokestack.
	const float bx0 = -hl * 0.88f, bx1 = -hl * 0.30f;
	const float bz = hb * 0.78f;
	const float bridge_top = poi.roof_y - 1.5f * S;
	const float bridge_mid = deck_y + (bridge_top - deck_y) * 0.55f;
	// Lower deckhouse tier.
	const float b_lo = box(sp_p, bx0, deck_y - 0.5f, -bz, bx1, bridge_mid, bz);
	n.add(b_lo, CITY_STEEL);
	// Upper wheelhouse tier with overhanging bridge wings & 1.2 m recessed 3D window band.
	const float wing_z = bz + 1.4f * S;
	const float b_hi_shell = box(sp_p, bx0 + 1.2f * S, bridge_mid - 0.4f, -wing_z, bx1 + 0.6f * S, bridge_top, wing_z);
	const float b_hi_core = box(sp_p, bx0 + 1.2f * S + 1.2f, bridge_mid - 0.4f, -(wing_z - 1.2f), bx1 + 0.6f * S - 1.2f, bridge_top - 0.8f, wing_z - 1.2f);
	const float win_cut = box(sp_p, bx0 + 0.5f, bridge_top - 3.2f, -(wing_z + 0.5f), bx1 + 0.6f * S + 0.6f, bridge_top - 1.2f, wing_z + 0.5f);
	const float b_hi_carved = std::max(b_hi_shell, -win_cut);
	const float b_hi_bound = std::min(std::fabs(b_hi_shell), std::min(std::fabs(b_hi_core), std::fabs(win_cut)));
	if (b_hi_core < b_hi_carved) n.add_b(b_hi_core, CITY_CHAR, b_hi_bound);
	else n.add_b(b_hi_carved, CITY_STEEL, b_hi_bound);
	// Chunky cylindrical smokestack behind wheelhouse + radar mast.
	const float sx = bx0 + 2.4f * S;
	const float stack_r = std::sqrt((sp_p.x - sx) * (sp_p.x - sx) + sp_p.z * sp_p.z) - 1.7f * S;
	const float stack_y = std::max(bridge_mid - sp_p.y, sp_p.y - (bridge_top + 3.2f * S));
	const float stack_sd = std::sqrt(std::max(stack_r, 0.0f) * std::max(stack_r, 0.0f) + std::max(stack_y, 0.0f) * std::max(stack_y, 0.0f)) +
			std::min(std::max(stack_r, stack_y), 0.0f);
	n.add(stack_sd, sp_p.y > bridge_top + 2.0f * S ? CITY_CHAR : CITY_RUSTED_STEEL);
	// Stepped foremast + cross-yard + angled crane boom near bow.
	const float fx = hl * 0.32f;
	n.add(box(sp_p, fx - 1.1f * S, deck_y - 0.5f, -1.1f * S, fx + 1.1f * S, deck_y + 10.0f * S, 1.1f * S), CITY_RUSTED_STEEL);
	n.add(box(sp_p, fx - 0.8f * S, deck_y + 6.5f * S, -4.2f * S, fx + 0.8f * S, deck_y + 7.9f * S, 4.2f * S), CITY_STEEL);
}

void add_wall(Nearest &n, const CityPOI &poi, const Vec3 &lp) {
	const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
	const float crown_y = poi.roof_y - 2.0f;
	const float h_frac = std::clamp((lp.y - BED) / (crown_y - BED), 0.0f, 1.0f);
	const float thick = hz * (1.0f - 0.16f * h_frac);
	const float wall_base = box(lp, -hx, BED, -thick, hx, crown_y, thick);
	float sd = wall_base;

	// Recessed vertical arched wall bays (1.8 m deep) between buttress ribs on both faces.
	const float rib_period = 15.0f;
	const float rib_x = std::fabs(lp.x - std::round(lp.x / rib_period) * rib_period);
	const float bay_half_w = 4.6f;
	const float bay_dx = std::fabs(rib_x - rib_period * 0.5f);
	// Arch taper at top of bay.
	const float arch_y = crown_y - 9.5f;
	const float arch_narrow = lp.y > arch_y ? (lp.y - arch_y) * 0.85f : 0.0f;
	const float eff_w = std::max(0.5f, bay_half_w - arch_narrow);
	const float bay_depth = std::min(1.8f, thick * 0.30f);
	const float bay_x_sd = bay_dx - eff_w;
	const float bay_y_sd = std::max(4.5f - lp.y, lp.y - (crown_y - 5.2f));
	const float bay_z_sd = (thick - bay_depth) - std::fabs(lp.z);
	const float bay_carve = std::max(bay_x_sd, std::max(bay_y_sd, bay_z_sd));
	const bool in_bay = std::fabs(lp.x) < hx - 3.5f && lp.y > 4.0f && lp.y < crown_y - 5.0f;
	if (in_bay && bay_dx < eff_w + 2.0f) {
		sd = std::max(sd, -bay_carve);
		if (bay_dx < eff_w - 0.3f && lp.y > 4.8f && lp.y < crown_y - 5.4f) {
			const float bcx = (std::round(lp.x / rib_period - 0.5f) + 0.5f) * rib_period;
			const float pane_z = thick - bay_depth - 0.15f;
			const float pane = box(Vec3(lp.x - bcx, lp.y, std::fabs(lp.z) - pane_z), -(eff_w - 0.4f), 4.6f, -0.3f,
					eff_w - 0.4f, crown_y - 5.4f, 0.3f);
			n.add(pane, CITY_GLASS);
		}
	}

	// Vertical buttress ribs every 15 m on both faces.
	const float butt = box(Vec3(rib_x, lp.y, lp.z), -2.1f, BED, -(thick + 2.6f), 2.1f, crown_y - 1.2f, thick + 2.6f);
	const bool in_butt = std::fabs(lp.x) < hx - 3.0f && rib_x < 2.4f;
	if (in_butt) sd = std::min(sd, butt);

	// Protruding mid-height maintenance walkway ledge & conduit rib along both faces.
	const float walk_y = crown_y * 0.52f;
	const float walk_box = box(lp, -hx + 1.0f, walk_y - 0.8f, -(thick + 1.7f), hx - 1.0f, walk_y + 0.7f, thick + 1.7f);
	const bool in_walk = std::fabs(lp.y - walk_y) < 3.0f;
	if (in_walk) sd = std::min(sd, walk_box);

	// Crenellated battlement parapets along both top edges.
	const float p1 = box(lp, -hx, crown_y - 0.3f, -thick, hx, poi.roof_y, -thick + 1.8f);
	const float p2 = box(lp, -hx, crown_y - 0.3f, thick - 1.8f, hx, poi.roof_y, thick);
	const float merlon = std::fmod(std::fabs(lp.x + hx), 7.0f);
	const float merlon_edge = std::min(merlon, std::min(std::fabs(merlon - 4.2f), 7.0f - merlon));
	const bool in_merlon = lp.y >= crown_y - 0.5f && lp.y <= poi.roof_y + REACH_1 && merlon < 4.2f;
	if (in_merlon) sd = std::min(sd, std::min(p1, p2));

	// 2 protruding fortified gatehouse / watchtower bastions rising above crown_y.
	const float breach_side = (poi.id & 1u) ? 1.0f : -1.0f;
	const float bastion_xs[2] = {-breach_side * hx * 0.44f, breach_side * hx * 0.10f};
	bool in_bastion = false;
	float bast_bound = 1e9f;
	for (int b = 0; b < 2; b++) {
		const float bx = bastion_xs[b];
		const float b_top = poi.roof_y + 6.0f * S;
		const float bast = box(lp, bx - 4.8f * S, crown_y - 8.0f * S, -(thick + 2.4f * S), bx + 4.8f * S, b_top, thick + 2.4f * S);
		bast_bound = std::min(bast_bound, std::min(lbd(bast, 1.1f), std::fabs(std::fabs(lp.x - bx) - 7.0f * S)));
		if (std::fabs(lp.x - bx) < 7.0f * S) {
			if (bast < sd) {
				sd = bast;
				in_bastion = true;
			}
		}
	}

	// Jagged battle breach notched into the upper wall (kept away from bastions & center).
	const float breach_x = breach_side * hx * 0.52f;
	const float b_noise = noise3(lp.x * 0.16f / S, lp.y * 0.16f / S, lp.z * 0.16f / S, poi.id + 401u) * 3.0f * S;
	const float breach = box(lp, breach_x - 5.5f * S, crown_y - 10.5f * S, -hz - 4.0f * S, breach_x + 5.5f * S,
			poi.roof_y + 3.0f * S, hz + 4.0f * S) + b_noise;
	sd = std::max(sd, -breach);

	uint8_t m = in_bastion ? CITY_WEATHERED_STONE : CITY_CONCRETE;
	if (lp.y < 2.0f && lp.y > -2.5f) m = CITY_MOSS_STONE;
	else if (std::fabs(breach) < 2.5f) m = CITY_BROKEN_CONCRETE; // a broken edge: detail
	else if (std::fabs(lp.y - walk_y) < 1.1f && std::fabs(lp.z) > thick - 0.2f) m = CITY_STEEL;
	else if (lp.y >= crown_y - 1.0f && std::fabs(lp.z) < thick - 1.9f && !in_bastion) m = CITY_STEEL;
	else if (lp.y > crown_y - 12.0f * S && noise3(lp.x * 0.14f, lp.y * 0.05f, lp.z * 0.14f, poi.id + 77u) > 0.32f)
		m = CITY_OVERGROWTH;

	float wall_bound;
	const float outer = box(lp, -hx - 1.0f, BED - 1.0f, -(hz + 5.0f), hx + 1.0f, poi.roof_y + 6.0f * S + 1.0f, hz + 5.0f);
	if (outer > 0.0f) {
		wall_bound = outer;
	} else {
		wall_bound = std::min(lbd(wall_base, 1.1f), lbd(bay_carve, 1.5f));
		wall_bound = std::min(wall_bound, std::fabs(std::fabs(lp.x) - (hx - 3.5f)));
		wall_bound = std::min(wall_bound, std::fabs(lp.y - 4.0f));
		wall_bound = std::min(wall_bound, std::fabs(lp.y - (crown_y - 5.0f)));
		wall_bound = std::min(wall_bound, std::fabs(bay_dx - (eff_w + 2.0f)) / 1.5f);
		wall_bound = std::min(wall_bound, lbd(butt, 1.1f));
		wall_bound = std::min(wall_bound, std::fabs(std::fabs(lp.x) - (hx - 3.0f)));
		wall_bound = std::min(wall_bound, std::fabs(rib_x - 2.4f));
		wall_bound = std::min(wall_bound, lbd(walk_box, 1.1f));
		wall_bound = std::min(wall_bound, std::fabs(std::fabs(lp.y - walk_y) - 3.0f));
		wall_bound = std::min(wall_bound, std::min(std::fabs(p1), std::fabs(p2)));
		wall_bound = std::min(wall_bound, std::fabs(lp.y - (crown_y - 0.5f)));
		wall_bound = std::min(wall_bound, std::fabs(lp.y - (poi.roof_y + REACH_1)));
		wall_bound = std::min(wall_bound, merlon_edge);
		wall_bound = std::min(wall_bound, bast_bound);
		wall_bound = std::min(wall_bound, lbd(breach, LB_WALL_BREACH));
		wall_bound = std::min(wall_bound, std::fabs(lp.y - 4.8f));
		wall_bound = std::min(wall_bound, std::fabs(lp.y - (crown_y - 5.4f)));
		wall_bound = std::min(wall_bound, std::fabs(bay_dx - (eff_w - 0.3f)) / 1.5f);
	}
	n.add_b(sd, m, wall_bound);
}

void add_floating_island(Nearest &n, const CityPOI &poi, const Vec3 &lp) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float min_r = std::min(rx, rz);
	const float top_y = poi.base_y + poi.size.y * 0.68f;
	const float H = std::max(1.0f, top_y - poi.base_y);
	// Stratified inverted craggy underside with stepped geological rock ledges.
	const float t = std::clamp((lp.y - poi.base_y) / H, 0.0f, 1.0f);
	const float strata = std::floor(t * 4.5f) / 4.5f;
	const float taper = 0.14f + 0.56f * std::sqrt(t) + 0.30f * std::sqrt(strata);
	const float ex = lp.x / std::max(1.0f, rx * taper);
	const float ez = lp.z / std::max(1.0f, rz * taper);
	const float r_norm = std::sqrt(ex * ex + ez * ez);
	const float crag = noise3(lp.x * 0.15f, lp.y * 0.20f, lp.z * 0.15f, poi.id + 71u) * 0.20f;
	const float radial_sd = (r_norm - (1.0f + crag)) * min_r * taper;
	const float cone_sd = std::max(radial_sd, std::max(poi.base_y - lp.y, lp.y - top_y));
	uint8_t m = CITY_CLIFF_ROCK;
	if (lp.y >= top_y - 1.5f) {
		if (r_norm < 0.45f) m = CITY_WEATHERED_STONE;
		else m = (r_norm < 0.78f) ? CITY_OVERGROWTH : CITY_FOLIAGE;
	} else if (t < 0.40f) {
		m = CITY_RUBBLE;
	} else if (crag > 0.03f) {
		m = CITY_ROCK;
	}
	float cone_bound;
	const float outer = box(lp, -(1.25f * rx + 1.0f), poi.base_y - 1.0f, -(1.25f * rz + 1.0f), 1.25f * rx + 1.0f,
			top_y + 1.0f, 1.25f * rz + 1.0f);
	if (outer > 0.0f) {
		cone_bound = outer;
	} else {
		if (t < 0.02f) {
			// Near the square-root cusp the field's vertical slope is unbounded; inside the tiny cusp footprint the
			// cusp surface itself lives, so no positive distance can be proven there.
			cone_bound = r_norm <= 2.5f ? 0.0f : lbd(radial_sd, LB_FLOAT);
		} else {
			const float crag_grad = min_r * 0.19f;
			const float taper_grad = min_r * 1.25f * 0.28f / (std::sqrt(t) * H);
			const float L = 1.0f + crag_grad + taper_grad;
			cone_bound = lbd(radial_sd, L);
		}
		cone_bound = std::min(cone_bound, std::fabs(lp.y - poi.base_y));
		cone_bound = std::min(cone_bound, std::fabs(lp.y - top_y));
		for (int k = 1; k <= 4; k++)
			cone_bound = std::min(cone_bound, std::fabs(lp.y - (poi.base_y + (k / 4.5f) * H)));
	}
	n.add_b(cone_sd, m, cone_bound);
	// Broken overhanging concrete highway / plaza deck slab with raised jersey barriers on top.
	const float deck = box(lp, -rx * 0.88f, top_y - 1.2f, -3.6f, rx * 0.88f, top_y + 0.4f, 3.6f);
	n.add(deck, CITY_CONCRETE);
	n.add(box(lp, -rx * 0.85f, top_y + 0.1f, -3.6f, rx * 0.85f, top_y + 1.4f, -2.5f), CITY_BROKEN_CONCRETE);
	n.add(box(lp, -rx * 0.85f, top_y + 0.1f, 2.5f, rx * 0.85f, top_y + 1.4f, 3.6f), CITY_BROKEN_CONCRETE);
	// Glass windbreak panes on the deck barriers and a small rubber maintenance cache.
	n.add(box(lp, -rx * 0.55f, top_y + 1.4f, 2.85f, rx * 0.55f, top_y + 3.2f, 3.1f), CITY_GLASS);
	n.add(box(lp, -rx * 0.55f, top_y + 1.4f, -3.1f, rx * 0.55f, top_y + 3.2f, -2.85f), CITY_GLASS);
	if ((poi.id & 1u) == 0u)
		n.add(box(lp, rx * 0.50f, top_y + 0.4f, -1.0f, rx * 0.66f, top_y + 1.2f, 1.0f), CITY_RUBBER);
	// Detailed tilted waffle-grid ruined building stub on the floating plaza.
	const float bw = rx * 0.74f, bd = rz * 0.74f;
	add_solid_building(n, lp, -bw * 0.5f, -bd * 0.5f, bw * 0.5f, bd * 0.5f, top_y - 1.5f, poi.roof_y,
			poi.id + 19u, 0.22f, false);
}

void add_spire(Nearest &n, const CityPOI &poi, const Vec3 &lp) {
	const float crown_y = poi.roof_y - 18.0f * S;
	const float t = std::clamp((lp.y - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f);
	const float core_r = (6.8f - 2.2f * t) * S;

	// Main chamfered octagonal reinforced concrete shaft with recessed vertical truss bays & collar rings.
	if (lp.y <= crown_y + REACH_1) {
		const float sq = box(lp, -core_r, BED, -core_r, core_r, crown_y, core_r);
		const float oct = (std::fabs(lp.x) + std::fabs(lp.z)) * 0.7071f - (core_r * 1.18f);
		float shaft = std::max(sq, oct);
		// Recessed vertical truss bays (1.2 m deep), repeating every 8 m across the shaft faces between collar rings.
		const float cy = lp.y - std::floor(lp.y / 14.0f) * 14.0f;
		const float bay_depth = 1.2f;
		const float rep_x = std::fabs(lp.x - std::floor(lp.x / 8.0f) * 8.0f - 4.0f);
		const float rep_z = std::fabs(lp.z - std::floor(lp.z / 8.0f) * 8.0f - 4.0f);
		const float bay_x = std::max(rep_x - 2.6f, (core_r - bay_depth) - std::fabs(lp.z));
		const float bay_z = std::max(rep_z - 2.6f, (core_r - bay_depth) - std::fabs(lp.x));
		const float bay_y = std::max(2.6f - cy, cy - 12.0f);
		const float bay = std::max(bay_y, std::min(bay_x, bay_z));
		if (lp.y > 4.0f && lp.y < crown_y - 4.0f && cy > 2.4f && cy < 12.2f) shaft = std::max(shaft, -bay);
		uint8_t m = CITY_CONCRETE;
		// Upper-altitude slick ice / snow / permafrost crusts for high-stake climbing.
		if (lp.y > 55.0f * S) {
			const float cn = noise3(lp.x * 0.12f, lp.y * 0.10f, lp.z * 0.12f, poi.id + 901u);
			if (cn > 0.28f) m = (lp.y > 75.0f * S) ? CITY_SNOW : CITY_ICE;
			else if (cn > 0.12f) m = (lp.y > 72.0f * S) ? CITY_ICE : CITY_PERMAFROST;
		} else if (lp.y < 2.5f) {
			m = CITY_MOSS_STONE;
		}
		n.add_bound(std::fabs(lp.y - (crown_y + REACH_1)));
		const float max_core_r = 6.8f * S;
		const float shaft_outer = box(lp, -max_core_r, BED, -max_core_r, max_core_r, crown_y, max_core_r);
		float shaft_bound;
		if (shaft_outer > 0.0f) {
			shaft_bound = shaft_outer;
		} else {
			float d2 = std::fabs(cy - 12.2f);
			d2 = std::min(d2, 14.0f - d2);
			shaft_bound = lbd(sq, 1.1f);
			shaft_bound = std::min(shaft_bound, lbd(oct, 1.0f));
			shaft_bound = std::min(shaft_bound, lbd(bay, 1.5f));
			shaft_bound = std::min(shaft_bound, std::fabs(lp.y - 4.0f));
			shaft_bound = std::min(shaft_bound, std::fabs(lp.y - (crown_y - 4.0f)));
			shaft_bound = std::min(shaft_bound, std::min(std::fabs(cy - 2.4f), d2));
		}
		n.add_b(shaft, m, shaft_bound);
		// Vertical glass panes between the collar rings on all four faces.
		const float gy = std::floor(lp.y / 14.0f) * 14.0f;
		const float pane_plane = std::min(std::min(std::fabs(lp.y - (gy + 5.0f)), std::fabs(lp.y - (gy + 11.4f))),
				std::min(std::fabs(lp.y - (gy + 14.0f + 5.0f)), std::fabs(lp.y - (gy - 2.6f))));
		if (lp.y >= gy + 5.0f && lp.y <= gy + 11.4f) {
			const float gw = 4.0f, r_in = core_r - 0.8f, r_out = core_r + 0.35f;
			n.add(box(lp, r_in, gy + 5.0f, -gw, r_out, gy + 11.4f, gw), CITY_GLASS);
			n.add(box(lp, -r_out, gy + 5.0f, -gw, -r_in, gy + 11.4f, gw), CITY_GLASS);
			n.add(box(lp, -gw, gy + 5.0f, r_in, gw, gy + 11.4f, r_out), CITY_GLASS);
			n.add(box(lp, -gw, gy + 5.0f, -r_out, gw, gy + 11.4f, -r_in), CITY_GLASS);
			n.add_bound(pane_plane);
		} else {
			n.add_bound(pane_plane);
		}

		// Horizontal mechanical collar rings every 14 m up the spire.
		const float collar_d = std::fabs(lp.y - std::round(lp.y / 14.0f) * 14.0f);
		const float collar_plane = std::min(std::min(std::fabs(lp.y - 6.0f), std::fabs(lp.y - (crown_y - 3.0f))),
				std::fabs(collar_d - 1.8f));
		if (lp.y > 6.0f && lp.y < crown_y - 3.0f && collar_d < 1.8f) {
			const float cr_r = core_r + 1.5f;
			const float collar_box = box(lp, -cr_r, lp.y - 1.2f, -cr_r, cr_r, lp.y + 1.2f, cr_r);
			n.add_b(collar_box, CITY_RUSTED_STEEL, std::min(lbd(collar_box, 1.0f), collar_plane));
		} else {
			n.add_bound(collar_plane);
		}

		// 4 bold vertical steel exoskeleton ribs jutting out along +-X and +-Z.
		const float fin_r = core_r + 2.4f * S, fin_w = 1.2f * S;
		n.add(box(lp, -fin_r, BED, -fin_w, fin_r, crown_y - 1.0f, fin_w), CITY_STEEL);
		n.add(box(lp, -fin_w, BED, -fin_r, fin_w, crown_y - 1.0f, fin_r), CITY_RUSTED_STEEL);

		// Cantilevered observation decks, each its first size (11 m wide, 6 m out past the shaft), WORLD_SCALE times as
		// many so the climb keeps its rhythm: rest stops ~35 m apart.
		const int decks = (int)(5 * S);
		for (int k = 0; k < decks; k++) {
			const float dy = 16.0f * S + k * ((crown_y - 24.0f * S) / (decks - 0.5f));
			const float dr = (6.8f - 2.2f * std::clamp((dy - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f)) * S;
			const float side = (k & 1) ? 1.0f : -1.0f;
			const bool along_x = (k & 2) == 0;
			const float out0 = side > 0 ? dr - 1.0f : -(dr + 6.0f), out1 = side > 0 ? dr + 6.0f : -(dr - 1.0f);
			const float dx0 = along_x ? out0 : -5.5f, dx1 = along_x ? out1 : 5.5f;
			const float dz0 = along_x ? -5.5f : out0, dz1 = along_x ? 5.5f : out1;
			n.add(box(lp, dx0, dy - 1.8f, dz0, dx1, dy + 0.5f, dz1),
					dy > 68.0f * S ? CITY_SNOW : CITY_STEEL);
			// Underside tapered support bracket, under the inner part of the deck.
			const float in0 = side > 0 ? dr - 1.0f : -(dr + 3.5f), in1 = side > 0 ? dr + 3.5f : -(dr - 1.0f);
			n.add(box(lp, along_x ? in0 : -4.0f, dy - 3.6f, along_x ? -4.0f : in0, along_x ? in1 : 4.0f, dy - 1.5f,
						  along_x ? 4.0f : in1), CITY_RUSTED_STEEL);
			const float lip_out = box(lp, dx0, dy + 0.2f, dz0, dx1, dy + 1.5f, dz1);
			const float lip_in = box(lp, dx0 + 1.1f, dy - 0.2f, dz0 + 1.1f, dx1 - 1.1f, dy + 2.0f, dz1 - 1.1f);
			n.add(std::max(lip_out, -lip_in), CITY_STEEL);
		}
	} else {
		// Above the shaft block, leave a conservative coarse distance to the block's outer shape.
		const float max_core_r = 6.8f * S;
		const float outer = box(lp, -max_core_r - 6.0f, BED, -max_core_r - 6.0f, max_core_r + 6.0f, crown_y, max_core_r + 6.0f);
		const float plane = std::fabs(lp.y - (crown_y + REACH_1));
		n.add_b(outer, CITY_CONCRETE, std::min(outer > 0.0f ? outer : 0.0f, plane));
	}

	// Wide stepped crown platform at crown_y with perimeter crenellations.
	const float cw = 8.2f * S, cu = 6.5f * S;
	n.add(box(lp, -cw, crown_y - 2.6f * S, -cw, cw, crown_y + 0.5f, cw), CITY_WEATHERED_STONE);
	n.add(box(lp, -cu, crown_y - 4.2f * S, -cu, cu, crown_y - 2.2f * S, cu), CITY_RUSTED_STEEL);
	const float cren_plane = std::min(std::fabs(lp.y - crown_y), std::fabs(lp.y - (crown_y + 2.0f)));
	if (lp.y >= crown_y && lp.y <= crown_y + 2.0f) {
		const float c_out = box(lp, -cw, crown_y + 0.2f, -cw, cw, crown_y + 1.8f, cw);
		const float c_in = box(lp, -(cw - 1.4f), crown_y - 0.2f, -(cw - 1.4f), cw - 1.4f, crown_y + 2.2f, cw - 1.4f);
		const float ring = std::max(c_out, -c_in);
		n.add_b(ring, CITY_SNOW, std::min(std::fabs(ring), cren_plane));
	} else {
		n.add_bound(cren_plane);
	}
	// High rubber maintenance cache on the crown deck.
	n.add(box(lp, -1.5f * S, crown_y + 0.5f * S, 3.0f * S, 1.5f * S, crown_y + 1.4f * S, 5.0f * S), CITY_RUBBER);
	// Twin chunky antenna masts rising +18 m above the crown with 3 cross-braces.
	n.add(box(lp, -5.5f * S, crown_y, -1.1f * S, -3.3f * S, poi.roof_y, 1.1f * S), CITY_RUSTED_STEEL);
	n.add(box(lp, 3.3f * S, crown_y, -1.1f * S, 5.5f * S, poi.roof_y, 1.1f * S), CITY_STEEL);
	n.add(box(lp, -5.5f * S, poi.roof_y - 5.0f * S, -0.9f * S, 5.5f * S, poi.roof_y - 3.2f * S, 0.9f * S), CITY_STEEL);
	n.add(box(lp, -5.5f * S, poi.roof_y - 10.5f * S, -0.9f * S, 5.5f * S, poi.roof_y - 9.0f * S, 0.9f * S), CITY_RUSTED_STEEL);
	n.add(box(lp, -5.5f * S, poi.roof_y - 15.2f * S, -0.9f * S, 5.5f * S, poi.roof_y - 13.8f * S, 0.9f * S), CITY_STEEL);
}

inline float prop_reach_margin(const CityProp &pr) {
	return REACH_2 + pr.noise_amp + (pr.blend_k > 0.0f ? (pr.blend_k + ROCK_GROUND_BLEND_MAX) : 0.0f);
}

// Evaluate a single PEAK scatter prop SDF in world space, and return a conservative bound on the distance
// from p to the prop's zero set.
float eval_prop(const CityProp &pr, const Vec3 &p, float &bound) {
	const float margin = prop_reach_margin(pr);
	const float aabb_margin = (pr.blend_k > 0.0f) ? pr.blend_k + 0.1f : 0.0f;
	const float aabb_bound = std::max(0.0f, aabb_dist(p, pr.bmin, pr.bmax) - aabb_margin);
	if (p.x < pr.bmin.x - margin || p.x > pr.bmax.x + margin ||
			p.y < pr.bmin.y - margin || p.y > pr.bmax.y + margin ||
			p.z < pr.bmin.z - margin || p.z > pr.bmax.z + margin) {
		// Conservative coarse distance to the prop's bounding box; still above the add/carve thresholds, so it
		// never enters the near field, while keeping the far field meaningful near the prop.
		bound = aabb_bound;
		return aabb_dist(p, pr.bmin, pr.bmax);
	}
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
	} else if (pr.carve || is_foliage_mat(pr.material)) {
		// Soft organic ellipsoid for leafy canopies and crater carves.
		const float ex = q.x / std::max(0.5f, he.x);
		const float ey = q.y / std::max(0.5f, he.y);
		const float ez = q.z / std::max(0.5f, he.z);
		const float rn = std::sqrt(ex * ex + ey * ey + ez * ez);
		d = (rn - 1.0f) * std::min(he.x, std::min(he.y, he.z));
	} else {
		// Geological PEAK rock formation: broad grounded footing tapering gently toward a flatter climbable shoulder,
		// with an L2/L4 superellipsoid blend for chunky stylized rock faces instead of smooth spherical balloons.
		const float ny = std::clamp(q.y / std::max(0.5f, he.y), -1.0f, 1.0f);
		const float flare = 1.0f - 0.16f * ny; // 1.16x wider at base, 0.84x narrower at top
		const float ux = std::fabs(q.x) / std::max(0.5f, he.x * flare);
		const float uy = std::fabs(q.y) / std::max(0.5f, he.y);
		const float uz = std::fabs(q.z) / std::max(0.5f, he.z * flare);
		const float ux2 = ux * ux, uy2 = uy * uy, uz2 = uz * uz;
		const float l2 = std::sqrt(ux2 + uy2 + uz2);
		const float l4 = std::sqrt(std::sqrt(ux2 * ux2 + uy2 * uy2 + uz2 * uz2));
		const float rn = 0.40f * l2 + 0.60f * l4;
		d = (rn - 1.0f) * std::min(he.x, std::min(he.y, he.z));
	}
	if (pr.noise_amp > 0.01f && d < margin) {
		if (pr.shape == CityProp::ROCK_BLOB && !pr.carve && !is_foliage_mat(pr.material)) {
			// Continuous world-space stratified rock relief (shared across fused lobes of an outcrop).
			const float n_macro = noise3(p.x * 0.17f, p.y * 0.28f, p.z * 0.17f, 919u);
			const float n_crag = noise3(p.x * 0.44f, p.y * 0.58f, p.z * 0.44f, 1777u);
			const float disp = 0.68f * n_macro + 0.32f * n_crag;
			d += disp * pr.noise_amp;
		} else {
			d += noise3(p.x * 0.32f, p.y * 0.32f, p.z * 0.32f, (uint32_t)(pr.material * 97u + 13u)) * pr.noise_amp;
		}
	}
	bound = std::min(aabb_bound, lbd(d, LB_PROP, pr.noise_amp + 0.22f));
	return d;
}

void finalize_prop_bounds(CityProp &pr) {
	const bool rock_flare = pr.shape == CityProp::ROCK_BLOB && !pr.carve && !is_foliage_mat(pr.material);
	const float hx = rock_flare ? pr.half_extents.x * 1.18f : pr.half_extents.x;
	const float hy = pr.half_extents.y;
	const float hz = rock_flare ? pr.half_extents.z * 1.18f : pr.half_extents.z;
	const float r = std::sqrt(hx * hx + hy * hy + hz * hz) + pr.noise_amp + pr.blend_k * 0.30f;
	pr.bmin = Vec3(pr.pos.x - r, pr.pos.y - r, pr.pos.z - r);
	pr.bmax = Vec3(pr.pos.x + r, pr.pos.y + r, pr.pos.z + r);
}

// PEAK-style multi-scale exterior scatter: layer large deeply-rooted cliff buttresses, medium stepped rock
// outcrops, slabs/girders, foliage mounds, shipping containers, and carve scars onto each POI's
// actual macro surfaces so formations fuse organically into cliffs and ground rather than perching as loose balls.
void eval_poi_macro(Nearest &local, const CityPOI &poi, const Vec3 &p);
void eval_poi_macro_probe(Nearest &local, const CityPOI &poi, const Vec3 &p, float cell);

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
	auto dir_world = [&](float lx, float ly, float lz) {
		const float len = std::sqrt(lx * lx + ly * ly + lz * lz);
		if (len < 1e-4f) return Vec3(0, -1, 0);
		const float inv = 1.0f / len;
		const float nx = lx * inv, ny = ly * inv, nz = lz * inv;
		return Vec3(cy * nx - sy * nz, ny, sy * nx + cy * nz);
	};
	auto rand_axis = [](uint32_t h) {
		const float ax = unit(h) * 2.0f - 1.0f;
		const float ay = unit(h >> 8) * 2.0f - 1.0f;
		const float az = unit(h >> 16) * 2.0f - 1.0f;
		const float alen = std::sqrt(ax * ax + ay * ay + az * az);
		return alen > 1e-3f ? Vec3(ax / alen, ay / alen, az / alen) : Vec3(0, 1, 0);
	};

	// Project a world point onto the POI's coarse macro shell along unit direction `wdir`.
	// Uses cell = 2.0f so it lands cleanly on the macro hull (skipping fine window recesses) and stays fast.
	auto snap_to_surface = [&](Vec3 &wpos, const Vec3 &wdir, float max_travel) -> bool {
		float traveled = 0.0f;
		for (int step = 0; step < 4; step++) {
			Nearest u;
			eval_poi_macro_probe(u, poi, wpos, PROBE_CELL);
			if (std::fabs(u.sd) <= 0.35f) return true;
			const float rem = max_travel - traveled;
			const float move = std::clamp(u.sd, -max_travel * 0.45f, rem);
			wpos.x += wdir.x * move;
			wpos.y += wdir.y * move;
			wpos.z += wdir.z * move;
			traveled += std::fabs(move);
			if (traveled >= max_travel) break;
		}
		Nearest fin;
		eval_poi_macro_probe(fin, poi, wpos, PROBE_CELL);
		return std::fabs(fin.sd) <= 1.5f;
	};

	// Ground a point straight down onto an open top surface (plaza, terrace, deck, rooftop).
	// Rejects points already buried inside a wall/building or hanging over empty air.
	auto snap_down_top = [&](Vec3 &wpos, float max_drop) -> bool {
		Nearest start_u;
		eval_poi_macro_probe(start_u, poi, wpos, PROBE_CELL);
		if (start_u.sd < -0.5f) return false; // started inside a taller building/wall
		float dropped = 0.0f;
		for (int step = 0; step < 5; step++) {
			Nearest u;
			eval_poi_macro_probe(u, poi, wpos, PROBE_CELL);
			if (u.sd <= 0.35f && u.sd >= -0.6f) break;
			const float move = std::clamp(u.sd, -1.5f, max_drop - dropped);
			wpos.y -= move;
			dropped += std::fabs(move);
			if (dropped >= max_drop) break;
		}
		Nearest fin, above;
		eval_poi_macro_probe(fin, poi, wpos, PROBE_CELL);
		eval_poi_macro_probe(above, poi, Vec3(wpos.x, wpos.y + 1.5f, wpos.z), PROBE_CELL);
		return std::fabs(fin.sd) <= 1.0f && above.sd > 0.6f;
	};

	auto try_add = [&](CityProp pr, bool strict_rock = false, bool skip_surface = false) -> bool {
		finalize_prop_bounds(pr);
		// Reject any prop that would invade the starter foundation clear zone [-18, +18] XZ.
		if (pr.bmin.x < 18.0f && pr.bmax.x > -18.0f && pr.bmin.z < 18.0f && pr.bmax.z > -18.0f) return false;
		// Clamp additive props against pre-scatter macro bounds so archipelago clearances never ratchet.
		if (!pr.carve) {
			if (!skip_surface && poi.kind != CityPOI::FLOATING_ISLAND) {
				Nearest under;
				eval_poi_macro_probe(under, poi, pr.pos, PROBE_NEAR_CELL);
				const float min_ext = std::min(pr.half_extents.x, std::min(pr.half_extents.y, pr.half_extents.z));
				const float max_ext = std::max(pr.half_extents.x, std::max(pr.half_extents.y, pr.half_extents.z));
				// Rock blobs must be genuinely seated into the surface (never perched on a 1-voxel tangent neck).
				const float max_sd = strict_rock ? (min_ext * 0.55f) : (max_ext * 0.85f);
				if (under.sd > max_sd || under.sd < -(max_ext + 1.5f)) return false;
			}
			if (pr.bmin.x < macro_bmin.x - pad || pr.bmax.x > macro_bmax.x + pad ||
					pr.bmin.z < macro_bmin.z - pad || pr.bmax.z > macro_bmax.z + pad ||
					pr.bmax.y > macro_bmax.y + 1.5f)
				return false;
			if (poi.kind == CityPOI::FLOATING_ISLAND && pr.bmin.y < macro_bmin.y - 1.5f) return false;
			poi.bmin.x = std::min(poi.bmin.x, pr.bmin.x);
			poi.bmin.y = std::min(poi.bmin.y, pr.bmin.y);
			poi.bmin.z = std::min(poi.bmin.z, pr.bmin.z);
			poi.bmax.x = std::max(poi.bmax.x, pr.bmax.x);
			poi.bmax.y = std::max(poi.bmax.y, pr.bmax.y);
			poi.bmax.z = std::max(poi.bmax.z, pr.bmax.z);
		}
		poi.props.push_back(pr);
		return true;
	};

	// Emit a cohesive PEAK-style multi-lobe rock/rubble/ice outcrop rooted into the macro surface:
	// one broad grounded core + (count - 1) stepped flanking lobes spread along the surface tangent plane,
	// sharing a single cohesive geological material and fused via smooth-union (`blend_k`).
	auto emit_outcrop = [&](int cid, Vec3 anchor_w, const Vec3 &inward_w, int count,
								float core_rx, float core_ry, float core_rz,
								uint8_t mat, float noise_amp, float embed_frac = 0.44f,
								bool do_snap = true, float max_snap = 22.0f, bool allow_float = false) -> int {
		if (do_snap) {
			const bool ok = (inward_w.y < -0.9f)
					? snap_down_top(anchor_w, max_snap)
					: snap_to_surface(anchor_w, inward_w, max_snap);
			if (!ok) return 0;
		}
		const float min_core = std::min(core_rx, std::min(core_ry, core_rz));
		const Vec3 seated(
				anchor_w.x + inward_w.x * (min_core * embed_frac),
				anchor_w.y + inward_w.y * (min_core * embed_frac),
				anchor_w.z + inward_w.z * (min_core * embed_frac));

		// Tangent frame along the surface so flanking shoulders hug the cliff/ground instead of jutting into air.
		const Vec3 up_ref = (std::fabs(inward_w.y) < 0.85f) ? Vec3(0, 1, 0) : Vec3(1, 0, 0);
		Vec3 t1(inward_w.y * up_ref.z - inward_w.z * up_ref.y,
				inward_w.z * up_ref.x - inward_w.x * up_ref.z,
				inward_w.x * up_ref.y - inward_w.y * up_ref.x);
		const float t1l = std::sqrt(t1.x * t1.x + t1.y * t1.y + t1.z * t1.z);
		if (t1l > 1e-4f) t1 = Vec3(t1.x / t1l, t1.y / t1l, t1.z / t1l);
		const Vec3 t2(inward_w.y * t1.z - inward_w.z * t1.y,
				inward_w.z * t1.x - inward_w.x * t1.z,
				inward_w.x * t1.y - inward_w.y * t1.x);

		const uint32_t h0 = hash3(cid, 0, (int)poi.kind, base_s);
		CityProp core;
		core.shape = CityProp::ROCK_BLOB;
		core.pos = seated;
		core.half_extents = Vec3(core_rx, core_ry, core_rz);
		core.rot_axis = Vec3(0, 1, 0);
		core.rot_angle = unit(h0) * 2.0f * PI_F;
		core.material = mat;
		core.noise_amp = std::min(noise_amp, min_core * 0.22f);
		core.blend_k = std::clamp(min_core * 0.45f, 0.70f, 1.80f);
		if (!try_add(core, !allow_float, allow_float)) return 0;

		int added = 1;
		for (int j = 1; j < count; j++) {
			const uint32_t h1 = hash3(cid, j * 3 + 1, (int)poi.kind, base_s);
			const uint32_t h2 = hash3(cid, j * 3 + 2, (int)poi.kind, base_s);
			const uint32_t h3 = hash3(cid, j * 3 + 3, (int)poi.kind, base_s);
			const float sc = range(h2, 0.56f, 0.84f);
			CityProp lobe;
			lobe.shape = CityProp::ROCK_BLOB;
			lobe.half_extents = Vec3(
					std::max(0.9f, core_rx * sc * range(h2 >> 8, 0.85f, 1.15f)),
					std::max(0.8f, core_ry * sc * range(h2 >> 16, 0.78f, 1.10f)),
					std::max(0.9f, core_rz * sc * range(h3, 0.85f, 1.15f)));
			const float ang = (j - 1) * (2.0f * PI_F / std::max(1, count - 1)) + (unit(h1) - 0.5f) * 0.65f;
			const float r1 = std::cos(ang) * core_rx * range(h1 >> 8, 0.42f, 0.70f);
			const float r2 = std::sin(ang) * ((std::fabs(inward_w.y) < 0.5f) ? core_ry : core_rz) * range(h1 >> 16, 0.38f, 0.64f);
			const float min_l = std::min(lobe.half_extents.x, std::min(lobe.half_extents.y, lobe.half_extents.z));
			// Slight inward bias keeps flanking shoulders seated along curved cliffs and ground.
			const float push_in = min_l * 0.16f;
			const float step_y = (j == 1 && std::fabs(inward_w.y) < 0.5f) ? -core_ry * 0.28f : 0.0f;
			lobe.pos = Vec3(
					seated.x + t1.x * r1 + t2.x * r2 + inward_w.x * push_in,
					seated.y + t1.y * r1 + t2.y * r2 + inward_w.y * push_in + step_y,
					seated.z + t1.z * r1 + t2.z * r2 + inward_w.z * push_in);
			lobe.rot_axis = rand_axis(h3);
			lobe.rot_angle = (unit(h3 >> 12) * 2.0f - 1.0f) * 0.25f;
			lobe.material = mat;
			lobe.noise_amp = std::min(noise_amp * 0.85f, min_l * 0.22f);
			lobe.blend_k = std::clamp(min_l * 0.48f, 0.65f, 1.60f);
			if (try_add(lobe, !allow_float, allow_float)) added++;
		}
		return added;
	};

	// Emit a lush smooth-unioned foliage mound grounded on a rooftop/plaza.
	auto emit_foliage_mound = [&](int cid, Vec3 anchor_w, int count, float min_s, float max_s, float max_drop = 14.0f) {
		if (!snap_down_top(anchor_w, max_drop)) return;
		const uint32_t h0 = hash3(cid, 77, (int)poi.kind, base_s);
		const uint8_t mat = (h0 & 1u) ? CITY_FOLIAGE : CITY_OVERGROWTH;
		for (int j = 0; j < count; j++) {
			const uint32_t h1 = hash3(cid, j * 3 + 1, (int)poi.kind, base_s);
			const uint32_t h2 = hash3(cid, j * 3 + 2, (int)poi.kind, base_s);
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			const float sx = range(h2, min_s, max_s);
			const float sy = range(h2 >> 8, min_s * 0.65f, max_s * 0.85f);
			const float sz = range(h2 >> 16, min_s, max_s);
			const float ang = j * (2.0f * PI_F / std::max(1, count)) + unit(h1) * 0.7f;
			const float rad = (j == 0) ? 0.0f : range(h1 >> 8, 0.45f, 0.85f) * min_s;
			pr.pos = Vec3(anchor_w.x + std::cos(ang) * rad,
					anchor_w.y + sy * 0.45f + (j == 0 ? 0.25f : 0.0f),
					anchor_w.z + std::sin(ang) * rad);
			pr.half_extents = Vec3(sx, sy, sz);
			pr.material = (j == 0) ? mat : ((h1 & 1u) ? CITY_FOLIAGE : CITY_OVERGROWTH);
			pr.noise_amp = 0.35f;
			pr.blend_k = 0.90f;
			try_add(pr, false, true);
		}
	};

	// Emit a crisp architectural debris cluster (tilted concrete slabs / girders / pods) snapped to a surface.
	auto emit_debris_cluster = [&](int cid, Vec3 anchor_w, const Vec3 &inward_w, int count, float spread_t,
									   float min_s, float max_s, CityProp::Shape shape, uint8_t m0, uint8_t m1,
									   float noise_amp = 0.15f, float max_tilt = 0.55f, bool do_snap = true,
									   float max_snap = 18.0f) {
		if (do_snap) {
			const bool ok = (inward_w.y < -0.9f)
					? snap_down_top(anchor_w, max_snap)
					: snap_to_surface(anchor_w, inward_w, max_snap);
			if (!ok) return;
		}
		const Vec3 up_ref = (std::fabs(inward_w.y) < 0.85f) ? Vec3(0, 1, 0) : Vec3(1, 0, 0);
		Vec3 t1(inward_w.y * up_ref.z - inward_w.z * up_ref.y,
				inward_w.z * up_ref.x - inward_w.x * up_ref.z,
				inward_w.x * up_ref.y - inward_w.y * up_ref.x);
		const float t1l = std::sqrt(t1.x * t1.x + t1.y * t1.y + t1.z * t1.z);
		if (t1l > 1e-4f) t1 = Vec3(t1.x / t1l, t1.y / t1l, t1.z / t1l);
		const Vec3 t2(inward_w.y * t1.z - inward_w.z * t1.y,
				inward_w.z * t1.x - inward_w.x * t1.z,
				inward_w.x * t1.y - inward_w.y * t1.x);
		for (int j = 0; j < count; j++) {
			const uint32_t h1 = hash3(cid, j * 3 + 1, (int)poi.kind, base_s);
			const uint32_t h2 = hash3(cid, j * 3 + 2, (int)poi.kind, base_s);
			const uint32_t h3 = hash3(cid, j * 3 + 3, (int)poi.kind, base_s);
			CityProp pr;
			pr.shape = shape;
			const float o1 = (unit(h1) * 2.0f - 1.0f) * spread_t;
			const float o2 = (unit(h1 >> 8) * 2.0f - 1.0f) * spread_t;
			const float he_x = range(h2, min_s, max_s);
			const float he_y = range(h2 >> 8, min_s * 0.55f, max_s * 0.78f);
			const float he_z = range(h2 >> 16, min_s, max_s);
			pr.half_extents = Vec3(he_x, he_y, he_z);
			// Seat debris partway into the surface.
			const float seat = std::min(he_x, std::min(he_y, he_z)) * 0.30f;
			pr.pos = Vec3(
					anchor_w.x + t1.x * o1 + t2.x * o2 + inward_w.x * seat,
					anchor_w.y + t1.y * o1 + t2.y * o2 + inward_w.y * seat,
					anchor_w.z + t1.z * o1 + t2.z * o2 + inward_w.z * seat);
			pr.rot_axis = rand_axis(h3);
			pr.rot_angle = (unit(h3 >> 12) * 2.0f - 1.0f) * max_tilt;
			pr.material = (h1 & 1u) ? m1 : m0;
			pr.noise_amp = noise_amp;
			try_add(pr);
		}
	};

	const float hx = poi.size.x * 0.46f, hz = poi.size.z * 0.46f;
	const int K = (int)(WORLD_SCALE * WORLD_SCALE);
	int cid = 0;

	if (poi.kind == CityPOI::ISLAND) {
		const float plaza_y = (4.5f + (float)(poi.id % 4)) * S;
		const float outer_y = plaza_y - 1.8f * S;
		// 1. Large PEAK coastal cliff buttresses & sea outcrops rooted into the outer cliff wall (~28 x 6 = 168).
		for (int i = 0; i < 28; i++) {
			const uint32_t h = hash3(i, 11, 1, base_s);
			const float ang = (i + unit(h) * 0.55f) * (2.0f * PI_F / 28.0f);
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float ry = range(h >> 4, 0.2f, outer_y - 1.5f);
			const Vec3 start_w = to_world(ca * hx * 1.06f, ry, sa * hz * 1.06f);
			const Vec3 in_w = dir_world(-ca, 0.0f, -sa);
			const uint8_t mat = (i % 3 == 0) ? CITY_ROCK : CITY_CLIFF_ROCK;
			emit_outcrop(cid++, start_w, in_w, 6,
					range(h >> 8, 3.8f, 6.2f), range(h >> 12, 2.8f, 5.0f), range(h >> 16, 3.6f, 5.8f),
					mat, 0.65f, 0.46f, true, hx * 0.55f);
		}
		// 2. Medium stepped rock outcrops along both the outer cliff rim and the inner plaza step (~56 x 5 = 280).
		for (int i = 0; i < 56; i++) {
			const uint32_t h = hash3(i, 17, 1, base_s);
			const float ang = (i + unit(h) * 0.65f) * (2.0f * PI_F / 56.0f);
			const float ca = std::cos(ang), sa = std::sin(ang);
			const bool inner_step = (i & 1) != 0;
			const float r_start = inner_step ? 0.82f : 1.02f;
			const float ry = inner_step ? range(h >> 4, outer_y + 1.0f, plaza_y - 0.8f) : range(h >> 4, 0.5f, outer_y - 0.5f);
			const Vec3 start_w = to_world(ca * hx * r_start, ry, sa * hz * r_start);
			const Vec3 in_w = dir_world(-ca, 0.0f, -sa);
			const uint8_t mat = (i % 3 == 0) ? CITY_ROCK : ((i % 5 == 0) ? CITY_RUBBLE : CITY_CLIFF_ROCK);
			emit_outcrop(cid++, start_w, in_w, 5,
					range(h >> 8, 2.2f, 3.8f), range(h >> 12, 1.5f, 2.7f), range(h >> 16, 2.1f, 3.6f),
					mat, 0.52f, 0.48f, true, hx * 0.45f);
		}
		// 3. Grounded plaza/terrace boulders & broken concrete rubble skirts (~36 clusters).
		for (int i = 0; i < 36; i++) {
			const uint32_t h = hash3(i, 21, 1, base_s);
			const float lx = range(h, -hx * 0.78f, hx * 0.78f);
			const float lz = range(h >> 16, -hz * 0.78f, hz * 0.78f);
			const Vec3 start_w = to_world(lx, plaza_y + 2.5f, lz);
			if (i % 3 == 0) {
				// Grounded natural rock outcrop nestled deeply into the grass terrace.
				emit_outcrop(cid++, start_w, Vec3(0, -1, 0), 4,
						range(h >> 4, 2.2f, 3.6f), range(h >> 8, 1.1f, 1.9f), range(h >> 12, 2.0f, 3.4f),
						(i & 1) ? CITY_ROCK : CITY_CLIFF_ROCK, 0.45f, 0.52f, true, 14.0f);
			} else {
				emit_debris_cluster(cid++, start_w, Vec3(0, -1, 0), 3, 1.8f, 1.0f, 2.1f, CityProp::OBB,
						CITY_BROKEN_CONCRETE, (i & 1) ? CITY_RUSTED_STEEL : CITY_RUBBLE, 0.18f, 0.55f, true, 14.0f);
			}
		}
		// 4. Scattered cliff/building crater carves.
		for (int i = 0; i < 4 * K; i++) {
			const uint32_t h = hash3(i, 41, 1, base_s);
			const uint32_t hp = hash3(i, 47, 1, base_s);
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world((i & 1 ? 1.0f : -1.0f) * hx * range(hp, 0.5f, 0.8f), range(h, 4.0f * S, poi.roof_y - 3.0f * S),
					(i & 2 ? 1.0f : -1.0f) * hz * range(hp >> 16, 0.5f, 0.8f));
			pr.half_extents = Vec3(2.2f, 2.0f, 2.2f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::RUIN_CLUSTER) {
		// 1. Large waterline shattered-concrete & rubble cliff footings around cluster perimeter (~32 x 6 = 192).
		for (int i = 0; i < 32; i++) {
			const uint32_t h = hash3(i, 12, 2, base_s);
			const float ang = (i + unit(h) * 0.5f) * (2.0f * PI_F / 32.0f);
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float ry = range(h >> 4, 0.2f, 6.5f);
			const Vec3 start_w = to_world(ca * hx * 1.02f, ry, sa * hz * 1.02f);
			const Vec3 in_w = dir_world(-ca, 0.0f, -sa);
			const uint8_t mat = (i % 3 == 0) ? CITY_ROCK : ((i & 1) ? CITY_BROKEN_CONCRETE : CITY_RUBBLE);
			emit_outcrop(cid++, start_w, in_w, 6,
					range(h >> 8, 3.0f, 5.2f), range(h >> 12, 2.0f, 3.6f), range(h >> 16, 2.8f, 4.8f),
					mat, 0.55f, 0.46f, true, hx * 0.65f);
		}
		// 2. Medium rubble/rock buttress outcrops clinging to lower/mid tilted towers (~48 x 5 = 240).
		for (int i = 0; i < 48; i++) {
			const uint32_t h = hash3(i, 18, 2, base_s);
			const float ang = (i + unit(h) * 0.6f) * (2.0f * PI_F / 48.0f);
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float ry = range(h >> 4, 6.0f, poi.roof_y * 0.62f);
			const Vec3 start_w = to_world(ca * hx * 1.02f, ry, sa * hz * 1.02f);
			const Vec3 in_w = dir_world(-ca, 0.0f, -sa);
			const uint8_t mat = (i & 1) ? CITY_BROKEN_CONCRETE : CITY_RUBBLE;
			emit_outcrop(cid++, start_w, in_w, 5,
					range(h >> 8, 2.0f, 3.4f), range(h >> 12, 1.5f, 2.5f), range(h >> 16, 1.9f, 3.2f),
					mat, 0.45f, 0.48f, true, hx * 0.80f);
		}
		// 3. Protruding steel girders & leaning concrete slabs snapped onto tilted flanks (~140 pieces).
		for (int i = 0; i < 140; i++) {
			const uint32_t h1 = hash3(i, 22, 2, base_s);
			const uint32_t h2 = hash3(i, 23, 2, base_s);
			const float ang = unit(h1) * 2.0f * PI_F;
			const float ca = std::cos(ang), sa = std::sin(ang);
			Vec3 pos = to_world(ca * hx * 1.02f, range(h2, 4.0f * S, poi.roof_y - 5.0f * S), sa * hz * 1.02f);
			const Vec3 in_w = dir_world(-ca, 0.0f, -sa);
			if (!snap_to_surface(pos, in_w, hx * 0.85f)) continue;
			CityProp pr;
			pr.shape = CityProp::OBB;
			pr.half_extents = (i & 1)
					? Vec3(range(h2 >> 4, 2.0f, 3.4f), 0.7f, 0.7f)
					: Vec3(range(h2 >> 4, 1.4f, 2.6f), 0.75f, range(h2 >> 10, 1.2f, 2.0f));
			pr.pos = Vec3(pos.x + in_w.x * 0.5f, pos.y, pos.z + in_w.z * 0.5f);
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.65f;
			pr.material = (i & 1) ? CITY_RUSTED_STEEL : CITY_BROKEN_CONCRETE;
			try_add(pr);
		}
		// 4. Grounded rooftop foliage mounds (~28 x 5 = 140 blobs).
		for (int i = 0; i < 28; i++) {
			const uint32_t h = hash3(i, 32, 2, base_s);
			const Vec3 start_w = to_world(range(h, -hx * 0.55f, hx * 0.55f), poi.roof_y + 2.0f,
					range(h >> 16, -hz * 0.55f, hz * 0.55f));
			emit_foliage_mound(cid++, start_w, 5, 1.3f, 2.4f, poi.roof_y * 0.55f);
		}
		// 5. Jagged corner/facade crater carves.
		for (int i = 0; i < 5 * K; i++) {
			const uint32_t h = hash3(i, 42, 2, base_s);
			const uint32_t hp = hash3(i, 48, 2, base_s);
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = to_world((i & 1 ? 1.0f : -1.0f) * hx * range(hp, 0.5f, 0.8f), range(h, 8.0f * S, poi.roof_y - 4.0f * S),
					(i & 2 ? 1.0f : -1.0f) * hz * range(hp >> 16, 0.5f, 0.8f));
			pr.half_extents = Vec3(2.4f, 2.2f, 2.4f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::SHIP) {
		const float deck_y = (9.5f + (float)(poi.id % 3)) * S;
		// 1. Stacked & askew shipping container clusters grounded on the actual listed deck (~72 stacks x 3 = 216).
		const uint8_t cont_mats[4] = {CITY_RUSTED_STEEL, CITY_FOAM, CITY_RUBBER, CITY_STEEL};
		for (int i = 0; i < 72; i++) {
			const uint32_t h = hash3(i, 13, 3, base_s);
			const float lx = range(h, -hx * 0.35f, hx * 0.55f);
			const float lz = range(h >> 16, -hz * 0.45f, hz * 0.45f);
			Vec3 deck_pt = to_world(lx, deck_y + 8.0f, lz);
			if (!snap_down_top(deck_pt, 18.0f)) continue;
			for (int stack = 0; stack < 3; stack++) {
				const uint32_t hs = hash3(i, stack + 40, 3, base_s);
				CityProp pr;
				pr.shape = CityProp::OBB;
				pr.pos = Vec3(deck_pt.x + (unit(hs) - 0.5f) * 1.1f, deck_pt.y + 0.95f + stack * 2.05f,
						deck_pt.z + (unit(hs >> 8) - 0.5f) * 1.0f);
				pr.half_extents = Vec3(2.4f, 1.05f, 1.15f);
				pr.rot_axis = Vec3(0, 1, 0);
				pr.rot_angle = poi.yaw + (unit(hs >> 16) * 2.0f - 1.0f) * 0.35f;
				pr.material = cont_mats[(hs >> 4) % 4u];
				if (!try_add(pr, false, stack > 0)) break; // upper containers rest on the grounded lower container
			}
		}
		// 2. Waterline sea-rock & sludge barnacle crusts snapped to the actual tapered/listed hull flanks (~52 x 5 = 260).
		for (int i = 0; i < 52; i++) {
			const uint32_t h = hash3(i, 23, 3, base_s);
			const float lx = range(h, -hx * 0.88f, hx * 0.72f);
			const float side = (i & 1) ? 1.0f : -1.0f;
			const float ly = range(h >> 8, 0.0f, 6.5f);
			const Vec3 start_w = to_world(lx, ly, side * (hz + 2.5f));
			const Vec3 in_w = dir_world(0.0f, 0.0f, -side);
			const uint8_t mat = (i % 3 == 0) ? CITY_ROCK : ((i & 2) ? CITY_SLUDGE : CITY_CLIFF_ROCK);
			emit_outcrop(cid++, start_w, in_w, 5,
					range(h >> 4, 2.2f, 3.8f), range(h >> 12, 1.4f, 2.4f), range(h >> 16, 1.8f, 3.0f),
					mat, 0.45f, 0.50f, true, hz * 0.95f);
		}
		// 3. Leaning crane booms, steel beams & timber debris grounded on deck (~96 pieces).
		for (int i = 0; i < 96; i++) {
			const uint32_t h1 = hash3(i, 33, 3, base_s);
			const uint32_t h2 = hash3(i, 34, 3, base_s);
			Vec3 deck_pt = to_world(range(h1, -hx * 0.65f, hx * 0.65f), deck_y + 8.0f,
					range(h1 >> 16, -hz * 0.55f, hz * 0.55f));
			if (!snap_down_top(deck_pt, 18.0f)) continue;
			CityProp pr;
			pr.shape = CityProp::OBB;
			pr.pos = Vec3(deck_pt.x, deck_pt.y + 0.65f, deck_pt.z);
			pr.half_extents = Vec3(range(h2 >> 4, 1.8f, 3.2f), 0.65f, 0.8f);
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.48f;
			pr.material = (i & 1) ? CITY_TIMBER : CITY_STEEL;
			try_add(pr);
		}
		// 4. Hull breach carves snapped onto hull sides.
		for (int i = 0; i < 4 * K; i++) {
			const uint32_t h = hash3(i, 43, 3, base_s);
			const float side = (i & 1) ? 1.0f : -1.0f;
			Vec3 pos = to_world(range(h, -hx * 0.6f, hx * 0.5f), range(h >> 8, 3.0f, deck_y - 3.0f), side * (hz + 1.5f));
			if (!snap_to_surface(pos, dir_world(0.0f, 0.0f, -side), hz * 0.9f)) continue;
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = pos;
			pr.half_extents = Vec3(2.2f, 1.8f, 1.8f);
			pr.carve = true;
			pr.noise_amp = 0.35f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::WALL) {
		// 1. Large PEAK waterline cliff-rubble buttresses along both wall feet (~36 x 6 = 216).
		for (int i = 0; i < 36; i++) {
			const uint32_t h = hash3(i, 14, 4, base_s);
			const float lx = range(h, -hx * 0.90f, hx * 0.90f);
			const float side = (i & 1) ? 1.0f : -1.0f;
			const float ly = range(h >> 8, 0.5f, 6.5f * S);
			const Vec3 start_w = to_world(lx, ly, side * (hz + 2.5f));
			const Vec3 in_w = dir_world(0.0f, 0.0f, -side);
			const uint8_t mat = (i % 3 == 0) ? CITY_ROCK : ((i & 2) ? CITY_BROKEN_CONCRETE : CITY_CLIFF_ROCK);
			emit_outcrop(cid++, start_w, in_w, 6,
					range(h >> 4, 3.8f, 6.4f), range(h >> 12, 2.6f, 4.8f), range(h >> 16, 3.2f, 5.2f),
					mat, 0.60f, 0.46f, true, hz * 0.9f);
		}
		// 2. Medium stepped climb-crust outcrops hugging buttresses up the tapered wall faces (~56 x 5 = 280).
		for (int i = 0; i < 56; i++) {
			const uint32_t h = hash3(i, 24, 4, base_s);
			const float rib = std::round(range(h, -hx * 0.82f, hx * 0.82f) / 15.0f) * 15.0f;
			const float side = (i & 1) ? 1.0f : -1.0f;
			const float ly = range(h >> 8, 10.0f * S, poi.roof_y - 6.0f * S);
			const Vec3 start_w = to_world(rib, ly, side * (hz + 3.0f));
			const Vec3 in_w = dir_world(0.0f, 0.0f, -side);
			const uint8_t mat = (ly > poi.roof_y * 0.65f && (i & 2)) ? CITY_ROCK
					: ((i & 1) ? CITY_BROKEN_CONCRETE : CITY_WEATHERED_STONE);
			emit_outcrop(cid++, start_w, in_w, 5,
					range(h >> 4, 2.2f, 3.6f), range(h >> 12, 1.6f, 2.8f), range(h >> 16, 2.0f, 3.2f),
					mat, 0.48f, 0.48f, true, hz * 0.9f);
		}
		// 3. Protruding steel catwalk/pipe stubs & upper slick ice/sludge patches snapped to wall (~140 pieces).
		for (int i = 0; i < 140; i++) {
			const uint32_t h1 = hash3(i, 34, 4, base_s);
			const uint32_t h2 = hash3(i, 35, 4, base_s);
			const float side = (i & 1) ? 1.0f : -1.0f;
			const Vec3 in_w = dir_world(0.0f, 0.0f, -side);
			Vec3 pos = to_world(range(h1, -hx * 0.84f, hx * 0.84f), range(h2, 10.0f * S, poi.roof_y - 4.0f * S),
					side * (hz + 2.5f));
			if (!snap_to_surface(pos, in_w, hz * 0.9f)) continue;
			CityProp pr;
			pr.shape = (i % 3 == 0) ? CityProp::CYLINDER : CityProp::OBB;
			pr.half_extents = (i % 3 == 0) ? Vec3(1.1f, 2.0f, 1.1f) : Vec3(2.2f, 0.75f, 1.4f);
			pr.pos = Vec3(pos.x + in_w.x * 0.55f, pos.y, pos.z + in_w.z * 0.55f);
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 12) * 2.0f - 1.0f) * 0.40f;
			pr.material = (i % 4 == 1) ? ((i & 8) ? CITY_ICE : CITY_SLUDGE) : CITY_STEEL;
			try_add(pr);
		}
		// 4. Wall face scar carves snapped to wall faces (kept away from center).
		for (int i = 0; i < 6 * K; i++) {
			const uint32_t h = hash3(i, 44, 4, base_s);
			const float lx = range(h, -hx * 0.82f, hx * 0.82f);
			const float clx = (lx >= 0.0f ? 1.0f : -1.0f) * std::max(10.0f * S, std::fabs(lx));
			const float side = (i & 1) ? 1.0f : -1.0f;
			Vec3 pos = to_world(clx, range(h >> 8, 12.0f * S, poi.roof_y - 5.0f * S), side * (hz + 1.5f));
			if (!snap_to_surface(pos, dir_world(0.0f, 0.0f, -side), hz * 0.8f)) continue;
			CityProp pr;
			pr.shape = CityProp::ROCK_BLOB;
			pr.pos = pos;
			pr.half_extents = Vec3(2.5f, 2.2f, 1.8f);
			pr.carve = true;
			pr.noise_amp = 0.4f;
			try_add(pr);
		}
	} else if (poi.kind == CityPOI::FLOATING_ISLAND) {
		const float top_y = poi.base_y + poi.size.y * 0.68f;
		// 1. Large & medium cohesive rock outcrops packing the tapered craggy underside (~64 x 5 = 320).
		for (int i = 0; i < 64; i++) {
			const uint32_t h = hash3(i, 15, 5, base_s);
			const float t = range(h, 0.18f, 0.88f);
			const float ang = (i + unit(h >> 8) * 0.55f) * (2.0f * PI_F / 64.0f);
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float rad_f = 0.25f + 0.68f * std::sqrt(t);
			const Vec3 start_w = to_world(ca * hx * rad_f, poi.base_y + t * (top_y - poi.base_y), sa * hz * rad_f);
			const Vec3 in_w = dir_world(-ca, 0.25f, -sa);
			const bool large = (i % 3 == 0);
			const uint8_t mat = (t < 0.42f) ? CITY_RUBBLE : ((i & 1) ? CITY_CLIFF_ROCK : CITY_ROCK);
			emit_outcrop(cid++, start_w, in_w, 5,
					large ? range(h >> 4, 3.0f, 4.8f) : range(h >> 4, 1.8f, 3.2f),
					large ? range(h >> 12, 2.4f, 4.0f) : range(h >> 12, 1.4f, 2.4f),
					large ? range(h >> 16, 2.8f, 4.5f) : range(h >> 16, 1.7f, 3.0f),
					mat, 0.52f, 0.45f, true, hx * 0.55f, true);
		}
		// 2. Dangling steel girders/pipes underneath + tilted top rim concrete slabs (~100 pieces).
		for (int i = 0; i < 100; i++) {
			const uint32_t h1 = hash3(i, 25, 5, base_s);
			const uint32_t h2 = hash3(i, 26, 5, base_s);
			CityProp pr;
			pr.shape = CityProp::OBB;
			if (i & 1) {
				const float lx = range(h1, -hx * 0.45f, hx * 0.45f);
				const float lz = range(h1 >> 16, -hz * 0.45f, hz * 0.45f);
				Vec3 pos = to_world(lx, poi.base_y + range(h2, 1.5f, 4.5f) * S, lz);
				if (!snap_to_surface(pos, Vec3(0, 1, 0), 16.0f)) continue;
				pr.pos = Vec3(pos.x, pos.y - 0.6f, pos.z);
				pr.half_extents = Vec3(0.65f, range(h2 >> 8, 1.6f, 2.8f), 0.65f);
				pr.material = CITY_RUSTED_STEEL;
			} else {
				Vec3 pos = to_world(range(h1, -hx * 0.55f, hx * 0.55f), top_y + 2.5f,
						range(h1 >> 16, -hz * 0.55f, hz * 0.55f));
				if (!snap_down_top(pos, 10.0f)) continue;
				pr.pos = Vec3(pos.x, pos.y + 0.35f, pos.z);
				pr.half_extents = Vec3(2.0f, 0.65f, 1.4f);
				pr.material = CITY_BROKEN_CONCRETE;
			}
			pr.rot_axis = rand_axis(h2);
			pr.rot_angle = (unit(h1 >> 8) * 2.0f - 1.0f) * 0.45f;
			try_add(pr, false, true);
		}
		// 3. Lush rooftop foliage mounds (~26 x 5 = 130) + orbiting cohesive craggy rock satellites (~20 x 3 = 60).
		for (int i = 0; i < 26; i++) {
			const uint32_t h = hash3(i, 35, 5, base_s);
			emit_foliage_mound(cid++, to_world(range(h, -hx * 0.48f, hx * 0.48f), top_y + 2.5f,
					range(h >> 16, -hz * 0.48f, hz * 0.48f)), 5, 1.2f, 2.1f, 10.0f);
		}
		for (int i = 0; i < 20; i++) {
			const uint32_t h = hash3(i, 45, 5, base_s);
			const float ang = i * (2.0f * PI_F / 20.0f) + unit(h) * 0.45f;
			const Vec3 sat_w = to_world(std::cos(ang) * hx * range(h >> 4, 0.72f, 0.84f),
					top_y - range(h >> 8, 2.0f, 5.5f) * S,
					std::sin(ang) * hz * range(h >> 16, 0.72f, 0.84f));
			emit_outcrop(cid++, sat_w, Vec3(0, -1, 0), 3,
					range(h >> 10, 1.4f, 2.4f), range(h >> 14, 1.2f, 2.0f), range(h >> 18, 1.4f, 2.3f),
					(i & 1) ? CITY_CLIFF_ROCK : CITY_ROCK, 0.45f, 0.0f, false, 0.0f, true);
		}
	} else if (poi.kind == CityPOI::SPIRE) {
		const float crown_y = poi.roof_y - 18.0f * S;
		auto shaft_r = [&](float y) {
			return (6.8f - 2.2f * std::clamp((y - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f)) * S;
		};
		// 1. Large base rubble-cliff buttresses ringing the spire waterline (~24 x 6 = 144).
		for (int i = 0; i < 24; i++) {
			const uint32_t h = hash3(i, 16, 6, base_s);
			const float ang = (i + unit(h) * 0.5f) * (2.0f * PI_F / 24.0f);
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float ly = range(h >> 8, 0.5f, 6.5f * S), rad = shaft_r(ly) + 3.0f;
			const uint8_t mat = (i % 3 == 0) ? CITY_ROCK : ((i & 1) ? CITY_CLIFF_ROCK : CITY_BROKEN_CONCRETE);
			emit_outcrop(cid++, to_world(ca * rad, ly, sa * rad), dir_world(-ca, 0.0f, -sa), 6,
					range(h >> 4, 3.2f, 5.4f), range(h >> 12, 2.4f, 4.4f), range(h >> 16, 3.0f, 5.0f),
					mat, 0.55f, 0.48f, true, 16.0f);
		}
		// 2. Localized mechanical pods, steel struts & concrete climb-outcrops up lower/mid shaft (~52 x 4 = 208).
		for (int i = 0; i < 52; i++) {
			const uint32_t h = hash3(i, 26, 6, base_s);
			const float ly = range(h, 12.0f * S, 58.0f * S);
			const float ang = unit(h >> 8) * 2.0f * PI_F;
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float rad = shaft_r(ly) + 2.5f;
			const Vec3 start_w = to_world(ca * rad, ly, sa * rad);
			const Vec3 in_w = dir_world(-ca, 0.0f, -sa);
			if (i % 3 == 2) {
				emit_outcrop(cid++, start_w, in_w, 4,
						range(h >> 4, 1.8f, 3.0f), range(h >> 12, 1.5f, 2.4f), range(h >> 16, 1.8f, 2.8f),
						(i & 1) ? CITY_BROKEN_CONCRETE : CITY_CONCRETE, 0.35f, 0.50f, true, 14.0f);
			} else {
				const CityProp::Shape sh = (i % 3 == 0) ? CityProp::CYLINDER : CityProp::OBB;
				emit_debris_cluster(cid++, start_w, in_w, 4, 1.5f, 0.9f, 1.9f, sh,
						(i & 1) ? CITY_STEEL : CITY_RUSTED_STEEL, CITY_CONCRETE, 0.15f, 0.45f, true, 14.0f);
			}
		}
		// 3. Cohesive upper-altitude wind-sculpted ice & snow formations above y=55*S (~40 x 5 = 200).
		for (int i = 0; i < 40; i++) {
			const uint32_t h = hash3(i, 36, 6, base_s);
			const float ly = range(h, 56.0f * S, crown_y - 3.0f * S);
			const float ang = unit(h >> 8) * 2.0f * PI_F;
			const float ca = std::cos(ang), sa = std::sin(ang);
			const float rad = shaft_r(ly) + 2.5f;
			emit_outcrop(cid++, to_world(ca * rad, ly, sa * rad), dir_world(-ca, 0.0f, -sa), 5,
					range(h >> 4, 2.2f, 4.0f), range(h >> 12, 1.6f, 3.0f), range(h >> 16, 2.0f, 3.6f),
					(i & 1) ? CITY_SNOW : CITY_ICE, 0.45f, 0.48f, true, 14.0f);
		}
	}
}

// Construction-time legacy probe for scatter placement only. This mirrors the old probe geometry at a given probe
// cell (2.0 m for snapping, 0.5 m for the prop seating check) so prop positions on fixed seeds stay byte-identical.
// It is never part of the terrain SDF or the near/far voxel field.
void probe_solid_building(Nearest &n, const Vec3 &lp, float x0, float z0, float x1, float z1, float y0, float roof,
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

void probe_island(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	const float plaza_y = (4.5f + (float)(poi.id % 4)) * S;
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
		const float local_top = (r_norm < 0.72f) ? plaza_y : (plaza_y - 1.8f * S);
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
	// Waterline rubber fender pockets on the outer dock sides.
	n.add(box(lp, rx + 1.1f, 0.2f, 2.2f, rx + 2.5f, 2.6f, 2.95f), CITY_RUBBER);
	n.add(box(lp, rx + 1.1f, 0.2f, -2.95f, rx + 2.5f, 2.6f, -2.2f), CITY_RUBBER);
	if (cell <= 1.5f) {
		for (int p = 0; p < 2; p++) {
			const float px = rx * 0.72f + p * 3.8f;
			n.add(box(lp, px - 0.65f, BED, -2.3f, px + 0.65f, 2.6f, -1.1f), CITY_TIMBER);
			n.add(box(lp, px - 0.65f, BED, 1.1f, px + 0.65f, 2.6f, 2.3f), CITY_TIMBER);
		}
		// Weathered concrete seawall quay blocks flanking the dock landing.
		n.add(box(lp, rx * 0.35f, 0.0f, -5.2f * S, rx * 0.75f, plaza_y + 0.8f, -2.8f), CITY_WEATHERED_STONE);
		n.add(box(lp, rx * 0.35f, 0.0f, 2.8f, rx * 0.75f, plaza_y + 0.6f, 5.0f * S), CITY_BROKEN_CONCRETE);
	}
	// 2-3 detailed tilted/upright solid ruined buildings rising out of the island plaza.
	const int bcount = 2 + (int)((poi.id >> 3) % 2);
	for (int i = 0; i < bcount; i++) {
		const uint32_t bh = hash3(i, 11, (int)poi.id, 503u);
		const float bw = (7.5f + (float)(bh % 5)) * S, bd = (7.5f + (float)((bh >> 4) % 5)) * S;
		const float ox = (i == 0) ? -rx * 0.25f : ((i == 1) ? rx * 0.22f : -rx * 0.08f);
		const float oz = (i == 0) ? -rz * 0.22f : ((i == 1) ? rz * 0.20f : rz * 0.26f);
		const float bx = ox - bw * 0.5f, bz = oz - bd * 0.5f;
		const float broof = (i == 0) ? poi.roof_y
				: std::min(poi.roof_y - 2.5f * S, plaza_y + (8.5f + (float)((bh >> 8) % 8)) * S);
		probe_solid_building(n, lp, bx, bz, bx + bw, bz + bd, plaza_y - 2.5f * S, broof, bh, cell,
				i == 0 ? 0.24f : 0.36f, i > 0);
	}
}

void probe_ruin_cluster(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
	// Submerged rubble & moss-stone reef linking the cluster.
	const float reef = box(lp, -rx, BED, -rz, rx, 1.8f, rz);
	n.add(reef, lp.y > 0.2f ? CITY_MOSS_STONE : CITY_RUBBLE);
	// Main central ruined monolith + 2 leaning flanking towers that lean inward into varied voxel triangles.
	const float mw = rx * 1.1f, md = rz * 1.1f;
	probe_solid_building(n, lp, -mw * 0.5f, -md * 0.5f, mw * 0.5f, md * 0.5f, BED, poi.roof_y, poi.id, cell, 0.22f, false);
	const uint32_t h1 = hash3(1, 7, (int)poi.id, 509u);
	probe_solid_building(n, lp, -rx + 0.5f * S, -rz + 0.5f * S, -rx + 10.5f * S, -rz + 10.5f * S, BED, poi.roof_y * 0.72f, h1 | 1u, cell, 0.42f, true);
	const uint32_t h2 = hash3(2, 7, (int)poi.id, 509u);
	probe_solid_building(n, lp, rx - 10.5f * S, rz - 10.5f * S, rx - 0.5f * S, rz - 0.5f * S, BED, poi.roof_y * 0.58f, h2 | 2u, cell, 0.42f, true);
}

void probe_ship(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	// Apply subtle deterministic roll & pitch so the freighter lists in the sea.
	const float roll = (((poi.id & 1) ? 1.0f : -1.0f) * (0.09f + 0.08f * unit(poi.id >> 8)));
	const float pitch = (((poi.id & 2) ? 1.0f : -1.0f) * (0.04f + 0.05f * unit(poi.id >> 16)));
	const float cr = std::cos(roll), sr = std::sin(roll);
	const float cp = std::cos(pitch), sp = std::sin(pitch);
	const float cy = lp.y - 6.0f * S;
	const float rx_x = cp * lp.x - sp * cy;
	const float ry_1 = sp * lp.x + cp * cy;
	const Vec3 sp_p(rx_x, cr * ry_1 - sr * lp.z + 6.0f * S, sr * ry_1 + cr * lp.z);

	const float hl = poi.size.x * 0.5f, hb = poi.size.z * 0.5f;
	const float deck_y = (9.5f + (float)(poi.id % 3)) * S;
	// Tapered bow half-beam for lx > 0.15 * hl.
	const float bow_t = std::clamp((sp_p.x - hl * 0.15f) / (hl * 0.85f), 0.0f, 1.0f);
	const float beam_here = std::max(1.2f, hb * (1.0f - 0.85f * bow_t * bow_t));
	float hull = box(sp_p, -hl, poi.base_y, -beam_here, hl, deck_y, beam_here);
	// Raised bow forecastle deck.
	if (sp_p.x > hl * 0.42f) {
		hull = std::min(hull, box(sp_p, hl * 0.45f, deck_y - 0.5f, -beam_here, hl, deck_y + 2.2f * S, beam_here));
	}
	// Horizontal hull strake/rib relief & 2 shallow recessed midship cargo holds.
	if (cell <= 1.5f) {
		const float fy = std::fabs(sp_p.y - std::round(sp_p.y / 2.6f) * 2.6f);
		if (fy < 0.45f && sp_p.y < deck_y - 0.8f && sp_p.y > poi.base_y + 1.0f) {
			hull = std::min(hull, box(sp_p, -hl, sp_p.y - 0.4f, -(beam_here + 0.45f), hl, sp_p.y + 0.4f, beam_here + 0.45f));
		}
		// 2 shallow recessed cargo hold wells along midship (hull stays solid below deck_y - 2.0).
		const float h1 = box(sp_p, -hl * 0.22f, deck_y - 2.0f * S, -(hb * 0.58f), hl * 0.08f, deck_y + 1.2f, hb * 0.58f);
		const float h2 = box(sp_p, hl * 0.16f, deck_y - 2.0f * S, -(hb * 0.52f), hl * 0.38f, deck_y + 1.2f, hb * 0.52f);
		hull = std::max(hull, -std::min(h1, h2));
	}
	if (hull < cell * 2.0f) {
		uint8_t hm = CITY_RUSTED_STEEL;
		if (sp_p.y >= deck_y - 1.1f) hm = CITY_TIMBER;
		else if (sp_p.y < 1.8f && sp_p.y > -2.0f) hm = CITY_SLUDGE;
		else if (sp_p.y > deck_y - 3.2f) hm = CITY_STEEL;
		n.add(hull, hm);
	}
	// Waterline rubber fender pads hugging both hull flanks.
	for (int side = -1; side <= 1; side += 2) {
		const float z0 = side > 0 ? hb - 0.2f : -(hb + 1.2f);
		const float z1 = side > 0 ? hb + 1.2f : -(hb - 0.2f);
		n.add(box(sp_p, -hl * 0.15f, 0.2f, z0, hl * 0.15f, 2.8f, z1), CITY_RUBBER);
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
	const float bridge_top = poi.roof_y - 1.5f * S;
	const float bridge_mid = deck_y + (bridge_top - deck_y) * 0.55f;
	// Lower deckhouse tier.
	const float b_lo = box(sp_p, bx0, deck_y - 0.5f, -bz, bx1, bridge_mid, bz);
	n.add(b_lo, CITY_STEEL);
	// Upper wheelhouse tier with overhanging bridge wings & 1.2 m recessed 3D window band.
	const float wing_z = bz + 1.4f * S;
	const float b_hi_shell = box(sp_p, bx0 + 1.2f * S, bridge_mid - 0.4f, -wing_z, bx1 + 0.6f * S, bridge_top, wing_z);
	const float b_hi_core = box(sp_p, bx0 + 1.2f * S + 1.2f, bridge_mid - 0.4f, -(wing_z - 1.2f), bx1 + 0.6f * S - 1.2f, bridge_top - 0.8f, wing_z - 1.2f);
	if (cell <= 1.5f) {
		const float win_cut = box(sp_p, bx0 + 0.5f, bridge_top - 3.2f, -(wing_z + 0.5f), bx1 + 0.6f * S + 0.6f, bridge_top - 1.2f, wing_z + 0.5f);
		const float b_hi_carved = std::max(b_hi_shell, -win_cut);
		if (b_hi_core < b_hi_carved) n.add(b_hi_core, CITY_CHAR);
		else n.add(b_hi_carved, CITY_STEEL);
	} else {
		n.add(b_hi_shell, CITY_STEEL);
	}
	// Chunky cylindrical smokestack behind wheelhouse + radar mast.
	const float sx = bx0 + 2.4f * S;
	const float stack_r = std::sqrt((sp_p.x - sx) * (sp_p.x - sx) + sp_p.z * sp_p.z) - 1.7f * S;
	const float stack_y = std::max(bridge_mid - sp_p.y, sp_p.y - (bridge_top + 3.2f * S));
	const float stack_sd = std::sqrt(std::max(stack_r, 0.0f) * std::max(stack_r, 0.0f) + std::max(stack_y, 0.0f) * std::max(stack_y, 0.0f)) +
			std::min(std::max(stack_r, stack_y), 0.0f);
	n.add(stack_sd, sp_p.y > bridge_top + 2.0f * S ? CITY_CHAR : CITY_RUSTED_STEEL);
	// Stepped foremast + cross-yard + angled crane boom near bow.
	const float fx = hl * 0.32f;
	n.add(box(sp_p, fx - 1.1f * S, deck_y - 0.5f, -1.1f * S, fx + 1.1f * S, deck_y + 10.0f * S, 1.1f * S), CITY_RUSTED_STEEL);
	n.add(box(sp_p, fx - 0.8f * S, deck_y + 6.5f * S, -4.2f * S, fx + 0.8f * S, deck_y + 7.9f * S, 4.2f * S), CITY_STEEL);
}

void probe_wall(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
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
			if (cell <= 1.5f && bay_dx < eff_w - 0.3f && lp.y > 4.8f && lp.y < crown_y - 5.4f) {
				const float bcx = (std::round(lp.x / rib_period - 0.5f) + 0.5f) * rib_period;
				const float pane_z = thick - bay_depth - 0.15f;
				const float pane = box(Vec3(lp.x - bcx, lp.y, std::fabs(lp.z) - pane_z), -(eff_w - 0.4f), 4.6f, -0.3f,
						eff_w - 0.4f, crown_y - 5.4f, 0.3f);
				n.add(pane, CITY_GLASS);
			}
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
		if (std::fabs(lp.x - bx) < 7.0f * S) {
			const float b_top = poi.roof_y + 6.0f * S;
			const float bast = box(lp, bx - 4.8f * S, crown_y - 8.0f * S, -(thick + 2.4f * S), bx + 4.8f * S, b_top, thick + 2.4f * S);
			if (bast < sd) {
				sd = bast;
				in_bastion = true;
			}
		}
	}

	// Jagged battle breach notched into the upper wall (kept away from bastions & center).
	const float breach_x = breach_side * hx * 0.52f;
	const float b_noise = noise3(lp.x * 0.16f / S, lp.y * 0.16f / S, lp.z * 0.16f / S, poi.id + 401u) * 3.0f * S;
	const float breach = box(lp, breach_x - 5.5f * S, crown_y - 10.5f * S, -hz - 4.0f * S, breach_x + 5.5f * S,
			poi.roof_y + 3.0f * S, hz + 4.0f * S) + b_noise;
	sd = std::max(sd, -breach);

	if (sd >= cell * 1.5f) return;
	uint8_t m = in_bastion ? CITY_WEATHERED_STONE : CITY_CONCRETE;
	if (lp.y < 2.0f && lp.y > -2.5f) m = CITY_MOSS_STONE;
	else if (std::fabs(breach) < 2.5f) m = CITY_BROKEN_CONCRETE; // a broken edge: detail
	else if (std::fabs(lp.y - walk_y) < 1.1f && std::fabs(lp.z) > thick - 0.2f) m = CITY_STEEL;
	else if (lp.y >= crown_y - 1.0f && std::fabs(lp.z) < thick - 1.9f && !in_bastion) m = CITY_STEEL;
	else if (cell <= 1.5f && lp.y > crown_y - 12.0f * S && noise3(lp.x * 0.14f, lp.y * 0.05f, lp.z * 0.14f, poi.id + 77u) > 0.32f)
		m = CITY_OVERGROWTH;
	n.add(sd, m);
}

void probe_floating_island(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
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
	// Glass windbreak panes on the deck barriers and a small rubber maintenance cache.
	n.add(box(lp, -rx * 0.55f, top_y + 1.4f, 2.85f, rx * 0.55f, top_y + 3.2f, 3.1f), CITY_GLASS);
	n.add(box(lp, -rx * 0.55f, top_y + 1.4f, -3.1f, rx * 0.55f, top_y + 3.2f, -2.85f), CITY_GLASS);
	if ((poi.id & 1u) == 0u)
		n.add(box(lp, rx * 0.50f, top_y + 0.4f, -1.0f, rx * 0.66f, top_y + 1.2f, 1.0f), CITY_RUBBER);
	// Detailed tilted waffle-grid ruined building stub on the floating plaza.
	const float bw = rx * 0.74f, bd = rz * 0.74f;
	probe_solid_building(n, lp, -bw * 0.5f, -bd * 0.5f, bw * 0.5f, bd * 0.5f, top_y - 1.5f, poi.roof_y,
			poi.id + 19u, cell, 0.22f, false);
}

void probe_spire(Nearest &n, const CityPOI &poi, const Vec3 &lp, float cell) {
	const float crown_y = poi.roof_y - 18.0f * S;
	const float t = std::clamp((lp.y - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f);
	const float core_r = (6.8f - 2.2f * t) * S;

	// Main chamfered octagonal reinforced concrete shaft with recessed vertical truss bays & collar rings.
	if (lp.y <= crown_y + cell) {
		const float sq = box(lp, -core_r, BED, -core_r, core_r, crown_y, core_r);
		const float oct = (std::fabs(lp.x) + std::fabs(lp.z)) * 0.7071f - (core_r * 1.18f);
		float shaft = std::max(sq, oct);
		// Recessed vertical truss bays (1.2 m deep), repeating every 8 m across the shaft faces between collar rings.
		if (cell <= 1.5f && lp.y > 4.0f && lp.y < crown_y - 4.0f) {
			const float cy = lp.y - std::floor(lp.y / 14.0f) * 14.0f;
			if (cy > 2.4f && cy < 12.2f) {
				const float bay_depth = 1.2f;
				const float rep_x = std::fabs(lp.x - std::floor(lp.x / 8.0f) * 8.0f - 4.0f);
				const float rep_z = std::fabs(lp.z - std::floor(lp.z / 8.0f) * 8.0f - 4.0f);
				const float bay_x = std::max(rep_x - 2.6f, (core_r - bay_depth) - std::fabs(lp.z));
				const float bay_z = std::max(rep_z - 2.6f, (core_r - bay_depth) - std::fabs(lp.x));
				const float bay_y = std::max(2.6f - cy, cy - 12.0f);
				const float bay = std::max(bay_y, std::min(bay_x, bay_z));
				shaft = std::max(shaft, -bay);
			}
		}
		uint8_t m = CITY_CONCRETE;
		// Upper-altitude slick ice / snow / permafrost crusts for high-stake climbing.
		if (lp.y > 55.0f * S) {
			const float cn = noise3(lp.x * 0.12f, lp.y * 0.10f, lp.z * 0.12f, poi.id + 901u);
			if (cn > 0.28f) m = (lp.y > 75.0f * S) ? CITY_SNOW : CITY_ICE;
			else if (cn > 0.12f) m = (lp.y > 72.0f * S) ? CITY_ICE : CITY_PERMAFROST;
		} else if (lp.y < 2.5f) {
			m = CITY_MOSS_STONE;
		}
		n.add(shaft, m);
		// Vertical glass panes between the collar rings on all four faces.
		if (cell <= 1.5f) {
			const float gy = std::floor(lp.y / 14.0f) * 14.0f;
			if (lp.y >= gy + 5.0f && lp.y <= gy + 11.4f) {
				const float gw = 4.0f, r_in = core_r - 0.8f, r_out = core_r + 0.35f;
				n.add(box(lp, r_in, gy + 5.0f, -gw, r_out, gy + 11.4f, gw), CITY_GLASS);
				n.add(box(lp, -r_out, gy + 5.0f, -gw, -r_in, gy + 11.4f, gw), CITY_GLASS);
				n.add(box(lp, -gw, gy + 5.0f, r_in, gw, gy + 11.4f, r_out), CITY_GLASS);
				n.add(box(lp, -gw, gy + 5.0f, -r_out, gw, gy + 11.4f, -r_in), CITY_GLASS);
			}
		}

		// Horizontal mechanical collar rings every 14 m up the spire.
		const float collar_d = std::fabs(lp.y - std::round(lp.y / 14.0f) * 14.0f);
		if (lp.y > 6.0f && lp.y < crown_y - 3.0f && collar_d < 1.8f) {
			const float cr_r = core_r + 1.5f;
			n.add(box(lp, -cr_r, lp.y - 1.2f, -cr_r, cr_r, lp.y + 1.2f, cr_r), CITY_RUSTED_STEEL);
		}

		// 4 bold vertical steel exoskeleton ribs jutting out along +-X and +-Z.
		const float fin_r = core_r + 2.4f * S, fin_w = 1.2f * S;
		n.add(box(lp, -fin_r, BED, -fin_w, fin_r, crown_y - 1.0f, fin_w), CITY_STEEL);
		n.add(box(lp, -fin_w, BED, -fin_r, fin_w, crown_y - 1.0f, fin_r), CITY_RUSTED_STEEL);

		// Cantilevered observation decks, each its first size (11 m wide, 6 m out past the shaft), WORLD_SCALE times as
		// many so the climb keeps its rhythm: rest stops ~35 m apart.
		const int decks = (int)(5 * S);
		for (int k = 0; k < decks; k++) {
			const float dy = 16.0f * S + k * ((crown_y - 24.0f * S) / (decks - 0.5f));
			if (std::fabs(lp.y - dy) > 5.0f + cell) continue;
			const float dr = (6.8f - 2.2f * std::clamp((dy - BED) / std::max(1.0f, crown_y - BED), 0.0f, 1.0f)) * S;
			const float side = (k & 1) ? 1.0f : -1.0f;
			const bool along_x = (k & 2) == 0;
			const float out0 = side > 0 ? dr - 1.0f : -(dr + 6.0f), out1 = side > 0 ? dr + 6.0f : -(dr - 1.0f);
			const float dx0 = along_x ? out0 : -5.5f, dx1 = along_x ? out1 : 5.5f;
			const float dz0 = along_x ? -5.5f : out0, dz1 = along_x ? 5.5f : out1;
			n.add(box(lp, dx0, dy - 1.8f, dz0, dx1, dy + 0.5f, dz1),
					dy > 68.0f * S ? CITY_SNOW : CITY_STEEL);
			// Underside tapered support bracket, under the inner part of the deck.
			const float in0 = side > 0 ? dr - 1.0f : -(dr + 3.5f), in1 = side > 0 ? dr + 3.5f : -(dr - 1.0f);
			n.add(box(lp, along_x ? in0 : -4.0f, dy - 3.6f, along_x ? -4.0f : in0, along_x ? in1 : 4.0f, dy - 1.5f,
						  along_x ? 4.0f : in1), CITY_RUSTED_STEEL);
			if (cell <= 1.5f) {
				const float lip_out = box(lp, dx0, dy + 0.2f, dz0, dx1, dy + 1.5f, dz1);
				const float lip_in = box(lp, dx0 + 1.1f, dy - 0.2f, dz0 + 1.1f, dx1 - 1.1f, dy + 2.0f, dz1 - 1.1f);
				n.add(std::max(lip_out, -lip_in), CITY_STEEL);
			}
		}
	}

	// Wide stepped crown platform at crown_y with perimeter crenellations.
	const float cw = 8.2f * S, cu = 6.5f * S;
	n.add(box(lp, -cw, crown_y - 2.6f * S, -cw, cw, crown_y + 0.5f, cw), CITY_WEATHERED_STONE);
	n.add(box(lp, -cu, crown_y - 4.2f * S, -cu, cu, crown_y - 2.2f * S, cu), CITY_RUSTED_STEEL);
	if (cell <= 1.5f && lp.y >= crown_y && lp.y <= crown_y + 2.0f) {
		const float c_out = box(lp, -cw, crown_y + 0.2f, -cw, cw, crown_y + 1.8f, cw);
		const float c_in = box(lp, -(cw - 1.4f), crown_y - 0.2f, -(cw - 1.4f), cw - 1.4f, crown_y + 2.2f, cw - 1.4f);
		n.add(std::max(c_out, -c_in), CITY_SNOW);
	}
	// High rubber maintenance cache on the crown deck.
	n.add(box(lp, -1.5f * S, crown_y + 0.5f * S, 3.0f * S, 1.5f * S, crown_y + 1.4f * S, 5.0f * S), CITY_RUBBER);
	// Twin chunky antenna masts rising +18 m above the crown with 3 cross-braces.
	n.add(box(lp, -5.5f * S, crown_y, -1.1f * S, -3.3f * S, poi.roof_y, 1.1f * S), CITY_RUSTED_STEEL);
	n.add(box(lp, 3.3f * S, crown_y, -1.1f * S, 5.5f * S, poi.roof_y, 1.1f * S), CITY_STEEL);
	n.add(box(lp, -5.5f * S, poi.roof_y - 5.0f * S, -0.9f * S, 5.5f * S, poi.roof_y - 3.2f * S, 0.9f * S), CITY_STEEL);
	n.add(box(lp, -5.5f * S, poi.roof_y - 10.5f * S, -0.9f * S, 5.5f * S, poi.roof_y - 9.0f * S, 0.9f * S), CITY_RUSTED_STEEL);
	n.add(box(lp, -5.5f * S, poi.roof_y - 15.2f * S, -0.9f * S, 5.5f * S, poi.roof_y - 13.8f * S, 0.9f * S), CITY_STEEL);
}

void eval_poi_macro_probe(Nearest &local, const CityPOI &poi, const Vec3 &p, float cell) {
	const float dx = p.x - poi.center.x, dz = p.z - poi.center.z;
	const float c = std::cos(-poi.yaw), s = std::sin(-poi.yaw);
	const Vec3 lp(c * dx - s * dz, p.y, s * dx + c * dz);

	switch (poi.kind) {
		case CityPOI::ISLAND: probe_island(local, poi, lp, cell); break;
		case CityPOI::SHIP: probe_ship(local, poi, lp, cell); break;
		case CityPOI::WALL: probe_wall(local, poi, lp, cell); break;
		case CityPOI::FLOATING_ISLAND: probe_floating_island(local, poi, lp, cell); break;
		case CityPOI::SPIRE: probe_spire(local, poi, lp, cell); break;
		case CityPOI::RUIN_CLUSTER: probe_ruin_cluster(local, poi, lp, cell); break;
		case CityPOI::SKYLINE: {
			const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
			// Craggy rubble/cliff waterline footing so densely packed buildings merge at their bases.
			if (lp.y <= 4.5f + cell * 2.0f) {
				const float crag = cell <= 2.5f
						? noise3(lp.x * 0.14f, lp.y * 0.18f, lp.z * 0.14f, poi.id + 47u) * 1.6f
						: 0.0f;
				const float foot = box(lp, -(hx + 2.2f), BED, -(hz + 2.2f), hx + 2.2f, 2.6f + crag, hz + 2.2f);
				local.add(foot, lp.y > 0.4f ? ((poi.id & 1u) ? CITY_MOSS_STONE : CITY_BROKEN_CONCRETE) : CITY_CLIFF_ROCK);
			}
			probe_solid_building(local, lp, -hx, -hz, hx, hz, poi.base_y, poi.roof_y, poi.id, cell, 0.28f, false);
			break;
		}
	}
}

struct ActivePOI {
	const CityPOI *poi = nullptr;
	std::vector<const CityProp *> carves;
	std::vector<const CityProp *> adds;
};

// The sea bed and the rotated Starter Pier.
void add_ground(Nearest &n, const Vec3 &p, uint32_t seed, float pier_yaw) {
	const float bed = p.y - BED - (p.y < BED + 4 ? noise3(p.x / 9, 0.5f, p.z / 9, seed + SEED_BED) : 0.0f);
	n.add_b(bed, CITY_RUBBLE, lbd(bed, LB_BED, 1.0f));
	const float c = std::cos(pier_yaw), s = std::sin(pier_yaw);
	const Vec3 lp(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
	// Stone jetty head: local [-4, 4] x [-4, 4], from BED - 8 to y = 2.0.
	n.add(box(lp, -4.0f, BED - 8.0f, -4.0f, 4.0f, 2.0f, 4.0f), CITY_FOUNDATION);
	// Timber walkway extending toward the anchor island.
	n.add(box(lp, 4.0f, 1.2f, -2.25f, 12.0f, 2.0f, 2.25f), CITY_TIMBER);
	// Four pilings down to the sea bed.
	for (float px : {5.5f, 10.8f})
		for (float pz : {-1.85f, 1.85f}) {
			const uint8_t pm = px < 8.0f ? CITY_TIMBER : CITY_WEATHERED_STONE;
			n.add(box(lp, px - 0.45f, BED, pz - 0.45f, px + 0.45f, 1.2f, pz + 0.45f), pm);
		}
	// Weathered stone plinth at the pier tip (top y = 3.0).
	n.add(box(lp, 9.5f, 2.0f, -1.0f, 11.5f, 3.0f, 1.0f), CITY_WEATHERED_STONE);
}

// The POIs whose bounds touch the box, each with only the props that can reach into it: what a block, or a column
// searched top-down, needs to look at. Returns how many of `active` are filled.
size_t gather_active(const std::vector<const CityPOI *> &near, float bx0, float by0, float bz0, float bx1, float by1,
		float bz1, std::vector<ActivePOI> &active) {
	size_t active_count = 0;
	for (const CityPOI *p : near) {
		if (bx1 < p->bmin.x - REACH_1 || bx0 > p->bmax.x + REACH_1 ||
				by1 < p->bmin.y - REACH_1 || by0 > p->bmax.y + REACH_1 ||
				bz1 < p->bmin.z - REACH_1 || bz0 > p->bmax.z + REACH_1)
			continue;
		if (active_count == active.size()) active.emplace_back();
		ActivePOI &ap = active[active_count++];
		ap.poi = p;
		ap.carves.clear();
		ap.adds.clear();
		for (const CityProp &pr : p->props) {
			const float m = prop_reach_margin(pr);
			if (bx1 < pr.bmin.x - m || bx0 > pr.bmax.x + m ||
					by1 < pr.bmin.y - m || by0 > pr.bmax.y + m ||
					bz1 < pr.bmin.z - m || bz0 > pr.bmax.z + m)
				continue;
			if (pr.carve) ap.carves.push_back(&pr);
			else ap.adds.push_back(&pr);
		}
	}
	return active_count;
}

void eval_poi_macro(Nearest &local, const CityPOI &poi, const Vec3 &p) {
	const float dx = p.x - poi.center.x, dz = p.z - poi.center.z;
	const float c = std::cos(-poi.yaw), s = std::sin(-poi.yaw);
	const Vec3 lp(c * dx - s * dz, p.y, s * dx + c * dz);

	switch (poi.kind) {
		case CityPOI::ISLAND: add_island(local, poi, lp); break;
		case CityPOI::SHIP: add_ship(local, poi, lp); break;
		case CityPOI::WALL: add_wall(local, poi, lp); break;
		case CityPOI::FLOATING_ISLAND: add_floating_island(local, poi, lp); break;
		case CityPOI::SPIRE: add_spire(local, poi, lp); break;
		case CityPOI::RUIN_CLUSTER: add_ruin_cluster(local, poi, lp); break;
		case CityPOI::SKYLINE: {
			const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
			// Craggy rubble/cliff waterline footing so densely packed buildings merge at their bases.
			const float crag = noise3(lp.x * 0.14f, lp.y * 0.18f, lp.z * 0.14f, poi.id + 47u) * 1.6f;
			const float foot = box(lp, -(hx + 2.2f), BED, -(hz + 2.2f), hx + 2.2f, 2.6f + crag, hz + 2.2f);
			local.add_b(foot, lp.y > 0.4f ? ((poi.id & 1u) ? CITY_MOSS_STONE : CITY_BROKEN_CONCRETE) : CITY_CLIFF_ROCK,
					lbd(foot, LB_CRAG));
			add_solid_building(local, lp, -hx, -hz, hx, hz, poi.base_y, poi.roof_y, poi.id, 0.28f, false);
			break;
		}
	}
}

inline void eval_add_prop(Nearest &rocks, Nearest &foliage, Nearest &crisp, const CityProp &pr, const Vec3 &p,
		float &bound_min) {
	float b = 0.0f;
	const float pd = eval_prop(pr, p, b);
	bound_min = std::min(bound_min, b);
	const float thresh = REACH_2 + (pr.blend_k > 0.0f ? (pr.blend_k + ROCK_GROUND_BLEND_MAX) : 0.0f);
	if (pd >= thresh) return;
	if (pr.blend_k > 0.01f) {
		if (is_foliage_mat(pr.material)) foliage.add_smooth(pd, pr.material, pr.blend_k, b);
		else rocks.add_smooth(pd, pr.material, pr.blend_k, b);
	} else {
		crisp.add_b(pd, pr.material, b);
	}
}

inline void finish_poi_merge(Nearest &n, Nearest &local, const Nearest &rocks, const Nearest &foliage, const Nearest &crisp,
		float bound_min) {
	if (rocks.sd < 1e8f) {
		const float gk = macro_rock_blend_k(local.m);
		local.add_smooth(rocks.sd, rocks.m, gk, rocks.bd);
	}
	n.add_b(local.sd, local.m, local.bd);
	if (foliage.sd < 1e8f) n.add_b(foliage.sd, foliage.m, foliage.bd);
	if (crisp.sd < 1e8f) n.add_b(crisp.sd, crisp.m, crisp.bd);
	n.add_bound(bound_min);
}

void add_poi(Nearest &n, const CityPOI &poi, const Vec3 &p) {
	if (p.x < poi.bmin.x - REACH_1 || p.x > poi.bmax.x + REACH_1 ||
			p.y < poi.bmin.y - REACH_1 || p.y > poi.bmax.y + REACH_1 ||
			p.z < poi.bmin.z - REACH_1 || p.z > poi.bmax.z + REACH_1)
		return;

	Nearest local;
	eval_poi_macro(local, poi, p);

	// Apply subtractive PEAK carve props to the POI's macro monolith.
	for (const CityProp &pr : poi.props) {
		if (!pr.carve) continue;
		float b = 0.0f;
		const float cd = eval_prop(pr, p, b);
		local.add_bound(b);
		if (cd < REACH_2) local.sd = std::max(local.sd, -cd);
	}

	// Apply additive PEAK scattered props: rock outcrops fuse smoothly with each other and root into
	// natural macro terrain; foliage canopies fuse smoothly with each other; slabs/girders stay crisp.
	Nearest rocks, foliage, crisp;
	float bound_min = 1e9f;
	for (const CityProp &pr : poi.props) {
		if (pr.carve) continue;
		eval_add_prop(rocks, foliage, crisp, pr, p, bound_min);
	}
	finish_poi_merge(n, local, rocks, foliage, crisp, bound_min);
}

void add_poi_active(Nearest &n, const ActivePOI &ap, const Vec3 &p) {
	const CityPOI &poi = *ap.poi;
	if (p.x < poi.bmin.x - REACH_1 || p.x > poi.bmax.x + REACH_1 ||
			p.y < poi.bmin.y - REACH_1 || p.y > poi.bmax.y + REACH_1 ||
			p.z < poi.bmin.z - REACH_1 || p.z > poi.bmax.z + REACH_1)
		return;

	Nearest local;
	eval_poi_macro(local, poi, p);

	for (const CityProp *pr : ap.carves) {
		float b = 0.0f;
		const float cd = eval_prop(*pr, p, b);
		local.add_bound(b);
		if (cd < REACH_2) local.sd = std::max(local.sd, -cd);
	}

	Nearest rocks, foliage, crisp;
	float bound_min = 1e9f;
	for (const CityProp *pr : ap.adds) {
		eval_add_prop(rocks, foliage, crisp, *pr, p, bound_min);
	}
	finish_poi_merge(n, local, rocks, foliage, crisp, bound_min);
}

} // namespace

CityTerrain::CityTerrain(uint32_t p_seed) : seed(p_seed) {
	static std::atomic<uint64_t> next_id{1};
	instance_id = next_id.fetch_add(1, std::memory_order_relaxed);
	for (uint32_t a = 0; a < ATTEMPTS && !fair; a++) fair = lay_out(a);
	for (CityPOI &poi : pois) scatter_poi_props(poi, seed);
	place_challenges();
	place_pedestals();
	place_chests();
	// Conservative global vertical bounds from the finished layout (props include scattered, pedestal and mound props).
	float top = SKYLINE_TOP_Y;
	for (const CityPOI &poi : pois) {
		top = std::max(top, poi.bmax.y);
		for (const CityProp &pr : poi.props) top = std::max(top, pr.bmax.y);
	}
	feature_ceiling = top + FEATURE_MARGIN;
	solid_floor = SOLID_BELOW_Y;
}

int CityTerrain::uniform_region(const Vec3 &lo, const Vec3 &hi) const {
	if (lo.y > feature_ceiling) return 1;
	if (hi.y < solid_floor) return 2;
	return 0;
}

bool CityTerrain::lay_out(uint32_t attempt) {
	pois.clear();
	challenge_anchors.clear();
	challenge_chest_plans.clear();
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
							 float by_lo, float by_hi, float h_lo, float h_hi, bool tangent_yaw,
							 bool prefer_open_water = true, float top_lo = -1.0f, float top_hi = -1.0f) -> bool {
		for (int t = 0; t < 80; t++) {
			const uint32_t h1 = hash3(slot, t * 3 + 1, (int)kind, s);
			const uint32_t h2 = hash3(slot, t * 3 + 2, (int)kind, s);
			const uint32_t h3 = hash3(slot, t * 3 + 3, (int)kind, s);
			const float jit = (t < 48) ? jitter_rad : std::min(PI_F, jitter_rad * 2.0f);
			const float ang = base_angle + (unit(h1) * 2.0f - 1.0f) * jit;
			const float rad = range(h1 >> 16, r_lo, r_hi) * S;
			CityPOI p;
			p.kind = kind;
			p.tier = tier;
			p.id = h3;
			p.center = Vec3(snap(std::cos(ang) * rad), 0.0f, snap(std::sin(ang) * rad));
			// Prefer open-water bays between dense building-triangle ridges on early tries so POIs
			// naturally sit in lakes/channels framed by the skyscraper mountains.
			if (prefer_open_water && t < 40 && triangle_ridge_field(p.center.x, p.center.z, seed) > 0.56f) continue;
			p.size.x = snap(range(h2, sx_lo, sx_hi) * S);
			p.size.z = snap(range(h2 >> 16, sz_lo, sz_hi) * S);
			// Floating island and spire tops are absolute design bands (metres above y=0), independent of
			// WORLD_SCALE; the bounds pad stays inside the band so the exposed AABB top is too.
			if (top_hi > 0.0f) {
				p.roof_y = snap(range(h3, top_lo, top_hi - 2.5f * S));
				if (kind == CityPOI::FLOATING_ISLAND) {
					p.size.y = snap(range(h3 >> 16, h_lo, h_hi) * S);
					p.base_y = p.roof_y - p.size.y;
				} else {
					p.base_y = snap(range(h3, by_lo, by_hi));
					p.size.y = p.roof_y - p.base_y;
				}
			} else {
				p.base_y = snap(range(h3, by_lo, by_hi));
				p.size.y = snap(range(h3 >> 16, h_lo, h_hi) * S);
				p.roof_y = p.base_y + p.size.y;
			}
			p.center.y = (p.base_y + p.roof_y) * 0.5f;
			p.yaw = tangent_yaw ? (ang + PI_F * 0.5f + (unit(h1 >> 8) * 2.0f - 1.0f) * 0.35f)
								: (unit(h1 >> 8) * 2.0f * PI_F);
			compute_poi_bounds(p);
			if (!fits(p)) continue;
			pois.push_back(p);
			return true;
		}
		return false;
	};

	// Distance-scaled world-wide POI progression (no forced visibility checks — dense building-triangle
	// ranges organically shape sightlines everywhere):
	// 1. Spires (2): 1 primary Beacon Spire at mid-far range (holds backpack) + 1 taller Deep Frontier Spire far out,
	// tall enough to tower above every building-mountain ridge as BotW-style guidance landmarks.
	if (!try_place(CityPOI::SPIRE, 5, 0, turn, 0.45f, 235.0f, 325.0f, 16.0f, 18.0f, 16.0f, 18.0f,
				BED, BED, 0.0f, 0.0f, false, true, 215.0f, 250.0f))
		return false;
	if (!try_place(CityPOI::SPIRE, 5, 1, turn + PI_F, 0.85f, 385.0f, 490.0f, 16.0f, 20.0f, 16.0f, 20.0f,
				BED, BED, 0.0f, 0.0f, false, true, 250.0f, 290.0f))
		return false;

	// 2. Huge Walls (3-4): colossal outer-ring barriers in far high-stake territory (r = 260-460 m).
	const int wall_count = 3 + (int)(hash3(6, 2, 0, s) % 2);
	for (int i = 0; i < wall_count; i++) {
		const float ang = turn + 0.6f + i * (2.0f * PI_F / wall_count);
		if (!try_place(CityPOI::WALL, 3, 10 + i, ang, 0.55f, 260.0f, 460.0f, 64.0f, 86.0f, 10.0f, 14.0f,
					BED, BED, 64.0f, 84.0f, true))
			return false;
	}

	// 3. Islands (5-6): 3-4 near early-game Islands (r = 55-160 m) + 2 mid-range Islands (r = 165-295 m).
	const int near_islands = 3 + (int)(hash3(1, 2, 0, s) % 2);
	for (int i = 0; i < near_islands; i++) {
		const float ang = turn + 0.35f + i * (2.0f * PI_F / near_islands);
		if (!try_place(CityPOI::ISLAND, 1, 20 + i, ang, 0.50f, 56.0f, 160.0f, 24.0f, 34.0f, 24.0f, 34.0f,
					BED, BED, 28.0f, 36.0f, false))
			return false;
	}
	for (int i = 0; i < 2; i++) {
		const float ang = turn + 1.2f + i * PI_F;
		if (!try_place(CityPOI::ISLAND, 1, 25 + i, ang, 0.70f, 165.0f, 295.0f, 24.0f, 36.0f, 24.0f, 36.0f,
					BED, BED, 30.0f, 40.0f, false))
			return false;
	}

	// 4. Huge Static Voxel Ships (4-5): 3 mid-range freighters (r = 140-300 m) + 1-2 far freighters (r = 290-440 m).
	for (int i = 0; i < 3; i++) {
		const float ang = turn + 0.85f + i * (2.0f * PI_F / 3.0f);
		if (!try_place(CityPOI::SHIP, 2, 30 + i, ang, 0.65f, 140.0f, 300.0f, 38.0f, 50.0f, 12.0f, 16.0f,
					-4.0f, -4.0f, 22.0f, 28.0f, false))
			return false;
	}
	const int far_ships = 1 + (int)(hash3(2, 2, 0, s) % 2);
	for (int i = 0; i < far_ships; i++) {
		const float ang = turn + 1.9f + i * PI_F;
		if (!try_place(CityPOI::SHIP, 2, 35 + i, ang, 0.80f, 290.0f, 440.0f, 40.0f, 52.0f, 12.0f, 16.0f,
					-4.0f, -4.0f, 24.0f, 30.0f, false))
			return false;
	}

	// 5. Standalone Ruined Building Clusters (4-5): spread from near-mid out to deep waters (r = 85-380 m).
	const int ruin_count = 4 + (int)(hash3(3, 2, 0, s) % 2);
	for (int i = 0; i < ruin_count; i++) {
		const float ang = turn + 0.4f + i * (2.0f * PI_F / ruin_count);
		const float r_lo = (i < 2) ? 85.0f : 210.0f;
		const float r_hi = (i < 2) ? 160.0f : 380.0f;
		if (!try_place(CityPOI::RUIN_CLUSTER, 1, 40 + i, ang, 0.70f, r_lo, r_hi, 20.0f, 28.0f, 20.0f, 28.0f,
					BED, BED, 38.0f, 58.0f, false))
			return false;
	}

	// 6. Floating Islands (5-6): 2 mid-altitude (r = 150-290 m, tops 135-165 m) + 3-4 far high-altitude (r = 270-470 m,
	// tops 165-195 m).
	for (int i = 0; i < 2; i++) {
		const float ang = turn + 0.9f + i * PI_F;
		if (!try_place(CityPOI::FLOATING_ISLAND, 4, 50 + i, ang, 0.75f, 150.0f, 290.0f, 20.0f, 28.0f, 20.0f, 28.0f,
					0.0f, 0.0f, 14.0f, 18.0f, false, false, 135.0f, 165.0f))
			return false;
	}
	const int far_floats = 3 + (int)(hash3(4, 2, 0, s) % 2);
	for (int i = 0; i < far_floats; i++) {
		const float ang = turn + 0.3f + i * (2.0f * PI_F / far_floats);
		if (!try_place(CityPOI::FLOATING_ISLAND, 4, 55 + i, ang, 0.65f, 270.0f, 470.0f, 22.0f, 30.0f, 22.0f, 30.0f,
					0.0f, 0.0f, 14.0f, 18.0f, false, false, 165.0f, 195.0f))
			return false;
	}

	const CityPOI *anchor = nullptr;
	float best_d2 = 1e30f;
	for (const CityPOI &p : pois) {
		if (p.kind != CityPOI::ISLAND) continue;
		const float d2 = p.center.x * p.center.x + p.center.z * p.center.z;
		if (d2 < best_d2) { best_d2 = d2; anchor = &p; }
	}
	if (!anchor) {
		for (const CityPOI &p : pois) {
			if (p.kind == CityPOI::FLOATING_ISLAND || p.kind == CityPOI::SPIRE) continue;
			const float d2 = p.center.x * p.center.x + p.center.z * p.center.z;
			if (d2 < best_d2) { best_d2 = d2; anchor = &p; }
		}
	}
	starter_pier_yaw = anchor ? std::atan2(anchor->center.z, anchor->center.x) : 0.0f;
	starter_relic_point = Vec3(std::cos(starter_pier_yaw) * 10.5f, 4.0f, std::sin(starter_pier_yaw) * 10.5f);
	return true;
}

// World-wide noise-driven dense building-triangle field: everywhere `triangle_ridge_field()` rises above
// the waterline threshold, individual leaning ruined buildings pack at high density (up to ~95%) with
// heights stepping up toward the ridge peak, forming unique organic mountain-triangles across the entire map.
void CityTerrain::skyline(float x0, float z0, float x1, float z1, std::vector<CityPOI> &out) const {
	const int gx0 = (int)std::floor(x0 / BLDG_PITCH) - 2, gx1 = (int)std::floor(x1 / BLDG_PITCH) + 2;
	const int gz0 = (int)std::floor(z0 / BLDG_PITCH) - 2, gz1 = (int)std::floor(z1 / BLDG_PITCH) + 2;
	for (int gz = gz0; gz <= gz1; gz++) {
		for (int gx = gx0; gx <= gx1; gx++) {
			const uint32_t h = hash3(gx, 0, gz, seed + SEED_SKY);
			const float cx = (gx + 0.5f) * BLDG_PITCH + (unit(h >> 2) * 2.0f - 1.0f) * 4.5f * S;
			const float cz = (gz + 0.5f) * BLDG_PITCH + (unit(h >> 10) * 2.0f - 1.0f) * 4.5f * S;
			const float dist_sq = cx * cx + cz * cz;
			if (dist_sq < BLDG_FROM * BLDG_FROM) continue;
			const float dist = std::sqrt(dist_sq);
			// Smooth spawn-basin ramp: keep inner foothills lower (r = 78-165 m) so no mountain spawns
			// right in the player's face and hides the towering Beacon Spires from spawn.
			const float spawn_ramp = std::clamp((dist - BLDG_FROM) / (90.0f * S), 0.0f, 1.0f);

			const float ridge = triangle_ridge_field(cx, cz, seed);
			if (ridge < 0.48f) continue;
			const float t = std::clamp((ridge - 0.48f) / 0.36f, 0.0f, 1.0f);
			// Density ramps sharply from 22% at triangle fringes to 96% at mountain peaks.
			const float prob = (0.22f + 0.74f * std::pow(t, 0.7f)) * (0.35f + 0.65f * spawn_ramp);
			if (unit(h) > prob) continue;

			// Keep a clean navigable water bay / airspace around every placed macro POI (including below Floating Islands).
			const float poi_margin = 16.0f * S;
			bool near_poi = false;
			for (const CityPOI &p : pois) {
				if (cx >= p.bmin.x - poi_margin && cx <= p.bmax.x + poi_margin &&
						cz >= p.bmin.z - poi_margin && cz <= p.bmax.z + poi_margin) {
					near_poi = true;
					break;
				}
			}
			if (near_poi) continue;

			CityPOI b;
			b.kind = CityPOI::SKYLINE;
			b.center = Vec3(snap(cx), 0.0f, snap(cz));
			const float w = snap((12.0f + 5.0f * t + 4.0f * unit(h >> 8)) * S);
			const float d = snap((12.0f + 5.0f * t + 4.0f * unit(h >> 14)) * S);
			b.size = Vec3(w, 0.0f, d);
			b.base_y = BED - 4.0f;
			const float jitter_h = range(h >> 18, -5.0f, 11.0f);
			const float peak_scale = 0.25f + 0.75f * spawn_ramp;
			b.roof_y = snap(std::max(12.0f, 14.0f + 56.0f * std::pow(t, 1.15f) * peak_scale + jitter_h * peak_scale) * S);
			b.size.y = b.roof_y - b.base_y;
			b.yaw = (unit(h >> 22) * 2.0f - 1.0f) * 0.45f;
			b.id = h;
			compute_poi_bounds(b);
			out.push_back(b);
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
	add_ground(n, p, seed, starter_pier_yaw);
	for (const CityPOI *poi : near) add_poi(n, *poi, p);
	return {sdf_to_density(std::clamp(n.sd / cell, -2.0f, 2.0f)), n.m};
}

Voxel CityTerrain::voxel(int x, int y, int z, float cell) const {
	const Vec3 p(x * cell, y * cell, z * cell);
	const float lo[2] = {p.x - REACH_1, p.z - REACH_1}, hi[2] = {p.x + REACH_1, p.z + REACH_1};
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
	if (hi[0] >= -PIER_RADIUS && lo[0] <= PIER_RADIUS && hi[1] >= -PIER_RADIUS && lo[1] <= PIER_RADIUS)
		top = PIER_TOP;
	for (const CityPOI *p : near) top = std::max(top, p->bmax.y + 2.0f);
	if (origin[1] * cell > top + 2.0f * cell) {
		std::fill_n(out, 512, Voxel{});
		return;
	}
	const float bx0 = origin[0] * cell, bx1 = (origin[0] + 7) * cell;
	const float by0 = origin[1] * cell, by1 = (origin[1] + 7) * cell;
	const float bz0 = origin[2] * cell, bz1 = (origin[2] + 7) * cell;
	const size_t active_count = gather_active(near, bx0, by0, bz0, bx1, by1, bz1, active);
	for (int i = 0; i < 512; i++) {
		const Vec3 pos((origin[0] + (i & 7)) * cell, (origin[1] + ((i >> 3) & 7)) * cell,
				(origin[2] + (i >> 6)) * cell);
		Nearest n;
		add_ground(n, pos, seed, starter_pier_yaw);
		for (size_t k = 0; k < active_count; k++) add_poi_active(n, active[k], pos);
		out[i] = {sdf_to_density(std::clamp(n.sd / cell, -2.0f, 2.0f)), n.m};
	}
}

bool CityTerrain::solid(Vec3 p, float cell) const {
	(void)cell;
	const float lo[2] = {p.x - REACH_1, p.z - REACH_1}, hi[2] = {p.x + REACH_1, p.z + REACH_1};
	std::vector<const CityPOI *> near;
	std::vector<CityPOI> sky_buf;
	near_pois_ptrs(lo, hi, near, sky_buf);
	Nearest n;
	add_ground(n, p, seed, starter_pier_yaw);
	for (const CityPOI *poi : near) add_poi(n, *poi, p);
	return n.sd <= 0.0f;
}

uint8_t CityTerrain::material(Vec3 p, float cell) const {
	(void)cell;
	const float lo[2] = {p.x - REACH_1, p.z - REACH_1}, hi[2] = {p.x + REACH_1, p.z + REACH_1};
	std::vector<const CityPOI *> near;
	std::vector<CityPOI> sky_buf;
	near_pois_ptrs(lo, hi, near, sky_buf);
	Nearest n;
	add_ground(n, p, seed, starter_pier_yaw);
	for (const CityPOI *poi : near) add_poi(n, *poi, p);
	return n.sd <= 0.0f ? n.m : 255;
}

// Chunk-scoped SDF sampler: caches the near POI list (plus skyline buildings in the chunk bounds) and the
// active prop lists once, then evaluates the same field as generate_block at any point in the chunk.
struct CityTerrain::Sampler final : SdfSampler {
	struct Box {
		Vec3 mn, mx;
	};
	// Flattened prop metadata: owner active-POI index, carve/add flag and original order within the POI.
	struct PropEntry {
		const CityProp *pr = nullptr;
		Vec3 rmin, rmax; // prop bbox expanded by prop_reach_margin (eval_prop's full-eval region)
		int32_t poi_index = 0;
		int32_t order = 0; // original order within its carve/add list
		bool carve = false;
	};
	struct BvhNode {
		Vec3 rmn, rmx; // enclosing prop reach boxes
		int32_t left = -1, right = -1;
		int32_t begin = 0, end = 0; // bvh_idx range when leaf (left < 0)
	};
	// Uniform grid over the reach boxes of one active POI, for O(props covering p) hit lookup.
	struct Grid {
		Vec3 origin, bmax;
		int32_t nx = 0, ny = 0, nz = 0;
		float inv_cell = 1.0f;
		std::vector<int32_t> offsets; // nx*ny*nz + 1
		std::vector<int32_t> items; // entry indices
	};
	const CityTerrain *city = nullptr;
	Vec3 chunk_lo, chunk_hi; // cached coverage of this sampler (as passed to make_sdf_sampler)
	std::vector<CityPOI> sky; // owns the generated skyline POIs referenced by `active`
	std::vector<ActivePOI> active;
	std::vector<Box> boxes, sky_boxes; // non-skyline POIs overlapping the query region, and cached skyline
	std::vector<PropEntry> entries; // flattened props of the active POIs, in original order (carves then adds)
	std::vector<int32_t> bvh_idx; // entry indices, permuted within each POI range by the BVH build
	std::vector<BvhNode> nodes; // balanced BVH over each POI's prop reach boxes, for nearest-prop bounds
	std::vector<int32_t> poi_root; // per active POI: root node index, or -1 when it has no props
	std::vector<Grid> poi_grid; // per active POI: reach-box grid for point hit lookup
	// Maximum outward displacement of a smooth-unioned prop/macro zero level beyond the stored AABBs.
	static constexpr float AABB_PAD = 2.0f;
	// AABB contributions are included for features within this radius of the sample point. The radius is also the
	// near-list pad, so adjacent chunks evaluate identical feature AABBs on a shared face. Far-level root cells are
	// at most 16 m (diagonal < 28 m), so a feature farther than this cannot touch a cell at the sample corner.
	static constexpr float AABB_RADIUS = 32.0f;

	Sampler(const CityTerrain *c, const Vec3 &lo, const Vec3 &hi) : city(c), chunk_lo(lo), chunk_hi(hi) {
		const float qlo[2] = {lo.x - AABB_RADIUS, lo.z - AABB_RADIUS};
		const float qhi[2] = {hi.x + AABB_RADIUS, hi.z + AABB_RADIUS};
		std::vector<const CityPOI *> near;
		city->near_pois_ptrs(qlo, qhi, near, sky);
		// Expand the prop gather box by the bound radius so props that can bound a face sample are cached by
		// both adjacent chunks; final bounds are capped at the same radius.
		gather_active(near, lo.x - AABB_RADIUS, lo.y - AABB_RADIUS, lo.z - AABB_RADIUS,
				hi.x + AABB_RADIUS, hi.y + AABB_RADIUS, hi.z + AABB_RADIUS, active);
		// Only non-skyline POIs whose padded AABB can contribute below the AABB_RADIUS cap. Anything farther has
		// distance - AABB_PAD > AABB_RADIUS from every sample point in the chunk, so omitting it leaves the capped
		// bound unchanged (and identical on shared faces between adjacent chunks).
		const float ex_lo = lo.x - AABB_RADIUS - AABB_PAD, ex_hi = hi.x + AABB_RADIUS + AABB_PAD;
		const float ey_lo = lo.y - AABB_RADIUS - AABB_PAD, ey_hi = hi.y + AABB_RADIUS + AABB_PAD;
		const float ez_lo = lo.z - AABB_RADIUS - AABB_PAD, ez_hi = hi.z + AABB_RADIUS + AABB_PAD;
		for (const CityPOI &p : city->pois) {
			if (p.bmax.x < ex_lo || p.bmin.x > ex_hi || p.bmax.y < ey_lo || p.bmin.y > ey_hi ||
					p.bmax.z < ez_lo || p.bmin.z > ez_hi)
				continue;
			boxes.push_back({p.bmin, p.bmax});
		}
		sky_boxes.reserve(sky.size());
		for (const CityPOI &p : sky) sky_boxes.push_back({p.bmin, p.bmax});

		// Flatten the cached active props, build one BVH per active POI for nearest-prop bounds, and a uniform
		// grid over each POI's prop reach boxes for the exact point-hit lookup.
		poi_root.assign(active.size(), -1);
		poi_grid.resize(active.size());
		std::vector<std::pair<int32_t, int32_t>> ranges(active.size(), {0, 0});
		for (size_t i = 0; i < active.size(); i++) {
			const ActivePOI &ap = active[i];
			const int32_t start = (int32_t)entries.size();
			auto push = [&](const CityProp *pr, bool carve, int32_t order) {
				PropEntry e;
				e.pr = pr;
				e.poi_index = (int32_t)i;
				e.order = order;
				e.carve = carve;
				const float margin = prop_reach_margin(*pr);
				e.rmin = Vec3(pr->bmin.x - margin, pr->bmin.y - margin, pr->bmin.z - margin);
				e.rmax = Vec3(pr->bmax.x + margin, pr->bmax.y + margin, pr->bmax.z + margin);
				entries.push_back(e);
			};
			int32_t ord = 0;
			for (const CityProp *pr : ap.carves) push(pr, true, ord++);
			ord = 0;
			for (const CityProp *pr : ap.adds) push(pr, false, ord++);
			ranges[i] = {start, (int32_t)entries.size()};
		}
		nodes.reserve(entries.size() * 2 + 1);
		bvh_idx.resize(entries.size());
		for (size_t i = 0; i < entries.size(); i++) bvh_idx[i] = (int32_t)i;
		for (size_t i = 0; i < active.size(); i++) {
			if (ranges[i].second <= ranges[i].first) continue;
			poi_root[i] = build_bvh(ranges[i].first, ranges[i].second);
			build_grid(poi_grid[i], ranges[i].first, ranges[i].second);
		}
	}

	int32_t build_bvh(int32_t lo, int32_t hi) {
		BvhNode nd;
		nd.begin = lo;
		nd.end = hi;
		nd.rmn = Vec3(1e30f, 1e30f, 1e30f);
		nd.rmx = Vec3(-1e30f, -1e30f, -1e30f);
		for (int32_t i = lo; i < hi; i++) {
			const PropEntry &e = entries[bvh_idx[i]];
			nd.rmn.x = std::min(nd.rmn.x, e.rmin.x);
			nd.rmn.y = std::min(nd.rmn.y, e.rmin.y);
			nd.rmn.z = std::min(nd.rmn.z, e.rmin.z);
			nd.rmx.x = std::max(nd.rmx.x, e.rmax.x);
			nd.rmx.y = std::max(nd.rmx.y, e.rmax.y);
			nd.rmx.z = std::max(nd.rmx.z, e.rmax.z);
		}
		const int32_t count = hi - lo;
		if (count > 8) {
			const float ex = nd.rmx.x - nd.rmn.x, ey = nd.rmx.y - nd.rmn.y, ez = nd.rmx.z - nd.rmn.z;
			const int axis = (ex >= ey && ex >= ez) ? 0 : (ey >= ez ? 1 : 2);
			const int32_t mid = lo + count / 2;
			const auto &en = entries;
			std::nth_element(bvh_idx.begin() + lo, bvh_idx.begin() + mid, bvh_idx.begin() + hi,
					[&en, axis](int32_t ia, int32_t ib) {
						const PropEntry &a = en[ia], &b = en[ib];
						return (a.rmin[axis] + a.rmax[axis]) < (b.rmin[axis] + b.rmax[axis]);
					});
			nd.left = build_bvh(lo, mid);
			nd.right = build_bvh(mid, hi);
		}
		const int32_t idx = (int32_t)nodes.size();
		nodes.push_back(nd);
		return idx;
	}

	void build_grid(Grid &g, int32_t lo, int32_t hi) {
		g.origin = Vec3(1e30f, 1e30f, 1e30f);
		g.bmax = Vec3(-1e30f, -1e30f, -1e30f);
		for (int32_t i = lo; i < hi; i++) {
			const PropEntry &e = entries[i];
			g.origin.x = std::min(g.origin.x, e.rmin.x);
			g.origin.y = std::min(g.origin.y, e.rmin.y);
			g.origin.z = std::min(g.origin.z, e.rmin.z);
			g.bmax.x = std::max(g.bmax.x, e.rmax.x);
			g.bmax.y = std::max(g.bmax.y, e.rmax.y);
			g.bmax.z = std::max(g.bmax.z, e.rmax.z);
		}
		const float max_ext = std::max(g.bmax.x - g.origin.x,
				std::max(g.bmax.y - g.origin.y, g.bmax.z - g.origin.z));
		const float cell = std::max(4.0f, max_ext / 16.0f);
		g.inv_cell = 1.0f / cell;
		g.nx = std::max(1, (int32_t)std::floor((g.bmax.x - g.origin.x) * g.inv_cell) + 1);
		g.ny = std::max(1, (int32_t)std::floor((g.bmax.y - g.origin.y) * g.inv_cell) + 1);
		g.nz = std::max(1, (int32_t)std::floor((g.bmax.z - g.origin.z) * g.inv_cell) + 1);
		const int32_t ncell = g.nx * g.ny * g.nz;
		g.offsets.assign(ncell + 1, 0);
		auto each_cell = [&](const PropEntry &e, auto &&fn) {
			const int32_t x0 = std::clamp((int32_t)std::floor((e.rmin.x - g.origin.x) * g.inv_cell), 0, g.nx - 1);
			const int32_t x1 = std::clamp((int32_t)std::floor((e.rmax.x - g.origin.x) * g.inv_cell), 0, g.nx - 1);
			const int32_t y0 = std::clamp((int32_t)std::floor((e.rmin.y - g.origin.y) * g.inv_cell), 0, g.ny - 1);
			const int32_t y1 = std::clamp((int32_t)std::floor((e.rmax.y - g.origin.y) * g.inv_cell), 0, g.ny - 1);
			const int32_t z0 = std::clamp((int32_t)std::floor((e.rmin.z - g.origin.z) * g.inv_cell), 0, g.nz - 1);
			const int32_t z1 = std::clamp((int32_t)std::floor((e.rmax.z - g.origin.z) * g.inv_cell), 0, g.nz - 1);
			for (int32_t z = z0; z <= z1; z++)
				for (int32_t y = y0; y <= y1; y++)
					for (int32_t x = x0; x <= x1; x++) fn((z * g.ny + y) * g.nx + x);
		};
		for (int32_t i = lo; i < hi; i++) each_cell(entries[i], [&](int32_t c) { g.offsets[c + 1]++; });
		for (int32_t c = 1; c <= ncell; c++) g.offsets[c] += g.offsets[c - 1];
		g.items.resize(g.offsets[ncell]);
		std::vector<int32_t> cur(g.offsets.begin(), g.offsets.end() - 1);
		for (int32_t i = lo; i < hi; i++) each_cell(entries[i], [&](int32_t c) { g.items[cur[c]++] = i; });
	}

	static bool contains(const Vec3 &mn, const Vec3 &mx, const Vec3 &p) {
		return p.x >= mn.x && p.x <= mx.x && p.y >= mn.y && p.y <= mx.y && p.z >= mn.z && p.z <= mx.z;
	}

	void query_grid(const Grid &g, const Vec3 &p, std::vector<int32_t> &carve_hits,
			std::vector<int32_t> &add_hits) const {
		if (p.x < g.origin.x || p.x > g.bmax.x || p.y < g.origin.y || p.y > g.bmax.y ||
				p.z < g.origin.z || p.z > g.bmax.z)
			return;
		const int32_t ix = std::clamp((int32_t)std::floor((p.x - g.origin.x) * g.inv_cell), 0, g.nx - 1);
		const int32_t iy = std::clamp((int32_t)std::floor((p.y - g.origin.y) * g.inv_cell), 0, g.ny - 1);
		const int32_t iz = std::clamp((int32_t)std::floor((p.z - g.origin.z) * g.inv_cell), 0, g.nz - 1);
		const int32_t c = (iz * g.ny + iy) * g.nx + ix;
		for (int32_t k = g.offsets[c]; k < g.offsets[c + 1]; k++) {
			const int32_t i = g.items[k];
			const PropEntry &e = entries[i];
			if (!contains(e.rmin, e.rmax, p)) continue;
			if (e.carve) carve_hits.push_back(i);
			else add_hits.push_back(i);
		}
	}

	// Squared nearest distance from p to any prop reach box in the tree (used when p hits no prop).
	float nearest_reach2(int32_t ni, const Vec3 &p, float best2) const {
		const BvhNode &nd = nodes[ni];
		const float dn2 = aabb_dist2(p, nd.rmn, nd.rmx);
		if (dn2 >= best2) return best2;
		if (nd.left < 0) {
			for (int32_t i = nd.begin; i < nd.end; i++) {
				const float d2 = aabb_dist2(p, entries[bvh_idx[i]].rmin, entries[bvh_idx[i]].rmax);
				if (d2 < best2) best2 = d2;
				if (best2 <= 0.0f) return 0.0f;
			}
			return best2;
		}
		const BvhNode &l = nodes[nd.left], &r = nodes[nd.right];
		const float dl = aabb_dist2(p, l.rmn, l.rmx), dr = aabb_dist2(p, r.rmn, r.rmx);
		if (dl < dr) {
			if (dl < best2) best2 = nearest_reach2(nd.left, p, best2);
			if (dr < best2) best2 = nearest_reach2(nd.right, p, best2);
		} else {
			if (dr < best2) best2 = nearest_reach2(nd.right, p, best2);
			if (dl < best2) best2 = nearest_reach2(nd.left, p, best2);
		}
		return best2;
	}

	static bool overlaps_padded(const Box &b, const Vec3 &lo, const Vec3 &hi, float pad) {
		return !(b.mx.x + pad < lo.x || b.mn.x - pad > hi.x || b.mx.y + pad < lo.y || b.mn.y - pad > hi.y ||
				b.mx.z + pad < lo.z || b.mn.z - pad > hi.z);
	}

	int uniform_region(const Vec3 &lo, const Vec3 &hi) const override {
		if (hi.y < city->solid_floor) return 2;
		// Above the sea bed surface band; anything lower may contain the bed or foundation.
		if (lo.y <= BED_TOP_Y) return 0;
		// Only trust the cached feature lists for boxes inside the region they were gathered for.
		if (lo.x < chunk_lo.x || hi.x > chunk_hi.x || lo.y < chunk_lo.y || hi.y > chunk_hi.y ||
				lo.z < chunk_lo.z || hi.z > chunk_hi.z)
			return 0;
		const Box foundation{Vec3(-PIER_RADIUS, BED - 8.0f, -PIER_RADIUS),
				Vec3(PIER_RADIUS, PIER_TOP, PIER_RADIUS)};
		if (overlaps_padded(foundation, lo, hi, AABB_PAD)) return 0;
		for (const Box &b : boxes)
			if (overlaps_padded(b, lo, hi, AABB_PAD)) return 0;
		for (const Box &b : sky_boxes)
			if (overlaps_padded(b, lo, hi, AABB_PAD)) return 0;
		for (const ActivePOI &ap : active) {
			for (const CityProp *pr : ap.carves)
				if (overlaps_padded(Box{pr->bmin, pr->bmax}, lo, hi, AABB_PAD)) return 0;
			for (const CityProp *pr : ap.adds)
				if (overlaps_padded(Box{pr->bmin, pr->bmax}, lo, hi, AABB_PAD)) return 0;
		}
		return 1;
	}

	SdfSample sample(const Vec3 &p) const override {
		Nearest n;
		add_ground(n, p, city->seed, city->starter_pier_yaw);
		static thread_local std::vector<int32_t> carve_hits, add_hits;
		for (size_t ai = 0; ai < active.size(); ai++) {
			const ActivePOI &ap = active[ai];
			const CityPOI &poi = *ap.poi;
			if (p.x < poi.bmin.x - REACH_1 || p.x > poi.bmax.x + REACH_1 ||
					p.y < poi.bmin.y - REACH_1 || p.y > poi.bmax.y + REACH_1 ||
					p.z < poi.bmin.z - REACH_1 || p.z > poi.bmax.z + REACH_1)
				continue;
			carve_hits.clear();
			add_hits.clear();
			float skipped_bound = 1e9f;
			if (poi_root[ai] >= 0) {
				// Cell items are appended in entry order, so the hit lists are already in original POI order.
				query_grid(poi_grid[ai], p, carve_hits, add_hits);
				if (!carve_hits.empty() || !add_hits.empty()) {
					// A reach-box hit already makes the nearest-prop reach distance 0, so the conservative
					// skipped-prop bound is 1 (eval_prop's reach margin exceeds its outside-bound margin by >= 1).
					skipped_bound = 1.0f;
				} else {
					const float reach2 = nearest_reach2(poi_root[ai], p, 1e30f);
					if (reach2 < 1e20f) skipped_bound = std::sqrt(reach2) + 1.0f;
				}
			}
			Nearest local;
			eval_poi_macro(local, poi, p);
			// Same merge order as add_poi_active: carves in order, then adds in order; skipped props only
			// contributed their conservative outside bound, replaced here by a reach-based lower bound.
			for (int32_t idx : carve_hits) {
				float b = 0.0f;
				const float cd = eval_prop(*entries[idx].pr, p, b);
				local.add_bound(b);
				if (cd < REACH_2) local.sd = std::max(local.sd, -cd);
			}
			if (!ap.carves.empty()) local.add_bound(skipped_bound);
			Nearest rocks, foliage, crisp;
			float bound_min = ap.adds.empty() ? 1e9f : skipped_bound;
			for (int32_t idx : add_hits)
				eval_add_prop(rocks, foliage, crisp, *entries[idx].pr, p, bound_min);
			finish_poi_merge(n, local, rocks, foliage, crisp, bound_min);
		}
		float bound = n.bd;
		for (const Box &b : boxes) {
			const float d = aabb_dist(p, b.mn, b.mx);
			if (d > 0.0f) bound = std::min(bound, std::max(0.0f, d - AABB_PAD));
		}
		// Skyline AABBs within AABB_RADIUS of a point inside the chunk are all cached. If none is that close, the
		// nearest skyline geometry is at least AABB_RADIUS away, which is itself a safe lower bound.
		float sky_min = 1e9f;
		for (const Box &b : sky_boxes) {
			const float d = aabb_dist(p, b.mn, b.mx);
			if (d > 0.0f) sky_min = std::min(sky_min, d);
		}
		bound = std::min(bound, std::min(sky_min, AABB_RADIUS));
		SdfSample s;
		s.d = n.sd;
		s.bound = std::max(0.0f, std::min(bound, AABB_RADIUS));
		s.m = n.m;
		return s;
	}
};

std::unique_ptr<SdfSampler> CityTerrain::make_sdf_sampler(const Vec3 &lo, const Vec3 &hi) const {
	return std::make_unique<Sampler>(this, lo, hi);
}

// Six distinct pure-systemic POI set-pieces plus the Anchor Island Dawn-1 showcase. Emits CityChallengeAnchor
// records, reserves challenge chest spots, and bakes all structural geometry into the analytic SDF before
// feature_ceiling is computed.
void CityTerrain::place_challenges() {
	challenge_anchors.clear();
	challenge_chest_plans.clear();

	auto to_world = [](const CityPOI &poi, const Vec3 &l) {
		const float cy = std::cos(poi.yaw), sy = std::sin(poi.yaw);
		return Vec3(poi.center.x + cy * l.x - sy * l.z, l.y, poi.center.z + sy * l.x + cy * l.z);
	};
	auto local_dir = [](const CityPOI &poi, const Vec3 &v) {
		const float cy = std::cos(poi.yaw), sy = std::sin(poi.yaw);
		return Vec3(cy * v.x - sy * v.z, v.y, sy * v.x + cy * v.z);
	};
	auto world_dir_local = [](const CityPOI &poi, const Vec3 &w) {
		const float cy = std::cos(poi.yaw), sy = std::sin(poi.yaw);
		return Vec3(cy * w.x + sy * w.z, w.y, -sy * w.x + cy * w.z);
	};
	auto norm_h = [](Vec3 v, Vec3 fallback = Vec3(1, 0, 0)) {
		v.y = 0.0f;
		const float l = std::sqrt(v.x * v.x + v.z * v.z);
		return l > 1e-4f ? Vec3(v.x / l, 0.0f, v.z / l) : fallback;
	};
	auto orient_basis = [](const Vec3 &ex, const Vec3 &ey, const Vec3 &ez, Vec3 &axis, float &angle) {
		const float tr = ex.x + ey.y + ez.z;
		const float ca = std::clamp((tr - 1.0f) * 0.5f, -1.0f, 1.0f);
		angle = std::acos(ca);
		if (angle < 1e-4f) { axis = Vec3(0, 1, 0); angle = 0.0f; return; }
		const float s = 2.0f * std::sin(angle);
		axis = Vec3((ey.z - ez.y) / s, (ez.x - ex.z) / s, (ex.y - ey.x) / s);
		const float al = std::sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z);
		axis = al > 1e-5f ? Vec3(axis.x / al, axis.y / al, axis.z / al) : Vec3(0, 1, 0);
	};
	auto push_prop = [&](CityPOI &poi, CityProp pr) {
		finalize_prop_bounds(pr);
		poi.props.push_back(pr);
		const CityProp &b = poi.props.back();
		poi.bmin.x = std::min(poi.bmin.x, b.bmin.x);
		poi.bmin.y = std::min(poi.bmin.y, b.bmin.y);
		poi.bmin.z = std::min(poi.bmin.z, b.bmin.z);
		poi.bmax.x = std::max(poi.bmax.x, b.bmax.x);
		poi.bmax.y = std::max(poi.bmax.y, b.bmax.y);
		poi.bmax.z = std::max(poi.bmax.z, b.bmax.z);
	};
	auto push_obb = [&](CityPOI &poi, const Vec3 &wpos, const Vec3 &he, uint8_t mat, bool carve,
			const Vec3 &ex, const Vec3 &ey, const Vec3 &ez) {
		CityProp pr;
		pr.shape = CityProp::OBB;
		pr.pos = wpos;
		pr.half_extents = he;
		pr.material = mat;
		pr.carve = carve;
		orient_basis(ex, ey, ez, pr.rot_axis, pr.rot_angle);
		push_prop(poi, pr);
	};
	auto add_local_obb = [&](CityPOI &poi, const Vec3 &lc, const Vec3 &he, uint8_t mat, bool carve = false,
			float local_angle = 0.0f) {
		const float a = poi.yaw + local_angle;
		push_obb(poi, to_world(poi, lc), he, mat, carve,
				Vec3(std::cos(a), 0, std::sin(a)), Vec3(0, 1, 0), Vec3(-std::sin(a), 0, std::cos(a)));
	};
	auto add_brace = [&](CityPOI &poi, const Vec3 &a, const Vec3 &b, float thick, uint8_t mat) {
		Vec3 d(b.x - a.x, b.y - a.y, b.z - a.z);
		const float len = std::sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
		if (len < 0.05f) return;
		d = Vec3(d.x / len, d.y / len, d.z / len);
		CityProp pr;
		pr.shape = CityProp::OBB;
		pr.pos = Vec3((a.x + b.x) * 0.5f, (a.y + b.y) * 0.5f, (a.z + b.z) * 0.5f);
		pr.half_extents = Vec3(thick, len * 0.5f, thick);
		pr.material = mat;
		const Vec3 up(0, 1, 0);
		Vec3 axis(up.y * d.z - up.z * d.y, up.z * d.x - up.x * d.z, up.x * d.y - up.y * d.x);
		const float al = std::sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z);
		if (al < 1e-4f) {
			pr.rot_axis = Vec3(1, 0, 0);
			pr.rot_angle = d.y >= 0.0f ? 0.0f : 3.14159265f;
		} else {
			pr.rot_axis = Vec3(axis.x / al, axis.y / al, axis.z / al);
			pr.rot_angle = std::acos(std::clamp(d.y, -1.0f, 1.0f));
		}
		push_prop(poi, pr);
	};
	auto push_anchor = [&](CityChallengeAnchor::Kind kind, const Vec3 &pos, const Vec3 &approach, int poi_idx) {
		CityChallengeAnchor a;
		a.kind = kind;
		a.pos = pos;
		a.approach = approach;
		a.poi_index = poi_idx;
		a.chest_index = -1;
		challenge_anchors.push_back(a);
		return (int)challenge_anchors.size() - 1;
	};
	auto push_chest_plan = [&](int anchor_idx, int poi_idx, uint8_t tier, const Vec3 &pos, uint8_t lock_mode, float yaw) {
		ChallengeChestPlan p;
		p.anchor_index = anchor_idx;
		p.spot.pos = pos;
		p.spot.tier = tier;
		p.spot.buried = false;
		p.spot.lock_mode = lock_mode;
		p.spot.yaw = yaw;
		p.spot.poi_index = poi_idx;
		challenge_chest_plans.push_back(p);
	};

	int anchor_idx = -1;
	float anchor_d2 = 1e30f;
	for (int i = 0; i < (int)pois.size(); i++) {
		if (pois[i].kind != CityPOI::ISLAND) continue;
		const float d2 = pois[i].center.x * pois[i].center.x + pois[i].center.z * pois[i].center.z;
		if (d2 < anchor_d2) { anchor_d2 = d2; anchor_idx = i; }
	}

	for (int poi_idx = 0; poi_idx < (int)pois.size(); poi_idx++) {
		CityPOI &poi = pois[poi_idx];
		if (poi.kind == CityPOI::SKYLINE) continue;
		uint8_t tier = 1;
		if (poi.kind == CityPOI::SHIP || poi.kind == CityPOI::WALL) tier = 2;
		else if (poi.kind == CityPOI::FLOATING_ISLAND || poi.kind == CityPOI::SPIRE) tier = 3;
		const size_t base_prop_count = poi.props.size();
		size_t scatter_count = base_prop_count;

		std::vector<const CityPOI *> near;
		std::vector<CityPOI> sky_buf;
		{
			const float lo[2] = {poi.bmin.x - 6.0f, poi.bmin.z - 6.0f};
			const float hi[2] = {poi.bmax.x + 6.0f, poi.bmax.z + 6.0f};
			near_pois_ptrs(lo, hi, near, sky_buf);
		}
		std::vector<ActivePOI> active_buf;
		auto eval_point = [&](const Vec3 &p, uint8_t *mat_out) -> bool {
			const size_t n = gather_active(near, p.x - 0.5f, p.y - 0.5f, p.z - 0.5f, p.x + 0.5f, p.y + 0.5f,
					p.z + 0.5f, active_buf);
			Nearest nr;
			add_ground(nr, p, seed, starter_pier_yaw);
			for (size_t k = 0; k < n; k++) add_poi_active(nr, active_buf[k], p);
			if (mat_out) *mat_out = nr.m;
			return nr.sd <= 0.0f;
		};
		auto is_sol_w = [&](const Vec3 &p) { return eval_point(p, nullptr); };
		auto macro_eval = [&](const Vec3 &p, uint8_t *mat_out) -> bool {
			Nearest l;
			eval_poi_macro(l, poi, p);
			if (mat_out) *mat_out = l.m;
			return l.sd <= 0.0f;
		};
		auto clear_scatter_obb = [&](const Vec3 &wpos, const Vec3 &he, const Vec3 &ex, const Vec3 &ey,
				const Vec3 &ez, float pad) {
			CityProp probe;
			probe.shape = CityProp::OBB;
			probe.pos = wpos;
			probe.half_extents = Vec3(he.x + pad, he.y + pad, he.z + pad);
			probe.material = CITY_RUBBLE;
			orient_basis(ex, ey, ez, probe.rot_axis, probe.rot_angle);
			finalize_prop_bounds(probe);
			std::vector<CityProp> kept;
			kept.reserve(poi.props.size());
			size_t kept_scatter = 0;
			for (size_t i = 0; i < poi.props.size(); i++) {
				CityProp pr = poi.props[i];
				if (i >= scatter_count) { kept.push_back(pr); continue; }
				float b = 0.0f;
				const float d = eval_prop(probe, pr.pos, b);
				const float rr = std::max(pr.half_extents.x, std::max(pr.half_extents.y, pr.half_extents.z)) * 1.25f +
						pr.noise_amp + pr.blend_k * 0.4f;
				if (d <= rr) continue;
				kept.push_back(pr);
				kept_scatter++;
			}
			poi.props.swap(kept);
			scatter_count = kept_scatter;
		};
		auto clear_scatter_local = [&](const Vec3 &lc, const Vec3 &he, float local_angle, float pad) {
			const float a = poi.yaw + local_angle;
			clear_scatter_obb(to_world(poi, lc), he, Vec3(std::cos(a), 0, std::sin(a)), Vec3(0, 1, 0),
					Vec3(-std::sin(a), 0, std::cos(a)), pad);
		};
		auto refine_sol = [&](float lx, float lz, float ys) {
			float lo = ys, hi = ys + 0.5f;
			for (int it = 0; it < 4; it++) {
				const float mid = (lo + hi) * 0.5f;
				if (is_sol_w(to_world(poi, Vec3(lx, mid, lz)))) lo = mid; else hi = mid;
			}
			return lo;
		};
		auto refine_macro = [&](float lx, float lz, float ys) {
			float lo = ys, hi = ys + 0.5f;
			for (int it = 0; it < 4; it++) {
				const float mid = (lo + hi) * 0.5f;
				if (macro_eval(to_world(poi, Vec3(lx, mid, lz)), nullptr)) lo = mid; else hi = mid;
			}
			return lo;
		};
		auto top_col = [&](float lx, float lz, float y_hi, float y_lo, bool require_clear) -> float {
			for (float y = y_hi; y >= y_lo; y -= 0.5f) {
				const Vec3 w = to_world(poi, Vec3(lx, y, lz));
				if (!is_sol_w(w)) continue;
				if (!require_clear) return refine_sol(lx, lz, y);
				if (!is_sol_w(to_world(poi, Vec3(lx, y + 0.6f, lz))) &&
						!is_sol_w(to_world(poi, Vec3(lx, y + 1.5f, lz))))
					return refine_sol(lx, lz, y);
				return -999.0f;
			}
			return -999.0f;
		};
		auto macro_top_col = [&](float lx, float lz, float y_hi, float y_lo, bool require_clear) -> float {
			for (float y = y_hi; y >= y_lo; y -= 0.5f) {
				const Vec3 w = to_world(poi, Vec3(lx, y, lz));
				if (!macro_eval(w, nullptr)) continue;
				if (require_clear && (macro_eval(to_world(poi, Vec3(lx, y + 0.6f, lz)), nullptr) ||
						macro_eval(to_world(poi, Vec3(lx, y + 1.5f, lz)), nullptr)))
					return -999.0f;
				return refine_macro(lx, lz, y);
			}
			return -999.0f;
		};

		switch (poi.kind) {
			case CityPOI::ISLAND: {
				const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
				const float plaza_y = (4.5f + (float)(poi.id % 4)) * S;
				const bool anchor_island = poi_idx == anchor_idx;
				const Vec3 to_origin_w = norm_h(Vec3(-poi.center.x, 0, -poi.center.z), Vec3(1, 0, 0));
				const Vec3 to_origin_l = world_dir_local(poi, to_origin_w);
				const float theta_origin = std::atan2(to_origin_l.z, to_origin_l.x);
				const float base_ang = unit(hash3(poi_idx, 1001, (int)poi.id, seed)) * 2.0f * PI_F;
				const bool build_crane = anchor_island || (poi.id % 2u == 0u);
				const bool build_cave = anchor_island || (poi.id % 2u == 1u);
				const float crane_ang = anchor_island ? theta_origin + 2.2f : base_ang;
				const float cave_ang = anchor_island ? theta_origin - 2.2f : base_ang;
				Vec3 crane_chest_w(0, 0, 0);
				bool have_crane_chest = false;

				if (build_crane) {
					bool placed = false;
					float gy = 0, clx = 0, clz = 0;
					for (int a = 0; a < 15 && !placed; a++) {
						const float off = (a == 0) ? 0.0f : ((a & 1) ? 1.0f : -1.0f) * ((a + 1) / 2) * 0.22f;
						const float th = crane_ang + off;
						for (float frac : {0.60f, 0.70f, 0.50f, 0.78f, 0.40f, 0.84f}) {
							const float lx = rx * frac * std::cos(th), lz = rz * frac * std::sin(th);
							const float found = macro_top_col(lx, lz, plaza_y + 1.5f, std::max(1.5f, plaza_y - 3.6f), true);
							if (found < -900.0f || found < plaza_y - 3.2f || found > plaza_y + 0.8f) continue;
							bool clear = true;
							for (float dx : {-1.0f, 0.0f, 1.0f}) {
								for (float dz : {-1.0f, 0.0f, 1.0f}) {
									for (float dy : {0.8f, 2.6f, 4.6f})
										if (macro_eval(to_world(poi, Vec3(lx + dx, found + dy, lz + dz)), nullptr)) clear = false;
									if (!clear) break;
								}
								if (!clear) break;
							}
							if (!clear) continue;
							if (macro_eval(to_world(poi, Vec3(lx, found + 6.2f, lz)), nullptr) ||
									macro_eval(to_world(poi, Vec3(lx, found + 7.0f, lz)), nullptr) ||
									macro_eval(to_world(poi, Vec3(lx, found + 7.8f, lz)), nullptr) ||
									macro_eval(to_world(poi, Vec3(lx, found + 8.6f, lz)), nullptr))
								continue;
							gy = found; clx = lx; clz = lz; placed = true;
							break;
						}
					}
					if (placed) {
						clear_scatter_local(Vec3(clx, gy + 4.2f, clz), Vec3(1.6f, 4.2f, 1.6f), 0.0f, 0.2f);
						for (float sx : {-0.825f, 0.825f})
							for (float sz : {-0.825f, 0.825f})
								add_local_obb(poi, Vec3(clx + sx, gy + 2.5f, clz + sz), Vec3(0.275f, 3.0f, 0.275f), CITY_TIMBER);
						for (float sx : {-0.825f, 0.825f}) {
							add_brace(poi, to_world(poi, Vec3(clx + sx, gy + 0.2f, clz - 0.825f)),
									to_world(poi, Vec3(clx + sx, gy + 5.2f, clz + 0.825f)), 0.16f, CITY_OVERGROWTH);
							add_brace(poi, to_world(poi, Vec3(clx - 0.825f, gy + 0.2f, clz + sx)),
									to_world(poi, Vec3(clx + 0.825f, gy + 5.2f, clz + sx)), 0.16f, CITY_OVERGROWTH);
						}
						add_local_obb(poi, Vec3(clx, gy + 5.75f, clz), Vec3(1.1f, 0.25f, 1.1f), CITY_TIMBER);
						crane_chest_w = to_world(poi, Vec3(clx, gy + 6.0f, clz));
						const Vec3 approach = norm_h(Vec3(crane_chest_w.x - poi.center.x, 0, crane_chest_w.z - poi.center.z),
								local_dir(poi, Vec3(1, 0, 0)));
						const int ai = push_anchor(CityChallengeAnchor::CRANE, to_world(poi, Vec3(clx, gy, clz)), approach, poi_idx);
						push_chest_plan(ai, poi_idx, tier, crane_chest_w, 0, std::atan2(approach.x, approach.z));
						have_crane_chest = true;
					}
				}

				if (build_cave) {
					auto find_face_r = [&](float th, float y) -> float {
						const float dx = std::cos(th), dz = std::sin(th);
						const float rmax = std::max(rx, rz) * 1.25f;
						for (float r = rmax; r >= 0.5f; r -= 0.25f)
							if (macro_eval(to_world(poi, Vec3(r * dx, y, r * dz)), nullptr)) return r;
						return -1.0f;
					};
					bool placed = false;
					const int NS = 31;
					for (int ai_s = 0; ai_s < NS && !placed; ai_s++) {
						const int k = (ai_s == 0) ? 0 : ((ai_s & 1) ? (ai_s + 1) / 2 : -(ai_s / 2));
						const float th = cave_ang + k * 0.18f;
						const float dx = std::cos(th), dz = std::sin(th);
						const float face_probe = find_face_r(th, 2.8f);
						if (face_probe < 4.0f) continue;
						const float top_y = macro_top_col((face_probe - 0.6f) * dx, (face_probe - 0.6f) * dz,
								plaza_y + 2.0f, 1.5f, true);
						if (top_y < 3.0f) continue;
						const float y_center = std::clamp(top_y - 2.0f, 2.0f, 3.2f);
						const float face_r = find_face_r(th, y_center);
						if (face_r < 4.0f) continue;
						const float floor_y = y_center - 1.6f;
						// The pocket floor must stay rooted in the cliff across its whole footprint.
						bool footing_ok = true;
						const float px_l = -dz, pz_l = dx;
						for (float rr : {face_r - 1.0f, face_r - 1.9f, face_r - 2.8f}) {
							for (float tt : {-1.1f, 0.0f, 1.1f}) {
								const Vec3 wp = to_world(poi, Vec3(rr * dx + tt * px_l, floor_y - 0.35f, rr * dz + tt * pz_l));
								if (!macro_eval(wp, nullptr)) footing_ok = false;
							}
						}
						if (!footing_ok) continue;
						const Vec3 chest_w = to_world(poi, Vec3((face_r - 1.9f) * dx, floor_y + 0.03f, (face_r - 1.9f) * dz));
						if (have_crane_chest) {
							const float ddx = chest_w.x - crane_chest_w.x, ddy = chest_w.y - crane_chest_w.y, ddz = chest_w.z - crane_chest_w.z;
							if (ddx * ddx + ddy * ddy + ddz * ddz < 14.2f * 14.2f) continue;
						}
						clear_scatter_local(Vec3((face_r - 1.7f) * dx, y_center, (face_r - 1.7f) * dz),
								Vec3(1.8f, 1.6f, 1.8f), th, 0.45f);
						add_local_obb(poi, Vec3((face_r - 1.7f) * dx, y_center, (face_r - 1.7f) * dz), Vec3(1.8f, 1.6f, 1.8f),
								CITY_RUBBLE, true, th);
						const uint8_t plug_m = ((poi.id + (uint32_t)ai_s) & 1u) ? CITY_SAND : CITY_RUBBLE;
						add_local_obb(poi, Vec3((face_r - 0.15f) * dx, y_center - 0.5f, (face_r - 0.15f) * dz),
								Vec3(0.4f, 1.1f, 1.8f), plug_m, false, th);
						const Vec3 out_w = norm_h(local_dir(poi, Vec3(dx, 0, dz)));
						const Vec3 mouth_w = local_dir(poi, Vec3(dx, 0, dz));
						float anchor_lx = (face_r - 0.8f) * dx, anchor_lz = (face_r - 0.8f) * dz, anchor_y = -999.0f;
						for (float tt : {3.0f, -3.0f, 3.8f, -3.8f, 2.6f, -2.6f}) {
							const float alx = (face_r - 1.0f) * dx + tt * px_l;
							const float alz = (face_r - 1.0f) * dz + tt * pz_l;
							const float ay = macro_top_col(alx, alz, plaza_y + 2.0f, 1.5f, true);
							if (ay < 2.0f) continue;
							if (!macro_eval(to_world(poi, Vec3(alx, ay - 0.35f, alz)), nullptr)) continue;
							anchor_lx = alx; anchor_lz = alz; anchor_y = ay; break;
						}
						if (anchor_y < 0.0f) anchor_y = top_y;
						clear_scatter_local(Vec3(anchor_lx, anchor_y + 0.5f, anchor_lz), Vec3(0.7f, 0.9f, 0.7f), 0.0f, 0.2f);
						const Vec3 anchor_pos = to_world(poi, Vec3(anchor_lx, anchor_y, anchor_lz));
						const int ai = push_anchor(CityChallengeAnchor::SEA_CAVE, anchor_pos, out_w, poi_idx);
						push_chest_plan(ai, poi_idx, tier, chest_w, 2, std::atan2(mouth_w.x, mouth_w.z));
						placed = true;
					}
				}

				if (anchor_island) {
					// Shoreline showcase bay on the side facing (0, 0, 0).
					const float rmax = std::max(rx, rz) * 1.1f;
					bool showcase_ok = false;
					for (float da : {0.0f, 0.16f, -0.16f, 0.32f, -0.32f, 0.5f, -0.5f, 0.8f, -0.8f, 1.1f, -1.1f}) {
						if (showcase_ok) break;
						const float th = theta_origin + da;
						const float dx = std::cos(th), dz = std::sin(th);
						for (float r = rmax; r >= 3.0f && !showcase_ok; r -= 0.7f) {
							const float sh_x = r * dx, sh_z = r * dz;
							const float sy = macro_top_col(sh_x, sh_z, poi.roof_y + 3.0f, 1.5f, true);
							if (sy < 1.5f || sy > plaza_y + 1.6f) continue;
							if (!macro_eval(to_world(poi, Vec3(sh_x, sy - 0.35f, sh_z)), nullptr)) continue;
							clear_scatter_local(Vec3(sh_x, sy + 0.5f, sh_z), Vec3(0.8f, 0.9f, 0.8f), 0.0f, 0.2f);
							const Vec3 anchor_pos = to_world(poi, Vec3(sh_x, sy, sh_z));
							push_anchor(CityChallengeAnchor::SHOWCASE_BAY, anchor_pos, to_origin_w, poi_idx);
							const Vec3 perp_l(-dz, 0, dx);
							bool block_done = false;
							for (float ps : {1.0f, -1.0f}) {
								const float blx = sh_x - dx * 1.4f + perp_l.x * 1.8f * ps;
								const float blz = sh_z - dz * 1.4f + perp_l.z * 1.8f * ps;
								const float by = macro_top_col(blx, blz, poi.roof_y + 3.0f, 1.5f, true);
								if (by > 1.0f && by <= plaza_y + 1.6f && macro_eval(to_world(poi, Vec3(blx, by - 0.35f, blz)), nullptr)) {
									clear_scatter_local(Vec3(blx, by + 0.4f, blz), Vec3(0.8f, 0.6f, 0.8f), 0.0f, 0.15f);
									add_local_obb(poi, Vec3(blx, by + 0.35f, blz), Vec3(0.7f, 0.4f, 0.7f), CITY_CONCRETE);
									block_done = true;
									break;
								}
							}
							showcase_ok = true;
							(void)block_done;
						}
					}
				}
				break;
			}
			case CityPOI::RUIN_CLUSTER: {
				const float rx = poi.size.x * 0.5f, rz = poi.size.z * 0.5f;
				const bool is_vault = (poi.id % 2u == 0u);
				if (is_vault) {
					const float mw = rx * 1.1f, md = rz * 1.1f;
					Vec3 axis(0, 1, 0);
					float tilt = 0.0f;
					const bool tilted = building_tilt(0.0f, 0.0f, poi.id, 0.22f, false, axis, tilt);
					Vec3 face_l(1.0f, 4.2f, -md * 0.5f);
					if (tilted) face_l = rotate_axis(face_l, axis, -tilt);
					const float y_f = face_l.y;
					const float floor_y = y_f - 1.75f;
					const Vec3 out_l = tilted ? rotate_axis(Vec3(0, 0, -1), axis, -tilt) : Vec3(0, 0, -1);
					const Vec3 out_w = norm_h(local_dir(poi, out_l), local_dir(poi, Vec3(0, 0, -1)));
					clear_scatter_local(Vec3(face_l.x, y_f, face_l.z + 1.8f), Vec3(2.0f, 1.75f, 2.0f), 0.0f, 0.5f);
					add_local_obb(poi, Vec3(face_l.x, y_f, face_l.z + 1.8f), Vec3(2.0f, 1.75f, 2.0f), CITY_RUBBLE, true);
					const uint8_t wall_m = ((poi.id >> 3) & 1u) ? CITY_BRICK : CITY_CONCRETE;
					add_local_obb(poi, Vec3(face_l.x, floor_y + 1.1f, face_l.z + 0.1f), Vec3(2.0f, 1.1f, 0.6f), wall_m);
					add_local_obb(poi, Vec3(face_l.x, floor_y + 2.8f, face_l.z + 0.1f), Vec3(2.0f, 0.6f, 0.6f), CITY_GLASS);
					const Vec3 chest_w = to_world(poi, Vec3(face_l.x, floor_y + 0.03f, face_l.z + 2.4f));
					Vec3 anchor_pos(0, 1.8f, 0);
					bool have_anchor = false;
					for (float od : {2.2f, 3.0f, 2.6f, 3.6f}) {
						for (float lat : {0.0f, 1.2f, -1.2f, 2.0f, -2.0f}) {
							const float ax = face_l.x + lat, az = face_l.z - od;
							const float ay = top_col(ax, az, std::max(3.5f, floor_y + 1.0f), 1.0f, true);
							if (ay > -900.0f) { anchor_pos = to_world(poi, Vec3(ax, ay, az)); have_anchor = true; break; }
						}
						if (have_anchor) break;
					}
					if (!have_anchor) anchor_pos = to_world(poi, Vec3(face_l.x, 1.8f, face_l.z - 2.5f));
					const int ai = push_anchor(CityChallengeAnchor::VAULT, anchor_pos, out_w, poi_idx);
					push_chest_plan(ai, poi_idx, tier, chest_w, 2, std::atan2(out_w.x, out_w.z));
				} else {
					struct TowerInfo { float cx, cz, roof_h; Vec3 axis; float tilt; bool tilted; };
					auto get_tower = [&](int which) -> TowerInfo {
						const uint32_t h = which == 0 ? hash3(1, 7, (int)poi.id, 509u) : hash3(2, 7, (int)poi.id, 509u);
						const uint32_t bid = which == 0 ? (h | 1u) : (h | 2u);
						TowerInfo t;
						t.cx = which == 0 ? (-rx + 5.5f * S) : (rx - 5.5f * S);
						t.cz = which == 0 ? (-rz + 5.5f * S) : (rz - 5.5f * S);
						t.roof_h = which == 0 ? poi.roof_y * 0.72f : poi.roof_y * 0.58f;
						t.tilted = building_tilt(t.cx, t.cz, bid, 0.42f, true, t.axis, t.tilt);
						return t;
					};
					auto tower_nom = [&](const TowerInfo &t) {
						if (t.tilted) {
							const Vec3 r = rotate_axis(Vec3(0, t.roof_h, 0), t.axis, -t.tilt);
							return Vec3(t.cx + r.x, r.y, t.cz + r.z);
						}
						return Vec3(t.cx, t.roof_h, t.cz);
					};
					auto find_top_spot = [&](const Vec3 &center, float y_nom, float y_lo, float y_hi) -> Vec3 {
						std::vector<std::pair<float, std::pair<float, float>>> offs;
						for (int dz = -4; dz <= 4; dz++)
							for (int dx = -4; dx <= 4; dx++)
								offs.push_back({(float)(dx * dx + dz * dz), {(float)dx, (float)dz}});
						std::sort(offs.begin(), offs.end(), [](const auto &a, const auto &b) { return a.first < b.first; });
						for (const auto &o : offs) {
							const float lx = center.x + o.second.first, lz = center.z + o.second.second;
							for (float y = poi.roof_y + 10.0f; y >= y_lo; y -= 0.5f) {
								const Vec3 w = to_world(poi, Vec3(lx, y, lz));
								if (!macro_eval(w, nullptr)) continue;
								if (y > y_hi) break;
								const float ry = refine_macro(lx, lz, y);
								if (macro_eval(to_world(poi, Vec3(lx, ry + 0.6f, lz)), nullptr) ||
										macro_eval(to_world(poi, Vec3(lx, ry + 1.5f, lz)), nullptr))
									break;
								bool floor_ok = true;
								for (float dd = 0.05f; dd <= 1.0001f; dd += 0.05f)
									if (!macro_eval(to_world(poi, Vec3(lx, ry - dd, lz)), nullptr)) { floor_ok = false; break; }
								if (!floor_ok) break;
								return Vec3(lx, ry, lz);
							}
						}
						return Vec3(-999, -999, -999);
					};
					Vec3 chest_l(-999, -999, -999);
					for (int which = 0; which < 2 && chest_l.x < -900.0f; which++) {
						const TowerInfo t = get_tower(which);
						const Vec3 nom = tower_nom(t);
						chest_l = find_top_spot(nom, t.roof_h,
								which == 0 ? poi.roof_y * 0.42f : poi.roof_y * 0.34f,
								which == 0 ? poi.roof_y * 0.82f : poi.roof_y * 0.72f);
					}
					if (chest_l.x > -900.0f) {
						auto find_lip = [&](float y_lo, float y_hi) -> Vec3 {
							for (int k = 0; k < 36; k++) {
								const float ang = k * (2.0f * PI_F / 36.0f);
								for (float rad : {14.0f, 13.0f, 15.0f, 12.0f, 16.0f}) {
									const float lx = chest_l.x + rad * std::cos(ang);
									const float lz = chest_l.z + rad * std::sin(ang);
									if (std::fabs(lx) > rx * 1.25f || std::fabs(lz) > rz * 1.25f) continue;
									for (float y = poi.roof_y + 10.0f; y >= y_lo; y -= 0.5f) {
										const Vec3 w = to_world(poi, Vec3(lx, y, lz));
										if (!macro_eval(w, nullptr)) continue;
										if (y > y_hi) break;
										const float ry = refine_macro(lx, lz, y);
										if (macro_eval(to_world(poi, Vec3(lx, ry + 0.6f, lz)), nullptr) ||
												macro_eval(to_world(poi, Vec3(lx, ry + 1.5f, lz)), nullptr))
											break;
										bool floor_ok = true;
										for (float dd = 0.05f; dd <= 1.0001f; dd += 0.05f)
											if (!macro_eval(to_world(poi, Vec3(lx, ry - dd, lz)), nullptr)) { floor_ok = false; break; }
										if (!floor_ok) break;
										const float mxl = (lx + chest_l.x) * 0.5f;
										const float mzl = (lz + chest_l.z) * 0.5f;
										if (macro_eval(to_world(poi, Vec3(mxl, ry + 0.8f, mzl)), nullptr) ||
												macro_eval(to_world(poi, Vec3(mxl, chest_l.y + 0.8f, mzl)), nullptr))
											continue;
										return Vec3(lx, ry, lz);
									}
								}
							}
							return Vec3(-999, -999, -999);
						};
						Vec3 lip_l = find_lip(poi.roof_y * 0.82f, poi.roof_y + 8.0f);
						if (lip_l.x < -900.0f) lip_l = find_lip(poi.roof_y * 0.34f, poi.roof_y * 0.72f);
						if (lip_l.x > -900.0f) {
							const Vec3 chest_w = to_world(poi, chest_l);
							const Vec3 lip_w = to_world(poi, lip_l);
							clear_scatter_local(Vec3(chest_l.x, chest_l.y + 0.5f, chest_l.z), Vec3(0.75f, 0.9f, 0.75f), 0.0f, 0.2f);
							clear_scatter_local(Vec3(lip_l.x, lip_l.y + 0.5f, lip_l.z), Vec3(0.75f, 0.9f, 0.75f), 0.0f, 0.2f);
							const Vec3 approach = norm_h(Vec3(chest_w.x - lip_w.x, 0, chest_w.z - lip_w.z));
							const int ai = push_anchor(CityChallengeAnchor::CHASM, lip_w, approach, poi_idx);
							push_chest_plan(ai, poi_idx, tier, chest_w, 0, std::atan2(approach.x, approach.z));
						}
					}
				}
				break;
			}
			case CityPOI::SHIP: {
				const float hl = poi.size.x * 0.5f, hb = poi.size.z * 0.5f;
				const float deck_y = (9.5f + (float)(poi.id % 3)) * S;
				const float roll = (((poi.id & 1u) ? 1.0f : -1.0f) * (0.09f + 0.08f * unit(poi.id >> 8)));
				const float pitch = (((poi.id & 2u) ? 1.0f : -1.0f) * (0.04f + 0.05f * unit(poi.id >> 16)));
				const float cr = std::cos(roll), sr = std::sin(roll), cp = std::cos(pitch), sp = std::sin(pitch);
				const float pivot = 6.0f * S;
				auto sp_to_lp = [&](const Vec3 &v) {
					const float sy = v.y - pivot;
					const float ry1 = cr * sy + sr * v.z;
					const float lz = -sr * sy + cr * v.z;
					const float lx = cp * v.x + sp * ry1;
					const float ly = -sp * v.x + cp * ry1 + pivot;
					return Vec3(lx, ly, lz);
				};
				auto sp_axis = [&](const Vec3 &v) {
					const float ry1 = cr * v.y + sr * v.z;
					const float lz = -sr * v.y + cr * v.z;
					const float lx = cp * v.x + sp * ry1;
					const float ly = -sp * v.x + cp * ry1;
					return local_dir(poi, Vec3(lx, ly, lz));
				};
				auto sp_to_w = [&](const Vec3 &v) { return to_world(poi, sp_to_lp(v)); };
				auto add_sp_obb = [&](const Vec3 &spc, const Vec3 &he, uint8_t mat, bool carve = false) {
					push_obb(poi, sp_to_w(spc), he, mat, carve, sp_axis(Vec3(1, 0, 0)), sp_axis(Vec3(0, 1, 0)),
							sp_axis(Vec3(0, 0, 1)));
				};
				auto deck_surface = [&](float sx, float sz, float y_nom) -> Vec3 {
					const Vec3 base = sp_to_w(Vec3(sx, y_nom, sz));
					for (float y = base.y + 1.5f; y >= base.y - 1.8f; y -= 0.25f) {
						const Vec3 p(base.x, y, base.z);
						if (!is_sol_w(p)) continue;
						if (!is_sol_w(Vec3(base.x, y + 0.6f, base.z)) && !is_sol_w(Vec3(base.x, y + 1.5f, base.z)))
							return p;
						return Vec3(base.x, base.y, base.z);
					}
					return Vec3(base.x, base.y, base.z);
				};

				// STEAM_SHAFT: foremast cross-yard chest + boiler stand point on the open deck below.
				const float fx = hl * 0.32f;
				const float zsign = ((poi.id >> 5) & 1u) ? 1.0f : -1.0f;
				const float z_chest = zsign * 5.4f;
				const Vec3 shaft_chest = sp_to_w(Vec3(fx, deck_y + 7.9f * S + 0.02f, z_chest));
				const float h2z = hb * 0.52f;
				const float beam_here = std::max(1.2f, hb * (1.0f - 0.85f * 0.04f));
				float boiler_z = zsign * std::min(beam_here - 1.0f, h2z + 1.5f);
				Vec3 boiler_pos = deck_surface(fx, boiler_z, deck_y);
				if (boiler_pos.y < 1.0f || is_sol_w(Vec3(boiler_pos.x, boiler_pos.y + 1.0f, boiler_pos.z)) ||
						is_sol_w(Vec3(boiler_pos.x, boiler_pos.y + 2.0f, boiler_pos.z))) {
					boiler_z = -boiler_z;
					boiler_pos = deck_surface(fx, boiler_z, deck_y);
				}
				const Vec3 shaft_approach = Vec3(shaft_chest.x - boiler_pos.x, shaft_chest.y - boiler_pos.y,
						shaft_chest.z - boiler_pos.z);
				const float shaft_len = std::sqrt(shaft_approach.x * shaft_approach.x + shaft_approach.y * shaft_approach.y +
						shaft_approach.z * shaft_approach.z);
				const Vec3 shaft_app = shaft_len > 1e-4f ? Vec3(shaft_approach.x / shaft_len,
						shaft_approach.y / shaft_len, shaft_approach.z / shaft_len) : Vec3(0, 1, 0);
				const int shaft_ai = push_anchor(CityChallengeAnchor::STEAM_SHAFT, boiler_pos, shaft_app, poi_idx);
				push_chest_plan(shaft_ai, poi_idx, tier, shaft_chest, 0, std::atan2(shaft_app.x, shaft_app.z));

				// CARGO_HOLD: capped midship hold h1 with a chest on its floor.
				const float h1_half = hb * 0.58f;
				const float h1_x0 = -hl * 0.22f, h1_x1 = hl * 0.08f;
				const float h1_cx = (h1_x0 + h1_x1) * 0.5f;
				const float beam_hx = (h1_x1 - h1_x0) * 0.5f + 0.2f;
				const float side_hz = (h1_half - 0.5f) * 0.5f;
				const float side_cz = 0.5f + side_hz;
				clear_scatter_obb(sp_to_w(Vec3(h1_cx, deck_y + 0.5f, 0.0f)), Vec3(beam_hx, 2.2f, h1_half),
						sp_axis(Vec3(1, 0, 0)), sp_axis(Vec3(0, 1, 0)), sp_axis(Vec3(0, 0, 1)), 0.3f);
				for (float side : {-1.0f, 1.0f}) {
					const uint8_t bm = side > 0.0f ? CITY_TIMBER : CITY_BROKEN_CONCRETE;
					add_sp_obb(Vec3(h1_cx, deck_y + 0.5f, side * side_cz), Vec3(beam_hx, 0.5f, side_hz), bm);
				}
				const Vec3 cargo_chest = sp_to_w(Vec3(-hl * 0.17f, deck_y - 2.0f * S + 0.03f, 0.0f));
				const float rim_z = ((poi.id >> 6) & 1u) ? 1.0f : -1.0f;
				float rim_abs = std::min(hb * 0.94f, h1_half + 1.5f);
				Vec3 rim_pos = deck_surface(h1_cx, rim_z * rim_abs, deck_y);
				if (is_sol_w(Vec3(rim_pos.x, rim_pos.y + 1.0f, rim_pos.z))) {
					rim_abs = h1_half + 2.0f;
					rim_pos = deck_surface(h1_cx, -rim_z * rim_abs, deck_y);
				}
				const Vec3 cargo_app = norm_h(Vec3(cargo_chest.x - rim_pos.x, 0, cargo_chest.z - rim_pos.z),
						local_dir(poi, Vec3(0, 0, -rim_z)));
				const int cargo_ai = push_anchor(CityChallengeAnchor::CARGO_HOLD, rim_pos, cargo_app, poi_idx);
				push_chest_plan(cargo_ai, poi_idx, tier, cargo_chest, 2, std::atan2(cargo_app.x, cargo_app.z));
				break;
			}
			case CityPOI::WALL: {
				const float hx = poi.size.x * 0.5f, hz = poi.size.z * 0.5f;
				const float crown_y = poi.roof_y - 2.0f;
				const float y_probe = 8.5f;
				const float hf = std::clamp((y_probe - BED) / (crown_y - BED), 0.0f, 1.0f);
				const float thick_probe = hz * (1.0f - 0.16f * hf);
				const float bd_probe = std::min(1.8f, thick_probe * 0.30f);
				const float pz_probe = thick_probe - bd_probe - 0.15f;
				struct Bay { float x; float side; };
				std::vector<Bay> bays;
				for (int k = -5; k <= 5; k++) {
					const float xb = 7.5f + 15.0f * k;
					if (std::fabs(xb) > hx - 3.5f) continue;
					for (float side : {1.0f, -1.0f}) {
						uint8_t m = 255;
						const Vec3 gw = to_world(poi, Vec3(xb, y_probe, side * pz_probe));
						if (macro_eval(gw, &m) && m == CITY_GLASS) bays.push_back({xb, side});
					}
				}
				if (!bays.empty()) {
					const int bi = (int)(hash3(poi_idx, 1101, (int)poi.id, seed) % (uint32_t)bays.size());
					const float xb = bays[bi].x, side = bays[bi].side;
					const float target_y = crown_y * 0.55f;
					const float seg_half = 1.4f, step = 2.2f;
					int seg = 0;
					for (float y = 6.0f + seg_half; y <= target_y + 0.5f; y += step, seg++) {
						const float hf_s = std::clamp((y - BED) / (crown_y - BED), 0.0f, 1.0f);
						const float thick_s = hz * (1.0f - 0.16f * hf_s);
						const float bd_s = std::min(1.8f, thick_s * 0.30f);
						const float zc = side * (thick_s - bd_s - 0.65f);
						const float xoff = 0.4f * ((seg & 1) ? 1.0f : -1.0f);
						const uint8_t sm = ((seg + (int)(poi.id & 1u)) & 1) ? CITY_SNOW : CITY_RUBBLE;
						// Carve first: a slightly smaller subtractive OBB turns the wall macro to air so the soft vein owns
						// the full ~1.4 m depth instead of losing its back half to macro concrete/overgrowth.
						add_local_obb(poi, Vec3(xb + xoff, y, zc), Vec3(1.25f, seg_half - 0.05f, 0.70f), sm, true);
						add_local_obb(poi, Vec3(xb + xoff, y, zc), Vec3(1.3f, seg_half, 0.75f), sm);
					}
					const float walk_y = crown_y * 0.52f;
					const float hf_w = std::clamp((walk_y - BED) / (crown_y - BED), 0.0f, 1.0f);
					const float thick_w = hz * (1.0f - 0.16f * hf_w);
					const float wz = side * (thick_w + 1.2f);
					float wy = top_col(xb, wz, walk_y + 2.5f, walk_y - 2.5f, true);
					if (wy < -900.0f) wy = walk_y + 0.7f;
					const Vec3 anchor_pos = to_world(poi, Vec3(xb, wy, wz));
					const float tangent = xb > 0.0f ? -1.0f : 1.0f;
					const Vec3 approach = local_dir(poi, Vec3(tangent, 0, 0));
					push_anchor(CityChallengeAnchor::WALL_TUNNEL, anchor_pos, approach, poi_idx);

					// ICE_LOCK on the adjacent walkway bay.
					float x_ice = xb + 15.0f * tangent;
					if (std::fabs(x_ice) > hx - 3.5f) x_ice = xb - 15.0f * tangent;
					if (std::fabs(x_ice) > hx - 3.5f) x_ice = xb;
					const float hf_i = std::clamp((walk_y - BED) / (crown_y - BED), 0.0f, 1.0f);
					const float thick_i = hz * (1.0f - 0.16f * hf_i);
					float iz = side * (thick_i + 0.85f);
					float iy = top_col(x_ice, iz, walk_y + 2.5f, walk_y - 2.5f, true);
					if (iy < -900.0f) {
						iz = -side * (thick_i + 0.85f);
						iy = top_col(x_ice, iz, walk_y + 2.5f, walk_y - 2.5f, true);
					}
					if (iy < -900.0f) iy = walk_y + 0.7f;
					const Vec3 ice_chest_w = to_world(poi, Vec3(x_ice, iy, iz));
					clear_scatter_local(Vec3(x_ice, iy + 1.1f, iz), Vec3(1.4f, 1.4f, 1.4f), 0.0f, 0.15f);
					add_local_obb(poi, Vec3(x_ice, iy + 1.1f, iz), Vec3(1.4f, 1.4f, 1.4f), CITY_ICE);
					const Vec3 ice_app = local_dir(poi, Vec3(x_ice >= 0.0f ? -1.0f : 1.0f, 0, 0));
					const int ice_ai = push_anchor(CityChallengeAnchor::ICE_LOCK, ice_chest_w, ice_app, poi_idx);
					push_chest_plan(ice_ai, poi_idx, tier, ice_chest_w, 2, std::atan2(ice_app.x, ice_app.z));
				}
				break;
			}
			case CityPOI::FLOATING_ISLAND: {
				const float rx = poi.size.x * 0.5f;
				const float top_y = poi.base_y + poi.size.y * 0.68f;
				const float sky_side = ((poi.id >> 3) & 1u) ? 1.0f : -1.0f;
				const float sx = sky_side * 0.64f * rx;
				clear_scatter_local(Vec3(sx, top_y - 2.2f, 0.0f), Vec3(2.25f, 2.4f, 2.25f), 0.0f, 0.35f);
				add_local_obb(poi, Vec3(sx, top_y - 2.6f, 0.0f), Vec3(2.25f, 1.9f, 2.25f), CITY_RUBBLE, true);
				add_local_obb(poi, Vec3(sx, top_y - 0.15f, 0.0f), Vec3(1.6f, 0.75f, 1.6f), CITY_RUBBLE, true);
				add_local_obb(poi, Vec3(sx, top_y - 0.1f, 0.0f), Vec3(1.6f, 0.35f, 1.6f), CITY_GLASS);
				const Vec3 sky_chest_w = to_world(poi, Vec3(sx, top_y - 4.5f + 0.03f, 0.0f));
				float ax = sx - sky_side * 3.2f;
				float az = 0.0f;
				float ay = top_col(ax, az, top_y + 3.0f, top_y - 1.5f, true);
				if (ay < -900.0f) {
					for (float dx : {0.0f, -0.8f, 0.8f, -1.6f, 1.6f}) {
						for (float dz : {0.0f, 0.9f, -0.9f, 1.5f, -1.5f}) {
							const float ty = top_col(ax + dx, dz, top_y + 2.0f, top_y - 1.0f, true);
							if (ty > -900.0f) { ax += dx; az = dz; ay = ty; break; }
						}
						if (ay > -900.0f) break;
					}
				}
				if (ay < -900.0f) ay = top_y + 0.4f;
				const Vec3 sky_anchor = to_world(poi, Vec3(ax, ay, az));
				const Vec3 sky_app = local_dir(poi, Vec3(sky_side, 0, 0));
				const int sky_ai = push_anchor(CityChallengeAnchor::SKYLIGHT_VAULT, sky_anchor, sky_app, poi_idx);
				push_chest_plan(sky_ai, poi_idx, tier, sky_chest_w, 2, std::atan2(sky_app.x, sky_app.z));

				// Sky-chasm launch lip on the outer deck edge.
				const float edge_side = ((poi.id >> 4) & 1u) ? 1.0f : -1.0f;
				float ex = edge_side * (0.88f * rx - 0.8f);
				float ey = top_col(ex, 0.0f, top_y + 3.0f, top_y - 1.5f, true);
				if (ey < -900.0f) {
					for (float dx : {0.0f, -1.2f, 1.2f, -2.4f}) {
						for (float dz : {0.0f, 1.0f, -1.0f}) {
							const float ty = top_col(ex + dx, dz, top_y + 2.0f, top_y - 1.0f, true);
							if (ty > -900.0f) { ex += dx; ey = ty; break; }
						}
						if (ey > -900.0f) break;
					}
				}
				if (ey < -900.0f) ey = top_y + 0.4f;
				const Vec3 chasm_pos = to_world(poi, Vec3(ex, ey, 0.0f));
				const Vec3 chasm_app = local_dir(poi, Vec3(edge_side, 0, 0));
				push_anchor(CityChallengeAnchor::CHASM, chasm_pos, chasm_app, poi_idx);
				break;
			}
			case CityPOI::SPIRE: {
				const float crown_y = poi.roof_y - 18.0f * S;
				const float deck_top = crown_y + 0.5f;
				const float floor_top = deck_top + 0.3f;
				clear_scatter_local(Vec3(0.0f, floor_top + 1.7f, 0.0f), Vec3(2.3f, 1.8f, 2.3f), 0.0f, 0.2f);
				add_local_obb(poi, Vec3(0, deck_top + 0.15f, 0), Vec3(2.2f, 0.15f, 2.2f), CITY_CONCRETE);
				for (float sx : {-1.8f, 0.0f, 1.8f}) {
					for (float sz : {-1.8f, 0.0f, 1.8f}) {
						if (sx == 0.0f && sz == 0.0f) continue;
						add_local_obb(poi, Vec3(sx, floor_top + 1.7f, sz), Vec3(0.25f, 1.7f, 0.25f),
								((sx == 0.0f || sz == 0.0f) ? CITY_CONCRETE : CITY_WEATHERED_STONE));
					}
				}
				add_local_obb(poi, Vec3(0, floor_top + 1.2f, -1.8f), Vec3(1.8f, 1.2f, 0.15f), CITY_GLASS);
				const Vec3 cage_chest_w = to_world(poi, Vec3(0.0f, floor_top + 0.03f, 0.0f));
				const Vec3 cage_app = norm_h(local_dir(poi, Vec3(0, 0, -1)), local_dir(poi, Vec3(0, 0, 1)));
				const int cage_ai = push_anchor(CityChallengeAnchor::ELECTRIC_CAGE, cage_chest_w, cage_app, poi_idx);
				push_chest_plan(cage_ai, poi_idx, tier, cage_chest_w, 2, std::atan2(cage_app.x, cage_app.z));
				break;
			}
			default:
				break;
		}
	}
}

// Thin 1 m wide Timber/Rubble support columns under about one in three crate_low/crate_mid spots, so undermining a
// column drops the relic standing on it.
void CityTerrain::place_pedestals() {
	const float PED_H = 2.5f, HALF = 0.5f;
	struct Camp {
		CityPOI *poi = nullptr;
		bool low = false;
		int want = 0;
		int count = 0;
	};
	std::vector<Camp> camps;
	int low_total = 0, mid_total = 0;
	for (CityPOI &poi : pois) {
		// Islands use their CRANE / SEA_CAVE set-pieces instead of pedestal fallbacks.
		const bool low = poi.kind == CityPOI::RUIN_CLUSTER;
		const bool mid = poi.kind == CityPOI::SHIP || poi.kind == CityPOI::WALL;
		if (!low && !mid) continue;
		const int want = low ? 2 : ((std::sqrt(poi.center.x * poi.center.x + poi.center.z * poi.center.z) > 280.0f * S) ? 4 : 3);
		camps.push_back({&poi, low, want, 0});
		if (low) low_total += want;
		else mid_total += want;
	}
	int low_target = (low_total + 1) / 3, mid_target = (mid_total + 1) / 3;
	for (Camp &c : camps) {
		if (!c.low || low_target <= 0) continue;
		c.count = 1;
		low_target--;
	}
	for (Camp &c : camps) {
		if (c.low || mid_target <= 0) continue;
		c.count = 1;
		mid_target--;
	}
	for (Camp &c : camps) {
		if (c.low || c.want < 4 || mid_target <= 0 || c.count >= 2) continue;
		c.count++;
		mid_target--;
	}
	for (Camp &c : camps) {
		if (c.low || mid_target <= 0) continue;
		c.count++;
		mid_target--;
	}

	for (Camp &camp : camps) {
		CityPOI &poi = *camp.poi;
		if (camp.count <= 0) continue;
		const float lo[2] = {poi.bmin.x - 1.0f, poi.bmin.z - 1.0f};
		const float hi[2] = {poi.bmax.x + 1.0f, poi.bmax.z + 1.0f};
		std::vector<const CityPOI *> near;
		std::vector<CityPOI> sky_buf;
		near_pois_ptrs(lo, hi, near, sky_buf);
		std::vector<ActivePOI> active;
		const float y_hi = poi.bmax.y + 1.5f;
		const float y_lo = std::max(camp.low ? 2.0f : 4.0f * S, 1.5f);
		for (int k = 0; k < camp.count; k++) {
			bool placed = false;
			for (int t = 0; t < 96 && !placed; t++) {
				const uint32_t h = hash3(t, 701 + k * 17, (int)poi.id, seed + 829u);
				const float px = range(h, poi.bmin.x + 2.0f, poi.bmax.x - 2.0f);
				const float pz = range(h >> 16, poi.bmin.z + 2.0f, poi.bmax.z - 2.0f);
				if (t < 64) {
					const float cdx = px - poi.center.x, cdz = pz - poi.center.z;
					if (cdx * cdx + cdz * cdz < 100.0f) continue;
				}
				bool near_ped = false;
				for (const Vec3 &prev : poi.pedestal_tops) {
					const float dx = px - prev.x, dz = pz - prev.z;
					if (dx * dx + dz * dz < 9.0f) near_ped = true;
				}
				if (near_ped) continue;
				const int pidx = (int)(&poi - pois.data());
				for (const ChallengeChestPlan &plan : challenge_chest_plans) {
					if (plan.spot.poi_index != pidx) continue;
					const float dx = px - plan.spot.pos.x, dz = pz - plan.spot.pos.z;
					if (dx * dx + dz * dz < 20.25f) near_ped = true;
				}
				for (const CityChallengeAnchor &a : challenge_anchors) {
					if (a.poi_index != pidx) continue;
					const float dx = px - a.pos.x, dz = pz - a.pos.z;
					if (dx * dx + dz * dz < 20.25f) near_ped = true;
				}
				if (near_ped) continue;
				const size_t n_active = gather_active(near, px - 1.5f, y_lo - 2.0f, pz - 1.5f, px + 1.5f,
						y_hi + 2.0f, pz + 1.5f, active);
				auto is_sol = [&](const Vec3 &p) {
					Nearest nr;
					add_ground(nr, p, seed, starter_pier_yaw);
					for (size_t i = 0; i < n_active; i++) add_poi_active(nr, active[i], p);
					return sdf_to_density(std::clamp(nr.sd / 0.5f, -2.0f, 2.0f)) >= 128;
				};
				for (float py = y_hi; py >= y_lo; py -= 0.5f) {
					if (!is_sol(Vec3(px, py, pz))) continue;
					const float top = py + PED_H;
					const Vec3 stand(px, top + 1.0f, pz);
					if (top + 1.8f > y_hi || is_sol(stand) || is_sol(Vec3(px, stand.y + 0.8f, pz)))
						break;
					bool clear = true;
					for (float dy : {-0.4f, 0.5f})
						for (float d : {-0.85f, 0.85f}) {
							if (is_sol(Vec3(px + d, top + dy, pz)) || is_sol(Vec3(px, top + dy, pz + d))) clear = false;
						}
					if (!clear) break;
					CityProp pr;
					pr.shape = CityProp::OBB;
					pr.pos = Vec3(px, py + (PED_H - 0.5f) * 0.5f, pz);
					pr.half_extents = Vec3(HALF, (PED_H + 0.5f) * 0.5f, HALF);
					pr.material = ((h >> 8) & 1u) ? CITY_TIMBER : CITY_RUBBLE;
					finalize_prop_bounds(pr);
					poi.props.push_back(pr);
					poi.pedestal_tops.push_back(stand);
					placed = true;
					break;
				}
			}
		}
	}
}

void CityTerrain::place_chests() {
	constexpr float VISIBLE_MIN_SPACING = 14.0f;
	constexpr float VISIBLE_MIN_SQ = VISIBLE_MIN_SPACING * VISIBLE_MIN_SPACING;
	constexpr float BURIED_MIN_SPACING = 5.0f;
	constexpr float BURIED_MIN_SQ = BURIED_MIN_SPACING * BURIED_MIN_SPACING;
	chest_spots.clear();

	// 1. Starter Pier fixed chest (Bloody Burn), resting flush on the y = 3.0 plinth top, facing back down the pier.
	CityChestSpot starter;
	starter.pos = Vec3(starter_relic_point.x, 3.0f, starter_relic_point.z);
	starter.tier = 0;
	starter.buried = false;
	starter.yaw = std::atan2(-std::cos(starter_pier_yaw), -std::sin(starter_pier_yaw));
	starter.poi_index = -1;
	chest_spots.push_back(starter);

	std::vector<Vec3> visible_positions;
	visible_positions.push_back(starter.pos);

	auto far_from_visible = [&](const Vec3 &p) {
		for (const Vec3 &v : visible_positions) {
			const float dx = p.x - v.x, dy = p.y - v.y, dz = p.z - v.z;
			if (dx * dx + dy * dy + dz * dz < VISIBLE_MIN_SQ) return false;
		}
		return true;
	};
	auto far_from_all = [&](const Vec3 &p) {
		for (const CityChestSpot &s : chest_spots) {
			const float dx = p.x - s.pos.x, dy = p.y - s.pos.y, dz = p.z - s.pos.z;
			if (dx * dx + dy * dy + dz * dz < BURIED_MIN_SQ) return false;
		}
		return true;
	};

	// Identify anchor Sunken Island (closest ISLAND to spawn) so any buried chest there stays H1 diggable.
	int anchor_idx = -1;
	float anchor_d2 = 1e30f;
	for (int i = 0; i < (int)pois.size(); i++) {
		if (pois[i].kind != CityPOI::ISLAND) continue;
		const float d2 = pois[i].center.x * pois[i].center.x + pois[i].center.z * pois[i].center.z;
		if (d2 < anchor_d2) { anchor_d2 = d2; anchor_idx = i; }
	}

	// Reserve the set-piece challenge chest slots before the regular visible/buried passes.
	std::vector<int> reserved_per_poi(pois.size(), 0);
	for (const ChallengeChestPlan &plan : challenge_chest_plans) {
		const int idx = (int)chest_spots.size();
		chest_spots.push_back(plan.spot);
		if (plan.anchor_index >= 0 && plan.anchor_index < (int)challenge_anchors.size())
			challenge_anchors[plan.anchor_index].chest_index = idx;
		visible_positions.push_back(plan.spot.pos);
		if (plan.spot.poi_index >= 0 && plan.spot.poi_index < (int)reserved_per_poi.size())
			reserved_per_poi[plan.spot.poi_index]++;
	}

	for (int poi_idx = 0; poi_idx < (int)pois.size(); poi_idx++) {
		CityPOI &poi = pois[poi_idx];
		uint8_t tier = 0;
		int target_visible = 0;
		int target_buried = 0;
		const uint32_t split_h = hash3(poi_idx, 911, (int)poi.id, seed + 1337u);
		switch (poi.kind) {
			case CityPOI::ISLAND:
			case CityPOI::RUIN_CLUSTER:
				tier = 1;
				if (split_h % 3u == 0u) { target_visible = 1; target_buried = 1; }
				else { target_visible = 2; target_buried = 0; }
				break;
			case CityPOI::SHIP:
			case CityPOI::WALL:
				tier = 2;
				target_visible = 2;
				target_buried = 1;
				break;
			case CityPOI::FLOATING_ISLAND:
				tier = 3;
				target_visible = 2;
				target_buried = 1;
				break;
			case CityPOI::SPIRE:
				tier = 3;
				target_visible = 3;
				target_buried = 1;
				break;
			default:
				continue;
		}
		{
			const int reserved = reserved_per_poi[poi_idx];
			const int take_visible = std::min(target_visible, reserved);
			target_visible -= take_visible;
			target_buried = std::max(0, target_buried - (reserved - take_visible));
		}

		const float lo[2] = {poi.bmin.x - 2.0f, poi.bmin.z - 2.0f};
		const float hi[2] = {poi.bmax.x + 2.0f, poi.bmax.z + 2.0f};
		std::vector<const CityPOI *> near;
		std::vector<CityPOI> sky_buf;
		near_pois_ptrs(lo, hi, near, sky_buf);
		std::vector<ActivePOI> active;
		size_t n_active = 0;

		auto is_sol = [&](const Vec3 &p) {
			Nearest nr;
			add_ground(nr, p, seed, starter_pier_yaw);
			for (size_t k = 0; k < n_active; k++) add_poi_active(nr, active[k], p);
			return sdf_to_density(std::clamp(nr.sd / 0.5f, -2.0f, 2.0f)) >= 128;
		};
		auto refine_surface = [&](float px, float py_sol, float pz) {
			float lo_y = py_sol, hi_y = py_sol + 0.5f;
			for (int it = 0; it < 3; it++) {
				const float mid = 0.5f * (lo_y + hi_y);
				if (is_sol(Vec3(px, mid, pz))) lo_y = mid;
				else hi_y = mid;
			}
			return lo_y;
		};

		const float x0 = poi.bmin.x + 1.5f, x1 = std::max(x0 + 1.0f, poi.bmax.x - 1.5f);
		const float z0 = poi.bmin.z + 1.5f, z1 = std::max(z0 + 1.0f, poi.bmax.z - 1.5f);
		const float y_hi = poi.bmax.y + 1.5f;
		const float y_lo = (poi.kind == CityPOI::ISLAND || poi.kind == CityPOI::RUIN_CLUSTER) ? 2.0f
				: (poi.kind == CityPOI::SHIP || poi.kind == CityPOI::WALL) ? 4.0f * S
				: 20.0f * S;

		int placed_visible = 0;
		auto push_visible = [&](const Vec3 &surf, bool allow_sink, uint32_t h) {
			CityChestSpot spot;
			spot.pos = surf;
			spot.tier = tier;
			spot.buried = false;
			spot.poi_index = poi_idx;
			const float dx = surf.x - poi.center.x, dz = surf.z - poi.center.z;
			spot.yaw = (dx * dx + dz * dz > 1.0f) ? std::atan2(dx, dz) : range(h, 0.0f, 2.0f * PI_F);
			if (allow_sink && (h & 3u) == 0u) {
				spot.pos.y -= 0.14f;
				spot.tilt_x = range(h >> 8, -0.12f, 0.12f);
				spot.tilt_z = range(h >> 16, -0.12f, 0.12f);
			}
			chest_spots.push_back(spot);
			visible_positions.push_back(spot.pos);
			placed_visible++;
		};

		// Visible Pass 1: POI visual apex surface.
		if (placed_visible < target_visible) {
			float apex_lo = 0.50f * std::max(1.0f, poi.roof_y);
			float apex_hi = y_hi;
			if (poi.kind == CityPOI::WALL) apex_lo = 0.65f * std::max(1.0f, poi.roof_y);
			else if (poi.kind == CityPOI::FLOATING_ISLAND) apex_lo = 0.65f * std::max(1.0f, poi.roof_y);
			else if (poi.kind == CityPOI::SPIRE) {
				apex_lo = poi.roof_y - 24.0f * S;
				apex_hi = poi.roof_y - 12.0f * S;
			}
			apex_lo = std::max(apex_lo, 1.5f);
			if (apex_hi >= apex_lo) {
				const float step = 3.0f;
				std::vector<std::pair<float, float>> cols;
				for (float px = x0; px <= x1 + 1e-3f; px += step)
					for (float pz = z0; pz <= z1 + 1e-3f; pz += step)
						cols.emplace_back(px, pz);
				std::sort(cols.begin(), cols.end(), [&](const auto &a, const auto &b) {
					const float da = (a.first - poi.center.x) * (a.first - poi.center.x) +
							(a.second - poi.center.z) * (a.second - poi.center.z);
					const float db = (b.first - poi.center.x) * (b.first - poi.center.x) +
							(b.second - poi.center.z) * (b.second - poi.center.z);
					return da != db ? da < db : a < b;
				});
				bool found = false;
				Vec3 best;
				for (const auto &col : cols) {
					const float px = col.first, pz = col.second;
					if (poi.kind == CityPOI::SHIP) {
						const float dx = px - poi.center.x, dz = pz - poi.center.z;
						if (dx * dx + dz * dz < 16.0f) continue;
					}
					n_active = gather_active(near, px - 0.6f, apex_lo - 2.0f, pz - 0.6f,
							px + 0.6f, apex_hi + 2.5f, pz + 0.6f, active);
					for (float py = apex_hi; py >= apex_lo; py -= 0.5f) {
						if (found && py + 0.5f <= best.y) break;
						if (!is_sol(Vec3(px, py, pz))) continue;
						const float sy = refine_surface(px, py, pz);
						const Vec3 surf(px, sy, pz);
						if (!is_sol(Vec3(px, sy + 0.6f, pz)) && !is_sol(Vec3(px, sy + 1.5f, pz)) &&
								far_from_visible(surf)) {
							best = surf;
							found = true;
						}
						break;
					}
				}
				if (found) push_visible(best, false, hash3(poi_idx, 101, (int)poi.id, seed));
			}
		}

		// Visible Pass 2: pedestal tops that satisfy VISIBLE_MIN_SPACING.
		for (size_t p_i = 0; p_i < poi.pedestal_tops.size() && placed_visible < target_visible; p_i++) {
			const Vec3 &stand = poi.pedestal_tops[p_i];
			const Vec3 surf(stand.x, stand.y - 1.0f, stand.z);
			if (far_from_visible(surf)) {
				push_visible(surf, false, hash3(poi_idx, 202 + (int)p_i, (int)poi.id, seed));
			}
		}

		// Visible Pass 3: additional well-spaced visible spots across the POI footprint.
		for (int t = 0; t < (int)(160 * WORLD_SCALE) && placed_visible < target_visible; t++) {
			const uint32_t h = hash3(t, 303, (int)poi.id, seed + 601u);
			const float px = range(h, x0, x1);
			const float pz = range(h >> 16, z0, z1);
			if (poi.kind == CityPOI::SHIP) {
				const float dx = px - poi.center.x, dz = pz - poi.center.z;
				if (dx * dx + dz * dz < 16.0f) continue;
			}
			n_active = gather_active(near, px - 0.6f, y_lo - 2.0f, pz - 0.6f,
					px + 0.6f, y_hi + 2.5f, pz + 0.6f, active);
			for (float py = y_hi; py >= y_lo; py -= 0.5f) {
				if (!is_sol(Vec3(px, py, pz))) continue;
				const float sy = refine_surface(px, py, pz);
				const Vec3 surf(px, sy, pz);
				if (!is_sol(Vec3(px, sy + 0.6f, pz)) && !is_sol(Vec3(px, sy + 1.5f, pz)) &&
						far_from_visible(surf)) {
					push_visible(surf, true, h);
				}
				break;
			}
		}

		// Automatic burial fallback: never crowd visible chests; convert overflow slots to buried caches.
		target_buried += std::max(0, target_visible - placed_visible);

		// Buried Pass: recess chest into walkable ground and bake a natural diggable SDF mound into poi.props.
		int placed_buried = 0;
		for (int t = 0; t < (int)(180 * WORLD_SCALE) && placed_buried < target_buried; t++) {
			const uint32_t h = hash3(t, 505 + placed_buried * 31, (int)poi.id, seed + 997u);
			const float bx0 = std::min(x1, x0 + 1.5f), bx1 = std::max(bx0, x1 - 1.5f);
			const float bz0 = std::min(z1, z0 + 1.5f), bz1 = std::max(bz0, z1 - 1.5f);
			const float px = range(h, bx0, bx1);
			const float pz = range(h >> 16, bz0, bz1);
			if (poi.kind == CityPOI::SHIP) {
				const float dx = px - poi.center.x, dz = pz - poi.center.z;
				if (dx * dx + dz * dz < 20.25f) continue;
			}
			n_active = gather_active(near, px - 2.0f, y_lo - 2.5f, pz - 2.0f,
					px + 2.0f, y_hi + 2.5f, pz + 2.0f, active);
			for (float py = y_hi; py >= y_lo; py -= 0.5f) {
				if (!is_sol(Vec3(px, py, pz))) continue;
				const float sy = refine_surface(px, py, pz);
				const Vec3 base(px, sy - 0.15f, pz);
				// Require clear headroom above and solid footing around the mound footprint so it doesn't float off a ledge.
				const bool headroom = !is_sol(Vec3(px, sy + 0.8f, pz)) && !is_sol(Vec3(px, sy + 1.8f, pz));
				const bool footing = is_sol(Vec3(px + 1.3f, sy - 0.7f, pz)) &&
						is_sol(Vec3(px - 1.3f, sy - 0.7f, pz)) &&
						is_sol(Vec3(px, sy - 0.7f, pz + 1.3f)) &&
						is_sol(Vec3(px, sy - 0.7f, pz - 1.3f));
				if (!headroom || !footing || !far_from_all(base)) break;

				uint8_t mound_mat = CITY_RUBBLE;
				const uint32_t mh = hash3(poi_idx, 777 + placed_buried, (int)poi.id, seed);
				switch (poi.kind) {
					case CityPOI::ISLAND:
						mound_mat = (mh & 1u) ? CITY_SAND : CITY_RUBBLE;
						break;
					case CityPOI::RUIN_CLUSTER:
						mound_mat = (poi_idx == anchor_idx || (mh % 10u) < 7u) ? CITY_RUBBLE : CITY_TIMBER;
						break;
					case CityPOI::SHIP:
						mound_mat = (mh & 1u) ? CITY_TIMBER : CITY_RUBBLE;
						break;
					case CityPOI::WALL:
						mound_mat = (mh & 1u) ? CITY_SNOW : CITY_ICE;
						break;
					case CityPOI::FLOATING_ISLAND:
						mound_mat = (mh & 1u) ? CITY_SNOW : CITY_RUBBLE;
						break;
					case CityPOI::SPIRE:
						mound_mat = (mh & 1u) ? CITY_RUBBLE : CITY_ICE;
						break;
					default:
						mound_mat = CITY_RUBBLE;
						break;
				}
				if (poi_idx == anchor_idx) mound_mat = (mh & 1u) ? CITY_SAND : CITY_RUBBLE;

				CityProp mound;
				mound.shape = CityProp::ROCK_BLOB;
				mound.pos = Vec3(px, sy + 0.35f, pz);
				mound.half_extents = Vec3(1.55f, 0.95f, 1.55f);
				mound.material = mound_mat;
				mound.noise_amp = 0.22f;
				mound.blend_k = 0.35f;
				finalize_prop_bounds(mound);
				poi.props.push_back(mound);
				poi.bmin.x = std::min(poi.bmin.x, mound.bmin.x);
				poi.bmin.y = std::min(poi.bmin.y, mound.bmin.y);
				poi.bmin.z = std::min(poi.bmin.z, mound.bmin.z);
				poi.bmax.x = std::max(poi.bmax.x, mound.bmax.x);
				poi.bmax.y = std::max(poi.bmax.y, mound.bmax.y);
				poi.bmax.z = std::max(poi.bmax.z, mound.bmax.z);

				CityChestSpot spot;
				spot.pos = base;
				spot.tier = tier;
				spot.buried = true;
				spot.lock_mode = 1;
				spot.yaw = range(h >> 4, 0.0f, 2.0f * PI_F);
				spot.tilt_x = range(h >> 12, -0.10f, 0.10f);
				spot.tilt_z = range(h >> 20, -0.10f, 0.10f);
				spot.poi_index = poi_idx;
				chest_spots.push_back(spot);
				placed_buried++;
				break;
			}
		}
	}
}

std::vector<Vec3> CityTerrain::spawn_points(const std::string &kind) const {
	std::vector<Vec3> out;
	if (kind == "starter_relic") return {starter_relic_point};
	if (kind == "core") return {Vec3(0, 3, 0)};
	if (kind == "player") return {Vec3(4, 3, 0), Vec3(-4, 3, 0), Vec3(0, 3, 4), Vec3(0, 3, -4)};

	auto place_on_poi = [&](const CityPOI &poi, int want, float min_y, float max_y, uint32_t salt,
								std::vector<Vec3> &dst, int kind_slot = 0, bool center_first = false,
								float center_clear = 0.0f) {
		const float lo[2] = {poi.bmin.x - 1.0f, poi.bmin.z - 1.0f};
		const float hi[2] = {poi.bmax.x + 1.0f, poi.bmax.z + 1.0f};
		std::vector<const CityPOI *> near;
		std::vector<CityPOI> sky_buf;
		near_pois_ptrs(lo, hi, near, sky_buf);
		// One column is searched at a time, against only the props that reach into it.
		std::vector<ActivePOI> active;
		size_t n_active = 0;
		auto is_sol = [&](const Vec3 &p) {
			Nearest nr;
			add_ground(nr, p, seed, starter_pier_yaw);
			for (size_t k = 0; k < n_active; k++) add_poi_active(nr, active[k], p);
			return sdf_to_density(std::clamp(nr.sd / 0.5f, -2.0f, 2.0f)) >= 128;
		};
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
		for (int t = 0; t < (int)(112 * WORLD_SCALE) && placed < want; t++) {
			const uint32_t h = hash3(t, (int)salt, (int)poi.id, seed + 601u);
			float px = (center_first && t == 0) ? poi.center.x : range(h, x0, x1);
			float pz = (center_first && t == 0) ? poi.center.z : range(h >> 16, z0, z1);
			if (!center_first) {
				px = std::floor(px / 1.5f) * 1.5f + ox;
				pz = std::floor(pz / 1.5f) * 1.5f + oz;
			}
			if (center_clear > 0.0f) {
				const float dx = px - poi.center.x, dz = pz - poi.center.z;
				if (dx * dx + dz * dz < center_clear * center_clear) continue;
			}
			n_active = gather_active(near, px - 0.5f, y_lo - 2.0f, pz - 0.5f, px + 0.5f, y_hi + 2.0f, pz + 0.5f, active);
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
	// Distance-scaled rewards: POIs farther from spawn grant richer high-tier loot.
	auto dist_of = [](const CityPOI &p) { return std::sqrt(p.center.x * p.center.x + p.center.z * p.center.z); };
	auto emit_chest_tier = [&](uint8_t want_tier, std::vector<Vec3> &dst) {
		for (const CityChestSpot &s : chest_spots) {
			if (s.tier == 0 || s.buried) continue;
			if (want_tier == 0 || s.tier == want_tier) {
				dst.push_back(s.pos + Vec3(0.0f, 1.0f, 0.0f));
			}
		}
	};

	if (kind == "crate_low") {
		emit_chest_tier(1, out);
	} else if (kind == "crate_mid") {
		emit_chest_tier(2, out);
	} else if (kind == "crate_high") {
		emit_chest_tier(3, out);
	} else if (kind == "crate") {
		emit_chest_tier(1, out);
		emit_chest_tier(2, out);
		emit_chest_tier(3, out);
	} else if (kind == "drum") {
		for (const CityPOI &p : pois) {
			if (p.kind == CityPOI::SHIP) place_on_poi(p, 2, 4.0f * S, p.bmax.y + 1.5f, 51u, out, 1);
			else if (p.kind == CityPOI::ISLAND || p.kind == CityPOI::WALL) place_on_poi(p, 1, 2.0f, p.bmax.y + 1.5f, 53u, out, 1);
		}
	} else if (kind == "tank") {
		for (const CityPOI &p : pois) {
			const float d = dist_of(p);
			if (p.kind == CityPOI::WALL || p.kind == CityPOI::SPIRE)
				place_on_poi(p, d > 320.0f * S ? 3 : 2, 12.0f * S, p.bmax.y + 1.5f, 67u, out, 2);
			else if (p.kind == CityPOI::FLOATING_ISLAND)
				place_on_poi(p, d > 280.0f * S ? 2 : 1, 40.0f * S, p.bmax.y + 1.5f, 71u, out, 2);
		}
	} else if (kind == "slab") {
		for (const CityPOI &p : pois) {
			if (p.kind == CityPOI::ISLAND) place_on_poi(p, 2, 2.0f, p.bmax.y + 1.5f, 83u, out, 3);
			else if (p.kind == CityPOI::RUIN_CLUSTER || p.kind == CityPOI::FLOATING_ISLAND) place_on_poi(p, 1, 4.0f * S, p.bmax.y + 1.5f, 89u, out, 3);
		}
	} else if (kind == "backpack") {
		// Place the backpack on the primary (nearest) Beacon Spire's crown.
		const CityPOI *best_spire = nullptr;
		for (const CityPOI &p : pois) {
			if (p.kind != CityPOI::SPIRE) continue;
			if (!best_spire || dist_of(p) < dist_of(*best_spire)) best_spire = &p;
		}
		if (best_spire) {
			const float crown_y = best_spire->roof_y - 18.0f * S;
			place_on_poi(*best_spire, 1, crown_y - 6.0f * S, crown_y + 4.0f * S, 97u, out, 0, true);
			if (out.empty()) place_on_poi(*best_spire, 1, 20.0f * S, best_spire->bmax.y + 1.5f, 99u, out, 0, true);
		}
	}
	return out;
}

std::vector<Vec3> CityTerrain::feature_points(const std::string &kind) const {
	std::vector<Vec3> out;
	if (kind != "rubber_pocket" && kind != "rubber_high") return out;
	auto to_world = [](const CityPOI &p, float lx, float ly, float lz) {
		const float cy = std::cos(p.yaw), sy = std::sin(p.yaw);
		return Vec3(p.center.x + cy * lx - sy * lz, ly, p.center.z + sy * lx + cy * lz);
	};
	auto push_rubber = [&](const std::vector<Vec3> &cands) {
		for (const Vec3 &c : cands)
			if (material(c, 0.5f) == CITY_RUBBER) {
				out.push_back(c);
				return;
			}
	};
	for (const CityPOI &p : pois) {
		if (kind == "rubber_pocket") {
			if (p.kind == CityPOI::ISLAND) {
				const float rx = p.size.x * 0.5f;
				std::vector<Vec3> cands;
				for (float dx : {rx + 1.3f, rx + 1.8f, rx + 2.3f})
					for (float side : {1.0f, -1.0f})
						for (float ly : {1.4f, 0.8f, 2.0f})
							cands.push_back(to_world(p, dx, ly, side * 2.55f));
				push_rubber(cands);
			} else if (p.kind == CityPOI::SHIP) {
				const float hb = p.size.z * 0.5f, hl = p.size.x * 0.5f;
				const float roll = (((p.id & 1u) ? 1.0f : -1.0f) * (0.09f + 0.08f * unit(p.id >> 8)));
				const float pitch = (((p.id & 2u) ? 1.0f : -1.0f) * (0.04f + 0.05f * unit(p.id >> 16)));
				const float cr = std::cos(roll), sr = std::sin(roll);
				const float cp = std::cos(pitch), sp = std::sin(pitch);
				const float pivot = 6.0f * S;
				std::vector<Vec3> cands;
				for (float spx : {-hl * 0.12f, 0.0f, hl * 0.12f})
					for (float side : {1.0f, -1.0f})
						for (float spy : {1.5f, 1.0f, 2.0f}) {
							const float spz = side * (hb + 0.9f);
							const float ry1 = cr * (spy - pivot) + sr * spz;
							const float lz = -sr * (spy - pivot) + cr * spz;
							const float lx = cp * spx + sp * ry1;
							const float ly = -sp * spx + cp * ry1 + pivot;
							cands.push_back(to_world(p, lx, ly, lz));
						}
				push_rubber(cands);
			}
		} else if (p.kind == CityPOI::SPIRE) {
			const float crown_y = p.roof_y - 18.0f * S;
			out.push_back(to_world(p, 0.0f, crown_y + 0.95f * S, 4.0f * S));
		} else if (p.kind == CityPOI::FLOATING_ISLAND && (p.id & 1u) == 0u) {
			const float rx = p.size.x * 0.5f;
			const float top_y = p.base_y + p.size.y * 0.68f;
			out.push_back(to_world(p, rx * 0.58f, top_y + 0.8f, 0.0f));
		}
	}
	return out;
}

} // namespace dkv
