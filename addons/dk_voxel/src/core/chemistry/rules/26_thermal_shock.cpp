#include "chem_registry.gen.h"
#include "core/chemistry/chem.h"
#include "core/chemistry/sim.h"

#include <cmath>

using namespace dkv::chem;

// Thermal shock: a brittle material (one with a shock_delta) that cools by more than that in one tick cracks away, as
// hot glass does under a splash. Heating never cracks anything. Runs after conduction, frost and elements have
// moved this tick's temperature; heat_last is the temperature the cell had last tick.
DKV_CHEM_FIELD(heat_last, 0, 1e30f, nullptr, nullptr); // set each tick, never relaxed; a memory, it never keeps a cell active

DKV_CHEM_RULE(thermal_shock) {
	sim.each_active([&](Sim::Cell &c) {
		const float t = c.v[F_temperature];
		if (!std::isnan(c.p.shock_delta) && c.v[F_heat_last] - t > c.p.shock_delta) sim.transition(c, REMOVE);
		c.v[F_heat_last] = t;
	});
}
