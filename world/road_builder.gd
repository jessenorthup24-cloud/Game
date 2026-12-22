class_name RoadBuilder
extends RefCounted
## Builds procedural road meshes (asphalt ribbons with markings, sidewalks, intersection patches)
## and the road graph (densified centerlines + AStar3D) from TownLayout.

const L := preload("res://world/town_layout.gd")
const ROAD_Y := 0.03
const PATCH_Y := 0.032
const WALK_Y := 0.09
const PLATE_Y := 0.02
const STEP := 8.0

var node_pos := {}            # name -> Vector3
var node_edges := {}          # name -> Array of edge indices
var trims := {}               # "edge_idx:end" -> trim distance
var points := PackedVector3Array()
var edges: Array[Vector2i] = []
var point_district := PackedStringArray()
var astar := AStar3D.new()
var seg_list: Array = []       # [Vector3 a, Vector3 b, width, kind] for nearest/queries

func _init() -> void:
	for n in L.NODES:
		var p: Vector2 = L.NODES[n]
		node_pos[n] = Vector3(p.x, 0, p.y)
		node_edges[n] = []
	for i in L.EDGES.size():
		var e = L.EDGES[i]
		node_edges[e[0]].append(i)
		node_edges[e[1]].append(i)
	for n in node_edges:
		var w := 0.0
		for ei in node_edges[n]:
			w = max(w, _width(L.EDGES[ei][2]))
		var deg: int = node_edges[n].size()
		var t := 0.0 if deg <= 1 else w * 0.5 + (L.SIDEWALK if _has_town(n) else 0.5)
		for ei in node_edges[n]:
			trims["%d:%s" % [ei, n]] = t
	_build_graph()

func _width(kind: String) -> float:
	return L.ROAD_WIDTH.get(kind, 8.0)

func _has_town(n: String) -> bool:
	for ei in node_edges[n]:
		if L.EDGES[ei][2] == "town":
			return true
	return false

# ---------------- graph ----------------
func _build_graph() -> void:
	var idx_of := {}
	for n in node_pos:
		idx_of[n] = points.size()
		points.append(node_pos[n])
	for e in L.EDGES:
		var a: Vector3 = node_pos[e[0]]
		var b: Vector3 = node_pos[e[1]]
		seg_list.append([a, b, _width(e[2]), e[2]])
		var steps := int(max(1, ceil(a.distance_to(b) / STEP)))
		var prev: int = idx_of[e[0]]
		for s in range(1, steps):
			var p := a.lerp(b, float(s) / steps)
			points.append(p)
			edges.append(Vector2i(prev, points.size() - 1))
			prev = points.size() - 1
		edges.append(Vector2i(prev, idx_of[e[1]]))
	for i in points.size():
		astar.add_point(i, points[i])
	for e in edges:
		astar.connect_points(e.x, e.y, true)

func nearest_point_index(pos: Vector3) -> int:
	return astar.get_closest_point(Vector3(pos.x, 0, pos.z))

func nearest_road_point(pos: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := INF
	var p := Vector3(pos.x, 0, pos.z)
	for s in seg_list:
		var q := Geometry3D.get_closest_point_to_segment(p, s[0], s[1])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d; best = q
	return best

func distance_to_road(pos: Vector2) -> float:
	var p := Vector3(pos.x, 0, pos.y)
	var bd := INF
	for s in seg_list:
		var q := Geometry3D.get_closest_point_to_segment(p, s[0], s[1])
		bd = min(bd, q.distance_to(p) - s[2] * 0.5)
	return bd

func get_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := nearest_point_index(from)
	var b := nearest_point_index(to)
	var path := astar.get_point_path(a, b)
	var out := PackedVector3Array()
	var f := nearest_road_point(from)
	out.append(f)
	for p in path:
		if out.size() == 1 and p.distance_to(f) < 2.0:
			continue
		out.append(p)
	var t := nearest_road_point(to)
	if out[out.size() - 1].distance_to(t) > 1.0:
		out.append(t)
	return out

# ---------------- meshes ----------------
func build_meshes(road_mat: Material, walk_mat: Material, plate_mat: Material) -> Array[MeshInstance3D]:
	var st_road := SurfaceTool.new(); st_road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_walk := SurfaceTool.new(); st_walk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_plate := SurfaceTool.new(); st_plate.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in L.EDGES.size():
		var e = L.EDGES[i]
		var kind: String = e[2]
		var a: Vector3 = node_pos[e[0]]
		var b: Vector3 = node_pos[e[1]]
		var dir := (b - a).normalized()
		var len := a.distance_to(b)
		var ta: float = trims["%d:%s" % [i, e[0]]]
		var tb: float = trims["%d:%s" % [i, e[1]]]
		var a2 := a + dir * ta
		var b2 := b - dir * tb
		var w := _width(kind)
		var side := Vector3(-dir.z, 0, dir.x)  # right-hand side
		var y := ROAD_Y if kind != "pier" else 0.25
		var kind_code: float = {"town": 0.0, "country": 1.0, "pier": 2.0, "loop": 3.0}[kind]
		_quad(st_road, a2 - side * w * 0.5, a2 + side * w * 0.5, b2 + side * w * 0.5, b2 - side * w * 0.5, y,
			Vector2(0, ta), Vector2(1, ta), Vector2(1, len - tb), Vector2(0, len - tb), kind_code)
		if kind == "town":
			for sgn in [-1.0, 1.0]:
				var inner: Vector3 = side * sgn * w * 0.5
				var outer: Vector3 = side * sgn * (w * 0.5 + L.SIDEWALK)
				# top
				_quad(st_walk, a2 + inner, a2 + outer, b2 + outer, b2 + inner, WALK_Y,
					Vector2(0, 0), Vector2(1, 0), Vector2(1, len), Vector2(0, len), 0.0, sgn < 0)
				# curb face
				_curb(st_walk, a2 + inner, b2 + inner, sgn < 0)
	# intersection patches
	for n in node_pos:
		var deg: int = node_edges[n].size()
		if deg < 2:
			if deg == 1:
				_cap(st_road, n)
			continue
		var c: Vector3 = node_pos[n]
		var pts := PackedVector2Array()
		var plate := PackedVector2Array()
		var town := _has_town(n)
		var pier := false
		for ei in node_edges[n]:
			var e = L.EDGES[ei]
			var other: String = e[1] if e[0] == n else e[0]
			var d: Vector3 = (node_pos[other] - c).normalized()
			var s := Vector3(-d.z, 0, d.x)
			var t: float = trims["%d:%s" % [ei, n]]
			var w := _width(e[2])
			pier = pier or e[2] == "pier"
			for sg in [-1.0, 1.0]:
				var p: Vector3 = c + d * t + s * sg * w * 0.5
				pts.append(Vector2(p.x, p.z))
				var p2: Vector3 = c + d * t + s * sg * (w * 0.5 + L.SIDEWALK)
				plate.append(Vector2(p2.x, p2.z))
		var wmax := 0.0
		for ei in node_edges[n]:
			wmax = max(wmax, _width(L.EDGES[ei][2]))
		if deg == 2:
			var circ := PackedVector2Array()
			for k in 16:
				var ang := TAU * k / 16.0
				circ.append(Vector2(c.x + cos(ang) * wmax * 0.5, c.z + sin(ang) * wmax * 0.5))
			_poly(st_road, circ, PATCH_Y - 0.001, 4.0)
		# one stub quad per incoming road (centre -> trimmed end): clean square crossings, zebra stripes in town
		for ei in node_edges[n]:
			var e2 = L.EDGES[ei]
			var oth: String = e2[1] if e2[0] == n else e2[0]
			var d2: Vector3 = (node_pos[oth] - c).normalized()
			var s2 := Vector3(-d2.z, 0, d2.x)
			var t2: float = trims["%d:%s" % [ei, n]]
			var w2 := _width(e2[2])
			var code := 5.0 if (town and deg >= 3 and e2[2] == "town") else 4.0
			_quad(st_road, c - s2 * w2 * 0.5, c + s2 * w2 * 0.5, c + d2 * t2 + s2 * w2 * 0.5, c + d2 * t2 - s2 * w2 * 0.5, PATCH_Y,
				Vector2(0, 0), Vector2(1, 0), Vector2(1, t2), Vector2(0, t2), code, false, w2 * 0.5)
		if deg == 2 and not pier:
			_bend(st_road, n)
		if town:
			var ph := Geometry2D.convex_hull(plate)
			_poly(st_plate, ph, PLATE_Y + (0.0 if not pier else 0.0), 0.0)
	var out: Array[MeshInstance3D] = []
	for pair in [[st_road, road_mat, "Roads"], [st_walk, walk_mat, "Sidewalks"], [st_plate, plate_mat, "Corners"]]:
		var st: SurfaceTool = pair[0]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = pair[2]
		mi.mesh = st.commit()
		mi.material_override = pair[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mi)
	return out

## Where a road just turns a corner: carry its paint round in an arc, so the edge and centre lines (or
## the race loop's kerbs) run on without a gap. Laid over the plain asphalt of the junction patch.
func _bend(st: SurfaceTool, n: String) -> void:
	var c: Vector3 = node_pos[n]
	var dirs := []
	var kinds := []
	for ei in node_edges[n]:
		var e = L.EDGES[ei]
		var other: String = e[1] if e[0] == n else e[0]
		dirs.append((node_pos[other] - c).normalized())
		kinds.append(e[2])
	if kinds[0] == "pier" or kinds[1] == "pier" or _width(kinds[0]) != _width(kinds[1]):
		return
	var t: float = trims["%d:%s" % [node_edges[n][0], n]]
	var w := _width(kinds[0])
	var code: float = {"town": 0.0, "country": 1.0, "loop": 3.0}[kinds[0]]
	var p0: Vector3 = c + dirs[0] * t
	var p1: Vector3 = c + dirs[1] * t
	var turn: float = (-(dirs[0] as Vector3)).signed_angle_to(dirs[1], Vector3.UP)
	var steps := maxi(1, int(ceil(absf(turn) / 0.12)))
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var v := 0.0
	var prev := p0
	var centre := Vector3.ZERO
	var straight := absf(turn) < 0.02
	if not straight:
		var into := -(dirs[0] as Vector3)
		var nrm := Vector3.UP.cross(into) * signf(turn)          # towards the inside of the turn
		centre = p0 + nrm * (t / tan(absf(turn) * 0.5))
	for i in steps + 1:
		var k := float(i) / steps
		var p := p0.lerp(p1, k)
		var f := (p1 - p0).normalized()
		if not straight:
			p = centre + (p0 - centre).rotated(Vector3.UP, turn * k)
			f = (-(dirs[0] as Vector3)).rotated(Vector3.UP, turn * k)
		var s := Vector3(-f.z, 0, f.x)
		var l := p - s * w * 0.5
		var r := p + s * w * 0.5
		if i > 0:
			var v1 := v + prev.distance_to(p)
			_quad(st, prev_l, prev_r, r, l, PATCH_Y + 0.002, Vector2(0, v), Vector2(1, v), Vector2(1, v1), Vector2(0, v1), code)
			v = v1
		prev = p
		prev_l = l
		prev_r = r

func _quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, y: float,
		u0: Vector2, u1: Vector2, u2: Vector2, u3: Vector2, code: float, flip := false, extra := 0.0) -> void:
	var v := [Vector3(p0.x, y, p0.z), Vector3(p1.x, y, p1.z), Vector3(p2.x, y, p2.z), Vector3(p3.x, y, p3.z)]
	var uv := [u0, u1, u2, u3]
	var order := [0, 2, 1, 0, 3, 2] if not flip else [0, 1, 2, 0, 2, 3]
	# make sure triangles face up
	# Godot front faces are clockwise: make sure the triangles face up.
	var nrm: Vector3 = (v[order[1]] - v[order[0]]).cross(v[order[2]] - v[order[0]])
	if nrm.y > 0:
		order = [order[0], order[2], order[1], order[3], order[5], order[4]]
	for k in order:
		st.set_uv(uv[k]); st.set_uv2(Vector2(code, extra)); st.set_color(Color(1, 1, 1))
		st.add_vertex(v[k])

func _curb(st: SurfaceTool, a: Vector3, b: Vector3, flip: bool) -> void:
	var v := [Vector3(a.x, 0.0, a.z), Vector3(b.x, 0.0, b.z), Vector3(b.x, WALK_Y, b.z), Vector3(a.x, WALK_Y, a.z)]
	var order := [0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]
	for k in order:
		st.set_uv(Vector2(0, 0)); st.set_uv2(Vector2(1, 0)); st.set_color(Color(0.8, 0.8, 0.8))
		st.add_vertex(v[k])

func _poly(st: SurfaceTool, hull: PackedVector2Array, y: float, code: float) -> void:
	if hull.size() < 3:
		return
	var c := Vector2.ZERO
	for p in hull:
		c += p
	c /= hull.size()
	for i in hull.size():
		var p0 := hull[i]
		var p1 := hull[(i + 1) % hull.size()]
		var tri := [Vector3(c.x, y, c.y), Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y)]
		var nrm: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
		if nrm.y > 0:
			tri = [tri[0], tri[2], tri[1]]
		for v in tri:
			st.set_uv(Vector2(0.5, 0)); st.set_uv2(Vector2(code, 0)); st.set_color(Color(1, 1, 1))
			st.add_vertex(v)

func _cap(st: SurfaceTool, n: String) -> void:
	# rounded end cap for dead ends
	var ei: int = node_edges[n][0]
	var e = L.EDGES[ei]
	if e[2] == "pier":
		return
	var other: String = e[1] if e[0] == n else e[0]
	var c: Vector3 = node_pos[n]
	var d: Vector3 = (c - node_pos[other]).normalized()
	var w := _width(e[2]) * 0.5
	var pts := PackedVector2Array()
	for k in 9:
		var ang := -PI / 2 + PI * k / 8.0
		var dir := d.rotated(Vector3.UP, ang)
		pts.append(Vector2(c.x + dir.x * w, c.z + dir.z * w))
	_poly(st, pts, PATCH_Y, 4.0)
