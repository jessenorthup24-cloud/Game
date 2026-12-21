extends Node3D
## Flat stand-in town implementing the World API (DESIGN.md) so gameplay can be built and
## tested before Agent A's res://world/Town.tscn lands. Grid roads every 50 m.

const HALF := 150.0
const STEP := 50.0
const ROAD_W := 9.0

var _astar := AStar3D.new()
var _points := PackedVector3Array()
var _edges: Array[Vector2i] = []
var _spots := {}
var _tod := 0.42
var _unlocked := {"square": true, "harbor": true, "farms": true, "works": true, "airfield": true}
var day_speed := 0.0

func _ready() -> void:
	add_to_group("town")
	_build_env()
	_build_ground()
	_build_graph()
	_build_blocks()
	_build_spots()

func _process(delta: float) -> void:
	if day_speed > 0.0:
		set_time_of_day(fmod(_tod + delta * day_speed, 1.0))

func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.8, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.82)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)

func _build_ground() -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HALF * 2 + 40, 1, HALF * 2 + 40)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	sb.add_child(cs)
	add_child(sb)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF * 2 + 40, HALF * 2 + 40)
	g.mesh = pm
	g.material_override = GP.mat(Color(0.55, 0.75, 0.42))
	add_child(g)
	var road_mat := GP.mat(Color(0.36, 0.37, 0.42))
	var line_mat := GP.mat(Color(1.0, 0.95, 0.8), true)
	var c := -HALF
	while c <= HALF + 0.1:
		for horiz in [true, false]:
			var r := MeshInstance3D.new()
			var rm := PlaneMesh.new()
			rm.size = Vector2(HALF * 2 + ROAD_W, ROAD_W) if horiz else Vector2(ROAD_W, HALF * 2 + ROAD_W)
			r.mesh = rm
			r.material_override = road_mat
			r.position = Vector3(0, 0.02, c) if horiz else Vector3(c, 0.025, 0)
			add_child(r)
			var l := MeshInstance3D.new()
			var lm := PlaneMesh.new()
			lm.size = Vector2(HALF * 2, 0.2) if horiz else Vector2(0.2, HALF * 2)
			l.mesh = lm
			l.material_override = line_mat
			l.position = Vector3(0, 0.035, c) if horiz else Vector3(c, 0.035, 0)
			add_child(l)
		c += STEP
	# a kerb ramp + low step to test ground following
	var ramp := StaticBody3D.new()
	var rcs := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(8, 0.5, 14)
	rcs.shape = rb
	ramp.add_child(rcs)
	ramp.position = Vector3(25, -0.05, 12)
	ramp.rotation_degrees = Vector3(6, 0, 0)
	var rmi := MeshInstance3D.new()
	var rbm := BoxMesh.new()
	rbm.size = rb.size
	rmi.mesh = rbm
	rmi.material_override = GP.mat(Color(0.8, 0.7, 0.55))
	ramp.add_child(rmi)
	add_child(ramp)

func _build_graph() -> void:
	var idx := {}
	var n := int(HALF * 2 / STEP) * 2 + 1      # points every STEP/2
	var sub := STEP / 2.0
	var id := 0
	for i in n:
		for j in n:
			var x := -HALF + i * sub
			var z := -HALF + j * sub
			var on_road := is_equal_approx(fmod(x + HALF, STEP), 0.0) or is_equal_approx(fmod(z + HALF, STEP), 0.0)
			if not on_road:
				continue
			var p := Vector3(x, 0.05, z)
			idx[Vector2i(i, j)] = id
			_points.append(p)
			_astar.add_point(id, p)
			id += 1
	for k in idx:
		for d in [Vector2i(1, 0), Vector2i(0, 1)]:
			var k2: Vector2i = k + d
			if idx.has(k2):
				var a: Vector3 = _points[idx[k]]
				var b: Vector3 = _points[idx[k2]]
				# only along road lines
				if is_equal_approx(a.x, b.x) and is_equal_approx(fmod(a.x + HALF, STEP), 0.0) or is_equal_approx(a.z, b.z) and is_equal_approx(fmod(a.z + HALF, STEP), 0.0):
					_astar.connect_points(idx[k], idx[k2])
					_edges.append(Vector2i(idx[k], idx[k2]))

func _build_blocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cols := [Color(0.98, 0.8, 0.6), Color(0.95, 0.65, 0.55), Color(0.7, 0.85, 0.9), Color(0.98, 0.92, 0.7), Color(0.8, 0.9, 0.75)]
	var bx := -HALF + STEP / 2.0
	while bx < HALF:
		var bz := -HALF + STEP / 2.0
		while bz < HALF:
			if not (absf(bx) < 30 and absf(bz) < 30) and rng.randf() < 0.85:
				var sz := Vector3(rng.randf_range(12, 22), rng.randf_range(5, 14), rng.randf_range(12, 22))
				var sb := StaticBody3D.new()
				var cs := CollisionShape3D.new()
				var b := BoxShape3D.new()
				b.size = sz
				cs.shape = b
				sb.add_child(cs)
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = sz
				mi.mesh = bm
				mi.material_override = GP.mat(cols[rng.randi() % cols.size()])
				sb.add_child(mi)
				sb.position = Vector3(bx + rng.randf_range(-4, 4), sz.y / 2, bz + rng.randf_range(-4, 4))
				add_child(sb)
			bz += STEP
		bx += STEP
	# boundary walls
	for s in [[Vector3(0, 1, -HALF - 12), Vector3(HALF * 2 + 30, 2, 1)], [Vector3(0, 1, HALF + 12), Vector3(HALF * 2 + 30, 2, 1)], [Vector3(-HALF - 12, 1, 0), Vector3(1, 2, HALF * 2 + 30)], [Vector3(HALF + 12, 1, 0), Vector3(1, 2, HALF * 2 + 30)]]:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = s[1]
		cs.shape = b
		sb.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = s[1]
		mi.mesh = bm
		mi.material_override = GP.mat(Color(0.9, 0.85, 0.75))
		sb.add_child(mi)
		sb.position = s[0]
		add_child(sb)

func _build_spots() -> void:
	var kinds := ["house", "shop", "post_office", "home_garage", "repair_garage", "fire_station", "hospital", "police_station", "bus_stop", "farm", "market", "construction", "park", "beach", "crowd", "parking", "breakdown", "smoke", "sticker", "viewpoint"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for k in kinds:
		_spots[k] = []
		var count := 8 if k in ["house", "sticker", "bus_stop", "breakdown", "smoke", "crowd"] else 3
		if k == "sticker":
			count = 40
		elif k == "viewpoint":
			count = 10
		elif k == "home_garage":
			count = 1
		for i in count:
			var road_i := rng.randi_range(0, int(HALF * 2 / STEP))
			var c := -HALF + road_i * STEP
			var along := rng.randf_range(-HALF + 10, HALF - 10)
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var horiz := rng.randf() < 0.5
			var off := 7.5 if not k in ["breakdown", "sticker", "viewpoint", "crowd", "bus_stop"] else (2.5 if k == "breakdown" else 0.0)
			if k == "bus_stop":
				off = 2.2
			var p := Vector3(along, 0.0, c + off * side) if horiz else Vector3(c + off * side, 0.0, along)
			var yaw := 0.0 if horiz else PI / 2
			var id := "%s_%d" % [k, i]
			var d := get_district_at(p)
			if k == "sticker":
				var dist_names := ["square", "harbor", "farms", "works", "airfield"]
				d = dist_names[i / 8]
				id = "st_%s_%d" % [d, i % 8 + 1]
			elif k == "viewpoint":
				var dist_names := ["square", "harbor", "farms", "works", "airfield"]
				d = dist_names[i / 2]
				id = "vp_%s_%d" % [d, i % 2 + 1]
			if k == "home_garage":
				p = Vector3(0, 0, 8)
				yaw = 0.0
			_spots[k].append({"id": id, "pos": p, "yaw": yaw, "district": d})

# ------------------------------------------------------------------ World API
func get_spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 8))

func get_district_at(pos: Vector3) -> String:
	if absf(pos.x) < 60 and absf(pos.z) < 60:
		return "square"
	if pos.x > 60 and pos.z < 60:
		return "harbor"
	if pos.z > 60 and pos.x > -60:
		return "farms"
	if pos.x < -60 and pos.z > -60:
		return "works"
	return "airfield"

func set_district_unlocked(id: String, unlocked: bool, _animate := false) -> void:
	_unlocked[id] = unlocked

func get_spots(kind: String, district := "") -> Array:
	var out := []
	for s in _spots.get(kind, []):
		if district == "" or s.district == district:
			out.append(s)
	return out

func get_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _astar.get_closest_point(from)
	var b := _astar.get_closest_point(to)
	var path := _astar.get_point_path(a, b)
	var out := PackedVector3Array()
	out.append(nearest_road_point(from))
	for p in path:
		out.append(p)
	out.append(to)
	return out

func nearest_road_point(pos: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	for e in _edges:
		var a := _points[e.x]
		var b := _points[e.y]
		var p := Geometry3D.get_closest_point_to_segment(pos, a, b)
		var d := p.distance_squared_to(pos)
		if d < bd:
			bd = d
			best = p
	return best

func random_road_point(_district := "") -> Vector3:
	return _points[randi() % _points.size()]

func get_road_graph() -> Dictionary:
	return {"points": _points, "edges": _edges}

func get_restoration_sites() -> Array:
	return [{"id": "square_fountain", "district": "square", "pos": Vector3(20, 0, -20), "title": "Fountain"},
		{"id": "square_bakery", "district": "square", "pos": Vector3(-20, 0, 20), "title": "Bakery"}]

func set_restored(_id: String, _restored: bool, _animate := false) -> void:
	pass

func get_minimap() -> Dictionary:
	return {}

func set_time_of_day(t: float) -> void:
	_tod = t
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		var night := t < 0.25 or t > 0.8
		sun.light_energy = 0.15 if night else 1.0

func get_time_of_day() -> float:
	return _tod
