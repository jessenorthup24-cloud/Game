extends Control
## Boot splash (Agent C): warm cream, rising sun logo, then Title. Preloads Title in the background.

const NEXT := "res://ui/menu/Title.tscn"
var _logo: SunnyLogo

func _ready() -> void:
	theme = UIKit.THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UIKit.CREAM
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_logo = SunnyLogo.new()
	_logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_logo.sun_scale = 0.0
	add_child(_logo)
	ResourceLoader.load_threaded_request(NEXT)
	var t := create_tween()
	t.tween_property(_logo, "sun_scale", 1.0, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_logo.intro(0.25)
	Audio.music("lofi_a_cup_of_tea")
	await get_tree().create_timer(2.2).timeout
	_go()

func _go() -> void:
	var packed: PackedScene = ResourceLoader.load_threaded_get(NEXT) as PackedScene
	var fade := ColorRect.new()
	fade.color = Color(UIKit.CREAM, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	var t := create_tween()
	t.tween_property(fade, "color:a", 1.0, 0.35)
	await t.finished
	if packed:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(NEXT)
