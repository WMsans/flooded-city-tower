// The interface a game's terrain generator implements. Godot-free: it runs on worker threads.
#pragma once
#include "voxel_types.h"

#include <memory>

namespace dkv {

// One point of a generator's analytic signed distance field, for adaptive far-field meshing.
struct SdfSample {
	float d = 1e9f; // signed field value in metres; negative solid, zero is the surface
	float bound = 0.0f; // conservative lower bound on the distance from the point to the zero set (>= 0)
	uint8_t m = 0; // material of the nearest solid near the surface
};

// A chunk-scoped SDF view. Created on the worker for one chunk AABB, then const and used by that worker only.
struct SdfSampler {
	virtual ~SdfSampler() = default;
	virtual SdfSample sample(const Vec3 &p) const = 0;
	// Classify an AABB cheaply: 1 = provably empty (all air, no surface), 2 = provably solid (all solid,
	// no surface), 0 = unknown (a surface may cross the box). Must be conservative.
	virtual int uniform_region(const Vec3 &lo, const Vec3 &hi) const {
		(void)lo;
		(void)hi;
		return 0;
	}
};

struct Generator {
	virtual ~Generator() = default;
	// origin = the block's cell coordinates; index = vidx(x & 7, y & 7, z & 7). Must be const, thread-safe
	// and deterministic in (settings, origin): an unloaded chunk is regenerated exactly.
	virtual void generate_block(const int origin[3], float cell, Voxel out[512]) const = 0;
	// Analytic far-field SDF for [lo, hi], or null when the generator has none (the coarse far path is used).
	virtual std::unique_ptr<SdfSampler> make_sdf_sampler(const Vec3 &lo, const Vec3 &hi) const {
		(void)lo;
		(void)hi;
		return nullptr;
	}
	// Cheap whole-generator AABB classification, same encoding as SdfSampler::uniform_region.
	virtual int uniform_region(const Vec3 &lo, const Vec3 &hi) const {
		(void)lo;
		(void)hi;
		return 0;
	}
};

} // namespace dkv
