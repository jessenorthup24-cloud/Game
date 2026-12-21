extends Node3D
## Minimap orientation QA (Agent C). Fake town with a red block in the north-east (+x, -z).
## User arg: camera yaw in degrees. Expected: yaw 0 -> block top-right; yaw 90 -> block bottom-right.

var yaw := 0.0

func _ready() -> void:
	Game.persist = false
	Game.tutorial_step = 99
	Game.seen_howto = true
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		yaw = deg_to_rad(float(a[0]))
	add_to_group("town")
	var car := Node3D.new()
	add_child(car)
	var cam := Camera3D.new()
	add_child(cam)
	cam.rotation = Vector3(-0.9, yaw, 0)
	cam.position = Vector3(0, 20, 0)
	cam.make_current()
	var hud = load("res://ui/hud/HUD.tscn").instantiate()
	add_child(hud)
	Events.player_vehicle_spawned.emit(car)
	Events.nav_target_changed.emit(Vector3(-50, 0, 50))  # south-west: opposite corner

func get_minimap() -> Dictionary:
	var img := Image.create(200, 200, false, Image.FORMAT_RGBA8)
	img.fill(Color("#E8E0CC"))
	img.fill_rect(Rect2i(140, 20, 40, 40), Color.RED)   # world x 40..80, z -80..-40
	img.fill_rect(Rect2i(95, 0, 10, 200), Color("#888888"))
	return {"texture": ImageTexture.create_from_image(img), "rect": Rect2(-100, -100, 200, 200)}

func get_spots(_k: String, _d := "") -> Array:
	return []
