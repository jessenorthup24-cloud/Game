class_name EngineSound
extends Node3D
## Vehicle engine audio (ported from the Vehicle SFX pack's engine_sound.gd by Agent C).
##
## HOW TO USE (Agent B):
##   var eng := EngineSound.new()
##   eng.engine = EngineSound.engine_for(vehicle_row.get("engine", "car"))   # vehicles.json "engine" field
##   vehicle_node.add_child(eng)
##   # every frame:
##   eng.drive(speed_kmh, top_speed_kmh, throttle_0_to_1)   # simulates gears + rpm, calls shift() on upshifts
##   # or set eng.rpm / eng.throttle yourself.
##   eng.start() / eng.stop()  # optional ignition one-shots (autostart is on by default)
##   eng.volume_db = -6.0      # overall level
## Engine types (vehicles.json "engine"): car, sports_car, muscle_car, truck, van, motorbike, scooter, supercar,
## rally_car, race_car, dirt_bike, electric_car, plus single-loop types bicycle, tractor, golf_cart, go_kart.
## Aliases accepted by engine_for(): bus/garbage/fire/tow -> truck, taxi/police/ambulance -> car,
## icecream -> van, bike/chopper -> motorbike, ev -> electric_car.
## Plays on the "SFX" bus so the volume setting applies. Loops come from res://assets/audio/engines/.

const ENGINES := {
	"car": {"idle": 850, "redline": 6500, "loops": [["idle", 840.0], ["low", 1980.0], ["mid", 3390.0], ["high", 4800.0], ["redline", 6210.0]], "decel": 3960.0, "gears": 5},
	"sports_car": {"idle": 950, "redline": 8500, "loops": [["idle", 960.0], ["low", 2460.0], ["mid", 4350.0], ["high", 6240.0], ["redline", 8130.0]], "decel": 5100.0, "gears": 6},
	"muscle_car": {"idle": 700, "redline": 6000, "loops": [["idle", 690.0], ["low", 1770.0], ["mid", 3090.0], ["high", 4410.0], ["redline", 5730.0]], "decel": 3630.0, "gears": 4},
	"truck": {"idle": 600, "redline": 2400, "loops": [["idle", 600.0], ["low", 960.0], ["mid", 1410.0], ["high", 1860.0], ["redline", 2310.0]], "decel": 1590.0, "gears": 6},
	"motorbike": {"idle": 1300, "redline": 13000, "loops": [["idle", 1290.0], ["low", 3630.0], ["mid", 6570.0], ["high", 9480.0], ["redline", 12420.0]], "decel": 7740.0, "gears": 5},
	"scooter": {"idle": 1700, "redline": 8500, "loops": [["idle", 1710.0], ["low", 3060.0], ["mid", 4770.0], ["high", 6450.0], ["redline", 8160.0]], "decel": 5430.0, "gears": 1},
	"supercar": {"idle": 1000, "redline": 9000, "loops": [["idle", 990.0], ["low", 2610.0], ["mid", 4590.0], ["high", 6600.0], ["redline", 8610.0]], "decel": 5400.0, "gears": 7},
	"rally_car": {"idle": 1100, "redline": 8000, "loops": [["idle", 1110.0], ["low", 2490.0], ["mid", 4200.0], ["high", 5940.0], ["redline", 7650.0]], "decel": 4890.0, "gears": 5},
	"race_car": {"idle": 4000, "redline": 18000, "loops": [["idle", 3990.0], ["low", 6810.0], ["mid", 10290.0], ["high", 13800.0], ["redline", 17310.0]], "decel": 11700.0, "gears": 6},
	"dirt_bike": {"idle": 1900, "redline": 11000, "loops": [["idle", 1905.0], ["low", 3720.0], ["mid", 6000.0], ["high", 8265.0], ["redline", 10545.0]], "decel": 6900.0, "gears": 5},
	"van": {"idle": 800, "redline": 4500, "loops": [["idle", 810.0], ["low", 1530.0], ["mid", 2460.0], ["high", 3390.0], ["redline", 4320.0]], "decel": 2820.0, "gears": 5},
	# pseudo rpm for the electric motor's three loops; no off-throttle loop
	"electric_car": {"idle": 600, "redline": 9000, "loops": [["slow", 1500.0], ["mid", 4500.0], ["fast", 8000.0]], "decel": 0.0, "gears": 1},
}
## Single-loop sounds pitched by speed: [stem, base pitch, pitch at top speed]
const SIMPLE := {
	"bicycle": ["bicycle_ride_loop", 0.8, 1.35],
	"tractor": ["tractor_loop", 0.85, 1.4],
	"golf_cart": ["golf_cart_loop", 0.8, 1.4],
	"go_kart": ["go_kart_loop", 0.8, 1.6],
	"e_scooter": ["electric_scooter_loop", 0.8, 1.5],
}
const ALIASES := {
	"bus": "truck", "garbage": "truck", "fire": "truck", "tow": "truck", "construction": "truck", "farm": "tractor",
	"taxi": "car", "police": "car", "ambulance": "car", "icecream": "van", "bike": "motorbike", "chopper": "motorbike",
	"ev": "electric_car", "electric": "electric_car", "sports": "sports_car", "muscle": "muscle_car", "race": "race_car",
	"rally": "rally_car", "dirtbike": "dirt_bike", "kart": "go_kart",
}

static func engine_for(kind: String) -> String:
	kind = kind.to_lower()
	if ENGINES.has(kind) or SIMPLE.has(kind):
		return kind
	return ALIASES.get(kind, "car")

@export var engine := "car":
	set(value):
		engine = engine_for(value)
		if is_inside_tree():
			_load()
@export var rpm := 0.0
@export_range(0.0, 1.0) var throttle := 0.0
@export_range(-40.0, 12.0) var volume_db := -4.0
@export var positional := true
@export var unit_size := 9.0
@export var bus := &"SFX"
@export var autostart := true

var running := false
var gear := 1
var _loops: Array = []  # [player, rpm]: on-throttle loops, then (optionally) the off-throttle loop
var _has_decel := false
var _gain: PackedFloat32Array
var _shot: Node
var _fade := 0.0
var _catch := -1.0
var _simple: Node = null
var _simple_speed := 0.0
var _shift_cool := 0.0

func _ready() -> void:
	_load()
	if autostart:
		running = true
		_fade = 1.0

func start() -> void:
	if running:
		return
	running = true
	var clip := _play_shot("%s_start" % engine)
	_catch = clip.get_length() - 0.35 if clip else 0.0

func stop() -> void:
	if not running:
		return
	running = false
	_catch = -1.0

func shift() -> void:
	if running and _shift_cool <= 0.0:
		_shift_cool = 0.5
		_play_shot("%s_gear_shift" % engine, -8.0)

## Convenience: derive gear + rpm from speed. throttle 0..1.
func drive(speed_kmh: float, top_speed_kmh: float, throttle_in: float) -> void:
	throttle = clampf(throttle_in, 0.0, 1.0)
	var s := clampf(absf(speed_kmh) / maxf(top_speed_kmh, 1.0), 0.0, 1.05)
	_simple_speed = s
	if not ENGINES.has(engine):
		return
	var e: Dictionary = ENGINES[engine]
	var gears: int = int(e.get("gears", 5))
	var idle := float(e.idle)
	var red := float(e.redline)
	if gears <= 1:
		rpm = lerpf(idle, red * 0.92, pow(s, 0.85)) + throttle * (red - idle) * 0.05
		return
	# gear bands overlap a little so upshifts drop rpm to ~60% of the band
	var g := clampi(int(floor(s * gears * 0.999)) + 1, 1, gears)
	if g > gear:
		shift()
	gear = g
	var lo := float(g - 1) / gears
	var hi := float(g) / gears
	var frac := clampf((s - lo) / (hi - lo), 0.0, 1.0)
	var band_lo := 0.42 if g > 1 else 0.0
	var target := lerpf(idle + (red - idle) * band_lo, red * 0.9, frac)
	target += throttle * (red - idle) * 0.04
	rpm = lerpf(rpm if rpm > 0.0 else idle, target, 0.25)

func _process(delta: float) -> void:
	_shift_cool -= delta
	if _simple:
		var cfg: Array = SIMPLE[engine]
		var on := 1.0 if running else 0.0
		_fade = move_toward(_fade, on, delta / 0.3)
		_simple.pitch_scale = lerpf(float(cfg[1]), float(cfg[2]), clampf(_simple_speed, 0.0, 1.0))
		var level := 1.0 if engine != "bicycle" else clampf(_simple_speed * 4.0, 0.0, 1.0)
		_simple.volume_db = volume_db + maxf(linear_to_db(maxf(level * _fade, 0.0001)), -80.0)
		return
	if _loops.is_empty():
		return
	if _catch >= 0.0:
		_catch -= delta
	var target := 1.0 if running and _catch < 0.0 else 0.0
	_fade = move_toward(_fade, target, delta / (0.3 if target > 0.0 else 0.12))
	var e: Dictionary = ENGINES[engine]
	var r := clampf(rpm, float(e.idle), float(e.redline))
	var n_on := _loops.size() - (1 if _has_decel else 0)
	var i := 0
	while i < n_on - 2 and r > _loops[i + 1][1]:
		i += 1
	var t := clampf((r - _loops[i][1]) / (_loops[i + 1][1] - _loops[i][1]), 0.0, 1.0)
	var near_idle := clampf(1.0 - (r - _loops[0][1]) / (_loops[1][1] - _loops[0][1]), 0.0, 1.0)
	var on := maxf(throttle, near_idle) if _has_decel else 1.0
	var want := PackedFloat32Array()
	want.resize(_loops.size())
	want[i] = cos(t * PI / 2) * sqrt(on)
	want[i + 1] = sin(t * PI / 2) * sqrt(on)
	if _has_decel:
		want[want.size() - 1] = sqrt(1.0 - on)
	var k := 1.0 - exp(-delta * 25.0)
	for j in _loops.size():
		_gain[j] = lerpf(_gain[j], want[j], k)
		var p = _loops[j][0]
		p.pitch_scale = clampf(r / _loops[j][1], 0.3, 3.0)
		p.volume_db = volume_db + maxf(linear_to_db(maxf(_gain[j] * _fade, 0.0001)), -80.0)

func _load() -> void:
	for child in get_children():
		if child.has_meta("engine_sound"):
			child.queue_free()
	_loops.clear()
	_simple = null
	_has_decel = false
	if SIMPLE.has(engine):
		_simple = _player()
		_simple.stream = _stream(SIMPLE[engine][0])
		_simple.volume_db = -80.0
		_simple.play()
		_shot = _player()
		return
	if not ENGINES.has(engine):
		engine = "car"
	var e: Dictionary = ENGINES[engine]
	var names := []
	for step in e.loops:
		names.append(["%s_%s_loop" % [engine, step[0]], step[1]])
	if float(e.decel) > 0.0:
		names.append(["%s_decel_loop" % engine, e.decel])
		_has_decel = true
	for n in names:
		var p := _player()
		p.stream = _stream(n[0])
		p.volume_db = -80.0
		p.play()
		_loops.append([p, n[1]])
	_gain = PackedFloat32Array()
	_gain.resize(_loops.size())
	_shot = _player()

func _play_shot(stem: String, db := 0.0) -> AudioStream:
	var s := _stream(stem)
	if s and _shot:
		_shot.stream = s
		_shot.volume_db = volume_db + db
		_shot.play()
	return s

func _player() -> Node:
	var p: Node = AudioStreamPlayer3D.new() if positional else AudioStreamPlayer.new()
	if positional:
		p.unit_size = unit_size
		p.max_distance = 90.0
	p.bus = bus
	p.set_meta("engine_sound", true)
	add_child(p)
	return p

func _stream(stem: String) -> AudioStream:
	var a := get_node_or_null("/root/Audio")
	if a and a.has_method("stream"):
		return a.stream(stem)
	for cat in ["engines", "driving", "others"]:
		var path := "res://assets/audio/%s/%s.ogg" % [cat, stem]
		if ResourceLoader.exists(path):
			var s: AudioStream = load(path)
			if stem.ends_with("_loop") and s is AudioStreamOggVorbis:
				s.loop = true
			return s
	return null
