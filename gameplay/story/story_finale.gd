class_name StoryFinale
extends Node3D
## Lantern Night. Dusk falls, the whole cast gathers round the fountain, the five lanterns are lit one by
## one, paper lanterns drift up over the roofs, and Nan opens the last page of the book.

var sm: StoryManager
var _crowd: Array = []

func _hold(sec: float) -> void:
	await get_tree().create_timer(0.03 if StoryScene.auto else sec).timeout

func run(manager: StoryManager) -> void:
	sm = manager
	var main: Node = sm.main
	var town: Node = main.town
	var story: Dictionary = Game.data.get("story", {})
	var was_scale: float = town.time_scale
	town.time_scale = 0.0
	main.player.input_enabled = false
	main.player.release_touch()
	main.player.autopilot = func(_d): return {"throttle": 0.0, "steer": 0.0, "brake": true}
	if main.walker:
		main.walker.input_enabled = false
		main.walker.release_touch()
	main.traffic.pause_traffic(true)
	main.peds.pause_crowd(true)
	main.jobs._set_pins_visible(false)          # no job pins or camera rings in the picture tonight
	main.pickups.visible = false
	if main.hud:
		main.hud.set_hud_hidden(true)
	Audio.music("lofi_chill_lofi")
	Events.camera_showcase.emit(Vector3(0, 2.5, 0), 600.0, 46.0, 30.0)
	# the light goes
	var from: float = town.get_time_of_day()
	var to := 0.86 if from < 0.86 else 1.86 if from > 0.95 else from
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void: town.set_time_of_day(fposmod(t, 1.0)), from, to, 0.05 if StoryScene.auto else 4.0)
	_gather(story)
	await _hold(4.4)
	# one lantern each: they go dark, then come back together
	for i in 5:
		sm.lanterns._lights[i].light_energy = 0.0
		(sm.lanterns._glass[i] as StandardMaterial3D).emission_energy_multiplier = 0.0
	await _hold(0.8)
	var lines: Array = story.get("ending", [])
	await StoryScene.play(self, [lines[0]], true)
	for i in 5:
		sm.lanterns.light(i)
		UIKit.play("coin_tick")
		GP.sfx("item_box", TownLanterns.SPOTS[i], -4.0, 0.8 + i * 0.12)
		Game.vibrate(30, 0.4)
		await _hold(0.75)
	for c in _crowd:
		if is_instance_valid(c):
			c.cheer()
	_sky_lanterns()
	_fireworks()
	await _hold(1.6)
	GP.sfx("ship_horn", null, -8.0)
	await StoryScene.play(self, lines.slice(1, 4), true)
	Events.camera_showcase.emit(Vector3(0, 3.5, 6), 600.0, 30.0, 24.0)
	_fireworks()
	await _hold(1.8)
	await StoryScene.play(self, lines.slice(4), true)
	for c in _crowd:
		if is_instance_valid(c):
			c.cheer()
	_fireworks()
	UIKit.play("fanfare")
	Events.camera_showcase.emit(Vector3(0, 6.0, 0), 5.5, 60.0, 22.0)
	await _the_end()
	# everybody drifts home; the evening carries on
	for c in _crowd:
		if is_instance_valid(c):
			c.be_solid(false)
			var t2: Tween = c.create_tween()
			t2.tween_interval(randf_range(0.0, 0.8))
			t2.tween_property(c, "scale", Vector3.ONE * 0.01, 0.4)
			t2.tween_callback(c.queue_free)
	main.cam.focus_on(null, 0.0)
	main.player.autopilot = null
	main.player.input_enabled = not GP.on_foot
	if main.walker:
		main.walker.input_enabled = true
	main.traffic.pause_traffic(false)
	main.jobs._set_pins_visible(true)
	main.pickups.visible = true
	main.peds.pause_crowd(false)
	if main.hud:
		main.hud.set_hud_hidden(false)
	town.time_scale = was_scale if was_scale > 0.0 else 1.0
	await _hold(1.0)

func _gather(story: Dictionary) -> void:
	var cast: Dictionary = story.get("cast", {})
	var keys := cast.keys().filter(func(k): return str(cast[k][1]) != "")
	# open spots in rings round the fountain, clear of the steps, planters and benches
	var spots: Array = []
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.5
	cap.height = 1.6
	q.shape = cap
	q.collision_mask = GP.LAYER_WORLD | GP.LAYER_PROPS | GP.LAYER_PLAYER
	var space := get_world_3d().direct_space_state
	for r in [8.2, 11.4, 12.8, 14.2]:
		var around := int(TAU * float(r) / 1.9)
		for i in around:
			var a: float = TAU * i / around + float(r)
			var p := Vector3(cos(a), 0, sin(a)) * float(r) + Vector3(0, 0.05, 0)
			q.transform = Transform3D(Basis(), p + Vector3.UP * 1.0)
			if space.intersect_shape(q, 1).is_empty():
				spots.append(p)
	spots.shuffle()
	for i in mini(keys.size() + 7, spots.size()):
		var stem := "zombie_female" if i % 2 == 0 else "zombie_male"
		var who := "Night Shift %d" % i
		if i < keys.size():
			who = str(cast[keys[i]][0])
			stem = str(cast[keys[i]][1])
		var c := Citizen.make(absi(hash(who)), 1.0, "", stem)
		add_child(c)
		c.global_position = spots[i]
		c.rotation.y = atan2(c.global_position.x, c.global_position.z)       # face the fountain
		c.be_solid()
		_crowd.append(c)

## Paper lanterns rising over the square.
func _sky_lanterns() -> void:
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 16.0
	p.preprocess = 2.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(22, 0.5, 22)
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3(0.05, 0.06, 0.0)
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.8
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var m := CylinderMesh.new()
	m.top_radius = 0.24
	m.bottom_radius = 0.17
	m.height = 0.5
	m.radial_segments = 8
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.15, 1.1, 1.0)
	m.material = mat
	p.mesh = m
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Color("#ff9d1f"), Color("#ffb648"), Color("#ff6a3c"), Color("#ffc05a"), Color("#ff8a5a")])
	p.color_initial_ramp = g
	add_child(p)
	p.global_position = Vector3(0, 2.0, 0)

func _fireworks() -> void:
	for k in 5:
		get_tree().create_timer(k * 0.55).timeout.connect(func() -> void:
			if not is_inside_tree():
				return
			var c: Color = StoryScene.LANTERNS[StoryScene.ORDER[k]]
			var p := CPUParticles3D.new()
			p.one_shot = true
			p.emitting = false
			p.amount = 90
			p.lifetime = 1.8
			p.explosiveness = 1.0
			p.direction = Vector3.UP
			p.spread = 180.0
			p.initial_velocity_min = 5.0
			p.initial_velocity_max = 8.0
			p.gravity = Vector3(0, -3.0, 0)
			p.damping_min = 2.0
			p.damping_max = 3.0
			var s := SphereMesh.new()
			s.radius = 0.12
			s.height = 0.24
			s.radial_segments = 6
			s.rings = 3
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(c.r * 2.0, c.g * 2.0, c.b * 2.0)
			s.material = m
			p.mesh = s
			var cv := Curve.new()
			cv.add_point(Vector2(0, 1))
			cv.add_point(Vector2(1, 0))
			p.scale_amount_curve = cv
			add_child(p)
			p.global_position = Vector3(randf_range(-14, 14), randf_range(9, 14), randf_range(-16, 2))
			p.emitting = true
			GP.sfx("dart_boom", p.global_position, -10.0, randf_range(0.6, 0.9))
			get_tree().create_timer(2.5).timeout.connect(p.queue_free))

func _the_end() -> void:
	var l := CanvasLayer.new()
	l.layer = 44
	add_child(l)
	var root := Control.new()
	root.theme = UIKit.THEME
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(root)
	var vs := root.get_viewport_rect().size
	var v := UIKit.vbox(12)
	v.position = Vector2(40, vs.y * 0.6)
	v.size = Vector2(vs.x - 80, 0)
	var a := UIKit.label("Sunnyside", "Title", HORIZONTAL_ALIGNMENT_CENTER)
	a.add_theme_font_size_override("font_size", 96)
	a.add_theme_color_override("font_color", UIKit.PAPER)
	a.add_theme_color_override("font_outline_color", UIKit.INK)
	a.add_theme_constant_override("outline_size", 20)
	v.add_child(a)
	var b := UIKit.label("The end of Walter's book. The start of yours.", "Light", HORIZONTAL_ALIGNMENT_CENTER, true)
	b.add_theme_constant_override("outline_size", 14)
	v.add_child(b)
	root.add_child(v)
	v.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(v, "modulate:a", 1.0, 1.0)
	t.tween_interval(3.4)
	t.tween_property(v, "modulate:a", 0.0, 0.8)
	await _hold(5.4)
	l.queue_free()
