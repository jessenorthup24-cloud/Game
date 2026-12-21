extends AnimatableBody3D
## Ambient traffic car body: reacts to honks and bumps with a friendly hop.

var _cd := 0.0

func _process(delta: float) -> void:
	_cd -= delta

func friendly_honk() -> void:
	if _cd > 0.0:
		return
	_cd = 2.0
	GP.sfx(["car_horn_short_02", "small_car_horn", "car_horn_double"][randi() % 3], global_position, -4.0, randf_range(0.95, 1.1))
	_hop()
	var s := Markers.icon_sprite("heart", 1.3)
	add_child(s)
	var top := 2.2
	var m := get_child(0) as VehicleModel
	if m:
		top = m.size.y + 1.2
	s.position = Vector3(0, top, 0)
	s.scale = Vector3.ONE * 0.01
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(s, "position:y", top + 1.2, 1.2)
	tw.tween_property(s, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(s.queue_free)

func on_bumped(_by: Node) -> void:
	if _cd > 0.0:
		return
	_cd = 1.5
	_hop()
	GP.sfx("car_horn_short_01", global_position, -6.0, 1.1)

func _hop() -> void:
	var m := get_child(0) as Node3D
	if m == null:
		return
	var tw := m.create_tween()
	tw.tween_property(m, "position:y", 0.35, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(m, "position:y", 0.0, 0.18).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BOUNCE)
