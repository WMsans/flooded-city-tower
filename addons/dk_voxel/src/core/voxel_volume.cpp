#include "voxel_volume.h"

#include <algorithm>
#include <atomic>
#include <cstring>
#include <mutex>
#include <thread>

namespace dkv {

// One 16^3-cell chunk: 2^3 blocks of 8^3 voxels, each either one uniform voxel or 512 of them.
struct Volume::Chunk {
	std::unique_ptr<Block> b[8]; // null = uniform block
	Voxel uniform[8];
	uint64_t stamp = 0;
	uint16_t water_cells = 0; // voxels with has_liquid_bit(v)
	bool modified = false; // edited since it was generated or loaded
	void track_water(Voxel old_v, Voxel new_v) {
		const int dw = (int)has_liquid_bit(new_v) - (int)has_liquid_bit(old_v);
		if (dw) water_cells = (uint16_t)(water_cells + dw);
	}
};

Volume::Volume(float cell_size) : cell(cell_size), bounded(false), bmin{0, 0, 0}, bmax{0, 0, 0} {
	for (int i = 0; i < 256; i++) inner[i] = (uint8_t)i;
}

Volume::Volume(int chunks_x, int chunks_y, int chunks_z, float cell_size) :
		cell(cell_size), bounded(true), bmin{0, 0, 0}, bmax{chunks_x, chunks_y, chunks_z} {
	for (int i = 0; i < 256; i++) inner[i] = (uint8_t)i;
	for (int z = 0; z < chunks_z; z++)
		for (int y = 0; y < chunks_y; y++)
			for (int x = 0; x < chunks_x; x++) {
				auto c = std::make_unique<Chunk>();
				c->stamp = ++next_stamp_;
				chunks.emplace(ChunkKey(x, y, z), std::move(c));
			}
}

Volume::~Volume() = default;

bool Volume::in_bounds(int cx, int cy, int cz) const {
	return !bounded || (cx >= bmin[0] && cx < bmax[0] && cy >= bmin[1] && cy < bmax[1] && cz >= bmin[2] && cz < bmax[2]);
}

bool Volume::in_world(int x, int y, int z) const {
	return !bounded || ((unsigned)(x - 1 - bmin[0] * CHUNK) < (unsigned)((bmax[0] - bmin[0]) * CHUNK - 1) &&
			(unsigned)(y - 1 - bmin[1] * CHUNK) < (unsigned)((bmax[1] - bmin[1]) * CHUNK - 1) &&
			(unsigned)(z - 1 - bmin[2] * CHUNK) < (unsigned)((bmax[2] - bmin[2]) * CHUNK - 1));
}

Volume::Chunk *Volume::chunk_at(int cx, int cy, int cz) {
	auto it = chunks.find(ChunkKey(cx, cy, cz));
	return it == chunks.end() ? nullptr : it->second.get();
}

const Volume::Chunk *Volume::chunk_at(int cx, int cy, int cz) const {
	auto it = chunks.find(ChunkKey(cx, cy, cz));
	return it == chunks.end() ? nullptr : it->second.get();
}

const Block *Volume::block_at(int bx, int by, int bz, Voxel &uniform) const {
	const Chunk *c = chunk_at(bx >> 1, by >> 1, bz >> 1);
	if (!c) {
		uniform = {};
		return nullptr;
	}
	int bi = ((bz & 1) << 2) | ((by & 1) << 1) | (bx & 1);
	uniform = c->uniform[bi];
	return c->b[bi].get();
}

bool Volume::has_chunk(int cx, int cy, int cz) const {
	std::shared_lock lk(mtx);
	return chunks.find(ChunkKey(cx, cy, cz)) != chunks.end();
}

uint64_t Volume::chunk_stamp(int cx, int cy, int cz) const {
	std::shared_lock lk(mtx);
	const Chunk *c = chunk_at(cx, cy, cz);
	return c ? c->stamp : 0;
}

bool Volume::neighbors_ready(int cx, int cy, int cz) const {
	std::shared_lock lk(mtx);
	for (int dz = -1; dz <= 1; dz++)
		for (int dy = -1; dy <= 1; dy++)
			for (int dx = -1; dx <= 1; dx++) {
				int x = cx + dx, y = cy + dy, z = cz + dz;
				if (!in_bounds(x, y, z)) continue; // outside the bounds reads as air, so it is ready
				if (chunks.find(ChunkKey(x, y, z)) == chunks.end()) return false;
			}
	return true;
}

std::vector<ChunkKey> Volume::loaded_chunks() const {
	std::shared_lock lk(mtx);
	std::vector<ChunkKey> out;
	out.reserve(chunks.size());
	for (const auto &kv : chunks) out.push_back(kv.first);
	return out;
}

std::vector<ChunkKey> Volume::water_chunks() const {
	if (water_id < 0) return {};
	std::shared_lock lk(mtx);
	std::vector<ChunkKey> out;
	for (const auto &kv : chunks)
		if (kv.second->water_cells > 0) out.push_back(kv.first);
	return out;
}

size_t Volume::chunk_count() const {
	std::shared_lock lk(mtx);
	return chunks.size();
}

// Block order as in block_at(): x, then y, then z. The node compresses the result.
std::vector<uint8_t> Volume::serialize_chunk(int cx, int cy, int cz) const {
	std::shared_lock lk(mtx);
	const Chunk *c = chunk_at(cx, cy, cz);
	if (!c) return {};
	std::vector<uint8_t> out;
	out.reserve(9 + 8 * (1024 + 512 * 9));
	out.push_back(1); // format
	for (int bi = 0; bi < 8; bi++) {
		const Block *p = c->b[bi].get();
		out.push_back(p ? (p->hermite ? 2 : 1) : 0);
		if (!p) {
			out.push_back(c->uniform[bi].d);
			out.push_back(c->uniform[bi].m);
			continue;
		}
		const uint8_t *v = reinterpret_cast<const uint8_t *>(p->v);
		out.insert(out.end(), v, v + sizeof(Block::v));
		if (p->hermite) {
			const uint8_t *h = p->hermite.get();
			out.insert(out.end(), h, h + 512 * 9);
		}
	}
	return out;
}

bool Volume::deserialize_chunk(int cx, int cy, int cz, const uint8_t *data, size_t size) {
	if (!in_bounds(cx, cy, cz) || !data) return false;
	size_t at = 0;
	if (size < 9 || data[at++] != 1) return false; // 1 byte format + 8 kinds
	auto c = std::make_unique<Chunk>();
	for (int bi = 0; bi < 8; bi++) {
		const uint8_t kind = data[at++];
		if (kind > 2) return false;
		if (kind == 0) {
			if (size - at < 2) return false;
			c->uniform[bi] = {data[at], data[at + 1]};
			if (has_liquid_bit(c->uniform[bi])) c->water_cells += 512;
			at += 2;
			continue;
		}
		if (size - at < sizeof(Block::v)) return false;
		auto p = std::make_unique<Block>();
		memcpy(p->v, data + at, sizeof(Block::v));
		at += sizeof(Block::v);
		for (int i = 0; i < 512; i++)
			if (has_liquid_bit(p->v[i])) c->water_cells++;
		if (kind == 2) {
			if (size - at < 512 * 9) return false;
			p->hermite.reset(new uint8_t[512 * 9]);
			memcpy(p->hermite.get(), data + at, 512 * 9);
			at += 512 * 9;
		}
		c->b[bi] = std::move(p);
	}
	if (at != size) return false; // trailing bytes: not our layout
	std::unique_lock lk(mtx);
	c->stamp = ++next_stamp_;
	chunks[ChunkKey(cx, cy, cz)] = std::move(c); // replaces; not modified
	return true;
}

void Volume::remove_chunks(const std::vector<ChunkKey> &keys) {
	if (keys.empty()) return;
	std::unique_lock lk(mtx);
	for (const ChunkKey &k : keys) {
		if (chunks.erase(k)) ++next_stamp_;
	}
}

bool Volume::is_modified(int cx, int cy, int cz) const {
	std::shared_lock lk(mtx);
	const Chunk *c = chunk_at(cx, cy, cz);
	return c && c->modified;
}

void Volume::clear_modified(int cx, int cy, int cz) {
	std::unique_lock lk(mtx);
	if (Chunk *c = chunk_at(cx, cy, cz)) c->modified = false;
}

Vec3 Volume::chunk_origin(int cx, int cy, int cz) const {
	return Vec3((float)cx * CHUNK * cell, (float)cy * CHUNK * cell, (float)cz * CHUNK * cell);
}

void Volume::fill_chunk(int cx, int cy, int cz, const Generator *g) {
	std::unique_ptr<Chunk> c = std::make_unique<Chunk>();
	if (g) {
		const int base[3] = {cx * CHUNK, cy * CHUNK, cz * CHUNK};
		for (int bi = 0; bi < 8; bi++) { // block order: x, then y, then z, as in block_at()
			const int origin[3] = {base[0] + (bi & 1) * BLOCK, base[1] + ((bi >> 1) & 1) * BLOCK, base[2] + ((bi >> 2) & 1) * BLOCK};
			Voxel tmp[512];
			g->generate_block(origin, cell, tmp);
			bool same = true;
			for (int i = 1; i < 512 && same; i++) same = tmp[i].d == tmp[0].d && (tmp[i].m == tmp[0].m || (tmp[0].d == 0 && !((tmp[i].m | tmp[0].m) & LIQUID_BIT))); // air's material is free, its water is not
			if (same) {
				c->uniform[bi] = tmp[0];
				if (has_liquid_bit(tmp[0])) c->water_cells += 512;
			} else {
				c->b[bi] = std::make_unique<Block>();
				memcpy(c->b[bi]->v, tmp, sizeof(tmp));
				for (int i = 0; i < 512; i++)
					if (has_liquid_bit(tmp[i])) c->water_cells++;
			}
		}
	}
	std::unique_lock lk(mtx);
	c->stamp = ++next_stamp_;
	chunks[ChunkKey(cx, cy, cz)] = std::move(c); // replaces an existing chunk
}

void Volume::fill_all(const Generator *g, int threads) {
	const int nx = bmax[0] - bmin[0], ny = bmax[1] - bmin[1], nz = bmax[2] - bmin[2];
	const int total = nx * ny * nz;
	std::atomic<int> next{0};
	auto work = [&]() {
		for (int i; (i = next.fetch_add(1)) < total;) {
			int x = bmin[0] + i % nx, y = bmin[1] + (i / nx) % ny, z = bmin[2] + i / (nx * ny);
			fill_chunk(x, y, z, g);
		}
	};
	std::vector<std::thread> pool;
	for (int i = 1; i < threads; i++) pool.emplace_back(work);
	work();
	for (auto &t : pool) t.join();
}

Voxel *Volume::writable(int x, int y, int z, Chunk **chunk_out) {
	if (bounded && ((unsigned)(x - bmin[0] * CHUNK) >= (unsigned)((bmax[0] - bmin[0]) * CHUNK) ||
			   (unsigned)(y - bmin[1] * CHUNK) >= (unsigned)((bmax[1] - bmin[1]) * CHUNK) ||
			   (unsigned)(z - bmin[2] * CHUNK) >= (unsigned)((bmax[2] - bmin[2]) * CHUNK)))
		return nullptr;
	Chunk *c = chunk_at(x >> 4, y >> 4, z >> 4);
	if (!c) return nullptr; // never creates a chunk
	int bi = (((z >> 3) & 1) << 2) | (((y >> 3) & 1) << 1) | ((x >> 3) & 1);
	if (!c->b[bi]) {
		c->b[bi] = std::make_unique<Block>();
		std::fill_n(c->b[bi]->v, 512, c->uniform[bi]);
	}
	c->modified = true;
	c->stamp = ++next_stamp_;
	if (chunk_out) *chunk_out = c;
	return &c->b[bi]->v[vidx(x, y, z)];
}

uint8_t *Volume::hermite_at(int x, int y, int z, bool create) {
	Chunk *c = chunk_at(x >> 4, y >> 4, z >> 4);
	if (!c) return nullptr;
	int bi = (((z >> 3) & 1) << 2) | (((y >> 3) & 1) << 1) | ((x >> 3) & 1);
	Block *p = c->b[bi].get();
	if (!p) {
		if (!create) return nullptr;
		writable(x, y, z);
		p = c->b[bi].get();
	}
	if (!p->hermite) {
		if (!create) return nullptr;
		p->hermite.reset(new uint8_t[512 * 9]());
	}
	return p->hermite.get() + vidx(x, y, z) * 9;
}

Voxel Volume::get(int x, int y, int z) const {
	std::shared_lock lk(mtx);
	return get_unlocked(x, y, z);
}

Voxel Volume::get_unlocked(int x, int y, int z) const {
	if (!in_world(x, y, z)) return {};
	const Chunk *c = chunk_at(x >> 4, y >> 4, z >> 4);
	if (!c) return {};
	int bi = (((z >> 3) & 1) << 2) | (((y >> 3) & 1) << 1) | ((x >> 3) & 1);
	const Block *p = c->b[bi].get();
	return p ? p->v[vidx(x, y, z)] : c->uniform[bi];
}

bool Volume::copy_chunk(int cx, int cy, int cz, Voxel out[CHUNK * CHUNK * CHUNK]) const {
	std::shared_lock lk(mtx);
	const Chunk *c = chunk_at(cx, cy, cz);
	if (!c) return false;
	for (int bi = 0; bi < 8; bi++) {
		const Block *b = c->b[bi].get();
		const int ox = (bi & 1) * BLOCK, oy = ((bi >> 1) & 1) * BLOCK, oz = (bi >> 2) * BLOCK;
		for (int z = 0; z < BLOCK; z++)
			for (int y = 0; y < BLOCK; y++)
				for (int x = 0; x < BLOCK; x++) {
					const int X = ox + x, Y = oy + y, Z = oz + z;
					out[X + CHUNK * (Y + CHUNK * Z)] = b ? b->v[vidx(x, y, z)] : c->uniform[bi];
				}
	}
	return true;
}

void Volume::copy_shifted_from(const Volume &src, const int shift[3]) {
	if (&src == this || !bounded || !src.bounded) return;
	std::shared_lock src_lk(src.mtx);
	std::unique_lock dst_lk(mtx);
	for (const auto &kv : src.chunks) {
		const ChunkKey &ck = kv.first;
		const Chunk &sc = *kv.second;
		for (int bi = 0; bi < 8; bi++) {
			const Block *b = sc.b[bi].get();
			const Voxel u = sc.uniform[bi];
			if (!b && u == Voxel{}) continue;
			const int bx = ck.x * CHUNK + (bi & 1) * BLOCK;
			const int by = ck.y * CHUNK + ((bi >> 1) & 1) * BLOCK;
			const int bz = ck.z * CHUNK + (bi >> 2) * BLOCK;
			for (int vz = 0; vz < BLOCK; vz++)
				for (int vy = 0; vy < BLOCK; vy++)
					for (int vx = 0; vx < BLOCK; vx++) {
						const int sx = bx + vx, sy = by + vy, sz = bz + vz;
						if (!src.in_world(sx, sy, sz)) continue;
						const Voxel v = b ? b->v[vidx(vx, vy, vz)] : u;
						const uint8_t *sh = (b && b->hermite) ? (b->hermite.get() + vidx(vx, vy, vz) * 9) : nullptr;
						const bool has_h = sh && (sh[0] || sh[3] || sh[6]);
						if (v == Voxel{} && !has_h) continue;
						const int dx = sx + shift[0], dy = sy + shift[1], dz = sz + shift[2];
						if (!(v == Voxel{})) {
							Chunk *ch = nullptr;
							if (Voxel *dst = writable(dx, dy, dz, &ch)) {
								ch->track_water(*dst, v);
								*dst = v;
							}
						}
						if (has_h) {
							if (uint8_t *dh = hermite_at(dx, dy, dz, true)) memcpy(dh, sh, 9);
						}
					}
		}
	}
}

void Volume::take_bounded(Volume &src) {
	if (&src == this || !bounded || !src.bounded) return;
	std::unique_lock dst_lk(mtx, std::defer_lock);
	std::unique_lock src_lk(src.mtx, std::defer_lock);
	std::lock(dst_lk, src_lk);
	chunks = std::move(src.chunks);
	for (int a = 0; a < 3; a++) {
		bmin[a] = src.bmin[a];
		bmax[a] = src.bmax[a];
	}
	for (auto &kv : chunks) kv.second->stamp = ++next_stamp_;
}

// ---------------------------------------------------------------------------------------------
// Editing
// ---------------------------------------------------------------------------------------------

EditResult Volume::edit(Shape shape, Mode mode, Vec3 c, Vec3 half, const float B[9], uint8_t material, int power, float strength, bool sharp, const SdfGrid *grid) {
	EditResult res;
	if (shape == MESH && !grid) return res;
	auto sdf = [&](Vec3 w) -> float { // world units, < 0 inside
		if (shape == MESH) return grid->sample(w);
		return shape_sdf(shape, w, c, half, B);
	};
	float R = shape == SPHERE ? half.x : shape == CYLINDER ? std::sqrt(half.x * half.x + half.y * half.y) : half.len();
	int lo[3], hi[3];
	for (int i = 0; i < 3; i++) {
		const float r = shape == MESH ? half[i] : R; // the grid is axis-aligned
		lo[i] = (int)std::floor((c[i] - r) / cell) - 2;
		hi[i] = (int)std::ceil((c[i] + r) / cell) + 2;
		if (bounded) { // a bounded world is closed: never write into the air outside it
			lo[i] = std::max(lo[i], bmin[i] * CHUNK + 1);
			hi[i] = std::min(hi[i], bmax[i] * CHUNK - 2);
		}
		if (lo[i] > hi[i]) return res;
	}
	const int w = hi[0] - lo[0] + 1, h = hi[1] - lo[1] + 1, dpt = hi[2] - lo[2] + 1;
	std::vector<uint8_t> chg((size_t)w * h * dpt, 0), old;
	auto ri = [&](int x, int y, int z) { return ((size_t)(z - lo[2]) * h + (y - lo[1])) * w + (x - lo[0]); };
	auto in_region = [&](int x, int y, int z) { return x >= lo[0] && x <= hi[0] && y >= lo[1] && y <= hi[1] && z >= lo[2] && z <= hi[2]; };

	std::unique_lock lk(mtx);
	if (mode == SMOOTH) {
		old.resize(chg.size());
		for (int z = lo[2]; z <= hi[2]; z++)
			for (int y = lo[1]; y <= hi[1]; y++)
				for (int x = lo[0]; x <= hi[0]; x++) old[ri(x, y, z)] = get_unlocked(x, y, z).d;
	}
	// An erase repaints solid voxels up to 2 cells out, not just the 1-cell density band: a surface cell's far
	// corners sit up to sqrt(3) cells from the cut, and an unpainted corner bleeds the outer material onto it.
	const float reach = mode == ERASE && expose_inner ? 2.0f : 1.0f;
	std::vector<std::array<int, 3>> paint;
	int cl[3] = {INT32_MAX, INT32_MAX, INT32_MAX}, ch[3] = {INT32_MIN, INT32_MIN, INT32_MIN}; // voxels actually written
	bool dug = false; // the shape itself wrote something: a drain alone repaints nothing
	bool have_rbox = false;
	auto grow = [&](int x, int y, int z) {
		const int v[3] = {x, y, z};
		for (int i = 0; i < 3; i++) {
			cl[i] = std::min(cl[i], v[i]);
			ch[i] = std::max(ch[i], v[i]);
		}
	};
	auto old_d = [&](int x, int y, int z) -> float { return in_region(x, y, z) ? old[ri(x, y, z)] : get_unlocked(x, y, z).d; };
	for (int z = lo[2]; z <= hi[2]; z++)
		for (int y = lo[1]; y <= hi[1]; y++)
			for (int x = lo[0]; x <= hi[0]; x++) {
				float sd = sdf(Vec3(x * cell, y * cell, z * cell)) / cell;
				if (sd > reach) continue;
				Voxel v = get_unlocked(x, y, z), nv = v;
				uint8_t sh = sdf_to_density(sd);
				if (mode == ERASE && sd < 0 && has_liquid_bit(v)) { // an erase drains whatever it covers, hard ground or not
					Chunk *ch_ptr = nullptr;
					Voxel *dst = writable(x, y, z, &ch_ptr);
					if (!dst) continue; // endless: the chunk is not loaded
					dst->m &= 0x7F; // no chg mark and nothing in `removed`: density and Hermite data are untouched
					ch_ptr->track_water(v, *dst);
					v = nv = *dst;
					grow(x, y, z);
					res.changed = true;
				}
				if (mode == BUILD) {
					if (water_id >= 0 && material == water_id) { // fills air under the shape; terrain is not touched
						if (sd < 0 && v.d < 128 && !(v.m & LIQUID_BIT)) nv.m |= LIQUID_BIT;
					} else if (sh > v.d) {
						nv = {sh, v.d >= 128 ? v.m : shape == MESH ? grid->material_at(Vec3(x * cell, y * cell, z * cell), material) : material};
						if (has_liquid_bit(v) && nv.d < 128) nv.m |= LIQUID_BIT; // still air: the water stays
					}
				} else if (hardness[mat_of(v)] > power) {
					continue;
				} else if (mode == ERASE) {
					if (255 - sh < v.d) {
						nv.d = 255 - sh;
						if (expose_inner) nv.m = inner[mat_of(v)] | (v.m & LIQUID_BIT);
					} else if (expose_inner && v.d > 0 && inner[mat_of(v)] != mat_of(v)) {
						paint.push_back({x, y, z}); // solid near the cut: repainted below if the dig removed anything
						continue;
					}
				} else if (sd < 0) {
					float avg = (old_d(x, y, z) + old_d(x - 1, y, z) + old_d(x + 1, y, z) + old_d(x, y - 1, z) + old_d(x, y + 1, z) + old_d(x, y, z - 1) + old_d(x, y, z + 1)) / 7.0f;
					nv.d = to_u8(v.d + (avg - v.d) * std::clamp(strength * std::min(-sd * 0.5f, 1.0f), 0.0f, 1.0f));
					if (nv.d >= 128) nv.m &= 0x7F; // smoothed into solid: no water inside rock
				}
				if (nv == v) continue;
				Chunk *ch_ptr = nullptr;
				Voxel *dst = writable(x, y, z, &ch_ptr);
				if (!dst) continue; // endless: the chunk is not loaded
				if (nv.d < v.d) res.removed[mat_of(v)] += (v.d - nv.d) / 255.0f;
				if ((v.d >= 128 && nv.d < 128) || (mode == BUILD && nv.d >= 128)) {
					const int rp[3] = {x, y, z};
					for (int i = 0; i < 3; i++) {
						res.rmin[i] = have_rbox ? std::min(res.rmin[i], rp[i]) : rp[i];
						res.rmax[i] = have_rbox ? std::max(res.rmax[i], rp[i]) : rp[i];
					}
					have_rbox = true;
					if (v.d >= 128 && nv.d < 128) res.solid_removed = true;
				}
				*dst = nv;
				ch_ptr->track_water(v, nv);
				if (mode == BUILD && water_id >= 0 && material == water_id) { // water fill: density and Hermite data are as they were
					grow(x, y, z);
					res.changed = true;
					continue;
				}
				chg[ri(x, y, z)] = 1;
				grow(x, y, z);
				res.changed = dug = true;
			}
	if (!res.changed) return res;
	if (dug) // no chg mark on the repaint: density is unchanged, so its Hermite edges stay valid
		for (const auto &p : paint)
			if (Voxel *dst = writable(p[0], p[1], p[2])) {
				dst->m = inner[mat_of(*dst)] | (dst->m & LIQUID_BIT);
				grow(p[0], p[1], p[2]);
			}

	// Hermite data. Sharp edits store the exact crossing and analytic normal of every edge the shape now
	// defines; everything else that was touched is erased so it falls back to the density field.
	for (int z = lo[2]; z <= hi[2]; z++)
		for (int y = lo[1]; y <= hi[1]; y++)
			for (int x = lo[0]; x <= hi[0]; x++)
				for (int a = 0; a < 3; a++) {
					int e[3] = {x, y, z};
					e[a]++;
					if (!(chg[ri(x, y, z)] || (in_region(e[0], e[1], e[2]) && chg[ri(e[0], e[1], e[2])]))) continue;
					uint8_t *hd = hermite_at(x, y, z, false);
					bool fa = get_unlocked(x, y, z).d >= 128, fb = get_unlocked(e[0], e[1], e[2]).d >= 128;
					Vec3 pa(x * cell, y * cell, z * cell), pb(e[0] * cell, e[1] * cell, e[2] * cell);
					float sa = 0, sb = 0;
					bool ok = sharp && mode != SMOOTH && fa != fb;
					if (ok) { // the shape must be what puts the surface on this edge
						sa = sdf(pa); sb = sdf(pb);
						ok = (mode == BUILD ? sa < 0 : sa >= 0) == fa && (mode == BUILD ? sb < 0 : sb >= 0) == fb;
					}
					if (!ok) {
						if (hd) hd[a * 3] = 0;
						continue;
					}
					float t0 = 0, t1 = 1;
					for (int it = 0; it < 9; it++) { // bisect the analytic surface along the edge
						float tm = (t0 + t1) * 0.5f;
						((sdf(pa + (pb - pa) * tm) < 0) == (sa < 0) ? t0 : t1) = tm;
					}
					float t = (t0 + t1) * 0.5f, eps = cell * 0.02f;
					Vec3 p = pa + (pb - pa) * t;
					Vec3 n = Vec3(sdf(p + Vec3(eps, 0, 0)) - sdf(p - Vec3(eps, 0, 0)), sdf(p + Vec3(0, eps, 0)) - sdf(p - Vec3(0, eps, 0)), sdf(p + Vec3(0, 0, eps)) - sdf(p - Vec3(0, 0, eps))).norm();
					if (mode == ERASE) n = n * -1.0f;
					hd = hermite_at(x, y, z, true);
					if (!hd) continue;
					hd += a * 3;
					hd[0] = (uint8_t)((1 + (int)std::lround(t * 126)) << 1 | (n.z < 0));
					hd[1] = (uint8_t)(int8_t)std::lround(n.x * 127);
					hd[2] = (uint8_t)(int8_t)std::lround(n.y * 127);
				}
	// A chunk's terrain reads samples [16c - 2, 16c + 17], its water [16c - MESH_PAD, 16c + 15 + MESH_PAD], and a
	// written voxel's Hermite edges belong to the cell before it too. Only chunks that read a voxel the edit wrote
	// are remeshed: the scan box above is 2 cells bigger than the shape on every side, and remeshing from it would
	// rebuild 2x2x2 chunks (and their collision) for most digs.
	const int pad = water_id >= 0 ? MESH_PAD : 2;
	for (int i = 0; i < 3; i++) {
		res.cmin[i] = floordiv(cl[i] - 2 - pad, CHUNK);
		res.cmax[i] = floordiv(ch[i] + pad, CHUNK);
		if (bounded) {
			res.cmin[i] = std::max(res.cmin[i], bmin[i]);
			res.cmax[i] = std::min(res.cmax[i], bmax[i] - 1);
		}
	}
	return res;
}

EditResult Volume::apply_cells(const std::vector<chem::CellChange> &changes, std::vector<std::array<int, 3>> *solid_removed_cells) {
	EditResult res;
	if (changes.empty()) return res;
	int cl[3] = {INT32_MAX, INT32_MAX, INT32_MAX}, ch[3] = {INT32_MIN, INT32_MIN, INT32_MIN};
	std::unique_lock lk(mtx);
	for (const chem::CellChange &c : changes) {
		const Voxel v = get_unlocked(c.x, c.y, c.z);
		const bool water = is_water(v);
		if (water ? c.from != water_id : v.d < 128 || mat_of(v) != c.from) continue; // stale: a dig or a build got here first
		const bool to_water = water_id >= 0 && c.to == water_id;
		if (water && to_water) continue;
		Chunk *ch_ptr = nullptr;
		Voxel *dst = writable(c.x, c.y, c.z, &ch_ptr); // marks the chunk modified
		if (!dst) continue; // endless: the chunk is not loaded
		const bool removed = c.to == chem::REMOVE;
		bool moved = true; // the density changed, so the surface moved
		if (water) { // freezing fills the voxel; a removal drains it (density and Hermite data untouched)
			if (removed) {
				dst->m = mat_of(v);
				moved = false;
			} else {
				*dst = {255, (uint8_t)c.to};
			}
		} else if (to_water) { // melting leaves water standing where the solid was; no debris
			*dst = {0, (uint8_t)(LIQUID_BIT | mat_of(v))};
		} else if (removed) {
			res.removed[mat_of(v)] += v.d / 255.0f;
			dst->d = 0;
		} else {
			dst->m = (uint8_t)c.to;
			moved = false;
		}
		if (v.d >= 128 && dst->d < 128) {
			const int rp[3] = {c.x, c.y, c.z};
			for (int i = 0; i < 3; i++) {
				res.rmin[i] = res.solid_removed ? std::min(res.rmin[i], rp[i]) : rp[i];
				res.rmax[i] = res.solid_removed ? std::max(res.rmax[i], rp[i]) : rp[i];
			}
			res.solid_removed = true;
			if (solid_removed_cells) solid_removed_cells->push_back({c.x, c.y, c.z});
		}
		ch_ptr->track_water(v, *dst);
		const int p[3] = {c.x, c.y, c.z};
		for (int i = 0; i < 3; i++) {
			cl[i] = std::min(cl[i], p[i]);
			ch[i] = std::max(ch[i], p[i]);
		}
		// A material-only change keeps the density field, so the surface's Hermite edges stay exact, as edit()'s
		// paint path does. Removal, freezing and melting move the surface and must clear them.
		if (moved)
			for (int a = 0; a < 3; a++) // the six edges of this voxel: the ones it starts, and the ones before it
				for (int back = 0; back < 2; back++) {
					int e[3] = {c.x, c.y, c.z};
					e[a] -= back;
					if (uint8_t *hd = hermite_at(e[0], e[1], e[2], false)) hd[a * 3] = 0;
				}
		res.changed = true;
	}
	if (!res.changed) return res;
	const int pad = water_id >= 0 ? MESH_PAD : 2;
	for (int i = 0; i < 3; i++) { // as edit(): a written voxel moves the mesh of the chunks that read it
		res.cmin[i] = floordiv(cl[i] - 2 - pad, CHUNK);
		res.cmax[i] = floordiv(ch[i] + pad, CHUNK);
		if (bounded) {
			res.cmin[i] = std::max(res.cmin[i], bmin[i]);
			res.cmax[i] = std::min(res.cmax[i], bmax[i] - 1);
		}
	}
	return res;
}

EditResult Volume::erase_cells(const std::vector<std::array<int, 3>> &cells) {
	EditResult res;
	if (cells.empty()) return res;
	int cl[3] = {INT32_MAX, INT32_MAX, INT32_MAX}, ch[3] = {INT32_MIN, INT32_MIN, INT32_MIN};
	std::unique_lock lk(mtx);
	for (const auto &p : cells) {
		if (!in_world(p[0], p[1], p[2])) continue;
		Chunk *ch_ptr = nullptr;
		Voxel *dst = writable(p[0], p[1], p[2], &ch_ptr);
		if (!dst) continue;
		const Voxel old = *dst;
		if (old.d == 0) continue;
		if (old.d >= 128) res.solid_removed = true;
		res.removed[mat_of(old)] += old.d / 255.0f;
		dst->d = 0;
		ch_ptr->track_water(old, *dst);
		for (int i = 0; i < 3; i++) {
			cl[i] = std::min(cl[i], p[i]);
			ch[i] = std::max(ch[i], p[i]);
		}
		for (int a = 0; a < 3; a++)
			for (int back = 0; back < 2; back++) {
				int e[3] = {p[0], p[1], p[2]};
				e[a] -= back;
				if (uint8_t *hd = hermite_at(e[0], e[1], e[2], false)) hd[a * 3] = 0;
			}
		res.changed = true;
	}
	if (!res.changed) return res;
	const int pad = water_id >= 0 ? MESH_PAD : 2;
	for (int i = 0; i < 3; i++) {
		res.cmin[i] = floordiv(cl[i] - 2 - pad, CHUNK);
		res.cmax[i] = floordiv(ch[i] + pad, CHUNK);
		if (bounded) {
			res.cmin[i] = std::max(res.cmin[i], bmin[i]);
			res.cmax[i] = std::min(res.cmax[i], bmax[i] - 1);
		}
	}
	return res;
}

EditResult Volume::paint_sphere(Vec3 center, float radius, uint8_t material, float depth) {
	EditResult res;
	if (!(radius > 0.0f) || !std::isfinite(radius) || !(depth > 0.0f) || !std::isfinite(depth) ||
			!std::isfinite(center.x) || !std::isfinite(center.y) || !std::isfinite(center.z))
		return res;
	if (water_id >= 0 && material == water_id) return res;

	int smin[3], smax[3];
	for (int i = 0; i < 3; i++) {
		smin[i] = (int)std::floor((center[i] - radius) / cell);
		smax[i] = (int)std::ceil((center[i] + radius) / cell);
		if (bounded) {
			smin[i] = std::max(smin[i], bmin[i] * CHUNK + 1);
			smax[i] = std::min(smax[i], bmax[i] * CHUNK - 2);
		}
		if (smin[i] > smax[i]) return res;
	}

	std::unique_lock lk(mtx);
	int cmin_loaded[3] = {0, 0, 0}, cmax_loaded[3] = {-1, -1, -1};
	if (!bounded) {
		if (chunks.empty()) return res;
		bool first = true;
		for (const auto &kv : chunks) {
			const int ck[3] = {kv.first.x, kv.first.y, kv.first.z};
			for (int i = 0; i < 3; i++) {
				cmin_loaded[i] = first ? ck[i] : std::min(cmin_loaded[i], ck[i]);
				cmax_loaded[i] = first ? ck[i] : std::max(cmax_loaded[i], ck[i]);
			}
			first = false;
		}
		for (int i = 0; i < 3; i++) {
			smin[i] = std::max(smin[i], cmin_loaded[i] * CHUNK);
			smax[i] = std::min(smax[i], cmax_loaded[i] * CHUNK + CHUNK - 1);
			if (smin[i] > smax[i]) return res;
		}
	}

	const int reach_cells = std::min((int)std::ceil(depth / cell) + 2, 64);
	int lo[3], hi[3];
	for (int i = 0; i < 3; i++) {
		lo[i] = smin[i] - reach_cells;
		hi[i] = smax[i] + reach_cells;
		if (bounded) {
			lo[i] = std::max(lo[i], bmin[i] * CHUNK);
			hi[i] = std::min(hi[i], bmax[i] * CHUNK - 1);
		} else {
			lo[i] = std::max(lo[i], cmin_loaded[i] * CHUNK - 1);
			hi[i] = std::min(hi[i], cmax_loaded[i] * CHUNK + CHUNK);
		}
	}
	const int nx = hi[0] - lo[0] + 1, ny = hi[1] - lo[1] + 1, nz = hi[2] - lo[2] + 1;
	const size_t total = (size_t)nx * (size_t)ny * (size_t)nz;
	auto gi = [&](int x, int y, int z) -> size_t {
		return ((size_t)(z - lo[2]) * (size_t)ny + (size_t)(y - lo[1])) * (size_t)nx + (size_t)(x - lo[0]);
	};
	auto in_box = [&](int x, int y, int z) -> bool {
		return x >= lo[0] && x <= hi[0] && y >= lo[1] && y <= hi[1] && z >= lo[2] && z <= hi[2];
	};

	std::vector<Voxel> vox(total);
	for (int z = lo[2]; z <= hi[2]; z++)
		for (int y = lo[1]; y <= hi[1]; y++)
			for (int x = lo[0]; x <= hi[0]; x++)
				vox[gi(x, y, z)] = get_unlocked(x, y, z);

	static const int N6[6][3] = {{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}};
	std::vector<Vec3> surf(total);
	std::vector<float> dist2(total, 1e30f);
	std::vector<uint8_t> surface_solid(total, 0);

	for (int z = lo[2]; z <= hi[2]; z++)
		for (int y = lo[1]; y <= hi[1]; y++)
			for (int x = lo[0]; x <= hi[0]; x++) {
				const size_t ai = gi(x, y, z);
				const uint8_t da = vox[ai].d;
				if (da < 128) continue;
				const Vec3 pa(x * cell, y * cell, z * cell);
				for (const auto &d : N6) {
					const int bx = x + d[0], by = y + d[1], bz = z + d[2];
					const uint8_t db = in_box(bx, by, bz) ? vox[gi(bx, by, bz)].d : get_unlocked(bx, by, bz).d;
					if (db >= 128) continue;
					surface_solid[ai] = 1;
					const float t = ((float)da - 127.5f) / (float)(da - db);
					const Vec3 cpt((x + d[0] * t) * cell, (y + d[1] * t) * cell, (z + d[2] * t) * cell);
					const float da2 = (pa - cpt).dot(pa - cpt);
					if (da2 < dist2[ai]) {
						dist2[ai] = da2;
						surf[ai] = cpt;
					}
					if (in_box(bx, by, bz)) {
						const size_t bi = gi(bx, by, bz);
						const Vec3 pb(bx * cell, by * cell, bz * cell);
						const float db2 = (pb - cpt).dot(pb - cpt);
						if (db2 < dist2[bi]) {
							dist2[bi] = db2;
							surf[bi] = cpt;
						}
					}
				}
			}

	// Propagate nearest iso-surface crossing across the local box via 8 causal octant sweeps.
	for (int sz : {-1, 1})
		for (int sy : {-1, 1})
			for (int sx : {-1, 1}) {
				const int z0 = sz > 0 ? 0 : nz - 1, z1 = sz > 0 ? nz : -1;
				const int y0 = sy > 0 ? 0 : ny - 1, y1 = sy > 0 ? ny : -1;
				const int x0 = sx > 0 ? 0 : nx - 1, x1 = sx > 0 ? nx : -1;
				for (int z = z0; z != z1; z += sz)
					for (int y = y0; y != y1; y += sy)
						for (int x = x0; x != x1; x += sx) {
							const size_t pi = ((size_t)z * (size_t)ny + (size_t)y) * (size_t)nx + (size_t)x;
							const Vec3 wp((lo[0] + x) * cell, (lo[1] + y) * cell, (lo[2] + z) * cell);
							for (int dz = 0; dz <= 1; dz++) {
								const int qz = z - dz * sz;
								if ((unsigned)qz >= (unsigned)nz) continue;
								for (int dy = 0; dy <= 1; dy++) {
									const int qy = y - dy * sy;
									if ((unsigned)qy >= (unsigned)ny) continue;
									for (int dx = 0; dx <= 1; dx++) {
										if (!dx && !dy && !dz) continue;
										const int qx = x - dx * sx;
										if ((unsigned)qx >= (unsigned)nx) continue;
										const size_t qi = ((size_t)qz * (size_t)ny + (size_t)qy) * (size_t)nx + (size_t)qx;
										if (dist2[qi] >= 1e29f) continue;
										const Vec3 diff = wp - surf[qi];
										const float d2 = diff.dot(diff);
										if (d2 < dist2[pi]) {
											dist2[pi] = d2;
											surf[pi] = surf[qi];
										}
									}
								}
							}
						}
			}

	const float r2 = radius * radius;
	const float max_d = depth + 0.02f * cell;
	const float max_d2 = max_d * max_d;
	std::vector<uint8_t> painted_solid(total, 0);
	int cl[3] = {INT32_MAX, INT32_MAX, INT32_MAX}, ch[3] = {INT32_MIN, INT32_MIN, INT32_MIN};
	auto grow = [&](int x, int y, int z) {
		const int v[3] = {x, y, z};
		for (int i = 0; i < 3; i++) {
			cl[i] = std::min(cl[i], v[i]);
			ch[i] = std::max(ch[i], v[i]);
		}
	};

	for (int z = smin[2]; z <= smax[2]; z++)
		for (int y = smin[1]; y <= smax[1]; y++)
			for (int x = smin[0]; x <= smax[0]; x++) {
				const Vec3 p(x * cell, y * cell, z * cell);
				const Vec3 d = p - center;
				if (d.dot(d) > r2) continue;
				const size_t id = gi(x, y, z);
				const Voxel v = vox[id];
				if (v.d < 128) continue;
				if (hardness[mat_of(v)] == UNBREAKABLE) continue;
				if (!surface_solid[id] && dist2[id] > max_d2) continue;
				if (mat_of(v) == material) continue;
				Voxel *dst = writable(x, y, z);
				if (!dst) continue;
				dst->m = material;
				painted_solid[id] = 1;
				res.painted += v.d / 255.0f;
				res.changed = true;
				grow(x, y, z);
			}

	if (!res.changed) return res;

	// Repaint non-water outer density-band corners (0 < d < 128) of surface cells whose solid corner changed,
	// so dual-contouring corner blending does not bleed the old material onto off-grid surfaces.
	for (int z = smin[2]; z <= smax[2]; z++)
		for (int y = smin[1]; y <= smax[1]; y++)
			for (int x = smin[0]; x <= smax[0]; x++) {
				if (!painted_solid[gi(x, y, z)]) continue;
				for (int dz = -1; dz <= 1; dz++)
					for (int dy = -1; dy <= 1; dy++)
						for (int dx = -1; dx <= 1; dx++) {
							if (!dx && !dy && !dz) continue;
							const int qx = x + dx, qy = y + dy, qz = z + dz;
							if (bounded && !in_world(qx, qy, qz)) continue;
							const Voxel nv = get_unlocked(qx, qy, qz);
							if (nv.d == 0 || nv.d >= 128 || has_liquid_bit(nv)) continue;
							if (hardness[mat_of(nv)] == UNBREAKABLE || mat_of(nv) == material) continue;
							Voxel *dst = writable(qx, qy, qz);
							if (!dst) continue;
							dst->m = material;
							grow(qx, qy, qz);
						}
			}

	const int pad = water_id >= 0 ? MESH_PAD : 2;
	for (int i = 0; i < 3; i++) {
		res.cmin[i] = floordiv(cl[i] - 2 - pad, CHUNK);
		res.cmax[i] = floordiv(ch[i] + pad, CHUNK);
		if (bounded) {
			res.cmin[i] = std::max(res.cmin[i], bmin[i]);
			res.cmax[i] = std::min(res.cmax[i], bmax[i] - 1);
		}
	}
	return res;
}

int Volume::scan_loosen_slice(const int b0[3], const int b1[3], const int bb0[3], const int nbb[3],
		size_t &cursor, int budget, std::vector<uint8_t> &state, std::vector<int32_t> &queue, std::vector<int32_t> &solids) const {
	const int nx = b1[0] - b0[0] + 1;
	const int ny = b1[1] - b0[1] + 1;
	const size_t total_blocks = (size_t)nbb[0] * (size_t)nbb[1] * (size_t)nbb[2];
	int used = 0;
	std::shared_lock lk(mtx);
	while (cursor < total_blocks && used < budget) {
		const size_t bi_global = cursor++;
		const int bx = bb0[0] + (int)(bi_global % (size_t)nbb[0]);
		const int by = bb0[1] + (int)((bi_global / (size_t)nbb[0]) % (size_t)nbb[1]);
		const int bz = bb0[2] + (int)(bi_global / ((size_t)nbb[0] * (size_t)nbb[1]));
		const int cx = floordiv(bx, 2), cy = floordiv(by, 2), cz = floordiv(bz, 2);
		if (bounded && !in_bounds(cx, cy, cz)) { used += 1; continue; }
		const Chunk *c = chunk_at(cx, cy, cz);
		if (!c) { used += 1; continue; }
		const int bi = ((bz & 1) << 2) | ((by & 1) << 1) | (bx & 1);
		const Block *blk = c->b[bi].get();
		const Voxel u = c->uniform[bi];
		if (!blk && u.d < 128) { used += 1; continue; }
		const int x0 = std::max(b0[0], bx * BLOCK), x1 = std::min(b1[0], bx * BLOCK + BLOCK - 1);
		const int y0 = std::max(b0[1], by * BLOCK), y1 = std::min(b1[1], by * BLOCK + BLOCK - 1);
		const int z0 = std::max(b0[2], bz * BLOCK), z1 = std::min(b1[2], bz * BLOCK + BLOCK - 1);
		for (int z = z0; z <= z1; z++)
			for (int y = y0; y <= y1; y++)
				for (int x = x0; x <= x1; x++) {
					used++;
					if (!in_world(x, y, z)) continue;
					const Voxel v = blk ? blk->v[vidx(x, y, z)] : u;
					if (v.d < 128) continue;
					const int32_t k = (x - b0[0]) + nx * ((y - b0[1]) + ny * (z - b0[2]));
					const bool boundary = x == b0[0] || x == b1[0] || y == b0[1] || y == b1[1] || z == b0[2] || z == b1[2];
					const bool anchored = boundary || hardness[mat_of(v)] == UNBREAKABLE;
					state[k] |= LOOSEN_SOLID | (anchored ? LOOSEN_ANCHORED : 0);
					solids.push_back(k);
					if (anchored) queue.push_back(k);
				}
	}
	return used;
}

void Volume::read_box(const int lo[3], const int hi[3], std::vector<Voxel> &out) const {
	const int nx = hi[0] - lo[0] + 1;
	const int ny = hi[1] - lo[1] + 1;
	const int nz = hi[2] - lo[2] + 1;
	if (nx <= 0 || ny <= 0 || nz <= 0) { out.clear(); return; }
	out.resize((size_t)nx * ny * nz);
	std::shared_lock lk(mtx);
	size_t k = 0;
	for (int z = lo[2]; z <= hi[2]; z++)
		for (int y = lo[1]; y <= hi[1]; y++)
			for (int x = lo[0]; x <= hi[0]; x++, k++)
				out[k] = get_unlocked(x, y, z);
}

SdfGrid Volume::capture(const SdfGrid &shape, int power) const {
	SdfGrid out = shape;
	out.mat.resize(out.sd.size());
	const int ox = (int)std::lround(shape.origin[0] / cell), oy = (int)std::lround(shape.origin[1] / cell), oz = (int)std::lround(shape.origin[2] / cell);
	std::shared_lock lk(mtx);
	size_t k = 0;
	for (int z = 0; z < shape.n[2]; z++)
		for (int y = 0; y < shape.n[1]; y++)
			for (int x = 0; x < shape.n[0]; x++, k++) {
				const Voxel v = get_unlocked(ox + x, oy + y, oz + z);
				const float cut = shape.sd[k] / SdfGrid::SD_SCALE; // cells
				const float solid = hardness[mat_of(v)] > power ? 1.0f : (127.5f - v.d) / 127.5f; // what the erase leaves stays out
				out.sd[k] = (int8_t)std::clamp((int)std::lround(std::max(solid, cut) * SdfGrid::SD_SCALE), -127, 127);
				out.mat[k] = expose_inner && cut > -2.0f ? inner[mat_of(v)] : mat_of(v);
			}
	return out;
}

MeshData mesh_grid(const SdfGrid &g, Vec3 pivot) {
	MeshData out;
	if (g.sd.empty()) return out;
	static const float ID[9] = {1, 0, 0, 0, 1, 0, 0, 0, 1};
	SdfGrid at = g;
	Vec3 half;
	int nc[3];
	for (int a = 0; a < 3; a++) {
		at.origin[a] = g.cell; // sample 0 on voxel 1: voxel 0 is the air border a bounded volume keeps
		half[a] = (g.n[a] - 1) * g.cell * 0.5f;
		nc[a] = (g.n[a] + 3 + CHUNK - 1) / CHUNK;
	}
	Volume v(nc[0], nc[1], nc[2], g.cell);
	v.edit(MESH, BUILD, Vec3(at.origin[0], at.origin[1], at.origin[2]) + half, half, ID, 0, 0, 1, false, &at);
	const Vec3 shift = Vec3(g.origin[0] - g.cell, g.origin[1] - g.cell, g.origin[2] - g.cell) - pivot;
	MeshData m;
	for (int z = 0; z < nc[2]; z++)
		for (int y = 0; y < nc[1]; y++)
			for (int x = 0; x < nc[0]; x++) {
				if (!v.mesh_chunk(x, y, z, 0, m)) continue;
				const int32_t base = (int32_t)(out.pos.size() / 3);
				const Vec3 o = v.chunk_origin(x, y, z) + shift;
				for (size_t i = 0; i < m.pos.size(); i += 3) {
					out.pos.push_back(m.pos[i] + o.x);
					out.pos.push_back(m.pos[i + 1] + o.y);
					out.pos.push_back(m.pos[i + 2] + o.z);
				}
				out.nrm.insert(out.nrm.end(), m.nrm.begin(), m.nrm.end());
				out.col.insert(out.col.end(), m.col.begin(), m.col.end());
				for (int32_t i : m.idx) out.idx.push_back(base + i);
			}
	return out;
}

// ---------------------------------------------------------------------------------------------
// Queries
// ---------------------------------------------------------------------------------------------

float Volume::density(Vec3 p) const {
	std::shared_lock lk(mtx);
	return density_unlocked(p);
}

float Volume::density_unlocked(Vec3 p) const {
	float gx = p.x / cell, gy = p.y / cell, gz = p.z / cell;
	int x = (int)std::floor(gx), y = (int)std::floor(gy), z = (int)std::floor(gz);
	float fx = gx - x, fy = gy - y, fz = gz - z, sum = 0;
	for (int c = 0; c < 8; c++) sum += (c & 1 ? fx : 1 - fx) * (c & 2 ? fy : 1 - fy) * (c & 4 ? fz : 1 - fz) * get_unlocked(x + (c & 1), y + ((c >> 1) & 1), z + (c >> 2)).d;
	return sum;
}

RayHit Volume::raycast(Vec3 o, Vec3 dir, float max_dist, bool hit_liquid) const {
	std::shared_lock lk(mtx);
	return raycast_unlocked(o, dir, max_dist, hit_liquid);
}

bool Volume::water_at_unlocked(Vec3 p) const {
	return is_water(get_unlocked((int)std::lround(p.x / cell), (int)std::lround(p.y / cell), (int)std::lround(p.z / cell)));
}

bool Volume::in_liquid(Vec3 p) const {
	std::shared_lock lk(mtx);
	return water_at_unlocked(p);
}

float Volume::liquid_level(Vec3 p) const {
	std::shared_lock lk(mtx);
	if (!water_at_unlocked(p)) return std::nanf("");
	const int x = (int)std::lround(p.x / cell), z = (int)std::lround(p.z / cell);
	int j = (int)std::lround(p.y / cell);
	while (is_water(get_unlocked(x, j + 1, z))) j++;
	return (j + 0.5f) * cell;
}

RayHit Volume::raycast_unlocked(Vec3 o, Vec3 dir, float max_dist, bool hit_liquid) const {
	RayHit r;
	dir = dir.norm();
	const float step = cell * 0.5f;
	float prev = 0;
	for (float t = 0; t <= max_dist; prev = t, t += step) {
		if (hit_liquid && water_at_unlocked(o + dir * t)) {
			r.hit = true;
			r.pos = o + dir * t;
			const Vec3 up = r.pos + Vec3(0, cell, 0);
			r.normal = (!water_at_unlocked(up) && dir.y < 0) ? Vec3(0, 1, 0) : dir * -1.0f;
			r.material = water_id;
			return r;
		}
		if (density_unlocked(o + dir * t) < 127.5f) continue;
		float a = prev, b = t;
		for (int i = 0; i < 8; i++) {
			float m = (a + b) * 0.5f;
			(density_unlocked(o + dir * m) < 127.5f ? a : b) = m;
		}
		r.hit = true;
		r.pos = o + dir * b;
		float e = cell * 0.5f;
		Vec3 g(density_unlocked(r.pos + Vec3(e, 0, 0)) - density_unlocked(r.pos - Vec3(e, 0, 0)), density_unlocked(r.pos + Vec3(0, e, 0)) - density_unlocked(r.pos - Vec3(0, e, 0)), density_unlocked(r.pos + Vec3(0, 0, e)) - density_unlocked(r.pos - Vec3(0, 0, e)));
		r.normal = g.dot(g) > 1e-6f ? g.norm() * -1.0f : dir * -1.0f;
		int x = (int)std::floor(r.pos.x / cell), y = (int)std::floor(r.pos.y / cell), z = (int)std::floor(r.pos.z / cell);
		Voxel best;
		for (int c = 0; c < 8; c++) {
			Voxel v = get_unlocked(x + (c & 1), y + ((c >> 1) & 1), z + (c >> 2));
			if (v.d >= best.d) best = v;
		}
		r.material = mat_of(best);
		return r;
	}
	return r;
}

} // namespace dkv
