class_name Law
extends RefCounted
## Суд старосты. Раз в несколько дней к нему приходят двое с тяжбой или приводят пойманного. Кто прав, решено заранее, но узнать это
## можно только расспросив: слова сторон и соседей сходятся не всегда. Решение по вине поднимает доверие, а осудить невиновного,
## спустить вору или гнать из деревни за пустяк - роняет.

const EVERY := Vector2(3.0, 5.5)  # суток между делами
const WAIT := 1.6  # столько ждут решения
const PATIENCE := 150.0  # секунд стоят рядом
static var DO: Dictionary = Lang.deep({"pardon": "Простить", "fine": "Штраф в общий запас", "work": "Работа на деревню", "jail": "В острог", "exile": "Изгнать"})
## a - кто жалуется, b - на кого. b и c: что говорят обвинённый и соседи, если он виноват и если нет. fair - чего заслужил виноватый.
static var PLOTS: Dictionary = Lang.deep({
	"bread": {"n": "Пропал хлеб", "text": "{a} поймал соседа у кладовой: {b} уносил хлеб.", "a": "Своими глазами видел: полная пазуха, и бегом за угол.",
		"b": ["Взял, не спорю. Детям есть было нечего, а просить стыдно.", "Это моя доля за неделю, мне её вчера отложили!"], "c": ["Да, тащил тайком, потом плакал.", "Ему правда отложили, при всех. Обознался сосед."], "fair": ["pardon", "work", "fine"]},
	"axe": {"n": "Чужой топор", "text": "У {a} пропал топор, и он винит соседа по имени {b}.", "a": "Вечером он заходил, а утром топора нет. Кто же ещё?",
		"b": ["Ну взял... Свой сломал, хотел вернуть.", "Не брал я! Он с ним к реке ходил, пусть там и ищет."], "c": ["Видели мы этот топор у него за печью.", "Топор на берегу лежит, у мостков. Сам и забыл."], "fair": ["fine", "work"]},
	"fight": {"n": "Драка", "text": "{a} пришёл с разбитой губой: говорит, ударил {b}.", "a": "Я слова ему не сказал, а он с кулаками!",
		"b": ["Ударил. Надоел он мне со своими шутками.", "Он первый полез, я только отпихнул. Спроси кого хочешь."], "c": ["Так и было: ни за что ударил.", "Первым замахнулся тот, кто жалуется."], "fair": ["fine", "work"]},
	"debt": {"n": "Старый долг", "text": "{a} требует с соседа по имени {b} шесть монет, что дал весной.", "a": "Обещал к осени вернуть, а теперь в глаза смеётся.",
		"b": ["Должен, да. Отдам, когда будет с чего.", "Я ему дровами отдал, две недели возил!"], "c": ["Не отдавал он ничего, это все знают.", "Возил он дрова, целую поленницу. Забыл сосед."], "fair": ["fine", "work"]},
	"goat": {"n": "Потрава", "text": "На огороде у {a} козы съели капусту. Хозяин коз - {b}.", "a": "Калитку он не закрыл, вот они и пришли.",
		"b": ["Забыл закрыть, моя вина.", "Закрывал! Это мальчишки жердь вытащили."], "c": ["Калитка у него вечно нараспашку.", "Дети там играли и жердь унесли, мы видели."], "fair": ["fine", "work", "pardon"]},
	"fire": {"n": "Чуть не сгорели", "text": "{b} сторожил огонь ночью, а {a} увидел, как занялась солома у амбара.", "a": "Спал он! Ещё немного, и остались бы без запасов.",
		"b": ["Уснул, каюсь. Весь день лес валил.", "Не спал я, ветром искру бросило. Я же первый и тушил."], "c": ["Храпел так, что в домах слышно было.", "Он и потушил, руки вон обжёг."], "fair": ["work", "fine"]},
	"store": {"n": "Ночью у склада", "text": "{a} привёл человека, которого поймал ночью на складе: {b}, в мешке верёвки и гвозди.", "a": "Второй раз уже попадается, и опять ночью.",
		"b": ["Сменять хотел у проезжих. Попутал меня чёрт.", "Меня за верёвкой послали, лодку подвязать! Ветер же был."], "c": ["Не первый раз он там шарит.", "Правда посылали. Лодку-то он и подвязал."], "fair": ["jail", "work", "fine"]},
	"poison": {"n": "Дурной слух", "text": "{a} кричит, что {b} сыплет что-то в колодец.", "a": "Стоял над колодцем и сыпал из мешочка! Потом у меня живот болел.",
		"b": ["Соль рассыпал, а сказать побоялся. Вода солёная, да.", "Я золу с ведра стряхнул. Чистая там вода, сам каждый день пью."], "c": ["Воду три дня пить нельзя было, и ведь молчал.", "Вода как вода. А грибов он вчера объелся."], "fair": ["work", "fine"]},
})

var men: Array[Person] = []


func _E() -> Elder:
	return G.folk.elder


## Дело, которое ждёт решения. Пусто - судить некого.
func case() -> Dictionary:
	return _E().me.get("case", {})


func text(part: String) -> String:
	var c := case()
	var p: Dictionary = PLOTS[c.kind]
	var out: Variant = p[part]
	if out is Array:
		out = out[0 if c.guilty else 1]
	return str(out).format({"a": c.a, "b": c.b})


func tick(v: Dictionary) -> void:
	var me := _E().me
	if not me.has("court"):
		me.court = G.sky.time + G.rng.randf_range(1.5, 3.0)
	if me.has("case"):
		if G.sky.time > float(me.case.until):
			me.erase("case")
			_part()
			_E().feel(Lang.t("не стал судить, разбирались сами"), -4.0)
		return
	if G.sky.time < float(me.court) or not G.folk._live.has(v.id) or not _E().near(v) or _E().moot or G.sky.hour() < 8.0 or G.sky.hour() > 17.0 or Folk.storm() or G.player.deck:
		return
	open(v)


## Привести тяжбу к старосте.
func open(v: Dictionary, kind := "") -> bool:
	var aide := int(_E().me.get("deputy", -1))
	var free: Array[Person] = []
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest and not q.dead and q.brain == null and q.state != "sleep" and q.index != aide:
			free.append(q)
	if free.size() < 2:
		return false
	var i := G.rng.randi() % free.size()
	var a := free[i]
	var b := free[(i + 1 + G.rng.randi() % (free.size() - 1)) % free.size()]
	var me := _E().me
	var all: Array = PLOTS.keys()
	if kind == "":
		all.erase(me.get("last_case", ""))
		kind = all[G.rng.randi() % all.size()]
	me.court = G.sky.time + G.rng.randf_range(EVERY.x, EVERY.y)
	me.last_case = kind
	me.case = {"kind": kind, "a": a.pname, "b": b.pname, "i": a.index, "j": b.index, "guilty": G.rng.randf() < 0.6, "heard": [], "until": G.sky.time + WAIT}
	for q: Person in [a, b]:
		q._drop_steps()
		q._get_up()
		var s := Suitor.new()
		s.law = self
		s.side = 1.0 if q == a else -1.0
		q.brain = s
		men.append(q)
	return true


## Кого-то выслушали: a - жалобщик, b - обвинённый, c - соседи.
func hear(who: String) -> void:
	var c := case()
	if not c.is_empty() and not who in c.heard:
		(c.heard as Array).append(who)


## Почему такого приговора вынести нельзя.
func why_not(v: Dictionary, what: String) -> String:
	if what == "jail" and not v.has("prison"):
		return Lang.t("острога в деревне нет")
	if what == "exile" and int(v.pop) < 4:
		return Lang.t("нас и так мало")
	return ""


## Насколько приговор по совести, в очках доверия, и что о нём скажут.
static func weigh(kind: String, guilty: bool, what: String) -> Array:
	var fair: Array = PLOTS[kind].fair
	if not guilty:
		return [6.0, Lang.t("рассудил по совести")] if what == "pardon" else [{"fine": -7.0, "work": -7.0, "jail": -12.0, "exile": -16.0}[what], Lang.t("осудил невиновного")]
	if what in fair:
		return [6.0, Lang.t("рассудил по совести")]
	if what == "pardon":
		return [-6.0, Lang.t("спустил виноватому")]
	return [-7.0 if what == "jail" else -11.0 if what == "exile" else -2.0, Lang.t("слишком суров") if what in ["jail", "exile"] else Lang.t("судил мягко")]


## Приговор. Возвращает, что ответили люди.
func rule(v: Dictionary, what: String) -> String:
	var c := case()
	if c.is_empty():
		return ""
	var no := why_not(v, what)
	if no != "":
		return no
	var w := weigh(c.kind, c.guilty, what)
	var k := float(w[0])
	if (c.heard as Array).is_empty():
		k -= 2.0  # рубит сплеча, никого не спросив
	_E().feel(w[1], k)
	var b := Elder.person(v, int(c.j))
	match what:
		"fine":
			v.coins = int(v.coins) + 6
		"work":
			v.work = float(v.get("work", 0.0)) + 0.8
			v.stock[Steward.wood_of(v)] = int(v.stock.get(Steward.wood_of(v), 0)) + 4
		"jail":
			var rec := {"index": int(c.j), "why": 0 if c.kind in ["bread", "axe", "store"] else 1, "t": G.sky.time + 1.5, "name": c.b}
			(v.get_or_add("convicts", []) as Array).append(rec)
			v.pop = maxi(1, int(v.pop) - 1)
			if b:
				men.erase(b)
				G.folk.jail.admit(v, rec, b)
		"exile":
			v.pop = maxi(1, int(v.pop) - 1)
			var at: Vector3 = b.global_position if b else v.fire
			if b:
				men.erase(b)
				G.folk.people.erase(b)
				b.queue_free()
			G.folk.exodus.depart([{"village": v.id, "index": int(c.j), "name": c.b, "role": "", "at": G.arr(at)}], at, "free")
	_E().me.erase("case")
	_part()
	_E().me.verdicts = int(_E().me.get("verdicts", 0)) + 1
	return "%s: %s. %s" % [DO[what], c.b, Lang.t("Люди говорят: %s") % w[1]]


func _part() -> void:
	for q: Variant in men:
		if is_instance_valid(q) and (q as Person).brain is Suitor:
			(q as Person).brain.done = true
	men.clear()


## Выпустить сидельца раньше срока.
func release(v: Dictionary, c: Dictionary) -> void:
	(v.convicts as Array).erase(c)
	v.pop = int(v.pop) + 1
	_E().feel(Lang.t("простил сидельца"), 1.0 if float(c.t) - G.sky.time < 0.8 else -3.0)


## Пришёл на суд: стоит перед старостой, пока тот не решит.
class Suitor extends Brain:
	var law: Law
	var side := 1.0
	var _t := 0.0
	var _said := false

	func label(q: Person) -> String:
		var c := law.case()
		return q.title() + ("" if c.is_empty() else "\n" + (Lang.t("Рассуди нас") if side > 0.0 else Lang.t("Его обвиняют")))

	func options(a: Acts, _q: Person) -> bool:
		if not law.case().is_empty():
			a.list.append(Acts.act(Lang.t("Выслушать и рассудить"), "@talk", "", 0.0, func() -> void: G.hud.open("village", [G.folk.elder.village(), "law"])))
		return true

	func hurt(_q: Person, _who: Node3D) -> void:
		done = true

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		if law.case().is_empty() or _t > PATIENCE:
			done = true  # решения подождут дома
			return [Vector3.ZERO, 0.0]
		var d := Brain.to(q, G.player.global_position)
		if not _said and d.length() > 3.0:
			return [d.normalized(), 2.8 if d.length() > 10.0 else 1.6]
		if not _said:
			_said = true
			if side > 0.0:
				G.snd.say(q, "talk")
				G.say("%s: %s" % [q.pname, Lang.t("рассуди нас! %s") % law.text("text")])
		if d.length() > 7.0:
			return [d.normalized(), 1.6]  # староста отошёл - идут следом, но в лицо не лезут
		q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), minf(1.0, dt * 6.0))
		return [Vector3.ZERO, 0.0]
