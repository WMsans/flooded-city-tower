// Adaptive octree Dual Contouring directly from an analytic SDF. Godot-free (see selftest.cpp).
//
// Summary:
//  * Roots are max_cell cells tiling the chunk (derived from the AABB, 16 roots/axis for far chunks).
//  * A cell is pruned uniform when all 8 corner signs agree and min corner bound > cell diagonal; mixed
//    cells refine while their Hermite QEF residual exceeds `error` (m^2), opposing face normals (sheets)
//    appear, or an interior probe of the fitted surface plane deviates from the corner interpolant.
//  * Each mixed leaf gets one DC vertex (QEF solve, materials, AO, sharp-normal splitting at emit).
//  * Same-level chunk seams: every global chunk-boundary plane carries a deterministic 2D quadtree whose
//    square refines iff either adjacent cube (both sides of the plane) wants to subdivide. Chunk cells and
//    a one-root-cell ghost shell on the negative faces obey the same rule, so adjacent chunks agree on
//    border cells and vertices without communicating. Quads are emitted on minimal sign-changing leaf
//    edges whose base corner lies in this chunk's half-open AABB ([lo,hi)); edges on +faces belong to the
//    next chunk, which uses this chunk's ghost-layer cells across its -face.
#include "adaptive_mesher.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <memory>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace dkv {

namespace {

// --- QEF and material accumulation, matching voxel_mesher.cpp -------------------------------------------

struct Qef {
	float a[6] = {}, b[3] = {}, c = 0, m[3] = {};
	int n = 0;
	void add(Vec3 p, Vec3 nr) {
		a[0] += nr.x * nr.x; a[1] += nr.x * nr.y; a[2] += nr.x * nr.z; a[3] += nr.y * nr.y; a[4] += nr.y * nr.z; a[5] += nr.z * nr.z;
		float d = nr.dot(p);
		b[0] += nr.x * d; b[1] += nr.y * d; b[2] += nr.z * d;
		c += d * d;
		m[0] += p.x; m[1] += p.y; m[2] += p.z;
		n++;
	}
	float error(Vec3 x) const {
		Vec3 ax(a[0] * x.x + a[1] * x.y + a[2] * x.z, a[1] * x.x + a[3] * x.y + a[4] * x.z, a[2] * x.x + a[4] * x.y + a[5] * x.z);
		return x.dot(ax) - 2 * (x.x * b[0] + x.y * b[1] + x.z * b[2]) + c;
	}
	float solve(Vec3 lo, Vec3 hi, Vec3 &x, uint8_t &rank, float bias = 0.0f) const {
		float A[3][3] = {{a[0], a[1], a[2]}, {a[1], a[3], a[4]}, {a[2], a[4], a[5]}};
		float V[3][3] = {{1, 0, 0}, {0, 1, 0}, {0, 0, 1}};
		static const int P[3] = {0, 0, 1}, Q[3] = {1, 2, 2};
		for (int sweep = 0; sweep < 5; sweep++) {
			for (int r = 0; r < 3; r++) {
				int p = P[r], q = Q[r];
				if (std::fabs(A[p][q]) < 1e-3f) continue;
				float th = (A[q][q] - A[p][p]) / (2 * A[p][q]);
				float t = (th >= 0 ? 1.0f : -1.0f) / (std::fabs(th) + std::sqrt(th * th + 1));
				float cs = 1 / std::sqrt(t * t + 1), sn = t * cs;
				for (int k = 0; k < 3; k++) {
					float kp = A[k][p], kq = A[k][q];
					A[k][p] = cs * kp - sn * kq; A[k][q] = sn * kp + cs * kq;
				}
				for (int k = 0; k < 3; k++) {
					float pk = A[p][k], qk = A[q][k];
					A[p][k] = cs * pk - sn * qk; A[q][k] = sn * pk + cs * qk;
				}
				for (int k = 0; k < 3; k++) {
					float kp = V[k][p], kq = V[k][q];
					V[k][p] = cs * kp - sn * kq; V[k][q] = sn * kp + cs * kq;
				}
			}
		}
		Vec3 mp(m[0] / n, m[1] / n, m[2] / n);
		float r[3] = {b[0] - (a[0] * mp.x + a[1] * mp.y + a[2] * mp.z), b[1] - (a[1] * mp.x + a[3] * mp.y + a[4] * mp.z), b[2] - (a[2] * mp.x + a[4] * mp.y + a[5] * mp.z)};
		x = mp;
		rank = 0;
		for (int i = 0; i < 3; i++) {
			if (std::fabs(A[i][i]) < 0.1f) continue;
			rank++;
			float d = (V[0][i] * r[0] + V[1][i] * r[1] + V[2][i] * r[2]) / (std::max(0.0f, A[i][i]) + bias);
			x.x += V[0][i] * d; x.y += V[1][i] * d; x.z += V[2][i] * d;
		}
		for (int i = 0; i < 3; i++) x[i] = std::clamp(x[i], lo[i], hi[i]);
		return error(x);
	}
};

struct MatAcc {
	uint8_t m[8];
	float w[8];
	int n = 0;
	void add(uint8_t mat, float wt) {
		if (wt <= 0) return;
		for (int i = 0; i < n; i++)
			if (m[i] == mat) { w[i] += wt; return; }
		if (n < 8) { m[n] = mat; w[n++] = wt; }
	}
	void top2(uint8_t om[2], float ow[2]) const {
		int a = -1, b = -1;
		for (int i = 0; i < n; i++) {
			if (a < 0 || w[i] > w[a]) { b = a; a = i; }
			else if (b < 0 || w[i] > w[b]) b = i;
		}
		om[0] = a < 0 ? 0 : m[a]; ow[0] = a < 0 ? 0 : w[a];
		om[1] = b < 0 ? om[0] : m[b]; ow[1] = b < 0 ? 0 : w[b];
	}
};

inline bool is_solid(float d) { return d <= 0.0f; }
inline int cidx(int x, int y, int z) { return x | (y << 1) | (z << 2); }
inline int fdiv(int a, int b) {
	int q = a / b, r = a % b;
	if (r < 0) q--;
	return q;
}

float trilinear(const float d[8], const Vec3 &q) {
	float x0 = 1 - q.x, x1 = q.x, y0 = 1 - q.y, y1 = q.y, z0 = 1 - q.z, z1 = q.z;
	return d[cidx(0, 0, 0)] * x0 * y0 * z0 + d[cidx(1, 0, 0)] * x1 * y0 * z0 +
		d[cidx(0, 1, 0)] * x0 * y1 * z0 + d[cidx(1, 1, 0)] * x1 * y1 * z0 +
		d[cidx(0, 0, 1)] * x0 * y0 * z1 + d[cidx(1, 0, 1)] * x1 * y0 * z1 +
		d[cidx(0, 1, 1)] * x0 * y1 * z1 + d[cidx(1, 1, 1)] * x1 * y1 * z1;
}

Vec3 grad_phys(const float d[8], const Vec3 &s, const Vec3 &q) {
	float x0 = 1 - q.x, x1 = q.x, y0 = 1 - q.y, y1 = q.y, z0 = 1 - q.z, z1 = q.z;
	float gx = 0, gy = 0, gz = 0;
	for (int z = 0; z < 2; z++)
		for (int y = 0; y < 2; y++) {
			float wy = y ? y1 : y0, wz = z ? z1 : z0;
			gx += wy * wz * (d[cidx(1, y, z)] - d[cidx(0, y, z)]);
		}
	for (int z = 0; z < 2; z++)
		for (int x = 0; x < 2; x++) {
			float wx = x ? x1 : x0, wz = z ? z1 : z0;
			gy += wx * wz * (d[cidx(x, 1, z)] - d[cidx(x, 0, z)]);
		}
	for (int y = 0; y < 2; y++)
		for (int x = 0; x < 2; x++) {
			float wx = x ? x1 : x0, wy = y ? y1 : y0;
			gz += wx * wy * (d[cidx(x, y, 1)] - d[cidx(x, y, 0)]);
		}
	return Vec3(gx / std::max(s.x, 1e-9f), gy / std::max(s.y, 1e-9f), gz / std::max(s.z, 1e-9f));
}

// --- keys ---------------------------------------------------------------------------------------------

struct SampleKey {
	int32_t x, y, z;
	bool operator==(const SampleKey &o) const { return x == o.x && y == o.y && z == o.z; }
};
struct SampleKeyHash {
	size_t operator()(const SampleKey &k) const {
		uint64_t h = (uint32_t)k.x * 0x9e3779b97f4a7c15ull ^ (uint32_t)k.y * 0xc2b2ae3d27d4eb4full ^ (uint32_t)k.z * 0x165667b19e3779f9ull;
		h ^= h >> 29; h *= 0xbf58476d1ce4e5b9ull; h ^= h >> 32;
		return (size_t)h;
	}
};

struct CellKey {
	int32_t x, y, z;
	uint8_t l;
	bool operator==(const CellKey &o) const { return x == o.x && y == o.y && z == o.z && l == o.l; }
};
struct CellKeyHash {
	size_t operator()(const CellKey &k) const {
		uint64_t h = ((uint64_t)(uint32_t)k.x * 0x9e3779b97f4a7c15ull) ^ ((uint64_t)(uint32_t)k.y * 0xc2b2ae3d27d4eb4full) ^
			((uint64_t)(uint32_t)k.z * 0x165667b19e3779f9ull) ^ ((uint64_t)k.l * 0x27d4eb2f165667c5ull);
		h ^= h >> 29; h *= 0xbf58476d1ce4e5b9ull; h ^= h >> 32;
		return (size_t)h;
	}
};

struct EdgeKey {
	int32_t x, y, z;
	uint8_t a, l;
	bool operator==(const EdgeKey &o) const { return x == o.x && y == o.y && z == o.z && a == o.a && l == o.l; }
};
struct EdgeKeyHash {
	size_t operator()(const EdgeKey &k) const {
		uint64_t h = ((uint64_t)(uint32_t)k.x * 0x9e3779b97f4a7c15ull) ^ ((uint64_t)(uint32_t)k.y * 0xc2b2ae3d27d4eb4full) ^
			((uint64_t)(uint32_t)k.z * 0x165667b19e3779f9ull) ^ ((uint64_t)k.a * 0x27d4eb2f165667c5ull) ^ ((uint64_t)k.l << 59);
		h ^= h >> 29; h *= 0xbf58476d1ce4e5b9ull; h ^= h >> 32;
		return (size_t)h;
	}
};

struct Leaf {
	int32_t rx, ry, rz;
	uint8_t l;
	int32_t vid; // -1 = no surface vertex
	bool in_chunk;
};

struct Vert {
	Vec3 pos; // chunk-relative metres, snapped to 1/4096 leaf cell
	Vec3 nrm; // normalized summed Hermite normal
	uint8_t rank;
	uint8_t m[2];
	float w[2];
	float ao;
};

struct Hermite {
	float d[8] = {};
	int b[3] = {}; // local fine origin of cell
	Vec3 size;
	Qef q;
	Vec3 nsum;
	Vec3 x; // solved offset in physical local coords
	Vec3 f; // solved fraction of cell
	uint8_t rank = 0;
	float err = 0;
	bool sheets = false;
	int nn = 0;
	Vec3 nrm[12];
};

struct Scratch {
	std::unordered_map<SampleKey, SdfSample, SampleKeyHash> samples;
	std::unordered_map<CellKey, uint8_t, CellKeyHash> actions;
	std::unordered_map<CellKey, Hermite, CellKeyHash> hermites;
	std::unordered_map<CellKey, int32_t, CellKeyHash> leaf_map;
	std::unordered_set<EdgeKey, EdgeKeyHash> edges;
	std::unordered_map<uint64_t, int32_t> vmap;
	std::vector<Leaf> leaves;
	std::vector<Vert> verts;
	std::vector<int32_t> surface_leaves;
};

enum Action : uint8_t { ACT_PRUNE = 0, ACT_LEAF = 1, ACT_SUBDIVIDE = 2 };

struct Grid {
	Vec3 lo, hi;
	int n[3] = {1, 1, 1};
	int D = 0;
	double root_size[3] = {1, 1, 1};
	double fine_size[3] = {1, 1, 1};
	long long origin_fine[3] = {0, 0, 0}; // global fine coordinate of chunk local 0
	long long chunk_fine[3] = {1, 1, 1}; // n[a] << D
};

struct Builder {
	const SdfSampler &sdf;
	AdaptiveMeshOptions opt;
	MeshData &out;
	Grid g;
	Scratch &S;
	float min_c;

	Builder(const SdfSampler &sdf, const AdaptiveMeshOptions &opt, MeshData &out, const Grid &g, Scratch &S)
		: sdf(sdf), opt(opt), out(out), g(g), S(S) {
		min_c = opt.min_cell > 1e-4f ? opt.min_cell : 0.5f;
	}

	SdfSample sample_fine(int lx, int ly, int lz) {
		SampleKey k{lx, ly, lz};
		auto it = S.samples.find(k);
		if (it != S.samples.end()) return it->second;
		Vec3 p((float)((double)(g.origin_fine[0] + lx) * g.fine_size[0]),
			(float)((double)(g.origin_fine[1] + ly) * g.fine_size[1]),
			(float)((double)(g.origin_fine[2] + lz) * g.fine_size[2]));
		SdfSample sm = sdf.sample(p);
		S.samples.emplace(k, sm);
		return sm;
	}

	Vec3 cell_size(int l) const {
		int M = 1 << (g.D - l);
		return Vec3((float)(g.fine_size[0] * M), (float)(g.fine_size[1] * M), (float)(g.fine_size[2] * M));
	}

	void sample_corners(int l, int rx, int ry, int rz, int b[3], float d[8], float &bound_min, int &mask) {
		int M = 1 << (g.D - l);
		b[0] = rx * M; b[1] = ry * M; b[2] = rz * M;
		bound_min = 1e30f;
		mask = 0;
		for (int c = 0; c < 8; c++) {
			SdfSample sm = sample_fine(b[0] + (c & 1) * M, b[1] + ((c >> 1) & 1) * M, b[2] + ((c >> 2) & 1) * M);
			d[c] = sm.d;
			bound_min = std::min(bound_min, sm.bound >= 0 ? sm.bound : 0.0f);
			if (is_solid(sm.d)) mask |= 1 << c;
		}
	}

	Hermite build_hermite(int l, int rx, int ry, int rz) {
		Hermite h;
		float dummy_bound;
		int mask;
		sample_corners(l, rx, ry, rz, h.b, h.d, dummy_bound, mask);
		h.size = cell_size(l);
		const Vec3 &s = h.size;
		for (int a = 0; a < 3; a++) {
			int u = (a + 1) % 3, v = (a + 2) % 3;
			for (int e = 0; e < 4; e++) {
				int c0[3] = {0, 0, 0};
				c0[u] = e & 1; c0[v] = e >> 1;
				int c1[3] = {c0[0], c0[1], c0[2]};
				c1[a] = 1;
				float da = h.d[cidx(c0[0], c0[1], c0[2])];
				float db = h.d[cidx(c1[0], c1[1], c1[2])];
				if (is_solid(da) == is_solid(db)) continue;
				float denom = da - db;
				float t = std::fabs(denom) > 1e-12f ? da / denom : 0.5f;
				t = std::clamp(t, 0.0f, 1.0f);
				Vec3 q((float)c0[0], (float)c0[1], (float)c0[2]);
				q[a] = t;
				Vec3 p(q.x * s.x, q.y * s.y, q.z * s.z);
				Vec3 gr = grad_phys(h.d, s, q);
				if (gr.dot(gr) < 1e-12f) {
					gr = Vec3(0, 0, 0);
					gr[a] = db - da;
				}
				Vec3 nr = gr.norm();
				h.q.add(p, nr);
				h.nsum = h.nsum + nr;
				if (h.nn < 12) h.nrm[h.nn++] = nr;
			}
		}
		h.err = h.q.solve(Vec3(0.05f * s.x, 0.05f * s.y, 0.05f * s.z),
			Vec3(0.95f * s.x, 0.95f * s.y, 0.95f * s.z), h.x, h.rank, 0.0f);
		h.f = Vec3(h.x.x / std::max(s.x, 1e-9f), h.x.y / std::max(s.y, 1e-9f), h.x.z / std::max(s.z, 1e-9f));
		if (h.q.n > 0) {
			Vec3 navg = h.nsum.norm();
			for (int i = 0; i < h.nn; i++)
				if (h.nrm[i].dot(navg) < 0.35f) h.sheets = true;
		}
		return h;
	}

	// Deviation of the SDF from the cell's trilinear model over a 2D tangent-plane probe grid. Catches
	// sub-cell detail (window pockets/mullions) that does not change the cell's coarse edge crossings.
	float probe_deviation(const Hermite &h, float tol) {
		const Vec3 &s = h.size;
		Vec3 qc(0.5f, 0.5f, 0.5f);
		Vec3 gr = grad_phys(h.d, s, qc);
		float g2 = gr.dot(gr);
		if (g2 < 1e-8f) return 1e9f;
		float dmid = trilinear(h.d, qc);
		Vec3 pp(0.5f * s.x, 0.5f * s.y, 0.5f * s.z);
		pp = pp - gr * (dmid / g2);
		Vec3 gn = gr.norm();
		Vec3 axis = std::fabs(gn.x) <= std::fabs(gn.y) && std::fabs(gn.x) <= std::fabs(gn.z) ? Vec3(1, 0, 0)
			: (std::fabs(gn.y) <= std::fabs(gn.z) ? Vec3(0, 1, 0) : Vec3(0, 0, 1));
		Vec3 t1 = gn.cross(axis).norm();
		Vec3 t2 = gn.cross(t1).norm();
		float smax = std::max(s.x, std::max(s.y, s.z));
		float rad = 0.5f * smax * 1.05f;
		int N = std::clamp(2 * (int)std::ceil(rad / 1.5f) + 1, 3, 13);
		Vec3 world_origin((float)((double)(g.origin_fine[0] + h.b[0]) * g.fine_size[0]),
			(float)((double)(g.origin_fine[1] + h.b[1]) * g.fine_size[1]),
			(float)((double)(g.origin_fine[2] + h.b[2]) * g.fine_size[2]));
		float worst = 0;
		for (int j = 0; j < N; j++) {
			float v = -rad + 2 * rad * j / (N - 1);
			for (int i = 0; i < N; i++) {
				float u = -rad + 2 * rad * i / (N - 1);
				Vec3 p = pp + t1 * u + t2 * v;
				p.x = std::clamp(p.x, 0.0f, s.x);
				p.y = std::clamp(p.y, 0.0f, s.y);
				p.z = std::clamp(p.z, 0.0f, s.z);
				Vec3 q(p.x / s.x, p.y / s.y, p.z / s.z);
				float pred = trilinear(h.d, q);
				SdfSample sm = sdf.sample(Vec3(world_origin.x + p.x, world_origin.y + p.y, world_origin.z + p.z));
				worst = std::max(worst, std::fabs(sm.d - pred));
				if (worst > tol) return worst;
			}
		}
		return worst;
	}

	uint8_t decide_cell(int l, int rx, int ry, int rz) {
		CellKey key{rx, ry, rz, (uint8_t)l};
		auto it = S.actions.find(key);
		if (it != S.actions.end()) return it->second;
		int b[3];
		float d[8], bound_min;
		int mask;
		sample_corners(l, rx, ry, rz, b, d, bound_min, mask);
		uint8_t act;
		Vec3 s = cell_size(l);
		if (mask == 0 || mask == 255) {
			if (l >= g.D) {
				act = ACT_PRUNE;
			} else {
				float diag = std::sqrt(s.x * s.x + s.y * s.y + s.z * s.z);
				act = bound_min > diag ? ACT_PRUNE : ACT_SUBDIVIDE;
			}
		} else if (l >= g.D) {
			act = ACT_LEAF;
		} else {
			Hermite h = build_hermite(l, rx, ry, rz);
			float budget = opt.error > 0 ? opt.error : 0.0f;
			bool bad = h.sheets || h.q.n == 0 || !(h.err <= budget * h.q.n);
			if (!bad) {
				// At <= 1 m (or 2 * min_cell) the corners already sample the lattice fine enough to
				// resolve openings/pockets/mullions; a probe only costs samples.
				float smax = std::max(s.x, std::max(s.y, s.z));
				if (smax > std::max(1.0f, 2.0f * min_c)) {
					float tol = std::max(1e-3f, std::sqrt(std::max(0.0f, budget)));
					if (probe_deviation(h, tol) > tol) bad = true;
				}
			}
			act = bad ? ACT_SUBDIVIDE : ACT_LEAF;
			if (act == ACT_LEAF) S.hermites.emplace(key, h);
		}
		S.actions.emplace(key, act);
		return act;
	}

	int32_t build_vertex(int l, int rx, int ry, int rz) {
		CellKey key{rx, ry, rz, (uint8_t)l};
		auto hit = S.hermites.find(key);
		Hermite tmp;
		const Hermite &h = hit != S.hermites.end() ? hit->second : (tmp = build_hermite(l, rx, ry, rz));
		Vec3 f = h.f;
		// Materials: trilinear corner weights x solid depth, top two.
		MatAcc acc;
		int M = 1 << (g.D - l);
		float smax = std::max(h.size.x, std::max(h.size.y, h.size.z));
		uint8_t nmat[8] = {};
		for (int c = 0; c < 8; c++) {
			SdfSample sm = sample_fine(h.b[0] + (c & 1) * M, h.b[1] + ((c >> 1) & 1) * M, h.b[2] + ((c >> 2) & 1) * M);
			nmat[c] = sm.m & 0x7F;
			float w = (c & 1 ? f.x : 1 - f.x) * (c & 2 ? f.y : 1 - f.y) * (c & 4 ? f.z : 1 - f.z);
			float dens = std::clamp(0.5f - 0.5f * (sm.d / std::max(smax, 1e-4f)), 0.0f, 1.0f);
			acc.add(nmat[c], w * dens);
		}
		if (acc.n == 0) {
			for (int c = 0; c < 8; c++) {
				if (is_solid(h.d[c])) {
					float w = (c & 1 ? f.x : 1 - f.x) * (c & 2 ? f.y : 1 - f.y) * (c & 4 ? f.z : 1 - f.z);
					acc.add(nmat[c], w);
				}
			}
		}
		Vert v;
		acc.top2(v.m, v.w);
		// AO from a 4^3 occupancy grid around the leaf (same span as voxel_mesher's 4^3 samples).
		float occ_sum = 0;
		for (int kz = 0; kz < 4; kz++)
			for (int ky = 0; ky < 4; ky++)
				for (int kx = 0; kx < 4; kx++) {
					SdfSample sm = sample_fine(h.b[0] + (kx - 1) * M, h.b[1] + (ky - 1) * M, h.b[2] + (kz - 1) * M);
					occ_sum += std::clamp(0.5f - 0.5f * (sm.d / std::max(smax, 1e-4f)), 0.0f, 1.0f);
				}
		v.ao = std::clamp(1.1f - (occ_sum / 64.0f - 0.5f) * 1.8f, 0.35f, 1.0f);
		v.rank = h.rank;
		v.nrm = h.nsum.norm();
		// Position: snap fraction to 1/4096 of the leaf cell, chunk-relative, bit-exact across chunks.
		float pos[3];
		for (int a = 0; a < 3; a++) {
			double snap = std::round((double)f[a] * 4096.0) / 4096.0;
			double local_fine_pos = (double)h.b[a] + snap * (double)M;
			double world = ((double)g.origin_fine[a] + local_fine_pos) * g.fine_size[a];
			pos[a] = (float)(world - (double)g.lo[a]);
		}
		v.pos = Vec3(pos[0], pos[1], pos[2]);
		int32_t vid = (int32_t)S.verts.size();
		S.verts.push_back(v);
		return vid;
	}

	void create_leaf(int l, int rx, int ry, int rz, uint8_t act, bool in_chunk) {
		Leaf lf{rx, ry, rz, (uint8_t)l, -1, in_chunk};
		int32_t idx = (int32_t)S.leaves.size();
		if (act == ACT_LEAF) {
			lf.vid = build_vertex(l, rx, ry, rz);
			if (in_chunk) S.surface_leaves.push_back(idx);
		}
		S.leaves.push_back(lf);
		S.leaf_map.emplace(CellKey{rx, ry, rz, (uint8_t)l}, idx);
	}

	void build_cell(int l, int rx, int ry, int rz, bool in_chunk) {
		uint8_t act = decide_cell(l, rx, ry, rz);
		if (l < g.D) {
			bool sub = act == ACT_SUBDIVIDE;
			if (!sub) {
				int M = 1 << (g.D - l);
				int o[3] = {rx * M, ry * M, rz * M};
				for (int a = 0; a < 3 && !sub; a++) {
					for (int side = 0; side < 2 && !sub; side++) {
						long long face_global = g.origin_fine[a] + (long long)o[a] + (side ? M : 0);
						if (face_global % g.chunk_fine[a] != 0) continue;
						int nr[3] = {rx, ry, rz};
						nr[a] += side ? 1 : -1;
						if (decide_cell(l, nr[0], nr[1], nr[2]) == ACT_SUBDIVIDE) sub = true;
					}
				}
			}
			if (sub) {
				for (int bz = 0; bz < 2; bz++)
					for (int by = 0; by < 2; by++)
						for (int bx = 0; bx < 2; bx++)
							build_cell(l + 1, rx * 2 + bx, ry * 2 + by, rz * 2 + bz, in_chunk);
				return;
			}
		}
		create_leaf(l, rx, ry, rz, act, in_chunk);
	}

	int lookup_leaf_q(int qx, int qy, int qz) const {
		for (int l = 0; l <= g.D; l++) {
			int M = 1 << (g.D - l);
			int rx = fdiv(qx, 4 * M), ry = fdiv(qy, 4 * M), rz = fdiv(qz, 4 * M);
			auto it = S.leaf_map.find(CellKey{rx, ry, rz, (uint8_t)l});
			if (it != S.leaf_map.end()) return it->second;
		}
		return -1;
	}

	int32_t emit_vertex(int32_t vid, uint8_t ma, uint8_t mb, Vec3 face_n) {
		const Vert &v = S.verts[vid];
		Vec3 n = v.nrm;
		uint64_t key = (uint64_t)(uint32_t)vid | ((uint64_t)(ma & 0x7F) << 24) | ((uint64_t)(mb & 0x7F) << 31);
		if (v.rank >= 2 && n.dot(face_n) < 0.92f) {
			n = face_n;
			uint64_t code = 1 + ((uint64_t)((int)((n.x + 1) * 31.5f) & 63) |
				((uint64_t)((int)((n.y + 1) * 31.5f) & 63) << 6) |
				((uint64_t)((int)((n.z + 1) * 31.5f) & 63) << 12));
			key |= code << 38;
		}
		auto it = S.vmap.find(key);
		if (it != S.vmap.end()) return it->second;
		int32_t id = (int32_t)(out.pos.size() / 3);
		S.vmap.emplace(key, id);
		out.pos.insert(out.pos.end(), {v.pos.x, v.pos.y, v.pos.z});
		out.nrm.insert(out.nrm.end(), {n.x, n.y, n.z});
		float wa = v.m[0] == ma ? v.w[0] : v.m[1] == ma ? v.w[1] : 0;
		float wb = v.m[0] == mb ? v.w[0] : v.m[1] == mb ? v.w[1] : 0;
		out.col.insert(out.col.end(), {ma, mb, ma == mb ? (uint8_t)0 : to_u8(wa + wb > 0 ? wb / (wa + wb) * 255 : 127.5f), to_u8(v.ao * 255)});
		return id;
	}

	void emit_edges() {
		static const int DU[4] = {-1, 0, 0, -1}, DV[4] = {-1, -1, 0, 0};
		for (int32_t li : S.surface_leaves) {
			const Leaf &lf = S.leaves[li];
			int l = lf.l;
			int M = 1 << (g.D - l);
			int o[3] = {lf.rx * M, lf.ry * M, lf.rz * M};
			for (int a = 0; a < 3; a++) {
				int u = (a + 1) % 3, v = (a + 2) % 3;
				for (int e = 0; e < 4; e++) {
					int p[3] = {o[0], o[1], o[2]};
					p[u] += (e & 1) ? M : 0;
					p[v] += (e >> 1) ? M : 0;
					// Own only edges whose base corner is in this chunk's half-open AABB.
					bool owned = true;
					for (int ax = 0; ax < 3; ax++)
						if (p[ax] < 0 || (long long)p[ax] >= g.chunk_fine[ax]) owned = false;
					if (!owned) continue;
					int p1[3] = {p[0], p[1], p[2]};
					p1[a] += M;
					SdfSample sa = sample_fine(p[0], p[1], p[2]);
					SdfSample sb = sample_fine(p1[0], p1[1], p1[2]);
					bool s0 = is_solid(sa.d), s1 = is_solid(sb.d);
					if (s0 == s1) continue;
					EdgeKey ek{p[0], p[1], p[2], (uint8_t)a, (uint8_t)l};
					if (!S.edges.insert(ek).second) continue;
					// Minimality: no finer leaf touching this edge subdivides it.
					bool subdivided = false;
					if (M > 1) {
						for (int t = p[a]; t < p[a] + M && !subdivided; t++) {
							int along_q = 4 * t + 2;
							for (int q = 0; q < 4 && !subdivided; q++) {
								int qq[3];
								qq[a] = along_q;
								qq[u] = 4 * p[u] + (DU[q] == 0 ? 1 : -1);
								qq[v] = 4 * p[v] + (DV[q] == 0 ? 1 : -1);
								int lid = lookup_leaf_q(qq[0], qq[1], qq[2]);
								if (lid < 0) continue;
								int ML = 1 << (g.D - S.leaves[lid].l);
								if (ML < M) subdivided = true;
							}
						}
					}
					if (subdivided) continue;
					// Gather the four surrounding leaf cells in CCW order seen from +axis.
					int32_t r[4];
					int nr = 0;
					bool missing = false;
					for (int q = 0; q < 4; q++) {
						int qq[3];
						qq[a] = 4 * p[a] + 2 * M;
						qq[u] = 4 * p[u] + (DU[q] == 0 ? 1 : -1);
						qq[v] = 4 * p[v] + (DV[q] == 0 ? 1 : -1);
						int lid = lookup_leaf_q(qq[0], qq[1], qq[2]);
						if (lid < 0 || S.leaves[lid].vid < 0) { missing = true; break; }
						int32_t vid = S.leaves[lid].vid;
						bool dup = false;
						for (int k = 0; k < nr; k++) dup |= r[k] == vid;
						if (!dup) r[nr++] = vid;
					}
					if (missing || nr < 3) continue;
					MatAcc acc;
					for (int q = 0; q < nr; q++) {
						acc.add(S.verts[r[q]].m[0], S.verts[r[q]].w[0]);
						acc.add(S.verts[r[q]].m[1], S.verts[r[q]].w[1]);
					}
					uint8_t pm[2];
					float pw[2];
					acc.top2(pm, pw);
					uint8_t ma = std::min(pm[0], pm[1]), mb = std::max(pm[0], pm[1]);
					const Vec3 p0 = S.verts[r[0]].pos, p1v = S.verts[r[1]].pos, p2v = S.verts[r[2]].pos, p3v = S.verts[r[nr - 1]].pos;
					Vec3 fn = nr == 4 ? (p2v - p0).cross(p3v - p1v) : (p1v - p0).cross(p2v - p0);
					fn = fn.norm() * (s0 ? 1.0f : -1.0f);
					int32_t id[4];
					for (int q = 0; q < nr; q++) id[q] = emit_vertex(r[q], ma, mb, fn);
					int tri[6] = {0, 1, 2, 0, 2, 3};
					if (nr == 4 && (p3v - p1v).len() < (p2v - p0).len()) {
						tri[0] = 1; tri[1] = 2; tri[2] = 3; tri[3] = 1; tri[4] = 3; tri[5] = 0;
					}
					for (int t = 0; t < (nr - 2) * 3; t += 3) {
						// Godot front faces are clockwise: flip when the surface faces +axis.
						out.idx.push_back(id[tri[t]]);
						out.idx.push_back(id[tri[t + (s0 ? 2 : 1)]]);
						out.idx.push_back(id[tri[t + (s0 ? 1 : 2)]]);
					}
				}
			}
		}
	}
};

Grid make_grid(const Vec3 &lo, const Vec3 &hi, const AdaptiveMeshOptions &opt) {
	Grid g;
	g.lo = lo;
	g.hi = hi;
	double ext[3] = {(double)hi.x - lo.x, (double)hi.y - lo.y, (double)hi.z - lo.z};
	double max_c = opt.max_cell > 1e-4f ? (double)opt.max_cell : 2.0;
	double min_c = opt.min_cell > 1e-4f ? (double)opt.min_cell : 0.5;
	double max_root = 0;
	for (int a = 0; a < 3; a++) {
		if (ext[a] < 1e-6) ext[a] = 1e-6;
		g.n[a] = std::max(1, (int)std::ceil(ext[a] / max_c - 1e-4));
		g.root_size[a] = ext[a] / g.n[a];
		max_root = std::max(max_root, g.root_size[a]);
	}
	int D = 0;
	while (D < 16 && max_root / (double)(1 << D) > min_c * 1.0001) D++;
	g.D = D;
	for (int a = 0; a < 3; a++) {
		g.fine_size[a] = g.root_size[a] / (double)(1 << D);
		g.chunk_fine[a] = (long long)g.n[a] << D;
		g.origin_fine[a] = (long long)std::llround((double)lo[a] / g.fine_size[a]);
	}
	return g;
}

} // namespace

MeshData adaptive_mesh_chunk(const SdfSampler &sdf, const Vec3 &lo, const Vec3 &hi, const AdaptiveMeshOptions &opt) {
	MeshData out;
	Grid g = make_grid(lo, hi, opt);
	static thread_local std::unique_ptr<Scratch> scratch;
	if (!scratch) scratch = std::make_unique<Scratch>();
	Scratch &S = *scratch;
	S.samples.clear();
	S.actions.clear();
	S.hermites.clear();
	S.leaf_map.clear();
	S.edges.clear();
	S.vmap.clear();
	S.leaves.clear();
	S.verts.clear();
	S.surface_leaves.clear();

	Builder B(sdf, opt, out, g, S);
	// Interior roots.
	for (int rz = 0; rz < g.n[2]; rz++)
		for (int ry = 0; ry < g.n[1]; ry++)
			for (int rx = 0; rx < g.n[0]; rx++) B.build_cell(0, rx, ry, rz, true);
	// Ghost shell on negative faces (one root cell deep, including edge/corner combos).
	for (int rz = -1; rz < g.n[2]; rz++)
		for (int ry = -1; ry < g.n[1]; ry++)
			for (int rx = -1; rx < g.n[0]; rx++) {
				if (rx >= 0 && ry >= 0 && rz >= 0) continue;
				B.build_cell(0, rx, ry, rz, false);
			}
	B.emit_edges();
	return out;
}

} // namespace dkv
