class_name Wages
extends RefCounted
## Жалованье своих людей: раз в неделю каждому, сперва из казны отряда, потом из рюкзака игрока. Не хватило - долг
## копится неделями: люди мрачнеют и работают медленнее, но не бунтуют и не уходят (см. Mutiny.spirit). Появились монеты - долг
## отдают сам собой. Рядовые матросы больших судов кормятся от команды: платят тем, кто записан в отряд поимённо.
## Ставку назначает игрок, одну на всех своих, и на суше, и на судах. За щедрую люди веселее и сговорчивее: за обычную на разбой не
## идут, см. Plunder. Срезать можно, но это помнят, а обещанное на текущую неделю всё равно платят.

const WEEK := 7.0  # суток
const PAY := 5  # обычное: столько монет каждому за неделю
const STEPS: Array[int] = [5, 8, 12, 20]  # что можно назначить
const OOPS := 0.03  # суток: столько прибавку можно взять назад без обид, словно и не говорил
const RUE := 7.0  # суток помнят, что срезали
const GLOOM := 0.12  # столько духа уносит каждая неоплаченная неделя
const SLACK := 0.08  # и столько прыти
const DEEP := 4.0  # недель: глубже уже не падает

var s: Squad
var due := -1.0  # когда платить снова; -1 - ещё никого не нанимали
var owe := 0  # сколько монет должны
var pay: int:  # нынешняя ставка
	get:
		return _main()._pay
var cut: float:  # когда в последний раз срезали
	get:
		return _main()._cut
var _pay := PAY
var _cut := -99.0
var _top := PAY  # сколько обещано на эту неделю: срезали посреди неё - до расчёта платят прежнее
var _rate := PAY  # по какой ставке копился долг
var _oops := {}  # прибавка, которую ещё можно взять назад: {t, was, top}
var _t := 0.0


func _init(of: Squad) -> void:
	s = of


## Ставка одна на всех своих, как и форма: лежит у отряда на суше. У чужого отряда своя, обычная.
func _main() -> Wages:
	return G.folk.squad.wages if s.host == null and G.folk and G.folk.squad else self


## Все, кому платит игрок.
static func _own() -> Array:
	return ([G.folk.squad] + G.folk.fleet.crews()).filter(func(o: Squad) -> bool: return o.host == null and o.loan == "" and not o.mates.is_empty())


## Сколько уходит в неделю.
func bill() -> int:
	return s.mates.size() * pay


## Сколько отдать в ближайший расчёт.
func next() -> int:
	return s.mates.size() * maxi(pay, _top)


## На сколько недель задолжали.
func weeks() -> float:
	return minf(DEEP, owe / float(maxi(1, s.mates.size() * maxi(pay, _rate)))) if s.host == null else 0.0


## Назначить ставку. Возвращает, что ответили люди; пусто - такая и была.
static func set_pay(n: int) -> String:
	var b: Wages = G.folk.squad.wages
	var was := b._pay
	if n == was:
		return ""
	b._pay = n
	var all := _own()
	if n > was:
		var fresh := false
		for o: Squad in all:
			# Радуются тому, чего ещё не обещали: гонять ставку туда и обратно ради духа незачем.
			if n > o.wages._top:
				fresh = true
				o.court.feel(Lang.t("прибавил жалованье"), glee(n) - glee(o.wages._top), RUE)
				o.wages._oops = {"t": G.sky.time, "was": was, "top": o.wages._top}
			o.wages._top = maxi(o.wages._top, n)
		return (Lang.t("Теперь по %d монет в неделю. Вот это дело!") if fresh else Lang.t("Теперь по %d монет в неделю")) % n
	if all.all(func(o: Squad) -> bool: return not o.wages._oops.is_empty() and G.sky.time - float(o.wages._oops.t) < OOPS and int(o.wages._oops.was) == n):
		for o: Squad in all:
			o.court.feel(Lang.t("прибавил жалованье"), glee(int(o.wages._oops.top)) - glee(o.wages._top), RUE)
			o.wages._top = int(o.wages._oops.top)
			o.wages._oops = {}
		return Lang.t("Жалованье прежнее, по %d монет в неделю") % n
	b._cut = G.sky.time
	for o: Squad in all:
		o.wages._oops = {}
		o.court.moods = o.court.moods.filter(func(q: Dictionary) -> bool: return q.w != Lang.t("прибавил жалованье"))  # радость кончилась
		o.court.feel(Lang.t("срезал жалованье"), -0.12 - 0.35 * (was - n) / float(was), RUE)
	return Lang.t("Срезал до %d монет в неделю. Люди это запомнят, а за эту неделю платить по-прежнему") % n


## Сколько духа даёт такая ставка сразу, как о ней услышали.
static func glee(n: int) -> float:
	return 0.02 * (n - PAY) if n > PAY else 0.0


## И сколько держится, пока её платят без задержек.
func cheer() -> float:
	return minf(0.15, 0.01 * (pay - PAY)) if s.host == null and s.loan == "" and owe <= 0 else 0.0


## Дело за эти деньги уже начали: прибавку больше не взять назад.
func bind() -> void:
	_oops = {}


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
			owe += next()
			_rate = maxi(pay, _top)
			_top = pay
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
	var text := Lang.t("Жалованье: по %d монет в неделю, на всех %d. Платить через %d дн.") % [pay, bill(), maxi(1, ceili(left))]
	if next() > bill():
		text += " " + Lang.t("За эту неделю обещано %d") % next()
	return text + (" " + Lang.t("Долг: %d монет, дух и работа просели") % owe if owe > 0 else "")


## На сколько хватит казны при такой ставке: для строки под ступенями.
func lasts() -> String:
	var have := s.count("coin")
	var n := have / maxi(1, bill())
	if n > 0:
		return Lang.t("В казне монет: %d, хватит на %d нед.") % [have, n]
	return Lang.t("В казне монет: %d, на неделю не хватит. Остальное возьмут из твоего рюкзака, там %d") % [have, G.player.bag.count("coin")]


func save() -> Dictionary:
	return {"due": due, "owe": owe, "pay": _pay, "top": _top, "rate": _rate, "cut": _cut}


func restore(d: Dictionary) -> void:
	due = float(d.get("due", -1.0))
	owe = int(d.get("owe", 0))
	_pay = int(d.get("pay", PAY))  # прежние записи ставок не знали
	_top = int(d.get("top", PAY))
	_rate = int(d.get("rate", PAY))
	_cut = float(d.get("cut", -99.0))
	_oops = {}
