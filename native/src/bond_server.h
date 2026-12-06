#pragma once
// BondServer: welds bonded RigidBody3D parts into one compound body per connected group.
//
// The physics shortcut: a welded build is rigid by design, so instead of N bodies + ~3N fixed joints (which a
// solver can only approximate, and which sag and jitter in long chains) each connected group is ONE RigidBody3D
// ("Assembly") carrying every part's collision shapes. The parts' own bodies are taken out of the physics space
// and their nodes are only moved to follow the assembly (only when it moved: sleeping builds cost nothing).
// Unbonding dissolves the assembly and regroups the remaining connected components.
//
// Parts stay ordinary nodes: scripts, meshes and the scene tree are untouched. A ray/shape hit on an assembly
// maps back to the part through part_from_hit().

#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/rigid_body3d.hpp>

#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace godot {

class Joint3D; // scene/3d/joint_3d.hpp

class BondServer : public Node3D {
	GDCLASS(BondServer, Node3D)

public:
	int max_parts = 1000;
	void set_max_parts(int v) { max_parts = v; }
	int get_max_parts() const { return max_parts; }
	int max_islands = 32; // simulated bodies per build: one per island, one per hub with a joint
	void set_max_islands(int v) { max_islands = v; }
	int get_max_islands() const { return max_islands; }
	int max_contacts = 16; // contacts a monitored body reports per step: what it rests on takes 4 a face, and a blow must still fit
	void set_max_contacts(int v);
	int get_max_contacts() const { return max_contacts; }

	bool bond(RigidBody3D *p_a, RigidBody3D *p_b);
	int bond_all(const Array &p_pairs); // [[a, b], ...]: many bonds, one weld per group
	int unbond(RigidBody3D *p_part);
	bool unbond_pair(RigidBody3D *p_a, RigidBody3D *p_b); // drop one bond
	int unbond_pairs(const Array &p_pairs); // [[a, b], ...]: drop many bonds, one regroup for all of them
	void set_anchored(RigidBody3D *p_part, bool p_on); // pin a part, and the island it is welded into, to the world
	bool is_anchored(RigidBody3D *p_part_or_body) const; // the body that simulates the part is pinned
	bool build_has_meta(RigidBody3D *p_part, const StringName &p_meta) const; // any part of the build carries it
	int refresh_parts(const Array &p_parts); // re-copy the shapes of parts whose collision changed into their assemblies
	void watch_contacts(RigidBody3D *p_part, bool p_on); // report this part's contacts through part_contact, welded or loose
	RigidBody3D *body_of(RigidBody3D *p_part) const;
	void apply_at_part(RigidBody3D *p_body, RigidBody3D *p_part, const Vector3 &p_force); // p_body may be null: resolved with body_of
	RigidBody3D *lead_body(RigidBody3D *p_part) const; // the build's biggest island: what the hand carries
	RigidBody3D *part_from_hit(Object *p_collider, int p_shape) const;
	bool is_assembly(Object *p_body) const;
	TypedArray<RigidBody3D> get_parts(RigidBody3D *p_part_or_body) const;
	TypedArray<RigidBody3D> get_bonds(RigidBody3D *p_part) const; // the parts it is bonded to
	Array get_bond_pairs(const TypedArray<RigidBody3D> &p_parts) const;
	Transform3D get_part_transform(RigidBody3D *p_part) const;
	int get_bond_count() const { return bond_count; }
	int64_t get_revision() const { return revision; } // bumped by every regroup: what a cached answer about a build is keyed on
	int get_island_count(RigidBody3D *p_part_or_body) const;
	bool is_hub(RigidBody3D *p_part) const;
	int get_joint_count() const;
	Joint3D *get_joint(RigidBody3D *p_hub);
	Dictionary find_bond(RigidBody3D *p_body, float p_distance, RigidBody3D *p_around = nullptr); // p_around: the part to search around (null: the whole build)

	void _notification(int p_what);

protected:
	static void _bind_methods();

private:
	struct Part {
		uint64_t assembly = 0;
		Transform3D local; // in the assembly's frame
		AABB aabb; // part-local, cached
		bool aabb_ready = false;
		bool hub = false; // a child declares tk_joint()
		Transform3D anchor; // part-local joint frame
		float limit_lower = -180.0f, limit_upper = 180.0f, motor_force = 20.0f;
		std::vector<uint32_t> owners; // its shape owners in the assembly
		// What the island sums over its parts, read when the part is welded or refreshed: asking the engine for it
		// part by part costs more than the physics of a 1000-part refresh.
		float mass = 1.0f, gravity = 1.0f, lin_damp = 0.0f, ang_damp = 0.0f, friction = 1.0f, bounce = 0.0f;
		Vector3 com;
		uint32_t flags = 0;
	};
	enum : uint32_t { FROZEN = 1 << 6, KINEMATIC = 1 << 7, CCD = 1 << 8, ROUGH = 1 << 9, ABSORBENT = 1 << 10, MATERIAL = 1 << 11 }; // 0..5 are axis locks
	struct JointRec {
		uint64_t island = 0;
		Joint3D *joint = nullptr;
	};
	struct Assembly {
		std::vector<uint64_t> parts;
		Transform3D synced;
	};
	struct Snap {
		Transform3D world;
		Vector3 lin, ang;
		float mass = 1.0f;
	};
	std::unordered_map<uint64_t, Part> parts;
	std::unordered_map<uint64_t, Assembly> assemblies;
	std::unordered_map<uint64_t, std::vector<uint64_t>> adj;
	std::unordered_map<uint64_t, std::vector<JointRec>> joints; // hub id -> one per island
	int bond_count = 0;
	int64_t revision = 0;
	std::unordered_set<uint64_t> monitored; // parts that opted into contacts: the pump's walk, empty by default

	std::vector<uint64_t> ids_of(RigidBody3D *p_body) const;
	Transform3D xform_of(uint64_t p_part) const;
	AABB world_aabb(uint64_t p_part);
	Snap snap(uint64_t p_part) const;
	void absorb(uint64_t p_asm, uint64_t p_part, const Transform3D &p_frame, const Transform3D &p_world);
	uint64_t make_assembly(const std::vector<uint64_t> &p_ids, const std::unordered_map<uint64_t, Snap> &p_snaps);
	void retire(uint64_t p_asm);
	void read_part(uint64_t p_part); // cache what the island needs to know of the part's body
	void add_shapes(RigidBody3D *p_asm, uint64_t p_part);
	void flush_mass(uint64_t p_asm);
	void flush_props(uint64_t p_asm); // freeze, gravity, damping, friction and the rest, derived from the parts
	void regroup(const std::vector<uint64_t> &p_ids, const std::unordered_map<uint64_t, Snap> &p_snaps);
	void reweld(const std::vector<uint64_t> &p_ids);
	void scan_hub(uint64_t p_part);
	std::vector<uint64_t> hub_islands(uint64_t p_hub) const; // one island id per neighbouring island, none twice
	void make_joints(uint64_t p_hub);
	void drop_joints(uint64_t p_hub);
	void drop_joints_to(uint64_t p_island); // called from retire()
	bool rigid_edge(uint64_t p_a, uint64_t p_b) const; // edge exists and neither end is a hub
	std::vector<uint64_t> component(uint64_t p_part) const;
	std::vector<uint64_t> build_of(uint64_t p_part) const; // the whole build: every part reachable over bonds and joints
	int islands_of(const std::vector<uint64_t> &p_build) const; // simulated bodies in a build: islands and hubs
	bool add_edge(uint64_t p_a, uint64_t p_b);
	void remove_edge(uint64_t p_a, uint64_t p_b);
	void sync();
	void pump_contacts(); // island contacts, mapped back to the part each shape belongs to
	void monitor(RigidBody3D *p_body); // turn contact reporting on for a body
	void unmonitor(RigidBody3D *p_body); // ... and off, when that body leaves the space
};

} // namespace godot
