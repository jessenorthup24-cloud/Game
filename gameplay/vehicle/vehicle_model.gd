class_name VehicleModel
extends Node3D
## Visual model of a vehicle: loads the catalog glTF (or a cute placeholder), finds wheels,
## measures its size, and animates wheels + lights. Forward is -Z, origin at ground center.

var model_id := ""
var size := Vector3(1.9, 1.5, 4.4)        # x width, y height, z length
var center := Vector3(0, 0.75, 0)         # AABB center in local space
var aabb := AABB()
var wheels: Array = []                    # [{node, base:Transform3D, front:bool, radius:float}]
var wheel_base := 2.6
var is_bike := false
var placeholder := false

var _spin := 0.0
var _head_mat: StandardMaterial3D
var _tail_mat: StandardMaterial3D
var _lights_on := false
var _brake := false
var _hazard := false
var _hazard_t := 0.0
var _head_spot: SpotLight3D

static var _scene_cache := {}

func setup(id: String, tint := Color(0.98, 0.55, 0.45), with_spot := false) -> void:
	model_id = id
	for c in get_children():
		c.queue_free()
	wheels.clear()
	var entry := VehicleDB.model_entry(id) if id != "" else {}
	var inst: Node3D = null
	var path: String = entry.get("scene", "")
	if path != "" and ResourceLoader.exists(path):
		var ps: PackedScene = _scene_cache.get(path)
		if ps == null:
			ps = load(path)
			_scene_cache[path] = ps
		if ps:
			inst = ps.instantiate()
	if inst == null:
		inst = _build_placeholder(tint)
		placeholder = true
	inst.name = "Model"
	add_child(inst)
	_measure(inst)
	_find_wheels(inst)
	is_bike = size.x < 1.2
	_build_lights(with_spot)

func _measure(root: Node3D) -> void:
	var first := true
	var box := AABB()
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf := _rel_xform(m, self)
		var a := xf * m.mesh.get_aabb()
		if first:
			box = a
			first = false
		else:
			box = box.merge(a)
	if first:
		box = AABB(Vector3(-0.95, 0, -2.2), Vector3(1.9, 1.5, 4.4))
	aabb = box
	size = box.size
	center = box.get_center()

static func _rel_xform(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## The direction a wheel's geometry is thinnest in (its axle), in the wheel node's own space:
## the smallest principal axis of its vertices. ZERO if there's too little to go on.
static var _axis_cache := {}
static func _thin_axis(mis: Array, w: Node3D) -> Vector3:
	var key := ""
	for m in mis:
		key += "%d:%s;" % [(m as MeshInstance3D).mesh.get_instance_id() if (m as MeshInstance3D).mesh else 0, _rel_xform(m, w) if m != w else ""]
	if _axis_cache.has(key):
		return _axis_cache[key]
	var v := _thin_axis_calc(mis, w)
	_axis_cache[key] = v
	return v

static func _thin_axis_calc(mis: Array, w: Node3D) -> Vector3:
	var pts := PackedVector3Array()
	for m in mis:
		var mesh: Mesh = (m as MeshInstance3D).mesh
		if mesh == null:
			continue
		var xf: Transform3D = _rel_xform(m, w) if m != w else Transform3D.IDENTITY
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var step := maxi(1, vs.size() / 1500)
			for i in range(0, vs.size(), step):
				pts.append(xf * vs[i])
	if pts.size() < 12:
		return Vector3.ZERO
	var mean := Vector3.ZERO
	for q in pts:
		mean += q
	mean /= pts.size()
	var cxx := 0.0; var cyy := 0.0; var czz := 0.0; var cxy := 0.0; var cxz := 0.0; var cyz := 0.0
	for q in pts:
		var d := q - mean
		cxx += d.x * d.x; cyy += d.y * d.y; czz += d.z * d.z
		cxy += d.x * d.y; cxz += d.x * d.z; cyz += d.y * d.z
	var tr := cxx + cyy + czz
	# power iteration on (tr·I - C): its biggest eigenvector is C's smallest
	var m := Basis(Vector3(tr - cxx, -cxy, -cxz), Vector3(-cxy, tr - cyy, -cyz), Vector3(-cxz, -cyz, tr - czz))
	var v := Vector3(1, 0.1, 0.1).normalized()
	for i in 40:
		v = (m * v).normalized()
	# only trust it if the wheel really is a disc (clearly thinner along v than across)
	var along := 0.0
	var across := 0.0
	for q in pts:
		var d := q - mean
		var t := d.dot(v)
		along += t * t
		across += (d - v * t).length_squared() * 0.5
	if along > across * 0.7:
		return Vector3.ZERO
	return v

func _find_wheels(root: Node3D) -> void:
	var zs := []
	var nodes: Array = []
	for n in root.find_children("Wheel*", "Node3D", true, false):
		# skip wheel sub-meshes nested in another wheel node
		var p := n.get_parent()
		var nested := false
		while p and p != root:
			if str(p.name).begins_with("Wheel"):
				nested = true
				break
			p = p.get_parent()
		if not nested:
			nodes.append(n)
	for w in nodes:
		var nm := str(w.name)
		var front := nm.begins_with("Wheel_FL") or nm.begins_with("Wheel_FR") or nm == "Wheel_F" or nm.begins_with("Wheel_F_") or nm.begins_with("Wheel_F.")
		var r := 0.35
		var mis: Array = []
		if w is MeshInstance3D:
			mis.append(w)
		mis.append_array(w.find_children("*", "MeshInstance3D", true, false))
		# the hub: where the wheel's geometry actually is, in the wheel node's own space. Some packs put
		# the node origin off-centre, and spinning about the origin made those wheels wobble.
		var hub := Vector3.ZERO
		var have := false
		var box := AABB()
		for m in mis:
			if m.mesh:
				var a: AABB = _rel_xform(m, w) * m.mesh.get_aabb() if m != w else m.mesh.get_aabb()
				box = a if not have else box.merge(a)
				have = true
		if have:
			hub = box.get_center()
			r = maxf(box.size.y, box.size.z) * 0.5 * w.scale.y
		# the axle and the steering axis, expressed in the wheel's parent space (some models have
		# rotated intermediate nodes; spinning about the parent's X there made the wheels wobble)
		var pb := Basis.IDENTITY
		if w.get_parent() is Node3D:
			pb = _rel_xform(w.get_parent() as Node3D, self).basis.orthonormalized()
		var axle := (pb.inverse() * Vector3.RIGHT).normalized()
		var up := (pb.inverse() * Vector3.UP).normalized()
		var base: Transform3D = w.transform
		# Some models ship with the front wheels already turned (or tilted): the tyre's real axle isn't
		# the car's axle, so spinning it about the car's axle made it wobble like a loose wheel.
		# Find the tyre's own axle from its shape (the direction it's thinnest in) and turn the wheel
		# straight before animating it.
		if have:
			var geo_axle := _thin_axis(mis, w)
			if geo_axle != Vector3.ZERO:
				var real := (base.basis * geo_axle).normalized()
				if real.dot(axle) < 0.0:
					real = -real
				var ang := real.angle_to(axle)
				if ang > deg_to_rad(1.5) and ang < deg_to_rad(40.0):
					var fix := Basis(real.cross(axle).normalized(), ang)
					var c := base * hub
					base = Transform3D(fix, c - fix * c) * base
					w.transform = base
		wheels.append({"node": w, "base": base, "front": front, "radius": maxf(r, 0.12), "hub": hub, "axle": axle, "up": up})
		zs.append(_rel_xform(w, self).origin.z)
	if zs.size() >= 2:
		wheel_base = absf(zs.max() - zs.min())
	else:
		wheel_base = size.z * 0.6

func _build_placeholder(tint: Color) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.name = "Body"
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 0.6, 4.1)
	body.mesh = bm
	body.position = Vector3(0, 0.65, 0)
	body.material_override = GP.mat(tint)
	root.add_child(body)
	var cab := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.55, 0.55, 2.0)
	cab.mesh = cm
	cab.position = Vector3(0, 1.2, 0.25)
	cab.material_override = GP.mat(Color(0.75, 0.9, 0.98))
	root.add_child(cab)
	var wm := CylinderMesh.new()
	wm.top_radius = 0.36
	wm.bottom_radius = 0.36
	wm.height = 0.3
	var wmat := GP.mat(Color(0.18, 0.18, 0.22))
	for d in [["Wheel_FL", -0.85, -1.35], ["Wheel_FR", 0.85, -1.35], ["Wheel_RL", -0.85, 1.35], ["Wheel_RR", 0.85, 1.35]]:
		var w := MeshInstance3D.new()
		w.name = d[0]
		w.mesh = wm
		w.material_override = wmat
		w.position = Vector3(d[1], 0.36, d[2])
		w.rotation = Vector3(0, 0, PI / 2)
		root.add_child(w)
	return root

func _build_lights(with_spot: bool) -> void:
	_head_mat = GP.mat(Color(1.0, 0.95, 0.75), true)
	_head_mat.albedo_color = Color(0.95, 0.92, 0.8)
	_tail_mat = GP.mat(Color(0.55, 0.08, 0.08), true)
	var q := QuadMesh.new()
	var lw := clampf(size.x * 0.13, 0.1, 0.28)
	q.size = Vector2(lw, lw * 0.6)
	var y := aabb.position.y + size.y * (0.38 if not is_bike else 0.5)
	var xs := [-size.x * 0.32, size.x * 0.32] if not is_bike else [0.0]
	for x in xs:
		var h := MeshInstance3D.new()
		h.mesh = q
		h.material_override = _head_mat
		h.position = Vector3(x + center.x, y, aabb.position.z - 0.02)
		h.rotation = Vector3(0, PI, 0)
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h)
		var t := MeshInstance3D.new()
		t.mesh = q
		t.material_override = _tail_mat
		t.position = Vector3(x + center.x, y, aabb.end.z + 0.02)
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(t)
	if with_spot:
		_head_spot = SpotLight3D.new()
		_head_spot.position = Vector3(0, y + 0.2, aabb.position.z - 0.1)
		_head_spot.rotation_degrees = Vector3(-12, 0, 0)
		_head_spot.spot_range = 26.0
		_head_spot.spot_angle = 38.0
		_head_spot.light_energy = 6.0
		_head_spot.light_color = Color(1.0, 0.9, 0.7)
		_head_spot.shadow_enabled = false
		_head_spot.visible = false
		add_child(_head_spot)
	_apply_lights()

func set_lights(on: bool) -> void:
	if on != _lights_on:
		_lights_on = on
		_apply_lights()

func set_brake(on: bool) -> void:
	if on != _brake:
		_brake = on
		_apply_lights()

func set_hazard(on: bool) -> void:
	_hazard = on
	if not on:
		_apply_lights()

func _apply_lights(blink := false) -> void:
	if _head_mat == null:
		return
	_head_mat.albedo_color = Color(1.0, 0.97, 0.82) if _lights_on else Color(0.85, 0.85, 0.8)
	var tail_on := _brake or blink
	_tail_mat.albedo_color = Color(1.0, 0.15, 0.1) if tail_on else (Color(0.8, 0.1, 0.08) if _lights_on else Color(0.5, 0.08, 0.08))
	if blink:
		_head_mat.albedo_color = Color(1.0, 0.7, 0.2)
	if _head_spot:
		_head_spot.visible = _lights_on

## Called by owner every frame.
func animate(delta: float, speed: float, steer_angle: float) -> void:
	# capped: past ~2.5 turns a second detailed rims strobe at 30-60 fps and read as a wobble
	_spin += clampf(speed / 0.36, -16.0, 16.0) * delta
	if absf(_spin) > 1.0e6:
		_spin = 0.0
	for w in wheels:
		var n: Node3D = w.node
		if not is_instance_valid(n):
			continue
		var r: float = w.radius
		var ang := fmod(_spin * 0.36 / r, TAU)
		var rot := Basis(w.axle as Vector3, -ang)
		if w.front:
			rot = Basis(w.up as Vector3, steer_angle) * rot
		# spin about the hub (in the parent's space), not about the node's origin
		var base: Transform3D = w.base
		var c: Vector3 = base * (w.hub as Vector3)
		n.transform = Transform3D(rot, c - rot * c) * base
	if _hazard:
		_hazard_t += delta
		_apply_lights(fmod(_hazard_t, 0.8) < 0.4)

## Show a soft silhouette of this vehicle when buildings hide it (stencil X-Ray, Godot 4.5).
func enable_xray(col := Color(1.0, 0.55, 0.45, 0.55)) -> void:
	var m := get_node_or_null("Model")
	if m == null:
		return
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var inst := mi as MeshInstance3D
		if inst.mesh == null:
			continue
		for i in inst.mesh.get_surface_count():
			var src: Material = inst.get_surface_override_material(i)
			if src == null:
				src = inst.material_override if inst.material_override else inst.mesh.surface_get_material(i)
			if not (src is BaseMaterial3D):
				continue
			var dup := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
			dup.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
			dup.stencil_color = col
			if inst.material_override:
				inst.material_override = dup
				break
			inst.set_surface_override_material(i, dup)

# ---------------------------------------------------------------- emergency beacons
var _beacons: Array = []
var _beacon_t := 0.0

func set_beacons(on: bool, a := Color(1.0, 0.2, 0.2), b := Color(0.25, 0.45, 1.0)) -> void:
	for n in _beacons:
		if is_instance_valid(n):
			n.queue_free()
	_beacons.clear()
	if not on:
		return
	var sm := SphereMesh.new()
	sm.radius = clampf(size.x * 0.09, 0.12, 0.22)
	sm.height = sm.radius * 1.6
	sm.radial_segments = 10
	sm.rings = 5
	var z := aabb.position.z + size.z * (0.32 if size.z < 7.0 else 0.12)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		var m := GP.mat(a if i == 0 else b, true)
		mi.material_override = m
		mi.position = Vector3(center.x + (-1 if i == 0 else 1) * size.x * 0.22, aabb.end.y + sm.radius * 0.4, z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("col", a if i == 0 else b)
		add_child(mi)
		_beacons.append(mi)

func _process(delta: float) -> void:
	if _beacons.is_empty():
		return
	_beacon_t += delta
	var phase := int(_beacon_t * 6.0) % 4
	for i in _beacons.size():
		var mi: MeshInstance3D = _beacons[i]
		var c: Color = mi.get_meta("col")
		var on := (phase < 2) == (i == 0)
		(mi.material_override as StandardMaterial3D).albedo_color = c if on else c.darkened(0.7)
		mi.scale = Vector3.ONE * (1.25 if on else 0.9)
