extends Node3D
## All apparatus geometry is local to this root. Never move the camera to scale the model.
const Lesson = preload("res://example/lesson.gd")
const SCALE_M := 2.5
const CENTER := 0.078
const ANCHOR := -0.56
const HALF_BLOCK := 0.075
const AQUA := Color("6ce6d3")
const GOLD := Color("f5c06f")
var block: MeshInstance3D
var coil: MeshInstance3D
var cover: Node3D
var reading: Label3D
var title: Label3D
var stationary: Label3D
var font := SystemFont.new()

func piece(holder: Node3D, mesh: Mesh, at: Vector3, color: Color, lit := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.42
	if not lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	item.mesh = mesh
	item.material_override = mat
	item.position = at
	holder.add_child(item)
	return item

func box(holder: Node3D, dims: Vector3, at: Vector3, color: Color, lit := true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dims
	return piece(holder, mesh, at, color, lit)

func caption(at: Vector3, content: String, color: Color, pixels: float) -> Label3D:
	var label := Label3D.new()
	label.text = content
	label.modulate = color
	label.font = font
	label.font_size = 70
	label.pixel_size = pixels / 70.0
	label.outline_size = 0
	label.position = at
	add_child(label)
	return label

# One mesh caches the tube. Only its length changes along the X axis.
func spring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	for i in 193:
		var fraction := float(i) / 192.0
		var angle := fraction * TAU * 12
		var radial := Vector3(0, cos(angle), sin(angle))
		var tangent := Vector3(1, -sin(angle) * 4.9, cos(angle) * 4.9).normalized()
		var side := tangent.cross(radial)
		var center := Vector3(fraction, 0, 0) + radial * 0.065
		var ring := PackedVector3Array()
		for j in 8:
			var theta := TAU * j / 8
			ring.push_back(center + (radial * cos(theta) + side * sin(theta)) * 0.008)
		if i > 0:
			for j in 8:
				var next := (j + 1) % 8
				for v in [previous[j], ring[j], ring[next], previous[j], ring[next], previous[next]]:
					st.add_vertex(v)
		previous = ring
	st.generate_normals()
	return st.commit()

func _ready() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "sans-serif"])
	title = caption(Vector3(0, 0.47, 0), Lesson.TITLE, Color("e4f0fa"), 0.076)
	caption(Vector3(0, 0.365, 0), "01     /     OSCILLATION", Color("79a7c6"), 0.045)
	box(self, Vector3(1.30, 0.055, 0.22), Vector3(0, -0.145, 0), Color("40617b"))
	box(self, Vector3(1.30, 0.009, 0.017), Vector3(0, -0.119, 0.11), Color("70a6c4"), false)
	box(self, Vector3(0.07, 0.32, 0.18), Vector3(ANCHOR - 0.035, 0.042, 0), Color("6587a5"))
	box(self, Vector3(0.047, 0.17, 0.16), Vector3(0.61, -0.03, 0), Color("6587a5"))
	for i in range(-4, 5):
		var color := GOLD if i == 0 else Color("6f94b1")
		var length := 0.048 if i % 3 == 0 else 0.022
		box(self, Vector3(0.004, length, 0.005), Vector3(CENTER + 0.1 * i, -0.19 - length / 2, 0.095), color, false)
	for i in [-1, 0, 1]:
		caption(Vector3(CENTER + i * 0.30, -0.30, 0.095), ["0", "+12", "−12"][i], GOLD if i == 0 else Color("b0cbdc"), 0.047)
	caption(Vector3(0.58, -0.30, 0.095), "cm", Color("b0cbdc"), 0.04)
	for i in 9:
		box(self, Vector3(0.006, 0.023, 0.005), Vector3(CENTER, -0.086 + i * 0.039, 0.125), GOLD, false)
	coil = piece(self, spring_mesh(), Vector3(ANCHOR, 0, 0), Color("b9e0ff"))
	block = box(self, Vector3(2 * HALF_BLOCK, 0.22, 0.19), Vector3.ZERO, AQUA)
	box(block, Vector3(0.009, 0.20, 0.012), Vector3(0, 0, 0.098), Color("123451"), false)
	cover = Node3D.new()
	add_child(cover)
	for shape in [-1, 1]:
		box(cover, Vector3(0.012, 0.403, 0.012), Vector3(shape * 0.65, 0.085, 0.115), AQUA, false)
	box(cover, Vector3(1.31, 0.012, 0.012), Vector3(0, 0.28, 0.115), AQUA, false)
	reading = caption(Vector3(0, -0.48, 0), "", AQUA, 0.071)
	stationary = caption(Vector3(0, -0.61, 0), "", Color("9ec6e0"), 0.041)

func render(session) -> void:
	var dx := Lesson.displacement(session.elapsed) if session.loaded else 0.0
	block.position.x = CENTER + SCALE_M * dx
	block.visible = session.loaded
	coil.scale.x = block.position.x - HALF_BLOCK - ANCHOR
	cover.visible = session.closed
	reading.text = "位移    %+.1f cm" % (100.0 * dx) if session.loaded else "等待装入滑块"
	if not session.record().is_empty():
		reading.text = "滑块已归还"
	stationary.text = "护罩已闭合" if session.closed else "护罩已打开"
