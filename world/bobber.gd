extends Node3D
## Gentle bobbing/rocking for floating props (boats, balloons). Cheap: one sin per frame.
@export var amplitude := 0.12
@export var speed := 0.8
@export var rock := 0.04
var _base: Vector3
var _phase := 0.0

func _ready() -> void:
	_base = position
	_phase = fmod(abs(position.x * 0.37 + position.z * 0.11), TAU)

func _process(delta: float) -> void:
	_phase += delta * speed
	position.y = _base.y + sin(_phase) * amplitude
	rotation.z = sin(_phase * 0.8 + 1.0) * rock
	rotation.x = sin(_phase * 0.6) * rock * 0.6
