#include "chem_registry.gen.h"
#include "core/chemistry/chem.h"
#include "core/chemistry/sim.h"

#include <algorithm>
#include <cmath>

using namespace dkv::chem;

// Frost, 0..1: the frozen state of any solid. Cold grows it, twice as fast on a wet cell, whose water it uses up as it
// reaches 1; it thaws in about THAW seconds at rest and faster in heat, back into wetness. A frosted cell cannot burn
// and puts out a fire in it; a frosted wet cell stops conducting (40_charge). A material may turn into another when
// fully frosted (wet concrete cracking to rubble, rubble freezing hard).
static const float GROW = 0.5f;           // per second, at COLD_SPAN below zero or colder
static const float COLD_SPAN = 30.0f;     // degrees below zero for the full rate
static const float WET_GROW = 2.0f;       // a wet cell's water freezes into it this much faster
static const float THAW = 40.0f;          // seconds to thaw from 1 at rest
static const float MELT_RATE = 0.2f;      // per second, at MELT_SPAN above MELT_FROM
static const float MELT_FROM = 25.0f;     // degrees: heat beyond a warm day melts it faster
static const float MELT_SPAN = 50.0f;
static const float TO_WATER = 0.8f;       // of what thaws, the share left as wetness
static const float HOLDS = 0.3f;          // frost above this keeps fire out
static const float CONTACT_FROM = 0.5f;   // a touching cell frosted beyond this...
static const float CONTACT_RATE = 0.3f;   // ...frosts this one at this rate

DKV_CHEM_FIELD(frost, 0, 0.001f, nullptr, nullptr); // it thaws by its own rule, not by relaxing

DKV_CHEM_RULE(frost) {
	sim.each_active([&](Sim::Cell &c) {
		float &fr = c.v[F_frost];
		float &wet = c.v[F_wetness];
		const float t = sim.absolute(c, F_temperature);
		if (t < 0.0f) {
			const float grow = GROW * std::min(1.0f, -t / COLD_SPAN) * (wet > WET_IGNITION ? WET_GROW : 1.0f) * dt;
			const bool was_wet = wet > WET_IGNITION;
			fr = std::min(1.0f, fr + grow);
			if (fr >= 1.0f) {
				wet = 0.0f; // its water is the ice now
				const MaterialProps &p = c.p;
				if (p.frosted_material != c.material && (p.frosted_material >= 0 || p.frosted_material == REMOVE) &&
						p.frosted_material != KEEP && (!p.frosted_needs_wet || was_wet))
					sim.transition(c, p.frosted_material);
			}
		} else if (fr > 0.0f) {
			const float melt = std::min(fr, dt / THAW + MELT_RATE * std::max(0.0f, t - MELT_FROM) / MELT_SPAN * dt);
			fr -= melt;
			wet = std::min(1.0f, wet + melt * TO_WATER);
		}
		if (fr > HOLDS && c.v[F_burn] > 0.0f) {
			c.v[F_burn] = 0.0f; // ice on it: out
			c.v[F_fire_strength] = 0.0f;
		}
		const MaterialProps &p = c.p;
		if (wet > 0.95f && p.soaked_material >= 0 && p.soaked_material != c.material)
			sim.transition(c, p.soaked_material);
	});
}

// Frost across a contact: a frosted cell still below freezing frosts the cell it touches. A thawing one does not: two
// frosted pieces in contact would otherwise keep each other frozen against any heat.
static void frost_pair(const ContactCell &from, const ContactCell &to, ContactOut &out, float dt) {
	const float f = from.v ? from.v[F_frost] : 0.0f;
	if (f <= CONTACT_FROM) return;
	if (from.rest[F_temperature] + (from.v ? from.v[F_temperature] : 0.0f) >= 0.0f) return;
	const float have = to.v ? to.v[F_frost] : 0.0f;
	out.raise(F_frost, std::min(1.0f, have + CONTACT_RATE * dt));
}

static bool frost_source(const float *v) { return v[F_frost] > CONTACT_FROM; }

DKV_CHEM_CONTACT(frost, 1, frost_pair, nullptr, frost_source);
