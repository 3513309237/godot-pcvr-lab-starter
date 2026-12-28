extends RefCounted
## Topic-specific equations and copy live here. Display rounding never feeds the model.
const Session = preload("res://core/session.gd")
const TITLE := "水平弹簧振子"
const MASS := 1.0
const STIFFNESS := PI * PI
const AMPLITUDE := 0.12
const DURATION := 5.0
const BUTTONS := {
	"load": "装入滑块", "close": "合上护罩", "play": "开始播放", "open": "打开护罩",
	"pause": "暂停", "resume": "继续播放", "replay": "重播", "continue": "继续",
	"remove": "归还滑块", "export": "导出 JSON", "reset": "重新实验"
}

static func period() -> float:
	return TAU * sqrt(MASS / STIFFNESS)

static func displacement(seconds: float) -> float:
	return AMPLITUDE * cos(TAU * seconds / period())

static func page(stage: int) -> Array:
	match stage:
		Session.Stage.LOAD:
			return ["01   组装", "装入滑块", "左侧是水平弹簧和导轨。\n\n先把滑块接在弹簧右端，\n看看它离中线有多远。"]
		Session.Stage.SECURE:
			return ["01   组装", "合上护罩", "滑块已在右端，初速度为零。\n\n护罩闭合后，才可以\n启动模拟。"]
		Session.Stage.READ, Session.Stage.PLAY, Session.Stage.PAUSE:
			return ["02   观察", "看滑块越过中线", "忽略摩擦，弹簧总把滑块\n拉向或推向平衡位置。\n\n留意金色中线。滑块经过\n这里时最快，到两端时\n瞬间停下，随后反向。"]
		Session.Stage.FREEZE:
			return ["03   定格", "又到了端点", "滑块停在左端。弹簧此时\n向右推它。\n\n一次完整往返需要 %.2f 秒。\n可以重播，数数它从右端\n出发后返回右端的次数。" % period()]
		Session.Stage.OPEN:
			return ["04   收尾", "打开护罩", "模拟已经结束，滑块已锁定。\n\n打开护罩，准备取下滑块。"]
		Session.Stage.REMOVE:
			return ["04   收尾", "归还滑块", "把滑块放回收纳位。\n\n完成后可导出本轮记录。"]
	return ["05   报告", "实验结束", "理想简谐振动\n\n振幅    %.1f cm\n周期    %.2f s\n时长    %.1f s\n\n滑块已归还。" % [AMPLITUDE * 100.0, period(), DURATION]]

static func results(session) -> Dictionary:
	var data: Dictionary = session.record()
	if data.is_empty():
		return {}
	data.merge({"schema_version": 1, "lesson": TITLE, "model": "ideal_oscillator",
		"mass_kg": MASS, "stiffness_N_m": STIFFNESS, "amplitude_m": AMPLITUDE,
		"period_s": period(), "final_displacement_m": displacement(session.elapsed)})
	return data
