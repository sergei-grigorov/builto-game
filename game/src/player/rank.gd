class_name Rank
## Кто на какой кнопке. Список действий собирают все понемногу, а порядок один на всю игру:
## - top: то, что держат пальцем (тянуть верёвку, толкаться шестом), - на главной;
## - без пометок: обычные дела в том порядке, в каком их предложили;
## - next: сразу после главной, что бы ни стояло рядом;
## - low: на большой кнопке, но не на главной: главную жмёт и короткое касание мира, под ним не место тому, что жалко сделать случайно;
## - настройки (повернуть, наклон, режим) - следом за делами;
## - small: только на малую кнопку: вредное, необратимое и то, что сейчас ни к чему.

const BIG := 3
const HOLD := 0.35  # сколько держатся прежние кнопки, когда прицел дрогнул на краю цели, с
const SHIVER := 0.026  # дрожь руки, радиан: повёл взгляд дальше - кнопки меняются сразу


static func low(a: Dictionary) -> Dictionary:
	a.low = true
	return a


static func small(a: Dictionary) -> Dictionary:
	a.small = true
	return a


## Настройка, а не дело: ничего в мире не трогает, пока не построишь.
static func knob(a: Dictionary) -> bool:
	return a.get("knob", false) or a.kind == "" and str(a.ic).get_slice(":", 0) in ["@turn", "@tilt", "@free", "@pose", "@snap"]


## Свой значок у каждого действия. Ключ - подпись до первого знака подстановки; «*» в конце - годится любое продолжение,
## «?» в начале значка - только вместо рисованного: у сундука «Открыть» остаётся сундуком.
const PIC: Dictionary = {
	"Повернуть": "@turn", "Режим: *": "@mode", "Ровно": "@snap:0", "Свободно": "@snap:2", "Иначе: *": "@swap", "Подвес: *": "@swing", "Другие обводы": "@hull", "Стена: *": "@bend",
	"Проём для двери: *": "@open", "Вынос *": "@wide", "Форма: *": "@shape", "Выходов: *": "@doors", "Выходов на балкон: *": "@doors", "Выходы: *": "@side", "Перила: *": "@rail", "Сменить перила": "@rail",
	"Верх: *": "@roof", "Вход: *": "@open", "Радиус *": "@wide", "Ярусов: *": "@tiers", "Проход дальше": "@forth", "Весь пояс": "@row", "Весь пролёт": "@row",
	"Открыть": "?@open", "Закрыть": "@shut", "Открыть люк": "@open", "Задраить люк": "@shut", "Запереть на засов": "@lock", "Отодвинуть засов": "@unlock", "Личное, не трогать": "@lock", "Общее, пусть берут": "@unlock",
	"Снять": "?@take", "Точно снять?": "@take", "Снять блок": "@take", "Снять гак": "@take", "Забрать всё": "@bag", "Стащить всё": "@bag", "Взвалить": "?@lift", "Унести целиком": "@lift", "Унести чужое": "@lift", "Стащить": "@lift",
	"Отдать в общий запас": "@give", "Положить в запас": "@give", "Разбить на части": "@break", "Разбить на доски": "@break", "Разбить на доски...": "@break", "Разобрать": "@apart", "Точно разобрать?": "@apart",
	"Поджечь": "@fire", "Потушить": "@snuff", "Привязать канат": "@knot", "Закрепить верёвкой": "@knot", "Развязать": "@untie", "Развязать плоты": "@untie", "Отвязать": "@untie", "Отпустить": "@untie",
	"Снова связка": "lograft", "Тянуть за собой": "@tow", "Тащить волоком": "@tow", "Разобрать в постройку": "@house", "Подрезать вровень": "@trim", "Подрубить": "@trim", "Подровнять торец": "@tip", "Заменить": "@swap",
	"Спустить": "@launch", "Столкнуть на воду": "@launch", "Спускать на воду": "@launch", "Ударить кулаком": "@fist", "Расшатывать руками": "@fist", "Отбиваться": "@fist", "Качнуть": "@swing", "Выше": "@up", "Поднять парус": "@hoist", "Поднять кливер": "@hoist",
	"Убрать парус": "@furl", "Убрать кливер": "@furl", "Потравить": "@slack", "Рею влево": "@left", "Рею вправо": "@right", "Откатить пушку": "@back", "Накатить пушку": "@forth", "Поставить на дно": "@stand", "Оснастить мачту": "@mast",
	"Весь товар": "@list", "Весь запас": "@list", "Как идёт погрузка": "@list", "Коротать время": "@wait", "Стой": "@stop", "Не строить": "@no", "Здесь нельзя": "@no", "Другой дом": "@swap", "Отказать": "@no", "Идём мимо": "@no", "Не надо, плывите": "@no", "Отпираться": "@no",
	"Прогнать": "@away", "Уйти из отряда": "@away", "Распутать узел": "@untie",
	"Положить": "@down", "Положить: *": "@give", "Вернуть на прилавок": "@give", "Съесть": "@eat", "Съесть прямо с огня": "@eat", "Покормить": "@feed", "Насыпать корм": "@feed", "В огонь": "@burn", "В котёл": "@pot", "Тереть палки": "@rub", "Поджечь палку": "torch",
	"Погасить": "@douse", "Грести": "@oar", "Оттолкнуться": "@pole", "Обломать": "@twig", "Бросить": "@toss", "Забраться внутрь": "@enter", "Залезть на брёвна": "@climb", "Прорубить дверь": "@cut", "Выбить камень": "@chip",
	"Собрать урожай": "@reap", "Сдаться": "@yield", "Признаться и вернуть": "@check", "Понятно": "@check", "Не по мне, дай другое дело": "@no"}
static var _pics: Array = ["-", {}, []]  # [язык, подпись -> значок, [[начало подписи, значок]]]


static var _heads := {}  # ключ подписи -> значок по её началу: искать его среди всех подписей каждый взгляд незачем


static func pic(a: Dictionary) -> String:
	# Значок привязан к самому действию, а не к его названию на нынешнем языке. По названию - только если ключ неизвестен.
	var key: String = a.get("key", "")
	if key != "":
		if PIC.has(key):
			return _own(PIC[key], a)
		if not _heads.has(key):
			_heads[key] = ""
			for ru: String in PIC:
				if ru.ends_with("*") and key.begins_with(ru.trim_suffix("*")):
					_heads[key] = PIC[ru]
					break
		return _heads[key] if _heads[key] != "" else a.ic
	if _pics[0] != Lang.code:
		_pics = [Lang.code, {}, []]
		for ru: String in PIC:
			if ru.ends_with("*"):
				# В словаре подпись лежит со знаком подстановки или без него: пробуем все виды.
				var head := ru.trim_suffix("*")
				for tail: String in ["", "%s", "%d", "%s м"]:
					var t := Lang.t(head + tail).get_slice("%", 0)
					if t.length() > 2:
						(_pics[2] as Array).append([t, PIC[ru]])
			else:
				_pics[1][Lang.t(ru)] = PIC[ru]
	var own: String = _pics[1].get(a.n, "")
	if own != "":
		return _own(own, a)
	for q: Array in _pics[2]:
		if str(a.n).begins_with(q[0]):
			return q[1]
	return a.ic


static func _own(p: String, a: Dictionary) -> String:
	return p.trim_prefix("?") if not p.begins_with("?") or str(a.ic).begins_with("@") else str(a.ic)


static func _of(a: Dictionary) -> int:
	return 0 if a.get("top", false) else 5 if a.get("small", false) else 4 if knob(a) else 3 if a.get("low", false) else 2


## Расставить a.list и разложить по местам: a.face - [главная, вторая, третья, малые...], -1 - место пустое.
static func order(a: Acts) -> void:
	var rows: Array = [[], [], [], [], [], []]
	var after: Array = []
	var seen := {}
	for q: Dictionary in a.list:
		q.knob = knob(q)  # по прежнему значку или по новому: место не зависит от того, в который раз считаем
		q.ic = pic(q)
		q.knob = knob(q)
		# Подпись одна - кнопка одна: кто первый предложил, тот и прав.
		if seen.has(q.n):
			continue
		seen[q.n] = true
		(after if q.get("next", false) else rows[_of(q)] as Array).append(q)
	var out: Array[Dictionary] = []
	for r: Array in rows:
		out.append_array(r)
	for q: Dictionary in after:
		out.insert(1 if not out.is_empty() and _of(out[0]) <= 2 else 0, q)
	a.list.assign(out)
	a.face.assign(places(a.list))


static func places(l: Array[Dictionary]) -> Array[int]:
	var big: Array[int] = []
	var rest: Array[int] = []
	for i in l.size():
		var k := _of(l[i])
		if big.is_empty() and (k in [3, 4] or l[i].get("next", false)):
			big.append(-1)
		if k == 5 or big.size() >= BIG:
			rest.append(i)
		else:
			big.append(i)
	if rest.is_empty():
		return big
	while big.size() < BIG:
		big.append(-1)
	return big + rest
