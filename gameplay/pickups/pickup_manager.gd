extends Node3D
## Sticker pickups, scenic viewpoints (cinematic + postcard photo) and POI proximity
## (restoration sites, home garage).

const STICKER_RADIUS := 3.6
const VIEW_RADIUS := 6.0
const RESTORE_RADIUS := 14.0
const GARAGE_RADIUS := 9.0

var player: PlayerVehicle
var cam: CameraRig
var _stickers := {}        # id -> Node3D
var _views := {}           # id -> {node, spot}
var _sites := {}           # id -> {node, pos, district}
var _garage_pos: Variant = null
var _poi := ["", ""]
var _busy := false
var _check_t := 0.0

func setup(p: PlayerVehicle, c: CameraRig) -> void:
	player = p
	cam = c
	_spawn_all()
	Events.district_unlocked.connect(func(_d): _spawn_all())
	Events.restoration_completed.connect(_on_restored)
	Events.collectible_found.connect(func(id): _remove_sticker(id))

func _spawn_all() -> void:
	var unlocked := GP.unlocked_districts()
	for s in GP.spots("sticker"):
		var id: String = s.get("id", "")
		if id == "" or _stickers.has(id) or Game.collectibles.has(id):
			continue
		if not unlocked.has(s.get("district", GP.district_at(s.pos))):
			continue
		var n := _make_sticker(id)
		n.add_to_group("gp_marker")
		add_child(n)
		n.global_position = s.pos
		_stickers[id] = n
	for s in GP.spots("viewpoint"):
		var id: String = s.get("id", "")
		if id == "" or _views.has(id) or Game.viewpoints.has(id):
			continue
		if not unlocked.has(s.get("district", GP.district_at(s.pos))):
			continue
		var r := Markers.ring(VIEW_RADIUS, Color(0.45, 0.85, 1.0), "camera", true)
		add_child(r)
		r.global_position = s.pos
		_views[id] = {"node": r, "spot": s}
	var t := GP.town()
	if t and t.has_method("get_restoration_sites"):
		for site in t.get_restoration_sites():
			var id: String = site.get("id", "")
			if id == "" or _sites.has(id) or not unlocked.has(site.get("district", "")):
				continue
			var mk: Node3D = null
			if not Game.is_restored(id):
				mk = Markers.icon_sprite("hammer", 1.8)
				mk.add_to_group("gp_marker")
				add_child(mk)
				mk.global_position = site.pos + Vector3.UP * 7.0
				var tw := mk.create_tween().set_loops()
				tw.tween_property(mk, "position:y", mk.position.y + 0.5, 1.2).set_trans(Tween.TRANS_SINE)
				tw.tween_property(mk, "position:y", mk.position.y, 1.2).set_trans(Tween.TRANS_SINE)
			_sites[id] = {"node": mk, "pos": site.pos, "district": site.get("district", "")}
	var g := GP.spots("home_garage")
	if not g.is_empty():
		_garage_pos = g[0].pos

func _make_sticker(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = id
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position.y = 2.0
	root.add_child(spin)
	var row := Game.find_row("collectibles", id)
	var icon_name: String = str(row.get("icon", "star"))
	var tex: Texture2D = null
	for pth in ["res://assets/ui/stickers/%s.png" % id, str(row.get("texture", ""))]:
		if pth != "" and ResourceLoader.exists(pth):
			tex = load(pth)
			break
	if tex == null:
		tex = GP.icon(icon_name)
	if tex == null:
		tex = GP.icon("star")
	# card: cream rounded-ish slab with the sticker on both faces
	var card := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 2.2, 0.1)
	card.mesh = bm
	card.material_override = GP.mat(Color(1.0, 0.96, 0.88))
	spin.add_child(card)
	for side in [1.0, -1.0]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.95, 1.95)
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		q.material_override = m
		q.position.z = 0.06 * side
		if side < 0:
			q.rotation.y = PI
		spin.add_child(q)
	var glow := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.7
	cm.bottom_radius = 1.7
	cm.height = 0.02
	glow.mesh = cm
	var gm := GP.mat(Color(1.0, 0.9, 0.5, 0.3), true)
	glow.material_override = gm
	glow.position.y = 0.05
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	root.set_meta("t", randf() * 10.0)
	return root

func _process(delta: float) -> void:
	for id in _stickers:
		var n: Node3D = _stickers[id]
		var t: float = n.get_meta("t") + delta
		n.set_meta("t", t)
		var s := n.get_node("Spin") as Node3D
		s.rotation.y = t * 1.8
		s.position.y = 2.0 + sin(t * 2.4) * 0.25

func _physics_process(delta: float) -> void:
	if player == null or _busy:
		return
	var pp := GP.actor_pos(player)       # the car, or you on foot
	for id in _stickers.keys():
		if GP.flat_dist(_stickers[id].global_position, pp) < STICKER_RADIUS:
			_collect_sticker(id)
	for id in _views.keys():
		var v: Dictionary = _views[id]
		if GP.flat_dist(v.node.global_position, pp) < VIEW_RADIUS and player.kmh < 40.0 and not _on_a_job():
			_take_photo(id)
			return
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.2
		_check_poi(pp)

## Photos take the wheel for a moment: not in the middle of a job. The spot will still be there after.
func _on_a_job() -> bool:
	var jm: Variant = get_parent().get("jobs")
	return jm != null and not jm.active.is_empty()

func _check_poi(pp: Vector3) -> void:
	var kind := ""
	var pid := ""
	var mansion: Node3D = get_parent().get_node_or_null("Mansion")
	if _garage_pos != null and GP.flat_dist(_garage_pos, pp) < GARAGE_RADIUS:
		kind = "garage"
		pid = "home"
	elif mansion and GP.flat_dist(mansion.global_position, pp) < 30.0:
		kind = "mansion"
		pid = "home"
	else:
		var bd := RESTORE_RADIUS
		for id in _sites:
			if Game.is_restored(id):
				continue
			if not Game.is_district_unlocked(str(Game.find_row("restorations", id).get("district", "square"))) and not GP.debug_all_districts:
				continue      # district not open yet: nothing to restore here (yet)
			var d := GP.flat_dist(_sites[id].pos, pp)
			if d < bd:
				bd = d
				kind = "restoration"
				pid = id
	if kind != _poi[0] or pid != _poi[1]:
		_poi = [kind, pid]
		Events.poi_nearby.emit(kind, pid)

func _collect_sticker(id: String) -> void:
	var n: Node3D = _stickers[id]
	_stickers.erase(id)
	Game.find_collectible(id)
	GP.sfx("item_box", n.global_position, -2.0)
	GP.sfx("coin_pickup", n.global_position, -6.0, 1.3)
	GP.haptic(30, 0.4)
	VehicleFX.sparkle(self, n.global_position + Vector3.UP * 1.6, Color(1.0, 0.85, 0.35), 30)
	var spin := n.get_node("Spin") as Node3D
	var tw := n.create_tween()
	tw.tween_property(spin, "position:y", 4.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(spin, "rotation:y", spin.rotation.y + TAU * 2, 0.5)
	tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)

func _remove_sticker(id: String) -> void:
	if _stickers.has(id):
		_stickers[id].queue_free()
		_stickers.erase(id)

func _take_photo(id: String) -> void:
	_busy = true
	var v: Dictionary = _views[id]
	_views.erase(id)
	var ring: Node3D = v.node
	var spot: Dictionary = v.spot
	var yaw: float = float(spot.get("yaw", player.rotation.y))
	var look_at: Vector3 = spot.pos + Basis(Vector3.UP, yaw) * Vector3(0, 0, -26.0)
	var prev_ap = player.autopilot
	player.input_enabled = false
	player.release_touch()
	player.autopilot = func(_d): return {"throttle": 0.0, "steer": 0.0, "brake": true}
	ring.pop_out_free()
	cam.focus_on(look_at, 4.2, 36.0, 26.0)
	Events.toast.emit("What a view! Say cheese...", "camera")
	await get_tree().create_timer(2.6).timeout
	# hide UI layers for a clean postcard
	var hidden := []
	for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if cl.visible:
			cl.visible = false
			hidden.append(cl)
	for mk in get_tree().get_nodes_in_group("gp_marker"):
		if mk is Node3D and mk.visible:
			mk.visible = false
			hidden.append(mk)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var img: Image = null
	if DisplayServer.get_name() != "headless":
		img = get_viewport().get_texture().get_image()
	for cl in hidden:
		if is_instance_valid(cl):
			cl.visible = true
	var path := "user://photos/%s.png" % id
	if img and not img.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://photos"))
		if img.get_width() > 720:
			img.resize(720, int(img.get_height() * 720.0 / img.get_width()), Image.INTERPOLATE_BILINEAR)
		img.save_png(path)
		Events.photo_taken.emit(path)
	_flash()
	Audio.ui("photo")
	GP.haptic(40, 0.5)
	Game.find_viewpoint(id)
	await get_tree().create_timer(1.4).timeout
	player.autopilot = prev_ap
	player.input_enabled = not GP.on_foot   # (a parked car stays parked)
	_busy = false

func _flash() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var r := ColorRect.new()
	r.color = Color(1, 1, 1, 0.85)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(r)
	add_child(layer)
	var tw := r.create_tween()
	tw.tween_property(r, "color:a", 0.0, 0.45)
	tw.tween_callback(layer.queue_free)

func _on_restored(id: String) -> void:
	if _sites.has(id):
		var mk = _sites[id].node
		if mk and is_instance_valid(mk):
			var tw: Tween = mk.create_tween()
			tw.tween_property(mk, "scale", Vector3.ONE * 0.01, 0.3)
			tw.tween_callback(mk.queue_free)
		_sites[id].node = null
		# camera, smoke and sparkles are the town's restore cinematic (Town._restore_animation)
