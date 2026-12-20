#include "chem_registry.gen.h"
#include "core/chemistry/chem.h"
#include "core/chemistry/sim.h"

#include <algorithm>
#include <cmath>
#include <vector>

using namespace dkv::chem;

// Wetness, 0..1. The field's own relax (0.05/s, applied by 10_temperature) is the base drying; this rule adds
// the part heat drives and spends heat on it, which is why wet wood takes longer to catch.
static const float BOIL_TEMPERATURE = 100;   // C; a wet cell cannot go above this
static const float HEAT_DRY_RATE = 0.05f;    // extra drying per second, at DRY_HEAT_SPAN above ambient
static const float DRY_HEAT_SPAN = 50;       // C above ambient for the full extra rate
static const float DRY_PER_DEGREE = 0.002f;  // wetness boiled away per degree above BOIL_TEMPERATURE

DKV_CHEM_FIELD(wetness, 0.05f, 0.001f, nullptr, nullptr);

DKV_CHEM_RULE(drying) {
	const float ambient = sim.world.ambient;
	sim.each_active([&](Sim::Cell &c) {
		const float w = c.v[F_wetness];
		if (w <= 0) return;
		float temp = sim.absolute(c, F_temperature), dry = 0;
		if (temp > BOIL_TEMPERATURE) { // the heat above boiling goes into the water, not into the voxel
			dry = std::min(w, DRY_PER_DEGREE * (temp - BOIL_TEMPERATURE));
			if (c.v[F_oil] < OIL_IGNITION) { // oil burns on top of water/wetness without clamping the surface to 100 C
				sim.set_absolute(c, F_temperature, BOIL_TEMPERATURE);
				temp = BOIL_TEMPERATURE;
			}
		}
		const float extra = HEAT_DRY_RATE * std::max(0.0f, temp - ambient) / DRY_HEAT_SPAN;
		c.v[F_wetness] = std::max(0.0f, (w - dry) * std::exp(-extra * dt));
	});
}

// Soaking: an active cell that is water, or that has a water voxel among its 6 neighbours, is wet through, so
// fire's WET_OUT stops it at the shore and under water. Only while another field is stirred: pinning wetness on
// a cell otherwise at rest would keep it active forever, so once the rest settles its wetness relaxes away too.
DKV_CHEM_RULE(soak) {
	if (sim.water_id < 0 && !sim.outside_water) return;
	sim.each_active([&](Sim::Cell &c) {
		bool stirred = false;
		for (int f = 0; f < FIELD_COUNT && !stirred; f++) stirred = f != F_wetness && std::fabs(c.v[f]) >= FIELDS[f]->epsilon;
		if (!stirred) return;
		if (c.v[F_oil] >= OIL_IGNITION) return; // oil waterproofs the cell against soaking
		if (sim.touches_water(c.x, c.y, c.z)) c.v[F_wetness] = 1;
	});
}

// Seeping: water runs from a wet cell into the solid cells touching it, toward SEEP_SHARE of its own wetness, so a
// soaked piece wets what it lies on and the wet spreads a little way in before it is too thin to carry on.
static const float SEEP_FROM = 0.3f;  // wetter than this, a cell gives
static const float SEEP_SHARE = 0.8f; // a neighbour is raised toward this share of the giver's wetness
static const float SEEP_RATE = 1.0f;  // per second

DKV_CHEM_RULE(seep) {
	static const int N[6][3] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
	struct Write {
		float *v;
		float to;
	};
	std::vector<Write> writes; // applied after the pass, so no cell reads a neighbour this pass already raised
	sim.each_active([&](Sim::Cell &c) {
		const float w = c.v[F_wetness];
		if (w <= SEEP_FROM || c.v[F_frost] > 0.5f || sim.absolute(c, F_temperature) >= BOIL_TEMPERATURE - 0.5f) return; // ice does not run; boiling water goes up, not across
		for (const auto &d : N) {
			Sim::Cell *n = sim.neighbor(c, d[0], d[1], d[2]);
			if (!n || !sim.in_zone(n->x, n->y, n->z)) continue; // air takes none
			const float to = w * SEEP_SHARE;
			if (n->v && (n->v[F_wetness] >= to || n->v[F_oil] >= OIL_IGNITION || sim.absolute(*n, F_temperature) >= BOIL_TEMPERATURE - 0.5f)) continue; // oiled or boiling cells repel seepage
			if (!n->v) {
				sim.activate(n->x, n->y, n->z); // the water needs somewhere to go: give it storage
				n = sim.neighbor(c, d[0], d[1], d[2]);
				if (!n || !n->v) continue;
			}
			writes.push_back({n->v, to});
		}
	});
	const float f = std::min(1.0f, SEEP_RATE * dt);
	for (const Write &wr : writes) {
		float &have = wr.v[F_wetness];
		if (have < wr.to) have += (wr.to - have) * f;
	}
}

static const float DRY_BELOW = 0.1f; // wetness at or below this lets a wet-formed material dry back (above epsilon 0.001)

// Drying back: a wet-formed material (sludge) returns to its dry material (rubble) once its wetness falls
// below DRY_BELOW while unfrozen and away from water.
DKV_CHEM_RULE(dried) {
	sim.each_active([&](Sim::Cell &c) {
		const MaterialProps &p = c.p;
		if (p.dried_material == KEEP || p.dried_material == c.material ||
				(p.dried_material < 0 && p.dried_material != REMOVE))
			return;
		if (c.v[F_wetness] > DRY_BELOW || c.v[F_frost] >= 0.3f || sim.absolute(c, F_temperature) < 0.0f) return;
		if (sim.touches_water(c.x, c.y, c.z)) return;
		sim.transition(c, p.dried_material);
	});
}
