class_name JuicyButton
extends Button
## Button with press-squash, release bounce, click sound and haptic tick (Agent C).

@export var click_sound := "click"
@export var squash := 0.9
@export var haptic_ms := 12

var _tw: Tween

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	if theme == null and get_parent() == null:
		theme = UIKit.THEME
	button_down.connect(_on_down)
	button_up.connect(_on_up)
	resized.connect(func() -> void: pivot_offset = size / 2.0)
	pivot_offset = size / 2.0

func _on_down() -> void:
	if disabled:
		return
	pivot_offset = size / 2.0
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "scale", Vector2(1.0 + (1.0 - squash) * 0.35, squash), 0.07).set_trans(Tween.TRANS_QUAD)
	if click_sound != "":
		UIKit.play(click_sound)
	if haptic_ms > 0 and has_node("/root/Game"):
		Game.vibrate(haptic_ms, 0.3)

func _on_up() -> void:
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "scale", Vector2(0.97, 1.05), 0.08).set_trans(Tween.TRANS_QUAD)
	_tw.tween_property(self, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
