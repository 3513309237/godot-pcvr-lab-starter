extends RefCounted
## Map mouse and XR rays into the same workspace. +Y is up, -Z is forward.
const BOARD_SIZE := Vector2(0.88, 1.25)
const BOARD_PIXELS := Vector2i(880, 1250)
const MODEL_HOME := Vector3(-0.49, -0.035, -2.1)
const MODEL_ZONE := Rect2(-1.38, -0.52, 1.61, 1.05)
const BOARD_ANCHOR := Vector3(0.81, 0, -2.02)

# Cancelled gestures must see a release before another press can be accepted.
class Trigger:
	var blocked := true
	var down := false

	func cancel() -> void:
		down = false
		blocked = true

	func sample(value: float, tracked: bool) -> bool:
		if not tracked or not is_finite(value):
			cancel()
			return false
		if value <= 0.30:
			blocked = false
			down = false
		if blocked or down or value < 0.68:
			return false
		down = true
		return true

static func anchor(head: Transform3D) -> Variant:
	if not head.is_finite():
		return null
	var forward := -head.basis.z
	forward.y = 0
	if forward.length_squared() < 0.04:
		return null
	return Transform3D(Basis.looking_at(forward.normalized(), Vector3.UP), head.origin)

static func local_hit(surface: Transform3D, start: Vector3, ray: Vector3) -> Variant:
	if not start.is_finite() or not ray.is_finite() or ray.is_zero_approx():
		return null
	var inv := surface.affine_inverse()
	var origin := inv * start
	var direction := inv.basis * ray.normalized()
	if origin.z <= 0.0 or direction.z > -0.01:
		return null
	var distance := -origin.z / direction.z
	if distance > 8.0:
		return null
	var hit := origin + direction * distance
	return Vector2(hit.x, hit.y)

static func panel_pixel(surface: Transform3D, start: Vector3, ray: Vector3) -> Variant:
	var hit = local_hit(surface, start, ray)
	if hit == null:
		return null
	var uv := Vector2(hit.x, -hit.y) / BOARD_SIZE + Vector2(0.5, 0.5)
	if not Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv):
		return null
	return uv * Vector2(BOARD_PIXELS)

static func drag_delta(point: Vector2, scale: float) -> Vector2:
	# Shrink the available drag range as the model nears the panel and frustum.
	var limit := lerpf(0.16, 0.017, clampf((scale - 1.0) / 0.2, 0.0, 1.0))
	return Vector2(clampf(point.x, -limit, limit), clampf(point.y, -limit, limit))

static func zoom(factor: float, movement: float) -> float:
	if not is_finite(movement):
		return factor
	return clampf(factor * exp(movement), 0.70, 1.20)
