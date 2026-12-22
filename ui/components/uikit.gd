class_name UIKit
extends RefCounted
## Shared UI helpers (Agent C). Static only.

const THEME := preload("res://ui/theme/sunnyside_theme.tres")
const CREAM := Color("#FFF4E0")
const CREAM_D := Color("#F2E0C0")
const PAPER := Color("#FFFBF3")
const PEACH := Color("#FFB86B")
const CORAL := Color("#FF7A6B")
const TEAL := Color("#3AA6A0")
const INK := Color("#2D3142")
const SKY := Color("#9FD3EA")
const GOLD := Color("#FFC94A")
const GREEN := Color("#7CC46B")

static var _tex_cache := {}
## Friendly aliases for names that are not in the UI pack.
const ALIASES := {"house": "home", "crate": "package", "icecream": "cake", "ice-cream": "cake", "taxi": "user", "tow": "magnet",
	"truck": "package", "wrench": "repair", "garage": "car", "sticker": "collection-book", "postcard": "photo-frame",
	"coins-stack": "coins", "tractor": "wheat", "parcel": "package", "police": "shield-check", "ambulance": "heart",
	"bonus": "star", "medal-gold": "medal", "warning-sign": "warning"}

## Icon by UI-pack name. style: "color" (tile button), "solid" (white glyph, tint with modulate), "glyph" (colour glyph, no tile).
static func icon(name: String, style := "color") -> Texture2D:
	name = ALIASES.get(name, name)
	var key := style + "/" + name
	if _tex_cache.has(key):
		return _tex_cache[key]
	var order := {"color": ["icons/color", "glyphs", "icons/solid"], "solid": ["icons/solid", "glyphs", "icons/color"],
		"glyph": ["glyphs", "icons/color", "icons/solid"]}
	var tex: Texture2D = null
	for folder in order.get(style, order.color):
		var p := "res://assets/ui/%s/%s.png" % [folder, name]
		if ResourceLoader.exists(p):
			tex = load(p)
			break
	if tex == null and name != "star":
		tex = icon("star", style)
	_tex_cache[key] = tex
	return tex

static func tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_tex_cache[path] = t
	return t

static func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

static func label(text: String, variation := "Body", align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func button(text: String, variation := "PrimaryButton", icon_name := "", min_h := 104) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.theme_type_variation = variation
	b.custom_minimum_size = Vector2(0, min_h)
	if icon_name != "":
		b.icon = icon(icon_name, "glyph")
		b.expand_icon = false
	return b

static func icon_rect(name: String, size := 64.0, style := "color", tint := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(name, style)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.modulate = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Duplicate of a theme panel stylebox (for per-instance margin tweaks).
static func sb(variation: String) -> StyleBoxFlat:
	var b := THEME.get_stylebox("panel", variation)
	return (b.duplicate() as StyleBoxFlat) if b is StyleBoxFlat else StyleBoxFlat.new()

static func panel(variation := "Card") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	return p

static func hbox(sep := 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func vbox(sep := 16) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func spacer(h := true) -> Control:
	var c := Control.new()
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func margin(m: int) -> MarginContainer:
	var c := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		c.add_theme_constant_override("margin_" + side, m)
	return c

## Reward chip: [coin] 120
static func chip(icon_name: String, text: String, variation := "ChipGold", size := 40) -> PanelContainer:
	var p := panel(variation)
	var h := hbox(8)
	h.add_child(icon_rect(icon_name, size, "glyph", TEAL if icon_name == "check" else Color.WHITE))   # the tick is white art
	var l := label(text, "Subheading")
	l.add_theme_font_size_override("font_size", int(size * 0.8))
	h.add_child(l)
	p.add_child(h)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# ---------------------------------------------------------------- motion
static func pop_in(c: Control, delay := 0.0, from_scale := 0.6) -> Tween:
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2.ONE * from_scale
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel(true)
	t.tween_property(c, "scale", Vector2.ONE, 0.42).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, 0.18).set_delay(delay)
	return t

static func fade_out_free(c: Control, dur := 0.25) -> void:
	var t := c.create_tween().set_parallel(true)
	t.tween_property(c, "modulate:a", 0.0, dur)
	t.tween_property(c, "scale", Vector2.ONE * 0.9, dur)
	t.chain().tween_callback(c.queue_free)

static func punch(c: Control, amount := 0.18) -> void:
	c.pivot_offset = c.size / 2.0
	var t := c.create_tween()
	t.tween_property(c, "scale", Vector2.ONE * (1.0 + amount), 0.08).set_trans(Tween.TRANS_QUAD)
	t.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

## Let a UI subtree shrink to whatever width it is given instead of forcing its parent wider:
## single-line labels and button captions trim with "..." when (and only when) they run out of room.
## Devices render text a few % wider than desktop, so layouts that fit with no slack here ran off screen.
static func make_shrinkable(root: Node) -> void:
	var stack: Array = [root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is Control) or not _can_shrink(n as Control):
			continue
		if n is Label:
			var l := n as Label
			if l.autowrap_mode == TextServer.AUTOWRAP_OFF and not l.has_meta("no_trim"):
				l.clip_text = true
				l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		elif n is Button:
			var b := n as Button
			if b.text != "":
				b.clip_text = true
				b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		elif n is Range and (n as Control).custom_minimum_size.x > 120.0:
			(n as Control).custom_minimum_size.x = 120.0

## Only where a shrunk minimum can't squeeze it to "...": its container hands it the full width
## (vertical stacks, panels, margins) or it already takes a row's leftover space (EXPAND).
static func _can_shrink(c: Control) -> bool:
	var p := c.get_parent()
	if p is HBoxContainer or p is HFlowContainer or p is GridContainer:
		return (c.size_flags_horizontal & Control.SIZE_EXPAND) != 0
	return true

## Size a label to its text on one line, up to `max_w`; longer text wraps at `max_w`.
## (A wrapping label with no width inside a shrink-wrapped panel collapses to one letter per line.)
static func fit_text(l: Label, max_w: float) -> void:
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var w := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 4.0
	if w <= max_w:
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.custom_minimum_size.x = 0
	else:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = max_w

## Safe-area insets in canvas units: Vector4(left, top, right, bottom). Minimum padding applied.
static func safe_insets(vp: Viewport, min_pad := 20.0) -> Vector4:
	var vis := vp.get_visible_rect().size
	var res := Vector4(min_pad, min_pad, min_pad, min_pad)
	if not OS.has_feature("mobile"):
		return res
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0 or safe.size.x <= 0:
		return res
	var k := vis / win
	res.x = maxf(min_pad, safe.position.x * k.x)
	res.y = maxf(min_pad, safe.position.y * k.y)
	res.z = maxf(min_pad, (win.x - safe.end.x) * k.x)
	res.w = maxf(min_pad, (win.y - safe.end.y) * k.y)
	return res

## Full-screen layers (menu, map, storybook, reveals) join this group so the Android Back button
## closes only the one on top, never two at once.
const OVERLAY_GROUP := "ui_overlay"
static func is_top_overlay(me: CanvasLayer) -> bool:
	for n in me.get_tree().get_nodes_in_group(OVERLAY_GROUP):
		var c := n as CanvasLayer
		if c and c != me and c.visible and c.layer > me.layer:
			return false
	return true

static func play(name: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var a: Node = tree.root.get_node_or_null("Audio") if tree else null
	if a:
		a.ui(name)

## Shared restore flow (also used by TownMenu): pay, complete, cinematic.
static func restore_project(id: String, ctx: Node) -> bool:
	var r := Game.find_row("restorations", id)
	if r.is_empty() or Game.is_restored(id):
		return false
	var cost := int(r.get("cost", 0))
	if not Game.can_afford(cost):
		UIKit.play("error")
		Events.toast.emit("You need %s more coins. A few more jobs!" % UIKit.fmt(cost - Game.coins), "coin")
		return false
	if not Game.try_restore(id):
		return false
	UIKit.play("purchase")
	Game.vibrate(60, 0.7)
	# fly over and hold on it while the town plays the before -> smoke -> after reveal
	var town := ctx.get_tree().get_first_node_in_group("town")
	if town and town.has_method("get_restoration_sites"):
		for s in town.get_restoration_sites():
			if s.get("id", "") == id and s.get("pos") is Vector3:
				var fp: Vector2 = s.get("footprint", Vector2(12, 12))
				var dist := clampf(maxf(fp.x, fp.y) * 1.5 + 14.0, 24.0, 62.0)
				Events.camera_showcase.emit((s.pos as Vector3) + Vector3.UP * 2.0, 6.5, dist, 34.0)
				break
	return true

