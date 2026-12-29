class_name CloudMeshes
extends RefCounted
## Deterministic procedural stylized cloud, horizon, and ribbon meshes.

const LOBE_BLEND := 0.45
const CLUSTER_BLEND := 0.55


## Overlapping pillowy UV-sphere lobes with unified smoothed outward normals.
static func make_cumulus_cluster(seed_id: int, lobe_count := 7, width := 180.0, height := 75.0) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["cumulus_cluster", seed_id])
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var colors: Array[Color] = []
	var indices: Array[int] = []
	var w := maxf(width, 0.001)
	var h := maxf(height, 0.001)
	var cluster_center := Vector3(0.0, h * 0.42, 0.0)
	var cluster_radii := Vector3(w * 0.5, h * 0.5, w * 0.36)
	var count := maxi(lobe_count, 1)
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(0.0, h * 0.44, 0.0), Vector3(w * 0.30, h * 0.44, w * 0.24), 9, 14,
		cluster_center, cluster_radii, h)
	for i in range(1, count):
		var ang := TAU * float(i - 1) / float(maxi(count - 1, 1)) + rng.randf_range(-0.35, 0.35)
		var rx := minf(w * rng.randf_range(0.14, 0.22), w * 0.32)
		var rz := minf(rx * rng.randf_range(0.75, 0.95), w * 0.24)
		var ry := minf(h * rng.randf_range(0.26, 0.40), h * 0.40)
		var cx := clampf(cos(ang) * w * 0.30 * rng.randf_range(0.55, 1.0), -w * 0.5 + rx, w * 0.5 - rx)
		var cz := clampf(sin(ang) * w * 0.20 * rng.randf_range(0.5, 1.0), -w * 0.24 + rz, w * 0.24 - rz)
		var cy := clampf(h * rng.randf_range(0.34, 0.58), ry, maxf(ry, h - ry))
		_append_ellipsoid(verts, normals, uvs, colors, indices,
			Vector3(cx, cy, cz), Vector3(rx, ry, rz), 8, 12,
			cluster_center, cluster_radii, h)
	return _commit(verts, normals, uvs, colors, indices)


## Wide rain-base, central tower and overhanging anvil crown; COLOR.r marks the core.
static func make_thunder_anvil(width := 900.0, height := 680.0) -> ArrayMesh:
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var colors: Array[Color] = []
	var indices: Array[int] = []
	var w := maxf(width, 0.001)
	var h := maxf(height, 0.001)
	var cluster_center := Vector3(0.0, h * 0.45, 0.0)
	var cluster_radii := Vector3(w * 0.5, h * 0.5, w * 0.32)
	# Flat rain base.
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(0.0, h * 0.10, 0.0), Vector3(w * 0.50, h * 0.10, w * 0.30), 6, 16,
		cluster_center, cluster_radii, h, 1)
	# Central column, lower and upper tiers.
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(0.0, h * 0.34, 0.0), Vector3(w * 0.16, h * 0.28, w * 0.14), 8, 14,
		cluster_center, cluster_radii, h, 1)
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(0.0, h * 0.56, 0.0), Vector3(w * 0.22, h * 0.24, w * 0.18), 8, 16,
		cluster_center, cluster_radii, h, 1)
	# Wide overhanging anvil crown and side slabs.
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(0.0, h * 0.84, 0.0), Vector3(w * 0.50, h * 0.16, w * 0.30), 9, 18,
		cluster_center, cluster_radii, h, 1)
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(-w * 0.24, h * 0.83, 0.0), Vector3(w * 0.25, h * 0.14, w * 0.24), 7, 14,
		cluster_center, cluster_radii, h, 1)
	_append_ellipsoid(verts, normals, uvs, colors, indices,
		Vector3(w * 0.24, h * 0.83, 0.0), Vector3(w * 0.25, h * 0.14, w * 0.24), 7, 14,
		cluster_center, cluster_radii, h, 1)
	return _commit(verts, normals, uvs, colors, indices)


## Angular faceted heavy storm bank.
static func make_storm_shelf(seed_id: int, width := 820.0, height := 320.0, jaggedness := 0.35) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["storm_shelf", seed_id])
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var colors: Array[Color] = []
	var indices: Array[int] = []
	var w := maxf(width, 0.001)
	var h := maxf(height, 0.001)
	var jag := clampf(jaggedness, 0.0, 1.0)
	var lobes := 5
	for i in range(lobes):
		var rx := w * rng.randf_range(0.13, 0.19)
		var ry := h * rng.randf_range(0.30, 0.44)
		var rz := w * rng.randf_range(0.16, 0.24)
		var t := float(i) / float(lobes - 1)
		var max_cx := maxf(w * 0.5 - rx, 0.0)
		var cx := clampf(lerpf(-w * 0.5 + rx, w * 0.5 - rx, t) + rng.randf_range(-0.04, 0.04) * w, -max_cx, max_cx)
		var cz := rng.randf_range(-0.10, 0.10) * w
		_append_faceted_ellipsoid(verts, normals, uvs, indices,
			Vector3(cx, ry, cz), Vector3(rx, ry, rz), 4, 7, jag,
			rng.randf() * TAU, rng.randf() * TAU)
	return _commit(verts, normals, uvs, colors, indices)


## Curved inward-facing horizon arc band from y = 0 to height.
static func make_horizon_arc_curtain(radius: float, arc_rad: float, height: float, cols := 24) -> ArrayMesh:
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var colors: Array[Color] = []
	var indices: Array[int] = []
	var r := maxf(radius, 0.001)
	var h := maxf(height, 0.001)
	var n := maxi(cols, 1)
	for i in range(n + 1):
		var t := float(i) / float(n)
		var a := (t - 0.5) * arc_rad
		var dir := Vector3(sin(a), 0.0, cos(a))
		var inward := -dir
		var base := dir * r
		verts.append(base)
		normals.append(inward)
		uvs.append(Vector2(t, 0.0))
		verts.append(base + Vector3.UP * h)
		normals.append(inward)
		uvs.append(Vector2(t, 1.0))
	for i in range(n):
		var a_idx := i * 2
		var b_idx := a_idx + 1
		var c_idx := a_idx + 2
		var d_idx := a_idx + 3
		_append_tri(verts, normals, indices, a_idx, b_idx, c_idx)
		_append_tri(verts, normals, indices, b_idx, d_idx, c_idx)
	return _commit(verts, normals, uvs, colors, indices)


## Tapered ribbon strip along -Z: UV.x 0 tail -> 1 head, UV.y 0..1 across width.
static func make_wind_ribbon(length := 12.0, width := 0.45, segments := 28) -> ArrayMesh:
	var verts: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var colors: Array[Color] = []
	var indices: Array[int] = []
	var l := maxf(length, 0.001)
	var w := maxf(width, 0.001)
	var segs := maxi(segments, 1)
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var taper := 0.06 + 0.94 * sin(t * PI)
		var z := -l * t
		var half := w * 0.5 * taper
		verts.append(Vector3(-half, 0.0, z))
		normals.append(Vector3.UP)
		uvs.append(Vector2(t, 0.0))
		verts.append(Vector3(half, 0.0, z))
		normals.append(Vector3.UP)
		uvs.append(Vector2(t, 1.0))
	for i in range(segs):
		var a_idx := i * 2
		var b_idx := a_idx + 1
		var c_idx := a_idx + 2
		var d_idx := a_idx + 3
		_append_tri(verts, normals, indices, a_idx, b_idx, c_idx)
		_append_tri(verts, normals, indices, b_idx, d_idx, c_idx)
	return _commit(verts, normals, uvs, colors, indices)


static func _append_ellipsoid(verts: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2],
		colors: Array[Color], indices: Array[int], center: Vector3, radii: Vector3, rings: int, segs: int,
		cluster_center: Vector3, cluster_radii: Vector3, height: float, color_mode := 0) -> void:
	var base := verts.size()
	var safe_h := maxf(height, 0.001)
	for r in range(rings + 1):
		var lat := -PI * 0.5 + PI * float(r) / float(rings)
		var sy := sin(lat)
		var cl := cos(lat)
		for s in range(segs + 1):
			var lon := TAU * float(s) / float(segs)
			var dir := Vector3(cl * cos(lon), sy, cl * sin(lon))
			var pos := center + Vector3(dir.x * radii.x, dir.y * radii.y, dir.z * radii.z)
			pos.y = maxf(pos.y, 0.0)
			var rad := pos - cluster_center
			var radial_n := Vector3(
				rad.x / maxf(cluster_radii.x, 0.001),
				rad.y / maxf(cluster_radii.y, 0.001),
				rad.z / maxf(cluster_radii.z, 0.001)).normalized()
			var n := dir * LOBE_BLEND + radial_n * CLUSTER_BLEND
			if n.length_squared() < 1e-8:
				n = dir
			n = n.normalized()
			var uv_y := clampf(pos.y / safe_h, 0.0, 1.0)
			verts.append(pos)
			normals.append(n)
			uvs.append(Vector2(float(s) / float(segs), uv_y))
			if color_mode == 1:
				colors.append(_anvil_color(pos, uv_y, cluster_radii))
	for r in range(rings):
		for s in range(segs):
			var a := base + r * (segs + 1) + s
			var b := base + (r + 1) * (segs + 1) + s
			var c := base + r * (segs + 1) + s + 1
			var d := base + (r + 1) * (segs + 1) + s + 1
			_append_tri(verts, normals, indices, a, b, c)
			_append_tri(verts, normals, indices, b, d, c)


static func _append_faceted_ellipsoid(verts: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2],
		indices: Array[int], center: Vector3, radii: Vector3, rings: int, segs: int,
		jagged: float, phase_a: float, phase_b: float) -> void:
	var grid_p: Array[Vector3] = []
	var grid_uv: Array[Vector2] = []
	for r in range(rings + 1):
		var lat := -PI * 0.5 + PI * float(r) / float(rings)
		var sy := sin(lat)
		var cl := cos(lat)
		for s in range(segs + 1):
			var lon := TAU * float(s) / float(segs)
			var dir := Vector3(cl * cos(lon), sy, cl * sin(lon))
			var jitter := 1.0 + jagged * (
				0.5 * sin(dir.x * 4.1 + phase_a) * cos(dir.z * 3.7 + phase_b)
				+ 0.35 * sin(dir.y * 5.3 + phase_a))
			var pos := center + Vector3(dir.x * radii.x, dir.y * radii.y, dir.z * radii.z) * jitter
			pos.y = maxf(pos.y, 0.0)
			grid_p.append(pos)
			grid_uv.append(Vector2(float(s) / float(segs), float(r) / float(rings)))
	for r in range(rings):
		for s in range(segs):
			var a := r * (segs + 1) + s
			var b := (r + 1) * (segs + 1) + s
			var c := r * (segs + 1) + s + 1
			var d := (r + 1) * (segs + 1) + s + 1
			var p_a := grid_p[a]
			var p_b := grid_p[b]
			var p_c := grid_p[c]
			var p_d := grid_p[d]
			var outward := (p_a + p_b + p_c + p_d) * 0.25 - center
			_append_flat_tri(verts, normals, uvs, indices, p_a, grid_uv[a], p_b, grid_uv[b], p_c, grid_uv[c], outward)
			_append_flat_tri(verts, normals, uvs, indices, p_b, grid_uv[b], p_d, grid_uv[d], p_c, grid_uv[c], outward)


static func _append_tri(verts: Array[Vector3], normals: Array[Vector3], indices: Array[int],
		ia: int, ib: int, ic: int) -> void:
	var pa := verts[ia]
	var pb := verts[ib]
	var pc := verts[ic]
	var front_n := (pc - pa).cross(pb - pa)
	if front_n.length_squared() < 1e-12:
		return
	var outward := normals[ia] + normals[ib] + normals[ic]
	if front_n.dot(outward) < 0.0:
		indices.append(ia)
		indices.append(ic)
		indices.append(ib)
	else:
		indices.append(ia)
		indices.append(ib)
		indices.append(ic)


static func _append_flat_tri(verts: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2],
		indices: Array[int], p0: Vector3, uv0: Vector2, p1: Vector3, uv1: Vector2,
		p2: Vector3, uv2: Vector2, outward_ref: Vector3) -> void:
	var n := (p2 - p0).cross(p1 - p0)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward_ref) < 0.0:
		var tp := p1
		p1 = p2
		p2 = tp
		var tuv := uv1
		uv1 = uv2
		uv2 = tuv
		n = -n
	n = n.normalized()
	var base := verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	uvs.append(uv0)
	uvs.append(uv1)
	uvs.append(uv2)
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)


static func _anvil_color(pos: Vector3, uv_y: float, cluster_radii: Vector3) -> Color:
	var radial := Vector2(pos.x, pos.z).length() / maxf(cluster_radii.x * 0.7, 0.001)
	var core := clampf(1.0 - radial, 0.0, 1.0) * smoothstep(0.04, 0.30, uv_y)
	return Color(core, core, core, 1.0)


static func _commit(verts: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2],
		colors: Array[Color], indices: Array[int]) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var pv := PackedVector3Array()
	pv.assign(verts)
	arrays[Mesh.ARRAY_VERTEX] = pv
	var pn := PackedVector3Array()
	pn.assign(normals)
	arrays[Mesh.ARRAY_NORMAL] = pn
	var puv := PackedVector2Array()
	puv.assign(uvs)
	arrays[Mesh.ARRAY_TEX_UV] = puv
	if colors.size() == verts.size() and colors.size() > 0:
		var pc := PackedColorArray()
		pc.assign(colors)
		arrays[Mesh.ARRAY_COLOR] = pc
	var pi := PackedInt32Array()
	pi.assign(indices)
	arrays[Mesh.ARRAY_INDEX] = pi
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
