class_name AnimStrip
extends TextureRect
## Plays a horizontal sprite strip (UI pack animated icons: 12 frames @ 12 fps). Agent C.
## names: "coin-spin" (white, tint it), "chest-open", "level-up", "gem-shine".

@export var strip: Texture2D
@export var frames := 12
@export var fps := 12.0
@export var looping := true
@export var playing := true

var _atlas := AtlasTexture.new()
var _t := 0.0

static func make(name: String, px := 128.0) -> AnimStrip:
	var a := AnimStrip.new()
	a.strip = load("res://assets/ui/anim/%s.png" % name)
	a.custom_minimum_size = Vector2(px, px)
	a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	a.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return a

func _ready() -> void:
	_setup()

func _setup() -> void:
	if strip == null:
		return
	_atlas.atlas = strip
	var fw := float(strip.get_width()) / frames
	_atlas.region = Rect2(0, 0, fw, strip.get_height())
	texture = _atlas

func restart() -> void:
	_t = 0.0
	playing = true

func _process(delta: float) -> void:
	if not playing or strip == null:
		return
	_t += delta
	var f := int(_t * fps)
	if f >= frames:
		if looping:
			_t = fmod(_t, frames / fps)
			f = int(_t * fps) % frames
		else:
			f = frames - 1
			playing = false
	var fw := float(strip.get_width()) / frames
	_atlas.region = Rect2(f * fw, 0, fw, strip.get_height())
