// Adaptive octree Dual Contouring mesher over an analytic SDF (no Godot dependency).
//
// The chunk is subdivided by an error-bounded octree: uniform cells are pruned with the SDF's conservative
// distance bound, surface cells are refined until their QEF residual fits the error budget (and an interior
// probe agrees with the cell's linear model). Same-level chunk faces conform to a 2D quadtree derived from the
// SDF on the face, so adjacent chunks produce matching boundary cells without communicating.
#pragma once
#include "voxel_generator.h"
#include "voxel_types.h"

namespace dkv {

struct AdaptiveMeshOptions {
	float max_cell = 2.0f; // largest leaf/root cell edge in metres (level's coarse cell: 2/4/8/16)
	float min_cell = 0.5f; // smallest leaf edge in metres
	// QEF error budget: mean squared plane distance in metres^2 (the mean of QEF terms with unit normals).
	// Accept a leaf when residual <= error * q.n. ~0.005 m^2 is ~7 cm RMS, the near mesher's LOD1 order.
	float error = 0.005f;
};

// lo/hi: chunk AABB in generator/world-local metres. Output positions are chunk-relative (world - lo).
// Returns MeshData with pos, nrm, col (r=material A, g=material B, b=blend 0..255, a=AO 0..255), idx; no
// water, no skirts. Thread-safe with distinct samplers; deterministic for the same SDF and options.
// The mesher may sample the SDF up to about max_cell outside [lo, hi] on the negative faces (and a little
// around leaf cells for AO / ghost seam cells); the sampler must answer those queries.
MeshData adaptive_mesh_chunk(const SdfSampler &sdf, const Vec3 &lo, const Vec3 &hi, const AdaptiveMeshOptions &opt);

} // namespace dkv
