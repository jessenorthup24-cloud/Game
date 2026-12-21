extends Node3D
## A handful of cute "bean" townsfolk strolling near parks, shops and houses. They waddle,
## wave back when honked at and hop out of the way of the car. Count grows with restorations.

const KINDS := ["park", "crowd", "shop", "market", "beach", "house", "bus_stop", "post_office"]
const NEAR_MIN := 25.0
const NEAR_MAX := 110.0
const DESPAWN := 150.0

var player: PlayerVehicle
var beans: Array = []      # {node, a:Vector3, b:Vector3, t:float, speed, dir, wait, hop_cd}
var _spots: Array = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()

func setup(p: PlayerVehicle) -> void:
	player = p
	_rng.randomize()
	_collect_spots()
	Events.player_honked.connect(_on_honk)
	Events.district_unlocked.connect(func(_d): _collect_spots())

func _collect_spots() -> void:
	_spots.clear()
	var unlocked := GP.unlocked_districts()
	for k in KINDS:
		for s in GP.spots(k):
			if unlocked.has(s.get("district", GP.district_at(s.pos))):
				_spots.append(s)

func target_count() -> int:
	var n := clampi(8 + Game.restorations.size(), 8, 22)
	return n / 2 if Game.settings.get("quality", "high") == "low" else n   # battery saver: half the crowd

func _process(delta: float) -> void:
	if player == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 1.2
		_manage()
	var pp := player.global_position
	var now := Time.get_ticks_msec() * 0.001
	for b in beans:
		var n: Node3D = b.node
		if not is_instance_valid(n):
			continue
		b.hop_cd -= delta
		# step aside when the car gets close
		var d := GP.flat_dist(n.global_position, pp)
		if d < 3.2 and b.hop_cd <= 0.0 and player.kmh > 3.0:
			b.hop_cd = 1.5
			var away := n.global_position - pp
			away.y = 0
			away = away.normalized() * 2.2 if away.length() > 0.01 else Vector3.RIGHT * 2.2
			_hop(n, away)
			continue
		if b.wait > 0.0:
			b.wait -= delta
			n.rotation.z = 0.0
			continue
		var target: Vector3 = b.b if b.dir > 0 else b.a
		var to := target - n.global_position
		to.y = 0
		if to.length() < 0.3:
			b.dir = -b.dir
			b.wait = _rng.randf_range(1.0, 4.0)
			continue
		var step: Vector3 = to.normalized() * float(b.speed) * delta
		n.global_position += step
		n.rotation.y = GP.damp_angle(n.rotation.y, atan2(-to.x, -to.z), 8.0, delta)
		if not (n is Citizen):
			n.rotation.z = sin(now * 9.0 + b.phase) * 0.09    # bean waddle (citizens have a real walk cycle)

func _manage() -> void:
	var pp := player.global_position
	for b in beans.duplicate():
		if not is_instance_valid(b.node) or GP.flat_dist(b.node.global_position, pp) > DESPAWN:
			if is_instance_valid(b.node):
				b.node.queue_free()
			beans.erase(b)
	if _spots.is_empty():
		return
	var tries := 0
	while beans.size() < target_count() and tries < 8:
		tries += 1
		var s: Dictionary = _spots[_rng.randi() % _spots.size()]
		var d := GP.flat_dist(s.pos, pp)
		if d < NEAR_MIN or d > NEAR_MAX:
			continue
		var yaw: float = float(s.get("yaw", 0.0))
		var along := Basis(Vector3.UP, yaw) * Vector3.RIGHT
		var off := Vector3(_rng.randf_range(-2, 2), 0, _rng.randf_range(-2, 2))
		var a: Vector3 = s.pos + off - along * _rng.randf_range(2.0, 6.0)
		var bpt: Vector3 = s.pos + off + along * _rng.randf_range(2.0, 6.0)
		var n := Markers.bean(-1, 1.0, str(s.get("district", GP.district_at(s.pos))))
		add_child(n)
		n.global_position = a
		var bean := {"node": n, "a": a, "b": bpt, "dir": 1, "speed": _rng.randf_range(0.9, 1.5), "wait": _rng.randf_range(0.0, 2.0), "hop_cd": 0.0, "phase": _rng.randf() * TAU}
		beans.append(bean)
		n.scale = Vector3.ONE * 0.01
		var tw := n.create_tween()
		tw.tween_property(n, "scale", Vector3.ONE * 1.3, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _hop(n: Node3D, offset: Vector3) -> void:
	var from := n.global_position
	var tw := n.create_tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = from + offset * t + Vector3.UP * sin(t * PI) * 0.9
	, 0.0, 1.0, 0.35)

func _on_honk(pos: Vector3) -> void:
	var waved := 0
	for b in beans:
		var n: Node3D = b.node
		if not is_instance_valid(n) or GP.flat_dist(n.global_position, pos) > 16.0 or waved >= 4:
			continue
		waved += 1
		b.wait = 1.2
		var to := pos - n.global_position
		n.rotation.y = atan2(-to.x, -to.z)
		if n.has_method("cheer"):
			n.cheer()
		var y := n.position.y
		var tw := n.create_tween()
		tw.tween_interval(0.1 * waved)
		tw.tween_property(n, "position:y", y + 0.6, 0.15).set_ease(Tween.EASE_OUT)
		tw.tween_property(n, "position:y", y, 0.15).set_ease(Tween.EASE_IN)
		var s := Markers.icon_sprite("heart", 0.9)
		n.add_child(s)
		s.position.y = 2.0
		var tw2 := s.create_tween()
		tw2.tween_property(s, "position:y", 2.8, 1.0)
		tw2.parallel().tween_property(s, "modulate:a", 0.0, 1.0).set_delay(0.4)
		tw2.tween_callback(s.queue_free)
