extends SceneTree
## Run with --headless --xr-mode off --path lab --script <absolute path>.
const Session = preload("res://core/session.gd")
const Layout = preload("res://core/interaction.gd")
const Lesson = preload("res://example/lesson.gd")
const Board = preload("res://ui/board.gd")
const Main = preload("res://main.tscn")
var checks := 0
var failures := 0

func _init() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", description)

func test_session() -> void:
	var s := Session.new(Lesson.DURATION)
	check(not s.apply("play") and not s.apply("remove"), "empty lock")
	check(s.apply("load") and not s.apply("play"), "open lock")
	check(s.apply("close") and s.apply("open") and s.apply("close"), "door re-entry")
	s.tick(360.0)
	check(s.stage == Session.Stage.READ and s.elapsed == 0, "pre-read waits")
	check(s.apply("play") and not s.apply("open") and not s.apply("remove"), "running lock")
	s.tick(0.75)
	s.interrupt()
	s.tick(360.0)
	check(s.stage == Session.Stage.PAUSE and s.elapsed == 0.75, "tracking loss pauses")
	check(s.apply("resume"), "resume")
	s.tick(0.25)
	check(s.elapsed == 1.0 and s.apply("replay") and s.elapsed == 0, "replay from start")
	s.tick(10.0)
	s.tick(60.0)
	check(s.stage == Session.Stage.FREEZE and s.record().is_empty(), "no premature export")
	check(s.apply("continue") and s.apply("open") and s.apply("remove"), "safe ending")
	check(Lesson.results(s).get("runs_started") == 2, "report")
	check(s.apply("reset") and s.record().is_empty() and not s.closed and not s.loaded, "reset")
	check(is_equal_approx(Lesson.period(), 2.0), "period")
	for i in 11:
		check(is_equal_approx(Lesson.displacement(i * 0.5), [0.12, 0.0, -0.12, 0.0][i % 4]), "quarter cycles")

func test_interaction() -> void:
	var t := Layout.Trigger.new()
	check(not t.sample(1.0, true), "press on startup is blocked")
	check(not t.sample(0.2, true) and t.sample(0.85, true), "release then press")
	check(not t.sample(0.53, true) and not t.sample(0.9, true), "noise")
	check(not t.sample(0.8, false) and not t.sample(0.85, true), "tracking re-entry blocked")
	check(not t.sample(0.0, true) and t.sample(0.81, true), "deliberate re-grab")
	check(Layout.anchor(Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)) == null, "reject vertical gaze")
	check(Layout.local_hit(Transform3D.IDENTITY, Vector3.BACK, Vector3.ZERO) == null, "zero ray")
	check(Layout.local_hit(Transform3D.IDENTITY, Vector3.FORWARD, Vector3.BACK) == null, "back face")
	check(Layout.zoom(1.0, -8.0) == 0.70 and Layout.zoom(1.0, 8.0) == 1.20, "zoom limits")
	var map = load("res://openxr_action_map.tres")
	check(map != null and map.interaction_profiles.size() == 4, "XR profile resources")
	var inputs := {}
	for action in map.action_sets[0].actions:
		inputs[action.resource_name] = action.action_type
	for key in ["trigger", "grip", "aim_pose", "grip_pose", "stick", "secondary", "primary"]:
		check(inputs.has(key), "XR action " + key)

func button_world(app, index: int) -> Vector3:
	var uv: Vector2 = Board.ACTIONS[index].get_center() / Vector2(Layout.BOARD_PIXELS)
	var pos := (uv - Vector2.ONE * 0.5) * Layout.BOARD_SIZE
	return app.board_mesh.to_global(Vector3(pos.x, -pos.y, 0))

func play_controller(app, head: Transform3D) -> void:
	var trigger := Layout.Trigger.new()
	var grip := head * Vector3(0.24, -0.27, -0.23)
	var sequence := ["load", "close", "play", "pause", "resume", "replay", "continue", "open", "remove"]
	for action in sequence:
		var index: int = app.panel.actions.find(action)
		check(index >= 0, "controller step " + action)
		if index < 0: return
		var target := button_world(app, index)
		var ray := grip.direction_to(target)
		for force in [0.0, 0.79, 0.86]:
			var pressed := trigger.sample(force, true)
			var hit: String = app.panel_ray(grip, ray, pressed)
			if force == 0.79:
				check(hit == action and pressed, "controller press " + action)
			else:
				check(not pressed, "hover/held")
		if action == "replay":
			app.session.tick(5.0)
			app.sync()
	check(app.session.stage == Session.Stage.REPORT, "controller complete")
	var active_record := Lesson.results(app.session)
	var path: String = app.save_report("user://simulated-reports")
	check(not path.is_empty() and FileAccess.file_exists(path), "write JSON")
	if not path.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		check(parsed is Dictionary and parsed.get("returned") == true and parsed.get("duration_s") == 5.0 and is_equal_approx(parsed.get("final_displacement_m"), -0.12), "stored result values")
		check(DirAccess.remove_absolute(path) == OK, "delete this test run only")
	var left := head * Vector3(-0.22, -0.25, -0.2)
	var start: Vector3 = app.model.global_position
	app.model_ray(left, left.direction_to(start), true, true)
	app.model_ray(left, left.direction_to(start + head.basis.x * 0.06), false, true)
	check(is_equal_approx(app.offset.x, 0.06), "drag target")
	app.interrupt()
	check(app.drag_start == null and Lesson.results(app.session) == active_record, "drag cancelled without data change")
	app.reset_view()
	check(app.offset.is_zero_approx() and app.factor == 1.0 and Lesson.results(app.session) == active_record, "observation isolation")
	check(app.perform("reset"), "ready for next profile")

func check_eyes(app, head: Transform3D, ipd: float) -> void:
	for sign_ in [-1, 1]:
		var eye := head * Vector3(sign_ * ipd * 0.5, 0, 0)
		for index in 2:
			var target := button_world(app, index)
			var pixel = Layout.panel_pixel(app.board_mesh.global_transform, eye, eye.direction_to(target))
			check(pixel != null and pixel.distance_to(Board.ACTIONS[index].get_center()) < 0.01, "button projection")
		for edge in [-0.5, 0.5]:
			for y in [-0.5, 0.5]:
				var c: Vector3 = app.board_mesh.to_global(Vector3(edge * Layout.BOARD_SIZE.x, y * Layout.BOARD_SIZE.y, 0))
				var relative := head.basis.inverse() * (c - eye)
				check(relative.z < 0 and absf(atan2(relative.x, -relative.z)) < deg_to_rad(40) and absf(atan2(relative.y, -relative.z)) < deg_to_rad(25), "nominal eye frustum")
		for dx in [-2.0, 2.0]:
			var offset := Layout.drag_delta(Vector2(dx, 0), 1.2).x
			var start: Vector3 = app.board_mesh.to_global(Vector3(-Layout.BOARD_SIZE.x * 0.5, 0, 0))
			var finish := head * (Layout.MODEL_HOME + Vector3(offset + 0.66 * 1.2, 0, 0.15))
			var board := head.basis.inverse() * (start - eye)
			var model := head.basis.inverse() * (finish - eye)
			check(atan2(board.x, -board.z) > atan2(model.x, -model.z), "model does not cross panel")

func run() -> void:
	test_session()
	test_interaction()
	var app = Main.instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	check(not app.in_vr, "forced desktop")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = app.camera.unproject_position(button_world(app, 0))
	app._unhandled_input(click)
	check(app.session.stage == Session.Stage.SECURE, "desktop click")
	app.session = Session.new(Lesson.DURATION)
	app.sync()
	for profile in [Vector2(1.45, 0.058), Vector2(1.60, 0.064), Vector2(1.80, 0.072)]:
		for yaw in [-0.68, 0.0, 0.84]:
			var head := Transform3D(Basis(Vector3.UP, yaw), Vector3(0.4, profile.x, -0.6))
			check(app.place(head), "anchor")
			check_eyes(app, head, profile.y)
			play_controller(app, head)
	var pending: String = app.save_report("user://unused")
	check(pending.is_empty(), "blocked empty report")
	app.queue_free()
	await process_frame
	print("LAB_CHECKS ", checks, " FAILURES ", failures)
	quit(0 if failures == 0 else 1)
