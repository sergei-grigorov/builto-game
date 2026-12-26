class_name Falls
## Шлюпка на талях по приказу: двое матросов подходят к шлюпбалке и выбирают или травят тали, пока шлюпка не встанет на палубу или на
## воду. Сам игрок делает то же у балки кнопками, см. Machine._o_davit.

const HANDS := 2
const LATE := 90.0  # дойти не смогли - отпускаем людей


static func davits(v: Vehicle) -> Array[Machine]:
	var out: Array[Machine] = []
	for p: Build.Piece in v.parts:
		if p.data.get("kind", "") == "davit" and p.data.get("form", "") == "mech":
			var m := Machine.node_of(p)
			if m:
				out.append(m)
	return out


## Что можно сделать: up - поднять с воды, иначе спустить. Балка или null.
static func pick(v: Vehicle, up: bool) -> Machine:
	for m in davits(v):
		if up and (m._boat != null and m.k() > 0.05 or m._boat == null and Boats.at_davit(v, m) == null and _alongside(m) != null):
			return m
		if not up and (m._boat != null or Boats.at_davit(v, m) != null):
			return m
	return null


## Пустая шлюпка у борта: из-под гребцов её не выдёргивают.
static func _alongside(m: Machine) -> Vehicle:
	var b := m._near_boat()
	return b if b and b.folk == "" and G.player.vehicle != b and G.player.deck != b else null


## Приказ. Возвращает ответ команды.
static func order(v: Vehicle, up: bool) -> String:
	if davits(v).is_empty():
		return Lang.t("Шлюпбалок нет: шлюпку поднимать не на чем")
	if v.linear_velocity.length() > SideLadder.GOES:
		return Lang.t("На ходу шлюпку не трогают: сперва в дрейф или на якорь")
	if Weigh.crew(v).is_empty():
		return Lang.t("К талям послать некого: подойди к шлюпбалке и сделай сам")
	var m := pick(v, up)
	if m == null:
		return Lang.t("Пустой шлюпки у борта нет: подведи её ближе к шлюпбалке") if up else Lang.t("Все шлюпки уже на воде")
	v.falls = {"up": up, "m": m, "men": [], "t": Time.get_ticks_msec()}
	return Lang.t("Есть поднять шлюпку!") if up else Lang.t("Есть спустить шлюпку!")


## Свой матрос у талей. true - занят этим.
static func mate(b: Mate, q: Person, dt: float) -> bool:
	var v := b.ship
	if v.falls.is_empty():
		return false
	var w := v.falls
	if not is_instance_valid(w.m) or Time.get_ticks_msec() - int(w.t) > LATE * 1000.0:
		v.falls = {}
		return false
	var men: Array = w.men
	var i := -1
	for k in men.size():
		if is_same(men[k], b.m):
			i = k
	if i < 0:
		if not Weigh._able(b.m) or men.size() >= HANDS or b.m.role == "helm" and Weigh.crew(v).size() > 1:
			return false
		i = men.size()
		men.append(b.m)
	var m: Machine = w.m
	var at := m.piece.xf.origin
	var side := signf(at.x) if absf(at.x) > 0.1 else 1.0
	if not w.has(i):
		w[i] = Mate.on_deck(v, Vector3(at.x - side * 0.7, 0, at.z + (0.5 if i else -0.5)))
	b.weighing = true  # как и от якоря, на свой пост вернётся сам
	if not b._walk(q, {"at": w[i], "yaw": -side * PI * 0.5}, dt):
		return true
	q.state = "work"
	b.task = "haul"
	if m._boat == null:
		if w.get("hung", false):
			v.falls = {}  # коснулась воды и отцепилась
			return true
		if not w.up:
			var own := Boats.at_davit(v, m)
			if own == null:
				v.falls = {}
				return true
			m.hang_boat(Boats.unship(v, own))
			m.piece.data.k = Boats.OUT
		elif _alongside(m) == null:
			v.falls = {}
			return true
		else:
			m.hang_boat(_alongside(m))
		G.snd.any("creak", 3, q.global_position, -12.0)
	m.want = clampf(m.k() + (-0.06 if w.up else 0.06), 0.0, 1.0)
	w.hung = true
	if w.up and m.k() < 0.01:
		v.falls = {}
		if G.player.deck == v or G.player.vehicle == v:
			G.say(Lang.t("Шлюпка на палубе"), "ok")
	return true
