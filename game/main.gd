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
var peds: Node
var hud: Node
var menu: Node
var _switching := false
var _photo_mode := false

func _ready() -> void:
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
	Events.player_vehicle_spawned.emit(player)
	GP.sfx(VehicleDB.engine_type(vid) + "_start", player.global_position, -6.0)

func _spawn_town() -> void:
	if ResourceLoader.exists(TOWN_SCENE) and FileAccess.file_exists("res://world/READY"):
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
	if Game.current_vehicle != id and Game.is_vehicle_unlocked(id):
		Game.select_vehicle(id)     # re-emits vehicle_selected; guarded by _switching / same id
	_switching = true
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
