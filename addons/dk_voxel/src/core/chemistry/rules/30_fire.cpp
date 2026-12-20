#include "chem_registry.gen.h"
#include "core/chemistry/chem.h"
#include "core/chemistry/sim.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <functional>
#include <vector>

using namespace dkv::chem;

// Fire. A burning cell pulls its own temperature to burn_temperature and radiates to its neighbours. Its
// fire_strength is the spread budget it carries, and the field's relax (0.5/s, applied by 10_temperature)
// spends it: that, times fire_spread, is what stops a fire on its own. A cell ignites only when a burning cell
// offered it enough strength, so an element that is merely hot never lights anything.
static const float RADIANT_REACH = 1.5f;  // cells
// Radiant heat coefficient. A builder numeric default, not a spec constant: the design spec leaves rates to
// the builder and fixes only the behaviour (a 1x1x20 column burns to the top, a grass fire stops on its own).
// The plan's 0.8/s cannot climb that column: the field's own 0.5/s relax spends fire_strength in 4.6 s and the
// chain dies after 7 cells. 8/s is the measured value that burns it to the top; the selftest's "radiant" block
// pins the per-tick rise, so it cannot drift unreviewed.
static const float RADIANT_RATE = 8.0f;   // per second, times the burning cell's fire_strength
static const float BURN_HEAT_RATE = 2.0f; // per second, pull toward burn_temperature
static const float HOT_FROM = 750.0f;     // C: hotter than a timber fire (700), or steel by burning timber would relay it forever
static const float HOT_OFFER = 0.5f;      // ...this much strength: they light if they are hot enough themselves

DKV_CHEM_FIELD(burn, 0, 0.001f, nullptr, nullptr);
DKV_CHEM_FIELD(fire_strength, 0.5f, 0.001f, nullptr, nullptr);

// Contact fire: a burning cell heats the touching cell toward its burn_temperature and offers its strength,
// exactly the radiant terms the cell rule uses. The target's own fire rule ignites it on the next tick.
static void fire_pair(const ContactCell &from, const ContactCell &to, ContactOut &out, float dt) {
	if (!from.v || !(from.v[F_burn] > 0)) return;
	const float strength = from.v[F_fire_strength];
	const float f = std::min(1.0f, RADIANT_RATE * strength * dt);
	const float burn_t = from.v[F_oil] > 0.0f ? std::max(from.p.burn_temperature, OIL_BURN_TEMP) : from.p.burn_temperature;
	out.pull(F_temperature, burn_t - to.rest[F_temperature], f);
	if (!(to.v && to.v[F_burn] > 0)) out.raise(F_fire_strength, strength);
}

static bool fire_source(const float *v) { return v[F_burn] > 0; }

DKV_CHEM_CONTACT(fire, 1, fire_pair, nullptr, fire_source);

// Every offset within RADIANT_REACH cells; fire appends sim.up_cell so it climbs toward world up faster than it spreads.
static const std::vector<std::array<int, 3>> RADIANT = [] {
	std::vector<std::array<int, 3>> v;
	for (int z = -1; z <= 1; z++)
		for (int y = -1; y <= 1; y++)
			for (int x = -1; x <= 1; x++) {
				const int d2 = x * x + y * y + z * z;
				if (d2 == 0 || d2 > RADIANT_REACH * RADIANT_REACH) continue;
				v.push_back({x, y, z});
			}
	return v;
}();

DKV_CHEM_RULE(fire) {
	// Radiant heat is collected during the pass and applied after it, so the pass reads one consistent set of
	// values as each_active promises; a cell's offer or temperature never depends on chunk iteration order.
	struct Radiant {
		float *v;
		float dT, f, offer;
	};
	std::vector<Radiant> radiant;
	std::vector<float *> spent; // cells that burnt out this tick
	std::vector<float *> spent_water; // water cells whose surface oil burnt out this tick
	struct Hot {
		float *v;
	};
	std::vector<Hot> hot; // the cells touching a hot cell that is not burning
	sim.each_active([&](Sim::Cell &c) {
		float &burn = c.v[F_burn];
		if (burn <= 0) {
			// Only what cannot burn: an ember re-offering its neighbours would never let a fire stop on its own.
			if (std::isnan(c.p.ignition_temperature) && sim.absolute(c, F_temperature) >= HOT_FROM) {
				static const int N6[6][3] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
				for (const auto &d : N6) {
					Sim::Cell *n = sim.neighbor(c, d[0], d[1], d[2]);
					if (!n || !sim.in_zone(n->x, n->y, n->z) || std::isnan(n->p.ignition_temperature)) continue; // only what burns
					if (!n->v) {
						sim.activate(n->x, n->y, n->z); // the offer matters: give it storage
						n = sim.neighbor(c, d[0], d[1], d[2]);
						if (!n || !n->v) continue;
					}
					hot.push_back({n->v});
				}
			}
			return; // ignition is the next pass, so it sees this pass's heat and offer
		}
		const bool has_oil = c.v[F_oil] > 0.0f;
		if (c.v[F_wetness] > WET_OUT && !has_oil) {
			burn = 0; // too wet to keep burning; the cell stays, and so does its material
			return;
		}
		const MaterialProps &p = c.p;
		const bool oil_fuse = !p.explosive && (std::isnan(p.ignition_temperature) ? has_oil : c.v[F_oil] >= OIL_IGNITION * 0.95f);
		const float burn_t = has_oil ? std::max(p.burn_temperature, OIL_BURN_TEMP) : p.burn_temperature;
		const float t = sim.absolute(c, F_temperature);
		sim.set_absolute(c, F_temperature, t + (burn_t - t) * std::min(1.0f, BURN_HEAT_RATE * dt));
		const float strength = c.v[F_fire_strength];
		auto radiate = [&](int dx, int dy, int dz) {
			Sim::Cell *n = sim.neighbor(c, dx, dy, dz);
			if (!n) return; // air holds no state, so fire crosses a gap only by heat, not by offer
			// The fire stops at the chemistry distance, like every rule: an out-of-zone cell would never be
			// visited again, so it would keep this offer and its heat.
			if (!sim.in_zone(n->x, n->y, n->z)) return;
			if (!n->v) {
				sim.activate(n->x, n->y, n->z); // the offer matters: give it storage
				n = sim.neighbor(c, dx, dy, dz);
				if (!n || !n->v) return;
			}
			const float nt = sim.absolute(*n, F_temperature);
			if (has_oil && c.material == sim.water_id && n->material == sim.water_id && n->v[F_oil] < OIL_IGNITION) return; // surface oil fire does not flash-boil bare water beside/under it
			const float f = std::min(1.0f, RADIANT_RATE * strength * dt);
			radiant.push_back({n->v, (burn_t - nt) * f, f, n->v[F_burn] <= 0 ? strength : 0.0f});
		};
		for (const std::array<int, 3> &d : RADIANT) radiate(d[0], d[1], d[2]);
		radiate(sim.up_cell[0], sim.up_cell[1], sim.up_cell[2]);
		if (oil_fuse) {
			if (burn > OIL_FUSE) burn = OIL_FUSE;
			if (c.v[F_charge] > 0.5f) burn = 0.0f; // spark short-circuits the sizzle fuse
			else burn -= dt;
			if (burn <= 1e-4f) { // absorb float drift from 0.4f - 4 * 0.1f
				sim.transition(c, c.material, true, c.v[F_oil]); // voxel stays; the blast decides what goes
				c.v[F_oil] = 0.0f; // consumed so a surviving voxel (Steel/Foundation) does not re-explode
				burn = 0.0f;
				spent.push_back(c.v);
				if (c.material == sim.water_id) spent_water.push_back(c.v);
			}
			return;
		}
		if (has_oil) c.v[F_oil] = std::max(0.0f, c.v[F_oil] - OIL_BURN_RATE * dt);
		if (std::isnan(p.ignition_temperature)) {
			// Non-flammable surface with no oil left: goes out cleanly without removing the voxel.
			if (c.v[F_oil] <= 0.0f) {
				burn = 0;
				spent.push_back(c.v);
				if (c.material == sim.water_id) spent_water.push_back(c.v);
			}
			return;
		}
		burn -= dt;
		if (burn <= 0) {
			if (sim.is_removing(c.x, c.y, c.z)) { burn = 0.001f; return; } // keep radiating until the voxel goes
			sim.transition(c, p.explosive ? REMOVE : p.burnt_material, p.explosive); // this tick's pass: the cell keeps its state
			spent.push_back(c.v);
		}
	});
	// Several sources on one cell share the approach to their target instead of stacking past it: each moves
	// its own fraction of the gap, so the sum is scaled back by the total fraction when that exceeds 1.
	std::stable_sort(radiant.begin(), radiant.end(), [](const Radiant &a, const Radiant &b) {
		return std::less<float *>()(a.v, b.v);
	});
	for (size_t i = 0; i < radiant.size();) {
		size_t j = i;
		float dT = 0, f = 0, offer = 0;
		for (; j < radiant.size() && radiant[j].v == radiant[i].v; j++) {
			dT += radiant[j].dT;
			f += radiant[j].f;
			offer = std::max(offer, radiant[j].offer);
		}
		float *v = radiant[i].v;
		v[F_temperature] += dT / std::max(1.0f, f);
		if (offer > 0) v[F_fire_strength] = std::max(v[F_fire_strength], offer);
		i = j;
	}
	// A spent cell was collected as a non-burning neighbour by a still-burning one, so the apply above put an
	// offer back into its zeroed fire_strength. Zero it here, after the apply and before ignition: otherwise the
	// ignition pass re-lights it with its old material's properties, and next tick the new material burns.
	for (float *v : spent) v[F_fire_strength] = 0;
	for (float *v : spent_water) {
		const float cap = 90.0f - sim.world.ambient;
		if (v[F_temperature] > cap) v[F_temperature] = cap;
	}
	// Ignition after the heat: a cell heated and offered strength this tick catches this tick, so a fire
	// advances one generation per tick and its spread does not depend on how many passes see the heat.
	// A hot cell of something that does not burn (steel out of a fire, stone a flame played on) offers a touching
	// cell HOT_OFFER: that cell lights if it is itself hot enough, so hot metal sets the timber it lies on alight.
	for (const Hot &h : hot) {
		if (h.v[F_burn] <= 0) h.v[F_fire_strength] = std::max(h.v[F_fire_strength], HOT_OFFER);
	}
	// The strongest offer it received is an element's fire_strength, a burning neighbour's, or a hot one's.
	sim.each_active([&](Sim::Cell &c) {
		if (c.v[F_burn] > 0) return;
		if (sim.is_removing(c.x, c.y, c.z)) return; // its voxel is already on its way out
		if (c.v[F_frost] > OIL_FROST_GEL) return; // frosted: 25_frost keeps fire out and gels oil
		const MaterialProps &p = c.p;
		const float offer = c.v[F_fire_strength];
		const float temp = sim.absolute(c, F_temperature);
		if (c.v[F_oil] >= OIL_IGNITION) {
			if (c.v[F_charge] > 0.5f) {
				// Spark detonates oiled cells on the first tick; explosive materials (Fuel) keep their REMOVE path.
				if (p.explosive) {
					sim.transition(c, REMOVE, true, 0.0f);
				} else {
					sim.transition(c, c.material, true, c.v[F_oil]);
					c.v[F_oil] = 0.0f;
				}
				c.v[F_fire_strength] = 0.0f;
				return;
			}
			if (offer < MIN_OFFER || temp < OIL_IGNITION_TEMP) return;
			c.v[F_burn] = OIL_FUSE;
			c.v[F_fire_strength] = offer * (p.fire_spread > 0.0f ? p.fire_spread : 1.0f);
			return;
		}
		// Soak (20_wetness) wets a shore cell only on the tick after fire first activates it, so without this it
		// would be lit for that one tick: long enough for a body or the snapshot to see flames at the shore.
		if (sim.touches_water(c.x, c.y, c.z)) return;
		if (!ignites(p, offer, c.v[F_wetness], temp)) return;
		c.v[F_burn] = p.burn_duration;
		c.v[F_fire_strength] = offer * p.fire_spread;
	});
}
