extends Node3D
## Gentle bob/pulse animation for pins and rings (+ pop in/out helpers).

var t := randf() * 10.0
var _float: Node3D
var _icon: Node3D
var _torus: Node3D
var _base_y := 0.0
var highlight := 0.0      # 0..1 (e.g. progress or "near")

func _ready() -> void:
	_float = get_node_or_null("Float")
	_icon = get_node_or_null("Icon")
	_torus = get_node_or_null("Torus")
	var f := _float if _float else _icon
	if f:
		_base_y = f.position.y

func _process(delta: float) -> void:
	t += delta
	var f := _float if _float else _icon
	if f:
		f.position.y = _base_y + sin(t * 2.2) * 0.25
	if _torus:
		var s := 1.0 + sin(t * 3.0) * 0.03 + highlight * 0.08
		_torus.scale = Vector3(s, 0.35, s)

func pop_in() -> void:
	scale = Vector3.ONE * 0.01
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func pop_out_free() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 1.25, 0.1)
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
