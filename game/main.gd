extends Node3D
## Main gameplay scene: assembles the town, the player, camera, jobs, traffic, pickups, HUD and menu,
## and handles the Events.request_* signals.

const TOWN_SCENE := "res://world/Town.tscn"
const HUD_SCENE := "res://ui/hud/HUD.tscn"
const MENU_SCENE := "res://ui/menu/TownMenu.tscn"

var town: Node3D
var player: PlayerVehicle
var cam: CameraRig
var jobs: Node
var traffic: Node
var pickups: Node
var plush: PlushHunt
var peds: Node
var hud: Node
var menu: Node
var _switching := false
var _photo_mode := false
var walker: PlayerWalker = null      # the player on foot (null while driving)
var errands: Node
var mansion: Node
var props: PropPhysics
var story: StoryManager

func _ready() -> void:
	add_to_group("main")
	GP.set_waypoint(null)          # static, so it would outlive a "start over"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_spawn_town()
	player = PlayerVehicle.new()
	player.name = "Player"
	var vid := Game.current_vehicle
	if vid == "":
		vid = Game.get_starter_vehicle_id()
	player.vehicle_id = vid
	add_child(player)
	player.set_vehicle(vid)
	var spawn := _spawn_xf()
	player.place_at(spawn)
	cam = CameraRig.new()
	cam.name = "CameraRig"
	add_child(cam)
	cam.set_target(player)

	if town:
		var st := SeeThrough.new()
		st.name = "SeeThrough"
		add_child(st)
		st.setup(town, cam)

	jobs = preload("res://gameplay/jobs/job_manager.gd").new()
	jobs.name = "JobManager"
	add_child(jobs)
	jobs.setup(player)
	traffic = preload("res://gameplay/traffic/traffic_manager.gd").new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(player)
	peds = preload("res://gameplay/traffic/pedestrians.gd").new()
	peds.name = "Pedestrians"
	add_child(peds)
	peds.setup(player)
	pickups = preload("res://gameplay/pickups/pickup_manager.gd").new()
	pickups.name = "Pickups"
	add_child(pickups)
	pickups.setup(player, cam)
	var td: Variant = town.decor if town and "decor" in town else null
	props = PropPhysics.new()
	props.name = "PropPhysics"
	add_child(props)
	props.setup(self, td)
	var critters := Critters.new()
	critters.name = "Critters"
	add_child(critters)
	critters.setup(self, td.critters if td else [])
	plush = PlushHunt.new()
	plush.name = "PlushHunt"
	add_child(plush)
	plush.setup(player)
	mansion = Mansion.new()
	mansion.name = "Mansion"
	add_child(mansion)
	errands = preload("res://gameplay/onfoot/errands.gd").new()
	errands.name = "Errands"
	add_child(errands)
	errands.setup(self)
	GP.actor = player
	GP.on_foot = false
	story = StoryManager.new()
	story.name = "Story"
	add_child(story)
	story.setup(self)

	if ResourceLoader.exists(HUD_SCENE):
		hud = load(HUD_SCENE).instantiate()
		add_child(hud)
	if ResourceLoader.exists(MENU_SCENE):
		menu = load(MENU_SCENE).instantiate()
		add_child(menu)

	Events.request_switch_vehicle.connect(_on_switch_vehicle)
	Events.vehicle_selected.connect(_on_switch_vehicle)
	Events.request_respawn.connect(_on_respawn)
	Events.request_pause.connect(_on_pause)
	Events.request_photo_mode.connect(_on_photo_mode)
	Events.request_interact.connect(_on_interact)
	Events.request_get_out.connect(get_out)
	Events.request_get_in.connect(get_in)
	Events.request_call_vehicle.connect(call_vehicle)
	Events.player_vehicle_spawned.emit(player)
	GP.sfx(VehicleDB.engine_type(vid) + "_start", player.global_position, -6.0)

func _spawn_town() -> void:
	if ResourceLoader.exists(TOWN_SCENE):
		town = load(TOWN_SCENE).instantiate()
	else:
		town = Node3D.new()
		town.set_script(load("res://gameplay/tests/test_town.gd"))
	town.name = "Town"
	add_child(town)
	if not town.is_in_group("town"):
		town.add_to_group("town")
	GP.set_town(town)

func _spawn_xf() -> Transform3D:
	if town.has_method("get_spawn_transform"):
		return town.get_spawn_transform()
	return Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and hud == null:
		_on_pause(not get_tree().paused)
	if event.is_action_pressed("interact") and hud == null:
		# Fallback when no HUD: interact accepts nearby offers / opens POIs.
		if jobs and jobs.has_method("interact_fallback"):
			jobs.interact_fallback()

func _on_switch_vehicle(id: String) -> void:
	if _switching or id == "" or (player and id == player.vehicle_id):
		return
	_switching = true   # set first: Game.select_vehicle below re-emits vehicle_selected into this handler
	var pos := player.global_position
	VehicleFX.poof(self, pos + Vector3.UP * 1.0, Color(1, 1, 1, 0.95), 1.3, 26)
	GP.sfx("door_close_0%d" % (randi() % 2 + 1), pos)
	GP.sfx("unlock_chirp", pos, -4.0)
	var xf := player.global_transform
	player.set_vehicle(id)
	player.place_at(xf)
	player.visual.scale = Vector3(0.2, 0.2, 0.2)
	var tw := create_tween()
	tw.tween_property(player.visual, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if Game.current_vehicle != id and Game.is_vehicle_unlocked(id):
		Game.select_vehicle(id)
	Events.player_vehicle_spawned.emit(player)
	GP.haptic(30, 0.4)
	_switching = false

func _on_respawn() -> void:
	player.respawn()

func _on_pause(paused: bool) -> void:
	get_tree().paused = paused
	player.release_touch()

func _on_photo_mode(on: bool) -> void:
	_photo_mode = on
	player.input_enabled = not on
	player.release_touch()
	if on:
		cam.focus_on(player, 9999.0)
	else:
		cam.focus_on(null, 0.0)

func _on_interact(kind: String, id: String) -> void:
	if kind == "job" and jobs:
		Events.request_accept_job.emit(id)
	elif kind == "respawn":
		player.respawn()

# ------------------------------------------------------------------ on foot
const GET_IN_RANGE := 4.5

func get_out() -> void:
	if walker != null or _switching or absf(player.speed) > 2.0:
		return
	player.input_enabled = false
	player.release_touch()
	walker = PlayerWalker.new()
	walker.name = "Walker"
	add_child(walker)
	# step out on the driver's (left) side, clear of the bodywork
	# (or the other side, or behind, if that's up against a wall)
	var b := player.global_transform.basis
	var sx := player.model.size.x * 0.5 + 0.8
	var sz := player.half_length() + 0.8
	var out := Vector3.INF
	for o in [-b.x * sx, b.x * sx, -b.x * sx + b.z * sz * 0.6, b.x * sx + b.z * sz * 0.6, b.z * sz, -b.z * sz]:
		var p: Vector3 = player.global_position + o + Vector3.UP * 0.1
		if out == Vector3.INF:
			out = p
		if _room_to_stand(p):
			out = p
			break
	walker.global_position = out
	walker.rotation.y = player.rotation.y
	walker.cam_yaw = cam.yaw
	if player.rider:
		player.rider.visible = false       # the rider is you
	cam.set_target(walker, false)
	GP.actor = walker
	GP.on_foot = true
	GP.sfx("door_close_0%d" % (randi() % 2 + 1), player.global_position)
	Events.on_foot_changed.emit(true)

func _room_to_stand(p: Vector3) -> bool:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = GP.LAYER_WORLD | GP.LAYER_TRAFFIC | GP.LAYER_PROPS
	q.transform = Transform3D(Basis(), p + Vector3.UP * 1.0)
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func get_in() -> void:
	if walker == null:
		return
	if walker.global_position.distance_to(player.global_position) > GET_IN_RANGE + player.half_length():
		return
	if walker.carrying and errands:
		errands.drop_here()
	walker.queue_free()
	walker = null
	if player.rider:
		player.rider.visible = true
	player.input_enabled = true
	cam.set_target(player, false)
	GP.actor = player
	GP.on_foot = false
	GP.sfx("door_close_0%d" % (randi() % 2 + 1), player.global_position)
	GP.sfx(VehicleDB.engine_type(player.vehicle_id) + "_start", player.global_position, -6.0)
	Events.on_foot_changed.emit(false)

## How far the walker is from the parked vehicle (INF while driving).
func vehicle_distance() -> float:
	if walker == null:
		return INF
	return walker.global_position.distance_to(player.global_position)

func can_get_in() -> bool:
	return walker != null and vehicle_distance() <= GET_IN_RANGE + player.half_length()

## Bring the parked vehicle to the nearest road next to you.
func call_vehicle() -> void:
	if walker == null:
		return
	var p := GP.nearest_road(walker.global_position)
	VehicleFX.poof(self, player.global_position + Vector3.UP, Color(1, 1, 1, 0.9), 1.0, 18)
	var to_me := walker.global_position - p
	to_me.y = 0
	var yaw := atan2(-to_me.x, -to_me.z) + PI * 0.5 if to_me.length() > 0.5 else player.rotation.y
	player.place_at(Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * 0.3))
	VehicleFX.poof(self, p + Vector3.UP, Color(1, 1, 1, 0.9), 1.3, 24)
	GP.sfx("unlock_chirp", p, -4.0)
