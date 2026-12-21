extends Node
## Audio service. OWNER: Agent C. Stable API other agents may call:
##   Audio.sfx(name, pos = null, volume_db = 0.0, pitch = 1.0)  # one-shot; name = file stem, e.g. "coin_pickup"
##   Audio.ui(name)                                            # UI click/confirm sounds
##   Audio.music(track_name)                                   # crossfade music
##   Audio.stream(name) -> AudioStream                         # look up a stream by stem (for loops)
## Sound files live in res://assets/audio/<category>/<stem>.ogg (copied from the SFX pack by Agent C).

func sfx(_name: String, _pos: Variant = null, _volume_db: float = 0.0, _pitch: float = 1.0) -> void:
	pass

func ui(_name: String) -> void:
	pass

func music(_track: String) -> void:
	pass

func stream(_name: String) -> AudioStream:
	return null
