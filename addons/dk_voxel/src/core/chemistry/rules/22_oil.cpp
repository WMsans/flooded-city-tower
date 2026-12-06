#include "chem_registry.gen.h"
#include "core/chemistry/chem.h"
#include "core/chemistry/sim.h"

#include <algorithm>
#include <cmath>
#include <vector>

using namespace dkv::chem;

// Oil, 0..1: the flammable coating counterpart to wetness. Slow relax so spilled oil lingers through a night
// while still eventually compacting out of active chemistry cells. Oily materials (Mat.FUEL) seed oil when
// stirred; oil seeps across touching solids, voxel water, and fragment contacts. Frost (> OIL_FROST_GEL) gels
// oil so it stops seeping and cannot ignite until thawed.
static const float OIL_SEEP_FROM = 0.3f;
static const float OIL_SEEP_SHARE = 0.8f;
static const float OIL_SEEP_RATE = 1.0f;

DKV_CHEM_FIELD(oil, 0.003f, 0.001f, nullptr, nullptr);

DKV_CHEM_RULE(oil) {
	// Stirred oily materials seed oil when dry, unfrozen, and not being cooled below ambient.
	sim.each_active([&](Sim::Cell &c) {
		if (!c.p.oily || c.v[F_frost] > 0.01f || c.v[F_wetness] >= WET_IGNITION || sim.absolute(c, F_temperature) < sim.world.ambient - 0.5f) return;
		bool stirred = false;
		for (int f = 0; f < FIELD_COUNT && !stirred; f++)
			stirred = f != F_oil && std::fabs(c.v[f]) >= FIELDS[f]->epsilon;
		if (stirred && c.v[F_oil] < 1.0f) c.v[F_oil] = 1.0f;
	});

	// Seep pass: unfrozen oil spreads to touching cells (solids and voxel water).
	static const int N[6][3] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
	struct Write {
		float *v;
		float to;
	};
	std::vector<Write> writes;
	sim.each_active([&](Sim::Cell &c) {
		const float o = c.v[F_oil];
		if (o <= OIL_SEEP_FROM || c.v[F_frost] > OIL_FROST_GEL) return;
		for (const auto &d : N) {
			Sim::Cell *n = sim.neighbor(c, d[0], d[1], d[2]);
			if (!n || !sim.in_zone(n->x, n->y, n->z)) continue;
			const float to = o * OIL_SEEP_SHARE;
			if (n->v && n->v[F_oil] >= to) continue;
			if (!n->v) {
				sim.activate(n->x, n->y, n->z);
				n = sim.neighbor(c, d[0], d[1], d[2]);
				if (!n || !n->v) continue;
			}
			writes.push_back({n->v, to});
		}
	});
	const float f = std::min(1.0f, OIL_SEEP_RATE * dt);
	for (const Write &wr : writes) {
		float &have = wr.v[F_oil];
		if (have < wr.to) have += (wr.to - have) * f;
	}
}

// Oil across a contact: unfrozen oiled cell coats the touching cell on another fragment or terrain.
static void oil_pair(const ContactCell &from, const ContactCell &to, ContactOut &out, float dt) {
	if (!from.v) return;
	const float o = from.v[F_oil];
	if (o <= OIL_SEEP_FROM || from.v[F_frost] > OIL_FROST_GEL) return;
	const float target = o * OIL_SEEP_SHARE;
	const float have = to.v ? to.v[F_oil] : 0.0f;
	if (have >= target) return;
	const float f = std::min(1.0f, OIL_SEEP_RATE * dt);
	out.raise(F_oil, have + (target - have) * f);
}

static bool oil_source(const float *v) { return v[F_oil] > OIL_SEEP_FROM && v[F_frost] <= OIL_FROST_GEL; }

DKV_CHEM_CONTACT(oil, 1, oil_pair, nullptr, oil_source);
