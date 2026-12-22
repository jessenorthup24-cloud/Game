class_name PropLibrary
extends RefCounted
## Access to the curated low-poly kit (assets/props/catalog.json, meshes in assets/props/meshes/).
## Item origin = bottom centre of its bounds. All items share kit_mat.tres (+ kit_glass.tres).
##   PropLibrary.get_mesh("Vung19_Item_017")          -> Mesh (cached) or null
##   PropLibrary.instance("Vung19_Item_017")          -> MeshInstance3D
##   PropLibrary.info("Vung19_Item_017")              -> {name, category, label, size:[x,y,z], ...}
##   PropLibrary.names("tree")                        -> Array of item names in a category (shipped only)
##   PropLibrary.multimesh(mesh, transforms)          -> MultiMeshInstance3D

const CATALOG := "res://assets/props/catalog.json"
static var _meshes := {}
static var _info := {}
static var _by_cat := {}

static func _load_catalog() -> void:
	if not _info.is_empty():
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	if data == null:
		push_error("PropLibrary: cannot read catalog")
		return
	for e in data:
		if not e.get("shipped", false):
			continue
		_info[e.name] = e
		if not _by_cat.has(e.category):
			_by_cat[e.category] = []
		_by_cat[e.category].append(e.name)

## Packs 1-9 ship as "Vung2_Item_002" in some cases and "Vung04_Item_041" in others: accept both.
static func _real(item: String) -> String:
	_load_catalog()
	if _info.has(item) or not item.begins_with("Vung0"):
		return item
	return "Vung" + item.substr(5)

static func info(item: String) -> Dictionary:
	_load_catalog()
	return _info.get(_real(item), {})

static func names(category: String) -> Array:
	_load_catalog()
	return _by_cat.get(category, []).duplicate()

static func size(item: String) -> Vector3:
	var i := info(item)
	if i.is_empty():
		return Vector3.ONE
	return Vector3(i.size[0], i.size[1], i.size[2])

static func get_mesh(item: String) -> Mesh:
	if _meshes.has(item):
		return _meshes[item]
	var p := "res://assets/props/meshes/%s.res" % _real(item)
	var m: Mesh = load(p) if ResourceLoader.exists(p) else null
	_meshes[item] = m
	return m

static func instance(item: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = get_mesh(item)
	mi.name = item
	return mi

static func multimesh(mesh: Mesh, xforms: Array, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
