extends "res://game/main.gd"
## Drive into the first square viewpoint ring: checks cinematic orbit + postcard capture.
var _save_backup = null
func _ready() -> void:
	if FileAccess.file_exists(Game.SAVE_PATH):
		_save_backup = FileAccess.get_file_as_string(Game.SAVE_PATH)
	Game.seen_howto = true   # keep the How-to-play storybook from pausing tests
	super._ready()
	var vps := GP.spots("viewpoint", "square")
	print("[vp] spots: ", vps)
	var s: Dictionary = vps[0]
	var rp := GP.nearest_road(s.pos)
	var dir: Vector3 = (s.pos - rp)
	dir.y = 0
	if dir.length() < 1.0:
		dir = Vector3(0, 0, -1)
	var start: Vector3 = s.pos - dir.normalized() * 14.0
	player.place_at(Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.z)), start + Vector3.UP * 0.5))
	cam.set_target(player)
	player.autopilot = func(_d): return {"throttle": 0.4, "steer": 0.0}
	Events.photo_taken.connect(func(p): print("[vp] photo ", p, " exists=", FileAccess.file_exists(p)))
	Events.viewpoint_found.connect(func(id): print("[vp] found ", id))
func _exit_tree() -> void:
	if _save_backup != null:
		var f := FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE)
		f.store_string(_save_backup)
