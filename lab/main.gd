extends Node3D
const Session = preload("res://core/session.gd")
const Interaction = preload("res://core/interaction.gd")
const Lesson = preload("res://example/lesson.gd")
const Model = preload("res://example/apparatus.gd")
const Board = preload("res://ui/board.gd")

var session := Session.new(Lesson.DURATION)
var model := Model.new()
var panel := Board.new()
var display := SubViewport.new()
var board_mesh := MeshInstance3D.new()
var camera: Camera3D
var xr: OpenXRInterface
var in_vr := false
var hand := {}
var focused := true
var aligned := false
var cancelled := false
var drag_start: Variant = null
var offset := Vector2.ZERO
var drag_initial := Vector2.ZERO
var factor := 1.0
var mode := ""
var hint := ""
var base_hint := ""
var last_stage := -1
var last_time := -1.0
var saved := ""
var fade := 0.0
var curtain := MeshInstance3D.new()
var smoke := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	smoke = args.has("--smoke")
	xr = XRServer.find_interface("OpenXR") as OpenXRInterface
	in_vr = xr != null and xr.is_initialized() and not smoke
	if in_vr:
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var rig := XROrigin3D.new()
		add_child(rig)
		camera = XRCamera3D.new()
		rig.add_child(camera)
		for side in ["left", "right"]:
			var aim := XRController3D.new()
			aim.tracker = StringName(side + "_hand")
			aim.pose = "aim"
			rig.add_child(aim)
			var dot := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.012
			sphere.height = 0.024
			dot.mesh = sphere
			var tint := StandardMaterial3D.new()
			tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			tint.albedo_color = Color("69dfcc") if side == "left" else Color("ffca7b")
			dot.material_override = tint
			add_child(dot)
			dot.hide()
			hand[side] = {"aim": aim, "trigger": Interaction.Trigger.new(), "dot": dot, "held": true}
		mode = "OpenXR     /     右手扳机点按"
		base_hint = "左扳机拖动   右摇杆缩放   B 复位   Y 定向"
		$Workspace.hide()
	else:
		camera = Camera3D.new()
		add_child(camera)
		camera.position.y = 1.60
		adjust_fov()
		get_viewport().size_changed.connect(adjust_fov)
		mode = "未建立 VR 会话，当前为桌面预演" if args.has("--vr") else "桌面预演     /     单击按钮"
		base_hint = "左键拖动模型   滚轮缩放   Home 复位"
	camera.near = 0.024
	camera.current = true
	hint = base_hint
	$Workspace.add_child(model)
	setup_panel()
	setup_fade()
	if not in_vr:
		place(camera.global_transform)
	sync()
	if smoke:
		call_deferred("smoke_test")

func adjust_fov() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(1.0, viewport_size.y)
	camera.fov = maxf(46, rad_to_deg(2.0 * atan(0.68 / maxf(aspect, 0.1))))

func setup_panel() -> void:
	display.size = Interaction.BOARD_PIXELS
	display.disable_3d = true
	display.transparent_bg = true
	display.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(display)
	display.add_child(panel)
	var quad := QuadMesh.new()
	quad.size = Interaction.BOARD_SIZE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = display.get_texture()
	board_mesh.mesh = quad
	board_mesh.material_override = mat
	board_mesh.position = Interaction.BOARD_ANCHOR
	board_mesh.rotation.y = -0.32
	$Workspace.add_child(board_mesh)

func setup_fade() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.render_priority = 127
	curtain.mesh = quad
	curtain.material_override = mat
	camera.add_child(curtain)
	curtain.position.z = -0.11
	curtain.hide()

func place(head: Transform3D) -> bool:
	var anchor = Interaction.anchor(head)
	if anchor == null:
		return false
	$Workspace.global_transform = anchor
	$Workspace.show()
	aligned = true
	reset_view()
	return true

func reset_view() -> void:
	drag_start = null
	offset = Vector2.ZERO
	factor = 1.0
	update_view()

func update_view() -> void:
	offset = Interaction.drag_delta(offset, factor)
	model.position = Interaction.MODEL_HOME + Vector3(offset.x, offset.y, 0)
	model.scale = Vector3.ONE * factor

func sync() -> void:
	model.render(session)
	panel.update_page(session, mode, hint)
	display.render_target_update_mode = SubViewport.UPDATE_ONCE
	last_stage = session.stage
	last_time = session.elapsed

func perform(action: String) -> bool:
	if not session.apply(action):
		return false
	hint = base_hint
	if action == "export":
		saved = save_report("user://reports")
		hint = "已保存至本机 reports 文件夹" if not saved.is_empty() else "写入失败，请检查磁盘与权限"
	elif action == "reset":
		saved = ""
		reset_view()
	sync()
	return true

func save_report(folder: String) -> String:
	var data := Lesson.results(session)
	if data.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	data["app_version"] = ProjectSettings.get_setting("application/config/version")
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := folder.path_join("%sZ-%s-%d.json" % [stamp, OS.get_process_id(), Time.get_ticks_usec()])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return ""
	file.store_string(JSON.stringify(data, "\t", true, true) + "\n")
	file.flush()
	var success := file.get_error() == OK
	file.close()
	return path if success else ""

func panel_ray(start: Vector3, ray: Vector3, click: bool) -> String:
	var pixel = Interaction.panel_pixel(board_mesh.global_transform, start, ray)
	var target := panel.action_at(pixel)
	if target != panel.hover:
		panel.hover = target
		panel.queue_redraw()
		display.render_target_update_mode = SubViewport.UPDATE_ONCE
	if click and not target.is_empty() and drag_start == null:
		perform(target)
	return target

func model_ray(start: Vector3, ray: Vector3, press: bool, down: bool) -> void:
	if not down:
		drag_start = null
		return
	var plane: Transform3D = $Workspace.global_transform
	plane.origin = $Workspace.to_global(Vector3(0, 0, Interaction.MODEL_HOME.z))
	var point = Interaction.local_hit(plane, start, ray)
	if point == null:
		drag_start = null
		return
	if press and Interaction.MODEL_ZONE.has_point(point):
		drag_initial = offset
		drag_start = point
	if drag_start != null:
		offset = drag_initial + point - drag_start
		update_view()

func _unhandled_input(event: InputEvent) -> void:
	if in_vr or not focused or smoke:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_HOME:
		reset_view()
	if event is not InputEventMouse:
		return
	var start := camera.project_ray_origin(event.position)
	var ray := camera.project_ray_normal(event.position)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var target := panel_ray(start, ray, event.pressed)
			if target.is_empty() or not event.pressed:
				model_ray(start, ray, event.pressed, event.pressed)
		elif event.pressed and drag_start == null and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			factor = Interaction.zoom(factor, 0.08 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.08)
			update_view()
	else:
		panel_ray(start, ray, false)
		model_ray(start, ray, false, drag_start != null)

func interrupt() -> void:
	session.interrupt()
	drag_start = null
	for h in hand.values():
		h.trigger.cancel()
		h.dot.hide()
		h.held = true
	panel.hover = ""
	if is_node_ready():
		sync()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused = false
		interrupt()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = true

func tracked(aim: XRController3D) -> bool:
	return aim.get_is_active() and aim.get_has_tracking_data() and aim.get_pose().tracking_confidence == XRPose.XR_TRACKING_CONFIDENCE_HIGH

func update_hands(dt: float) -> bool:
	var tracker := XRServer.get_tracker("head")
	var pose = tracker.get_pose("default") if tracker else null
	var valid: bool = xr.get_session_state() == OpenXRInterface.SESSION_STATE_FOCUSED and pose != null and pose.has_tracking_data and pose.tracking_confidence == XRPose.XR_TRACKING_CONFIDENCE_HIGH
	if not valid:
		if not cancelled:
			interrupt()
		cancelled = true
		return false
	cancelled = false
	if not aligned and not place(camera.global_transform):
		return false
	if fade > 0.0:
		var before := fade
		fade = maxf(0.0, fade - dt)
		if before > 0.18 and fade <= 0.18:
			place(camera.global_transform)
		curtain.visible = fade > 0.0
		curtain.material_override.albedo_color = Color(0.02, 0.05, 0.08, 1.0 - absf(fade / 0.18 - 1.0))
		return false
	for side in ["left", "right"]:
		var h: Dictionary = hand[side]
		var aim: XRController3D = h.aim
		if not tracked(aim):
			h.dot.hide()
			h.trigger.cancel()
			h.held = true
			if side == "left":
				drag_start = null
			else:
				session.interrupt()
				panel_ray(Vector3.ZERO, Vector3.ZERO, false)
			continue
		var start := aim.global_position
		var ray := -aim.global_basis.z.normalized()
		var press: bool = h.trigger.sample(aim.get_float("trigger"), true)
		var secondary := aim.is_button_pressed("secondary")
		if secondary and not h.held:
			if side == "left":
				interrupt()
				fade = 0.36
				return false
			reset_view()
		h.held = secondary
		var surface: Node3D = board_mesh if side == "right" else model
		var point = Plane(surface.global_basis.z.normalized(), surface.global_position).intersects_ray(start, ray)
		h.dot.visible = point != null and point.distance_to(start) < 5.0
		if h.dot.visible:
			h.dot.global_position = point - ray * 0.024
		if side == "right":
			panel_ray(start, ray, press)
			var y := aim.get_vector2("stick").y
			if absf(y) > 0.18 and drag_start == null:
				factor = Interaction.zoom(factor, y * dt)
				update_view()
		else:
			model_ray(start, ray, press, h.trigger.down)
	return true

func _process(dt: float) -> void:
	if not focused or smoke:
		return
	dt = minf(dt, 0.10)
	if in_vr and not update_hands(dt):
		return
	session.tick(dt)
	if session.stage != last_stage or session.elapsed != last_time:
		sync()

# Exercise the shipped scene and both button rectangles without writing personal records.
func smoke_test() -> void:
	var ok := not in_vr
	for action in ["load", "close", "play", "pause", "resume", "replay", "continue", "open", "remove"]:
		var index := panel.actions.find(action)
		if index < 0:
			ok = false
			break
		var uv: Vector2 = Board.ACTIONS[index].get_center() / Vector2(Interaction.BOARD_PIXELS)
		var local := (uv - Vector2(0.5, 0.5)) * Interaction.BOARD_SIZE
		var target := board_mesh.to_global(Vector3(local.x, -local.y, 0))
		var eye := camera.global_position
		ok = panel_ray(eye, eye.direction_to(target), true) == action and ok
		if action == "replay":
			session.tick(Lesson.DURATION)
			sync()
	ok = ok and not Lesson.results(session).is_empty() and not model.block.visible
	print("LAB_SMOKE_OK" if ok else "LAB_SMOKE_FAILURE")
	get_tree().quit(0 if ok else 1)
