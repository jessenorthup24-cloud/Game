extends Node3D
## Visual QA for the HUD (Agent C). Fakes events on a timeline. Run with tools/qa/shot.sh.
## Pass a user arg after "--" to choose scenario: offer | moment | job | tutorial (default: all-in-one).

var hud: Node
var car: Node3D
var f := 0
var scenario := "all"

func _ready() -> void:
	Game.persist = false
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		scenario = args[0]
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#9FD3EA")
	e.ambient_light_color = Color.WHITE
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#A8D08D")
	ground.material_override = gm
	add_child(ground)
	for i in 12:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(8, 6 + i % 3 * 3, 8)
		b.mesh = bm
		b.position = Vector3((i % 4) * 22 - 33, bm.size.y / 2, (i / 4) * 22 - 40)
		var m := StandardMaterial3D.new()
		m.albedo_color = [Color("#FFB86B"), Color("#FF7A6B"), Color("#FFF4E0"), Color("#3AA6A0")][i % 4]
		b.material_override = m
		add_child(b)
	car = MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(2, 1.2, 4)
	car.mesh = cm
	car.position = Vector3(0, 0.6, 10)
	add_child(car)
	var cam := Camera3D.new()
	cam.fov = 38
	add_child(cam)
	cam.global_position = car.global_position + Vector3(0, 21, 15)
	cam.look_at(car.global_position)
	hud = load("res://ui/hud/HUD.tscn").instantiate()
	add_child(hud)
	Events.player_vehicle_spawned.emit(car)

func _process(_d: float) -> void:
	f += 1
	match scenario:
		"all": _all()
		"offer": _offer()
		"moment": _moment()
		"job": _job()
		"tutorial": pass

func _all() -> void:
	if f == 5:
		Game.tutorial_step = 99
		Events.objective_changed.emit("Deliver the parcel to Rose Cottage", "package")
		Events.job_started.emit({"id": "j1", "type": "parcel", "title": "Parcel"})
		Events.nav_target_changed.emit(Vector3(60, 0, -80))
		Events.toast.emit("Welcome back to Sunnyside!", "sun")
	if f == 20:
		Game.add_coins(120)
	if f == 30:
		Events.poi_nearby.emit("restoration", "square_fountain")

func _offer() -> void:
	if f == 5:
		Game.tutorial_step = 99
		Events.nav_target_changed.emit(Vector3(4, 0, -6))
		Events.job_offer_nearby.emit({"id": "j2", "type": "taxi", "district": "square", "title": "Ride to the Bakery",
			"description": "Mrs. Pebble needs a lift to Sunny Bakery before the buns run out.", "coins": 85, "xp": 30})

func _moment() -> void:
	if f == 5:
		Game.tutorial_step = 99
		Events.big_moment.emit("Town Level 3!", "A new district is open!", "level-up")
	if f == 8:
		Events.collectible_found.emit("st_farms_2")

func _job() -> void:
	if f == 5:
		Game.tutorial_step = 99
		Events.job_completed.emit({"id": "j1", "type": "parcel"}, {"coins": 95, "xp": 40, "stars": 1, "bonus_coins": 20})
		Game.add_coins(95)
		Game.add_xp(40)
		Events.collectible_found.emit("st_harbor_1")
		Events.toast.emit("Wish granted! Honk hello 5 times  +60", "lucky-clover")
