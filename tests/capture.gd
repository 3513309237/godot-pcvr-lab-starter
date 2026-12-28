extends SceneTree
## Requires a graphics device. Render the same scene at six simulated eye positions.
const Main = preload("res://main.tscn")
var output := ""
var count := 0

func _init() -> void:
	call_deferred("run")

func save(name_: String) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty() or image.get_width() < 960:
		return false
	var result := image.save_png(output.path_join(name_ + ".png"))
	if result != OK: return false
	count += 1
	return true

func run() -> void:
	if OS.get_cmdline_user_args().is_empty():
		quit(2)
		return
	output = OS.get_cmdline_user_args()[0]
	if not output.is_absolute_path() or DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(3)
		return
	var app = Main.instantiate()
	root.add_child(app)
	app.set_process(false)
	await process_frame
	if not await save("desktop-start"):
		quit(4)
		return
	for action in ["load", "close", "play"]:
		app.perform(action)
	app.session.tick(0.72)
	app.sync()
	if not await save("desktop-play"):
		quit(4)
		return
	for profile in [Vector2(1.45, 0.058), Vector2(1.60, 0.064), Vector2(1.80, 0.072)]:
		var head := Transform3D(Basis.IDENTITY, Vector3(0, profile.x, 0))
		app.place(head)
		for sign_ in [-1, 1]:
			app.camera.position = head * Vector3(profile.y * 0.5 * sign_, 0, 0)
			if not await save("eye-%d-%d-%s" % [roundi(profile.x * 100), roundi(profile.y * 1000), "L" if sign_ == -1 else "R"]):
				quit(4)
				return
	app.camera.position.x = 0
	app.session.tick(5)
	app.sync()
	for action in ["continue", "open", "remove"]:
		app.perform(action)
	if not await save("desktop-report"):
		quit(4)
		return
	app.queue_free()
	await process_frame
	print("LAB_CAPTURES ", count)
	quit(0 if count == 9 else 1)
