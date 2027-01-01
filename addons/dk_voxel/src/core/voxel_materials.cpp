// Material packing: VoxelMaterialDef/VoxelMaterialSet bindings, and the sampler arrays the shader samples.
#include "voxel_materials.h"
#include "voxel_chemistry.h"

#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/classes/shader_material.hpp>
#include <godot_cpp/classes/time.hpp>
#include <cstdlib>
#include <godot_cpp/classes/texture2d_array.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/callable_method_pointer.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <atomic>
#include <cstring>
#include <thread>
#include <vector>

using namespace godot;

namespace {

// Packed arrays survive a world rebuild (restart / creative room) as long as the same material set is used.
uint64_t g_packed_fingerprint = 0;
Ref<Texture2DArray> g_packed_arrays[4];

// Every layer of a Texture2DArray shares one size and format.
constexpr int TEXTURE_ARRAY_SIZE = 1024;

// The layer a material with no texture gets: a flat colour, sized like the array so packing does not resize
// it. A Texture2DArray needs a value in every slot; nothing here draws a pattern.
Ref<Image> flat_image(const Color &color) {
	Ref<Image> img = Image::create(TEXTURE_ARRAY_SIZE, TEXTURE_ARRAY_SIZE, false, Image::FORMAT_RGBA8);
	img->fill(color);
	return img;
}

// One array layer from a source image, resized to the array's size. Never mutates the game's image.
// Pure Image work: safe to run on worker threads (each thread owns its image).
Ref<Image> prepare_layer_image(const Ref<Image> &raw, const Ref<Image> &fallback) {
	Ref<Image> src;
	if (raw.is_valid()) src = raw->duplicate();
	if (src.is_null()) src = fallback->duplicate();
	if (src->is_compressed()) src->decompress();
	if (src->get_format() != Image::FORMAT_RGBA8) src->convert(Image::FORMAT_RGBA8);
	if (src->get_width() != TEXTURE_ARRAY_SIZE || src->get_height() != TEXTURE_ARRAY_SIZE)
		src->resize(TEXTURE_ARRAY_SIZE, TEXTURE_ARRAY_SIZE, Image::INTERPOLATE_LANCZOS);
	src->generate_mipmaps();
	return src;
}

// Runs `jobs.size()` layer preparations across a small pool of threads, writing results into `out`.
void run_prepare_jobs(const std::vector<Ref<Image>> &raws, const std::vector<Ref<Image>> &fallbacks,
		std::vector<Ref<Image>> &out) {
	const int n = (int)raws.size();
	out.resize(n);
	const int hw = (int)std::thread::hardware_concurrency();
	const int threads = std::max(1, std::min(n, std::min(hw > 0 ? hw : 4, 8)));
	if (threads <= 1) {
		for (int i = 0; i < n; i++) out[i] = prepare_layer_image(raws[i], fallbacks[i]);
		return;
	}
	std::atomic<int> next{0};
	std::vector<std::thread> pool;
	pool.reserve(threads);
	for (int t = 0; t < threads; t++)
		pool.emplace_back([&]() {
			for (;;) {
				const int i = next.fetch_add(1, std::memory_order_relaxed);
				if (i >= n) break;
				out[i] = prepare_layer_image(raws[i], fallbacks[i]);
			}
		});
	for (std::thread &th : pool) th.join();
}

// Cheap identity of the set's textures, so a colour-only change does not rebuild four arrays.
uint64_t texture_fingerprint(const Ref<VoxelMaterialSet> &set) {
	uint64_t h = 1469598103934665603ull;
	for (int i = 0; i < dkv::MATERIAL_SLOTS; i++) {
		Ref<VoxelMaterialDef> def = dkv::material_def(set, i);
		Ref<Texture2D> texs[4] = {def->get_albedo(), def->get_normal(), def->get_roughness_map(), def->get_ao_map()};
		for (const Ref<Texture2D> &tex : texs) {
			const int64_t id = tex.is_valid() ? (int64_t)tex->get_instance_id() : 0;
			h = (h ^ (uint64_t)id) * 1099511628211ull;
		}
	}
	return h;
}

} // namespace

Ref<VoxelMaterialDef> dkv::material_def(const Ref<VoxelMaterialSet> &set, int id) {
	TypedArray<VoxelMaterialDef> mats = set.is_valid() ? set->get_materials() : TypedArray<VoxelMaterialDef>();
	Ref<VoxelMaterialDef> m;
	if (id >= 0 && id < (int)mats.size()) m = mats[id];
	if (!m.is_valid() && !mats.is_empty()) m = mats[0]; // missing id (or a null entry): entry 0
	if (!m.is_valid()) m.instantiate(); // no set, or an empty one: grey default
	return m;
}

void dkv::clear_array_cache() {
	for (Ref<Texture2DArray> &a : g_packed_arrays) a.unref();
	g_packed_fingerprint = 0;
}

void dkv::apply_material_rules(WorldState &st) {
	int wid = -1;
	const TypedArray<VoxelMaterialDef> mats = st.material_set.is_valid() ? st.material_set->get_materials() : TypedArray<VoxelMaterialDef>();
	for (int i = 0; i < (int)mats.size(); i++) {
		const Ref<VoxelMaterialDef> d = mats[i];
		if (d.is_null() || !d->get_liquid()) continue;
		if (wid < 0 && i < 128) wid = i; // ids >= 128 would collide with the liquid bit
		else UtilityFunctions::push_error("VoxelWorld: material " + String::num_int64(i) + " is liquid but is not water: a set has one liquid, below id 128");
	}
	st.water_id = wid;
	for (int i = 0; i < 256; i++) {
		const Ref<VoxelMaterialDef> d = material_def(st.material_set, i);
		st.physical[i] = {d->get_density(), d->get_friction(), d->get_bounce(), d->get_shatter_impulse(), d->get_shatter_radius(),
				d->get_explosion_radius(), d->get_explosion_power(), d->get_frozen_shatter_impulse(), d->get_soak()};
	}
	for (const auto &kv : st.frag_refs)
		if (kv.second.is_valid()) kv.second->refresh_state(st.physical); // its mass follows the set
	apply_chem_props(st); // no volume needed: the chemistry props table is the set's own
	if (!st.vol) return;
	if (wid != st.vol->water_id) { // water surfaces appear or go: remesh everything loaded, far levels included
		st.vol->water_id = wid;
		for (WorldState::Chunk &c : st.chunks) c.version++;
		std::vector<WorldState::Job> jobs;
		for (int k = 1; k <= (int)st.far.size(); k++) {
			if (!st.far[k - 1].vol) continue; // SDF far chunks have no Volume and no water surfaces
			st.far[k - 1].vol->water_id = wid;
			for (auto &[key, c] : st.far[k - 1].chunks) {
				c.version++;
				queue_far_mesh(st, k, key, jobs);
			}
		}
		push_jobs(st, jobs);
		st.need_scan = true;
	}
	st.vol->expose_inner = st.expose_inner_material;
	memset(st.vol->hardness, 0, sizeof(st.vol->hardness));
	for (int i = 0; i < 256; i++) st.vol->inner[i] = (uint8_t)i;
	if (st.material_set.is_valid() && !st.material_set->get_materials().is_empty())
		for (int i = 0; i < 256; i++) {
			Ref<VoxelMaterialDef> def = material_def(st.material_set, i);
			st.vol->hardness[i] = (uint8_t)def->get_hardness();
			if (def->get_inner_material() >= 0) st.vol->inner[i] = (uint8_t)def->get_inner_material();
		}
	// Tracked fragments hold the same rules, so a dig into one obeys the set it was torn under.
	for (const auto &kv : st.frag_refs)
		if (kv.second.is_valid() && kv.second->core) kv.second->core->copy_rules(*st.vol);
}

void dkv::apply_material_set(WorldState &st) {
	ShaderMaterial *sm = Object::cast_to<ShaderMaterial>(st.material.ptr());
	if (!sm) return;
	// Everything goes straight to the RenderingServer, never through set_shader_parameter: these are derived from the
	// material set, and as ShaderMaterial properties they would be saved (megabytes of texture arrays) with the material.
	RenderingServer *rs = RenderingServer::get_singleton();
	const RID rid = sm->get_rid();
	const RID frag = st.fragment_material.is_valid() ? st.fragment_material->get_rid() : RID(); // torn chunks' copy
	auto push = [&](const char *name, const Variant &v) {
		rs->material_set_param(rid, name, v);
		if (frag.is_valid()) rs->material_set_param(frag, name, v);
	};
	// The chemistry cube is owned by the world's snapshot, not by this resource; push its current binding here so
	// a material set (or a fragment material made after) still samples it.
	push_chemistry_params(st);

	// Colours and parameters describe every slot and are cheap: always push them.
	PackedColorArray ca, cb;
	Array params;
	for (int i = 0; i < MATERIAL_SLOTS; i++) {
		Ref<VoxelMaterialDef> m = material_def(st.material_set, i);
		ca.push_back(m->get_color_a());
		cb.push_back(m->get_color_b());
		params.push_back(Vector4(m->get_pattern_scale(), m->get_roughness(), m->get_metallic(), m->get_emission()));
	}
	push("color_a", ca);
	push("color_b", cb);
	push("params", params);

	const TypedArray<VoxelMaterialDef> mats = st.material_set.is_valid() ? st.material_set->get_materials() : TypedArray<VoxelMaterialDef>();
	if (mats.size() > MATERIAL_SLOTS)
		UtilityFunctions::push_error("VoxelWorld: material set has " + String::num_int64(mats.size()) + " entries but the shader has " +
				String::num_int64(MATERIAL_SLOTS) + " slots; the extra entries are ignored");

	static const char *uniforms[4] = { "albedo_tex", "normal_tex", "roughness_tex", "ao_tex" };
	const uint64_t fingerprint = texture_fingerprint(st.material_set);
	if (fingerprint != st.material_fingerprint || st.material_arrays[0].is_null()) {
		st.material_fingerprint = fingerprint;
		if (fingerprint != g_packed_fingerprint || g_packed_arrays[0].is_null()) {
			const Ref<Image> fallback_img[4] = { flat_image(Color(0.5f, 0.5f, 0.5f)), flat_image(Color(0.5f, 0.5f, 1.0f)),
					flat_image(Color(1.0f, 1.0f, 1.0f)), flat_image(Color(1.0f, 1.0f, 1.0f)) };
			Ref<Texture2D> (VoxelMaterialDef::*getters[4])() const = { &VoxelMaterialDef::get_albedo, &VoxelMaterialDef::get_normal,
					&VoxelMaterialDef::get_roughness_map, &VoxelMaterialDef::get_ao_map };
			// Pull every source image on the main thread, prepare all 4 x 32 layers on worker threads (decompress,
			// convert, mipmaps), then create the four Texture2DArrays back on the main thread.
			std::vector<Ref<Image>> raws((size_t)MATERIAL_SLOTS * 4), fallbacks((size_t)MATERIAL_SLOTS * 4), prepared;
			for (int k = 0; k < 4; k++)
				for (int i = 0; i < MATERIAL_SLOTS; i++) {
					const size_t idx = (size_t)k * MATERIAL_SLOTS + i;
					Ref<Texture2D> tex = (material_def(st.material_set, i).ptr()->*getters[k])();
					raws[idx] = tex.is_valid() ? tex->get_image() : Ref<Image>();
					fallbacks[idx] = fallback_img[k];
				}
			run_prepare_jobs(raws, fallbacks, prepared);
			for (int k = 0; k < 4; k++) {
				TypedArray<Ref<Image>> layers;
				for (int i = 0; i < MATERIAL_SLOTS; i++) layers.push_back(prepared[(size_t)k * MATERIAL_SLOTS + i]);
				Ref<Texture2DArray> array;
				array.instantiate();
				if (array->create_from_images(layers) == OK) g_packed_arrays[k] = array;
			}
			g_packed_fingerprint = fingerprint;
		}
		for (int k = 0; k < 4; k++) st.material_arrays[k] = g_packed_arrays[k];
	} else if (rid == st.material_pushed && frag == st.fragment_pushed) {
		return;
	}
	st.material_pushed = rid;
	st.fragment_pushed = frag;
	for (int k = 0; k < 4; k++)
		if (st.material_arrays[k].is_valid()) push(uniforms[k], st.material_arrays[k]->get_rid());
}

void dkv::push_chemistry_params(WorldState &st) {
	ShaderMaterial *sm = Object::cast_to<ShaderMaterial>(st.material.ptr());
	if (!sm) return;
	RenderingServer *rs = RenderingServer::get_singleton();
	const RID rid = sm->get_rid();
	const RID frag = st.fragment_material.is_valid() ? st.fragment_material->get_rid() : RID();
	auto push = [&](const char *name, const Variant &v) {
		rs->material_set_param(rid, name, v);
		if (frag.is_valid()) rs->material_set_param(frag, name, v);
	};
	// Only what changed: setting a texture parameter, even to the texture it already has, rebuilds the material's
	// uniform set and re-registers every chunk instance that draws with it, and this runs on every chemistry snapshot.
	const bool fresh = rid != st.chem_pushed_material || frag != st.chem_pushed_fragment;
	st.chem_pushed_material = rid;
	st.chem_pushed_fragment = frag;
	if (fresh || st.chem_size != st.chem_pushed_size) push("chem_size", st.chem_pushed_size = st.chem_size);
	if (st.chem_texture.is_valid() && st.chem_size > 0.0f) {
		const RID tex = st.chem_texture->get_rid();
		if (fresh || tex != st.chem_pushed_texture) push("chem_tex", st.chem_pushed_texture = tex);
		if (fresh || st.chem_origin != st.chem_pushed_origin) push("chem_origin", st.chem_pushed_origin = st.chem_origin);
	}
}

void dkv::apply_chem_props(WorldState &st) {
	if (!st.chem) return;
	chem::MaterialProps table[256];
	for (int i = 0; i < 256; i++) {
		Ref<VoxelMaterialDef> d = material_def(st.material_set, i);
		chem::MaterialProps &p = table[i];
		p.heat_capacity = d->get_heat_capacity();
		p.thermal_conductivity = d->get_thermal_conductivity();
		const float r = d->get_electrical_resistivity();
		p.electrical_resistivity = r < 0.0f ? INFINITY : r; // -1 in the inspector = an insulator
		p.rest_temperature = d->get_rest_temperature_enabled() ? d->get_rest_temperature() : NAN;
		p.ignition_temperature = d->get_ignition_temperature_enabled() ? d->get_ignition_temperature() : NAN;
		p.burn_duration = d->get_burn_duration();
		p.burn_temperature = d->get_burn_temperature();
		p.fire_spread = d->get_fire_spread();
		p.burnt_material = (int16_t)d->get_burnt_material();
		p.melt_temperature = d->get_melt_temperature_enabled() ? d->get_melt_temperature() : NAN;
		p.melted_material = (int16_t)d->get_melted_material();
		p.freeze_temperature = d->get_freeze_temperature_enabled() ? d->get_freeze_temperature() : NAN;
		p.frozen_material = (int16_t)d->get_frozen_material();
		p.explosive = d->get_explosion_radius() > 0.0f;
		p.frosted_material = (int16_t)d->get_frosted_material();
		p.frosted_needs_wet = d->get_frosted_needs_wet();
		p.soaked_material = (int16_t)d->get_soaked_material();
		p.dried_material = (int16_t)d->get_dried_material();
		p.refined_material = (int16_t)d->get_refined_material();
		p.shock_delta = d->get_shock_delta() > 0.0f ? d->get_shock_delta() : NAN;
		p.oily = d->get_oily();
	}
	st.chem->props.water_id = st.water_id; // set_material_props hands it over with the table
	st.chem->set_material_props(table);
}

void VoxelMaterialDef::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_material_name", "v"), &VoxelMaterialDef::set_material_name);
	ClassDB::bind_method(D_METHOD("get_material_name"), &VoxelMaterialDef::get_material_name);
	ADD_PROPERTY(PropertyInfo(Variant::STRING, "name"), "set_material_name", "get_material_name");
	ClassDB::bind_method(D_METHOD("set_color_a", "v"), &VoxelMaterialDef::set_color_a);
	ClassDB::bind_method(D_METHOD("get_color_a"), &VoxelMaterialDef::get_color_a);
	ADD_PROPERTY(PropertyInfo(Variant::COLOR, "color_a"), "set_color_a", "get_color_a");
	ClassDB::bind_method(D_METHOD("set_color_b", "v"), &VoxelMaterialDef::set_color_b);
	ClassDB::bind_method(D_METHOD("get_color_b"), &VoxelMaterialDef::get_color_b);
	ADD_PROPERTY(PropertyInfo(Variant::COLOR, "color_b"), "set_color_b", "get_color_b");
	ClassDB::bind_method(D_METHOD("set_pattern_scale", "v"), &VoxelMaterialDef::set_pattern_scale);
	ClassDB::bind_method(D_METHOD("get_pattern_scale"), &VoxelMaterialDef::get_pattern_scale);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "pattern_scale"), "set_pattern_scale", "get_pattern_scale");
	ClassDB::bind_method(D_METHOD("set_roughness", "v"), &VoxelMaterialDef::set_roughness);
	ClassDB::bind_method(D_METHOD("get_roughness"), &VoxelMaterialDef::get_roughness);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "roughness"), "set_roughness", "get_roughness");
	ClassDB::bind_method(D_METHOD("set_metallic", "v"), &VoxelMaterialDef::set_metallic);
	ClassDB::bind_method(D_METHOD("get_metallic"), &VoxelMaterialDef::get_metallic);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "metallic"), "set_metallic", "get_metallic");
	ClassDB::bind_method(D_METHOD("set_emission", "v"), &VoxelMaterialDef::set_emission);
	ClassDB::bind_method(D_METHOD("get_emission"), &VoxelMaterialDef::get_emission);
	ADD_PROPERTY(PropertyInfo(Variant::FLOAT, "emission"), "set_emission", "get_emission");
	ClassDB::bind_method(D_METHOD("set_liquid", "v"), &VoxelMaterialDef::set_liquid);
	ClassDB::bind_method(D_METHOD("get_liquid"), &VoxelMaterialDef::get_liquid);
	ADD_PROPERTY(PropertyInfo(Variant::BOOL, "liquid"), "set_liquid", "get_liquid");
	ClassDB::bind_method(D_METHOD("set_hardness", "v"), &VoxelMaterialDef::set_hardness);
	ClassDB::bind_method(D_METHOD("get_hardness"), &VoxelMaterialDef::get_hardness);
	ADD_PROPERTY(PropertyInfo(Variant::INT, "hardness"), "set_hardness", "get_hardness");
	ClassDB::bind_method(D_METHOD("set_inner_material", "v"), &VoxelMaterialDef::set_inner_material);
	ClassDB::bind_method(D_METHOD("get_inner_material"), &VoxelMaterialDef::get_inner_material);
	ADD_PROPERTY(PropertyInfo(Variant::INT, "inner_material", PROPERTY_HINT_RANGE, "-1,255"), "set_inner_material", "get_inner_material");
	ClassDB::bind_method(D_METHOD("set_albedo", "v"), &VoxelMaterialDef::set_albedo);
	ClassDB::bind_method(D_METHOD("get_albedo"), &VoxelMaterialDef::get_albedo);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "albedo", PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_albedo", "get_albedo");
	ClassDB::bind_method(D_METHOD("set_normal", "v"), &VoxelMaterialDef::set_normal);
	ClassDB::bind_method(D_METHOD("get_normal"), &VoxelMaterialDef::get_normal);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "normal", PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_normal", "get_normal");
	ClassDB::bind_method(D_METHOD("set_roughness_map", "v"), &VoxelMaterialDef::set_roughness_map);
	ClassDB::bind_method(D_METHOD("get_roughness_map"), &VoxelMaterialDef::get_roughness_map);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "roughness_map", PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_roughness_map", "get_roughness_map");
	ClassDB::bind_method(D_METHOD("set_ao_map", "v"), &VoxelMaterialDef::set_ao_map);
	ClassDB::bind_method(D_METHOD("get_ao_map"), &VoxelMaterialDef::get_ao_map);
	ADD_PROPERTY(PropertyInfo(Variant::OBJECT, "ao_map", PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_ao_map", "get_ao_map");
#define PHYS_PROP(type, name) \
	ClassDB::bind_method(D_METHOD("set_" #name, "v"), &VoxelMaterialDef::set_##name); \
	ClassDB::bind_method(D_METHOD("get_" #name), &VoxelMaterialDef::get_##name); \
	ADD_PROPERTY(PropertyInfo(type, #name), "set_" #name, "get_" #name);
	PHYS_PROP(Variant::FLOAT, density)
	PHYS_PROP(Variant::FLOAT, friction)
	PHYS_PROP(Variant::FLOAT, bounce)
	PHYS_PROP(Variant::FLOAT, shatter_impulse)
	PHYS_PROP(Variant::FLOAT, shatter_radius)
	PHYS_PROP(Variant::FLOAT, explosion_radius)
	PHYS_PROP(Variant::INT, explosion_power)
	PHYS_PROP(Variant::FLOAT, frozen_shatter_impulse)
	PHYS_PROP(Variant::FLOAT, soak)
#undef PHYS_PROP
#define CHEM_PROP(type, name) \
	ClassDB::bind_method(D_METHOD("set_chem_" #name, "v"), &VoxelMaterialDef::set_##name); \
	ClassDB::bind_method(D_METHOD("get_chem_" #name), &VoxelMaterialDef::get_##name); \
	ADD_PROPERTY(PropertyInfo(type, "chem_" #name), "set_chem_" #name, "get_chem_" #name);
	ADD_GROUP("Chemistry", "chem_");
	CHEM_PROP(Variant::FLOAT, heat_capacity)
	CHEM_PROP(Variant::FLOAT, thermal_conductivity)
	CHEM_PROP(Variant::FLOAT, electrical_resistivity)
	CHEM_PROP(Variant::BOOL, rest_temperature_enabled)
	CHEM_PROP(Variant::FLOAT, rest_temperature)
	CHEM_PROP(Variant::BOOL, ignition_temperature_enabled)
	CHEM_PROP(Variant::FLOAT, ignition_temperature)
	CHEM_PROP(Variant::FLOAT, burn_duration)
	CHEM_PROP(Variant::FLOAT, burn_temperature)
	CHEM_PROP(Variant::FLOAT, fire_spread)
	CHEM_PROP(Variant::INT, burnt_material)
	CHEM_PROP(Variant::BOOL, melt_temperature_enabled)
	CHEM_PROP(Variant::FLOAT, melt_temperature)
	CHEM_PROP(Variant::INT, melted_material)
	CHEM_PROP(Variant::BOOL, freeze_temperature_enabled)
	CHEM_PROP(Variant::FLOAT, freeze_temperature)
	CHEM_PROP(Variant::INT, frozen_material)
	CHEM_PROP(Variant::INT, frosted_material)
	CHEM_PROP(Variant::BOOL, frosted_needs_wet)
	CHEM_PROP(Variant::INT, soaked_material)
	CHEM_PROP(Variant::INT, dried_material)
	CHEM_PROP(Variant::INT, refined_material)
	CHEM_PROP(Variant::FLOAT, shock_delta)
	CHEM_PROP(Variant::BOOL, oily)
#undef CHEM_PROP
}

void VoxelMaterialSet::set_materials(const TypedArray<VoxelMaterialDef> &p_materials) {
	for (int i = 0; i < materials.size(); i++) {
		Ref<VoxelMaterialDef> old = materials[i];
		if (old.is_valid()) old->disconnect("changed", callable_mp(this, &VoxelMaterialSet::_def_changed));
	}
	materials = p_materials;
	for (int i = 0; i < materials.size(); i++) {
		Ref<VoxelMaterialDef> def = materials[i];
		if (def.is_valid()) def->connect("changed", callable_mp(this, &VoxelMaterialSet::_def_changed));
	}
	emit_changed();
}

void VoxelMaterialSet::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_materials", "v"), &VoxelMaterialSet::set_materials);
	ClassDB::bind_method(D_METHOD("get_materials"), &VoxelMaterialSet::get_materials);
	ADD_PROPERTY(PropertyInfo(Variant::ARRAY, "materials", PROPERTY_HINT_TYPE_STRING, "24/17:VoxelMaterialDef"), "set_materials", "get_materials");
}
