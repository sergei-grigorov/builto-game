class_name CaptainScreen
extends RobScreen
## Судно гибнет, капитана зовут в шлюпку: сесть, остаться, держаться дальше. Пришли вязать - ещё можно окрикнуть.

var b: Breaker
var _cap := ""


func _ready() -> void:
	_cap = b.cap
	var late: bool = _cap in ["fetch", "beg"]
	var said := Lang.t("Капитана не бросим. Идём за тобой") if late else Lang.t("Капитан, судно тонет, в шлюпку!") if b.job.k == "flee" else Lang.t("Днище пробито, капитан, в шлюпку!")
	_frame(b.s.word(), b.brief_short(), said, func() -> float: return clampf(1.0 - b.cap_t / (Breaker.BEG if _cap == "beg" else Breaker.ASK), 0.0, 1.0))
	if late:
		_choice(Lang.t("Окрикнуть: не трогать!"), Lang.t("Отступят, отдадут честь и уйдут без тебя. Судно твоё до конца"), b.answer.bind("shout"), true)
		_choice(Lang.t("Иду сам"), Lang.t("Вязать не станут"), b.answer.bind("sit"))
	else:
		_choice(Lang.t("Сесть в шлюпку"), Lang.t("Подойди к борту, шлюпка ждёт"), b.answer.bind("sit"), true)
		_choice(Lang.t("Остаюсь"), Lang.t("Люди придут уговаривать, а потом и вязать") if b.s.host == null else Lang.t("Отойдут без тебя"), b.answer.bind("stay"))
		if b.hope():
			_choice(Lang.t("Держаться! Все к помпам"), Lang.t("Надежда ещё есть"), b.answer.bind("hold"))


func _process(_dt: float) -> void:
	if b.job.is_empty() or not b.cap in ["ask", "fetch", "beg"] or (b.cap == "ask") != (_cap == "ask"):
		G.hud.close()
		return
	_cap = b.cap
	_bar.queue_redraw()
