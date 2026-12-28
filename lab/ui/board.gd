extends Control
## A single 2D surface rendered as a texture. Hit tests use these same rectangles.
const Layout = preload("res://core/interaction.gd")
const Lesson = preload("res://example/lesson.gd")
const Session = preload("res://core/session.gd")
const INK := Color("f3f8fc")
const MUTED := Color("b0cbdc")
const MINT := Color("6de6d1")
const NAVY := Color("0b2234")
const ACTIONS := [Rect2(58, 786, 764, 128), Rect2(58, 934, 764, 114)]
var typography := SystemFont.new()
var actions: Array = []
var page: Array = []
var hover := ""
var mode := ""
var hint := ""
var progress := 0.0
var paused := false
var active := false

func _ready() -> void:
	size = Layout.BOARD_PIXELS
	typography.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Source Han Sans SC", "sans-serif"])

func update_page(session, status: String, footer: String) -> void:
	actions = session.allowed()
	page = Lesson.page(session.stage)
	paused = session.stage == Session.Stage.PAUSE
	active = session.stage in [Session.Stage.PLAY, Session.Stage.PAUSE, Session.Stage.FREEZE]
	progress = session.elapsed / session.duration
	mode = status
	hint = footer
	queue_redraw()

func action_at(pixel: Variant) -> String:
	if pixel != null:
		for i in actions.size():
			if ACTIONS[i].has_point(pixel):
				return actions[i]
	return ""

func block(rect: Rect2, color: Color, radius: int = 18) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	draw_style_box(box, rect)

func text_at(x: float, y: float, content: String, px: int, color: Color = INK, center: bool = false) -> void:
	var width := typography.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(typography, Vector2(x - width * 0.5 if center else x, y), content,
		HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _draw() -> void:
	if page.is_empty():
		return
	block(Rect2(Vector2.ZERO, size), Color("1d4058"), 36)
	block(Rect2(Vector2(3, 3), size - Vector2(6, 6)), NAVY, 34)
	text_at(58, 91, page[0], 40, MINT)
	text_at(619, 91, "LAB   /   01", 34, MUTED)
	draw_line(Vector2(58, 139), Vector2(822, 139), Color("2b4a5d"), 3)
	text_at(58, 242, page[1], 64)
	var row := 335
	for line in page[2].split("\n"):
		text_at(58, row, line, 45, MUTED)
		row += 61
	if active:
		text_at(58, 705, "已暂停" if paused else ("已定格" if progress >= 1.0 else "播放中"), 37, MINT)
		text_at(630, 705, "%4.1f  /  %.1f s" % [progress * Lesson.DURATION, Lesson.DURATION], 34)
		block(Rect2(58, 730, 764, 10), Color("284b60"), 5)
		if progress > 0:
			block(Rect2(58, 730, 764 * progress, 10), MINT, 5)
	for i in actions.size():
		var rect: Rect2 = ACTIONS[i]
		var fill := MINT if i == 0 else Color("204259")
		if actions[i] == hover:
			fill = Color("f6d18b") if i == 0 else Color("315e78")
		block(rect, fill)
		text_at(440, rect.get_center().y + 16, Lesson.BUTTONS[actions[i]], 49, NAVY if i == 0 else INK, true)
	text_at(58, 1127, mode, 35, MINT)
	text_at(58, 1190, hint, 32, MUTED)
