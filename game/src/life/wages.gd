class_name Wages
extends RefCounted
## Жалованье своих людей: раз в неделю каждому по PAY монет, сперва из казны отряда, потом из рюкзака игрока. Не хватило - долг
## копится неделями: люди мрачнеют и работают медленнее, но не бунтуют и не уходят (см. Mutiny.spirit). Появились монеты - долг
## отдают сам собой. Рядовые матросы больших судов кормятся от команды: платят тем, кто записан в отряд поимённо.

const WEEK := 7.0  # суток
const PAY := 5  # монет каждому за неделю
const GLOOM := 0.12  # столько духа уносит каждая неоплаченная неделя
const SLACK := 0.08  # и столько прыти
const DEEP := 4.0  # недель: глубже уже не падает

var s: Squad
var due := -1.0  # когда платить снова; -1 - ещё никого не нанимали
var owe := 0  # сколько монет должны
var _t := 0.0


func _init(of: Squad) -> void:
	s = of


## Сколько уходит в неделю.
func bill() -> int:
	return s.mates.size() * PAY


## На сколько недель задолжали.
func weeks() -> float:
	return minf(DEEP, owe / float(maxi(1, bill()))) if s.host == null else 0.0


## Насколько тяжелее от этого на душе.
func gloom() -> float:
	return GLOOM * weeks()


func slack() -> float:
	return 1.0 - SLACK * weeks()


## Раз в секунду.
func tick() -> void:
	if s.host != null or s.loan != "":
		return
	if s.mates.is_empty():
		due = -1.0
		owe = 0
		return
	if due < 0.0:
		due = G.sky.time + WEEK
	if G.sky.time >= due:
		# Долго проспал или был в пути - платят за каждую неделю.
		while due <= G.sky.time:
			due += WEEK
			owe += bill()
		_give(true)
	for m: Dictionary in s.mates:
		if owe > 0:
			m.slack = slack()  # см. Squad.zeal
		else:
			m.erase("slack")
	_t += 1.0
	if owe > 0 and _t >= 10.0:
		_t = 0.0
		_give(false)


## Отдать сколько есть. loud - день жалованья: сказать, чем кончилось.
func _give(loud: bool) -> void:
	var had := owe
	var from := mini(owe, s.count("coin"))
	if from > 0:
		s.add("coin", -from)
		owe -= from
	var mine := mini(owe, G.player.bag.count("coin")) if owe > 0 else 0
	if mine > 0:
		G.player.bag.take("coin", mine)
		owe -= mine
	if from + mine > 0:
		G.snd.ui("coin")
	if owe < 1 and (loud or had > 0):
		G.say(Lang.t("%s: жалованье выплачено, %d монет") % [s.word(), had] + (Lang.t(", из них %d из твоего рюкзака") % mine if mine > 0 and from > 0 else Lang.t(" из твоего рюкзака") if mine > 0 else ""), "ok")
	elif loud:
		G.say(Lang.t("%s: на жалованье не хватило, должны %d монет. Люди работают нехотя") % [s.word(), owe], "bad")


## Для экрана отряда.
func note() -> String:
	var left := maxf(0.0, due - G.sky.time)
	var text := Lang.t("Жалованье: по %d монет в неделю, на всех %d. Платить через %d дн.") % [PAY, bill(), maxi(1, ceili(left))]
	return text + (" " + Lang.t("Долг: %d монет, дух и работа просели") % owe if owe > 0 else "")


func save() -> Dictionary:
	return {"due": due, "owe": owe}


func restore(d: Dictionary) -> void:
	due = float(d.get("due", -1.0))
	owe = int(d.get("owe", 0))
