extends Node
## Registers input actions in code (keeps project.godot readable).
## Touch steering is handled by the vehicle controller; HUD buttons call
## Input.action_press/action_release on these same actions.

const ACTIONS := {
	"accelerate": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"reverse": [KEY_R],
	"horn": [KEY_H, KEY_SPACE],
	"interact": [KEY_E, KEY_ENTER],
	"pause": [KEY_ESCAPE, KEY_P],
}

func _ready() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
