#include "chem_registry.gen.h"
#include "core/chemistry/chem.h"
#include "core/chemistry/sim.h"

#include <algorithm>

using namespace dkv::chem;

// Refining, 0..1: sustained intense heat (>= REFINE_HEAT for REFINE_TIME) turns sand to glass or rusted steel
// to steel. Progress decays back to 0 when the cell cools below REFINE_HEAT.
DKV_CHEM_FIELD(refine, 0, 0.001f, nullptr, nullptr); // decays by its own rule when below REFINE_HEAT

DKV_CHEM_RULE(refine) {
	const float step = REFINE_TIME > 0.0f ? dt / REFINE_TIME : 1.0f;
	sim.each_active([&](Sim::Cell &c) {
		const MaterialProps &p = c.p;
		if (p.refined_material == KEEP || p.refined_material == c.material ||
				(p.refined_material < 0 && p.refined_material != REMOVE)) {
			c.v[F_refine] = 0.0f;
			return;
		}
		const float t = sim.absolute(c, F_temperature);
		if (t >= REFINE_HEAT) {
			c.v[F_refine] = std::min(1.0f, c.v[F_refine] + step);
			if (c.v[F_refine] >= 1.0f - 1e-4f) {
				sim.transition(c, p.refined_material);
				c.v[F_refine] = 0.0f;
			}
		} else if (c.v[F_refine] > 0.0f) {
			c.v[F_refine] = std::max(0.0f, c.v[F_refine] - step);
		}
	});
}
