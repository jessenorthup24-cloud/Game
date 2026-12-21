extends Node3D
## QA: instance Town and look at it like the game camera (55 deg pitch, ~26 m) or custom via env vars.
## Env: CAM_X, CAM_Z (target), CAM_DIST, CAM_PITCH, CAM_YAW, TOD
var town: Node3D
func _ready() -> void:
	town = load("res://world/Town.tscn").instantiate()
	town.time_scale = 0.0
	add_child(town)
	var tod := OS.get_environment("TOD")
	if tod != "": town.set_time_of_day(float(tod))
	var cam := Camera3D.new()
	cam.fov = 38
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(cam)
	var tx := float(OS.get_environment("CAM_X")) if OS.get_environment("CAM_X") != "" else -70.0
	var tz := float(OS.get_environment("CAM_Z")) if OS.get_environment("CAM_Z") != "" else 37.0
	var dist := float(OS.get_environment("CAM_DIST")) if OS.get_environment("CAM_DIST") != "" else 26.0
	var pitch := deg_to_rad(float(OS.get_environment("CAM_PITCH")) if OS.get_environment("CAM_PITCH") != "" else 55.0)
	var yaw := deg_to_rad(float(OS.get_environment("CAM_YAW")) if OS.get_environment("CAM_YAW") != "" else 0.0)
	var target := Vector3(tx, 0, tz)
	var off := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw) * dist
	cam.far = 2000.0
	cam.look_at_from_position(target + off, target, Vector3.UP)
	if OS.get_environment("NOFOG") != "":
		town.env.fog_enabled = false
	if OS.get_environment("API_TEST") != "":
		_api_test()
	if OS.get_environment("RESTORE_ALL") != "":
		for site in town.get_restoration_sites():
			town.set_restored(site.id, true, false)
		for d in ["harbor", "farms", "works", "airfield"]:
			town.set_district_unlocked(d, true, false)
	_report.call_deferred()

func _report() -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var rs := RenderingServer
	print("PERF draw_calls=", rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" objects=", rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		" primitives=", rs.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		" nodes=", get_tree().get_node_count())

func _api_test() -> void:
	var t = town
	print("spawn ", t.get_spawn_transform())
	print("district at 0,0: ", t.get_district_at(Vector3.ZERO), " harbor? ", t.get_district_at(Vector3(0, 0, 120)))
	var kinds := ["house", "shop", "post_office", "home_garage", "repair_garage", "fire_station", "hospital", "police_station", "bus_stop", "farm", "market", "construction", "park", "beach", "crowd", "parking", "breakdown", "smoke", "sticker", "viewpoint"]
	for k in kinds:
		var by := {}
		for s in t.get_spots(k):
			by[s.district] = by.get(s.district, 0) + 1
		print("spots ", k, " ", by)
	var r: PackedVector3Array = t.get_route(Vector3(-70, 0, 37), Vector3(200, 0, -150))
	print("route pts ", r.size(), " first ", r[0], " last ", r[r.size() - 1])
	var g: Dictionary = t.get_road_graph()
	print("graph ", g.points.size(), " pts ", g.edges.size(), " edges")
	print("sites ", t.get_restoration_sites().size())
	print("minimap ", t.get_minimap())
	print("rand ", t.random_road_point("harbor"))
	for k in ["sticker", "viewpoint", "bus_stop", "house", "breakdown", "crowd", "farm", "construction"]:
		for sp in t.get_spots(k):
			var p := Vector2(sp.pos.x, sp.pos.z)
			for l in t.lots:
				var ls: Vector2 = l.size
				if (l.pos as Vector2).distance_to(p) < min(ls.x, ls.y) * 0.5:
					print("BLOCKED ", sp.id, " by lot ", l.kind, " ", l.pos)
			for id in t.sites:
				var st: Dictionary = t.sites[id]
				var fp: Vector2 = st.footprint
				if k in ["sticker", "viewpoint"] and Vector2(st.pos.x, st.pos.z).distance_to(p) < min(fp.x, fp.y) * 0.45:
					print("BLOCKED ", sp.id, " by site ", id)
			for tc in t.decor.tree_cols:
				if k in ["sticker", "viewpoint"] and (tc[0] as Vector2).distance_to(p) < 1.2 and tc[1] < 5.0:
					print("TREE ", sp.id)
	t.set_restored("square_fountain", true, true)
	t.set_district_unlocked("harbor", true, true)
