class_name Confetti
extends Control
## Cheap confetti burst drawn in _draw (Agent C). Add to a full-rect Control and call burst().

const COLORS := [Color("#FF7A6B"), Color("#FFB86B"), Color("#3AA6A0"), Color("#9FD3EA"), Color("#FFC94A"), Color("#B69CF0"), Color("#7CC46B")]
var _parts: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)      # (anchors alone left it 0 x 0: never seen)
	process_mode = Node.PROCESS_MODE_ALWAYS

func burst(origin: Vector2, count := 80, power := 900.0) -> void:
	for i in count:
		var ang := randf_range(-PI * 0.95, -PI * 0.05)
		var sp := randf_range(0.35, 1.0) * power
		_parts.append({
			"p": origin, "v": Vector2(cos(ang), sin(ang)) * sp + Vector2(randf_range(-80, 80), 0),
			"r": randf() * TAU, "w": randf_range(-9, 9), "s": Vector2(randf_range(10, 18), randf_range(16, 28)),
			"c": COLORS[randi() % COLORS.size()], "life": randf_range(2.2, 3.4), "t": 0.0, "flip": randf() * TAU,
		})
	set_process(true)

func rain(count := 60) -> void:
	for i in count:
		_parts.append({
			"p": Vector2(randf() * size.x, randf_range(-300, -20)), "v": Vector2(randf_range(-60, 60), randf_range(150, 320)),
			"r": randf() * TAU, "w": randf_range(-6, 6), "s": Vector2(randf_range(10, 16), randf_range(14, 24)),
			"c": COLORS[randi() % COLORS.size()], "life": randf_range(3.0, 4.5), "t": 0.0, "flip": randf() * TAU,
		})
	set_process(true)

func _process(delta: float) -> void:
	if _parts.is_empty():
		set_process(false)
		queue_redraw()
		return
	for p in _parts:
		p.t += delta
		p.v.y += 900.0 * delta
		p.v *= pow(0.12, delta)
		p.v.y = minf(p.v.y, 330.0)
		p.p += p.v * delta
		p.r += p.w * delta
		p.flip += delta * 9.0
	_parts = _parts.filter(func(p): return p.t < p.life and p.p.y < size.y + 60)
	queue_redraw()

func _draw() -> void:
	for p in _parts:
		var a := clampf((p.life - p.t) / 0.6, 0.0, 1.0)
		var sx: float = p.s.x * absf(cos(p.flip))
		draw_set_transform(p.p, p.r, Vector2.ONE)
		draw_rect(Rect2(Vector2(-sx / 2, -p.s.y / 2), Vector2(maxf(sx, 2.0), p.s.y)), Color(p.c, a))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
