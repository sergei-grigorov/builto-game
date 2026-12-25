class_name Rank
## Кто на какой кнопке. Список действий собирают все понемногу, а порядок один на всю игру:
## - top: то, что держат пальцем (тянуть верёвку, толкаться шестом), - на главной;
## - без пометок: обычные дела в том порядке, в каком их предложили;
## - next: сразу после главной, что бы ни стояло рядом;
## - low: на большой кнопке, но не на главной: главную жмёт и короткое касание мира, под ним не место тому, что жалко сделать случайно;
## - настройки (повернуть, наклон, режим) - следом за делами;
## - small: только на малую плашку: вредное, необратимое и то, что сейчас ни к чему.

const BIG := 3
const PILLS := 5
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
	return a.kind == "" and a.ic in ["@turn", "@tilt", "@free"]


static func _of(a: Dictionary) -> int:
	return 0 if a.get("top", false) else 5 if a.get("small", false) else 4 if knob(a) else 3 if a.get("low", false) else 2


## Расставить a.list и разложить по местам: a.face - [главная, вторая, третья, плашки...], -1 - место пустое.
static func order(a: Acts) -> void:
	var rows: Array = [[], [], [], [], [], []]
	var after: Array = []
	var seen := {}
	for q: Dictionary in a.list:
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
	# Мест не хватило - уступают настройки, последние первыми.
	var i := out.size() - 1
	while out.size() > BIG + PILLS and i > 0:
		if knob(out[i]) and _of(out[i]) == 4:
			out.remove_at(i)
		i -= 1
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
