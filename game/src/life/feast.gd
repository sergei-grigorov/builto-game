class_name Feast
extends RefCounted
## Общий стол лагеря. На нём всегда стоит по порции на каждого: съели - повар доносит со склада столько же, а готовит ровно то, чего
## до полного стола не хватает (Kitchen.mess). Три раза в день зовут всех, кто рядом: доделывают начатое, садятся на лавки и едят.
## Проголодался в другой час - подходит к столу сам.
## Стол и лавки сбивают сами, как только лагерь обжит и есть доски. Кто был далеко или в карауле, поест по-старому, см. Mate._eat.

const HOURS: Array = [[6.6, 8.4], [12.4, 14.0], [18.4, 20.2]]  # завтрак, обед и ужин
const SEATS := 6  # за одним столом
const SIDE: Array[float] = [0.0, -0.50, 0.50]  # м вдоль лавки
const MOST := 4  # столов
const BOARDS := 8  # досок на стол с двумя лавками
const SPARE := 4  # столько брёвен оставляют огню, на доски для стола идут те, что сверх
const SPAN := Vector2(1.9, 2.5)  # сколько места занимает стол с лавками
const FAR := 70.0  # дальше от стола за едой не бегут
const SIT := 17.0  # с: сидят за едой
const LONG := 45.0  # с: столько идут к столу, а не дошёл - поест сам
const SOON := 0.13  # суток: ел недавно - за стол не зовут

var s: Squad
var no := -1  # какую по счёту трапезу накрыли последней
var dish: Array = []  # что на столе: [[вещь, порций], ...]
var ate := {}  # кто за эту трапезу уже поел или не дошёл
var _took := {}  # человек -> место за столами
var _hand: Variant = null  # кто сейчас накрывает, убирает или сбивает стол
var _tables: Array = []
var _tables_t := 0
var _view: Array = []  # еда на столах
var _sign := 0
var _plates := {}  # место за столами -> что перед ним стоит


func _init(of: Squad) -> void:
	s = of


## Чей это стол. null - не лагерный.
static func of(p: Build.Piece) -> Feast:
	for q: Squad in [G.folk.squad, G.folk.crew]:
		if q and p in q.feast.tables():
			return q.feast
	return null


## Идёт ли время еды: номер трапезы, -1 - нет. Урезали пайку - обходятся без обеда.
func now() -> int:
	var h := G.sky.hour()
	for i in HOURS.size():
		if h > float(HOURS[i][0]) and h < float(HOURS[i][1]) and not (s.scant and i == 1):
			return G.sky.day() * 3 + i
	return -1


## Столы лагеря: настоящие детали, поэтому стоят и после загрузки.
func tables() -> Array:
	var t := Time.get_ticks_msec()
	if t < _tables_t and _tables.all(func(p: Build.Piece) -> bool: return G.build.parts.has(p.id)):
		return _tables
	_tables_t = t + 2500
	_tables = []
	if not s.camp.is_empty():
		for id in G.build.structure.near(s.camp.at, 20.0):
			var p: Build.Piece = G.build.parts.get(id)
			if p and p.item == "table" and p.data.has("mess") and not Tents.packed(p):
				_tables.append(p)
		_tables.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.id < b.id)
	return _tables


func left() -> int:
	var n := 0
	for e: Array in dish:
		n += int(e[1])
	return n


## Есть ли смысл ждать общего стола, а не есть у склада.
func waits() -> bool:
	return not s.camp.is_empty() and not tables().is_empty() and _food() + left() > 0


func _food() -> int:
	var n := 0
	for id: String in Squad.EAT:
		n += s.count(id)
	return n


## Сколько порций должно стоять на столе: по одной на каждого своего, и на игрока тоже. Кто ушёл на дело, тому не ставят.
func want() -> int:
	return s.mates.filter(func(m: Dictionary) -> bool: return not m.has("foray") and not m.get("away", false) and not m.get("out", false) and not s.post.has(m)).size() + int(s.host == null)


var _hot := 0  # сколько порций уже на огне
var _hot_at := 0


## Поставили на огонь (n больше нуля) или сняли.
func cooking(n: int) -> void:
	_hot = maxi(0, (_hot if Time.get_ticks_msec() < _hot_at else 0) + n)
	_hot_at = Time.get_ticks_msec() + 240000


## Сколько готовых порций не хватает, чтобы стол снова был полон: столько повар и готовит.
func short() -> int:
	return want() - left() - (_cooked() if _could() else _food()) - (_hot if Time.get_ticks_msec() < _hot_at else 0)


## Готового, без ягод и кореньев.
func _cooked() -> int:
	var n := 0
	for id: String in Squad.EAT:
		n += s.count(id) if not id in Squad.SNACK else 0
	return n


## Есть ли что положить на огонь: мясо, рыба, туша. Тогда ждут его, а ягоды и грибы остаются на чёрный день.
func _could() -> bool:
	if not Kitchen.chef(s):
		return false
	var raw := Kitchen._raw(s)
	return not raw.is_empty() and not raw[0] in Squad.SNACK or Kitchen.game(s) != null


## Запас грузят: стол больше не накрывают, а что на нём стоит, едет вместе с остальным.
func _packing() -> bool:
	return not s.stowing.is_empty() and not s.stowing.out or s.mates.any(func(m: Dictionary) -> bool: return m.job == "load")


# --- кто что делает


## Кто сейчас у стола с делом.
func _busy() -> bool:
	return is_instance_valid(_hand) and (_hand as Person)._steps.any(func(e: Dictionary) -> bool: return e.has("feast"))


## Повар отряда, а нет его в лагере - любой.
func _mine(q: Person) -> bool:
	var here := func(m: Dictionary) -> bool:
		var o := s.person(m)
		return o != null and not o.dead and not o.tied and not m.job in ["guard", "follow"] and str(m.role if s.sea else m.get("trade", "")) == "cook" and near(o) and not s._aboard(o)
	var i := now()
	if i >= 0 and G.sky.hour() - float(HOURS[i % 3][0]) > 0.6:
		return true  # повар занят у огня: накроет тот, кто свободен
	var cook: Array = s.mates.filter(here)
	if left() * 2 < want() and cook.all(func(m: Dictionary) -> bool: return s.person(m)._steps.any(func(e: Dictionary) -> bool: return e.do == "cook")):
		return true  # стол почти пуст, а повар у огня
	return cook.is_empty() or cook.any(func(m: Dictionary) -> bool: return s.person(m) == q)


func near(q: Person) -> bool:
	return not s.camp.is_empty() and G.flat(q.global_position - (s.camp.at as Vector3)).length() < FAR


## Шаги у стола: накрыть или доставить съеденное. Пусто - сейчас нечего.
func serve(q: Person) -> Array:
	if _busy() or tables().is_empty() or not _mine(q) or Mate.late() or _packing():
		return []
	var lack := want() - left()
	# За каждой съеденной порцией не бегают: несут, когда убыло заметно, или перед самой едой.
	if lack < 1 or _food() < 1 or left() > 0 and lack < maxi(2, want() / 4) and (now() < 0 or now() == no):
		return []
	var all := _menu()
	if all.is_empty():
		return []
	_hand = q
	var top: String = all[0][0]
	var to := _side((tables()[0] as Build.Piece).xf, q)
	return [{"feast": true, "late": true, "go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 1.6, "face": s.depot, "carry": "", "fn": func() -> void: G.snd.at("place_wood2", s.depot, -8.0)},
		{"feast": true, "late": true, "go": to, "r": 1.0, "do": "drop", "t": 2.4, "face": (tables()[0] as Build.Piece).xf.origin, "carry": top, "wait": 40.0, "fn": func() -> void: _lay(q)}]


## Что донести: чего до полного стола не хватает, до трёх разных блюд вместе с теми, что уже стоят.
func _menu() -> Array:
	var need := maxi(1, want() - left())
	var out := []
	var on := dish.filter(func(e: Array) -> bool: return int(e[1]) > 0).map(func(e: Array) -> String: return e[0])
	var some := Squad.EAT.filter(func(id: String) -> bool: return s.count(id) > 0)
	if _cooked() >= need or _could() and (_cooked() > 0 or now() < 0 or now() == no):
		some = some.filter(func(id: String) -> bool: return not id in Squad.SNACK)  # жаркое не поспело к самому обеду - тогда уж что есть
		if some.is_empty():
			return []
	some = some.filter(func(id: String) -> bool: return not id in on).slice(0, maxi(0, 3 - on.size())) + some.filter(func(id: String) -> bool: return id in on)
	if some.is_empty():
		some = Squad.EAT.filter(func(id: String) -> bool: return s.count(id) > 0).slice(0, 1)
	for k in some.size():
		var id: String = some[k]
		var n := mini(s.count(id), ceili(float(need) / (some.size() - k)))
		if n > 0:
			out.append([id, n])
			need -= n
	return out


## Придёт ли этот человек к столу.
func _comes(m: Dictionary) -> bool:
	var q := s.person(m)
	return q != null and not q.dead and not q.tied and m.job != "guard" and not m.has("foray") and not m.get("away", false) and not s._aboard(q) and near(q) and G.sky.time - float(m.fed) > SOON


func _lay(q: Person) -> void:
	if tables().is_empty() or _food() < 1:
		return
	for e: Array in _menu():
		s.add(e[0], -int(e[1]))
		var same := dish.filter(func(o: Array) -> bool: return o[0] == e[0])
		if same.is_empty():
			dish.append(e)
		else:
			same[0][1] = int(same[0][1]) + int(e[1])
	dish = dish.filter(func(e: Array) -> bool: return int(e[1]) > 0)
	_show()
	G.snd.at("place_wood", (tables()[0] as Build.Piece).xf.origin, -5.0)
	_call(q)


## Пришёл час еды, и на столе есть что есть: зовут всех.
func _call(q: Person) -> void:
	var i := now()
	if i < 0 or i == no or left() < 1:
		return
	no = i
	ate = {}
	_took = {}
	if q == null:
		return
	G.snd.say(q, "hi")
	if q.global_position.distance_to(G.player.global_position) < FAR:
		G.say(Lang.t("%s: стол накрыт, все к столу!") % q.pname, "ok")


## Что стояло на столе - обратно на склад: лагерь снимают или запас грузят.
func back() -> void:
	for e: Array in dish:
		s.add(e[0], int(e[1]))
	dish = []
	_show()


## Сбить ещё один стол, если за готовыми всем не сесть.
func build(q: Person) -> Array:
	if s.camp.is_empty() or _busy() or tables().size() >= clampi(ceili(s.mates.size() / float(SEATS)), 1, MOST) or int(s.camp.get("no_board", 0)) > Time.get_ticks_msec() or not s._camp_next().is_empty():
		return []
	if s.mates.size() > 1 and q.brain is Mate and str((q.brain as Mate).m.get("trade", "")) == "cook":
		return []  # повар стоит у котла, стол сбивают остальные
	if s.count("plank") < BOARDS:
		return s._craft(q, "plank") if s.count("log") > SPARE and s.job_of(q) == "own" else []
	var xf := Pitch.spot(s.camp.at, SPAN, 3.3, 13.0, 2.4 + tables().size() * 1.1, 0.7, 2.7, [[s.depot, 2.4]])
	if xf.origin == Vector3.INF:
		s.camp.no_board = Time.get_ticks_msec() + 60000  # тесно: позже поищут снова
		return []
	_hand = q
	var own := s.camp
	var held := [true]
	s.add("plank", -BOARDS)
	var due := {"plank": BOARDS}
	var undo := func() -> void:
		if held[0]:
			held[0] = false
			s.add("plank", BOARDS)
	var lift := s.front.lift(q, due, 1.0, undo)
	lift.merge({"feast": true, "due": due})
	return [lift, {"feast": true, "go": xf * Vector3(0, 0, 1.5), "r": 1.0, "do": "build", "t": 9.0, "face": xf.origin, "carry": "plank", "undo": undo, "due": due, "fn": func() -> void:
			if not is_same(own, s.camp):
				undo.call()
				return
			held[0] = false
			_put(xf)}]


## Стол и две лавки у этого места.
func _put(xf: Transform3D) -> void:
	var n := tables().size()
	var data := {"tent": 900 + n, "mess": n, "nail": true}
	var t: Vector3 = Items.get_def("table").part.size
	var b: Vector3 = Items.get_def("bench").part.size
	for e: Array in [["table", 0.0, t], ["bench", 0.64, b], ["bench", -0.64, b]]:
		var p := xf * Vector3(0, 0, float(e[1]))
		p.y = G.world.top(p.x, p.z) + (e[2] as Vector3).y * 0.5
		(s.camp.ids as Array).append(G.build.add(e[0], Transform3D(xf.basis, p), e[2], data.duplicate(), true))
	_tables_t = 0
	G.snd.at("place_wood", xf.origin, -3.0)


# --- за столом


## Место k за столами: {seat - где сидит, by - откуда садится}.
func _place(k: int) -> Dictionary:
	var all := tables()
	if k >= all.size() * SEATS:
		return {}
	var t: Transform3D = (all[k % all.size()] as Build.Piece).xf
	var i := k / all.size()
	var e := 1.0 if i % 2 else -1.0
	var x: float = SIDE[i / 2]
	var o := t * Vector3(x, 0, e * 0.64)
	o.y = G.world.top(o.x, o.z) + 0.26
	var by := t * Vector3(x, 0, e * 1.25)
	by.y = G.world.top(by.x, by.z)
	return {"seat": o, "by": by, "yaw": t.basis.get_euler().y + (0.0 if e > 0.0 else PI)}


func _side(t: Transform3D, q: Person) -> Vector3:
	var a := t * Vector3(1.25, 0, 0)
	var b := t * Vector3(-1.25, 0, 0)
	var p := a if a.distance_squared_to(q.global_position) < b.distance_squared_to(q.global_position) else b
	p.y = G.world.top(p.x, p.z)
	return p


## Можно ли оторвать от дела: ноши нет, шаг ещё не начат, а начатая цепочка только начинается.
static func _fresh(q: Person) -> bool:
	if q._steps.is_empty():
		return true
	return not q._on and not q._load.visible and str(q._steps[0].get("carry", "")) == "" and q._steps[0].do in ["lift", "chop", "ore", "dig", "saw", "wait"] and not q._steps[0].has("ride") and not q._steps[0].has("feast")


## Ведёт человека, когда пора к столу. Пусто - занимайся своим.
func drive(b: Mate, q: Person, dt: float) -> Array:
	var m := b.m
	if not b.board.is_empty():
		return _dine(b, q, dt)
	if s.camp.is_empty() or m.job == "guard" or q.state == "sleep" or Folk.storm():
		return []
	b.board_t -= dt
	if b.board_t > 0.0:
		return []
	b.board_t = 0.8
	if m.job == "follow" and G.flat(G.player.global_position - (s.camp.at as Vector3)).length() > 40.0 or not near(q) or not _fresh(q):
		return []
	var steps := serve(q)
	if not steps.is_empty():
		s._free(q)
		q._steps.assign(steps)
		q._on = false
		q._left = 0.0
		if q.state == "sit":
			q._get_up()
		return []
	var key := Court.key(m)
	if now() != no and left() >= mini(want(), left() + _food()):
		_call(q)  # стол уже полон, а час пришёл: зовёт первый, кто вспомнил
	if left() < 1 or _busy() and _hand == q or not _comes(m):
		return []
	var hour := now() == no and now() >= 0 and not ate.has(key)
	if not hour and G.sky.time - float(m.fed) < s.meal():
		return []  # не час еды и не голоден
	if not hour and m.job == "follow" and G.flat(G.player.global_position - (tables()[0] as Build.Piece).xf.origin).length() > 10.0:
		return []  # велено идти следом: за стол сам сядет, только если игрок тут же
	for k in tables().size() * SEATS:
		if _took.values().has(k):
			continue
		var at := _place(k)
		_took[key] = k
		s._free(q)
		b.board = at.merged({"t": 0.0, "k": 0.0, "sit": 0.0, "fed": false})
		return _dine(b, q, dt)
	return []  # мест нет: сядет, когда встанут


func _dine(b: Mate, q: Person, dt: float) -> Array:
	var o := b.board
	var key := Court.key(b.m)
	o.t = float(o.t) + dt
	if float(o.k) > 0.0 and q.global_position.distance_to((o.from as Vector3).lerp(o.seat, float(o.k))) > 1.5:
		leave(b, q)  # тревога или зов подняли его из-за стола
		return []
	if not o.fed and (left() < 1 and float(o.k) <= 0.0 or tables().is_empty() or float(o.t) > LONG):
		leave(b, q)  # не досталось или не дошёл
		return []
	if float(o.k) <= 0.0 and not o.fed:
		var v := Brain.to(q, o.by)
		if v.length() > 0.7:
			q.state = "walk"
			return [v.normalized(), 2.2]
	# Перешагнул лавку и сел; поел - встал тем же путём.
	q.collision_mask = 0
	q.velocity = Vector3.ZERO
	if not o.has("from"):
		o.from = q.global_position
	var up: bool = o.fed and float(o.sit) <= 0.0
	o.k = clampf(float(o.k) + (-dt if up else dt) * 2.2, 0.0, 1.0)
	q.global_position = (o.from as Vector3).lerp(o.seat, smoothstep(0.0, 1.0, float(o.k)))
	q._yaw = lerp_angle(q._yaw, float(o.yaw), 1.0 - exp(-dt * 9.0))
	q.state = "sit" if float(o.k) > 0.55 else "idle"
	if float(o.k) >= 1.0 and not o.fed:
		o.fed = true
		o.sit = SIT + float(q.seed_v % 5)
		var id := take(int(_took.get(key, -1)))
		if id != "":
			b.m.fed = G.sky.time
			q.dine(float(o.sit), id)
		else:
			o.sit = 0.0
	elif o.fed:
		o.sit = float(o.sit) - dt
		if up and float(o.k) <= 0.0:
			leave(b, q)
			ate[key] = true
			return [Vector3.ZERO, 0.0]
	return [Vector3.INF, 0.0]


## Встал из-за стола.
func leave(b: Mate, q: Person) -> void:
	var key := Court.key(b.m)
	_took.erase(key)
	ate[key] = true
	if not b.board.get("fed", false):
		b.board_t = 20.0  # не досталось: не кружит у стола, подойдёт позже
	b.board = {}
	q.collision_mask = G.SOLID
	q.state = "idle"


## Взять порцию со стола, k - с какого места. Пусто - стол пуст.
func take(k := -1) -> String:
	var mine := dish.filter(func(e: Array) -> bool: return e[0] == _plates.get(k, "") and int(e[1]) > 0)
	if not mine.is_empty():
		mine[0][1] = int(mine[0][1]) - 1
		_plates.erase(k)  # съел ту, что стояла перед ним
		_show()
		return mine[0][0]
	for e: Array in dish:
		if int(e[1]) > 0:
			var best: Array = e
			for o: Array in dish:
				if int(o[1]) > int(best[1]):
					best = o  # едят поровну от всего, что стоит
			best[1] = int(best[1]) - 1
			_show()
			return best[0]
	return ""


# --- вид


func _show() -> void:
	var all := tables()
	_deal(all.size())
	var sign_ := hash([_plates, all.map(func(p: Build.Piece) -> int: return p.id)])
	if sign_ == _sign:
		return
	_sign = sign_
	for n: Node in _view:
		if is_instance_valid(n):
			n.queue_free()
	_view = []
	for i in all.size():
		var t: Build.Piece = all[i]
		var n := Node3D.new()
		G.folk.add_child(n)
		n.global_transform = Transform3D(t.xf.basis.orthonormalized(), t.xf.origin + Vector3(0, t.size.y * 0.5, 0))
		_view.append(n)
		for k: int in _plates:
			if k % all.size() != i:
				continue
			var st := {"id": str(_plates[k]), "n": 1}
			var h := Node3D.new()
			n.add_child(h)
			var size := Lay.heap_size(st)
			var f := minf(1.0, 0.30 / maxf(size.x, size.z))
			var at := k / all.size()
			h.scale = Vector3.ONE * f
			if at < SEATS:
				h.position = Vector3(SIDE[at / 2], size.y * f * 0.5, t.size.z * 0.27 * (1.0 if at % 2 else -1.0))
				h.rotation.y = PI * 0.5 * (1.0 if at % 2 else -1.0) + sin(k * 2.3) * 0.3
			else:
				h.position = Vector3(0.25 if at % 2 else -0.25, size.y * f * 0.5, 0)
			Lay.show_heap(st, h)


## Каждому месту своя порция: сколько на столе стоит, столько и видно.
func _deal(n: int) -> void:
	var rest := {}
	for e: Array in dish:
		rest[str(e[0])] = int(rest.get(str(e[0]), 0)) + int(e[1])
	var keep := {}
	for k: int in _plates:
		if int(rest.get(_plates[k], 0)) > 0 and k < n * (SEATS + 2):
			keep[k] = _plates[k]
			rest[_plates[k]] = int(rest[_plates[k]]) - 1
	var ids := rest.keys().filter(func(id: String) -> bool: return int(rest[id]) > 0)
	for k in n * (SEATS + 2):
		if ids.is_empty():
			break
		if keep.has(k):
			continue
		var id: String = ids.pop_front()
		keep[k] = id
		rest[id] = int(rest[id]) - 1
		if int(rest[id]) > 0:
			ids.append(id)  # блюда чередуются
	_plates = keep


## Раз в секунду: лагерь сняли или ушли - еда не пропадает.
func tick() -> void:
	if not dish.is_empty() and (tables().is_empty() or left() < 1 or _packing()):
		back()


func label() -> String:
	if left() < 1:
		return Lang.t("Общий стол: пусто, повар ещё готовит")
	return Lang.t("Общий стол: %s") % ", ".join(dish.filter(func(e: Array) -> bool: return int(e[1]) > 0).map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), int(e[1])]))
