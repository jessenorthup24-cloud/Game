class_name StoryScene
extends CanvasLayer
## A story moment: somebody's portrait and what they say, one tap per line. Lines from "walter" show as a
## page of his notebook instead. The world waits meanwhile (unless `live`, for Lantern Night).
##   await StoryScene.play(host, [["mo", "Hello!"], ["walter", "FOUNTAIN. Fix it."]])
##   await StoryScene.chapter(host, 1)      full-screen chapter card
##   await StoryScene.lantern(host, "amber")

const LANTERNS := {"amber": Color("#ffb52e"), "blue": Color("#4db4ff"), "green": Color("#6fdc6a"), "red": Color("#ff5a4f"), "violet": Color("#b78bff")}
const ORDER := ["amber", "blue", "green", "red", "violet"]
const LANTERN_NAMES := {"amber": "The Amber Lantern", "blue": "The Blue Lantern", "green": "The Green Lantern", "red": "The Red Lantern", "violet": "The Violet Lantern"}
const NUMBERS := ["", "One", "Two", "Three", "Four", "Five"]
const HAND := preload("res://assets/fonts/patrick-hand-latin-400-normal.woff2")

static var auto := false             # tests: lines advance by themselves
static var _open := 0

signal _next
signal done

var _root: Control
var _dim: ColorRect
var _card: PanelContainer
var _name: Label
var _tag: PanelContainer
var _text: Label
var _more: Label
var _face: SubViewportContainer
var _vp: SubViewport
var _who: Citizen
var _who_key := ""
var _note: Control
var _note_text: Label
var _skip := false
var _typing := false
var _paused_here := false
var _live := false
var _ins := Vector4(20, 20, 20, 20)

static func is_open() -> bool:
	return _open > 0

static func cast(key: String) -> Array:
	var d: Dictionary = Game.data.get("story", {})
	return (d.get("cast", {}) as Dictionary).get(key, [key.capitalize(), "casual_male"])

static func play(host: Node, lines: Array, live := false) -> void:
	if lines.is_empty():
		return
	var s := StoryScene.new()
	s._live = live
	host.get_tree().root.add_child(s)
	s._run(lines)
	await s.done

static func chapter(host: Node, n: int) -> void:
	var s := StoryScene.new()
	host.get_tree().root.add_child(s)
	s._run_chapter(n)
	await s.done

static func lantern(host: Node, col: String, have: int) -> void:
	var s := StoryScene.new()
	host.get_tree().root.add_child(s)
	s._run_lantern(col, have)
	await s.done

func _enter_tree() -> void:
	_open += 1

func _exit_tree() -> void:
	_open -= 1

func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(UIKit.OVERLAY_GROUP)
	if not _live and not get_tree().paused and DisplayServer.get_name() != "headless":
		get_tree().paused = true
		_paused_here = true
	_root = Control.new()
	_root.theme = UIKit.THEME
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_tap())
	add_child(_root)
	_dim = ColorRect.new()
	_dim.color = Color(UIKit.INK, 0.0)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)
	_ins = UIKit.safe_insets(get_viewport(), 22.0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_tap()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and UIKit.is_top_overlay(self):
		_tap()

func _tap() -> void:
	if _typing:
		_typing = false              # first tap finishes the line, the next one moves on
	else:
		_next.emit()

func _close() -> void:
	var t := create_tween().set_parallel()
	t.tween_property(_root, "modulate:a", 0.0, 0.22)
	await t.finished
	if _paused_here:
		get_tree().paused = false
	done.emit()
	queue_free()

# ------------------------------------------------------------------ talking
func _run(lines: Array) -> void:
	_build()
	create_tween().tween_property(_dim, "color:a", 0.18 if _live else 0.42, 0.25)
	UIKit.play("open")
	for l in lines:
		if _skip:
			break
		await _say(str(l[0]), str(l[1]))
	_close()

func _build() -> void:
	var vs := _root.get_viewport_rect().size
	# portrait
	_face = SubViewportContainer.new()
	_face.stretch = true
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.size = Vector2(400, 520)
	_root.add_child(_face)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_face.add_child(_vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.95, 0.9)
	e.ambient_light_energy = 0.7
	env.environment = e
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.1
	_vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 27.0
	cam.position = Vector3(0.0, 1.58, -3.9)
	cam.rotation = Vector3(-0.03, PI, 0)
	_vp.add_child(cam)
	# speech card
	_card = UIKit.panel("Banner")
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text = UIKit.label("", "Body", HORIZONTAL_ALIGNMENT_LEFT, true)
	_text.add_theme_font_size_override("font_size", 36)
	_text.add_theme_color_override("font_color", UIKit.INK)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.custom_minimum_size = Vector2(vs.x - 48 - 60, 190)
	var pad := Control.new()             # room for the name tag that overlaps the top edge
	pad.custom_minimum_size.y = 8
	v.add_child(pad)
	v.add_child(_text)
	_more = UIKit.label("Tap to go on", "Caption", HORIZONTAL_ALIGNMENT_RIGHT)
	_more.add_theme_color_override("font_color", UIKit.CORAL)
	v.add_child(_more)
	_card.add_child(v)
	_root.add_child(_card)
	_card.custom_minimum_size.x = vs.x - 48
	_card.size = Vector2(vs.x - 48, 0)
	_card.position = Vector2(24, vs.y - _ins.w - 330)
	_tag = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = UIKit.CORAL
	sb.set_corner_radius_all(26)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_tag.add_theme_stylebox_override("panel", sb)
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = UIKit.label("", "Light")
	_tag.add_child(_name)
	_root.add_child(_tag)
	_face.position = Vector2(14, _card.position.y - 492)
	_build_note(vs)
	var sk := UIKit.button("Skip", "SoftButton", "", 76)
	sk.click_sound = "back"
	sk.custom_minimum_size.x = 140
	sk.size = Vector2(140, 76)
	sk.position = Vector2(vs.x - _ins.z - 148, _ins.y + 8)
	sk.pressed.connect(func() -> void:
		_skip = true
		_typing = false
		_next.emit())
	_root.add_child(sk)

func _build_note(vs: Vector2) -> void:
	_note = Control.new()
	_note.size = Vector2(minf(vs.x - 90, 620), 640)
	_note.position = Vector2((vs.x - _note.size.x) * 0.5, vs.y * 0.5 - 360)
	_note.pivot_offset = _note.size * 0.5
	_note.rotation = -0.025
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.draw.connect(_draw_note)
	_note.visible = false
	_root.add_child(_note)
	var head := UIKit.label("Walter's Odd Jobs Book", "Caption")
	head.add_theme_font_override("font", HAND)
	head.add_theme_font_size_override("font_size", 32)
	head.add_theme_color_override("font_color", Color("#b5553c"))
	head.position = Vector2(92, 26)
	head.size = Vector2(_note.size.x - 120, 40)
	_note.add_child(head)
	_note_text = UIKit.label("", "Body", HORIZONTAL_ALIGNMENT_LEFT, true)
	_note_text.add_theme_font_override("font", HAND)
	_note_text.add_theme_font_size_override("font_size", 42)
	_note_text.add_theme_constant_override("line_spacing", 0)
	_note_text.add_theme_color_override("font_color", Color("#2f3f6b"))
	_note_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_note_text.position = Vector2(92, 84)
	_note_text.size = Vector2(_note.size.x - 122, _note.size.y - 110)
	_note.add_child(_note_text)

func _draw_note() -> void:
	var s := _note.size
	_note.draw_rect(Rect2(Vector2(10, 16), s), Color(0, 0, 0, 0.25))
	_note.draw_rect(Rect2(Vector2(6, 6), s), Color("#e9dcc0"))
	_note.draw_rect(Rect2(Vector2.ZERO, s), Color("#fff9ea"))
	var y := 84.0 + 52.0
	while y < s.y - 20.0:
		_note.draw_line(Vector2(0, y), Vector2(s.x, y), Color("#bcd3e6", 0.7), 2.0)
		y += 52.0
	_note.draw_line(Vector2(74, 0), Vector2(74, s.y), Color("#e79a94", 0.8), 2.5)
	for k in 3:
		_note.draw_circle(Vector2(36, s.y * (0.15 + 0.35 * k)), 13, Color(UIKit.INK, 0.35))
	_note.draw_arc(Vector2(s.x - 96, s.y - 70), 44, 0.4, TAU - 0.2, 40, Color("#a8713f", 0.22), 7.0)      # a mug has been here

func _say(who: String, text: String) -> void:
	var c := cast(who)
	var note := who == "walter"
	_note.visible = note
	_card.visible = not note
	_tag.visible = not note
	_face.visible = not note
	var label := _note_text if note else _text
	if note:
		UIKit.play("photo")
		UIKit.pop_in(_note, 0.0, 0.85)
	elif who != _who_key:
		_set_face(str(c[1]), str(c[0]))
		_who_key = who
	_name.text = str(c[0])
	_tag.size = Vector2.ZERO
	label.text = text
	label.visible_characters = 0
	_more.modulate.a = 0.0
	await get_tree().process_frame
	if not note:
		_tag.position = Vector2(48, _card.position.y - _tag.size.y * 0.55)
	# type it out, with a little murmur per word or so
	_typing = true
	var n := text.length()
	var pitch := 0.8 + float(absi(hash(who)) % 100) * 0.009
	var shown := 0.0
	var last := 0
	while _typing and shown < n and not auto:
		shown += get_process_delta_time() * (62.0 if not note else 90.0)
		label.visible_characters = int(shown)
		if int(shown) - last >= 4:
			last = int(shown)
			if text.substr(last, 1) != " ":
				Audio.sfx("page_scratch" if note else "voice_blip", null, -30.0 if note else -17.0, pitch * randf_range(0.93, 1.09))
			if _who and not note:
				_who.position.y = absf(sin(shown * 0.35)) * 0.012
		await get_tree().process_frame
	_typing = false
	label.visible_characters = -1
	if auto:
		await get_tree().process_frame
		return
	if note:
		_more.modulate.a = 0.0
	else:
		create_tween().tween_property(_more, "modulate:a", 1.0, 0.2)
	await _next
	if not _skip:
		UIKit.play("tap")

func _set_face(stem: String, who: String) -> void:
	if _who and is_instance_valid(_who):
		_who.queue_free()
	_who = null
	if stem == "":
		return
	_who = Citizen.make(absi(hash(who)), 1.0, "", stem)
	if _who == null:
		return
	_who.process_mode = Node.PROCESS_MODE_ALWAYS
	_vp.add_child(_who)
	_who.rotation.y = 0.16
	_face.pivot_offset = Vector2(_face.size.x * 0.5, _face.size.y)
	_face.scale = Vector2(0.9, 0.9)
	_face.modulate.a = 0.0
	var t := create_tween().set_parallel()
	t.tween_property(_face, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_face, "modulate:a", 1.0, 0.15)

# ------------------------------------------------------------------ chapter card
func _run_chapter(n: int) -> void:
	var d: Dictionary = Game.data.get("story", {})
	var ch: Dictionary = {}
	for c in d.get("chapters", []):
		if int(c.n) == n:
			ch = c
	var vs := _root.get_viewport_rect().size
	_dim.color = Color("#232540", 0.0)
	create_tween().tween_property(_dim, "color:a", 0.96, 0.5)
	var v := UIKit.vbox(14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.position = Vector2(50, vs.y * 0.3)
	v.size = Vector2(vs.x - 100, 0)
	_root.add_child(v)
	var row := lantern_row(n - 1, 92.0)
	v.add_child(row)
	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	v.add_child(gap)
	for l in [["Chapter %s" % NUMBERS[clampi(n, 0, 5)], "Light", UIKit.PEACH, 38], [str(ch.get("title", "")), "Title", UIKit.PAPER, 72],
			[str(ch.get("place", "")), "Light", LANTERNS.get(ch.get("lantern", "amber"), UIKit.GOLD), 36], [str(ch.get("blurb", "")), "Body", Color(1, 1, 1, 0.8), 32]]:
		var lb := UIKit.label(l[0], l[1], HORIZONTAL_ALIGNMENT_CENTER, true)
		lb.add_theme_color_override("font_color", l[2])
		lb.add_theme_font_size_override("font_size", l[3])
		v.add_child(lb)
	v.modulate.a = 0.0
	create_tween().tween_property(v, "modulate:a", 1.0, 0.7).set_delay(0.35)
	UIKit.play("fanfare")
	await _hold(4.5)
	_close()

func _hold(sec: float) -> void:
	var over := [false]
	var stop := func() -> void: over[0] = true
	_next.connect(stop)
	var t := 0.0
	var need := 0.02 if auto else sec
	while t < need and not (over[0] and t > 0.8):
		await get_tree().process_frame
		t += get_process_delta_time()

# ------------------------------------------------------------------ lanterns
class LanternIcon extends Control:
	var col := Color.WHITE
	var lit := true
	var _t := randf() * 9.0
	func _process(d: float) -> void:
		_t += d
		if lit:
			queue_redraw()
	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := size * 0.5
		var w := s * 0.27
		var h := s * 0.3
		var glass := col if lit else Color(0.55, 0.57, 0.68, 0.55)
		if lit:
			var k := 0.9 + sin(_t * 2.6) * 0.1
			for i in 6:
				draw_circle(c, s * (0.62 - i * 0.07) * k, Color(col, 0.05 + 0.015 * i))
		var metal := Color("#3a3d57") if not lit else Color("#4a3b2c")
		draw_arc(c - Vector2(0, h * 1.25), s * 0.1, PI, TAU, 16, metal, s * 0.03, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-w * 0.75, -h), c + Vector2(w * 0.75, -h), c + Vector2(w * 0.4, -h * 1.3), c + Vector2(-w * 0.4, -h * 1.3)]), metal)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-w * 0.7, -h), c + Vector2(w * 0.7, -h), c + Vector2(w, 0), c + Vector2(w * 0.7, h), c + Vector2(-w * 0.7, h), c + Vector2(-w, 0)]), glass)
		if lit:
			draw_circle(c + Vector2(0, h * 0.15), s * 0.13, Color(1, 1, 0.92, 0.85))
		for x in [-0.35, 0.35]:
			draw_line(c + Vector2(w * x * 1.6, -h), c + Vector2(w * x * 1.6, h), metal, s * 0.018, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-w * 0.8, h), c + Vector2(w * 0.8, h), c + Vector2(w * 0.6, h * 1.25), c + Vector2(-w * 0.6, h * 1.25)]), metal)

static func lantern_icon(col: String, lit: bool, px: float) -> Control:
	var l := LanternIcon.new()
	l.col = LANTERNS.get(col, Color.WHITE)
	l.lit = lit
	l.custom_minimum_size = Vector2(px, px)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func lantern_row(have: int, px: float) -> Control:
	var h := UIKit.hbox(int(px * 0.12))
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 5:
		h.add_child(lantern_icon(ORDER[i], i < have, px))
	return h

func _run_lantern(col: String, have: int) -> void:
	var vs := _root.get_viewport_rect().size
	create_tween().tween_property(_dim, "color:a", 0.8, 0.4)
	var big := lantern_icon(col, true, 380)
	big.size = Vector2(380, 380)
	big.position = Vector2((vs.x - 380) * 0.5, vs.y * 0.24)
	big.pivot_offset = Vector2(190, 190)
	big.scale = Vector2(0.1, 0.1)
	_root.add_child(big)
	var t := create_tween()
	t.tween_property(big, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	UIKit.play("restore")
	Game.vibrate(60, 0.6)
	var v := UIKit.vbox(16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.position = Vector2(40, vs.y * 0.24 + 400)
	v.size = Vector2(vs.x - 80, 0)
	var a := UIKit.label(LANTERN_NAMES.get(col, "A lantern"), "Title", HORIZONTAL_ALIGNMENT_CENTER, true)
	a.add_theme_font_size_override("font_size", 62)
	a.add_theme_color_override("font_color", UIKit.PAPER)
	v.add_child(a)
	var b := UIKit.label("%d of 5. Its light is back at the fountain." % have, "Body", HORIZONTAL_ALIGNMENT_CENTER, true)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	v.add_child(b)
	v.add_child(lantern_row(have, 84.0))
	_root.add_child(v)
	UIKit.pop_in(v, 0.35, 0.9)
	await _hold(5.0)
	_close()
