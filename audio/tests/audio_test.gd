extends Node3D
## Headless smoke test for Audio + EngineSound (Agent C). Prints problems; run with --quit-after 120.

var engines: Array = []
var f := 0

func _ready() -> void:
	Game.persist = false
	for e in EngineSound.ENGINES.keys() + EngineSound.SIMPLE.keys():
		var s := EngineSound.new()
		s.engine = e
		add_child(s)
		engines.append(s)
	for n in ["coin_pickup", "car_horn_short_01", "bump_01", "country_road_loop"]:
		if Audio.stream(n) == null:
			print("MISSING stream ", n)
	for n in ["click", "level_up", "fanfare", "lofi_cat_caffe", "lofi_oceanside", "lofi_chill_lofi"]:
		if Audio.stream(n) == null:
			print("MISSING ui/music ", n)
	Audio.sfx("coin_pickup")
	Audio.sfx("bump_01", Vector3(3, 0, 0))
	Audio.ui("click")
	Audio.playlist(["lofi_cat_caffe", "lofi_oceanside"])
	Audio.ambience("country_road_loop")
	var lp := Audio.loop_player("police_wail_loop", self)
	print("loop player ok: ", lp != null)

func _process(_d: float) -> void:
	f += 1
	for s in engines:
		s.drive(f * 0.8, 70.0, 1.0)
	if f == 100:
		for s in engines:
			print(s.engine, " rpm=", int(s.rpm), " gear=", s.gear)
		print("music: ", Audio.current_music())
