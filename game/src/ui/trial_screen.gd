class_name TrialScreen
extends RobScreen
## Суд у огня: что говорят и чем ответить. Время идёт: промолчишь - решат без тебя.

var trial: Trial


func _ready() -> void:
	var v: Dictionary = G.folk.villages[trial.now.v]
	var q := Elder.person(v, int(trial.now.judge))
	_frame(q.pname if q else str(v.name), Lang.t("судит, деревня %s") % v.name, trial.now.said, func() -> float: return float(trial.now.get("wait", 0.0)) / Trial.SAY)
	for a: Array in trial.answers():
		_choice(a[1], a[2], trial.answer.bind(a[0]), a[0] in ["back", "pay"])


func _process(_dt: float) -> void:
	if trial.now.get("stage", "") != "ask":
		G.hud.close()
		return
	_bar.queue_redraw()
