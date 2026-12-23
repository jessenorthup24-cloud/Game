extends Node
## Audio service. OWNER: Agent C. Stable API other agents may call:
##   Audio.sfx(name, pos = null, volume_db = 0.0, pitch = 1.0)  # one-shot; name = file stem, e.g. "coin_pickup"
##        pos: null = non-positional, Vector3 = 3D one-shot at that point, Node3D = 3D at its position
##   Audio.ui(name)                                            # UI sounds: click, tap, back, open, close, confirm,
##                                                             # coin, coin_tick, purchase, level_up, fanfare, sticker,
##                                                             # toast, error, photo, wish, pop, xp, unlock, restore, toggle, whoosh
##   Audio.music(track_name)                                   # crossfade music: any lofi_* track in assets/audio/music; "" = fade out
##   Audio.stream(name) -> AudioStream                         # look up a stream by stem (for loops; *_loop stems come back looping)
## Extras (added by C):
##   Audio.ambience(name, volume_db := -14.0)                  # crossfaded looping bed: "country_road_loop", "city_traffic_loop", "night_street_loop", "" = off
##   Audio.loop_player(name, parent, positional := true, volume_db := 0.0) -> Node   # looping player you own (sirens, jingles); queue_free() it to stop
##   Audio.playlist(tracks: Array)                             # rotate music tracks forever (crossfading at each loop end)
##   Audio.apply_settings()                                    # re-read Game.settings (called automatically on Events.settings_changed)
##   Audio.has_sound(name) -> bool
## Buses: Master > Music, SFX, UI (created at runtime). Engine/vehicle loops should use bus &"SFX".
## Sound files live in res://assets/audio/<category>/<stem>.ogg; index generated in res://audio/sound_index.gd.

const SoundIndex := preload("res://audio/sound_index.gd")
const POOL_2D := 14
const POOL_3D := 12
const MUSIC_DB := -9.0

var _pool2d: Array[AudioStreamPlayer] = []
var _pool3d: Array[AudioStreamPlayer3D] = []
var _ui_players: Array[AudioStreamPlayer] = []
var _next2d := 0
var _next3d := 0
var _next_ui := 0
var _cache := {}
var _last_played := {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_current := ""
var _amb_a: AudioStreamPlayer
var _amb_b: AudioStreamPlayer
var _amb_current := ""
var _playlist: Array = []
var _playlist_i := 0
var _music_tween: Tween
var _amb_tween: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_pool2d.append(p)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = &"UI"
		add_child(p)
		_ui_players.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = 12.0
		p.max_distance = 120.0
		p.attenuation_filter_cutoff_hz = 12000.0
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)
		_pool3d.append(p)
	_music_a = _make_bg(&"Music")
	_music_b = _make_bg(&"Music")
	_music_a.finished.connect(_on_music_finished.bind(_music_a))
	_music_b.finished.connect(_on_music_finished.bind(_music_b))
	_amb_a = _make_bg(&"SFX")
	_amb_b = _make_bg(&"SFX")
	if Events.has_signal("settings_changed"):
		Events.settings_changed.connect(apply_settings)
	apply_settings.call_deferred()

func _make_bg(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.volume_db = -80.0
	add_child(p)
	return p

func _ensure_buses() -> void:
	for b in ["Music", "SFX", "UI"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, &"Master")
	# a touch of warmth on the music bus
	var mi := AudioServer.get_bus_index("Music")
	if AudioServer.get_bus_effect_count(mi) == 0:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 9000.0
		AudioServer.add_bus_effect(mi, lp)
	var si := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(si) == 0:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -1.0
		lim.threshold_db = -4.0
		AudioServer.add_bus_effect(si, lim)

func apply_settings() -> void:
	var s: Dictionary = Game.settings
	_set_bus_linear("Music", float(s.get("music", 0.7)))
	_set_bus_linear("SFX", float(s.get("sfx", 0.9)))
	_set_bus_linear("UI", float(s.get("sfx", 0.9)))

func _set_bus_linear(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	v = clampf(v, 0.0, 1.0)
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(v * v) if v > 0.001 else -80.0)

# ---------------------------------------------------------------- lookup
func has_sound(name: String) -> bool:
	return SoundIndex.SOUNDS.has(name)

func stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var path: String = SoundIndex.SOUNDS.get(name, "")
	if path == "":
		for cat in ["ui", "music"]:
			var p := "res://assets/audio/%s/%s.ogg" % [cat, name]
			if ResourceLoader.exists(p):
				path = p
				break
	var s: AudioStream = null
	if path != "" and ResourceLoader.exists(path):
		s = load(path)
		if s is AudioStreamOggVorbis and (name.ends_with("_loop") or path.contains("/music/")):
			s.loop = true
	_cache[name] = s
	return s

func _throttled(name: String, ms: int) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(name, -100000)) < ms:
		return true
	_last_played[name] = now
	return false

# ---------------------------------------------------------------- one-shots
func sfx(name: String, pos: Variant = null, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := stream(name)
	if s == null or _throttled(name, 35):
		return
	if pos is Node3D:
		pos = (pos as Node3D).global_position if (pos as Node3D).is_inside_tree() else null
	if pos is Vector3:
		var p := _pool3d[_next3d]
		_next3d = (_next3d + 1) % _pool3d.size()
		p.stop()
		p.stream = s
		p.global_position = pos
		p.volume_db = volume_db
		p.pitch_scale = pitch
		p.play()
	else:
		var p2 := _pool2d[_next2d]
		_next2d = (_next2d + 1) % _pool2d.size()
		p2.stop()
		p2.stream = s
		p2.volume_db = volume_db
		p2.pitch_scale = pitch
		p2.play()

func ui(name: String) -> void:
	var s := stream(name)
	if s == null or _throttled("ui_" + name, 30):
		return
	var p := _ui_players[_next_ui]
	_next_ui = (_next_ui + 1) % _ui_players.size()
	p.stream = s
	p.pitch_scale = randf_range(0.97, 1.03) if name in ["click", "tap", "pop", "coin_tick"] else 1.0
	p.volume_db = {"coin_tick": -5.0, "click": -4.0, "tap": -3.0, "back": -3.0}.get(name, 0.0)
	p.play()

## Long-lived looping player under `parent` (e.g. a siren on a vehicle). Free it to stop.
func loop_player(name: String, parent: Node, positional := true, volume_db := 0.0) -> Node:
	var s := stream(name)
	var p: Node
	if positional and parent is Node3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 14.0
		p3.max_distance = 140.0
		p3.volume_db = volume_db
		p3.stream = s
		p3.bus = &"SFX"
		p3.autoplay = true
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = volume_db
		p2.stream = s
		p2.bus = &"SFX"
		p2.autoplay = true
		p = p2
	parent.add_child(p)
	return p

# ---------------------------------------------------------------- music
func music(track: String) -> void:
	_playlist.clear()
	_crossfade_music(track)

## `now` false: let the song that's playing finish first (a new district, nightfall).
func playlist(tracks: Array, now := true) -> void:
	if tracks.is_empty():
		music("")
		return
	_playlist = tracks.duplicate()
	if _playlist.has(_music_current):
		_playlist_i = _playlist.find(_music_current)
		_let_it_end()
		return
	if not now and _music_current != "" and (_music_a.playing or _music_b.playing):
		_playlist_i = randi() % _playlist.size() - 1          # not always the same opening song
		_let_it_end()
		return
	_playlist_i = 0
	_crossfade_music(_playlist[0])

## The song that's on now was started on its own (the title) and would loop for ever: let it hand over.
func _let_it_end() -> void:
	var s := stream(_music_current)
	if s is AudioStreamOggVorbis:
		s.loop = false

func current_music() -> String:
	return _music_current

func _crossfade_music(track: String, seconds := 2.5) -> void:
	if track == _music_current:
		return
	_music_current = track
	var old := _music_a if _music_a.playing and _music_a.volume_db > -60.0 else _music_b
	var new := _music_b if old == _music_a else _music_a
	if _music_tween:
		_music_tween.kill()
	if old.playing:
		_music_tween = create_tween()
		_music_tween.tween_property(old, "volume_db", -80.0, seconds).set_trans(Tween.TRANS_SINE)
		_music_tween.tween_callback(old.stop)
	if track == "":
		return
	var s := stream(track)
	if s == null:
		return
	if s is AudioStreamOggVorbis:
		s.loop = _playlist.is_empty()
	new.stream = s
	new.volume_db = -40.0
	new.play()
	var t2 := create_tween()
	t2.tween_property(new, "volume_db", MUSIC_DB, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _on_music_finished(p: AudioStreamPlayer) -> void:
	if _playlist.is_empty():
		return
	_playlist_i = (_playlist_i + 1) % _playlist.size()
	var nxt: String = _playlist[_playlist_i]
	if nxt == _music_current:
		p.play()
		return
	_music_current = ""
	_crossfade_music(nxt, 0.3)

# ---------------------------------------------------------------- ambience
func ambience(name: String, volume_db := -14.0) -> void:
	if name == _amb_current:
		return
	_amb_current = name
	var old := _amb_a if _amb_a.playing else _amb_b
	var new := _amb_b if old == _amb_a else _amb_a
	if _amb_tween:
		_amb_tween.kill()
	if old.playing:
		_amb_tween = create_tween()
		_amb_tween.tween_property(old, "volume_db", -80.0, 3.0)
		_amb_tween.tween_callback(old.stop)
	if name == "":
		return
	var s := stream(name)
	if s == null:
		return
	new.stream = s
	new.volume_db = -60.0
	new.play()
	create_tween().tween_property(new, "volume_db", volume_db, 3.0)
