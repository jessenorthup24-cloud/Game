class_name TownLanterns
extends Node3D
## The five big glass lanterns round the plaza fountain. They hang dark until the story brings each one
## home, so the square slowly fills with colour.

const SPOTS := [Vector3(-7.5, 0, -11.5), Vector3(7.5, 0, -11.5), Vector3(-7.5, 0, 11.5), Vector3(7.5, 0, 11.5), Vector3(0, 0, -14.0)]
var _glass: Array = []
var _lights: Array = []
var lit := 0

func setup(count: int) -> void:
	for i in 5:
		_build(i)
	for i in count:
		light(i, false)

func _build(i: int) -> void:
	var n := Node3D.new()
	n.position = SPOTS[i]
	add_child(n)
	var iron := Color("#3a3a4a")
	ErrandProps.cyl(n, 0.3, 0.38, 0.3, Vector3(0, 0.15, 0), iron, Vector3.ZERO, 10)
	ErrandProps.cyl(n, 0.09, 0.12, 4.4, Vector3(0, 2.2, 0), iron, Vector3.ZERO, 10)
	var inward: Vector3 = -(SPOTS[i] as Vector3).normalized()
	var arm := ErrandProps.box(n, Vector3(0.1, 0.1, 1.5), Vector3(0, 4.35, 0) + inward * 0.65, iron)
	arm.rotation.y = atan2(inward.x, inward.z)
	var at: Vector3 = Vector3(0, 3.3, 0) + inward * 1.25
	ErrandProps.cyl(n, 0.02, 0.02, 0.4, at + Vector3(0, 0.86, 0), iron, Vector3.ZERO, 6)
	ErrandProps.cyl(n, 0.16, 0.62, 0.3, at + Vector3(0, 0.62, 0), iron, Vector3.ZERO, 6)
	ErrandProps.cyl(n, 0.5, 0.38, 0.16, at + Vector3(0, -0.56, 0), iron, Vector3.ZERO, 6)
	var g := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.55
	cm.bottom_radius = 0.46
	cm.height = 1.0
	cm.radial_segments = 6
	g.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.52, 0.6)
	m.roughness = 0.25
	g.material_override = m
	g.position = at
	n.add_child(g)
	_glass.append(m)
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = 14.0
	l.light_energy = 0.0
	l.light_color = StoryScene.LANTERNS[StoryScene.ORDER[i]]
	l.visible = false
	n.add_child(l)
	_lights.append(l)
	var body := StaticBody3D.new()
	body.collision_layer = GP.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.36
	sh.height = 4.4
	cs.shape = sh
	cs.position.y = 2.2
	body.add_child(cs)
	n.add_child(body)

func light(i: int, animate := true) -> void:
	if i < 0 or i > 4:
		return
	lit = maxi(lit, i + 1)
	var c: Color = StoryScene.LANTERNS[StoryScene.ORDER[i]]
	var m: StandardMaterial3D = _glass[i]
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	var l: OmniLight3D = _lights[i]
	l.visible = true
	if animate:
		var tw := create_tween().set_parallel()
		tw.tween_property(m, "emission_energy_multiplier", 1.7, 1.2).from(0.0)
		tw.tween_property(l, "light_energy", 4.0, 1.2).from(0.0)
		VehicleFX.sparkle(self, l.global_position, c, 30)
	else:
		m.emission_energy_multiplier = 1.7
		l.light_energy = 4.0
