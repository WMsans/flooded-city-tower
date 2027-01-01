class_name PropModel
## Fits a downloaded model to a prop's existing dimensions (see LICENSE.txt for sources).


## Returns a Node3D whose meshes fill `size`, centred on x/z with its bottom at y = 0.
## `rot` turns the model before fitting. `part_of` maps a source mesh name to a part name ("" skips it).
## Each part is a child MeshInstance3D; with `merge`, all meshes of a part become one mesh.
static func make(scene: PackedScene, size: Vector3, rot := Basis.IDENTITY,
		part_of := Callable(), merge := false) -> Node3D:
	var source := scene.instantiate() as Node3D
	var found: Array = [] # [part, mesh, transform]
	var bounds := AABB()
	for node in source.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var part := String(part_of.call(String(mi.name))) if part_of.is_valid() else String(mi.name)
		if part.is_empty():
			continue
		var xform := mi.transform
		var parent := mi.get_parent()
		while parent != source:
			if parent is Node3D:
				xform = (parent as Node3D).transform * xform
			parent = parent.get_parent()
		xform = Transform3D(rot) * source.transform * xform
		var box := xform * mi.mesh.get_aabb()
		bounds = box if found.is_empty() else bounds.merge(box)
		found.append([part, mi.mesh, xform])
	source.free()

	var scale := size / bounds.size
	var base := bounds.position + Vector3(bounds.size.x * 0.5, 0.0, bounds.size.z * 0.5)
	var fit := Transform3D(Basis.from_scale(scale), -base * scale)
	var holder := Node3D.new()
	var tools := {} # part -> {material -> SurfaceTool}
	for f: Array in found:
		var mesh: Mesh = f[1]
		var xform: Transform3D = fit * (f[2] as Transform3D)
		if not merge:
			var out := MeshInstance3D.new()
			out.name = f[0]
			out.mesh = mesh
			out.transform = xform
			holder.add_child(out, true)
			continue
		var by_mat: Dictionary = tools.get_or_add(f[0], {})
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			if not by_mat.has(mat):
				by_mat[mat] = SurfaceTool.new()
			(by_mat[mat] as SurfaceTool).append_from(mesh, i, xform)
	for part: String in tools:
		var merged := ArrayMesh.new()
		for mat: Material in tools[part]:
			(tools[part][mat] as SurfaceTool).commit(merged)
			merged.surface_set_material(merged.get_surface_count() - 1, mat)
		var out := MeshInstance3D.new()
		out.name = part
		out.mesh = merged
		holder.add_child(out)
	return holder


## Replaces every surface of `root` with a flat colour, or multiplies its own colour when `multiply`.
static func paint(root: Node, color: Color, multiply := false) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var mat := (src.duplicate() if multiply and src != null else StandardMaterial3D.new()) as StandardMaterial3D
			mat.albedo_color = mat.albedo_color * color if multiply else color
			if not multiply:
				mat.roughness = 0.62
			mi.set_surface_override_material(i, mat)
