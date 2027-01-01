class_name Ration
## Кто что берёт в общем лагере. Старший отряда или капитан берёт из запаса сам, а простой член отряда ест пайку: её выдают утром и
## вечером у котла, опоздал - проси. Общее в чужом отряде взять самому - кража, положить можно всегда. Своя тара остаётся своей в
## любом лагере и на любом судне: на ней пометка владельца, и команда в неё не лезет.

const HOURS: Array = [[5.5, 9.0], [18.5, 22.0]]
const FILL := 36.0
const WET := 26.0
const WARM := 12.0  # столько добра в запас - и доверие чуть выше, не чаще раза в день

static var _given := {}  # чей запас -> {day, sum, ids}


# --- пайка


## Который сейчас приём пищи: номер от начала времён. -1 - не раздают.
static func serving() -> int:
	var h := G.sky.hour()
	for i in HOURS.size():
		if h > float(HOURS[i][0]) and h < float(HOURS[i][1]):
			return G.sky.day() * 2 + i
	return -1


## Кнопка у кока, старшего или общего костра. box - где помнят, когда он ел: запись отряда или рейса.
static func offer(a: Acts, c: Dictionary, who: String) -> void:
	if not c.has("at"):
		return
	var now := serving()
	var box: Dictionary = G.folk.culprit.fed
	if now >= 0 and int(box.get(c.at, -1)) != now:
		a.list.append(Acts.act(Lang.t("Взять пайку"), "stew", "take", 0.5, func() -> void: hand_out(c, who)))
	elif now < 0 and G.sky.time > float(box.get(str(c.at) + "ask", 0.0)):
		a.list.append(Acts.act(Lang.t("Попросить поесть"), "@talk", "", 0.0, func() -> void: beg(c, who)))


static func hand_out(c: Dictionary, who: String) -> void:
	var now := serving()
	if now < 0 or int(G.folk.culprit.fed.get(c.at, -1)) == now:
		return
	G.folk.culprit.fed[c.at] = now
	var full := _spend(c)
	if Underdog.mocked(c) and Underdog.trust(c) < 2.0:
		_eat(0.75)
		G.say(Lang.t("%s: погуще - тем, кто заслужил. Тебе что осталось") % who)
		return
	_eat(1.0 if full else 0.5)
	G.say(Lang.t("%s: держи пайку, твоя доля") % who if full else Lang.t("%s: котёл почти пуст. Чем богаты") % who, "ok" if full else "")


## Опоздал к раздаче. Дадут или нет - как к нему относятся.
static func beg(c: Dictionary, who: String) -> void:
	G.folk.culprit.fed[str(c.at) + "ask"] = G.sky.time + 0.12
	var trust := Underdog.trust(c) if c.has("band") else 1.0 + float(c.v.get("bond", 0.0)) * 2.0 + Underdog.trust(c)
	if G.rng.randf() < clampf(0.2 + 0.09 * trust - 0.15 * G.folk.culprit.strikes(c.at), 0.05, 0.85):
		_eat(0.5)
		G.say(Lang.t("%s: на раздачу не опаздывай. На вот, что осталось") % who, "ok")
	else:
		G.say(Lang.t("%s: раздача утром и вечером. Проспал - терпи") % who, "bad")


static func _eat(k: float) -> void:
	var p := G.player
	p.food = minf(100.0, p.food + FILL * k)
	p.thirst = minf(100.0, p.thirst + WET * k)
	p.hands.swing("eat", 1.0, Callable())
	G.snd.any("eat", 1, p.global_position)


static func _spend(c: Dictionary) -> bool:
	if not c.has("band"):
		return true
	var s := (c.band as Gang.Band).squad
	for id: String in Squad.EAT:
		if s.count(id) > 0:
			s.add(id, -1)
			return true
	return false


# --- чужое и своё


## Чужой ли это запас для игрока: брать из него - красть.
static func foreign(s: Squad) -> bool:
	return s != null and s.host != null


## Вклад в общий запас замечают, но положить и стащить назад - не вклад.
static func gave(key: String, id: String, n: int) -> bool:
	var g: Dictionary = _given.get_or_add(key, {"day": -1, "sum": 0.0, "ids": {}})
	g.sum = float(g.sum) + _worth(id) * n
	g.ids[id] = int((g.ids as Dictionary).get(id, 0)) + n
	if float(g.sum) >= WARM and int(g.day) != G.sky.day():
		g.day = G.sky.day()
		g.sum = 0.0
		return true
	return false


static func took(key: String, id: String, n: int) -> void:
	var g: Dictionary = _given.get_or_add(key, {"day": -1, "sum": 0.0, "ids": {}})
	var k := mini(n, int((g.ids as Dictionary).get(id, 0)))
	g.ids[id] = int((g.ids as Dictionary).get(id, 0)) - k
	g.sum = float(g.sum) - _worth(id) * n


static func _worth(id: String) -> float:
	return clampf(float(Folk.price(id)), 0.2, 6.0)


## Тара игрока. Помечают, когда он её взял в руки, открыл или сделал; чужую, утащенную из лагеря, и общую, отрядную, - нет.
static func claim(st: Dictionary) -> void:
	if not Cargo.is_cargo(st.get("id", "")) or st.has("own") or st.has("theirs") or common(st):
		return
	st.erase("common")
	st.own = "me"


## Общая, отрядная. Отряд разошёлся - ящик просто ящик, и кто его взял, того он и есть.
static func common(st: Dictionary) -> bool:
	return st.has("common") and ([G.folk.squad] + G.folk.fleet.crews()).any(func(s: Squad) -> bool: return s.host == null and not s.mates.is_empty())


## Тара со шлюпки или судна, где хозяйничает отряд, - общая: игрок помогает её разгружать, а не забирает себе. Свою он отмечает сам.
## common: 1 - снята с борта, 2 - унёс из лагеря, см. Tare.stray.
static func share(st: Dictionary, v: Variant) -> void:
	if not is_instance_valid(v) or not v is Vehicle or not st.get("id", "") in Tare.ALL or st.has("own") or st.has("theirs") or (v as Vehicle).folk != "":
		return
	var c := G.folk.fleet.of(v)
	var s: Squad = c if c else G.folk.squad if Stowage._fits(v, G.folk.squad) else null
	if s != null and s.host == null and not s.mates.is_empty():
		st.common = 1


static func his(st: Dictionary) -> bool:
	return st.get("own", "") == "me"


static func title(st: Dictionary) -> String:
	if common(st):
		return {"keg": Lang.t("Бочонок отряда"), "bale": Lang.t("Тюк отряда"), "crate": Lang.t("Ящик отряда"), "trunk": Lang.t("Сундук отряда")}.get(st.id, Items.title(st.id))
	if not his(st):
		return Items.title(st.id)
	return {"keg": Lang.t("Твой бочонок"), "bale": Lang.t("Твой тюк"), "crate": Lang.t("Твой ящик"), "trunk": Lang.t("Твой сундук")}.get(st.id, Lang.t("%s, твоё") % Items.title(st.id))


## Личное на своём судне: команда берёт из любой тары, кроме отмеченной.
static func private(st: Dictionary) -> bool:
	return st.get("priv", false)


## Кнопки владельца: на своём судне отметить личным, рядом с чьим-то складом - отдать содержимое в общий запас.
static func owner_acts(a: Acts, st: Dictionary, at: Vector3, after: Callable) -> void:
	if common(st):
		a.list.append(Acts.act(Lang.t("Взять себе"), "@hand", "", 0.0, func() -> void:
			st.erase("common")
			claim(st)
			after.call()
			G.say(Lang.t("Теперь это твоё"), "ok")))
		return
	if not his(st):
		return
	var deck := G.player.deck
	if is_instance_valid(deck) and deck.folk == "" and G.folk.fleet.of(deck) != null:
		a.list.append(Acts.act(Lang.t("Общее, пусть берут") if private(st) else Lang.t("Личное, не трогать"), "@hand", "", 0.0, func() -> void:
			if private(st):
				st.erase("priv")
			else:
				st.priv = true
			Hold._seen.clear()
			G.say(Lang.t("Это твоё, команда не тронет") if private(st) else Lang.t("Теперь отсюда берёт вся команда"), "ok")))
	var s := near(at)
	if s and not (st.get("load", []) as Array).is_empty():
		a.list.append(Acts.act(Lang.t("Отдать в общий запас"), "chest", "put", 0.8, func() -> void:
			for q: Dictionary in (st.get("load", []) as Array).duplicate():
				s.add(q.id, int(q.get("n", 1)))
				G.folk.culprit.gave(s, q.id, int(q.get("n", 1)))
			st.load = []
			after.call()
			G.say(Lang.t("Ушло в общий запас: %s") % Lang.low(s.word()), "ok")))


## Чей склад рядом: свой отряд или тот, в котором игрок служит.
static func near(at: Vector3) -> Squad:
	var all: Array = [G.folk.squad] + G.folk.fleet.crews()
	for b in G.folk.gang.list:
		if b.me:
			all.append(b.squad)
	for s: Squad in all:
		if s.depot != Vector3.INF and not s.mates.is_empty() and s.depot.distance_to(at) < 12.0:
			return s
	return null
