class_name TitleBackdrop
extends Control
## Painted fallback backdrop for the title: sky gradient, low sun, drifting clouds, rolling hills, tiny town (Agent C).

var _t := 0.0
var _clouds := []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)
	for i in 6:
		_clouds.append({"x": randf(), "y": randf_range(0.05, 0.42), "s": randf_range(0.6, 1.3), "v": randf_range(0.004, 0.012)})

func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size

func _process(delta: float) -> void:
	_t += delta
	for c in _clouds:
		c.x = fmod(c.x + c.v * delta, 1.3)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	# sky gradient
	var steps := 24
	for i in steps:
		var a := float(i) / steps
		var col := Color("#8FCBE6").lerp(Color("#FFE3B8"), pow(a, 1.4))
		draw_rect(Rect2(0, h * 0.72 * a, w, h * 0.72 / steps + 2), col)
	draw_rect(Rect2(0, h * 0.70, w, h * 0.31), Color("#FFE3B8"))
	# sun
	var sc := Vector2(w * 0.72, h * 0.58)
	for k in 6:
		draw_circle(sc, 220 - k * 30, Color(1.0, 0.86, 0.55, 0.05 + k * 0.025))
	# clouds
	for c in _clouds:
		var p := Vector2((c.x - 0.15) * w, c.y * h)
		var s: float = c.s * 60.0
		for o in [Vector2(0, 0), Vector2(s * 0.9, -s * 0.35), Vector2(s * 1.8, 0), Vector2(s * 0.9, s * 0.15)]:
			draw_circle(p + o, s * (0.75 if o.y < 0 else 0.62), Color(1, 1, 1, 0.85))
	# hills (back to front)
	_hill(h * 0.66, 70.0, 0.004, Color("#9CCB8A"), 0.0)
	_hill(h * 0.71, 55.0, 0.006, Color("#86BE7A"), 1.7)
	_town(h * 0.72)
	_hill(h * 0.78, 50.0, 0.005, Color("#6FAE6C"), 3.1)
	_hill(h * 0.86, 40.0, 0.007, Color("#5E9F63"), 4.6)
	draw_rect(Rect2(0, h * 0.9, w, h * 0.1 + 4), Color("#5E9F63"))

func _hill(base: float, amp: float, freq: float, col: Color, ph: float) -> void:
	var pts := PackedVector2Array()
	var w := size.x
	var n := 40
	for i in n + 1:
		var x := w * i / n
		pts.append(Vector2(x, base - amp * (0.6 + 0.4 * sin(x * freq * 6.28 / 6.0 + ph + _t * 0.02))))
	pts.append(Vector2(w, size.y))
	pts.append(Vector2(0, size.y))
	draw_colored_polygon(pts, col)

func _town(base: float) -> void:
	var w := size.x
	var cols := [Color("#FF9E7A"), Color("#FFF4E0"), Color("#FFC27A"), Color("#F3E2C7"), Color("#E9897A")]
	var xs := [0.12, 0.2, 0.3, 0.36, 0.47, 0.55, 0.63, 0.83, 0.9]
	for i in xs.size():
		var x: float = xs[i] * w
		var bw := 46.0 + (i % 3) * 10.0
		var bh := 50.0 + (i * 37 % 40)
		var y := base - bh + 8
		draw_rect(Rect2(x, y, bw, bh), cols[i % cols.size()])
		var roof := PackedVector2Array([Vector2(x - 6, y), Vector2(x + bw / 2, y - 28), Vector2(x + bw + 6, y)])
		draw_colored_polygon(roof, Color("#C8665A") if i % 2 == 0 else Color("#3AA6A0"))
		var lit := sin(_t * 0.5 + i) > 0.6
		draw_rect(Rect2(x + bw * 0.3, y + bh * 0.3, bw * 0.4, bh * 0.25), Color("#FFE9A8") if lit else Color("#7FA8B8"))
	# clock tower
	var tx := 0.72 * w
	draw_rect(Rect2(tx, base - 150, 34, 150), Color("#F3E2C7"))
	draw_colored_polygon(PackedVector2Array([Vector2(tx - 6, base - 150), Vector2(tx + 17, base - 190), Vector2(tx + 40, base - 150)]), Color("#C8665A"))
	draw_circle(Vector2(tx + 17, base - 120), 11, Color.WHITE)
