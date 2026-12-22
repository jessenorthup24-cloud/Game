class_name CollectReveal
extends CanvasLayer
## The little "into the book" moment when you find something:
##  - a stamp: the Stamp Book pops open on that district's page and the new stamp thumps into its
##    empty slot with a squash, a burst of confetti and the page counter ticking up;
##  - a postcard: the fresh snapshot shrinks into a white-bordered photo, the book pops up on the
##    postcard page and the photo slides into its corner tabs.
## Tap anywhere (after a moment) to close; it also closes by itself. Several finds queue up.

const PAGE := Color("#fff6e3")
const COVER := Color("#8c4a2f")
const GRID_TOP := 118.0
const SLOT := Color("#ead9b8")

static var _queue: Array = []
static var _showing: CollectReveal = null

var _ui: Control            # carries the game's theme (fonts!) to everything in here
var _book: Control
var _page: Control
var _can_close := false
var _closing := false
var _paused_here := false

static func stamp(id: String, host: Node) -> void:
	_enqueue({"kind": "stamp", "id": id}, host)

static func postcard(id: String, photo: String, host: Node) -> void:
	_enqueue({"kind": "postcard", "id": id, "photo": photo}, host)

## True while a find is on screen or waiting its turn (HUD banners hold back until the book closes).
static func is_busy() -> bool:
	return (_showing != null and is_instance_valid(_showing)) or not _queue.is_empty()

static func _enqueue(job: Dictionary, host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	if _showing and is_instance_valid(_showing):
		_queue.append(job)
		return
	var r := CollectReveal.new()
	host.get_tree().root.add_child(r)
	r._run(job)

func _ready() -> void:
	layer = 58
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("collect_reveal")
	add_to_group(UIKit.OVERLAY_GROUP)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _can_close and UIKit.is_top_overlay(self):
		_close()

func _run(job: Dictionary) -> void:
	_showing = self
	# Freeze the world while the book is open (not in headless test runs, which keep driving).
	if DisplayServer.get_name() != "headless" and not get_tree().paused:
		get_tree().paused = true
		_paused_here = true
	_ui = Control.new()
	_ui.theme = UIKit.THEME
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	var vs := get_viewport().get_visible_rect().size
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.14, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent):
		if _can_close and ((e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed)):
			_close())
	_ui.add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.55, 0.25)
	var bw := minf(vs.x - 48.0, 640.0)
	# just tall enough for the page's grid: stamps 4 across in 2 rows, postcards 2 across in 3
	var grid_w := bw - 32.0 - 46.0
	var bh := 32.0 + GRID_TOP + 26.0
	if job.kind == "stamp":
		bh += (grid_w - 42.0) / 4.0 * 1.18 * 2.0 + 14.0
	else:
		bh = minf(vs.y * 0.72, bh + (grid_w - 14.0) / 2.0 * 0.72 * 3.0 + 28.0)
	_book = Control.new()
	_book.size = Vector2(bw, bh)
	_book.position = (vs - _book.size) * 0.5 + Vector2(0, 20)
	_book.pivot_offset = _book.size * 0.5
	_book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.visible = false
	_ui.add_child(_book)
	var cover := Panel.new()
	cover.add_theme_stylebox_override("panel", _box(COVER, 26, 10, Color(0, 0, 0, 0.35), 18))
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(cover)
	_page = Panel.new()
	_page.add_theme_stylebox_override("panel", _box(PAGE, 16))
	_page.position = Vector2(16, 16)
	_page.size = _book.size - Vector2(32, 32)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book.add_child(_page)
	var spine := ColorRect.new()                     # stitched spine down the left of the page
	spine.color = Color(COVER, 0.18)
	spine.position = Vector2(0, 0)
	spine.size = Vector2(10, _page.size.y)
	spine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(spine)
	if job.kind == "stamp":
		await _stamp(job.id)
	else:
		await _postcard(job.id, job.get("photo", ""))
	if not is_inside_tree() or _closing:
		return
	_can_close = true
	var hint := UIKit.label("Tap to close", "Caption", HORIZONTAL_ALIGNMENT_CENTER)
	hint.position = Vector2(0, _book.position.y + _book.size.y + 18)
	hint.size = Vector2(vs.x, 34)
	hint.add_theme_color_override("font_color", Color.WHITE)
	hint.modulate = Color(1, 1, 1, 0)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(hint)
	create_tween().tween_property(hint, "modulate:a", 0.85, 0.3)
	get_tree().create_timer(2.6, true).timeout.connect(_close)

func _pop_book() -> void:
	_book.visible = true
	_book.scale = Vector2(0.25, 0.25)
	_book.modulate.a = 0.0
	_book.rotation = -0.12
	var t := create_tween().set_parallel()
	t.tween_property(_book, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_book, "rotation", 0.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(_book, "modulate:a", 1.0, 0.18)

func _title(text: String, sub: String) -> void:
	var t := UIKit.label(text, "Subheading", HORIZONTAL_ALIGNMENT_CENTER)
	t.position = Vector2(0, 16)
	t.size = Vector2(_page.size.x, 48)
	t.add_theme_color_override("font_color", UIKit.INK)
	_page.add_child(t)
	var s := UIKit.label(sub, "Caption", HORIZONTAL_ALIGNMENT_CENTER)
	s.position = Vector2(0, 66)
	s.size = Vector2(_page.size.x, 34)
	s.add_theme_color_override("font_color", Color(UIKit.INK, 0.6))
	_page.add_child(s)

## Slot rects in a grid filling the page below the title.
func _grid(n: int, cols: int, aspect: float, top := GRID_TOP) -> Array:
	var rows := ceili(float(n) / cols)
	var pad := 18.0
	var area := Vector2(_page.size.x - pad * 2 - 10, _page.size.y - top - pad)
	var cw := (area.x - (cols - 1) * 14.0) / cols
	var ch := (area.y - (rows - 1) * 14.0) / rows
	var w := minf(cw, ch / aspect)
	var h := w * aspect
	var out := []
	for i in n:
		var c := i % cols
		var r := i / cols
		var x0 := pad + 10 + (area.x - (cols * w + (cols - 1) * 14.0)) * 0.5
		out.append(Rect2(Vector2(x0 + c * (w + 14.0), top + r * (h + 14.0)), Vector2(w, h)))
	return out

# ------------------------------------------------------------------ stamps
func _stamp(id: String) -> void:
	var row := Game.find_row("collectibles", id)
	var set_id: String = row.get("set", row.get("district", ""))
	var d := Game.find_row("districts", set_id)
	var rows := []
	for s in Game.table("collectibles"):
		if s.get("set", s.get("district", "")) == set_id:
			rows.append(s)
	var cnt := Game.set_count(set_id)
	_title("Stamp Book", "%s  ·  %d/%d" % [d.get("name", set_id.capitalize()), cnt.x - 1, cnt.y])
	var counter: Label = _page.get_child(_page.get_child_count() - 1)
	var rects := _grid(rows.size(), 4, 1.18)
	var target: Rect2
	for i in rows.size():
		var r: Rect2 = rects[i]
		var slot := Panel.new()
		slot.add_theme_stylebox_override("panel", _box(SLOT, 10))
		slot.position = r.position
		slot.size = r.size
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_page.add_child(slot)
		if rows[i].id == id:
			target = r
		elif Game.collectibles.has(rows[i].id):
			_page.add_child(_stamp_card(rows[i], r))
	_pop_book()
	await get_tree().create_timer(0.5, true).timeout
	if _closing:
		return
	var card := _stamp_card(row, target)
	card.pivot_offset = target.size * 0.5
	card.scale = Vector2(2.6, 2.6)
	card.rotation = 0.45
	card.modulate.a = 0.0
	_page.add_child(card)
	var t := create_tween().set_parallel()
	t.tween_property(card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(card, "rotation", randf_range(-0.08, 0.08), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(card, "modulate:a", 1.0, 0.12)
	await t.finished
	if _closing:
		return
	# thump: squash, shake the book, confetti, counter ticks
	UIKit.play("sticker")
	GP.haptic(35, 0.6)
	var sq := create_tween()
	sq.tween_property(card, "scale", Vector2(1.18, 0.86), 0.07)
	sq.tween_property(card, "scale", Vector2(0.94, 1.06), 0.09)
	sq.tween_property(card, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var sh := create_tween()
	var bp := _book.position
	for k in 4:
		sh.tween_property(_book, "position", bp + Vector2(randf_range(-6, 6), randf_range(-4, 4)), 0.035)
	sh.tween_property(_book, "position", bp, 0.05)
	_confetti(_page.global_position + target.get_center())
	counter.text = "%s  ·  %d/%d" % [d.get("name", set_id.capitalize()), cnt.x, cnt.y]
	counter.pivot_offset = counter.size * 0.5
	var ct := create_tween()
	ct.tween_property(counter, "scale", Vector2(1.25, 1.25), 0.1)
	ct.tween_property(counter, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	var nm := UIKit.label(row.get("name", "Stamp"), "Heading", HORIZONTAL_ALIGNMENT_CENTER)
	nm.position = Vector2(0, bp.y - 62)
	nm.size = Vector2(get_viewport().get_visible_rect().size.x, 40)
	nm.add_theme_color_override("font_color", Color.WHITE)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(nm)
	if cnt.y > 0 and cnt.x >= cnt.y:
		await get_tree().create_timer(0.45, true).timeout
		var done := UIKit.label("Page complete!", "Heading", HORIZONTAL_ALIGNMENT_CENTER)
		done.add_theme_color_override("font_color", UIKit.GOLD)
		done.add_theme_color_override("font_outline_color", UIKit.INK)
		done.add_theme_constant_override("outline_size", 18)
		done.add_theme_font_size_override("font_size", 68)
		done.position = Vector2(0, _book.position.y + _book.size.y * 0.5 - 6)
		done.size = Vector2(get_viewport().get_visible_rect().size.x, 60)
		done.pivot_offset = done.size * 0.5
		done.scale = Vector2(0.2, 0.2)
		done.rotation = -0.1
		_ui.add_child(done)
		create_tween().tween_property(done, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_confetti(done.global_position + done.size * 0.5)
	await get_tree().create_timer(0.3, true).timeout

## A stamp: white perforated paper with the sticker art inside.
func _stamp_card(row: Dictionary, r: Rect2) -> Control:
	var c := StampCard.new()
	c.tex = UIKit.tex(row.get("image", ""))
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

class StampCard extends Control:
	var tex: Texture2D
	func _draw() -> void:
		var s := size
		draw_rect(Rect2(Vector2(3, 5), s), Color(0, 0, 0, 0.12))
		draw_rect(Rect2(Vector2.ZERO, s), Color("#fffdf7"))
		# perforations: little bites out of every edge, in the page colour
		var rr := minf(s.x, s.y) * 0.035
		var step := rr * 3.0
		var nx := int(s.x / step)
		var ny := int(s.y / step)
		for i in nx + 1:
			var x := s.x * float(i) / nx
			draw_circle(Vector2(x, 0), rr, CollectReveal.PAGE)
			draw_circle(Vector2(x, s.y), rr, CollectReveal.PAGE)
		for i in ny + 1:
			var y := s.y * float(i) / ny
			draw_circle(Vector2(0, y), rr, CollectReveal.PAGE)
			draw_circle(Vector2(s.x, y), rr, CollectReveal.PAGE)
		var inner := Rect2(Vector2(s.x * 0.1, s.y * 0.08), Vector2(s.x * 0.8, s.y * 0.84))
		draw_rect(inner, Color("#ffe9c9"))
		draw_rect(inner, Color("#e9b872"), false, 2.0)
		if tex:
			var ts := tex.get_size()
			var k := minf(inner.size.x / ts.x, inner.size.y / ts.y) * 0.9
			var ds := ts * k
			draw_texture_rect(tex, Rect2(inner.get_center() - ds * 0.5, ds), false)

# ------------------------------------------------------------------ postcards
func _postcard(id: String, photo: String) -> void:
	var vps := Game.table("viewpoints")
	var idx := 0
	for i in vps.size():
		if vps[i].id == id:
			idx = i
	var tex: Texture2D = null
	if photo != "" and FileAccess.file_exists(photo):
		var img := Image.load_from_file(photo)
		if img:
			tex = ImageTexture.create_from_image(img)
	var vs := get_viewport().get_visible_rect().size
	# 1) the snapshot fills the screen, then shrinks into a white-bordered photo
	var pc := Panel.new()
	pc.add_theme_stylebox_override("panel", _box(Color.WHITE, 6, 0, Color(0, 0, 0, 0.3), 10))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = tex if tex else UIKit.icon("photo-frame", "glyph")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if tex else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.offset_left = 10
	pic.offset_top = 10
	pic.offset_right = -10
	pic.offset_bottom = -34
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(pic)
	var cap := UIKit.label(Game.find_row("viewpoints", id).get("name", "Scenic view"), "Caption", HORIZONTAL_ALIGNMENT_CENTER)
	cap.add_theme_color_override("font_color", UIKit.INK)
	cap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_top = -32
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(cap)
	_ui.add_child(pc)
	pc.position = Vector2(-10, -10)
	pc.size = vs + Vector2(20, 54)
	var mid := Vector2(vs.x * 0.7, vs.x * 0.7 * 0.62 + 44)
	var t := create_tween().set_parallel()
	t.tween_property(pc, "position", (vs - mid) * 0.5 - Vector2(0, vs.y * 0.08), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(pc, "size", mid, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(pc, "rotation", -0.07, 0.45)
	await t.finished
	await get_tree().create_timer(0.35, true).timeout
	if _closing:
		return
	# 2) the book pops up behind it on the postcard page
	_ui.move_child(pc, _ui.get_child_count() - 1)
	_title("Postcards", "%d of %d views" % [Game.viewpoints.size(), vps.size()])
	var per_page := 6
	var first := (idx / per_page) * per_page
	var n := mini(per_page, vps.size() - first)
	var rects := _grid(n, 2, 0.72)
	var target: Rect2
	for i in n:
		var vp: Dictionary = vps[first + i]
		var r: Rect2 = rects[i]
		var slot := Panel.new()
		slot.add_theme_stylebox_override("panel", _box(SLOT, 8))
		slot.position = r.position
		slot.size = r.size
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_page.add_child(slot)
		if vp.id == id:
			target = r
		elif Game.viewpoints.has(vp.id):
			var old := TextureRect.new()
			old.texture = _photo_tex(vp.id)
			old.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			old.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			old.position = r.position + Vector2(6, 6)
			old.size = r.size - Vector2(12, 12)
			old.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if old.texture is ImageTexture:
				old.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			else:
				old.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				old.position += r.size * 0.25
				old.size = r.size * 0.5 - Vector2(12, 12) * 0.5
			_page.add_child(old)
		if vp.id != id:
			_corner_tabs(r)
	_pop_book()
	await get_tree().create_timer(0.55, true).timeout
	if _closing:
		return
	# 3) the photo slides into its slot and settles
	var dest := _page.global_position + target.position
	var s := create_tween().set_parallel()
	s.tween_property(pc, "position", dest, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	s.tween_property(pc, "size", target.size, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	s.tween_property(pc, "rotation", 0.0, 0.5)
	cap.visible = false
	pic.offset_bottom = -8
	pic.offset_left = 6
	pic.offset_right = -6
	pic.offset_top = 6
	await s.finished
	if _closing:
		return
	UIKit.play("photo")
	GP.haptic(25, 0.4)
	var sq := create_tween()
	pc.pivot_offset = pc.size * 0.5
	sq.tween_property(pc, "scale", Vector2(1.06, 1.06), 0.08)
	sq.tween_property(pc, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK)
	# tabs over the new photo's corners
	var tabs := Control.new()
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(tabs)
	_corner_tabs(Rect2(dest, target.size), tabs)
	_confetti(dest + target.size * 0.5)
	await get_tree().create_timer(0.3, true).timeout

func _photo_tex(id: String) -> Texture2D:
	for p in Game.photos:
		if str(p).get_file().get_basename() == id and FileAccess.file_exists(p):
			var img := Image.load_from_file(p)
			if img:
				return ImageTexture.create_from_image(img)
	return UIKit.icon("photo-frame", "glyph")

## Little dark paper corner tabs that hold a photo in an album.
func _corner_tabs(r: Rect2, parent: Control = null) -> void:
	var host: Control = parent if parent else _page
	var k := minf(r.size.x, r.size.y) * 0.16
	for c in [[r.position, 0.0], [r.position + Vector2(r.size.x, 0), PI / 2], [r.position + r.size, PI], [r.position + Vector2(0, r.size.y), -PI / 2]]:
		var p := Polygon2D.new()
		p.polygon = PackedVector2Array([Vector2(-4, -4), Vector2(k, -4), Vector2(-4, k)])
		p.color = Color("#5b3a29")
		p.position = c[0]
		p.rotation = c[1]
		host.add_child(p)

# ------------------------------------------------------------------ bits
func _confetti(at: Vector2) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.amount = 34
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 220.0
	p.initial_velocity_max = 520.0
	p.gravity = Vector2(0, 900)
	p.damping_min = 80.0
	p.damping_max = 160.0
	p.angular_velocity_min = -540.0
	p.angular_velocity_max = 540.0
	p.scale_amount_min = 6.0
	p.scale_amount_max = 11.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.33, 0.66, 1.0])
	g.colors = PackedColorArray([Color("#ff6f9c"), Color("#ffc145"), Color("#4cc9a6"), Color("#6aa7ff")])
	p.color_initial_ramp = g
	p.position = at
	_ui.add_child(p)
	p.emitting = true
	get_tree().create_timer(1.2, true).timeout.connect(p.queue_free)

func _box(col: Color, radius: int, _border := 0, shadow := Color(0, 0, 0, 0), shadow_size := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.shadow_color = shadow
	sb.shadow_size = shadow_size
	sb.shadow_offset = Vector2(0, shadow_size * 0.4)
	sb.anti_aliasing = true
	return sb

func _close() -> void:
	if _closing:
		return
	_closing = true
	var t := create_tween().set_parallel()
	t.tween_property(_book, "scale", Vector2(0.6, 0.6), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	for c in _ui.get_children():
		if c is CanvasItem:
			t.tween_property(c, "modulate:a", 0.0, 0.2)
	await t.finished
	if _paused_here and get_tree():
		get_tree().paused = false
	_showing = null
	var host := get_tree().root
	queue_free()
	if not _queue.is_empty():
		var job: Dictionary = _queue.pop_front()
		var r := CollectReveal.new()
		host.add_child(r)
		r._run(job)
