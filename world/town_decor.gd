class_name TownDecor
extends RefCounted
## Visual dressing of the town from the low-poly kit (PropLibrary) + vehicle pack:
## buildings on lots, special buildings, restoration "before/after" states, roadblocks, street furniture,
## trees (MultiMesh), fields, beach, boats, airfield displays, parked cars, hills & backdrop forest.
## Kit buildings face +Z, so they are rotated by (lot yaw + PI) to face the road.

const L := preload("res://world/town_layout.gd")
const P := preload("res://assets/props/prop_library.gd")

var town: TownWorld
var rng := RandomNumberGenerator.new()
var mats := {}
var root: Node3D
var statics: Node3D          # collision bodies
var mm_batches := {}         # key "item|shadow|range" -> Array[Transform3D]
var tree_cols: Array = []    # [Vector2 pos, radius]

# ---- item sets ----
const HOUSES := ["Vung07_Item_015", "Vung07_Item_016", "Vung07_Item_018", "Vung07_Item_050", "Vung07_Item_053",
	"Vung07_Item_060", "Vung07_Item_105", "Vung07_Item_119", "Vung07_Item_125", "Vung07_Item_175",
	"Vung07_Item_179", "Vung07_Item_174", "Vung07_Item_120", "Vung07_Item_176"]
const FARMHOUSES := ["Vung19_Item_002", "Vung19_Item_003", "Vung07_Item_100", "Vung14_Item_071", "Vung14_Item_072", "Vung07_Item_018"]
const SHOPS := ["Vung07_Item_133", "Vung07_Item_134", "Vung07_Item_146", "Vung07_Item_165", "Vung07_Item_166",
	"Vung07_Item_168", "Vung06_Item_401", "Vung06_Item_181", "Vung07_Item_145", "Vung07_Item_178"]
const HARBOR_SHOPS := ["Vung07_Item_133", "Vung07_Item_134", "Vung07_Item_168", "Vung07_Item_165", "Vung06_Item_401"]
const INDUSTRY := ["Vung07_Item_029", "Vung07_Item_084", "Vung06_Item_310", "Vung06_Item_314", "Vung07_Item_028",
	"Vung07_Item_083", "Vung06_Item_391"]
const HANGARS := ["Vung06_Item_314", "Vung06_Item_313", "Vung06_Item_310", "Vung07_Item_029"]
const STREET_TREES := ["Vung20_Item_006", "Vung20_Item_008", "Vung20_Item_018", "Vung20_Item_019", "Vung20_Item_024", "Vung20_Item_040"]
const MAPLES := ["Vung11_Item_027", "Vung11_Item_028", "Vung21_Item_024", "Vung21_Item_013"]
const BIG_TREES := ["Vung20_Item_022", "Vung20_Item_023", "Vung20_Item_027", "Vung20_Item_031", "Vung20_Item_007", "Vung20_Item_041"]
const PINES := ["Vung20_Item_001", "Vung20_Item_003", "Vung20_Item_004", "Vung20_Item_005"]
const BUSHES := ["Vung20_Item_061", "Vung20_Item_062", "Vung20_Item_063", "Vung20_Item_079", "Vung20_Item_080"]
const GRASS := ["Vung20_Item_074", "Vung20_Item_075", "Vung20_Item_076", "Vung20_Item_077", "Vung20_Item_078"]
const FLOWERS := ["Vung19_Item_029", "Vung19_Item_031", "Vung02_Item_017", "Vung19_Item_030"]
const ROCKS := ["Vung21_Item_036", "Vung21_Item_037", "Vung21_Item_038", "Vung21_Item_043", "Vung02_Item_073", "Vung02_Item_070"]
const RUBBLE := ["Vung07_Item_057", "Vung07_Item_074", "Vung07_Item_092", "Vung07_Item_110", "Vung07_Item_126", "Vung07_Item_156"]
const PALMS := ["Vung02_Item_002", "Vung02_Item_003", "Vung02_Item_004", "Vung02_Item_007"]
const PARKED := ["car_017", "car_019", "car_021", "car_024", "car_032", "car_035", "car_036", "car_039", "car_040",
	"car_043", "car_066", "car_067", "car_069", "car_072", "car_085", "car_096", "car_109", "car_115", "car_118",
	"car_131", "car_154", "car_168", "car_215", "car_240", "car_244", "car_255", "car_257", "car_258", "car_261",
	"car_264", "car_265", "car_266", "car_010", "car_011", "car_022"]

func _init(t: TownWorld) -> void:
	town = t
	rng.seed = 4242

func build() -> void:
	root = Node3D.new(); root.name = "Decor"; town.add_child(root)
	statics = Node3D.new(); statics.name = "Colliders"; town.add_child(statics)
	for l in town.lots:
		_building(l)
	for id in town.sites:
		_site(town.sites[id])
	for d in town.roadblocks:
		for n in town.roadblocks[d]:
			_roadblock(n)
	_runway()
	_street_furniture()
	_plaza()
	_farm_fields()
	_beach()
	_harbor_water()
	_airfield_displays()
	_parked_cars()
	_trees_and_nature()
	_backdrop()
	_flush_multimeshes()

# =====================================================================
# helpers
# =====================================================================
func mat(c: Color, emissive := false) -> StandardMaterial3D:
	var key := c.to_html() + str(emissive)
	if not mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		if emissive:
			m.emission_enabled = true
			m.emission = c
		mats[key] = m
	return mats[key]

func pick(arr: Array) -> String:
	return arr[rng.randi() % arr.size()]

## Place a kit item as its own MeshInstance3D. yaw = world facing yaw (kit front +Z handled here).
func place(parent: Node3D, item: String, pos: Vector3, yaw := 0.0, scale := 1.0, collide := "", vis_end := 0.0) -> MeshInstance3D:
	var m := P.get_mesh(item)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = pos
	mi.rotation.y = yaw + PI
	mi.scale = Vector3.ONE * scale
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = vis_end * 0.1
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mi)
	if collide == "" or (collide == "cyl" and _longest(m, scale) < 2.7):
		_make_physical(parent, item, m, mi, pos, yaw, scale)
	elif collide == "box":
		var ab := m.get_aabb()
		var size := ab.size * scale
		var c := (ab.position + ab.size * 0.5) * scale
		var body := _box_body(parent, Vector3(size.x * 0.92, size.y, size.z * 0.92), Vector3.ZERO)
		body.position = pos + c.rotated(Vector3.UP, yaw + PI)
		body.rotation.y = yaw + PI
	elif collide == "cyl":
		_cyl_body(parent, _trunk_radius(m, scale), m.get_aabb().size.y * scale, pos)
	return mi

func _box_body(parent: Node3D, size: Vector3, pos: Vector3, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new(); sh.size = size
	cs.shape = sh
	body.add_child(cs)
	body.position = pos
	body.rotation.y = yaw
	parent.add_child(body)
	return body

func _cyl_body(parent: Node3D, radius: float, height: float, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = radius; sh.height = max(height, 1.0)
	cs.shape = sh
	body.add_child(cs)
	body.position = pos + Vector3(0, sh.height * 0.5, 0)
	parent.add_child(body)
	return body

# =====================================================================
# everything is physical (see PropPhysics)
# =====================================================================
const HEDGE := "Vung20_Item_090"
const CROPS := ["Vung19_Item_029", "Vung19_Item_030", "Vung19_Item_031", "Vung19_Item_032", "Vung19_Item_038", "Vung19_Item_039", "Vung19_Item_040"]
const LAMP := "Vung06_Item_351"
## Handled by hand (fountain basin, lighthouse, solar rows) or out in the water.
const NO_AUTO := ["Vung06_Item_352", "Vung19_Item_004", "Vung12_Item_201", "Vung04_Item_041"]
## item -> [kind, mass kg]. Anything not listed is weighed by its size.
const KINDS := {
	"Vung19_Item_008": ["fence", 16.0], "Vung20_Item_084": ["fence", 20.0], "Vung20_Item_085": ["fence", 20.0],
	"Vung16_Item_035": ["metal", 24.0], "Vung01_Item_268": ["bench", 42.0], "Vung22_Item_017": ["bench", 34.0],
	"Vung20_Item_089": ["bench", 60.0], "Vung01_Item_153": ["metal", 15.0], "Vung17_Item_169": ["plastic", 5.0],
	"Vung17_Item_087": ["metal", 14.0], "Vung17_Item_118": ["plastic", 38.0], "Vung06_Item_281": ["metal", 26.0],
	"Vung06_Item_280": ["metal", 30.0], "Vung12_Item_320": ["crate", 95.0],
	"Vung19_Item_026": ["wood", 12.0], "Vung22_Item_069": ["food", 7.0], "Vung22_Item_070": ["food", 7.0], "Vung22_Item_043": ["food", 12.0], "Vung22_Item_044": ["food", 12.0],
	"Vung24_Item_004": ["wood", 11.0], "Vung24_Item_019": ["plastic", 4.0], "Vung24_Item_013": ["plastic", 4.0], "Vung24_Item_011": ["plastic", 6.0],
	"Vung24_Item_027": ["wood", 18.0], "Vung24_Item_028": ["wood", 18.0], "Vung24_Item_021": ["wood", 12.0],
}
var props: Array = []            # loose things (PropPhysics.setup reads these three)
var bushes: Array = []           # {xf, r, kind, touched}
var critters: Array = []         # animal MeshInstance3Ds
var plant_mats := {}
var _prop_pending: Array = []    # [batch key, index, prop dict]
var _foot := {}                  # mesh -> {scale key -> AABB of the part below head height}

func _plant_reach(item: String) -> float:
	if BUSHES.has(item) or item == HEDGE:
		return 1.2
	if GRASS.has(item) or FLOWERS.has(item) or CROPS.has(item):
		return 0.5
	return 0.0

func plant_mat(reach: float) -> ShaderMaterial:
	if not plant_mats.has(reach):
		var m := ShaderMaterial.new()
		m.shader = load("res://world/shaders/plant.gdshader")
		m.set_shader_parameter("albedo_tex", (load("res://assets/props/kit_mat.tres") as StandardMaterial3D).albedo_texture)
		m.set_shader_parameter("reach", reach)
		m.set_shader_parameter("sway", 0.012 if reach > 1.0 else 0.05)
		plant_mats[reach] = m
	return plant_mats[reach]

func _is_animal(item: String) -> bool:
	return item.begins_with("Vung23_")

func _longest(m: Mesh, scale: float) -> float:
	var s := m.get_aabb().size * scale
	return maxf(s.x, maxf(s.y, s.z))

## Bounds of the part of a mesh you can actually bump into (below 1.5 m): a parasol's pole, not its
## canopy; a tree's trunk and lowest skirt of branches, not its crown.
func footprint(m: Mesh, scale: float) -> AABB:
	var k := snappedf(scale, 0.05)
	if not _foot.has(m):
		_foot[m] = {}
	if _foot[m].has(k):
		return _foot[m][k]
	var full := m.get_aabb()
	var lim := full.position.y + 1.5 / maxf(k, 0.01)
	var out := AABB()
	var first := true
	if full.end.y <= lim:
		out = full
	else:
		for si in m.get_surface_count():
			for v in (m.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				if v.y <= lim:
					out = AABB(v, Vector3.ZERO) if first else out.expand(v)
					first = false
		if first:
			out = full
	out = AABB(out.position * k, out.size * k)
	_foot[m][k] = out
	return out

func _trunk_radius(m: Mesh, scale: float) -> float:
	var f := footprint(m, scale)
	return clampf(minf(f.size.x, f.size.z) * 0.42, 0.3, 1.7)

## Describe one loose thing and give it the body that people bump into. `at` is its place in the
## world; the body goes under `parent` at `pos` so a restoration site can switch it on and off.
func _prop(parent: Node3D, item: String, m: Mesh, at: Transform3D, pos: Vector3, yaw: float, scale: float) -> Dictionary:
	var f := footprint(m, scale)
	var full := m.get_aabb().size * scale
	var kind := "crate"
	var vol := full.x * full.y * full.z
	var mass := clampf(vol * 26.0, 5.0, 130.0)
	if KINDS.has(item):
		kind = KINDS[item][0]
		mass = KINDS[item][1]
	elif ROCKS.has(item):
		kind = "rock"
		mass = clampf(vol * 420.0, 2.0, 160.0)
	var half := Vector3(maxf(f.size.x, 0.12), full.y, maxf(f.size.z, 0.12)) * 0.5
	var mid := f.get_center()
	mid.y = full.y * 0.5
	var body: StaticBody3D = null
	if full.y > 0.42:
		body = _box_body(parent, Vector3(half.x * 1.9, minf(full.y, 3.0), half.z * 1.9), pos + Vector3(mid.x, minf(full.y, 3.0) * 0.5, mid.z).rotated(Vector3.UP, yaw + PI), yaw + PI)
		body.collision_layer = GP.LAYER_PROPS
	return {"mesh": m, "node": null, "mmi": null, "idx": 0, "xf": at, "c": at.origin + Vector3(mid.x, 0, mid.z).rotated(Vector3.UP, at.basis.get_euler().y),
		"half": half, "mid": mid, "scale": scale, "mass": mass, "kind": kind, "body": body, "broken": false}

## Decide what a placed kit item does when touched: plants bend, animals dodge, loose things can be
## knocked flying, and whatever is too big for that is solid.
func _make_physical(parent: Node3D, item: String, m: Mesh, mi: MeshInstance3D, pos: Vector3, yaw: float, scale: float) -> void:
	var reach := _plant_reach(item)
	if reach > 0.0:
		mi.material_override = plant_mat(reach)
		if reach > 1.0:
			bushes.append({"xf": mi.global_transform, "r": maxf(m.get_aabb().size.x, m.get_aabb().size.z) * scale * 0.5, "kind": "bush", "touched": false})
		return
	if _is_animal(item):
		critters.append(mi)
		return
	if NO_AUTO.has(item) or mi.global_position.y < -0.5:
		return
	if item == LAMP:
		_cyl_body(parent, 0.18, 4.0, pos)
		return
	var full := m.get_aabb().size * scale
	if full.y < 0.12:
		return                       # towels and the like: flat on the ground
	if _too_big(item, full):
		var f := footprint(m, scale)
		var h := minf(full.y, 4.0)
		var c := f.get_center()
		_box_body(parent, Vector3(f.size.x * 0.88, h, f.size.z * 0.88), pos + Vector3(c.x, h * 0.5, c.z).rotated(Vector3.UP, yaw + PI), yaw + PI)
		return
	var p := _prop(parent, item, m, mi.global_transform, pos, yaw, scale)
	p.node = mi
	props.append(p)

func _too_big(item: String, full: Vector3) -> bool:
	if ROCKS.has(item):
		return full.y > 1.7
	return maxf(full.x, maxf(full.y, full.z)) > 4.3 or full.x * full.y * full.z > 34.0

## Queue an instance for a MultiMesh batch (static, repeated items).
func batch(item: String, pos: Vector3, yaw := 0.0, scale := 1.0, shadow := true, vis := 0.0) -> void:
	if _is_animal(item):
		place(root, item, pos, yaw, scale, "", vis)      # animals move about: they can't be batched
		return
	var key := "%s|%s|%d" % [item, shadow, int(vis)]
	if not mm_batches.has(key):
		mm_batches[key] = []
	mm_batches[key].append(Transform3D(Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * scale), pos))
	var idx: int = mm_batches[key].size() - 1
	var reach := _plant_reach(item)
	if reach > 0.0:
		if not GRASS.has(item) and not CROPS.has(item) or item == FLOWERS[0]:
			var ps := P.size(item) * scale
			bushes.append({"xf": mm_batches[key][idx], "r": maxf(maxf(ps.x, ps.z) * 0.5, 0.3), "kind": "bush" if reach > 1.0 else "flowers", "touched": false})
		return
	if NO_AUTO.has(item) or item == LAMP or _is_tree(item) or pos.y < -0.5:
		return                       # lamps and trees get their own trunk where they're planted
	var m := P.get_mesh(item)
	if m == null:
		push_warning("town: kit item %s is missing" % item)
		return
	var full := m.get_aabb().size * scale
	if full.y < 0.12:
		return
	if _too_big(item, full):
		var f := footprint(m, scale)
		var c := f.get_center()
		var h := minf(full.y, 4.0)
		_box_body(statics, Vector3(f.size.x * 0.88, h, f.size.z * 0.88), pos + Vector3(c.x, h * 0.5, c.z).rotated(Vector3.UP, yaw + PI), yaw + PI)
		return
	_prop_pending.append([key, idx, _prop(statics, item, m, mm_batches[key][idx], pos, yaw, scale)])

func _is_tree(item: String) -> bool:
	return STREET_TREES.has(item) or MAPLES.has(item) or BIG_TREES.has(item) or PINES.has(item) or PALMS.has(item)

func _flush_multimeshes() -> void:
	var node := Node3D.new(); node.name = "Batches"; root.add_child(node)
	var pending := {}
	for pp in _prop_pending:
		if not pending.has(pp[0]):
			pending[pp[0]] = []
		pending[pp[0]].append(pp)
	# split big batches into spatial chunks so they cull
	for key in mm_batches:
		var parts: PackedStringArray = key.split("|")
		var mesh := P.get_mesh(parts[0])
		if mesh == null:
			continue
		var chunks := {}
		var where := {}           # original index -> [chunk key, index in chunk]
		var list: Array = mm_batches[key]
		for oi in list.size():
			var xf: Transform3D = list[oi]
			var ck := Vector2i(floori(xf.origin.x / 120.0), floori(xf.origin.z / 120.0))
			if not chunks.has(ck):
				chunks[ck] = []
			where[oi] = [ck, chunks[ck].size()]
			chunks[ck].append(xf)
		var mmis := {}
		for ck in chunks:
			var mmi := P.multimesh(mesh, chunks[ck], parts[1] == "true")
			mmis[ck] = mmi
			var vis := float(parts[2])
			if vis > 0.0:
				mmi.visibility_range_end = vis + 60.0
				mmi.visibility_range_end_margin = 10.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			node.add_child(mmi)
			if _plant_reach(parts[0]) > 0.0:
				mmi.material_override = plant_mat(_plant_reach(parts[0]))
		for pp in pending.get(key, []):
			var w: Array = where[pp[1]]
			var p: Dictionary = pp[2]
			p.mmi = mmis[w[0]]
			p.idx = w[1]
			props.append(p)

func fit_scale(item: String, w: float, d: float, lo := 0.6, hi := 1.6) -> float:
	var s := P.size(item)
	return clampf(min(w / max(s.x, 0.1), d / max(s.z, 0.1)), lo, hi)

func free_spot(p: Vector2, r: float) -> bool:
	if town.roads.distance_to_road(p) < r + 2.5:
		return false
	if p.y > TownWorld.coast_z(p.x) - 30.0:
		return false
	for l in town.lots:
		var ls: Vector2 = l.size
		if (l.pos as Vector2).distance_to(p) < max(ls.x, ls.y) * 0.62 + r:
			return false
	for id in town.sites:
		var s: Dictionary = town.sites[id]
		var fp: Vector2 = s.footprint
		if Vector2(s.pos.x, s.pos.z).distance_to(p) < max(fp.x, fp.y) * 0.62 + r + 1.0:
			return false
	if Rect2(-92, -250, 334, 100).has_point(p):   # runway + loop
		return false
	if Rect2(-37, -32, 74, 64).has_point(p):      # plaza
		return false
	var mp: Vector2 = TownLayout.MANSION.pos
	var ms: Vector2 = TownLayout.MANSION.size
	if Rect2(mp - ms * 0.5 - Vector2(2, 2), ms + Vector2(4, 4)).grow(r).has_point(p):   # mansion plot
		return false
	for t in tree_cols:
		if (t[0] as Vector2).distance_to(p) < t[1] + r:
			return false
	return true

# =====================================================================
# buildings on lots
# =====================================================================
func _building(l: Dictionary) -> void:
	var p := Vector3(l.pos.x, 0, l.pos.y)
	var sz: Vector2 = l.size
	var yaw: float = l.yaw
	var item := ""
	var w := sz.x - 1.0
	var d := sz.y - 1.0
	match l.kind:
		"house":
			item = pick(HOUSES)
		"shop":
			item = pick(SHOPS if l.district == "square" else HARBOR_SHOPS)
		"farm":
			item = pick(FARMHOUSES)
		"industry":
			item = pick(INDUSTRY)
		"hangar":
			item = pick(HANGARS)
		"home_garage":
			item = "Vung06_Item_178"; w = 12; d = 14
		"post_office":
			item = "Vung07_Item_145"
		"repair_garage":
			item = "Vung07_Item_137"
		"fire_station":
			item = "Vung06_Item_291"
		"hospital":
			item = "Vung06_Item_180"; w = 20; d = 16
		"police_station":
			item = "Vung06_Item_308"
	if item == "":
		return
	var s := fit_scale(item, w, d, 0.7, 1.7)
	if l.kind == "home_garage":
		s = 1.35
	place(root, item, p, yaw, s, "box", 260.0)
	_yard(l, item, s)
	if l.kind == "home_garage":
		_home_garage_extras(l)

func _yard(l: Dictionary, item: String, s: float) -> void:
	var yaw: float = l.yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	var p := Vector3(l.pos.x, 0, l.pos.y)
	var bs := P.size(item) * s
	var front := p + fwd * (bs.z * 0.5 + 1.2)
	match l.kind:
		"house", "farm":
			for k in 2:
				var side := -1.0 if k == 0 else 1.0
				var q := front + right * side * (bs.x * 0.35)
				batch(pick(BUSHES), q, rng.randf() * TAU, rng.randf_range(0.9, 1.3), true, 90)
				batch(pick(FLOWERS), q + fwd * 0.9 + right * 0.6, rng.randf() * TAU, 1.3, false, 60)
				batch(pick(FLOWERS), q + fwd * 0.9 - right * 0.6, rng.randf() * TAU, 1.3, false, 60)
			batch("Vung01_Item_153", front + right * (bs.x * 0.5 - 0.5) + fwd * 0.6, yaw, 0.9, true, 60)
			if rng.randf() < 0.5:
				var fence := "Vung19_Item_008"
				var n := int(bs.x / 2.0)
				for i in n:
					var x := -bs.x * 0.5 + 1.0 + i * 2.0
					if abs(x) < 1.2:
						continue
					batch(fence, front + fwd * 1.4 + right * x, yaw, 1.0, true, 70)
			var back := p - fwd * (bs.z * 0.5 + 2.5) + right * rng.randf_range(-bs.x * 0.3, bs.x * 0.3)
			_tree_at(Vector2(back.x, back.z), STREET_TREES if l.district != "farms" else BIG_TREES, 1.2)
		"shop":
			batch("Vung06_Item_281", front + right * (bs.x * 0.5 - 0.3), yaw, 1.5, true, 60)
			if rng.randf() < 0.5:
				batch("Vung12_Item_320", front - right * (bs.x * 0.3), rng.randf() * TAU, 0.8, true, 70)
		"industry":
			for i in rng.randi_range(1, 3):
				var q := p + right * rng.randf_range(-bs.x * 0.6, bs.x * 0.6) - fwd * (bs.z * 0.5 + 3.0)
				if free_spot(Vector2(q.x, q.z), 3.0):
					place(root, pick(["Vung10_Item_090", "Vung10_Item_091", "Vung10_Item_092", "Vung10_Item_093"]), q, yaw + PI / 2 * rng.randi_range(0, 1), 1.2, "box", 160)
			batch(pick(["Vung16_Item_087", "Vung16_Item_103", "Vung16_Item_092", "Vung06_Item_316"]), front + right * (bs.x * 0.45), yaw, 1.3, true, 70)

func _home_garage_extras(l: Dictionary) -> void:
	var yaw: float = l.yaw
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(-fwd.z, 0, fwd.x)
	var p := Vector3(l.pos.x, 0, l.pos.y)
	for side in [-1.0, 1.0]:
		place(root, "Vung12_Item_305", p + fwd * 9.0 + right * side * 6.0, 0.0, 1.0, "cyl", 80)
	batch("Vung31_Item_049", p + fwd * 8.5 + right * 7.5, yaw, 1.6, true, 60)

# =====================================================================
# restoration sites
# =====================================================================
func _site(s: Dictionary) -> void:
	var before: Node3D = s.before
	var after: Node3D = s.after
	var fp: Vector2 = s.footprint
	var id: String = s.id
	_before_state(before, fp, id)
	match id:
		"square_fountain":
			place(after, "Vung06_Item_352", Vector3.ZERO, 0.0, 2.1, "")
			_cyl_body(after, 6.4, 1.5, Vector3.ZERO)
			for i in 8:
				var a := TAU * i / 8.0
				var q := Vector3(cos(a), 0, sin(a)) * 9.5
				if i % 2 == 0:
					place(after, "Vung06_Item_278", q, a + PI / 2, 1.0, "")
				else:
					place(after, "Vung12_Item_320", q, a, 0.8, "")
		"square_bakery":
			place(after, "Vung07_Item_134", Vector3.ZERO, 0.0, 1.0, "box")
			place(after, "Vung24_Item_027", Vector3(-4, 0, -8), 0.0, 1.3, "")
			place(after, "Vung22_Item_017", Vector3(-4, 0, -8), 0.0, 1.2, "")
			place(after, "Vung24_Item_027", Vector3(4, 0, -8), 0.0, 1.3, "")
			place(after, "Vung22_Item_017", Vector3(4, 0, -8), 0.0, 1.2, "")
		"square_cafe":
			place(after, "Vung07_Item_133", Vector3.ZERO, 0.0, 1.15, "box")
			for x in [-4.5, 0.0, 4.5]:
				place(after, "Vung24_Item_028", Vector3(x, 0, -8.5), 0.0, 1.2, "")
				place(after, "Vung10_Item_037", Vector3(x, 0, -8.5), 0.0, 0.6, "")
		"square_clocktower":
			_paving_disc(after, 6.0)
			place(after, "Vung14_Item_039", Vector3.ZERO, 0.0, 0.85, "box")
		"square_park":
			_park(after, fp)
		"square_market":
			_market(after, fp)
		"harbor_pier":
			_pier_extension(after)
		"harbor_lighthouse":
			for i in 7:
				var a := TAU * i / 7.0
				place(after, pick(ROCKS), Vector3(cos(a), 0, sin(a)) * 7.5, a, rng.randf_range(1.2, 2.0), "")
			place(after, "Vung19_Item_004", Vector3.ZERO, 0.0, 1.7, "")
			_cyl_body(after, 5.0, 26.0, Vector3.ZERO)
			var beacon := OmniLight3D.new()
			beacon.light_color = Color(1.0, 0.85, 0.5); beacon.omni_range = 18.0; beacon.light_energy = 0.0
			beacon.position = Vector3(0, 24, 0)
			after.add_child(beacon)
			town.night_lights.append(beacon)
		"harbor_beachhuts":
			for i in 6:
				var x := -15.0 + i * 6.0
				place(after, "Vung24_Item_005", Vector3(x, 0, 0), 0.0, 1.9, "box")
				place(after, "Vung24_Item_004", Vector3(x + 1.5, 0, -3.5), rng.randf_range(-0.3, 0.3), 1.6, "")
		"harbor_icecream":
			place(after, "Vung06_Item_295", Vector3(0, 0, 0), 0.0, 1.6, "cyl")
			place(after, "Vung09_Item_028", Vector3(3.5, 0, 0), 0.0, 1.6, "")
			for x in [-3.0, 3.0]:
				place(after, "Vung24_Item_028", Vector3(x, 0, -3.5), 0.0, 1.2, "")
		"harbor_boats":
			_boat(after, "Vung10_Item_049", Vector3(-10, 0, 0), 0.3, 1.0)
			_boat(after, "Vung10_Item_046", Vector3(8, 0, -4), -0.4, 0.8)
			_boat(after, "Vung10_Item_035", Vector3(0, 0, 8), 1.2, 1.2)
			_boat(after, "Vung10_Item_048", Vector3(14, 0, 10), 0.8, 0.8)
		"harbor_promenade":
			for i in 5:
				var x := -16.0 + i * 8.0
				place(after, "Vung01_Item_268", Vector3(x, 0, 0), PI, 1.6, "")
				place(after, "Vung06_Item_351", Vector3(x + 4, 0, 0.5), 0.0, 1.6, "")
				if i % 2 == 0:
					place(after, pick(PALMS), Vector3(x + 2, 0, 3.0), rng.randf() * TAU, 0.8, "cyl")
		"farms_barn":
			place(after, "Vung19_Item_017", Vector3.ZERO, 0.0, 2.1, "box")
			place(after, "Vung19_Item_018", Vector3(12, 0, 4), 0.0, 1.5, "cyl")
			for i in 4:
				place(after, "Vung19_Item_019", Vector3(-9 + i * 1.9, 0, -10), 0.3 * i, 1.4, "")
			place(after, "Vung19_Item_020", Vector3(9, 0, -9), 0.0, 1.6, "")
		"farms_orchard":
			for ix in 5:
				for iz in 4:
					var q := Vector3(-14 + ix * 7.0, 0, -10.5 + iz * 7.0)
					place(after, "Vung20_Item_019", q, rng.randf() * TAU, 1.5, "cyl", 200)
		"farms_windmill":
			place(after, "Vung14_Item_040", Vector3.ZERO, 0.0, 1.5, "box")
		"farms_stand":
			place(after, "Vung14_Item_029", Vector3.ZERO, 0.0, 2.0, "box")
			for i in 4:
				place(after, pick(["Vung22_Item_069", "Vung22_Item_070", "Vung22_Item_043"]), Vector3(-2.5 + i * 1.6, 0, -2.6), rng.randf() * TAU, 1.3, "")
		"farms_pond":
			_pond(after, fp)
		"farms_greenhouse":
			_greenhouse(after, Vector3(-5.5, 0, 0))
			_greenhouse(after, Vector3(5.5, 0, 0))
		"works_warehouse":
			place(after, "Vung07_Item_084", Vector3.ZERO, PI / 2, 1.35, "box")
			for i in 3:
				place(after, "Vung10_Item_09%d" % (i + 1), Vector3(-10 + i * 3.2, 0, -9), 0.0, 1.2, "box")
		"works_sawmill":
			place(after, "Vung07_Item_029", Vector3(0, 0, 3), 0.0, 0.8, "box")   # 0.8: full size poked into the road
			for i in 3:   # log piles beside the mill, not on the Wd-We road in front of it
				place(after, "Vung16_Item_087", Vector3(7.5, 0, -4 + i * 2.5), 0.0, 1.6, "")
			place(after, "Vung16_Item_086", Vector3(-7.5, 0, -3), 0.0, 1.5, "")
		"works_garage":
			place(after, "Vung07_Item_137", Vector3.ZERO, 0.0, 0.9, "box")
		"works_bridge":
			place(after, "Vung08_Item_052", Vector3.ZERO, PI / 2, 1.0, "box")
			for i in 4:
				place(after, "Vung10_Item_09%d" % (i % 5), Vector3(-6 + (i % 2) * 3.0, 2.6 * floor(i / 2.0), 4), 0.0, 1.2, "box")
		"works_depot":
			place(after, "Vung06_Item_391", Vector3.ZERO, 0.0, 1.0, "box")
		"works_solar":
			for ix in 5:
				for iz in 8:
					place(after, "Vung12_Item_201", Vector3(-10 + ix * 5.0, 0, -16.5 + iz * 4.7), PI, 1.5, "", 160)
			for ix in 5:       # one solid strip per panel column; the aisles between them stay open
				_box_body(after, Vector3(2.6, 2.0, 36.0), Vector3(-10 + ix * 5.0, 1, 0))
		"air_hangar":
			place(after, "Vung06_Item_102", Vector3.ZERO, 0.0, 0.55, "box")
		"air_tower":
			place(after, "Vung06_Item_075", Vector3.ZERO, 0.0, 0.9, "box")
		"air_lights":
			_runway_lights(after, fp)
		"air_museum":
			place(after, "Vung06_Item_038", Vector3(0, 0, 3), 0.0, 1.1, "box")
			_vehicle(after, "aircraft_032", Vector3(-12, 0, -6), 0.6, 1.0, true)
			_vehicle(after, "military_006", Vector3(10, 0, -10), -0.5, 1.0, true)
		"air_diner":
			place(after, "Vung07_Item_168", Vector3.ZERO, 0.0, 1.0, "box")
			place(after, "Vung24_Item_028", Vector3(5, 0, -7.5), 0.0, 1.2, "")
		"air_raceloop":
			_gantry(after, fp)

func _before_state(before: Node3D, fp: Vector2, id: String) -> void:
	if id == "harbor_boats":
		_boat(before, "Vung07_Item_076", Vector3(0, -0.6, 0), 0.4, 0.8)
		_boat(before, "Vung04_Item_104", Vector3(8, 0, 6), 1.0, 1.4)
		return
	if id == "harbor_pier":
		for i in 6:
			place(before, "Vung04_Item_041", Vector3(-3.0 + (i % 2) * 6.0, -1.6, -12 + i * 4.5), 0.0, 1.0, "")
		return
	if id == "air_raceloop":
		# gantry parts stacked on the shoulder and cones on the kerbs: the loop road stays drivable
		for side in [-1.0, 1.0]:
			place(before, "Vung17_Item_169", Vector3(side * 6.2, 0, -3.0), 0.0, 1.6, "")
			place(before, "Vung17_Item_169", Vector3(side * 6.2, 0, 3.0), 0.0, 1.6, "")
		var parts := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(1.2, 0.8, 9.0)
		parts.mesh = pb; parts.material_override = mat(Color("#2d3142")); parts.position = Vector3(8.6, 0.4, 0)
		before.add_child(parts)
		_box_body(before, Vector3(1.2, 0.8, 9.0), Vector3(8.6, 0.4, 0))
		return
	if id == "air_lights":
		for x in [-80.0, 0.0, 80.0]:
			place(before, "Vung17_Item_169", Vector3(x, 0, -fp.y * 0.5), 0.0, 1.6, "")
		return
	# dusty lot with rubble, a construction fence and cones
	var dirt := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = fp
	dirt.mesh = pm
	dirt.material_override = mat(Color("#b89a72"))
	dirt.position = Vector3(0, 0.035, 0)
	dirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	before.add_child(dirt)
	var sxf: Transform3D = (before.get_parent() as Node3D).transform
	var n: int = clampi(int(fp.x * fp.y / 90.0), 1, 5)
	for i in n:
		var q := Vector3(rng.randf_range(-fp.x * 0.3, fp.x * 0.3), 0, rng.randf_range(-fp.y * 0.3, fp.y * 0.3))
		if _off_road(sxf, q, 1.0):
			place(before, pick(RUBBLE), q, rng.randf() * TAU, 1.0, "")
	for i in 3:
		var q := Vector3(rng.randf_range(-fp.x * 0.4, fp.x * 0.4), 0, rng.randf_range(-fp.y * 0.4, fp.y * 0.4))
		if _off_road(sxf, q, 0.5):
			place(before, pick(GRASS), q, rng.randf() * TAU, 1.5, "")
	var hx := fp.x * 0.5
	var hz := fp.y * 0.5
	for c in [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(hx, 0, hz)]:
		if _off_road(sxf, c, 0.4):
			place(before, "Vung17_Item_169", c, 0.0, 1.6, "")
	var x := -hx + 2.0
	while x < hx - 1.5:
		if _off_road(sxf, Vector3(x, 0, -hz), 0.6):
			place(before, "Vung16_Item_035", Vector3(x, 0, -hz), 0.0, 1.0, "")
		x += 3.2
	if _off_road(sxf, Vector3(hx * 0.6, 0, -hz - 0.8), 0.6):
		place(before, "Vung17_Item_087", Vector3(hx * 0.6, 0, -hz - 0.8), 0.0, 1.5, "")
	# No collider: the lot used to hide a 1.2 m solid box (up to 30 x 28 m) over bare dirt, the
	# "invisible walls" players kept hitting. A sleepy lot is just ground you can drive or walk across.

func _off_road(sxf: Transform3D, local: Vector3, margin: float) -> bool:
	var w := sxf * local
	return town.roads.distance_to_road(Vector2(w.x, w.z)) > margin

func _paving_disc(parent: Node3D, r: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = 0.06; cm.radial_segments = 32
	mi.mesh = cm
	var m := ShaderMaterial.new(); m.shader = load("res://world/shaders/sidewalk.gdshader")
	mi.material_override = m
	mi.position = Vector3(0, 0.04, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _park(parent: Node3D, fp: Vector2) -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = fp
	g.mesh = pm; g.material_override = mat(Color("#7fc45f")); g.position.y = 0.03
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(g)
	for v in [Vector2(fp.x, 3.0), Vector2(3.0, fp.y)]:
		var p := MeshInstance3D.new()
		var b := PlaneMesh.new(); b.size = v
		p.mesh = b; p.material_override = mat(Color("#e9dcc0")); p.position.y = 0.05
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(p)
	place(parent, "Vung09_Item_013", Vector3(-11, 0, -9), 0.0, 1.8, "cyl")
	place(parent, "Vung06_Item_264", Vector3(10, 0, 10), 0.0, 0.6, "")
	place(parent, "Vung25_Item_020", Vector3(16, 0, -12), 0.0, 1.3, "")
	for c in [Vector3(-14, 0, 12), Vector3(14, 0, -6), Vector3(-17, 0, -2), Vector3(5, 0, -15), Vector3(-5, 0, 15)]:
		place(parent, pick(MAPLES), c, rng.randf() * TAU, 1.2, "cyl")
	for i in 6:
		var a := TAU * i / 6.0 + 0.4
		place(parent, "Vung01_Item_268", Vector3(cos(a) * 5.5, 0, sin(a) * 5.5), a + PI / 2, 1.6, "")
	for i in 14:
		place(parent, pick(FLOWERS), Vector3(rng.randf_range(-fp.x * 0.45, fp.x * 0.45), 0, rng.randf_range(-fp.y * 0.45, fp.y * 0.45)), rng.randf() * TAU, 1.4, "")
	place(parent, "Vung06_Item_351", Vector3(2.5, 0, 2.5), 0.0, 1.6, "")
	place(parent, "Vung06_Item_351", Vector3(-2.5, 0, -2.5), 0.0, 1.6, "")

func _market(parent: Node3D, fp: Vector2) -> void:
	_paving_rect(parent, fp)
	var kiosks := ["Vung09_Item_034", "Vung09_Item_035", "Vung09_Item_036", "Vung09_Item_037", "Vung09_Item_038", "Vung09_Item_039"]
	for i in 6:
		var x := -15.0 + i * 6.0
		place(parent, kiosks[i], Vector3(x, 0, -9), PI, 1.1, "box")
		place(parent, "Vung14_Item_029", Vector3(x, 0, 8), 0.0, 1.8, "box")
	for i in 8:
		place(parent, pick(["Vung22_Item_043", "Vung22_Item_044", "Vung22_Item_069", "Vung19_Item_035"]), Vector3(rng.randf_range(-16, 16), 0, rng.randf_range(-3, 3)), rng.randf() * TAU, 1.3, "")
	for x in [-17.0, 17.0]:
		place(parent, pick(MAPLES), Vector3(x, 0, 0), 0.0, 1.0, "cyl")

func _paving_rect(parent: Node3D, fp: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = fp
	mi.mesh = pm
	var m := ShaderMaterial.new(); m.shader = load("res://world/shaders/sidewalk.gdshader")
	mi.material_override = m
	mi.position.y = 0.04
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _pier_extension(parent: Node3D) -> void:
	var deck := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(22, 0.4, 7)
	deck.mesh = bm; deck.material_override = mat(Color("#a7774e"))
	deck.position = Vector3(0, -0.15, 14)
	parent.add_child(deck)
	_box_body(parent, Vector3(22, 1.0, 7), Vector3(0, -0.5, 14))
	for x in [-10.0, 10.0]:
		for z in [11.0, 17.0]:
			place(parent, "Vung04_Item_041", Vector3(x, -2.4, z), 0.0, 1.0, "")
	for x in [-8.0, 8.0]:
		place(parent, "Vung06_Item_351", Vector3(x, 0.05, 16.5), 0.0, 1.6, "")
		place(parent, "Vung01_Item_268", Vector3(x * 0.5, 0.05, 17.0), PI, 1.6, "")
	place(parent, "Vung23_Item_025", Vector3(-10, 0.4, 11), 0.5, 1.5, "")

func _pond(parent: Node3D, fp: Vector2) -> void:
	var w := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = fp.x * 0.42; cm.bottom_radius = fp.x * 0.42; cm.height = 0.05; cm.radial_segments = 28
	w.mesh = cm
	w.scale = Vector3(1, 1, fp.y / fp.x)
	var m := StandardMaterial3D.new(); m.albedo_color = Color("#5cc3d6"); m.roughness = 0.05; m.metallic_specular = 0.8
	w.material_override = m
	w.position.y = 0.05
	parent.add_child(w)
	for i in 10:
		var a := TAU * i / 10.0
		var q := Vector3(cos(a) * fp.x * 0.46, 0, sin(a) * fp.y * 0.46)
		place(parent, pick(ROCKS) if i % 3 == 0 else pick(GRASS), q, a, 1.2, "")
	for i in 3:
		place(parent, "Vung23_Item_027", Vector3(-3 + i * 3, 0.05, rng.randf_range(-3, 3)), rng.randf() * TAU, 1.5, "")
	place(parent, "Vung20_Item_089", Vector3(0, 0, -fp.y * 0.5 - 1.5), 0.0, 1.3, "")

func _greenhouse(parent: Node3D, pos: Vector3) -> void:
	var glass: Material = load("res://assets/props/kit_glass.tres")
	var frame := mat(Color("#f4f1ea"))
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(8, 3, 14)
	body.mesh = bm; body.material_override = glass; body.position = pos + Vector3(0, 1.5, 0)
	parent.add_child(body)
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new(); pm.size = Vector3(8, 2, 14)
	roof.mesh = pm; roof.material_override = glass; roof.position = pos + Vector3(0, 4.0, 0)
	parent.add_child(roof)
	for z in [-7.0, -3.5, 0.0, 3.5, 7.0]:
		var f := MeshInstance3D.new()
		var fb := BoxMesh.new(); fb.size = Vector3(8.1, 0.15, 0.15)
		f.mesh = fb; f.material_override = frame; f.position = pos + Vector3(0, 3.0, z)
		parent.add_child(f)
	for i in 6:
		place(parent, pick(["Vung19_Item_039", "Vung19_Item_040", "Vung19_Item_029"]), pos + Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-6, 6)), 0.0, 2.0, "")
	_box_body(parent, Vector3(8, 4, 14), pos + Vector3(0, 2, 0))

func _runway_lights(parent: Node3D, fp: Vector2) -> void:
	var head := SphereMesh.new(); head.radius = 0.35; head.height = 0.5; head.radial_segments = 8; head.rings = 4
	head.material = town.lamp_mat
	var xfs: Array = []
	var x := -fp.x * 0.5
	while x <= fp.x * 0.5:
		for z in [-fp.y * 0.5, fp.y * 0.5]:
			xfs.append(Transform3D(Basis(), Vector3(x, 0.25, z)))
		x += 10.0
	parent.add_child(P.multimesh(head, xfs, false))

func _gantry(parent: Node3D, _fp: Vector2) -> void:
	var post := mat(Color("#2d3142"))
	for x in [-6.5, 6.5]:
		var p := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.8, 6, 0.8)
		p.mesh = b; p.material_override = post; p.position = Vector3(x, 3, 0)
		parent.add_child(p)
		_box_body(parent, Vector3(0.8, 6, 0.8), Vector3(x, 3, 0))
	var banner := MeshInstance3D.new(); var bb := BoxMesh.new(); bb.size = Vector3(14, 1.4, 0.4)
	banner.mesh = bb
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial; void fragment(){ vec2 g = floor(UV * vec2(28.0, 3.0)); float c = mod(g.x + g.y, 2.0); ALBEDO = mix(vec3(0.12), vec3(0.97), c); ROUGHNESS = 0.7; }"
	m.shader = sh
	banner.material_override = m
	banner.position = Vector3(0, 6.2, 0)
	parent.add_child(banner)
	for x in [-9.0, 9.0]:
		place(parent, "Vung17_Item_118", Vector3(x, 0, 2), 0.0, 1.5, "cyl")

# ---------------- boats & vehicles as props ----------------
func _boat(parent: Node3D, item: String, pos: Vector3, yaw: float, scale: float) -> void:
	var holder := Node3D.new()
	holder.position = pos + Vector3(0, L.WATER_Y - 0.15, 0)
	holder.set_script(load("res://world/bobber.gd"))
	parent.add_child(holder)
	place(holder, item, Vector3.ZERO, yaw, scale, "")

func _vehicle(parent: Node3D, vid: String, pos: Vector3, yaw: float, scale: float, collide: bool) -> Node3D:
	var path := "res://assets/vehicles/%s.gltf" % vid
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * scale
	parent.add_child(n)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 150.0
	if collide:
		var aabb := AABB()
		var first := true
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).transform * (mi as MeshInstance3D).get_aabb()
			aabb = b if first else aabb.merge(b)
			first = false
		var s := aabb.size * scale
		_box_body(parent, Vector3(s.x * 0.9, s.y, s.z * 0.9), pos + (aabb.get_center() * scale).rotated(Vector3.UP, yaw), yaw)
		# traffic steers round parked cars (TrafficManager)
		n.add_to_group("road_obstacle")
		n.set_meta("half", Vector2(s.x, s.z) * 0.5)
	return n

# =====================================================================
# roadblocks
# =====================================================================
## Gateway into a district that hasn't opened yet: a raised welcome arch over the road, nothing solid.
## (It used to be a concrete barrier + an invisible wall; districts are explorable before they open,
## they just have no jobs or projects yet.)
func _roadblock(n: Node3D) -> void:
	var did: String = n.get_meta("district")
	var lvl := 1
	var g := town.get_node_or_null("/root/Game")
	if g:
		lvl = int(g.find_row("districts", did).get("unlock_level", 1))
	var col := Color("#3aa6a0")
	for x in [-7.2, 7.2]:
		var post := MeshInstance3D.new(); var pb := BoxMesh.new(); pb.size = Vector3(0.35, 6.2, 0.35)
		post.mesh = pb; post.material_override = mat(Color("#fff4e0")); post.position = Vector3(x, 3.1, 0)
		n.add_child(post)
		_cyl_body(n, 0.22, 6.2, Vector3(x, 0, 0))      # posts are solid, like any lamp post
	var board := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(15.0, 1.9, 0.2)
	board.mesh = bm; board.material_override = mat(col); board.position = Vector3(0, 5.6, 0)
	n.add_child(board)
	for sgn in [1.0, -1.0]:
		var lbl := Label3D.new()
		lbl.text = "%s\nopens at Town Level %d" % [town.get_district_name(did), lvl]
		lbl.font_size = 64; lbl.pixel_size = 0.012; lbl.outline_size = 10
		lbl.modulate = Color("#fff4e0"); lbl.outline_modulate = Color("#2d3142")
		lbl.position = Vector3(0, 5.6, sgn * 0.12)
		lbl.rotation.y = 0.0 if sgn > 0 else PI
		n.add_child(lbl)
	for x in [-8.6, 8.6]:
		place(n, "Vung17_Item_118", Vector3(x, 0, 0.8), 0.0, 1.4, "")    # flower tubs at the kerbs

# =====================================================================
# runway
# =====================================================================
func _runway() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(290, 30)
	mi.mesh = pm
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
void fragment(){
	vec2 uv = UV;
	vec3 c = vec3(0.27,0.28,0.31);
	float edge = step(abs(uv.y - 0.06), 0.008) + step(abs(uv.y - 0.94), 0.008);
	float center = step(abs(uv.y - 0.5), 0.006) * step(fract(uv.x * 24.0), 0.5) * step(0.06, uv.x) * step(uv.x, 0.94);
	float thr = step(abs(fract(uv.y * 8.0) - 0.5), 0.3) * (step(uv.x, 0.035) + step(0.965, uv.x)) * step(0.1, uv.y) * step(uv.y, 0.9);
	c = mix(c, vec3(0.96), clamp(edge + center + thr, 0.0, 1.0));
	ALBEDO = c; ROUGHNESS = 0.9;
}"""
	m.shader = sh
	mi.material_override = m
	mi.position = Vector3(75, 0.03, -203)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

# =====================================================================
# street furniture: lamps, benches, hydrants, bins, bus shelters
# =====================================================================
func _street_furniture() -> void:
	var pool := QuadMesh.new(); pool.size = Vector2(9, 9); pool.orientation = PlaneMesh.FACE_Y
	var pm := ShaderMaterial.new(); pm.shader = load("res://world/shaders/glow_pool.gdshader")
	pool.material = pm
	town.night_materials.append(pm)
	var bulb := SphereMesh.new(); bulb.radius = 0.28; bulb.height = 0.45; bulb.radial_segments = 8; bulb.rings = 4
	bulb.material = town.lamp_mat
	var pools: Array = []
	var bulbs: Array = []
	for e in L.EDGES:
		if e[2] != "town":
			continue
		var a: Vector2 = L.NODES[e[0]]
		var b: Vector2 = L.NODES[e[1]]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var len := a.distance_to(b)
		var off: float = L.ROAD_WIDTH[e[2]] * 0.5 + 0.9
		var t := 14.0
		var sg := 1.0
		var k := 0
		while t < len - 12.0:
			var p2: Vector2 = a + dir * t + side * sg * off
			var p := Vector3(p2.x, 0.09, p2.y)
			var face := atan2(-side.x * sg, -side.y * sg) + PI
			batch("Vung06_Item_351", p, face, 1.6, true, 140)
			bulbs.append(Transform3D(Basis(), p + Vector3(0, 5.0, 0)))
			pools.append(Transform3D(Basis(), Vector3(p.x, 0.13, p.z)))
			tree_cols.append([p2, 0.6])
			_cyl_body(statics, 0.18, 4.0, Vector3(p.x, 0, p.z))
			var mid: Vector2 = a + dir * (t + 9.0) + side * sg * (off + 0.6)
			var mp := Vector3(mid.x, 0.09, mid.y)
			match k % 4:
				0: batch("Vung01_Item_268", mp, face + PI, 1.6, true, 70)
				1: batch("Vung06_Item_281", mp, face, 1.5, true, 60)
				2: batch("Vung06_Item_280", mp, face, 1.8, true, 60)
				3: batch("Vung12_Item_320", mp, rng.randf() * TAU, 0.6, true, 70)
			k += 1
			t += 22.0
			sg = -sg
	root.add_child(P.multimesh(pool, pools, false))
	root.add_child(P.multimesh(bulb, bulbs, false))
	for s in town.spots.get("bus_stop", []):
		var yaw: float = s.yaw
		var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
		var right := Vector3(-fwd.z, 0, fwd.x)
		var q: Vector3 = s.pos + right * 4.2
		if town.roads.distance_to_road(Vector2(q.x, q.z)) < 3.0:
			continue
		place(root, "Vung06_Item_276", q, yaw - PI / 2, 1.0, "box", 120)
		tree_cols.append([Vector2(q.x, q.z), 3.0])

func _plaza() -> void:
	var fp := Vector2(70 - 1.0, 60 - 1.0)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = fp
	mi.mesh = pm
	var m := ShaderMaterial.new(); m.shader = load("res://world/shaders/sidewalk.gdshader")
	m.set_shader_parameter("paving", Color("#e9d6b8"))
	mi.material_override = m
	mi.position = Vector3(0, 0.025, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	for c in [Vector2(-22, -18), Vector2(22, -18), Vector2(-22, 18), Vector2(22, 18)]:
		_tree_at(c, MAPLES, 1.3, true)
		for i in 6:
			var a := TAU * i / 6.0
			batch(pick(FLOWERS), Vector3(c.x + cos(a) * 3.0, 0, c.y + sin(a) * 3.0), a, 1.5, false, 60)
	for x in [-26.0, -13.0, 13.0, 26.0]:
		batch("Vung01_Item_268", Vector3(x, 0, -6.0), 0.0, 1.6, true, 70)
		batch("Vung01_Item_268", Vector3(x, 0, 6.0), PI, 1.6, true, 70)
	for c in [Vector2(-30, 0), Vector2(30, 0), Vector2(0, -26), Vector2(0, 26)]:
		batch(LAMP, Vector3(c.x, 0, c.y), 0.0, 1.6, true, 140)
		_cyl_body(statics, 0.18, 4.0, Vector3(c.x, 0, c.y))
	# lawns with flowers and hedges either side of the fountain
	for sx in [-1.0, 1.0]:
		var lawn := MeshInstance3D.new()
		var lp := PlaneMesh.new(); lp.size = Vector2(12, 22)
		lawn.mesh = lp; lawn.material_override = mat(Color("#86c868"))
		lawn.position = Vector3(sx * 22.0, 0.045, 0)
		lawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lawn)
		for z in [-9.5, -3.0, 3.0, 9.5]:
			batch("Vung20_Item_090", Vector3(sx * 28.3, 0, z), PI / 2, 1.0, true, 80)
		for i in 18:
			batch(pick(FLOWERS), Vector3(sx * 22.0 + rng.randf_range(-5, 5), 0, rng.randf_range(-10, 10)), rng.randf() * TAU, 1.5, false, 60)
		_tree_at(Vector2(sx * 22.0, 0), MAPLES, 1.4, true)
	# little fair carts & planters on the plaza
	place(root, "Vung09_Item_024", Vector3(-12, 0, 14), 0.4, 1.7, "cyl", 90)
	place(root, "Vung09_Item_027", Vector3(12, 0, -14), -0.5, 1.7, "cyl", 90)
	place(root, "Vung09_Item_029", Vector3(13, 0, 15), 2.6, 1.7, "cyl", 90)
	for c in [Vector2(-12, -24), Vector2(12, -24), Vector2(-12, 24), Vector2(12, 24)]:
		place(root, "Vung12_Item_320", Vector3(c.x, 0, c.y), rng.randf() * TAU, 1.0, "cyl", 90)

# =====================================================================
# farms: fields with crops, fences, animals
# =====================================================================
const SOIL_GAP := 1.0     # m of grass between a field's soil and a road's edge

## Inside a building lot's footprint (grown by margin)? Fields leave houses and their yards alone.
func _in_lot(p: Vector2, margin: float) -> bool:
	for l in town.lots:
		var lp: Vector2 = l.pos
		var hs: Vector2 = (l.size as Vector2) * 0.5 + Vector2(margin, margin)
		if lp.distance_to(p) > hs.length():
			continue
		var d := (p - lp).rotated(float(l.yaw))
		if absf(d.x) <= hs.x and absf(d.y) <= hs.y:
			return true
	return false
const FENCE_GAP := 1.2

## A straight run of 2.2 m fence sections from a to b (axis-aligned). Sections that would sit on or
## hang over a road are left out (an open gateway where the road goes through).
func _fence_line(item: String, a: Vector2, b: Vector2) -> void:
	var dir := (b - a).normalized()
	var yaw := 0.0 if absf(dir.x) > 0.5 else PI / 2
	var n := int(a.distance_to(b) / 2.2)
	for i in n:
		var c := a + dir * (i * 2.2 + 1.1)
		var ok := true
		for q in [c - dir * 1.1, c, c + dir * 1.1]:
			if town.roads.distance_to_road(q) < FENCE_GAP or _in_lot(q, 1.0):
				ok = false
		if not ok:
			continue
		var at := Vector3(c.x, 0, c.y)
		batch(item, at, yaw, 1.0, true, 90)

## One fenced field of `crop` filling rect r (already clear of roads and lots).
func _field(r: Rect2, crop: String, soil: Material) -> void:
	var c := r.get_center()
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = r.size
	mi.mesh = pm; mi.material_override = soil
	mi.position = Vector3(c.x, 0.03, c.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var x := r.position.x + 1.25
	while x < r.end.x - 0.5:
		var z := r.position.y + 1.0
		while z < r.end.y - 0.5:
			if town.roads.distance_to_road(Vector2(x, z)) > 2.0 and not _in_lot(Vector2(x, z), 2.0):
				batch(crop, Vector3(x + rng.randf_range(-0.2, 0.2), 0, z), rng.randf() * TAU, rng.randf_range(1.3, 1.7), false, 90)
			z += 1.6
		x += 2.5
	tree_cols.append([c, max(r.size.x, r.size.y) * 0.55])
	var fence := "Vung20_Item_084"
	var p := r.position - Vector2(1, 1)
	var e := r.end + Vector2(1, 1)
	_fence_line(fence, Vector2(p.x, p.y), Vector2(e.x, p.y))
	_fence_line(fence, Vector2(p.x, e.y), Vector2(e.x, e.y))
	_fence_line(fence, Vector2(p.x, p.y), Vector2(p.x, e.y))
	_fence_line(fence, Vector2(e.x, p.y), Vector2(e.x, e.y))

## The design's field rectangles were drawn by hand; roads and house lots now cross some of them.
## Keep the biggest clean rectangle(s) inside each (1 m grid, the classic largest-rectangle-in-a-
## histogram search), so fields stay tidy rectangles that never sit on a road or under a house.
func _clean_field_rects(r: Rect2) -> Array:
	var nx := int(r.size.x)
	var nz := int(r.size.y)
	var ok := []
	for ix in nx:
		var col := []
		for iz in nz:
			var q := r.position + Vector2(ix + 0.5, iz + 0.5)
			col.append(town.roads.distance_to_road(q) > SOIL_GAP + 1.2 and not _in_lot(q, 1.5))
		ok.append(col)
	var out := []
	for pass_ in 2:
		var best := Rect2i()
		var best_a := 0
		var hgt := PackedInt32Array()
		hgt.resize(nx)
		for iz in nz:
			for ix in nx:
				hgt[ix] = hgt[ix] + 1 if ok[ix][iz] else 0
			for ix in nx:
				if hgt[ix] == 0:
					continue
				var h := hgt[ix]
				var x0 := ix
				while x0 > 0 and hgt[x0 - 1] >= h:
					x0 -= 1
				var x1 := ix
				while x1 < nx - 1 and hgt[x1 + 1] >= h:
					x1 += 1
				var area := (x1 - x0 + 1) * h
				if area > best_a:
					best_a = area
					best = Rect2i(x0, iz - h + 1, x1 - x0 + 1, h)
		if best_a < 140 or best.size.x < 7 or best.size.y < 7:
			break
		out.append(Rect2(r.position + Vector2(best.position), Vector2(best.size)))
		for ix in range(best.position.x - 2, best.end.x + 2):
			for iz in range(best.position.y - 2, best.end.y + 2):
				if ix >= 0 and ix < nx and iz >= 0 and iz < nz:
					ok[ix][iz] = false
	return out

func _farm_fields() -> void:
	var fields := [
		[Rect2(-245, -165, 60, 40), "Vung19_Item_032"],
		[Rect2(-150, -170, 50, 30), "Vung19_Item_030"],
		[Rect2(-245, -120, 30, 30), "Vung19_Item_039"],
		[Rect2(-160, 5, 38, 25), "Vung19_Item_038"],
		[Rect2(-245, 25, 40, 22), "Vung19_Item_031"],
	]
	var soil := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment(){ float r = 0.5 + 0.5 * sin(wp.x * 3.14159 / 1.25); ALBEDO = mix(vec3(0.45,0.33,0.22), vec3(0.58,0.43,0.29), smoothstep(0.3,0.7,r)); ROUGHNESS = 1.0; }"""
	soil.shader = sh
	for f in fields:
		for r in _clean_field_rects(f[0]):
			_field(r, f[1], soil)
	var pad := Rect2(-252, -74, 20, 24)   # west of the Ff crossroads (the old pen fenced both country roads)
	var animals := ["Vung23_Item_010", "Vung23_Item_008", "Vung23_Item_009", "Vung23_Item_022", "Vung23_Item_001"]
	for i in 14:
		var q := Vector3(rng.randf_range(pad.position.x + 2, pad.end.x - 2), 0, rng.randf_range(pad.position.y + 2, pad.end.y - 2))
		batch(animals[i % animals.size()], q, rng.randf() * TAU, 1.3, true, 80)
	var t2 := pad.position.x
	while t2 < pad.end.x:
		batch("Vung20_Item_085", Vector3(t2 + 1.05, 0, pad.position.y), 0.0, 1.0, true, 90)
		batch("Vung20_Item_085", Vector3(t2 + 1.05, 0, pad.end.y), 0.0, 1.0, true, 90)
		t2 += 2.1
	t2 = pad.position.y
	while t2 < pad.end.y:
		batch("Vung20_Item_085", Vector3(pad.position.x, 0, t2 + 1.05), PI / 2, 1.0, true, 90)
		batch("Vung20_Item_085", Vector3(pad.end.x, 0, t2 + 1.05), PI / 2, 1.0, true, 90)
		t2 += 2.1
	tree_cols.append([pad.get_center(), 18.0])
	for i in 10:
		var q := Vector2(rng.randf_range(-250, -120), rng.randf_range(-240, 80))
		if free_spot(q, 2.0):
			batch(pick(["Vung19_Item_019", "Vung19_Item_020", "Vung19_Item_026"]), Vector3(q.x, 0, q.y), rng.randf() * TAU, 1.5, true, 90)

# =====================================================================
# beach & harbor water
# =====================================================================
func _beach() -> void:
	var x := -235.0
	var i := 0
	while x < 240.0:
		var cz := TownWorld.coast_z(x)
		var z := cz - rng.randf_range(7.0, 24.0)
		var p := Vector2(x, z)
		var near_site := false
		for id in ["harbor_beachhuts", "harbor_icecream", "harbor_lighthouse", "harbor_promenade", "harbor_pier", "works_depot", "works_solar"]:
			var s: Dictionary = town.sites[id]
			if Vector2(s.pos.x, s.pos.z).distance_to(p) < 24.0:
				near_site = true
		if abs(x) < 8.0 or near_site:
			x += 9.0
			continue
		var q := Vector3(x, 0, z)
		match i % 5:
			0:
				batch(pick(["Vung24_Item_027", "Vung24_Item_028", "Vung24_Item_021"]), q, 0.0, 1.4, true, 90)
				batch("Vung24_Item_004", q + Vector3(1.4, 0, 0.6), rng.randf_range(-0.4, 0.4), 1.6, true, 70)
				batch("Vung24_Item_003", q + Vector3(-1.2, 0.02, 0.4), rng.randf_range(-0.4, 0.4), 1.5, false, 70)
			1:
				_tree_at(Vector2(x, z - 6.0), PALMS, 0.9, true)
			2:
				batch("Vung24_Item_019", q, 0.0, 2.0, true, 60)
				batch("Vung24_Item_013", q + Vector3(1, 0, 1), 0.0, 1.5, true, 60)
			3:
				_tree_at(Vector2(x, z - 4.0), PALMS, 0.8, true)
				batch(pick(ROCKS), q + Vector3(2, 0, 4), rng.randf() * TAU, 1.0, true, 90)
			4:
				batch("Vung24_Item_011", q, rng.randf() * TAU, 1.5, true, 60)
				batch("Vung24_Item_002", Vector3(x + 3, L.WATER_Y + 0.05, cz + 8.0), rng.randf() * TAU, 1.5, false, 90)
		x += rng.randf_range(6.0, 10.0)
		i += 1
	place(root, "Vung24_Item_010", Vector3(-90, 0, TownWorld.coast_z(-90) - 12), PI, 1.2, "box", 160)

func _harbor_water() -> void:
	var spots := [[Vector3(-30, 0, 216), 0.2, "Vung10_Item_049"], [Vector3(30, 0, 222), -0.6, "Vung10_Item_046"],
		[Vector3(55, 0, 214), 1.6, "Vung10_Item_035"], [Vector3(-150, 0, 228), 0.9, "Vung10_Item_048"],
		[Vector3(120, 0, 226), -1.2, "Vung10_Item_049"], [Vector3(-100, 0, 240), 0.4, "Vung10_Item_046"]]
	for s in spots:
		_boat(root, s[2], s[0], s[1], 0.9)
	var deck := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(3, 0.3, 16)
	deck.mesh = bm; deck.material_override = mat(Color("#a7774e")); deck.position = Vector3(-30, -0.4, 206)
	root.add_child(deck)
	for z in [200.0, 206.0, 212.0]:
		place(root, "Vung04_Item_041", Vector3(-31.5, -2.4, z), 0.0, 1.0, "")
		place(root, "Vung04_Item_041", Vector3(-28.5, -2.4, z), 0.0, 1.0, "")
	for i in 6:
		batch("Vung23_Item_025", Vector3(rng.randf_range(-200, 200), 0.05, TownWorld.coast_z(0) - rng.randf_range(4, 20)), rng.randf() * TAU, 1.5, false, 60)

# =====================================================================
# airfield displays & sky
# =====================================================================
func _airfield_displays() -> void:
	var node := Node3D.new(); node.name = "Aircraft"; root.add_child(node)
	_vehicle(node, "aircraft_027", Vector3(-10, 0, -150), PI * 0.5, 1.0, true)
	_vehicle(node, "aircraft_021", Vector3(5, 0, -152), PI * 0.5, 1.0, true)
	_vehicle(node, "aircraft_017", Vector3(110, 0, -152), PI * 0.5, 1.0, true)
	_vehicle(node, "aircraft_025", Vector3(185, 0, -150), 0.3, 1.0, true)
	_vehicle(node, "aircraft_002", Vector3(10, 0, -223), PI * 0.5, 0.5, true)   # 0.8 wingspan covered the loop road
	_vehicle(node, "aircraft_011", Vector3(150, 0, -224), -PI * 0.5, 1.0, true)
	_vehicle(node, "aircraft_029", Vector3(-55, 0, -222), PI * 0.5, 1.0, true)
	place(node, "Vung06_Item_389", Vector3(-62, 0, -184), 0.0, 0.6, "", 200)
	_vehicle(node, "aircraft_033", Vector3(-62, 1.7, -184), 0.4, 1.0, false)
	for b in [["aircraft_003", Vector3(-200, 45, -120)], ["aircraft_008", Vector3(-160, 38, 20)], ["aircraft_008", Vector3(120, 50, -60)],
			["aircraft_003", Vector3(60, 55, 120)], ["aircraft_007", Vector3(30, 75, -40)]]:
		var h := Node3D.new()
		h.position = b[1]
		h.set_script(load("res://world/bobber.gd"))
		h.set("amplitude", 1.6)
		h.set("speed", 0.25)
		node.add_child(h)
		_vehicle(h, b[0], Vector3.ZERO, rng.randf() * TAU, 1.0, false)
	# extra hangars, fuel tanks and small planes wherever the apron is free
	var cands := [Vector2(-15, -108), Vector2(15, -108), Vector2(65, -108), Vector2(130, -108), Vector2(165, -108),
		Vector2(215, -108), Vector2(240, -108), Vector2(-90, -145), Vector2(-50, -112), Vector2(85, -150), Vector2(215, -150)]
	var k := 0
	for c in cands:
		if not free_spot(c, 8.0):
			continue
		var north: bool = c.y > -130.0
		var yaw := 0.0 if north else PI
		match k % 3:
			0:
				place(node, "Vung06_Item_314", Vector3(c.x, 0, c.y), yaw, 1.15, "box", 220)
			1:
				place(node, "Vung06_Item_310", Vector3(c.x, 0, c.y), yaw + PI / 2, 1.3, "box", 220)
				_vehicle(node, "aircraft_023", Vector3(c.x + 12, 0, c.y), yaw + PI / 2, 1.0, true)
			2:
				for j in 3:
					place(node, "Vung06_Item_357", Vector3(c.x - 6 + j * 6, 0, c.y), yaw, 0.35, "cyl", 200)
		tree_cols.append([c, 12.0])
		k += 1
	_vehicle(node, "military_004", Vector3(172, 0, -150), -0.4, 1.0, true)
	_vehicle(node, "military_001", Vector3(130, 0, -152), 0.3, 1.0, true)
	place(node, "Vung06_Item_396", Vector3(230, 0, -150), 0.0, 1.0, "cyl", 300)

func _parked_cars() -> void:
	var node := Node3D.new(); node.name = "ParkedCars"; root.add_child(node)
	var spots: Array = town.spots.get("parking", [])
	var i := 0
	for s in spots:
		if s.district == "airfield":
			continue
		if i % 3 == 2:
			i += 1
			continue
		var model: String = PARKED[rng.randi() % PARKED.size()]
		i += 1
		# no parking at bus stops: a car beside the shelter left a gap that looked passable and wasn't
		if town.spots.get("bus_stop", []).any(func(b): return GP.flat_dist(b.pos, s.pos) < 12.0):
			continue
		_vehicle(node, model, s.pos, s.yaw, 1.0, true)

# =====================================================================
# trees, bushes, grass, rocks
# =====================================================================
func _tree_at(p: Vector2, set: Array, scale := 1.0, force := false) -> void:
	if not force and not free_spot(p, 1.5):
		return
	var item := pick(set)
	var target := 6.5
	if set == MAPLES: target = 7.5
	elif set == BIG_TREES or set == PINES: target = 9.0
	elif set == PALMS: target = 8.0
	var h: float = max(P.size(item).y, 1.0)
	var s := clampf(target / h, 0.5, 2.0) * scale * rng.randf_range(0.85, 1.15)
	batch(item, Vector3(p.x, 0, p.y), rng.randf() * TAU, s, true, 220)
	tree_cols.append([p, 2.0])
	var tm := P.get_mesh(item)
	if tm:
		_cyl_body(statics, _trunk_radius(tm, s), 4.0, Vector3(p.x, 0, p.y))

func _trees_and_nature() -> void:
	for e in L.EDGES:
		if e[2] != "town" and e[2] != "country":
			continue
		var a: Vector2 = L.NODES[e[0]]
		var b: Vector2 = L.NODES[e[1]]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var len := a.distance_to(b)
		var off: float = L.ROAD_WIDTH[e[2]] * 0.5 + (L.SIDEWALK + 2.2 if e[2] == "town" else 4.0)
		var t := 18.0
		while t < len - 14.0:
			for sg in [-1.0, 1.0]:
				var p: Vector2 = a + dir * (t + rng.randf_range(-2, 2)) + side * sg * off
				var d := town.get_district_at(Vector3(p.x, 0, p.y))
				var set: Array = MAPLES if d == "square" and rng.randf() < 0.5 else (STREET_TREES if d != "farms" else BIG_TREES)
				if rng.randf() < 0.7:
					_tree_at(p, set, 0.95)
			t += rng.randf_range(12.0, 18.0)
	var budget := {"square": 60, "harbor": 60, "farms": 220, "works": 90, "airfield": 70}
	for d in budget:
		var r: Rect2 = L.DISTRICTS[d].rect
		var placed := 0
		var tries := 0
		while placed < budget[d] and tries < budget[d] * 25:
			tries += 1
			var c := Vector2(rng.randf_range(r.position.x + 6, r.end.x - 6), rng.randf_range(r.position.y + 6, r.end.y - 6))
			if abs(c.x) > 246 or c.y < -246 or c.y > 178:
				continue
			if town.get_district_at(Vector3(c.x, 0, c.y)) != d:
				continue
			var set: Array = BIG_TREES
			match d:
				"farms": set = BIG_TREES + PINES
				"harbor": set = PALMS + STREET_TREES
				"works": set = PINES + BIG_TREES
				"square": set = MAPLES + STREET_TREES
				"airfield": set = STREET_TREES
			var n := rng.randi_range(2, 5)
			for k in n:
				var p := c + Vector2(rng.randf_range(-7, 7), rng.randf_range(-7, 7))
				if free_spot(p, 2.0):
					_tree_at(p, set, 1.0)
					placed += 1
			if free_spot(c + Vector2(4, 4), 1.0):
				batch(pick(BUSHES), Vector3(c.x + 4, 0, c.y + 4), rng.randf() * TAU, 1.3, true, 90)
	var garden := Rect2(L.MANSION.pos - L.MANSION.size * 0.5, L.MANSION.size)
	for i in 7000:
		var p := Vector2(rng.randf_range(-250, 250), rng.randf_range(-250, 178))
		if town.roads.distance_to_road(p) < 3.5 or Rect2(-92, -250, 334, 100).has_point(p) or Rect2(-37, -32, 74, 64).has_point(p):
			continue
		var blocked := false
		for l in town.lots:
			var ls: Vector2 = l.size
			if (l.pos as Vector2).distance_to(p) < max(ls.x, ls.y) * 0.55:
				blocked = true
				break
		if blocked:
			continue
		var beach := p.y > TownWorld.coast_z(p.x) - 30.0
		var r := rng.randf()
		if garden.has_point(p):                     # Nan's drive and terrace: no weeds
			pick(GRASS); rng.randf(); rng.randf()   # same number of rolls, so the rest of town stays put
			continue
		if beach:
			if r < 0.2:
				batch(pick(ROCKS), Vector3(p.x, 0, p.y), rng.randf() * TAU, rng.randf_range(0.3, 0.6), false, 70)
			continue
		if r < 0.62:
			batch(pick(GRASS), Vector3(p.x, 0, p.y), rng.randf() * TAU, rng.randf_range(1.0, 1.6), false, 55)
		elif r < 0.9:
			batch(pick(FLOWERS), Vector3(p.x, 0, p.y), rng.randf() * TAU, rng.randf_range(1.1, 1.6), false, 55)
		else:
			batch(pick(ROCKS), Vector3(p.x, 0, p.y), rng.randf() * TAU, rng.randf_range(0.3, 0.8), false, 80)

func _backdrop() -> void:
	for i in 1300:
		var side := rng.randi() % 3
		var p := Vector2.ZERO
		match side:
			0: p = Vector2(rng.randf_range(-320, 320), rng.randf_range(-320, -256))
			1: p = Vector2(rng.randf_range(-320, -256), rng.randf_range(-320, 175))
			2: p = Vector2(rng.randf_range(256, 320), rng.randf_range(-320, 175))
		var h := town.height_at(p.x, p.y)
		var set := PINES if rng.randf() < 0.6 else BIG_TREES
		batch(pick(set), Vector3(p.x, h - 0.3, p.y), rng.randf() * TAU, rng.randf_range(1.4, 2.2), false, 0)
	for i in 220:
		var side := rng.randi() % 3
		var p := Vector2.ZERO
		match side:
			0: p = Vector2(rng.randf_range(-250, 250), rng.randf_range(-251, -244))
			1: p = Vector2(rng.randf_range(-251, -244), rng.randf_range(-250, 170))
			2: p = Vector2(rng.randf_range(244, 251), rng.randf_range(-250, 170))
		if free_spot(p, 2.0):
			_tree_at(p, PINES + BIG_TREES, 1.1, true)
