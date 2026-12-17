// A torn voxel fragment: a bounded Volume in its own local frame, plus what the live-fragment sim asks of it
// (dig, split, boxes, contact). Godot-free, like the rest of core/ (see selftest.cpp).
#pragma once
#include "voxel_volume.h"

#include <array>
#include <deque>
#include <memory>
#include <mutex>
#include <shared_mutex>
#include <vector>

namespace dkv {

// A rigid pose: common space = t + basis * local, basis row-major as in Volume::edit.
struct Pose {
	Vec3 t;
	float b[9] = {1, 0, 0, 0, 1, 0, 0, 0, 1};
	Vec3 to(Vec3 local) const { return t + Vec3(local.x * b[0] + local.y * b[1] + local.z * b[2], local.x * b[3] + local.y * b[4] + local.z * b[5], local.x * b[6] + local.y * b[7] + local.z * b[8]); }
	Vec3 from(Vec3 p) const { const Vec3 d = p - t; return Vec3(d.x * b[0] + d.y * b[3] + d.z * b[6], d.x * b[1] + d.y * b[4] + d.z * b[7], d.x * b[2] + d.y * b[5] + d.z * b[8]); }
};

// The solid cells of one material, 6-connected to (x, y, z) and within `radius` cells of it: what shatters as one.
std::vector<std::array<int, 3>> connected_cells(const Volume &v, int x, int y, int z, float radius);
// The solid cell nearest a point of the volume whose material `want` accepts, within 2 cells. False: none.
bool nearest_cell(const Volume &v, Vec3 p, const bool want[256], int out[3]);

struct LocalBox { Vec3 min, max; }; // metres, local frame

constexpr int MAX_FRAGMENT_CELLS = 64 * 64 * 64;

class FragmentCore {
public:
	// The chunk count must cover the samples plus the 1-voxel air border a bounded volume keeps; make() is the
	// way in.
	FragmentCore(int chunks_x, int chunks_y, int chunks_z, float cell);

	Volume vol; // bounded, water_id = -1
	Vec3 origin; // local position of sample (0,0,0); local 0 = the mesh origin, make()'s pivot

	struct Bounds {
		int lo[3], hi[3];
		Vec3 origin;
		int shift[3] = {0, 0, 0};
		// Bumped by every rebuild: SimSet caches the world AABB keyed on it, so a dig invalidates that cache.
		uint64_t version = 0;
	}; // inclusive solid sample bounds; lo > hi when empty
	// Mutex-guarded copy: dig()/split() write it on the main thread, SimSet reads it on its own.
	Bounds bounds() const;

	static std::shared_ptr<FragmentCore> make(const SdfGrid &g, Vec3 pivot, const Volume &rules);
	// A sphere of `material` centred on local 0, made from nothing: no terrain is read or written. Null: refused.
	static std::shared_ptr<FragmentCore> ball(float radius, uint8_t material, const Volume &rules);
	void copy_rules(const Volume &v); // hardness, inner, expose_inner
	Vec3 sample_pos(int x, int y, int z) const;
	EditResult dig(Shape s, Vec3 local_center, Vec3 half, const float basis[9], int power, bool sharp);
	bool grow(const int lo[3], const int hi[3]);
	std::shared_ptr<FragmentCore> grown(const int lo[3], const int hi[3]) const;
	bool sphere_grow(Vec3 local_center, float radius, int lo[3], int hi[3]) const;
	// Edits a sphere within the current volume bounds without growing; pair with sphere_grow()/grown().
	EditResult edit_sphere(Vec3 local_center, float radius, uint8_t material);
	EditResult build_sphere(Vec3 local_center, float radius, uint8_t material);
	EditResult paint_sphere(Vec3 local_center, float radius, uint8_t material, float depth);
	EditResult apply(const std::vector<chem::CellChange> &changes);
	// Reads bounds().version before copying voxels [0, size), so a racing write is copied again next tick.
	uint64_t copy(std::vector<Voxel> &out, int size[3], Bounds *bounds_out = nullptr) const;

	struct Split {
		std::vector<std::shared_ptr<FragmentCore>> pieces;
		std::vector<std::array<int, 3>> offsets; // piece sample (0,0,0) in this fragment's samples
		std::array<float, 256> slivers{}; // m^3 per material: components under 8 cells
		// m^3 per material of the slivers past the 256-component cap: the parent lost them, no sliver entry.
		std::array<float, 256> removed{};
	};
	Split split(); // piece sample + offset = this fragment's sample

	float solid(Vec3 &center, float *per_material) const; // m^3, local centre of mass
	int solid_cells() const; // samples with d >= 128
	SdfGrid grid() const; // local frame, for merge
	// A flat copy of every sample, index x + nx * (y + ny * z); a fragment volume starts at chunk 0.
	void samples(std::vector<Voxel> &out, int &nx, int &ny) const;
	MeshData mesh() const; // local frame, LOD 0
	std::vector<LocalBox> boxes() const;
	bool contact(const Pose &self, int x, int y, int z, const Volume &other, const Pose &op, int out[3]) const;
	static bool touch(const FragmentCore &a, const Pose &pa, const FragmentCore &b, const Pose &pb);
	static bool touch_volume(const FragmentCore &a, const Pose &pa, const Volume &v); // the same against the terrain (volume space)

private:
	// Builds a fragment from `g` so that local = g metres + shift: crop to the solid samples plus a 2-sample
	// margin, put sample 0 on voxel 1 and build through Volume::edit(MESH, BUILD) as mesh_grid does.
	static std::shared_ptr<FragmentCore> build(const SdfGrid &g, Vec3 shift, const Volume &rules);
	void rebuild_bounds(); // reads vol, then takes the lock: never called with the lock held

	mutable std::shared_mutex mtx;
	Bounds b = {{0, 0, 0}, {-1, -1, -1}};
	int shift_total[3] = {0, 0, 0};
};

// `pose` maps vol metres to common space. For each of the 6 axes whose neighbour sample is air, the surface
// distance along that axis is interpolated to 127.5 and stepped 0.25 cell further; the point is mapped into b
// and accepted when its trilinear density is >= 127.5. `out` is the most solid of the 8 samples around it.
bool probe_contact(const Volume &a, const Pose &pa, int x, int y, int z, const Volume &b, const Pose &pb, int out[3]);

constexpr float LOOSEN_REACH = 6.0f; // metres grown around an edit's AABB on every side
constexpr int LOOSEN_BUDGET = 4096; // cells processed per tick

struct LoosenedPiece {
	SdfGrid grid;
	Vec3 pivot;
	std::shared_ptr<FragmentCore> core;
	MeshData mesh;
	std::vector<LocalBox> boxes;
};

struct LoosenJob {
	struct CellBox { int lo[3], hi[3]; };
	int b0[3] = {0, 0, 0}, b1[3] = {-1, -1, -1}; // inclusive sample bounds, unclamped for boundary test
	int nx = 0, ny = 0, nz = 0;
	int bb0[3] = {0, 0, 0}, nbb[3] = {0, 0, 0};
	enum Phase : uint8_t { SCAN, FLOOD, COLLECT, DONE } phase = SCAN;
	size_t cursor = 0;
	size_t qhead = 0;
	std::vector<uint8_t> state;
	std::vector<int32_t> queue;
	std::vector<int32_t> solids;
	std::vector<CellBox> built_after; // BUILD edits made after this job was enqueued
};

// Bounded 6-connected loosening queue: tears out terrain components inside edit_aabb +- LOOSEN_REACH
// that are not 6-connected to the box boundary or to an unbreakable (hardness 255) cell.
class LoosenQueue {
public:
	void enqueue(Vec3 min_m, Vec3 max_m, float cell);
	void invalidate_box(Vec3 min_m, Vec3 max_m, float cell);
	void clear();
	bool empty() const { return jobs.empty(); }
	EditResult step(Volume &vol, int budget, std::vector<LoosenedPiece> &out);

private:
	std::deque<LoosenJob> jobs;
};

// Dry run of the loosening a dig of the ball at `center` (volume metres) of `radius` would start: every cell in the
// ball taken to go but the unbreakable, the m^3 of terrain left joined to neither the box's edge nor anything
// unbreakable. Reads the volume, changes nothing.
float loosen_dry_run(const Volume &vol, Vec3 center, float radius);

} // namespace dkv