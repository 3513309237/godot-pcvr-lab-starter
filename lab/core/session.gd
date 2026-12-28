extends RefCounted
## Keep the sequence independent of rendering, wall clocks, controllers and the topic.
enum Stage { LOAD, SECURE, READ, PLAY, PAUSE, FREEZE, OPEN, REMOVE, REPORT }

var stage := Stage.LOAD
var loaded := false
var closed := false
var elapsed := 0.0
var duration: float
var runs := 0

func _init(seconds: float) -> void:
	assert(is_finite(seconds) and seconds > 0.0)
	duration = seconds

func allowed() -> Array:
	match stage:
		Stage.LOAD: return ["load"]
		Stage.SECURE: return ["close"]
		Stage.READ: return ["play", "open"]
		Stage.PLAY: return ["pause", "replay"]
		Stage.PAUSE: return ["resume", "replay"]
		Stage.FREEZE: return ["continue", "replay"]
		Stage.OPEN: return ["open"]
		Stage.REMOVE: return ["remove"]
		Stage.REPORT: return ["export", "reset"]
	return []

func apply(action: String) -> bool:
	if action not in allowed():
		return false
	match action:
		"load":
			loaded = true
			stage = Stage.SECURE
		"close":
			if not loaded:
				return false
			closed = true
			stage = Stage.READ
		"open":
			closed = false
			stage = Stage.SECURE if stage == Stage.READ else Stage.REMOVE
		"remove":
			if closed:
				return false
			loaded = false
			stage = Stage.REPORT
		"play", "replay", "resume":
			if not (loaded and closed):
				return false
			if action != "resume":
				runs += 1
				elapsed = 0.0
			stage = Stage.PLAY
		"pause": stage = Stage.PAUSE
		"continue": stage = Stage.OPEN
		"reset":
			elapsed = 0.0
			runs = 0
			stage = Stage.LOAD
	return true

func tick(dt: float) -> void:
	if stage != Stage.PLAY or not is_finite(dt) or dt <= 0.0:
		return
	if not (loaded and closed):
		interrupt()
		return
	elapsed = minf(duration, elapsed + dt)
	if elapsed >= duration:
		stage = Stage.FREEZE

func interrupt() -> void:
	if stage == Stage.PLAY:
		stage = Stage.PAUSE

func record() -> Dictionary:
	if stage != Stage.REPORT or loaded or closed or elapsed != duration:
		return {}
	return {"duration_s": elapsed, "runs_started": runs, "returned": true}
