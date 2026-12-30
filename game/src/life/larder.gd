class_name Larder
## Припасы деревни, в порциях: одна порция - день сытой жизни одного человека. Поля, загон, пристань и охотники приносят,
## жители каждый день съедают. Голодная деревня не заводит детей, строится медленнее, чаще ходит на зверя и просит еды.

const KEEP := 6.0  # запас впрок, суток
const SPELL := 5.0  # сколько суток длится полоса удач или неудач
const HARVEST: Array[float] = [0.8, 1.2, 1.9, 0.25]  # весна, лето, осень, зима
const ASK: Array[String] = ["bread", "meat_cooked", "fish_cooked", "potato", "carrot", "corn", "cheese"]


static func food(v: Dictionary) -> float:
	return float(v.get_or_add("food", 5.0 * int(v.pop) + 4.0))


static func eaters(v: Dictionary) -> float:
	return maxf(1.0, int(v.pop) + 0.5 * (v.get("kids", []) as Array).size())


static func days(v: Dictionary) -> float:
	return food(v) / eaters(v)


static func hungry(v: Dictionary) -> bool:
	return days(v) < 0.8


static func add(v: Dictionary, n: float) -> void:
	v.food = clampf(food(v) + n, 0.0, keep(v) * eaters(v))


## Сколько суток еды помещается впрок. Амбары и погреба прибавляют места, если за запасом следит староста-игрок.
static func keep(v: Dictionary) -> float:
	if G.folk == null or not G.folk.elder.heads(v):
		return KEEP
	return KEEP + 2.0 * mini(4, (v.done as Array).count("barn") + (v.done as Array).count("cellar"))


## Порций в одной штуке. Сырое идёт в общий котёл, поэтому ценят его почти как готовое, а горсть зерна - как ложку каши.
const POT: Dictionary = {"grain": 0.12, "rice": 0.12, "flour": 0.18, "dough": 0.45, "milk": 0.4}


static func worth(id: String) -> float:
	var d := Items.get_def(id)
	if not d.has("food"):
		return 0.0
	var fill := float(d.food.fill)
	var heat: Array = d.get("heat", [])
	if not heat.is_empty():
		fill = maxf(fill, 0.85 * float(Items.get_def(str(heat[0].get("to", ""))).get("food", {}).get("fill", 0.0)))
	return maxf(fill / 45.0, float(POT.get(id, 0.0)))


## Насколько дорога здесь еда: голодным каждый кусок за три, у сытых и своего вдоволь.
static func dear(v: Dictionary) -> float:
	var d := days(v)
	return 2.8 if d < 0.8 else 1.8 if d < 2.0 else 1.0 if d < 5.0 else 0.6


## Прожить dt суток. При игроке охотники добывают сами, поэтому в счёт идёт только малая часть их доли.
static func live(v: Dictionary, dt: float, seen: bool) -> void:
	var from := income(v, seen and dt < 0.1)
	var got := 0.0
	for n in from:
		got += n
	var bad := lean(v)
	if bad:
		got *= 0.12
	got *= G.folk.elder.steward.yields(v)
	add(v, (got - eaters(v)) * dt)
	if not book.is_empty() and book.has(v.get("id")):
		(book[v.id] as Array).append([Ages.now(), dt, from, got, eaters(v), bad, food(v)])


const FROM: Array[String] = ["огороды", "загоны", "берег", "привоз", "пашня", "дворы", "охота", "лес"]
static var book := {}  # проверкам: место -> приход и расход по дням. Пишется, только если место сюда занесли


## Сколько порций в сутки и откуда, см. FROM.
static func income(v: Dictionary, seen: bool) -> PackedFloat32Array:
	var done: Array = v.done
	var crop := HARVEST[(int(Ages.now()) / Sky3D.SEASON_DAYS) % 4]  # дни разлуки проходят по порядку: у каждого своё время года, а не то, в которое игрок вернулся
	return PackedFloat32Array([
		done.count("field") * 3.0 * crop,
		done.count("pen") * 1.4,
		done.count("pier") * 2.2 + done.count("port") * 9.0,
		done.count("market") * 5.0 + done.count("store") * 3.0,  # в порт и на рынок еду везут со стороны
		_land(v) * crop,
		Ruins.alive(v) * 0.9,  # у каждого дома свои грядки, а в город везут со всей округи
		# Проспали ночь или отлучились - охотники за это время сходили без игрока: доля считается целиком.
		ceilf(int(v.pop) / 4.0) * 2.0 * (0.4 if seen else 1.0),
		int(v.pop) * 0.35])  # ягоды, грибы, коренья


const RYE := 145.0  # столько квадратных метров пашни за околицей дают порцию в сутки: не огород, её не поливают
static var _acres := {}  # место -> [сколько участков считали, порций в сутки]


## Пашня и выгон вокруг села: что игрок видит на земле, тем и кормятся. Огороды за дворами считаются с домами.
static func _land(v: Dictionary) -> float:
	var all: Array = v.get("acres", [])
	if all.is_empty():
		return 0.0
	var had: Array = _acres.get(v.id, [])
	if had.is_empty() or int(had[0]) != all.size():
		var n := 0.0
		for a: Array in all:
			n += float(a[3]) * float(a[4]) / RYE if int(a[5]) == 1 else 1.4 if int(a[5]) == 2 else 0.0
		had = [all.size(), n]
		_acres[v.id] = had
	return had[1]


## Чёрная полоса: неурожай, зверь ушёл, сети пустые. Бывает у каждого места одна на шесть полос, в свой срок, и две подряд не
## выпадают: запаса хватает на одну, а между ними деревня успевает его собрать.
static func lean(v: Dictionary) -> bool:
	var n := int(Ages.now() / SPELL)
	return Ages.now() > SPELL and n % 6 == 1 + absi(hash([str(v.get("id", "")), n / 6])) % 4


## Пора ли охотнику за зверем.
static func want(v: Dictionary) -> bool:
	return days(v) < 6.0 or G.rng.randf() < 0.25


## Охота: подкрасться, выстрелить, разделать и принести к огню. fn получает, сколько порций вышло.
static func hunt(q: Person, home: Vector3, reach: float, fn: Callable) -> Array:
	var prey: Creature = null
	for c in G.fauna.list:
		if c.dead or c.tame or int(c.d.get("meat", 0)) <= 0 or int(c.d.get("dmg", 0)) > 13 or c.has_meta("hunted") or c.global_position.distance_to(home) > reach or G.world.water_level(c.global_position.x, c.global_position.z) > -900.0:
			continue
		if prey == null or c.global_position.distance_to(q.global_position) < prey.global_position.distance_to(q.global_position):
			prey = c
	if prey == null:
		return []
	# Замыкания держат зверя через словарь: сам он может исчезнуть раньше, чем до него дойдут.
	var box := {"it": prey}
	prey.set_meta("hunted", true)
	var free := func() -> void:
		if is_instance_valid(box.it):
			(box.it as Node).remove_meta("hunted")
	var at := prey.global_position
	var steps := []
	for i in 4:
		steps.append({"go": at, "track": prey, "r": 13.0, "do": "aim", "t": 1.4, "face": at, "carry": "", "undo": free, "fn": func() -> void:
			if is_instance_valid(box.it) and not (box.it as Creature).dead:
				var it := box.it as Creature
				var from := q.global_position + Vector3(0, 1.4, 0)
				var to := it.global_position + Vector3(0, it.height() * 0.5, 0) - from
				Shot.fire(from + to.normalized() * 0.6, to.normalized() * 30.0, "arrow", 0.0, q)
				G.snd.at("bow", from)
				it.hurt(it.hp + 1.0 if G.rng.randf() < 0.55 else it.hp * 0.6, from, q)})
	var last := {"go": home, "r": 2.6, "do": "drop", "t": 0.8, "face": home, "carry": "carcass"}
	steps.append({"go": at, "track": prey, "r": 1.9, "do": "cut", "tool": "knife", "t": 5.0, "face": at, "carry": "", "undo": free, "fn": func() -> void:
		if is_instance_valid(box.it) and (box.it as Creature).dead:
			var it := box.it as Creature
			q.set_meta("catch", maxi(1, int(it.d.meat)))
			if not it.skinned:
				it.flay()
			last.beast = it.as_load()
			if Kitchen.fits(it.kind):
				last.carry = "beast"  # небольшого несёт целиком
			G.fauna.list.erase(it)
			it.queue_free()
		else:
			q._drop_steps()})
	steps.append(last)
	last.merge({"fn": func() -> void:
		var n := float(q.get_meta("catch", 1))
		q.remove_meta("catch")
		q.set_meta("game", last.get("beast", {}))
		fn.call(n)
		q.remove_meta("game")})
	return steps
