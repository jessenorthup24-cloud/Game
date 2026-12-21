extends Node3D
## QA: line up kit items (env ITEMS="a,b,c"), camera looks from +Z (south) at 45 deg.
func _ready() -> void:
	var items := OS.get_environment("ITEMS").split(",")
	var x := 0.0
	var spacing := float(OS.get_environment("SPACING")) if OS.get_environment("SPACING") != "" else 22.0
	for it in items:
		var mi := PropLibrary.instance(it)
		mi.position = Vector3(x, 0, 0)
		add_child(mi)
		x += spacing
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, -30, 0); add_child(sun)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.8, 0.85, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.9, 0.9, 1); env.environment.ambient_light_energy = 0.6
	add_child(env)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = x * 0.62
	add_child(cam)
	var c := Vector3((x - spacing) * 0.5, 4, 0)
	cam.look_at_from_position(c + Vector3(0, 60, 60), c, Vector3.UP)
