class_name Mansion
extends Node3D
## The family mansion on Harbor Road: a 15-stage construction kit (assets/mansion) from bare dirt lot
## to finished estate. Game.mansion_stage counts the 14 paid stages; the dirt lot is always there.
## Stage order and the temporary pieces (scaffolding, timber frames) follow the kit's controller.

const KIT := "res://assets/mansion/nightline_mansion_v4.glb"
const STAGE_NODES: Array[String] = [
	"01_Dirt_Lot", "02_Foundation", "13_Scaffolding", "14_Ground_Framing",
	"03_Ground_Structure", "04_Ground_Facade", "15_Upper_Framing", "05_Upper_Structure",
	"06_Upper_Facade", "07_Roof", "08_Ground_Interiors", "09_Upper_Interiors",
	"10_Outdoor_Amenities", "11_Landscape", "12_Luxury_Details",
]
const RETIRE := {2: 9, 3: 4, 6: 7}      # temporary stage -> stage index that removes it
const HOUSE_STAGE := 4                   # ground walls: from here the house is solid

var model: Node3D
var _stages: Array[Node3D] = []
var _base: Array[Vector3] = []
var _house_body: StaticBody3D
var _sign: Label3D
var front := Vector3.ZERO                # world point at the driveway's street end

func _ready() -> void:
	var mp: Vector2 = TownLayout.MANSION.pos
	position = Vector3(mp.x, 0.03, mp.y)
	rotation.y = TownLayout.MANSION.yaw
	front = global_transform * Vector3(-12.5, 0, TownLayout.MANSION.size.y * 0.5)
	var ps: PackedScene = load(KIT)
	if ps == null:
		return
	model = ps.instantiate()
	add_child(model)
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).stop()
		(ap as AnimationPlayer).active = false
	for n in STAGE_NODES:
		var st := model.find_child(n, true, false) as Node3D
		if st == null:
			push_warning("mansion kit: missing stage " + n)
			return
		_stages.append(st)
		_base.append(st.position)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 260.0
	_apply(1 + Game.mansion_stage)
	Events.mansion_stage_built.connect(_on_built)
	_sign = Label3D.new()
	_sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sign.font_size = 160
	_sign.pixel_size = 0.01
	_sign.outline_size = 36
	_sign.modulate = Color(1, 0.96, 0.85)
	_sign.outline_modulate = Color(0.25, 0.16, 0.1)
	_sign.position = Vector3(0, 9.0, 0)
	_sign.visibility_range_end = 220.0
	add_child(_sign)
	_update_sign()

func _update_sign() -> void:
	var total := Game.mansion_total()
	_sign.visible = Game.mansion_stage < total
	_sign.text = "Nan's House\nStage %d / %d" % [Game.mansion_stage, total]

func _apply(count: int) -> void:
	for i in _stages.size():
		var retired: bool = RETIRE.has(i) and count > int(RETIRE[i])
		_stages[i].transform = Transform3D(Basis.IDENTITY, _base[i])
		_stages[i].visible = i < count and not retired
	_update_collision(count)

func _on_built(paid: int) -> void:
	var index := paid           # stage index that just became built (0 = dirt lot)
	if index < 0 or index >= _stages.size():
		return
	for tmp in RETIRE:
		if int(RETIRE[tmp]) == index:
			_pop_out(_stages[tmp])
	var st := _stages[index]
	st.transform = Transform3D(Basis.IDENTITY, _base[index])
	st.scale = Vector3(1.0, 0.001, 1.0)
	st.visible = false
	var tw := create_tween()
	tw.tween_interval(1.4)            # camera arrives, you see the site as it was
	tw.tween_callback(func() -> void:
		var town := get_tree().get_first_node_in_group("town")
		if town and town.has_method("_smoke_cloud"):
			town._smoke_cloud(global_position, 30.0)
		UIKit.play("whoosh"))
	tw.tween_interval(0.4)
	tw.tween_callback(func() -> void: st.visible = true)
	tw.tween_property(st, "scale", Vector3.ONE, 1.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		VehicleFX.poof(get_parent(), global_position + Vector3.UP * 6.0, Color(1, 0.97, 0.85, 0.9), 4.0, 40)
		_update_collision(index + 1)
		_update_sign())
	Events.camera_showcase.emit(global_position + Vector3.UP * 4.0, 6.0, 62.0, 34.0)

func _pop_out(n: Node3D) -> void:
	var tw := create_tween()
	tw.tween_property(n, "scale", Vector3(1.0, 0.001, 1.0), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: n.visible = false)

## One solid box for the house once the ground-floor walls stand (the garage stays drivable up to
## its open door); everything else on the plot (lawn, driveway, pool deck) is walkable.
func _update_collision(count: int) -> void:
	_update_stage_bodies(count)
	var want := count > HOUSE_STAGE
	if want and _house_body == null:
		var box := AABB()
		var first := true
		for mi in _stages[HOUSE_STAGE].find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			var a: AABB = (global_transform.affine_inverse() * m.global_transform) * m.mesh.get_aabb()
			box = a if first else box.merge(a)
			first = false
		if first:
			return
		_house_body = StaticBody3D.new()
		_house_body.collision_layer = GP.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(box.size.x * 0.96, maxf(box.size.y, 3.0), box.size.z * 0.96)
		cs.shape = sh
		cs.position = box.get_center()
		_house_body.add_child(cs)
		add_child(_house_body)
	elif not want and _house_body:
		_house_body.queue_free()
		_house_body = null

## Everything else that stands on the plot (scaffolding, timber frames, terrace furniture, hedges,
## trees, statues) is solid in its real shape while it's there. Flat ground (lot, lawn, slab) stays
## walkable and drivable, and the rooms are inside the house box.
const OUTSIDE := [2, 3, 6, 12, 13, 14]
var _stage_bodies := {}
func _update_stage_bodies(count: int) -> void:
	for i in OUTSIDE:
		if i >= _stages.size():
			continue
		var retired: bool = RETIRE.has(i) and count > int(RETIRE[i])
		var want: bool = i < count and not retired
		if want and not _stage_bodies.has(i):
			var body := StaticBody3D.new()
			body.collision_layer = GP.LAYER_WORLD
			for mi in _stages[i].find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if m.mesh == null:
					continue
				var xf := global_transform.affine_inverse() * m.global_transform
				var tris := PackedVector3Array()
				var f := m.mesh.get_faces()
				for k in range(0, f.size(), 3):
					var a := xf * f[k]
					var b := xf * f[k + 1]
					var c := xf * f[k + 2]
					var top := maxf(a.y, maxf(b.y, c.y))
					var low := minf(a.y, minf(b.y, c.y))
					if top < 0.35 or low > 3.2:      # flat paving, or high overhead
						continue
					tris.append_array([a, b, c])
				if tris.size() < 3:
					continue
				var sh := ConcavePolygonShape3D.new()
				sh.set_faces(tris)
				sh.backface_collision = true
				var cs := CollisionShape3D.new()
				cs.shape = sh
				body.add_child(cs)
			add_child(body)
			_stage_bodies[i] = body
		elif not want and _stage_bodies.has(i):
			(_stage_bodies[i] as Node).queue_free()
			_stage_bodies.erase(i)
